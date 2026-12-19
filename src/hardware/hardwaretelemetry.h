#pragma once

#include <QStringList>
#include <QVariantMap>

#ifndef TABLETKA_CPU_HELPER
#define TABLETKA_CPU_HELPER "/usr/lib/tabletka/tabletka-cpu-policy"
#endif

namespace HardwareTelemetry {
inline constexpr auto profilePath = "/sys/firmware/acpi/platform_profile";
inline constexpr auto armoury = "/sys/class/firmware-attributes/asus-armoury/attributes/";
inline const QStringList firmwareKeys = {"ppt_apu_sppt", "ppt_platform_sppt", "panel_overdrive",
                                  "gpu_mux_mode", "dgpu_disable", "egpu_enable"};
inline const QString keyboard = "/sys/class/leds/asus::kbd_backlight/";
inline const QString battery = "/sys/class/power_supply/BAT0/charge_control_end_threshold";

struct Sample {
    QVariantMap data;
    quint64 total = 0;
    quint64 idle = 0;
    double energy = -1;
    double energyRange = 0;
    qint64 time = 0;
};

bool cpuHelperInstalled();
QVariantMap cpuData();
QString read(const QString &path);
QVariant numeric(const QString &path, double divisor = 1);
QStringList words(const QString &value);
QVariantMap attribute(const QString &key);
QVariantMap fanSpeeds();
Sample collect();
}
