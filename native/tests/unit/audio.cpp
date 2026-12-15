#include "../../src/audio/Fft.h"
int main(){
    using namespace Audio;
    Samples data{};
    if(analyze(data,48000)!=Bands{}) return 1;
    for(int rate:{48000,44100,48000}) for(int bin:{3,43,400}){
        for(int i=0;i<N;i++) data[i]=0.5f*std::sin(2*std::numbers::pi*i*bin/N);
        auto b=analyze(data,rate);
        int k=int(std::max_element(b.begin(),b.end())-b.begin());
        if(b[k]<.45f || (bin==3 && k>5) || (bin==43 && (k<12 || k>15)) || (bin==400 && k<20)) return 2;
    }
}
