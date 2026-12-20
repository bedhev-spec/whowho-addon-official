-- Simulated Who and group APIs; no native routing is established.
-- A Party report must not block Check status once the Friend has left the group and no other roster can be read.
local root = arg[1] or "."
local H = dofile(root .. "/tests/addon/harness.lua")
local config = {region=3, time=100}
local p, s, e = H.fresh(root, nil, nil, config)
local sends, timers, deferred = {}, {}, {}
local firstFrame = {}
local filter, rows = nil, {}
local party = {}
e.InCombatLockdown = function() return false end
e.C_Secrets = { ShouldUnitIdentityBeSecret=function() return false end }
e.IsInRaid = function() return false end
e.GetNumSubgroupMembers = function() return party.party1 and 1 or 0 end
e.UnitExists = function(unit) return unit == "player" or party[unit] ~= nil end
e.UnitIsPlayer = e.UnitExists
e.UnitIsUnit = function(unit, other) return unit == other end
e.GetUnitName = function(unit) return party[unit] and party[unit].name end
e.UnitGUID = function(unit) return party[unit] and party[unit].guid end
e.UnitClass = function() return "Mage", "MAGE" end
e.UnitLevel = function() return 42 end
e.UnitIsConnected = function() return true end
e.Enum = { SocialWhoOrigin={Chat=2}, GameRule={IngameWhoListDisabled=5} }
e.C_GameRules = { IsGameRuleActive=function() return false end }
e.GetTime = function() return config.time end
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
local checks = 0
local function check(value, message) checks = checks + 1; assert(value, message) end

s:event("ADDON_LOADED", "WhoWho"); p.Toggle()
local A, S = p.manual, p.Shell
S.addButton:Click(); S.editor.controls.formName:SetText("Ornek Val"); S.editor.controls.formSave:Click()
local id = S.selectedId
A.whoLookup.cancel()
local function refreshRoster() e.WhowhoPreviewDB.refreshReadyAt = 0; A.batchRefresh.run() end
local function item() A.refresh(); for _, r in ipairs(A.records) do if r.id == id then return r end end end

-- In the party: a Party report shows and Who is not needed.
party.party1 = {name="Ornek Val", guid="g1"}
refreshRoster()
check(item().presenceReport and item().presenceReport.source == "Party", "the Friend in the party carries a Party report")
local before = #sends
S.checkStatus:Click()
check(#sends == before, "a current Party report needs no Who")

-- Left the party; Guild and Recent Allies cannot be read, so nothing proves the Friend absent.
party.party1 = nil
config.time = 200
S.checkStatus:Click()
check(#sends == before + 1 and sends[#sends].name:find("Ornek", 1, true), "Check status sends a Who after the Friend left the party")
check(not (item().presenceReport and item().presenceReport.source == "Party"), "the Party report is gone once the Friend left")

-- Same through a Raid report that only a roster refresh produced.
A.whoLookup.cancel(); flush()
e.IsInRaid = function() return true end
e.GetNumGroupMembers = function() return party.raid1 and 1 or 0 end
party.raid1 = {name="Ornek Val", guid="g1"}
refreshRoster()
check(item().presenceReport and item().presenceReport.source == "Raid", "a Friend in the raid carries a Raid report")
party.raid1 = nil
config.time = 300
before = #sends
S.checkStatus:Click()
check(#sends == before + 1, "Check status sends a Who after the Friend left the raid")

-- An unreadable group proves nothing: the report stays and no Who is sent.
A.whoLookup.cancel(); flush()
e.IsInRaid = function() return false end
party.party1 = {name="Ornek Val", guid="g1"}
refreshRoster()
check(item().presenceReport and item().presenceReport.source == "Party", "back in the party, the report returns")
e.IsInRaid = function() return nil end
config.time = 400
before = #sends
S.checkStatus:Click()
check(#sends == before and item().presenceReport and item().presenceReport.source == "Party", "an unreadable group keeps the report and sends no Who")
-- An older cached Recent Allies report does not come back after the Party check and block Who.
do
    A.whoLookup.cancel(); flush()
    e.IsInRaid = function() return false end
    party.party1 = {name="Ornek Val", guid="g1"}
    A.targetCheck.roster[id], A.targetCheck.latest[id], A.relogRefresh.reports[id] = nil, nil, nil
    A.targetCheck.cached[id] = {id=id, region=3, name="Ornek Val", guid="g1", online=true, at=100}
    A.targetCheck.latest[id] = "cached"
    config.time = 500
    S.checkStatus:Click()
    check(item().presenceReport and item().presenceReport.source == "Party", "the Party check outranks the cached report")
    A.whoLookup.cancel(); flush()
    party.party1 = nil
    config.time = 600
    before = #sends
    S.checkStatus:Click()
    check(#sends == before + 1 and sends[#sends].name == "Ornek Val", "one Who is sent for the Friend who left the party")
    check(not (item().presenceReport and item().presenceReport.source == "Recent Allies"), "the older cached report stays hidden")
end

-- A later target check stays the latest evidence when the group report goes.
do
    local R = A.relogRefresh
    A.targetCheck.roster[id] = {source="Party", name="Ornek Val"}
    A.targetCheck.cached[id] = {id=id, region=3, name="Ornek Val", guid="g1", online=true, at=100}
    A.targetCheck.latest[id] = "target"
    R.groupLeft(id)
    check(A.targetCheck.roster[id] == nil and A.targetCheck.latest[id] == "target", "latest stays target")
    A.targetCheck.latest[id] = nil
end

-- Leaving the group clears Party and Raid reports only.
do
    local R = A.relogRefresh
    local kept = {source="Guild", online=true}
    R.reports[id] = {manual={source="Party", name="Ornek Val"}, Guild=kept, ["Recent Allies"]={source="Recent Allies"}}
    A.targetCheck.roster[id] = {source="Guild", name="Ornek Val"}
    R.groupLeft(id)
    check(R.reports[id].manual == nil and R.reports[id].Guild == kept and R.reports[id]["Recent Allies"], "Guild and Recent Allies reports stay")
    check(A.targetCheck.roster[id] and A.targetCheck.roster[id].source == "Guild", "a Guild roster entry stays")
    for _, source in ipairs({"Guild", "Recent Allies"}) do
        R.reports[id] = {manual={source=source}}
        R.groupLeft(id)
        check(R.reports[id].manual, "a " .. source .. " manual report stays")
    end
    R.reports[id], A.targetCheck.roster[id] = nil, nil
end

-- A fault while dropping the report cannot leave the check stuck busy.
do
    local R = A.relogRefresh
    A.whoLookup.cancel(); flush()
    local real = R.groupLeft
    R.groupLeft = function() error("fault") end
    party.party1 = nil
    config.time = 700
    local told, standard = {}, s.errorHandler
    s.errorHandler = function(err) told[#told + 1] = err end
    check(pcall(function() S.checkStatus:Click() end), "the fault does not escape Check status")
    s.errorHandler = standard
    check(#told == 1 and tostring(told[1]):find("fault", 1, true), "the fault is reported once")
    check(not A.targetCheck.busy, "the check is not left busy")
    R.groupLeft = real
end
-- A Friend saved in lowercase matches the capitalized game name; once it left, Check status sends exactly one Who for the saved spelling.
do
    A.whoLookup.cancel(); flush()
    local old
    for _, r in ipairs(A.records) do if r.id == id then old = r end end
    assert(A.delete(old))
    local lower = assert(A.store.add({fullName="ornek val", region=3, identityState="resolved", membership="friend", note="n"}, 90))
    id = lower.id
    A.refresh(); S.nav.friend:Click(); S.Select(item())
    A.targetCheck.roster[id], A.targetCheck.latest[id], A.relogRefresh.reports[id] = nil, nil, nil
    e.IsInRaid = function() return false end
    party.party1 = {name="Ornek Val", guid="g1"}
    config.time = 800
    S.checkStatus:Click()
    check(A.targetCheck.attempts[id].message == "Party report found." and item().presenceReport and item().presenceReport.source == "Party",
        "the capitalized party member matches the saved lowercase Friend")
    A.whoLookup.cancel(); flush()
    party.party1 = nil
    config.time = 900
    before = #sends
    S.checkStatus:Click()
    check(#sends == before + 1 and sends[#sends].name == "ornek val", "one Who is sent for the lowercase Friend who left the party")
    check(not (item().presenceReport and item().presenceReport.source == "Party"), "the Party report is gone")
end
check(s.forbiddenCalls == 0, "no forbidden action")
print("RESULT party-status-who " .. checks .. " passed; simulated, no client capability established")
