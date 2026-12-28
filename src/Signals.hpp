#pragma once
#include "Match.hpp"

// Procedural, scene-linear AP1 lab inputs. See charts/Signals.md for source
// levels, units and the deliberate signed extension below nominal black.
namespace signals {
constexpr int count=5;
inline const char* label(int chart){
    static constexpr const char* names[count]={
        "PLUGE / BT.814 SDR","PLUGE / BT.814 HLG","Near black / EBU 3373",
        "ACES / 17-step wedge","AP1 / Hue and highlight"
    };
    return chart>=0 && chart<count ? names[chart] : "Unknown";
}
namespace detail {
using sm::V;
constexpr V grey(double val){return {val,val,val};}
constexpr V low(int code,bool hlg){
    // All HLG probes fall on the square-root branch. SDR probes use
    // only the linear toe and the exact white endpoint.
    const double s=(code-64)/876.;
    return grey(hlg ? s*(s<0?-s:s)/3. : (code==940?1.:s/4.5));
}
inline int column(double x,int n){return std::min(n-1,int(x*n));}
inline V base(int chart,double u,double v){
    if(chart<=2){
        if(v>=.75){
            constexpr double scale[]={.01125,.045,.18,.36,.72};
            return grey(scale[column(u,5)]);
        }
        if(v>=.625){
            // Fine pairs separated by nominal black reveal clipping or quantization.
            constexpr int fine[]={48,64,80,64};
            return low(fine[column(u,48)%4],chart!=0);
        }
        if(chart==2){
            constexpr int ebu[]={32,48,56,64,72,80,96};
            return low(ebu[column(u,7)],true);
        }
        const int levels[]={48,64,80,chart==0?940:399};
        return low(levels[column(u,4)],chart==1);
    }
    if(chart==3){
        if(v<.8)return grey(.18*(1u<<column(u,17))/256.);
        constexpr double toe=1./128., d=1./65536.;
        constexpr double chips[]={-d,0,toe-d,toe,toe+d,.18,1.};
        return grey(chips[column(u,7)]);
    }
    // Neutral anchor and a ring of AP1 triplets, ordered red through
    // magenta and varying in exposure. No display-gamut clipping.
    if(v>=.875)return grey(.18);
    constexpr double scale[]={.01125,.045,.18,.72,2.88,11.52,46.08};
    constexpr double wave[]={1.,1.,1.,.56,.12,.12,.12,.12,.12,.56,1.,1.};
    int i=column(u,12);
    double s=scale[column(v,8)];
    return {s*wave[i],s*wave[(i+8)%12],s*wave[(i+4)%12]};
}
inline sm::M cast(V factors,double ev){
    // Independent of the CAT16 gain model being tested.
    constexpr sm::M bradford={{{.8951,.2664,-.1614},{-.7502,1.7135,.0367},{.0389,-.0685,1.0296}}};
    const auto cones=sm::compose(bradford,sm::xyz);
    auto modified=cones;
    for(int i=0;i<3;i++)for(double& x:modified[i])x*=factors[i]*std::exp2(ev);
    return sm::compose(sm::inverse(cones),modified);
}
} // namespace detail
// u and v at pixel centers, origin top left. Invalid selections and
// non-finite coordinates return zero rather than indexing a palette.
inline sm::V linear(int chart,int variant,double u,double v){
    if(chart<0 || chart>=count || variant<0 || variant>3 ||
       !(u>=0 && u<=1 && v>=0 && v<=1))return {};
    auto q=detail::base(chart,u,v);
    if(variant==0)return q;
    if(variant==2){
        static const double factor=std::exp2(1.15);
        for(auto& x:q)x*=factor;
        return q;
    }
    static const auto warm=detail::cast({1.032,1,.865},-.85);
    static const auto cool=detail::cast({.968,1,1.14},-.33);
    return sm::mul(variant==1?warm:cool,q);
}
} // namespace signals
