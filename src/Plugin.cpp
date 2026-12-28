#include "Native.hpp"
#include "Render.hpp"
#include "Adaptation.hpp"
#include "Temporal.hpp"
#include "ofxImageEffect.h"
#include "Match.hpp"
#include <map>
#include <mutex>
#include <cstring>
#include <memory>
#include <cstdio>
#include <chrono>
#include <atomic>
#ifdef HM_MAC_PANEL
void openGroupPanel();
void openScanPanel(int radius);
#endif
#include "OfxSupport.hpp"
namespace {
std::string read(EffectHandle h,const char* name,double t){
    char* v=nullptr;check(params->paramGetValueAtTime(param(h,name),t,&v));return v?v:"";
}
bool temporalHost=false;
void describe(EffectHandle h){
    if(temporalHost)p->propSetInt(props(h),kOfxImageEffectPropTemporalClipAccess,0,1);
    describeEffect(h,"HeroMatch","ACEScct / AP1. Put HeroMatch on a connected Clip node. Press Add Hero Shot, then Add Shots in the panel.");
}
void context(EffectHandle h){
    clips(h,temporalHost);
    Props page;check(params->paramDefine(set(h),kOfxParamTypePage,"HeroMatch",&page));int index=0;
    const char* parent=nullptr;
    auto add=[&](const char* id,const char* label,const char* type){
        Props a;check(params->paramDefine(set(h),type,id,&a));p->propSetString(a,kOfxPropLabel,0,label);

        if(std::strcmp(id,"table") && std::strcmp(id,"request") && std::strcmp(id,"fixture"))
        {
            p->propSetString(page,kOfxParamPropPageChild,index++,id);
            if(parent)p->propSetString(a,kOfxParamPropParent,0,parent);
        }
        p->propSetInt(a,kOfxParamPropAnimates,0,0);return a;
    };

    auto module=[&](const char* id,const char* label,bool expanded){
        parent=nullptr;
        Props box=add(id,label,kOfxParamTypeGroup);
        p->propSetInt(box,kOfxParamPropGroupOpen,0,expanded);
        parent=id;
    };
    auto button=[&](const char* id,const char* label,const char* hint){
        Props b=add(id,label,kOfxParamTypePushButton);
        p->propSetString(b,kOfxParamPropHint,0,hint);
    };
    button("groupLive","Add Hero Shot","Capture this frame and open the shot list. Choose Add Shots in the panel. If it stays closed, open Workspace > Scripts > HeroMatch Live.");
    Props state=add("status","Status",kOfxParamTypeString);
    p->propSetString(state,kOfxParamPropStringMode,0,kOfxParamStringIsLabel);
    p->propSetString(state,kOfxParamPropDefault,0,"Ready | Add Hero Shot");
    p->propSetInt(state,kOfxParamPropEnabled,0,0);
    p->propSetInt(state,kOfxParamPropEvaluateOnChange,0,0);
    p->propSetString(state,kOfxParamPropHint,0,"Live changes with the frame. Locked holds one correction. The panel checks clip versions, not pixel accuracy.");
    module("refControls","01   Sampling and freeze",false);
    Props area=add("sampleArea","Sample area",kOfxParamTypeChoice);
    p->propSetInt(area,kOfxParamPropDefault,0,0);
    int option=0;
    for(auto label:{"Full frame","Center half","Center quarter","Left third","Right third"})
        check(p->propSetString(area,kOfxParamPropChoiceOption,option++,label));
    p->propSetString(area,kOfxParamPropHint,0,"Meter this part of the input and correct the whole frame. Capture the hero again to change its reference. Locked grades do not move.");
    Props frames=add("frameSampling","Frame sampling",kOfxParamTypeChoice);
    p->propSetInt(frames,kOfxParamPropDefault,0,0);
    option=0;
    for(auto label:{"Single frame","3 frames","5 frames"})
        check(p->propSetString(frames,kOfxParamPropChoiceOption,option++,label));
    p->propSetString(frames,kOfxParamPropHint,0,"On the Color page, press Scan Frames before capture or freeze. Live evaluates one frame. Check Match shows the scan estimate until you freeze it.");
    Props full=add("allFrames","Require all frames",kOfxParamTypeBoolean);
    p->propSetInt(full,kOfxParamPropDefault,0,0);
    p->propSetInt(full,kOfxParamPropEvaluateOnChange,0,0);
    p->propSetString(full,kOfxParamPropHint,0,"Require 3/3 or 5/5 to capture a hero or lock a match. Off accepts at least two usable frames. Live playback and saved locks stay unchanged.");
    button("scan","Scan Frames","Stay parked while the playhead scans nearby frames. When it returns, capture a hero or freeze the target within one minute. The scan alone never changes Live output.");
    button("inspect","Check Match","Check hero scan readiness or read the target correction. The grade stays unchanged.");
    button("freeze","Freeze Live Match","Lock the checked scan or single frame against the embedded hero. A scan expires 60 seconds after starting.");
    module("mixControls","02   Correction",false);
    Props mode=add("mode","Match mode",kOfxParamTypeChoice);
    p->propSetInt(mode,kOfxParamPropDefault,0,0);
    option=0;
    for(auto label:{"Exposure + balance","Exposure only","Balance only"})
        check(p->propSetString(mode,kOfxParamPropChoiceOption,option++,label));
    p->propSetString(mode,kOfxParamPropHint,0,"Isolate exposure or color without losing the other slider. Choose on the hero before a pass or on a single target.");
    for(auto item:{std::pair{"strength","Match strength"},std::pair{"exposure","Exposure"},std::pair{"balance","Color balance"}}){
        Props d=add(item.first,item.second,kOfxParamTypeDouble);
        const char* tip=!std::strcmp(item.first,"strength") ? "0 passes through the original. 1 applies the full correction." :
            (!std::strcmp(item.first,"exposure") ? "Adjust only the common exposure correction." : "Adjust color balance separately from exposure.");
        p->propSetString(d,kOfxParamPropHint,0,tip);
        p->propSetInt(d,kOfxParamPropDigits,0,2);
        p->propSetDouble(d,kOfxParamPropIncrement,0,.01);
        for(auto key:{kOfxParamPropDefault,kOfxParamPropMax,kOfxParamPropDisplayMax})
            p->propSetDouble(d,key,0,1.);
        for(auto key:{kOfxParamPropMin,kOfxParamPropDisplayMin})p->propSetDouble(d,key,0,0.);
    }
    Props skin=add("skin","Skin protection",kOfxParamTypeDouble);
    p->propSetString(skin,kOfxParamPropHint,0,"Reduce color changes on skin-like colors and retain exposure. Other warm objects can qualify. Start near 0.35 and compare on scopes.");
    for(auto k:{kOfxParamPropDefault,kOfxParamPropMin,kOfxParamPropDisplayMin})p->propSetDouble(skin,k,0,0.);
    for(auto k:{kOfxParamPropMax,kOfxParamPropDisplayMax})p->propSetDouble(skin,k,0,1.);
    p->propSetInt(skin,kOfxParamPropDigits,0,2);
    p->propSetDouble(skin,kOfxParamPropIncrement,0,.01);
    module("reviewControls","03   Review",false);
    Props method=add("captureModel","Capture model",kOfxParamTypeChoice);
    p->propSetInt(method,kOfxParamPropDefault,0,0);
    check(p->propSetString(method,kOfxParamPropChoiceOption,0,"CAT16"));
    check(p->propSetString(method,kOfxParamPropChoiceOption,1,"Bradford"));
    p->propSetString(method,kOfxParamPropHint,0,"For the next hero capture. CAT16 is the default. Try Bradford for a known Bradford cast. Existing Live and Locked matches keep their own model.");
    Props strict=add("strict","Strict review",kOfxParamTypeBoolean);
    p->propSetInt(strict,kOfxParamPropDefault,0,1);
    p->propSetString(strict,kOfxParamPropHint,0,"Reject mismatched tonal distributions. Live mode bypasses rejected frames.");
    Props gentle=add("softReview","Soft review",kOfxParamTypeBoolean);
    p->propSetInt(gentle,kOfxParamPropDefault,0,0);
    p->propSetString(gentle,kOfxParamPropHint,0,"Optional. Reduce live jumps near rejection limits. Freeze stores the same softened correction.");
    module("manualControls","04   Manual match",false);
    button("capture","Save reference only","Manual matching only. To open the shot list, use Add Hero Shot.");
    button("match","Match Shot","Lock one correction using this frame and the captured hero.");
    button("live","Live Match","Embed the session hero for automatic per-frame matching. Copy this node to other shots.");
    button("recall","Recall Hero","Restore the reference from this hero or live node after opening a project.");
    button("clear","Clear This Match","Bypass this node and forget the session hero. Other grades stay intact. Capture or recall a hero to match again.");
    parent=nullptr;
    for(auto key:{"table","request","fixture"}){
        Props a=add(key,key,kOfxParamTypeString);
        p->propSetString(a,kOfxParamPropDefault,0,"");
        p->propSetInt(a,kOfxParamPropSecret,0,1);
        p->propSetInt(a,kOfxParamPropPersistant,0,std::strcmp(key,"request")!=0);
        p->propSetInt(a,kOfxParamPropEvaluateOnChange,0,1);
    }
}


}

#include "ChartsLegacy.hpp"
namespace {
double slider(EffectHandle h,const char* key,double t){
    double v=1.;check(params->paramGetValueAtTime(param(h,key),t,&v));require(std::isfinite(v),"Invalid slider.");return std::clamp(v,0.,1.);
}

int radiusOf(EffectHandle h,double t){
    int n=0;
    check(params->paramGetValueAtTime(param(h,"frameSampling"),t,&n));
    require(n>=0&&n<=2,"Invalid frame sampling.");
    return n;
}
std::array<double,2> bounds(EffectHandle h,double t,int radius){
    std::array<double,2> range={t-radius,t+radius};
    if(!radius || !temporalHost)return {t,t};
    OfxImageClipHandle source=nullptr;
    Props cp=nullptr;
    if(fx->clipGetHandle(h,"Source",&source,&cp)!=kOfxStatOK)return {t,t};
    if(!cp && fx->clipGetPropertySet)fx->clipGetPropertySet(source,&cp);
    double r[2]{};
    if(cp && p->propGetDoubleN &&
       p->propGetDoubleN(cp,kOfxImageEffectPropFrameRange,2,r)==kOfxStatOK &&
       std::isfinite(r[0]) && std::isfinite(r[1]) && r[0]<=r[1]){
        if(t<r[0] || t>r[1])return {t,t};
        range[0]=std::max(r[0],range[0]);range[1]=std::min(r[1],range[1]);
    }
    return range;
}
OfxStatus frameRequest(EffectHandle h,Props in,Props out){
    if(!temporalHost || !p->propSetDoubleN || !in || !out)return kOfxStatReplyDefault;
    const double t=timeOf(in);
    if(!std::isfinite(t))return kOfxStatReplyDefault;
    const int radius=radiusOf(h,t);
    if(!radius)return kOfxStatReplyDefault;
    const auto range=bounds(h,t,radius);
    return p->propSetDoubleN(out,"OfxImageClipPropFrameRange_Source",2,range.data())==kOfxStatOK ?
           kOfxStatOK:kOfxStatReplyDefault;
}
void combineFrames(EffectHandle h,double t,View center,int area,
                   std::array<std::optional<Stats>*,4> data,hm::MeterInfo& info){
    const auto range=bounds(h,t,info.radius);
    std::array<hm::Window,4> windows{};
    for(int i=0;i<4;++i)if(*data[i])windows[i].add(data[i]->value());
    for(int side:{-1,1}){
        bool open[4]{};
        for(int i=0;i<4;++i)open[i]=windows[i].n>0;
        for(int step=1;step<=info.radius;step++){
            const double when=t+step*side;
            if(when<range[0] || when>range[1] || fx->abort(h))break;
            if(!open[0]&&!open[1]&&!open[2]&&!open[3])break;
            try{
                Image other(h,"Source",when);
                auto raw=other.view();
                if(raw.data==center.data || !other.complete(raw)||raw.x1!=center.x1||raw.x2!=center.x2||
                    raw.y1!=center.y1||raw.y2!=center.y2)break;
                auto v=hm::area(raw,area);
                for(int i=0;i<4;i++)if(open[i]){
                    try {open[i]=windows[i].add(hm::profileSample(v,3+i));}
                    catch(const std::runtime_error&){open[i]=false;}
                }
            }catch(const std::runtime_error&){break;}
        }
    }
    for(int i=0;i<4;++i){
        info.count[i]=windows[i].n;
        *data[i]=windows[i].result();
    }
}
std::string meterSuffix(const hm::MeterInfo& info,int version){
    if(!info.radius)return {};
    return " | "+std::to_string(info.count.at(version-3))+"/"+std::to_string(2*info.radius+1)+" fr";
}
struct Meter {
    static uint64_t newGeneration(){
        static std::atomic<uint64_t> serial{1};
        return serial.fetch_add(1,std::memory_order_relaxed);
    }
    uint64_t generation=newGeneration();
    struct Reading { double t=0; std::optional<Stats> data,legacy,rc2,bradford; int area=0,width=0,height=0; hm::MeterInfo info{}; };
    struct Scan {
        bool armed=false,sealed=false;
        double center=0;
        int area=0,radius=0;
        size_t first=0;
        std::array<Reading,5> readings{};
        std::array<bool,5> valid{};
        std::array<size_t,5> latest{};
        std::chrono::steady_clock::time_point started{};
    } scan;
    void arm(double t,int area,int radius){
        generation=newGeneration();
        scan={};scan.armed=true;scan.center=t;scan.area=area;scan.radius=radius;
        scan.first=next;scan.started=std::chrono::steady_clock::now();
    }
    bool active()const{
        return scan.armed && std::chrono::steady_clock::now()-scan.started<std::chrono::seconds(scan.sealed?60:8);
    }
    int scanIndex(double t)const{
        const double diff=t-scan.center;
        if(!active()||std::abs(diff)>scan.radius+.001||std::abs(diff-std::round(diff))>.001)return -1;
        return 2+int(std::round(diff));
    }
    static std::optional<Stats> sampleOf(const Reading& r,int version){
        return version==3?r.legacy:version==4?r.rc2:version==6?r.bradford:r.data;
    }
    std::optional<Stats> sampled(double t,int version,int area,int radius,hm::MeterInfo& info)const{
        if(!scan.sealed || scanIndex(t)!=2 || radius!=scan.radius || area!=scan.area || !scan.valid[2])return {};
        const auto& center=scan.readings[2];
        const auto cur=sampleOf(center,version);
        if(!cur)return {};
        hm::Window values;if(!values.add(*cur))return {};
        for(int side:{-1,1})for(int i=1;i<=radius;i++){
            const int pos=2+side*i;
            const auto& neighbor=scan.readings[pos];
            if(!scan.valid[pos] || center.width!=neighbor.width || center.height!=neighbor.height)break;
            auto value=sampleOf(neighbor,version);
            if(!value || !values.add(*value))break;
        }
        if(values.n<2)return {};
        info=center.info;info.count.at(version-3)=values.n;info.scanned=true;
        return values.result();
    }
    std::array<Reading,8> recent{};
    size_t next=0;
    // Resolve can follow a valid main render with a tiny, empty node
    // preview at the same OFX time. Never overwrite the larger measurement
    // with this auxiliary request. Small-only sources continue to work.
    bool auxiliary(double t,int w,int h)const{
        if(w>160 || h>160)return false;
        for(size_t i=0;i<std::min(recent.size(),next);++i){
            const auto& r=recent[(next-1-i)%recent.size()];
            if(std::abs(r.t-t)<.001)
                return r.width>=4*w && r.height>=4*h;
        }
        return false;
    }
    size_t begin(double t,int w=0,int h=0){
        const auto ticket=next++;
        const int ix=scanIndex(t);
        // Off-path requests invalidate even a partially collected scan.
        // A stale completion must never undo a newer failure at the same time.
        if(ix<0 || (scan.sealed && ix!=2))scan.armed=false;
        else {scan.valid[ix]=false;scan.latest[ix]=ticket;}
        recent[ticket%recent.size()]={t,{},{},{},{},0,w,h};
        return ticket;
    }
    void failed(size_t ticket,double t){
        // Only the newest authoritative center can invalidate this scan.
        // A failed neighbor remains absent and never counts as a sample.
        if(scanIndex(t)==2 && ticket>=scan.first && ticket==scan.latest[2])
            scan.armed=false;
    }
    void finish(size_t ticket,double t,const std::optional<Stats>& s,const std::optional<Stats>& old={},int area=0,const std::optional<Stats>& v4={},const std::optional<Stats>& v6={},hm::MeterInfo info={},const Reading* raw=nullptr){
        if(ticket>=next || next-ticket>recent.size())return;
        auto& r=recent[ticket%recent.size()];
        if(r.t==t){r.data=s;r.legacy=old;r.rc2=v4;r.bradford=v6;r.area=area;r.info=info;
            int ix=scanIndex(t);
            if(ix>=0 && ticket>=scan.first && ticket==scan.latest[ix] && scan.area==area && scan.radius==info.radius){
                // Native temporal estimates stay in recent[]. The playhead scan
                // only combines raw center samples, never medians of medians.
                Reading single=raw?*raw:r;
                single.width=r.width;single.height=r.height;single.info=info;
                // Only the first return to center after observing neighbors
                // is a completed scan. Never append later playback samples.
                if(scan.sealed){
                    const auto& prior=scan.readings[ix];
                    if(prior.width!=single.width || prior.height!=single.height || prior.data!=single.data ||
                       prior.rc2!=single.rc2 || prior.legacy!=single.legacy || prior.bradford!=single.bradford){
                        scan.armed=false;return;
                    }
                    scan.readings[ix].info=single.info;
                    scan.valid[ix]=true;return;
                }
                scan.valid[ix]=true;scan.readings[ix]=single;
                if(ix==2 && (scan.valid[1]||scan.valid[3]))scan.sealed=true;
            }
        }
    }
    std::optional<Stats> lookup(double t,int version=5,int area=0,int radius=0,hm::MeterInfo* out=nullptr)const{
        for(size_t i=0;i<std::min(recent.size(),next);++i){
            const auto& r=recent[(next-1-i)%recent.size()];
            if(std::abs(r.t-t)<.001){
                if(r.area!=area || r.info.radius!=radius)return {};
                if(out)*out=r.info;
                return version==3?r.legacy:version==4?r.rc2:version==6?r.bradford:r.data;
            }
        }
        return {};
    }
};
std::mutex guard;
std::map<EffectHandle,Meter> meters;
std::optional<hm::Record> session;

void put(EffectHandle h,const char* id,const std::string& text){
    check(params->paramSetValue(param(h,id),text.c_str()));
}
void state(EffectHandle h,const hm::Record& rec){
    const auto txt=hm::pack(rec);
    put(h,"table",txt);
}
hm::Record reference(){
    std::lock_guard<std::mutex> lock(guard);
    require(session.has_value(),"Capture a hero first.");
    return *session;
}
void publish(std::optional<hm::Record> hero){
    std::lock_guard<std::mutex> lock(guard);
    session=hero;
}
bool flag(EffectHandle h,const char* key,double t){
    int v=0;check(params->paramGetValueAtTime(param(h,key),t,&v));return v!=0;
}
V estimate(EffectHandle h,double t,const Stats& ref,const Stats& shot){
    const bool strict=flag(h,"strict",t);
    return flag(h,"softReview",t)?hm::softened(ref,shot,strict):hm::solve(ref,shot,strict);
}
V mixGains(EffectHandle h,double t,V gains){
    int mode=0;
    check(params->paramGetValueAtTime(param(h,"mode"),t,&mode));
    require(mode>=0&&mode<=2,"Invalid match mode.");
    return hm::blend(gains,mode==2?0.:slider(h,"exposure",t),mode==1?0.:slider(h,"balance",t));
}
int captureVersion(EffectHandle h,double t){
    int model=0;
    check(params->paramGetValueAtTime(param(h,"captureModel"),t,&model));
    require(model==0 || model==1,"Invalid capture model.");
    return model?6:5;
}
int selectedArea(EffectHandle h,double t){
    int area=0;
    check(params->paramGetValueAtTime(param(h,"sampleArea"),t,&area));
    require(area>=0&&area<=4,"Invalid sample area.");
    return area;
}
Stats current(EffectHandle h,double t,int version=5,hm::MeterInfo* info=nullptr){
    const int radius=radiusOf(h,t);
    const auto area=selectedArea(h,t);
    std::lock_guard<std::mutex> lock(guard);
    auto it=meters.find(h);
    if(it!=meters.end()){
        auto s=it->second.lookup(t,version,area,radius,info);
        if(s){
            if(radius>0 && info && info->count.at(version-3)<=1){
                const auto extra=it->second.sampled(t,version,area,radius,*info);
                if(extra)return *extra;
            }
            return *s;
        }
    }
    if(it==meters.end() || it->second.next==0)
        throw std::runtime_error("Check node connection and enable it.");
    throw std::runtime_error("Move one frame on a lit shot and retry.");
}
void discardReadings(EffectHandle h){
    std::lock_guard<std::mutex> lock(guard);
    auto it=meters.find(h);
    if(it==meters.end())return;
    auto& m=it->second;
    // Retire outstanding tickets too. An in-flight old render must not
    // repopulate the meter after a purge or a source reconnection.
    m.generation=Meter::newGeneration();
    m.next+=m.recent.size();
    m.recent={};m.scan={};
}
// Applied only when storing a hero or fixed grade, never during playback.
// This is independent of Strict review, which tests the tonal fit.
std::string scanBlock(EffectHandle h,double t,const hm::MeterInfo& info,int version){
    if(!info.radius)return {};
    const int used=info.count.at(version-3),wanted=2*info.radius+1;
    if(used==wanted)return {};
    if(flag(h,"allFrames",t))
        return std::to_string(used)+"/"+std::to_string(wanted)+" fr | Need all. Move inside shot and rescan.";
    return used>1 ? "" : "Scan Frames first or use Single frame.";
}
void checkScan(EffectHandle h,double t,const hm::MeterInfo& info,int version){
    const auto why=scanBlock(h,t,info,version);
    if(!why.empty())throw std::runtime_error(why);
}
void onChange(EffectHandle h,Props in){
    const auto name=str(in,kOfxPropName);
    if(name=="Source" && str(in,kOfxPropType)==kOfxTypeClip){
        if(str(in,kOfxPropChangeReason)!=kOfxChangeTime)discardReadings(h);
        return;
    }
    if(name=="sampleArea" || name=="captureModel" || name=="frameSampling")discardReadings(h);
    // A displayed reading is a snapshot of a particular mix. Invalidate
    // it after trims, without mutating grades or the embedded reference.
    if(name=="frameSampling"||name=="allFrames"||name=="skin"||name=="mode"||name=="exposure"||name=="balance"||name=="strength"||
       name=="sampleArea"||name=="captureModel"||name=="strict"||name=="softReview"){
        if(str(in,kOfxPropChangeReason)!=kOfxChangeUserEdited)return;
        double t=timeOf(in);
        if(!std::isfinite(t))return;
        const auto saved=read(h,"table",t);
        if(saved.empty()){
            if(name=="allFrames"||name=="frameSampling"||name=="captureModel"||name=="sampleArea")
                put(h,"status",radiusOf(h,t)?"Ready | Scan Frames, then Check Match":"Ready | Add Hero Shot");
            return;
        }
        const bool bradford=saved.rfind("A6 ",0)==0||saved.rfind("H6 ",0)==0||saved.rfind("F6 ",0)==0;
        const auto model=bradford?"Bradford":"CAT16";
        if(saved.front()=='A'||saved.front()=='H'||saved.front()=='F'){
            const char* kind=saved.front()=='A'?"Live":saved.front()=='F'?"Locked":"Hero";
            const char* tip=name=="captureModel"?"Next capture only":saved.front()=='H'?"Reference only":"Check Match";
            put(h,"status",std::string(kind)+" | "+model+" | "+tip);
        }
        return;
    }
    if(name!="scan"&&name!="inspect"&&name!="groupLive"&&name!="capture"&&name!="match"&&name!="live"&&name!="freeze"&&name!="clear"&&name!="recall")return;
    if(str(in,kOfxPropChangeReason)!=kOfxChangeUserEdited)return;
    // Forget the shared reference on explicit reset or before arming a
    // new hero. A failed capture must never silently reuse another scene.
    // Other nodes keep their own embedded references and locked grades.
    if(name=="clear"||name=="capture"||name=="groupLive"||name=="recall")publish(std::nullopt);
    try {
        if(name=="clear"){
            discardReadings(h);
            put(h,"table","");put(h,"status","Ready | Add Hero Shot");return;
        }
        double t=timeOf(in);require(std::isfinite(t),"Move to a valid frame.");
        if(name=="scan"){
            const auto radius=radiusOf(h,t),area=selectedArea(h,t);
            require(radius>0,"Select 3 or 5 frames first.");
            {
                std::lock_guard<std::mutex> lock(guard);
                auto it=meters.find(h);
                require(it!=meters.end(),"Wait for this node to render.");
                it->second.arm(t,area,radius);
            }
            put(h,"status",std::string("Scan ")+(radius==1?"3":"5")+" | Wait for return, then check or capture");
#ifdef HM_MAC_PANEL
            openScanPanel(radius);
#endif
            return;
        }
        if(name=="inspect"){
            const auto saved=read(h,"table",t);
            if((saved.empty() || saved.front()=='H') && radiusOf(h,t)>0){
                const int version=captureVersion(h,t);
                hm::MeterInfo info;
                (void)current(h,t,version,&info);
                const auto why=scanBlock(h,t,info,version);
                put(h,"status",why.empty()?"Hero ready"+meterSuffix(info,version)+" | Add Hero Shot":
                    "Hero pending | "+why);
                return;
            }
            require(!saved.empty(),"No match on this node.");
            const auto rec=hm::unpack(saved);
            require(rec.kind!='H',"Reference only. No correction.");
            hm::MeterInfo info;
            V g=rec.gains;
            if(rec.kind=='A'){
                const auto shot=current(h,t,rec.version,&info);
                if(info.radius && info.count.at(rec.version-3)<2*info.radius+1 && flag(h,"allFrames",t)){
                    put(h,"status","Live | "+scanBlock(h,t,info,rec.version));return;
                }
                try{g=estimate(h,t,rec.ref,shot);}
                catch(const std::runtime_error& err){
                    put(h,"status",std::string("Live bypass | ")+err.what());return;
                }
            }else if(slider(h,"skin",t)>0.){
                // The lock stores gains only. Show the current source key
                // independently, without estimating a new correction or
                // claiming a frame count for the original locked sample.
                const int area=selectedArea(h,t),radius=radiusOf(h,t);
                std::lock_guard<std::mutex> lock(guard);
                const auto it=meters.find(h);
                hm::MeterInfo fresh;
                if(it!=meters.end() && it->second.lookup(t,5,area,radius,&fresh))
                    info.coverage=fresh.coverage;
            }
            g=mixGains(h,t,g);
            const double strength=slider(h,"strength",t);
            const auto extremes=std::minmax_element(g.begin(),g.end());
            char message[96];
            std::snprintf(message,sizeof(message),"%s | %+.2f EV | spread %.2f",
                rec.kind=='F'?"Locked":info.scanned?"Scan preview":"Live",strength*median({g[0],g[1],g[2]}),
                strength*(*extremes.second-*extremes.first));
            std::string status=std::string(message)+(rec.version==6?" | Bradford":"")+meterSuffix(info,rec.version);
            if(slider(h,"skin",t)>0. && info.coverage>=0.)
                status+=" | key "+std::to_string(int(info.coverage*100+.5))+"%";
            if(info.radius && info.count.at(rec.version-3)<=1)status+=" | Scan Frames";
            if(info.scanned)status+=" | Freeze to apply";
            put(h,"status",status);return;
        }
        if(name=="groupLive"){
            const int version=captureVersion(h,t);
            hm::MeterInfo info;
            Stats hero=current(h,t,version,&info);
            checkScan(h,t,info,version);
            const hm::Record captured{'A',hero,{},version};
            state(h,captured);publish(captured);
            put(h,"status",std::string(version==6?"Live | Bradford":"Live | Hero added")+meterSuffix(info,version)+" | Add Shots");
#ifdef HM_MAC_PANEL
            openGroupPanel();
#endif
            return;
        }
        if(name=="capture"){
            const int version=captureVersion(h,t);
            hm::MeterInfo info;
            Stats hero=current(h,t,version,&info);
            checkScan(h,t,info,version);
            const hm::Record captured{'H',hero,{},version};
            state(h,captured);publish(captured);
            put(h,"status",std::string(version==6?"Hero saved | Bradford | bypass":"Hero saved | bypass")+meterSuffix(info,version));return;
        }
        hm::Record r;
        if(name=="recall" || name=="freeze"){
            std::string saved=read(h,"table",t);
            require(!saved.empty(),"Load a saved hero or live node.");
            r=hm::unpack(saved);
            require(r.kind=='H'||r.kind=='A',"Load a saved hero or live node.");
            require(name!="freeze" || r.kind=='A',"Select a Live target to freeze.");
            if(name=="recall"){
                publish(r);put(h,"status",r.kind=='A'?"Live | hero recalled":"Hero recalled | bypass");return;
            }
        }else r=reference();
        if(name=="live"){
            r.kind='A';state(h,r);put(h,"status",r.version==6?"Live | Bradford":"Live | adapts each frame");return;
        }
        hm::MeterInfo info;
        const Stats shot=current(h,t,r.version,&info);
        checkScan(h,t,info,r.version);
        r.gains=estimate(h,t,r.ref,shot);r.kind='F';
        const auto applied=mixGains(h,t,r.gains);
        const double ev=slider(h,"strength",t)*median({applied[0],applied[1],applied[2]});
        state(h,r);
        char msg[64];std::snprintf(msg,sizeof(msg),"Locked | %+.2f stops",ev==0.?0.:ev);
        put(h,"status",std::string(msg)+(r.version==6?" | Bradford":"")+meterSuffix(info,r.version));
    } catch(const std::exception& e){
        put(h,"status",std::string("Unchanged | ")+e.what());
    }
}
// A host call can reconnect Source, reset the meter, or start a new scan
// while an older render is fetching its input. Carry the original generation
// across host calls without holding the mutex during a host callback.
struct PendingReading {
    EffectHandle handle;
    double time;
    uint64_t generation=0;
    std::optional<size_t> ticket;
    PendingReading(EffectHandle h,double t):handle(h),time(t){
        std::lock_guard<std::mutex> lock(guard);
        auto it=meters.find(h);
        if(it!=meters.end())generation=it->second.generation;
    }
    PendingReading(const PendingReading&)=delete;
    PendingReading& operator=(const PendingReading&)=delete;
    Meter* currentLocked()const{
        auto it=meters.find(handle);
        return it!=meters.end() && it->second.generation==generation ? &it->second : nullptr;
    }
    void begin(int width=0,int height=0){
        std::lock_guard<std::mutex> lock(guard);
        auto m=currentLocked();
        if(m && (!width || !height || !m->auxiliary(time,width,height)))
            ticket=m->begin(time,width,height);
    }
    ~PendingReading(){
        if(!ticket)return;
        std::lock_guard<std::mutex> lock(guard);
        if(auto m=currentLocked())m->failed(*ticket,time);
    }
};
void render(EffectHandle h,Props args){
    double t;
    try {
        t=timeOf(args);
        require(std::isfinite(t),"Invalid frame time.");
    } catch (...) {
        discardReadings(h);
        throw;
    }
    PendingReading reading(h,t);
    std::optional<Image> src;
    View a{};
    try{
        src.emplace(h,"Source",t);
        a=src->view();
    }catch(...){
        reading.begin();
        throw;
    }
    reading.begin(a.x2-a.x1,a.y2-a.y1);
    Image dst(h,"Output",t);
    auto b=dst.view();
    auto table=read(h,"table",t),chart=read(h,"fixture",t);
    int w[4];check(p->propGetIntN(args,kOfxImageEffectPropRenderWindow,4,w));
    if(w[0]>=w[2]||w[1]>=w[3]||fx->abort(h))return;
    for(auto& v:{a,b})require(w[0]>=v.x1&&w[1]>=v.y1&&w[2]<=v.x2&&w[3]<=v.y2,"Unexpected render bounds.");
    std::optional<hm::Kernel> kernel;
    bool old=table.rfind("T1 ",0)==0;
    hm::MeterInfo info;
    std::optional<Meter::Reading> raw;
    std::optional<Stats> stats,legacy,rc2,bradford;
    int area=0;
    if(chart.empty()&&!old && src->complete(a)){
        try {area=selectedArea(h,t);}catch(const std::runtime_error&){area=-1;}
        try {stats=hm::stableSample(hm::area(a,area));}catch(const std::runtime_error&){}
        bool v6=table.rfind("A6 ",0)==0 || table.rfind("H6 ",0)==0;
        if(!v6){
            try {v6=captureVersion(h,t)==6;}catch(const std::runtime_error&){}
        }
        bool v3=table.rfind("A3 ",0)==0 || table.rfind("H3 ",0)==0;
        bool v4=table.rfind("A4 ",0)==0 || table.rfind("H4 ",0)==0;
        {
            std::lock_guard<std::mutex> lock(guard);
            v3=v3 || (session && session->version==3);
            v4=v4 || (session && session->version==4);
            v6=v6 || (session && session->version==6);
        }
        if(v6){
            try {bradford=hm::bradfordSample(hm::area(a,area));}catch(const std::runtime_error&){}
        }
        if(v3){
            try {legacy=hm::legacySample(hm::area(a,area));}catch(const std::runtime_error&){}
        }
        if(v4){
            try {rc2=hm::sample(hm::area(a,area));}catch(const std::runtime_error&){}
        }
        try{
            info.radius=radiusOf(h,t);
            if(info.radius>0 && temporalHost){
                raw=Meter::Reading{t,stats,legacy,rc2,bradford,area};
                combineFrames(h,t,a,area,{&legacy,&rc2,&stats,&bradford},info);
            }else if(info.radius>0){
                info.count={int(bool(legacy)),int(bool(rc2)),int(bool(stats)),int(bool(bradford))};
            }
            if(slider(h,"skin",t)>0.)info.coverage=hm::keyCoverage(a);
        }catch(const std::runtime_error&){stats.reset();legacy.reset();rc2.reset();bradford.reset();}
    }
    if(!table.empty()){
        try{
            V g{};
            bool useBradford=false;
            if(old){
                Scene scene=parse(table,0,true);int i=index(scene,t);
                if(i>=0&&i!=scene.hero)g=scene.shots[i].gain;
            }else{
                auto rec=hm::unpack(table);
                useBradford=rec.version==6;
                if(rec.kind=='F')g=rec.gains;
                const auto& sample=rec.version==3?legacy:rec.version==4?rc2:useBradford?bradford:stats;
                if(rec.kind=='A'&&sample)g=estimate(h,t,rec.ref,*sample);
            }
            const double amount=slider(h,"strength",t);
            if(amount>0&&g!=V{}){
                g=mixGains(h,t,g);
                if(g!=V{}){
                    const double protection=slider(h,"skin",t);
                    kernel.emplace(g,amount);
                    kernel->skin=protection;
                    if(useBradford && !kernel->neutral)kernel->m=hm::bradfordCorrection(g,amount);
                }
            }
        }catch(const std::runtime_error&){kernel.reset();}
    }

    if(chart.size()==2 && (chart[0]=='S' || chart[0]=='C') && chart[1]>='0' && chart[1]<='6'){
        int cols=chart[0]=='S'?14:6,rows=cols==14?10:4;
        int variant=chart.size()==2?chart[1]-'0':0;
        V colors[140];
        for(int i=0;i<cols*rows;++i)
            colors[i]=patch(cols==14?cSG[i]:c24[i],variant,t,i%cols,cols);
        for(int y=w[1];y<w[3];++y){
            if((y&31)==0 && fx->abort(h))return;
            int row=rows-1-(y-b.y1)*rows/(b.y2-b.y1);
            for(int x=w[0];x<w[2];++x){
                int col=(x-b.x1)*cols/(b.x2-b.x1);
                auto q=b.at(x,y);auto v=colors[row*cols+col];
                for(int k=0;k<3;++k)q[k]=float(v[k]);
                q[3]=1.f;
            }
        }
        return;
    }
    if(kernel){
        if(!hm::process(*kernel,a,b,w,[h]{return fx->abort(h)!=0;}))return;
    }else{
        for(int y=w[1];y<w[3];++y){
            if((y&31)==0 && fx->abort(h))return;
            std::memmove(b.at(w[0],y),a.at(w[0],y),(w[2]-w[0])*16ULL);
        }
    }
    if(reading.ticket && (stats || legacy || rc2 || bradford) && !fx->abort(h)){
        std::lock_guard<std::mutex> lock(guard);
        if(auto m=reading.currentLocked())
            m->finish(*reading.ticket,t,stats,legacy,area,rc2,bradford,info,raw?&*raw:nullptr);
        reading.ticket.reset();
    }
}
OfxStatus entry(const char* action,const void* handle,Props in,Props out) noexcept{
    EffectHandle h=(EffectHandle)handle;
    try{
        std::string a(action);
        if(a==kOfxActionLoad){
            auto code=loadSuites();
            int cap=0;
            temporalHost=code==kOfxStatOK && host && host->host && p->propGetInt &&
                p->propGetInt(host->host,kOfxImageEffectPropTemporalClipAccess,0,&cap)==kOfxStatOK && cap;
#ifdef HM_MAC_PANEL
            // The Resolve Color page can supply the same source for all times.
            // Use the guarded playhead scan there. Do not request random access
            // for the serial-node listing. Other capable hosts can supply it.
            if(const char* process=getprogname();process && std::strcmp(process,"Resolve")==0)
                temporalHost=false;
#endif
            return code;
        }else if(a==kOfxActionDescribe)describe(h);
        else if(a==kOfxImageEffectActionDescribeInContext)context(h);


        else if(a==kOfxImageEffectActionGetFramesNeeded)return frameRequest(h,in,out);
        else if(a==kOfxActionCreateInstance){std::lock_guard<std::mutex> l(guard);meters[h]=Meter{};}
        else if(a==kOfxActionDestroyInstance){std::lock_guard<std::mutex> l(guard);meters.erase(h);}
        else if(a==kOfxActionUnload){std::lock_guard<std::mutex> l(guard);meters.clear();session.reset();}
        else if(a==kOfxActionPurgeCaches)discardReadings(h);
        else if(a==kOfxActionInstanceChanged)onChange(h,in);
        else if(a==kOfxImageEffectActionGetClipPreferences)p->propSetInt(out,kOfxImageEffectFrameVarying,0,1);
        else if(a==kOfxImageEffectActionRender)render(h,in);
        else return kOfxStatReplyDefault;
        return kOfxStatOK;
    }catch(...){return kOfxStatFailed;}
}

// Stable host key for existing Resolve grades. The effect label and bundle are HeroMatch.
OfxPlugin plugin={kOfxImageEffectPluginApi,1,"com.magicolors.sceneMatchStudio",1,13,setHost,entry};
}
extern "C" int OfxGetNumberOfPlugins(){return 1;}
extern "C" OfxPlugin* OfxGetPlugin(int n){return n==0?&plugin:nullptr;}
