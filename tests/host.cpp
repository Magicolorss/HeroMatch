#include "../src/Plugin.cpp"
#include <cassert>
#include <cstdarg>
#include <iostream>
#include <thread>

#include "mock.hpp"
int main(){
    OfxImageEffectSuiteV1 f{}; OfxPropertySuiteV1 ps{}; OfxParameterSuiteV1 pa{};
    fx=&f;p=&ps;params=&pa;
    installSuites(f,ps,pa);
    {
        Node t;
        t.table()="F3 -0.4 -0.6 -0.7";
        t.values["mode"].b=1;
        t.draw(.18);t.expect(.18*std::exp2(-.6));t.click("inspect");
        assert(t.values["status"].s=="Locked | -0.60 EV | spread 0.00");
        t.values["mode"].b=2;t.draw(.18);t.click("inspect");
        assert(t.values["status"].s=="Locked | +0.00 EV | spread 0.30");
        assert(std::abs(t.dst.data[4]-t.dst.data[5])>.001);
        t.values["mode"].b=99;t.draw(.18);t.expect(.18);
        t.values["mode"].b=0;t.values["strength"].d=.5;t.click("inspect");
        assert(t.values["status"].s=="Locked | -0.30 EV | spread 0.15");
        std::cout<<"PASS correction modes, isolated balance, exposure, strength and invalid selection\n";
    }
    {
        for(auto lock:{"F3 -0.4 -0.6 -0.7","F6 -0.4 -0.6 -0.7"}){
            Node t;
            t.table()=lock;t.values["skin"].d=.65;
            for(int i=0;i<4096;i+=4){
                t.src.data[i]=float(encode(.42));t.src.data[i+1]=float(encode(.25));
                t.src.data[i+2]=float(encode(.165));t.src.data[i+3]=1.f;
            }
            assert(!t.call(kOfxImageEffectActionRender));t.click("inspect");
            assert(t.values["status"].s.find("key 100%")!=std::string::npos);
            t.args.time+=1;t.click("inspect");
            assert(t.values["status"].s.find("key ")==std::string::npos);
            t.draw(.18);t.click("inspect");
            assert(t.values["status"].s.find("key 0%")!=std::string::npos);
            assert(t.table()==lock);
        }
        std::cout<<"PASS locked key follows the source without re-estimating the saved match\n";
    }
    {
        Node hero,target,newHero;
        hero.values["captureModel"].b=1;hero.click("captureModel");
        hero.draw(.18);hero.click("capture");
        assert(hero.table().rfind("H6 ",0)==0);
        target.click("live");target.draw(.36);target.expect(.18);target.click("inspect");
        assert(target.values["status"].s.find("Bradford")!=std::string::npos);
        auto saved=target.table();assert(saved.rfind("A6 ",0)==0);
        target.values["strength"].d=.5;target.click("strength");
        assert(target.table()==saved && target.values["status"].s.find("Check Match")!=std::string::npos);
        target.click("inspect");assert(target.values["status"].s.find("-0.50 EV")!=std::string::npos);
        target.values["strength"].d=1;target.click("strength");
        newHero.draw(.11);newHero.click("capture");
        assert(newHero.table().rfind("H5 ",0)==0);
        target.click("freeze");assert(target.table().rfind("F6 ",0)==0);
        target.draw(.36);target.expect(.18);
        auto locked=target.table();
        Node reopened;reopened.table()=locked;reopened.draw(.36);reopened.expect(.18);
        reopened.values["captureModel"].b=1;reopened.click("captureModel");
        reopened.draw(.36);reopened.expect(.18);assert(reopened.table()==locked);
        hero.click("recall");reopened.click("live");assert(reopened.table()==saved);
        hero.values["captureModel"].b=0;hero.click("captureModel");hero.click("capture");
        assert(hero.values["status"].s.find("Unchanged")==0 && hero.table().rfind("H6 ",0)==0);
        hero.draw(.18);hero.click("capture");assert(hero.table().rfind("H5 ",0)==0);
        publish(std::nullopt); // Isolate this scenario from startup checks below.
        std::cout<<"PASS model persistence, stale readout, recall and separate target locks\n";
    }
    {
        Node hero,live,locked,fresh;
        hero.draw(.18);hero.click("groupLive");
        live.click("live");locked.draw(.36);locked.click("match");
        const auto liveGrade=live.table(),lockGrade=locked.table();
        assert(liveGrade.rfind("A5 ",0)==0 && lockGrade.rfind("F3 ",0)==0);
        hero.click("clear");
        assert(hero.table().empty() && hero.values["status"].s=="Ready | Add Hero Shot");
        fresh.draw(.36);
        for(auto action:{"live","match"}){
            fresh.click(action);
            assert(fresh.table().empty() && fresh.values["status"].s=="Unchanged | Capture a hero first.");
        }
        hero.click("groupLive"); // No fresh render since Clear.
        assert(hero.table().empty());
        live.draw(.09);live.expect(.18);locked.draw(.18);locked.expect(.09);
        assert(live.table()==liveGrade && locked.table()==lockGrade);
        live.click("recall");fresh.click("live");assert(fresh.table()==liveGrade);
        hero.draw(.12);hero.click("groupLive");fresh.click("live");fresh.draw(.24);fresh.expect(.12);
        live.click("clear");fresh.draw(.24);fresh.expect(.12);
        assert(!session && live.table().empty());
        std::cout<<"PASS clear forgets session and readings, preserves other grades, supports recall and recapture\n";
    }
    std::string hero,locked;
    {
        Node h,t,l;
        t.draw(.36);t.click("match");assert(t.table().empty());
        h.draw(.18);h.click("capture");h.expect(.18);hero=h.table();assert(hero.substr(0,2)=="H5");
        t.click("match");locked=t.table();assert(locked.substr(0,2)=="F3");
        t.draw(.36);t.expect(.18);t.draw(.18);t.expect(.09);
        l.click("live");assert(l.table().substr(0,2)=="A5");
        l.draw(.09);l.expect(.18);l.draw(.36);l.expect(.18);
        l.click("freeze");l.draw(.18);l.expect(.09);
        l.click("clear");l.draw(.18);l.expect(.18);
        h.draw(.36);h.click("capture");t.draw(.36);t.expect(.18);
        assert(t.table()==locked);
    }
    assert(meters.empty());assert(!entry(kOfxActionUnload,nullptr,nullptr,nullptr));
    {
        Node h,t;h.table()=hero;t.table()=locked;
        t.draw(.36);t.expect(.18);h.click("recall");t.click("live");t.draw(.09);t.expect(.18);
        t.args.time=9;t.click("match");assert(t.table().substr(0,2)=="A5");
        t.draw(0);t.expect(0);t.click("match");assert(t.table().substr(0,2)=="A5");
        t.draw(.36);t.click("freeze");t.values["strength"].d=0;t.draw(.36);t.expect(.36);
        t.values["strength"].d=1;t.src.step=t.dst.step=-512;t.draw(.36);t.expect(.18);
        t.table()="F3 99 0 -1";t.draw(.36);t.expect(.36);
        t.src.step=1;assert(t.call(kOfxImageEffectActionRender)==kOfxStatFailed);
        auto run=[](){for(int i=0;i<100;++i){Node n;n.click("live");n.draw(.36);n.expect(.18);n.click("freeze");n.draw(.18);n.expect(.09);}};
        std::thread a(run),b(run),c(run);run();a.join();b.join();c.join();
    }
    // A failed, cancelled or empty re-render must not leave a stale hero at that time.
    {
        Node t;
        t.draw(.18);
        t.src.step=1;
        assert(t.call(kOfxImageEffectActionRender)==kOfxStatFailed);
        t.click("capture");
        if(!t.table().empty()){std::cerr<<"FAIL captured stale input after invalid stride\n";return 1;}
        t.src.step=512;
        t.draw(.18);
        f.abort=[](EffectHandle){return 1;};
        assert(t.call(kOfxImageEffectActionRender)==kOfxStatOK);
        f.abort=[](EffectHandle){return 0;};
        t.click("capture");assert(t.table().empty());
        t.draw(.18);
        const auto regular=ps.propGetIntN;
        ps.propGetIntN=[](Props,const char* k,int,int* b){
            b[0]=b[1]=0;b[2]=!strcmp(k,kOfxImageEffectPropRenderWindow)?0:32;b[3]=32;return 0;
        };
        assert(t.call(kOfxImageEffectActionRender)==kOfxStatOK);
        t.click("capture");assert(t.table().empty());
        ps.propGetIntN=regular;
        t.draw(.18);
        t.args.time=2;t.draw(.09);
        t.src.step=1;
        assert(t.call(kOfxImageEffectActionRender)==kOfxStatFailed);
        t.click("capture");assert(t.table().empty());
        t.args.time=1;t.click("capture");assert(t.table().substr(0,2)=="H5");
        t.src.step=512;t.draw(.36);t.click("match");t.draw(.36);t.expect(.18);
        std::cout<<"PASS stale sample rejection, time isolation and recovery\n";
    }
    {
        Node original,other;
        original.draw(.18);other.draw(.09);
        auto& meter=meters.at(original.h());
        const auto staleTicket=meter.begin(2);
        original.click("Source");
        meter.finish(staleTicket,2,Stats{});
        assert(!meter.lookup(2));
        original.click("capture");
        if(!original.table().empty()){std::cerr<<"FAIL prior frame survives source replacement\n";return 2;}
        other.click("capture");assert(other.table().substr(0,2)=="H5");
        original.draw(.18);original.click("match");original.draw(.18);original.expect(.09);
        const auto saved=original.table();
        const auto result=entry(kOfxActionPurgeCaches,original.h(),nullptr,nullptr);
        original.click("capture");
        if(result!=kOfxStatOK || original.table()!=saved){std::cerr<<"FAIL stale capture after host purge\n";return 3;}
        original.draw(.18);original.expect(.09);
        original.click("capture");assert(original.table().substr(0,2)=="H5");
        std::cout<<"PASS source replacement, purge, preserved correction and resampling\n";
    }
    {
        int faults=0;
        auto demand=[&](bool ok,const char* reason){
            if(!ok){std::cerr<<"FAIL "<<reason<<"\n";++faults;}
        };
        Node n;
        n.draw(.18);n.click("capture");
        auto before=n.table();
        n.click("freeze");demand(n.table()==before,"Freeze overwrites saved hero");
        n.table()=locked;n.draw(.36);
        n.src.data[4]=std::numeric_limits<float>::quiet_NaN();
        n.src.data[8]=100.f;
        n.src.data[12]=-std::numeric_limits<float>::max();
        n.src.data[16]=std::numeric_limits<float>::infinity();
        assert(!n.call(kOfxImageEffectActionRender));
        for(int i:{4,8,12,16})demand(!memcmp(n.src.data+i,n.dst.data+i,16),"invalid sample contaminates adjacent channels or overflows");
        demand(std::abs(decode(n.dst.data[20])-.18)<.00001,"bad input escaped its pixel");
        n.draw(.36);
        n.values["balance"].d=std::numeric_limits<double>::quiet_NaN();
        assert(!n.call(kOfxImageEffectActionRender));
        demand(!memcmp(n.src.data,n.dst.data,sizeof(n.src.data)),"nonfinite balance corrupts frame");
        n.values["balance"].d=1;
        n.draw(.36);
        n.args.time=std::numeric_limits<double>::quiet_NaN();
        demand(n.call(kOfxImageEffectActionRender)==kOfxStatFailed,"invalid render time accepted");
        n.args.time=1;n.click("capture");
        demand(n.table()==locked,"unknown frame time retained old sample");
        n.table()=locked;n.draw(.36);
        auto getTime=ps.propGetDouble;
        ps.propGetDouble=[](Props,const char*,int,double*){return kOfxStatFailed;};
        demand(n.call(kOfxImageEffectActionRender)==kOfxStatFailed,"missing render time accepted");
        ps.propGetDouble=getTime;n.click("capture");
        demand(n.table()==locked,"missing timestamp retained old sample");
        if(faults)return 4;
        std::cout<<"PASS exceptional pixels, invalid controls, invalid clock, protected hero\n";
    }


    {
        Node t;
        t.table()=hero;t.click("recall");t.click("live");t.values["softReview"].b=1;
        t.draw(.09);t.expect(.18);
        auto live=hm::unpack(t.table());
        for(double& c:live.ref[4])c+=.6;
        t.table()=hm::pack(live);
        t.draw(.09);float held=t.dst.data[8];
        assert(decode(held)>.12 && decode(held)<.15);
        t.click("freeze");assert(t.table().substr(0,2)=="F3");
        t.draw(.09);assert(std::abs(held-t.dst.data[8])<.000001);
        t.values["softReview"].b=0;t.draw(.09);assert(std::abs(held-t.dst.data[8])<.000001);
        std::cout<<"PASS softened live-to-freeze continuity and independent lock\n";
    }
    {
        Node master,invalid,next;
        master.draw(.18);master.click("capture");
        invalid.draw(0);invalid.click("capture");
        next.draw(.36);next.click("match");
        bool stale=!next.table().empty();
        master.click("recall");
        auto normal=ps.propGetIntN;
        ps.propGetIntN=[](Props,const char* key,int,int* b){
            b[0]=b[1]=0;b[2]=std::strcmp(key,kOfxImagePropRegionOfDefinition)?32:64;b[3]=32;return 0;
        };
        Node patch;
        patch.draw(.36);patch.click("capture");
        bool partial=!patch.table().empty();
        ps.propGetIntN=normal;
        if(stale)std::cerr<<"FAIL a failed hero capture reused the previous scene\n";
        if(partial)std::cerr<<"FAIL an incomplete source replaced the hero\n";
        if(stale || partial)return 7;
        master.click("recall");next.draw(.36);next.click("match");next.draw(.36);next.expect(.18);
        ps.propGetIntN=[](Props,const char* key,int,int* b){
            b[0]=b[1]=0;b[2]=std::strcmp(key,kOfxImagePropRegionOfDefinition)?32:64;b[3]=32;return 0;
        };
        next.draw(.36);next.expect(.18);
        ps.propGetIntN=normal;
        std::cout<<"PASS failed capture clears session, partial metering blocked, locked output preserved\n";
    }

    {
        Node h,t;
        h.draw(.18);h.click("capture");t.click("live");
        const auto a4=t.table();
        t.draw(.36);t.click("inspect");
        assert(t.table()==a4 && t.values["status"].s.find("-1.00 EV")!=std::string::npos);
        t.values["strength"].d=.5;t.click("inspect");
        assert(t.values["status"].s.find("-0.50 EV")!=std::string::npos);
        t.values["strength"].d=1;
        for(int choice:{1,2,3,4}){
            t.values["sampleArea"].b=choice;
            t.click("freeze");assert(t.table()==a4); // stale frame under a different area
            t.click("sampleArea");
            auto area=hm::area({reinterpret_cast<char*>(t.src.data),512,0,0,32,32},choice);
            assert(area.x2-area.x1==(choice==1?16:choice==2?8:10));
            if(choice==3)assert(area.x1==0);
            if(choice==4)assert(area.x2==32);
            for(int y=0;y<32;++y)for(int x=0;x<32;++x){
                auto p=&t.src.data[4*(y*32+x)];
                const bool inside=x>=area.x1 && x<area.x2 && y>=area.y1 && y<area.y2;
                p[0]=p[1]=p[2]=encode(inside?.36:.09);p[3]=1;
            }
            assert(!t.call(kOfxImageEffectActionRender));
            for(int i=0;i<4096;i+=4)
                assert(std::abs(decode(t.dst.data[i])-.5*decode(t.src.data[i]))<.00001);
            t.click("inspect");assert(t.table()==a4);
            assert(t.values["status"].s.find("-1.00 EV")!=std::string::npos);
        }
        t.click("freeze");assert(t.table().substr(0,2)=="F3");
        t.values["sampleArea"].b=0;t.click("sampleArea");t.draw(.18);t.expect(.09);
        t.click("inspect");assert(t.values["status"].s.find("Locked | -1.00 EV")!=std::string::npos);
        h.table()[1]='4';h.click("recall");t.click("live");assert(t.table().substr(0,2)=="A4");
        t.draw(.36);t.expect(.18);t.click("freeze");assert(t.table().substr(0,2)=="F3");
        h.table()[1]='3';h.click("recall");t.click("live");assert(t.table().substr(0,2)=="A3");
        t.draw(.36);t.expect(.18);t.click("freeze");assert(t.table().substr(0,2)=="F3");
        h.draw(.18);h.click("groupLive");assert(h.table().substr(0,2)=="A5");
        t.click("live");t.draw(2.88);t.expect(2.88);t.click("inspect");
        assert(t.values["status"].s.find("Live bypass")!=std::string::npos);
        std::cout<<"PASS selectable metering, versioned references, inspection, stale areas and locked immunity\n";
    }

    assert(meters.empty());std::cout<<"PASS isolated OFX actions, persistence, safeguards, 400 concurrent lifecycles\n";
}
