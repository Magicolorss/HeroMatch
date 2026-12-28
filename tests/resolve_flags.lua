-- Resolve Lua lists can carry a __flags entry alongside sparse numeric keys.
-- Run actual menu callbacks with simulated metadata only. No Resolve/media I/O.
local function read(path)
    local f=assert(io.open(path))
    local data=f:read("*a")
    f:close()
    return data
end
local group=assert(read("tests/group.lua"):match("^(.-)local function noop%(%)end"))
local ui=assert(read("tests/panel.lua"):match("%[=%[(.-)local function queueGroup%(%)"))
local selection=assert(read("tests/selection.lua"):match("%[=%[(.-)prepare%(24,16%)"))
local flags=[=[
local function marked(values)
    local tableWithMetadata={__flags=4194304}
    for i,x in ipairs(values)do tableWithMetadata[i*7]=x end
    return tableWithMetadata
end
]=]
assert(loadstring(group..ui..selection..flags..[=[
local function markClip(x)
    function x:GetToolsInNode(n)
        assert(n==1)
        return marked(self.tools)
    end
    function x:GetVersionNameList(kind)
        assert(kind==0)
        return marked(self.versions)
    end
    return x
end
markClip(hero)
local create=clip
clip=function(i,g,v)
    local x=markClip(create(i,i<=5 and G or other,v))
    if i==2 then x.versions={"Original","HeroMatch Live","HeroMatch Live 2"} end
    return x
end
local members,trackItems=G.GetClipsInTimeline,timeline.GetItemListInTrack
function G:GetClipsInTimeline(tl)
    local entries=members(self,tl)
    entries.__flags=4194304
    return entries
end
function timeline:GetTrackCount()return 3 end
function timeline:GetItemListInTrack(kind,v)
    local entries=trackItems(self,kind,v)
    entries.__flags=4194304 -- V3 has no clips.
    return entries
end
for _,fps in ipairs({24,25})do
    prepare(fps,12)
    assert(w.AddShots.Visible and w.Source.Text:find("Hero"),"Flagged HeroMatch tool was rejected. "..w.Message.Text)
    assert(#s.rows==4 and w.Run.Text=="Match 4 shots",w.Message.Text)
    w.Whole.Checked=true
    clicked("AddShots");clicked("AddShots")
    assert(#s.rows==12 and w.Run.Text=="Match 12 shots",w.Message.Text)
    assert(writes==0 and seeks==0 and w.Summary.Text:find("0 protected"))
    for _,r in ipairs(s.rows)do assert(r.Text[4]=="Ready")end
    w.Live.Checked=true;clicked("Run")
    assert(writes==12 and not hero.enabled and timeline.current==hero,w.Message.Text)
    for i=1,12 do
        local x=all[i+1]
        assert(x.version==(i==1 and "HeroMatch Live 3" or "HeroMatch Live"))
        assert(s.rows[i].Text[4]=="Copied")
        clicked("Unvisited")
        assert(timeline.current==x and s.rows[i].Text[5]=="Visited",w.Hint.Text)
    end
    assert(w.Summary.Text:find("All visited") and not w.Unvisited.Enabled)
    clicked("Restore")
    assert(not w.Restore.Enabled and w.Summary.Text:find("12 restored"),w.Message.Text)
    for i=1,12 do
        local x=all[i+1]
        assert(x.version=="Original" and #x.versions==(i==1 and 4 or 2))
        assert(s.rows[i].Text[4]=="Restored")
    end
end
-- Ignoring flags must never bypass a real grade or allow a second hero tool.
prepare(24,12)
all[2].tools={"Primary Balance"}
all[3].tools={"OFX: HeroMatch"}
clicked("AddShots")
assert(w.Run.Text=="Match 2 shots" and s.rows[1].Text[5]=="Existing grade")
assert(s.rows[2].Text[5]=="HeroMatch present")
hero.tools={"OFX: HeroMatch","Primary Balance"}
clicked("Refresh")
assert(not w.AddShots.Visible and writes==0 and seeks==0)
hero.tools={"OFX: HeroMatch"}
G.GetClipsInTimeline=val(marked({}))
clicked("Refresh");clicked("AddShots")
assert(#s.rows==0 and not w.Run.Enabled and w.Summary.Text:find("0 protected"))
]=],"@tests/resolve_flags.lua:panel"))()

local scan=assert(read("tests/scan.lua"):match("^(.-)run%(orig,24,86400,nil,at24%)"))
assert(loadstring(scan..flags..[=[
local function scenario(covered)
    return function(t,x,p,i)
        if i~=-1 then return end
        function x:GetToolsInNode(n)return marked(n==2 and {self.tool} or {})end
        function t:GetItemListInTrack(_,v)
            assert(v==2)
            return marked(covered and {x} or {})
        end
    end
end
run(orig,24,86400,scenario(false),at24)
run(orig,24,86400,scenario(true),"","overlay")
script=script:gsub("\nlocal radius=2\n","\nlocal radius=1\n")
run(orig,24,86400,scenario(false),"00:59:59:23,01:00:00:01,01:00:00:00")
run(orig,24,86400,scenario(true),"","overlay")
]=],"@tests/resolve_flags.lua:scan"))()
print("PASS Resolve Lua metadata on sparse and empty lists, 4 to 12 targets, review, restore, protected grades and scan overlays")
