-- The actual panel callbacks, backed by the simulated Resolve timeline.
local group=assert(io.open("tests/group.lua")):read("*a")
local panel=assert(io.open("tests/panel.lua")):read("*a")
local header=assert(group:match("^(.-)local function noop%(%)end"))
local widgets=assert(panel:match("%[=%[(.-)local function queueGroup%(%)"))
assert(loadstring(header..widgets..[=[
local now,rate,writes,seeks="00:00:00:00",24,0,0
function timeline:GetSetting(k)if k=="timelineFrameRate" then return rate elseif k=="timelineDropFrameTimecode" then return "0" end return "" end
function timeline:GetCurrentTimecode()return now end
function timeline:SetCurrentTimecode(t)
    local h,m,s=t:match("^(%d+):(%d+):(%d+):")
    self.current=all[1+tonumber(h)*3600+tonumber(m)*60+tonumber(s)]
    now=t;seeks=seeks+1;return self.current~=nil
end
function G:GetClipsInTimeline()
    local list={}
    for i,x in pairs(all)do if x.g==self then list[2*i]=x end end
    return list
end
function timeline:GetTrackCount()return 2 end
function timeline:GetItemListInTrack(_,v)
    local list={}
    for i,x in pairs(all)do if x.track==v then list[i*2]=x end end
    return list
end
local function prepare(fps,n)
    rate=fps;all={hero};hero.enabled=true;hero.g=G
    timeline.current=hero;now="00:00:00:00";writes=0;seeks=0
    for i=2,n+1 do
        local x=clip(i,G,i%2+1);x.at=(i-1)*rate;x.GetName=val("Shot")
        function x:GetEnd()return self.at+rate end
    end
    function hero:GetEnd()return rate end
    function hero:CopyGrades(items)
        local x=items[1]
        assert(#items==1 and x~=self and x.version~="Original" and x==timeline.current)
        writes=writes+1;x.tools={"OFX: HeroMatch"};return true
    end
    clicked("Refresh");clicked("AddShots")
end
local function row(n)on.Shots.ItemDoubleClicked({item=s.rows[n]})end
prepare(24,16)
row(15);assert(w.Run.Text=="Match 15 shots")
all[16].g=other;clicked("AddShots");assert(#s.rows==15)
all[16].g=G;clicked("AddShots")
assert(s.rows[15].Text[4]=="Excluded","Returning shot unexpectedly reselected")
local stale=s.rows[14]
all[2].g=other;clicked("AddShots")
local before=w.Run.Text
on.Shots.ItemDoubleClicked({item=stale})
assert(w.Run.Text==before and not w.Toggle.Enabled,"Old event selected a different clip")
all[2].g=G;clicked("AddShots")
assert(w.Run.Text=="Match 14 shots" and writes==0)
print("PASS returning exclusions and stale row events")
for _,fps in ipairs({24,25})do
    prepare(fps,16)
    assert(w.Choose.Visible and not w.Numbers.Visible and not w.Include.Visible)
    clicked("Choose")
    assert(w.Numbers.Visible and w.Include.Visible and w.Pick.Visible)
    w.Numbers.Text="1-6";w.Live.Checked=true
    clicked("AddShots");assert(w.Numbers.Text=="1-6" and w.Run.Text=="Match 16 shots")
    clicked("Choose");assert(w.Numbers.Visible and w.Numbers.Text=="1-6")
    clicked("Pick");assert(w.Run.Text=="Match 6 shots" and not w.Live.Checked)
    local newbie=clip(18,other,1);newbie.at=17*rate
    function newbie:GetEnd()return self.at+rate end
    w.Whole.Checked=true;clicked("AddShots")
    assert(#s.rows==17 and w.Run.Text=="Match 6 shots" and s.rows[17].Text[4]=="Excluded")
    if not w.Numbers.Visible then clicked("Choose")end
    w.Numbers.Text="4,6,7-10, 15-16";clicked("Include")
    assert(w.Run.Text=="Match 12 shots")
    w.Numbers.Text="7-9,88";clicked("Include")
    assert(w.Run.Text=="Match 12 shots" and w.Numbers.Text=="7-9,88")
    w.Numbers.Text="";clicked("Choose")
    w.Live.Checked=true;timeline.GetUniqueId=val("elsewhere");clicked("Run")
    assert(w.Run.Visible and w.Run.Text=="Match 12 shots" and not w.Live.Checked)
    assert(writes==0 and seeks==0 and not w.Restore.Visible)
    timeline.GetUniqueId=val("timeline")
    w.Live.Checked=true;clicked("Run")
    assert(writes==12 and w.Restore.Enabled and not hero.enabled and timeline.current==hero)
    assert(w.Summary.Text:find("12 of 12"))
    for i=1,17 do
        local hit=i<=10 or i==15 or i==16
        assert((all[i+1].version~="Original")==hit)
    end
    local calls,getItems=0,timeline.GetItemListInTrack
    function timeline:GetItemListInTrack(kind,v)calls=calls+1;return getItems(self,kind,v)end
    for _=1,12 do clicked("Unvisited") end
    assert(calls>0 and calls<24,"review should not reload every video track")
    timeline.GetItemListInTrack=getItems
    assert(w.Summary.Text:find("All visited") and not w.Unvisited.Enabled)
    clicked("Restore")
    for i=2,18 do assert(all[i].version=="Original")end
    assert(not w.Restore.Enabled)
    print("PASS 12 selected targets at "..fps.." fps, range inclusion, retry, navigation and restore")
end
prepare(24,12)
w.Live.Checked=true;clicked("Run");clicked("Unvisited")
assert(w.Hint.Text:find("Visited") and timeline.current==all[2])
clicked("Restore")
prepare(25,12)
hero.g=nil
for i=2,13 do all[i].g=nil;all[i].track=1 end
clicked("Refresh");clicked("AddShots")
w.Live.Checked=true;clicked("Run");clicked("Unvisited")
assert(w.Hint.Text:find("Visited") and timeline.current==all[2])
clicked("Restore")
print("PASS sparse membership review for both group and ungrouped track")
prepare(24,12)
local setPosition=timeline.SetCurrentTimecode
function timeline:SetCurrentTimecode(at)
    local result=setPosition(self,at)
    if self.current==all[5] then now="00:00:04:23" end
    return result
end
w.Live.Checked=true;clicked("Run")
assert(writes==11 and w.Summary.Text:find("Partial") and w.Summary.Text:find("11 of 12"))
assert(s.rows[4].Text[4]=="Skipped" and s.rows[4].Text[5]=="Wrong sample frame")
assert(#all[5].versions==1 and all[5].version=="Original")
clicked("Restore");timeline.SetCurrentTimecode=setPosition
prepare(25,12)
local add=all[2].AddVersion
all[2].AddVersion=function(x,name)
    local result=add(x,name);now="00:00:01:20";return result
end
w.Live.Checked=true;clicked("Run")
assert(w.Summary.Text:find("Interrupted") and writes==0 and all[2].version=="Original")
assert(hero.enabled and not w.Restore.Enabled)
print("PASS wrong frame before version and before copy, zero unintended writes")
]=]))()
