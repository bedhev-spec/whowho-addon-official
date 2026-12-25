-- Save reminder: WoW writes SavedVariables only at logout or /reload, so after the first committed list change
-- a banner asks for a /reload every 45 minutes while changes stay unsaved. State is in memory: a load starts clean.
-- One OnUpdate clock, set only while it has work: no timer handles, so no stale callbacks and no timer API needed.
local P=WhowhoPreview
local R={}
P.SaveReminder=R

local periodSeconds,showSeconds,pollSeconds=45*60,15,2
local unsaved,due,showing=false,false,false
local clock,shownFor,pollFor=0,0,0
-- fallbackFor: seconds since an entry whose LOADING_SCREEN_DISABLED has not come (nil = no wait); the event is unproven in the client.
local fallbackSeconds,fallbackFor=10,nil
-- away: loading screen (true until the first entry).
-- lsd: LOADING_SCREEN_DISABLED registered; it ends the loading hold, or the fallback after the entry; unregistered, the entry ends it.
local away,frame,lsd=true
local present,dismiss,sync

local function enabled() return P.db~=nil and P.db.saveReminder~=false end

local function inCombat() return P.manual.nativeRead.read(InCombatLockdown)~=false end

-- Something keeps the reminder from showing: a loading screen, combat, or a banner or notice that has priority.
local function blocked()
    if away or inCombat() then return true end
    -- UIParent hidden (Alt+Z, cinematic): the clock keeps polling.
    if P.manual.nativeRead.read(UIParent.IsVisible,UIParent)~=true then return true end
    local B=P.BlacklistBanner
    return P.AchievementBanner.active() or B.liveShown() or B.testShown() or P.NewLookNotice.waiting()
end

local function hideNow()
    showing=false
    dismiss()
end

-- A throw repeats every poll while due (the other ticks succeed, so only this call can back off).
local attempt=P.Signals.guard(function()
    if not due or showing then return end
    if not enabled() then due=false; return end
    if blocked() then return end
    -- A banner that cannot be built is dropped for this period.
    if not present() then due=false; return end
    due,showing,shownFor=false,true,0
end)

-- A frame is counted for at most 1 s: a long first frame after a loading screen must not cut the banner or jump the clock.
local function tick(_,dt)
    if dt>1 then dt=1 end
    if fallbackFor then
        fallbackFor=fallbackFor+dt
        if fallbackFor>=fallbackSeconds then fallbackFor,away=nil,false; attempt(); sync() end
    end
    if showing then
        shownFor=shownFor+dt
        if shownFor>=showSeconds then hideNow() end
    elseif due then
        pollFor=pollFor+dt
        if pollFor>=pollSeconds then pollFor=0; attempt() end
    end
    if unsaved then
        clock=clock+dt
        if clock>=periodSeconds then
            clock=0
            -- A reminder still on screen is this period's: no second one right after it.
            if not showing then due,pollFor=true,0; attempt() end
        end
    end
end

-- Runs the clock only while changes are unsaved and the setting is on, or while the banner is up.
function sync()
    if not frame then return end
    local run=showing or fallbackFor~=nil or enabled() and (unsaved or due)
    frame:SetScript("OnUpdate",run and tick or nil)
end

local function stop()
    due,clock=false,0
    if showing then hideNow() end
    sync()
end

-- Called after a list change is committed (never for drafts or failed saves). The first one starts the clock.
function R.mark()
    if not unsaved then unsaved,clock=true,0 end
    sync()
end

function R.shown() return showing end

-- Reloads the UI, from the click that calls it and never in combat: false then.
function R.reload()
    if inCombat() then return false end
    local reload=ReloadUI
    if type(reload)=="function" then pcall(reload) end
end

-- The banner click.
function R.click()
    if not showing then return end
    R.reload()
end

-- The close button: dismissed until the next period.
function R.close()
    if showing then hideNow(); sync() end
end

-- The setting changed: off stops everything; on again counts a fresh 45 minutes if changes are unsaved.
function R.refresh()
    if enabled() then sync() else stop() end
end

-- The achievement banner look (Blacklist alert field and rim, fixed at 90 % opacity), 400 wide, with the addon logo medallion.
-- Unlike achievements it takes the mouse: a left click reloads, a right click or the close button dismisses it.
local C=P.colors
local width,height,medallion,textLeft,textWidth=400,94,68,96,262
local margins={20,20,20,20}
local topFraction=.03
local card,broken

local function build()
    local f=CreateFrame("Button","WhowhoSaveReminder",UIParent,P.skin and "BackdropTemplate" or nil)
    f:Hide()
    f:SetSize(width,height)
    -- Same layer as the Blacklist alert, below the achievement banner (which never shows over it).
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:EnableMouse(true)
    f:RegisterForClicks("LeftButtonUp","RightButtonUp")
    f:SetScript("OnClick",function(_,button)
        local name=P.manual.text(button)
        if name=="LeftButton" then R.click() elseif name=="RightButton" then R.close() end
    end)
    f.interior=P.Material(f,"BannerInterior",margins)
    P.TintMaterial(f.interior,C.teal)
    f.rim=P.Material(f,"RimThin",margins,"BORDER")
    f.medallion=f:CreateTexture(nil,"ARTWORK")
    f.medallion:SetSize(medallion,medallion)
    f.medallion:SetPoint("LEFT",f,"LEFT",14,0)
    f.medallion:SetTexture(P.media.."Achievement-general-whowho-1-0.tga")
    f.title=P.Label(f,"","record",C.text)
    P.FontSize(f.title,20,"brand")
    f.rule=P.Label(f,"","small",C.muted)
    for _,label in ipairs({f.title,f.rule}) do
        label:SetWidth(textWidth)
        label:SetJustifyH("LEFT")
    end
    f.title:SetHeight(26)
    f.title:SetWordWrap(false)
    f.title:SetPoint("TOPLEFT",f,"TOPLEFT",textLeft,-18)
    f.rule:SetWordWrap(true)
    f.rule:SetMaxLines(2)
    f.rule:SetJustifyV("TOP")
    f.rule:SetPoint("TOPLEFT",f.title,"BOTTOMLEFT",0,-4)
    f.close=P.Button(f,"",24,24,R.close,"action")
    P.ButtonIcon(f.close,"close",14)
    f.close:SetPoint("TOPRIGHT",f,"TOPRIGHT",-10,-10)
    f.labels={f.title,f.rule}
    -- Not registered with the Blacklist banner opacity setting: always 90 %, plain lettering.
    f.interior:SetAlpha(.9)
    for _,label in ipairs(f.labels) do label:SetShadowOffset(1,-1); label:SetShadowColor(0,0,0,0) end
    P.Dress("toast",f)
    return f
end

-- True when the banner is on screen. A build that throws is not retried: each try would create another global-named frame.
function present()
    if not card and not broken then
        local ok,built=P.Signals.try(build)
        if ok then card=built else broken=true end
    end
    if not card then return false end
    local screen=UIParent:GetHeight()
    local offset=type(screen)=="number" and screen==screen and screen>0 and screen<math.huge and screen*topFraction or 24
    card:ClearAllPoints()
    card:SetPoint("TOP",UIParent,"TOP",0,-offset)
    card.title:SetText(P.L("Save your data"))
    card.rule:SetText(P.L("Save in advance by using /reload. Click to reload."))
    card:Show()
    -- The client lays nothing out on a frame never shown and skips unchanged text: after Show, clear and re-set.
    for _,label in ipairs(card.labels) do
        local text=label:GetText()
        label:SetText(""); label:SetText(text)
    end
    return true
end

function dismiss()
    if card then card:Hide() end
end

-- Something took the stage: the reminder goes back to waiting.
local function interrupt()
    if not showing then return end
    hideNow()
    due,pollFor=true,0
    sync()
end

function R.install()
    if frame then return end
    frame=CreateFrame("Frame","WhowhoSaveReminderClock")
    -- A Blacklist alert has priority: the reminder steps back until it is gone.
    local B=P.BlacklistBanner
    B.onStage(interrupt)
    frame:SetScript("OnEvent",function(_,event)
        if event=="PLAYER_LEAVING_WORLD" then away,fallbackFor=true,nil; interrupt(); return end
        if event=="PLAYER_REGEN_DISABLED" then interrupt(); return end
        if event=="PLAYER_ENTERING_WORLD" and lsd then fallbackFor=0; sync(); return end
        if event=="PLAYER_ENTERING_WORLD" or event=="LOADING_SCREEN_DISABLED" then away,fallbackFor=false,nil end
        attempt()
        sync()
    end)
    for _,event in ipairs({"PLAYER_LEAVING_WORLD","PLAYER_ENTERING_WORLD","LOADING_SCREEN_DISABLED","PLAYER_REGEN_ENABLED","PLAYER_REGEN_DISABLED"}) do
        local ok,registered=pcall(frame.RegisterEvent,frame,event)
        if event=="LOADING_SCREEN_DISABLED" then lsd=ok and registered~=false end
    end
    -- Installed after the world was entered (late Init): no loading screen is coming.
    if P.manual.nativeRead.read(IsLoggedIn)==true then away=false end
    sync()
end
