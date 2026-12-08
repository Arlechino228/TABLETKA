#include "windowshardwarecontrol.h"
#include <QSemaphore>
#include <QTemporaryDir>
#include <QtTest>
#include <atomic>

using namespace WindowsHardware;

namespace {
struct State {
    std::atomic_int reads = 0;
    std::atomic_int writes = 0;
    QSemaphore unblock;
    bool block = false;
    bool supported = true;
    QString failure;
};

class MockBackend final : public Backend
{
public:
    explicit MockBackend(State &state) : state(state) {}

    Snapshot read(bool) override
    {
        ++state.reads;
        if (!state.supported)
            return {{{"windows", true}}, QStringLiteral("ASUS WMI unsupported"), {}};
        return {{{"windows", true}, {"cpuFan", 1900}, {"windowsPower", QVariantMap{
            {"ac", QVariantMap{{"mode", mode}, {"modeWritable", true}}},
            {"dc", QVariantMap{{"mode", mode}, {"modeWritable", true}}}
        }}}, QStringLiteral("Mock report"), {}};
    }

    QString setPower(const QString &, const QVariantMap &values, const QVariantMap &) override
    {
        ++state.writes;
        if (state.block && !state.unblock.tryAcquire(1, 2000))
            return QStringLiteral("Mock timeout");
        if (state.failure.isEmpty())
            mode = values.value("mode").toString();
        return state.failure;
    }

private:
    State &state;
    QString mode = QStringLiteral("balanced");
};
}

class WindowsHardwareTest : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void statusParsing()
    {
        QCOMPARE(decodeDeviceStatus(0xfffffffeu).state, ProbeState::Unsupported);
        QCOMPARE(decodeDeviceStatus(0xffffffffu).state, ProbeState::Unavailable);
        QCOMPARE(decodeDeviceStatus(0x15).state, ProbeState::Unavailable);
        QCOMPARE(fanRpm(decodeDeviceStatus(0x00010000u)).value(), 0);
        QCOMPARE(fanRpm(decodeDeviceStatus(0x00010015u)).value(), 2100);
        QVERIFY(!fanRpm(decodeDeviceStatus(0x0001ffffu)));
        QVERIFY(!fanRpm({ProbeState::AccessDenied, 0, {}}));
        QVERIFY(validatedFanModel("ASUS TUF Gaming A15 FA507NV_FA507NV", "FA507NV.318"));
        QVERIFY(!validatedFanModel("ASUS TUF Gaming A15 FA507NV_FA507NV", "FA507NV.319"));
        QVERIFY(!validatedFanModel("Other laptop", "FA507NV.318"));
    }

    void unsupportedDoesNotWrite()
    {
        QTemporaryDir directory;
        State state;
        HardwareControl hardware([&] { return std::make_unique<MockBackend>(state); }, directory.filePath("test.ini"));
        state.supported = false;
        hardware.applyPreset("maximum", "ac"); // No proven state before discovery.
        hardware.refresh();
        QTRY_COMPARE(hardware.diagnostics(), QStringLiteral("ASUS WMI unsupported"));
        QVERIFY(!hardware.data().contains("cpuFan"));
        hardware.applyPreset("maximum", "ac");
        QCOMPARE(state.writes.load(), 0);
    }

    void asynchronousFailureAndSerialization()
    {
        QTemporaryDir directory;
        State state;
        state.block = true;
        state.failure = "Permission denied";
        HardwareControl hardware([&] { return std::make_unique<MockBackend>(state); }, directory.filePath("test.ini"));
        hardware.refresh();
        QTRY_COMPARE(hardware.data().value("cpuFan").toInt(), 1900);
        hardware.applyPreset("maximum", "ac");
        QVERIFY(hardware.busy());
        hardware.applyPreset("quiet", "dc");
        QTRY_COMPARE(state.writes.load(), 1);
        state.unblock.release();
        QTRY_VERIFY(!hardware.busy());
        QCOMPARE(hardware.lastResult(), QStringLiteral("Permission denied"));
        QCOMPARE(hardware.data().value("windowsPower").toMap().value("ac").toMap().value("mode"), QVariant("balanced"));
        QCOMPARE(state.writes.load(), 1);
    }

    void powerSourceChanges()
    {
        QTemporaryDir directory;
        State state;
        HardwareControl hardware([&] { return std::make_unique<MockBackend>(state); }, directory.filePath("test.ini"));
        hardware.setAutomaticProfile("dc", "quiet");
        hardware.powerSourceChanged("ac", true);
        QCOMPARE(state.writes.load(), 0);

        hardware.powerSourceChanged("dc");
        QTRY_COMPARE(state.writes.load(), 1);
        QTRY_VERIFY(!hardware.busy());
        QCOMPARE(hardware.data().value("windowsPower").toMap().value("dc").toMap().value("mode"), QVariant("efficiency"));

        hardware.suspend(true);
        QVERIFY(!hardware.data().contains("cpuFan"));
        hardware.powerSourceChanged("ac");
        hardware.powerSourceChanged("dc");
        QCOMPARE(state.writes.load(), 1);
        hardware.suspend(false);
        QTRY_COMPARE(state.writes.load(), 2);
    }

    void presetPersistenceAndStartupOptIn()
    {
        QTemporaryDir directory;
        const QString path = directory.filePath("test.ini");
        State state;
        QString id;
        const auto factory = [&] { return std::make_unique<MockBackend>(state); };
        {
            HardwareControl hardware(factory, path);
            hardware.refresh();
            QTRY_COMPARE(hardware.data().value("cpuFan").toInt(), 1900);
            hardware.savePreset("Travel", "dc");
            QCOMPARE(hardware.presets().size(), 5);
            id = hardware.presets().last().toMap().value("id").toString();
            hardware.editPreset(id, "Battery", false, "dc");
            hardware.editPreset(id, "Copy", true, "dc");
            hardware.deletePreset(hardware.presets().last().toMap().value("id").toString());
            hardware.setAutomaticProfile("dc", id);
        }
        {
            HardwareControl hardware(factory, path);
            QCOMPARE(hardware.presets().size(), 5);
            QCOMPARE(hardware.presets().last().toMap().value("name").toString(), QStringLiteral("Battery"));
            hardware.powerSourceChanged("dc", true);
            QCOMPARE(state.writes.load(), 0);
            hardware.setApplyAtStartup(true);
            hardware.setReadOnly(true);
        }
        {
            HardwareControl hardware(factory, path);
            hardware.powerSourceChanged("dc", true);
            QCOMPARE(state.writes.load(), 0);
            hardware.setReadOnly(false);
            hardware.powerSourceChanged("dc", true);
            QTRY_COMPARE(state.writes.load(), 1);
            QTRY_VERIFY(!hardware.busy());
            QVERIFY(hardware.lastResult().contains("verified"));
        }
    }
};

QTEST_GUILESS_MAIN(WindowsHardwareTest)
#include "tst_windowshardware.moc"
