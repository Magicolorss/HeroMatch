// Independent procedural source. No pixel buffers survive a render.
#include "OfxSupport.hpp"
#include "Signals.hpp"
#include "ChartsLegacy.hpp"
namespace {
void controls(EffectHandle h){
    clips(h);
    Props page;
    check(params->paramDefine(set(h),kOfxParamTypePage,"HeroMatch Charts",&page));
    int index=0;
    auto choice=[&](const char* key,const char* title,const char* hint){
        Props a;
        check(params->paramDefine(set(h),kOfxParamTypeChoice,key,&a));
        p->propSetString(a,kOfxPropLabel,0,title);
        p->propSetString(a,kOfxParamPropHint,0,hint);
        p->propSetInt(a,kOfxParamPropDefault,0,0);
        p->propSetInt(a,kOfxParamPropAnimates,0,0);
        p->propSetString(page,kOfxParamPropPageChild,index++,key);
        return a;
    };
    auto pattern=choice("pattern","Test chart","Scene inputs for shot matching. PLUGE levels are adapted for testing before the display transform. Do not calibrate a monitor from these images.");
    int i=0;
    for(;i<signals::count;++i)check(p->propSetString(pattern,kOfxParamPropChoiceOption,i,signals::label(i)));
    for(auto name:{"ColorChecker / Classic 24","ColorChecker / Digital SG 140"})
        check(p->propSetString(pattern,kOfxParamPropChoiceOption,i++,name));
    auto variant=choice("variation","Shot","Select Hero on one clip and a variant of the same pattern on the next.");
    i=0;
    for(auto name:{"Hero","Warm   -0.85 EV","Bright   +1.15 EV","Cool   -0.33 EV"})
        check(p->propSetString(variant,kOfxParamPropChoiceOption,i++,name));
    auto encoding=choice("encoding","Output","Use ACEScct on a Color page node. Linear AP1 is for a source that enters the ACEScct timeline through a linear-to-log conversion.");
    i=0;
    for(auto name:{"ACEScct / AP1","Linear / AP1"})
        check(p->propSetString(encoding,kOfxParamPropChoiceOption,i++,name));
}
int selection(EffectHandle h,const char* key,double t,int maximum){
    int v=0;
    check(params->paramGetValueAtTime(param(h,key),t,&v));
    require(v>=0 && v<=maximum,"Unknown chart setting.");
    return v;
}
// A chart is piecewise constant in Y. Compute one row per band.
// Use the same vertical thresholds as signals::linear, including the toe strip.
int band(int chart,double v){
    if(chart<3)return v<.625?0:v<.75?1:2;
    if(chart==3)return v<.8?0:1;
    return int(v*(chart==4?8:chart==5?4:10));
}
void drawChart(EffectHandle h,Props args){
    const double t=timeOf(args);
    require(std::isfinite(t),"Invalid frame time.");
    const int chart=selection(h,"pattern",t,signals::count+1);
    const int variant=selection(h,"variation",t,3);
    const bool log=selection(h,"encoding",t,1)==0;
    Image dst(h,"Output",t);
    const auto b=dst.view();
    require(dst.complete(b),"Partial chart output buffer.");
    int w[4];check(p->propGetIntN(args,kOfxImageEffectPropRenderWindow,4,w));
    if(w[0]>=w[2]||w[1]>=w[3])return;
    require(w[0]>=b.x1 && w[1]>=b.y1 && w[2]<=b.x2 && w[3]<=b.y2,"Chart render outside buffer.");
    int last=-1;
    std::vector<float> row(4*size_t(w[2]-w[0]));
    for(int y=w[1];y<w[3];++y){
        if(((y-w[1])%32==0) && fx->abort(h))return;
        const double v=1.-(y-b.y1+.5)/(b.y2-b.y1);
        const int current=band(chart,v);
        if(current!=last){
            last=current;
            for(int x=w[0];x<w[2];++x){
                const double u=(x-b.x1+.5)/(b.x2-b.x1);
                V rgb;
                if(chart<signals::count)rgb=signals::linear(chart,variant,u,v);
                else{
                    const int cols=chart==signals::count?6:14;
                    const int col=int(u*cols);
                    rgb=patch((cols==6?c24:cSG)[current*cols+col],variant,0,col,cols);
                }
                auto q=row.data()+4*(x-w[0]);
                for(int k=0;k<3;++k)q[k]=float(log?encode(rgb[k]):rgb[k]);
                q[3]=1.f;
            }
        }
        std::memcpy(b.at(w[0],y),row.data(),row.size()*sizeof(float));
    }
}
OfxStatus entry(const char* action,const void* handle,Props in,Props) noexcept{
    auto h=(EffectHandle)handle;
    try{
        std::string a(action);
        if(a==kOfxActionLoad)return loadSuites();
        if(a==kOfxActionDescribe)describeEffect(h,"HeroMatch Charts","Synthetic scene inputs. Replaces the picture. Use on a test clip before matching.");
        else if(a==kOfxImageEffectActionDescribeInContext)controls(h);
        else if(a==kOfxImageEffectActionRender)drawChart(h,in);
        else if(a!=kOfxActionCreateInstance && a!=kOfxActionDestroyInstance && a!=kOfxActionUnload)
            return kOfxStatReplyDefault;
        return kOfxStatOK;
    }catch(...){return kOfxStatFailed;}
}
OfxPlugin plugin={kOfxImageEffectPluginApi,1,"com.magicolors.heroMatchCharts",1,0,setHost,entry};
}
extern "C" int OfxGetNumberOfPlugins(){return 1;}
extern "C" OfxPlugin* OfxGetPlugin(int i){return i==0?&plugin:nullptr;}
