#include "poweractions.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusVariant>
#include <QDBusVirtualObject>
#include <QTest>

class MockPower : public QDBusVirtualObject
{
public:
    using QDBusVirtualObject::QDBusVirtualObject;
    QString profile = QStringLiteral("balanced");
    QStringList dispatched;

    QString introspect(const QString &path) const override
    {
        if (path == QLatin1String("/Shutdown"))
            return QStringLiteral("<interface name=\"org.kde.Shutdown\"><method name=\"logout\"/></interface>");
        if (path == QLatin1String("/ScreenSaver"))
            return QStringLiteral("<interface name=\"org.freedesktop.ScreenSaver\"><method name=\"Lock\"/></interface>");
        return {};
    }

    bool handleMessage(const QDBusMessage &message, const QDBusConnection &connection) override
    {
        const auto method = message.member();
        if (message.interface() == QLatin1String("org.freedesktop.DBus.Introspectable")
            && method == QLatin1String("Introspect")) {
            const QString xml = QStringLiteral("<node>%1</node>").arg(introspect(message.path()));
            return connection.send(message.createReply(QVariant(xml)));
        }
        if (method.startsWith(QLatin1String("Can"))) {
            const QString status = method == QLatin1String("CanHibernate") ? "na"
                                  : method == QLatin1String("CanReboot") ? "challenge" : "yes";
            return connection.send(message.createReply(QVariant(status)));
        }
        if (method == QLatin1String("GetAll")) {
            const QList<QVariantMap> profiles = {{{QStringLiteral("Profile"), QStringLiteral("balanced")}},
                                                 {{QStringLiteral("Profile"), QStringLiteral("power-saver")}}};
            const QVariantMap values = {{QStringLiteral("ActiveProfile"), profile},
                                         {QStringLiteral("Profiles"), QVariant::fromValue(profiles)}};
            return connection.send(message.createReply(QVariant(values)));
        }
        if (method == QLatin1String("Set")) {
            profile = qvariant_cast<QDBusVariant>(message.arguments().last()).variant().toString();
            return connection.send(message.createReply());
        }
        dispatched.append(method);
        return connection.send(message.createReply());
    }
};

class PowerActionsTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void detects_and_dispatches_mock_actions()
    {
        // CTest creates a private bus. Refuse to proceed without the explicit test wrapper.
        QVERIFY(qEnvironmentVariableIsSet("TABLETKA_PRIVATE_POWER_TEST"));
        const auto address = qgetenv("DBUS_SESSION_BUS_ADDRESS");
        QVERIFY(!address.isEmpty());
        qputenv("DBUS_SYSTEM_BUS_ADDRESS", address);
        qDBusRegisterMetaType<QList<QVariantMap>>();
        // Keep the service on its own connection so introspection always goes
        // through D-Bus, including lock and logout on the session bus.
        auto bus = QDBusConnection::connectToBus(QString::fromUtf8(address),
                                                  QStringLiteral("tabletka-power-mock"));
        QVERIFY(bus.isConnected());
        MockPower mock;
        QVERIFY(bus.registerService("org.freedesktop.login1"));
        QVERIFY(bus.registerService("org.freedesktop.ScreenSaver"));
        QVERIFY(bus.registerService("org.kde.Shutdown"));
        QVERIFY(bus.registerService("net.hadess.PowerProfiles"));
        for (const QString &path : {QString("/org/freedesktop/login1"), QString("/ScreenSaver"), QString("/Shutdown"),
                                    QString("/net/hadess/PowerProfiles")})
            QVERIFY(bus.registerVirtualObject(path, &mock));

        PowerActions power;
        power.refresh();
        QTRY_COMPARE(power.actions().size(), 5);
        QTRY_COMPARE(power.activeProfile(), QStringLiteral("balanced"));
        QVERIFY(!power.actions().contains("hibernate"));
        QVERIFY(!power.profiles().contains("performance"));

        power.perform("shutdown", false);
        power.perform("restart", false);
        power.perform("logout", false);
        power.perform("hibernate", true);
        QVERIFY(!power.busy());
        QCOMPARE(mock.dispatched.size(), 0);

        power.perform("restart", true);
        QTRY_VERIFY(!power.busy());
        QCOMPARE(mock.dispatched, QStringList{"Reboot"});
        power.perform("logout", true);
        QTRY_VERIFY(!power.busy());
        QCOMPARE(mock.dispatched.last(), QStringLiteral("logout"));
        power.perform("lock");
        QTRY_VERIFY(!power.busy());
        QCOMPARE(mock.dispatched.last(), QStringLiteral("Lock"));

        power.setProfile("power-saver");
        QTRY_COMPARE(power.activeProfile(), QStringLiteral("power-saver"));
        QCOMPARE(mock.profile, QStringLiteral("power-saver"));
    }
};

QTEST_GUILESS_MAIN(PowerActionsTest)
#include "tst_poweractions.moc"
