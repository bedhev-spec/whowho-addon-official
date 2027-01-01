-- While a Friend's Who is out, its status stays as before the check; "Unknown" waits for the answer.
-- Simulated Who, Recent Allies and widget APIs; not proof of client behavior.
local root = arg[1] or "."
local H = dofile(root .. "/tests/addon/harness.lua")
local config = {region=3, time=100}
local p, s, e = H.answered(root, nil, nil, config)
local sends, timers, deferred = {}, {}, {}
local filter, rows, target, ally = nil, {}, nil, nil
e.InCombatLockdown = function() return false end
e.C_Secrets = {ShouldUnitIdentityBeSecret=function() return false end}
e.IsInRaid = function() return false end
e.GetNumSubgroupMembers = function() return 0 end
e.UnitExists = function(unit) return unit == "player" or unit == "target" and target ~= nil end
e.UnitIsPlayer = e.UnitExists
e.UnitIsUnit = function() return false end
e.GetUnitName = function() return target and target.fullName end
e.UnitGUID = function() return target and target.guid end
e.UnitClass = function() return "Mage", "MAGE" end
e.UnitLevel = function() return 42 end
e.UnitIsConnected = function() return true end
e.Enum = { SocialWhoOrigin={Chat=2}, GameRule={IngameWhoListDisabled=5} }
e.C_GameRules = { IsGameRuleActive=function() return false end }
e.GetTime = function() return config.time end
e.date = function() return "2026-11-19 12:30" end
e.WHO_NUM_RESULTS = "%d players total"
e.RAID_CLASS_COLORS = { SHAMAN={} }
e.C_RecentAllies = {IsSystemSupported=function() return true end, IsSystemEnabled=function() return true end,
    IsRecentAllyDataReady=function() return true end, GetRecentAllies=function() return {} end,
    GetRecentAllyByFullName=function() return ally end}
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
        local handle = { callback=callback, Cancel=function() end }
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
local frame = {}
local function chat(text) return filter and filter(frame, "CHAT_MSG_SYSTEM", text) or false end
local checks = 0
local function check(value, message) checks = checks + 1; assert(value, message) end

s:event("ADDON_LOADED", "WhoWho"); p.Toggle()
local A, S = p.manual, p.Shell
S.addButton:Click(); S.editor.controls.formName:SetText("Ornek Val"); S.editor.controls.formSave:Click()
local id = S.selectedId
A.whoLookup.cancel()
A.whoLookup.enterWorld()
local other = assert(A.store.add({fullName="Other Person", region=3, identityState="resolved", membership="friend", note=""}, 100)).id
A.refresh()

local function row(wanted)
    for _, item in ipairs(A.records) do if item.id == (wanted or id) then return item end end
end
local function inFilter(caption)
    for _, item in ipairs(p.RosterModel.Filter(A.records, {section="friend", statusFilter=caption})) do
        if item.id == id then return true end
    end
    return false
end
-- The list row, the detail value and the status filter all read the same status.
local function shows(caption, message)
    local _, got = p.RosterModel.Presence(row())
    check(got == caption, message .. ": model " .. got)
    check(select(2, p.RosterModel.Presence(row(other))) == "Unknown", message .. ": the other Friend is untouched")
    check(S.detail.current:GetText() == p.L(caption), message .. ": detail " .. tostring(S.detail.current:GetText()))
    check(S.rows[1].record.id == id and S.rows[1].status:GetText() == p.L(caption),
        message .. ": list " .. tostring(S.rows[1].status:GetText()))
    for _, choice in ipairs(p.RosterModel.presenceChoices) do
        check(inFilter(choice) == (choice == caption), message .. ": filter " .. choice)
    end
end
local function start()
    config.time = config.time + 20
    local before = #sends
    S.checkStatus:Click()
    check(#sends == before + 1 and filter, "the check sends a Who")
    check(S.detail.attempt:GetText() == p.L("Checking Who…") and S.footer:GetText() == p.L("Checking Who…"),
        "the progress text shows")
end
local function noMatch() config.time = config.time + 2; rows = {}; chat("0 players total"); flush() end
local function match()
    config.time = config.time + 2
    rows = {{fullName="Ornek Val", level=41, raceStr="Tauren", classStr="Shaman", area="Stranglethorn Vale",
        fullGuildName="", filename="SHAMAN"}}
    chat("[41:Ornek Val]: Level 41 Tauren Shaman - Stranglethorn Vale"); chat("1 players total"); flush()
end
local function ended(caption, message)
    check(not filter and not A.whoLookup.running(id), message .. ": the Who ended")
    check(row().beforeWho == nil, message .. ": nothing is held")
    shows(caption, message)
end

-- Never seen: "Unknown" stays "Unknown".
shows("Unknown", "fresh Friend")
start(); shows("Unknown", "fresh Friend waiting"); match(); ended("Seen online", "first match")

-- "Seen online" (from a Who) survives the wait, then each kind of ending decides.
local function fromSeen(finishIt, after, message)
    local state, _, when = p.RosterModel.Presence(row())
    start(); shows("Seen online", message .. " waiting")
    local held, _, heldWhen = p.RosterModel.Presence(row())
    check(held == state and heldWhen == when, message .. ": the whole earlier status is held")
    finishIt(); ended(after, message)
    if after ~= "Seen online" then start(); match(); ended("Seen online", message .. " restore") end
end
fromSeen(match, "Seen online", "match")
-- The last Who proved a time online, so an absence afterwards still reads "Unknown".
fromSeen(noMatch, "Unknown", "empty answer")
fromSeen(function() timers[#timers].callback() end, "Unknown", "timeout")
fromSeen(function() e.C_FriendList.SendWho("Second Person", 2); shows("Seen online", "taken over, not settled"); flush() end,
    "Unknown", "another search")
fromSeen(function() s:event("PLAYER_REGEN_DISABLED") end, "Unknown", "combat")
fromSeen(function() s:event("PLAYER_LEAVING_WORLD"); s:event("PLAYER_ENTERING_WORLD") end, "Unknown", "world exit")

-- An interrupted search whose deferred settle never ran holds until its timer.
start()
local after = e.C_Timer.After
e.C_Timer.After = function() error("no deferral") end
e.C_FriendList.SendWho("Second Person", 2)
e.C_Timer.After = after
A.refresh(); S.Refresh(); shows("Seen online", "interrupted, still pending")
timers[#timers].callback(); ended("Unknown", "interrupted timer")
start(); match()

-- A second click during the wait changes nothing.
start()
S.checkStatus:Click()
check(S.footer:GetText() == p.L("Who check already running."), "second click is refused")
shows("Seen online", "second click")
noMatch(); ended("Unknown", "after second click")

-- A check that sends no Who (cooldown) shows its result at once.
start(); match()
local before = #sends
config.time = config.time + 3
S.checkStatus:Click()
check(#sends == before, "cooldown sends nothing")
ended("Unknown", "cooldown check")

-- The check loses its subject (a new attempt during the wait): the held status still goes at the end.
for index, finishIt in ipairs({noMatch, match, function() timers[#timers].callback() end}) do
    start(); match(); start()
    A.targetCheck.check(row()); S.Refresh()
    shows("Seen online", "new attempt " .. index .. " waiting")
    finishIt(); ended("Unknown", "new attempt " .. index)
end

-- Lost while the accepted answer is stamped, and while it is saved.
for index, hook in ipairs({{e, "date"}, {A, "noteOnline"}}) do
    start(); match(); start()
    local owner, key = hook[1], hook[2]
    local plain = owner[key]
    owner[key] = function(...) A.targetCheck.attempts[id] = {id=id}; return plain(...) end
    match()
    owner[key] = plain
    check(row().beforeWho == nil, "lost during the answer " .. index .. ": rows rebuilt")
    local _, painted = p.RosterModel.Presence(row())
    check(S.rows[1].status:GetText() == p.L(painted), "lost during the answer " .. index .. ": list repainted")
end

-- A throw after the request is pending releases the held status.
start(); match()
config.time = config.time + 20
local get, thrown = A.store.get, false
A.store.get = function(...)
    if filter and not thrown then thrown = true; error("store failed") end
    return get(...)
end
check(not pcall(A.checkFriend, row()) and thrown, "the throw reaches the caller")
A.store.get = get
S.Refresh(); ended("Unknown", "throw")

-- New evidence during the wait shows at once.
start(); match(); start()
target = {fullName="Ornek Val", guid="guid-ornek"}
A.targetCheck.check(row()); S.Refresh()
shows("Seen online", "targeted during the wait")
target = nil
noMatch()

-- "Offline" before: held through the wait, over the absence the new check notes.
config.time = config.time + 1000
ally = {characterData={fullName="Ornek Val", guid="guid-ornek"}, stateData={isOnline=false}}
config.time = config.time + 20; S.checkStatus:Click(); flush()
if filter then noMatch() end
ally = nil
shows("Offline", "Recent Allies offline")
start(); shows("Offline", "offline waiting"); noMatch(); ended("Unknown", "offline then empty")

-- An online report during the wait replaces a held "Offline".
config.time = config.time + 20
ally = {characterData={fullName="Ornek Val", guid="guid-ornek"}, stateData={isOnline=false}}
S.checkStatus:Click(); if filter then noMatch() end
ally = nil
start(); shows("Offline", "offline held again")
ally = {characterData={fullName="Ornek Val", guid="guid-ornek"}, stateData={isOnline=true}}
config.time = config.time + 1
A.targetCheck.check(row()); S.Refresh()
shows("Seen online", "online report during the wait")
ally = nil
noMatch()

-- A login report "Offline" the check retires, with no absence noted (unreadable group member): the older saved
-- online time is no news and waits too; a newer one shows at once.
config.time = config.time + 1000
local club, member = 5, true
e.Enum.ClubMemberPresence = {Online=1, Offline=3, Away=4, Busy=5, OnlineMobile=2, Unknown=0}
e.C_Club = {GetGuildClubId=function() return club end, AreMembersReady=function() return true end,
    GetClubMembers=function() return member and {1} or {} end,
    GetMemberInfo=function() return {name="Ornek Val", guid="guid-ornek", presence=3, classID=8, level=40} end}
A.targetCheck.forget(id)
A.noteOnline(id, 3, "Ornek Val", "guid-ornek", config.time - 500)
check(A.observe(row(), "guid-ornek", "Guild", config.time - 100, nil, nil, function() return true end, club), "guild hint")
A.relogRefresh.attempt("Guild", function() return true end)
A.refresh(); S.Refresh()
shows("Offline", "login report")
member = false
local unitExists = e.UnitExists
e.GetNumSubgroupMembers = function() return 1 end
e.UnitExists = function(unit) if unit == "party1" then return nil end return unitExists(unit) end
start(); shows("Offline", "retired report waiting")
do
    local own = {}
    for key, value in pairs(row()) do if key ~= "beforeWho" then own[key] = value end end
    local _, got, when = p.RosterModel.Presence(own)
    check(got == "Seen online" and when == row().onlineAt, "the row itself fell back to the saved time")
end
config.time = config.time + 1
A.noteOnline(id, 3, "Ornek Val", "guid-ornek", config.time); A.refresh(); S.Refresh()
shows("Seen online", "newer online time during the wait")
noMatch(); ended("Seen online", "after the retired report")
e.GetNumSubgroupMembers = function() return 0 end
e.UnitExists = unitExists

-- A Friend deleted while its Who is out leaves the other rows building.
start()
check(A.delete(row()), "delete during the wait")
A.refresh()
check(row(other) and row(other).beforeWho == nil, "the other Friend still builds")
noMatch()
check(not filter, "the dropped Who ended")

-- A sighting during the wait carries its own date: news, shown at once over the earlier "Unknown".
e.C_Club = nil
id = assert(A.store.add({fullName="Aran Val", region=3, identityState="resolved", membership="friend", note=""}, 100)).id
A.refresh(); S.Refresh(); S.Select(row())
start(); shows("Unknown", "never seen, waiting")
target = {fullName="Aran Val", guid="guid-aran"}
A.targetCheck.check(row()); S.Refresh()
shows("Seen online", "sighted during the wait")
target = nil
noMatch(); ended("Seen online", "sighted, then an empty answer")

-- One level only: an earlier row that was itself held is not followed.
local unknown = {membership="friend", identityState="resolved"}
local middle = {membership="friend", identityState="resolved", beforeWho={membership="friend", identityState="resolved", onlineAt=5}}
unknown.beforeWho = middle
check(select(2, p.RosterModel.Presence(unknown)) == "Unknown", "no chain")
check(select(3, p.RosterModel.Presence(middle)) == 5, "the held date")
local reported = {membership="friend", identityState="resolved", beforeWho=unknown,
    presenceReport={kind="listed", online=false}}
check(select(2, p.RosterModel.Presence(reported)) == "Offline", "an undated report is news with no saved time")
check(select(2, p.RosterModel.Presence(middle, {status="away"})) == "Away", "a live Battle.net status is not replaced")

check(s.forbiddenCalls == 0, "no forbidden calls")
print("RESULT status-during-check " .. checks .. " passed; simulated, no client capability established")
