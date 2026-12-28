// Seeded numeric audit of the skin key estimate. No media or host required.
#include "Temporal.hpp"
#include <charconv>
#include <iostream>
#include <random>

namespace {
using Pixel=std::array<float,4>;
Pixel swatch(sm::V ap1,double level){
    return {float(sm::encode(ap1[0]*level)),float(sm::encode(ap1[1]*level)),
            float(sm::encode(ap1[2]*level)),1.f};
}
enum Pattern { vertical,horizontal,bands,checker,diagonal,box,ellipse,spots,patterns };
}

int main(int argc,char** argv){
    unsigned seed=73061;
    if(argc>2)return 2;
    if(argc==2){
        auto end=argv[1]+std::strlen(argv[1]);
        const auto parsed=std::from_chars(argv[1],end,seed);
        if(parsed.ec!=std::errc{} || parsed.ptr!=end)return 2;
    }
    std::mt19937 gen(seed);
    auto pick=[&](int limit){return int(gen()%unsigned(limit));};
    double total=0.,worst=0.;
    int cases=0;
    // Deliberate grid resonances, non-square buffers and randomized sizes.
    std::array<std::array<int,2>,12> sizes{{{112,64},{3584,64},{640,360},{127,257}}};
    for(size_t i=4;i<sizes.size();++i)sizes[i]={75+pick(650),47+pick(350)};
    for(size_t i=0;i<=sizes.size();++i){
        // Keep both phases of a seed 34 checkerboard regression in every
        // run. The original correlated sampler missed by over 12 points.
        const bool regression=i==sizes.size();
        const auto [w,h]=regression?std::array{437,230}:sizes[i];
        std::vector<Pixel> pixels(size_t(w)*h);
        sm::View frame{reinterpret_cast<char*>(pixels.data()),w*16,-7,3,w-7,h+3};
        for(int kind=0;kind<patterns;++kind){
            if(regression && kind!=checker)continue;
            const double level=regression?1.:.25+pick(151)*.01;
            const auto off=swatch({.1,.15,.38},level);
            // Include half-weight swatches in the feather of the hue key.
            const auto on=swatch(regression||pick(4)?sm::V{.42,.25,.165}:sm::V{.35,.174,.15},level);
            const double weight=hm::skinWeight(sm::linear(on.data()));
            if(!(weight>.49 && weight<=1.) || hm::skinWeight(sm::linear(off.data()))!=0.)return 1;
            const int size=regression?6:1+pick(11),phase=regression?8:pick(2*size);
            const int rx=2+pick(w/3),ry=2+pick(h/3);
            const int cx=rx+pick(w-2*rx),cy=ry+pick(h-2*ry);
            // Test the same pattern before and after a one-pixel translation.
            for(int shift:{0,1}){
                int count=0;
                for(int y=0;y<h;y++)for(int x=0;x<w;x++){
                    const int u=x+phase+shift,v=y+phase;
                    const int dx=x-cx+shift,dy=y-cy;
                    bool hit=false;
                    switch(kind){
                        case vertical:   hit=u%2==0;break;
                        case horizontal: hit=(v+shift)%2==0;break;
                        case bands:      hit=(u/size)%2==0;break;
                        case checker:    hit=(u/size+v/size)%2==0;break;
                        case diagonal:   hit=((u+v)/size)%2==0;break;
                        case box:        hit=std::abs(dx)<rx && std::abs(dy)<ry;break;
                        case ellipse:    hit=int64_t(dx)*dx*ry*ry+int64_t(dy)*dy*rx*rx
                                               <=int64_t(rx)*rx*ry*ry;break;
                        case spots:      hit=u%(3*size)<size && v%(3*size)<size;break;
                    }
                    pixels[y*w+x]=hit?on:off;
                    count+=hit;
                }
                // Count every covered location, independent of the sampling grid.
                const double truth=count*weight/(w*h);
                const double measured=hm::keyCoverage(frame);
                if(!(measured>=0. && measured<=1.))return 1;
                const double error=std::abs(measured-truth);
                total+=error;worst=std::max(worst,error);++cases;
            }
        }
    }
    const double mean=total/cases;
    std::cout<<std::setprecision(12)<<"{\"seed\":"<<seed<<",\"cases\":"<<cases
             <<",\"mean_error\":"<<mean<<",\"worst_error\":"<<worst<<"}\n";
    return cases==194 && mean<=.01 && worst<=.06 ? 0 : 1;
}
