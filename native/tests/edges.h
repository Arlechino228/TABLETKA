#pragma once
#include "interaction.h"
#include <QDateTime>
#include <QSGRendererInterface>
#include <QFile>
#include <QDir>

// Inspect the actual swap-chain image AND the native region. A window grab
// alone cannot reveal pixels removed by SetWindowRgn during composition.
inline bool closedEdge(QQuickWindow *window,const QImage &shot,bool compact){
    if(shot.isNull() || !shot.hasAlphaChannel() || !nativeCorners(window)) return false;
    auto image=shot.convertToFormat(QImage::Format_ARGB32_Premultiplied);
    int w=image.width(),h=image.height();
    auto region=CreateRectRgn(0,0,0,0);
    GetWindowRgn(reinterpret_cast<HWND>(window->winId()),region);
    bool valid=true;
    for(int x=0;x<w && valid;++x){
        int first=h,last=-1;
        for(int y=0;y<h;++y){
            auto a=qAlpha(image.pixel(x,y));
            if(a>12 && !PtInRegion(region,x,y)){valid=false;break;}
            if(a>80){first=std::min(first,y);last=y;}
            if(compact && (x==0 || x==w-1 || y==0 || y==h-1) && a>2) valid=false;
        }
        if(x>=3 && x<w-3 && first>=last) valid=false;
        for(int y=first+1;y<last;++y)
            if(qAlpha(image.pixel(x,y))<64){valid=false;break;}
        if(!valid) qInfo("Invalid coverage at x=%d first=%d last=%d size=%dx%d",x,first,last,w,h);
    }
    DeleteObject(region);
    return valid;
}

inline void testEdges(QQuickWindow *window){
    auto timer=new QTimer(window);
    auto dir=QCoreApplication::applicationDirPath()+"/edge-"+QString::number(window->devicePixelRatio());
    QDir().mkpath(dir);
    QObject::connect(timer,&QTimer::timeout,window,[window,dir,frame=0]() mutable {
        auto check=[&](bool compact,QString label){
            auto shot=window->grabWindow();
            bool valid=closedEdge(window,shot,compact);
            if(!valid || !label.isEmpty()){
                if(!valid) label="failure-"+QString::number(frame);
                shot.save(dir+"/"+label+".png");
                if(compact){
                    auto crop=shot.copy(0,0,shot.width()/5,shot.height());
                    crop.scaled(crop.size()*8,Qt::IgnoreAspectRatio,Qt::FastTransformation).save(dir+"/"+label+"-8x.png");
                }
            }
            return valid;
        };
        if(!frame){
            if(window->rendererInterface()->graphicsApi()!=QSGRendererInterface::Direct3D11)
                return QCoreApplication::exit(111);
            if(!visibleItem(window->contentItem(),"winter")) return QCoreApplication::exit(112);
        }
        constexpr int sequence[]={0,1,2,4,4,4,4,4,5,6,12,12,8,8,0,0,0};
        constexpr int steps=std::size(sequence);
        if(frame>0 && frame<=steps*7){
            int style=(frame-1)/steps,step=(frame-1)%steps;
            QString name=QString("style-%1-mode-%2").arg(style).arg(sequence[step]);
            if(!check(true,step && sequence[step-1]==sequence[step]?QString():name))
                return QCoreApplication::exit(113);
        }
        if(frame<steps*7){
            QMetaObject::invokeMethod(window,"edgeCase",Q_ARG(QVariant,QVariant(frame/steps)),
                                      Q_ARG(QVariant,QVariant(sequence[frame%steps])));
        }else if(frame==steps*7) window->setProperty("expanded",true);
        else {
            if(!check(false,{})) return QCoreApplication::exit(114);
            if(frame==steps*7+6) window->setProperty("expanded",false);
            if(frame>=steps*7+12) return QCoreApplication::exit(window->property("reveal").toDouble()==0?0:115);
        }
        ++frame;
    });
    timer->start(110);
}
// Optional integration check. Play a local audio file on the default render
// endpoint during the check. No test tones or synthetic spectrum are injected.
inline void testPlaybackEdges(QQuickWindow *window){
    auto timer=new QTimer(window);
    auto dir=QCoreApplication::applicationDirPath();
    auto started=QDateTime::currentMSecsSinceEpoch();
    QObject::connect(timer,&QTimer::timeout,window,[window,dir,started,frames=0]() mutable {
        if(visibleItem(window->contentItem(),"wave")){
            auto shot=window->grabWindow();
            if(++frames==5 || frames==1) shot.save(dir+"/playback-edge.png");
            if(!closedEdge(window,shot,true)) return QCoreApplication::exit(116);
        }
        if(QDateTime::currentMSecsSinceEpoch()-started>7500){
            qInfo("WASAPI edge frames checked: %d",frames);
            QCoreApplication::exit(frames>=5 ? 0 : 117);
        }
    });
    timer->start(33);
}
