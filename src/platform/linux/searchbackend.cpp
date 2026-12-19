#include "searchbackend.h"

#include <KApplicationTrader>
#include <KConfigGroup>
#include <KDesktopFile>
#include <KIO/ApplicationLauncherJob>
#include <KService>
#include <KSycoca>
#include <QDesktopServices>
#include <QDirIterator>
#include <QElapsedTimer>
#include <QUrl>
#include <QFileInfo>
#include <QIcon>
#include <QRegularExpression>
#include <QProcess>
#include <QSet>
#include <QStandardPaths>
#include <QtConcurrentRun>
#include <algorithm>
#include <cmath>
#include <optional>

#ifdef TABLETKA_HAVE_BALOO
#include <Baloo/IndexerConfig>
#include <Baloo/Query>
#include <Baloo/ResultIterator>
#endif

namespace
{
const QVariantMap defaults{
    {"enabled", true}, {"apps", true}, {"files", true}, {"system", true}, {"calculator", true},
    {"favorites", true}, {"recent", true}, {"history", true}, {"fuzzy", true}, {"limit", 30}, {"delay", 150},
    {"hidden", false}, {"directories", QStringList{}}, {"closeOnLaunch", true}, {"recentLimit", 8},
    {"size", 1}, {"width", 680}, {"height", 470}, {"iconSize", 24}, {"columns", 3}, {"animation", 200}
};

struct NumberOption { const char *key; int low; int high; };
constexpr NumberOption numbers[] = {
    {"limit", 5, 100}, {"delay", 0, 1000}, {"recentLimit", 1, 30}, {"size", 0, 3},
    {"width", 340, 900}, {"height", 240, 720}, {"iconSize", 16, 48}, {"columns", 1, 5}, {"animation", 0, 800}
};

QVariant validated(const QString &key, const QVariant &value)
{
    for (const auto &option : numbers) {
        if (key == QLatin1String(option.key)) {
            bool ok;
            const int parsed = value.toInt(&ok);
            return ok ? QVariant(std::clamp(parsed, option.low, option.high)) : defaults.value(key);
        }
    }
    if (key == QStringLiteral("directories")) {
        QStringList directories;
        for (const auto &entry : value.toStringList()) {
            const QString trimmed = entry.trimmed();
            if (QDir::isAbsolutePath(trimmed))
                directories.append(QDir::cleanPath(trimmed));
        }
        directories.removeDuplicates();
        return directories.mid(0, 12);
    }
    return value.toBool();
}

QVariantMap row(const QString &kind, const QString &id, const QString &name,
               const QString &description, const QString &icon)
{
    return {{"kind", kind}, {"id", id}, {"name", name}, {"description", description}, {"icon", icon}};
}

QVariantList applications(const std::atomic_bool &cancel)
{
    const auto services = KApplicationTrader::query([](const KService::Ptr &service) {
        return service->isValid() && !service->noDisplay() && service->showInCurrentDesktop()
               && service->showOnCurrentPlatform();
    });
    QVariantList result;
    QSet<QString> seen;
    const auto desktops = qEnvironmentVariable("XDG_CURRENT_DESKTOP").split(':', Qt::SkipEmptyParts);
    const auto applicationRoots = QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation);
    for (const auto &service : services) {
        if (cancel.load())
            break;
        QString relativePath = service->entryPath();
        for (const auto &root : applicationRoots) {
            if (relativePath.startsWith(root + '/')) {
                relativePath = relativePath.mid(root.size() + 1);
                break;
            }
        }
        // KSycoca can retain a system service even when a higher-priority entry masks it.
        const auto preferred = QStandardPaths::locate(QStandardPaths::ApplicationsLocation, relativePath);
        const KDesktopFile desktop(preferred.isEmpty() ? service->entryPath() : preferred);
        const auto group = desktop.desktopGroup();
        const auto only = group.readXdgListEntry("OnlyShowIn");
        const auto excluded = group.readXdgListEntry("NotShowIn");
        const auto matchesDesktop = [&](const QStringList &names) {
            return std::any_of(desktops.cbegin(), desktops.cend(), [&](const QString &name) {
                return names.contains(name);
            });
        };
        if (!desktop.tryExec() || group.readEntry("Hidden", false) || group.readEntry("NoDisplay", false)
            || (!only.isEmpty() && !matchesDesktop(only)) || matchesDesktop(excluded))
            continue;
        const QString id = service->storageId();
        if (id.isEmpty() || seen.contains(id))
            continue;
        seen.insert(id);
        auto app = row("Apps", id, service->name(), service->comment(), service->icon());
        app.insert("keywords", service->keywords().join(' ') + ' ' + service->genericName());
        result.append(app);
    }
    std::sort(result.begin(), result.end(), [](const QVariant &a, const QVariant &b) {
        const auto first = a.toMap();
        const auto second = b.toMap();
        const int cmp = QString::compare(first.value("name").toString(), second.value("name").toString(), Qt::CaseInsensitive);
        return cmp == 0 ? first.value("id").toString() < second.value("id").toString() : cmp < 0;
    });
    return result;
}

const QVariantList actions{
    row("System", "kcm:kcm_networkmanagement", "Wi-Fi settings", "Network connections", "network-wireless"),
    row("System", "kcm:kcm_bluetooth", "Bluetooth settings", "Paired devices", "bluetooth"),
    row("System", "kcm:kcm_kscreen", "Display settings", "Monitors and scaling", "preferences-desktop-display"),
    row("System", "kcm:kcm_pulseaudio", "Audio settings", "Volume and sound devices", "audio-volume-high"),
    row("System", "kcm:kcm_powerdevilprofilesconfig", "Battery settings", "Power management", "battery"),
    row("System", "power", "Power profiles", "TABLETKA", "battery"),
    row("System", "dnd", "Do Not Disturb", "Toggle notifications", "notifications-disabled"),
    row("System", "clipboard", "Clipboard", "TABLETKA clipboard history", "edit-paste"),
    row("System", "calendar", "Calendar", "TABLETKA dashboard calendar", "view-calendar"),
    row("System", "timer", "Timer", "TABLETKA", "chronometer"),
    row("System", "notes", "Notes", "TABLETKA", "edit-note"),
    row("System", "hardware", "Hardware Control", "TABLETKA CTRL", "preferences-system"),
    row("System", "smart", "Smart Behavior", "TABLETKA", "preferences-system-windows-behavior"),
    row("System", "settings", "TABLETKA Settings", "", "configure"),
    row("System", "lock", "Lock screen", "", "system-lock-screen"),
    row("System", "sleep", "Sleep", "Confirmation required", "system-suspend"),
    row("System", "restart", "Restart", "Confirmation required", "system-reboot"),
    row("System", "shutdown", "Shutdown", "Confirmation required", "system-shutdown")
};

// The grammar contains only numeric literals, explicit operators and named functions.
class Calculator
{
public:
    explicit Calculator(QString text) : m_text(std::move(text)) {}
    std::optional<double> parse()
    {
        const double value = expression(0);
        space();
        if (!m_valid || m_at != m_text.size() || !std::isfinite(value))
            return {};
        return value;
    }

private:
    void space() { while (m_at < m_text.size() && m_text[m_at].isSpace()) ++m_at; }
    bool take(QChar ch)
    {
        space();
        if (m_at == m_text.size() || m_text[m_at] != ch)
            return false;
        ++m_at;
        return true;
    }
    double invalid() { m_valid = false; return 0; }

    double expression(int depth)
    {
        double value = product(depth);
        while (m_valid) {
            if (take('+')) value += product(depth);
            else if (take('-')) value -= product(depth);
            else break;
        }
        return value;
    }
    double product(int depth)
    {
        double value = unary(depth);
        while (m_valid) {
            if (take('*')) value *= unary(depth);
            else if (take('/')) value /= unary(depth);
            else break;
        }
        return value;
    }
    double unary(int depth)
    {
        if (depth > 32)
            return invalid();
        if (take('-')) return -unary(depth + 1);
        if (take('+')) return unary(depth + 1);
        const double value = atom(depth);
        return take('^') ? std::pow(value, unary(depth + 1)) : value;
    }
    double atom(int depth)
    {
        space();
        if (take('(')) {
            const double value = expression(depth + 1);
            return take(')') ? value : invalid();
        }
        if (QStringView(m_text).mid(m_at).startsWith(u"sqrt")) {
            m_at += 4;
            if (!take('(')) return invalid();
            const double value = expression(depth + 1);
            return take(')') ? std::sqrt(value) : invalid();
        }
        const qsizetype start = m_at;
        while (m_at < m_text.size() && (m_text[m_at].isDigit() || m_text[m_at] == '.'))
            ++m_at;
        bool ok;
        const double value = QStringView(m_text).mid(start, m_at - start).toDouble(&ok);
        return ok ? value : invalid();
    }

    QString m_text;
    qsizetype m_at = 0;
    bool m_valid = true;
};

void addFiles(QVariantList &rows, const QString &text, const QVariantMap &options, const std::atomic_bool &cancel)
{
    if (text.size() < 2)
        return;
    const auto roots = options.value("directories").toStringList();
    const bool includeHidden = options.value("hidden").toBool();
    const int limit = options.value("limit").toInt();
    QSet<QString> seen;
    const auto add = [&](const QString &path) {
        const QFileInfo file(path);
        if (!file.isAbsolute() || !file.exists() || !file.isReadable() || seen.contains(file.absoluteFilePath())
            || (!includeHidden && file.absoluteFilePath().contains(QStringLiteral("/.")))
            || !file.fileName().contains(text, Qt::CaseInsensitive))
            return;
        seen.insert(file.absoluteFilePath());
        auto result = row("Files", file.absoluteFilePath(), file.fileName(), file.absolutePath(),
                          file.isDir() ? "folder" : "text-x-generic");
        result.insert("score", SearchBackend::relevance(text, file.fileName(), false));
        rows.append(result);
    };

#ifdef TABLETKA_HAVE_BALOO
    if (!includeHidden && Baloo::IndexerConfig().fileIndexingEnabled()) {
        // Keep user text out of Baloo's query grammar. The final filename filter also handles extensions.
        static const QRegularExpression token(QStringLiteral("[\\p{L}\\p{N}]+"));
        const auto match = token.match(text);
        if (match.hasMatch()) {
            const QStringList scopes = roots.isEmpty() ? QStringList{QString{}} : roots;
            for (const auto &scope : scopes) {
                if (cancel.load() || seen.size() >= limit * 2)
                    return;
                Baloo::Query query;
                query.setSearchString(QStringLiteral("filename:") + match.captured() + '*');
                query.setLimit(static_cast<uint>(limit * 4));
                if (!scope.isEmpty())
                    query.setIncludeFolder(scope);
                auto it = query.exec();
                while (!cancel.load() && seen.size() < limit * 2 && it.next())
                    add(it.filePath());
            }
            if (!seen.isEmpty())
                return;
        }
    }
#endif

    QStringList fallback = roots;
    if (fallback.isEmpty()) {
        for (const auto folder : {QStandardPaths::DesktopLocation, QStandardPaths::DocumentsLocation,
                                  QStandardPaths::DownloadLocation}) {
            const QString path = QStandardPaths::writableLocation(folder);
            if (!path.isEmpty() && path != QDir::homePath())
                fallback.append(path);
        }
        fallback.removeDuplicates();
    }
    int budget = 6000;
    QElapsedTimer deadline;
    deadline.start();
    for (const auto &folder : fallback) {
        QDir::Filters filters = QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot | QDir::Readable;
        if (includeHidden)
            filters |= QDir::Hidden;
        QDirIterator entries(folder, filters, QDirIterator::Subdirectories);
        while (!cancel.load() && budget > 0 && deadline.elapsed() < 350 && seen.size() < limit * 2 && entries.hasNext()) {
            --budget;
            add(entries.next());
        }
    }
}
}

SearchBackend::SearchBackend(const QString &path, QObject *parent)
    : QObject(parent), m_settings(path, QSettings::IniFormat)
{
    m_settings.beginGroup("search");
    for (auto it = defaults.cbegin(); it != defaults.cend(); ++it)
        m_options.insert(it.key(), validated(it.key(), m_settings.value(it.key(), it.value())));
    m_favorites = m_settings.value("favoriteIds").toStringList();
    m_recent = m_options.value("history").toBool() ? m_settings.value("recentIds").toStringList() : QStringList{};
    m_timer.setSingleShot(true);
    connect(&m_timer, &QTimer::timeout, this, &SearchBackend::start);
    connect(&m_worker, &QFutureWatcher<Batch>::finished, this, &SearchBackend::finished);
    connect(KSycoca::self(), &KSycoca::databaseChanged, this, [this] {
        m_catalogLoaded = false;
        Q_EMIT pinnedAppsChanged();
        refresh();
    });
}

SearchBackend::~SearchBackend()
{
    stop();
    m_worker.waitForFinished();
}

void SearchBackend::setOption(const QString &key, const QVariant &value)
{
    if (!defaults.contains(key))
        return;
    const auto clean = validated(key, value);
    if (m_options.value(key) == clean)
        return;
    m_options.insert(key, clean);
    m_settings.setValue(key, clean);
    if (key == QLatin1String("history") && !clean.toBool())
        clearHistory();
    Q_EMIT optionsChanged();
    if (!m_options.value("enabled").toBool())
        stop();
    else
        refresh();
}

void SearchBackend::reset()
{
    for (auto it = defaults.cbegin(); it != defaults.cend(); ++it)
        m_settings.remove(it.key());
    m_options = defaults;
    Q_EMIT optionsChanged();
    refresh();
}

QVariantList SearchBackend::desktopApps(const QStringList &ids) const
{
    QVariantList apps;
    auto services = KService::List{};
    bool loadedServices = false;
    for (const auto &entry : ids) {
        const auto id = entry.section(u'\t', 0, 0);
        const auto windowClass = entry.section(u'\t', 1, 1);
        auto service = KService::serviceByStorageId(id);
        const auto desktopName = id.endsWith(QStringLiteral(".desktop")) ? id.chopped(8) : id;
        if (!service)
            service = KService::serviceByDesktopName(desktopName);
        if (!service && !windowClass.isEmpty())
            service = KService::serviceByDesktopName(windowClass);
        if (!service && !desktopName.isEmpty()) {
            if (!loadedServices) {
                services = KApplicationTrader::query([](const KService::Ptr &app) { return app->isApplication(); });
                loadedServices = true;
            }
            for (const auto &candidate : services) {
                const auto startupClass = candidate->property<QString>(QStringLiteral("StartupWMClass"));
                if (candidate->desktopEntryName().compare(desktopName, Qt::CaseInsensitive) == 0
                    || startupClass.compare(desktopName, Qt::CaseInsensitive) == 0
                    || (!windowClass.isEmpty() && (startupClass.compare(windowClass, Qt::CaseInsensitive) == 0
                        || candidate->desktopEntryName().compare(windowClass, Qt::CaseInsensitive) == 0))) {
                    service = candidate;
                    break;
                }
            }
        }
        if (!service && windowClass.isEmpty() && id.endsWith(QStringLiteral(".desktop")))
            continue;
        const bool application = service && service->isApplication();
        auto icon = application ? service->icon() : QString{};
        QString iconSource;
        if (QFileInfo(icon).isAbsolute()) {
            if (QFileInfo(icon).isReadable())
                iconSource = QUrl::fromLocalFile(icon).toString();
            icon.clear();
        }
        if (iconSource.isEmpty() && (icon.isEmpty() || QIcon::fromTheme(icon).isNull())) {
            for (const auto &name : {desktopName, desktopName.toLower(), windowClass, windowClass.toLower()}) {
                if (!name.isEmpty() && !QIcon::fromTheme(name).isNull()) {
                    icon = name;
                    break;
                }
            }
            if (icon.isEmpty() || QIcon::fromTheme(icon).isNull())
                icon = QStringLiteral("application-x-executable");
        }
        auto app = application ? row("Apps", service->storageId(), service->name(), service->comment(), icon)
                               : row("Window", id, id, {}, icon);
        app.insert(QStringLiteral("iconSource"), iconSource);
        app.insert(QStringLiteral("windowId"), id);
        apps.append(app);
    }
    return apps;
}

QVariantList SearchBackend::pinnedApps() const
{
    QVariantList pinned;
    for (const auto &entry : desktopApps(m_favorites)) {
        if (entry.toMap().value("kind").toString() == QLatin1String("Apps"))
            pinned.append(entry);
    }
    return pinned;
}

void SearchBackend::saveLists()
{
    m_settings.setValue("favoriteIds", m_favorites);
    m_settings.setValue("recentIds", m_recent);
    refresh();
}

void SearchBackend::clearHistory()
{
    m_recent.clear();
    saveLists();
}

void SearchBackend::toggleFavorite(const QString &id)
{
    if (id.isEmpty())
        return;
    if (!m_favorites.removeOne(id))
        m_favorites.append(id);
    saveLists();
    Q_EMIT pinnedAppsChanged();
}

void SearchBackend::moveFavorite(const QString &from, const QString &to)
{
    const auto source = m_favorites.indexOf(from);
    const auto target = m_favorites.indexOf(to);
    if (source < 0 || target < 0 || source == target)
        return;
    m_favorites.move(source, target);
    saveLists();
    Q_EMIT pinnedAppsChanged();
}

QString SearchBackend::calculate(const QString &expression)
{
    if (expression.size() > 256)
        return {};
    QString text = expression.trimmed().toLower();
    text.replace(u'×', u'*').replace(u'÷', u'/').replace(u'−', u'-').replace(u',', u'.');
    static const QRegularExpression percent(QStringLiteral("^(.+?)%\\s*(?:din\\b|of\\b)?\\s*(.+)$"));
    const auto match = percent.match(text);
    if (match.hasMatch())
        text = QStringLiteral("((%1)/100)*(%2)").arg(match.captured(1), match.captured(2));
    const auto value = Calculator(text).parse();
    return value ? QString::number(*value, 'g', 14) : QString{};
}

int SearchBackend::relevance(const QString &needle, const QString &value, bool fuzzy)
{
    const QString query = needle.toCaseFolded();
    const QString name = value.toCaseFolded();
    if (name == query) return 100;
    if (name.startsWith(query)) return 90;
    if (name.contains(query)) return 75;
    if (!fuzzy || query.size() < 3 || query.size() > 64 || name.size() > 110)
        return 0;
    const auto words = name.split(' ', Qt::SkipEmptyParts);
    for (const auto &word : words) {
        if (std::abs(word.size() - query.size()) > 1)
            continue;
        qsizetype i = 0, j = 0;
        while (i < query.size() && j < word.size() && query[i] == word[j]) {
            ++i;
            ++j;
        }
        const bool sameLength = query.size() == word.size();
        if (sameLength && i + 1 < query.size() && query[i] == word[j + 1]
            && query[i + 1] == word[j] && QStringView(query).mid(i + 2) == QStringView(word).mid(j + 2))
            return 65;
        if (query.size() >= word.size()) ++i;
        if (word.size() >= query.size()) ++j;
        if (QStringView(query).mid(i) == QStringView(word).mid(j))
            return 60;
    }
    qsizetype at = 0;
    for (const QChar ch : name) {
        if (ch == query[at] && ++at == query.size())
            return 40;
    }
    return 0;
}

void SearchBackend::query(const QString &text, const QString &category)
{
    if (!m_options.value("enabled").toBool())
        return;
    m_active = true;
    m_text = text.left(256).trimmed();
    m_category = category;
    refresh();
}

void SearchBackend::refresh()
{
    if (!m_active)
        return;
    if (m_cancel)
        m_cancel->store(true);
    m_pending = false;
    m_timer.start(m_options.value("delay").toInt());
    setBusy(true);
}

void SearchBackend::stop()
{
    m_active = false;
    m_pending = false;
    m_timer.stop();
    if (m_cancel)
        m_cancel->store(true);
    setResults({});
    setBusy(false);
}

void SearchBackend::setBusy(bool busy)
{
    if (m_busy == busy)
        return;
    m_busy = busy;
    Q_EMIT busyChanged();
}

void SearchBackend::setResults(QVariantList rows)
{
    if (m_results == rows)
        return;
    m_results = std::move(rows);
    Q_EMIT resultsChanged();
}

void SearchBackend::start()
{
    if (!m_active)
        return;
    if (m_cancel) {
        m_pending = true;
        return;
    }
    m_pending = false;
    m_cancel = std::make_shared<std::atomic_bool>(false);
    auto text = m_text;
    auto category = m_category;
    for (const auto &[prefix, group] : {std::pair{"app:", "Apps"}, {"file:", "Files"},
                                       {"settings:", "System"}, {"calc:", "Calculator"}}) {
        if (text.startsWith(QLatin1String(prefix), Qt::CaseInsensitive)) {
            category = QLatin1String(group);
            text = text.mid(qstrlen(prefix)).trimmed();
            break;
        }
    }
    const auto options = m_options;
    const auto favorites = m_favorites;
    const auto recent = m_recent;
    const auto cache = m_catalog;
    const bool loadCatalog = !m_catalogLoaded;
    const auto cancel = m_cancel;
    m_worker.setFuture(QtConcurrent::run([=] {
        Batch batch;
        const auto wants = [&](const char *option, const char *group) {
            return options.value(QLatin1String(option)).toBool()
                   && (category == QLatin1String("All") || category == QLatin1String(group));
        };
        auto &rows = batch.rows;
        if (wants("calculator", "Calculator") && !text.isEmpty()) {
            const QString value = calculate(text);
            if (!value.isEmpty())
                rows.append(row("Calculator", value, value, text, "accessories-calculator"));
        }
        const int limit = options.value("limit").toInt();
        const bool fuzzy = options.value("fuzzy").toBool();
        const auto match = [&](QVariantMap item, const QString &group, bool allowEmpty) {
            if (text.isEmpty() && !allowEmpty)
                return;
            const int score = text.isEmpty() ? 1 : std::max({
                relevance(text, item.value("name").toString(), fuzzy),
                relevance(text, item.value("description").toString(), false) * 2 / 3,
                relevance(text, item.value("keywords").toString(), false) * 2 / 3});
            if (score) {
                item.insert("score", score);
                item.insert("group", group);
                rows.append(item);
            }
        };
        if (wants("apps", "Apps") && !cancel->load()) {
            if (loadCatalog) {
                batch.catalog = applications(*cancel);
                batch.catalogLoaded = !cancel->load();
            }
            const auto &catalog = loadCatalog ? batch.catalog : cache;
            const auto grouped = [&](const QStringList &ids, const QString &group, int maximum) {
                for (const auto &id : ids.mid(0, maximum)) {
                    const auto found = std::find_if(catalog.begin(), catalog.end(), [&](const QVariant &entry) {
                        return entry.toMap().value("id") == id;
                    });
                    if (found != catalog.end()) {
                        auto app = found->toMap();
                        app.insert("group", group);
                        app.insert("favorite", favorites.contains(id));
                        rows.append(app);
                    }
                }
            };
            if (text.isEmpty()) {
                if (options.value("favorites").toBool()) grouped(favorites, "Favorites", limit);
                if (options.value("recent").toBool()) grouped(recent, "Recent", options.value("recentLimit").toInt());
            }
            for (const auto &entry : catalog) {
                if (cancel->load())
                    return batch;
                auto app = entry.toMap();
                const QString id = app.value("id").toString();
                if (text.isEmpty() && ((options.value("favorites").toBool() && favorites.contains(id))
                    || (options.value("recent").toBool() && recent.mid(0, options.value("recentLimit").toInt()).contains(id))))
                    continue;
                app.insert("favorite", favorites.contains(id));
                match(app, "Apps", category == QLatin1String("Apps"));
            }
        }
        if (wants("system", "System")) {
            for (const auto &action : actions)
                match(action.toMap(), "System", category == QLatin1String("System"));
        }
        if (wants("files", "Files") && !cancel->load())
            addFiles(rows, text, options, *cancel);
        if (!text.isEmpty()) {
            std::stable_sort(rows.begin(), rows.end(), [](const QVariant &a, const QVariant &b) {
                const auto first = a.toMap();
                const auto second = b.toMap();
                static const QStringList groups{"Calculator", "Apps", "Files", "System"};
                const int x = groups.indexOf(first.value("kind").toString());
                const int y = groups.indexOf(second.value("kind").toString());
                return x == y ? first.value("score").toInt() > second.value("score").toInt() : x < y;
            });
            // Keep each matching provider reachable even when one produces many matches.
            QSet<QString> groups;
            for (const auto &item : rows)
                groups.insert(item.toMap().value("kind").toString());
            int remaining = limit - groups.size();
            QVariantList limited;
            for (const auto &item : rows) {
                if (groups.remove(item.toMap().value("kind").toString()))
                    limited.append(item);
                else if (remaining > 0) {
                    --remaining;
                    limited.append(item);
                }
            }
            rows = std::move(limited);
        } else if (rows.size() > limit) {
            rows = rows.mid(0, limit);
        }
        return batch;
    }));
}

void SearchBackend::finished()
{
    const auto batch = m_worker.result();
    const bool cancelled = m_cancel->load();
    m_cancel.reset();
    if (!cancelled && m_active) {
        if (batch.catalogLoaded) {
            m_catalog = batch.catalog;
            m_catalogLoaded = true;
        }
        setResults(batch.rows);
        setBusy(false);
    }
    if (m_pending)
        start();
}

void SearchBackend::activate(const QVariantMap &result, const QString &action)
{
    const auto id = result.value("id").toString();
    const auto kind = result.value("kind").toString();
    if (kind == QLatin1String("Files")) {
        const QFileInfo file(id);
        if (!file.isAbsolute() || !file.isReadable()
            || !QDesktopServices::openUrl(QUrl::fromLocalFile(action == QLatin1String("parent") ? file.absolutePath() : id)))
            Q_EMIT failure(tr("The file or folder could not be opened."));
        return;
    }
    if (kind != QLatin1String("Apps") || id.isEmpty())
        return;
    const auto service = KService::serviceByStorageId(id);
    if (!service || !service->isApplication()) {
        Q_EMIT failure(tr("This application is no longer available."));
        return;
    }
    auto *job = new KIO::ApplicationLauncherJob(service);
    connect(job, &KJob::result, this, [this, id](KJob *finishedJob) {
        if (finishedJob->error()) {
            Q_EMIT failure(finishedJob->errorString());
            return;
        }
        if (m_options.value("history").toBool()) {
            m_recent.removeAll(id);
            m_recent.prepend(id);
            m_recent = m_recent.mid(0, 30);
            saveLists();
        }
        Q_EMIT launched();
    });
    job->start();
}


void SearchBackend::openSystemModule(const QString &module)
{
    const bool allowed = module == QLatin1String("kcm_keys")
        || std::any_of(actions.cbegin(), actions.cend(), [&](const QVariant &entry) {
            return entry.toMap().value("id").toString() == QStringLiteral("kcm:") + module;
        });
    const auto executable = QStandardPaths::findExecutable(QStringLiteral("kcmshell6"));
    if (!allowed || executable.isEmpty() || !QProcess::startDetached(executable, {module}))
        Q_EMIT failure(tr("The requested KDE settings module could not be opened."));
}
