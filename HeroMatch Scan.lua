-- HeroMatch Scan. The only mutation is a guarded seek on the current timeline.
-- The OFX validates actual render times. A successful seek alone is no sample.
local function need(ok,why) if not ok then error(why,0) end return ok end
local function uid(x) return x and x:GetUniqueId() or "" end
local function optional(x,k)
    local ok,v=pcall(function()return x[k](x)end)
    if ok then return v end
end
local function clock(tl,tc)
    local rate=tonumber(tl:GetSetting("timelineFrameRate"))
    need(rate and rate>=1 and rate<=120,"Unknown timeline rate.")
    local fps=math.floor(rate+.5)
    local h,m,s,sep,f=tc:match("^(%d%d):(%d%d):(%d%d)([:;])(%d%d%d?)$")
    h,m,s,f=tonumber(h),tonumber(m),tonumber(s),tonumber(f)
    need(h and h<24 and m<60 and s<60 and f<fps,"Invalid playhead timecode.")
    local skip=0
    if sep==";" or tostring(tl:GetSetting("timelineDropFrameTimecode"))=="1" then
        need((fps==30 or fps==60 or fps==120) and math.abs(rate-fps*1000/1001)<.01,"Unsupported drop-frame rate.")
        skip=fps/15
        need(m%10==0 or s~=0 or f>=skip,"Skipped drop-frame label.")
    end
    local minutes=h*60+m
    local frame=(minutes*60+s)*fps+f-skip*(minutes-math.floor(minutes/10))
    local ten=fps*600-skip*9
    local day=ten*144
    local function label(n)
        n=n%day
        local extra=math.max(0,math.floor((n%ten-skip)/(fps*60-skip)))
        n=n+skip*(9*math.floor(n/ten)+extra)
        return string.format("%02d:%02d:%02d%s%02d",math.floor(n/(fps*3600))%24,
            math.floor(n/(fps*60))%60,math.floor(n/fps)%60,sep,n%fps)
    end
    return frame,day,label,rate
end
-- Resolve 21.2.2 tags even empty lists with a numeric __flags field.
-- Ignore only that metadata. Keep sparse keys and unexpected rows visible.
local function nextEntry(items,key)
    local k,v=next(items,key)
    if k=="__flags" and type(v)=="number" then return next(items,k) end
    return k,v
end
local function hostEntries(items) return nextEntry,items,nil end
local function active()
    local p=resolve:GetProjectManager():GetCurrentProject()
    local t=p and p:GetCurrentTimeline()
    need(t and resolve:GetCurrentPage()=="color" and p:GetSetting("colorScienceMode")=="acescct","Use an ACEScct project on Color.")
    local ok,override=pcall(function()return t:GetSetting("colorScienceMode")end)
    need(not ok or not override or override=="" or override=="acescct","Timeline must use ACEScct.")
    local x=t:GetCurrentVideoItem()
    need(x and x:GetClipEnabled(),"Select a visible clip.")
    local track=x:GetTrackTypeAndIndex()
    local v=track and track[1]=="video" and track[2]
    need(type(v)=="number" and v>=1 and v%1==0 and t:GetIsTrackEnabled("video",v)==true,"Video track unavailable.")
    local version=x:GetCurrentVersion()
    need(version and tonumber(version.versionType)==0 and version.versionName,"Use a local version.")
    local g=x:GetNodeGraph()
    local index
    for i=1,g:GetNumNodes() do
        if g:GetNodeEnabled(i) then
            for _,tool in hostEntries(g:GetToolsInNode(i) or {}) do
                if tool=="OFX: HeroMatch" then
                    need(not index,"Choose a clip with one active HeroMatch.")
                    index=i
                end
            end
        end
    end
    need(index,"Enable the HeroMatch Clip node.")
    local media=optional(x,"GetMediaPoolItem")
    local a={pid=uid(p),tid=uid(t),cid=uid(x),track=v,version=version.versionName,node=index,
        first=x:GetStart(),finish=x:GetEnd(),media=media and (optional(media,"GetUniqueId") or optional(media,"GetMediaId")),
        left=optional(x,"GetLeftOffset"),right=optional(x,"GetRightOffset"),
        srcIn=optional(x,"GetSourceStartFrame"),srcOut=optional(x,"GetSourceEndFrame")}
    need(a.pid~="" and a.tid~="" and a.cid~="" and a.finish>a.first,"Clip identity unavailable.")
    return t,a
end
-- Check the whole span, including the inner neighbor of a five-frame scan.
-- Resolve can keep the same timeline item selected under an upper-track clip.
local function visible(t,clip,center,at)
    local count=t:GetTrackCount("video")
    need(type(count)=="number" and count>=clip.track and count%1==0,"Cannot verify video track count.")
    local lo,hi=math.min(center,at),math.max(center,at)
    for v=clip.track+1,count do
        local enabled=t:GetIsTrackEnabled("video",v)
        need(type(enabled)=="boolean","Cannot verify upper track state.")
        if enabled then
            local items=t:GetItemListInTrack("video",v)
            need(type(items)=="table","Cannot check upper tracks.")
            -- A gap in the item indices must not hide an overlay.
            for _,x in hostEntries(items)do
                local first,last=x:GetStart(),x:GetEnd()
                need(type(first)=="number" and type(last)=="number" and
                     first>-math.huge and last<math.huge and first<last,"Cannot verify upper clip bounds.")
                if first<=hi and lo<last and x:GetClipEnabled()~=false then return false end
            end
        end
    end
    return true
end
-- package.sh makes the three-frame menu item from this same guarded script.
local radius=2
local function scan()
    local t,ref=active()
    local start=t:GetCurrentTimecode()
    local center,day,label,rate=clock(t,start)
    center=center+day*math.ceil((ref.first-center)/day)
    need(center>=ref.first and center<ref.finish and ref.finish-ref.first<=day,"Ambiguous playhead position.")
    local expected=start
    local function checked()
        local tl,now=active()
        for k,v in pairs(ref) do need(now[k]==v,"Clip, grade or timeline changed.") end
        for k,v in pairs(now) do need(ref[k]==v,"Clip metadata changed.") end
        local actual=tl:GetCurrentTimecode()
        need(actual==expected,"Playhead moved. Scan stopped.")
        local _,currentDay,currentLabel,currentRate=clock(tl,actual)
        need(currentDay==day and currentRate==rate and currentLabel(center)==start,"Timecode settings changed.")
        return tl
    end
    need(visible(t,ref,center,center),"An overlay covers the reference.")
    bmd.wait(.06) -- avoid starting a scan during playback
    need(visible(checked(),ref,center,center),"An overlay covers the reference.")
    local visited=0
    local offsets=radius==1 and {-1,1,0} or {-2,-1,2,1,0}
    for _,offset in ipairs(offsets) do
        local f=center+offset
        local tl=checked()
        if f>=ref.first and f<ref.finish and visible(tl,ref,center,f) then
            local target=offset==0 and start or label(f)
            if target~=expected then
                need(checked():SetCurrentTimecode(target),"Resolve declined the seek.")
                expected=target
                bmd.wait(.30)
                local after=checked()
                need(visible(after,ref,center,f),"An overlay now covers the scan. Scan stopped.")
                visited=visited+1
            end
        end
    end
    need(expected==start and visited>0,"No safe neighboring frames.")
end
local ok,reason=pcall(scan)
if not ok then
    local msg=tostring(reason)
    print("HeroMatch Scan / "..(msg:find(":%d+:") and "Host unavailable. Scan stopped." or msg:sub(1,100)))
end
