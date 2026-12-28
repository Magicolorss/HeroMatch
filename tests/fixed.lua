-- Mock only the fixed-node host action. Exercise the actual queue, version
-- safeguards, selection and restore path. No host, camera data or GUI is used.
local group=assert(io.open("tests/group.lua")):read("*a")
local header=assert(group:match("^(.-)local function noop%(%)end"))
assert(loadstring(header..[=[
local function noop()end
local plugin="OFX: HeroMatch"
local slot,events
local function mockAction(plan,command)
    local x=timeline:GetCurrentVideoItem()
    assert(plan.node==slot,"Wrong slot passed to the host action")
    if command=="recall" then
        assert(x==hero and hero.nodes[slot].enabled,"Recall must use the pinned hero")
        events.recall=events.recall+1
        if events.failRecall then return nil,"Recall unavailable" end
    elseif command=="live" then
        assert(x~=hero and events.recall>0,"No hero recalled for this pass")
        assert(x.version~="Original" and x.nodes~=x.saved.Original,"Attempt to modify the original")
        assert(x.nodes[slot].enabled and x.nodes[slot].tools[1]==plugin,"Wrong target node")
        events.live=events.live+1
        -- A lost acknowledgement may occur after the host has changed state.
        x.nodes[slot].reference=hero.nodes[slot].reference
        if x.fail then return nil,"Live unavailable" end
    end
    return true
end
local source="local mockAction=...\n"..src.."\nfixedAction=mockAction\nreturn inspect,run,undo,extendPlan,seekLive"
local inspect,run,undo,extend,visit=setfenv(assert(loadstring(source)),getfenv(1))(mockAction)

local function clone(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t)do out[k]=clone(v) end
    return out
end
local function template(i)
    local x=clip(i,i<=5 and G or other,1)
    x.nt=3
    x.nodes={}
    for n=1,3 do
        local hm=n==slot
        x.nodes[n]={enabled=true,label=hm and "Match" or ("Trim "..i.."."..n),
            tools={[1]=hm and plugin or "Primary Balance",__flags=4194304},
            trim=i*100+n,reference=hm and i==1 and 197 or 0}
    end
    x.saved={Original=x.nodes}
    function x:GetNodeEnabled(n)return self.nodes[n].enabled end
    function x:GetToolsInNode(n)return self.nodes[n].tools end
    function x:GetNodeLabel(n)return self.nodes[n].label end
    function x:GetLUT(n)return "" end
    function x:SetNodeEnabled(n,e)
        events.toggle=events.toggle+1
        assert(self==hero and n==slot and e==false,"Unexpected node bypass")
        self.nodes[n].enabled=e;return true
    end
    function x:CopyGrades()
        events.copies=events.copies+1;error("Never copy a whole tree in fixed mode")
    end
    function x:AddVersion(n,kind)
        assert(self~=hero and kind==0 and not self.saved[n])
        self.nodes=clone(self.nodes)
        self.saved[n]=self.nodes;self.version=n
        self.versions[#self.versions+1]=n
        return true
    end
    function x:LoadVersionByName(n,kind)
        assert(kind==0 and self.saved[n])
        self.nodes=self.saved[n];self.version=n;return true
    end
    return x
end
local function setup(size,node)
    all={};slot=node or 2
    events={recall=0,live=0,copies=0,toggle=0}
    for i=1,size+1 do template(i)end
    hero=all[1];target=all[2];second=all[3]
    G.GetClipsInTimeline=val(all)
    bmd.wait=noop
    timeline.current=hero;timeline.parked=hero;timeline.position="00:00:00:00"
    timeline.GetIsTrackEnabled=function(_,_,v)return v~=2 end
end
local function neighbors()
    assert(events.copies==0,"Whole-grade copy attempted")
    for i,x in ipairs(all)do
        for _,nodes in pairs(x.saved)do
            for n,v in ipairs(nodes)do
                if n~=slot then
                    assert(v.label=="Trim "..i.."."..n and v.trim==i*100+n and v.enabled and
                        v.tools[1]=="Primary Balance","Neighbor changed on shot "..i)
                end
            end
        end
        if i>1 then assert(x.saved.Original[slot].reference==0,"Original changed") end
    end
end
assert(inspect(true).node==nil,"Ordinary single-node mode must remain available")
for _,node in ipairs({2,3})do
    setup(12,node)
    local pin=inspect(true)
    assert(pin.node==slot and #pin.rows==0)
    local small=extend(pin,false)
    assert(#small.list==4 and small.node==slot)
    local plan=extend(small,true)
    assert(#plan.list==12 and plan.node==slot and events.live==0 and events.recall==0)
    run(plan,true,noop,val(false))
    assert(events.recall>=1 and events.live==12 and #plan.done==12)
    assert(events.toggle==1 and not hero.nodes[slot].enabled and timeline.current==hero)
    for i=2,13 do
        local x=all[i]
        assert(#x.versions==2 and x.version==plan.done[i-1].new and x.nodes[slot].reference==197)
    end
    neighbors()
    visit(plan,plan.done[12]);assert(timeline.current==all[13] and events.live==12)
    local n,left=undo(plan)
    assert(n==12 and left==0)
    for i=2,13 do assert(all[i].version=="Original" and all[i].nodes==all[i].saved.Original)end
    neighbors()
end

-- A malformed slot is protected even if it is the only node on a target.
setup(11)
all[3].nt=1
all[4].nodes[2].tools={__flags=4194304}
all[5].nodes[2].tools={};all[5].nodes[3].tools={plugin}
all[6].nodes[2].enabled=false
all[7].nodes[1].tools={plugin}
all[8].nodes[2].tools[7]="OFX: Other"
all[9].remote=true
all[10].muted=true
all[11].track=3
all[12].track=2
local protected=extend(inspect(true),true)
assert(#protected.list==1 and protected.list[1].x==target and protected.skip==10)
run(protected,true,noop,val(false))
assert(events.live==1 and events.copies==0 and #protected.done==1)
for i=3,12 do assert(#all[i].versions==1 and all[i].version=="Original") end
assert(undo(protected)==1)

-- Moving the effect to a different slot while seeking must cancel that copy.
setup(2)
local moved=extend(inspect(true),true)
bmd.wait=function()
    if timeline.current==target then
        target.nodes[2].tools={};target.nodes[3].tools={plugin}
    end
end
run(moved,true,noop,val(false))
assert(#target.versions==1 and events.live==1 and #moved.done==1 and moved.done[1].x==second)
assert(undo(moved)==1 and events.copies==0)

-- A bypassed hero or two competing hero effects cannot pin a safe slot.
for _,kind in ipairs({"bypass","duplicate","mixed"})do
    setup(1)
    if kind=="bypass" then hero.nodes[2].enabled=false
    elseif kind=="duplicate" then hero.nodes[3].tools={plugin}
    else hero.nodes[2].tools[7]="OFX: Other" end
    assert(not pcall(inspect,true),"Accepted ambiguous hero: "..kind)
    assert(events.recall==0 and events.live==0 and events.copies==0)
end

-- A new local version can be empty, or the host may return a different tree.
-- It is unsafe to invoke Live if the requested slot disappeared while adding.
setup(2)
local altered=extend(inspect(true),true)
local add=target.AddVersion
function target:AddVersion(name,kind)
    local added=add(self,name,kind)
    self.nodes[2].tools={}
    return added
end
assert(not pcall(run,altered,true,noop,val(false)))
assert(events.live==0 and target.version=="Original" and #second.versions==1)
neighbors()

setup(2)
local noHero=extend(inspect(true),true)
events.failRecall=true
assert(not pcall(run,noHero,true,noop,val(false)))
assert(events.live==0 and #target.versions==1 and #second.versions==1 and events.toggle==0)
neighbors()

setup(3)
local partial=extend(inspect(true),true)
second.fail=true
assert(not pcall(run,partial,true,noop,val(false)))
assert(events.live==2 and #partial.done==1 and #partial.recovery==1)
assert(second.version=="Original" and #all[4].versions==1 and target.version~="Original")
assert(undo(partial)==1 and target.version=="Original")
neighbors()
-- Test the real dropdown and full pass on a synthetic eleven-node tree.
setup(12,1)
for i,x in ipairs(all) do
    x.nt=11
    x.nodes[1].label="Bal"
    for n=4,11 do
        x.nodes[n]={enabled=true,label="Grade "..n,trim=i*100+n,
            tools={n%5==0 and "Parallel Mixer" or "Primary Balance",__flags=4194304}}
    end
end
local function checkAll()
    assert(events.copies==0)
    for i,x in ipairs(all) do
        for _,nodes in pairs(x.saved) do
            for n=2,11 do
                assert(nodes[n].enabled and nodes[n].trim==i*100+n)
                if n>=4 then assert(nodes[n].label=="Grade "..n) end
            end
        end
        if i>1 then assert(x.saved.Original[1].reference==0)end
    end
end
local panel=assert(io.open("tests/panel.lua")):read("*a")
local widgets=assert(panel:match("%[%=%[(.-)local function queueGroup%(%)"))
local full=assert(io.open("HeroMatch.lua")):read("*a")
local execute=assert(loadstring("local mockAction=...\n"..full:gsub("local ui=fu%.UIManager","fixedAction=mockAction\nlocal ui=fu.UIManager",1)))
local harness=assert(loadstring("local host=...\n"..widgets:gsub('dofile%("HeroMatch.lua"%)','host()',1).."\nreturn controls,clicked"))
local w,click=harness(function()execute(mockAction)end)
assert(w.Node.Visible and w.Node.CurrentIndex==0 and w.Node.options[1]=="01   Bal")
assert(#w.Node.options==11 and w.Node.options[11]=="11   Grade 11")
click("AddShots")
assert(w.Run.Text=="Match 4 shots")
w.Whole.Checked=true;click("AddShots")
assert(w.Run.Text=="Match 12 shots")
w.Node.CurrentIndex=1;w.Live.Checked=true;click("Run")
assert(events.live==0 and events.recall==0 and w.Message.Text:find("Node changed"))
click("AddShots")
assert(not w.Run.Enabled and w.Summary.Text:match("12 protected"))
checkAll()
click("Refresh")
assert(w.Node.CurrentIndex==0 and w.Node.options[1]=="01   Bal")
w.Whole.Checked=true;click("AddShots");w.Live.Checked=true;click("Run")
assert(events.live==12 and not hero.nodes[1].enabled and w.Restore.Enabled)
checkAll()
click("Restore");assert(not w.Restore.Enabled and w.Summary.Text:find("12 restored"))
checkAll()
for i=2,13 do assert(all[i].version=="Original")end
print("PASS Target node 01 Bal, 11-node graph, wrong selection, twelve targets and 120 preserved neighbors")
print("PASS fixed node 2 and 3, 12 independent versions, protected trees, action failure and restore")
]=]))()
