#include "../src/Native.hpp"
#include <iostream>
#include <cassert>
#include <iomanip>
#include <random>
#include <vector>
using namespace sm;
namespace {
struct Trial {Stats shot{};V truth{};};
const Stats hero={{{-6,-6.1,-6.2},{-4.8,-4.9,-5.1},{-3,-3.1,-3.2},{-1.6,-1.8,-2},{-.4,-.5,-.9}}};
std::vector<Trial> generate(unsigned seed,int count){
    std::mt19937 rng(seed);
    std::uniform_real_distribution<double> unit(-1,1);
    std::normal_distribution<double> noise;
    std::vector<Trial> data;
    for(int j=0;j<count;++j){
        double ev=2*unit(rng);
        V truth={ev+.16*unit(rng),ev,ev+.16*unit(rng)};
        const double sigma=.003+.027*std::abs(unit(rng));
        for(int frame=0;frame<12;++frame){
            Trial f;
            f.truth=truth;
            int contaminated=(j%3==0)?int(rng()%5):-1;
            double outlier=.24*unit(rng);
            for(int q=0;q<5;++q){
                double common=.5*sigma*noise(rng)+(q==contaminated?outlier:0.);
                for(int c=0;c<3;++c){
                    const double e=common+sigma*noise(rng)*(q==0||q==4?1.45:1.);
                    f.shot[q][c]=hero[q][c]-truth[c]+std::clamp(e,-.34,.34);
                }
            }
            data.push_back(f);
        }
    }
    return data;
}
struct Metrics {
    double error=0,jitter=0,tail=0;
    double loss()const{return error+.4*jitter+.2*tail;}
};
Metrics evaluate(const std::vector<Trial>& data,hm::Tuning tune,bool classic=false){
    Metrics m;V prev{};
    std::vector<double> errs;
    errs.reserve(3*data.size());
    for(size_t n=0;n<data.size();++n){
        const auto& f=data[n];
        auto fit=classic ? hm::solve(hero,f.shot,true):hm::softened(hero,f.shot,true,tune);
        for(int c=0;c<3;++c){
            const double err=std::abs(fit[c]-f.truth[c]);
            assert(std::isfinite(err)&&err<.5);
            errs.push_back(err);m.error+=err;
            if(n%12)m.jitter+=std::abs(fit[c]-prev[c]);
        }
        prev=fit;
    }
    const auto index=errs.size()*99/100;
    std::nth_element(errs.begin(),errs.begin()+index,errs.end());
    m.tail=errs[index];
    m.error/=errs.size();m.jitter/=3*(data.size()-data.size()/12);
    return m;
}
double ramp(bool classic,hm::Tuning t){
    // One percentile drifts across the strict-review cutoff. A rejection
    // produces the same zero correction as the plug-in's live fallback.
    double last=1,maxStep=0;
    for(int n=0;n<=800;++n){
        auto shot=hero;
        for(auto& q:shot)for(double& v:q)v-=1.;
        shot[4][0]-=.001*n;
        double value=0;
        try{value=(classic?hm::solve(hero,shot,true):hm::softened(hero,shot,true,t))[1];}
        catch(const std::runtime_error&){assert(n>=719);}
        maxStep=std::max(maxStep,std::abs(value-last));last=value;
    }
    assert(last==0);
    return maxStep;
}
void print(const char* label,Metrics m){
    std::cout<<"\""<<label<<"\":{\"mae_ev\":"<<m.error<<",\"step_ev\":"<<m.jitter
             <<",\"p99_ev\":"<<m.tail<<",\"loss\":"<<m.loss()<<"}";
}
// Compare on 16 independent, changing validation sets. Each includes 384
// sequences. Avoid accepting average improvements at the cost of tail risk.
struct Audit {
    double before=0,after=0,peak=0,errDelta=0,stepDelta=0;
    int worse=0;
    bool pass()const{
        return after<=before && peak<=1.015 && worse<=8 &&
               errDelta<=0 && stepDelta<=0;
    }
};
Audit qualify(unsigned seed,hm::Tuning current,hm::Tuning trial){
    Audit a{};
    for(unsigned i=0;i<16;++i){
        const auto set=generate((seed^0xa341316cu)+2654435761u*i,384);
        const auto x=evaluate(set,current);
        const auto y=evaluate(set,trial);
        const auto z=evaluate(set,{});
        const double baseline=std::min(x.tail,z.tail);
        a.before+=baseline;a.after+=y.tail;
        a.peak=std::max(a.peak,y.tail/baseline);
        a.worse+=y.tail>baseline;
        a.errDelta+=y.error-std::min(x.error,z.error);
        a.stepDelta+=y.jitter-std::min(x.jitter,z.jitter);
    }
    return a;
}

bool improves(Metrics x,Metrics y){
    return x.loss()<.999*y.loss() && x.error<=y.error && x.jitter<=y.jitter &&
        x.tail<=1.015*y.tail;
}
}
int main(int argc,char** argv){
    unsigned seed=argc>1?unsigned(std::stoul(argv[1])):73061;
    const hm::Tuning current=argc>3 ? hm::Tuning{std::stod(argv[2]),std::stod(argv[3])}:hm::Tuning{};
    assert(.008<=current.radius && current.radius<=.15 && current.mix>=.2 && current.mix<=1.);
    const auto train=generate(seed,192);
    const auto hold=generate(seed^0x56416c31u,384);
    const auto baseline=generate(761239,384);
    auto best=current;
    double loss=evaluate(train,best).loss();
    std::mt19937 gen(seed^301);
    std::uniform_real_distribution<double> radius(.008,.15),mix(.2,1);
    for(int i=0;i<96;++i){
        hm::Tuning trial{radius(gen),mix(gen)};
        double cost=evaluate(train,trial).loss();
        if(cost<loss){loss=cost;best=trial;}
    }
    auto normal=evaluate(hold,{},true),stock=evaluate(hold,{}),prev=evaluate(hold,current);
    auto proposed=evaluate(hold,best);
    const auto anchor=evaluate(baseline,best);
    const bool firstPass=improves(proposed,prev) && improves(anchor,evaluate(baseline,current)) &&
        proposed.loss()<stock.loss() && ramp(false,best)<.01;
    const auto audit=qualify(seed,current,best);
    const bool accept=firstPass && audit.pass();
    const double hard=ramp(true,{}),soft=ramp(false,{});
    assert(hard>.95 && soft<.01 && stock.loss()<normal.loss());
    std::cout<<std::setprecision(12)<<"{\"seed\":"<<seed<<",\"train_frames\":"<<train.size()
             <<",\"holdout_frames\":"<<hold.size()<<",\"max_step_hard_ev\":"<<hard
             <<",\"max_step_soft_ev\":"<<soft<<",";
    print("classic",normal);std::cout<<",";print("soft",stock);std::cout<<",";
    print("incumbent",prev);std::cout<<",";print("proposal",proposed);
    std::cout<<",\"extra_validation_sets\":16,\"extra_validation_frames\":73728"
             <<",\"worse_tail_sets\":"<<audit.worse<<",\"max_tail_ratio\":"<<audit.peak
             <<",\"aggregate_tail_ratio\":"<<audit.after/audit.before
             <<",\"tail_pass\":"<<(audit.pass()?"true":"false");
    std::cout<<",\"accept\":"<<(accept?"true":"false")<<",\"radius\":"<<best.radius
             <<",\"mix\":"<<best.mix<<"}\n";
}
