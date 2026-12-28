#include "../src/Plugin.cpp"
#include <cassert>
#include <iostream>

template <int cols,int rows>
void checkChart(const V (&chart)[cols*rows],bool soft){
    constexpr int w=56,h=36;
    auto compute=[&](int variant){
        float values[h*w*4];
        for(int y=0;y<h;++y)for(int x=0;x<w;++x){
            int col=(2*x+1)*cols/(2*w),row=(2*y+1)*rows/(2*h);
            V rgb=patch(chart[row*cols+col],variant,0,col,cols);
            float* dst=values+4*(w*y+x);
            for(int c=0;c<3;++c)dst[c]=float(encode(rgb[c]));
            dst[3]=1;
        }
        return hm::sample({reinterpret_cast<char*>(values),16*w,0,0,w,h});
    };
    auto hero=hm::unpack(hm::pack({'H',compute(0),{}})).ref;
    for(int k=1;k<=3;++k){
        auto gains=hm::unpack(hm::pack({'F',{},soft?hm::softened(hero,compute(k),true):hm::solve(hero,compute(k),true)})).gains;
        auto m=correction(gains,1);
        double before=0,after=0;
        for(int i=0;i<cols*rows;++i){
            auto ref=patch(chart[i],0,0,i%cols,cols);
            auto input=patch(chart[i],k,0,i%cols,cols);
            float x[4]={0,0,0,1},z[4]{};
            for(int j=0;j<3;++j)x[j]=encode(input[j]);
            transform(x,z,m);
            for(int j=0;j<3;++j){
                before+=std::abs(input[j]-ref[j]);
                after+=std::abs(decode(z[j])-ref[j]);
            }
        }
        std::cout<<(soft?"Soft ":"Classic ")<<cols*rows<<" patches variant "<<k<<" mean absolute linear AP1 difference "
                 <<before/(3*cols*rows)<<" -> "<<after/(3*cols*rows)<<"\n";
        assert(after<.1*before);
    }
}
int main(){for(bool soft:{false,true}){checkChart<6,4>(c24,soft);checkChart<14,10>(cSG,soft);}}
