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
-- Plaque: 400 wide; the rule line takes 1 or 2 lines of 18 px, so the height is 94 or 112.
local width,medallion,textLeft,textWidth,lineHeight=400,68,96,280,18
local baseHeight=76
local edge=32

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

local function slice(texture)
    texture:SetTextureSliceMargins(edge,edge,edge,edge)
    return texture
end

-- Rounded gold plaque on a warm field: a reward, not the Blacklist warning look.
local function build()
    local f=CreateFrame("Frame","WhowhoAchievementBanner",UIParent)
    f:Hide()
    f:SetSize(width,baseHeight+2*lineHeight)
    f:SetFrameStrata(strata)
    f:EnableMouse(false)
    f.fill=slice(P.Material(f,"RoundFill",nil,"BACKGROUND"))
    f.fill:SetVertexColor(C.rewardField[1],C.rewardField[2],C.rewardField[3],.95)
    f.rim=slice(P.Material(f,"RoundEdge",nil,"BORDER"))
    f.rim:SetVertexColor(unpack(C.reward))
    f.rimInner=slice(f:CreateTexture(nil,"BORDER",nil,1))
    f.rimInner:SetTexture(P.media.."LedgerRoundEdge.tga")
    f.rimInner:SetPoint("TOPLEFT",f,"TOPLEFT",4,-4)
    f.rimInner:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-4,4)
    f.rimInner:SetVertexColor(C.reward[1],C.reward[2],C.reward[3],.35)
    f.medallion=f:CreateTexture(nil,"ARTWORK")
    f.medallion:SetSize(medallion,medallion)
    f.medallion:SetPoint("LEFT",f,"LEFT",14,0)
    f.caption=P.Label(f,"","column",C.reward)
    f.title=P.Label(f,"","record",C.text)
    P.FontSize(f.title,20,"brand")
    f.rule=P.Label(f,"","small",C.muted)
    for _,label in ipairs({f.caption,f.title,f.rule}) do
        label:SetWidth(textWidth)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
    end
    f.caption:SetHeight(16)
    f.title:SetHeight(26)
    f.rule:SetWordWrap(true)
    f.rule:SetMaxLines(2)
    f.rule:SetJustifyV("TOP")
    f.caption:SetPoint("TOPLEFT",f,"TOPLEFT",textLeft,-14)
    f.title:SetPoint("TOPLEFT",f.caption,"BOTTOMLEFT",0,-2)
    f.rule:SetPoint("TOPLEFT",f.title,"BOTTOMLEFT",0,-4)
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
    frame.rule:SetText(P.L(row.line or ""))
    place()
end

-- Rule lines (1 or 2) as laid out; 2 when the client gives no usable number.
local function ruleLines(rule)
    local ok,n=pcall(function() return rule:GetNumLines() end)
    if not ok or type(n)~="number" or n~=n or n<1 or n==math.huge then
        local tall
        ok,tall=pcall(function() return rule:GetStringHeight() end)
        n=ok and type(tall)=="number" and tall==tall and tall>0 and tall<math.huge and math.ceil(tall/lineHeight) or 2
    end
    return math.max(1,math.min(2,math.ceil(n)))
end

-- The client skips SetText with unchanged text and lays nothing out on a frame never shown: after Show, clear and re-set.
local function settle()
    for _,label in ipairs({frame.caption,frame.title,frame.rule}) do
        local text=label:GetText()
        if text then label:SetText(""); label:SetText(text) end
    end
    frame:SetHeight(baseHeight+lineHeight*ruleLines(frame.rule))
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
    settle()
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
