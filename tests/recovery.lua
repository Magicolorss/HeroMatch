-- Exercise the registered panel callbacks with the same simulated clocks as selection.lua.
local group=assert(io.open("tests/group.lua")):read("*a")
local panel=assert(io.open("tests/panel.lua")):read("*a")
local selection=assert(io.open("tests/selection.lua")):read("*a")
local header=assert(group:match("^(.-)local function noop%(%)end"))
local widgets=assert(panel:match("%[=%[(.-)local function queueGroup%(%)"))
local scenario=assert(selection:match("%[=%[(.-)prepare%(24,16%)"))
local failures={}
local function exercise(name,body)
    local ok,msg=pcall(assert(loadstring(header..widgets..scenario..[=[
local function match(fps)
    prepare(fps,12);w.Live.Checked=true;clicked("Run")
    assert(writes==12 and w.Restore.Enabled and w.Summary.Text:find("12 of 12"))
end
local function checkRecovery(n)
    local count=0
    for i=2,13 do if all[i].version=="Original" then count=count+1 end end
    assert(count==n and w.Restore.Enabled==(n~=12) and w.Summary.Text:find(n.." restored") and
        w.Summary.Text:find((12-n).." to review"),"incorrect recovery count: "..w.Summary.Text)
end
]=]..body,name)))
    if not ok then failures[#failures+1]=name.." / "..tostring(msg) end
end
exercise("unverified version list",[=[
prepare(24,12)
for i=2,6 do
    local x=all[i]
    x.version="HeroMatch Live"
    x.versions=({{},{"Unrelated"},{"HeroMatch Live","HeroMatch Live"},{"HeroMatch Live"," "},{"HeroMatch Live",false}})[i-1]
    function x:AddVersion()error("Do not create a version on an ambiguous list")end
end
all[7].GetVersionNameList=val(nil)
all[8].GetVersionNameList=function()error("not ready")end
clicked("Refresh");clicked("AddShots")
w.Live.Checked=true;clicked("Run")
assert(writes==5 and w.Summary.Text:match("Partial.*5 of 12") and #all[2].tools==0,w.Summary.Text)
for i=1,7 do assert(s.rows[i].Text[4]=="Skipped" and s.rows[i].Text[5]=="Check versions")end
clicked("Restore");assert(not w.Restore.Enabled)
]=])
exercise("copy before activation verified",[=[
prepare(25,12)
all[2].AddVersion=function(self,n) self.version=n;return true end
w.Live.Checked=true;clicked("Run")
assert(writes==0 and #all[2].tools==0 and w.Summary.Text:find("Interrupted"),"unverified copy")
assert(w.Restore.Enabled)
all[2].versions={"Original",all[2].version};clicked("Restore")
assert(all[2].version=="Original" and not w.Restore.Enabled)
]=])
exercise("prior removed",[=[
match(24)
local x=all[2];x.versions={x.version}
local attempts=0
local load=x.LoadVersionByName
function x:LoadVersionByName(n)attempts=attempts+1;return load(self,n)end
clicked("Restore");checkRecovery(11);assert(attempts==0)
x.versions={"Original",x.version};clicked("Restore");checkRecovery(12);assert(attempts==1)
]=])
for _,replacement in ipairs({2,4}) do
    exercise("replacement during restore "..replacement,"local replacement="..replacement.."\n"..[=[
match(24)
local load=all[2].LoadVersionByName
all[2].LoadVersionByName=function(x,n)
    local current={}
    for k,v in pairs(all[replacement])do current[k]=v end
    current.LoadVersionByName=load;all[replacement]=current
    return load(x,n)
end
clicked("Restore")
if all[replacement].version~="Original" then
    checkRecovery(11);assert(s.rows[replacement-1].Text[4]=="Review")
    clicked("Restore")
end
checkRecovery(12)
]=])
end
exercise("rollback after replacement",[=[
prepare(25,12)
hero.CopyGrades=val(false)
local load=all[2].LoadVersionByName
all[2].LoadVersionByName=function(x,n)
    local current={}
    for k,v in pairs(x)do current[k]=v end
    current.LoadVersionByName=load;all[2]=current
    return load(x,n)
end
w.Live.Checked=true;clicked("Run")
assert(writes==0 and w.Restore.Enabled and all[2].version~="Original","lost rollback")
clicked("Restore");assert(all[2].version=="Original" and not w.Restore.Enabled)
]=])
exercise("wrong timeline retains progress",[=[
match(24);clicked("Unvisited")
local before=w.Summary.Text
timeline.GetUniqueId=val("elsewhere");clicked("Restore")
assert(w.Summary.Text==before and w.Unvisited.Enabled and w.Restore.Enabled,"review progress lost")
timeline.GetUniqueId=val("timeline");clicked("Unvisited")
assert(timeline.current==all[3] and w.Summary.Text:find("10 unvisited"))
clicked("Refresh");clicked("Restore")
assert(w.Unvisited.Enabled and s.rows[1].Text[5]=="Visited")
clicked("Unvisited");assert(timeline.current==all[4] and w.Summary.Text:find("9 unvisited"))
clicked("Restore");checkRecovery(12)
]=])
for _,fps in ipairs({24,25})do
    exercise("stop and retry "..fps,"local fps="..fps.."\n"..[=[
match(fps)
local seen,loads={},0
for i=2,13 do
    local func=all[i].LoadVersionByName
    all[i].LoadVersionByName=function(x,n)
        assert(not seen[x]);seen[x]=true;loads=loads+1
        return func(x,n)
    end
end
function disp:StepLoop()
    assert(w.Stop.Visible and not w.Restore.Enabled and not w.Refresh.Enabled)
    if loads==4 then
        clicked("Refresh");clicked("Restore");clicked("AddShots");clicked("Run")
        if fps==24 then clicked("Stop") else on.HeroMatchLive06.Close() end
    end
end
clicked("Restore")
assert(loads==4 and not w.Stop.Visible and w.Message.Text:find("Stopped"),w.Message.Text)
checkRecovery(4)
function disp:StepLoop()end
clicked("Restore");assert(loads==12);checkRecovery(12)
]=])
end
exercise("reasons and deliberate inclusion",[=[
prepare(25,12)
all[2].at=1+all[2].at;row(2)
all[4].g=other;all[5].label="Keep"
clicked("AddShots");all[4].g=G;all[5].label=""
clicked("AddShots");clicked("AddShots")
assert(w.Run.Text=="Match 8 shots" and s.rows[1].Text[5]=="Clip changed" and s.rows[2].Text[5]=="Your choice")
assert(s.rows[3].Text[5]=="Shot returned" and s.rows[4].Text[5]=="Now eligible" and w.Hint.Text:find("3"))
row(1);assert(s.rows[1].Text[5]=="New version")
clicked("Choose");w.Numbers.Text="2-4";clicked("Include");clicked("AddShots")
assert(w.Run.Text=="Match 12 shots" and writes==0)
]=])
-- Counting begins after the mock panel's initial Show/RunLoop/Hide.
local window=[=[
local exits,hides,shows=0,0,0
function disp:ExitLoop()exits=exits+1 end
function win:Show()shows=shows+1 end
function win:Hide()hides=hides+1 end
local function prompt(expected)
    assert(w.CloseWarning.Visible==expected and w.KeepOpen.Visible==expected
        and w.ConfirmClose.Visible==expected and w.ConfirmClose.Enabled==expected
        and w.KeepOpen.Enabled==expected,"unexpected close prompt")
end
local function request()
    local before=shows
    on.HeroMatchLive06.Close()
    assert(hides==0 and exits==0 and shows>before,"pending history was discarded")
    prompt(true)
end
]=]
exercise("review close preserves recovery",window..[=[
match(24);clicked("Unvisited")
local summary,hint,message,position=w.Summary.Text,w.Hint.Text,w.Message.Text,seeks
request();request()
assert(w.CloseWarning.Text:find("Restore history") and w.Restore.Enabled)
assert(w.Summary.Text==summary and w.Hint.Text==hint and w.Message.Text==message)
clicked("KeepOpen");prompt(false)
clicked("ConfirmClose") -- late click from a previous prompt
assert(exits==0 and hides==0 and seeks==position and writes==12)
request();clicked("Unvisited");prompt(false)
clicked("ConfirmClose")
assert(exits==0 and timeline.current==all[3] and w.Summary.Text:find("10 unvisited"))
request();clicked("Refresh");prompt(false)
clicked("ConfirmClose")
assert(exits==0 and w.Restore.Text=="Restore last pass")
request();clicked("Restore");prompt(false)
assert(w.Unvisited.Enabled and s.rows[1].Text[5]=="Visited")
request();clicked("Restore");checkRecovery(12);prompt(false)
assert(exits==0 and hides==0)
on.HeroMatchLive06.Close()
assert(exits==1 and hides==1)
]=])
exercise("explicit close after blocked recovery",window..[=[
match(25)
all[2].g=other;clicked("Restore");checkRecovery(11)
local summary,message,position=w.Summary.Text,w.Message.Text,seeks
request();request()
assert(w.Summary.Text==summary and w.Message.Text==message)
clicked("ConfirmClose");clicked("ConfirmClose")
assert(exits==1 and hides==1 and seeks==position and writes==12)
assert(all[2].version~="Original" and all[3].version=="Original")
]=])
exercise("closing during a review jump",window..[=[
match(24)
local delayed=bmd.wait
bmd.wait=function()
    on.HeroMatchLive06.Close()
    assert(shows>0 and exits==0)
    clicked("ConfirmClose")
end
clicked("Unvisited");bmd.wait=delayed
assert(exits==0 and hides==0 and timeline.current==all[2] and w.Summary.Text:find("11 unvisited"))
clicked("Restore");checkRecovery(12)
]=])
exercise("close with an older pass on another queue",window..[=[
match(25)
hero.enabled=true;timeline.current=hero
clicked("Refresh");clicked("AddShots")
assert(w.Restore.Enabled and w.Restore.Text=="Restore last pass")
request();timeline.GetUniqueId=val("another");clicked("Restore")
prompt(false);clicked("ConfirmClose");assert(exits==0 and hides==0)
request();clicked("KeepOpen")
timeline.GetUniqueId=val("timeline");clicked("Restore");clicked("Restore")
checkRecovery(12)
]=])
exercise("guard an eleven-shot pass behind a second pass",window..[=[
prepare(25,12);row(12);w.Live.Checked=true;clicked("Run")
assert(writes==11 and all[13].version=="Original")
hero.enabled=true
clicked("Refresh");clicked("AddShots")
assert(w.Run.Text=="Match 1 shot")
request()
function disp:StepLoop()clicked("ConfirmClose")end
w.Live.Checked=true;clicked("Run")
assert(exits==0 and hides==0 and writes==12);prompt(false)
request();clicked("Restore")
assert(all[13].version=="Original" and all[2].version~="Original")
assert(w.Restore.Enabled and w.Restore.Text=="Restore last pass")
clicked("ConfirmClose");assert(exits==0 and hides==0)
request();clicked("Restore");clicked("Restore")
assert(not w.Restore.Enabled and exits==0)
for i=2,13 do assert(all[i].version=="Original")end
]=])
exercise("guard interrupted first write without a completed copy",window..[=[
prepare(24,12)
hero.CopyGrades=val(false)
local load=all[2].LoadVersionByName
all[2].LoadVersionByName=val(false)
w.Live.Checked=true;clicked("Run")
assert(writes==0 and w.Restore.Enabled and all[2].version~="Original")
local originalAlert=w.Message.Text
request();request()
assert(w.Message.Text==originalAlert)
clicked("KeepOpen")
all[2].LoadVersionByName=load
clicked("Restore")
assert(not w.Restore.Enabled and all[2].version=="Original" and exits==0)
]=])
assert(#failures==0,table.concat(failures,"\n"))
print("PASS panel close confirmation, blocked recovery, stale actions, review and earlier passes")
print("PASS restore verification, version ambiguity, rollback, interrupted 12-shot recovery, review history and exclusions")
