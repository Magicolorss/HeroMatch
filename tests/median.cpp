#include "Native.hpp"
#include <cassert>
#include <iostream>

using namespace sm;
#include "ChartsLegacy.hpp"

namespace {
// 56 by 36 synthetic RGBA values, with 52 by 34 active samples after the inset.
struct Grid {
    std::array<float,56*36*4> data{};
    View view(){return {reinterpret_cast<char*>(data.data()),56*16,0,0,56,36};}
    void put(int x,int y,V color){
        auto p=view().at(x,y);
        for(int c=0;c<3;++c)p[c]=float(encode(color[c]));
        p[3]=1;
    }
};
constexpr int count=52*34;

// Alternate the placement of low and high values so a rank cannot be inferred
// from the original spatial order. Zero alpha removes unused entries.
void twoLevels(Grid& grid,int n,int low,double exposure){
    assert(low>=0 && low<=n && n<=count);
    grid.data.fill(0);
    for(int k=0;k<n;k++){
        const int i=k*97%count;
        const double p=(k<low?.18:.36)*exposure;
        grid.put(2+i%52,1+i/52,{p,p*.86,p*.74});
    }
}

void weights(){
    Grid grid;
    // The retained set can start or end on an exact rank edge. Test both
    // exact and fractional edges, odd sizes and the minimum accepted count.
    for(int n:{442,443,1000,1700,1767,count}){
        twoLevels(grid,n,n,1.);
        auto lo=measure(grid.view());
        twoLevels(grid,n,0,1.);
        auto hi=measure(grid.view());
        const int first=49*n/100,last=(51*n+99)/100;
        for(int low:{first-1,first,first+1,n/2,last-1,last,last+1}){
            twoLevels(grid,n,low,1.);
            auto a=measure(grid.view()),b=measure(grid.view(),true);
            assert(a==measure(grid.view(),false));
            for(int i:{0,1,3,4})assert(a[i]==b[i]);
            const double w=std::clamp((.51*n-low)/(.02*n),0.,1.);
            for(int c=0;c<3;c++){
                const double expected=lo[2][c]+w*(hi[2][c]-lo[2][c]);
                assert(std::abs(b[2][c]-expected)<1e-12);
                assert(b[1][c]<=b[2][c] && b[2][c]<=b[3][c]);
            }
        }
    }
    // A 2% band can lie inside one sample, or straddle only two.
    for(auto size:{std::pair{8,4},std::pair{11,3}}){
        const int n=size.first*size.second;
        Grid tiny;
        auto view=tiny.view();view.x2=size.first;view.y2=size.second;
        for(int i=0;i<n;i++){
            double v=i<n/2?.09:.18;
            tiny.put(i%size.first,i/size.first,{v,v,v});
        }
        auto a=measure(view),b=measure(view,true);
        for(int c=0;c<3;++c){
            double expected=(n%2)?a[2][c]:.5*(a[1][c]+a[3][c]);
            assert(std::abs(b[2][c]-expected)<1e-12);
        }
    }
}

void boundary(bool band){
    Grid grid;
    twoLevels(grid,count,count/2,1.);
    const auto ref=measure(grid.view(),band);
    int rejected=0;
    double rankStep=0.,gainStep=0.,error=0.;
    V priorGain{},priorRank{};
    for(int delta=-20;delta<=20;++delta){
        twoLevels(grid,count,count/2+delta,.5);
        auto shot=measure(grid.view(),band);
        V gain{};
        // A failed strict estimate passes through, hence a zero correction.
        try{gain=hm::solve(ref,shot,true);}
        catch(const std::runtime_error&){++rejected;}
        for(int c=0;c<3;c++){
            if(delta!=-20){
                rankStep=std::max(rankStep,std::abs(shot[2][c]-priorRank[c]));
                gainStep=std::max(gainStep,std::abs(gain[c]-priorGain[c]));
            }
            error=std::max(error,std::abs(gain[c]-1.));
        }
        priorGain=gain;priorRank=shot[2];
    }
    std::cout<<(band?"Band":"Sharp")<<" 41 samples of 884 +/- 20 low values, strict bypasses "
             <<rejected<<", peak rank step "<<rankStep<<", peak applied EV step "<<gainStep<<'\n';
    if(band)assert(!rejected && rankStep<.02829 && gainStep<.00001 && error<.00001);
    else assert(rejected==20 && rankStep>.99 && gainStep>.99);
}

template<int cols,int rows>
void chart(const V (&data)[cols*rows],int width,int height){
    Stats ref[2]{};
    double maxError[2]{},maxEV[2]{};
    for(int variant=0;variant<=3;variant++){
        Grid grid;
        V palette[rows*cols];
        for(int i=0;i<rows*cols;i++)palette[i]=patch(data[i],variant,0,i%cols,cols);
        // Sample the same virtual patch positions as the stratified grid.
        for(int j=1;j<35;j++)for(int i=2;i<54;i++){
            int x=hm::detail::sampleAxis<56,34>(i,(11*i+13*j)%34,width);
            int y=hm::detail::sampleAxis<36,52>(j,(17*i+31*j)%52,height);
            grid.put(i,j,palette[(rows-1-y*rows/height)*cols+x*cols/width]);
        }
        for(int b:{0,1}){
            auto s=measure(grid.view(),bool(b));
            if(!variant){ref[b]=s;continue;}
            auto g=hm::solve(ref[b],s,true);
            constexpr double stops[]={0,.85,-1.15,.33};
            maxEV[b]=std::max(maxEV[b],std::abs(median({g[0],g[1],g[2]})-stops[variant]));
            auto m=correction(g,1.);
            double err=0;
            for(int i=0;i<cols*rows;++i){
                V expected=patch(data[i],0,0,i%cols,cols);
                float src[4]={0,0,0,1},dst[4]{};
                for(int c=0;c<3;c++)src[c]=float(encode(palette[i][c]));
                transform(src,dst,m);
                for(int c=0;c<3;c++)err+=std::abs(decode(dst[c])-expected[c]);
            }
            maxError[b]=std::max(maxError[b],err/(3*cols*rows));
        }
    }
    std::cout<<rows*cols<<" patches "<<width<<"x"<<height<<" max mean AP1 error "
             <<maxError[0]<<" -> "<<maxError[1]<<" max EV error "<<maxEV[0]<<" -> "<<maxEV[1]<<'\n';
    assert(maxError[1]<=maxError[0]+1e-7 && maxEV[1]<.005);
}
}
int main(){
    weights();boundary(false);boundary(true);
    for(auto size:{std::pair{56,36},std::pair{320,180},std::pair{1280,720},
                   std::pair{1920,1080},std::pair{3840,2160}}){
        chart<6,4>(c24,size.first,size.second);
        chart<14,10>(cSG,size.first,size.second);
    }
    std::cout<<"PASS fractional rank overlap, two-level transition, chart fidelity\n";
}

