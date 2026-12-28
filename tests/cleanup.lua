-- Use the fixed-node host fixture but allow a new clean version on the hero.
-- All operations run against the actual panel core and in-memory grade copies.
local group=assert(io.open("tests/group.lua")):read("*a")
local header=assert(group:match("^(.-)local function noop%(%)end"))
local fixed=assert(io.open("tests/fixed.lua")):read("*a")
local fixture=assert(fixed:match("(local function clone.-)assert%(inspect%(true%)%.node"))
fixture=fixture:gsub("self~=hero and kind==0","kind==0")
fixture=fixture:gsub("n==slot and e==false","n==slot and (not e or self.nodes~=self.saved.Original)")
assert(loadstring(header..[=[
local function noop()end
local plugin="OFX: HeroMatch"
local slot,events
local function mockAction(plan,command)
    local x=timeline:GetCurrentVideoItem()
    local node=x.nodes[slot]
    assert(node.tools[1]==plugin and node.enabled,"Action must address the dedicated, enabled HeroMatch")
    if command=="select" then return true end
    if command=="sampling" then return events.frames end
    if command=="scan" then
        assert(x==hero and events.frames>1)
        events.scanned=timeline.position
    elseif command=="save" then
        assert(x==hero and (events.frames==1 or events.scanned==timeline.position))
        events.saved=true
        if events.frames==1 then return "Hero saved | bypass" end
        return string.format("Hero saved | bypass | %d/%d fr",events.used or events.frames,events.frames)
    elseif command=="recall" then
        assert(x==hero)
        events.recall=events.recall+1
    elseif command=="live" then
        if x==hero then
            assert(events.saved)
            events.captured=true
        else
            assert(events.recall>0 and x.nodes~=x.saved.Original)
            node.reference=hero.nodes[slot].reference
            events.live=events.live+1
        end
    elseif command=="reset" or command=="remove" then
        assert(x.nodes~=x.saved.Original and x.nodes~=x.saved["HeroMatch Live"])
        assert(node.tools[2]==nil,"Mixed node")
        if command=="reset" then
            node.reference=nil
            events.resets=(events.resets or 0)+1
        else
            assert(node.reference==nil,"Stale reference during removal")
            node.tools[1]=nil
            events.removes=(events.removes or 0)+1
            if x.fail then return nil,"Lost removal confirmation" end
        end
    else error("Unexpected action "..command) end
    return true
end
local source="local mockAction=...\n"..src.."\nfixedAction=mockAction\nreturn inspect,run,undo,extendPlan,captureHero,cleanupPlan,cleanup"
local inspect,run,undo,extend,capture,prepare,clean=setfenv(assert(loadstring(source)),getfenv(1))(mockAction)
]=]..fixture..[=[
local function preview()return extend(inspect(true),true)end
local function noChanges()
    for _,x in ipairs(all) do
        assert(#x.versions==1 and x.version=="Original" and x.nodes==x.saved.Original)
    end
    assert(not events.resets and not events.removes)
    neighbors()
end

-- Exercise the real pre-dispatch validator, without invoking AppleScript.
setup(2,1)
local dispatch=setfenv(assert(loadstring(src.."\nreturn dispatchClip")),getfenv(1))()
local fresh=preview()
local emptyGraph={GetNumNodes=val(0)}
timeline.GetNodeGraph=val(emptyGraph)
G.GetPreClipNodeGraph=val(emptyGraph)
G.GetPostClipNodeGraph=val(emptyGraph)
local function checkDispatch() return dispatch(fresh,fresh.hid,fresh.tc,fresh.version) end
assert(checkDispatch()==3)
timeline.GetNodeGraph=val(hero);assert(not pcall(checkDispatch));timeline.GetNodeGraph=val(emptyGraph)
G.GetPreClipNodeGraph=val(hero);assert(not pcall(checkDispatch));G.GetPreClipNodeGraph=val(emptyGraph)
G.GetPostClipNodeGraph=val(hero);assert(not pcall(checkDispatch));G.GetPostClipNodeGraph=val(emptyGraph)
timeline.current=target;assert(not pcall(checkDispatch));timeline.current=hero
timeline.position=tc(1,24,false);assert(not pcall(checkDispatch));timeline.position=fresh.tc
hero.version="Unrelated";assert(not pcall(checkDispatch));hero.version="Original"
assert(checkDispatch()==3)
print("PASS action rejects other clips, frames, versions, group and timeline effects")

-- First frame, last frame, and a safe mid-shot pin. Keep the exact queue.
for _,case in ipairs({{1,0,0},{3,0,1},{5,0,2},{5,1,2},{5,23,21},{3,23,22},{5,10,10}})do
    setup(12,1)
    events.frames=case[1]
    timeline.position=tc(case[2],24,false)
    local p=preview()
    p.list[2].omit=true
    assert(capture(p)==events.frames and events.captured)
    assert(p.tc==tc(case[3],24,false) and timeline.position==p.tc)
    assert((events.frames==1 and not events.scanned) or events.scanned==p.tc)
    assert(#p.list==12 and p.list[2].omit)
    noChanges()
end
setup(2,1)
events.frames=5
events.used=3
assert(capture(preview())==3 and events.captured,"Report the true sample count when partial scans are allowed")
noChanges()
setup(2,1)
events.frames=5
hero.GetEnd=val(4)
assert(not pcall(capture,preview()) and not events.saved)
noChanges()
setup(2,1)
events.frames=5
bmd.wait=function()if events.scanned then timeline.current=target end end
assert(not pcall(capture,preview()) and not events.saved)
noChanges()
print("PASS pinned hero recovery at both cuts, 1/3/5 frames, selection, short shots and interrupted scan")

local function checkRestore(p,n)
    local restored,left=undo(p)
    assert(restored==n and left==0,"Unexpected recovery count")
    neighbors()
end
for _,mode in ipairs({"reset","remove"})do
    setup(12,1)
    local live=preview()
    run(live,true,noop,val(false))
    assert(#live.done==12 and not hero.nodes[slot].enabled)
    local p=prepare(live,mode)
    assert(#p.list==13 and #p.recovery==0 and p.list[13].id==hero.uid)
    assert(not events.resets and not events.removes,"Preview must be read only")
    clean(p,noop,val(false))
    assert(#p.recovery==13 and events.resets==13)
    assert((events.removes or 0)==(mode=="remove" and 13 or 0))
    for _,x in ipairs(all)do
        local n=x.nodes[slot]
        assert(n.enabled and n.label=="Match" and n.reference==nil)
        assert((mode=="remove" and n.tools[1]==nil) or (mode=="reset" and n.tools[1]==plugin))
        assert(x.saved.Original[slot].tools[1]==plugin)
    end
    assert(not hero.saved.Original[slot].enabled and hero.saved.Original[slot].reference==197)
    neighbors()
    checkRestore(p,13)
    assert(hero.version=="Original" and not hero.nodes[slot].enabled)
    for i=2,13 do
        local x=all[i]
        assert(x.version==live.done[i-1].new and x.nodes[slot].reference==197)
    end
    checkRestore(live,12)
    for _,x in ipairs(all)do assert(x.version=="Original" and x.nodes==x.saved.Original) end
end
print("PASS reset and removal, one hero plus twelve targets, independent versions and stacked Restore")

-- No match has run yet. Omitted, locked and mixed shots must stay untouched.
setup(5,2)
all[4].nodes[slot].tools[2]="OFX: Other"
all[5].track=3
local ready=preview()
assert(#ready.list==3 and ready.skip==2)
ready.list[2].omit=true
local subset=prepare(ready,"remove")
assert(#subset.list==3)
noChanges()
clean(subset,noop,val(false))
assert(events.removes==3)
for i=3,5 do assert(#all[i].versions==1 and all[i].version=="Original")end
assert(all[4].nodes[slot].tools[2]=="OFX: Other")
checkRestore(subset,3)

-- Confirming a stale queue must not touch a different version or a new effect.
for _,change in ipairs({"version","mixed","project"})do
    setup(2,2)
    local p=prepare(preview(),"remove")
    if change=="version" then target:AddVersion("Manual",0)
    elseif change=="mixed" then target.nodes[slot].tools[2]="OFX: Other"
    else project.GetUniqueId=val("different") end
    assert(not pcall(clean,p,noop,val(false)))
    project.GetUniqueId=val("project")
    assert(not events.resets and not events.removes and #hero.versions==1 and #second.versions==1)
    assert(target.version==(change=="version" and "Manual" or "Original"))
    neighbors()
end
print("PASS cleanup scope, excluded and protected clips, version change, mixed node and project switch")

-- Simulate a failure after a removal reached the host. The original and the
-- previous clean versions must still be available on a second attempt.
setup(3,2)
second.fail=true
local interrupted=prepare(preview(),"remove")
assert(not pcall(clean,interrupted,noop,val(false)))
assert(events.removes==2 and #hero.versions==1 and #all[4].versions==1)
checkRestore(interrupted,#interrupted.recovery)
for _,x in ipairs(all)do assert(x.version=="Original" and x.nodes[slot].tools[1]==plugin)end
second.fail=false
local retry=prepare(preview(),"remove")
clean(retry,noop,val(false))
assert(#retry.recovery==4 and #target.versions==3 and #second.versions==3)
checkRestore(retry,4)
print("PASS lost removal confirmation, Restore and clean retry without overwriting versions")

-- Stopping before the next clip leaves an exact undo set.
setup(4,1)
local stopped=prepare(preview(),"reset")
clean(stopped,noop,function()return #stopped.done==1 end)
assert(#stopped.done==1 and #stopped.recovery==1 and events.resets==1)
assert(#hero.versions==1 and #second.versions==1)
checkRestore(stopped,1)

-- Classic one-node mode creates targets with CopyGrades. Clear operates on
-- those new copies only and never needs CopyGrades itself.
setup(2,1)
for i,x in ipairs(all)do
    x.nt=1
    x.nodes[1].label=""
    if i>1 then x.nodes[1].tools={} end
end
function hero:CopyGrades(targets)
    targets[1].nodes[1]=clone(self.nodes[1])
    return true
end
local single=preview()
assert(not single.node and #single.list==2)
assert(#prepare(single,"remove").list==1)
run(single,true,noop,val(false))
assert(#single.done==2)
local classic=prepare(single,"remove")
clean(classic,noop,val(false))
assert(events.removes==3 and #classic.recovery==3)
checkRestore(classic,3)
checkRestore(single,2)
assert(hero.nodes[1].tools[1]==plugin and not target.nodes[1].tools[1])
print("PASS stopping mid-clear and restoring classic one-node grades")

-- Exercise the actual panel callbacks so showing or dismissing confirmation
-- can never start a cleanup. A late click on a hidden button is harmless.
local panel=assert(io.open("tests/panel.lua")):read("*a")
local widgets=assert(panel:match("%[%=%[(.-)local function queueGroup%(%)"))
local full=assert(io.open("HeroMatch.lua")):read("*a")
local execute=assert(loadstring("local mockAction=...\n"..full:gsub("local ui=fu%.UIManager","fixedAction=mockAction\nlocal ui=fu.UIManager",1)))
local harness=assert(loadstring("local host=...\n"..widgets:gsub('dofile%("HeroMatch.lua"%)','host()',1).."\nreturn controls,clicked"))
-- Revalidate editable fields after opening Clear, before committing a scope.
for _,field in ipairs({"Node","Whole","Numbers"})do
    setup(12,1)
    local w,click=harness(function()execute(mockAction)end)
    click("AddShots")
    if field=="Numbers" then click("Choose") end
    click("Clear")
    assert(w.Remove.Visible and w.Remove.Enabled)
    if field=="Node" then w.Node.CurrentIndex=1
    elseif field=="Whole" then w.Whole.Checked=true
    else w.Numbers.Text="1-2" end
    click("Remove")
    assert(not w.Remove.Visible,"Stale prompt remained active after changing "..field)
    noChanges()
end
print("PASS pending Clear rejected after node, scope or shot number changes")
for _,choice in ipairs({"Reset","Remove"})do
    setup(12,1)
    events.frames=5
    local w,click=harness(function()execute(mockAction)end)
    w.Whole.Checked=true
    click("AddShots")
    assert(w.Capture.Visible and w.Clear.Enabled and not w.Remove.Visible)
    click("Capture")
    assert(w.Live.Checked and events.captured and w.Run.Text=="Match 12 shots")
    click("Clear")
    assert(w.ClearText.Visible and w.ClearText.Text:find("12") and w.Reset.Enabled and w.Remove.Enabled)
    click("NeverMind")
    assert(not w.ClearText.Visible and not w.Reset.Enabled and not w.Remove.Enabled)
    click(choice)
    noChanges()
    click("Run")
    assert(events.live==12 and w.Clear.Enabled and w.Restore.Enabled)
    click("Clear")
    assert(w.ClearText.Visible and w.ClearText.Text:find("12"))
    click(choice)
    assert(w.Summary.Text:find("13 of 13") and w.Restore.Enabled and not w.Clear.Enabled)
    assert(events.resets==13 and (events.removes or 0)==(choice=="Remove" and 13 or 0))
    click("Restore")
    assert(w.Restore.Enabled and target.nodes[slot].reference==197)
    click("Restore")
    if w.Restore.Enabled then click("Restore") end
    assert(not w.Restore.Enabled)
    for _,x in ipairs(all)do assert(x.version=="Original")end
    neighbors()
end
print("PASS Capture hero, Clear confirmation and cancellation, both cleanup actions and stacked panel Restore")
]=],"@tests/cleanup.lua"))()
