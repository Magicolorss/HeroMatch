-- Visibility planning uses all active upper tracks, including out-of-group clips.
-- All timeline and graph objects are mocks. No Resolve API is loaded.
local fixture=assert(io.open('tests/group.lua')):read('*a')
local header=assert(fixture:match('^(.-)local function noop%(%)end'))
assert(loadstring(header..[=[
local extend,visit=assert(loadstring(src.."\nreturn extendPlan,seekLive"))()
local function noop()end
local lookups,seeks,changes,position=0,0,0,0
local base=86400
local step=24
local function place(i,track,at,finish,group)
    local x=clip(i,group,track)
    x.at=at;x.stop=finish
    function x:GetEnd()return self.stop end
    return x
end
function timeline:GetTrackCount()return 4 end
function timeline:GetIsTrackEnabled(_,v)return v~=4 end
function timeline:GetItemListInTrack(_,v)
    lookups=lookups+1
    local t={}
    for i,x in pairs(all)do if x.track==v then t[2*i+1]=x end end
    return t
end
function G:GetClipsInTimeline()
    local t={}
    for i,x in pairs(all)do if x.g==G then t[3*i]=x end end
    return t
end
function timeline:GetSetting(k)
    if k=="timelineFrameRate" then return step elseif k=="timelineDropFrameTimecode" then return "0" end
    return ""
end
function timeline:GetCurrentTimecode()return tc(position,step,false)end
function timeline:SetCurrentTimecode(value)
    local h,m,s,f=value:match("^(%d+):(%d+):(%d+):(%d+)$")
    position=((h*60+m)*60+s)*step+f
    seeks=seeks+1
    self.current=nil
    for _,x in pairs(all)do
        if not x.muted and x.track<4 and x.at<=position and position<x.stop and
           (not self.current or x.track>self.current.track) then self.current=x end
    end
    return true
end
for _,rate in ipairs({24,25})do
    all={};step=rate;base=3600*step
    hero=place(1,1,base,base+step,G)
    function hero:CopyGrades(items)
        assert(#items==1 and items[1]==timeline.current)
        changes=changes+1;items[1].tools={"OFX: HeroMatch"};return true
    end
    for i=1,13 do place(i+1,1,base+step*i,base+step*(i+1),G) end
    local a=base+step
    local overlay=place(20,2,a+8,a+16,other)
    place(21,3,a+step,a+2*step,other) -- locked, still visible
    place(22,4,a+2*step,a+3*step,other) -- muted track
    place(23,2,a+3*step,a+4*step,other).muted=true
    place(24,3,a+4*step+1,a+4*step+15,other) -- prefer a clean window over a single
    place(25,2,a+4*step+14,a+4*step+18,other) -- overlaps previous mask
    place(26,2,a+5*step+3,a+6*step,other) -- only three clear frames
    place(27,2,a+6*step,a+7*step-1,other) -- one clear frame
    timeline.current=hero;position=base+4
    lookups,seeks,changes=0,0,0
    local plan=extend(inspect(true),false)
    assert(#plan.rows==13 and #plan.list==12 and plan.skip==1,"covered shot was offered for matching")
    assert(plan.rows[2].state=="Protected" and plan.rows[2].reason=="Fully covered" and plan.rows[2].tc=="—")
    assert(plan.rows[1].tc==tc(a+(rate==24 and 5 or 18),step,false),"no clean window selected around overlay")
    assert(plan.rows[3].tc==tc(a+2*step+math.floor((step-1)/2),step,false))
    assert(plan.rows[4].tc==tc(a+3*step+math.floor((step-1)/2),step,false))
    assert(plan.rows[5].tc==tc(a+4*step+20,step,false))
    assert(plan.rows[6].tc==tc(a+5*step+1,step,false))
    assert(plan.rows[7].tc==tc(a+7*step-1,step,false))
    assert(seeks==0 and changes==0 and lookups<=4,"preview rescanned video tracks per target")
    run(plan,true,noop,val(false))
    assert(#plan.done==12 and changes==12 and all[3].version=="Original")
    assert(lookups<=8,"grade pass re-enumerated all tracks per target")
    visit(plan,plan.rows[1]);assert(timeline.current==all[2] and position==a+(rate==24 and 5 or 18))
    assert(undo(plan)==12 and all[3].version=="Original")
    hero.enabled=true;position=base+4;timeline.current=hero
    local updated=extend(inspect(true),false)
    overlay.at=a;overlay.stop=a+step
    local oldSeek=timeline.SetCurrentTimecode
    function timeline:SetCurrentTimecode(time)
        assert(time~=updated.rows[1].tc,"covered sample was visited")
        return oldSeek(self,time)
    end
    run(updated,true,noop,val(false))
    assert(updated.rows[1].state=="Skipped" and all[2].version=="Original" and #updated.done==11)
    assert(undo(updated)==11);timeline.SetCurrentTimecode=oldSeek
    hero.enabled=true;timeline.current=hero;position=base+4
    local prior=extend(inspect(true),false)
    overlay.muted=true
    local fresh=extend(prior,false)
    assert(fresh.rows[1].omit and fresh.rows[1].state=="Excluded")
    local getList=timeline.GetItemListInTrack
    timeline.GetItemListInTrack=function(self,k,v)if v==2 then return nil end;return getList(self,k,v)end
    assert(not pcall(extend,fresh,false))
    timeline.GetItemListInTrack=getList
    print("PASS visible sampling "..rate.." fps, 12 matches, covered targets, overlap changes and restore")
end
-- A small exhaustive reference checks every possible sample without using
-- the interval merge or search code from the product.
local geometry,choose=assert(loadstring(src.."\nreturn layout,visibleSample"))()
local seed=8233
local function nextInt(n)seed=(seed*16807)%2147483647;return seed%n end
for test=1,2048 do
    all={}
    local first=base+nextInt(20)
    local length=1+nextInt(60)
    local masks={}
    for j=1,nextInt(13) do
        local start=nextInt(length+16)-8
        local duration=1+nextInt(19)
        local v=2+nextInt(3)
        local x=place(j,v,first+start,first+start+duration,other)
        x.muted=nextInt(5)==0
        if v~=4 and not x.muted then
            for k=start,start+duration-1 do masks[k]=true end
        end
    end
    local best,score
    local mid=math.floor((length-1)/2)
    for i=0,length-1 do
        if not masks[i] then
            local a,b=0,0
            for d=1,2 do if i-d<0 or masks[i-d] then break end;a=a+1 end
            for d=1,2 do if i+d>=length or masks[i+d] then break end;b=b+1 end
            local rank=1000*math.min(a,b)+100*(a+b)-math.abs(i-mid)
            if not score or rank>score then best,score=first+i,rank end
        end
    end
    assert(choose(geometry(timeline,false),1,first,first+length)==best,"window mismatch "..test)
end
print("PASS visible frame reference across 2048 seeded overlap layouts")
]=]))()
