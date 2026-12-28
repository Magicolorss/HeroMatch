-- Exercise registered callbacks with mock UIManager controls using the group fixture.
local tests=assert(io.open("tests/group.lua")):read("*a")
local setup=assert(tests:match("^(.-)local plan=inspect%(%)"))
assert(loadstring(setup..[=[
local controls,steps={},0
local function widget(t)
    if t.ID then controls[t.ID]=t end
    if t.ID=="Node" then
        function t:Clear()self.options={} end
        function t:AddItem(s)table.insert(self.options,s) end
    end
    if t.ID=="Shots" then
        t.ColumnWidth={}
        function t:NewItem()return {Text={},TextColor={},ToolTip={}}end
        function t:SetHeaderItem(h)self.head=h end
        function t:Clear()self.rows={}end
        function t:AddTopLevelItem(x)table.insert(self.rows,x)end
    end
    return t
end
local ui=setmetatable({FindWindow=function()end},{__index=function()return function(_,v)return widget(v)end end})
local disp={}
local win={On=setmetatable({},{__index=function(t,k)t[k]={};return t[k]end})}
function win:Show()end
function win:GetItems()return controls end
function win:Hide()end
function disp:AddWindow(a,b)
    assert(a.ID=="HeroMatchLive06" and a.WindowTitle:match("0%.8%.0$"))
    assert(a.Geometry[3]==820 and a.Geometry[4]==520)
    return win
end
function disp:RunLoop()end
function disp:StepLoop()steps=steps+1 end
fu={UIManager=ui}
bmd.UIDispatcher=function()return disp end
dofile("HeroMatch.lua")
local s,w,on=controls.Shots,controls,win.On
local function clicked(id)on[id].Clicked()end
local function queueGroup()
    clicked("Refresh")
    assert(#s.rows==0 and w.AddShots.Enabled and w.AddShots.Visible and not w.Live.Checked)
    assert(w.Whole.Enabled and not w.Whole.Checked and not w.Run.Visible)
    clicked("AddShots")
end
assert(#s.rows==0 and w.AddShots.Text=="Add Shots" and w.Summary.Text:find("0 shots"))
assert(w.Unvisited.Text=="Next unvisited" and not w.Unvisited.Visible and not w.Unvisited.Enabled)
assert(not w.Run.Visible and not w.Live.Visible and not w.Pick.Visible and w.Space.Text=="ACEScct   /   AP1")
assert(w.Scope.Text:find("Group") and w.Source.Text:find("Hero") and w.AddShots.StyleSheet==w.Run.StyleSheet)
assert(not w.Message.Visible and not w.Guide.Visible)
assert(not w.Hint.WordWrap and w.Hint.MinimumSize[2]>=30 and w.Restore.MinimumSize[1]>=145 and w.Unvisited.MinimumSize[1]>=120)
assert(w.Shots.Weight==1 and w.Shots.MinimumSize[1]>=720)
do
    local prior=hero.GetName
    local long=string.rep("CAMERA 東京 ",35)
    hero.GetName=val(long)
    queueGroup()
    assert(#w.Source.Text<=51 and w.Source.ToolTip:find(long,1,true))
    assert(not w.Message.Visible and not w.Guide.Visible)
    hero.GetName=prior;clicked("Refresh")
end
clicked("Run");assert(steps==0)
-- Stress the real panel callbacks, including four-digit row positions.
-- Replace only the mock list during this block. None of these actions may write.
do
    local previous,previousGroup=all,G.GetClipsInTimeline
    all={hero};G.GetClipsInTimeline=val(all)
    for i=2,1201 do
        local item=clip(i,G)
        item.GetName=val("Repeated source name")
    end
    queueGroup()
    assert(#s.rows==1200 and s.rows[1200].Text[0]=="1200")
    assert(w.Run.Text=="Match 1200 shots")
    on.Shots.ItemDoubleClicked({item=s.rows[1199]})
    assert(s.rows[1199].Text[4]=="Excluded" and w.Run.Text=="Match 1199 shots")
    clicked("AddShots")
    assert(s.rows[1199].Text[4]=="Excluded" and w.Run.Text=="Match 1199 shots")
    clicked("Choose");w.Numbers.Text="1, 5-20, 999-1002, 1200";clicked("Pick")
    assert(w.Run.Text=="Match 22 shots" and s.rows[1200].Text[4]=="Ready")
    assert(steps==0 and timeline.current==hero and hero.enabled)
    for _,v in ipairs(all)do assert(v.version=="Original")end
    all=previous;G.GetClipsInTimeline=previousGroup;clicked("Refresh")
end
print("PASS panel 1200 shots, repeat names, four-digit selection and no preview writes")
-- Exercise the visible panel with more than four eligible shots. Changing
-- scope, picking numbers and rebuilding the list must never write a grade.
do
    local oldItems,oldCount,oldSeek=timeline.GetItemListInTrack,timeline.GetTrackCount,timeline.SetCurrentTimecode
    timeline.GetTrackCount=val(3)
    function timeline:GetItemListInTrack(_,v)
        local out={}
        for _,x in ipairs(all)do if x.track==v then out[#out+1]=x end end
        return out
    end
    local mutations=0
    local function forbidden()mutations=mutations+1;error("A preview must never write or seek")end
    timeline.SetCurrentTimecode=forbidden
    local methods={}
    for _,x in ipairs(all)do
        methods[x]={}
        for _,k in ipairs({"AddVersion","LoadVersionByName","SetNodeEnabled","CopyGrades"})do
            methods[x][k]=x[k];x[k]=forbidden
        end
    end
    timeline.current=second
    clicked("AddShots")
    assert(timeline.current==second and #s.rows==9 and w.Run.Text=="Match 2 shots" and w.Choose.Visible and not w.Pick.Visible)
    clicked("Choose")
    assert(w.Live.Visible and w.Numbers.Visible and w.Pick.Text=="Select only")
    on.Shots.ItemDoubleClicked({item=s.rows[1]})
    assert(w.Run.Text=="Match 1 shot")
    w.Whole.Checked=true;w.Live.Checked=true;clicked("Run")
    assert(w.Message.Text:find("Press Add Shots") and steps==0)
    clicked("AddShots")
    assert(#s.rows==12 and w.Run.Text=="Match 4 shots" and s.rows[1].Text[4]=="Excluded")
    assert(w.Scope.Text=="Whole timeline" and not w.Whole.Enabled and not w.Live.Checked)
    clicked("AddShots")
    assert(#s.rows==12 and w.Run.Text=="Match 4 shots" and s.rows[1].Text[4]=="Excluded")
    on.Shots.ItemDoubleClicked({item=s.rows[1]})
    assert(w.Run.Text=="Match 5 shots")
    w.Numbers.Text="1, 3-5, 3";w.Live.Checked=true;clicked("Run")
    assert(w.Message.Text:find("Press Select only") and steps==0)
    clicked("Pick")
    assert(w.Numbers.Text=="" and w.Run.Text=="Match 3 shots")
    assert(s.rows[2].Text[4]=="Excluded" and s.rows[5].Text[4]=="Protected")
    w.Numbers.Text="1, 9999";clicked("Pick")
    assert(w.Run.Text=="Match 3 shots" and w.Message.Text:find("shot numbers"))
    w.Numbers.Text="5";clicked("Pick")
    assert(w.Run.Text=="Match 3 shots" and w.Message.Text:find("protected"))
    w.Numbers.Text=""
    hero.at=1;clicked("AddShots");hero.at=0
    assert(w.Message.Text:find("Hero changed") and w.Run.Text=="Match 3 shots" and not w.Live.Checked)
    assert(mutations==0 and timeline.current==second)
    for x,saved in pairs(methods)do for k,fn in pairs(saved)do x[k]=fn end end
    timeline.GetItemListInTrack,timeline.GetTrackCount,timeline.SetCurrentTimecode=oldItems,oldCount,oldSeek
    timeline.current=hero
    print("PASS Add Hero Shot, empty queue, Add Shots, group expansion, Select only, repeated adds and no preview writes")
end
local original=project.GetSetting
local odt="Rec.709 BT.1886"
function project:GetSetting(k)
    if k=="colorAcesODT" then
        if odt==nil then error("Not available") end
        return odt
    end
    return original(self,k)
end
queueGroup()
assert(w.Space.Text:find(odt,1,true) and not w.Space.Text:find("2.0",1,true))
assert(s.rows[1].TextColor[4].R>s.rows[3].TextColor[4].R)
assert(s.rows[3].ToolTip[5]=="Remote grade")
odt=nil;queueGroup();assert(w.Space.Text=="ACEScct   /   AP1")
project.GetSetting=original
clicked("Help");assert(w.Guide.Visible and w.Guide.Text:find("Add Hero Shot") and w.Guide.Text:find("Add Shots") and w.Guide.Text:find("Confirm Live"))
assert(select(2,w.Guide.Text:gsub("\n",""))==2 and w.Guide.MinimumSize[2]>=70)
clicked("Help");assert(not w.Guide.Visible)
-- Simulate a host without optional per-item styling.
s.rows[1].TextColor=nil
print("PASS project ODT, fallback, state labels, optional styling and guide")
assert(s.head.Text[3]=="Sample" and s.rows[3].Text[5]=="Remote grade")
assert(s.rows[5].Text[5]=="Multiple nodes" and s.rows[6].Text[5]=="Existing grade")
assert(s.rows[7].Text[5]=="Named node" and s.rows[8].Text[5]=="Track locked")
assert(s.rows[9].Text[5]=="Node bypassed")
on.Shots.ItemDoubleClicked({item=s.rows[9]})
assert(w.Run.Text=="Match 2 shots")
clicked("Select");assert(not w.Run.Enabled)
clicked("Select");assert(w.Run.Enabled)
on.Shots.ItemDoubleClicked({item=s.rows[1]})
assert(w.Run.Text=="Match 1 shot" and s.rows[1].Text[4]=="Excluded")
clicked("Toggle");assert(w.Run.Text=="Match 2 shots")
clicked("Toggle");clicked("Run");assert(steps==0)
w.Live.Checked=true;clicked("Run")
assert(steps==2 and target.version=="Original" and second.version~="Original")
assert(s.rows[2].Text[4]=="Copied" and not hero.enabled and w.Restore.Enabled)
assert(s.rows[2].Text[5]=="To review" and w.Message.Text:find("Live bypass") and w.Message.Text:find("Check Match"))
assert(not w.Run.Visible and w.Restore.Visible)
assert(s.rows[2].TextColor[4].G>s.rows[2].TextColor[4].R)
on.Shots.ItemDoubleClicked({item=s.rows[1]})
assert(timeline.current==hero and w.Hint.Text:find("Copied row"))
clicked("Toggle");assert(timeline.current==second and w.Hint.Text:find("1 of 1"))
assert(s.rows[2].Text[5]=="Visited" and s.rows[2].ToolTip[5]:find("HeroMatch Live"))
timeline.current=hero
second.g=other;clicked("Restore")
assert(w.Restore.Enabled and s.rows[2].Text[4]=="Review" and not w.Toggle.Visible)
assert(not w.Unvisited.Visible and not w.Unvisited.Enabled and w.Unvisited.ToolTip=="")
second.g=G;clicked("Restore")
assert(second.version=="Original" and not w.Restore.Enabled and s.rows[2].Text[4]=="Restored")
clicked("Refresh");assert(not w.Run.Enabled and not w.AddShots.Visible and not w.Guide.Visible)
assert(w.Message.Visible and w.Message.Text~="" and w.Message.MinimumSize[2]>=44)
hero.enabled=true;queueGroup()
function disp:StepLoop()clicked("Stop")end
w.Live.Checked=true;clicked("Run");assert(hero.enabled and target.version=="Original" and w.Summary.Text:match("Stopped"))
function disp:StepLoop()end
hero.g=nil;queueGroup();assert(w.Scope.Text:find("Ungrouped") and #s.rows==1)
clicked("Run");assert(free.version=="Original")
w.Live.Checked=true;clicked("Run");assert(free.version~="Original")
clicked("Select");assert(timeline.current==free and w.Hint.Text:find("1 of 1"))
timeline.current=hero;hero.enabled=true;hero.g=G
-- Reusing the window after Add Hero Shot resets the queue but must retain
-- the prior pass for the existing two-step Restore last pass workflow.
do
    local oldFind=ui.FindWindow
    ui.FindWindow=val(win)
    win.Visible=true
    local raised=false
    function win:Raise()raised=true end
    function w.Refresh:Click()clicked("Refresh")end
    dofile("HeroMatch.lua")
    assert(raised and w.Restore.Visible and w.Restore.Text=="Restore last pass")
    assert(#s.rows==0 and not w.Live.Checked and w.Scope.Text:find("Group"))
    ui.FindWindow=oldFind
end
clicked("Restore")
assert(free.version~="Original" and w.Summary.Text=="1 version to restore")
clicked("Restore");assert(free.version=="Original")

-- A failed first copy must offer Restore even though zero shots are live.
queueGroup();w.Live.Checked=true
local loadPrior=target.LoadVersionByName
target.fail=true;target.LoadVersionByName=val(false)
clicked("Run")
assert(w.Restore.Enabled and s.rows[1].Text[4]=="Review" and w.Summary.Text:match("0 of 2 selected shots copied"))
assert(w.Message.Text:match("Restore versions"))
target.LoadVersionByName=loadPrior;target.fail=false
clicked("Restore")
assert(target.version=="Original" and not w.Restore.Enabled)

-- An unresolved restore from one pass must survive another completed pass.
queueGroup();on.Shots.ItemDoubleClicked({item=s.rows[1]})
w.Live.Checked=true;clicked("Run")
assert(second.version~="Original" and target.version=="Original")
second.g=other;clicked("Restore")
assert(w.Restore.Enabled and s.rows[2].Text[4]=="Review")
second.g=G;hero.enabled=true;queueGroup()
w.Live.Checked=true;clicked("Run")
assert(target.version~="Original")
clicked("Restore")
assert(target.version=="Original" and second.version~="Original" and w.Restore.Enabled)
clicked("Restore");assert(second.version~="Original")
clicked("Restore");assert(second.version=="Original" and not w.Restore.Enabled)

-- Review must only move the playhead. Instrument all grade writes so a
-- transient version change or automatic freeze cannot pass undetected.
do
    local oldSeek,oldTC=timeline.SetCurrentTimecode,timeline.GetCurrentTimecode
    local oldWait=bmd.wait
    local position="00:00:00:00"
    local seeks={}
    function timeline:GetCurrentTimecode()return position end
    function timeline:SetCurrentTimecode(tc)
        table.insert(seeks,tc)
        position=tc
        return oldSeek(self,tc)
    end
    timeline.current=hero;hero.enabled=true
    target.GetLeftOffset=val(15)
    queueGroup()
    assert(w.Select.Text=="Exclude all" and w.Toggle.Text=="Exclude shot")
    w.Live.Checked=true;clicked("Run")
    assert(w.Select.Text=="Previous shot" and w.Toggle.Text=="Next shot" and w.Restore.Enabled)
    assert(w.Message.Text:match("Copied.*Check Match.*Live bypass"))
    assert(s.rows[1].ToolTip[4]:find("OFX Status") and s.rows[1].ToolTip[4]:find("Locked"))
    clicked("Help")
    if not w.Guide.Visible then clicked("Help") end
    assert(w.Guide.Text:match("Next unvisited.*Scan Frames.*Check Match.*Freeze Live Match"))
    assert(w.Help.ToolTip:find("lock a Live target") and w.Guide.Text:find("Next unvisited"))
    clicked("Help")
    assert(timeline.current==hero and not hero.enabled)
    local writes,methods=0,{}
    local function block()writes=writes+1;error("Unexpected mutation during review")end
    for _,x in ipairs(all)do
        methods[x]={}
        for _,k in ipairs({"AddVersion","LoadVersionByName","SetNodeEnabled","CopyGrades"})do
            methods[x][k]=x[k];x[k]=block
        end
    end
    local targetName,secondName=target.version,second.version
    seeks={}
    assert(w.Select.ToolTip:match("2 of 2") and w.Toggle.ToolTip:match("1 of 2"))
    assert(w.Toggle.StyleSheet==w.Run.StyleSheet and w.Restore.StyleSheet~=w.Toggle.StyleSheet)
    clicked("Toggle");assert(#seeks==1 and timeline.current==target and s.CurrentItem==s.rows[1])
    assert(position==s.rows[1].Text[3] and w.Hint.Text:match("Visited.*1 of 2"))
    assert(w.Toggle.ToolTip:find(s.rows[2].Text[3],1,true))
    local one=w.Summary.Text
    assert(one:match("Last visit 1 of 2.*1 unvisited"))
    on.Shots.ItemDoubleClicked({item=s.rows[1]})
    assert(w.Summary.Text==one and #seeks==2)
    on.Shots.ItemClicked({item=s.rows[2]})
    assert(w.Hint.Text:match("Selected.*2 of 2") and #seeks==2 and timeline.current==target and w.Summary.Text==one)
    on.Shots.ItemClicked({item=s.rows[3]}) -- inspecting a skipped row keeps the last jump
    assert(w.Toggle.ToolTip:match("2 of 2") and #seeks==2 and w.Summary.Text==one)
    second.version="Changed";clicked("Toggle");second.version=secondName
    assert(w.Hint.Text:find("Grade version changed") and w.Summary.Text==one and #seeks==2)
    on.Shots.ItemClicked({item=s.rows[1]})
    clicked("Toggle");assert(timeline.current==second and position==s.rows[2].Text[3])
    assert(w.Summary.Text:match("Last visit 2 of 2.*All visited"))
    clicked("Toggle");assert(timeline.current==target)
    assert(w.Summary.Text:match("Last visit 1 of 2.*All visited"))
    clicked("Select");assert(timeline.current==second and w.Hint.Text:match("2 of 2"))
    on.Shots.ItemDoubleClicked({item=s.rows[1]});assert(timeline.current==target)
    local function jump(i)on.Shots.ItemDoubleClicked({item=s.rows[i or 1]})end
    local function denied(reason,i)
        local count=#seeks
        jump(i)
        assert(#seeks==count and w.Hint.Text:find(reason,1,true),w.Hint.Text)
    end
    denied("Copied row",3)
    project.GetUniqueId=val("foreign");denied("Timeline changed");project.GetUniqueId=val("project")
    timeline.GetUniqueId=val("elsewhere");denied("Timeline changed");timeline.GetUniqueId=val("timeline")
    resolve.GetCurrentPage=val("edit");denied("Color page");resolve.GetCurrentPage=val("color")
    target.version="Personal grade";denied("Grade version changed");target.version=targetName
    target.g=other;denied("Group or track changed");target.g=G
    target.uid="replacement";denied("left this scope");target.uid="2"
    target.at=25;denied("timing changed");target.at=24
    target.GetLeftOffset=val(16);denied("source or timing");target.GetLeftOffset=val(15)
    target.enabled=false;denied("node changed");target.enabled=true
    target.muted=true;denied("clip disabled");target.muted=false
    local lock=timeline.GetIsTrackLocked
    timeline.GetIsTrackLocked=function(_,_,v)return v==2 end
    denied("Track locked",2);timeline.GetIsTrackLocked=lock
    hero.g=other;denied("Hero, group or source changed");hero.g=G
    local members=G.GetClipsInTimeline
    G.GetClipsInTimeline=val({hero,second});denied("left this scope");G.GetClipsInTimeline=members
    local settings=timeline.GetSetting
    timeline.GetSetting=function(t,k)if k=="colorScienceMode" then return "davinciYRGB" end return settings(t,k) end
    denied("ACEScct")
    timeline.GetSetting=function(t,k)if k=="timelineFrameRate" then return 25 end return settings(t,k) end
    denied("frame rate");timeline.GetSetting=settings
    -- A top track can obscure a clip after validation. The next press must
    -- progress past the blocked row without losing any restoration metadata.
    target.hidden=true;jump();assert(w.Hint.Text:find("Hidden by another shot"))
    on.Shots.CurrentItemChanged({current=s.rows[1]})
    assert(w.Hint.Text:find("Hidden by another shot"))
    target.hidden=false;clicked("Toggle");assert(timeline.current==second)
    bmd.wait=function()target.version="Changed during seek" end
    jump();assert(w.Hint.Text:find("Grade version changed"));target.version=targetName
    bmd.wait=function()timeline.GetUniqueId=val("other timeline") end
    jump();assert(w.Hint.Text:find("Timeline changed"));timeline.GetUniqueId=val("timeline")
    bmd.wait=function()clicked("Restore");clicked("Refresh");clicked("AddShots");clicked("Toggle");position="00:00:01:10" end
    jump();assert(w.Hint.Text:find("different frame"))
    bmd.wait=oldWait
    jump();assert(timeline.current==target and w.Restore.Enabled and w.Hint.Text:match("1 of 2"))
    assert(writes==0 and target.version==targetName and second.version==secondName)
    assert(s.rows[1].Text[4]=="Copied" and s.rows[2].Text[4]=="Copied" and not hero.enabled)
    for x,saved in pairs(methods)do for k,fn in pairs(saved)do x[k]=fn end end
    local count=#seeks
    clicked("Restore")
    assert(target.version=="Original" and second.version=="Original" and not w.Restore.Enabled)
    assert(not w.Select.Visible and not w.Toggle.Visible)
    assert(not w.Summary.Text:find("Last visit") and w.Guide.Text:find("Add Hero Shot"))
    assert(not w.Help.ToolTip:find("lock a Live target"))
    assert(not w.Hint.Text:match("Visited") and not w.Select.ToolTip:match("Visit"))
    print("PASS RC7 review position, selection without seeking, protected-row continuity and navigation hints")
    clicked("Toggle");clicked("Select");clicked("Unvisited");jump();assert(#seeks==count)

    -- Three eligible copies with protected rows between them. Visit the
    -- middle copy first so Next unvisited has to wrap and skip past it.
    local third=clip(14,G)
    timeline.current=hero;position="00:00:00:00";hero.enabled=true
    queueGroup();w.Live.Checked=true;clicked("Run")
    assert(w.Unvisited.Visible and w.Unvisited.Enabled and w.Unvisited.ToolTip:find("1 of 3"))
    for _,x in ipairs(all) do
        methods[x]={}
        for _,k in ipairs({"AddVersion","LoadVersionByName","SetNodeEnabled","CopyGrades"})do
            methods[x][k]=x[k];x[k]=block
        end
    end
    seeks={}
    jump(2)
    assert(w.Summary.Text:match("Last visit 2 of 3.*2 unvisited") and #seeks==1)
    on.Shots.ItemClicked({item=s.rows[3]})
    assert(w.Unvisited.ToolTip:find("3 of 3"))
    third.uid="replacement";clicked("Unvisited");third.uid="14"
    assert(w.Hint.Text:find("left this scope") and #seeks==1 and w.Summary.Text:find("2 unvisited"))
    assert(w.Unvisited.ToolTip:find("1 of 3"))
    target.hidden=true;clicked("Unvisited");target.hidden=false
    assert(w.Hint.Text:find("Hidden by another shot") and #seeks==2 and w.Summary.Text:find("2 unvisited"))
    assert(w.Unvisited.ToolTip:find("3 of 3"))
    bmd.wait=function()clicked("Unvisited")end
    clicked("Unvisited");bmd.wait=oldWait
    assert(timeline.current==third and #seeks==3 and w.Summary.Text:match("Last visit 3 of 3.*1 unvisited"))
    assert(w.Unvisited.ToolTip:find("1 of 3"))
    clicked("Unvisited")
    assert(timeline.current==target and #seeks==4 and w.Summary.Text:match("Last visit 1 of 3.*All visited"))
    assert(not w.Unvisited.Enabled and w.Unvisited.Visible and w.Unvisited.ToolTip:find("All copies visited"))
    clicked("Unvisited");assert(#seeks==4 and writes==0)
    for x,saved in pairs(methods)do for k,fn in pairs(saved)do x[k]=fn end end
    timeline.GetUniqueId=val("changed")
    clicked("Restore");clicked("Unvisited")
    assert(w.Unvisited.Visible and not w.Unvisited.Enabled and #seeks==4)
    assert(w.Summary.Text:find("All visited") and w.Guide.Text:find("Next unvisited"))
    timeline.GetUniqueId=val("timeline")
    clicked("Restore")
    assert(target.version=="Original" and second.version=="Original" and third.version=="Original")
    all[14]=nil
    print("PASS RC7 next unvisited, out-of-order review, blocked retries, no duplicate seeks or grade writes")
    timeline.SetCurrentTimecode=oldSeek;timeline.GetCurrentTimecode=oldTC
    timeline.current=hero;target.GetLeftOffset=nil
    print("PASS previous and next Live, row jumps, identity, scope, occlusion, project and timeline switches, no writes, restore after review")
end

-- Closing during the first completed shot behaves like Stop. Keep recovery
-- controls accessible until a deliberate close outside the running phase.
hero.enabled=true;queueGroup()
local closed=0
function disp:ExitLoop()closed=closed+1 end
function disp:StepLoop()if target.version~="Original" then on.HeroMatchLive06.Close() end end
w.Live.Checked=true;clicked("Run")
assert(closed==0 and w.Restore.Enabled and w.Summary.Text:match("Stopped"))
local alert=w.Message.Text
local originalTC=timeline.GetCurrentTimecode
timeline.GetCurrentTimecode=val("00:00:00:00")
assert(w.Unvisited.Enabled and w.Unvisited.ToolTip:find("1 of 1"))
clicked("Unvisited")
assert(timeline.current==target and w.Hint.Text:match("1 of 1") and alert==w.Message.Text)
-- Simulate Resolve reporting the former timecode on the new item.
assert(w.Hint.Text:find("different frame") and not w.Summary.Text:find("Last visit"))
timeline.GetCurrentTimecode=val(s.rows[1].Text[3])
assert(w.Unvisited.Enabled and w.Unvisited.ToolTip:find("1 of 1"))
clicked("Unvisited")
assert(not w.Unvisited.Enabled)
assert(w.Summary.Text:match("Stopped.*Last visit 1 of 1.*All visited") and w.Message.Text==alert)
timeline.GetCurrentTimecode=originalTC
-- The previous callback sends Close on every event loop step. The first
-- restore is stopped before its first write, preserving the review tally.
clicked("Restore")
assert(target.version~="Original" and closed==0 and w.Restore.Enabled and w.Summary.Text:find("All visited"))
function disp:StepLoop()end
clicked("Restore")
assert(target.version=="Original")
on.HeroMatchLive06.Close()
assert(closed==1)
print("PASS interrupted first write, stacked restore retry and close-during-run recovery")
print("PASS panel preview, reasons, exclusion, confirmation, progress, stop, ungrouped hero track, restore and retry")
]=]))()
