-- Pure Lua 5.1 simulated Resolve timeline, no host or media access.
local script=assert(io.open("HeroMatch Scan.lua")):read("*a")
local function run(tc,rate,center,scenario,wanted,reason)
    local p={uid="p",science="acescct"}
    local t={uid="tl",tc=tc,rate=rate,science="acescct",page="color"}
    local x={uid="c",first=center-4,last=center+5,version="v1",localGrade=0,tool="OFX: HeroMatch",enabled=true,offset=5}
    local writes=0
    local function forbid()writes=writes+1;error("No grade writes")end
    function p:GetCurrentProject()return p end
    function p:GetCurrentTimeline()return t end
    function p:GetSetting(k)if k=="colorScienceMode" then return self.science end end
    function t:GetCurrentTimecode()return self.tc end
    function t:GetCurrentVideoItem()return self.item or x end
    function t:GetSetting(k)
        if k=="timelineFrameRate" then return self.rate end
        if k=="timelineDropFrameTimecode" then return self.tc:find(";") and "1" or "0" end
        if k=="colorScienceMode" then return self.science end
    end
    function t:GetTrackCount()return 2 end
    function t:GetIsTrackEnabled(_,v)return v==1 and not t.muted or v==2 and not t.upperOff end
    function t:GetItemListInTrack(_,v)assert(v==2);return self.overlay and {self.overlay} or {} end
    function x:GetStart()return self.first end
    function x:GetEnd()return self.last end
    function x:GetLeftOffset()return self.offset end
    function x:GetClipEnabled()return not self.muted end
    function x:GetTrackTypeAndIndex()return {"video",1} end
    function x:GetCurrentVersion()return {versionName=self.version,versionType=self.localGrade}end
    function x:GetNodeGraph()return self end
    function x:GetNumNodes()return 2 end
    function x:GetToolsInNode(n)return n==2 and {self.tool} or {} end
    function x:GetNodeEnabled(n)return self.enabled end
    for _,obj in ipairs({p,t,x}) do
        function obj:GetUniqueId()return self.uid end
        for _,method in ipairs({"SetNodeEnabled","AddVersion","LoadVersionByName","CopyGrades","SetSetting","SaveProject"})do
            obj[method]=forbid
        end
    end
    local got,messages={},{}
    function t:SetCurrentTimecode(value)
        table.insert(got,value)
        if self.decline then return false end
        self.tc=value;return true
    end
    local env=setmetatable({
        bmd={wait=function(delay)
            assert(delay==.30 or delay==.06)
            if scenario then scenario(t,x,p,#got) end
        end},
        resolve={GetProjectManager=function()return p end,GetCurrentPage=function()return t.page end},
        print=function(message)table.insert(messages,message)end
    },{__index=_G})
    if scenario then scenario(t,x,p,-1) end
    setfenv(assert(loadstring(script)),env)()
    local trace=table.concat(got,",")
    assert(writes==0 and trace==wanted,trace.." expected "..wanted.." / "..tostring(messages[1]))
    if reason then
        assert(#messages==1 and messages[1]:find(reason,1,true),tostring(messages[1]).." expected "..reason)
    else assert(#messages==0 and t.tc==tc,tostring(messages[1])) end
    return t.tc
end
local orig="01:00:00:00"
local at24="00:59:59:22,00:59:59:23,01:00:00:02,01:00:00:01,01:00:00:00"
local first="00:59:59:22"
run(orig,24,86400,nil,at24)
run(orig,23.976,86400,nil,at24)
run(orig,25,90000,nil,"00:59:59:23,00:59:59:24,01:00:00:02,01:00:00:01,01:00:00:00")
run("00:01:00;02",29.97,1800,nil,"00:00:59;28,00:00:59;29,00:01:00;04,00:01:00;03,00:01:00;02")
run("00:10:00;00",29.97,17982,nil,"00:09:59;28,00:09:59;29,00:10:00;02,00:10:00;01,00:10:00;00")
run("00:01:00;04",59.94,3600,nil,"00:00:59;58,00:00:59;59,00:01:00;06,00:01:00;05,00:01:00;04")
run("00:01:00;00",29.97,1800,nil,"","Skipped drop-frame")
run("00:00:00:00",24,24*86400,nil,"23:59:59:22,23:59:59:23,00:00:00:02,00:00:00:01,00:00:00:00")
local function change(fn,n)
    return function(t,x,p,i)if i==(n or -1)then fn(t,x,p)end end
end
run(orig,24,86400,change(function(t,x)x.first=86400 end),"01:00:00:02,01:00:00:01,01:00:00:00")
run(orig,24,86400,change(function(t,x)x.last=86401 end),"00:59:59:22,00:59:59:23,01:00:00:00")
run(orig,24,86400,change(function(t,x)x.first=86400;x.last=86401 end),"","No safe")
run(orig,24,86400,change(function(t,x)t.overlay=setmetatable({first=86398,last=86400},{__index=x})end),"01:00:00:02,01:00:00:01,01:00:00:00")
run(orig,24,86400,change(function(t,x)t.overlay=x end),"","overlay")
run(orig,24,86400,change(function(t,x)t.overlay=x;t.upperOff=true end),at24)
run(orig,24,86400,change(function(t,x)x.enabled=false end),"","Enable")
run(orig,24,86400,change(function(t,x)x.tool="OFX: HeroMatch Charts" end),"","Enable")
run(orig,24,86400,change(function(t,x)x.localGrade=1 end),"","local version")
run(orig,24,86400,change(function(t)t.science="davinciYRGB" end),"","ACEScct")
run(orig,24,86400,change(function(t)t.page="edit" end,1),first,"Color")
run(orig,24,86400,change(function(t,x,p)p.uid="another" end,1),first,"changed")
run(orig,24,86400,change(function(t)t.uid="another" end,1),first,"changed")
run(orig,24,86400,change(function(t,x)x.offset=6 end,1),first,"changed")
run(orig,24,86400,change(function(t,x)x.version="other" end,1),first,"changed")
run(orig,24,86400,change(function(t,x)x.uid="other" end,1),first,"changed")
run(orig,24,86400,change(function(t)t.decline=true end),first,"declined")
local function user(t)t.tc="01:20:00:00" end
assert(run(orig,24,86400,change(user,0),"","Playhead moved")=="01:20:00:00")
assert(run(orig,24,86400,change(user,1),first,"Playhead moved")=="01:20:00:00")
-- Matching clip IDs alone cannot prove an unobstructed source. Resolve may
-- leave that clip selected while an upper track covers a different frame.
local function barrier(t,x)
    t.overlay=setmetatable({first=86399,last=86400},{__index=x})
end
local function sparse(t,x)
    function t:GetItemListInTrack()return {[2]=x}end
end
local function unknownTrack(t)
    function t:GetIsTrackEnabled(_,v)if v==1 then return true end end
end
local function badCount(t)
    function t:GetTrackCount()return 0 end
end
local function upperBounds(t,x)
    t.overlay=setmetatable({first=0/0,last=86400},{__index=x})
end
local function maskAfterSeek(t,x)
    t.overlay=setmetatable({first=86398,last=86400},{__index=x})
end
local function guardCases(initial)
    run(orig,24,86400,change(sparse),"","overlay")
    run(orig,24,86400,change(unknownTrack),"","upper track")
    run(orig,24,86400,change(badCount),"","track count")
    run(orig,24,86400,change(upperBounds),"","bounds")
    run(orig,24,86400,change(maskAfterSeek,1),initial,"overlay")
    run(orig,24,86400,change(unknownTrack,1),initial,"upper track")
    run(orig,24,86400,change(function(t,x)t.overlay=x end,0),"","overlay")
end
-- The meter discards samples beyond a missing inner neighbor. Do not seek
-- ±2 when the corresponding ±1 is already obscured.
run(orig,24,86400,change(barrier),"01:00:00:02,01:00:00:01,01:00:00:00")
guardCases(first)
-- Use the same one-line replacement as package.sh. If given an installer
-- payload script, check its exact contents before exercising it.
local replaced
script,replaced=script:gsub("\nlocal radius=2\n","\nlocal radius=1\n")
assert(replaced==1)
if arg and arg[1] then
    local staged=assert(io.open(arg[1])):read("*a")
    assert(staged==script,"Unexpected three-frame script in installer")
    script=staged
end
local short="00:59:59:23,01:00:00:01,01:00:00:00"
run(orig,24,86400,nil,short)
run(orig,25,90000,nil,"00:59:59:24,01:00:00:01,01:00:00:00")
run("00:01:00;02",29.97,1800,nil,"00:00:59;29,00:01:00;03,00:01:00;02")
run(orig,24,86400,change(function(t,x)x.first=86400 end),"01:00:00:01,01:00:00:00")
run(orig,24,86400,change(function(t,x)x.last=86401 end),"00:59:59:23,01:00:00:00")
run(orig,24,86400,change(function(t,x)t.overlay=setmetatable({first=86399,last=86400},{__index=x})end),"01:00:00:01,01:00:00:00")
run(orig,24,86400,change(function(t,x)x.first=86400;x.last=86401 end),"","No safe")
run(orig,24,86400,change(function(t,x)x.version="other" end,1),"00:59:59:23","changed")
assert(run(orig,24,86400,change(user,1),"00:59:59:23","Playhead moved")=="01:20:00:00")
guardCases("00:59:59:23")
print("PASS scan overlay barriers, sparse tracks and interrupted visibility")
print("PASS three- and five-frame seeks, drop-frame, clip limits, overlays, interruptions and no grade changes")
