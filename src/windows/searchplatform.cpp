#include "searchplatform.h"

#include <QDirIterator>
#include <QElapsedTimer>
#include <QMap>
#include <QScopeGuard>
#include <windows.h>
#include <shlobj.h>
#include <shellapi.h>
#include <structuredquery.h>
#include <wrl/client.h>

namespace {
using Microsoft::WRL::ComPtr;

QString takeString(PWSTR value)
{
    const auto text = QString::fromWCharArray(value);
    CoTaskMemFree(value);
    return text;
}

QVariantMap application(const QString &id, const QString &name)
{
    return {{"kind", "Apps"}, {"id", id}, {"name", name}, {"icon", "application-x-executable"}};
}

bool shellOpen(const QString &target)
{
    SHELLEXECUTEINFOW info{};
    info.cbSize = sizeof(info);
    info.fMask = SEE_MASK_FLAG_NO_UI;
    info.lpFile = reinterpret_cast<LPCWSTR>(target.utf16());
    info.nShow = SW_SHOWNORMAL;
    return ShellExecuteExW(&info);
}
}

QVariantList WindowsSearch::applications(const std::atomic_bool &cancel)
{
    QVariantList result;
    if (FAILED(CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED)))
        return result;
    const auto uninitialize = qScopeGuard([] { CoUninitialize(); });
    ComPtr<IShellItem> folder;
    ComPtr<IEnumShellItems> items;
    if (SUCCEEDED(SHCreateItemFromParsingName(L"shell:AppsFolder", nullptr, IID_PPV_ARGS(&folder)))
        && SUCCEEDED(folder->BindToHandler(nullptr, BHID_EnumItems, IID_PPV_ARGS(&items)))) {
        while (!cancel.load()) {
            ComPtr<IShellItem> item;
            if (items->Next(1, &item, nullptr) != S_OK)
                break;
            PWSTR value = nullptr;
            if (FAILED(item->GetDisplayName(SIGDN_PARENTRELATIVEPARSING, &value)))
                continue;
            const auto id = takeString(value);
            if (id.isEmpty() || FAILED(item->GetDisplayName(SIGDN_NORMALDISPLAY, &value)))
                continue;
            result.append(application(QStringLiteral("app:") + id, takeString(value)));
        }
    }
    for (const auto *programs : {&FOLDERID_Programs, &FOLDERID_CommonPrograms}) {
        PWSTR path = nullptr;
        if (cancel.load() || FAILED(SHGetKnownFolderPath(*programs, 0, nullptr, &path)))
            continue;
        QDirIterator entries(takeString(path), {QStringLiteral("*.lnk")}, QDir::Files, QDirIterator::Subdirectories);
        while (!cancel.load() && entries.hasNext()) {
            const QFileInfo file(entries.next());
            result.append(application(QStringLiteral("link:") + file.absoluteFilePath(), file.completeBaseName()));
        }
    }
    return result;
}

QStringList WindowsSearch::indexedFiles(const QString &name, const QStringList &roots, int limit,
                                        const std::atomic_bool &cancel)
{
    QStringList result;
    if (cancel.load() || FAILED(CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED)))
        return result;
    const auto uninitialize = qScopeGuard([] { CoUninitialize(); });
    QList<PIDLIST_ABSOLUTE> locations;
    const auto releaseLocations = qScopeGuard([&] {
        for (auto *location : locations)
            CoTaskMemFree(location);
    });
    for (const auto &root : roots) {
        const auto path = QDir::toNativeSeparators(root);
        PIDLIST_ABSOLUTE location = nullptr;
        if (SUCCEEDED(SHParseDisplayName(reinterpret_cast<PCWSTR>(path.utf16()), nullptr, &location, 0, nullptr)))
            locations.append(location);
    }
    if (locations.isEmpty())
        return result;
    QList<PCIDLIST_ABSOLUTE> scopes;
    for (const auto *location : locations)
        scopes.append(location);

    ComPtr<IShellItemArray> scope;
    ComPtr<IConditionFactory> conditions;
    ComPtr<ISearchFolderItemFactory> factory;
    if (FAILED(SHCreateShellItemArrayFromIDLists(static_cast<UINT>(scopes.size()), scopes.data(), &scope))
        || FAILED(CoCreateInstance(__uuidof(ConditionFactory), nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&conditions)))
        || FAILED(CoCreateInstance(__uuidof(SearchFolderItemFactory), nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&factory))))
        return result;
    PROPVARIANT value{};
    value.vt = VT_LPWSTR;
    auto needle = name.toStdWString();
    value.pwszVal = needle.data();
    ComPtr<ICondition> filter;
    ComPtr<IShellItem> folder;
    ComPtr<IEnumShellItems> items;
    if (FAILED(conditions->MakeLeaf(L"System.FileName", COP_VALUE_CONTAINS, nullptr, &value,
                                    nullptr, nullptr, nullptr, FALSE, &filter))
        || FAILED(factory->SetScope(scope.Get())) || FAILED(factory->SetCondition(filter.Get()))
        || FAILED(factory->GetShellItem(IID_PPV_ARGS(&folder)))
        || FAILED(folder->BindToHandler(nullptr, BHID_EnumItems, IID_PPV_ARGS(&items))))
        return result;
    QElapsedTimer deadline;
    deadline.start();
    while (!cancel.load() && result.size() < limit && deadline.elapsed() < 350) {
        ComPtr<IShellItem> item;
        if (items->Next(1, &item, nullptr) != S_OK)
            break;
        PWSTR path = nullptr;
        if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &path)))
            result.append(QDir::fromNativeSeparators(takeString(path)));
    }
    return result;
}

bool WindowsSearch::launch(const QString &id)
{
    if (id.startsWith(QStringLiteral("app:")))
        return shellOpen(QStringLiteral("shell:AppsFolder\\") + id.mid(4));
    if (id.startsWith(QStringLiteral("link:")))
        return shellOpen(QDir::toNativeSeparators(id.mid(5)));
    return false;
}

bool WindowsSearch::openSettings(const QString &page)
{
    static const QMap<QString, QString> pages{
        {"kcm_networkmanagement", "network-wifi"}, {"kcm_bluetooth", "bluetooth"},
        {"kcm_kscreen", "display"}, {"kcm_pulseaudio", "sound"}, {"kcm_powerdevilprofilesconfig", "powersleep"}
    };
    const auto target = pages.value(page);
    return !target.isEmpty() && shellOpen(QStringLiteral("ms-settings:") + target);
}
