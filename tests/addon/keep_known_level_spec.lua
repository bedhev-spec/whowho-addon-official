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
local function whoRow(name)
    return { fullName=name, level=41, raceStr="Tauren", classStr="Shaman", area="Stranglethorn Vale",
        fullGuildName="", filename="SHAMAN" }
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
local function whoFinds(name)
    rows = {whoRow(name)}
    S.checkStatus:Click()
    assert(filter, "the Who check starts")
    assert(chat("[41:" .. name .. "]: Level 41 Tauren Shaman - Stranglethorn Vale") and chat("1 players total"))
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

-- A Friend with no guid cannot save the level; the session keeps it.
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

print("RESULT keep_known_level 21 passed in simulation")
