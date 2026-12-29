-- The one-time guild leaderboard window, for everybody, never in combat. Only its buttons answer it: the client
-- closes it like Escape does (full-screen panel, loss of control), so an unanswered one returns at the next login.
-- File, frame and module keep the old new-look notice's names: a renamed file would not load after a /reload update.
local P = WhowhoPreview
local C = P.colors
local L = P.L
local N = {}
P.NewLookNotice = N
local NAME = "WhowhoPreviewNewLookNotice"
local bodyTop, belowBody = 92, 72 -- belowBody: gap, button and bottom margin
local frame, body, waiter, waiterOn
local function build(parent)
    local f = P.CreateDialog(parent, NAME)
    f:SetSize(430, 224); f:SetFrameStrata("FULLSCREEN_DIALOG")
    local medal = f:CreateTexture(nil, "ARTWORK"); medal:SetSize(56, 56); medal:SetPoint("TOPLEFT", 24, -22)
    medal:SetTexture(P.media .. "Achievement-friend-fellowship.tga")
    local title = P.Label(f, L("New: the guild leaderboard"), "section", C.text)
    title:SetPoint("LEFT", medal, "RIGHT", 14, 0); title:SetWidth(310); title:SetJustifyH("LEFT"); title:SetWordWrap(true)
    body = P.Label(f, L("Who has the most Friends? Who fills the Blacklist? WhoWho now shares your totals with guildmates who use it, and shows only the order. Names on your lists are never sent."), "body", C.body)
    body:SetPoint("TOPLEFT", 24, -bodyTop); body:SetWidth(382); body:SetJustifyH("LEFT"); body:SetWordWrap(true)
    local ok = P.Button(f, L("OK"), 100, 32, function()
        P.GuildLeaderboard.consent(true)
        f:Hide()
    end)
    ok:SetPoint("BOTTOMRIGHT", -24, 22); P.RoundButton(ok, true)
    local settings = P.Button(f, L("Settings"), 116, 32, function()
        P.GuildLeaderboard.consent(false)
        f:Hide()
        P.Signals.try(function() P.Shell.OpenSharingSetting() end)
    end)
    settings:SetPoint("RIGHT", ok, "LEFT", -10, 0); P.RoundButton(settings)
    frame = f
end
local function inCombat()
    return P.manual.nativeRead.read(InCombatLockdown) ~= false
end
local function stopWaiting()
    waiterOn = false
    if waiter then pcall(waiter.UnregisterEvent, waiter, "PLAYER_REGEN_ENABLED") end
end
-- True while the window is up or will come up after combat; false once it is closed or failed to start.
function N.waiting()
    return (frame ~= nil and frame:IsShown()) or waiterOn == true
end
local function show()
    stopWaiting()
    -- A built window was shown already: closed without an answer, it stays closed for the session.
    if frame or P.db.leaderboardNoticeSeen then return end
    -- CreateDialog hides only near its end: the holder lets a build that throws midway leave nothing visible.
    local holder = CreateFrame("Frame", nil, UIParent); holder:SetAllPoints(UIParent)
    if not P.Signals.try(build, holder) then holder:Hide(); return end
    frame:Show()
    -- The text height is read once shown: every language fits without a gap.
    frame:SetHeight(bodyTop + math.ceil(body:GetStringHeight()) + belowBody)
end
function N.start()
    -- No leaderboard after an update applied with /reload: nothing to tell, nothing marked.
    if not P.GuildLeaderboard or P.db.leaderboardNoticeSeen then return end
    if not inCombat() then return show() end
    -- shortcut: the event is registered only while a window waits; if it cannot register the window returns next login.
    waiter = waiter or CreateFrame("Frame")
    waiter:SetScript("OnEvent", function() if not inCombat() then show() end end)
    local ok, registered = pcall(waiter.RegisterEvent, waiter, "PLAYER_REGEN_ENABLED")
    waiterOn = ok and registered ~= false
end
