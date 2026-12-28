#include "../src/Render.hpp"
#include <iostream>
#include <cassert>
#include <chrono>
#include <random>
using namespace sm;
namespace {
using FP=std::vector<float>;
void scalar(const FP& a,FP& b,const M& m) {
    for(size_t i=0;i<a.size();i+=4){
        if(a[i+3]>=.999f)transform(a.data()+i,b.data()+i,m);
        else std::memcpy(b.data()+i,a.data()+i,16);
    }
}
void check(int width,int height,V gain,double strength,bool reverse,bool inplace,bool measure) {
    size_t count=size_t(width)*height*4;
    std::mt19937 rng(71461);std::uniform_real_distribution<float> random(-.12f,1.2f);
    FP source(count),expected(count),actual(count);
    for(size_t i=0;i<count;i+=4){
        for(int c=0;c<3;++c)source[i+c]=random(rng);
        source[i+3]=1;
    }
    for(size_t i=0;i<count;i+=208)source[i+3]=.76f;
    if(count>80){
        source[4]=std::numeric_limits<float>::quiet_NaN();
        source[8]=std::numeric_limits<float>::infinity();
        source[12]=-std::numeric_limits<float>::max();
        source[16]=100.f;
        source[23]=std::numeric_limits<float>::quiet_NaN();
        source[24]=float(hm::Kernel::toe);
        source[28]=std::nextafter(source[24],1.f);
        source[32]=std::nextafter(source[24],0.f);
    }
    const hm::Kernel k(gain,strength);
    auto view=[&](FP& data)->View{
        return {reinterpret_cast<char*>(data.data()+(reverse?(height-1)*width*4:0)),(reverse?-16:16)*width,-7,9,width-7,height+9};
    };
    int w[]={-7,9,width-7,height+9};
    auto slow=[&]{scalar(source,expected,k.m);};
    auto fast=[&]{
        if(inplace)actual=source;
        assert(hm::process(k,view(inplace?actual:source),view(actual),w,[]{return false;}));
    };
    slow();fast();
    double maxError=0;
    for(size_t i=0;i<count;i+=4){
        if(!(source[i+3]>=.999f)||!usable(&source[i]))
            assert(!std::memcmp(&source[i],&actual[i],16));
        else{
            assert(actual[i+3]==source[i+3]);
            for(int c=0;c<3;++c){
                const double diff=std::abs(double(expected[i+c])-actual[i+c]);
                assert(std::isfinite(diff));
                maxError=std::max(maxError,diff/std::max(1.,std::abs(double(expected[i+c]))));
            }
        }
    }
    assert(maxError<=2e-6);
    if(measure){
        auto elapsed=[](auto& fn){
            auto t=std::chrono::steady_clock::now();fn();
            return std::chrono::duration<double,std::milli>(std::chrono::steady_clock::now()-t).count();
        };
        std::vector<double> ref,update;
        for(int i=0;i<5;++i){ref.push_back(elapsed(slow));update.push_back(elapsed(fast));}
        std::cout<<width<<"x"<<height<<(k.neutral?" exposure":" color")<<" reference_ms="<<median(ref)
            <<" new_ms="<<median(update)<<" ratio="<<median(ref)/median(update)<<" max_scaled_error="<<maxError<<"\n";
    }
    auto input=view(source),out=view(actual);
    if(width>8 && height>4) {
        std::fill(actual.begin(),actual.end(),-99.f);
        int crop[]={w[0]+3,w[1]+1,w[2]-3,w[3]-1};
        assert(hm::process(k,input,out,crop,[]{return false;}));
        assert(*out.at(w[0],w[1])==-99.f && *out.at(w[2]-1,w[3]-1)==-99.f);
        assert(*out.at(w[0]+3,w[1]+1)!=-99.f);
        assert(!hm::process(k,input,out,w,[]{return true;}));
    }
}
}
int main(int argc,char**){
    if(argc>1){
        for(int w:{1920,3840})for(V gain:{V{-.9,-.9,-.9},V{.18,-.12,.45}})
            check(w,w*9/16,gain,1,false,false,true);
        return 0;
    }
    for(int n:{1,3,17,191,192,193,399,1027})for(bool r:{false,true})for(bool inPlace:{false,true})
        for(V g:{V{2.,2.,2.},V{-3.,-3.,-3.},V{.8,.7,.6},V{-.25,-.25,-.249999},V{0,0,0}})
            check(n,n==1027?263:13,g,.875,r,inPlace,false);
    std::cout<<"PASS transform parity, HDR, toe, signed stride, invalid pixels, windows, in-place, cancellation\n";
}
