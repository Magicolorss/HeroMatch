// Feed externally generated ACEScct triplets to the built OFX. No film files or codecs.
#include "Match.hpp"
#include "ofxImageEffect.h"
#include <cassert>
#include <cstdarg>
#include <dlfcn.h>
#include <iostream>
#include <map>
using namespace sm;
using EffectHandle=OfxImageEffectHandle;
using Props=OfxPropertySetHandle;
static OfxPluginEntryPoint* entry=nullptr;
#include "mock.hpp"

namespace {
OfxImageEffectSuiteV1 fx{};
OfxPropertySuiteV1 properties{};
OfxParameterSuiteV1 params{};
const void* suite(Props,const char* name,int version){
    if(version!=1)return nullptr;
    if(!strcmp(name,kOfxPropertySuite))return &properties;
    if(!strcmp(name,kOfxImageEffectSuite))return &fx;
    if(!strcmp(name,kOfxParameterSuite))return &params;
    return nullptr;
}
// One 8 x 4 chart made of 4 x 8 cells in the mock host's 32 x 32 RGBA buffer.
void readChart(Node& node){
    for(int patch=0;patch<32;patch++){
        float rgb[3];
        for(float& value:rgb)assert(std::cin>>value && std::isfinite(value));
        for(int y=0;y<8;y++)for(int x=0;x<4;x++){
            float* p=node.src.data+4*(32*(patch/8*8+y)+patch%8*4+x);
            std::copy_n(rgb,3,p);p[3]=1;
        }
    }
}
void measureOutput(Node& node){
    assert(!node.call(kOfxImageEffectActionRender));
    for(int patch=0;patch<32;patch++){
        float* p=node.dst.data+4*(32*(patch/8*8+4)+patch%8*4+2);
        assert(p[3]==1 && std::isfinite(p[0]) && std::isfinite(p[1]) && std::isfinite(p[2]));
        std::cout<<p[0]<<" "<<p[1]<<" "<<p[2]<<"\n";
    }
}
}
int main(int argc,char**argv){
    assert(argc==2 || (argc==3 && std::string(argv[2])=="bradford"));
    const bool bradford=argc==3;
    auto lib=dlopen(argv[1],RTLD_NOW|RTLD_LOCAL);
    if(!lib){std::cerr<<dlerror()<<"\n";return 1;}
    auto get=reinterpret_cast<OfxPlugin*(*)(int)>(dlsym(lib,"OfxGetPlugin"));assert(get);
    auto plugin=get(0);assert(plugin);
    entry=plugin->mainEntry;installSuites(fx,properties,params);
    OfxHost host{nullptr,suite};plugin->setHost(&host);
    assert(!entry(kOfxActionLoad,nullptr,nullptr,nullptr));
    std::cout<<std::setprecision(10);
    {
        Node hero;hero.values["captureModel"].b=bradford;
        readChart(hero);measureOutput(hero);hero.click("capture");
        assert(hero.table().substr(0,2)==(bradford?"H6":"H5"));
        for(int i=0;i<2;i++){
            Node target;
            readChart(target);target.click("live");
            assert(target.table().substr(0,2)==(bradford?"A6":"A5"));
            measureOutput(target);target.click("freeze");
            assert(target.table().substr(0,2)==(bradford?"F6":"F3"));measureOutput(target);
        }
    }
    assert(!entry(kOfxActionUnload,nullptr,nullptr,nullptr));
    dlclose(lib);
}
