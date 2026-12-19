#include "systemstatus.h"

#include <QColor>
#include <sys/sysinfo.h>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusVariant>
#include <QDBusReply>
#include <QDir>
#include <QFile>
#include <QProcess>
#include <QRegularExpression>
#include <QSettings>
#include <QStandardPaths>
#include <QTimer>
#include <KIdleTime>

namespace
{
const QString kSink = QStringLiteral("@DEFAULT_AUDIO_SINK@");
const QString kPowerSupplies = QStringLiteral("/sys/class/power_supply");
// PolicyAgent inhibition type for screen dimming/locking.
constexpr uint kChangeScreenSettings = 4;

QString readFile(const QString &path)
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}

QDBusMessage notifyCall(const QString &method)
{
    return QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.Notifications"), QStringLiteral("/org/freedesktop/Notifications"),
                                          QStringLiteral("org.freedesktop.Notifications"), method);
}

QDBusMessage screenSaverCall(const QString &method)
{
    return QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("/ScreenSaver"),
                                          QStringLiteral("org.freedesktop.ScreenSaver"), method);
}

// Plain messages skip QDBusInterface's introspection round trip; reads never block the UI.
void callAsync(QObject *context, const QDBusMessage &msg, std::function<void(const QDBusMessage &)> done)
{
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg, 2000), context);
    QObject::connect(watcher, &QDBusPendingCallWatcher::finished, context, [watcher, done] {
        done(watcher->reply());
        watcher->deleteLater();
    });
}

uint callForCookie(const QDBusMessage &msg)
{
    const QDBusReply<uint> reply = QDBusConnection::sessionBus().call(msg, QDBus::Block, 2000);
    return reply.isValid() ? reply.value() : 0;
}
}

SystemStatus::SystemStatus(QObject *parent)
    : QObject(parent)
{
    refresh();
    // Chargers and batteries announce changes through UPower, so plugging in shows at once instead
    // of at the next poll. An empty path takes every power device, so isChargerChange() drops the
    // routine reports (charge and draw, every device, every few seconds).
    QDBusConnection::systemBus().connect(QStringLiteral("org.freedesktop.UPower"), QString(), QStringLiteral("org.freedesktop.DBus.Properties"),
                                         QStringLiteral("PropertiesChanged"), this, SLOT(onPowerChanged(QString, QVariantMap, QStringList)));
    QDBusConnection::sessionBus().connect(QStringLiteral("org.kde.ScreenBrightness"), QStringLiteral("/org/kde/ScreenBrightness"),
                                          QStringLiteral("org.kde.ScreenBrightness"), QStringLiteral("BrightnessChanged"), this,
                                          SLOT(onBrightnessChanged(QString, int, QString, QString)));

    auto *idle = KIdleTime::instance();
    m_characterIdleTimeout = idle->addIdleTimeout(60 * 1000);
    connect(idle, &KIdleTime::timeoutReached, this, [this, idle](int id, int) {
        if (id == m_characterIdleTimeout && !m_userIdle) {
            m_userIdle = true;
            Q_EMIT changed();
        }
        if (id == m_performanceIdleTimeout && !m_performanceIdle) {
            m_performanceIdle = true;
            Q_EMIT performanceIdleChanged();
        }
        idle->catchNextResumeEvent();
    });
    connect(idle, &KIdleTime::resumingFromIdle, this, [this] {
        if (m_userIdle) {
            m_userIdle = false;
            Q_EMIT changed();
        }
        if (m_performanceIdle) {
            m_performanceIdle = false;
            Q_EMIT performanceIdleChanged();
        }
    });
}

void SystemStatus::setPerformanceIdleDelay(int seconds)
{
    auto *idle = KIdleTime::instance();
    if (m_performanceIdleTimeout >= 0 && m_performanceIdleTimeout != m_characterIdleTimeout)
        idle->removeIdleTimeout(m_performanceIdleTimeout);
    const int milliseconds = qBound(10, seconds, 900) * 1000;
    m_performanceIdleTimeout = seconds <= 0 ? -1 : milliseconds == 60000
        ? m_characterIdleTimeout : idle->addIdleTimeout(milliseconds);
    const bool nowIdle = seconds > 0 && idle->idleTime() >= milliseconds;
    if (nowIdle)
        idle->catchNextResumeEvent();
    if (m_performanceIdle != nowIdle) {
        m_performanceIdle = nowIdle;
        Q_EMIT performanceIdleChanged();
    }
}

void SystemStatus::onBrightnessChanged(const QString &display, int value, const QString &, const QString &)
{
    auto get = QDBusMessage::createMethodCall(QStringLiteral("org.kde.ScreenBrightness"), QStringLiteral("/org/kde/ScreenBrightness/") + display,
                                              QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"));
    get << QStringLiteral("org.kde.ScreenBrightness.Display") << QStringLiteral("MaxBrightness");
    const QDBusReply<QDBusVariant> max = QDBusConnection::sessionBus().call(get);
    const int top = max.isValid() ? max.value().variant().toInt() : 0;
    if (top > 0)
        Q_EMIT brightnessChanged(qRound(value * 100.0 / top));
}

SystemStatus::~SystemStatus()
{
    if (m_dndCookie)
        QDBusConnection::sessionBus().send(notifyCall(QStringLiteral("UnInhibit")) << m_dndCookie);
    if (m_awakeCookie)
        QDBusConnection::sessionBus().send(screenSaverCall(QStringLiteral("UnInhibit")) << m_awakeCookie);
}

std::optional<std::pair<int, bool>> SystemStatus::parseWpctlVolume(const QString &output)
{
    static const QRegularExpression re(QStringLiteral("^Volume:\\s+([0-9.]+)(\\s+\\[MUTED\\])?"));
    const auto m = re.match(output.trimmed());
    if (!m.hasMatch())
        return std::nullopt;
    return std::pair{qRound(m.captured(1).toDouble() * 100), m.hasCaptured(2)};
}

bool SystemStatus::parseNmcliRadio(const QString &output)
{
    return output.trimmed() == QLatin1String("enabled");
}

bool SystemStatus::parseBluetoothPowered(const QString &output)
{
    static const QRegularExpression re(QStringLiteral("^\\s*Powered:\\s*yes\\s*$"), QRegularExpression::MultilineOption);
    return re.match(output).hasMatch();
}

std::pair<int, bool> SystemStatus::parseBattery(const QString &capacity, const QString &status)
{
    // Plugged in, not just "Charging": a full battery on the charger reports "Full" or "Not charging".
    return {capacity.trimmed().toInt(), status.trimmed() != QLatin1String("Discharging")};
}

bool SystemStatus::dndUntilActive(const QString &until, const QDateTime &now)
{
    const auto when = QDateTime::fromString(until.trimmed(), Qt::ISODate);
    return when.isValid() && when > now;
}

void SystemStatus::run(const QString &program, const QStringList &args, std::function<void(const QString &)> done)
{
    auto *proc = new QProcess(this);
    connect(proc, &QProcess::finished, this, [proc, done] {
        if (done)
            done(QString::fromUtf8(proc->readAllStandardOutput()));
        proc->deleteLater();
    });
    proc->start(program, args);
}

void SystemStatus::refresh()
{
    readBattery();
    readDnd();
    readKeepAwake();
    run(QStringLiteral("wpctl"), {QStringLiteral("get-volume"), kSink}, [this](const QString &out) {
        if (const auto v = parseWpctlVolume(out)) {
            m_volume = v->first;
            m_muted = v->second;
            Q_EMIT changed();
        }
    });
    run(QStringLiteral("nmcli"), {QStringLiteral("radio"), QStringLiteral("wifi")}, [this](const QString &out) {
        m_wifi = parseNmcliRadio(out);
        Q_EMIT changed();
    });
    run(QStringLiteral("bluetoothctl"), {QStringLiteral("show")}, [this](const QString &out) {
        m_bluetooth = parseBluetoothPowered(out);
        Q_EMIT changed();
    });
}

bool SystemStatus::isChargerChange(const QVariantMap &changed)
{
    return changed.contains(QStringLiteral("Online")) || changed.contains(QStringLiteral("State")) || changed.contains(QStringLiteral("OnBattery"));
}

void SystemStatus::onPowerChanged(const QString &, const QVariantMap &changed, const QStringList &)
{
    if (!isChargerChange(changed))
        return;
    readBattery();
    // The battery's own status and draw settle a moment after the charger changes.
    QTimer::singleShot(1500, this, &SystemStatus::readBattery);
}

bool SystemStatus::pluggedIn(const QList<std::pair<QString, bool>> &supplies, const QString &batteryStatus)
{
    bool anyCharger = false;
    for (const auto &[type, online] : supplies) {
        if (type != QLatin1String("Mains") && type != QLatin1String("USB"))
            continue;
        anyCharger = true;
        if (online)
            return true;
    }
    return anyCharger ? false : batteryStatus.trimmed() != QLatin1String("Discharging");
}

void SystemStatus::readBattery()
{
    // DYNAMIC_ISLAND_BATTERY=12 pretends the battery is at 12% and unplugged, to preview the low-battery glance.
    const QString fake = qEnvironmentVariable("DYNAMIC_ISLAND_BATTERY");
    const QDir dir(kPowerSupplies);
    QString battery;
    QList<std::pair<QString, bool>> supplies;
    for (const QString &name : dir.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const QString path = dir.filePath(name) + QLatin1Char('/');
        const QString type = readFile(path + QStringLiteral("type")).trimmed();
        if (type == QLatin1String("Battery") && readFile(path + QStringLiteral("scope")).trimmed() != QLatin1String("Device")
            && QFile::exists(path + QStringLiteral("capacity")) && (battery.isEmpty() || name == QLatin1String("BAT0"))) {
            battery = path;
        }
        if (type == QLatin1String("Mains") || type == QLatin1String("USB"))
            supplies.append({type, readFile(path + QStringLiteral("online")).trimmed() == QLatin1String("1")});
    }
    const auto value = [&battery](const QString &field) { return battery.isEmpty() ? QString() : readFile(battery + field).trimmed(); };
    const auto number = [&value](const QString &field) {
        bool ok = false;
        const qint64 result = value(field).toLongLong(&ok);
        return ok ? result : qint64(-1);
    };
    m_batteryState = !fake.isEmpty() ? QStringLiteral("Discharging") : value(QStringLiteral("status"));
    bool valid = false;
    const int level = (fake.isEmpty() ? value(QStringLiteral("capacity")) : fake).toInt(&valid);
    m_battery = valid ? qBound(0, level, 100) : -1;
    m_charging = fake.isEmpty() && m_battery >= 0 && pluggedIn(supplies, m_batteryState);

    m_batteryMinutes = -1;
    m_batteryWatts = -1;
    m_batteryHealth = -1;
    if (fake.isEmpty() && m_battery >= 0) {
        const qint64 energy = number(QStringLiteral("energy_now"));
        const qint64 power = number(QStringLiteral("power_now"));
        const qint64 current = number(QStringLiteral("current_now"));
        const qint64 voltage = number(QStringLiteral("voltage_now"));
        const qint64 fullEnergy = number(QStringLiteral("energy_full"));
        const qint64 fullCharge = number(QStringLiteral("charge_full"));
        if (energy >= 0 && power > 0) {
            m_batteryMinutes = minutesLeft(m_batteryState, energy, fullEnergy, power);
        } else if (current != -1) {
            m_batteryMinutes = minutesLeft(m_batteryState, number(QStringLiteral("charge_now")), fullCharge, current);
        }
        m_batteryWatts = batteryDraw(power, current, voltage);
        m_batteryHealth = capacityHealth(fullEnergy, number(QStringLiteral("energy_full_design")));
        if (m_batteryHealth < 0)
            m_batteryHealth = capacityHealth(fullCharge, number(QStringLiteral("charge_full_design")));
    }
    Q_EMIT changed();
}

int SystemStatus::minutesLeft(const QString &status, qint64 now, qint64 full, qint64 rate)
{
    rate = qAbs(rate);
    if (rate <= 0 || now < 0)
        return -1;
    const QString s = status.trimmed();
    double hours = -1;
    if (s == QLatin1String("Discharging"))
        hours = double(now) / double(rate);
    else if (s == QLatin1String("Charging") && full > now)
        hours = double(full - now) / double(rate);
    // A reading far beyond a day is the draw settling, not a real estimate.
    return hours < 0 || hours > 48 ? -1 : int(hours * 60 + 0.5);
}

double SystemStatus::batteryDraw(qint64 power, qint64 current, qint64 voltage)
{
    if (power >= 0)
        return double(power) / 1e6;
    if (voltage > 0 && current != -1)
        return qAbs(double(current)) * double(voltage) / 1e12;
    return -1;
}

int SystemStatus::capacityHealth(qint64 full, qint64 design)
{
    return full > 0 && design > 0 ? qRound(qMin(100.0, 100.0 * double(full) / double(design))) : -1;
}

bool SystemStatus::silenced(bool ownDnd, bool trayDnd, bool inhibited, bool ignoreHolds)
{
    return ownDnd || trayDnd || (inhibited && !ignoreHolds);
}

void SystemStatus::readDnd()
{
    // Plasma's own DND (tray) lives in plasmanotifyrc; other apps' holds show up as Inhibited.
    const QSettings rc(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/plasmanotifyrc"),
                       QSettings::IniFormat);
    m_trayDnd = dndUntilActive(rc.value(QStringLiteral("DoNotDisturb/Until")).toString(), QDateTime::currentDateTime());
    auto get = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.Notifications"), QStringLiteral("/org/freedesktop/Notifications"),
                                              QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"));
    get << QStringLiteral("org.freedesktop.Notifications") << QStringLiteral("Inhibited");
    callAsync(this, get, [this](const QDBusMessage &reply) {
        m_inhibited = !reply.arguments().isEmpty() && reply.arguments().first().value<QDBusVariant>().variant().toBool();
        m_dnd = silenced(m_dndCookie, m_trayDnd, m_inhibited, false);
        Q_EMIT changed();
    });
}

void SystemStatus::refreshEditMode()
{
    auto get = QDBusMessage::createMethodCall(QStringLiteral("org.kde.plasmashell"), QStringLiteral("/PlasmaShell"),
                                              QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"));
    get << QStringLiteral("org.kde.PlasmaShell") << QStringLiteral("editMode");
    callAsync(this, get, [this](const QDBusMessage &reply) {
        const bool on = !reply.arguments().isEmpty() && reply.arguments().first().value<QDBusVariant>().variant().toBool();
        if (on != m_editMode) {
            m_editMode = on;
            Q_EMIT changed();
        }
    });
}

void SystemStatus::readKeepAwake()
{
    auto has = QDBusMessage::createMethodCall(QStringLiteral("org.kde.Solid.PowerManagement"), QStringLiteral("/org/kde/Solid/PowerManagement/PolicyAgent"),
                                              QStringLiteral("org.kde.Solid.PowerManagement.PolicyAgent"), QStringLiteral("HasInhibition"));
    has << kChangeScreenSettings;
    callAsync(this, has, [this](const QDBusMessage &reply) {
        const bool held = !reply.arguments().isEmpty() && reply.arguments().first().toBool();
        m_keepAwake = m_awakeCookie || held;
        Q_EMIT changed();
    });
}

void SystemStatus::toggleMute()
{
    run(QStringLiteral("wpctl"), {QStringLiteral("set-mute"), kSink, QStringLiteral("toggle")}, [this](const QString &) { refresh(); });
}

void SystemStatus::changeVolume(int deltaPercent)
{
    const auto step = QStringLiteral("%1%%2").arg(qAbs(deltaPercent)).arg(deltaPercent >= 0 ? QLatin1Char('+') : QLatin1Char('-'));
    run(QStringLiteral("wpctl"), {QStringLiteral("set-volume"), QStringLiteral("-l"), QStringLiteral("1.0"), kSink, step}, [this, deltaPercent](const QString &) {
        // Down to 0 mutes (the keyboard's mute light follows); turning it up from muted unmutes.
        run(QStringLiteral("wpctl"), {QStringLiteral("get-volume"), kSink}, [this, deltaPercent](const QString &out) {
            const auto v = parseWpctlVolume(out);
            const bool mute = v && v->first == 0 && !v->second;
            const bool unmute = v && deltaPercent > 0 && v->second;
            if (mute || unmute)
                run(QStringLiteral("wpctl"), {QStringLiteral("set-mute"), kSink, mute ? QStringLiteral("1") : QStringLiteral("0")}, [this](const QString &) { refresh(); });
            else
                refresh();
        });
    });
}

void SystemStatus::setWifi(bool on)
{
    run(QStringLiteral("nmcli"), {QStringLiteral("radio"), QStringLiteral("wifi"), on ? QStringLiteral("on") : QStringLiteral("off")},
        [this](const QString &) { refresh(); });
}

void SystemStatus::setBluetooth(bool on)
{
    run(QStringLiteral("bluetoothctl"), {QStringLiteral("power"), on ? QStringLiteral("on") : QStringLiteral("off")},
        [this](const QString &) { refresh(); });
}

void SystemStatus::setDnd(bool on)
{
    if (on && !m_dndCookie) {
        m_dndCookie = callForCookie(notifyCall(QStringLiteral("Inhibit")) << QStringLiteral("dynamic-island") << QStringLiteral("Do not disturb")
                                                                       << QVariantMap());
    } else if (!on) {
        if (m_dndCookie) {
            QDBusConnection::sessionBus().send(notifyCall(QStringLiteral("UnInhibit")) << m_dndCookie);
            m_dndCookie = 0;
        }
        run(QStringLiteral("kwriteconfig6"),
            {QStringLiteral("--notify"), QStringLiteral("--file"), QStringLiteral("plasmanotifyrc"), QStringLiteral("--group"),
             QStringLiteral("DoNotDisturb"), QStringLiteral("--key"), QStringLiteral("Until"), QStringLiteral("--delete")},
            [this](const QString &) { readDnd(); });
    }
    readDnd();
}

void SystemStatus::setKeepAwake(bool on)
{
    if (on && !m_awakeCookie) {
        m_awakeCookie = callForCookie(screenSaverCall(QStringLiteral("Inhibit")) << QStringLiteral("dynamic-island") << QStringLiteral("Keep screen awake"));
    } else if (!on && m_awakeCookie) {
        QDBusConnection::sessionBus().send(screenSaverCall(QStringLiteral("UnInhibit")) << m_awakeCookie);
        m_awakeCookie = 0;
    }
    // The power daemon updates its inhibition list asynchronously.
    QTimer::singleShot(300, this, &SystemStatus::readKeepAwake);
}

void SystemStatus::screenshot()
{
    Q_EMIT aboutToScreenshot();
    QTimer::singleShot(300, this, [] { QProcess::startDetached(QStringLiteral("spectacle"), {}); });
}

void SystemStatus::pickColor()
{
    auto msg = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/ColorPicker"), QStringLiteral("org.kde.kwin.ColorPicker"),
                                              QStringLiteral("pick"));
    // Waits for the user's click, so no short timeout. A short delay lets the panel close first.
    QTimer::singleShot(300, this, [this, msg] {
        auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg, 5 * 60 * 1000), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
            watcher->deleteLater();
            const QDBusMessage reply = watcher->reply();
            if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty())
                return;
            // Sent as a struct holding one ARGB number.
            const QDBusArgument arg = reply.arguments().first().value<QDBusArgument>();
            uint argb = 0;
            arg.beginStructure();
            arg >> argb;
            arg.endStructure();
            Q_EMIT colorPicked(QColor::fromRgba(argb).name());
        });
    });
}

void SystemStatus::lock()
{
    QProcess::startDetached(QStringLiteral("loginctl"), {QStringLiteral("lock-session")});
}

QVariantMap SystemStatus::homeStats()
{
    QVariantMap data;
    struct sysinfo info {};
    if (::sysinfo(&info) == 0)
        data.insert(QStringLiteral("minutes"), int(info.uptime / 60));
    const auto cpu = readFile(QStringLiteral("/proc/stat")).section('\n', 0, 0).simplified().split(' ');
    static quint64 previous = 0, previousIdle = 0;
    if (cpu.size() >= 9) {
        quint64 total = 0;
        for (int i = 1; i <= 8; ++i) total += cpu.at(i).toULongLong();
        const auto idle = cpu.at(4).toULongLong() + cpu.at(5).toULongLong();
        if (previous && total > previous && idle >= previousIdle)
            data.insert(QStringLiteral("cpu"), qBound(0, qRound(100.0 * (1.0 - double(idle - previousIdle) / (total - previous))), 100));
        previous = total;
        previousIdle = idle;
    }
    const auto mem = readFile(QStringLiteral("/proc/meminfo"));
    const auto kb = [&mem](QString key) {
        return QRegularExpression(key + QStringLiteral(":\\s+(\\d+)")).match(mem).captured(1).toDouble();
    };
    const double total = kb(QStringLiteral("MemTotal")), free = kb(QStringLiteral("MemAvailable"));
    if (total > 0 && free > 0)
        data.insert(QStringLiteral("ram"), qRound(100.0 * (1.0 - free / total)));
    return data;
}
