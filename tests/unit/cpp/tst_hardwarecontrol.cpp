#include "hardwarecontrol.h"
#include "cpupolicy.h"
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QTemporaryDir>
#include <QTest>
#include <QSignalSpy>

class HardwareControlTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void toolbarFanSample()
    {
        HardwareControl control;
        QSignalSpy samples(&control, &HardwareControl::fanSpeedsReady);
        control.setMonitoringSuspended(true);
        control.requestFanSpeeds();
        control.setMonitoringSuspended(false);
        control.requestFanSpeeds();
        control.requestFanSpeeds();
        QTRY_COMPARE(samples.size(), 1);
        const auto data = samples.constFirst().at(0).toMap();
        for (const auto &key : data.keys())
            QVERIFY(key == "cpuFan" || key == "gpuFan");
        qDebug() << "Fan sensor sample" << data;
    }

    void cpuPolicyReadback()
    {
        QTemporaryDir root;
        QVERIFY(root.isValid());
        const auto write = [&root](const QString &relative, const QByteArray &value) {
            const auto path = root.filePath(relative);
            QDir().mkpath(QFileInfo(path).absolutePath());
            QFile file(path);
            return file.open(QIODevice::WriteOnly) && file.write(value) == value.size();
        };
        QVERIFY(write("boost", "1\n"));
        for (const QString &policy : {QString("policy0"), QString("policy1")}) {
            QVERIFY(write(policy + "/boost", "0\n"));
            QVERIFY(write(policy + "/scaling_driver", "amd-pstate-epp\n"));
            QVERIFY(write(policy + "/scaling_governor", "powersave\n"));
            QVERIFY(write(policy + "/scaling_available_governors", "powersave performance\n"));
            QVERIFY(write(policy + "/energy_performance_preference", "power\n"));
            QVERIFY(write(policy + "/energy_performance_available_preferences", "default balance_power power custom\n"));
        }
        QCOMPARE(CpuPolicy::read(root.path()).value("boost").toString(), "0");
        QVERIFY(write("policy1/boost", "1\n"));
        QCOMPARE(CpuPolicy::read(root.path()).value("boost").toString(), "mixed");
        QVERIFY(CpuPolicy::apply(root.path(), {{"boost", "1"}, {"epp", "balance_power"}}).isEmpty());
        QCOMPARE(CpuPolicy::read(root.path()).value("boost").toString(), "1");
        QCOMPARE(CpuPolicy::read(root.path()).value("epp").toString(), "balance_power");
        QVERIFY(!CpuPolicy::apply(root.path(), {{"boost", "0"}, {"epp", "custom"}}).isEmpty());
        QCOMPARE(CpuPolicy::read(root.path()).value("boost").toString(), "1");
        QVERIFY(CpuPolicy::apply(root.path(), {{"boost", "0"}}).isEmpty());
        QCOMPARE(CpuPolicy::read(root.path()).value("boost").toString(), "0");

        QVERIFY(QFile::remove(root.filePath("policy0/boost")));
        QVERIFY(QFile::remove(root.filePath("policy1/boost")));
        QVERIFY(write("policy0/scaling_driver", "acpi-cpufreq\n"));
        QVERIFY(write("policy1/scaling_driver", "acpi-cpufreq\n"));
        QVERIFY(CpuPolicy::apply(root.path(), {{"boost", "0"}}).isEmpty());
        QCOMPARE(CpuPolicy::read(root.path()).value("boost").toString(), "0");
        QVERIFY(CpuPolicy::apply(root.path(), {{"boost", "1"}}).isEmpty());
        QCOMPARE(CpuPolicy::read(root.path()).value("boost").toString(), "1");
    }

    void parsesSavedProfileCurves()
    {
        const auto curves = HardwareControl::parseSavedCurves(QStringLiteral(R"(
            Fan curves for Quiet
            [
                (fan: CPU, pwm: (26,51,65,98,121,147,172,212), temp: (52,57,62,68,70,72,77,81), enabled: true),
                (fan: GPU, pwm: (34,58,73,106,130,171,172,221), temp: (55,58,62,65,71,73,76,80), enabled: false),
            ]
        )"));
        QCOMPARE(curves.size(), 2);
        QCOMPARE(curves.value("cpu").toMap().value("points").toString(),
                 QStringLiteral("52c:26,57c:51,62c:65,68c:98,70c:121,72c:147,77c:172,81c:212"));
        QVERIFY(curves.value("cpu").toMap().value("enabled").toBool());
        QVERIFY(!curves.value("gpu").toMap().value("enabled").toBool());
        QVERIFY(HardwareControl::parseSavedCurves("not supported").isEmpty());
    }

    void samplesWithoutWriting()
    {
        HardwareControl hardware;
        hardware.setActive(true);
        QTRY_VERIFY(hardware.data().contains("profiles"));
        hardware.setActive(false);
    }

    void validatesFirmwareMetadata()
    {
        const QVariantMap limits{{"min_value", 25}, {"max_value", 35}, {"scalar_increment", 2}};
        QVERIFY(HardwareControl::validValue(limits, 25));
        QVERIFY(HardwareControl::validValue(limits, 35));
        QVERIFY(!HardwareControl::validValue(limits, 34));
        QVERIFY(!HardwareControl::validValue(limits, 37));
        QVERIFY(!HardwareControl::validValue({{"value", 28}}, 28));
        QVERIFY(HardwareControl::validValue({{"choices", QVariantList{0, 1}}}, 1));
        QVERIFY(!HardwareControl::validValue({{"choices", QVariantList{0, 1}}}, 2));
    }

    void rejectsMalformedCurves()
    {
        QCOMPARE(HardwareControl::validatedCurve(" 40C:20,60c:120,90c:255 ", 3), "40c:20,60c:120,90c:255");
        QVERIFY(HardwareControl::validatedCurve("40c:20,60c:120", 3).isEmpty());
        QVERIFY(HardwareControl::validatedCurve("40c:20,40c:120,90c:255", 3).isEmpty());
        QVERIFY(HardwareControl::validatedCurve("40c:20,60c:19,90c:255", 3).isEmpty());
        QVERIFY(HardwareControl::validatedCurve("40c:20,60c:120,90c:256", 3).isEmpty());
        QVERIFY(HardwareControl::validatedCurve("40c:20,60c:120,90c:255; reboot", 3).isEmpty());
    }
};
QTEST_GUILESS_MAIN(HardwareControlTest)
#include "tst_hardwarecontrol.moc"
