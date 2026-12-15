#include "LyricsService.h"
#include <QRegularExpression>
#include <QStandardPaths>
#include <QCryptographicHash>
#include <QSaveFile>
#include <QDir>
#include <QFile>
#include <QNetworkReply>
#include <QJsonDocument>
#include <QUrlQuery>
void LyricsService::suspend(){
    if(pending) pending->abort();
    key.clear();
}
void LyricsService::lookup(QString title,QString artist){
    QUrl url(qEnvironmentVariable("TABLETKA_SUBSONIC_URL"));
    auto token=qEnvironmentVariable("TABLETKA_SUBSONIC_API_KEY");
    if(url.scheme()!="https" || url.host().isEmpty() || token.isEmpty() || artist.isEmpty()) return;
    url.setPath(url.path()+"/rest/getLyrics.view");
    QUrlQuery q;
    q.addQueryItem("apiKey",QUrl::toPercentEncoding(token));
    q.addQueryItem("title",QUrl::toPercentEncoding(title));
    q.addQueryItem("artist",QUrl::toPercentEncoding(artist));
    q.addQueryItem("f","json");
    q.addQueryItem("v","1.16.1");
    q.addQueryItem("c","TABLETKA");
    url.setQuery(q);
    QNetworkRequest req(url);
    req.setTransferTimeout(10000);
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute,QNetworkRequest::ManualRedirectPolicy);
    notice="Checking your music library…";
    auto reply=network.get(req);
    pending=reply;
    connect(reply,&QNetworkReply::finished,this,[this,reply,title,artist]{
        pending=nullptr;
        reply->deleteLater();
        if(reply->error()==QNetworkReply::OperationCanceledError) return;
        notice="Lyrics unavailable";
        if(!reply->error() && reply->bytesAvailable()<1048576){
            auto record=QJsonDocument::fromJson(reply->readAll()).toVariant().toMap()
                .value("subsonic-response").toMap().value("lyrics").toMap();
            auto content=record.value("value").toString();
            if(!content.isEmpty() && !record.value("title",title).toString().compare(title,Qt::CaseInsensitive)
                && !record.value("artist",artist).toString().compare(artist,Qt::CaseInsensitive)){
                parse(content);
                if(!text.isEmpty()){
                    notice.clear();
                    QSaveFile file(path);
                    auto bytes=content.toUtf8();
                    if(!file.open(QIODevice::WriteOnly) || file.write(bytes)!=bytes.size() || !file.commit())
                        notice="Cannot cache lyrics";
                }
            }
        }
        emit changed();
    });
}
void LyricsService::parse(QString content){
    static const QRegularExpression stamp(R"(\[(\d{1,4}):([0-5]\d)(?:[.:](\d{1,3}))?\])");
    static const QRegularExpression offset(R"(\[offset:([+-]?\d+)\])");
    int shift=offset.match(content).captured(1).toInt();
    QMap<qint64,QString> sorted;
    text.clear(); times.clear();
    for(auto raw:content.split('\n')){
        auto matches=stamp.globalMatch(raw);
        auto clean=QString(raw).remove(stamp).trimmed();
        if(!matches.hasNext() && !clean.startsWith('[') && !clean.isEmpty()) text<<clean;
        while(matches.hasNext()){
            auto m=matches.next();
            auto ms=(m.captured(1).toLongLong()*60+m.captured(2).toInt())*1000+
                m.captured(3).leftJustified(3,'0').toInt()-shift;
            sorted.insert(ms,clean);
        }
    }
    if(!sorted.isEmpty()){times=sorted.keys(); text=sorted.values();}
}
int LyricsService::line(double s) const {
    return int(std::upper_bound(times.begin(),times.end(),qint64(s*1000))-times.begin())-1;
}
bool LyricsService::read(QString file){
    QFile input(file);
    if(!input.open(QIODevice::ReadOnly) || input.size()>1024*1024) return false;
    auto bytes=input.readAll();
    parse(QString::fromUtf8(bytes));
    if(text.isEmpty()) return false;
    if(file!=path){
        QSaveFile cache(path);
        if(!cache.open(QIODevice::WriteOnly) || cache.write(bytes)!=bytes.size() || !cache.commit())
            notice="Cannot cache lyrics";
    }
    return true;
}
void LyricsService::track(QString title,QString artist){
    auto id=artist.trimmed().toCaseFolded()+"\n"+title.trimmed().toCaseFolded();
    if(key==id) return;
    suspend(); key=id; text.clear(); times.clear(); path.clear(); notice.clear();
    if(!title.isEmpty()){
        auto folder=QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation)+"/lyrics/";
        QDir().mkpath(folder);
        path=folder+QCryptographicHash::hash(id.toUtf8(),QCryptographicHash::Sha256).toHex()+".lrc";
        auto local=QStandardPaths::writableLocation(QStandardPaths::MusicLocation)+"/"+artist+" - "+title;
        if(!read(path) && !(artist+title).contains(QRegularExpression(R"([\\/:])"))){
            if(!read(local+".lrc")) read(local+".txt");
        }
    }
    if(text.isEmpty()){ notice="No lyrics available"; if(!title.isEmpty()) lookup(title,artist); }
    emit changed();
}
void LyricsService::load(QUrl url){
    if(pending) pending->abort();
    notice.clear();
    if(path.isEmpty() || !url.isLocalFile() || !read(url.toLocalFile())) notice="Cannot import lyrics";
    emit changed();
}
