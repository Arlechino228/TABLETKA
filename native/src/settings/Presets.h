#pragma once
#include <QObject>
#include <QSettings>
#include <QVariantMap>

class Presets : public QObject {
    Q_OBJECT
    Q_PROPERTY(QStringList names READ names NOTIFY changed)
    QSettings store;
    QVariantMap items=store.value("appearancePresets").toMap();
    void persist(){
        store.setValue("appearancePresets",items);
        emit changed();
    }
public:
    QStringList names() const { return items.keys(); }
    Q_INVOKABLE void save(QString name,QObject *prefs){
        name=name.trimmed();
        if(!prefs || name.isEmpty() || items.contains(name)) return;
        QVariantMap snapshot;
        for(auto key:{"style","light","accent","custom","alpha","rounding","outline"})
            snapshot.insert(key,prefs->property(key));
        items.insert(name,snapshot);
        persist();
    }
    Q_INVOKABLE void apply(QString name,QObject *prefs){
        if(!prefs) return;
        const auto snapshot=items.value(name).toMap();
        for(auto it=snapshot.begin();it!=snapshot.end();++it)
            prefs->setProperty(it.key().toUtf8().constData(),it.value());
    }
    Q_INVOKABLE void rename(QString oldName,QString name){
        name=name.trimmed();
        if(!items.contains(oldName) || items.contains(name) || name.isEmpty()) return;
        items.insert(name,items.take(oldName));
        persist();
    }
    Q_INVOKABLE void remove(QString name){
        if(items.remove(name)) persist();
    }
signals:
    void changed();
};
