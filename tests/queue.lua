-- Numeric timecodes and mock UI metadata only. No media, host or files written.
local tests=assert(io.open("tests/group.lua")):read("*a")
local setup=assert(tests:match("^(.-)local function noop%(%)end"))
assert(loadstring(setup..[=[
local extend,choose,count,visit=setfenv(assert(loadstring(src.."\nreturn extendPlan,selectNumbers,selected,seekLive")),getfenv(1))()
local function noop()end
all={};hero=clip(1,G)
local calls=0
local now="00:00:00:00"
timeline.current=hero
function timeline:GetCurrentTimecode()return now end
function timeline:SetCurrentTimecode(t)
    local h,m,s,f=t:match("^(%d+):(%d+):(%d+):(%d+)$")
    self.current=all[1+tonumber(h)*3600+tonumber(m)*60+tonumber(s)]
    assert(self.current and tonumber(f)<24)
    now=t;return true
end
function timeline:GetTrackCount()return 3 end
function timeline:GetItemListInTrack(kind,v)
    assert(kind=="video")
    local items={}
    -- Deliberately sparse keys. Some hosts return a clip twice.
    for i,x in pairs(all)do if x.track==v then items[i*2]=x end end
    if v==1 then items[1]=all[2] end
    return items
end
function G:GetClipsInTimeline(t)
    assert(t==timeline)
    local items={}
    for i,x in pairs(all)do if x.g==self then items[i]=x end end
    return items
end
function hero:CopyGrades(items)
    local x=items[1]
    assert(#items==1 and x~=self and self.enabled and x.enabled)
    assert(timeline.current==x and x.version~="Original" and #x.tools==0)
    x.tools={"OFX: HeroMatch"};calls=calls+1;return true
end
for i=2,5 do clip(i,G)end
for i=6,1201 do clip(i,i%3==0 and other or nil,i%2+1) end
clip(1202,other).label="Client"
clip(1203,nil,3)
clip(1204,G).remote=true
clip(1205,other).nt=4
clip(1206,nil).muted=true
local pin=inspect(true)
assert(#pin.rows==0 and pin.hid==hero:GetUniqueId())
local small=extend(pin,false)
assert(#small.list==4 and small.skip==1 and count(small)==4)
assert(choose(small,"1, 3-4")==3)
timeline.current=all[731]
local wide=extend(small,true)
-- Select only pins the selected IDs. Expansion must not silently add
-- 1,196 other clips to this custom set. Explicitly include them now.
assert(wide.whole and #wide.list==1200 and #wide.rows==1205 and count(wide)==3)
assert(wide.rows[2].omit and wide.rows[1200].omit)
assert(choose(wide,"5-1200",true)==1199)
assert(calls==0 and timeline.current==all[731])
local again=extend(wide,true)
assert(#again.list==1200 and count(again)==1199 and again.rows[2].omit)
assert(choose(again,"1, 4-8, 8-11, 1197-1205")==13)
for _,bad in ipairs({"","4-1","0","7.5","2,,8","3,","-1","6, 7-99999999999999999","1201-1205"})do
    assert(not pcall(choose,again,bad))
    assert(count(again)==13 and again.rows[2].omit)
end
assert(choose(again,"1-1205")==1200)
local oldRate=timeline.GetSetting
timeline.GetSetting=function(_,k)if k=="timelineFrameRate" then return 25 end return oldRate(timeline,k)end
assert(not pcall(run,again,true,noop,val(false)))
timeline.GetSetting=oldRate
assert(calls==0 and hero.enabled)
run(again,true,noop,val(false))
assert(#again.done==1200 and calls==1200 and not hero.enabled and timeline.current==hero)
for i=2,1201 do assert(all[i].tools[1]=="OFX: HeroMatch" and #all[i].versions==2)end
for i=1202,1206 do assert(all[i].version=="Original")end
visit(again,again.done[1200]);assert(timeline.current==all[1201])
local changed=all[6];changed.g=G
assert(not pcall(visit,again,again.done[5]))
local restored,blocked=undo(again)
assert(restored==1199 and blocked==1 and changed.version~="Original")
changed.g=other;assert(undo(again)==1)
for i=2,1206 do assert(all[i].version=="Original")end
hero.enabled=true;timeline.current=hero;now="00:00:00:00"
local fewer=extend(inspect(true),true)
assert(choose(fewer,"5, 6, 1001")==3)
changed.g=G
run(fewer,true,noop,val(false))
assert(#fewer.done==2 and changed.version=="Original" and calls==1202)
assert(undo(fewer)==2)
hero.enabled=true;timeline.current=hero
local moved=extend(inspect(true),true)
all[201].at=all[201].at+1
local updated=extend(moved,true)
assert(count(updated)==1199)
local oldGetter=timeline.GetItemListInTrack
timeline.GetItemListInTrack=val(nil)
assert(not pcall(extend,updated,true) and count(updated)==1199)
timeline.GetItemListInTrack=oldGetter
hero.g=other
assert(not pcall(extend,updated,true))
print("PASS shot queue from 4 to 1200, sparse lists, ranges, pinned hero, deduplication and safe restore")
]=]))()
