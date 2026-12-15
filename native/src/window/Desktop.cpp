#include "Desktop.h"
#include <QCoreApplication>
#include <QTime>
#include <QSettings>
#include <QDir>
namespace {
const auto startupKey=QStringLiteral("HKEY_CURRENT_USER\\Software\\Microsoft\\Windows\\CurrentVersion\\Run");
QString startupCommand(){
    return QStringLiteral("\"%1\"").arg(QDir::toNativeSeparators(QCoreApplication::applicationFilePath()));
}
}
bool Desktop::autostart() const {
    QSettings startup(startupKey,QSettings::NativeFormat);
    return startup.value("TABLETKA").toString().compare(startupCommand(),Qt::CaseInsensitive)==0;
}
void Desktop::setAutostart(bool enabled){
    QSettings startup(startupKey,QSettings::NativeFormat);
    if(enabled) startup.setValue("TABLETKA",startupCommand());
    else if(autostart()) startup.remove("TABLETKA");
    startup.sync();
    emit startupChanged();
}
#include <QLocale>
QVariantMap Desktop::calendar(int offset) const {
    auto now=QDate::currentDate(),date=now.addMonths(offset);
    QDate first(date.year(),date.month(),1);
    QLocale en(QLocale::English);
    return {{"prefix",first.toString("yyyy-MM-")},{"shortDate",en.toString(now,"ddd d MMM")},{"month",en.toString(first,"MMMM yyyy")},{"date",en.toString(now,"ddd, d MMM yyyy")},
        {"today",offset==0?now.day():0},{"start",first.dayOfWeek()-1},{"days",first.daysInMonth()}};
}
QString Desktop::stamp(double seconds) const {
    int t=int(seconds);
    return QString("%1:%2").arg(t/60).arg(t%60,2,10,QChar('0'));
}
#include <windows.h>
#include <dwmapi.h>
#include <psapi.h>
QString Desktop::resources(){
    FILETIME a,b,k,u;
    PROCESS_MEMORY_COUNTERS_EX mem{};
    auto proc=GetCurrentProcess();
    if(!GetProcessTimes(proc,&a,&b,&k,&u) ||
       !GetProcessMemoryInfo(proc,reinterpret_cast<PROCESS_MEMORY_COUNTERS*>(&mem),sizeof(mem))) return "Unavailable";
    auto ticks=[](FILETIME t){return (quint64(t.dwHighDateTime)<<32)+t.dwLowDateTime;};
    auto cpu=ticks(k)+ticks(u),now=quint64(GetTickCount64());
    QString value=lastTick && now>lastTick ? QString::number(double(cpu-lastCpu)/(now-lastTick)/100/GetActiveProcessorCount(ALL_PROCESSOR_GROUPS),'f',2)+"%" : "...";
    lastCpu=cpu;lastTick=now;
    return QString("PID %1   |   v%2   |   CPU %3   |   WS %4 MiB   |   Private %5 MiB")
        .arg(GetCurrentProcessId()).arg(QCoreApplication::applicationVersion(),value)
        .arg(mem.WorkingSetSize>>20).arg(mem.PrivateUsage>>20);
}
QString Desktop::activity(bool settings,bool music,bool weather,bool character) const {
    static const char *names[]={"Compact Idle","Compact Animated","Audio Reactive","Weather Animated","Expanded","Settings Active","Hidden","Gaming","Deep Sleep","Recovery","Peek"};
    return QString::fromLatin1(names[int(policy.mode(settings,music,weather,character,deep))]);
}
void Desktop::scheduleAmbient(int ms){
    if(ms<=0) ambient.stop();
    else if(!ambient.isActive() || ms!=ambient.interval()) ambient.start(ms);
}
#include <QCursor>
#include <QPainterPath>
void Desktop::position(QWindow *w,QWindow *anchor){
    auto s=anchor ? anchor->screen() : nullptr;
    if(!w || !s) return;
    auto bounds=s->availableGeometry().adjusted(8,8,-8,-8);
    w->resize(w->size().boundedTo(bounds.size()));
    w->setPosition(bounds.center()-QPoint(w->width()/2,w->height()/2));
}
QVariantMap Desktop::power() const {
    SYSTEM_POWER_STATUS s{};
    bool ok=GetSystemPowerStatus(&s);
    QString left="—",state="Unavailable";
    if(ok){
        if(s.BatteryLifeTime!=DWORD(-1)) left=QString("%1 h %2 min").arg(s.BatteryLifeTime/3600).arg((s.BatteryLifeTime/60)%60);
        if(s.BatteryFlag!=255 && (s.BatteryFlag&128)) state="No battery";
        else if(s.BatteryFlag!=255 && (s.BatteryFlag&8)) state="Charging";
        else if(s.ACLineStatus==1) state=s.BatteryLifePercent==100?"Fully charged":"Plugged in";
        else if(s.ACLineStatus==0) state="On battery";
    }
    return {{"percent",battery()},{"state",state},{"left",left},{"ac",!ok || s.ACLineStatus==255?"N/A":s.ACLineStatus?"Connected":"Disconnected"},{"saver",ok && s.SystemStatusFlag==1}};
}
int Desktop::battery() const {
    SYSTEM_POWER_STATUS status{};
    if(!GetSystemPowerStatus(&status) || status.BatteryLifePercent>100 || (status.BatteryFlag&128)) return -1;
    return status.BatteryLifePercent;
}
void Desktop::place(QWindow *w,QRect bounds,double r,bool split){
    if(!w || bounds.isEmpty()) return;
    if(w->geometry()!=bounds) w->setGeometry(bounds);
    const int width=bounds.width(),height=bounds.height();
    QPainterPath path;
    // A native region is binary and Qt rescales it after integer rounding.
    // Keep this coarse hit mask away from the antialiased visual boundary.
    // Leave the entire framebuffer available along the straight edges.
    r=std::max(0.,r-6.);
    double span=split?(width-16)/3.:width;
    for(int i=0;i<(split?3:1);++i)
        path.addRoundedRect(QRectF(i*(span+8),0,span,height),r,r);
    auto mask=QRegion(path.toFillPolygon().toPolygon());
    if(w->mask()!=mask) w->setMask(mask);
}
bool Desktop::underPointer(QWindow *window) const {
    if(!window) return false;
    auto injected=window->property("testPoint");
    auto point=window->mapFromGlobal(injected.isValid()?injected.toPoint():QCursor::pos());
    return QRect(QPoint(),window->size()).contains(point) && (window->mask().isEmpty() || window->mask().contains(point));
}
bool Desktop::pressed() const { return GetAsyncKeyState(VK_LBUTTON)&0x8000; }
void Desktop::configureComposition(QWindow *window){
    if(!window) return;
    auto hwnd=reinterpret_cast<HWND>(window->winId());
    const COLORREF border=DWMWA_COLOR_NONE;
    DwmSetWindowAttribute(hwnd,DWMWA_BORDER_COLOR,&border,sizeof(border));
    auto corners=DWMWCP_DONOTROUND;
    DwmSetWindowAttribute(hwnd,DWMWA_WINDOW_CORNER_PREFERENCE,&corners,sizeof(corners));
    // System backdrops fill the HWND, including pixels outside the Quick surface.
    // Keep the swap chain's per-pixel alpha as the only background.
    DWM_SYSTEMBACKDROP_TYPE type=DWMSBT_NONE;
    DwmSetWindowAttribute(hwnd,DWMWA_SYSTEMBACKDROP_TYPE,&type,sizeof(type));
    
}
static Desktop *instance=nullptr;
static void CALLBACK eventHook(HWINEVENTHOOK,DWORD event,HWND win,LONG obj,LONG,DWORD,DWORD){
    if(instance && (event==EVENT_SYSTEM_FOREGROUND ||
        (obj==OBJID_WINDOW && win==GetForegroundWindow())))
        QMetaObject::invokeMethod(instance,"refresh",Qt::QueuedConnection);
}
#include <QQuickWindow>
#include <QFileInfo>
#include <QGuiApplication>

void Desktop::browsers(QStringList names){
    extraBrowsers=names;
    if(instance) refresh();
}

void Desktop::inspectWindow(WId handle){
    HWND w=reinterpret_cast<HWND>(handle);
    DWORD pid=0;
    GetWindowThreadProcessId(w,&pid);
    if(!w || !pid) return; // transient activation gap
    if(pid==GetCurrentProcessId()){
        // Keep the underlying application while interacting with the tool.
        if(GetWindowLongPtrW(w,GWL_EXSTYLE)&WS_EX_TOOLWINDOW) return;
        game=false;
        if(!info.isEmpty()){info.clear();emit foregroundChanged();}
        return;
    }
    wchar_t cls[64]={};
    GetClassNameW(w,cls,64);
    QVariantMap next;
    game=false;
    MONITORINFOEXW monitor{};
    monitor.cbSize=sizeof(monitor);
    RECT r{};
    if(w!=GetShellWindow() && w!=GetDesktopWindow() && !IsIconic(w)
       && wcscmp(cls,L"WorkerW") && wcscmp(cls,L"Progman")
       && GetMonitorInfoW(MonitorFromWindow(w,MONITOR_DEFAULTTONEAREST),&monitor)
       && GetWindowRect(w,&r)){
        QString exe;
        if(HANDLE process=OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION,FALSE,pid)){
            wchar_t path[32768];
            DWORD n=std::size(path);
            if(QueryFullProcessImageNameW(process,0,path,&n))
                exe=QFileInfo(QString::fromWCharArray(path,n)).fileName().toLower();
            CloseHandle(process);
        }
        static const QStringList builtins={"chrome.exe","msedge.exe","firefox.exe","opera.exe",
            "opera_gx.exe","operagx.exe","brave.exe","vivaldi.exe","browser.exe","yandex.exe",
            "chromium.exe","zen.exe","zen-browser.exe"};
        bool browser=builtins.contains(exe)||extraBrowsers.contains(exe,Qt::CaseInsensitive);
        const auto &s=monitor.rcMonitor;
        bool maximized=IsZoomed(w);
        bool full=r.left<=s.left && r.top<=s.top && r.right>=s.right && r.bottom>=s.bottom
            && !(maximized && (GetWindowLongPtrW(w,GWL_STYLE)&WS_CAPTION));
        game=full && !browser;
        DwmGetWindowAttribute(w,DWMWA_EXTENDED_FRAME_BOUNDS,&r,sizeof(r));
        QString device=QString::fromWCharArray(monitor.szDevice);
        for(auto screen:QGuiApplication::screens()){
            if(screen->name()!=device && screen->geometry().topLeft()!=QPoint(s.left,s.top)) continue;
            const double scale=screen->devicePixelRatio();
            QRect area(screen->geometry().x()+qRound((r.left-s.left)/scale),
                       screen->geometry().y()+qRound((r.top-s.top)/scale),
                       qRound((r.right-r.left)/scale),qRound((r.bottom-r.top)/scale));
            next={{"exe",exe},{"browser",browser},{"maximized",maximized},{"fullscreen",full},
                  {"monitor",screen->name()},{"area",area},{"id",quintptr(w)}};
            break;
        }
    }
    if(next!=info){info=next;emit foregroundChanged();}
}

void Desktop::presentation(bool peek,bool concealed){
    if(policy.peek==peek && policy.concealed==concealed) return;
    policy.peek=peek;
    policy.concealed=concealed;
    emit changed();
}

bool Desktop::pointerIn(QRect bounds) const { return bounds.contains(QCursor::pos()); }

void Desktop::passInput(QWindow *window,bool enabled){
    if(window) window->setFlag(Qt::WindowTransparentForInput,enabled);
}

void Desktop::silhouette(QWindow *window){
    auto view=qobject_cast<QQuickWindow*>(window);
    if(!view || !view->isVisible()) return;
    auto image=view->grabWindow().scaled(view->size()).convertToFormat(QImage::Format_ARGB32);
    QRegion region;
    for(int y=0;y<image.height();++y){
        for(int x=0;x<image.width();++x)
            if(qAlpha(image.pixel(x,y))>18) region+=QRect(x,y,1,1);
    }
    if(!region.isEmpty()) view->setMask(region);
}

void Desktop::restoreKey(int index){
    if(instance!=this) return;
    if(registered) UnregisterHotKey(nullptr,1);
    const char key="TIB"[qBound(0,index,2)];
    registered=RegisterHotKey(nullptr,1,MOD_CONTROL|MOD_ALT|MOD_NOREPEAT,key);
    emit shortcutChanged();
}

void Desktop::restore(){
    hidden=false;
    refresh();
    emit restored();
}
Desktop::Desktop(bool test){
    connect(&ambient,&QTimer::timeout,this,&Desktop::pulse);
    sleepDelay.setSingleShot(true);
    connect(&sleepDelay,&QTimer::timeout,this,[this]{if(suspended()){deep=true;emit changed();}});
    minute.setSingleShot(true);
    minute.setTimerType(Qt::PreciseTimer);
    connect(&minute,&QTimer::timeout,this,&Desktop::refresh);
    if(test) return;
    instance=this;
    restoreKey(0);
    QCoreApplication::instance()->installNativeEventFilter(this);
    auto hook=[](DWORD e){return SetWinEventHook(e,e,nullptr,eventHook,0,0,WINEVENT_OUTOFCONTEXT | (e==EVENT_OBJECT_LOCATIONCHANGE ? WINEVENT_SKIPOWNPROCESS : 0));};
    foreground=hook(EVENT_SYSTEM_FOREGROUND);
    resize=hook(EVENT_OBJECT_LOCATIONCHANGE);
    if(!foreground || !resize){
        connect(&fallback,&QTimer::timeout,this,&Desktop::refresh);
        fallback.start(750);
    }
    refresh();
}
Desktop::~Desktop(){
    instance=nullptr;
    if(registered) UnregisterHotKey(nullptr,1);
    if(foreground) UnhookWinEvent(static_cast<HWINEVENTHOOK>(foreground));
    if(resize) UnhookWinEvent(static_cast<HWINEVENTHOOK>(resize));
}
bool Desktop::nativeEventFilter(const QByteArray&,void* msg,qintptr*){
    auto m=static_cast<MSG*>(msg);
    if(m->message==WM_TIMECHANGE || (m->message==WM_POWERBROADCAST && m->wParam==PBT_APMRESUMEAUTOMATIC))
        QTimer::singleShot(0,this,[this]{refresh();emit clockReset();});
    if(m->message!=WM_HOTKEY || m->wParam!=1) return false;
    restore();
    emit preferences();
    return true;
}
void Desktop::toggle(){hidden=!hidden; refresh();}
void Desktop::configure(bool expanded,int profile){
    active=expanded;
    policy.profile=Profile(qBound(0,profile,3));
    refresh();
}
void Desktop::refresh(){
    if(instance) inspectWindow(WId(GetForegroundWindow()));
    policy.update(hidden,game,active);
    if(suspended()){
        minute.stop();ambient.stop();
        if(!deep && !sleepDelay.isActive()) sleepDelay.start(1500);
    }else{
        sleepDelay.stop();deep=false;
        minute.start(60000-QTime::currentTime().msecsSinceStartOfDay()%60000);
    }
    if(policy.state==State::Recovery) QTimer::singleShot(200,this,&Desktop::refresh);
    emit changed();
}
QString Desktop::clock() const {return QTime::currentTime().toString("HH:mm");}
QString Desktop::status() const {
    if(!suspended() && policy.concealed) return "Hidden";
    if(!suspended() && policy.peek) return "Peek";
    static const char *names[]={"Active","Idle","Hidden","Gaming / Deep Sleep","Recovery"};
    return QString::fromLatin1(names[int(policy.state)]);
}









