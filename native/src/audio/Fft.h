#pragma once
#include <array>
#include <algorithm>
#include <complex>
#include <numbers>
namespace Audio {
constexpr int N=2048, count=24;
using Bands=std::array<float,count>;
using Samples=std::array<float,N>;
inline Bands analyze(const Samples &pcm,int rate){
    using C=std::complex<float>;
    constexpr float tau=2*std::numbers::pi_v<float>;
    static const auto window=[]{
        Samples table{};
        for(int i=0;i<N;++i) table[i]=.5f-.5f*std::cos(tau*i/(N-1));
        return table;
    }();
    // The sample rate changes only when the endpoint changes.
    static thread_local int cachedRate=0;
    static thread_local std::array<int,N/2> bands{};
    if(cachedRate!=rate){
        for(int i=1;i<N/2;i++){
            double hz=double(i)*rate/N;
            bands[i]=(hz<20 || hz>18000) ? -1 :
                std::clamp(int(std::log(hz/20)/std::log(900.)*count),0,count-1);
        }
        cachedRate=rate;
    }
    std::array<C,N> x;
    for(int i=0,j=0;i<N;i++){
        x[j]=pcm[i]*window[i];
        int b=N/2;
        for(;b && (j&b);b>>=1) j^=b;
        j^=b;
    }
    for(int size=2;size<=N;size*=2){
        C step=std::polar(1.f,-tau/size);
        for(int start=0;start<N;start+=size){
            C w=1;
            for(int i=start;i<start+size/2;i++,w*=step){
                auto a=x[i],b=x[i+size/2]*w;
                x[i]=a+b; x[i+size/2]=a-b;
            }
        }
    }
    Bands out{};
    for(int i=1;i<N/2;i++){
        if(bands[i]>=0) out[bands[i]]+=std::norm(x[i]);
    }
    for(auto &b:out) b=std::sqrt(b)*4/N;
    return out;
}
}
