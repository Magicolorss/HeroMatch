#include "Native.hpp"
#include <cassert>
#include <cstring>
#include <iostream>

using namespace sm;
#include "ChartsLegacy.hpp"

// Procedural floating-point inputs only, no host or file codecs.
namespace {
struct Signal {
    int w,h,stride;
    std::vector<float> values;
    Signal(int width,int height)
      :w(width),h(height),stride(w*4+8),values(size_t(stride)*h){}
    View view(bool reversed=false){
        return {reinterpret_cast<char*>(values.data()+(reversed?(h-1)*stride:0)),
            (reversed?-1:1)*stride*int(sizeof(float)),-17,12,w-17,h+12};
    }
    float* at(int x,int y){return values.data()+y*stride+4*x;}
};

Stats original(View frame){
    float points[36][56][4];
    for(int y=0;y<36;y++)for(int x=0;x<56;x++){
        auto p=frame.at(frame.x1+int((x+.5)*(frame.x2-frame.x1)/56),
                        frame.y1+int((y+.5)*(frame.y2-frame.y1)/36));
        std::copy_n(p,4,points[y][x]);
    }
    return measure({reinterpret_cast<char*>(points),56*16,0,0,56,36});
}

double distance(const Stats& a,const Stats& b){
    double worst=0.;
    for(int i=0;i<5;i++)for(int c=0;c<3;c++)worst=std::max(worst,std::abs(a[i][c]-b[i][c]));
    return worst;
}

template<int grid,int phases>
void boundaries(){
    constexpr int offset=grid/20;
    for(int n:{1,7,35,36,37,55,56,57,1919,1920,2160,3840,8191,131072}){
        int low=int((offset+.5)*n/grid),high=int((grid-offset-.5)*n/grid);
        for(int cell=offset;cell<grid-offset;cell++)for(int phase=0;phase<phases;phase++){
            int pos=hm::detail::sampleAxis<grid,phases>(cell,phase,n);
            assert(pos>=low && pos<=high && pos>=0 && pos<n);
            if(n<=grid)assert(pos==int((cell+.5)*n/grid));
        }
    }
}

void stripes(bool vertical,int step){
    Signal frame(56*(vertical?step:1),36*(vertical?1:step));
    double legacyMax=0.,stratifiedMax=0.;
    Stats ref{},old{},rc3{};
    const float value[2]={float(encode(.18)),float(encode(.36))};
    for(int shift=0;shift<step;++shift){
        for(int y=0;y<frame.h;y++)for(int x=0;x<frame.w;x++){
            auto p=frame.at(x,y);
            p[0]=p[1]=p[2]=value[(((vertical?x:y)+step-shift)%step)>=step/2];
            p[3]=1;
        }
        auto current=hm::sample(frame.view());
        auto stable=hm::stableSample(frame.view());
        auto prior=hm::legacySample(frame.view());
        assert(prior==original(frame.view()));
        if(shift==0){ref=current;old=prior;rc3=stable;}
        legacyMax=std::max(legacyMax,distance(prior,old));
        stratifiedMax=std::max(stratifiedMax,distance(current,ref));
        assert(current==hm::sample(frame.view(true)));
        assert(distance(rc3,stable)<1e-6 && stable==hm::stableSample(frame.view(true)));
    }
    std::cout<<(vertical?"vertical":"horizontal")<<" period "<<step<<" peak percentile deviation EV "
             <<legacyMax<<" -> "<<stratifiedMax<<std::endl;
    assert(legacyMax>.99 && stratifiedMax<1e-6);
}

template<int cols,int rows>void chart(const V (&data)[cols*rows]){
    using Quad=std::array<float,4>;
    std::array<Stats,4> prior{};
    std::array<V,4> previousGain{};
    for(auto size:{std::pair{56,36},std::pair{320,180},std::pair{1280,720},
                   std::pair{1920,1080},std::pair{3840,2160}}){
        int w=size.first,h=size.second;
        Signal numbers(w,h);
        Stats hero{},legacyHero{},rc3Hero{};
        double peakDelta=0.;
        double maxError=0.,maxDrift=0.,legacyMAE=0.,newMAE=0.;
        for(int k=0;k<=3;++k){
            Quad palette[rows*cols];
            for(int i=0;i<rows*cols;i++){
                V rgb=patch(data[i],k,0,i%cols,cols);
                for(int c=0;c<3;c++)palette[i][c]=float(encode(rgb[c]));
                palette[i][3]=1;
            }
            // Mirror the existing procedural chart generator's patch boundaries.
            for(int y=0;y<h;y++){
                int row=rows-1-y*rows/h;
                for(int x=0;x<w;x++){
                    const auto& f=palette[row*cols+x*cols/w];
                    std::memcpy(numbers.at(x,y),f.data(),16);
                }
            }
            auto sample=hm::sample(numbers.view());
            assert(hm::legacySample(numbers.view())==original(numbers.view()));
            if(w==56)assert(sample==original(numbers.view()));
            if(w>=1280)maxDrift=std::max(maxDrift,distance(sample,prior[k]));
            prior[k]=sample;
            auto rc3=hm::stableSample(numbers.view());
            if(k==0){rc3Hero=rc3;hero=sample;legacyHero=original(numbers.view());continue;}
            auto gains=hm::solve(hero,sample,true);
            auto live=hm::solve(rc3Hero,rc3,true);
            if(w>=1280)for(int c=0;c<3;c++)peakDelta=std::max(peakDelta,std::abs(live[c]-previousGain[k][c]));
            previousGain[k]=live;
            double targetEV[]={0,.85,-1.15,.33};
            double delta=std::abs(median({gains[0],gains[1],gains[2]})-targetEV[k]);
            maxError=std::max(maxError,delta);
            auto error=[&](const V& gain){
                auto m=correction(gain,1.);
                double total=0;
                for(int i=0;i<cols*rows;i++){
                    V expected=patch(data[i],0,0,i%cols,cols);
                    Quad out{};
                    transform(palette[i].data(),out.data(),m);
                    for(int c=0;c<3;c++)total+=std::abs(decode(out[c])-expected[c]);
                }
                return total/(3*cols*rows);
            };
            legacyMAE=std::max(legacyMAE,error(hm::solve(legacyHero,original(numbers.view()),true)));
            newMAE=std::max(newMAE,error(gains));
        }
        std::cout<<rows*cols<<" patches "<<w<<"x"<<h<<" max EV error "<<maxError
                 <<" RC3 gain change "<<peakDelta<<" RC2 proxy drift "<<maxDrift<<" max mean AP1 error "<<legacyMAE<<" -> "<<newMAE<<std::endl;
        assert(maxError<.005 && maxDrift==0. && peakDelta<.001);
        assert(newMAE<(w==56?.003:.0016));
    }
}
}
int main(){
    boundaries<56,34>();boundaries<36,52>();
    for(int step:{16,30,32,64}){stripes(true,step);stripes(false,step);}
    chart<6,4>(c24);chart<14,10>(cSG);
}

