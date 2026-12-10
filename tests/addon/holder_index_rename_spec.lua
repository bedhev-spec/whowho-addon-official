-- The Guild holder index keeps each row's folded name key: a rename clears it, a rebuild folds no name twice, and the
-- index still follows new, loaded and swapped rows. Simulated; not in-game behavior.
local root = arg[1] or "."
local T = dofile(root .. "/tests/addon/banner_support.lua")(root)
local p, s, e, A = T.fresh()
local ledger = A.encounterLedger
local passed = 0
local function check(ok, msg) assert(ok, msg); passed = passed + 1 end
local function seen(name, guid, at, playerId)
    local id = assert(ledger.start({id=playerId or 1, guild=true, name=name, guid=guid}, 3, at))
    ledger.observe(id, true, false, 0, "Durotar", nil, false, false, nil, nil)
    ledger.stop(id, 0)
    return id
end

-- A saved Personal player met again under a new name: the stored row takes it and the index follows.
do
    local rec = assert(A.store.add({fullName="Villain Aaai", region=3, identityState="resolved", membership="blacklist",
        reasonIds={"other"}, note=""}, 100))
    assert(A.store.observeBlacklist(rec.id, {region=3, name="Villain Aaai", guid="G1", class="WARRIOR", faction="Horde",
        source="Target", at=100}))
    A.refresh()
    local id1 = assert(ledger.start({id=rec.id, name="Villain Aaai", guid="G1"}, 3, 100))
    ledger.observe(id1, true, false, 0, "Durotar", nil, false, false, nil, nil)
    ledger.stop(id1, 0)
    local before = ledger.holderChanges()
    check(ledger.guildRowClass(3, "Villain Bbbb", "MAGE") == "MAGE", "before the rename the new name has no known GUID")
    check(ledger.guildRowClass(3, "Villain Aaai", "MAGE") == "WARRIOR", "the old name finds the saved player")
    local id2 = assert(ledger.start({id=rec.id, name="Villain Bbbb", guid="G1"}, 3, 200))
    ledger.observe(id2, true, false, 5, "Durotar", nil, false, false, nil, nil)
    ledger.stop(id2, 5)
    local stored = e.WhowhoEncounterDB.regions[3]
    check(#stored == 1 and stored[1].name == "Villain Bbbb", "the stop merged into the stored row and renamed it")
    check(ledger.holderChanges() ~= before, "the holder count moved")
    check(ledger.guildRowClass(3, "Villain Bbbb", "MAGE") == "WARRIOR", "the Guild row of the new name now finds the saved player")
    check(ledger.guildRowClass(3, "Villain Aaai", "MAGE") == "WARRIOR", "and the old name still finds it by name")
end

-- A rebuild after a ledger change folds no name it has already folded.
do
    local Name = p.GuildBlacklistName
    local key, folds = Name.Key, 0
    Name.Key = function(...) folds = folds + 1; return key(...) end
    local function build() folds = 0; ledger.holderChanges(); return folds end
    local ok, err = pcall(function()
        seen("Count Alpha", "GC1", 1000); seen("Count Beta", "GC2", 1100); seen("Count Gamma", "GC3", 1200)
        build()
        local id = assert(ledger.start({id=1, guild=true, name="Count Delta", guid="GC4"}, 3, 1300))
        ledger.observe(id, true, false, 0, "Durotar", nil, false, false, nil, nil)
        check(build() == 1, "a new active row folds its name once: " .. tostring(folds))
        ledger.stop(id, 0)
        check(build() == 0, "a rebuild after the stop folds nothing again: " .. tostring(folds))
        check(build() == 0, "and an unchanged ledger does not rebuild")
    end)
    Name.Key = key
    assert(ok, err)
end

-- New, loaded and swapped rows enter the index under their own names; a swap forgets the old rows.
do
    seen("Fresh Active", "GF1", 2000)
    assert(ledger.cacheGuildClass(3, "Fresh Active", "MAGE", "GX", 1500))
    check(ledger.guildRowClass(3, "Fresh Active", nil) == nil, "a new row's GUID rules out a cache entry of another GUID")
    local before = ledger.holderChanges()
    local function row(id, name, guid, at)
        return {id=id, playerId=1, region=3, name=name, guid=guid, startedAt=at, lastObservedAt=at, endedAt=at, target=true}
    end
    local function load(rows, nextId)
        local db = {version=1, nextId=nextId, regions={[3]=rows}}
        ledger.init(db)
        return e.WhowhoEncounterDB == db
    end
    assert(load({row(1, "Load Alpha", "GL1", ledger.now()), row(2, "Load Beta", "GL2", ledger.now())}, 3), "setup: the load is accepted")
    local after = ledger.holderChanges()
    check(after ~= before, "a loaded db changes the holders")
    e.WhowhoEncounterDB.guildClasses = {}
    local cached = ledger.cacheGuildClass(3, "Load Alpha", "MAGE", "GL1", ledger.now())
    check(cached and ledger.guildRowClass(3, "Load Alpha", nil) == "MAGE", "a loaded row's name stands for its GUID")
    check(ledger.guildRowClass(3, "Load Alpha", nil, "GL9") == nil, "another GUID does not take that class")
    assert(load({row(7, "Swap Gamma", "GS1", ledger.now())}, 8), "setup: the swap is accepted")
    e.WhowhoEncounterDB.guildClasses = {}
    ledger.cacheGuildClass(3, "Load Alpha", "MAGE", "GL1", ledger.now())
    ledger.cacheGuildClass(3, "Swap Gamma", "PRIEST", "GS1", ledger.now())
    check(ledger.guildRowClass(3, "Swap Gamma", nil) == "PRIEST", "a swapped db indexes its own rows")
    check(ledger.guildRowClass(3, "Load Alpha", nil, nil) == "MAGE", "a cached class still shows without an index entry")
    check(ledger.guildRowClass(3, "Load Alpha", nil, "GL1") == "MAGE" and ledger.guildRowClass(3, "Load Beta", nil) == nil,
        "the old rows' GUIDs are not reused")
end

-- A row whose name gives no key changes nothing: the load refuses it, and an active one is skipped.
do
    local bad = {id=1, playerId=1, region=3, name="Solo", guid="GB1", startedAt=1, lastObservedAt=1, endedAt=1, target=true}
    local kept = e.WhowhoEncounterDB
    ledger.init({version=1, nextId=2, regions={[3]={bad}}})
    check(e.WhowhoEncounterDB == kept, "the load refuses a one-part name")
    local before = ledger.holderChanges()
    local id = assert(ledger.start({id=1, guild=true, name="Solo", guid="GB2"}, 3, 3000))
    check(ledger.holderChanges() == before and ledger.holderChanges() == before, "an active row without a key does not move the holders")
    -- The index cached "no key" for the row: a class read of it must still cache nothing.
    local function count() local n = 0; for _ in pairs(e.WhowhoEncounterDB.guildClasses) do n = n + 1 end return n end
    local revision, entries = ledger.classRevision(), count()
    ledger.observe(id, true, false, 1, "Durotar", nil, false, false, "MAGE", nil)
    check(ledger.classRevision() == revision and count() == entries and e.WhowhoEncounterDB.guildClasses[false] == nil,
        "a class read of a row without a key caches nothing")
    ledger.stop(id, 0)
    check(ledger.holderChanges() == before, "and neither does its stop")
end

print("RESULT holder_index_rename " .. passed .. " passed")
