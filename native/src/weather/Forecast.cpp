#include "Forecast.h"
#include <QDate>
#include <QLocale>
#include <cmath>

namespace {
QString kind(int code,double temperature,bool day,double wind=0){
    if(code>=95) return "Storm";
    if(code>=85 || (code>=71 && code<=77)) return "Snow";
    if(code>=51) return "Rain";
    if(code>=45) return "Fog";
    if(wind>35) return "Wind";
    if(code>=2) return "Cloudy";
    if(!day) return "Clear night";
    return temperature<0 ? "Frost" : "Clear";
}
bool number(QVariant v){
    bool ok=false;
    const auto d=v.toDouble(&ok);
    return ok && !v.isNull() && std::isfinite(d);
}
QString unit(QVariant value,QString suffix,int precision=0){
    if(!number(value)) return "—";
    return (precision ? QString::number(value.toDouble(),'f',precision) : QString::number(qRound(value.toDouble())))+suffix;
}
QVariant field(const QVariantMap &map,const QString &key,int i){
    return map.value(key).toList().value(i);
}
}
QVariantMap Forecast::parse(const QVariantMap &response,QString name){
    auto current=response.value("current").toMap();
    auto daily=response.value("daily").toMap();
    auto hourly=response.value("hourly").toMap();
    for(auto key:{"temperature_2m","apparent_temperature","weather_code","is_day"})
        if(!number(current.value(key))) return {};
    QString now=current.value("time").toString();
    if(now.size()<16) return {};
    auto temp=current["temperature_2m"];
    QVariantMap data={{"code",current["weather_code"]},{"celsius",temp},{"day",current["is_day"].toBool()},
        {"windSpeed",current["wind_speed_10m"]},{"name",name},{"temp",unit(temp,"°")},
        {"kind",kind(current["weather_code"].toInt(),temp.toDouble(),current["is_day"].toBool(),current["wind_speed_10m"].toDouble())},
        {"feels",qRound(current["apparent_temperature"].toDouble())},
        {"humidity",unit(current["relative_humidity_2m"],"%")},
        {"wind",unit(current["wind_speed_10m"]," km/h")},
        {"rain",unit(current["rain"]," mm",1)},{"snow",unit(current["snowfall"]," cm",1)},
        {"observed",now.mid(11,5)},{"date",now.left(10)},{"chance","—"},
        {"low","—"},{"high","—"},{"sunrise","—"},{"sunset","—"}};
    QVariantList hours,days;
    // Local dates from Open-Meteo. Pre-dawn hours belong to the preceding night.
    QMap<QDate,double> warmest,coldest;
    const auto times=hourly.value("time").toList();
    const auto temps=hourly.value("temperature_2m").toList();
    const auto daylight=hourly.value("is_day").toList();
    data["periods"]=true;
    for(int i=0;i<times.size();++i){
        auto iso=times[i].toString();
        auto date=QDate::fromString(iso.left(10),Qt::ISODate);
        if(!date.isValid() || !number(temps.value(i)) || !number(daylight.value(i)))continue;
        double value=temps[i].toDouble();
        if(daylight[i].toBool()) warmest[date]=qMax(value,warmest.value(date,value));
        else{
            if(iso.mid(11,5)<"12:00") date=date.addDays(-1);
            coldest[date]=qMin(value,coldest.value(date,value));
        }
    }
    for(int i=0;i<hourly.value("time").toList().size() && hours.size()<8;i++){
        auto time=field(hourly,"time",i).toString();
        auto chance=unit(field(hourly,"precipitation_probability",i),"%");
        if(time.left(13)==now.left(13)) data["chance"]=chance;
        if(time<=now) continue;
        auto t=field(hourly,"temperature_2m",i),code=field(hourly,"weather_code",i);
        if(!number(t) || !number(code)) continue;
        hours.append(QVariantMap{{"time",time.mid(11,5)},{"day",field(hourly,"is_day",i)},{"temp",unit(t,"°")},{"chance",chance},
            {"kind",kind(code.toInt(),t.toDouble(),field(hourly,"is_day",i).toBool())}});
    }
    double minimum=1000,maximum=-1000;
    for(int i=0;i<7;i++){
        const auto date=QDate::fromString(field(daily,"time",i).toString(),Qt::ISODate);
        auto lo=field(daily,"temperature_2m_min",i),hi=field(daily,"temperature_2m_max",i);
        auto code=field(daily,"weather_code",i);
        if(!date.isValid() || !number(lo) || !number(hi) || !number(code)) continue;
        if(date.toString(Qt::ISODate)==now.left(10)){
            data["low"]=qRound(lo.toDouble()); data["high"]=qRound(hi.toDouble());
            for(auto key:{"sunrise","sunset"}){
                auto time=field(daily,key,i).toString();
                if(time.size()>=16) data[key]=time.mid(11,5);
            }
        }
        minimum=qMin(minimum,lo.toDouble()); maximum=qMax(maximum,hi.toDouble());
        days.append(QVariantMap{{"date",QLocale(QLocale::English).toString(date,"ddd d MMM")},
          {"kind",kind(code.toInt(),hi.toDouble(),true)},{"chance",unit(field(daily,"precipitation_probability_max",i),"%")},
          {"dayHigh",warmest.contains(date)?unit(warmest.value(date),"°"):QString("—")},
          {"nightLow",coldest.contains(date)?unit(coldest.value(date),"°"):QString("—")},
          {"low",qRound(lo.toDouble())},{"high",qRound(hi.toDouble())}});
    }
    data["minimum"]=days.isEmpty()?0:qFloor(minimum);
    data["range"]=qMax(1,qCeil(maximum)-qFloor(minimum));
    data["days"]=days; data["hours"]=hours;
    return data;
}
