#pragma once
#include <QDateTime>
#include <QJsonDocument>
#include <QSettings>
#include <QTimer>
#include <QLocale>
#include <QUuid>

class Reminders : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList notes READ notes NOTIFY changed)
    Q_PROPERTY(QString nextLabel READ nextLabel NOTIFY changed)
    QSettings store;
    QVariantList rows=QJsonDocument::fromJson(store.value("calendar/notes").toByteArray()).toVariant().toList();
    QTimer alarm;
    QString upcoming;
    static QDateTime due(const QVariantMap &row){
        return QDateTime::fromString(row.value("next").toString(),"yyyy-MM-dd HH:mm");
    }
    void persist(){
        store.setValue("calendar/notes",QJsonDocument::fromVariant(rows).toJson(QJsonDocument::Compact));
        store.sync();
    }
public:
    Reminders(){
        alarm.setSingleShot(true);
        alarm.setTimerType(Qt::PreciseTimer);
        connect(&alarm,&QTimer::timeout,this,[this]{check(QDateTime::currentDateTime());});
        // Wait until the tray and event manager have connected before catching up.
        alarm.start(0);
    }
    QVariantList notes() const { return rows; }
    QString nextLabel() const { return upcoming; }
    Q_INVOKABLE QString save(QString id,QString date,QString text,QString time,int repeat){
        text=text.trimmed();
        if(text.isEmpty() || text.size()>300)return "Enter a note (1–300 characters).";
        auto day=QDate::fromString(date,Qt::ISODate);
        if(!day.isValid() || repeat<0 || repeat>2)return "Invalid date.";
        QString next;
        if(!time.isEmpty()){
            auto t=QTime::fromString(time,"HH:mm");
            QDateTime when(day,t);
            if(!t.isValid() || !when.isValid() || when.time()!=t)return "Use a valid local time (HH:mm).";
            auto now=QDateTime::currentDateTime();
            if(when<=now && !repeat)return "Choose a future alarm time.";
            if(when<=now){
                int step=repeat==1 ? 1 : 7;
                when=when.addDays(day.daysTo(now.date())/step*step);
                if(when<=now)when=when.addDays(step);
            }
            next=when.toString("yyyy-MM-dd HH:mm");
        }else repeat=0;
        if(id.isEmpty()) id=QUuid::createUuid().toString(QUuid::WithoutBraces);
        QVariantMap row{{"id",id},{"date",date},{"text",text},{"time",time},{"repeat",repeat},{"next",next}};
        rows.removeIf([&](const QVariant &v){return v.toMap().value("id")==id;});
        rows.prepend(row);
        persist();
        check(QDateTime::currentDateTime());
        return store.status()==QSettings::NoError ? QString() : "Could not save to disk.";
    }
    Q_INVOKABLE void remove(QString id){
        rows.removeIf([&](const QVariant &v){return v.toMap().value("id")==id;});
        persist();check(QDateTime::currentDateTime());
    }
    void check(QDateTime now){
        alarm.stop();
        QDateTime earliest;
        upcoming.clear();
        QStringList fired;
        for(auto &value:rows){
            auto row=value.toMap();
            auto at=due(row);
            if(!at.isValid())continue;
            if(at<=now){
                fired.append(at.toString("HH:mm")+"   "+row.value("text").toString());
                int repeat=row.value("repeat").toInt();
                if(repeat){
                    int step=repeat==1 ? 1 : 7;
                    at=at.addDays(at.date().daysTo(now.date())/step*step);
                    if(at<=now)at=at.addDays(step);
                }else at=QDateTime();
                row["next"]=at.toString("yyyy-MM-dd HH:mm");
                value=row;
            }
            if(at.isValid() && (!earliest.isValid() || at<earliest)){
                earliest=at;
                upcoming=QLocale(QLocale::English).toString(at,"d MMM, HH:mm")+"   "+row.value("text").toString();
            }
        }
        if(!fired.isEmpty())persist();
        if(earliest.isValid())alarm.start(int(qBound(qint64(1),now.msecsTo(earliest),qint64(86400000))));
        emit changed();
        for(const auto &item:fired)emit ringing(item);
    }
signals:
    void ringing(QString text);
    void changed();
};
