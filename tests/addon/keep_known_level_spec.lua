-- Simulated Who and Guild APIs: a later check without a level never erases a level already known.
local root = arg[1] or "."
local H = dofile(root .. "/tests/addon/harness.lua")
local config = {region=3, time=100}
local p, s, e = H.fresh(root, nil, nil, config)
local sends, timers, deferred = {}, {}, {}
local firstFrame = {}
local filter, rows = nil, {}
e.InCombatLockdown = function() return false end
e.UnitExists = function() return false end
e.UnitIsPlayer = e.UnitExists
e.Enum = { SocialWhoOrigin={Chat=2}, GameRule={IngameWhoListDisabled=5}, ClubMemberPresence={Online=1, Offline=2} }
e.C_GameRules = { IsGameRuleActive=function() return false end }
e.GetTime = function() return config.time end
e.date = function() return "2026-11-19 12:30" end
e.WHO_NUM_RESULTS = "%d players total"
e.WHO_TAG_EXACT = "x-"
e.C_NameUtil = { ReplaceSurnameSeparatorWithLinkSeparator=function(name) return (name:gsub(" ", "-")) end }
e.RAID_CLASS_COLORS = { SHAMAN={}, MAGE={} }
e.IsInRaid = function() return false end
e.GetNumSubgroupMembers = function() return 0 end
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
    AddMessageEventFilter=function(_, callback) filter = callback end,
    RemoveMessageEventFilter=function(_, callback) if filter == callback then filter = nil end end,
}
e.C_Timer = {
    NewTimer=function(_, callback)
        local handle = { callback=callback, Cancel=function(self) self.cancelled=true end }
        timers[#timers+1] = handle
        return handle
    end,
    After=function(_, callback) deferred[#deferred+1] = callback end,
}
local function flush()
    local callbacks = deferred
    deferred = {}
    for _, callback in ipairs(callbacks) do callback() end
end
local function chat(text) return filter and filter(firstFrame, "CHAT_MSG_SYSTEM", text) or false end
-- file=false: a row whose class has no usable token.
local function whoRow(name, level, file)
    return { fullName=name, level=level or 41, raceStr="Tauren", classStr="Shaman", area="Stranglethorn Vale",
        fullGuildName="", filename=file == false and "" or file or "SHAMAN" }
end

s:event("ADDON_LOADED", "WhoWho"); p.Toggle()
local A, S = p.manual, p.Shell
local form = S.editor.controls

-- Add a Friend; the add check opens a Who that finds nothing.
local function addFriend(name)
    rows = {}
    S.addButton:Click(); form.formName:SetText(name); form.formSave:Click()
    assert(filter and S.selected.fullName == name)
    assert(chat("0 players total")); flush()
    assert(not filter)
    return S.selected.id
end
local function select(id)
    for _, item in ipairs(A.records) do if item.id == id then S.Select(item); return item end end
end
local function whoFinds(name, level, file)
    level = level or 41
    rows = {whoRow(name, level, file)}
    S.checkStatus:Click()
    assert(filter, "the Who check starts")
    assert(chat(("[%d:%s]: Level %d Tauren Shaman - Stranglethorn Vale"):format(level, name, level)) and chat("1 players total"))
    flush()
    assert(not filter)
end

-- A Friend with a saved guid and class only: Who finds the level, then a new Who finds nothing.
local NAME = "Tyraël Lumenoire"
local id = addFriend(NAME)
assert(A.store.observe(id, 3, NAME, "G-1", "Chat", 90, "SHAMAN", nil)); A.refresh(); select(id)
assert(S.selected.class == "SHAMAN" and not S.selected.level)
config.time = 200
whoFinds(NAME)
assert(S.selected.level == 41, "the Who level shows")
assert(A.store.get(id).lastKnown.level.value == 41, "a Who level is saved for a Friend with a known guid")

config.time = 230
rows = {}
S.checkStatus:Click()
assert(filter and S.selected.level == 41, "starting a new Who keeps the known level")
assert(chat("0 players total")); flush()
assert(S.selected.level == 41 and S.selected.class == "SHAMAN", "a Who without a result keeps the known level")
config.time = 900
s:fire(S.window, "OnUpdate", 1)
assert(S.selected.level == 41, "an expired Who report keeps the known level")
do -- /reload: the saved level comes back.
    local p2, s2 = H.fresh(root, nil, nil, {region=3, time=1000, db=e.WhowhoAddressBookDB})
    s2:event("ADDON_LOADED", "WhoWho"); p2.Toggle()
    local found
    for _, item in ipairs(p2.manual.records) do if item.fullName == NAME then found = item end end
    assert(found and found.level == 41 and found.class == "SHAMAN", "the level survives a reload")
end

-- A Friend with no guid saves no lastKnown; the Who note on the record keeps the level (who_saved_class_spec).
config.time = 1100
local plain = "Aël Brunefeuille"
local pid = addFriend(plain)
config.time = 1200
whoFinds(plain)
assert(S.selected.level == 41 and A.store.get(pid).lastKnown == nil)
config.time = 1230
rows = {}
S.checkStatus:Click(); assert(chat("0 players total")); flush()
assert(S.selected.level == 41, "a Who without a result keeps the session level of an unidentified Friend")

-- Guild: a later report that does not name a level keeps the level of the earlier one.
local guildName = "Élan Brumebois"
config.time = 1300
local gid = addFriend(guildName)
assert(A.store.observe(gid, 3, guildName, "G-2", "Chat", 90, "MAGE", nil)); A.refresh()
local member = {name=guildName, guid="G-2", presence=1, classID=8, level=50}
e.C_CreatureInfo = { GetClassInfo=function() return {classFile="MAGE"} end }
e.C_Club = {
    GetGuildClubId=function() return 7 end,
    AreMembersReady=function() return true end,
    GetClubMembers=function() return {1} end,
    GetMemberInfo=function() return member end,
}
local record = select(gid)
config.time = 1400
assert(A.targetCheck.check(record) and A.targetCheck.roster[gid].level == 50)
member.presence, member.level = nil, nil
config.time = 1410
A.targetCheck.check(record)
assert(A.targetCheck.roster[gid] and A.targetCheck.roster[gid].level == 50,
    "a Guild report without presence or level keeps the earlier level")

-- Only the Who level is saved as lastKnown; the Who class is no guid-verified evidence.
local who = "Ïsolde Brumevent"
config.time = 1500
local wid = addFriend(who)
assert(A.store.observe(wid, 3, who, "G-3", "Recent Allies", 90, nil, nil, true)); A.refresh(); select(wid)
config.time = 1600
whoFinds(who)
assert(S.selected.class == "SHAMAN" and S.selected.level == 41)
assert(A.store.get(wid).lastKnown.level.value == 41 and A.store.get(wid).lastKnown.class == nil,
    "a Who class is shown but never saved as lastKnown")
assert(A.store.get(wid).whoSeen.class == "SHAMAN", "it is kept as a Who note instead")
config.time = 1650
whoFinds(who, 42, false)
assert(S.selected.level == 42 and S.selected.class == "SHAMAN", "a later Who row without a class token keeps the session class")
do -- Past the report lifetime only the kept class remains; it still carries its evidence name.
    local c = {}
    for k, v in pairs(S.selected) do c[k] = v end
    c.class, c.level, c.evidenceName = nil, nil, nil
    A.whoLookup.apply(c, 1650 + 100000)
    assert(c.class == "SHAMAN" and c.evidenceName == who, "a kept session class carries its evidence name")
end
-- Blacklist: the guild share reads only the saved class, so a Who class never reaches it.
assert(A.save(S.selected, "blacklist", who, "", nil, {"other"}, true)); assert(A.store.get(wid).membership == "blacklist" and A.store.get(wid).lastKnown.class == nil)
assert(A.move(select(wid)))
-- The saved Who note is a fact of the character, so it survives the move like lastKnown; session reports do not.
assert(S.Refresh and select(wid).membership == "friend" and select(wid).class == "SHAMAN" and select(wid).level == 42
    and not select(wid).presenceReport, "a Friend that left and came back keeps its Who note but no session report")
assert(A.store.observe(wid, 3, who, "G-3", "Chat", 1700, "MAGE", nil), "a Who class never blocks the Chat class fill")
A.refresh(); assert(select(wid).class == "MAGE")

-- A Who level (rank 0) never replaces a Target level (rank 2).
local target = "Zoé Hautrive"
config.time = 1800
local tid = addFriend(target)
assert(A.store.observe(tid, 3, target, "G-4", "Target", 90, "MAGE", 50)); A.refresh(); select(tid)
config.time = 1900
whoFinds(target, 41)
local level = A.store.get(tid).lastKnown.level
assert(level.value == 50 and level.source == "Target" and S.selected.level == 50, "Who does not overwrite a Target level")

-- What Who gave one subject never applies to another record, even with the same id.
config.time = 2000
select(pid)
whoFinds(plain, 41)
local mine = select(pid)
assert(mine.class == "SHAMAN" and mine.level == 41)
for _, change in ipairs({{guid="other"}, {fullName="Aël Bruneforêt"}, {membership="blacklist"}, {region=1}}) do
    local item = {}
    for k, v in pairs(mine) do item[k] = v end
    item.class, item.level, item.evidenceName = nil, nil, nil
    for k, v in pairs(change) do item[k] = v end
    A.whoLookup.apply(item, 2000)
    assert(not item.class and not item.level, "Who data does not apply to a different subject")
end

-- Reentry: a delete during the Who save leaves no report behind.
do
    local name = "Ôrlane Vertepierre"
    config.time = 2100
    local rid = addFriend(name)
    assert(A.store.observe(rid, 3, name, "G-9", "Chat", 90, "MAGE", nil)); A.refresh()
    local saved = select(rid)
    config.time = 2200
    rows = {whoRow(name, 44)}
    S.checkStatus:Click()
    assert(filter and chat(("[%d:%s]: Level %d Tauren Shaman - Stranglethorn Vale"):format(44, name, 44)) and chat("1 players total"))
    local armed = true
    local achievements = p.Achievements
    p.Achievements = {state=function() end, report=function(fact)
        if armed and fact.kind == "roster" then
            armed = false
            for _, item in ipairs(A.records) do if item.id == rid then A.delete(item) end end
        end
    end}
    flush()
    p.Achievements = achievements
    assert(not armed and not A.store.get(rid), "the Friend is deleted during the Who save")
    local ghost = {}
    for k, v in pairs(saved) do ghost[k] = v end
    ghost.class, ghost.level = nil, nil
    assert(A.whoLookup.apply(ghost, 2200) == nil, "no Who report is left for a deleted Friend")
end

-- Who is name-only (rank 0): it never replaces a Guild level, but fills a gap, replaces an older Who level and yields to Guild.
do
    local name = "Maëlys Boisclair"
    config.time = 2300
    local nid = addFriend(name)
    assert(A.store.observe(nid, 3, name, "G-5", "Guild", 90, nil, 50)); A.refresh(); select(nid)
    config.time = 2400
    whoFinds(name, 41)
    local saved = A.store.get(nid).lastKnown.level
    assert(saved.value == 50 and saved.source == "Guild" and S.selected.level == 50, "Who does not overwrite a Guild level")

    local other = "Océane Valbrume"
    config.time = 2500
    local oid = addFriend(other)
    assert(A.store.observe(oid, 3, other, "G-6", "Chat", 90, "SHAMAN", nil)); A.refresh(); select(oid)
    config.time = 2600
    whoFinds(other, 41)
    local first = A.store.get(oid).lastKnown.level
    assert(first.value == 41 and first.source == "Who", "Who fills a missing level")
    config.time = 2700
    whoFinds(other, 42)
    local second = A.store.get(oid).lastKnown.level
    assert(second.value == 42 and second.source == "Who", "a newer Who level replaces an older Who level")
    assert(A.store.observe(oid, 3, other, "G-6", "Guild", 2800, nil, 45), "a Guild level replaces a Who level")
    local third = A.store.get(oid).lastKnown.level
    assert(third.value == 45 and third.source == "Guild")

    local friend = "Anaïs Ventclair"
    config.time = 2900
    local fid = addFriend(friend)
    assert(A.store.observe(fid, 3, friend, "G-7", "Native Friends", 90, nil, 10)); A.refresh(); select(fid)
    config.time = 3000
    whoFinds(friend, 41)
    local kept = A.store.get(fid).lastKnown.level
    assert(kept.value == 10 and kept.source == "Native Friends", "Who does not overwrite a Native Friends level")
end

print("RESULT keep_known_level 40 passed in simulation")
