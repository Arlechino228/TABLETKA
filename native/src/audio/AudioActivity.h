#pragma once
#include <QStringList>
#include <QFileInfo>

enum class Activity { Silence, SystemSound, Notification, Communication, Unknown, Music, Video };
struct PlaybackHint {
    QString source;
    bool playing=false, video=false;
    QStringList include,exclude;
    Activity classify(QString exe,bool system,bool audible) const {
        if(!audible) return Activity::Silence;
        if(system) return Activity::SystemSound;
        exe=exe.toLower();
        if(exe.isEmpty() || exclude.contains(exe)) return Activity::Unknown;
        if(exe=="telegram.exe" || exe=="shellexperiencehost.exe") return Activity::Notification;
        if(include.contains(exe)) return Activity::Music;
        if(exe.startsWith("discord") || exe=="teams.exe" || exe=="ms-teams.exe" ||
           exe=="zoom.exe" || exe=="whatsapp.exe" || exe=="skype.exe") return Activity::Communication;
        const auto stem=QFileInfo(exe).completeBaseName();
        const bool browser=exe=="chrome.exe" || exe=="msedge.exe" || exe=="firefox.exe" || exe=="brave.exe";
        bool match=stem.size()>=3 && source.contains(stem,Qt::CaseInsensitive);
        if(exe=="chrome.exe") match|=source.contains("GoogleChrome",Qt::CaseInsensitive);
        if(exe=="msedge.exe") match|=source.contains("MicrosoftEdge",Qt::CaseInsensitive);
        if(exe=="music.ui.exe") match|=source.contains("ZuneMusic",Qt::CaseInsensitive);
        if(match) return playing ? (video || browser ? Activity::Video : Activity::Music) : Activity::Silence;
        if(exe=="vlc.exe" || exe=="mpv.exe") return Activity::Video;
        if(exe=="spotify.exe" || exe=="wmplayer.exe" || exe=="music.ui.exe" ||
           exe=="foobar2000.exe" || exe=="aimp.exe") return Activity::Music;
        return Activity::Unknown;
    }
};
