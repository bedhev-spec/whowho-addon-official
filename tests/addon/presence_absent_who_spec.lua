-- Simulated Who and widget APIs. These cases do not establish native routing.
-- A Who check still runs for an absent Friend, and its result replaces the absence only when newer.
local root = arg[1] or "."
local H = dofile(root .. "/tests/addon/harness.lua")
local config = {region=3, time=100}
local p, s, e = H.fresh(root, nil, nil, config)
local sends, timers, deferred = {}, {}, {}
local firstFrame = {}
local filter, rows = nil, {}
e.InCombatLockdown = function() return false end
e.UnitExists = function(unit) return unit == "player" end
e.UnitIsPlayer = e.UnitExists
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
    SendWho=function(name, origin) sends[#sends+1] = {name=name, origin=origin} end,
    GetNumWhoResults=function() return #rows, #rows end,
    GetWhoInfo=function(i) return rows[i] end,
}
e.hooksecurefunc = function(api, key, callback)
    local original = api[key]
    api[key] = function(...) original(...); callback(...) end
end
e.ChatFrameUtil = {
    AddMessageEventFilter=function(_, callback) filter=callback end,
    RemoveMessageEventFilter=function(_, callback) if filter == callback then filter=nil end end,
}
e.C_Timer = {
    NewTimer=function(_, callback)
        local handle = { callback=callback, Cancel=function(self) self.cancelled=true end }
        timers[#timers+1] = handle
        return handle
    end,
    After=function(_, callback) deferred[#deferred+1]=callback end,
}
local function flush()
    local callbacks = deferred
    deferred = {}
    for _, callback in ipairs(callbacks) do callback() end
end
local function chat(text) return filter and filter(firstFrame, "CHAT_MSG_SYSTEM", text) or false end
local line = "[41:Ornek Val]: Level 41 Tauren Shaman - Stranglethorn Vale"
local checks = 0
local function check(value, message) checks = checks + 1; assert(value, message) end

s:event("ADDON_LOADED", "WhoWho"); p.Toggle()
local A, S = p.manual, p.Shell
e.IsInRaid = function() return false end
e.GetNumSubgroupMembers = function() return 0 end
S.addButton:Click(); S.editor.controls.formName:SetText("Ornek Val"); S.editor.controls.formSave:Click()
local id = S.selectedId
A.whoLookup.cancel()
local R = A.relogRefresh
local function item() A.refresh(); for _, r in ipairs(A.records) do if r.id == id then return r end end end
local function caption() local _, c = p.RosterModel.Presence(item()); return c end
local function absentAt(at) R.absent[id] = {region=3, name="Ornek Val", at=at}; S.Refresh() end
local function runWho(time)
    config.time = time
    local before = #sends
    S.checkStatus:Click()
    if #sends == before then return false end
    rows = { { fullName="Ornek Val", level=41, raceStr="Tauren", classStr="Shaman", area="Stranglethorn Vale",
        fullGuildName="", filename="SHAMAN" } }
    chat(line); chat("1 players total"); flush()
    return true
end

-- An absence does not stop the Who check, and a newer Who result replaces it.
absentAt(990)
check(item().presenceReport and item().presenceReport.absent, "the absence shows")
check(runWho(1000), "Who ran for an absent Friend")
check(item().presenceReport.source == "Who", "a newer Who result replaces the absence")
-- A same-second Who result keeps the absence; the online proof still reads Seen online.
config.time = 1500; A.refresh()
absentAt(1500)
check(runWho(1500), "Who ran again")
check(item().presenceReport.absent and caption() == "Seen online", "a same-second Who result keeps the absence")
-- An older Who result does too.
config.time = 2000; A.refresh()
absentAt(2050)
check(runWho(2000), "Who ran a third time")
check(item().presenceReport.absent, "an older Who result keeps the absence")
print("RESULT presence-absent-who " .. checks .. " passed; simulated, no client capability established")
