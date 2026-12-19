#pragma once

#include <QFutureWatcher>
#include <QObject>
#include <QSettings>
#include <QTimer>
#include <QVariantMap>
#include <atomic>
#include <memory>

class SearchBackend : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantMap options READ options NOTIFY optionsChanged)
    Q_PROPERTY(QVariantList results READ results NOTIFY resultsChanged)
    Q_PROPERTY(QVariantList pinnedApps READ pinnedApps NOTIFY pinnedAppsChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)

public:
    explicit SearchBackend(const QString &path, QObject *parent = nullptr);
    ~SearchBackend() override;
    QVariantMap options() const { return m_options; }
    QVariantList results() const { return m_results; }
    QVariantList pinnedApps() const;
    Q_INVOKABLE QVariantList desktopApps(const QStringList &ids) const;
    bool busy() const { return m_busy; }

    Q_INVOKABLE void setOption(const QString &key, const QVariant &value);
    Q_INVOKABLE void reset();
    Q_INVOKABLE void clearHistory();
    Q_INVOKABLE void toggleFavorite(const QString &id);
    Q_INVOKABLE void moveFavorite(const QString &from, const QString &to);
    Q_INVOKABLE void query(const QString &text, const QString &category);
    Q_INVOKABLE void stop();
    Q_INVOKABLE void activate(const QVariantMap &result, const QString &action = {});
    Q_INVOKABLE void openSystemModule(const QString &module);
    static QString calculate(const QString &expression);
    static int relevance(const QString &needle, const QString &value, bool fuzzy);

Q_SIGNALS:
    void optionsChanged();
    void resultsChanged();
    void busyChanged();
    void pinnedAppsChanged();
    void launched();
    void failure(const QString &message);

private:
    struct Batch {
        QVariantList rows;
        QVariantList catalog;
        bool catalogLoaded = false;
    };
    void start();
    void finished();
    void setBusy(bool busy);
    void saveLists();
    void refresh();
    void setResults(QVariantList rows);

    QSettings m_settings;
    QVariantMap m_options;
    QStringList m_favorites;
    QStringList m_recent;
    QVariantList m_results;
    QVariantList m_catalog;
    QTimer m_timer;
    QFutureWatcher<Batch> m_worker;
    std::shared_ptr<std::atomic_bool> m_cancel;
    QString m_text;
    QString m_category;
    bool m_active = false;
    bool m_catalogLoaded = false;
    bool m_busy = false;
    bool m_pending = false;
};
