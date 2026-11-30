-- One-time notice shown to players who had the addon before the new look. Standalone frame, never in combat.
local P = WhowhoPreview
local C = P.colors
local N = {}
P.NewLookNotice = N
local frame, waiter
local function build()
    local f = CreateFrame("Frame", "WhowhoPreviewNewLookNotice", UIParent)
    f:Hide() -- a build that throws midway must leave nothing visible
    f:SetSize(380, 190); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG"); f:SetToplevel(true); f:EnableMouse(true)
    P.TintCaseMaterial(P.Material(f, "Case", {16, 72, 16, 40}))
    local rim = CreateFrame("Frame", nil, f); rim:SetAllPoints(f); rim:SetFrameLevel(f:GetFrameLevel() + 3)
    P.Material(rim, "RimThin", {20, 20, 20, 20})
    local title = P.Label(f, P.L("WhoWho has gained some personality"), "section", C.gold)
    title:SetPoint("TOPLEFT", 28, -26); title:SetPoint("TOPRIGHT", -28, -26); title:SetJustifyH("LEFT"); title:SetWordWrap(true)
    local body = P.Label(f, P.L("Have a look around the new design."), "body", C.text)
    body:SetPoint("TOPLEFT", 28, -84); body:SetPoint("TOPRIGHT", -28, -84); body:SetJustifyH("LEFT"); body:SetWordWrap(true)
    local ok = P.Button(f, P.L("Got it"), 100, 34, function() f:Hide() end)
    ok:SetPoint("BOTTOMRIGHT", -28, 28); P.RoundButton(ok, true)
    -- Any way of closing the frame, Escape included, counts as seen.
    -- OnHide also fires when a parent hides (Alt+Z); only the frame's own hide counts.
    f:SetScript("OnHide", function()
        pcall(f.UnregisterEvent, f, "GLOBAL_MOUSE_DOWN")
        if not f:IsShown() then P.db.newLookNoticeSeen = true end
    end)
    -- Click outside closes it. Blizzard's ColorPickerFrame does the same: register on show, unregister on hide.
    f:SetScript("OnShow", function() pcall(f.RegisterEvent, f, "GLOBAL_MOUSE_DOWN") end)
    f:SetScript("OnEvent", function(self) if not self:IsMouseOver() then self:Hide() end end)
    table.insert(UISpecialFrames, "WhowhoPreviewNewLookNotice")
    frame = f
end
local function inCombat()
    return P.manual.nativeRead.read(InCombatLockdown) ~= false
end
local function stopWaiting()
    if waiter then pcall(waiter.UnregisterEvent, waiter, "PLAYER_REGEN_ENABLED") end
end
local function show()
    stopWaiting()
    if P.db.newLookNoticeSeen or (frame and frame:IsShown()) then return end
    if not frame then build() end
    frame:Show()
end
-- existing: the save held data before this login. Fresh installs are marked seen.
function N.start(existing)
    if P.db.newLookNoticeSeen then return end
    if not existing then P.db.newLookNoticeSeen = true; return end
    if not inCombat() then return show() end
    -- shortcut: the event is registered only while a notice waits; if it cannot register the notice returns next login.
    waiter = waiter or CreateFrame("Frame")
    waiter:SetScript("OnEvent", function() if not inCombat() then show() end end)
    pcall(waiter.RegisterEvent, waiter, "PLAYER_REGEN_ENABLED")
end
