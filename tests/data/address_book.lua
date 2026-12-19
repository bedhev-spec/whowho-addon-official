local book = assert(loadfile("WhoWho/AddressBook.lua"))()
local checks = 0
local function check(value, message) checks = checks + 1; assert(value, message) end
local function reject(operation, expected) local value, errorValue = operation(); check(value == nil and errorValue == expected, expected) end
local store = assert(book.open())
local function add(name, region, guid, extra)
    local input = extra or {}
    input.fullName, input.region, input.guid = name, region, guid
    input.identityState, input.membership = "resolved", input.membership or "friend"
    return store.add(input, 100)
end
local first = assert(add("Élan Amber", 3, "guid-a", { note = "original", reasonIds = { "r1" }, incidentRefs = { "i1" } }))
local other = assert(add("Élan Silver", 3, "guid-b"))
local cross = assert(add("Élan Amber", 4, "guid-a"))
local external = { fullName = "Alias Cedar", region = 3, identityState = "resolved", membership = "friend", reasonIds = { "safe" } }
local isolated = assert(store.add(external, 100))
external.reasonIds[1] = "changed"
check(assert(store.get(isolated.id)).reasonIds[1] == "safe", "add input isolation")
check(first.id ~= other.id and other.id ~= cross.id, "stable unique ids")
check(assert(store.find(3, "Élan Amber")).id == first.id, "same region shared lookup")
check(assert(store.find(4, "Élan Amber")).id == cross.id, "separate region")
reject(function() return store.find(3, "élan Amber") end, "not_found")
reject(function() return add("Élan Amber", 3, "guid-a", { note = "overwrite", membership = "blacklist", reasonIds = { "other" } }) end, "duplicate")
reject(function() return add("Élan Amber", 3, "guid-new") end, "conflict")
reject(function() return add("New Cedar", 3, "guid-a") end, "conflict")
reject(function() return store.find(3, "Élan Amber", "guid-b") end, "conflict")
local byOwn = assert(store.findByGuid(3, "guid-a"))
check(byOwn.id == first.id and assert(store.findByGuid(4, "guid-a")).id == cross.id, "findByGuid reads the own guid per region")
byOwn.note = "mutated"
check(store.get(first.id).note == "original", "findByGuid returns a copy")
reject(function() return store.findByGuid(3, "guid-none") end, "not_found")
reject(function() return store.findByGuid(nil, "guid-a") end, "invalid_identity")
reject(function() return store.findByGuid(0/0, "guid-a") end, "invalid_identity")
reject(function() return store.findByGuid(3, nil) end, "invalid_identity")
local seen = assert(store.add({ fullName = "Élan Seen", region = 3, identityState = "resolved", membership = "friend" }, 100))
reject(function() return store.findByGuid(3, "guid-seen") end, "not_found")
check(store.observe(seen.id, 3, seen.fullName, "guid-seen", "Target", 101, "MAGE"), "observe saves a lastKnown guid")
check(assert(store.findByGuid(3, "guid-seen")).id == seen.id and store.get(seen.id).guid == nil, "findByGuid reads a lastKnown guid")
local unchanged = assert(store.get(first.id))
check(unchanged.note == "original" and unchanged.membership == "friend", "duplicates cannot edit or move")
local draft = assert(store.add({ fullName = "Élan", identityState = "unresolved", membership = "friend" }, 100))
local active = assert(store.activeRecords(3))
check(active[first.id].region == 3 and active[draft.id].identityState == "unresolved" and active[cross.id] == nil,
    "active snapshot includes only the selected region and global drafts")
active[first.id].reasonIds[1], active[draft.id].fullName = "mutated", "Changed"
active[other.id] = nil
check(store.get(first.id).reasonIds[1] == "r1" and store.get(draft.id).fullName == "Élan" and store.get(other.id),
    "active snapshot changes cannot mutate saved records")
local unused = assert(store.activeRecords("unused"))
check(unused[draft.id] and next(unused, draft.id) == nil and next(unused) == draft.id, "unused region has only global drafts")
reject(function() return store.activeRecords(nil) end, "invalid_region")
reject(function() return store.activeRecords(0/0) end, "invalid_region")
local function ids(source, scope)
    local seen = {}
    check(source.eachActive(scope, function(record) seen[#seen + 1] = record.id end) == true, "iteration completes")
    table.sort(seen)
    return table.concat(seen, ",")
end
local expected = {}
for id in pairs(assert(store.activeRecords(3))) do expected[#expected + 1] = id end
table.sort(expected)
check(ids(store, 3) == table.concat(expected, ","), "eachActive visits the selected region and global drafts")
check(ids(store, "unused") == tostring(draft.id), "eachActive on an unused region visits only drafts")
reject(function() return store.eachActive(nil, error) end, "invalid_region")
reject(function() return store.eachActive(0/0, error) end, "invalid_region")
local visits = 0
check(store.eachActive(3, function() visits = visits + 1; return false end) == false and visits == 1, "eachActive stops on false")
local copied = assert(book.open(store.export()))
visits = 0
copied.eachActive(3, function()
    visits = visits + 1
    if visits > #expected then return false end
    for i = 1, 20 do copied.add({fullName="Late N" .. visits .. "x" .. i, region=3, identityState="resolved", membership="friend"}, 100) end
end)
check(visits == #expected, "records added while iterating are not visited")
reject(function() return store.find(3, "Élan") end, "not_found")
reject(function() return store.resolve(draft.id, 3, "Élan Amber", "guid-new", 110) end, "conflict")
check(assert(store.get(draft.id)).identityState == "unresolved", "failed resolution atomic")
check(assert(store.resolve(draft.id, 3, "Élan Copper", "guid-c", 110)).id == draft.id, "explicit resolution preserves id")
check(assert(store.find(3, "Élan Copper", "guid-c")).updatedAt == 110, "resolved index and timestamp")
reject(function() return store.move(first.id, "blacklist", 120) end, "invalid_reasons")
check(assert(store.get(first.id)).membership == "friend", "failed move leaves record unchanged")
reject(function() return add("Invalid Cedar", 3, nil, { membership = "blacklist", reasonIds = { "unknown" } }) end, "invalid_reasons")
local sparse = { [2]="sabotage", [3]="ninja_looting", [4]="camping" }
reject(function() return add("Sparse Cedar", 3, nil, { membership = "blacklist", reasonIds = sparse }) end, "invalid_reasons")
reject(function() return store.move(first.id, "blacklist", 120, sparse) end, "invalid_reasons")
check(assert(store.get(first.id)).membership == "friend", "sparse move cannot mutate entry")
local moved = assert(store.move(first.id, "blacklist", 120, { "other" }))
check(moved.createdAt == 100 and moved.updatedAt == 120, "move timestamps")
check(moved.note == "original" and moved.reasonIds[1] == "other" and moved.incidentRefs[1] == "i1", "move preserves metadata")
moved.reasonIds[1] = "mutated"
check(assert(store.get(first.id)).reasonIds[1] == "other", "output isolation")
reject(function() return store.edit(first.id, { note = "lost", reasonIds = {} }, 125) end, "invalid_reasons")
check(assert(store.get(first.id)).note == "original", "invalid reason edit rolls back note")
local updated = assert(store.edit(first.id, { reasonIds = { "griefing", "other" } }, 125))
check(updated.note == "original" and updated.incidentRefs[1] == "i1" and #updated.reasonIds == 2, "reason-only edit preserves note and history")
assert(store.edit(first.id, { reasonIds = { "other" } }, 126))
local changes = { role = "HEALER", note = string.rep("é", 256) }
check(assert(store.edit(first.id, changes, 130)).role == "HEALER", "valid scalar note")
reject(function() return store.edit(first.id, { role = "TANK", note = string.rep("a", 257) }, 140) end, "invalid_edit")
reject(function() return store.edit(first.id, { note = string.char(0xED, 0xA0, 0x80) }, 140) end, "invalid_edit")
reject(function() return store.move(first.id, "friend", 129) end, "invalid_timestamp")
reject(function() return store.edit(first.id, { role = "TANK" }, 0/0) end, "invalid_timestamp")
check(assert(store.get(first.id)).role == "HEALER", "edit failure atomic")
check(assert(store.get(first.id)).updatedAt == 130, "failed timestamp operations atomic")
check(assert(store.edit(first.id, { role = false, note = false }, 140)).note == nil, "clear optional fields")
local exported = store.export()
exported.regions[3][first.id].reasonIds[1] = "outside"
check(assert(store.get(first.id)).reasonIds[1] == "other", "export isolation")
local saved = store.export()
check(saved.byId == nil and saved.byName == nil and saved.byGuid == nil, "indexes excluded from export")
local reopened = assert(book.open(saved))
check(assert(reopened.find(3, "Élan Copper", "guid-c")).id == draft.id, "indexes rebuilt on open")
reject(function() return reopened.find(3, "Élan Copper", "guid-a") end, "conflict")
saved.regions[3][first.id].reasonIds[1] = "changed after open"
check(assert(reopened.get(first.id)).reasonIds[1] == "other", "input isolation")
check(assert(book.open(reopened.export())).get(first.id).membership == "blacklist", "repeated roundtrip")
local legacy = reopened.export(); legacy.regions[3][first.id].reasonIds = { "unknown" }
local legacyStore = assert(book.open(legacy))
reject(function() return legacyStore.edit(first.id, { note = "changed" }, 140) end, "invalid_reasons")
check(assert(legacyStore.get(first.id)).reasonIds[1] == "unknown", "unknown legacy reason preserved")
check(assert(legacyStore.edit(first.id, { reasonIds = { "other" } }, 140)).reasonIds[1] == "other", "explicit recovery")
legacy.regions[3][first.id].reasonIds = sparse
local sparseLegacy = assert(book.open(legacy))
reject(function() return sparseLegacy.edit(first.id, { note = "changed" }, 140) end, "invalid_reasons")
check(assert(sparseLegacy.get(first.id)).reasonIds[2] == "sabotage", "sparse legacy data retained on failure")
check(assert(sparseLegacy.edit(first.id, { reasonIds = { "other" } }, 140)).reasonIds[1] == "other", "sparse legacy data recovered explicitly")
local future = { schemaVersion = 999, regions = { preserved = true } }
reject(function() return book.open(future) end, "unsupported_version")
check(future.regions.preserved, "future input retained")
local invalid = { schemaVersion = 1, nextId = 1, regions = {}, drafts = { broken = true } }
reject(function() return book.open(invalid) end, "invalid_data")
check(invalid.drafts.broken, "invalid input retained")
local missingTime = store.export(); missingTime.regions[3][first.id].createdAt = nil
missingTime.regions[3][first.id].note = "recoverable sentinel"
reject(function() return book.open(missingTime) end, "invalid_data")
check(missingTime.regions[3][first.id].note == "recoverable sentinel", "invalid current data preserved")
local cyclic = {}; cyclic.self = cyclic
reject(function() return store.add({ fullName = "Example Cedar", identityState = "resolved", region = 3, membership = "friend", extra = cyclic }, 100) end, "invalid_record")
reject(function() return store.add({ fullName = "Example Cedar", identityState = "resolved", region = 3, membership = "friend", extra = function() end }, 100) end, "invalid_record")
reject(function() return store.add({ fullName = "Example Cedar", identityState = "resolved", region = 3, membership = "friend", extra = coroutine.create(function() end) }, 100) end, "invalid_record")
reject(function() return store.add({ fullName = "Example Cedar", identityState = "resolved", region = 3, membership = "friend" }, math.huge) end, "invalid_record")
reject(function() return book.open({ schemaVersion = 1, nextId = 1, regions = {}, drafts = {}, bad = 0/0 }) end, "invalid_data")
reject(function() return book.open(setmetatable({}, {})) end, "invalid_data")
reject(function() return store.delete(first.id, 3, "Wrong Name", "guid-a") end, "stale_identity")
check(store.delete(first.id, 3, "Élan Amber", "guid-a"), "explicit delete")
reject(function() return store.find(3, "Élan Amber", "guid-a") end, "not_found")
local archived = store.export().archived[first.id]
check(archived.fullName == "Élan Amber" and archived.reasonIds[1] == "other" and archived.incidentRefs[1] == "i1", "history identity and references retained")
check(archived.note == nil and archived.role == nil and archived.membership == nil, "active details removed")
local restored = assert(book.open(store.export()))
check(restored.export().archived[first.id].incidentRefs[1] == "i1", "archive survives reopen")
local replacement = assert(add("Élan Amber", 3, "guid-a"))
check(replacement.id ~= first.id and replacement.note == nil, "re-add is new identity without old note")
reject(function() return store.delete(first.id, 3, "Élan Amber", "guid-a") end, "stale_identity")
check(assert(store.find(3, "Élan Amber")).id == replacement.id, "stale delete cannot remove replacement")
local badArchive = store.export(); badArchive.archived[first.id].note = "bad"
reject(function() return book.open(badArchive) end, "invalid_data")
check(badArchive.archived[first.id].note == "bad", "malformed archive retained for recovery")
local evidence = assert(book.open())
local hintFriend = assert(evidence.add({fullName="Hint North",region=3,identityState="resolved",membership="friend"},100))
check(evidence.observe(hintFriend.id,3,hintFriend.fullName,"hint-guid","Recent Allies",101,nil,nil,true), "hint-only cache evidence saved")
check(evidence.observe(hintFriend.id,3,hintFriend.fullName,"hint-guid","Guild",102,nil,nil,5), "hint-only guild evidence saved")
check(evidence.observe(hintFriend.id,3,hintFriend.fullName,"hint-guid","Guild",103,nil,nil,6), "new guild scope replaces old")
local hints=assert(assert(book.open(evidence.export())).get(hintFriend.id)).lastKnown
check(hints.guid=="hint-guid" and hints.sources.guild.clubId==6 and hints.sources.guild.at==103 and hints.sources.recentAlliesAt==101, "hints survive reload with identity")
reject(function() return evidence.observe(hintFriend.id,3,hintFriend.fullName,"wrong","Guild",104,nil,nil,6) end, "conflict")
reject(function() return evidence.observe(hintFriend.id,3,hintFriend.fullName,"hint-guid","Party",104,nil,nil,6) end, "invalid_observation")
reject(function() return evidence.guildAbsent(hintFriend.id,3,hintFriend.fullName,"hint-guid",5,104) end, "stale_identity")
reject(function() return evidence.guildAbsent(hintFriend.id,3,hintFriend.fullName,"hint-guid",6,103) end, "stale_observation")
check(evidence.guildAbsent(hintFriend.id,3,hintFriend.fullName,"hint-guid",6,104), "guild absence saved")
hints=assert(assert(book.open(evidence.export())).get(hintFriend.id)).lastKnown
check(hints.guid=="hint-guid" and hints.sources.guild.at==103 and hints.sources.guild.absentAt==104 and hints.sources.recentAlliesAt==101, "absence survives reload without discarding hints or binding")
reject(function() return evidence.observe(hintFriend.id,3,hintFriend.fullName,"hint-guid","Guild",103,nil,nil,6) end, "unchanged")
check(evidence.observe(hintFriend.id,3,hintFriend.fullName,"hint-guid","Guild",104,nil,nil,6), "same-second guild match restores hint")
check(not assert(evidence.get(hintFriend.id)).lastKnown.sources.guild.absentAt, "restored membership clears absence")
local badHints=evidence.export(); badHints.regions[3][hintFriend.id].lastKnown.name="Wrong North"
check(not assert(assert(book.open(badHints)).get(hintFriend.id)).lastKnown, "mismatched identity discards hints")
local friend = assert(evidence.add({fullName="Sample North",region=3,identityState="resolved",membership="friend",note="keep"}, 100))
check(evidence.observe(friend.id,3,friend.fullName,"observed-guid","Recent Allies",101,"MAGE",42), "cache evidence saved")
check(evidence.observe(friend.id,3,friend.fullName,"observed-guid","Target",102,nil,55), "partial target saved")
check(evidence.observe(friend.id,3,friend.fullName,"observed-guid","Recent Allies",103,"PRIEST",60), "new cache fills only eligible fields")
reject(function() return evidence.observe(friend.id,3,friend.fullName,"observed-guid","Recent Allies",104,nil,60) end, "unchanged")
local known = assert(evidence.get(friend.id)).lastKnown
check(known.class.value=="PRIEST" and known.class.source=="Recent Allies" and known.level.value==55 and known.level.source=="Target", "field source priority")
check(assert(evidence.get(friend.id)).updatedAt==100 and assert(evidence.get(friend.id)).note=="keep", "evidence preserves edited fields")
reject(function() return evidence.observe(friend.id,3,friend.fullName,"wrong","Target",104,"MAGE",60) end, "conflict")
reject(function() return evidence.add({fullName="Other North",region=3,identityState="resolved",membership="friend",guid="observed-guid"}, 104) end, "conflict")
local corrupt=evidence.export(); corrupt.regions[3][friend.id].lastKnown.class={value="bad-token",source="Target",at=104}
local sanitized=assert(book.open(corrupt)); known=assert(sanitized.get(friend.id)).lastKnown
check(not known.class and known.level.value==55, "invalid optional field discarded")
local cyclicEvidence=evidence.export(); local loop={}; loop.self=loop
cyclicEvidence.regions[3][friend.id].lastKnown=loop
check(not assert(assert(book.open(cyclicEvidence)).get(friend.id)).lastKnown, "cyclic optional evidence discarded")
check(sanitized.delete(friend.id,3,friend.fullName,nil), "delete with original identity handle")
local again=assert(sanitized.add({fullName=friend.fullName,region=3,identityState="resolved",membership="friend"},105))
check(again.id~=friend.id and not again.lastKnown, "re-add does not inherit evidence")
local hoverFriend=assert(evidence.add({fullName="Hover North",region=3,identityState="resolved",membership="friend"},100))
check(evidence.observe(hoverFriend.id,3,hoverFriend.fullName,"hover-guid","Mouseover",101,"MAGE",50), "mouseover metadata saved")
reject(function() return evidence.observe(hoverFriend.id,3,hoverFriend.fullName,"hover-guid","Recent Allies",102,"PRIEST",60) end, "unchanged")
local hoverKnown=assert(assert(book.open(evidence.export())).get(hoverFriend.id)).lastKnown
check(hoverKnown.class.value=="MAGE" and hoverKnown.level.value==50 and hoverKnown.class.source=="Mouseover" and hoverKnown.level.source=="Mouseover", "mouseover direct metadata survives reload and cache")
local blocked=assert(evidence.add({fullName="Blocked North",region=3,identityState="resolved",
    membership="blacklist",reasonIds={"other"},note="keep blocked"},100))
local observed={region=3,name=blocked.fullName,guid="blacklist-guid",source="Player menu",at=101,class="MAGE",faction="Horde"}
check(evidence.needsBlacklistObservation(blocked.id,observed) and evidence.observeBlacklist(blocked.id,observed),
    "new verified Blacklist fields persist in the existing evidence")
observed.at=102
check(not evidence.needsBlacklistObservation(blocked.id,observed) and not evidence.observeBlacklist(blocked.id,observed),
    "unchanged class and faction do not update the store or timestamps")
observed.source,observed.class,observed.faction="Mouseover",nil,"Alliance"
check(evidence.observeBlacklist(blocked.id,observed),"a newer physical source updates only its readable faction")
observed.at,observed.faction=101,"Horde"
check(not evidence.observeBlacklist(blocked.id,observed),"older conflicting metadata cannot replace newer evidence")
observed.at,observed.guid=103,"wrong"
check(not evidence.observeBlacklist(blocked.id,observed),"verified metadata cannot change a saved GUID binding")
observed.guid,observed.region="blacklist-guid",4
check(not evidence.observeBlacklist(blocked.id,observed),"verified metadata cannot cross regions")
observed.region,observed.name=3,"Different Name"
check(not evidence.observeBlacklist(blocked.id,observed),"verified metadata cannot cross names")
local persisted=evidence.export()
local blockedKnown=assert(assert(book.open(persisted)).get(blocked.id)).lastKnown
check(blockedKnown.class.value=="MAGE" and blockedKnown.class.source=="Player menu"
    and blockedKnown.faction.value=="Alliance" and blockedKnown.faction.at==102,"class and faction roundtrip independently")
persisted.regions[3][blocked.id].lastKnown.faction={value="Neutral",source="Target",at=104}
local cleaned=assert(assert(book.open(persisted)).get(blocked.id))
check(cleaned.lastKnown.class.value=="MAGE" and not cleaned.lastKnown.faction
    and cleaned.updatedAt==100 and cleaned.note=="keep blocked","invalid faction preserves the old record and class")
persisted.regions[3][blocked.id].lastKnown.faction={value=loop,source="Target",at=104}
cleaned=assert(assert(book.open(persisted)).get(blocked.id))
check(cleaned.lastKnown.class.value=="MAGE" and not cleaned.lastKnown.faction,"damaged faction is dropped independently")
-- The last-online time only moves forward, is cleaned on load, and is dropped when the Friend leaves the list.
local online = assert(book.open())
local onlineFriend = assert(online.add({fullName="Online North",region=3,identityState="resolved",membership="friend"},100))
local function proof(at) return online.markOnline(onlineFriend.id,3,onlineFriend.fullName,"online-guid",at) end
local function onlineAt() local known = assert(online.get(onlineFriend.id)).lastKnown; return known and known.onlineAt end
reject(function() return online.observe(onlineFriend.id,3,onlineFriend.fullName,"online-guid","Target",200) end, "invalid_observation")
reject(function() return online.markOnline(onlineFriend.id,3,onlineFriend.fullName,"online-guid",-1) end, "invalid_observation")
reject(function() return online.markOnline(onlineFriend.id,3,"Other North","online-guid",200) end, "stale_identity")
check(not assert(online.get(onlineFriend.id)).lastKnown, "no online proof saves nothing")
check(proof(200) and onlineAt()==200, "online proof saves the time")
check(assert(assert(book.open(online.export())).get(onlineFriend.id)).lastKnown.onlineAt==200, "a time-only record survives a reload")
reject(function() return proof(200) end, "unchanged")
check(proof(230) and onlineAt()==230, "a later proof moves the time forward")
reject(function() return proof(100) end, "unchanged")
reject(function() return proof(229) end, "unchanged")
check(onlineAt()==230, "the saved time never moves backwards")
check(online.observe(onlineFriend.id,3,onlineFriend.fullName,"online-guid","Target",300,"MAGE") and onlineAt()==230, "class evidence leaves the time")
reject(function() return online.markOnline(onlineFriend.id,3,onlineFriend.fullName,"wrong-guid",400) end, "conflict")
local persisted = online.export()
for _, bad in ipairs({"soon", -5, 0/0, math.huge, -math.huge}) do
    persisted.regions[3][onlineFriend.id].lastKnown.onlineAt = bad
    local reopened = assert(book.open(persisted))
    local kept = assert(reopened.get(onlineFriend.id))
    check(kept.fullName=="Online North" and not (kept.lastKnown and kept.lastKnown.onlineAt), "damaged online time is dropped, record kept")
    if bad=="soon" or bad==-5 then check(kept.lastKnown.class.value=="MAGE", "other evidence survives a damaged online time") end
end
persisted.regions[3][onlineFriend.id].lastKnown.onlineAt = nil
check(assert(assert(book.open(persisted)).get(onlineFriend.id)).lastKnown.class.value=="MAGE", "an old save without an online time loads")
check(online.move(onlineFriend.id,"blacklist",400,{"spam"}) and not onlineAt() and assert(online.get(onlineFriend.id)).lastKnown.class.value=="MAGE",
    "leaving Friends drops the online time and keeps the class")
reject(function() return proof(450) end, "stale_identity")
check(online.move(onlineFriend.id,"friend",500) and not onlineAt(), "a returning Friend shows no online time from before it left")
local lone = assert(online.add({fullName="Lone North",region=3,identityState="resolved",membership="friend"},100))
check(online.markOnline(lone.id,3,lone.fullName,"lone-guid",200), "time-only evidence saved")
check(online.move(lone.id,"blacklist",300,{"spam"}) and not assert(online.get(lone.id)).lastKnown, "a record left with only a guid drops its evidence")
check(online.add({fullName="Next North",region=3,identityState="resolved",membership="friend",guid="lone-guid"},500), "the dropped guid no longer indexes the record")

-- importedNotes: optional list of 1 to 5 notes an import appended.
do
    local nb = assert(book.open())
    local function entry(name, extra)
        local input = extra or {}
        input.fullName, input.region, input.identityState, input.membership, input.reasonIds = name, 3, "resolved", "blacklist", {"spam"}
        return input
    end
    local long = string.rep("a", 256)
    local five = {long, "two", "three", "four", "five"}
    local plain = assert(nb.add(entry("Plain Note"), 100))
    check(plain.importedNotes == nil, "no importedNotes by default")
    local kept = assert(nb.add(entry("Kept Note", {importedNotes = {"one", "é"}}), 100))
    check(#kept.importedNotes == 2 and kept.importedNotes[2] == "é", "add keeps a valid list")
    local source = {"x"}
    local isolated = assert(nb.add(entry("Isolated Note", {importedNotes = source}), 100))
    source[1] = "changed"
    check(nb.get(isolated.id).importedNotes[1] == "x", "add copies the list")
    check(#assert(nb.add(entry("Five Note", {importedNotes = five}), 100)).importedNotes == 5, "five notes of 256 characters are valid")
    local cycle = {}; cycle[1] = cycle
    local sparse, mixed = {[1] = "a", [3] = "c"}, {"a", extra = "b"}
    for label, bad in pairs({six = {"1", "2", "3", "4", "5", "6"}, empty = {}, blank = {""}, long = {string.rep("a", 257)}, number = {5},
        nan = {0/0}, inf = {math.huge}, text = "note", flag = true, number_value = 7, cycle = cycle, sparse = sparse, mixed = mixed, zero = {[0] = "a"},
        fraction = {[1.5] = "a"}, nested = {{"a"}}, badutf = {"\255"}, nul = {false}}) do
        local value, issue = nb.add(entry("Bad " .. label, {importedNotes = bad}), 100)
        check(value == nil and issue == "invalid_record", "add refuses importedNotes: " .. label)
    end
    check(nb.find(3, "Bad six") == nil, "a refused add leaves nothing behind")
    -- edit: a valid list replaces, false removes, anything else is refused and changes nothing.
    local edited = assert(nb.edit(plain.id, {importedNotes = {"fresh"}}, 200))
    check(edited.importedNotes[1] == "fresh" and edited.updatedAt == 200, "edit sets importedNotes and updatedAt")
    local other = assert(nb.edit(plain.id, {note = "mine", reasonIds = {"fraud"}}, 210))
    check(other.importedNotes[1] == "fresh" and other.note == "mine", "an edit of other fields keeps importedNotes")
    for label, bad in pairs({six = {"1", "2", "3", "4", "5", "6"}, empty = {}, text = "x", cycle = cycle, nan = {0/0}, number_value = 3, sparse = sparse}) do
        local value, issue = nb.edit(plain.id, {importedNotes = bad}, 300)
        check(value == nil and issue == "invalid_edit" and nb.get(plain.id).importedNotes[1] == "fresh" and nb.get(plain.id).updatedAt == 210,
            "edit refuses importedNotes: " .. label)
    end
    check(assert(nb.edit(plain.id, {importedNotes = false}, 400)).importedNotes == nil, "false removes importedNotes")
    check(assert(nb.edit(plain.id, {importedNotes = five}, 500)).importedNotes[5] == "five", "edit sets five notes")
    -- move keeps, delete drops (the tombstone has no field).
    local back = assert(nb.move(plain.id, "friend", 600))
    check(back.importedNotes[1] == long and #back.importedNotes == 5, "a move to Friends keeps the notes")
    assert(nb.move(plain.id, "blacklist", 700, {"spam"}))
    check(nb.get(plain.id).importedNotes[1] == long, "and back to the Blacklist")
    assert(nb.delete(plain.id, 3, "Plain Note"))
    local gone = nb.export()
    check(gone.archived[plain.id].importedNotes == nil and gone.archived[plain.id].note == nil, "delete drops importedNotes from the tombstone")
    local again = assert(nb.add(entry("Plain Note"), 800))
    check(again.importedNotes == nil, "a deleted player comes back without the notes")
    -- load: a bad value is dropped and the book still opens; good ones survive.
    local saved = nb.export()
    local kept_id, five_id = kept.id, nb.find(3, "Five Note").id
    local function load(value)
        local data = nb.export()
        data.regions[3][kept_id].importedNotes = value
        local reopened, why = book.open(data)
        return reopened, why
    end
    for label, bad in pairs({six = {"1", "2", "3", "4", "5", "6"}, empty = {}, blank = {""}, long = {string.rep("a", 257)}, number = 5, text = "x",
        flag = true, sparse = sparse, mixed = mixed, zero = {[0] = "a"}, nested = {{"a"}}, nan = {0/0}, inf = {math.huge}, badutf = {"\255"}, cycle = cycle,
        hole = {[1] = "a", [2] = nil, [3] = "c"}}) do
        local reopened, why = load(bad)
        check(reopened, "a book with bad importedNotes still loads: " .. label .. " " .. tostring(why))
        check(reopened.get(kept_id).importedNotes == nil and reopened.get(kept_id).fullName == "Kept Note", "the bad list is dropped, the entry kept: " .. label)
        check(reopened.get(five_id) and #reopened.get(five_id).importedNotes == 5, "other entries keep theirs: " .. label)
    end
    local ok = assert(load({"a", "b"}))
    check(#ok.get(kept_id).importedNotes == 2, "a valid saved list loads")
    check(assert(book.open(saved)).get(kept_id).importedNotes[1] == "one", "a book with no change loads")
    -- A draft never keeps one.
    local data = nb.export()
    data.drafts[data.nextId] = {id = data.nextId, schemaVersion = 1, membership = "friend", identityState = "unresolved", fullName = "Draft",
        createdAt = 1, updatedAt = 1, importedNotes = {"x"}}
    data.nextId = data.nextId + 1
    local draftBook = assert(book.open(data))
    check(draftBook.get(data.nextId - 1).importedNotes == nil, "a draft drops importedNotes at load")
    -- A book from before the field loads and has none.
    local old = assert(book.open({schemaVersion = 1, nextId = 2, regions = {[3] = {[1] = {id = 1, schemaVersion = 1, membership = "blacklist",
        identityState = "resolved", region = 3, fullName = "Old Entry", reasonIds = {"spam"}, createdAt = 1, updatedAt = 1}}}, drafts = {}}))
    check(old.get(1).importedNotes == nil, "an older book loads with no importedNotes")
end

-- A returning player takes over the history of its one matching tombstone (indexed by region and folded name).
do
    local function fresh(tombstones)
        local data = {schemaVersion = 1, nextId = 1, regions = {}, drafts = {}, archived = {}}
        for _, t in ipairs(tombstones or {}) do
            t.id = data.nextId; data.nextId = data.nextId + 1
            t.region = t.region or 3
            data.archived[t.id] = t
        end
        return assert(book.open(data))
    end
    local function back(s, name, guid)
        return assert(s.add({fullName = name, region = 3, identityState = "resolved", membership = "blacklist", reasonIds = {"spam"}, guid = guid}, 100))
    end
    local function count(record) return record.entered and record.entered.blacklist end
    local s = fresh({{fullName = "Back One", entered = {blacklist = 4}}, {fullName = "Other Region", region = 4, entered = {blacklist = 9}},
        {fullName = "No History"}, {fullName = "Guided One", guid = "g1", entered = {blacklist = 6}}})
    check(count(back(s, "Back One")) == 5, "a returning player takes over the history")
    check(count(back(s, "Other Region")) == 1, "a tombstone of another region does not match")
    check(count(back(s, "No History")) == 1, "a tombstone with no history does not match")
    check(count(back(s, "Guided One", "g2")) == 1, "a different guid does not match")
    check(count(back(s, "Guided One 2", "g1")) == 1, "another name does not match")
    -- Deleted and added again in the same store: before and after the index was built.
    local once = back(s, "Again One")
    assert(s.delete(once.id, 3, "Again One"))
    check(count(back(s, "Again One")) == 1 + 1, "deleted and added again: the history continues (index already built)")
    local lazy = fresh({})
    local first = back(lazy, "Lazy One")
    assert(lazy.delete(first.id, 3, "Lazy One"))
    check(count(back(lazy, "Lazy One")) == 2, "deleted and added again before any index existed")
    -- A history already taken does not count: the new tombstone is the only match.
    local round = back(lazy, "Lazy One 2")
    assert(lazy.delete(round.id, 3, "Lazy One 2"))
    local third = back(lazy, "Lazy One 2")
    assert(lazy.delete(third.id, 3, "Lazy One 2"))
    check(count(back(lazy, "Lazy One 2")) == 3, "a taken history is skipped; the newest one is handed over")
    -- Two matching tombstones hand over nothing.
    local twins = fresh({{fullName = "Twin One", entered = {blacklist = 3}}, {fullName = "Twin One", entered = {blacklist = 5}}})
    check(count(back(twins, "Twin One")) == 1, "two matching tombstones hand over nothing")
    local tail = fresh({{fullName = "Twin Two", guid = "a", entered = {blacklist = 3}}, {fullName = "Twin Two", guid = "b", entered = {blacklist = 5}}})
    check(count(back(tail, "Twin Two")) == 1, "a player with no guid matches two guided tombstones: nothing is handed over")
end

print("address book: " .. checks .. " checks passed")
