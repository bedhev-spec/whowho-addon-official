-- Save reminder: WoW writes SavedVariables only at logout or /reload, so after the first committed list change
-- a banner asks for a /reload every 45 minutes while changes stay unsaved. State is in memory: a load starts clean.
-- One OnUpdate clock, set only while it has work: no timer handles, so no stale callbacks and no timer API needed.
local P=WhowhoPreview
local R={}
P.SaveReminder=R

local periodSeconds,showSeconds,pollSeconds=45*60,15,2
local unsaved,due,showing=false,false,false
local clock,shownFor,pollFor=0,0,0
-- away: loading screen (true until the first entry).
local away,frame=true
local present,dismiss=function() end,function() end

local function enabled() return P.db~=nil and P.db.saveReminder~=false end

-- Something keeps the reminder from showing: a loading screen or combat.
local function blocked()
    if away then return true end
    return P.manual.nativeRead.read(InCombatLockdown)~=false
end

local function hideNow()
    showing=false
    dismiss()
end

local function attempt()
    if not due or showing then return end
    if not enabled() then due=false; return end
    if blocked() then return end
    due,showing,shownFor=false,true,0
    present()
end

local function tick(_,dt)
    if showing then
        shownFor=shownFor+dt
        if shownFor>=showSeconds then hideNow() end
    elseif due then
        pollFor=pollFor+dt
        if pollFor>=pollSeconds then pollFor=0; attempt() end
    end
    if unsaved then
        clock=clock+dt
        if clock>=periodSeconds then clock=0; due=true; pollFor=0; attempt() end
    end
end

-- Runs the clock only while changes are unsaved and the setting is on, or while the banner is up.
local function sync()
    if not frame then return end
    local run=showing or enabled() and (unsaved or due)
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

-- The close button: dismissed until the next period.
function R.close()
    if showing then hideNow(); sync() end
end

-- The setting changed: off stops everything; on again counts a fresh 45 minutes if changes are unsaved.
function R.refresh()
    if enabled() then sync() else stop() end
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
    frame:SetScript("OnEvent",function(_,event)
        if event=="PLAYER_LEAVING_WORLD" then away=true; interrupt(); return end
        if event=="PLAYER_ENTERING_WORLD" then away=false end
        attempt()
        sync()
    end)
    for _,event in ipairs({"PLAYER_LEAVING_WORLD","PLAYER_ENTERING_WORLD","PLAYER_REGEN_ENABLED"}) do
        pcall(frame.RegisterEvent,frame,event)
    end
    -- Installed after the world was entered (late Init): no loading screen is coming.
    if P.manual.nativeRead.read(IsLoggedIn)==true then away=false end
    sync()
end
