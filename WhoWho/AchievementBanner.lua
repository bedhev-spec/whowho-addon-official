-- Achievement unlock banner: one session queue, one banner at a time, click-through and fixed.
-- Holds while the world loads, in combat, behind the new-look notice and behind a Blacklist alert or its test banner.
local P=WhowhoPreview
local C=P.colors
local AB={}
P.AchievementBanner=AB

-- Above every other addon frame (the Blacklist banner and the notice use FULLSCREEN_DIALOG); never takes the mouse.
local strata="TOOLTIP"
-- gapSeconds: pause after a banner before the next one.
local holdSeconds,gapSeconds,pollSeconds=3,30,.5
local topFraction=.12
local width,height,medallion,textLeft=340,96,52,92
local margins={20,20,20,20}

local pending,current,frame,events={}
local soundDone,broken,regen={},false,true
-- busy: showing, in the gap or holding; waiting: holding for a trigger; away: loading screen (true until the first entry).
local busy,waiting,away,generation,timer=false,false,true,0,nil
local pump,resume

local function cancel()
    generation=generation+1
    local old=timer
    timer=nil
    if old then pcall(function() old:Cancel() end) end
end

-- One timer at a time (callers cancel first); a stale callback sees a newer generation and does nothing.
local function schedule(delay,fn)
    local newTimer=P.manual.nativeRead.member(C_Timer,"NewTimer")
    if type(newTimer)~="function" then return false end
    local mine=generation
    local ok,handle=pcall(newTimer,delay,function() if mine==generation then timer=nil; fn() end end)
    if not ok then return false end
    timer=handle
    return true
end

local function build()
    local f=CreateFrame("Frame","WhowhoAchievementBanner",UIParent)
    f:Hide()
    f:SetSize(width,height)
    f:SetFrameStrata(strata)
    f:EnableMouse(false)
    f.interior=P.Material(f,"BannerInterior",margins)
    P.TintMaterial(f.interior,C.teal)
    P.Material(f,"RimThin",margins,"BORDER")
    f.medallion=f:CreateTexture(nil,"ARTWORK")
    f.medallion:SetSize(medallion,medallion)
    f.medallion:SetPoint("LEFT",f,"LEFT",26,0)
    f.caption=P.Label(f,"","meta",C.copper)
    f.title=P.Label(f,"","record",C.text)
    P.FontSize(f.title,20,"brand")
    for _,label in ipairs({f.caption,f.title}) do
        label:SetWidth(width-textLeft-24)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(true)
    end
    return f
end

-- Top center, a fixed share of the screen height from the top edge.
local function place()
    local screen=UIParent:GetHeight()
    local offset=type(screen)=="number" and screen==screen and screen>0 and screen<math.huge and screen*topFraction or 100
    frame:ClearAllPoints()
    frame:SetPoint("TOP",UIParent,"TOP",0,-offset)
end

local function paint(row)
    frame.medallion:SetTexture(P.media.."Achievement-"..row.art:gsub("/","-")..".tga")
    frame.caption:SetText(P.L("Achievement earned"))
    frame.title:SetText(P.L(row.title))
    local block=math.ceil(frame.caption:GetStringHeight())+4+math.ceil(frame.title:GetStringHeight())
    frame.caption:ClearAllPoints()
    frame.caption:SetPoint("TOPLEFT",frame,"TOPLEFT",textLeft,-math.max(8,(height-block)/2))
    frame.title:ClearAllPoints()
    frame.title:SetPoint("TOPLEFT",frame.caption,"BOTTOMLEFT",0,-4)
    place()
end

local function release()
    busy=false
    pump()
end

local function finish()
    frame:Hide()
    current=nil
    if not schedule(gapSeconds,release) then release() end
end

-- True when the banner is on screen. Without a timer it cannot be hidden again, so it is not shown.
local function display(id,row)
    -- A build that throws is not retried: each try would create another global-named frame.
    if not frame and not broken then
        local ok,built=pcall(build)
        if ok then frame=built else broken=true end
    end
    if not frame then return false end
    if not schedule(holdSeconds,finish) then return false end
    busy=true
    current=id
    paint(row)
    frame:Show()
    -- On screen: from here a reload never replays it.
    pcall(P.Achievements.markAnnounced,id)
    -- Once per banner: a banner pulled back and shown again stays silent.
    local sound=P.manual.achievementSound
    if sound and not soundDone[id] then
        soundDone[id]=true
        pcall(sound.playUnlock)
    end
    local refresh=P.Shell and P.Shell.RefreshAchievements
    if refresh then pcall(refresh) end
    return true
end

-- "event": a game event resumes; "poll": another banner or the notice has no event, so a timer rechecks.
local function blocked()
    if away then return "event" end
    if P.manual.nativeRead.read(InCombatLockdown)~=false then return regen and "event" or "poll" end
    local B=P.BlacklistBanner
    if P.NewLookNotice.waiting() or B.liveShown() or B.testShown() then return "poll" end
end

function pump()
    if busy then return end
    while pending[1] and not P.AchievementCatalog.byId[pending[1]] do table.remove(pending,1) end
    local id=pending[1]
    if not id then return end
    local kind=blocked()
    if kind then
        if kind=="poll" and not schedule(pollSeconds,resume) then return end
        busy,waiting=true,true
        return
    end
    table.remove(pending,1)
    if not display(id,P.AchievementCatalog.byId[id]) then table.insert(pending,1,id) end
end

function resume()
    cancel()
    busy,waiting=false,false
    pump()
end

-- The engine listener: only queues.
function AB.enqueue(id)
    if type(id)~="string" then return end
    for _,queued in ipairs(pending) do if queued==id then return end end
    pending[#pending+1]=id
    pump()
end

-- A Blacklist alert took the stage: pull the banner back to the queue front until it is gone.
function AB.interrupt()
    if not current then return end
    local id=current
    cancel()
    frame:Hide()
    current=nil
    table.insert(pending,1,id)
    busy=false
    pump()
end

function AB.install()
    if events then return end
    events=CreateFrame("Frame")
    events:SetScript("OnEvent",function(_,event)
        if event=="PLAYER_LEAVING_WORLD" then away=true; return end
        if event=="PLAYER_ENTERING_WORLD" then away=false end
        if waiting then resume() else pump() end
    end)
    for _,event in ipairs({"PLAYER_LEAVING_WORLD","PLAYER_ENTERING_WORLD","PLAYER_REGEN_ENABLED"}) do
        local ok,registered=pcall(events.RegisterEvent,events,event)
        -- Without the event a combat hold has no end signal, so it polls instead.
        if event=="PLAYER_REGEN_ENABLED" then regen=ok and registered~=false end
    end
    -- Installed after the world was entered (late Init): no loading screen is coming.
    if P.manual.nativeRead.read(IsLoggedIn)==true then away=false end
    P.BlacklistBanner.onLiveShown=AB.interrupt
end
