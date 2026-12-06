#pragma once

#include <QObject>
#include <QVariantList>
#include <qqmlintegration.h>

class AudioSpectrum : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool active MEMBER m_active NOTIFY activeChanged)
    Q_PROPERTY(QString output MEMBER m_output NOTIFY outputChanged)
    Q_PROPERTY(QVariantList bands READ bands NOTIFY bandsChanged)
public:
    using QObject::QObject;
    QVariantList bands() const { return {}; }
Q_SIGNALS:
    void activeChanged();
    void outputChanged();
    void bandsChanged();
private:
    bool m_active = false;
    QString m_output;
};

class MprisSeeks : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    using QObject::QObject;
    Q_INVOKABLE void askPosition(const QString &, const QString &) {}
Q_SIGNALS:
    void seeked(const QString &identity, const QString &title, qlonglong position);
    void positionRead(const QString &identity, const QString &title, qlonglong position);
};
