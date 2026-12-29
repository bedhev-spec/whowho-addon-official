-- Footer after Check status starts a Who. Simulated; not proof of client behavior.
local root = arg[1] or "."
local H = dofile(root .. "/tests/addon/harness.lua")
local config = {region=3, time=100}
local p, s, e = H.answered(root, nil, nil, config)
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

-- The held text is consumed by the first settle.
startCheck(); noMatch(); S.footer:SetText(p.L("Checking Who…"))
S.WhoSettled(S.selected, A.targetCheck.attempts[id]); assert(S.footer:GetText() == p.L("Checking Who…"), "a hold settles once")
S.ResetFooter()
-- Another entry's Who end leaves the held text alone.
startCheck(); S.WhoSettled({id="other"}, A.targetCheck.attempts[id])
assert(S.footer:GetText() == p.L("Checking Who…"), "another id leaves the footer")
noMatch(); settled("Who found no exact match.", false)

-- A Who ended by combat shows the hint, not the plain result.
startCheck(); s:event("PLAYER_REGEN_DISABLED")
assert(not A.whoLookup.running(id) and S.footer:GetText() ~= p.L("Checking Who…"))
local hint = S.footer:GetText()
local hintText, hintHint = p.RosterRows.CheckResult(A.targetCheck.attempts[id].message)
assert(hintHint and hint == p.L(hintHint) and hint ~= S.detail.attempt:GetText(), "combat end shows the hint: " .. hint)

-- A Who started elsewhere does not rewrite a footer that never showed the progress text.
config.time = config.time + 20
S.checkStatus:Click(); noMatch(); S.checkStatus:Click()
local plain = S.footer:GetText()
assert(plain ~= p.L("Checking Who…") and not A.whoLookup.running(id))
config.time = config.time + 20
A.checkFriend(S.selected); assert(A.whoLookup.running(id))
S.footer:SetText(plain); noMatch()
assert(S.footer:GetText() == plain, "no hold without the progress text")

-- A Who ending after its entry was deleted drops the progress text.
S.addButton:Click(); S.editor.controls.formName:SetText("Gone Soon"); S.editor.controls.formSave:Click()
startCheck(); local gone = S.selected; local goneId = S.selectedId
assert(A.delete(gone)); noMatch()
assert(S.footer:GetText() ~= p.L("Checking Who…") and not A.whoLookup.running(goneId), "deleted entry clears the progress")
S.WhoSettled(gone, A.targetCheck.attempts[goneId] or {message="x"})

-- An entry lost while an accepted result is stamped still releases the progress text.
S.addButton:Click(); S.editor.controls.formName:SetText("Mid Fade"); S.editor.controls.formSave:Click()
startCheck()
local fading, fadingId, plainDate = S.selected, S.selectedId, e.date
e.date = function(...) A.delete(fading); return plainDate(...) end
rows = {lookupRow("Mid Fade")}
chat(firstFrame, "[41:Mid Fade]: Level 41 Tauren Shaman - Stranglethorn Vale"); chat(firstFrame, "1 players total"); flush()
e.date = plainDate
assert(not filter and not A.whoLookup.running(fadingId) and S.footer:GetText() ~= p.L("Checking Who…"),
    "an entry lost during the result releases the progress text")

-- A throwing repaint or hook is reported once and cannot skip the footer; a missing hook cannot throw.
local defaultHandler, reports = s.errorHandler, {}
s.errorHandler = function(err) reports[#reports+1] = err end
S.addButton:Click(); S.editor.controls.formName:SetText("Third Name"); S.editor.controls.formSave:Click()
startCheck()
local refresh = S.RefreshFriends
S.RefreshFriends = function() error("repaint failed") end
assert(pcall(noMatch), "a throwing repaint does not reach the Who caller")
S.RefreshFriends = refresh
assert(S.footer:GetText() ~= p.L("Checking Who…"), "footer settles before repaint")
assert(#reports == 1 and tostring(reports[1]):find("repaint failed", 1, true), "the repaint error is reported once, as raised")
startCheck()
local hook = S.WhoSettled; S.WhoSettled = nil
noMatch(); S.WhoSettled = hook
assert(not filter and not A.whoLookup.running(S.selectedId), "no hook: the Who still ends")
assert(#reports == 1, "a missing hook reports nothing")
startCheck()
S.WhoSettled = function() error("hook failed") end
assert(pcall(noMatch), "a throwing hook does not reach the Who caller")
S.WhoSettled = hook
assert(not filter and not A.whoLookup.running(S.selectedId), "a throwing hook: the Who still ends")
assert(#reports == 2 and tostring(reports[2]):find("hook failed", 1, true), "the hook error is reported once, as raised")
startCheck(); noMatch()
assert(not filter and not A.whoLookup.running(S.selectedId) and #reports == 2, "a later Who ends with no new report")
s.errorHandler = defaultHandler

assert(s.forbiddenCalls == 0)
print("RESULT Friend Check status footer follows every Who outcome passed in simulation")
