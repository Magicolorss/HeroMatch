#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstring>
#include <cstdint>
#include <iomanip>
#include <limits>
#include <locale>
#include <sstream>
#include <stdexcept>
#include <vector>

namespace sm {
using V = std::array<double,3>;
using M = std::array<V,3>;
constexpr M xyz={{{.6624541811,.1340042065,.1561876870},
                  {.2722287168,.6740817658,.0536895174},
                  {-.0055746495,.0040607335,1.0103391003}}};
constexpr M cat={{{.401288,.650173,-.051461},
                  {-.250268,1.204414,.045854},
                  {-.002079,.048952,.953127}}};
inline V mul(const M& m,V a){
    V b{};
    for(int i=0;i<3;++i) for(int j=0;j<3;++j) b[i]+=m[i][j]*a[j];
    return b;
}
inline M compose(const M& a,const M& b){
    M c{};
    for(int i=0;i<3;++i) for(int j=0;j<3;++j)
        for(int k=0;k<3;++k)c[i][j]+=a[i][k]*b[k][j];
    return c;
}
inline M inverse(const M& a){
    M r{};
    for(int i=0;i<3;++i) for(int j=0;j<3;++j){
        int p=(j+1)%3,q=(j+2)%3,s=(i+1)%3,t=(i+2)%3;
        r[i][j]=a[p][s]*a[q][t]-a[p][t]*a[q][s];
    }
    double det=compose(a,r)[0][0];
    for(auto& v:r)for(auto& x:v)x/=det;
    return r;
}
inline const M lms=compose(cat,xyz), ap1=inverse(lms);
inline double decode(double x){
    return x<=.155251141552511 ? (x-.0729055341958355)/10.5402377416545 : std::exp2(x*17.52-9.72);
}
inline double encode(double x){
    return x<=.0078125 ? 10.5402377416545*x+.0729055341958355 : (std::log2(x)+9.72)/17.52;
}
inline V linear(const float* p){return {decode(p[0]),decode(p[1]),decode(p[2])};}
inline M correction(V stops,double amount){
    M m=lms;
    for(int i=0;i<3;++i) for(double& x:m[i]) x*=std::exp2(stops[i]*amount);
    return compose(ap1,m);
}
// Preserve the complete source pixel on corrupt or unrepresentable input.
// Leave space for the largest (3-stop) gain before converting back to float.
inline bool usable(const float* p) {
    constexpr double upper=(std::numeric_limits<float>::max_exponent+9.72-6)/17.52;
    constexpr float lower=-std::numeric_limits<float>::max()/64;
    return p[0]>=lower && p[0]<=upper && p[1]>=lower && p[1]<=upper &&
           p[2]>=lower && p[2]<=upper && std::isfinite(p[3]);
}
inline void transform(const float* p,float* q,const M& m){
    if(!usable(p)){std::memmove(q,p,4*sizeof(float));return;}
    auto v=mul(m,linear(p));
    for(auto& c:v){
        c=encode(c);
        if(!(std::abs(c)<=std::numeric_limits<float>::max())){
            std::memmove(q,p,4*sizeof(float));return;
        }
    }
    for(int i=0;i<3;++i)q[i]=float(v[i]);
    q[3]=p[3];
}
inline void require(bool ok,const char* msg){if(!ok)throw std::runtime_error(msg);}
struct Span {int start,end; V gain{};};
struct Scene {int hero=-1; std::vector<Span> shots;};
inline int frame(double t){
    require(std::isfinite(t)&&std::abs(t)<1e8&&std::abs(t-std::round(t))<.001,"Requires whole timeline frames.");
    return int(std::round(t));
}
// Maps are relative to the parked frame. Saved tables use actual OFX time.
// Intervals are half open. Gaps are intentional and must always pass through.
inline Scene parse(const std::string& text,int anchor=0,bool saved=false){
    std::istringstream in(text);
    in.imbue(std::locale::classic());
    Scene s; std::string tag;
    require(bool(in>>tag>>s.hero)&&tag==(saved?"T1":"SM1"),"Paste the SM1 scene map from Resolve first.");
    while(in>>std::ws && !in.eof()){
        int a=0,b=0;
        require(s.shots.size()<64 && bool(in>>a>>b) && a>=-100000000 && b<=100000000 && a<b,
                "Invalid shot range or more than 64 shots.");
        Span r{a+anchor,b+anchor};
        require(s.shots.empty()||s.shots.back().end<=r.start,"Overlapping or unordered cuts.");
        if(saved)for(auto& x:r.gain)require(bool(in>>x)&&std::isfinite(x)&&std::abs(x)<=3,"Invalid match data.");
        s.shots.push_back(r);
    }
    require(s.shots.size()>=2&&s.hero>=0&&s.hero<int(s.shots.size()),"Choose a hero and at least one other shot.");
    auto& h=s.shots[s.hero];
    require(saved ? h.gain==V{} : (h.start<=anchor&&anchor<h.end),"Playhead must be inside the hero.");
    return s;
}
inline std::string serialize(const Scene& s){
    std::ostringstream o; o.imbue(std::locale::classic());
    o<<"T1 "<<s.hero<<std::setprecision(10);
    for(auto& r:s.shots){
        o<<" "<<r.start<<" "<<r.end;
        for(auto x:r.gain)o<<" "<<x;
    }
    return o.str();
}
inline int index(const Scene& s,double t){
    for(size_t i=0;i<s.shots.size();++i)if(t>=s.shots[i].start&&t<s.shots[i].end)return int(i);
    return -1;
}
using Stats=std::array<V,5>;
struct View {
    char* data; int stride,x1,y1,x2,y2;
    float* at(int x,int y)const{
        return reinterpret_cast<float*>(data+ptrdiff_t(y-y1)*stride)+4*(x-x1);
    }
};
inline Stats measure(View image,bool band=false,const M& basis=lms){
    std::vector<double> channels[3];
    int w=image.x2-image.x1,h=image.y2-image.y1;
    require(w>0&&h>0,"Empty input.");
    int total=0;
    for(int y=image.y1+h/20;y<image.y2-h/20;y+=std::max(1,h/96))
    for(int x=image.x1+w/20;x<image.x2-w/20;x+=std::max(1,w/160)){
        ++total;
        auto p=image.at(x,y);
        if(!(p[3]>=.999f) || !usable(p))continue;
        auto v=mul(basis,linear(p));
        if(!std::all_of(v.begin(),v.end(),[](double z){return z>1e-5&&z<65504;}))continue;
        for(int i=0;i<3;++i)channels[i].push_back(std::log2(v[i]));
    }
    require(channels[0].size()>=size_t(std::max(32,total/4)),"Too few usable opaque pixels.");
    Stats out{};int pct[]={10,25,50,75,90};
    for(int i=0;i<3;++i){
        auto& c=channels[i];std::sort(c.begin(),c.end());
        for(int j=0;j<5;++j)out[j][i]=c[(c.size()-1)*pct[j]/100];
        if(band){
            // Integrate the empirical log-LMS quantile over [49%,51%].
            // A sample spans 100 units. Integer overlaps give exact edge
            // weights even when the entire band fits in a single sample.
            const size_t lo=49*c.size(),hi=51*c.size();
            const double anchor=out[2][i];
            double residual=0.;
            for(size_t k=lo/100;k*100<hi;k++){
                const size_t weight=std::min(hi,100*(k+1))-std::max(lo,100*k);
                residual+=double(weight)*(c[k]-anchor);
            }
            out[2][i]=anchor+residual/double(hi-lo);
        }
    }
    return out;
}
inline std::vector<int> samples(Span r){
    std::vector<int> result;
    for(int n:{1,2,3}){
        int t=r.start+int((int64_t(r.end)-r.start)*n/4);
        if(result.empty()||result.back()!=t)result.push_back(t);
    }
    return result;
}
inline double median(std::vector<double> a){
    std::sort(a.begin(),a.end());return a[a.size()/2];
}
template<class Fetch> inline Scene fit(Scene s,Fetch get){
    std::vector<Stats> values;
    for(auto& shot:s.shots){
        std::vector<Stats> frames;
        for(int t:samples(shot))frames.push_back(get(t));
        Stats avg{};
        for(int j=0;j<5;++j)for(int k=0;k<3;++k){
            std::vector<double> v;
            for(auto& f:frames)v.push_back(f[j][k]);
            avg[j][k]=median(v);
            for(double x:v)require(std::abs(x-avg[j][k])<.8,"Changing light or content. Split the scene and retry.");
        }
        values.push_back(avg);
    }
    for(size_t i=0;i<s.shots.size();++i){
        auto& gain=s.shots[i].gain;
        for(int k=0;k<3;++k){
            std::vector<double> d;
            for(int j=0;j<5;++j)d.push_back(values[s.hero][j][k]-values[i][j][k]);
            gain[k]=median(d);
            require(std::abs(gain[k])<=3,"Correction exceeds three stops. Check input transforms.");
            for(double x:d)require(std::abs(x-gain[k])<.6,"Distributions differ too much. Narrow the scene.");
        }
        auto limits=std::minmax_element(gain.begin(),gain.end());
        require(*limits.second-*limits.first<1.25,"Excessive color shift. Check lighting and camera transforms.");
    }
    return s;
}
} // namespace sm
