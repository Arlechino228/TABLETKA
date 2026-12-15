#include "../../src/app/Reminders.h"
#include <QCoreApplication>
#include <QTemporaryDir>
int main(int argc,char **argv){
    QCoreApplication app(argc,argv);
    app.setOrganizationName("CalendarTest");
    QTemporaryDir dir;
    if(!dir.isValid())return 10;
    QSettings::setDefaultFormat(QSettings::IniFormat);
    QSettings::setPath(QSettings::IniFormat,QSettings::UserScope,dir.path());
    if(app.arguments().contains("--live")){
        Reminders r;
        auto at=QDateTime::currentDateTime().addSecs(62);
        if(!r.save("",at.date().toString(Qt::ISODate),"live",at.time().toString("HH:mm"),0).isEmpty())return 11;
        QObject::connect(&r,&Reminders::ringing,&app,[&](QString msg){
            auto now=QDateTime::currentDateTime();
            qInfo("Calendar timer fired at %s",qPrintable(now.toString("HH:mm:ss.zzz")));
            app.exit(msg.endsWith("live") && now.toString("yyyy-MM-dd HH:mm")==at.toString("yyyy-MM-dd HH:mm") ? 0 : 12);
        });
        QTimer::singleShot(68000,&app,[&]{app.exit(13);});
        return app.exec();
    }
    auto day=QDate::currentDate().addDays(1);
    auto date=day.toString(Qt::ISODate);
    {
        Reminders r;
        if(r.save("",date,"","12:00",0).isEmpty() || r.save("",date,"bad","26:16",0).isEmpty())return 1;
        if(!r.save("",date,"one","09:00",0).isEmpty() || !r.save("",date,"daily","09:30",1).isEmpty() ||
           !r.save("",date,"weekly","10:00",2).isEmpty() || !r.save("",date,"note","",0).isEmpty())return 2;
    }
    Reminders r;
    if(r.notes().size()!=4)return 3;
    int hits=0;
    QObject::connect(&r,&Reminders::ringing,[&]{++hits;});
    r.check(QDateTime(day,QTime(8,59)));
    if(hits || !r.nextLabel().endsWith("one"))return 4;
    r.check(QDateTime(day,QTime(10,0)));
    r.check(QDateTime(day,QTime(10,1)));
    if(hits!=3)return 5;
    r.check(QDateTime(day.addDays(3),QTime(12,0)));
    if(hits!=4)return 6;
    r.check(QDateTime(day.addDays(7),QTime(12,0)));
    if(hits!=6)return 7;
    r.remove(r.notes().first().toMap()["id"].toString());
    return r.notes().size()==3?0:8;
}
