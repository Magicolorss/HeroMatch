// Black-box exercise of the packaged arm64 entry point, using numeric OpenFX buffers.
#include "Match.hpp"
#include "ofxImageEffect.h"
#include <cassert>
#include <chrono>
#include <cstring>
#include <cstdarg>
#include <iostream>
#include <dlfcn.h>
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
static const void* suite(Props,const char* name,int version){
    if(version!=1)return nullptr;
    if(!strcmp(name,kOfxPropertySuite))return &ps;
    if(!strcmp(name,kOfxParameterSuite))return &pa;
    if(!strcmp(name,kOfxImageEffectSuite))return &f;
    return nullptr;
}
static int width=1920,height=1080;
struct TestClip:Node {
    TestClip(){
        for(auto* b:{&src,&dst}){b->storage.resize(size_t(width)*height*4);b->step=width*16;}
    }
    void render(){assert(!call(kOfxImageEffectActionRender));}
    const float* at(bool output,int x,int y)const{return &(output?dst:src).storage[4*(size_t(y)*width+x)];}
    template<int cols,int rows>void fill(const V (&chart)[cols*rows],int variant){
        std::array<std::array<float,4>,cols*rows> colors;
        for(int i=0;i<cols*rows;++i){
            auto v=patch(chart[i],variant,0,i%cols,cols);
            for(int c=0;c<3;++c)colors[i][c]=float(encode(v[c]));
            colors[i][3]=1.f;
        }
        for(int y=0;y<height;++y){
            auto* line=src.storage.data()+size_t(y)*width*4;
            for(int x=0;x<width;++x)std::memcpy(&line[x*4],colors[(rows-1-y*rows/height)*cols+x*cols/width].data(),16);
        }
    }
};
template<int cols,int rows>void compare(const V (&chart)[cols*rows],bool bradford){
    TestClip h,t;
    h.values["captureModel"].b=bradford;
    h.fill<cols,rows>(chart,0);h.render();h.click("capture");
    assert(h.table().substr(0,2)==(bradford?"H6":"H5"));
    for(int k=1;k<4;++k){
        t.fill<cols,rows>(chart,k);
        t.click("live");t.render();
        assert(t.table().substr(0,2)==(bradford?"A6":"A5"));
        std::vector<float> live=t.dst.storage;
        t.click("freeze");t.render();assert(t.table().substr(0,2)==(bradford?"F6":"F3"));
        for(int i=0;i<cols*rows;++i){
            const int x=(2*(i%cols)+1)*width/(2*cols),y=(2*(rows-1-i/cols)+1)*height/(2*rows);
            std::cout<<rows*cols<<" "<<k<<" "<<i;
            for(auto* array:{h.at(false,x,y),t.at(false,x,y),static_cast<const float*>(live.data()+4*(y*width+x)),t.at(true,x,y)}){
                for(int c=0;c<3;++c)std::cout<<" "<<array[c];
                assert(array[3]==1.f);
            }
            std::cout<<"\n";
        }
    }
}
// Resolve 21.2.2.9 requested the Color page frame followed by a node
// preview at the same time. Check the button path through the loaded OFX.
void previewSequence(){
    width=1280;height=720;
    TestClip h,t;
    h.fill<6,4>(c24,0);h.render();h.click("capture");
    assert(h.table().substr(0,2)=="H5");
    auto resize=[&](int w,int y){
        width=w;height=y;t.src.step=t.dst.step=w*16;
    };
    t.click("live");t.fill<6,4>(c24,2);t.render();t.click("inspect");
    const auto live=t.table(),expected=t.values.at("status").s;
    assert(live.substr(0,2)=="A5" && expected.find("-1.15 EV")!=std::string::npos);
    resize(92,46);
    // Alternate between an unrelated valid preview and a fully transparent
    // one for more than the meter's ring size. Neither may erase the reading.
    for(int i=0;i<10;i++){
        if(i%2)std::fill_n(t.src.storage.begin(),92*46*4,0.f);
        else t.fill<6,4>(c24,1);
        t.render();t.click("inspect");
        assert(t.values.at("status").s==expected);
    }
    t.click("freeze");assert(t.table().substr(0,2)=="F3");
    t.click("inspect");assert(t.values.at("status").s=="Locked"+expected.substr(4));
    // The preview rule must never let invalid main frames or a different
    // timecode reuse a previously valid main reading.
    t.click("live");t.args.time+=1;t.render();t.click("freeze");assert(t.table()==live);
    t.args.time-=1;resize(1280,720);
    std::fill(t.src.storage.begin(),t.src.storage.end(),0.f);
    t.render();t.click("freeze");assert(t.table()==live);
    t.fill<6,4>(c24,2);t.render();t.click("Source");t.click("freeze");assert(t.table()==live);
    // After a source change, a genuinely small input must still work.
    resize(92,46);t.fill<6,4>(c24,1);t.render();t.click("freeze");
    assert(t.table().substr(0,2)=="F3" && t.values.at("status").s.find("+0.85")!=std::string::npos);
    width=1920;height=1080;
    std::cerr<<"PASS Resolve preview sequence, invalid main frame, time, source and small-only input\n";
}

// Exercise the actual installed-code paths with current-time rendering only.
// A headless test host cannot open a Resolve menu or manipulate its UI.
void shotQueueBinary(bool bradford){
    width=320;height=180;
    TestClip h,t;
    h.values["captureModel"].b=bradford;h.fill<6,4>(c24,0);h.render();h.click("groupLive");
    assert(h.table().substr(0,2)==(bradford?"A6":"A5"));
    assert(h.values["status"].s.find("Add Shots")!=std::string::npos);
    t.table()=h.table();
    const auto before=t.table();
    t.fill<6,4>(c24,2);t.values["frameSampling"].b=2;t.values["allFrames"].b=1;
    auto runAt=[&](int at){t.args.time=at;t.render();};
    runAt(7);t.click("scan");for(int at:{6,8,7})runAt(at);
    t.click("freeze");
    assert(t.table()==before && t.values["status"].s.find("3/5")!=std::string::npos);
    t.click("scan");for(int at:{5,6,9,8,7})runAt(at);
    t.click("inspect");assert(t.values["status"].s.find("5/5")!=std::string::npos);
    t.click("freeze");assert(t.table().substr(0,2)==(bradford?"F6":"F3"));
    assert(t.values["status"].s.find("-1.15")!=std::string::npos && h.table()==before);
    width=1920;height=1080;
    std::cerr<<"PASS packaged Add Hero Shot, complete scan and independent lock\n";
}
int main(int argc,char** argv){
    auto binary=dlopen(argc>1?argv[1]:"dist/HeroMatch.ofx.bundle/Contents/MacOS/HeroMatch.ofx",RTLD_NOW|RTLD_LOCAL);
    if(!binary){std::cerr<<dlerror()<<"\n";return 1;}
    auto get=reinterpret_cast<OfxPlugin*(*)(int)>(dlsym(binary,"OfxGetPlugin"));assert(get);
    auto plugin=get(0);assert(plugin && plugin->pluginVersionMajor==1 && plugin->pluginVersionMinor==13);
    entry=plugin->mainEntry;
    installSuites(f,ps,pa);
    ps.propGetIntN=[](Props,const char*,int n,int* b){
        assert(n==4);b[0]=b[1]=0;b[2]=width;b[3]=height;return 0;
    };
    ps.propGetPointer=[](Props h,const char*,int,void** v){*v=reinterpret_cast<Buffer*>(h)->storage.data();return 0;};
    OfxHost host{nullptr,suite};plugin->setHost(&host);assert(!entry(kOfxActionLoad,nullptr,nullptr,nullptr));
    const bool bradford=argc>2 && !strcmp(argv[2],"bradford");
    if(argc>2 && !bradford){
        for(int w:{1920,3840}){
            width=w;height=w*9/16;
            TestClip t;t.fill<14,10>(cSG,0);
            for(auto record:{"F3 -0.9 -0.9 -0.9","F3 0.18 -0.12 0.45"}){
                t.table()=record;t.render();
                std::vector<double> ms;
                for(int i=0;i<7;++i){
                    t.args.time=i;
                    auto start=std::chrono::steady_clock::now();
                    t.render();
                    ms.push_back(std::chrono::duration<double,std::milli>(std::chrono::steady_clock::now()-start).count());
                }
                std::cout<<width<<"x"<<height<<" "<<record<<" median_ms="<<median(ms)<<" check="<<t.at(true,25,25)[1]<<"\n";
            }
        }
    }else{
        std::cout<<std::setprecision(10);
        previewSequence();shotQueueBinary(bradford);
        compare<6,4>(c24,bradford);compare<14,10>(cSG,bradford);
    }
    assert(!entry(kOfxActionUnload,nullptr,nullptr,nullptr));dlclose(binary);
}
