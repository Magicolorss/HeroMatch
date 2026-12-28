// Optional Bradford profile. All samples are synthetic floating-point values.
#include "Adaptation.hpp"
#include "Signals.hpp"
#include <cassert>
#include <iostream>
#include <random>
using namespace sm;
#include "ChartsLegacy.hpp"

namespace {
constexpr int width=320,height=180;
constexpr M identity={{{1.,0.,0.},{0.,1.,0.},{0.,0.,1.}}};
struct Sample {
    std::vector<float> data=std::vector<float>(width*height*4);
    View view(){return {reinterpret_cast<char*>(data.data()),width*16,0,0,width,height};}
    template<class Generator> void fill(Generator generator){
        auto v=view();
        for(int y=0;y<height;y++)for(int x=0;x<width;x++){
            const auto rgb=generator((x+.5)/width,1.-(y+.5)/height);
            auto p=v.at(x,y);
            for(int c=0;c<3;c++)p[c]=float(encode(rgb[c]));
            p[3]=1.f;
        }
    }
};
struct Fit {
    V gains;
    M matrix;
    double error=0.;
};
Fit fit(View hero,View target,bool useBradford){
    auto measure=useBradford?hm::bradfordSample:hm::stableSample;
    const auto gains=hm::solve(measure(hero),measure(target),true);
    auto matrix=useBradford?hm::bradfordCorrection(gains,1.):correction(gains,1.);
    double sum=0;
    for(int y=0;y<height;y++)for(int x=0;x<width;x++){
        auto a=linear(hero.at(x,y));
        float output[4]{};
        transform(target.at(x,y),output,matrix);
        auto b=linear(output);
        for(int c=0;c<3;c++)sum+=std::abs(a[c]-b[c]);
    }
    return {gains,matrix,sum/(width*height*3)};
}
V chart(int index,int variant,double u,double v){
    if(index<signals::count)return signals::linear(index,variant,u,v);
    int cols=index==5?6:14,rows=index==5?4:10;
    int x=int(u*cols),y=int(v*rows);
    return patch((cols==6?c24:cSG)[y*cols+x],variant,0,x,cols);
}
void charts(){
    Sample a,b;
    for(int i=0;i<7;i++){
        a.fill([&](double u,double v){return chart(i,0,u,v);});
        for(int n=0;n<4;n++){
            b.fill([&](double u,double v){return chart(i,n,u,v);});
            auto catFit=fit(a.view(),b.view(),false),bradFit=fit(a.view(),b.view(),true);
            const auto g=bradFit.gains;
            constexpr double expected[]={0,.85,-1.15,.33};
            assert(std::abs(median({g[0],g[1],g[2]})-expected[n])<.001);
            std::cout<<"Profile chart "<<i<<" variant "<<n<<" mean absolute AP1 CAT16 "
                     <<catFit.error<<" Bradford "<<bradFit.error<<std::endl;
            assert(bradFit.error<.00001);
            if(i>=4&&(n==1||n==3))assert(bradFit.error<.001*catFit.error);
            if(i<4||n==0||n==2)assert(std::abs(catFit.error-bradFit.error)<.00001);
        }
    }
}
// Independent test stimuli. Compute gains from two artificial illuminants
// normalized to Y=1 instead of replaying the chart preset multipliers.
M shift(const M& basis,double x,double y,double ev){
    const V source=mul(basis,{1,1,1});
    const V white=mul(inverse(xyz),{x/y,1.,(1.-x-y)/y});
    const V destination=mul(basis,white);
    M scale{};
    for(int i=0;i<3;i++)scale[i][i]=destination[i]/source[i]*std::exp2(ev);
    return compose(inverse(basis),compose(scale,basis));
}
void independent(){
    Sample a,b;
    // Different reflectances, scales and casts from both chart families.
    std::mt19937 gen(71253);
    std::array<V,16*10> patches;
    auto random=[&]{return double(gen())/gen.max();};
    for(auto& p:patches){
        double level=.005+1.5*random()*random();
        for(auto& channel:p)channel=level*(.1+.9*random());
    }
    auto input=[&](double u,double v){return patches[int(u*16)+16*int(v*10)];};
    a.fill(input);
    const M models[]={lms,hm::bradfordAP1,identity};
    const char* names[]={"CAT16","Bradford","AP1"};
    for(int index=0;index<3;index++)for(int warm:{0,1}){
        M matrix=warm?shift(models[index],.349,.359,-.47):shift(models[index],.297,.315,.62);
        b.fill([&](double u,double v){return mul(matrix,input(u,v));});
        auto catFit=fit(a.view(),b.view(),false);
        auto bradFit=fit(a.view(),b.view(),true);
        std::cout<<"Independent "<<names[index]<<(warm?" warm":" cool")
                 <<" mean absolute AP1 CAT16 "<<catFit.error<<" Bradford "<<bradFit.error<<std::endl;
        assert(catFit.error<.05 && bradFit.error<.05);
        if(index==0)assert(catFit.error<.00001 && bradFit.error>100*catFit.error);
        if(index==1)assert(bradFit.error<.00001 && catFit.error>100*bradFit.error);
    }
}
void invariants(){
    const V cast={.13,-.08,.21};
    const auto half=hm::bradfordCorrection(cast,.5);
    const auto full=hm::bradfordCorrection(cast,1.);
    const auto twice=compose(half,half);
    const auto zero=hm::bradfordCorrection(cast,0.);
    const auto unity=hm::bradfordCorrection({1.,1.,1.},1.);
    for(int i=0;i<3;i++)for(int j=0;j<3;j++){
        assert(std::abs(zero[i][j]-identity[i][j])<1.e-12);
        assert(std::abs(unity[i][j]-2.*identity[i][j])<1.e-12);
        assert(std::abs(twice[i][j]-full[i][j])<1.e-12);
    }
    // New saved grades carry their basis explicitly, while the existing
    // CAT16 record syntax and precision remain readable.
    Sample ramp;
    ramp.fill([](double u,double){return V{.02+u*.6,.08+u*.1,.07+u*.4};});
    auto view=ramp.view();
    const auto reference=hm::bradfordSample(view);
    const auto last=view.at(0,height-1);
    view.data=reinterpret_cast<char*>(last);
    view.stride=-view.stride;
    assert(hm::bradfordSample(view)==reference);
    for(char kind:{'H','A','F'}){
        hm::Record brad{kind,reference,cast,6};
        const auto saved=hm::pack(brad);
        assert(saved[0]==kind && saved[1]=='6');
        const auto restored=hm::unpack(saved);
        assert(restored.kind==kind && restored.version==6);
        assert(hm::pack(restored)==saved);
        auto old=brad;
        old.version=5;
        const auto legacy=hm::pack(old);
        assert(legacy[1]==(kind=='F'?'3':'5'));
        assert(hm::pack(hm::unpack(legacy))==legacy);
    }
    Sample blank;
    bool rejected=false;
    try{hm::bradfordSample(blank.view());}catch(const std::runtime_error&){rejected=true;}
    assert(rejected);
    // A fully opaque shot can still be unusable in the chosen cone space.
    blank.fill([](double,double){return V{0.,0.,0.};});
    rejected=false;
    try{hm::bradfordSample(blank.view());}catch(const std::runtime_error&){rejected=true;}
    assert(rejected);
}
}
int main(){
    invariants();charts();independent();
    std::cout<<"PASS explicit Bradford profile, neutral invariants, saturation and cross-model error\n";
}
