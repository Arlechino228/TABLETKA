#include "WeatherService.h"
#include "Forecast.h"
#include <QNetworkReply>
#include <QJsonDocument>
#include <QUrlQuery>
#include <QDateTime>
#include <QtConcurrent/QtConcurrentRun>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Devices.Geolocation.h>

bool WeatherService::confirmed() const {
    auto age=QDateTime::currentSecsSinceEpoch()-cache.value("time").toLongLong();
    return !paused && (useGps || !city.isEmpty()) && cache.contains("code") &&
           cache.value("name").toString()==location() && age>=0 && age<3600;
}
WeatherService::WeatherService(){
    validity.setSingleShot(true);
    validity.setTimerType(Qt::PreciseTimer);
    connect(&validity,&QTimer::timeout,this,&WeatherService::changed);
    timer.setSingleShot(true);
    connect(&timer,&QTimer::timeout,this,[this]{update();});
    timer.setTimerType(Qt::PreciseTimer);
    connect(&gps,&QFutureWatcherBase::finished,this,[this]{
        if(paused || !useGps){emit changed(); return;}
        auto place=gps.result();
        if(place.isEmpty()) return fail("Location unavailable. Check Windows permissions or choose a city.");
        city=place;
        lastFix=QDateTime::currentSecsSinceEpoch();
        update();
    });
    if(!useGps && city.isEmpty()) message="Choose a city in Settings › Widgets";
}
void WeatherService::locate(){
    if(paused || gps.isRunning()) return;
    message="Waiting for Windows location…";
    gps.setFuture(QtConcurrent::run([]()->QVariantMap{
        using namespace winrt::Windows::Devices::Geolocation;
        try{
            winrt::init_apartment();
            struct Cleanup {~Cleanup(){winrt::uninit_apartment();}} cleanup;
            Geolocator locator;
            auto p=locator.GetGeopositionAsync(std::chrono::minutes(10),std::chrono::seconds(15)).get().Coordinate().Point().Position();
            return {{"name","Current location"},{"latitude",qRound(p.Latitude*100)/100.0},{"longitude",qRound(p.Longitude*100)/100.0}};
        }catch(winrt::hresult_error const&){return {};}
    }));
    emit changed();
}
void WeatherService::cancel(){
    timer.stop();
    if(auto old=std::exchange(request,nullptr)) old->abort();
}
void WeatherService::setAutomatic(bool enabled){
    if(enabled==useGps) return;
    cancel();
    useGps=enabled; lastFix=0;
    store.setValue("autoWeather",useGps);
    city=enabled?QVariantMap{}:store.value("city").toMap();
    results.clear(); cache.clear(); store.remove("forecastV2");
    message.clear(); emit changed();
    update();
}
void WeatherService::suspend(bool pause){
    if(paused==pause) return;
    paused=pause;
    if(pause){cancel(); validity.stop();} else update();
    emit changed();
}
void WeatherService::select(QVariantMap place){
    if(!place.contains("latitude") || !place.contains("longitude")) return;
    cancel();
    useGps=false;
    store.setValue("autoWeather",false);
    city=place; store.setValue("city",city);
    results.clear(); cache.clear(); store.remove("forecastV2");
    emit changed();
    update();
}
void WeatherService::search(QString name){
    if(paused || useGps || name.trimmed().isEmpty()) return;
    results.clear();
    QUrl url("https://geocoding-api.open-meteo.com/v1/search");
    QUrlQuery q;
    q.addQueryItem("name",QUrl::toPercentEncoding(name.trimmed()));
    q.addQueryItem("count","5");
    url.setQuery(q);
    fetch(url,true);
}
void WeatherService::refresh(){
    if(paused || busy()) return;
    lastFix=0;
    update(true);
}
void WeatherService::update(bool force){
    if(paused) return;
    auto now=QDateTime::currentSecsSinceEpoch();
    auto remaining=cache.value("time").toLongLong()+1800-now;
    if(remaining>-1800 && remaining<=1800) validity.start(int((remaining+1800)*1000));
    if(!force && (cache.contains("periods") || !cache.contains("days")) && cache.contains("code") && cache.value("name")==location() && remaining>0 && remaining<=1800){
        timer.start(int(remaining*1000)); message.clear(); emit changed(); return;
    }
    if(useGps && (city.isEmpty() || now-lastFix>=1500)) return locate();
    if(city.isEmpty()){message="Choose a city in Settings › Widgets"; emit changed(); return;}
    QUrl url("https://api.open-meteo.com/v1/forecast");
    QUrlQuery q;
    for(auto key:{"latitude","longitude"}) q.addQueryItem(key,city.value(key).toString());
    q.addQueryItem("current","temperature_2m,apparent_temperature,weather_code,is_day,wind_speed_10m,relative_humidity_2m,rain,snowfall");
    q.addQueryItem("daily","temperature_2m_min,temperature_2m_max,weather_code,precipitation_probability_max,sunrise,sunset");
    q.addQueryItem("timezone","auto");
    q.addQueryItem("forecast_days","8");
    q.addQueryItem("hourly","temperature_2m,weather_code,is_day,precipitation_probability");
    url.setQuery(q);
    fetch(url,false);
}
void WeatherService::fail(QString reason){
    message=reason;
    if(!cache.isEmpty()) message+=" · cached "+cache.value("date").toString()+" "+cache.value("observed").toString();
    if(!paused && (useGps || !city.isEmpty())) timer.start(600000);
    emit changed();
}
void WeatherService::fetch(QUrl url,bool search){
    cancel();
    message=search?"Searching…":"Updating…";
    QNetworkRequest req(url);
    req.setTransferTimeout(15000);
    auto reply=net.get(req);
    request=reply;
    emit changed();
    connect(reply,&QNetworkReply::finished,this,[this,reply,search]{
        reply->deleteLater();
        if(reply!=request) return;
        request=nullptr;
        if(paused) return;
        if(reply->error()) return fail(reply->errorString());
        auto map=QJsonDocument::fromJson(reply->readAll()).toVariant().toMap();
        if(search){
            results=map.value("results").toList();
            message=results.isEmpty()?"No matches":"Select a city";
            if(!city.isEmpty()) timer.start(60000);
        }else{
            auto data=Forecast::parse(map,location());
            if(data.isEmpty()) return fail("Current temperature unavailable");
            cache=data;
            cache["time"]=QDateTime::currentSecsSinceEpoch();
            store.setValue("forecastV2",cache);
            validity.start(3600000);
            message.clear(); timer.start(1800000);
        }
        emit changed();
    });
}
