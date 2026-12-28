// Numerical AP1 tests only. Chromaticity likeness is not a person detector.
#include "Adaptation.hpp"
#include "Render.hpp"
#include "Temporal.hpp"
#include <cassert>
#include <iostream>
using namespace sm;
#include "ChartsLegacy.hpp"

namespace {
using Pixel=std::array<float,4>;
Pixel signal(V x){
    return {float(encode(x[0])),float(encode(x[1])),float(encode(x[2])),1.f};
}
Pixel draw(hm::Kernel k,Pixel src,double skin){
    k.skin=skin;
    Pixel out{};
    if(k.neutral)k.exposureRow(src.data(),out.data(),1);
    else k.colorRow(src.data(),out.data(),1);
    return out;
}
V scale(V x,double n){for(auto& a:x)a*=n;return x;}
double error(V a,V b){
    double peak=0.;
    for(int i=0;i<3;i++)peak=std::max(peak,std::abs(a[i]-b[i]));
    return peak;
}
V chroma(V x){return scale(x,1./(x[0]+x[1]+x[2]));}
double Y(V x){return mul(xyz,x)[1];}
V patchAtY(double h,double s,double y){
    // Construct an AP1 triplet at a given chroma span and luminance.
    double b=y*(1.-s*(xyz[1][0]+h*xyz[1][1]));
    return {b+s*y,b+h*s*y,b};
}
void qualifier(){
    for(const V& x:{V{.18,.18,.18},V{.18,.179,.178},V{.16,.32,.21},V{.1,.12,.5},
                    V{.8,.02,.01},V{.8,.8,.01},V{0.,0.,0.},V{-.1,-.2,-.4},
                    V{NAN,.2,.1},V{INFINITY,.2,.1}})assert(hm::skinWeight(x)==0.);
    // Deliberately similar colors should qualify regardless of object identity.
    assert(hm::skinWeight({.42,.25,.165})>.99);
    int off=0;
    for(int i=2;i<24;i++)if(hm::skinWeight(patch(c24[i],0,0,i%6,6))==0.)off++;
    assert(off==22);
    // Sample across both feather boundaries of every qualifier. Use
    // exponential increments in luminance to resolve the near-black rolloff.
    for(int axis=0;axis<3;axis++){
        double previous=0,peak=0;
        for(int i=0;i<=12000;i++){
            const double t=i/12000.;
            const V x=patchAtY(axis==0?-.1+t:.3,axis==1?1.7*t:.7,
                                axis==2?std::exp2(-14.+17.*t):.18);
            double w=hm::skinWeight(x);
            assert(0.<=w && w<=1. && std::abs(w-previous)<.005);
            previous=w;peak=std::max(w,peak);
        }
        assert(peak==1. && previous==0.);
    }
}
void selectivity(){
    int count=0;
    double worst=0.,minMovement=1.;
    // Two chart skin patches × neutral, warm and cool illuminants, taken
    // across several brightness levels independent of their original Y.
    for(int i:{0,1})for(int variant:{0,1,3}){
        auto v=patch(c24[i],variant,0,i,6);
        for(double y:{.009,.023,.065,.18,.40,.83}){
            Pixel p=signal(scale(v,y/Y(v)));
            auto x=linear(p.data());
            assert(hm::skinWeight(x)>.999999);
            for(bool brad:{false,true})for(double strength:{.35,1.})
            for(auto gain:{V{1.24,.87,.55},V{-.87,-.22,.14},V{0.,.27,-.13}}){
                hm::Kernel k(gain,strength);
                if(brad)k.m=hm::bradfordCorrection(gain,strength);
                const double common=std::exp2(median({gain[0],gain[1],gain[2]})*strength);
                auto only=scale(x,common);
                auto off=draw(k,p,0.),half=draw(k,p,.5),on=draw(k,p,1.);
                assert(off==draw(k,p,NAN) && off==draw(k,p,-1.) && on==draw(k,p,2.));
                auto full=linear(off.data()),reduced=linear(half.data()),held=linear(on.data());
                assert(error(full,mul(k.m,x))<3.e-6);
                minMovement=std::min(minMovement,error(chroma(full),chroma(x)));
                worst=std::max(worst,error(chroma(held),chroma(x)));
                assert(std::abs(Y(held)/Y(x)-common)<3.e-6);
                assert(error(held,only)<3.e-6);
                for(int j=0;j<3;j++)assert(std::abs(reduced[j]-(full[j]+only[j])*.5)<3.e-6);
                count++;
            }
            hm::Kernel exposure({1.15,1.15,1.15},.75);
            assert(draw(exposure,p,0.)==draw(exposure,p,1.));
        }
    }
    assert(count==432 && minMovement>.005 && worst<2.e-6);
    std::cout<<"Skin swatch comparisons "<<count<<" protected RGB chromaticity peak "
             <<worst<<" minimum unprotected shift "<<minMovement<<"\n";
}
void coverage(){
    const Pixel skin=signal({.42,.25,.165}),blue=signal({.1,.15,.38});
    auto view=[](Pixel* data,int w,int h){
        return View{reinterpret_cast<char*>(data+(h-1)*w),-w*16,-5,3,w-5,h+3};
    };
    // The previous 56 x 32 center grid hit only odd rows and columns at
    // 112 x 64. Check both phases of a one-pixel pan and a wider raster
    // where alternating stripes repeat at twice the total sample count.
    for(int w:{112,3584}){
        constexpr int h=64;
        std::vector<Pixel> pixels(w*h);
        auto frame=view(pixels.data(),w,h);
        for(int axis=0;axis<3;++axis)for(int phase:{0,1}){
            for(int y=0;y<h;++y)for(int x=0;x<w;++x){
                const int pos=axis==0?x:axis==1?y:x+y;
                pixels[y*w+x]=((pos+phase)&1)?skin:blue;
            }
            const auto estimate=hm::keyCoverage(frame);
            assert(estimate==hm::keyCoverage(frame));
            assert(std::abs(estimate-.5)<(w==112 && axis!=2?1e-9:.025));
        }
    }
    // Small buffers should count each eligible pixel once. Partial alpha
    // and invalid channels cannot contribute to either side of the ratio.
    std::array<Pixel,6> p{skin,blue,blue,skin,skin,blue};
    p[0][3]=.999f;p[3][3]=.998f;p[4][3]=NAN;p[5][0]=INFINITY;
    const auto frame=view(p.data(),3,2);
    assert(std::abs(hm::keyCoverage(frame)-1./3)<1e-9);
    for(auto& pixel:p)pixel[3]=0.f;
    assert(hm::keyCoverage(frame)==-1.);
    assert(hm::keyCoverage({})==-1.);
}
void buffers(){
    constexpr int w=961,h=274;
    const Pixel skin=signal({.42,.25,.165}),blue=signal({.1,.15,.38});
    std::array<Pixel,10> set;
    set.fill(skin);set[1]=blue;set[2][3]=.7f;set[3][3]=NAN;
    set[4][0]=INFINITY;set[5][1]=NAN;set[6][2]=-std::numeric_limits<float>::max();
    set[7][0]=100.f;set[8]=signal({-.18,.03,.4});
    set[9]=signal(scale({.42,.25,.165},32.));
    std::vector<Pixel> original(size_t(w)*h),dst(original.size());
    for(size_t i=0;i<original.size();i++)original[i]=set[i%set.size()];
    auto inplace=original;
    auto view=[](std::vector<Pixel>& p){
        return View{reinterpret_cast<char*>(p.data()+(h-1)*w),-w*16,-5,3,w-5,h+3};
    };
    int rect[]={-5,3,w-5,h+3};
    hm::Kernel k({.45,.25,-.1},.9);k.skin=.65;
    assert(hm::process(k,view(original),view(dst),rect,[]{return false;}));
    assert(hm::process(k,view(inplace),view(inplace),rect,[]{return false;}));
    assert(!std::memcmp(inplace.data(),dst.data(),dst.size()*sizeof(Pixel)));
    for(size_t i=0;i<set.size();i++){
        const auto& p=set[i];
        if(i>=2 && i<=7)assert(!std::memcmp(p.data(),dst[i].data(),16));
        else if(i==0)assert(dst[i]!=draw(k,p,0.));
        else assert(dst[i]==draw(k,p,0.));
    }
}
} // namespace
int main(){
    qualifier();selectivity();coverage();buffers();
    std::cout<<"PASS skin protection, key coverage, hue and luminance feathers, exposure, adaptation models and in-place parity\n";
}
