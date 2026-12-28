#include "Native.hpp"
#include "Signals.hpp"
#include <cassert>
#include <iostream>
using namespace sm;

namespace {
constexpr int expectedCodes[][7]={{48,64,80,940},{48,64,80,399},{32,48,56,64,72,80,96}};
double code(int c,double x){
    const double s=c?std::copysign(std::sqrt(3.*std::abs(x)),x):
        (x<.018?4.5*x:1.099*std::pow(x,.45)-.099);
    return 64.+s*876.;
}
void levels(){
    static_assert(signals::count==5);
    // Reconstruct the documented digital levels independently on the
    // forward transfer, including the lab's signed extension below black.
    for(int c=0;c<3;c++){
        const int n=c==2?7:4;
        for(int i=0;i<n;i++){
            auto q=signals::linear(c,0,(i+.5)/n,.3);
            assert(q[0]==q[1] && q[1]==q[2]);
            double x=decode(float(encode(q[0])));
            assert(std::abs(code(c,x)-expectedCodes[c][i])<.1);
        }
        for(int i=0;i<48;i++){
            double x=signals::linear(c,0,(i+.5)/48,.675)[0];
            if(i%2)assert(x==0);
            else assert((i%4==0)?x<0:x>0);
        }
        assert(signals::linear(c,0,.5,.9)[0]==.18);
    }
    for(int i=0;i<17;i++){
        double x=signals::linear(3,0,(i+.5)/17,.25)[0];
        assert(std::abs(std::log2(x/.18)-(i-8))<1e-12);
        assert(std::abs(decode(float(encode(x)))/x-1)<2e-6);
    }
    double prior=-1.;
    for(int i=0;i<7;i++){
        double x=signals::linear(3,0,(i+.5)/7,.9)[0];
        assert(x>prior);
        if(i==3)assert(std::abs(encode(x)-.155251141552511)<1e-14);
        if(i==5)assert(std::abs(encode(x)-.413588402492442)<1e-13);
        prior=x;
    }
    for(int col=0;col<12;col++){
        double u=(col+.5)/12;
        auto a=signals::linear(4,0,u,.0625);
        auto b=signals::linear(4,0,u,.8125);
        for(int k=0;k<3;k++)assert(std::abs(b[k]/a[k]-4096)<1e-10);
        assert(*std::max_element(b.begin(),b.end())>1);
    }
    assert(signals::linear(5,0,.5,.5)==V{});
    assert(signals::linear(0,-1,.5,.5)==V{});
    assert(signals::linear(0,0,NAN,.5)==V{});
    for(int c=0;c<signals::count;c++)for(double u:{0.,1.})for(double v:{0.,1.})
        for(auto z:signals::linear(c,0,u,v))assert(std::isfinite(z));
}
Stats sample(int chart,int variant,int w,int h){
    std::vector<float> signal(size_t(w)*h*4);
    View view{reinterpret_cast<char*>(signal.data()),w*16,0,0,w,h};
    for(int y=0;y<h;y++)for(int x=0;x<w;x++){
        auto q=signals::linear(chart,variant,(x+.5)/w,1.-(y+.5)/h);
        auto p=view.at(x,y);
        for(int k=0;k<3;k++)p[k]=float(encode(q[k]));
        p[3]=1;
    }
    return hm::stableSample(view);
}
void recover(int chart,int w,int h){
    const auto reference=sample(chart,0,w,h);
    for(int variant=1;variant<=3;variant++){
        const auto shot=sample(chart,variant,w,h);
        const auto g=hm::solve(reference,shot,true);
        constexpr double expected[]={0,.85,-1.15,.33};
        const auto ev=median({g[0],g[1],g[2]});
        const auto m=correction(g,1.);
        if(chart<3){
            const int n=chart==2?7:4;
            for(int i=0;i<n;i++){
                const auto q=signals::linear(chart,variant,(i+.5)/n,.3);
                float input[4]={float(encode(q[0])),float(encode(q[1])),float(encode(q[2])),1.f};
                float output[4]{};
                transform(input,output,m);
                for(int k=0;k<3;k++){
                    double recovered=code(chart,decode(output[k]));
                    assert(std::abs(recovered-expectedCodes[chart][i])<.1);
                }
            }
        }
        double before=0,after=0;
        for(int y=0;y<30;y++)for(int x=0;x<53;x++){
            double u=(x+.5)/53,v=(y+.5)/30;
            auto a=signals::linear(chart,0,u,v);
            auto b=signals::linear(chart,variant,u,v);
            auto c=mul(m,b);
            for(int k=0;k<3;k++){
                before+=std::abs(a[k]-b[k]);
                after+=std::abs(a[k]-c[k]);
            }
        }
        std::cout<<signals::label(chart)<<" "<<w<<"x"<<h<<" variant "<<variant
                 <<" EV "<<ev<<" residual ratio "<<after/before<<std::endl;
        assert(std::abs(ev-expected[variant])<((chart<4||variant==2)?.002:.01));
        assert(before>0 && after/before<((chart<4||variant==2)?.0001:.10));
    }
}
}
int main(){
    levels();
    for(int c=0;c<signals::count;c++){
        recover(c,320,180);
        recover(c,1280,720);
    }
    std::cout<<"PASS PLUGE signal levels, signed black, ACEScct toe, exposure wedge and AP1 hue stress\n";
}
