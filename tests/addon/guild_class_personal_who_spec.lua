-- Personal Blacklist rows: the player's own Who answers (session report, Who cache, saved note) rank above the guild's
-- shared class, below the saved class and the GUID cache. Guild rows keep the shared class above Who. Simulated; not
-- in-game behavior.
local root = arg[1] or "."
local W = dofile(root .. "/tests/addon/who_click_support.lua")(root)
local p, e, sends = W.p, W.e, W.sends
local A, S, form = W.A, W.S, W.form
local answer, tick, item, counted = W.answer, W.tick, W.item, W.counted
local ledger = A.encounterLedger
local R = p.BlacklistSightingRead
local key = p.GuildBlacklistName.Key
local cases = 0

local shared = {}
p.GuildBlacklist.bannerLookup = function()
    return function(name)
        if shared[key(name)] then return "guild:1:" .. key(name), "Griefing", {"spam"}, shared[key(name)] end
    end
end
local function personal(name)
    return assert(A.save(nil, "blacklist", name, "", nil, {"other"}))
end
local function listed(name, class) shared[key(name)] = class; A.refresh() end

-- The saved Who note against the shared class: the note shows on the row, the banner hint and Encounters; the Guild row keeps shared.
do
    cases = cases + 1
    tick(); W.target = nil
    local saved = personal("Nell Noted")
    assert(A.store.observeWho(saved.id, 3, "Nell Noted", 100, "WARRIOR"))
    listed("Nell Noted", "MAGE")
    local row = item("Nell Noted")
    assert(row.blacklistWhoClass == "WARRIOR", "the saved Who note outranks the shared class on the Personal row")
    local sighting = R.savedSighting(A.store, 3, "Nell Noted", "G-Nell", p.GuildBlacklist.bannerLookup(3))
    assert(sighting and sighting.hint == "WARRIOR", "and in the Personal banner's fallback")
    assert(ledger.guildRowClass(3, "Nell Noted", "MAGE") == "MAGE", "while a Guild row keeps shared above Who")
    W.guild.entries = {{name="Nell Noted", class="MAGE", reasonIds={"spam"}}}
    local guildClass
    for _, record in ipairs((p.GuildBlacklistActions.records())) do if record.fullName == "Nell Noted" then guildClass = record.class end end
    assert(guildClass == "MAGE", "the Guild page row of the same player shows the shared class")
    W.guild.entries = {}
    local id = assert(ledger.start({id=saved.id, name="Nell Noted", guid="G-Nell"}, 3, 90))
    ledger.observe(id, true, false, 0, "Durotar", nil, false, false, nil, nil)
    ledger.stop(id, 0)
    local found
    for _, group in ipairs(ledger.groups(3, ledger.now())) do if group.row.name == "Nell Noted" then found = group.row end end
    assert(found and ledger.knownFor(found).class.value == "WARRIOR", "the Encounters row of the saved player follows the Personal order")
    -- The GUID cache still outranks the own Who answer.
    assert(ledger.cacheGuildClass(3, "Nell Noted", "PRIEST", "G-Nell", ledger.now()))
    A.refresh()
    assert(item("Nell Noted").blacklistWhoClass == "PRIEST", "the cache of its GUID outranks the player's own Who answer")
end

-- The Who cache entry (a Who row of the Guild page) is also the player's own answer.
do
    cases = cases + 1
    personal("Cara Cached")
    e.WhowhoEncounterDB.guildClasses["3:" .. key("Cara Cached")] = {class="WARRIOR", who=true, at=100}
    listed("Cara Cached", "MAGE")
    assert(item("Cara Cached").blacklistWhoClass == "WARRIOR", "a Who cache entry outranks the shared class on the Personal row")
    assert(ledger.guildRowClass(3, "Cara Cached", "MAGE") == "MAGE", "and not on the Guild row")
end

-- The Who cache entry ranks above the saved note (Personal order: session report, Who cache, saved note); both rows agree.
do
    cases = cases + 1
    local saved = personal("Dina Dated")
    assert(A.store.observeWho(saved.id, 3, "Dina Dated", 100, "WARRIOR"))
    e.WhowhoEncounterDB.guildClasses["3:" .. key("Dina Dated")] = {class="SHAMAN", who=true, at=200}
    A.refresh()
    assert(item("Dina Dated").blacklistWhoClass == "SHAMAN", "the Who cache entry outranks the saved note on the Personal row")
    local id = assert(ledger.start({id=saved.id, name="Dina Dated", guid="G-Dina"}, 3, 90))
    ledger.observe(id, true, false, 0, "Durotar", nil, false, false, nil, nil)
    ledger.stop(id, 0)
    local found
    for _, group in ipairs(ledger.groups(3, ledger.now())) do if group.row.name == "Dina Dated" then found = group.row end end
    assert(found and ledger.knownFor(found).class.value == "SHAMAN", "and on the Encounters row")
end

-- A saved Friend is not a Personal Blacklist player: its Encounters row and the Guild banner keep shared above Who.
do
    cases = cases + 1
    tick(); W.target = nil
    local friend = assert(A.save(nil, "friend", "Finn Friended", ""))
    assert(A.store.observeWho(friend.id, 3, "Finn Friended", 100, "WARRIOR"))
    listed("Finn Friended", "MAGE")
    local id = assert(ledger.start({id=friend.id, name="Finn Friended", guid="G-Finn"}, 3, 90))
    ledger.observe(id, true, false, 0, "Durotar", nil, false, false, nil, nil)
    ledger.stop(id, 0)
    local found
    for _, group in ipairs(ledger.groups(3, ledger.now())) do if group.row.name == "Finn Friended" then found = group.row end end
    assert(found and ledger.knownFor(found).class.value == "MAGE", "the Encounters row of a saved Friend keeps the shared class above Who")
    local sighting = R.savedSighting(A.store, 3, "Finn Friended", "G-Finn", p.GuildBlacklist.bannerLookup(3))
    assert(sighting and sighting.guild and sighting.class == "MAGE", "and so does the Guild banner of a listed Friend")
end

-- The session Who report (this Who answer) against the shared class.
do
    cases = cases + 1
    tick(); W.target = nil
    -- The answer is kept as a session report only (no saved note), so nothing else carries the class.
    local observeWho = A.observeWho
    A.observeWho = function() return false end
    S.SetSection("blacklist"); S.addButton:Click(); form.formName:SetText("Rita Reported"); form.reasonOptions.other:Click()
    assert(counted(function() form.formSave:Click() end) == 1, "setup: the classless typed add asks Who")
    answer("Rita Reported", "SHAMAN")
    A.observeWho = observeWho
    assert(A.store.find(3, "Rita Reported").whoSeen == nil, "setup: no saved Who note")
    listed("Rita Reported", "MAGE")
    assert(item("Rita Reported").blacklistWhoClass == "SHAMAN", "the Who answer outranks the shared class on the Personal row")
end

-- Only a shared class: it still shows.
do
    cases = cases + 1
    personal("Sol Shared")
    listed("Sol Shared", "MAGE")
    assert(item("Sol Shared").blacklistWhoClass == "MAGE", "a shared class shows when the player has no Who answer")
end

assert(W.s.forbiddenCalls == 0)
print(string.format("RESULT guild_class_personal_who %d passed 0 failed", cases))
