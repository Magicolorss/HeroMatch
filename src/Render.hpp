#pragma once
#include "Match.hpp"
#include "Skin.hpp"
#include <Accelerate/Accelerate.h>
#include <dispatch/dispatch.h>
#include <algorithm>
#include <array>

namespace hm {
using namespace sm;

// Host suite calls stay on the calling thread. Workers only access disjoint
// rows of the two images while their handles are retained by render().
struct Kernel {
    M m;
    bool neutral;
    double offset, multiplier;
    double skin=0.;
    Kernel(V g,double amount):m(correction(g,amount)),neutral(g[0]==g[1] && g[1]==g[2]){
        // The median is the common exposure after the mode and mix controls.
        // Matrix replacement for a different adaptation basis leaves it valid.
        std::sort(g.begin(),g.end());
        offset=g[1]*amount/17.52;
        multiplier=std::exp2(g[1]*amount);
    }
    static constexpr double toe=.155251141552511;
    double expose(double x)const{
        if(x>toe && x+offset>toe)return x+offset;
        return encode(decode(x)*multiplier);
    }
    void exposureRow(const float* src,float* dst,int width)const{
        for(int x=0;x<width;++x,src+=4,dst+=4){
            if(!(src[3]>=.999f) || !usable(src)){std::memmove(dst,src,16);continue;}
            for(int c=0;c<3;++c)dst[c]=float(expose(src[c]));
            dst[3]=src[3];
        }
    }

    // Use double precision throughout. Keep exceptional or transparent
    // pixels out of the vector math, including the arguments to log2.
    void colorRow(const float* src,float* dst,int width)const{
        // Keep the original fast path free of per-pixel cost when disabled.
        if(skin>0. && std::isfinite(skin))colorBlock<true>(src,dst,width,std::min(1.,skin));
        else colorBlock<false>(src,dst,width,0.);
    }
    template<bool protect>
    void colorBlock(const float* src,float* dst,int width,double protection)const{
        constexpr int block=192;
        alignas(64) double exponent[block*3],lin[block*3];
        alignas(64) double rgb[block*3];
        bool good[block];
        while(width>0){
            const int n=std::min(width,block),count=3*n;
            for(int x=0;x<n;++x){
                auto px=src+4*x;
                const bool use=px[3]>=.999f && usable(px);
                good[x]=use;
                for(int c=0;c<3;++c){
                    double v=use?px[c]:0.;
                    exponent[3*x+c]=v>toe?v*17.52-9.72:0.;
                }
            }
            vvexp2(lin,exponent,&count);
            for(int x=0;x<n;++x){
                const float* px=src+4*x;
                V v{};
                for(int c=0;c<3;++c){
                    const double f=good[x]?px[c]:0.;
                    v[c]=f>toe?lin[3*x+c]:(f-.0729055341958355)/10.5402377416545;
                }
                auto val=mul(m,v);
                if constexpr(protect)val=protectSkin(v,val,multiplier,protection);
                for(int c=0;c<3;++c){
                    rgb[3*x+c]=val[c];
                    exponent[3*x+c]=val[c]>.0078125?val[c]:1.;
                }
            }
            vvlog2(lin,exponent,&count);
            for(int x=0;x<n;++x){
                const float* p=src+4*x;float* q=dst+4*x;
                if(!good[x]){std::memmove(q,p,16);continue;}
                V v{};
                bool representable=true;
                for(int c=0;c<3;++c){
                    const int j=x*3+c;
                    v[c]=rgb[j]>.0078125?(lin[j]+9.72)/17.52:10.5402377416545*rgb[j]+.0729055341958355;
                    representable &= std::abs(v[c])<=std::numeric_limits<float>::max();
                }
                if(!representable){std::memmove(q,p,16);continue;}
                for(int c=0;c<3;++c)q[c]=float(v[c]);
                q[3]=p[3];
            }
            src+=4*n;dst+=4*n;width-=n;
        }
    }
};

struct Rows {
    const Kernel& kernel;
    View src,dst;
    int x,width,y,lines,lanes;
    static void work(void* ptr,size_t index) noexcept{
        const Rows& job=*static_cast<Rows*>(ptr);
        const int from=job.y+int(index)*job.lines/job.lanes;
        const int to=job.y+(int(index)+1)*job.lines/job.lanes;
        for(int y=from;y<to;++y){
            auto in=job.src.at(job.x,y),out=job.dst.at(job.x,y);
            if(job.kernel.neutral)job.kernel.exposureRow(in,out,job.width);
            else job.kernel.colorRow(in,out,job.width);
        }
    }
};
template<class Cancel>
bool process(const Kernel& kernel,View src,View dst,const int* w,Cancel cancel) {
    const int width=w[2]-w[0],height=w[3]-w[1];
    if(width<=0||height<=0)return true;
    const bool parallel=int64_t(width)*height>=262144;
    for(int top=w[1];top<w[3];){
        if(cancel())return false;
        const int lines=std::min(w[3]-top,parallel?192:32);
        const int lanes=parallel?std::min(8,lines):1;
        Rows job{kernel,src,dst,w[0],width,top,lines,lanes};
        if(lanes==1)Rows::work(&job,0);
        else dispatch_apply_f(lanes,DISPATCH_APPLY_AUTO,&job,Rows::work);
        top+=lines;
    }
    return true;
}
} // namespace hm
