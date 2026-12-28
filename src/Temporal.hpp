#pragma once
#include "Native.hpp"
#include "Adaptation.hpp"
#include "Skin.hpp"

namespace hm {
// Statistics only. Each render assembles its own short window, never a
// playback history. The center must be valid and always controls output.
struct ScanLimits { double shift=.60, spread=.30, shape=.50; };
struct Window {
    std::array<Stats,5> samples{};
    int n=0;
    bool add(const Stats& sample,ScanLimits limits={}){
        if(n>=5)return false;
        for(const auto& rank:sample)for(double value:rank)
            if(!std::isfinite(value))return false;
        if(n){
            double minShift=100.,maxShift=-100.;
            for(int c=0;c<3;++c){
                const double shift=sample[2][c]-samples[0][2][c];
                if(std::abs(shift)>limits.shift)return false;
                minShift=std::min(minShift,shift);maxShift=std::max(maxShift,shift);
                for(int i=0;i<5;++i)
                    if(std::abs(sample[i][c]-samples[0][i][c]-shift)>limits.shape)return false;
            }
            if(maxShift-minShift>limits.spread)return false;
        }
        samples[n++]=sample;return true;
    }
    std::optional<Stats> result()const{
        if(!n)return {};
        auto combined=samples[0];
        if(n==1)return combined;
        for(int i=0;i<5;++i)for(int c=0;c<3;++c){
            std::array<double,5> a{};
            for(int j=0;j<n;++j)a[j]=samples[j][i][c];
            std::sort(a.begin(),a.begin()+n);
            combined[i][c]=(a[n/2]+a[(n-1)/2])*.5;
        }
        return combined;
    }
};
struct MeterInfo {
    int radius=0;
    // Indices correspond to the stored reference versions 3 through 6.
    std::array<int,4> count{};
    double coverage=-1.;
    bool scanned=false;
};
inline Stats profileSample(View frame,int version){
    if(version==3)return legacySample(frame);
    if(version==4)return sample(frame);
    if(version==6)return bradfordSample(frame);
    return stableSample(frame);
}
inline double keyCoverage(View v){
    // One sample per cell over the full picture. A fixed center in every
    // cell can read just one stripe of a repeating pattern as the shot pans.
    const int w=v.x2-v.x1,h=v.y2-v.y1;
    if(w<=0 || h<=0)return -1.;
    constexpr int cols=56,rows=32;
    // Give each column a separate permutation of x phases, each row a
    // separate permutation of y phases. Linear phase steps can alias on
    // diagonals and checks. Build the table at compile time for stable
    // samples across renders, with no random state on the render thread.
    static constexpr auto offsets=[]{
        std::array<std::array<uint16_t,2>,cols*rows> grid{};
        uint32_t state=0x9e3779b9u;
        auto pick=[&](int count){
            state^=state<<13;state^=state>>17;state^=state<<5;
            return int(state%count);
        };
        for(int y=0;y<rows;y++)for(int x=0;x<cols;x++){
            // Inside-out Fisher-Yates shuffle on both axes.
            auto& here=grid[y*cols+x];
            auto& a=grid[pick(y+1)*cols+x][0];
            auto& b=grid[y*cols+pick(x+1)][1];
            here[0]=a;a=y;
            here[1]=b;b=x;
        }
        // Jitter within each phase to avoid locking to high-resolution stripes.
        for(auto& cell:grid)for(auto& axis:cell)axis=axis*256+pick(256);
        return grid;
    }();
    const int nx=std::min(w,cols),ny=std::min(h,rows);
    const double sx=double(w)/(nx*rows*256),sy=double(h)/(ny*cols*256);
    double sum=0;int n=0;
    for(int j=0;j<ny;j++)for(int i=0;i<nx;i++){
        const auto [px,py]=offsets[j*cols+i];
        const int x=int((i*rows*256+px+.5)*sx);
        const int y=int((j*cols*256+py+.5)*sy);
        auto q=v.at(v.x1+x,v.y1+y);
        if(q[3]>=.999f && usable(q)){sum+=skinWeight(linear(q));++n;}
    }
    return n ? sum/n : -1.;
}
}
