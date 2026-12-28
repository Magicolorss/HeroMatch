-- Run from the source root in Lua 5.1. No Resolve project is opened.
local src=assert(io.open("HeroMatch.lua","r")):read("*a")
src=assert(src:match("^(.-)local ui=fu%.UIManager"))
local inspect,run,undo,tc=setfenv(assert(loadstring(src.."\nreturn inspect,run,undo,timecode")),getfenv(1))()
assert(tc(86400,24,false)=="01:00:00:00")
assert(tc(90000,25,false)=="01:00:00:00")
assert(tc(1800,29.97,true)=="00:01:00;02")
assert(tc(17982,29.97,true)=="00:10:00;00")
assert(tc(215784,59.94,true)=="01:00:00;00")
local function val(v)return function()return v end end
local timeline,project={},{}
local G={GetName=val("A")}
local other={GetName=val("B")}
local all={}
local function clip(i,g,v)
    local x={uid=tostring(i),g=g,track=v or 1,version="Original",versions={"Original"},enabled=true,nt=1,
        tools=i==1 and {"OFX: HeroMatch"} or {},at=(i-1)*24}
    function x:GetUniqueId()return self.uid end
    x.GetName=x.GetUniqueId
    function x:GetCurrentVersion()return {versionName=self.version,versionType=self.remote and 1 or 0}end
    function x:GetVersionNameList()return self.versions end
    function x:AddVersion(n)self.version=n;table.insert(self.versions,n);return true end
    function x:LoadVersionByName(n)self.version=n;if n=="Original"then self.tools={}end;return true end
    function x:GetTrackTypeAndIndex()return {"video",self.track}end
    function x:GetColorGroup()return self.g end
    function x:GetClipEnabled()return not self.muted end
    x.GetNodeGraph=function(self)return self end
    function x:GetNumNodes()return self.nt end
    function x:GetNodeEnabled()return self.enabled end
    function x:SetNodeEnabled(_,e) self.enabled=e;return true end
    function x:GetToolsInNode()return self.tools end
    function x:GetNodeLabel()return self.label or "" end
    function x:GetStart()return self.at end
    function x:GetEnd()return self.at+24 end
    function x:CopyGrades(target)
        assert(#target==1 and target[1]~=self and self.g==target[1].g)
        if target[1].fail then return false end
        target[1].tools={self.tools[1]};return true
    end
    all[i]=x;return x
end
local hero=clip(1,G)
local target=clip(2,G)
local different=clip(3,other)
local free=clip(4,nil)
local second=clip(5,G,2)
clip(6,G).remote=true
clip(7,G).muted=true
clip(8,G).nt=3
clip(9,G).tools={"Primary Balance"}
clip(10,G).label="Keep"
clip(11,G,3)
clip(12,G).enabled=false
clip(13,nil,2)
timeline.GetUniqueId=val("timeline")
function timeline:GetCurrentTimecode()
    if self.current and self.current~=self.parked then return tc(self.current.at,24,false) end
    return self.position or "00:00:00:00"
end
timeline.GetSetting=function(_,k)if k=="colorScienceMode" then return "" end;return k=="timelineFrameRate" and 24 or "0" end
timeline.GetIsTrackEnabled=val(true)
timeline.GetIsTrackLocked=function(_,_,v)return v==3 end
timeline.current=hero
function timeline:GetCurrentVideoItem()return self.current end
function timeline:SetCurrentTimecode(t)
    self.position=t
    self.current=all[tonumber(t:sub(7,8))+1];if self.current.hidden then self.current=different end
    self.parked=self.current
    return true
end
timeline.GetTrackCount=val(3)
function timeline:GetItemListInTrack(_,v)
    local list={}
    for i,x in pairs(all)do if x.track==v then list[i]=x end end
    return list
end
G.GetClipsInTimeline=val(all)
project.GetUniqueId=val("project")
project.GetSetting=function(_,k)return k=="nodeStackLayers" and 1 or "acescct" end
project.GetCurrentTimeline=val(timeline)
resolve={GetCurrentPage=val("color"),GetProjectManager=val({GetCurrentProject=val(project)})}
bmd={wait=function()end}
local function noop()end
-- A trim after preview invalidates the reference. No target changes allowed.
local beforeTrim=inspect()
hero.at=hero.at+3
local ok=pcall(run,beforeTrim,false,noop,val(false))
assert(not ok and target.version=="Original","Trimmed hero was allowed to modify targets")
hero.at=hero.at-3
-- A clip can be moved between seeking and writing.
local moving=inspect()
local wait=bmd.wait
bmd.wait=function()target.at=target.at+1 end
run(moving,false,noop,val(false))
bmd.wait=wait;target.at=24
assert(target.version=="Original" and #moving.done==1,"Moved target modified during seek")
assert(undo(moving)==1);hero.enabled=true
-- A group change during version creation must abort before CopyGrades.
local fresh=inspect()
local add=target.AddVersion
local copied=false
local copy=hero.CopyGrades
function target:AddVersion(name)
    local ok=add(self,name)
    hero.g=other
    return ok
end
function hero:CopyGrades(items)copied=true;return true end
assert(not pcall(run,fresh,false,noop,val(false)))
assert(not copied and target.version=="Original","Copy after hero changed")
target.AddVersion=add;hero.CopyGrades=copy;hero.g=G;hero.enabled=true
print("PASS source trims, edits during seek and scope revalidation before copy")

local plan=inspect()
assert(#plan.list==2 and plan.skip==7)
run(plan,false,noop,val(false))
assert(#plan.done==2 and target.version~="Original" and second.version~="Original" and not hero.enabled)
assert(timeline.current==hero and different.version=="Original" and free.version=="Original")
assert(undo(plan)==2)
hero.enabled=true
plan=inspect()
second.g=other
run(plan,false,noop,val(false));assert(#plan.done==1 and undo(plan)==1)
hero.enabled=true;second.g=G;target.hidden=true
plan=inspect();run(plan,false,noop,val(false))
assert(#plan.done==1 and plan.done[1].x==second and undo(plan)==1)
target.hidden=false;hero.enabled=true
target.fail=true;plan=inspect()
assert(not pcall(run,plan,false,noop,val(false)) and target.version=="Original")
target.fail=false;hero.enabled=true;plan=inspect()
run(plan,false,noop,function()return #plan.done==1 end)
assert(#plan.done==1 and undo(plan)==1)
hero.enabled=true;hero.g=nil;plan=inspect()
assert(#plan.list==1 and plan.list[1].x==free)
assert(not pcall(run,plan,false,noop,val(false)))
run(plan,true,noop,val(false));assert(#plan.done==1 and undo(plan)==1)
hero.enabled=true;plan=inspect();timeline.GetUniqueId=val("different")
assert(not pcall(run,plan,true,noop,val(false)))
print("PASS group and track isolation, grade guards, changing membership, occlusion, stop, restore, rollback, timeline switch, timecodes")

-- If a write is interrupted between creating and verifying its version, the
-- recovery ledger must retain the old version even without a completed copy.
timeline.GetUniqueId=val("timeline")
hero.g=G
local originalLoad=target.LoadVersionByName
local function faultPass()
    timeline.current=hero;hero.enabled=true
    local p=inspect()
    assert(not pcall(run,p,false,noop,val(false)))
    assert(#p.done==0 and #p.recovery==1 and p.recovery[1].x==target)
    assert(target.version~="Original" and hero.enabled)
    return p
end
target.fail=true
target.LoadVersionByName=val(false)
local failed=faultPass()
local n,left=undo(failed);assert(n==0 and left==1)
target.LoadVersionByName=function()error("host temporarily unavailable")end
n,left=undo(failed);assert(n==0 and left==1)
target.LoadVersionByName=originalLoad
target.fail=false
assert(undo(failed)==1 and target.version=="Original")

function target:AddVersion(name)
    add(self,name)
    timeline.GetUniqueId=val("other timeline")
    return true
end
local interrupted=faultPass()
assert(not pcall(undo,interrupted))
timeline.GetUniqueId=val("timeline")
target.AddVersion=add
assert(undo(interrupted)==1 and target.version=="Original")

-- A version switch can succeed before its host call raises an exception.
function target:AddVersion(name)
    add(self,name)
    error("host stopped responding")
end
timeline.current=hero
local partial=inspect()
assert(not pcall(run,partial,false,noop,val(false)))
assert(#partial.recovery==0 and target.version=="Original")
target.AddVersion=add

-- CopyGrade may have already changed an item that is no longer safe to edit.
function hero:CopyGrades(items)
    copy(self,items);target.g=other
    return true
end
local regrouped=faultPass()
n,left=undo(regrouped);assert(n==0 and left==1)
target.g=G;hero.CopyGrades=copy
local newGrade=target.version
target.version="Manual change"
n,left=undo(regrouped);assert(n==0 and left==1 and target.version=="Manual change")
target.version=newGrade
assert(undo(regrouped)==1 and target.version=="Original")
print("PASS false or throwing rollback, version exception, scope switch, changed grade and recovery retry")

-- Timeline IDs and boundaries do not change on a slip or replacement.
local function bindSource(x,key)
    x.mediaKey=key;x.leftOffset=0;x.rightOffset=48
    function x:GetMediaPoolItem()
        return {GetUniqueId=val(self.mediaKey)}
    end
    x.first=101;x.last=124
    function x:GetSourceStartFrame()return self.first end
    function x:GetSourceEndFrame()return self.last end
    function x:GetLeftOffset()return self.leftOffset end
    function x:GetRightOffset()return self.rightOffset end
end
bindSource(hero,"hero-file")
bindSource(target,"target-file")
timeline.current=hero;hero.enabled=true
local slipped=inspect()
hero.leftOffset=1
assert(not pcall(run,slipped,false,noop,val(false)) and target.version=="Original",
    "Slipping the hero after preview must stop matching")
hero.leftOffset=0

local function changedDuringSeek(change,reset)
    timeline.current=hero;hero.enabled=true
    local p=inspect()
    local versions=#target.versions
    bmd.wait=change
    run(p,false,noop,val(false))
    bmd.wait=wait
    assert(#p.done==1 and p.done[1].x==second and #target.versions==versions and
        target.version=="Original","Changed media must be skipped before adding a version")
    reset()
    assert(undo(p)==1)
end
changedDuringSeek(function()target.mediaKey="replacement" end,function()target.mediaKey="target-file" end)
changedDuringSeek(function()target.first=102 end,function()target.first=101 end)
changedDuringSeek(function()target.last=125 end,function()target.last=124 end)
changedDuringSeek(function()target.rightOffset=47 end,function()target.rightOffset=48 end)
local oldOffset=target.GetLeftOffset
changedDuringSeek(function()target.GetLeftOffset=function()error("unavailable")end end,
    function()target.GetLeftOffset=oldOffset end)

-- Generated test clips lack some optional metadata. For source media exposing
-- only GetMediaId, still reject a changed ID before restoring.
second.GetMediaPoolItem=function()error("generator")end
second.GetLeftOffset=function()error("generator")end
second.GetRightOffset=val(false)
target.GetMediaPoolItem=function(x)return {GetMediaId=val(x.mediaKey)}end
timeline.current=hero;hero.enabled=true
local previous=inspect()
run(previous,false,noop,val(false))
assert(#previous.done==2)
target.mediaKey="replacement"
n,left=undo(previous)
assert(n==1 and left==1 and target.version~="Original" and second.version=="Original")
target.mediaKey="target-file"
assert(undo(previous)==1 and target.version=="Original")
print("PASS hero slip, replaced media, changed or lost offsets, generator fallback and safe restore")
