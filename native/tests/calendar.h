#pragma once
#include "interaction.h"
#include "../src/app/Reminders.h"
inline void seedWeather(){
    QSettings prefs;
    prefs.setValue("city",QVariantMap{{"name","Suceava"}});
    QVariantList days,hours;
    for(int i=0;i<7;i++)days.append(QVariantMap{
        {"date",QLocale(QLocale::English).toString(QDate::currentDate().addDays(i),"ddd d MMM")},
        {"kind",QStringList{"Cloudy","Rain","Snow","Clear","Fog","Frost","Wind"}[i]},
        {"chance",QString::number(i*5)+"%"},{"dayHigh",QString::number(i+1)+"°"},{"nightLow",QString::number(i-5)+"°"}});
    for(int i=0;i<8;i++)hours.append(QVariantMap{{"time",QString::number(12+i)+":00"},{"kind",i<5?"Clear":"Clear night"},
        {"temp",QString::number(2-i)+"°"},{"chance","0%"},{"day",i<5}});
    prefs.setValue("forecastV2",QVariantMap{{"days",days},{"hours",hours},{"temp","-2°"},{"day",true},
        {"kind","Cloudy"},{"feels",-7},{"high",1},{"low",-5},{"wind","11 km/h"},{"humidity","82%"},
        {"sunrise","07:56"},{"sunset","16:23"},{"chance","0%"},{"observed","10:15"}});
}
inline void testCalendar(QQuickWindow *window,Reminders &reminders){
    window->setProperty("expanded",true);
    auto timer=new QTimer(window);
    QObject::connect(timer,&QTimer::timeout,window,[window,&reminders,i=0]() mutable{
        auto click=[&](QString name){return clickButton(window,name);};
        auto shot=[&](QString name){window->grabWindow().save(QCoreApplication::applicationDirPath()+"/"+name+".png");};
        switch(i++){
        case 0:if(!click("calendarToday"))return QCoreApplication::exit(131);break;
        case 1:if(!window->property("calendarEditing").toBool())return QCoreApplication::exit(132);break;
        case 2:{
            auto note=visibleItem(window->contentItem(),"noteText");
            if(!note || !click("alarmSwitch"))return QCoreApplication::exit(133);
            note->setProperty("text","Check the train schedule");
            if(!click("frequency1"))return QCoreApplication::exit(134);
            break;
        }
        case 3:shot("calendar-edit");if(!click("saveNote"))return QCoreApplication::exit(135);break;
        case 4:{
            auto row=reminders.notes().value(0).toMap();
            if(row["repeat"].toInt()!=1 || row["time"]!="09:00" || row["date"]!=QDate::currentDate().toString(Qt::ISODate))
                return QCoreApplication::exit(136);
            shot("calendar-saved");
            if(!click("savedNote"))return QCoreApplication::exit(137);
            break;
        }
        case 5:if(!click("saveNote") || reminders.notes().size()!=1 || !click("nav-weather"))return QCoreApplication::exit(138);break;
        case 6:shot("weather-periods");QCoreApplication::exit(window->property("section").toInt()==7?0:139);break;
        }
    });
    timer->start(850);
}
