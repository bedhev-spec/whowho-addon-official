-- The boot builds the roster once, after the ledger's class cache loaded, and the booted roster equals a full refresh.
-- A failing first build is a reported step; no address book means no build. Simulated boot; not in-game behavior.
local root = arg[1] or "."
local T = dofile(root .. "/tests/addon/banner_support.lua")(root)
local H = T.H
local passed = 0
local function check(ok, msg) assert(ok, msg); passed = passed + 1 end

local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for k, v in pairs(value) do result[k] = copy(v) end
    return result
end
local function differ(a, b, path)
    if type(a) ~= type(b) then return path .. ": type" end
    if type(a) ~= "table" then return a ~= b and (path .. ": " .. tostring(a) .. " ~= " .. tostring(b)) or nil end
    for k, v in pairs(a) do local d = differ(v, b[k], path .. "." .. tostring(k)); if d then return d end end
    for k in pairs(b) do if a[k] == nil then return path .. "." .. tostring(k) .. ": missing" end end
end

-- Saves: Friends (with and without a class), Personal entries (saved class, Who note, cached class only), a draft.
local book, ledgerDb, RECORDS
do
    local _, _, e, A = T.fresh()
    local function add(name, membership, extra)
        local record = {fullName=name, region=3, identityState="resolved", membership=membership}
        if membership == "blacklist" then record.reasonIds = {"other"}; record.note = "" end
        for k, v in pairs(extra or {}) do record[k] = v end
        return assert(A.store.add(record, 100))
    end
    local fay = add("Fay Friend", "friend")
    assert(A.store.observe(fay.id, 3, "Fay Friend", "G-fay", "Target", 100, "MAGE", 30))
    add("Fia Classless", "friend")
    local bea = add("Bea Saved", "blacklist")
    assert(A.store.observeBlacklist(bea.id, {region=3, name="Bea Saved", guid="G-bea", class="WARRIOR", faction="Horde", source="Target", at=100}))
    local wes = add("Wes Noted", "blacklist")
    assert(A.store.observeWho(wes.id, 3, "Wes Noted", 100, "PRIEST"))
    add("Zed Persist", "blacklist")
    assert(A.store.add({identityState="unresolved", fullName="Dra Ft", membership="friend"}, 100))
    assert(A.encounterLedger.cacheGuildClass(3, "Zed Persist", "MAGE", "zg1", 100))
    A.refresh()
    book, ledgerDb, RECORDS = copy(A.store.export()), copy(e.WhowhoEncounterDB), #A.records
end

-- One boot of those saves, with counters on the roster build and the boot steps.
local function boot(opts)
    opts = opts or {}
    local region, db = 3, nil
    if opts.region == false then region = nil end
    if opts.db == nil then db = copy(book) elseif opts.db ~= "none" then db = opts.db end
    local q, sim, e = H.fresh(root, nil, nil, {region=region, time=100, db=db})
    if opts.ledger ~= false then e.WhowhoEncounterDB = copy(ledgerDb) end
    local rig = {q=q, sim=sim, e=e, reports={}, applies=0}
    sim.errorHandler = function(err) rig.reports[#rig.reports + 1] = err end
    local A = q.manual
    local apply = A.targetCheck.apply
    A.targetCheck.apply = function(...) rig.applies = rig.applies + 1; return apply(...) end
    local init = A.init
    A.init = function(...) local r = init(...); rig.appliesAfterInit = rig.applies; return r end
    local install = q.BlacklistBanner.installSightings
    q.BlacklistBanner.installSightings = function(...) rig.appliesAtInstall = rig.applies; rig.installed = true; return install(...) end
    if opts.throwFirstBuild then
        local refresh, thrown = A.refresh, false
        A.refresh = function(...) if not thrown then thrown = true; error("boom first build", 0) end return refresh(...) end
    end
    rig.ok = pcall(sim.event, sim, "ADDON_LOADED", "WhoWho")
    return rig
end

-- One build between manual.init and installSightings (two at ae4d64d), and the roster is filled after the boot.
do
    local rig = boot()
    local A = rig.q.manual
    check(rig.ok and rig.q.initialized and #rig.reports == 0, "the boot completes without a report")
    check(rig.appliesAfterInit == 0, "manual.init leaves the first build to the caller (" .. tostring(rig.appliesAfterInit) .. " record visits)")
    check(rig.appliesAtInstall == RECORDS, "exactly one build ran before installSightings (" .. tostring(rig.appliesAtInstall) .. " record visits for " .. RECORDS .. " records)")
    check(#A.records == RECORDS and A.counts and A.counts.friend == 3 and A.counts.blacklist == 3 and A.recordsStore == A.store,
        "the roster, the counts and the store it was built from are filled after the boot")
    -- The booted roster equals a full refresh of the same saves at the same clock.
    local booted = copy(A.records)
    local counts = copy(A.counts)
    A.refresh()
    check(#booted == #A.records, "the same number of rows")
    for i, row in ipairs(A.records) do
        local d = differ(booted[i], row, "records[" .. i .. "]")
        check(not d, "booted row equals a refreshed row: " .. tostring(d))
    end
    check(not differ(counts, A.counts, "counts"), "the counts agree")
    local classes = {}
    for _, row in ipairs(A.records) do classes[row.fullName] = row.blacklistWhoClass or row.class or row.blacklistSavedClass end
    check(classes["Zed Persist"] == "MAGE" and classes["Fay Friend"] == "MAGE" and classes["Bea Saved"] == "WARRIOR" and classes["Wes Noted"] == "PRIEST"
        and classes["Dra Ft"] == nil, "the cached, saved and Friend classes show")
end

-- The first build throws once: reported, later steps ran, the next refresh fills the roster.
do
    local rig = boot({throwFirstBuild=true})
    local A = rig.q.manual
    check(rig.ok and rig.q.initialized, "a failing first build does not fail the boot")
    check(#rig.reports == 1 and tostring(rig.reports[1]):find("boom first build", 1, true), "the error is reported once")
    check(rig.installed and A.playerMenu ~= nil and rig.q.Launcher.button ~= nil, "later steps ran")
    check(#A.records == 0, "the roster is still empty")
    A.refresh()
    check(#A.records == RECORDS and A.recordsStore == A.store, "the next refresh fills it")
end

-- A fresh install whose first build throws is no veteran, and a second Init changes nothing.
do
    local rig = boot({throwFirstBuild=true, db="none", ledger=false})
    rig.q.Init()
    check(rig.ok and rig.q.initialized and rig.e.WhowhoAchievementDB and rig.e.WhowhoAchievementDB.veteran == false,
        "a fresh install with a failing first build is not recorded as a veteran")
    check(#rig.reports == 1, "and nothing more was reported by the second Init")
end

-- No address book: the boot completes, with the error as before and no build.
do
    local rig = boot({region=false})
    check(rig.ok and rig.q.initialized and rig.q.manual.store == nil and rig.q.manual.error ~= nil and rig.applies == 0 and #rig.reports == 0,
        "without a region the boot completes, A.error is set and nothing is built")
    local bad = boot({db={schemaVersion=99}})
    check(bad.ok and bad.q.initialized and bad.q.manual.store == nil and bad.q.manual.error ~= nil and bad.applies == 0 and #bad.reports == 0,
        "a save that cannot be opened: the boot completes, A.error is set and nothing is built")
    check(#bad.q.manual.records == 0, "and the roster stays empty")
end

print("RESULT boot_roster_build " .. passed .. " passed")
