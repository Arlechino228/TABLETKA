#include "asusfirmware.h"
#include <QtTest>
using namespace WindowsHardware;
namespace {
QByteArray factory() {
    QByteArray bytes;
    for(int value:{30,40,50,60,70,80,90,90, 0,10,20,30,40,60,80,80})bytes.append(char(value));
    return bytes;
}
class Mock final:public AsusTransport {
public:
    QList<AsusDevice> writes;
    int failWrite=-1;
    QByteArray curve=factory();
    FirmwareReply exchange(AsusMethod method,AsusDevice device,const QByteArray &,int) override {
        if(method==AsusMethod::Set){writes.append(device);return{ProbeState::Available,scalarArgument(writes.size()==failWrite?0:1),0,{},"mock"};}
        if(device==AsusDevice::CpuCurve||device==AsusDevice::GpuCurve)return{ProbeState::Available,curve+QByteArray(48,'\0'),0,{},"mock"};
        return{ProbeState::Available,scalarArgument(0x10003),0,{},"mock"};
    }
};
constexpr auto model="ASUS TUF Gaming A15 FA507NV_FA507NV";
constexpr auto bios="FA507NV.318";
}
class AsusTransportTest:public QObject {
    Q_OBJECT
private Q_SLOTS:
    void serialization() {
        QCOMPARE(nativeRequest(AsusMethod::Query,AsusDevice::CpuCurve,scalarArgument(2)).toHex(),QByteArray("44535453080000002400110002000000"));
        const auto curve=factory();
        const auto write=nativeRequest(AsusMethod::Set,AsusDevice::CpuCurve,curve);
        QCOMPARE(write.first(12).toHex(),QByteArray("444556531400000024001100"));
        QCOMPARE(write.mid(12),curve);
        QVERIFY(nativeRequest(AsusMethod::Set,AsusDevice::Spl,scalarArgument(15)).isEmpty());
        QVERIFY(nativeRequest(AsusMethod::Set,AsusDevice::Sppt,scalarArgument(20)).isEmpty());
        QVERIFY(nativeRequest(AsusMethod::Set,AsusDevice::Fppt,scalarArgument(25)).isEmpty());
        QVERIFY(nativeRequest(AsusMethod::Set,AsusDevice::ThermalPolicy,scalarArgument(4)).isEmpty());
        QVERIFY(nativeRequest(AsusMethod::Query,AsusDevice(0xffffffff),scalarArgument(0)).isEmpty());
        QVERIFY(nativeRequest(AsusMethod::Set,AsusDevice::GpuCurve,curve.first(15)).isEmpty());
        QVERIFY(nativeRequest(AsusMethod::Query,AsusDevice::CpuCurve,{}).isEmpty());
    }
    void binaryResponses() {
        const auto bytes=factory();QString error;
        QCOMPARE(curvePayload(bytes),bytes);
        QCOMPARE(curvePayload(bytes+QByteArray(48,'\0')),bytes);
        auto bad=bytes+QByteArray(48,'\0');bad[63]=1;
        QVERIFY(curvePayload(bad,&error).isEmpty());QVERIFY(!error.isEmpty());
        QVERIFY(curvePayload(bytes.first(12)).isEmpty());
        FirmwareReply reply{ProbeState::AccessDenied,scalarArgument(1),5,"denied","mock"};
        QVERIFY(!reply.scalar());
        QCOMPARE(reply.diagnostic().value("state").toString(),QString("permission-required"));
    }
    void curveSafety() {
        const auto baseline=factory();QVERIFY(validateCurve(baseline).isEmpty());
        auto changed=baseline;changed[9]=15;QVERIFY(validateCurve(changed,baseline).isEmpty());
        changed[9]=5;QVERIFY(!validateCurve(changed,baseline).isEmpty());
        changed=baseline;changed[1]=41;QVERIFY(!validateCurve(changed,baseline).isEmpty());
        changed=baseline;changed[8]=101;QVERIFY(!validateCurve(changed).isEmpty());
        changed=baseline;changed[2]=1;QVERIFY(!validateCurve(changed).isEmpty());
        QVERIFY(!validateCurve(QByteArray(16,'\0')).isEmpty());
        QString error;QCOMPARE(graphToCurve(graphCurve(baseline),&error),baseline);
        QVERIFY(graphToCurve("30c:-1",&error).isEmpty());
        QVERIFY(graphToCurve("30c:999,40c:1,50c:1,60c:1,70c:1,80c:1,90c:1,90c:1",&error).isEmpty());
    }
    void readOnlyDiscovery() {
        Mock mock;AsusFirmware engine(mock);
        const auto state=engine.discover(model,bios);
        QVERIFY(state.value("modelValidated").toBool());
        QVERIFY(!state.value("performance").toMap().value("writable").toBool());
        QVERIFY(state.value("profiles").toMap().value("silent").toMap().value("cpu").toMap().value("valid").toBool());
        QVERIFY(!state.value("spl").toMap().value("writable").toBool());
        QCOMPARE(mock.writes.size(),0);
    }
    void validationOrderAndRecovery() {
        Mock mock;AsusFirmware engine(mock);int confirmations=0,observations=0;
        FirmwareValidation request;request.cpuCurve=factory();request.gpuCurve=factory();
        auto result=engine.validateInteractively(model,bios,true,true,request,[&](const QString &){++confirmations;return true;},[&](const QVariantMap &){++observations;});
        QVERIFY(result.completed);QVERIFY(result.restored);QCOMPARE(confirmations,4);QCOMPARE(observations,4);
        QCOMPARE(mock.writes,QList<AsusDevice>({AsusDevice::ThermalPolicy,AsusDevice::CpuCurve,AsusDevice::GpuCurve,AsusDevice::ThermalPolicy}));
    }
    void refusedBeforeWrites() {
        for(int variant=0;variant<5;++variant){
            Mock mock;AsusFirmware engine(mock);FirmwareValidation request;
            if(variant==1)request.profile="turbo";
            if(variant==2){request.cpuCurve=factory();request.cpuCurve[8]=101;}
            const auto result=engine.validateInteractively(variant==0?"other":model,bios,variant!=1,variant!=3,request,
                [variant](const QString &){return variant!=4;},[](const QVariantMap &){});
            QVERIFY(!result.completed);QVERIFY(mock.writes.isEmpty());
        }
    }
    void partialFailureRecovery() {
        Mock mock;mock.failWrite=2;AsusFirmware engine(mock);FirmwareValidation request;
        request.cpuCurve=factory();request.gpuCurve=factory();
        const auto result=engine.validateInteractively(model,bios,true,true,request,[](const QString &){return true;},[](const QVariantMap &){});
        QVERIFY(!result.completed);QVERIFY(result.restored);QCOMPARE(mock.writes.size(),3);
        QCOMPARE(mock.writes.last(),AsusDevice::ThermalPolicy);QVERIFY(!result.error.isEmpty());
    }
    void recoveryDeclinedIsNotSuccess() {
        Mock mock;AsusFirmware engine(mock);FirmwareValidation request;
        const auto result=engine.validateInteractively(model,bios,true,true,request,[](const QString &s){return !s.startsWith("RECOVERY");},[](const QVariantMap &){});
        QVERIFY(result.completed);QVERIFY(!result.restored);QVERIFY(result.error.contains("NOT acknowledged"));
    }
};
QTEST_GUILESS_MAIN(AsusTransportTest)
#include "tst_asustransport.moc"
