#pragma once
#include <QObject>
#include <QWindow>
#include <QPointer>
#include <QUrl>
#include <QPointF>
#include <QTimer>
class CharacterManager:public QObject {
    Q_OBJECT
    Q_PROPERTY(QStringList names READ names CONSTANT)
    Q_PROPERTY(QUrl gif READ gif NOTIFY changed)
    Q_PROPERTY(QPointF gaze READ gaze NOTIFY changed)
    Q_PROPERTY(bool idle READ idle NOTIFY changed)
    QPointer<QWindow> anchor;
    QPoint last;
    int still=0;
    QTimer sample;
    QPointF direction;
    bool sleeping=false,follow=false;
    QUrl source;
public:
    CharacterManager();
    QStringList names() const;
    Q_INVOKABLE QString component(int index) const;
    Q_INVOKABLE bool importGif(QUrl url);
    Q_INVOKABLE void observe(bool enabled,bool eyes,QWindow *window);
    QUrl gif() const {return source;}
    QPointF gaze() const {return direction;}
    bool idle() const {return sleeping;}
signals:
    void changed();
};
