-- Run from the source root with Lua 5.1. Only simulated Resolve objects are used.
local group=assert(io.open("tests/group.lua")):read("*a")
local header=assert(group:match("^(.-)local function noop%(%)end"))
assert(loadstring(header..[=[
local extend=setfenv(assert(loadstring(src.."\nreturn extendPlan")),getfenv(1))()
local function noop()end
local seek=timeline.SetCurrentTimecode
local function setup(rate,whole)
    -- Only two targets. Use sparse tables, one clip on each video track.
    all={}
    hero=clip(1,G,1);target=clip(2,G,2);second=clip(3,G,3)
    local clock={rate=rate or 24,drop=false}
    local fps=math.floor(clock.rate+.5)
    target.at=fps;second.at=2*fps
    timeline.current=hero;timeline.parked=hero;timeline.position=tc(0,clock.rate,false)
    timeline.GetUniqueId=val("timeline")
    timeline.SetCurrentTimecode=seek
    timeline.GetTrackCount=val(3)
    timeline.GetIsTrackLocked=val(false)
    function timeline:GetSetting(k)
        if k=="timelineFrameRate" then return clock.rate end
        if k=="timelineDropFrameTimecode" then return clock.drop and "1" or "0" end
        return ""
    end
    function timeline:GetItemListInTrack(kind,v)
        assert(kind=="video")
        local entries={}
        for i,x in pairs(all)do if x.track==v then entries[5*i]=x end end
        return entries
    end
    function G:GetClipsInTimeline(tl)
        assert(tl==timeline)
        local entries={}
        for i,x in pairs(all)do if x.g==self then entries[4*i]=x end end
        return entries
    end
    bmd.wait=noop
    local plan=extend(inspect(true),whole==true)
    assert(#plan.list==2 and plan.list[1].x==target and plan.list[2].x==second)
    return plan,clock
end

local function replace(x)
    -- A new Lua wrapper may have the same item ID. Keep separate mock state
    -- so an operation on the old object cannot masquerade as a live write.
    local current={}
    for k,v in pairs(x)do current[k]=v end
    current.versions={unpack(x.versions)}
    current.tools={unpack(x.tools)}
    all[2]=current
    if timeline.current==x then timeline.current=current;timeline.parked=current end
    return current
end
local failures={}
local function test(name,fn)
    local ok,why=pcall(fn)
    if not ok then failures[#failures+1]=name.." / "..tostring(why) end
end

test("timeline switch on return",function()
    local plan=setup()
    local switched,bypasses=false,0
    function timeline:SetCurrentTimecode(t)
        local result=seek(self,t)
        if t==plan.tc then
            switched=true
            self.GetUniqueId=val("different timeline")
        end
        return result
    end
    local set=hero.SetNodeEnabled
    function hero:SetNodeEnabled(...)
        bypasses=bypasses+1
        return set(self,...)
    end
    local ok=pcall(run,plan,true,noop,val(false))
    assert(switched and #plan.done==2 and #plan.recovery==2,"return step was not reached")
    assert(not ok and hero.enabled and bypasses==0,"hero bypass after leaving timeline")
    timeline.GetUniqueId=val("timeline")
    assert(undo(plan)==2 and target.version=="Original" and second.version=="Original")
end)

for _,drop in ipairs({false,true})do
    test(drop and "drop-frame change during seek" or "rate change between shots",function()
        local plan,clock=setup(drop and 29.97 or 24)
        local changed=false
        local function progress(n)
            if not drop and n==1 then clock.rate=25;changed=true end
        end
        bmd.wait=function()
            if drop and timeline.current==second then clock.drop=true;changed=true end
        end
        pcall(run,plan,true,progress,val(false))
        assert(changed and #plan.done>=1,"clock change was not exercised")
        assert(#plan.done==1 and plan.done[1].id==target.uid and #plan.recovery==1 and
            #second.versions==1 and second.version=="Original","write using stale timeline clock")
        clock.rate=plan.rate;clock.drop=plan.drop;bmd.wait=noop
        assert(undo(plan)==1 and target.version=="Original")
    end)
end

for _,change in ipairs({"source","grade"})do
    test("replacement during seek / "..change,function()
        local plan=setup()
        local current
        bmd.wait=function()
            if timeline.current==target then
                current=replace(target)
                if change=="source" then current.GetLeftOffset=val(97)
                else current.version="Private grade" end
            end
        end
        pcall(run,plan,true,noop,val(false)) -- a safe skip or a safe stop is acceptable
        assert(current and current.uid==target.uid,"replacement was not exercised")
        assert(#target.versions==1 and target.version=="Original" and #current.versions==1 and
            current.version==(change=="source" and "Original" or "Private grade"),
            "created a version on a detached or modified target")
        for _,r in ipairs(plan.recovery)do assert(r.id~=target.uid,"stale recovery entry")end
        for _,r in ipairs(plan.done)do assert(r.id~=target.uid,"detached clip marked Live")end
    end)
end

for _,change in ipairs({"missing","source","grade","fresh handle"})do
    test("restore / "..change,function()
        local plan=setup(24,change=="missing" or change=="fresh handle")
        run(plan,true,noop,val(false))
        local live=target.version
        assert(#plan.done==2 and live~="Original")
        local current=replace(target)
        if change=="missing" then all[2]=nil
        elseif change=="source" then current.GetLeftOffset=val(97)
        elseif change=="grade" then current.version="Private grade" end
        local restored,pending=undo(plan)
        assert(target.version==live,"restore wrote through detached handle")
        assert(second.version=="Original","unaffected item was not restored")
        if change=="fresh handle" then
            assert(restored==2 and pending==0 and current.version=="Original","valid wrapper rejected")
        else
            assert(restored==1 and pending==1 and plan.recovery[1].state=="Review","lost recovery entry")
            assert(current.version==(change=="grade" and "Private grade" or live),"changed item modified")
            all[2]=current;current.GetLeftOffset=nil;current.version=live
            local retried,left=undo(plan)
            assert(retried==1 and left==0 and current.version=="Original","valid retry failed")
        end
    end)
end

assert(#failures==0,table.concat(failures,"\n"))
print("PASS timeline continuity, hero return, rate and drop-frame edits, sparse restore and fresh item handles")
]=]))()
