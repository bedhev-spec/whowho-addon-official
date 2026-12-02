-- Footer after Check status starts a Who. Simulated; not proof of client behavior.
local root = arg[1] or "."
local H = dofile(root .. "/tests/addon/harness.lua")
local config = {region=3, time=100}
local p, s, e = H.fresh(root, nil, nil, config)
local sends, timers, deferred = {}, {}, {}
local firstFrame, secondFrame = {}, {}
local filter, target, rows = nil, nil, {}
local duringSend
local targetUnreadable, unreadableIdentityReads = true, 0
e.InCombatLockdown = function() return false end
e.UnitExists = function(unit)
    if unit == "target" and targetUnreadable then return s.secret end
    return unit == "player" or unit == "target" and target ~= nil
end
e.UnitIsPlayer = e.UnitExists
e.GetUnitName = function()
    if targetUnreadable then unreadableIdentityReads=unreadableIdentityReads+1 end
    return target and target.fullName
end
e.UnitGUID = function()
    if targetUnreadable then unreadableIdentityReads=unreadableIdentityReads+1 end
    return target and target.guid
end
e.UnitClass = function() return "Mage", "MAGE" end
e.UnitLevel = function() return 42 end
e.Enum = { SocialWhoOrigin={Chat=2}, GameRule={IngameWhoListDisabled=5} }
e.C_GameRules = { IsGameRuleActive=function() return false end }
e.GetTime = function() return config.time end
e.UnitIsConnected = function() return true end
e.date = function() return "2026-11-19 12:30" end
e.WHO_NUM_RESULTS = "%d players total"
e.RAID_CLASS_COLORS = { SHAMAN={} }
e.C_FriendList = {
    SendWho=function(name, origin)
        sends[#sends+1] = {name=name, origin=origin}
        if duringSend then duringSend(name, origin) end
    end,
    GetNumWhoResults=function() return #rows, #rows end,
    GetWhoInfo=function(i) return rows[i] end,
}
e.hooksecurefunc = function(api, key, callback)
    local original = api[key]
    api[key] = function(...)
        original(...)
        callback(...)
    end
end
e.ChatFrameUtil = {
    AddMessageEventFilter=function(event, callback) assert(event == "CHAT_MSG_SYSTEM" and not filter); filter=callback end,
    RemoveMessageEventFilter=function(event, callback) assert(event == "CHAT_MSG_SYSTEM" and filter == callback); filter=nil end,
}
e.C_Timer = {
    NewTimer=function(delay, callback)
        assert(delay == 15)
        local handle = { callback=callback, Cancel=function(self) self.cancelled=true end }
        timers[#timers+1] = handle
        return handle
    end,
    After=function(delay, callback) assert(delay == 0); deferred[#deferred+1]=callback end,
}
local function flush()
    local callbacks = deferred
    deferred = {}
    for _, callback in ipairs(callbacks) do callback() end
end
local function chat(frame, text)
    return filter and filter(frame, "CHAT_MSG_SYSTEM", text) or false
end
local function lookupRow(name)
    return { fullName=name, level=41, raceStr="Tauren", classStr="Shaman", area="Stranglethorn Vale",
        fullGuildName="", filename="SHAMAN" }
end

s:event("ADDON_LOADED", "WhoWho"); p.Toggle()
local A, S = p.manual, p.Shell
local line = "[41:Ornek Val]: Level 41 Tauren Shaman - Stranglethorn Vale"
local function noMatch() rows = {}; chat(firstFrame, "0 players total"); chat(secondFrame, "0 players total"); flush() end
local function match() rows = {lookupRow("Ornek Val")}; chat(firstFrame, line); chat(firstFrame, "1 players total"); flush() end
-- Starts a Who from Check status and returns with the footer on its progress text.
local function startCheck()
    config.time = config.time + 20
    local before = #sends
    S.checkStatus:Click()
    assert(#sends == before + 1 and filter and S.footer:GetText() == p.L("Checking Who…"), "Check status shows the Who progress")
end
-- Once the Who has ended, the footer carries the same words as the Checked row.
local function settled(caption, amber)
    assert(not filter and not A.whoLookup.running(S.selectedId))
    assert(S.footer:GetText() ~= p.L("Checking Who…"), "the footer left the Who progress text: " .. S.footer:GetText())
    assert(S.footer:GetText() == S.detail.attempt:GetText() and S.detail.attempt:GetText() == p.L(caption),
        caption .. " vs " .. tostring(S.footer:GetText()))
    assert((S.footer.textColor[1] == p.colors.warning[1]) == amber, caption .. " colour")
end

S.addButton:Click(); S.editor.controls.formName:SetText("Ornek Val"); S.editor.controls.formSave:Click()
local id = S.selectedId
match()
assert(not filter)

startCheck(); noMatch(); settled("Who found no exact match.", false)
startCheck(); match(); settled("Found through Who.", false)
startCheck(); timers[#timers].callback(); settled("Who gave no clear answer.", true)
startCheck(); s:event("PLAYER_LEAVING_WORLD"); s:event("PLAYER_ENTERING_WORLD")
assert(S.footer:GetText() ~= p.L("Checking Who…") and S.footer:GetText() == S.detail.attempt:GetText(), "a cancelled Who clears the footer")
startCheck()
e.C_FriendList.SendWho("Second Person", 2)
flush(); settled("Another search took over. Try again.", true)

-- A second click while the Who runs still ends on the result.
startCheck(); S.checkStatus:Click()
assert(S.footer:GetText() == p.L("Who check already running."))
noMatch(); settled("Who found no exact match.", false)

-- A newer footer message is not overwritten by the late result.
startCheck(); S.ResetFooter(); local reset = S.footer:GetText()
noMatch(); assert(S.footer:GetText() == reset, "a newer footer message stays")
-- A hold from an earlier check cannot overwrite a later message either.
startCheck(); noMatch(); S.ResetFooter(); reset = S.footer:GetText()
S.WhoSettled(S.selected, A.targetCheck.attempts[id]); assert(S.footer:GetText() == reset)

-- A refresh while the Who runs keeps the progress text until the result replaces it.
startCheck(); S.Refresh(); assert(S.footer:GetText() == p.L("Checking Who…"))
noMatch(); settled("Who found no exact match.", false)

-- Cooling down: no request, no progress text left behind.
local before = #sends
S.checkStatus:Click()
assert(#sends == before and S.footer:GetText() == S.detail.attempt:GetText() and S.footer:GetText() ~= p.L("Checking Who…"))

assert(s.forbiddenCalls == 0)
print("RESULT Friend Check status footer follows every Who outcome passed in simulation")
