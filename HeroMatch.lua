-- HeroMatch Group. Runs from Resolve's Workspace > Scripts menu.
-- Color page metadata only. Pixel analysis stays in the native OFX.
local function requireThat(ok, msg) if not ok then error(msg,0) end return ok end
local function id(x) return x and x:GetUniqueId() or "" end
local function group(x) local g=x:GetColorGroup();return g and g:GetName() or "" end
local function track(x) local t=x:GetTrackTypeAndIndex();return t and t[1]=="video" and t[2] or nil end
-- Generated clips may have no pool item or offsets. Compare the available
-- metadata, including any previously available field that disappears.
local function optional(x,method,arg)
    local ok,value=pcall(function()
        if arg~=nil then return x[method](x,arg) end
        return x[method](x)
    end)
    if ok and value~=false and value~="" then return value end
end
local function sourceSnapshot(x)
    local media=optional(x,"GetMediaPoolItem")
    local key=media and (optional(media,"GetUniqueId") or optional(media,"GetMediaId"))
    return {key=key,first=optional(x,"GetSourceStartFrame"),last=optional(x,"GetSourceEndFrame"),
        left=optional(x,"GetLeftOffset"),right=optional(x,"GetRightOffset")}
end
local function sameSource(x,before)
    local now=sourceSnapshot(x)
    return now.key==before.key and now.first==before.first and now.last==before.last
        and now.left==before.left and now.right==before.right
end
local function localGrade(x)
    local v=x:GetCurrentVersion()
    return v and tonumber(v.versionType)==0 and v.versionName or nil
end
-- Resolve 21.2.2 tags even empty lists with a numeric __flags field.
-- Ignore only that metadata. Keep sparse keys and unexpected rows visible.
local function nextEntry(items,key)
    local k,v=next(items,key)
    if k=="__flags" and type(v)=="number" then return next(items,k) end
    return k,v
end
local function hostEntries(items) return nextEntry,items,nil end
-- Fixed mode never uses CopyGrades. A unique, isolated HeroMatch instance
-- in the designated Clip node must already exist on each local version.
local function findSlot(g,allowBypass)
    local n=g and g:GetNumNodes()
    if type(n)~="number" or n<1 then return nil,"No clip graph" end
    local found
    for i=1,n do
        local tools=g:GetToolsInNode(i)
        if type(tools)~="table" then return nil,"Tools unavailable" end
        local total,hits=0,0
        for _,tool in hostEntries(tools) do
            total=total+1
            if tool=="OFX: HeroMatch" then hits=hits+1 end
        end
        if hits>0 then
            if found or hits~=1 then return nil,"Multiple HeroMatch effects" end
            if total~=1 then return nil,"Mixed node" end
            found=i
        end
    end
    if not found then return nil,"Needs HeroMatch" end
    if not allowBypass and g:GetNodeEnabled(found)~=true then return nil,"Node bypassed" end
    return found
end
local function fixedGraph(x,node)
    local g=x:GetNodeGraph()
    if not g or g:GetNumNodes()<node then return nil,"Missing node" end
    local found,why=findSlot(g)
    if not found then return nil,why end
    if found~=node then return nil,string.format("Effect on %02d",found) end
    return g
end
-- A structural and primary-grade check, not a serialization of a Resolve grade.
local function treeKey(x,node,enabledCopy,removed)
    if not node then return nil end
    local g=x:GetNodeGraph()
    local result={}
    local function append(v)
        local s=tostring(v)
        result[#result+1]=#s..":"..s
    end
    local n=g:GetNumNodes()
    append(n)
    for i=1,n do
        append(g:GetNodeLabel(i) or "")
        append((enabledCopy and i==node) or g:GetNodeEnabled(i))
        local list={}
        for _,tool in hostEntries(g:GetToolsInNode(i)) do list[#list+1]=tostring(tool) end
        if removed and i==node then list[1]="OFX: HeroMatch" end
        table.sort(list)
        append(#list)
        for _,tool in ipairs(list) do append(tool) end
        if i~=node then
            append(optional(g,"GetLUT",i) or "")
            local c=optional(x,"GetCDL",i)
            for _,k in ipairs({"Slope","Offset","Power","Saturation"})do append(c and c[k] or "") end
        end
    end
    return table.concat(result)
end
local function graph(x,hero,node)
    if node then return fixedGraph(x,node) end
    local g=x:GetNodeGraph()
    if not g then return nil,"No clip graph" end
    if g:GetNumNodes()~=1 then return nil,"Multiple nodes" end
    if not g:GetNodeEnabled(1) then return nil,"Node bypassed" end
    local tools=g:GetToolsInNode(1)
    if type(tools)~="table" then return nil,"Tools unavailable" end
    local total,only=0,nil
    for _,tool in hostEntries(tools) do total=total+1;only=tool end
    if hero then
        if total~=1 or only~="OFX: HeroMatch" then return nil,"Place HeroMatch alone on the connected Clip node." end
    elseif total>0 then
        for _,tool in hostEntries(tools) do
            if tool=="OFX: HeroMatch" then return nil,"HeroMatch present" end
        end
        return nil,"Existing grade"
    elseif (g:GetNodeLabel(1) or "")~="" then return nil,"Named node" end
    return g
end
local function timecode(frame,rate,drop)
    local fps=math.floor(rate+.5)
    local sep=":"
    if drop then
        requireThat((fps==30 or fps==60 or fps==120) and math.abs(rate-fps*1000/1001)<.01,"Unsupported drop-frame rate.")
        local skip=fps/15
        local ten=fps*600-9*skip
        local rem=frame%ten
        frame=frame+9*skip*math.floor(frame/ten)+skip*math.max(0,math.floor((rem-skip)/(fps*60-skip)))
        sep=";"
    end
    return string.format("%02d:%02d:%02d%s%02d",math.floor(frame/(fps*3600))%24,
        math.floor(frame/(fps*60))%60,math.floor(frame/fps)%60,sep,frame%fps)
end
local function context()
    local project=resolve:GetProjectManager():GetCurrentProject()
    local tl=project and project:GetCurrentTimeline()
    requireThat(tl and resolve:GetCurrentPage()=="color","Open your timeline on the Color page.")
    requireThat(project:GetSetting("colorScienceMode")=="acescct","Use an ACEScct project.")
    local ok,mode=pcall(function()return tl:GetSetting("colorScienceMode") end)
    requireThat(not ok or not mode or mode=="" or mode=="acescct","Use ACEScct on the active timeline.")
    requireThat(tonumber(project:GetSetting("nodeStackLayers"))==1,"Use one node stack layer. No grades changed.")
    return project,tl
end
local function safeTrack(tl,v)
    return v and tl:GetIsTrackEnabled("video",v)==true and tl:GetIsTrackLocked("video",v)==false
end
-- Index enabled upper clips once per preview/pass, including clips outside
-- the selected group. A track lock forbids writes but does not hide a clip.
-- Intervals are half open, so cuts at the same boundary never overlap.
local function layout(tl,whole)
    local n=tl:GetTrackCount("video")
    requireThat(type(n)=="number" and n>=1 and n%1==0,"Cannot read video tracks.")
    local index={n=n,spans={},merged={},items={}}
    for v=1,n do
        local enabled=tl:GetIsTrackEnabled("video",v)
        requireThat(type(enabled)=="boolean","Cannot verify video track "..v..".")
        if whole or (enabled and v>1) then
            local items=tl:GetItemListInTrack("video",v)
            requireThat(type(items)=="table","Cannot read video track "..v..".")
            for _,x in hostEntries(items) do
                requireThat(track(x)==v,"Cannot verify track membership.")
                if whole then
                    requireThat(id(x)~="","Resolve returned an unidentified shot.")
                    index.items[#index.items+1]=x
                end
                if enabled and v>1 and x:GetClipEnabled()~=false then
                    local a,b=x:GetStart(),x:GetEnd()
                    requireThat(type(a)=="number" and type(b)=="number" and
                        a>-math.huge and b<math.huge and b>a,"Cannot verify overlay boundaries.")
                    index.spans[#index.spans+1]={math.floor(a),math.ceil(b),v}
                end
            end
        end
    end
    table.sort(index.spans,function(a,b)return a[1]<b[1]end)
    return index
end
local function blockedRanges(index,v)
    if index.merged[v] then return index.merged[v] end
    local ranges={}
    for _,span in ipairs(index.spans)do
        if span[3]>v then
            local prev=ranges[#ranges]
            if prev and span[1]<=prev[2] then prev[2]=math.max(prev[2],span[2])
            else ranges[#ranges+1]={span[1],span[2]} end
        end
    end
    index.merged[v]=ranges
    return ranges
end
local function visibleSample(index,v,first,finish)
    requireThat(v and v>=1 and v<=index.n,"Video track changed.")
    local a,b=math.ceil(first),math.ceil(finish)
    if b<=a then return nil end
    local mid=math.floor((a+b-1)/2)
    local spans=blockedRanges(index,v)
    local lo,hi=1,#spans+1
    while lo<hi do
        local k=math.floor((lo+hi)/2)
        if spans[k][2]<=a then lo=k+1 else hi=k end
    end
    local best,width,distance=nil,0,math.huge
    local function consider(start,stop)
        if stop<=start then return end
        -- Prefer room for a centered five-frame scan. Within equally
        -- useful windows, take the nearest time, with earlier ties first.
        local length=stop-start
        local pad=math.min(2,math.floor((length-1)/2))
        local t=math.max(start+pad,math.min(mid,stop-1-pad))
        local score,delta=math.min(length,5),math.abs(t-mid)
        if score>width or (score==width and delta<distance) then
            best,width,distance=t,score,delta
        end
    end
    for i=lo,#spans do
        local span=spans[i]
        if span[1]>=b then break end
        consider(a,span[1])
        a=math.max(a,span[2])
        if a>=b then break end
    end
    consider(a,b)
    return best
end
local function targets(tl,hero,whole,index)
    if whole then return (index or layout(tl,true)).items end
    local g=hero:GetColorGroup()
    if g then return g:GetClipsInTimeline(tl) end
    return tl:GetItemListInTrack("video",track(hero))
end
local function inScope(plan,x)
    return plan.whole or (group(x)==plan.group and (plan.group~="" or track(x)==plan.track))
end
local function eligible(plan,x)
    local v=track(x)
    if not v or id(x)==plan.hid or not inScope(plan,x) then return nil,"Outside scope" end
    if plan.tl:GetIsTrackEnabled("video",v)~=true then return nil,"Track disabled" end
    if plan.tl:GetIsTrackLocked("video",v)~=false then return nil,"Track locked" end
    if not x:GetClipEnabled() then return nil,"Clip disabled" end
    if not localGrade(x) then return nil,"Remote grade" end
    return graph(x,false,plan.node)
end
local function selected(plan)
    local count=0
    for _,row in ipairs(plan.list) do if not row.omit then count=count+1 end end
    return count
end
-- Read the project output tag only. An ACEScct timeline does not identify
-- an ACES version, and the project output can differ from the viewer.
local function projectSpace(project)
    local ok,odt=pcall(function() return project:GetSetting("colorAcesODT") end)
    if ok and type(odt)=="string" then
        odt=odt:match("^%s*(.-)%s*$")
        if odt~="" and odt~="acescct" and not odt:match("^%d+$") then
            return "ACEScct · Project ODT "..odt
        end
    end
    return "ACEScct   /   AP1"
end
local function populate(plan)
    local tl,h,rate,df=plan.tl,plan.h,plan.rate,plan.drop
    local index=layout(tl,plan.whole)
    local clips=targets(tl,h,plan.whole,index)
    requireThat(type(clips)=="table","Cannot read the selected scope.")
    local seen={}
    for _,x in hostEntries(clips) do
        local uid=id(x)
        if uid~="" and not seen[uid] and uid~=plan.hid and inScope(plan,x) then
            seen[uid]=true
            local available,why=eligible(plan,x)
            local a,b=x:GetStart(),x:GetEnd()
            requireThat(type(a)=="number" and type(b)=="number" and a>-math.huge and b<math.huge and b>a,"Check timeline clip boundaries.")
            local middle=math.floor((a+b-1)/2)
            local sample=middle
            if available then
                sample=visibleSample(index,track(x),a,b)
                if not sample then available=nil;why="Fully covered" end
            end
            local row={x=x,id=uid,at=a,finish=b,node=plan.node,tree=available and treeKey(x,plan.node),track=track(x),group=group(x),source=available and sourceSnapshot(x),prior=localGrade(x),name=x:GetName(),
                frame=sample,adjusted=sample and sample~=middle,
                tc=sample and timecode(sample,rate,df) or "—",reason=why,state=available and "Ready" or "Protected"}
            if available then plan.list[#plan.list+1]=row
            else plan.skip=plan.skip+1 end
            plan.rows[#plan.rows+1]=row
        end
    end
    local function order(a,b)
        if a.at~=b.at then return a.at<b.at end
        if a.track~=b.track then return (a.track or 0)<(b.track or 0) end
        return a.id<b.id
    end
    table.sort(plan.list,order);table.sort(plan.rows,order)
    return plan
end
local function inspect(heroOnly,requested)
    local project,tl=context()
    local h=tl:GetCurrentVideoItem()
    requireThat(h and track(h) and h:GetClipEnabled(),"Park on a visible hero clip.")
    requireThat(safeTrack(tl,track(h)),"Hero track is locked or disabled.")
    requireThat(localGrade(h),"Use a local grade on the hero, then refresh.")
    local node=requested
    local tree=h:GetNodeGraph()
    if requested==nil and tree and tree:GetNumNodes()>1 then
        local detected,reason=findSlot(tree)
        requireThat(detected,reason or "Add HeroMatch to a dedicated node.")
        node=detected
    end
    if requested==false then node=nil end
    if node then requireThat(type(node)=="number" and node%1==0 and node>=1 and node<=tree:GetNumNodes(),"Check the node number.") end
    local g,why=graph(h,true,node)
    requireThat(g,why=="Node bypassed" and "Enable the Clip node with Command-D and press Add Hero Shot." or
        (why=="Multiple nodes" and "Choose Fixed node for a multi-node tree." or why))
    local rate=tonumber(tl:GetSetting("timelineFrameRate"))
    requireThat(rate and rate>=1 and rate<=120,"Unknown timeline frame rate.")
    local df=tostring(tl:GetSetting("timelineDropFrameTimecode"))=="1" or tl:GetCurrentTimecode():find(";",1,true)~=nil
    local plan={pid=id(project),tid=id(tl),node=node,heroNode=node,heroTree=treeKey(h,node or 1),space=projectSpace(project),tl=tl,h=h,heroName=h:GetName(),hid=id(h),track=track(h),group=group(h),
        heroIn=h:GetStart(),heroOut=h:GetEnd(),heroSource=sourceSnapshot(h),version=localGrade(h),tc=tl:GetCurrentTimecode(),rate=rate,drop=df,list={},skip=0,rows={}}
    requireThat(plan.hid~="" and plan.tid~="" and plan.pid~="","Clip identity unavailable.")
    if heroOnly then return plan end
    return populate(plan)
end
local function same(plan)
    local pr,tl=context()
    requireThat(id(pr)==plan.pid and id(tl)==plan.tid,"Timeline changed. Stopped.")
    return tl
end
local function sameClock(plan)
    local tl=same(plan)
    local rate=tonumber(tl:GetSetting("timelineFrameRate"))
    local drop=tostring(tl:GetSetting("timelineDropFrameTimecode"))=="1" or tl:GetCurrentTimecode():find(";",1,true)~=nil
    requireThat(rate==plan.rate and drop==plan.drop,"Timeline frame rate or timecode changed.")
    return tl
end
local function sameHero(plan,h,tl)
    return group(h)==plan.group and id(h)==plan.hid
        and h:GetStart()==plan.heroIn and h:GetEnd()==plan.heroOut and sameSource(h,plan.heroSource)
        and track(h)==plan.track and localGrade(h)==plan.version and safeTrack(tl,plan.track) and h:GetClipEnabled()
end
local function sourceOK(plan)
    return graph(plan.h,true,plan.heroNode) and sameHero(plan,plan.h,plan.tl)
end
-- The hero stays pinned until explicitly replaced. Rebuild a fresh snapshot
-- before swapping the list so a failed read cannot lose the user's choices.
local function extendPlan(plan,whole)
    local tl=sameClock(plan)
    requireThat(sourceOK(plan),"Hero changed. Use Add Hero Shot again.")
    local nextPlan={}
    for k,v in pairs(plan) do nextPlan[k]=v end
    nextPlan.list={};nextPlan.rows={};nextPlan.skip=0;nextPlan.tl=tl
    nextPlan.whole=plan.whole or whole==true
    nextPlan.pinned=true
    local prior={}
    for _,row in ipairs(plan.rows) do prior[row.id]=row end
    populate(nextPlan)
    -- A missing clip may return later with the same ID. Treat it as
    -- needing opt-in, even if it was absent for multiple previews.
    local known={}
    for uid in pairs(plan.known or {}) do known[uid]=true end
    for uid in pairs(prior)do known[uid]=true end
    nextPlan.held=0
    for _,r in ipairs(nextPlan.list) do
        local prev=prior[r.id]
        local why
        if not prev then
            if known[r.id] then why="Shot returned"
            elseif plan.restricted then why="Outside subset" end
        elseif prev.state=="Protected" then why="Now eligible"
        elseif prev.prior~=r.prior then why="Version changed"
        elseif prev.tree~=r.tree then why="Tree changed"
        elseif prev.at~=r.at or prev.finish~=r.finish or prev.track~=r.track or
            prev.group~=r.group or not sameSource(r.x,prev.source) then why="Clip changed"
        elseif prev.frame~=r.frame then why="Sample moved"
        elseif prev.omit then why=prev.hold end
        if why or prev and prev.omit then
            r.omit=true;r.state="Excluded";r.hold=why
            if why then nextPlan.held=nextPlan.held+1 end
        end
    end
    for _,row in ipairs(nextPlan.rows)do known[row.id]=true end
    nextPlan.known=known
    sameClock(plan)
    requireThat(sourceOK(plan),"Hero changed while adding shots.")
    return nextPlan
end
-- Parse the entire expression before modifying anything. Index intervals
-- keep repeats cheap and avoid expanding user-supplied ranges into a list.
local function selectNumbers(plan,text,include)
    local delta={}
    for part in (text..","):gmatch("([^,]*),") do
        local a,b=part:match("^%s*(%d+)%s*%-%s*(%d+)%s*$")
        if not a then a=part:match("^%s*(%d+)%s*$");b=a end
        a,b=tonumber(a),tonumber(b)
        requireThat(a and b and 1<=a and a<=b and b<=#plan.rows,"Use shot numbers from this list, such as 1, 4-8.")
        delta[a]=(delta[a] or 0)+1
        delta[b+1]=(delta[b+1] or 0)-1
    end
    local depth,n,keep=0,0,{}
    for i,row in ipairs(plan.rows) do
        depth=depth+(delta[i] or 0)
        if depth>0 and row.state~="Protected" then keep[row]=true;n=n+1 end
    end
    requireThat(n>0,"Those shots are protected. Your selection is unchanged.")
    if not include then plan.restricted=true end
    for _,row in ipairs(plan.list) do
        if not include or keep[row] then
            row.hold=nil;row.omit=not keep[row];row.state=row.omit and "Excluded" or "Ready"
        end
    end
    return selected(plan)
end
-- A name is safe to use only if it identifies one local version. A missing
-- or partial list must never let AddVersion reuse the original grade.
local function versionNames(x,prior)
    local entries=optional(x,"GetVersionNameList",0)
    if type(entries)~="table" then return end
    local names={}
    for _,v in hostEntries(entries) do
        if type(v)~="string" or not v:find("%S") or names[v] then return end
        names[v]=true
    end
    if names[prior] then return names end
end
local function versionsPresent(x,row)
    local names=versionNames(x,row.prior)
    return names and row.new~=row.prior and names[row.new]
end
local function newVersion(x,prior,base)
    local names=versionNames(x,prior)
    if not names then return end
    base=base or "HeroMatch Live"
    local name=base
    local i=1
    while names[name] do i=i+1;name=base.." "..i end
    return name
end
local function unchanged(row,x)
    x=x or row.x
    return id(x)==row.id and group(x)==row.group and track(x)==row.track and x:GetStart()==row.at and x:GetEnd()==row.finish
        and sameSource(x,row.source)
end
-- Review is read-only apart from the playhead. The hero is normally bypassed
-- at this point, so check its identity and source without requiring it enabled.
local function verifyReviewTarget(plan,tl,row,x)
    requireThat(x and inScope(plan,x) and group(x)==row.group,"Group or track changed.")
    requireThat(row.id~=plan.hid and unchanged(row,x),"Clip, source or timing changed.")
    requireThat(safeTrack(tl,row.track) and x:GetClipEnabled(),"Track locked or disabled, or clip disabled.")
    requireThat(row.new and localGrade(x)==row.new,"Grade version changed.")
    requireThat(graph(x,true,plan.node),"HeroMatch node changed or bypassed.")
end
local currentItem
local function seekLive(plan,row)
    local tl=same(plan)
    requireThat(row.state=="Live" and not row.omit,"Choose a Copied row.")
    -- Re-resolve membership rather than trusting a cached handle after edits.
    requireThat(id(plan.h)==plan.hid and group(plan.h)==plan.group,"Hero, group or source changed.")
    local hero,target
    if plan.whole then
        -- Resolve only the two tracks needed for this jump. Do not rebuild
        -- the full multi-track coverage map on every review click.
        local cache={}
        hero=currentItem(tl,{id=plan.hid,track=plan.track},cache)
        target=currentItem(tl,row,cache)
    else
        local clips=targets(tl,plan.h,false)
        requireThat(type(clips)=="table","Could not read the active group or track.")
        for _,x in hostEntries(clips) do
            local key=id(x)
            if key==plan.hid then hero=x elseif key==row.id then target=x end
            if hero and target then break end
        end
    end
    requireThat(hero and sameHero(plan,hero,tl),"Hero, group or source changed.")
    requireThat(target,"Clip left this scope.")
    verifyReviewTarget(plan,tl,row,target)
    requireThat(sameClock(plan):SetCurrentTimecode(row.tc),"Resolve could not seek to this frame.")
    bmd.wait(.10)
    tl=sameClock(plan)
    if id(tl:GetCurrentVideoItem())~=row.id then bmd.wait(.25);tl=sameClock(plan) end
    local visible=tl:GetCurrentVideoItem()
    requireThat(id(visible)==row.id,"Hidden by another shot or unavailable at the sample frame.")
    requireThat(tl:GetCurrentTimecode()==row.tc,"Resolve stopped on a different frame.")
    verifyReviewTarget(plan,tl,row,visible)
end
-- Never reselect an old version after the user has changed the scope or
-- switched to another grade. Retain the row for a later, explicit retry.
-- Resolve may replace item objects while retaining their IDs. Look up
-- current track members for each retry. Never write through a detached row.
currentItem=function(tl,row,cache)
    local entries=cache[row.track]
    if not entries then
        entries={}
        local trackItems=tl:GetItemListInTrack("video",row.track)
        requireThat(type(trackItems)=="table","Cannot read the current track.")
        for _,x in hostEntries(trackItems)do
            local key=id(x)
            if key~="" and track(x)==row.track then
                if entries[key]==nil then entries[key]=x
                elseif entries[key]~=x then entries[key]=false end
            end
        end
        cache[row.track]=entries
    end
    return entries[row.id]
end
local function recoveryItem(plan,r,cache)
    local tl=sameClock(plan)
    local x=currentItem(tl,r,cache)
    if x and unchanged(r,x) and inScope(plan,x) and safeTrack(tl,r.track) and x:GetClipEnabled() then return x end
end
local function originalActive(plan,r,cache)
    local x=recoveryItem(plan,r,cache)
    if not x or localGrade(x)~=r.prior or not versionNames(x,r.prior) then return false end
    sameClock(plan)
    return true
end
local function restoreRow(plan,r,cache)
    local x=recoveryItem(plan,r,cache or {})
    if not x then return false end
    local active=localGrade(x)
    if active~=r.prior then
        if active~=r.new or not versionsPresent(x,r) then return false end
        sameClock(plan)
        x:LoadVersionByName(r.prior,0)
    end
    -- Immediate failure rollback must re-read the live timeline. Bulk
    -- recovery shares a separate verification pass after all host writes.
    if not cache then return originalActive(plan,r,{}) end
    return true
end
-- Resolve's Graph API cannot write a single OFX parameter. On macOS,
-- address only named Resolve controls through the system accessibility
-- service. Never use the clipboard, screen coordinates, keystrokes, or a
-- whole-grade fallback. No project or clip data enters AppleScript source.
local automation=[[
on run argv
    set desired to item 1 of argv
    set titleText to text 2 thru -1 of (item 2 of argv)
    set steps to (item 3 of argv) as integer
    with timeout of 6 seconds
        tell application "System Events" to tell process "Resolve"
            repeat with idx from 1 to steps
                if not frontmost or name of windows does not contain titleText then return "focus"
                tell group 1 of window titleText to set controls to (groups whose name of buttons contains "Add Hero Shot")
                if (count of controls) is 1 then
                    if desired is "select" then return "found"
                    set targetGroup to item 1 of controls
                    if desired is "sampling" then return name of combo box 2 of targetGroup
                    if desired is "remove" then
                        if (name of buttons of targetGroup) does not contain "Clear This Match" then return "missing"
                        if (value of text field 1 of targetGroup) is not "Ready | Add Hero Shot" then return "blocked"
                        tell targetGroup to set bins to (buttons whose description is "Delete Filter")
                        if (count of controls) is not 1 or (count of bins) is not 1 then return "missing"
                        -- Resolve may omit AXEnabled on pressable filter buttons.
                        if not frontmost or (enabled of item 1 of bins) is false then return "blocked"
                        if (name of actions of item 1 of bins) does not contain "AXPress" then return "blocked"
                        click item 1 of bins
                        delay 0.28
                        return "removed"
                    end if
                    if desired is "reset" then
                        set actionName to "Clear This Match"
                    else if desired is "scan" then
                        set actionName to "Scan Frames"
                    else if desired is "save" then
                        set actionName to "Save reference only"
                    else if desired is "recall" then
                        set actionName to "Recall Hero"
                    else if desired is "live" then
                        set actionName to "Live Match"
                    else
                        return "invalid"
                    end if
                    if (enabled of button actionName of targetGroup) is false then return "blocked"
                    if not frontmost then return "focus"
                    click button actionName of targetGroup
                    delay 0.22
                    return value of text field 1 of targetGroup
                end if
                if desired is not "select" or (count of controls) > 1 or idx is steps then return "missing"
                set nextItem to menu item "Next Node" of menu 1 of menu item "Nodes" of menu "Color" of menu bar 1
                if (enabled of nextItem) is false then return "blocked"
                click nextItem
                delay 0.16
            end repeat
        end tell
    end timeout
    return "missing"
end run
]]
local function shellArg(s)
    return "'"..s:gsub("'", "'\\''").."'"
end
-- The inspector can display Clip, Group or Timeline tools. Refuse to
-- automate when the same named effect could belong to another graph.
local function noOtherMatch(g)
    requireThat(g and type(g:GetNumNodes())=="number","Check the Color page graphs.")
    for n=1,g:GetNumNodes() do
        local tools=g:GetToolsInNode(n)
        requireThat(type(tools)=="table","Cannot identify the Clip effect.")
        for _,v in hostEntries(tools) do
            requireThat(v~="OFX: HeroMatch","Use HeroMatch on Clip nodes only.")
        end
    end
end
local function dispatchClip(plan,uid,tc,version)
    local t=sameClock(plan)
    local x=t:GetCurrentVideoItem()
    requireThat(x and id(x)==uid and t:GetCurrentTimecode()==tc and localGrade(x)==version
        and safeTrack(t,track(x)) and x:GetClipEnabled(),"Shot, frame or version changed. Stopped.")
    noOtherMatch(t:GetNodeGraph())
    local grp=x:GetColorGroup()
    if grp then
        noOtherMatch(grp:GetPreClipNodeGraph())
        noOtherMatch(grp:GetPostClipNodeGraph())
    end
    local slot=uid==plan.hid and (plan.heroNode or 1) or plan.node
    local g,err=fixedGraph(x,slot)
    requireThat(g,err)
    return g:GetNumNodes()
end
local function fixedAction(plan,command,uid,tc,version)
    local pr,tl=context()
    requireThat(id(pr)==plan.pid and id(tl)==plan.tid,"Return to the pinned timeline.")
    local name=pr:GetName()
    requireThat(type(name)=="string" and name~="" and not name:find("%c"),"Check project name.")
    local allowed={select=true,recall=true,live=true,sampling=true,scan=true,save=true,reset=true,remove=true}
    requireThat(allowed[command],"Unknown node action.")
    local n=dispatchClip(plan,uid,tc,version)
    local steps=command=="select" and n+1 or 1
    local cmd="/usr/bin/osascript -e "..shellArg(automation).." "..command.." "..shellArg("@"..name).." "..tostring(steps).." 2>&1"
    local current=sameClock(plan)
    local item=current:GetCurrentVideoItem()
    requireThat(item and id(item)==uid and current:GetCurrentTimecode()==tc and localGrade(item)==version,
        "Shot, frame or version changed. Stopped.")
    local f=io.popen(cmd,"r")
    if not f then return nil,"Fixed node needs macOS Automation." end
    local s=f:read("*a") or ""
    f:close();s=s:gsub("%s+$","")
    if command=="sampling" then
        if s=="5 frames" then return 5 end
        if s=="3 frames" then return 3 end
        if s=="Single frame" then return 1 end
    end
    if command=="scan" and s:match("^Scan [35] |") then return true end
    if command=="save" and s:match("^Hero saved |") then return s end
    if command=="reset" and s=="Ready | Add Hero Shot" then return true end
    if command=="remove" and s=="removed" then return true end
    if command=="select" and s=="found" then return true end
    if command=="recall" and s=="Live | hero recalled" then return true end
    if command=="live" and (s=="Live | adapts each frame" or s=="Live | Bradford") then return true end
    if s=="focus" then return nil,"Keep the Color page in front." end
    if s=="missing" or s=="blocked" then return nil,"Open Effects settings on the Clip node." end
    if s:find("-1712",1,true) or s:find("timed out",1,true) then
        return nil,"macOS timed out. Check the System Events prompt before retrying."
    end
    if s:find("-1743",1,true) or s:find("-25211",1,true) or s:find("not allowed") or s:find("not authorized") or s:find("assistive access") then
        return nil,"Check macOS Automation and Accessibility for Resolve."
    end
    if s:find("execution error") then return nil,"Keep the Clip graph and Effects settings open." end
    if command=="recall" then return nil,"No Live reference. Click Capture hero." end
    if command=="save" and s:match("^Unchanged |") then return nil,s:sub(13,95) end
    return nil,"Could not verify the HeroMatch action."
end
-- Capture is a deliberate repair action. Recall alone must never overwrite
-- a pinned reference or silently drop frames from a multi-frame selection.
local function captureHero(plan)
    local tc=plan.tc
    local function parked()
        local t=sameClock(plan)
        local x=t:GetCurrentVideoItem()
        requireThat(x and t:GetCurrentTimecode()==tc and sameHero(plan,x,t)
            and graph(x,true,plan.heroNode),"Hero moved. Return to the pinned shot.")
        plan.h=x
    end
    local function go()
        local t=sameClock(plan)
        requireThat(sourceOK(plan),"Check the pinned hero and node.")
        if t:GetCurrentTimecode()~=tc then
            requireThat(t:SetCurrentTimecode(tc),"Cannot seek to the hero.")
        end
        bmd.wait(.45)
        parked()
        requireThat(fixedAction(plan,"select",plan.hid,tc,plan.version))
        parked()
    end
    go()
    local count,reason=fixedAction(plan,"sampling",plan.hid,tc,plan.version)
    requireThat(count,reason)
    if count>1 then
        local radius=(count-1)/2
        local a,b=math.ceil(plan.heroIn),math.ceil(plan.heroOut)
        requireThat(b-a>=count,"Shot too short. Use fewer frames.")
        local function label(f)return timecode(f,plan.rate,plan.drop)end
        local center
        for i=0,radius-1 do
            if tc==label(a+i) then center=a+radius end
            if tc==label(b-1-i) then center=b-1-radius end
        end
        if center then
            local index=layout(sameClock(plan),false)
            for f=center-radius,center+radius do
                requireThat(visibleSample(index,plan.track,f,f+1),"Hero scan covered. Choose a clear frame.")
            end
            tc=label(center)
            go()
        end
        parked()
        requireThat(fixedAction(plan,"scan",plan.hid,tc,plan.version))
        bmd.wait(count==5 and 2.25 or 1.65)
        parked()
    end
    requireThat(fixedAction(plan,"sampling",plan.hid,tc,plan.version)==count,"Sampling changed. Capture again.")
    parked()
    local saved,why=fixedAction(plan,"save",plan.hid,tc,plan.version)
    requireThat(saved,why)
    -- The OFX enforces Require all frames. Report the actual accepted
    -- sample count when partial scans are explicitly allowed.
    local used=count==1 and 1 or tonumber(saved:match("(%d+)/"..count.." fr"))
    requireThat(used and used>=math.min(2,count) and used<=count,"Check the saved hero scan.")
    parked()
    requireThat(fixedAction(plan,"live",plan.hid,tc,plan.version))
    parked()
    plan.tc=tc
    return used
end

local function atSlot(plan,row,version)
    local t=sameClock(plan)
    local x=t:GetCurrentVideoItem()
    requireThat(id(x)==row.id and t:GetCurrentTimecode()==row.tc and sourceOK(plan)
        and unchanged(row,x) and eligible(plan,x) and localGrade(x)==version
        and treeKey(x,plan.node)==row.tree,"Node, clip or grade changed.")
    return x
end
local function apply(plan,row,visibility)
    local tl=sameClock(plan)
    requireThat(sourceOK(plan),"Hero changed. Stopped.")
    local x=row.x
    local available,why=eligible(plan,x)
    if not available then return false,why end
    if not unchanged(row) or localGrade(x)~=row.prior then return false,"Changed" end
    if not visibleSample(visibility,row.track,row.frame,row.frame+1) then return false,"Sample covered" end
    if not tl:SetCurrentTimecode(row.tc) then return false,"Seek failed" end
    bmd.wait(.10)
    tl=sameClock(plan)
    if id(tl:GetCurrentVideoItem())~=row.id or tl:GetCurrentTimecode()~=row.tc then
        bmd.wait(.25);tl=sameClock(plan)
    end
    x=tl:GetCurrentVideoItem()
    if id(x)~=row.id then return false,"Hidden by another shot" end
    if tl:GetCurrentTimecode()~=row.tc then return false,"Wrong sample frame" end
    if not unchanged(row,x) or not eligible(plan,x) or not sourceOK(plan) or localGrade(x)~=row.prior then return false,"Changed" end
    if plan.node then
        if treeKey(x,plan.node)~=row.tree then return false,"Tree changed" end
        requireThat(fixedAction(plan,"select",row.id,row.tc,row.prior))
        x=atSlot(plan,row,row.prior)
    end
    row.new=newVersion(x,row.prior)
    if not row.new then return false,"Check versions" end
    local before=sameClock(plan)
    x=before:GetCurrentVideoItem()
    if id(x)~=row.id or before:GetCurrentTimecode()~=row.tc or
        not unchanged(row,x) or localGrade(x)~=row.prior or not sourceOK(plan) or not eligible(plan,x) then
        return false,"Changed before version"
    end
    if newVersion(x,row.prior)~=row.new then return false,"Check versions" end
    row.x=x
    -- The host can activate a version before AddVersion returns or raises.
    -- Log the intent first. Only a confirmed rollback removes it on failure.
    local index=#plan.recovery+1
    plan.recovery[index]=row
    local ok,msg=pcall(function()
        requireThat(x:AddVersion(row.new,0),"Could not create a protected local version.")
        local current=sameClock(plan)
        x=current:GetCurrentVideoItem()
        requireThat(id(x)==row.id and sourceOK(plan) and unchanged(row,x) and eligible(plan,x) and
            localGrade(x)==row.new and versionsPresent(x,row) and current:GetCurrentTimecode()==row.tc,
            "Clip, version or group changed before copying. Refresh the hero.")
        if plan.node then
            -- New local versions inherit the target tree. Reacquire the
            -- selected effect after the version change and check the target
            -- again before pressing its own Live Match button.
            requireThat(fixedAction(plan,"select",row.id,row.tc,row.new))
            atSlot(plan,row,row.new)
            requireThat(fixedAction(plan,"live",row.id,row.tc,row.new))
            atSlot(plan,row,row.new)
        else
            requireThat(plan.h:CopyGrades({x}),"Resolve declined to copy the node.")
        end
        current=sameClock(plan)
        x=current:GetCurrentVideoItem()
        requireThat(id(x)==row.id and current:GetCurrentTimecode()==row.tc and sourceOK(plan) and
            unchanged(row,x) and inScope(plan,x) and safeTrack(current,row.track) and
            x:GetClipEnabled() and localGrade(x)==row.new and versionsPresent(x,row) and graph(x,true,plan.node),
            "Could not verify the independent OFX node.")
        row.x=x
        if not plan.node then row.liveTree=treeKey(x,1) end
    end)
    if not ok then
        local checked,restored=pcall(restoreRow,plan,row)
        if checked and restored then
            plan.recovery[index]=nil
        else
            error("Review "..row.name.." and restore "..row.prior.." when safe.",0)
        end
        error(msg,0)
    end
    plan.done[#plan.done+1]=row
    return true,"Live node"
end
local function run(plan,allowTrack,progress,stop)
    local tl=sameClock(plan)
    if plan.pinned then
        requireThat(sourceOK(plan),"Hero or timeline settings changed. Add Hero Shot again.")
        if id(tl:GetCurrentVideoItem())~=plan.hid or tl:GetCurrentTimecode()~=plan.tc then
            requireThat(tl:SetCurrentTimecode(plan.tc),"Cannot return to the hero.")
            bmd.wait(.12)
            tl=same(plan)
            requireThat(tl:GetCurrentTimecode()==plan.tc,"Check the pinned hero frame.")
        end
    end
    local hero=tl:GetCurrentVideoItem()
    requireThat(hero and sameHero(plan,hero,tl) and graph(hero,true,plan.heroNode),"Check the hero and source media, recapture if changed, then refresh.")
    plan.h=hero
    requireThat(plan.group~="" or allowTrack,"Group the hero or explicitly allow ungrouped clips on this track.")
    requireThat(selected(plan)>0,"Include at least one ready clip.")
    if plan.node then
        requireThat(fixedAction(plan,"select",plan.hid,plan.tc,plan.version))
        local t=sameClock(plan)
        requireThat(t:GetCurrentTimecode()==plan.tc and sameHero(plan,t:GetCurrentVideoItem(),t)
            and sourceOK(plan),"Return to the hero.")
        requireThat(fixedAction(plan,"recall",plan.hid,plan.tc,plan.version))
        requireThat(sameClock(plan):GetCurrentTimecode()==plan.tc and sourceOK(plan),"Hero changed.")
    end
    local index=layout(tl,false)
    same(plan)
    plan.done={};plan.recovery={}
    local count,completed=selected(plan),0
    local ok,msg=pcall(function()
        for _,row in ipairs(plan.list) do
            if stop() then break end
            if not row.omit then
                row.state="Matching"
                progress(completed,row,count)
                if stop() then row.state="Not run";break end
                local worked,success,why=pcall(apply,plan,row,index)
                if not worked then
                    row.state="Review";row.reason=tostring(success)
                    error(success,0)
                end
                if not success then plan.skip=plan.skip+1 end
                row.state=success and "Live" or "Skipped"
                row.reason=success and row.new or why
                completed=completed+1
                progress(completed,row,count)
            end
        end
    end)
    for _,r in ipairs(plan.list) do
        if r.state=="Ready" or r.state=="Matching" then r.state=r.omit and "Excluded" or "Not run" end
    end
    local safe,why=pcall(function()
        local cur=sameClock(plan)
        requireThat(cur:SetCurrentTimecode(plan.tc),"Select the hero to return to your reference.")
        if #plan.done>0 then
            cur=sameClock(plan)
            if id(cur:GetCurrentVideoItem())~=plan.hid or cur:GetCurrentTimecode()~=plan.tc then
                bmd.wait(.25);cur=sameClock(plan)
            end
            local h=cur:GetCurrentVideoItem()
            requireThat(h and cur:GetCurrentTimecode()==plan.tc and sameHero(plan,h,cur) and graph(h,true,plan.heroNode),
                "Check the hero. Bypass its Live node manually.")
            local graphNow=h:GetNodeGraph()
            sameClock(plan)
            requireThat(graphNow:SetNodeEnabled(plan.heroNode or 1,false),"Check the hero. Bypass its Live node manually.")
            local current=sameClock(plan):GetCurrentVideoItem()
            requireThat(id(current)==plan.hid and current:GetNodeGraph():GetNodeEnabled(plan.heroNode or 1)==false,"Check hero bypass.")
            plan.h=current;plan.heroBypassed=true
        end
    end)
    requireThat(safe,why)
    requireThat(ok,msg)
end
local function undo(plan,progress,stop)
    sameClock(plan)
    local todo,cache={},{}
    for _,r in ipairs(plan.recovery) do
        if r.state~="Restored" then todo[#todo+1]=r end
    end
    local attempted,restored=0,0
    local ok,reason=pcall(function()
        for i,r in ipairs(todo) do
            if progress then progress(i-1,r,#todo) end
            if stop and stop() then break end
            sameClock(plan)
            attempted=i
            -- One unavailable version should not block independent rows.
            pcall(restoreRow,plan,r,cache)
        end
    end)
    -- Resolve can invalidate several wrappers during LoadVersionByName.
    -- Only count the originals observed through a new post-write snapshot.
    local fresh={}
    for i=1,attempted do
        local r=todo[i]
        local valid,active=pcall(originalActive,plan,r,fresh)
        if valid and active then
            restored=restored+1;r.state="Restored";r.reason=r.prior
        else
            r.state="Review";r.reason="Check source, version or lock"
        end
    end
    if not ok then return restored,#todo-restored,tostring(reason),attempted end
    return restored,#todo-restored,nil,attempted
end

-- Clear is a second, reversible pass. Never delete a version, reset a
-- grade, or remove effects by index. Keep the active version as the backup.
local function cleanCheck(p,r,version,atPlayhead,stage)
    local t=sameClock(p)
    local x=recoveryItem(p,r,{})
    requireThat(x and localGrade(x)==version,"Clip or version changed. Refresh before clearing.")
    if atPlayhead then
        requireThat(t:GetCurrentTimecode()==r.tc and id(t:GetCurrentVideoItem())==r.id,"Playhead moved. Stopped.")
        x=t:GetCurrentVideoItem()
    end
    local g=x:GetNodeGraph()
    requireThat(g and g:GetNumNodes()>=r.slot,"Missing node.")
    local disabled=g:GetNodeEnabled(r.slot)==false
    requireThat((stage=="prior" and disabled==r.bypass) or
        (stage=="copy" and r.bypass) or (stage~="prior" and not disabled),"Check node bypass.")
    local removed=stage=="removed"
    if removed then
        for _ in hostEntries(g:GetToolsInNode(r.slot)) do error("Check the cleared node.",0) end
    else
        local found,err=findSlot(g,r.bypass)
        requireThat(found==r.slot,err or "HeroMatch moved.")
    end
    requireThat(treeKey(x,r.slot,true,removed)==r.expected,"Tree changed. Clear stopped.")
    return x
end
local function cleanupPlan(plan,mode)
    requireThat(mode=="remove" or mode=="reset","Choose how to clear.")
    local t=sameClock(plan)
    local p={list={},recovery={},done={},skip=0,clean=mode}
    for _,k in ipairs({"pid","tid","node","heroNode","space","heroName","hid","track","group","tc","rate","drop","whole"})do
        p[k]=plan[k]
    end
    p.node=p.node or 1
    p.tl=t;p.rows=p.list
    local function add(r)
        local x=cleanCheck(p,r,r.prior,false,"prior")
        requireThat(newVersion(x,r.prior,"HeroMatch clean"),"Check local grade versions.")
        r.state="Ready";p.list[#p.list+1]=r
    end
    local applied=plan.recovery~=nil
    if applied then
        requireThat(#plan.recovery==#plan.done,"Restore unfinished versions before clearing.")
    end
    if applied or plan.node then
        for _,r in ipairs(applied and plan.done or plan.list) do
            if not r.omit and (not applied or r.state=="Live") then
                local copy={prior=applied and r.new or r.prior,slot=p.node,bypass=false,
                    expected=r.tree or r.liveTree}
                for _,k in ipairs({"id","at","finish","track","group","source","name","tc"})do copy[k]=r[k] end
                add(copy)
            end
        end
    end
    add({id=p.hid,at=plan.heroIn,finish=plan.heroOut,track=p.track,group=p.group,source=plan.heroSource,
        name=plan.heroName,tc=p.tc,prior=plan.version,slot=p.heroNode or 1,bypass=plan.heroBypassed==true,expected=plan.heroTree})
    return p
end
local function cleanup(p,progress,stop)
    requireThat(#p.recovery==0,"Clear already started.")
    -- Reject changed selections before the first write, then check each
    -- active version again after every seek, selection and OFX operation.
    for _,r in ipairs(p.list) do cleanCheck(p,r,r.prior,false,"prior") end
    for i,r in ipairs(p.list) do
        progress(i-1,r,#p.list)
        if stop() then break end
        local t=sameClock(p)
        requireThat(t:SetCurrentTimecode(r.tc),"Cannot seek to shot.")
        bmd.wait(.3)
        local x=cleanCheck(p,r,r.prior,true,"prior")
        r.new=newVersion(x,r.prior,"HeroMatch clean")
        requireThat(r.new,"Check local versions.")
        local index=#p.recovery+1
        p.recovery[index]=r
        local ok,msg=pcall(function()
            requireThat(x:AddVersion(r.new,0),"Could not save a clean copy.")
            bmd.wait(.18)
            x=cleanCheck(p,r,r.new,true,"copy")
            requireThat(versionsPresent(x,r),"Check the new version.")
            if r.bypass and not x:GetNodeGraph():GetNodeEnabled(r.slot) then
                requireThat(x:GetNodeGraph():SetNodeEnabled(r.slot,true),"Cannot enable the copied hero node.")
                bmd.wait(.18)
            end
            cleanCheck(p,r,r.new,true)
            requireThat(fixedAction(p,"select",r.id,r.tc,r.new))
            cleanCheck(p,r,r.new,true)
            requireThat(fixedAction(p,"reset",r.id,r.tc,r.new))
            cleanCheck(p,r,r.new,true)
            if p.clean=="remove" then
                requireThat(fixedAction(p,"remove",r.id,r.tc,r.new))
                cleanCheck(p,r,r.new,true,"removed")
            end
        end)
        if not ok then
            r.state="Review";r.reason="Check version"
            local checked,restored=pcall(restoreRow,p,r)
            if checked and restored then
                p.recovery[index]=nil;r.state="Restored";r.reason=r.prior
            end
            error(msg,0)
        end
        r.state=p.clean=="remove" and "Removed" or "Reset";r.reason=r.new
        p.done[#p.done+1]=r
    end
end

local ui=fu.UIManager
local disp=bmd.UIDispatcher(ui)
local old=ui:FindWindow("HeroMatchLive06")
-- Resolve can keep a closing window in the registry for one event cycle.
if old and not old.Visible then
    bmd.wait(.25)
    old=ui:FindWindow("HeroMatchLive06")
end
if old and old.Visible then
    old:Raise()
    local controls=old:GetItems()
    -- An explicit Add Hero Shot re-pins the reference, even with an old
    -- queue or recoverable pass. Refresh never clears session history.
    if controls.Refresh.Enabled then
        controls.Refresh:Click()
    end
    return
end
-- Resolve owns this window. Keep native focus and checkbox indicators, and
-- provide every state in words even on hosts without per-cell color support.
local muted="color:#c8cacf;font-size:13px;"
local caption="color:#edece9;font-weight:600;font-size:13px;padding:3px 0;"
local warning="color:#ffbf91;background:#362720;padding:6px;border-left:2px solid #e99963;"
local selectedStyle="color:#f0d5b1;background:#2c2925;padding:6px 9px;border-left:2px solid #a48761;"
local visitedStyle="color:#fbdbac;background:#382e20;padding:6px 9px;border-left:2px solid #e8b977;font-weight:600;"
local sourceStyle="background:#242426;color:#f5f2ec;padding:5px 8px;font-weight:600;border-left:2px solid #e6b571;"
local scopeStyle="background:#242426;color:#dcdddf;padding:5px 8px;font-weight:600;border-left:2px solid #55565b;"
local secondary=[[
QPushButton {background:#343538;color:#e0e0e1;border:1px solid #48494d;border-radius:4px;padding:5px 9px;}
QPushButton:hover {background:#414246;}
QPushButton:focus {border-color:#e6b571;}
QPushButton:pressed {background:#292a2c;}
QPushButton:disabled {background:#2a2a2c;color:#97999f;border-color:#343538;}
]]
local primary=[[
QPushButton {background:#e8b977;color:#21180c;border:1px solid #e8b977;border-radius:4px;padding:8px 12px;font-weight:600;}
QPushButton:hover {background:#f2ca90;}
QPushButton:focus {border-color:#fff2d5;}
QPushButton:pressed {background:#d6a15d;}
QPushButton:disabled {background:#353536;color:#b2b3b6;border-color:#464649;}
]]
local treeStyle=[[
QTreeWidget {font-size:13px;background:#1a1a1c;alternate-background-color:#202022;color:#e2e2e3;border:1px solid #414145;border-radius:3px;}
QTreeWidget::item {padding:6px 3px;}
QTreeWidget::item:hover {background:#323235;}
QTreeWidget::item:selected {background:#51412d;color:#fff8ed;border-bottom:1px solid #9e7b51;}
QHeaderView::section {background:#303033;color:#c5c6ca;padding:6px 3px;border:0;border-bottom:1px solid #434347;}
]]
-- Reserve the space for text before the flexible shot list is laid out.
-- Errors get a separate full-width row. Keep instructions opt-in.
local function label(id,txt,css,weight)
    local wrap=id=="Message" or id=="Guide"
    local height=id=="Guide" and 76 or id=="Message" and 26 or 34
    return ui:Label{ID=id,Text=txt,TextFormat="PlainText",StyleSheet=css or "",
        Weight=weight or 0,WordWrap=wrap,MinimumSize={0,height}}
end
local buttonWidth={Help=108,Refresh=94,AddShots=132,Select=128,Toggle=122,Choose=132,
    Reset=152,Remove=176,Capture=132,Clear=90,Unvisited=144,Pick=116,Restore=166,Run=172,KeepOpen=120,ConfirmClose=126}
local function button(id,text,weight,tip,enabled,css)
    return ui:Button{ID=id,Text=text,ToolTip=tip,Weight=weight,MinimumSize={buttonWidth[id] or 96,34},
        Enabled=enabled~=false,StyleSheet=css or secondary}
end
local win=disp:AddWindow({ID="HeroMatchLive06",WindowTitle="HeroMatch Live   •   0.8.0",Geometry={320,140,820,520},
    WindowFlags={Window=true,WindowStaysOnTopHint=true,WindowCloseButtonHint=true}},
    ui:VGroup{Spacing=5,
        ui:HGroup{Weight=0,Spacing=6,
            label("Brand","HeroMatch","font-size:19px;font-weight:600;color:#f4f2ee;",1.65),
            label("Space","ACEScct   /   AP1","font-size:13px;color:#d5c4ac;",3.25),
            button("Capture","Capture hero",1.4,"Replace this hero reference. At a cut, move just inside the shot to fit all samples.",false),
            button("Help","Guide",1,"Show the steps to match shots."),
            button("Refresh","Refresh",1.15,"Reset the selection from the active HeroMatch node. To capture a new frame, press Add Hero Shot on the node.")},
        label("Guide","","color:#dedcd9;background:#242426;padding:5px 8px;border-left:2px solid #77777a;"),
        ui:HGroup{Weight=0,Spacing=6,
            label("Source","Hero    —",sourceStyle,2.4),label("Scope","Group    —",scopeStyle,1.6)},
        ui:HGroup{ID="Setup",Weight=0,Spacing=8,
            label("NodeLabel","Target node",caption,.72),
            ui:ComboBox{ID="Node",Weight=1.75,MinimumSize={182,32},
                ToolTip="Fixed node uses HeroMatch already on this Clip node. Other nodes stay in place."},
            ui:CheckBox{ID="Whole",Text="Whole timeline",Weight=1.22,Checked=false,MinimumSize={158,32},
                ToolTip="Include other groups and ungrouped shots on all video tracks when you press Add Shots."},
            button("AddShots","Add Shots",1.22,"Queue eligible shots in this scope. Existing exclusions stay in place.",false,primary)},
        ui:HGroup{Weight=0,Spacing=6,label("Summary","Checking clips…",caption,4.2),
            button("Select","Exclude all",1,"Change all eligible shots in this list."),
            button("Toggle","Exclude shot",1.14,"Change only the selected row.")},
        ui:Tree{ID="Shots",ColumnCount=6,HeaderHidden=false,RootIsDecorated=false,SortingEnabled=false,
            Weight=1,MinimumSize={748,140},AlternatingRowColors=true,StyleSheet=treeStyle,
            Events={ItemClicked=true,ItemDoubleClicked=true,CurrentItemChanged=true}},
        ui:HGroup{Weight=0,Spacing=6,label("Hint","",muted,4.2),
            button("Choose","Choose by #",1.18,"Show the optional shot-number picker."),
            button("Unvisited","Next unvisited",1.14,"Jump to the next copy you have not visited.",false)},
        ui:HGroup{Weight=0,Spacing=6,
            ui:LineEdit{ID="Numbers",Text="",PlaceholderText="1, 4-8, 12",Weight=1.8,
                ToolTip="Use row numbers from the # column. Overlaps count once. Protected rows stay unchanged."},
            button("Include","Include",.9,"Add these numbers to your selection."),
            button("Pick","Select only",1.1,"Replace your selection with these numbers.")},
        ui:HGroup{Weight=0,Spacing=8,
            label("CloseWarning","Closing clears Restore history.",warning,3.4),
            button("KeepOpen","Keep open",1.25,"Continue reviewing with Restore history available.",false,primary),
            button("ConfirmClose","Close panel",1.25,"Close and clear Restore history for all passes.",false)},
        ui:HGroup{Weight=0,Spacing=6,
            label("ClearText","",warning,3.1),
            button("NeverMind","Cancel",.85,"Keep the current versions."),
            button("Reset","Reset matches",1.4,"Keep HeroMatch on clean versions and clear the stored references.",false),
            button("Remove","Remove HeroMatch",1.7,"Remove only HeroMatch on new local versions. Leave other nodes in place.",false)},
        label("Message","",muted),
        ui:HGroup{Weight=0,Spacing=8,
            ui:CheckBox{ID="Live",Text="Hero Status shows Live",Weight=2.1,Checked=false,
                MinimumSize={200,32},StyleSheet="color:#f0efed;padding:2px 0;",
                ToolTip="Check the hero’s OFX Status before matching."},
            button("Clear","Clear",.9,"Reset matches or remove HeroMatch on new local versions.",false),
            button("Restore","Restore versions",1.6,"Reselect the original local versions. The new versions stay available.",false),
            button("Stop","Stop",1,"Stop before the next shot. Completed versions stay available.",false),
            button("Run","Match shots",1.65,"Apply a new local HeroMatch version to each selected shot.",false,primary)}
    })
local w=win:GetItems()
local plan,focus,last,visiting,reviewAnchor,reviewPass
local browsing,numberPicker=false,false
local history={} -- keep earlier recoverable passes until explicitly restored
local phase,showHelp,cancel,closing="idle",false,false,false
local function busy() return phase=="running" or phase=="restoring" or phase=="capturing" or phase=="clearing" end
local function plural(n,s) return n.." "..s..(n==1 and "" or "s") end
-- The Restore stack only exists in this dispatcher. Bind confirmation to
-- the pending pass without replacing the review position or recovery note.
local closePass,exiting,clearing
local function cancelClear()
    clearing=nil
    for _,item in ipairs({w.ClearText,w.Reset,w.Remove,w.NeverMind}) do item.Visible=false;item.Enabled=false end
end
local function closePrompt(pass)
    cancelClear()
    closePass=pass
    local show=pass~=nil
    w.CloseWarning.Visible=show
    w.KeepOpen.Visible=show;w.KeepOpen.Enabled=show
    w.ConfirmClose.Visible=show;w.ConfirmClose.Enabled=show
end
closePrompt(nil)
local function dismissClose()
    if clearing then cancelClear() end
    if closePass then closePrompt(nil) end
end
local function exitPanel()
    if exiting then return end
    exiting=true
    dismissClose()
    win:Hide();disp:ExitLoop()
end
-- Clip only optional display text. Keep the full name in the tooltip.
-- Lua 5.1 string lengths are bytes, so back up over UTF-8 continuation bytes.
local function brief(control,text,limit,tip)
    local full=tostring(text or "")
    local line=full:gsub("[\r\n\t]+"," ")
    if #line>limit then
        local n=limit
        while n>0 and line:byte(n+1)>=128 and line:byte(n+1)<192 do n=n-1 end
        line=line:sub(1,n).."…"
    end
    control.Text=line
    control.ToolTip=tip or full
end
local function hint(text,tip,bad)
    local wrap=bad and #text>58 or false
    w.Hint.WordWrap=wrap
    w.Hint.MinimumSize={0,wrap and 52 or 34}
    if bad then
        w.Hint.Text=text
        w.Hint.ToolTip=tip or text
    else
        brief(w.Hint,text,60,tip)
    end
    w.Hint.Visible=text~=""
end
local function note(str,bad,tip)
    dismissClose()
    w.Message.StyleSheet=bad and warning or muted
    w.Message.Text=str
    w.Message.ToolTip=tip or str
    w.Message.Visible=str~=""
    -- Reserve two lines for a warning rather than truncating the reason.
    w.Message.MinimumSize={0,bad and 50 or 26}
end
local function guide()
    w.Guide.Visible=showHelp
    w.Help.Text=showHelp and "Hide guide" or "Guide"
    if browsing then
        local first=reviewPass and "Next unvisited skips shots you’ve checked." or "Double-click a Copied row to visit it."
        w.Guide.Text="1   "..first.."\n"..
            "2   For 3 or 5 frames, use Scan Frames and wait for return.\n"..
            "3   Check Match, then Freeze Live Match to lock."
        return
    end
    if plan and plan.node then
        w.Guide.Text="1   Put HeroMatch on the same dedicated node in your template.\n"..
            "2   Pick the node number. Click Add Shots.\n"..
            "3   Confirm Live and match. Keep Effects open and Resolve in front."
        return
    end
    w.Guide.Text="1   Pause on the reference and click Add Hero Shot.\n"..
        "2   Click Add Shots. Choose Whole timeline for all groups.\n"..
        "3   Confirm Live on the hero, then click Match."
end
local tint={
    Ready={R=.89,G=.89,B=.90,A=1},
    Matching={R=.97,G=.76,B=.47,A=1},
    Live={R=.63,G=.86,B=.73,A=1},
    Restored={R=.72,G=.81,B=.90,A=1},
    Review={R=1,G=.64,B=.49,A=1},
    Skipped={R=.93,G=.75,B=.52,A=1}
}
local inactive={R=.68,G=.69,B=.72,A=1}
local function decorate(item,state,row)
    item.TextColor[4]=tint[state] or inactive
    item.ToolTip[1]=item.Text[1]
    item.ToolTip[4]=state=="Live" and "Use Check Match to read the OFX Status. A copy can be Live, Locked or bypassed." or state
    item.ToolTip[5]=state=="Live" and (item.Text[5].." · "..row.new) or
        (row.adjusted and state=="Ready" and "A nearby visible frame leaves room for as many neighbors as possible." or item.Text[5])
end
local function paint(row)
    local item=row.widget
    if not item then return end
    item.Text[4]=row.state=="Live" and "Copied" or row.state
    item.Text[5]=row.state=="Live" and (row.visited and "Visited" or "To review") or row.reason or row.hold or (row.omit and "Your choice" or
        (row.state=="Not run" and "No change" or row.adjusted and "Visible sample" or "New version"))
    -- An optional visual detail must never interrupt a grade write or restore.
    pcall(decorate,item,row.state,row)
end
local generation=0
local function fill()
    generation=generation+1
    focus=nil;reviewAnchor=nil;reviewPass=nil
    w.Hint.StyleSheet=muted
    w.Shots:Clear()
    local header=w.Shots:NewItem()
    for i,s in ipairs({"#","Shot","Track","Sample","Status","Details"}) do header.Text[i-1]=s end
    w.Shots:SetHeaderItem(header)
    for i,n in ipairs({56,218,62,112,106,170})do w.Shots.ColumnWidth[i-1]=n end
    if not plan then return end
    for i,row in ipairs(plan.rows) do
        local item=w.Shots:NewItem()
        -- Explicit row number disambiguates repeated names and overlapping cuts.
        item.Text[0]=string.format("%03d",i)
        item.Text[1]=row.name
        item.Text[2]=row.track and ("V"..row.track) or "—"
        item.Text[3]=row.tc
        row.widget=item
        row.token="List "..generation.." · Shot "..i
        pcall(function()item.ToolTip[0]=row.token end)
        paint(row)
        w.Shots:AddTopLevelItem(item)
    end
end
local function pending()
    local n=0
    if last then for _,r in ipairs(last.recovery) do if r.state~="Restored" then n=n+1 end end end
    return n
end
-- Only completed copies can be visited. The recovery list may also contain
-- interrupted writes, and is left untouched by navigation.
local function liveRows()
    local rows={}
    if phase=="review" and plan and plan==last then
        for _,r in ipairs(plan.done or {}) do
            if r.state=="Live" then rows[#rows+1]=r end
        end
    end
    return rows
end
local function indexOf(rows,row)
    for i,x in ipairs(rows) do if x==row then return i end end
end
local function neighbor(i,step,n)
    if not i then return step>0 and 1 or n end
    return (i-1+step)%n+1
end
-- Search once around the list. A blocked shot stays available for a later
-- retry. Each click invokes at most one guarded seek, even when it fails.
local function nextUnvisited(rows,anchor)
    if not reviewPass then return end
    for offset=1,#rows do
        local j=((anchor or 0)+offset-1)%#rows+1
        if not reviewPass.visited[rows[j]] then return j end
    end
end
local function reviewTips(rows)
    local i=indexOf(rows,focus) or indexOf(rows,reviewAnchor)
    local function tip(j)
        local r=rows[j]
        return "Visit "..j.." of "..#rows.."   ·   "..r.tc.."   ·   "..r.name
    end
    local j=nextUnvisited(rows,i)
    w.Unvisited.Visible=reviewPass~=nil and #rows>0
    w.Unvisited.Enabled=j~=nil
    w.Unvisited.ToolTip=j and tip(j) or (reviewPass and "All copies visited." or "")
    if #rows==0 then return end
    w.Select.ToolTip=tip(neighbor(i,-1,#rows))
    w.Toggle.ToolTip=tip(neighbor(i,1,#rows))
end
local function reviewLine(i,n,row)
    return i.." of "..n.."   ·   V"..row.track.."   ·   "..row.tc
end
local function visit(direction)
    if visiting then return end
    dismissClose()
    local rows=liveRows()
    if #rows==0 then return end
    local i=indexOf(rows,focus)
    if direction=="unvisited" then
        i=nextUnvisited(rows,i or indexOf(rows,reviewAnchor))
        if not i then return end
    elseif direction==0 then
        if not i then
            w.Hint.StyleSheet=muted
            hint("Double-click a Copied row to visit.")
            return
        end
    else
        -- Reading a protected row must not reset an in-progress review.
        i=neighbor(i or indexOf(rows,reviewAnchor),direction,#rows)
    end
    -- Advance past a failed attempt on the next press. Keep the recovery
    -- message and recorded grade states intact regardless of seek result.
    focus=rows[i];reviewAnchor=focus
    if reviewPass then reviewPass.anchor=focus end
    visiting=true
    local ok,err=pcall(seekLive,plan,focus)
    pcall(function()w.Shots.CurrentItem=focus.widget end)
    visiting=false
    -- Count verified visits only. A selection, failed jump or second look
    -- cannot advance this tally. OFX state is visible on the node itself.
    if ok and reviewPass then
        reviewPass.visited[focus]=true;focus.visited=true
        paint(focus)
        local remaining=0
        for _,row in ipairs(rows) do
            if not reviewPass.visited[row] then remaining=remaining+1 end
        end
        w.Summary.Text=reviewPass.result.."   ·   Last visit "..i.." of "..#rows.."   ·   "..
            (remaining==0 and "All visited" or remaining.." unvisited")
    end
    reviewTips(rows)
    w.Hint.StyleSheet=ok and visitedStyle or warning
    if ok then
        hint("Visited   "..i.." of "..#rows,reviewLine(i,#rows,focus).."   ·   "..focus.name)
    else
        local text="Check "..i.." of "..#rows.."   ·   "..tostring(err)
        hint(text,text.."   ·   "..focus.name,true)
    end
end
local function actions()
    dismissClose()
    local ready=phase=="ready"
    local running=busy()
    local n=plan and selected(plan) or 0
    local adding=phase=="pinned" or ready
    local picking=ready and #plan.list>0
    w.NodeLabel.Visible=adding;w.Node.Visible=adding
    w.Node.Enabled=adding
    w.AddShots.Visible=adding
    w.AddShots.Enabled=adding
    w.AddShots.StyleSheet=picking and secondary or primary
    w.Whole.Visible=adding
    w.Whole.Enabled=adding and not plan.whole
    w.Choose.Visible=picking;w.Choose.Enabled=picking
    w.Choose.Text=numberPicker and "Hide numbers" or "Choose by #"
    for _,control in ipairs({w.Numbers,w.Include,w.Pick}) do
        control.Visible=picking and numberPicker
        control.Enabled=control.Visible
    end
    w.Live.Visible=ready and n>0
    w.Live.Enabled=ready and n>0
    w.Capture.Visible=adding and plan.node~=nil
    w.Capture.Enabled=w.Capture.Visible
    w.Refresh.Visible=phase~="pinned" and not running
    w.Refresh.Enabled=not running
    w.Shots.Visible=not not (plan and #plan.rows>0)
    w.Run.Visible=picking or phase=="running"
    w.Run.Enabled=ready and n>0
    w.Run.Text=running and "Matching…" or (ready and ("Match "..plural(n,"shot")) or "Match shots")
    w.Clear.Visible=not running and plan~=nil and not plan.clean and
        (adding or (phase=="review" and plan==last and #plan.done>0))
    w.Clear.Enabled=w.Clear.Visible
    w.Restore.Enabled=not running and pending()>0
    w.Restore.Visible=last~=nil and not running
    local rows=liveRows()
    local browse=#rows>0
    if browsing~=browse then
        browsing=browse
        w.Help.ToolTip=browse and "Show how to check or lock a Live target." or "Show the steps to match shots."
        guide()
    end
    -- Keep the safe navigation action prominent. In recovery mode, guide
    -- the user directly to Restore rather than another pass.
    w.Restore.StyleSheet=(phase=="review" and not browse and last) and primary or secondary
    w.Toggle.StyleSheet=browse and primary or secondary
    w.Refresh.StyleSheet=(phase=="idle" or (phase=="review" and not last)) and primary or secondary
    if last and last~=plan then w.Restore.Text="Restore last pass" else w.Restore.Text="Restore versions" end
    w.Stop.Visible=running and phase~="capturing"
    w.Stop.Enabled=w.Stop.Visible and not cancel
    w.Select.Visible=picking or browse
    w.Toggle.Visible=picking or browse
    w.Select.Enabled=browse or (ready and #plan.list>0)
    w.Select.Text=browse and "Previous shot" or (n==0 and "Include all" or "Exclude all")
    w.Select.ToolTip="Change all eligible shots in this list."
    w.Toggle.Enabled=browse or (ready and focus~=nil and (focus.state=="Ready" or focus.state=="Excluded"))
    w.Toggle.Text=browse and "Next shot" or (focus and focus.omit and "Include shot" or "Exclude shot")
    w.Toggle.ToolTip="Change only the selected row."
    reviewTips(rows)
    if ready then
        w.Summary.Text=n.." selected     /     "..(#plan.list-n).." excluded     /     "..plan.skip.." protected"
    end
end
local function scopeText(p)
    if p.whole then return "Whole timeline" end
    return p.group~="" and ("Group    "..p.group) or ("Ungrouped    ·    V"..p.track.." only")
end
-- List actual node names alongside their 1-based graph indices. Selecting a
-- destination never relocates the hero or patches a different numbered slot.
local function slots(p)
    local g=p.h:GetNodeGraph()
    local n=g:GetNumNodes()
    p.slotCount=n
    w.Node:Clear()
    if not p.heroNode then w.Node:AddItem("Single node") end
    for i=1,n do
        local name=(g:GetNodeLabel(i) or ""):gsub("[%c]"," ")
        if #name>22 then
            local last=22
            while last>0 and name:byte(last+1)>=128 and name:byte(last+1)<192 do last=last-1 end
            name=name:sub(1,last).."…"
        end
        w.Node:AddItem(string.format("%02d   %s",i,name~="" and name or "Fixed node"))
    end
    w.Node.CurrentIndex=p.heroNode and p.heroNode-1 or 0
end
local function slotSelection(p)
    local choice=w.Node.CurrentIndex
    if type(choice)~="number" or choice<0 or choice%1~=0 then return false end
    local n=choice+(p.heroNode and 1 or 0)
    if n>p.slotCount then return false end
    if n==0 then return nil end
    return n
end
local function refresh()
    if visiting or busy() then return end
    phase="idle";plan=nil;numberPicker=false
    w.Live.Checked=false;w.Whole.Checked=false;w.Numbers.Text=""
    brief(w.Space,"Requires ACEScct",42);brief(w.Source,"Hero    —",48);brief(w.Scope,"Scope    —",32)
    w.Summary.Text="No targets loaded"
    local ok,p=pcall(inspect,true)
    if ok then
        plan=p;phase="pinned";slots(p);brief(w.Space,p.space,42)
        brief(w.Source,"Hero    "..p.heroName.."   ·   V"..p.track,48)
        brief(w.Scope,scopeText(p),32)
        w.Summary.Text="0 shots queued"
        hint(p.node and "HeroMatch must be on this node in every target." or "Click Add Shots to build your list.")
        note("")
    else
        hint("")
        note(tostring(p),true)
    end
    guide();fill();actions()
end
local selectionHint="Double-click to include or exclude."
local function queuedNote()
    note("",false,"Match creates local versions and bypasses the hero node.")
    if plan.node then
        w.Run.ToolTip=string.format("Use Live Match on node %02d only. Keep Resolve in front.",plan.node)
        return
    end
    w.Run.ToolTip="Make a new local version for each shot and bypass the hero."
end
function win.On.AddShots.Clicked()
    if visiting or (phase~="pinned" and phase~="ready") then return end
    w.Live.Checked=false
    if w.Numbers.Text:find("%S") then
        note("Apply or clear the shot numbers first.",true)
        return
    end
    local selectedSlot=slotSelection(plan)
    if selectedSlot==false then note("Choose a target node.",true);return end
    local base=plan
    if selectedSlot~=plan.node then
        base={}
        for k,v in pairs(plan)do base[k]=v end
        base.node=selectedSlot
    end
    local ok,p=pcall(extendPlan,base,w.Whole.Checked==true)
    if not ok then note(tostring(p),true);return end
    plan=p;phase="ready"
    brief(w.Scope,scopeText(p),32)
    w.Whole.Checked=p.whole==true
    w.Numbers.Text=""
    fill();actions()
    if #p.list>0 then
        hint(p.held>0 and (plural(p.held,"shot").." held. See Details.")
            or (p.restricted and "Subset kept. Double-click to include more." or selectionHint))
        queuedNote()
    else
        hint(p.whole and "" or "Try Whole timeline, then Add Shots.")
        note(p.node and string.format("Place HeroMatch alone on node %02d in the template.",p.node) or "No eligible shots. Check locks, versions and grades.",true)
    end
end
function win.On.Choose.Clicked()
    if phase~="ready" or #plan.list==0 then return end
    if numberPicker and w.Numbers.Text:find("%S") then
        note("Apply or clear the shot numbers first.",true);return
    end
    numberPicker=not numberPicker
    w.Hint.StyleSheet=muted
    hint(numberPicker and "Include adds. Select only replaces." or selectionHint)
    queuedNote();actions()
end
local function pickNumbers(include)
    if phase~="ready" or #plan.list==0 or not numberPicker then return end
    local ok,count=pcall(selectNumbers,plan,w.Numbers.Text,include)
    if not ok then note(tostring(count),true);return end
    for _,r in ipairs(plan.list) do paint(r) end
    w.Numbers.Text="";w.Live.Checked=false
    w.Hint.StyleSheet=muted
    hint(plural(count,"shot").." selected by number.")
    queuedNote();actions()
end
function win.On.Pick.Clicked()pickNumbers(false)end
function win.On.Include.Clicked()pickNumbers(true)end
local function eventRow(item)
    local i=tonumber(item.Text[0])
    local row=i and plan.rows[i]
    -- Some hosts provide a new wrapper for the same tree item. In that
    -- case compare its list generation, never its displayed number alone.
    if row and (row.widget==item or item.ToolTip[0]==row.token) then return row end
end
local function choose(item)
    if visiting or busy() or not plan or not item then return false end
    local valid,current=pcall(eventRow,item)
    if not valid or not current then return false end
    focus=current
    if focus then
        local rows=liveRows()
        local i=indexOf(rows,focus)
        if i then
            w.Hint.StyleSheet=selectedStyle
            hint("Selected   "..i.." of "..#rows.."   ·   Double-click to visit",reviewLine(i,#rows,focus).."   ·   "..focus.name)
        else
            w.Hint.StyleSheet=muted
            local detail=focus.reason or focus.hold or (focus.omit and "Excluded" or focus.adjusted and "Visible sample" or "Ready")
            hint(focus.tc.."   ·   "..detail,focus.name.."   ·   "..focus.tc.."   ·   "..detail)
        end
    end
    actions();return true
end
local function setOmit(r,v)
    w.Live.Checked=false
    r.hold=nil;r.omit=v;r.state=v and "Excluded" or "Ready";paint(r)
end
local function toggle()
    if phase~="ready" or not focus or (focus.state~="Ready" and focus.state~="Excluded") then return end
    setOmit(focus,not focus.omit)
    choose(focus.widget)
end
function win.On.Shots.ItemClicked(ev) choose(ev.item) end
function win.On.Shots.CurrentItemChanged(ev)
    -- A queued selection callback after a jump must not erase its result.
    if phase=="review" and focus and ev.current then
        local ok,row=pcall(eventRow,ev.current)
        if not ok or row==focus then return end
    end
    choose(ev.current)
end
function win.On.Shots.ItemDoubleClicked(ev)
    if visiting or not ev.item then return end
    if not choose(ev.item) then return end
    if phase=="review" then visit(0) else toggle() end
end
function win.On.Unvisited.Clicked()
    if phase=="review" and reviewPass then visit("unvisited") end
end
function win.On.Toggle.Clicked()
    if phase=="review" then visit(1) else toggle() end
end
function win.On.Select.Clicked()
    if phase=="review" then visit(-1);return end
    if phase~="ready" then return end
    local exclude=selected(plan)>0
    plan.restricted=exclude
    for _,r in ipairs(plan.list) do setOmit(r,exclude) end
    focus=nil;hint(selectionHint);actions()
end
function win.On.Help.Clicked() dismissClose();showHelp=not showHelp;guide() end
local function clearScopeReady()
    if phase=="review" or (slotSelection(plan)==plan.node and not w.Numbers.Text:find("%S")
        and (w.Whole.Checked==true)==(plan.whole==true)) then return true end
    note("Apply the shot selection before clearing.",true)
    return false
end
function win.On.Clear.Clicked()
    if visiting or busy() or not plan or plan.clean or not w.Clear.Enabled or not clearScopeReady() then return end
    local ok,p=pcall(cleanupPlan,plan,"reset")
    if not ok then note(tostring(p),true);return end
    dismissClose()
    clearing=p
    w.ClearText.Text=#p.list==1 and "Hero only   ·   New version" or "Hero + "..plural(#p.list-1,"shot").."   ·   New versions"
    for _,item in ipairs({w.ClearText,w.Reset,w.Remove,w.NeverMind}) do item.Visible=true;item.Enabled=true end
    w.Message.Visible=false
end
function win.On.NeverMind.Clicked() cancelClear();w.Message.Visible=w.Message.Text~="" end
local function confirmedClear(mode)
    if not clearing or busy() or visiting or not clearScopeReady() then return end
    local p=clearing
    cancelClear()
    p.clean=mode
    local previous,prior=plan,phase
    plan=p;phase="clearing";cancel=false;closing=false
    fill();actions()
    local ok,msg=pcall(cleanup,p,function(n,r,total)
        w.Summary.Text="Clearing   ·   "..n.." of "..total
        hint(r.tc.."   ·   "..r.name)
        note("Keep Resolve in front.")
        disp:StepLoop()
    end,function()return cancel end)
    if #p.recovery>0 then
        history[#history+1]=p;last=p
        phase="review"
        for _,r in ipairs(p.list) do paint(r) end
        local result=ok and not cancel and "Cleared" or "Stopped"
        w.Summary.Text=result.."   ·   "..#p.done.." of "..#p.list.." versions"
        hint("Restore versions brings back the previous grades.")
        if not ok then note(tostring(msg),true)
        elseif cancel then note("Stopped. Use Restore versions to undo.")
        elseif mode=="remove" then note("HeroMatch removed. Other nodes kept.")
        elseif not previous.node then note("Press Add Hero Shot. Choose fixed node 01 to reuse these effects.")
        else note("Ready. Press Add Hero Shot to start again.") end
    else
        plan=previous;phase=prior;fill();reviewPass=plan.review
        w.Summary.Text="No versions cleared"
        note(not ok and tostring(msg) or "Stopped. No changes.",true)
    end
    if closing then closing=false;win:Show() end
    cancel=false;actions();guide()
end
function win.On.Reset.Clicked() confirmedClear("reset") end
function win.On.Remove.Clicked() confirmedClear("remove") end
function win.On.Capture.Clicked()
    if visiting or not plan or not plan.node or (phase~="pinned" and phase~="ready") then return end
    local before=phase
    phase="capturing";w.Live.Checked=false;actions()
    note("Capturing the hero. Keep Resolve in front.")
    local ok,count=pcall(captureHero,plan)
    phase=before
    w.Live.Checked=ok
    actions()
    if ok then
        note("Hero captured   ·   "..plural(count,"frame").."   ·   "..plan.tc)
    else note(tostring(count),true) end
    if closing then closing=false;win:Show() end
end
function win.On.Refresh.Clicked() refresh() end
function win.On.HeroMatchLive06.Close()
    if exiting then return end
    if busy() then cancel=true;closing=true;return end
    if not last then exitPanel();return end
    -- Repeated window-close events never count as confirmation.
    win:Show()
    closePrompt(last)
end
function win.On.KeepOpen.Clicked() dismissClose() end
function win.On.ConfirmClose.Clicked()
    if busy() or visiting or not closePass or closePass~=last then return end
    exitPanel()
end
function win.On.Stop.Clicked()
    if busy() then cancel=true;w.Stop.Enabled=false;note("Stopping before the next shot…") end
end
function win.On.Run.Clicked()
    if phase~="ready" or selected(plan)==0 then return end
    if w.Whole.Checked and not plan.whole then
        note("Press Add Shots or clear Whole timeline.",true);return
    end
    if w.Numbers.Text:find("%S") then
        note("Press Select only or Include, or clear the numbers.",true);return
    end
    if slotSelection(plan)~=plan.node then note("Node changed. Press Add Shots again.",true);return end
    if not w.Live.Checked then note("Confirm the hero’s Live status before matching.",true);return end
    phase="running";cancel=false;actions()
    local p=plan
    local ok,msg=pcall(run,p,true,function(i,row,total)
        paint(row)
        w.Summary.Text=string.format("%d of %d     ·     %d%%     ·     %d copied",i,total,math.floor(100*i/total),#p.done)
        hint(row.tc.."   ·   "..row.name)
        note("Stay on the Color page.")
        disp:StepLoop()
    end,function()return cancel end)
    if not ok and not p.done and not p.recovery and not closing then
        phase="ready";w.Live.Checked=false
        actions();note(tostring(msg).." Selection kept.",true);return
    end
    if p.recovery and #p.recovery>0 then
        history[#history+1]=p
        last=p
    end
    phase="review";focus=nil;reviewAnchor=nil
    local n=p.done and #p.done or 0
    for _,r in ipairs(p.rows)do paint(r)end
    local requested=selected(p)
    local result=cancel and "Stopped" or (not ok and "Interrupted" or n==requested and "Complete" or "Partial")
    reviewPass=n>0 and {result=result,visited={}} or nil
    p.review=reviewPass
    w.Summary.Text=result.."    ·    "..n.." of "..requested.." selected shots copied"
    w.Hint.StyleSheet=n>0 and selectedStyle or muted
    hint(n>0 and "Double-click a Copied row to visit." or "No copies to review.")
    if p.recovery and #p.recovery>n then
        note("Return to this timeline and click Restore versions.",true)
    elseif not ok then note(tostring(msg),true)
    elseif n==0 then note("No versions changed. Click Refresh to try again.")
    else note("Copied   ·   Check Match shows any Live bypass.") end
    actions()
    if closing then
        closing=false
        if last then
            win:Show()
            note("Stopped. Keep this panel open to use Restore versions.",true)
        else exitPanel() end
    end
end
function win.On.Restore.Clicked()
    if visiting or busy() or not last then return end
    -- Reject changes of context before clearing the user's review position.
    local sameOK,err=pcall(sameClock,last)
    if not sameOK then note(tostring(err),true);return end
    if last~=plan then
        plan=last;phase="review";brief(w.Space,last.space,42)
        brief(w.Source,"Hero    "..last.heroName.."   ·   V"..last.track,48)
        brief(w.Scope,scopeText(last),32)
        local count=pending()
        w.Summary.Text=plural(count,"version").." to restore"
        hint("Review the previous pass.")
        fill();reviewPass=last.review;reviewAnchor=reviewPass and reviewPass.anchor
        actions();guide();note("Confirm this pass with Restore versions.",true);return
    end
    local priorSummary,priorHint,priorTip,priorWrap=w.Summary.Text,w.Hint.Text,w.Hint.ToolTip,w.Hint.WordWrap
    phase="restoring";cancel=false;closing=false;actions()
    local ok,n,left,reason,attempted=pcall(undo,last,function(i,row,total)
        w.Summary.Text=string.format("Restoring   ·   %d of %d checked",i,total)
        w.Hint.StyleSheet=muted
        hint(row.tc.."   ·   "..row.name)
        note("Stop to continue later.")
        disp:StepLoop()
    end,function()return cancel end)
    phase="review"
    if ok and attempted>0 then
        reviewAnchor=nil;focus=nil;reviewPass=nil;last.review=nil
        for _,r in ipairs(plan.recovery) do paint(r) end
        w.Summary.Text=(#plan.recovery-left).." restored    /    "..left.." to review"
        if left==0 then
            hint("The new versions remain available.")
            history[#history]=nil
            last=history[#history]
            note(last and "Restored. Use Restore last pass to review the previous changes." or
                "Original versions active. Enable the hero and recapture to repeat.")
        else
            hint("Only pending shots will be retried.")
            note(reason or (cancel and "Stopped. Click Restore versions to continue." or
                "Check locks, versions and group membership. You can retry Restore versions."),true)
        end
    else
        w.Summary.Text=priorSummary;hint(priorHint,priorTip,priorWrap)
        note(not ok and tostring(n) or reason or "Stopped. Click Restore versions to continue.",true)
    end
    if closing then closing=false;win:Show() end
    cancel=false
    actions();guide()
end
win:Show()
refresh()
disp:RunLoop()
if not exiting then win:Hide() end
