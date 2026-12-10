#include "systemservices.h"

#include <QDesktopServices>
#include <QFutureWatcher>
#include <QHash>
#include <QTimer>
#include <QUrl>
#include <QUuid>
#include <QtConcurrentRun>
#include <windows.h>
#include <wlanapi.h>
#include <winrt/Windows.Devices.Bluetooth.h>
#include <winrt/Windows.Devices.Enumeration.h>
#include <winrt/Windows.Devices.Radios.h>
#include <winrt/Windows.Foundation.Collections.h>

namespace {
using namespace winrt::Windows::Devices::Radios;
using RadioAccess = winrt::Windows::Foundation::IAsyncOperation<RadioAccessStatus>;

struct ConnectionDetails {
    QVariantList items;
    DWORD error = ERROR_SUCCESS;
};

struct WlanClient {
    HANDLE handle = nullptr;
    ~WlanClient() { if (handle) WlanCloseHandle(handle, nullptr); }
};

void WINAPI scanNotification(WLAN_NOTIFICATION_DATA *notification, void *signal)
{
    if (notification->NotificationSource == WLAN_NOTIFICATION_SOURCE_ACM
        && (notification->NotificationCode == wlan_notification_acm_scan_complete
            || notification->NotificationCode == wlan_notification_acm_scan_fail))
        SetEvent(signal);
}

ConnectionDetails readNetworks(bool scan, const QString &adapter, const QString &profile, bool disconnect)
{
    ConnectionDetails result;
    WlanClient client;
    DWORD version = 0;
    result.error = WlanOpenHandle(2, nullptr, &version, &client.handle);
    if (result.error != ERROR_SUCCESS)
        return result;
    if (!adapter.isEmpty()) {
        const QUuid id(adapter);
        if (id.isNull() || (!disconnect && profile.isEmpty()))
            return {{}, ERROR_INVALID_PARAMETER};
        const GUID guid = id;
        if (disconnect) {
            result.error = WlanDisconnect(client.handle, &guid, nullptr);
        } else {
            WLAN_CONNECTION_PARAMETERS parameters{};
            parameters.wlanConnectionMode = wlan_connection_mode_profile;
            parameters.strProfile = reinterpret_cast<const wchar_t *>(profile.utf16());
            parameters.dot11BssType = dot11_BSS_type_any;
            result.error = WlanConnect(client.handle, &guid, &parameters, nullptr);
        }
        return result;
    }

    WLAN_INTERFACE_INFO_LIST *interfaces = nullptr;
    result.error = WlanEnumInterfaces(client.handle, nullptr, &interfaces);
    if (result.error != ERROR_SUCCESS)
        return result;
    const HANDLE signal = scan ? CreateEventW(nullptr, FALSE, FALSE, nullptr) : nullptr;
    const bool registered = signal && WlanRegisterNotification(client.handle, WLAN_NOTIFICATION_SOURCE_ACM, TRUE,
                                                               scanNotification, signal, nullptr, nullptr) == ERROR_SUCCESS;
    for (DWORD i = 0; i < interfaces->dwNumberOfItems; ++i) {
        const auto &id = interfaces->InterfaceInfo[i].InterfaceGuid;
        if (scan && WlanScan(client.handle, &id, nullptr, nullptr, nullptr) == ERROR_SUCCESS && registered)
            WaitForSingleObject(signal, 4000);
        WLAN_AVAILABLE_NETWORK_LIST *networks = nullptr;
        const DWORD error = WlanGetAvailableNetworkList(client.handle, &id, 0, nullptr, &networks);
        if (error != ERROR_SUCCESS) {
            result.error = error;
            continue;
        }
        QHash<QByteArray, qsizetype> rows;
        for (DWORD row = 0; row < networks->dwNumberOfItems; ++row) {
            const auto &network = networks->Network[row];
            const QByteArray ssid(reinterpret_cast<const char *>(network.dot11Ssid.ucSSID),
                                  network.dot11Ssid.uSSIDLength);
            if (ssid.isEmpty())
                continue;
            const QVariantMap entry{
                {"name", QString::fromUtf8(ssid)}, {"adapter", QUuid(id).toString()}, {"quality", int(network.wlanSignalQuality)},
                {"profile", QString::fromWCharArray(network.strProfileName)},
                {"connected", bool(network.dwFlags & WLAN_AVAILABLE_NETWORK_CONNECTED)},
                {"connectable", bool(network.bNetworkConnectable)}, {"secure", bool(network.bSecurityEnabled)}
            };
            const auto existing = rows.constFind(ssid);
            if (existing == rows.cend()) {
                rows.insert(ssid, result.items.size());
                result.items.append(entry);
                continue;
            }
            const auto priority = [](const QVariantMap &candidate) {
                return (candidate.value("connected").toBool() ? 2000 : 0)
                    + (!candidate.value("profile").toString().isEmpty() ? 1000 : 0)
                    + candidate.value("quality").toInt();
            };
            if (priority(entry) > priority(result.items.at(*existing).toMap()))
                result.items[*existing] = entry;
        }
        WlanFreeMemory(networks);
    }
    if (registered) {
        WlanCloseHandle(client.handle, nullptr);
        client.handle = nullptr;
    }
    if (signal)
        CloseHandle(signal);
    WlanFreeMemory(interfaces);
    return result;
}

ConnectionDetails readPairedDevices()
{
    using namespace winrt::Windows::Devices;
    ConnectionDetails result;
    try {
        winrt::init_apartment(winrt::apartment_type::multi_threaded);
        struct Apartment { ~Apartment() { winrt::uninit_apartment(); } } apartment;
        const winrt::hstring connectedKey = L"System.Devices.Aep.IsConnected";
        const auto properties = winrt::single_threaded_vector<winrt::hstring>({connectedKey});
        for (const auto &selector : {Bluetooth::BluetoothDevice::GetDeviceSelectorFromPairingState(true),
                                    Bluetooth::BluetoothLEDevice::GetDeviceSelectorFromPairingState(true)}) {
            const auto devices = Enumeration::DeviceInformation::FindAllAsync(
                selector, properties, Enumeration::DeviceInformationKind::AssociationEndpoint).get();
            for (const auto &device : devices) {
                const auto name = device.Name();
                if (name.empty())
                    continue;
                const auto values = device.Properties();
                const auto state = values.HasKey(connectedKey) ? values.Lookup(connectedKey) : nullptr;
                result.items.append(QVariantMap{
                    {"name", QString::fromWCharArray(name.c_str(), qsizetype(name.size()))},
                    {"connected", state ? QVariant(winrt::unbox_value_or<bool>(state, false)) : QVariant()}
                });
            }
        }
    } catch (const winrt::hresult_error &error) {
        result.error = DWORD(error.code().value);
    }
    return result;
}

struct Connectivity {
    QString wifi = QStringLiteral("unavailable");
    QString bluetooth = QStringLiteral("unavailable");
    QString network;
    int signal = -1;
    bool changedRadio = false;
};

void readWifi(Connectivity &result)
{
    DWORD version = 0;
    HANDLE client = nullptr;
    if (WlanOpenHandle(2, nullptr, &version, &client) != ERROR_SUCCESS)
        return;
    WLAN_INTERFACE_INFO_LIST *interfaces = nullptr;
    if (WlanEnumInterfaces(client, nullptr, &interfaces) == ERROR_SUCCESS) {
        bool on = false;
        bool off = false;
        for (DWORD i = 0; i < interfaces->dwNumberOfItems; ++i) {
            const auto &interface = interfaces->InterfaceInfo[i];
            DWORD size = 0;
            void *data = nullptr;
            if (WlanQueryInterface(client, &interface.InterfaceGuid, wlan_intf_opcode_radio_state,
                                   nullptr, &size, &data, nullptr) == ERROR_SUCCESS) {
                const auto &radio = *static_cast<const WLAN_RADIO_STATE *>(data);
                for (DWORD phy = 0; phy < radio.dwNumberOfPhys; ++phy) {
                    const auto &state = radio.PhyRadioState[phy];
                    on |= state.dot11SoftwareRadioState == dot11_radio_state_on
                        && state.dot11HardwareRadioState == dot11_radio_state_on;
                    off |= state.dot11SoftwareRadioState == dot11_radio_state_off
                        || state.dot11HardwareRadioState == dot11_radio_state_off;
                }
                WlanFreeMemory(data);
            }
            if (interface.isState != wlan_interface_state_connected)
                continue;
            on = true;
            if (WlanQueryInterface(client, &interface.InterfaceGuid, wlan_intf_opcode_current_connection,
                                   nullptr, &size, &data, nullptr) == ERROR_SUCCESS) {
                const auto &connection = static_cast<const WLAN_CONNECTION_ATTRIBUTES *>(data)->wlanAssociationAttributes;
                if (int(connection.wlanSignalQuality) > result.signal) {
                    result.network = QString::fromUtf8(reinterpret_cast<const char *>(connection.dot11Ssid.ucSSID),
                                                       connection.dot11Ssid.uSSIDLength);
                    result.signal = int(connection.wlanSignalQuality);
                }
                WlanFreeMemory(data);
            }
        }
        if (on || off)
            result.wifi = on ? QStringLiteral("on") : QStringLiteral("off");
        WlanFreeMemory(interfaces);
    }
    WlanCloseHandle(client, nullptr);
}

Connectivity readConnectivity(int change, bool enable, RadioAccess access)
{
    Connectivity result;
    try {
        winrt::init_apartment(winrt::apartment_type::multi_threaded);
        struct Apartment { ~Apartment() { winrt::uninit_apartment(); } } apartment;
        const bool mayChange = access && access.get() == RadioAccessStatus::Allowed;
        const auto radios = Radio::GetRadiosAsync().get();
        bool wifiSeen = false;
        bool bluetoothSeen = false;
        for (const auto &radio : radios) {
            const auto kind = radio.Kind();
            if (kind != RadioKind::WiFi && kind != RadioKind::Bluetooth)
                continue;
            auto &seen = kind == RadioKind::WiFi ? wifiSeen : bluetoothSeen;
            auto &state = kind == RadioKind::WiFi ? result.wifi : result.bluetooth;
            seen = true;
            if (mayChange && ((change == 1 && kind == RadioKind::WiFi) || (change == 2 && kind == RadioKind::Bluetooth))) {
                if (radio.SetStateAsync(enable ? RadioState::On : RadioState::Off).get() == RadioAccessStatus::Allowed)
                    result.changedRadio = true;
            }
            if (radio.State() == RadioState::On)
                state = QStringLiteral("on");
            else if (radio.State() == RadioState::Off && state != QStringLiteral("on"))
                state = QStringLiteral("off");
        }
        if (!wifiSeen)
            result.wifi = QStringLiteral("no-adapter");
        if (!bluetoothSeen)
            result.bluetooth = QStringLiteral("no-adapter");
    } catch (const winrt::hresult_error &) {
        // Desktop radio access can be restricted by hardware or system policy.
    }
    readWifi(result);
    return result;
}
}

void SystemStatus::refreshRadios(int change, bool enable)
{
    if (m_radioBusy)
        return;
    m_radioBusy = true;
    RadioAccess access{nullptr};
    if (change) {
        try {
            access = Radio::RequestAccessAsync();
        } catch (const winrt::hresult_error &) {
            // The desktop app can still display state and open system settings.
        }
    }
    auto *watcher = new QFutureWatcher<Connectivity>(this);
    connect(watcher, &QFutureWatcher<Connectivity>::finished, this, [this, watcher, change] {
        const auto result = watcher->result();
        watcher->deleteLater();
        m_wifi = result.wifi;
        m_bluetooth = result.bluetooth;
        m_wifiNetwork = result.network;
        m_wifiSignal = result.signal;
        m_radioBusy = false;
        if (change)
            m_radioError = result.changedRadio ? QString()
                : tr("Windows did not allow the radio change. Use Windows Settings to change it.");
        Q_EMIT changed();
    });
    watcher->setFuture(QtConcurrent::run(readConnectivity, change, enable, access));
    if (change)
        Q_EMIT changed();
}

void SystemStatus::openSystemSettings(const QString &page)
{
    if (page == QStringLiteral("network-wifi") || page == QStringLiteral("bluetooth")
        || page == QStringLiteral("powersleep") || page == QStringLiteral("sound"))
        QDesktopServices::openUrl(QUrl(QStringLiteral("ms-settings:") + page));
}

void SystemStatus::refreshNetworks(bool scan)
{
    queryConnectionDetails(QStringLiteral("networks"), scan);
}

void SystemStatus::refreshDevices()
{
    queryConnectionDetails(QStringLiteral("devices"));
}

void SystemStatus::changeNetwork(const QString &adapter, const QString &profile, bool disconnect)
{
    if (!adapter.isEmpty())
        queryConnectionDetails(QStringLiteral("networks"), false, adapter, profile, disconnect);
}

void SystemStatus::queryConnectionDetails(const QString &page, bool scan, const QString &adapter,
                                          const QString &profile, bool disconnect)
{
    if (m_detailsBusy)
        return;
    m_detailsBusy = true;
    m_detailsError.clear();
    auto *watcher = new QFutureWatcher<ConnectionDetails>(this);
    connect(watcher, &QFutureWatcher<ConnectionDetails>::finished, this, [this, watcher, page, adapter] {
        const auto result = watcher->result();
        watcher->deleteLater();
        m_detailsBusy = false;
        if (result.error != ERROR_SUCCESS) {
            m_detailsError = result.error == ERROR_ACCESS_DENIED && page == QStringLiteral("networks")
                ? tr("Windows denied Wi-Fi access. Check location permission for desktop apps.")
                : tr("Windows returned error %1.").arg(result.error);
        }
        if (page == QStringLiteral("devices"))
            m_devices = result.items;
        else if (adapter.isEmpty())
            m_networks = result.items;
        else if (result.error == ERROR_SUCCESS)
            QTimer::singleShot(2000, this, [this] { refreshNetworks(); refresh(); });
        Q_EMIT connectionDetailsChanged();
    });
    watcher->setFuture(QtConcurrent::run([page, scan, adapter, profile, disconnect] {
        return page == QStringLiteral("devices") ? readPairedDevices() : readNetworks(scan, adapter, profile, disconnect);
    }));
    Q_EMIT connectionDetailsChanged();
}
