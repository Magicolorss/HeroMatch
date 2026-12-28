// Exercise the packaged OFX through its public entry point. The mock supplies
// numeric ACEScct buffers at timeline frame numbers, one current time per render.
// Copying parameter maps models independent clip versions, not Resolve's Lua API.
#include "Match.hpp"
#include "ofxImageEffect.h"
#include <cassert>
#include <cstdarg>
#include <dlfcn.h>
#include <iostream>
#include <map>
#include <memory>
using namespace sm;
using EffectHandle=OfxImageEffectHandle;
using Props=OfxPropertySetHandle;
static OfxPluginEntryPoint* entry=nullptr;
#include "mock.hpp"

namespace {
OfxImageEffectSuiteV1 fx{};
OfxPropertySuiteV1 ps{};
OfxParameterSuiteV1 pa{};
int fps=0,held=0;
const void* suite(Props,const char* key,int version){
    if(version!=1)return nullptr;
    if(!strcmp(key,kOfxImageEffectSuite))return &fx;
    if(!strcmp(key,kOfxPropertySuite))return &ps;
    if(!strcmp(key,kOfxParameterSuite))return &pa;
    return nullptr;
}
constexpr int shots=12;
using Pixels=std::array<float,32*32*4>;
using Settings=std::map<std::string,Param>;
double peakStops=0.,peakAP1=0.;
int locks=0,restores=0;

// Fixed AP1-to-cone matrices (CAT16 and Bradford times AP1-to-XYZ).
// Generate the casts independently of HeroMatch's metering and solver.
constexpr M cat16={{{.443117551951,.491835074527,.045590658697},
                    {.161829374742,.778522751996,.071903715465},
                    {.006635548948,.036589450593,.965284970706}}};
constexpr M bradford={{{.666384216087,.298867145260,-.008962244719},
                       {-.030713810061,1.054658178901,.011904430259},
                       {.001382141419,-.036780906113,1.042643106751}}};
constexpr V patches[]={{.003,.003,.003},{.018,.022,.028},{.09,.09,.09},{.18,.18,.18},
    {.36,.36,.36},{.78,.78,.78},{1.45,1.38,1.22},{.38,.23,.16},
    {.09,.05,.035},{.34,.18,.11},{.11,.24,.13},{.065,.11,.32},
    {.32,.11,.24},{.18,.33,.36},{.46,.37,.15},{.23,.15,.32}};
V scale(const M& basis,V sample,V stops){
    auto cone=mul(basis,sample);
    for(int c=0;c<3;++c)cone[c]*=std::exp2(stops[c]);
    return mul(inverse(basis),cone);
}
V drift(double x){return {.9*x,x,1.1*x};}
V cast(int i,double change){
    const double exposure=(i%2?1.:-1.)*(.42+i*.073);
    const double tint=(i%3?1.:-1.)*(.08+i*.009);
    const auto d=drift(change);
    return {exposure+tint+d[0],exposure+d[1],exposure-.75*tint+d[2]};
}
// An empty expected value is used for the hero's bypass and the original
// grade snapshot. Every Live, locked and reloaded result has an AP1 oracle.
void render(Node& n,int frame,const M& basis,V input,const V* expected=nullptr,int motion=0){
    n.args.time=frame;
    V signal[16],reference[16];
    for(int p=0;p<16;++p){
        signal[p]=scale(basis,patches[p],input);
        if(expected)reference[p]=scale(basis,patches[p],*expected);
    }
    auto patch=[&](int p){return ((p%32)/8+4*(p/256)+motion)%16;};
    for(int p=0;p<1024;++p){
        auto q=n.src.data+4*p;
        for(int c=0;c<3;++c)q[c]=float(encode(signal[patch(p)][c]));
        q[3]=p%37==0 ? .35f : p%47==0 ? 0.f : 1.f;
    }
    Pixels before;
    std::memcpy(before.data(),n.src.data,sizeof(n.src.data));
    std::fill_n(n.dst.data,before.size(),NAN);
    assert(!n.call(kOfxImageEffectActionRender) && held==0);
    assert(!std::memcmp(before.data(),n.src.data,sizeof(n.src.data)));
    for(int p=0;p<1024;++p){
        const float *src=n.src.data+4*p,*out=n.dst.data+4*p;
        assert(out[3]==src[3]);
        if(src[3]<1.f){assert(!std::memcmp(src,out,4*sizeof(float)));continue;}
        for(int c=0;c<3;++c){
            assert(std::isfinite(out[c]));
            if(expected){
                const double error=std::abs(decode(out[c])-reference[patch(p)][c]);
                assert(error<1.e-5);
                peakAP1=std::max(peakAP1,error);
            }
        }
    }
}
void status(const Node& node,const std::string& text){
    const auto& actual=node.values.at("status").s;
    if(actual.find(text)==std::string::npos)std::cerr<<"Expected "<<text<<" in "<<actual<<"\n";
    assert(actual.find(text)!=std::string::npos);
}
void checkLock(Node& n,const char* tag,V source,V hero){
    std::istringstream read(n.table());
    std::string kind;
    assert(read>>kind && kind==tag);
    for(int c=0;c<3;++c){
        double gain=0.;
        assert(read>>gain);
        const double error=std::abs(gain-(hero[c]-source[c]));
        assert(error<1.e-5);
        peakStops=std::max(peakStops,error);
    }
    read>>std::ws;assert(read.eof());
    ++locks;
}

void timeline(int rate){
    fps=rate;
    // Three-second clips starting at 01:00:00:00, sampled one second in.
    auto center=[&](int i){return (3601+3*(i+1))*rate;};
    std::array<std::unique_ptr<Node>,shots> targets;
    std::array<Settings,shots> originals;
    std::array<Pixels,shots> saved;
    for(int i=0;i<shots;++i){
        targets[i]=std::make_unique<Node>();
        auto& n=*targets[i];
        const auto g=std::to_string((i+1)*.025);
        n.table()="F3 "+g+" "+g+" "+g;
        n.values["strength"].d=.5;
        originals[i]=n.values;
        render(n,center(i),cat16,cast(i,0));
        std::memcpy(saved[i].data(),n.dst.data,sizeof(n.dst.data));
    }

    // For ±1 the median changes relative to the center, and ±2 changes
    // it again. The five inputs vary in both brightness and chromaticity.
    constexpr double heroAt[]={.08,-.03,-.12,.04,0.};
    constexpr double shotAt[]={-.14,.04,.16,-.09,0.};
    constexpr double heroMedian[]={-.12,-.03,0.},shotMedian[]={.16,.04,0.};
    for(bool brad:{false,true})for(int radius:{0,1,2}){
        const auto& basis=brad?bradford:cat16;
        const auto reference=drift(heroMedian[radius]);
        const auto frames=std::to_string(2*radius+1);
        const auto count=frames+"/"+frames+" fr";
        const std::vector<int> offsets=radius==2?std::vector<int>{-2,-1,2,1,0}:
            radius==1?std::vector<int>{-1,1,0}:std::vector<int>{};
        Node hero;
        hero.values["captureModel"].b=brad;
        hero.values["frameSampling"].b=radius;
        hero.values["allFrames"].b=1;
        render(hero,center(-1),basis,drift(heroAt[2]));
        if(radius)hero.click("scan");
        for(int d:offsets)render(hero,center(-1)+d,basis,drift(heroAt[d+2]));
        hero.click("groupLive");
        const auto live=hero.table();
        assert(live.substr(0,3)==(brad?"A6 ":"A5 "));
        if(radius)status(hero,count);
        for(int i=0;i<shots;++i){
            auto& n=*targets[i];
            n.values=hero.values;
            assert(!n.call(kOfxActionPurgeCaches));
            render(n,center(i),basis,cast(i,shotAt[2]),&reference);
            if(radius){
                n.click("freeze");assert(n.table()==live);
                n.click("scan");
            }
        }
        // Interleave scan frames. One instance must never receive the
        // statistics or correction of a neighboring timeline item.
        for(int d:offsets)for(int i=0;i<shots;++i)
            render(*targets[i],center(i)+d,basis,cast(i,shotAt[d+2]),&reference);
        std::array<Settings,shots> locked;
        for(int i=0;i<shots;++i){
            auto& n=*targets[i];
            n.click("inspect");status(n,radius?"Scan preview":"Live");
            if(radius)status(n,count);
            n.click("freeze");status(n,"Locked");
            if(radius)status(n,count);
            checkLock(n,brad?"F6":"F3",cast(i,shotMedian[radius]),reference);
            locked[i]=n.values;
            assert(hero.table()==live);
            for(int j=0;j<shots;++j)
                assert(targets[j]->table()==(j<=i?locked[j].at("table").s:live));
        }
        // Destroy and re-create each effect, replay a different frame on
        // the held grade, then put back the original parameter snapshot.
        for(int i=shots-1;i>=0;--i){
            targets[i].reset();
            targets[i]=std::make_unique<Node>();
            auto& n=*targets[i];
            n.values=locked[i];
            const double later=i%2?.21:-.18;
            const auto expected=drift(later+heroMedian[radius]-shotMedian[radius]);
            render(n,center(i)+rate,basis,cast(i,later),&expected,3);
            assert(n.table()==locked[i].at("table").s);
            n.values=originals[i];
            assert(!n.call(kOfxActionPurgeCaches));
            render(n,center(i),cat16,cast(i,0));
            assert(!std::memcmp(saved[i].data(),n.dst.data,sizeof(n.dst.data)));
            ++restores;
        }
    }
}
} // namespace

int main(int argc,char** argv){
    if(argc>2)return 2;
    auto binary=dlopen(argc>1?argv[1]:"dist/HeroMatch.ofx.bundle/Contents/MacOS/HeroMatch.ofx",RTLD_NOW|RTLD_LOCAL);
    if(!binary){std::cerr<<dlerror()<<"\n";return 1;}
    auto get=reinterpret_cast<OfxPlugin*(*)(int)>(dlsym(binary,"OfxGetPlugin"));
    assert(get && get(0) && !get(1));
    auto plugin=get(0);
    assert(!strcmp(plugin->pluginIdentifier,"com.magicolors.sceneMatchStudio"));
    entry=plugin->mainEntry;
    installSuites(fx,ps,pa);
    fx.clipGetImage=[](OfxImageClipHandle c,double,const OfxRectD*,Props* out){
        *out=reinterpret_cast<Props>(c);++held;return 0;
    };
    fx.clipReleaseImage=[](Props){assert(held>0);--held;return 0;};
    ps.propGetDouble=[](Props q,const char* key,int,double* out){
        *out=!strcmp(key,kOfxImageEffectPropFrameRate)?fps:reinterpret_cast<Args*>(q)->time;
        return 0;
    };
    OfxHost host{nullptr,suite};plugin->setHost(&host);
    assert(!entry(kOfxActionLoad,nullptr,nullptr,nullptr));
    timeline(24);timeline(25);
    assert(locks==144 && restores==144 && held==0);
    assert(!entry(kOfxActionUnload,nullptr,nullptr,nullptr));
    assert(!dlclose(binary));
    std::cout<<"PASS twelve independent targets, 24/25 fps frame clocks, CAT16/Bradford, 1/3/5 frames, "
             <<locks<<" locks and "<<restores<<" simulated restores, peak stops "<<peakStops
             <<", peak linear AP1 error "<<peakAP1<<"\n";
}
