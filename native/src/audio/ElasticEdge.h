#pragma once
#include <QQuickItem>
#include <QQuickWindow>
#include <QSGGeometryNode>
#include <QSGVertexColorMaterial>
#include <array>
#include <numbers>
#include <cmath>

// Clockwise perimeter with shared indices, including the last-to-first seam.
// Distances and coverage ramps are calculated in physical pixels.
class ElasticEdge : public QQuickItem {
    Q_OBJECT
    Q_PROPERTY(QVariantList frame WRITE setFrame READ frame)
    QVariantList data;
    static constexpr int arc=32, span=192, row=2*arc+span+1, count=row*2;
    static constexpr int layers=4;
    static QSGGeometryNode *createMesh(){
        auto node=new QSGGeometryNode;
        auto g=new QSGGeometry(QSGGeometry::defaultAttributes_ColoredPoint2D(),
            count*layers,6*(count*(layers-1)+row-1));
        g->setDrawingMode(QSGGeometry::DrawTriangles);
        node->setGeometry(g);
        node->setMaterial(new QSGVertexColorMaterial);
        node->setFlag(QSGNode::OwnsGeometry);
        node->setFlag(QSGNode::OwnsMaterial);
        auto dst=g->indexDataAsUShort();
        auto quad=[&](int a,int b,int c,int d){
            *dst++=a; *dst++=b; *dst++=c;
            *dst++=a; *dst++=c; *dst++=d;
        };
        for(int i=0;i<count;++i){
            int next=(i+1)%count;
            for(int j=0;j<layers-1;++j){
                int a=i*layers+j,b=next*layers+j;
                quad(a,b,b+1,a+1);
            }
        }
        // Pair corresponding points of the inner boundary. A triangle fan
        // would cross the concave parts of the waveform.
        for(int i=0;i<row-1;++i){
            int a=(i+1)*layers-1,b=(count-i)*layers-1;
            quad(a,a+layers,b-layers,b);
        }
        return node;
    }
public:
    ElasticEdge(){setFlag(ItemHasContents);}
    QVariantList frame() const {return data;}
    void setFrame(const QVariantList &v){ data=v; update(); }
    QSGNode *updatePaintNode(QSGNode *old,UpdatePaintNodeData*) override {
        if(data.size()<7 || height()<12 || width()<12){
            delete old;
            return nullptr;
        }
        auto node=old?static_cast<QSGGeometryNode*>(old):createMesh();
        const double dpi=window()->effectiveDevicePixelRatio();
        const double w=qRound(width()*dpi),h=qRound(height()*dpi);
        const double pad=1.5*data[6].toDouble()+.5;
        const double r=std::clamp(data[5].toDouble()*dpi-pad,3.,std::min(w,h)*.5-pad);
        const double left=pad+r,right=w-left,run=right-left;
        const auto fill=data[0].value<QColor>(),line=data[1].value<QColor>();
        const auto bands=data[2].toList();
        const auto accent=data.value(7).value<QColor>();
        const double depth=qBound(0.,data[3].toDouble()*dpi,h*.16);
        const double level=data[4].toDouble();
        std::array<double,span+1> wave{};
        if(depth>0 && level>0 && bands.size()==24 && run>32){
            // Smooth the spectrum spatially to bound curvature of the inner
            // offset. The squared envelope has zero slope at both tangencies.
            std::array<double,24> filtered{};
            for(int k=0;k<24;++k){
                auto v=[&](int i){return bands[std::clamp(i,0,23)].toDouble();};
                filtered[k]=(v(k-2)+4*v(k-1)+6*v(k)+4*v(k+1)+v(k+2))/16;
            }
            for(int i=1;i<span;++i){
                double t=double(i)/span, u=std::abs(2*t-1)*23;
                int k=int(u);
                double f=u-k,s=std::sin(t*std::numbers::pi);
                wave[i]=depth*s*s*(.28*level+.72*std::lerp(filtered[k],filtered[k+1],f*f*(3-2*f)));
            }
        }
        auto vertices=node->geometry()->vertexDataAsColoredPoint2D();
        const double stroke=std::max(1.,dpi);
        const double offsets[]={-.5,.5,stroke-.5,stroke+.5};
        const QColor colors[]={Qt::transparent,line,line,fill};
        for(int i=-arc;i<=span+arc;++i){
            int j=std::clamp(i,0,span);
            double angle=(i-j)*std::numbers::pi/(2*arc);
            double sx=std::sin(angle),cy=std::cos(angle);
            double x=left+run*j/span+r*sx;
            for(int side=0;side<2;++side){
                int index=side?count-1-(i+arc):i+arc;
                double y=side?h-left+r*cy-wave[j]:left-r*cy;
                double nx=-sx,ny=side?-cy:cy;
                if(side && j>0 && j<span && run>32){
                    double slope=(wave[j+1]-wave[j-1])*span/(2*run);
                    ny=-1/std::hypot(1.,slope);
                    nx=slope*ny;
                }
                for(int l=0;l<layers;++l){
                    auto c=colors[l];
                    if(l && !line.alpha()) c=fill;
                    if((l==layers-1 || (l && !line.alpha())) && accent.alpha()){
                        const double t=.24*x/w;
                        c.setRgbF(std::lerp(c.redF(),accent.redF(),t),
                                  std::lerp(c.greenF(),accent.greenF(),t),
                                  std::lerp(c.blueF(),accent.blueF(),t),c.alphaF());
                    }
                    double alpha=c.alphaF();
                    vertices[index*layers+l].set(float((x+nx*offsets[l])/dpi),
                        float((y+ny*offsets[l])/dpi),qRound(c.red()*alpha),
                        qRound(c.green()*alpha),qRound(c.blue()*alpha),c.alpha());
                }
            }
        }
        node->markDirty(QSGNode::DirtyGeometry);
        return node;
    }
};
