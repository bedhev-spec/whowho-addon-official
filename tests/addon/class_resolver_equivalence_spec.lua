-- The faster class resolver keeps its answers: holderId agrees with SavedStanding.of, guildRowClass reads its own
-- record without copies, the class on Personal Blacklist rows, and the class-only guild lookup. Simulated; not in-game behavior.
local root = arg[1] or "."
local passed = 0
local function check(ok, msg) assert(ok, msg); passed = passed + 1 end

-- The class-only lookup of the real Guild backend: same class as the full lookup, nothing built, ownership still gated.
do
    local T = dofile(root .. "/tests/addon/guild_sync_support.lua")(root)
    local rows = {["Classy Subject"]={class="MAGE", rev=1, reasonIds={"spam"}}, ["Plain Subject"]={rev=1, class="PRIEST", reasonIds={"spam"}}, ["Bare Subject"]={rev=0, reasonIds={"spam"}}}
    local bus = T.bus()
    local client = bus:client("Class Row", {shared={version=1, scopes={["3:101"]=rows}}})
    local lookup, owns, unavailable = client.g.bannerLookup(3)
    assert(lookup, "lookup unavailable: " .. tostring(unavailable))
    for _, name in ipairs({"Classy Subject", "classy subject", "CLASSY SUBJECT", "Plain Subject", "Bare Subject", "Nobody Known"}) do
        local id, text, ids, class = lookup(name)
        local a, b, c, d = lookup(name, true)
        check(d == class and a == nil and b == nil and c == nil and select("#", lookup(name, true)) == (id and 4 or 0),
            "class-only returns the class alone for " .. name)
        check((id ~= nil) == (name ~= "Nobody Known") and (not id or text ~= "" and #ids == 1), "the full lookup still returns ids and reasons for " .. name)
    end
    check(select(4, lookup("classy subject", true)) == "MAGE", "the listed class is returned")
    check(lookup("Bare Subject") ~= nil and select(4, lookup("Bare Subject")) == nil and select(4, lookup("Bare Subject", true)) == nil,
        "a listed row without a class gives no class in both modes")
    local gate = client.g.bannerLookup(3)
    T.guildEvent(client, 202)
    check(gate("Classy Subject") == nil and gate("Classy Subject", true) == nil and select("#", gate("Classy Subject", true)) == 0,
        "ownership lost between building the closure and calling it gives nothing, class-only or not")
end

local W = dofile(root .. "/tests/addon/who_click_support.lua")(root)
local p, e = W.p, W.e
local A, S, form = W.A, W.S, W.form
local answer, tick, item, counted = W.answer, W.tick, W.item, W.counted
local ledger = A.encounterLedger
local key = p.GuildBlacklistName.Key
local shared = {}
p.GuildBlacklist.bannerLookup = function()
    return function(name)
        if shared[key(name)] then return "guild:1:" .. key(name), "Griefing", {"spam"}, shared[key(name)] end
    end
end
local function cache(name, entry) e.WhowhoEncounterDB.guildClasses["3:" .. key(name)] = entry end
local function add(name, guid, membership)
    return assert(A.store.add({identityState="resolved", region=3, fullName=name, guid=guid, membership=membership or "blacklist",
        reasonIds=(membership or "blacklist") == "blacklist" and {"other"} or nil}, 100))
end
local function seen(name, guid, at)
    local id = assert(ledger.start({id=1, guild=true, name=name, guid=guid}, 3, at))
    ledger.observe(id, true, false, 0, "Durotar", nil, false, false, nil, nil)
    ledger.stop(id, 0)
end

-- The class a classless Personal Blacklist row shows after a full refresh.
local expected = {}
do
    tick(); W.target = nil
    local own = add("Olga Own", "G-olga")
    cache("Olga Own", {class="WARRIOR", guid="G-olga", at=100}); shared[key("Olga Own")] = "MAGE"
    local foreign = add("Frida Foreign", "G-f1")
    cache("Frida Foreign", {class="WARRIOR", guid="G-other", at=100}); shared[key("Frida Foreign")] = "MAGE"
    -- A renamed player: the name's GUID belongs to another saved record, so this record's own Who note is not used.
    add("Yan Renamed", "G-ren")
    local x = add("Xan Newname", nil)
    assert(A.store.observeWho(x.id, 3, "Xan Newname", 100, "WARRIOR"))
    seen("Xan Newname", "G-ren", 5000); shared[key("Xan Newname")] = "PRIEST"
    local c = add("Xel Control", nil)
    assert(A.store.observeWho(c.id, 3, "Xel Control", 100, "WARRIOR")); shared[key("Xel Control")] = "PRIEST"
    local solo = add("Sol Shared", nil); shared[key("Sol Shared")] = "MAGE"
    add("Nia None", nil)
    A.refresh()
    expected["Olga Own"], expected["Frida Foreign"] = "WARRIOR", "MAGE"
    expected["Xan Newname"], expected["Xel Control"] = "PRIEST", "WARRIOR"
    expected["Sol Shared"], expected["Nia None"] = "MAGE", false
    for name, class in pairs(expected) do
        check(item(name).blacklistWhoClass == (class or nil), name .. " shows " .. tostring(class) .. ", got " .. tostring(item(name).blacklistWhoClass))
    end
end

-- A session Who report above the shared class.
do
    tick(); W.target = nil
    local observeWho = A.observeWho
    A.observeWho = function() return false end
    S.SetSection("blacklist"); S.addButton:Click(); form.formName:SetText("Rita Reported"); form.reasonOptions.other:Click()
    assert(counted(function() form.formSave:Click() end) == 1, "setup: the classless typed add asks Who")
    answer("Rita Reported", "SHAMAN")
    A.observeWho = observeWho
    shared[key("Rita Reported")] = "MAGE"; A.refresh()
    check(item("Rita Reported").blacklistWhoClass == "SHAMAN", "a session report ranks above the shared class")
end

-- holderId names the same record as SavedStanding.of for complete names, over a matrix of names and GUID arguments.
-- Incomplete names differ (of ignores them, holderId has no such gate); guildRowClass never asks, see below.
local store = A.store
local function standingId(region, name, guid)
    local record = p.SavedStanding.of(store, region, name, guid).record
    return record and record.id
end
local function friendWithLastKnownGuid(name, guid)
    local record = add(name, nil, "friend")
    assert(store.observe(record.id, 3, name, guid, "Target", 100, "MAGE"))
    return record
end
local matrix = {}
do
    add("Ann Own", "G-ann")
    friendWithLastKnownGuid("Lia Last", "G-lia")
    add("Nog Guid", nil, "friend")
    add("Ren Holder", "G-ren2", "friend")
    add("Con Flict", "G-con")
    add("Émile Accent", "G-emile")
    add("Twin Case", "G-twin1")
    assert(store.add({identityState="unresolved", fullName="Dra Ft", membership="friend"}, 100))
    add("Solo", "G-solo", "friend")
    local names = {"Ann Own", "ann own", "ANN OWN", "Lia Last", "Nog Guid", "Ren New", "Ren Holder", "Con Flict", "con flict",
        "Émile Accent", "émile accent", "ÉMILE ACCENT", "Dra Ft", "Twin Case", "Nobody Known"}
    local guids = {"G-ann", "G-lia", "G-ren2", "G-con", "G-emile", "G-twin1", "G-solo", "G-wrong", "G-unknown", ""}
    local different = {}
    for _, region in ipairs({3, 2}) do
        for _, name in ipairs(names) do
            local function compare(guid)
                local want, got = standingId(region, name, guid), store.holderId(region, name, guid)
                if want ~= got then different[#different + 1] = ("%s %s %s: of=%s holderId=%s"):format(region, name, tostring(guid), tostring(want), tostring(got)) end
                matrix.total = (matrix.total or 0) + 1
                if want then matrix.hits = (matrix.hits or 0) + 1 end
            end
            compare(nil)
            for _, guid in ipairs(guids) do compare(guid) end
        end
    end
    check(#different == 0, "holderId differs from SavedStanding.of: " .. table.concat(different, "; "))
    check(matrix.hits > 40 and matrix.hits < matrix.total - 40, "the matrix holds both hits and misses (" .. matrix.hits .. " of " .. matrix.total .. ")")
    local invalid = {{nil, "Ann Own"}, {"3", "Ann Own"}, {3, nil}, {3, ""}, {3, 5}, {3, "Ann Own", 5}}
    for _, args in ipairs(invalid) do
        local ok, id = pcall(store.holderId, args[1], args[2], args[3])
        check(ok and id == nil, "invalid arguments give nil")
    end
end


-- guildRowClass with its own record: no copying lookup, the record stays unchanged, an incomplete name never reaches holderId.
do
    local own
    store.eachActive(3, function(record) if record.fullName == "Ann Own" then own = record end end)
    assert(own, "setup: the live record")
    cache("Ann Own", {class="WARRIOR", guid="G-ann", at=100})
    local before = p.SavedStanding and store.export()
    local counts = {find=0, findByGuid=0, get=0, activeRecords=0, holderId=0}
    local originals = {}
    for name in pairs(counts) do
        originals[name] = store[name]
        store[name] = function(...) counts[name] = counts[name] + 1; return originals[name](...) end
    end
    local class = ledger.guildRowClass(3, "Ann Own", "MAGE", "G-ann", own, "")
    local incomplete = ledger.guildRowClass(3, "Solo", "MAGE", "G-solo", own, "")
    local calls = counts.holderId
    for name, original in pairs(originals) do store[name] = original end
    check(class == "WARRIOR", "the own record is found and the GUID cache gives its class")
    check(counts.find == 0 and counts.findByGuid == 0 and counts.get == 0 and counts.activeRecords == 0,
        "no copying lookup runs when the own record is given")
    check(calls == 1 and incomplete == "MAGE", "an incomplete name returns the shared class without calling holderId")
    check(type(store.holderId(3, "Ann Own", "G-ann")) == "number", "holderId returns an id, not a record")
    local after = store.export()
    local function same(a, b)
        if type(a) ~= "table" or type(b) ~= "table" then return a == b end
        for k, v in pairs(a) do if not same(v, b[k]) then return false end end
        for k in pairs(b) do if a[k] == nil then return false end end
        return true
    end
    check(same(before, after), "guildRowClass leaves the stored records unchanged")
    -- A record that is not the holder of the name is ignored: the answer follows the shared class.
    local other
    store.eachActive(3, function(record) if record.fullName == "Nog Guid" then other = record end end)
    check(ledger.guildRowClass(3, "Ann Own", "MAGE", "G-ann", other, "") == "WARRIOR", "the cache of the GUID still ranks first")
    cache("Ann Own", nil)
    check(ledger.guildRowClass(3, "Ann Own", "MAGE", "G-ann", other, "") == "MAGE", "a record that is not the holder is not used")
end

-- The shared-class finder asks the guild lookup for the class only.
do
    local original, calls = p.GuildBlacklist.bannerLookup, {}
    p.GuildBlacklist.bannerLookup = function(...)
        local find = original(...)
        return find and function(name, classOnly) calls[#calls + 1] = classOnly == true; return find(name, classOnly) end
    end
    A.refresh()
    p.GuildBlacklist.bannerLookup = original
    local allTrue = #calls > 0
    for _, flag in ipairs(calls) do allTrue = allTrue and flag end
    check(allTrue, "every lookup of a refresh passes the class-only flag (" .. #calls .. " calls)")
end

print("RESULT class_resolver_equivalence " .. passed .. " passed")
