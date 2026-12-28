#include "Charts.hpp"

// In-process test signals use the independent Bradford adaptation model.
inline V patch(V d50, int variant,double t, int x, int columns) {
    static const M brad={{{.8951,.2664,-.1614},{-.7502,1.7135,.0367},{.0389,-.0685,1.0296}}};
    static const M back=compose(inverse(xyz),inverse(brad));
    static const V ref=mul(brad,{.9642,1,.8249});
    static const V d60=mul(brad,mul(xyz,{1,1,1}));
    V cone=mul(brad,d50);
    for(int i=0;i<3;++i)cone[i]*=d60[i]/ref[i];
    double ev=0;V cast{1,1,1};
    if(variant==1){ev=-.85;cast={1.032,1,.865};}
    if(variant==2){ev=1.15;}
    if(variant==3){ev=-.33;cast={.968,1,1.14};}
    if(variant==4){ev=x<columns/2 ? -1.2:1.1;}
    if(variant==5){ev=1.5*std::sin(6.28318530718*t/120.0);}
    if(variant==6)return {0,0,0};
    for(int i=0;i<3;++i)cone[i]*=std::exp2(ev)*cast[i];
    return mul(back,cone);
}

