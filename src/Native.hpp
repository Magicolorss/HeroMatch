#pragma once
#include "Match.hpp"
#include <optional>
#include <string>

namespace hm {
using namespace sm;
struct Record {
    char kind='-'; // H = reference, F = locked, A = live
    Stats ref{};
    V gains{};
    int version=5; // H3/A3 retain the original grid. H6/A6/F6 explicitly use Bradford. Older locks remain CAT16.
};
inline std::string pack(const Record& s) {
    std::ostringstream out;out.imbue(std::locale::classic());
    out<<s.kind<<(s.kind=='F'&&s.version!=6?3:s.version)<<std::fixed<<std::setprecision(s.kind=='F'?12:s.version>=4?9:5);
    if(s.kind=='F'){for(double v:s.gains)out<<' '<<v;}
    else for(auto& q:s.ref)for(double v:q)out<<' '<<v;
    return out.str();
}
inline Record unpack(const std::string& txt) {
    std::istringstream in(txt);in.imbue(std::locale::classic());
    std::string tag;in>>tag;
    require(tag=="H3"||tag=="A3"||tag=="F3"||tag=="H4"||tag=="A4"||tag=="H5"||tag=="A5"||tag=="H6"||tag=="A6"||tag=="F6","Invalid saved state");
    Record r;r.kind=tag[0];r.version=tag[1]-'0';
    auto get=[&](double& x,double limit){
        require(bool(in>>x)&&std::isfinite(x)&&std::abs(x)<=limit,"Invalid saved number");
    };
    if(r.kind=='F')for(auto& v:r.gains)get(v,3.001);
    else for(auto& q:r.ref)for(double& v:q)get(v,18);
    in>>std::ws;require(in.eof(),"Unexpected saved data");return r;
}
inline V solve(const Stats& ref,const Stats& shot,bool strict){
    V gains{};
    for(int c=0;c<3;++c){
        std::array<double,5> d;
        for(int i=0;i<5;++i)d[i]=ref[i][c]-shot[i][c];
        std::sort(d.begin(),d.end());gains[c]=d[2];
        require(std::abs(d[2])<=3,"Over 3 stops. Check exposure.");
        if(strict)require(d[2]-d.front()<.72 && d.back()-d[2]<.72,"Review: tones differ. Try another frame.");
    }
    auto limits=std::minmax_element(gains.begin(),gains.end());
    require(*limits.second-*limits.first<=1.25,"Review: extreme color shift.");
    return gains;
}
// Optional robust fit. Serialized A3 frames use the existing solver unless
// Soft review is explicitly enabled. No history or render-order dependence.
struct Tuning {double radius=.055, mix=.85;};
inline double fade(double value,double knee,double limit){
    const double x=std::clamp((limit-value)/(limit-knee),0.,1.);
    return x*x*(3.-2.*x);
}
inline V softened(const Stats& ref,const Stats& shot,bool strict,Tuning t={}){
    V base=solve(ref,shot,strict);
    V result=base;
    // Strong color casts change the rank ordering of real chart patches.
    // Preserve the original channel medians in that region.
    auto range=std::minmax_element(base.begin(),base.end());
    const double mix=t.mix*fade(*range.second-*range.first,.08,.15);
    double attenuation=1.;
    for(int c=0;c<3;++c){
        double residual=0.,spread=0.;
        for(int i=0;i<5;++i){
            const double e=(ref[i][c]-shot[i][c])-base[c];
            spread=std::max(spread,std::abs(e));
            residual+=std::clamp(e,-t.radius,t.radius);
        }
        if(strict)attenuation=std::min(attenuation,fade(spread,.48,.72));
        result[c]+=mix*residual/5.;
        attenuation=std::min(attenuation,fade(std::max(std::abs(base[c]),std::abs(result[c])),2.75,3.0));
    }
    for(auto v:{base,result}){
        auto lohi=std::minmax_element(v.begin(),v.end());
        attenuation=std::min(attenuation,fade(*lohi.second-*lohi.first,1.10,1.25));
    }
    for(double& v:result)v*=attenuation;
    return result;
}

namespace detail {
// Measure uses an inset of grid / 20 cells. The outer active cells use only
// their inward halves to stay inside the original sample-center envelope.
// Coordinates are fixed across frames. Never key the pattern to time or scale.
template<int grid,int phases>
inline int sampleAxis(int cell,int phase,int extent){
    if(extent<=grid)return int((cell+.5)*extent/grid);
    // Place matched phases half a cell apart and avoid landing on edges.
    static_assert(phases%2==0);
    constexpr int denominator=phases+2;
    int location=phase+1+(phase>=phases/2);
    if(cell==grid/20)location+=denominator;
    else if(cell!=grid-1-grid/20)location*=2;
    return int((int64_t(cell*2*denominator+location)*extent)/(grid*2*denominator));
}
template<bool stratified>
inline Stats sampleGrid(View frame,bool band=false,const M& basis=lms){
    constexpr int nx=56,ny=36;
    constexpr int cols=nx-2*(nx/20),rows=ny-2*(ny/20);
    std::array<float,nx*ny*4> small{};
    const int w=frame.x2-frame.x1,h=frame.y2-frame.y1;
    require(w>0&&h>0,"Empty frame");
    for(int j=ny/20;j<ny-ny/20;++j)for(int i=nx/20;i<nx-nx/20;++i){
        // Each active column visits every x phase once (13 coprime to 34).
        // Each active row likewise visits every y phase (17 coprime to 52).
        int x,y;
        if constexpr(stratified){
            x=sampleAxis<nx,rows>(i,(11*i+13*j)%rows,w);
            y=sampleAxis<ny,cols>(j,(17*i+31*j)%cols,h);
        }else{
            x=int((i+.5)*w/nx);
            y=int((j+.5)*h/ny);
        }
        auto p=frame.at(frame.x1+x,frame.y1+y);
        std::copy_n(p,4,small.data()+4*(j*nx+i));
    }
    return measure({reinterpret_cast<char*>(small.data()),nx*16,0,0,nx,ny},band,basis);
}
} // namespace detail
// Meter only the selected portion. The correction still covers the full frame.
// All presets are symmetric about the horizontal midline, independent of row order.
inline View area(View frame,int choice){
    require(choice>=0 && choice<=4,"Unknown sample area.");
    const int w=frame.x2-frame.x1,h=frame.y2-frame.y1;
    if(choice==0)return frame;
    const int width=std::max(1,w/(choice==1?2:choice==2?4:3));
    const int height=choice>=3?h:std::max(1,h/(choice==1?2:4));
    const int x=frame.x1+(choice==3?0:choice==4?w-width:(w-width)/2);
    const int y=frame.y1+(h-height)/2;
    return {reinterpret_cast<char*>(frame.at(x,y)),frame.stride,x,y,x+width,y+height};
}
inline Stats legacySample(View frame){return detail::sampleGrid<false>(frame);}
inline Stats sample(View frame){return detail::sampleGrid<true>(frame);}
inline Stats stableSample(View frame){return detail::sampleGrid<true>(frame,true);}
inline V blend(V gains,double exposure,double wb){
    const double neutral=median({gains[0],gains[1],gains[2]});
    for(double& v:gains)v=neutral*exposure+(v-neutral)*wb;
    return gains;
}
} // namespace hm
