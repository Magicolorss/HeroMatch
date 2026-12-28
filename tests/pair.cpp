// Chain the two separately loaded OFX bundles at their actual float RGBA boundary.
// The mock host switches the entry point only between disjoint node lifetimes.
#include "Native.hpp"
#include "Signals.hpp"
#include "ofxImageEffect.h"
#include <cassert>
#include <cstdarg>
#include <dlfcn.h>
#include <iostream>
#include <map>
using namespace sm;
#include "ChartsLegacy.hpp"
using EffectHandle=OfxImageEffectHandle;
using Props=OfxPropertySetHandle;
static OfxImageEffectSuiteV1 f{};
static OfxPropertySuiteV1 ps{};
static OfxParameterSuiteV1 pa{};
static OfxPluginEntryPoint* entry=nullptr;
#include "mock.hpp"

namespace {
constexpr int width=320,height=180;
using Pixels=std::vector<float>;
const void* suite(Props,const char* key,int version){
    if(version!=1)return nullptr;
    if(!strcmp(key,kOfxPropertySuite))return &ps;
    if(!strcmp(key,kOfxParameterSuite))return &pa;
    if(!strcmp(key,kOfxImageEffectSuite))return &f;
    return nullptr;
}
struct Bundle {
    void* binary;
    OfxPluginEntryPoint* action;
    Bundle(OfxHost& host,const char* file,const char* id){
        binary=dlopen(file,RTLD_NOW|RTLD_LOCAL);
        if(!binary)throw std::runtime_error(dlerror());
        auto count=reinterpret_cast<int(*)()>(dlsym(binary,"OfxGetNumberOfPlugins"));
        auto get=reinterpret_cast<OfxPlugin*(*)(int)>(dlsym(binary,"OfxGetPlugin"));
        assert(count && count()==1 && get && get(0) && !get(1));
        auto plugin=get(0);
        assert(!strcmp(plugin->pluginIdentifier,id));
        plugin->setHost(&host);
        action=plugin->mainEntry;
        assert(!action(kOfxActionLoad,nullptr,nullptr,nullptr));
    }
    ~Bundle(){
        assert(!action(kOfxActionUnload,nullptr,nullptr,nullptr));
        assert(dlclose(binary)==0);
    }
};
struct Clip:Node {
    Clip(){
        for(auto b:{&src,&dst}){
            b->step=width*16;
            b->storage.resize(width*height*4);
        }
    }
    const Pixels& render(){
        std::fill(dst.storage.begin(),dst.storage.end(),NAN);
        assert(!call(kOfxImageEffectActionRender));
        return dst.storage;
    }
};
void checkPattern(const Pixels& ap,int chart,int variant){
    // Test the old and new families at interior patch coordinates, including
    // signed, nominal-black and above-white samples. Catch reversed rows.
    int cols=chart==5?6:chart==6?14:chart==4?12:chart==3?17:chart==2?7:4;
    int rows=chart==5?4:chart==6?10:8;
    for(int i=0;i<cols*rows;i++){
        int x=(2*(i%cols)+1)*width/(2*cols);
        int y=height-1-(2*(i/cols)+1)*height/(2*rows);
        V expected=chart<signals::count?
            signals::linear(chart,variant,(x+.5)/width,1.-(y+.5)/height):
            patch(chart==5?c24[i]:cSG[i],variant,1.,i%cols,cols);
        for(int k=0;k<3;k++)assert(std::abs(ap[(y*width+x)*4+k]-expected[k])<1.e-7*(1.+std::abs(expected[k])));
    }
}
std::array<Pixels,4> generate(const Bundle& charts,int pattern){
    entry=charts.action;
    Clip source;
    source.values.at("pattern").b=pattern;
    std::array<Pixels,4> frames;
    for(int n=0;n<4;n++){
        source.values.at("variation").b=n;
        source.values.at("encoding").b=0;
        frames[n]=source.render();
        source.values.at("encoding").b=1;
        const auto& ap=source.render();
        checkPattern(ap,pattern,n);
        for(size_t i=0;i<ap.size();i++){
            if(i%4==3)assert(ap[i]==1.f && frames[n][i]==1.f);
            else assert(std::isfinite(ap[i]) && std::abs(encode(ap[i])-frames[n][i])<2.e-6);
        }
    }
    // Exact repeatability after switching both output domain and shot.
    source.values.at("encoding").b=0;
    for(int n:{2,0,3,1}){
        source.values.at("variation").b=n;
        source.args.time+=13;
        assert(source.render()==frames[n]);
    }
    return frames;
}
double distance(const Pixels& a,const Pixels& b){
    double sum=0.;
    for(size_t i=0;i<a.size();i++){
        if(i%4==3)assert(a[i]==1.f && b[i]==1.f);
        else sum+=std::abs(decode(a[i])-decode(b[i]));
    }
    return sum;
}
void verifyBlack(const Pixels& corrected,int chart){
    if(chart>=3)return;
    constexpr int codes[][7]={{48,64,80,940},{48,64,80,399},{32,48,56,64,72,80,96}};
    const int cols=chart==2?7:4;
    for(int i=0;i<cols;i++){
        const int x=(2*i+1)*width/(2*cols),y=height*3/4;
        for(int k=0;k<3;k++){
            const double a=decode(corrected[4*(x+y*width)+k]);
            const double s=chart?std::copysign(std::sqrt(3.*std::abs(a)),a):
                (a<.018?4.5*a:1.099*std::pow(a,.45)-.099);
            assert(std::abs(64.+876.*s-codes[chart][i])<.1);
        }
    }
}
void match(const Bundle& filter,int pattern,const std::array<Pixels,4>& frames,bool bradford){
    entry=filter.action;
    Clip hero;
    hero.values["captureModel"].b=bradford;
    hero.src.storage=frames[0];
    assert(hero.render()==frames[0]);
    hero.click("capture");
    assert(hero.table().substr(0,2)==(bradford?"H6":"H5") && hero.render()==frames[0]);
    // A second copy of the unchanged chart must not introduce a grade.
    Clip identity;
    identity.src.storage=frames[0];
    identity.click("live");
    const auto& unchanged=identity.render();
    for(size_t i=0;i<unchanged.size();i++)assert(std::abs(unchanged[i]-frames[0][i])<2.e-6);
    for(int n=1;n<4;n++){
        Clip target;
        target.src.storage=frames[n];
        target.click("live");
        const Pixels live=target.render();
        assert(target.table().substr(0,2)==(bradford?"A6":"A5"));
        double before=distance(frames[0],frames[n]),after=distance(frames[0],live);
        assert(before>0 && after/before<((bradford || n==2)?.0001:.12));
        target.click("freeze");
        assert(target.table().substr(0,2)==(bradford?"F6":"F3"));
        const Pixels locked=target.render();
        verifyBlack(live,pattern);
        verifyBlack(locked,pattern);
        const auto gains=hm::unpack(target.table()).gains;
        const auto ev=median({gains[0],gains[1],gains[2]});
        constexpr double nominal[]={0,.85,-1.15,.33};
        assert(std::abs(ev-nominal[n])<.01);
        for(size_t i=0;i<live.size();i++)assert(std::abs(locked[i]-live[i])<2.e-6);
        if(n==2){
            // With a pure exposure difference, exposure-only corrects the
            // chart and color-only leaves the difference intact.
            target.values.at("mode").b=1;
            assert(distance(frames[0],target.render())/before<.0001);
            target.values.at("mode").b=2;
            assert(distance(frames[n],target.render())/before<.0001);
        }
        target.values.at("mode").b=0;
        target.args.time+=43;
        assert(target.render()==locked);
        std::cout<<(bradford?"Bradford pair ":"OFX pair ")<<pattern<<" variant "<<n<<" EV "<<ev<<" residual "<<after/before<<'\n';
    }
}
}
int main(int argc,char** argv){
    installSuites(f,ps,pa);
    ps.propGetIntN=[](Props,const char*,int n,int* a){
        assert(n==4);a[0]=a[1]=0;a[2]=width;a[3]=height;return 0;
    };
    ps.propGetPointer=[](Props h,const char*,int,void** p){
        *p=reinterpret_cast<Buffer*>(h)->storage.data();return 0;
    };
    OfxHost host{nullptr,suite};
    Bundle filter(host,argc>1?argv[1]:"dist/HeroMatch.ofx.bundle/Contents/MacOS/HeroMatch.ofx",
        "com.magicolors.sceneMatchStudio");
    Bundle charts(host,argc>2?argv[2]:"dist/HeroMatchCharts.ofx.bundle/Contents/MacOS/HeroMatchCharts.ofx",
        "com.magicolors.heroMatchCharts");
    for(int pattern=0;pattern<7;pattern++){
        const auto frames=generate(charts,pattern);
        match(filter,pattern,frames,false);match(filter,pattern,frames,true);
    }
    std::cout<<"PASS paired Bradford bundles, 21 known-cast comparisons and lock replay\n";
    std::cout<<"PASS paired OFX bundles, seven patterns, two encodings, 21 matches and locks, isolated modes\n";
}
