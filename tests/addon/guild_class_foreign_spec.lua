-- A Who answer for a Guild row replaces a cache entry the resolver already rules out (the name's holder is another GUID),
-- and still never replaces an entry the resolver trusts. Simulated widgets and Who; not in-game behavior.
local root = arg[1] or "."
local W = dofile(root .. "/tests/addon/who_click_support.lua")(root)
local p, e, sends = W.p, W.e, W.sends
local A, S, guild = W.A, W.S, W.guild
local answer, tick, counted = W.answer, W.tick, W.counted
local ledger = A.encounterLedger
local key = p.GuildBlacklistName.Key
local cases = 0

local function footer() return S.footer:GetText() end
local function guildRow(name)
    for _, row in ipairs(S.rows) do
        if row.record and row.record.fullName == name and row:IsVisible() then return row end
    end
end
local function entry(name) return e.WhowhoEncounterDB.guildClasses["3:" .. key(name)] end
local function seen(name, guid, at)
    local id = assert(ledger.start({id=1, guild=true, name=name, guid=guid}, 3, at))
    ledger.observe(id, true, false, 0, "Durotar", nil, false, false, nil, nil)
    ledger.stop(id, 0)
end

guild.entries = {{name="Bob Smith", reasonIds={"spam"}}, {name="Cora Trusted", reasonIds={"spam"}}}
S.nav.guildBlacklist:Click()
S.RefreshGuildBlacklist()

-- Old owner gX cached a class; the new owner gY was seen later with no readable class: the row is classless, Who answers.
do
    cases = cases + 1
    e.WhowhoEncounterDB.guildClasses["3:" .. key("Bob Smith")] = {class="WARRIOR", guid="gX", at=100}
    seen("Bob Smith", "gY", 5000)
    S.RefreshGuildBlacklist()
    local row = guildRow("Bob Smith")
    assert(row.record.class == nil, "setup: the resolver rules the cache out, so the row is classless")
    row:Click()
    assert(S.checkStatus:IsShown(), "setup: the check is offered")
    tick(); W.target = nil
    local sent = counted(function() S.checkStatus:Click() end)
    assert(sent == 1, "the click asks Who")
    answer("Bob Smith", "SHAMAN")
    assert(footer() == p.L("Class found through Who."), "the answer is accepted: " .. tostring(footer()))
    local stored = entry("Bob Smith")
    assert(stored and stored.class == "SHAMAN" and stored.guid == nil and stored.who == true, "the Who class replaced the foreign entry")
    assert(guildRow("Bob Smith").record.class == "SHAMAN" and not S.checkStatus:IsShown(), "the row shows it and the check is gone")
    -- The replace is lossy but not final: a later unit read of the old GUID caches its class and takes the name back.
    assert(ledger.cacheGuildClass(3, "Bob Smith", "WARRIOR", "gX", 6000), "a unit read of the old GUID replaces the Who entry")
    assert(entry("Bob Smith").class == "WARRIOR" and entry("Bob Smith").guid == "gX" and not entry("Bob Smith").who, "its class is cached again")
    assert(ledger.guildRowClass(3, "Bob Smith") == "WARRIOR", "and it is the name's holder again")
end

-- The cache's GUID is the name's holder (it is the newer sighting): a Who answer never replaces it.
do
    cases = cases + 1
    e.WhowhoEncounterDB.guildClasses["3:" .. key("Cora Trusted")] = {class="WARRIOR", guid="gA", at=9000}
    seen("Cora Trusted", "gB", 5000)
    assert(ledger.cacheGuildClass(3, "Cora Trusted", "SHAMAN", nil, 9500) == false, "a Who row does not replace the holder's entry")
    local stored = entry("Cora Trusted")
    assert(stored.class == "WARRIOR" and stored.guid == "gA", "the entry is unchanged")
end

-- A tie in last sighting goes to the cache: its GUID stays the name's, so the Who row is refused.
do
    cases = cases + 1
    e.WhowhoEncounterDB.guildClasses["3:" .. key("Tess Tied")] = {class="WARRIOR", guid="gA", at=5000}
    seen("Tess Tied", "gB", 5000)
    assert(ledger.cacheGuildClass(3, "Tess Tied", "SHAMAN", nil, 5500) == false and entry("Tess Tied").class == "WARRIOR",
        "a tie does not rule the cache out")
end

-- No encounter at all: the cache's GUID stands for the name, so Who is refused there too.
do
    cases = cases + 1
    e.WhowhoEncounterDB.guildClasses["3:" .. key("Dara Lonely")] = {class="WARRIOR", guid="gA", at=100}
    assert(ledger.cacheGuildClass(3, "Dara Lonely", "SHAMAN", nil, 200) == false and entry("Dara Lonely").class == "WARRIOR",
        "a Who row does not replace an entry nothing contradicts")
end

assert(W.s.forbiddenCalls == 0)
print(string.format("RESULT guild_class_foreign %d passed 0 failed", cases))
