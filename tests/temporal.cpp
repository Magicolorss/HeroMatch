// Exercise the actual OFX render, parameter, purge and frame negotiation actions.
// Hosts can advertise temporal access, return the center image for every time,
// or decline temporal reads entirely. Scan tests render genuinely distinct times.
#include "../src/Plugin.cpp"
#include <cassert>
#include <cstdarg>
#include <iostream>
#include "mock.hpp"

namespace {
OfxImageEffectSuiteV1 f{};
OfxPropertySuiteV1 ps{};
OfxParameterSuiteV1 pa{};
int cap=0,missing=-1,held=0;
bool collapse=false;
std::array<Buffer,15> inputs;
std::array<double,2> available{},requested{};
std::vector<int> reads;
Node* active=nullptr;
void (*onSource)(Node&)=nullptr;
void fill(int t,double level){
    auto& a=inputs.at(t);
    a.step=32*16;
    for(int j=0;j<4096;j++)a.data[j]=j%4==3?1.f:float(encode(level));
}
void baseline(double level){
    available={0.,14.};
    missing=-1;
    for(int t=0;t<=14;t++)fill(t,level);
}
void init(bool temporal){
    installSuites(f,ps,pa);
    cap=temporal;
    ps.propGetInt=[](Props q,const char* k,int,int* val){
        if(!strcmp(k,kOfxImageEffectPropTemporalClipAccess)){
            assert(q==reinterpret_cast<Props>(&cap));*val=cap;
        }else *val=reinterpret_cast<Buffer*>(q)->step;
        return 0;
    };
    f.clipGetPropertySet=[](OfxImageClipHandle,Props* out){
        *out=reinterpret_cast<Props>(&available);return 0;
    };
    ps.propGetDoubleN=[](Props q,const char* k,int n,double* a){
        assert(q==reinterpret_cast<Props>(&available) && n==2 && !strcmp(k,kOfxImageEffectPropFrameRange));
        std::copy_n(available.data(),2,a);return 0;
    };
    ps.propSetDoubleN=[](Props out,const char* k,int n,const double* a){
        assert(out==reinterpret_cast<Props>(&requested)&&n==2&&!strcmp(k,"OfxImageClipPropFrameRange_Source"));
        std::copy_n(a,2,requested.data());return 0;
    };
    f.clipGetImage=[](OfxImageClipHandle c,double t,const OfxRectD*,Props* out){
        assert(active);
        if(c==reinterpret_cast<OfxImageClipHandle>(&active->src)){
            assert(t>=available[0] && t<=available[1] && t==std::floor(t));
            reads.push_back(int(t));
            if(t==missing)return int(kOfxStatFailed);
            *out=reinterpret_cast<Props>(&inputs.at(int(collapse?active->args.time:t)));
            if(onSource){
                auto callback=onSource;onSource=nullptr;
                callback(*active);
            }
        }else{
            assert(c==reinterpret_cast<OfxImageClipHandle>(&active->dst));
            *out=reinterpret_cast<Props>(&active->dst);
        }
        ++held;return 0;
    };
    f.clipReleaseImage=[](Props){assert(held>0);--held;return 0;};
    static OfxHost mockHost{reinterpret_cast<Props>(&cap),[](Props,const char* k,int v)->const void*{
        if(v!=1)return nullptr;
        if(!strcmp(k,kOfxImageEffectSuite))return &f;
        if(!strcmp(k,kOfxPropertySuite))return &ps;
        if(!strcmp(k,kOfxParameterSuite))return &pa;
        return nullptr;
    }};
    setHost(&mockHost);
    assert(!entry(kOfxActionLoad,nullptr,nullptr,nullptr));
    assert(temporalHost==temporal);
}
void renderAt(Node& n,int t){
    reads.clear();
    active=&n;n.args.time=t;
    assert(!n.call(kOfxImageEffectActionRender));
    active=nullptr;
    assert(!held);
    assert(!reads.empty()&&reads.front()==t);
    if(!temporalHost||!n.values.at("frameSampling").b)assert(reads.size()==1);
}
void request(Node& n,int t,int lo=-1,int hi=-1){
    n.args.time=t;requested={-1,-1};
    auto r=entry(kOfxImageEffectActionGetFramesNeeded,n.h(),reinterpret_cast<Props>(&n.args),reinterpret_cast<Props>(&requested));
    assert(r==(lo<0?kOfxStatReplyDefault:kOfxStatOK));
    assert(requested[0]==lo && requested[1]==hi);
}
void status(Node& n,const std::string& needle){
    const auto& s=n.values.at("status").s;
    if(s.find(needle)==std::string::npos)std::cerr<<"expected "<<needle<<" in "<<s<<"\n";
    assert(s.find(needle)!=std::string::npos);
}
void radius(Node& n,int r){
    n.values["frameSampling"].b=r;
    n.click("frameSampling");
}
void fixture(Node& h,Node& n,int model){
    baseline(.18);
    h.values["captureModel"].b=model;
    renderAt(h,7);h.click("capture");
    assert(h.table().substr(0,2)==(model?"H6":"H5"));
    n.click("live");radius(n,2);
    baseline(.36);fill(7,.36*std::exp2(.14));
}
void direct(){
    collapse=false;
    Node h,n;
    baseline(.18);
    request(h,7);
    h.click("scan");status(h,"Unchanged");
    radius(h,2);request(h,0,0,2);request(h,7,5,9);request(h,14,12,14);
    radius(h,0);
    fixture(h,n,0);
    renderAt(n,7);assert(reads.size()==5);
    n.click("inspect");status(n,"5/5");status(n,"-1.00 EV");
    n.expect(.18*std::exp2(.14));
    const auto rendered=n.dst.data[0];
    for(int t:{10,1,13,6,12,9,14,4,0,11,8,3,7})renderAt(n,t);
    assert(rendered==n.dst.data[0]);n.click("inspect");status(n,"5/5");
    // The scan fallback must not smooth a genuine temporal result twice.
    n.click("scan");
    for(int t:{5,6,8,9,7})renderAt(n,t);
    n.click("inspect");status(n,"Live |");status(n,"5/5");status(n,"-1.00 EV");
    assert(n.dst.data[0]==rendered);
    radius(n,1);request(n,7,6,8);
    renderAt(n,7);n.click("inspect");status(n,"3/3");status(n,"-1.00 EV");
    radius(n,2);
    // Outer frame 5 belongs to frame 6's native estimate, never to 7's scan.
    // The host loses temporal access on returning to 7. Use 6's uncombined meter.
    radius(n,1);baseline(.36);fill(5,.36*std::exp2(.4));
    renderAt(n,7);n.click("scan");missing=7;renderAt(n,6);missing=-1;
    collapse=true;renderAt(n,7);n.click("inspect");
    status(n,"Scan preview");status(n,"2/3");status(n,"-1.00 EV");
    collapse=false;radius(n,2);baseline(.36);
    // The inner neighbor must block the farther frame on its own side.
    for(int mode=0;mode<4;mode++){
        fill(6,.36);
        if(mode==0)fill(6,1.8);                     // exposure cut
        if(mode==1)fill(6,0.);                      // no valid meter
        if(mode==2)inputs[6].step=1;                // malformed bounds
        if(mode==3)missing=6;                       // no image
        renderAt(n,7);n.click("inspect");status(n,"3/5");
        assert(std::find(reads.begin(),reads.end(),5)==reads.end());
    }
    baseline(.36);renderAt(n,0);n.click("inspect");status(n,"3/5");
    renderAt(n,14);n.click("inspect");status(n,"3/5");
    available={6.,7.};request(n,7,6,7);renderAt(n,7);n.click("inspect");status(n,"2/5");
    available={7.,7.};renderAt(n,7);n.click("inspect");status(n,"1/5");
    n.click("freeze");status(n,"Unchanged");assert(n.table().front()=='A');
    baseline(.36);renderAt(n,7);n.click("freeze");status(n,"5/5");
    const auto lock=n.table();assert(lock.rfind("F3 ",0)==0);
    assert(!n.call(kOfxActionPurgeCaches));
    Node reopened;reopened.table()=lock;
    baseline(.18);renderAt(reopened,13);reopened.expect(.09);
    radius(h,2);renderAt(h,7);h.click("capture");status(h,"5/5");
    fill(7,0.);renderAt(h,7);h.click("capture");status(h,"Unchanged");
    assert(!session);
}
void fullWindow(bool duplicates,int model){
    collapse=duplicates;
    for(int r:{1,2}){
        Node h,t;fixture(h,t,model);radius(t,r);
        t.values["allFrames"].b=1;t.click("allFrames");
        const auto live=t.table();
        renderAt(t,7);t.click("scan");renderAt(t,6);renderAt(t,7);
        const auto original=t.dst.data[0];
        t.click("inspect");status(t,"Need all");status(t,r==1?"2/3":"2/5");
        for(const auto* action:{"freeze","match","groupLive","capture"}){
            t.click(action);status(t,"Unchanged");status(t,"Need all");assert(t.table()==live);
        }
        assert(!session);
        renderAt(t,7);assert(t.dst.data[0]==original);
        t.click("scan");
        for(int offset=-r;offset<=r;++offset)if(offset)renderAt(t,7+offset);
        renderAt(t,7);t.click("inspect");status(t,"Freeze to apply");
        t.click("freeze");status(t,"Locked");status(t,r==1?"3/3":"5/5");
        auto lock=t.table();t.values["allFrames"].b=0;t.click("allFrames");
        renderAt(t,7);assert(t.table()==lock);

        Node hero;hero.values["captureModel"].b=model;
        radius(hero,r);hero.values["allFrames"].b=1;
        renderAt(hero,7);hero.click("scan");renderAt(hero,8);renderAt(hero,7);
        hero.click("inspect");status(hero,"Hero pending");assert(hero.table().empty()&&!session);
        hero.click("scan");
        for(int offset=-r;offset<=r;++offset)if(offset)renderAt(hero,7+offset);
        renderAt(hero,7);hero.click("inspect");status(hero,"Hero ready");assert(hero.table().empty()&&!session);
        hero.click("capture");assert(hero.table().front()=='H' && session);
        hero.click("groupLive");assert(hero.table().front()=='A' && session);
        radius(t,0);t.values["allFrames"].b=1;renderAt(t,7);
        t.click("match");status(t,"Locked");
    }
}
void lifecycle(bool duplicates,int model){
    collapse=duplicates;
    Node h,n;fixture(h,n,model);
    const auto live=n.table();
    for(bool aborted:{false,true}){
        renderAt(n,7);n.click("scan");
        for(int t:{5,6,9,8,7})renderAt(n,t);
        n.click("inspect");status(n,"5/5");
        auto abort=f.abort;
        if(aborted)f.abort=[](EffectHandle){return 1;};
        else fill(7,0.);
        renderAt(n,7);
        f.abort=abort;fill(7,.36*std::exp2(.14));
        renderAt(n,7);n.click("inspect");status(n,"1/5");
        n.click("freeze");assert(n.table()==live);
    }
    // A time request that started before a new scan must not count as its neighbor.
    onSource=[](Node& node){node.args.time=7;node.click("scan");node.args.time=6;};
    renderAt(n,6);renderAt(n,7);n.click("inspect");status(n,"1/5");
    radius(n,0);
    for(int action:{0,1,2}){
        switch(action){
            case 0:onSource=[](Node& node){assert(!node.call(kOfxActionPurgeCaches));};break;
            case 1:onSource=[](Node& node){node.click("Source");};break;
            case 2:onSource=[](Node& node){node.click("sampleArea");};break;
        }
        renderAt(n,7);n.click("freeze");assert(n.table()==live);status(n,"Unchanged");
        renderAt(n,7);n.click("freeze");assert(n.table().front()=='F');
        n.table()=live;
    }
}
void fallback(bool duplicates,int model){
    collapse=duplicates;
    Node h,n;
    fixture(h,n,model);
    if(!temporalHost)request(n,7);
    for(int t:{5,6,8,9,7})renderAt(n,t);
    n.click("inspect");status(n,"1/5");status(n,"-1.14 EV");
    n.expect(.18);
    auto live=n.table();
    n.click("freeze");assert(n.table()==live);status(n,"Unchanged");
    n.click("scan");
    // An off-path render before returning to center invalidates the whole scan.
    for(int t:{6,12,7})renderAt(n,t);
    n.click("freeze");assert(n.table()==live);status(n,"Unchanged");
    n.click("inspect");status(n,"1/5");status(n,"Scan Frames");
    n.click("scan");for(int t:{6,8,7})renderAt(n,t);
    n.click("clear");assert(n.table().empty());n.table()=live;renderAt(n,7);
    n.click("freeze");assert(n.table()==live);status(n,"Unchanged");
    n.click("scan");
    // Repeated frames must not inflate the count or reuse pre-arm neighbors.
    for(int t:{6,6,6,7,7})renderAt(n,t);
    n.click("inspect");status(n,"Scan");status(n,"2/5");status(n,"-1.07 EV");
    // A completed partial scan must not silently acquire more time samples.
    renderAt(n,7);n.click("inspect");status(n,"2/5");
    n.click("scan");
    for(int t:{9,9,5,5,8,8,6,6,7,7})renderAt(n,t);
    n.click("inspect");status(n,"Scan");status(n,"5/5");status(n,"-1.00 EV");
    n.expect(.18); // scanning never changes a live render
    n.click("freeze");status(n,"5/5");
    auto lock=n.table();assert(lock.substr(0,2)==(model?"F6":"F3"));
    Node restored;restored.table()=lock;renderAt(restored,6);restored.expect(.18);
    n.table()=live;n.click("scan");
    for(int t:{9,8,6,5,7})renderAt(n,t);
    n.click("inspect");status(n,"5/5");status(n,"-1.00 EV");
    meters.at(n.h()).scan.started-=std::chrono::seconds(61);
    n.click("inspect");status(n,"1/5");n.click("freeze");assert(n.table()==live);
    n.click("scan");for(int t:{6,8,7})renderAt(n,t);
    n.click("inspect");status(n,"3/5");
    assert(!n.call(kOfxActionPurgeCaches));
    renderAt(n,7);n.click("freeze");assert(n.table()==live);
    n.click("scan");for(int t:{5,6,9,8,7})renderAt(n,t);
    n.click("Source");renderAt(n,7);n.click("inspect");status(n,"1/5");
    n.click("scan");for(int t:{5,6,9,8,7})renderAt(n,t);
    fill(6,0.);renderAt(n,6);renderAt(n,7);n.click("inspect");status(n,"1/5");
    fill(6,.36);n.click("scan");for(int t:{5,6,9,8,7})renderAt(n,t);
    fill(7,.39);renderAt(n,7);n.click("inspect");status(n,"1/5");
    n.click("scan");renderAt(n,6);meters.at(n.h()).scan.started-=std::chrono::seconds(10);
    renderAt(n,7);n.click("inspect");status(n,"1/5");
    // After a good time sample, an invalid or cancelled re-render of the
    // center is authoritative. Do not fall back to the old scan data.
    fill(7,0.);renderAt(n,7);n.click("freeze");assert(n.table()==live);status(n,"Unchanged");
    fill(7,.36*std::exp2(.14));renderAt(n,7);
    auto savedAbort=f.abort;
    f.abort=[](EffectHandle){return 1;};
    renderAt(n,7);n.click("freeze");assert(n.table()==live);status(n,"Unchanged");
    f.abort=savedAbort;
    fill(6,0.);radius(n,1);renderAt(n,7);n.click("inspect");status(n,"1/3");
    n.click("scan");for(int t:{8,6,7})renderAt(n,t);
    n.click("capture");status(n,"2/3");assert(n.table().front()=='H');
    n.click("groupLive");status(n,"2/3");assert(n.table().front()=='A');
    n.values["sampleArea"].b=2;n.click("sampleArea");
    renderAt(n,7);n.click("groupLive");status(n,"Unchanged");assert(!session);
    // A stale cancel must not leave the session hero available for a new match.
    Node unarmed;unarmed.click("live");assert(unarmed.table().empty());
}
}
int main(){
    {
        Stats good{},bad{};
        bad[2][1]=NAN;
        hm::Window values;
        assert(!values.add(bad)&&!values.result());
        assert(values.add(good));
        bad[2][1]=INFINITY;
        assert(!values.add(bad)&&values.n==1);
        // An older callback at a repeated neighbor must not revive the
        // reading made invalid by a newer aborted attempt at the same time.
        Meter m;
        hm::MeterInfo info;info.radius=1;info.count[2]=1;
        m.arm(7,0,1);
        auto old=m.begin(6,32,32);
        m.begin(6,32,32);
        m.finish(old,6,good,{},0,{},{},info);
        m.finish(m.begin(7,32,32),7,good,{},0,{},{},info);
        assert(!m.sampled(7,5,0,1,info));
    }
    for(bool supported:{true,false}){
        init(supported);
        if(supported)direct();
        for(int model:{0,1}){lifecycle(supported,model);fullWindow(supported,model);fallback(supported,model);}
        assert(meters.empty() && held==0);
        assert(!entry(kOfxActionUnload,nullptr,nullptr,nullptr));
    }
    std::cout<<"PASS require all frames, hero readiness, partial scan blocks and single-frame compatibility\n";
    std::cout<<"PASS current render generation, interrupted center and reentrant purge\n";
    std::cout<<"PASS raw samples only, interrupted scan and clear invalidate readings\n";
    std::cout<<"PASS temporal requests, cuts, fallback scans, purge, duplicate buffers and lock replay\n";
}
