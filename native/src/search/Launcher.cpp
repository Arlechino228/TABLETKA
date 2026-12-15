#include "Launcher.h"
#include <QtConcurrent/QtConcurrentRun>
#include <QDirIterator>
#include <QStandardPaths>
#include <QDesktopServices>
#include <QRegularExpression>
#include <QUrl>
#include <cmath>

static QVariantMap item(QString name,QString url,int group){
    return {{"name",name},{"url",url},{"group",group}};
}
static QVariantList collect(){
    QVariantList list;
    auto scan=[&](QString root,QStringList filters,int group){
        if(root.isEmpty() || !QDir(root).exists()) return;
        QDirIterator it(root,filters,QDir::Files,group==1?QDirIterator::Subdirectories:QDirIterator::NoIteratorFlags);
        while(it.hasNext() && list.size()<2500){
            it.next();
            auto file=it.fileInfo();
            list.append(item(group==1?file.completeBaseName():file.fileName(),QUrl::fromLocalFile(file.absoluteFilePath()).toString(),group));
        }
    };
    for(auto dir:QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation)) scan(dir,{"*.lnk"},1);
    for(auto type:{QStandardPaths::DesktopLocation,QStandardPaths::DocumentsLocation,QStandardPaths::DownloadLocation})
        scan(QStandardPaths::writableLocation(type),{"*.pdf","*.txt","*.xlsx","*.docx","*.png","*.jpg","*.pptx","*.md","*.csv"},2);
    return list;
}
Launcher::Launcher(){
    catalog={item("Wi-Fi","ms-settings:network-wifi",3),item("Bluetooth","ms-settings:bluetooth",3),
        item("Battery & power","ms-settings:powersleep",3),item("Sound","ms-settings:sound",3),
        item("Location permissions","ms-settings:privacy-location",3),item("Display","ms-settings:display",3)};
    connect(&scan,&QFutureWatcherBase::finished,this,[this]{catalog+=scan.result();filter();});
}
void Launcher::search(QString text,int category,bool test){
    if(!started && !test){started=true; scan.setFuture(QtConcurrent::run(collect));}
    query=text.trimmed(); group=category;
    filter();
}
void Launcher::filter(){
    filtered.clear();
    if(group==0 || group==4){
        static const QRegularExpression math(R"(^(-?\d+(?:[.,]\d+)?)\s*([-+*/])\s*(-?\d+(?:[.,]\d+)?)$)");
        auto m=math.match(query);
        if(m.hasMatch()){
            double a=m.captured(1).replace(',','.').toDouble(),b=m.captured(3).replace(',','.').toDouble();
            auto op=m.captured(2);
            double result=op=="+"?a+b:op=="-"?a-b:op=="*"?a*b:a/b;
            filtered.append(item(std::isfinite(result)?"= "+QString::number(result,'g',14):"Undefined","",4));
        }
    }
    QVariantList matches,last;
    for(auto entry:catalog){
        auto row=entry.toMap();
        if(group && row["group"].toInt()!=group) continue;
        if(!row["name"].toString().contains(query,Qt::CaseInsensitive)) continue;
        auto url=row["url"].toString();
        row["pinned"]=pins.contains(url);
        row["recent"]=recent.contains(url);
        if(pins.contains(url)) filtered.append(row);
        else if(recent.contains(url)) last.append(row);
        else if(matches.size()<120) matches.append(row);
    }
    filtered+=last; filtered+=matches;
    emit changed();
}
bool Launcher::open(int index){
    auto url=filtered.value(index).toMap().value("url").toString();
    if(url.isEmpty() || !QDesktopServices::openUrl(QUrl(url))) return false;
    recent.removeAll(url); recent.prepend(url);
    while(recent.size()>6) recent.removeLast();
    store.setValue("recent",recent);
    return true;
}
void Launcher::pin(int index){
    auto url=filtered.value(index).toMap().value("url").toString();
    if(url.isEmpty()) return;
    if(!pins.removeAll(url)) pins.prepend(url);
    store.setValue("favorites",pins);
    filter();
}
