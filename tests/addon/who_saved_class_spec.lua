-- Simulated Who: the class and level a Who gave a typed Friend or Blacklist entry survive a reload,
-- below any guid-verified class. These cases do not establish in-game behavior.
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
e.Enum = { SocialWhoOrigin={Chat=2}, GameRule={IngameWhoListDisabled=5} }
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
s:event("PLAYER_ENTERING_WORLD", true, false)
local A, S = p.manual, p.Shell
local form = S.editor.controls
local function pick(id)
    for _, item in ipairs(A.records) do if item.id == id then S.Select(item); return item end end
end
local function answer(name, level, file)
    level = level or 41
    rows = {whoRow(name, level, file)}
    assert(chat(("[%d:%s]: Level %d Tauren Shaman - Stranglethorn Vale"):format(level, name, level)) and chat("1 players total"))
    flush()
    assert(not filter)
end
local function addFriend(name) -- the add check opens a Who that finds nothing
    rows = {}
    S.SetSection("friend")
    S.addButton:Click(); form.formName:SetText(name); form.formSave:Click()
    assert(filter and S.selected.fullName == name)
    assert(chat("0 players total")); flush()
    assert(not filter)
    return S.selected.id
end
local function whoFinds(name, level, file)
    S.checkStatus:Click()
    assert(filter, "the Who check starts")
    answer(name, level, file)
end
local function addBlacklist(name) -- the save starts the class lookup
    S.SetSection("blacklist")
    S.addButton:Click(); form.formName:SetText(name); form.reasonOptions.other:Click(); form.formSave:Click()
    assert(filter and S.selected.fullName == name)
    return S.selected.id
end
-- A /reload: a fresh client on the saved variables.
local function reloaded(db)
    local p2, s2, e2 = H.fresh(root, nil, nil, {region=3, time=config.time, db=db or e.WhowhoAddressBookDB})
    s2:event("ADDON_LOADED", "WhoWho"); p2.Toggle()
    local function find(name)
        for _, item in ipairs(p2.manual.records) do if item.fullName == name then return item end end
    end
    return find, p2, e2
end

-- Typed Friend: no row, then a row with a class.
local friend = "Aël Brunefeuille"
config.time = 100
local fid = addFriend(friend)
assert(A.store.get(fid).whoSeen == nil, "a Who without a row writes nothing")
config.time = 200
whoFinds(friend, 41)
local seen = A.store.get(fid).whoSeen
assert(seen and seen.class == "SHAMAN" and seen.level == 41 and seen.at == 200, "the Who class and level are saved on the record")
assert(A.store.get(fid).lastKnown == nil and A.store.get(fid).guid == nil, "no guid-verified evidence is invented")
do
    local find = reloaded()
    local item = find(friend)
    assert(item and item.class == "SHAMAN" and item.level == 41 and item.evidenceName == friend,
        "a typed Friend keeps the Who class and level after a reload")
end
config.time = 300
whoFinds(friend, 42, false) -- a row without a class token keeps the saved class and takes the new level
seen = A.store.get(fid).whoSeen
assert(seen.class == "SHAMAN" and seen.level == 42 and seen.at == 300)
config.time = 400
rows = {}
S.checkStatus:Click(); assert(chat("0 players total")); flush()
assert(A.store.get(fid).whoSeen.at == 300, "a later Who that finds nothing keeps the note")

-- A guid-verified class wins over the note, before and after a reload.
local verified = "Zoé Hautrive"
config.time = 500
local vid = addFriend(verified)
config.time = 600
whoFinds(verified, 41)
assert(A.store.observe(vid, 3, verified, "G-1", "Chat", 650, "MAGE", nil)); A.refresh(); pick(vid)
assert(S.selected.class == "MAGE" and S.selected.level == 41, "a saved class shows over the Who class; the Who level fills the gap")
assert(A.store.get(vid).whoSeen.class == "SHAMAN")
config.time = 700
whoFinds(verified, 41)
assert(S.selected.class == "MAGE" and A.store.get(vid).lastKnown.class.value == "MAGE", "a later Who never replaces the verified class")
do
    local find = reloaded()
    assert(find(verified).class == "MAGE", "the verified class still wins after a reload")
end

-- The same Who class is the fallback for Encounters and the Group lookups of the record.
do
    local known = A.encounterLedger.knownFor({region=3, name=friend, playerId=fid})
    assert(known and known.class.value == "SHAMAN", "Encounters read the Who class of a typed Friend")
    local verifiedKnown = A.encounterLedger.knownFor({region=3, name=verified, guid="G-1", playerId=vid})
    assert(verifiedKnown and verifiedKnown.class.value == "MAGE", "Encounters prefer the verified class")
end

-- Typed Blacklist entry.
local black = "Ïsolde Brumevent"
config.time = 1000
local bid = addBlacklist(black)
answer(black, 41, "SHAMAN")
assert(S.selected.blacklistWhoClass == "SHAMAN")
local note = A.store.get(bid).whoSeen
assert(note and note.class == "SHAMAN" and note.level == 41 and A.store.get(bid).lastKnown == nil,
    "a typed Blacklist entry saves the Who class on the record")
do
    local find, p2 = reloaded()
    local item = find(black)
    assert(item.blacklistWhoClass == "SHAMAN" and not item.blacklistSavedClass, "the Blacklist keeps the Who class after a reload")
    assert(not p2.manual.whoLookup.canCheckBlacklist(item), "a Blacklist entry with a Who class is not offered Who again")
end
assert(A.store.observeBlacklist(bid, {region=3, name=black, guid="G-2", source="Target", at=1100, class="MAGE"}))
A.refresh(); pick(bid)
assert(S.selected.blacklistSavedClass == "MAGE" and not S.selected.blacklistWhoClass, "a verified Blacklist class wins")
do
    local find = reloaded(A.store.export()) -- observeBlacklist wrote the live store only
    assert(find(black).blacklistSavedClass == "MAGE" and not find(black).blacklistWhoClass)
end

-- A Blacklist Who row without a class writes nothing.
local silent = "Ôrlane Vertepierre"
config.time = 1200
local sid = addBlacklist(silent)
answer(silent, 41, false)
assert(A.store.get(sid).whoSeen == nil and not S.selected.blacklistWhoClass, "no class, no note")

-- A Friend that moves to the Blacklist and back starts without the note; a re-added name starts clean.
assert(A.save(pick(fid), "blacklist", friend, "", nil, {"other"}, true))
assert(A.store.get(fid).membership == "blacklist" and A.store.get(fid).whoSeen == nil, "a move drops the Who note")
A.refresh()
do
    local item = pick(fid)
    assert(item.membership == "blacklist" and not item.blacklistWhoClass)
    assert(A.delete(item))
    config.time = 1300
    local again = addFriend(friend)
    assert(again ~= fid and A.store.get(again).whoSeen == nil and not pick(again).class, "a re-added name starts clean")
end

-- A deleted record gets no late write.
do
    local name = "Maëlys Boisclair"
    config.time = 1400
    local did = addFriend(name)
    config.time = 1500
    S.checkStatus:Click(); assert(filter)
    rows = {whoRow(name, 44)}
    assert(chat("[44:Maëlys Boisclair]: Level 44 Tauren Shaman - Stranglethorn Vale") and chat("1 players total"))
    local armed = true
    local achievements = p.Achievements
    p.Achievements = {report=function(fact)
        if armed and fact.kind == "roster" then armed = false end
    end}
    local gone = pick(did)
    assert(A.delete(gone)); flush()
    p.Achievements = achievements
    assert(not A.store.get(did), "the Friend is deleted before the Who settles")
    assert(not A.store.get(did) and pick(did) == nil)
    local candidate = A.store
    assert(select(2, candidate.observeWho(did, 3, name, 1500, "SHAMAN", 44)) == "stale_identity", "the store refuses a deleted record")
    assert(not A.observeWho(gone, "SHAMAN", 44, 1500, function() return true end), "a stale subject writes nothing")
    assert(select(2, A.store.observeWho(fid, 3, "Someone Else", 1500, "SHAMAN", 44)) ~= nil, "another name is refused")
end

-- Store rules: name fold, region, order of rows, partial rows.
do
    local store = A.store
    local name = "Océane Valbrume"
    config.time = 1600
    local oid = addFriend(name)
    assert(A.store.get(oid).whoSeen == nil)
    store = A.store
    assert(select(2, store.observeWho(oid, 3, name, 10, nil, nil)) == "invalid_observation", "nothing to save")
    assert(select(2, store.observeWho(oid, 3, name, 10, "bad token", 5)) == "invalid_observation")
    assert(select(2, store.observeWho(oid, 3, name, 10, "MAGE", 0)) == "invalid_observation")
    assert(select(2, store.observeWho(oid, 3, name, -1, "MAGE", 5)) == "invalid_observation")
    assert(select(2, store.observeWho(oid, 1, name, 10, "MAGE", 5)) == "stale_identity", "another region")
    assert(select(2, store.observeWho(oid, 3, "Another Name", 10, "MAGE", 5)) == "stale_identity", "another name")
    assert(store.observeWho(oid, 3, name:upper(), 10, "MAGE", 5), "the name fold matches")
    assert(select(2, A.store.observeWho(oid, 3, name, 9, "SHAMAN", 6)) == "stale_observation", "an older row is refused")
    assert(select(2, A.store.observeWho(oid, 3, name, 10, "MAGE", 5)) == "unchanged")
    assert(A.store.get(oid).whoSeen.at == 10)
end

-- Corrupt notes never reject the roster; an old save loads unchanged.
do
    config.time = 1700
    addFriend("Élodie Brumefeu")
    local db = A.store.export()
    local ids = {}
    for _, records in pairs(db.regions) do
        for id, record in pairs(records) do ids[#ids + 1] = {id=id, record=record} end
    end
    table.sort(ids, function(a, b) return a.id < b.id end)
    local variants = {
        {class="bad token", level=7, at=5},
        {class="MAGE", level="x", at=5},
        {class="MAGE", level=7, at=-1},
        "text",
        {class="MAGE", level=0/0, at=5},
        {class="MAGE", level=0, at=5},
    }
    assert(#ids >= #variants)
    for i, variant in ipairs(variants) do ids[i].record.whoSeen = variant end
    local _, p2 = reloaded(db)
    local store = p2.manual.store
    assert(store and #p2.manual.records == #ids, "a corrupt note never rejects the roster")
    local function note(i) return store.get(ids[i].id).whoSeen end
    assert(note(1) and note(1).level == 7 and not note(1).class, "an invalid class drops only the class")
    assert(note(2) and note(2).class == "MAGE" and not note(2).level, "an invalid level drops only the level")
    assert(not note(3) and not note(4) and not note(5), "a note without a valid time, of the wrong type or with a NaN is dropped")
    assert(note(6).class == "MAGE" and not note(6).level)
    for _, entry in ipairs(ids) do entry.record.whoSeen = nil end
    local _, p3 = reloaded(db)
    assert(p3.manual.store and #p3.manual.records == #ids and not p3.manual.store.get(ids[1].id).whoSeen,
        "a save without notes loads unchanged")
end

assert(s.forbiddenCalls == 0)
print("RESULT who_saved_class 60 passed in simulation")
