-- A classless Personal entry with no GUID takes the class of the newest GUID seen under its name. A sighting under
-- another character moves that GUID: the shown Personal page repaints (row, detail pane, Check class) and a hidden or
-- other page does no work. Simulated widgets; this does not establish in-game behavior.
local root = arg[1] or "."
local W = dofile(root .. "/tests/addon/who_click_support.lua")(root)
local p, e, s, sends, config = W.p, W.e, W.s, W.sends, W.config
local A, S, guild = W.A, W.S, W.guild
local ledger = A.encounterLedger
local passed = 0
local function check(ok, msg) assert(ok, msg); passed = passed + 1 end
local key = p.GuildBlacklistName.Key

local shared = {}
local lookupHook, throwing
p.GuildBlacklist.bannerLookup = function()
    return function(name)
        if throwing == name then error("simulated lookup failure", 0) end
        if lookupHook and lookupHook.name == name then local hook = lookupHook.run; lookupHook = nil; hook() end
        if shared[key(name)] then return "guild:1:" .. key(name), "Griefing", {"spam"}, shared[key(name)] end
    end
end
local errors = {}
s.errorHandler = function(err) errors[#errors + 1] = tostring(err) end

-- Counters for the work this path may do.
local builds, reads, calls, paints = 0, 0, 0, 0
-- The book can swap its store: wrap whichever one is current when the counters reset.
local wrapped = {}
local function arm()
    local store = A.store
    if wrapped[store] then return end
    wrapped[store] = true
    local eachActive = store.eachActive
    store.eachActive = function(...) builds = builds + 1; return eachActive(...) end
end
local holderChanges = ledger.holderChanges
ledger.holderChanges = function(...) reads = reads + 1; return holderChanges(...) end
local moved = A.classesMoved
if moved then A.classesMoved = function(...) calls = calls + 1; return moved(...) end end
local refresh = S.Refresh
S.Refresh = function(...) paints = paints + 1; return refresh(...) end
local signals, clears, renders = 0, 0, 0
local clearTooltip = p.ClearTooltip
p.ClearTooltip = function(...) clears = clears + 1; return clearTooltip(...) end
local renderRecord = S.RenderRecord
S.RenderRecord = function(...) renders = renders + 1; return renderRecord(...) end
for _, name in ipairs({"bookChanged", "friendsChanged", "blacklistMetadataChanged"}) do
    p.Signals.on(name, function() signals = signals + 1 end)
end
local function reset() arm(); builds, reads, calls, paints, signals, clears, renders = 0, 0, 0, 0, 0, 0, 0 end

local function dump(value, seen)
    if type(value) ~= "table" then return tostring(value) end
    local keys = {}
    for k in pairs(value) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local parts = {}
    for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. "=" .. dump(value[k]) end
    return "{" .. table.concat(parts, ",") .. "}"
end
-- A sighting of name under guid, observed and stopped.
local function sight(name, guid, at)
    local id = assert(ledger.start({id=7, guild=true, name=name, guid=guid}, 3, at))
    ledger.observe(id, true, false, 0, "Durotar", nil, false, false, nil, nil)
    ledger.stop(id, 0)
end
local function personal(name)
    local saved = assert(A.save(nil, "blacklist", name, "", nil, {"other"}))
    A.refresh()
    return saved
end
local function row(name)
    for _, r in ipairs(S.rows) do
        if r.record and r.record.fullName == name and r:IsVisible() then return r end
    end
end
-- What the page shows for name: row colour, detail class line, Check class button and the book's class.
local function snap(name)
    local r = row(name)
    local b = S.checkStatus
    return table.concat({
        r and table.concat(r.name.textColor, ",") or "norow",
        S.selected and S.selected.fullName == name and S.detail.meta:GetText() or "unselected",
        b:IsShown() and (b.label:GetText() .. (b:IsEnabled() and "+" or "-")) or "nobutton",
        tostring(W.item(name).blacklistWhoClass),
    }, "|")
end
local function open(name)
    S.window:Show()
    S.SetSection("blacklist")
    S.Refresh()
    S.Select(assert(W.item(name)))
end
-- What a full rebuild gives, painted.
local function reference(name)
    A.refresh()
    S.Refresh()
    return snap(name)
end
local function tick() config.time = config.time + 60 end

-- Entries with their own GUID or a saved class never trigger a build from this path (the book holds only them here).
do
    local one = personal("Gus Guidowner")
    assert(A.store.observeBlacklist(one.id, {region=3, name="Gus Guidowner", guid="GO1", class="WARRIOR", faction="Horde", source="Target", at=100}))
    local two = personal("Gus Guidonly")
    assert(A.store.observeBlacklist(two.id, {region=3, name="Gus Guidonly", guid="GO2", faction="Horde", source="Target", at=100}))
    A.refresh()
    open("Gus Guidowner")
    sight("Gus Guidowner", "GOX", 120); sight("Gus Guidonly", "GOY", 130)
    reset()
    p.Signals.emit("blacklistLastSeenChanged")
    check(builds == 0 and paints == 0, "entries with their own GUID or class: no build, no repaint (" .. builds .. "," .. paints .. ")")
    check(reads == 0, "and no holder index read from this path: " .. reads)
    check(#errors == 0, "no error: " .. tostring(errors[1]))
end

-- The bug: class cached under GUID A, then the same name met under GUID B.
tick()
local function moveCase(name, withShared)
    tick()
    personal(name)
    local at = config.time
    assert(ledger.cacheGuildClass(3, name, "MAGE", "GA-" .. name, at))
    A.refresh()
    open(name)
    local before = snap(name)
    check(W.item(name).blacklistWhoClass == "MAGE" and not S.checkStatus:IsShown(), name .. ": setup shows the cached class and no Check class: " .. before)
    if withShared then shared[key(name)] = "WARLOCK" end
    sight(name, "GB-" .. name, at + 30)
    local stored = dump(A.store.find(3, name)) .. dump(e.WhowhoEncounterDB)
    reset()
    p.Signals.emit("blacklistLastSeenChanged")
    local after = snap(name)
    check(after ~= before, name .. ": row, detail and button changed: " .. after)
    check(signals == 0, name .. ": no publish")
    check(stored == dump(A.store.find(3, name)) .. dump(e.WhowhoEncounterDB), name .. ": record and ledger unchanged by the path")
    check(after == reference(name), name .. ": same as a full refresh: " .. after)
    return after
end
do
    local after = moveCase("Pat Moved")
    check(after:find("Check class+", 1, true) and W.item("Pat Moved").blacklistWhoClass == nil, "no class left: Check class offered: " .. after)
    check(A.whoLookup.canCheckBlacklist(W.item("Pat Moved")), "WhoLookup agrees with the button")
    W.target = nil
    local sent = W.counted(function() S.checkStatus:Click() end)
    check(sent == 1, "the click sends the request: " .. sent)
    check(#errors == 0, "no error: " .. tostring(errors[1]))
end
do
    local after = moveCase("Sia Shared", true)
    check(W.item("Sia Shared").blacklistWhoClass == "WARLOCK" and after:find("nobutton", 1, true), "the shared class shows, no Check class: " .. after)
end

-- Page closed, or Friends or Guild page shown: no work; opening the Personal page shows the right class.
for _, mode in ipairs({"closed", "friend", "guildBlacklist"}) do
    tick()
    local name = "Hal " .. mode:sub(1, 1):upper() .. mode:sub(2)
    personal(name)
    assert(ledger.cacheGuildClass(3, name, "MAGE", "GA-" .. name, config.time))
    A.refresh()
    open(name)
    if mode == "closed" then S.window:Hide() else S.SetSection(mode) end
    sight(name, "GB-" .. name, config.time + 30)
    reset()
    p.Signals.emit("blacklistLastSeenChanged")
    check(builds == 0 and calls == 0, mode .. ": no roster build, no call into this path (" .. builds .. "," .. calls .. ")")
    check(mode == "guildBlacklist" or reads == 0, mode .. ": no holder index read: " .. reads)
    if mode == "closed" then p.Shell.Open() else S.SetSection("blacklist") end
    S.Select(W.item(name))
    check(snap(name) == reference(name) and W.item(name).blacklistWhoClass == nil, mode .. ": the Personal page then shows the right class: " .. snap(name))
    check(S.checkStatus:IsShown() and S.checkStatus:IsEnabled(), mode .. ": Check class is offered")
    S.SetSection("friend"); S.window:Show()
end

-- An ordinary tick: the same GUID seen again moves lastObservedAt only.
do
    tick()
    local name = "Tia Tick"
    personal(name)
    assert(ledger.cacheGuildClass(3, name, "MAGE", "GT", config.time))
    sight(name, "GT", config.time + 10)
    A.refresh(); open(name)
    local before = snap(name)
    sight(name, "GT", config.time + 40)
    reset()
    p.Signals.emit("blacklistLastSeenChanged")
    check(builds == 0 and paints == 0, "an ordinary tick: no build, no repaint (" .. builds .. "," .. paints .. ")")
    check(snap(name) == before, "the page is as it was")
end

-- A nested build (a native read that rebuilds) does not loop, and the page ends with the current class.
do
    tick()
    local name = "Nel Nested"
    personal(name)
    assert(ledger.cacheGuildClass(3, name, "MAGE", "GA-" .. name, config.time))
    A.refresh(); open(name)
    sight(name, "GB-" .. name, config.time + 30)
    local whoApply, once = A.whoLookup.apply, true
    A.whoLookup.apply = function(item, at)
        if once and item.fullName == name then once = false; A.refresh(nil, true) end
        return whoApply(item, at)
    end
    reset()
    p.Signals.emit("blacklistLastSeenChanged")
    A.whoLookup.apply = whoApply
    -- Signal build (aborted by the nested one) + nested build = 2; the page then has the nested build's count and needs no more.
    check(builds == 2, "the nested build ended: " .. builds .. " builds")
    local settled = snap(name)
    reset()
    p.Signals.emit("blacklistLastSeenChanged")
    check(builds == 0 and paints == 0, "the next tick does nothing (" .. builds .. "," .. paints .. ")")
    check(settled == reference(name) and W.item(name).blacklistWhoClass == nil, "the page has the current class: " .. settled)
end

-- A ledger change during the build is seen later, not missed.
do
    tick()
    local name = "Lea Late"
    personal(name)
    assert(ledger.cacheGuildClass(3, name, "MAGE", "GA-" .. name, config.time))
    A.refresh(); open(name)
    sight(name, "GB-" .. name, config.time + 30)
    lookupHook = {name=name, run=function() sight(name, "GC-" .. name, config.time + 50) end}
    reset()
    p.Signals.emit("blacklistLastSeenChanged")
    -- The hook runs on this later entry, after the earlier GUID-less entries were resolved: a count read at the end of the
    -- build would store the new value and give 1 build. (A read between this entry's own lookup and its class is
    -- equivalent: that class already sees the change.)
    check(builds == 2, "the build and a second one for the change made during it: " .. builds)
    reset()
    p.Signals.emit("blacklistLastSeenChanged")
    check(builds == 0, "then settled")
    check(snap(name) == reference(name), "the page has the current class")
end

-- An unrelated new name moves the holder count but no class: at most one build per name, and no repaint at all.
do
    tick()
    local name = "Una Unrelated"
    personal(name)
    assert(ledger.cacheGuildClass(3, name, "MAGE", "GA-" .. name, config.time))
    A.refresh(); open(name)
    reset()
    local letters = {"a", "b", "c", "d", "e", "f", "g", "h", "i", "j"}
    for i, l in ipairs(letters) do
        sight("Unrel" .. l .. " Foe" .. l, "GU" .. l, config.time + 10 + i)
        p.Signals.emit("blacklistLastSeenChanged")
        check(builds <= i, "an unrelated name costs at most one build: " .. builds .. " after " .. i)
    end
    check(paints == 0 and clears == 0 and renders == 0, "ten unrelated names: no paint, tooltip kept, detail not reset (" ..
        paints .. "," .. clears .. "," .. renders .. ")")
    check(W.item(name).blacklistWhoClass == "MAGE", "the class is unchanged")
end

-- The name's GUID moves but the shown class stays the same: no paint.
do
    tick()
    local name = "Sam Same"
    shared[key(name)] = "MAGE"
    personal(name)
    assert(ledger.cacheGuildClass(3, name, "MAGE", "GA-" .. name, config.time))
    A.refresh(); open(name)
    sight(name, "GB-" .. name, config.time + 30)
    reset()
    p.Signals.emit("blacklistLastSeenChanged")
    check(builds == 1 and paints == 0 and renders == 0, "a moved GUID with the same class: one build, no paint (" .. builds .. "," .. paints .. ")")
    check(W.item(name).blacklistWhoClass == "MAGE", "still MAGE, now from the shared class")
end

-- A build that throws does not stop the page from painting the old rows; one report; right again once the error is gone.
do
    tick()
    local name = "Thor Throws"
    personal(name)
    assert(ledger.cacheGuildClass(3, name, "MAGE", "GA-" .. name, config.time))
    A.refresh(); open(name)
    sight(name, "GB-" .. name, config.time + 30)
    throwing = name
    local old = snap(name)
    local before = #errors
    reset()
    local ok1, e1 = pcall(S.Refresh)
    local ok2, e2 = pcall(S.Select, W.item(name))
    local ok3, e3 = pcall(S.SetSection, "friend")
    local ok4, e4 = pcall(S.SetSection, "blacklist")
    check(ok1 and ok2 and ok3 and ok4, "the paints still run: " .. tostring(e1 or e2 or e3 or e4))
    check(paints >= 3, "and they painted: " .. paints)
    -- Three Personal paints threw; the reporter's back-off reports the first two failures and skips the third.
    check(#errors - before == 2, "reports (3 failing builds, back-off): " .. (#errors - before))
    S.Select(W.item(name))
    check(snap(name) == old and old:find("Mage", 1, true), "the old rows are shown: " .. snap(name))
    throwing = nil
    S.Refresh()
    S.Select(W.item(name))
    check(snap(name) == reference(name) and W.item(name).blacklistWhoClass == nil, "right after the next refresh: " .. snap(name))
end

-- A class cached under another GUID changes which GUID the name stands for: the holder index follows the cache write, so a
-- later sighting under the old GUID is seen as a move (it was not, on either page).
local function narrow(text) S.searchBox:SetText(text); S.Refresh() end
local function color(name) local r = assert(row(name), name .. ": row is visible"); return table.concat(r.name.textColor, ",") end
do
    tick()
    local name = "Quin Cache"
    personal(name)
    local t = config.time
    sight(name, "QG1", t)
    A.refresh(); open(name)
    narrow(name)
    ledger.holderChanges()
    assert(ledger.cacheGuildClass(3, name, "ROGUE", "QZ", t + 50))
    p.Signals.emit("guildClassChanged")
    S.Refresh()
    check(W.item(name).blacklistWhoClass == "ROGUE", "setup: the cached class under QZ shows")
    local classed = color(name)
    sight(name, "QG1", t + 90)
    p.Signals.emit("blacklistLastSeenChanged")
    check(W.item(name).blacklistWhoClass == nil and snap(name) == reference(name), "Personal: the newer sighting under QG1 rules the cache out: " .. snap(name))
    check(color(name) ~= classed, "Personal: the visible row lost the class colour")
    narrow("")
end
do
    tick()
    local name = "Quin Guildcache"
    local t = config.time
    guild.entries = {{name=name, reasonIds={"spam"}}}
    sight(name, "QG1", t)
    S.SetSection("guildBlacklist"); S.RefreshGuildBlacklist()
    narrow(name)
    p.Signals.emit("blacklistLastSeenChanged")
    assert(ledger.cacheGuildClass(3, name, "ROGUE", "QZ", t + 50))
    S.RefreshGuildClasses()
    p.Signals.emit("blacklistLastSeenChanged")
    local classed = color(name)
    sight(name, "QG1", t + 90)
    p.Signals.emit("blacklistLastSeenChanged")
    check(color(name) ~= classed, "Guild: the newer sighting under QG1 repaints the visible row without the class")
    narrow("")
    S.SetSection("blacklist")
end

-- The same class and GUID read again later changes only the entry's time: that can make the cached GUID the name's newest.
do
    tick()
    local name = "Lara Later"
    personal(name)
    local t = config.time
    assert(ledger.cacheGuildClass(3, name, "ROGUE", "LG1", t))
    sight(name, "LG2", t + 10)
    A.refresh(); open(name); narrow(name)
    check(W.item(name).blacklistWhoClass == nil, "setup: the newer sighting rules the cache out")
    local classless = color(name)
    local count = ledger.holderChanges()
    assert(not ledger.cacheGuildClass(3, name, "ROGUE", "LG1", t + 50), "setup: same class and GUID is no class change")
    check(ledger.holderChanges() ~= count, "a later read of the same class and GUID moves the holders")
    p.Signals.emit("blacklistLastSeenChanged")
    check(W.item(name).blacklistWhoClass == "ROGUE" and color(name) ~= classless, "the row now shows the class")
    narrow("")
end

-- An ordinary repeat observe (same class, GUID, start, same second) is no class edit: the next holder read rebuilds no
-- index; a changed class does. A stored row counts the index's reads of its last sighting (one per rebuild).
do
    tick()
    local reads = 0
    local probe = setmetatable({id=900, playerId=1, region=3, name="Probe Row", guid="PR1", startedAt=1, endedAt=1, target=true},
        {__index=function(_, k) if k == "lastObservedAt" then reads = reads + 1; return 1 end end})
    table.insert(e.WhowhoEncounterDB.regions[3], probe)
    local id = assert(ledger.start({id=9, guild=true, name="Tick Steady", guid="TS1"}, 3, config.time))
    ledger.observe(id, true, false, 0, "Durotar", nil, false, false, "MAGE", nil)
    ledger.holderChanges()
    check(reads > 0, "setup: the probe row is read by an index rebuild")
    reads = 0
    ledger.observe(id, true, false, 0, "Durotar", nil, false, false, "MAGE", nil)
    ledger.holderChanges()
    check(reads == 0, "a repeat observe of the same player rebuilds no index: " .. reads)
    assert(ledger.cacheGuildClass(3, "Tick Steady", "PRIEST", "TS1", config.time))
    ledger.holderChanges()
    check(reads == 1, "a changed class rebuilds it once: " .. reads)
    ledger.holderChanges()
    check(reads == 1, "and an unchanged one again does not: " .. reads)
    ledger.stop(id, 0)
end

-- In combat with the page open: same result, no error.
do
    tick()
    local name = "Cora Combat"
    personal(name)
    assert(ledger.cacheGuildClass(3, name, "MAGE", "GA-" .. name, config.time))
    A.refresh(); open(name)
    sight(name, "GB-" .. name, config.time + 30)
    e.InCombatLockdown = function() return true end
    local seenErrors = #errors
    local ok, err = pcall(p.Signals.emit, "blacklistLastSeenChanged")
    e.InCombatLockdown = function() return false end
    check(ok and #errors == seenErrors, "no error in combat: " .. tostring(err or errors[1]))
    check(snap(name) == reference(name) and W.item(name).blacklistWhoClass == nil, "same result in combat: " .. snap(name))
end

print("RESULT personal_class_moved " .. passed .. " passed")
