#include "NotificationService.h"
#include "Dispatch.h"
#include <QDateTime>
#include <QtConcurrent/QtConcurrentRun>
#include <QBuffer>
#include <winrt/Windows.Foundation.Metadata.h>
#include <shlobj.h>
#include <appmodel.h>
#include <QSet>
#include <QFutureWatcher>
#include <QImage>
#include <winrt/Windows.Storage.Streams.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.UI.Notifications.Management.h>
#include <winrt/Windows.UI.Notifications.h>
#include <winrt/Windows.ApplicationModel.h>
using namespace winrt::Windows::UI::Notifications;
using namespace winrt::Windows::UI::Notifications::Management;
using Access=UserNotificationListenerAccessStatus;
struct NotificationService::Native {
    winrt::clock::time_point since=winrt::clock::now();
    QSet<unsigned> received;
    bool available=false,verified=false;
    UserNotificationListener listener{nullptr};
    UserNotificationListener::NotificationChanged_revoker subscription;
    std::shared_ptr<Dispatch<NotificationService>> route;
};
static QString readLogo(winrt::Windows::Storage::Streams::RandomAccessStreamReference logo){
    try{
        winrt::init_apartment();
        struct Cleanup { ~Cleanup(){winrt::uninit_apartment();} } cleanup;
        auto input=logo.OpenReadAsync().get();
        if(input.Size()>2000000 || !input.Size()) return {};
        winrt::Windows::Storage::Streams::DataReader reader(input);
        QByteArray bytes(int(input.Size()),Qt::Uninitialized);
        if(reader.LoadAsync(bytes.size()).get()!=bytes.size()) return {};
        reader.ReadBytes(winrt::array_view<uint8_t>((uint8_t*)bytes.data(),(uint8_t*)bytes.data()+bytes.size()));
        auto image=QImage::fromData(bytes);
        if(image.isNull()) return {};
        QBuffer buffer; buffer.open(QIODevice::WriteOnly);
        image.scaled(48,48,Qt::KeepAspectRatio,Qt::SmoothTransformation).save(&buffer,"PNG");
        return "data:image/png;base64,"+QString::fromLatin1(buffer.data().toBase64());
    }catch(winrt::hresult_error const&){return {};}
}
NotificationService::NotificationService(EventManager &e):events(e),native(std::make_unique<Native>()){
    native->route=std::make_shared<Dispatch<NotificationService>>(this);
    reconcile.setInterval(3000);
    connect(&reconcile,&QTimer::timeout,this,&NotificationService::refresh);
    UINT32 length=0;
    bool packaged=GetCurrentPackageFullName(&length,nullptr)==ERROR_INSUFFICIENT_BUFFER;
    try{
        using winrt::Windows::Foundation::Metadata::ApiInformation;
        native->available=ApiInformation::IsTypePresent(L"Windows.UI.Notifications.Management.UserNotificationListener");
        if(!native->available){message="Windows notification API unavailable";return;}
        native->listener=UserNotificationListener::Current();
        auto access=native->listener.GetAccessStatus();
        qInfo("Notifications package=%d API=1 access=%d enabled=%d",packaged,int(access),settings.value("listen",false).toBool());
        message=access==Access::Allowed ? "Windows access granted. Enable listening to receive new alerts." :
            access==Access::Denied ? "Access denied in Windows notification permissions." : "Windows consent required";
        if(settings.value("listen",false).toBool()) subscribe();
    }catch(winrt::hresult_error const& e){
        qInfo("Notifications package=%d HRESULT=%08x",packaged,unsigned(e.code().value));
        message="Listener unavailable. Check package identity and notification capability.";
    }
}
NotificationService::~NotificationService(){native->route->close();}
void NotificationService::request(){
    if(!native->available || listening) return;
    auto token=++generation;
    try{
        native->listener=UserNotificationListener::Current();
        auto op=native->listener.RequestAccessAsync();
        op.Completed([s=native->route,token](auto const& op,auto){
            bool ok=true;
            try{op.GetResults();}catch(winrt::hresult_error const&){ok=false;}
            s->send([token,ok](NotificationService &n){
                if(n.generation!=token)return;
                if(ok)n.subscribe();
                else {n.message="Windows access request failed. Check package capabilities.";emit n.changed();}
            });
        });
    }catch(winrt::hresult_error const&){
        message="Access unavailable. Check Windows permissions and package identity.";
        emit changed();
    }
}
void NotificationService::subscribe(){
    try{
        if(native->listener.GetAccessStatus()!=Access::Allowed){
            message="Access not granted. Check Windows notification permissions and package capabilities.";
        }else{
            native->since=winrt::clock::now();
            native->received.clear();native->verified=false;
            bool eventsAvailable=true;
            try{
                native->subscription=native->listener.NotificationChanged(winrt::auto_revoke,[s=native->route](auto const&,UserNotificationChangedEventArgs const &a){
                    if(a.ChangeKind()!=UserNotificationChangedKind::Added) return;
                    unsigned id=a.UserNotificationId();
                    s->send([id](NotificationService &n){n.receive(id);});
                });
            }catch(winrt::hresult_error const&){eventsAvailable=false;}
            listening=true; settings.setValue("listen",true);
            message=eventsAvailable ? "Listening for new Windows notifications" : "Listening via Windows notification list";
            qInfo("Notifications subscribed events=%d",eventsAvailable);
            reconcile.start(eventsAvailable?15000:2500);
            refresh();
        }
    }catch(winrt::hresult_error const&){ message="Notification listener unavailable in this installation"; }
    emit changed();
}
void NotificationService::refresh(){
    if(!listening || fetching)return;
    try{
        if(native->listener.GetAccessStatus()!=Access::Allowed){
            disconnectListener();message="Windows notification permission revoked";emit changed();return;
        }
        fetching=true;
        auto op=native->listener.GetNotificationsAsync(NotificationKinds::Toast);
        op.Completed([s=native->route,token=generation,cutoff=native->since](auto const& op,auto){
            QList<unsigned> ids;
            bool ok=true;
            try{
                for(auto const& n:op.GetResults()) if(n.CreationTime()>=cutoff) ids.append(n.Id());
            }catch(winrt::hresult_error const&){ok=false;}
            s->send([ids,token,ok](NotificationService &n){
                if(token!=n.generation)return;
                n.fetching=false;
                if(!ok){n.message="Cannot read Windows notification list";emit n.changed();return;}
                if(!n.native->verified){qInfo("Notification list accessible");n.native->verified=true;}
                for(auto id:ids)n.receive(id);
            });
        });
    }catch(winrt::hresult_error const&){fetching=false;message="Cannot query Windows notifications";emit changed();}
}
void NotificationService::disconnectListener(){
    ++generation; fetching=false; reconcile.stop();
    native->subscription.revoke();
    listening=false; settings.setValue("listen",false);
    message="Windows notifications disabled"; events.clear("notification"); emit changed();
}
void NotificationService::receive(unsigned id){
    if(!listening || native->received.contains(id)) return;
    try{
        auto n=native->listener.GetNotification(id);
        if(!n || n.CreationTime()<native->since || winrt::clock::now()-n.CreationTime()>std::chrono::seconds(30)) return;
        if(native->received.size()>=512) native->received.clear();
        native->received.insert(id);
        auto name=QString::fromWCharArray(n.AppInfo().DisplayInfo().DisplayName().c_str());
        auto source=QString::fromWCharArray(n.AppInfo().AppUserModelId().c_str());
        if(name.isEmpty()) name=source;
        if(name.isEmpty() || excluded.contains(name,Qt::CaseInsensitive) || name=="TABLETKA") return;
        auto binding=n.Notification().Visual().GetBinding(KnownNotificationBindings::ToastGeneric());
        QStringList content;
        if(!hidden && binding)
            for(auto t:binding.GetTextElements()) content<<QString::fromWCharArray(t.Text().c_str()).simplified().left(160);
        QString sender=content.size()>1 ? content.takeFirst() : QString();
        auto text=((sender.isEmpty()?QString():sender+": ")+content.join(" ")).left(220);
        for(auto row:history)
            if(row.toMap().value("id").toUInt()==id) return;
        auto time=winrt::clock::to_time_t(n.CreationTime());
        history.prepend(QVariantMap{{"app",name},{"text",text},{"id",id},{"read",viewing},
            {"time",QDateTime::fromSecsSinceEpoch(time).toString("ddd HH:mm")}});
        if(history.size()>80) history.removeLast();
        try{
            auto logo=n.AppInfo().DisplayInfo().GetLogo({48,48});
            if(logo){
                auto task=new QFutureWatcher<QString>(this);
                connect(task,&QFutureWatcherBase::finished,this,[this,task,id]{
                    auto url=task->result(); task->deleteLater();
                    if(url.isEmpty()) return;
                    for(auto &entry:history){
                        auto row=entry.toMap();
                        if(row["id"].toUInt()!=id) continue;
                        row["icon"]=url;entry=row;emit changed();break;
                    }
                });
                task->setFuture(QtConcurrent::run(readLogo,logo));
            }
        }catch(winrt::hresult_error const&){}
        QUERY_USER_NOTIFICATION_STATE state{};
        bool quiet=SUCCEEDED(SHQueryUserNotificationState(&state)) && state!=QUNS_ACCEPTS_NOTIFICATIONS;
        qInfo("New Windows notification received, muted=%d",dnd || quiet);
        if(!dnd && !quiet) events.post("notification",name+(text.isEmpty()?QString():"   "+text),2,"bell",id);
        emit changed();
    }catch(winrt::hresult_error const&){
        message="Windows could not supply this notification";emit changed();
    }
}
QVariantList NotificationService::items() const {
    QVariantList list=history;
    std::stable_sort(list.begin(),list.end(),[](auto &a,auto &b){return a.toMap()["app"].toString()<b.toMap()["app"].toString();});
    return list;
}
QStringList NotificationService::apps() const {
    QStringList list=excluded;
    for(auto entry:history) list<<entry.toMap()["app"].toString();
    list.removeDuplicates();list.sort();return list;
}
int NotificationService::unread() const {
    return int(std::count_if(history.begin(),history.end(),[](auto &v){return !v.toMap()["read"].toBool();}));
}
void NotificationService::configure(bool privateMode,bool quiet,bool open){
    hidden=privateMode;dnd=quiet;viewing=open;
    if(hidden || dnd) events.clear("notification");
    for(auto &entry:history){
        auto row=entry.toMap();
        if(viewing) row["read"]=true;
        if(hidden) row["text"]="";
        entry=row;
    }
    emit changed();
}
void NotificationService::block(QString app){
    if(app.isEmpty()) return;
    if(!excluded.removeAll(app)) excluded.append(app);
    settings.setValue("excludedApps",excluded); events.clear("notification"); emit changed();
}
void NotificationService::clear(QString app){
    history.removeIf([&](auto &v){return app.isEmpty() || v.toMap()["app"].toString()==app;});
    events.clear("notification");emit changed();
}
