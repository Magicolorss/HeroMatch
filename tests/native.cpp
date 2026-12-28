#include "Match.hpp"
#include "ofxImageEffect.h"
#include <cassert>
#include <iostream>
#include <dlfcn.h>
using namespace sm;
template<class F> void fails(F action) {
    try { action(); }catch(const std::runtime_error&){return;}
    assert(false);
}
int main(){
    auto bundle=dlopen("dist/HeroMatch.ofx.bundle/Contents/MacOS/HeroMatch.ofx",RTLD_LOCAL|RTLD_NOW);
    assert(bundle);
    auto count=(int(*)())dlsym(bundle,"OfxGetNumberOfPlugins");
    auto plugin=(OfxPlugin*(*)(int))dlsym(bundle,"OfxGetPlugin");
    assert(count && count()==1 && plugin && plugin(0) && !plugin(1));
    assert(std::string(plugin(0)->pluginIdentifier)=="com.magicolors.sceneMatchStudio");
    for(auto x:{-.01,0.,.0078125,.18,1.,10.,300.})assert(std::abs(decode(encode(x))-x)<1e-10);
    auto scene=parse("SM1 1 -100 -10 -10 30 30 40",80);
    assert(index(scene,69)==0 && index(scene,70)==1 && index(scene,110)==2 && index(scene,120)==-1);
    fails([]{parse("SM1 0 0 10 9 20");});
    fails([]{parse("SM1 1 0 10 10 30");});
    fails([]{parse("T1 0 0 10 1 0 0 10 20 0 0 0",0,true);});
    fails([]{parse("T1 0 0 10 0 0 0 10 20 5 0 0",0,true);});
    float ramp[80][4]={};
    for(int i=0;i<80;++i)for(int c=0;c<4;++c)ramp[i][c]=c==3?1:encode((i+1)*.005*(1+.2*c));
    auto ref=measure({(char*)ramp,160,0,0,10,8});
    assert(ref==measure({(char*)&ramp[70],-160,5,9,15,17}));
    auto solved=fit(scene,[&](int t){
        Stats a=ref;
        for(auto& v:a)for(auto& x:v)x+=index(scene,t)-1;
        return a;
    });
    auto saved=parse(serialize(solved),0,true);
    assert(saved.shots[0].gain[1]==1 && saved.shots[1].gain==V{} && saved.shots[2].gain[2]==-1);
    fails([&]{fit(scene,[&](int t){Stats a=ref;if(t==80)a[2][0]+=1.7;return a;});});
    fails([&]{fit(scene,[&](int t){Stats a=ref;if(t<70)a[0][2]+=1;return a;});});
    fails([&]{for(auto& a:ramp)a[3]=0;measure({(char*)ramp,160,0,0,10,8});});
    std::cout<<"Native bundle, transfer, cuts, persistence, fit, negative stride and rejection tests passed.\n";
}
