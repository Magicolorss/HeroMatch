// Repeatable experiment on log2 AP1 meter statistics. No host or file I/O.
// A synthetic discontinuity is labeled by construction, not by the gate under test.
#include "Temporal.hpp"
#include <cassert>
#include <iomanip>
#include <iostream>
#include <random>
#include <vector>
using namespace sm;
namespace {
using Limits=hm::ScanLimits;
constexpr Limits release{.60,.30,.50};
struct Case {
    Stats center{};
    std::array<Stats,4> near{};
    std::array<bool,4> foreign{};
    int radius=1;
};
std::vector<Case> makeCases(unsigned seed,int count){
    std::mt19937 rng(seed);
    std::normal_distribution<double> normal;
    std::uniform_real_distribution<double> uniform;
    std::vector<Case> set(count);
    for(int k=0;k<count;++k){
        auto& v=set[k];v.radius=1+k%2;
        const double jitter=.008+.064*uniform(rng);
        const double sign=rng()%2?1.:-1.;
        const int cutSide=int(rng()%2),firstBad=int(rng()%v.radius),kind=(k/2)%6;
        const double level=sign*(.18+.73*uniform(rng));
        const double tint=sign*(.09+.39*uniform(rng));
        const double shape=sign*(.25+.47*uniform(rng));
        auto sample=[&](bool foreign){
            Stats s{};
            const double offset=std::clamp(jitter*normal(rng),-.22,.22);
            const double cast=.025*normal(rng);
            for(int i=0;i<5;++i)for(int c=0;c<3;++c){
                s[i][c]=1.6*(i-2)-3.1+.03*(c-1)+offset+cast*(c-1)+.016*normal(rng);
                if(foreign){
                    if(kind==2||kind==5)s[i][c]+=level;
                    if(kind==3||kind==5)s[i][c]+=(c-1)*tint;
                    if(kind==4)s[i][c]+=(i-2)*.5*shape+level*.35;
                }
            }
            return s;
        };
        v.center=sample(false);
        for(int j=0;j<4;++j){
            v.foreign[j]=kind>=2 && j/2==cutSide && j%2>=firstBad;
            v.near[j]=sample(v.foreign[j]);
        }
    }
    return set;
}
struct Metric {
    double error=0,tail=0,leak=0,retained=0;
    double cost()const{return error+.20*tail+.025*leak;}
};
Metric audit(const std::vector<Case>& set,Limits limits){
    Metric m;
    std::vector<double> errors;
    int clean=0,used=0,bad=0,leaked=0;
    for(const auto& v:set){
        hm::Window window;
        const bool valid=window.add(v.center,limits);assert(valid);
        bool contaminated=false,hasCut=false;
        for(int side=0;side<2;++side){
            bool open=true;
            for(int i=0;i<v.radius;++i){
                const int j=2*side+i;
                open=open&&window.add(v.near[j],limits);
                if(v.foreign[j]){hasCut=true;contaminated|=open;}
                else{++clean;used+=open;}
            }
        }
        const auto estimate=window.result().value();
        double e=0;
        for(int c=0;c<3;++c)e+=std::abs(estimate[2][c]-(-3.1+.03*(c-1)))/3;
        m.error+=e;errors.push_back(e);bad+=hasCut;leaked+=contaminated;
    }
    const auto ix=99*errors.size()/100;
    std::nth_element(errors.begin(),errors.begin()+ix,errors.end());
    m.tail=errors[ix];m.error/=errors.size();m.leak=double(leaked)/bad;m.retained=double(used)/clean;
    return m;
}
void print(const char* key,Metric v){
    std::cout<<"\""<<key<<"\":{\"mae_ev\":"<<v.error<<",\"p99_ev\":"<<v.tail
             <<",\"cut_leak_rate\":"<<v.leak<<",\"clean_retention\":"<<v.retained<<"}";
}
bool safe(Metric test,Metric prior){
    return test.retained>=.99 && test.error<=prior.error*1.005 && test.tail<=prior.tail*1.02 &&
           test.leak<=prior.leak;
}
}
int main(int argc,char** argv){
    assert(argc==1||argc==2||argc==5);
    const unsigned seed=argc>1?unsigned(std::stoul(argv[1])):73061;
    const Limits current=argc==5?Limits{std::stod(argv[2]),std::stod(argv[3]),std::stod(argv[4])}:Limits{};
    assert(current.shift>=.28&&current.shift<=.60&&current.spread>=.18&&current.spread<=.30&&current.shape>=.25&&current.shape<=.50);
    const auto train=makeCases(seed,768);
    std::mt19937 rng(seed^0x1253ab3u);
    std::uniform_real_distribution<double> uniform;
    Limits next=current;
    double cost=audit(train,current).cost();
    for(int i=0;i<48;++i){
        const Limits trial{.28+.32*uniform(rng),.18+.12*uniform(rng),.25+.25*uniform(rng)};
        const Metric score=audit(train,trial);
        if(score.retained>=.995 && score.cost()<cost){cost=score.cost();next=trial;}
    }
    bool accept=true;
    Metric stock{},prev{},chosen{};
    for(unsigned j=0;j<5;++j){
        const auto hold=makeCases(j==4?952913u:((seed^0x4a9b1705u)+j*2654435761u),1536);
        auto x=audit(hold,release),y=audit(hold,current),z=audit(hold,next);
        assert(x.retained>.99 && x.error<.07 && x.tail<.25 && x.leak<.65);
        accept=accept&&safe(z,x)&&safe(z,y);
        auto mean=[](Metric& to,Metric from){
            to.error+=from.error/5;to.tail+=from.tail/5;
            to.leak+=from.leak/5;to.retained+=from.retained/5;
        };
        mean(stock,x);mean(prev,y);mean(chosen,z);
    }
    accept=accept && chosen.cost()<.999*prev.cost() && chosen.error<=prev.error && chosen.tail<=prev.tail;
    std::cout<<std::setprecision(15)<<"{\"seed\":"<<seed<<",\"train_cases\":768,\"validation_cases\":7680,"
             <<"\"shift\":"<<next.shift<<",\"spread\":"<<next.spread<<",\"shape\":"<<next.shape<<",";
    print("stock",stock);std::cout<<",";print("incumbent",prev);std::cout<<",";print("proposal",chosen);
    std::cout<<",\"accept\":"<<(accept?"true":"false")<<"}\n";
}
