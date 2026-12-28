#pragma once
#include "ofxImageEffect.h"
#include "Match.hpp"
#include <optional>
#include <string>

// Each binary owns its own suite pointers and has one OpenFX descriptor.
using namespace sm;
namespace {
using Props=OfxPropertySetHandle;
using EffectHandle=OfxImageEffectHandle;
OfxHost* host=nullptr;
const OfxPropertySuiteV1* p;
const OfxImageEffectSuiteV1* fx;
const OfxParameterSuiteV1* params;
void check(OfxStatus n){ require(n==kOfxStatOK,"Host rejected an OpenFX request."); }
std::string str(Props h,const char* name){
    char* s=nullptr;check(p->propGetString(h,name,0,&s));return s?s:"";
}
double timeOf(Props h){double t;check(p->propGetDouble(h,kOfxPropTime,0,&t));return t;}
Props props(EffectHandle h){Props r;check(fx->getPropertySet(h,&r));return r;}
OfxParamSetHandle set(EffectHandle h){OfxParamSetHandle s;check(fx->getParamSet(h,&s));return s;}
OfxParamHandle param(EffectHandle h,const char* name){
    OfxParamHandle a;check(params->paramGetHandle(set(h),name,&a,nullptr));return a;
}
void describeEffect(EffectHandle h,const char* label,const char* description){
    Props a=props(h);
    p->propSetString(a,kOfxPropLabel,0,label);
    p->propSetString(a,kOfxImageEffectPluginPropGrouping,0,"Magic Color");

    p->propSetString(a,kOfxPropShortLabel,0,label);
    p->propSetString(a,kOfxPropLongLabel,0,label);
    p->propSetString(a,kOfxPropPluginDescription,0,description);
    check(p->propSetString(a,kOfxImageEffectPropSupportedContexts,0,kOfxImageEffectContextFilter));

    p->propSetString(a,kOfxImageEffectPropSupportedContexts,1,kOfxImageEffectContextGeneral);
    check(p->propSetString(a,kOfxImageEffectPropSupportedPixelDepths,0,kOfxBitDepthFloat));
    p->propSetString(a,kOfxImageEffectPluginRenderThreadSafety,0,kOfxImageEffectRenderInstanceSafe);
    p->propSetInt(a,kOfxImageEffectPluginPropHostFrameThreading,0,0);
    p->propSetInt(a,kOfxImageEffectPropSupportsTiles,0,0);
    p->propSetInt(a,kOfxImageEffectPropSupportsMultiResolution,0,0);

}
void clips(EffectHandle h,bool temporal=false){
    for(auto name:{"Source","Output"}){
        Props a;check(fx->clipDefine(h,name,&a));
        if(temporal && !strcmp(name,"Source"))p->propSetInt(a,kOfxImageEffectPropTemporalClipAccess,0,1);
        check(p->propSetString(a,kOfxImageEffectPropSupportedComponents,0,kOfxImageComponentRGBA));
        p->propSetInt(a,kOfxImageEffectPropSupportsTiles,0,0);
    }

}
struct Image {
    Props a=nullptr;
    Image(EffectHandle h,const char* name,double t){
        OfxImageClipHandle c;check(fx->clipGetHandle(h,name,&c,nullptr));
        require(fx->clipGetImage(c,t,nullptr,&a)==0 && a,"Frame unavailable.");
    }
    ~Image(){if(a)fx->clipReleaseImage(a);}
    Image(const Image&)=delete;
    // A partial output window is fine. Never meter a cropped input buffer
    // as if it represented the entire image. Ignore missing/empty RoD data.
    bool complete(const View& v)const{
        int r[4]{};
        if(p->propGetIntN(a,kOfxImagePropRegionOfDefinition,4,r)!=kOfxStatOK ||
           r[2]<=r[0] || r[3]<=r[1])return true;
        return r[0]>=v.x1 && r[1]>=v.y1 && r[2]<=v.x2 && r[3]<=v.y2;
    }
    View view()const{
        require(str(a,kOfxImageEffectPropPixelDepth)==kOfxBitDepthFloat&&
                str(a,kOfxImageEffectPropComponents)==kOfxImageComponentRGBA,"Requires float RGBA.");
        int b[4],step;void* data=nullptr;
        check(p->propGetIntN(a,kOfxImagePropBounds,4,b));
        check(p->propGetInt(a,kOfxImagePropRowBytes,0,&step));
        check(p->propGetPointer(a,kOfxImagePropData,0,&data));

        const int64_t width=int64_t(b[2])-b[0],height=int64_t(b[3])-b[1];
        require(data && reinterpret_cast<uintptr_t>(data)%alignof(float)==0 && width>0 && height>0 && width<=131072 && height<=131072 &&
            step%4==0 && std::abs(int64_t(step))>=16*width,"Invalid frame buffer.");
        return {static_cast<char*>(data),step,b[0],b[1],b[2],b[3]};
    }
};
OfxStatus loadSuites(){
    if(!host)return kOfxStatErrMissingHostFeature;
    auto fetch=[](const char* n){return host->fetchSuite(host->host,n,1);};
    p=(decltype(p))fetch(kOfxPropertySuite);params=(decltype(params))fetch(kOfxParameterSuite);
    fx=(decltype(fx))fetch(kOfxImageEffectSuite);
    if(!p||!params||!fx)return kOfxStatErrMissingHostFeature;
    return kOfxStatOK;
}
void setHost(OfxHost* h){host=h;}
}
