#pragma once
struct Param {
    std::string s;
    double d=1;
    int b=1;
    bool text=false,flag=false;
};
struct Buffer {std::vector<float> storage;float data[32*32*4]{};int step=32*16;};
struct Args {std::string name;double time=1;};
struct Node {
    Buffer src,dst;
    Args args;
    std::map<std::string,Param> values;
    EffectHandle h(){return reinterpret_cast<EffectHandle>(this);}
    int call(const char* a){return entry(a,h(),reinterpret_cast<Props>(&args),nullptr);}
    Node(){
        for(auto k:{"status","table","fixture"})values[k].text=true;
        for(auto key:{"frameSampling","allFrames","mode","pattern","variation","encoding","captureModel"}){values[key].flag=true;values[key].b=0;}
        values["skin"].d=0.;
        values["sampleArea"].flag=true;values["sampleArea"].b=0;
        values["strict"].flag=true;values["softReview"].flag=true;values["softReview"].b=0;
        assert(call(kOfxActionCreateInstance)==0);
    }
    ~Node(){assert(call(kOfxActionDestroyInstance)==0);}
    void click(const char* name){args.name=name;assert(!call(kOfxActionInstanceChanged));}
    void draw(double x){
        for(int i=0;i<4096;++i)src.data[i]=(i%4==3)?1.f:float(encode(x));
        src.data[3]=.5f;
        assert(!call(kOfxImageEffectActionRender));
        assert(!memcmp(src.data,dst.data,16));
    }
    void expect(double x){for(int i=4;i<4096;++i)assert(i%4==3?dst.data[i]==1:std::abs(decode(dst.data[i])-x)<.00001);}
    std::string& table(){return values["table"].s;}
};
int getValue(OfxParamHandle a,double t,...){
    auto& q=*reinterpret_cast<Param*>(a);va_list v;va_start(v,t);
    if(q.text)*va_arg(v,char**)=q.s.data();
    else if(q.flag)*va_arg(v,int*)=q.b;
    else *va_arg(v,double*)=q.d;
    va_end(v);return 0;
}
int setValue(OfxParamHandle a,...){
    auto& q=*reinterpret_cast<Param*>(a);va_list v;va_start(v,a);
    q.s=va_arg(v,const char*);va_end(v);return 0;
}
void installSuites(OfxImageEffectSuiteV1& f,OfxPropertySuiteV1& ps,OfxParameterSuiteV1& pa){
    f.getParamSet=[](EffectHandle h,OfxParamSetHandle* s){*s=reinterpret_cast<OfxParamSetHandle>(h);return 0;};
    f.clipGetHandle=[](EffectHandle h,const char* k,OfxImageClipHandle* c,Props*){
        auto n=reinterpret_cast<Node*>(h);*c=reinterpret_cast<OfxImageClipHandle>(!strcmp(k,"Source")?&n->src:&n->dst);return 0;
    };
    f.clipGetImage=[](OfxImageClipHandle c,double,const OfxRectD*,Props* q){*q=reinterpret_cast<Props>(c);return 0;};
    f.clipReleaseImage=[](Props){return 0;};f.abort=[](EffectHandle){return 0;};
    ps.propGetIntN=[](Props,const char*,int,int* b){b[0]=b[1]=0;b[2]=b[3]=32;return 0;};
    ps.propGetString=[](Props q,const char* k,int,char** v){
        *v=const_cast<char*>(!strcmp(k,kOfxPropName)?reinterpret_cast<Args*>(q)->name.c_str():
            !strcmp(k,kOfxPropType)?(reinterpret_cast<Args*>(q)->name=="Source"?kOfxTypeClip:kOfxTypeParameter):
            !strcmp(k,kOfxPropChangeReason)?(reinterpret_cast<Args*>(q)->name=="Source"?kOfxChangePluginEdited:kOfxChangeUserEdited):
            !strcmp(k,kOfxImageEffectPropPixelDepth)?kOfxBitDepthFloat:kOfxImageComponentRGBA);return 0;
    };
    ps.propGetInt=[](Props q,const char*,int,int* v){*v=reinterpret_cast<Buffer*>(q)->step;return 0;};
    ps.propGetPointer=[](Props q,const char*,int,void** v){
        auto b=reinterpret_cast<Buffer*>(q);*v=b->data+(b->step<0?31*128:0);return 0;
    };
    ps.propGetDouble=[](Props q,const char*,int,double* v){*v=reinterpret_cast<Args*>(q)->time;return 0;};
    pa.paramGetValueAtTime=getValue;pa.paramSetValue=setValue;
    pa.paramGetHandle=[](OfxParamSetHandle s,const char* k,OfxParamHandle* a,Props*){
        *a=reinterpret_cast<OfxParamHandle>(&reinterpret_cast<Node*>(s)->values[k]);return 0;
    };
}
