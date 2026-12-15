#include "../../src/weather/Forecast.h"
#include <QJsonDocument>
#include <QCoreApplication>
#include <QSslSocket>
int main(int argc,char **argv){
    QCoreApplication app(argc,argv);
    if(QSslSocket::availableBackends().contains("schannel"))
        QSslSocket::setActiveBackend("schannel");
    if(!QSslSocket::supportsSsl()) return 6;
    auto data=QJsonDocument::fromJson(R"({
        "current":{"time":"2026-12-14T23:15","temperature_2m":-2.6,"apparent_temperature":-4,"weather_code":71,"is_day":0},
        "hourly":{"time":["2026-12-14T23:00","2026-12-15T00:00"],"temperature_2m":[-2.6,0],"weather_code":[71,0],"is_day":[0,0],"precipitation_probability":[55,null]},
        "daily":{"time":["2026-12-14"],"temperature_2m_min":[-4],"temperature_2m_max":[1],"weather_code":[71]}
    })").toVariant().toMap();
    auto w=Forecast::parse(data,"Test");
    if(w["temp"]!="-3°" || w["kind"]!="Snow" || w["chance"]!="55%" || w["humidity"]!="—") return 1;
    auto h=w["hours"].toList().value(0).toMap();
    if(h["time"]!="00:00" || h["temp"]!="0°" || h["chance"]!="—" || h["kind"]!="Clear night") return 2;
    if(w["range"]!=5 || w["days"].toList().size()!=1) return 3;
    if(!Forecast::parse({},"").isEmpty()) return 4;
    if(w["code"]!=71 || w["day"].toBool() || w["celsius"].toDouble()!=-2.6) return 7;
    for(int code:{45,51,61,65,80,85,95}){
        auto current=data["current"].toMap();
        current["weather_code"]=code;
        current["wind_speed_10m"]=42;
        data["current"]=current;
        auto fx=Forecast::parse(data,"Test");
        if(fx["code"]!=code || fx["windSpeed"]!=42 ||
           fx["kind"]!=(code==45?"Fog":code==95?"Storm":code==85?"Snow":"Rain")) return 8;
    }
    data["hourly"]=QVariantMap{
        {"time",QVariantList{"2026-12-14T03:00","2026-12-14T09:00","2026-12-14T16:00","2026-12-14T22:00","2026-12-15T05:00","2026-12-15T10:00"}},
        {"is_day",QVariantList{0,1,1,0,0,1}},{"temperature_2m",QVariantList{-12,1,4,0,-3,8}}};
    auto day=Forecast::parse(data,"Test")["days"].toList().first().toMap();
    if(day["dayHigh"]!="4°" || day["nightLow"]!="-3°") return 9;
    data.remove("daily");
    if(Forecast::parse(data,"Test")["temp"]!="-3°") return 5;
}
