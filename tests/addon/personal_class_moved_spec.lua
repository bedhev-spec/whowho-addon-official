-- A classless Personal entry with no GUID takes the class of the newest GUID seen under its name. A sighting under
-- another character moves that GUID: the shown Personal page repaints (row, detail pane, Check class) and a hidden or
-- other page does no work. Simulated widgets; this does not establish in-game behavior.
local root = arg[1] or "."
local W = dofile(root .. "/tests/addon/who_click_support.lua")(root)
local p, e, s, sends, config = W.p, W.e, W.s, W.sends, W.config
local A, S = W.A, W.S
local ledger = A.encounterLedger
local passed = 0
local function check(ok, msg) assert(ok, msg); passed = passed + 1 end
local key = p.GuildBlacklistName.Key

local shared = {}
local lookupHook
p.GuildBlacklist.bannerLookup = function()
    return function(name)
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
local moved = A.refreshMovedClasses
if moved then A.refreshMovedClasses = function(...) calls = calls + 1; return moved(...) end end
local refresh = S.Refresh
S.Refresh = function(...) paints = paints + 1; return refresh(...) end
local signals = 0
for _, name in ipairs({"bookChanged", "friendsChanged", "blacklistMetadataChanged"}) do
    p.Signals.on(name, function() signals = signals + 1 end)
end
local function reset() arm(); builds, reads, calls, paints, signals = 0, 0, 0, 0, 0 end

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
    check(builds >= 2 and builds <= 4, "the nested build ended: " .. builds .. " builds")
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
    check(builds == 2, "the build and a second one for the change made during it: " .. builds)
    reset()
    p.Signals.emit("blacklistLastSeenChanged")
    check(builds == 0, "then settled")
    check(snap(name) == reference(name), "the page has the current class")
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
    local ok, err = pcall(p.Signals.emit, "blacklistLastSeenChanged")
    e.InCombatLockdown = function() return false end
    check(ok and #errors == 0, "no error in combat: " .. tostring(err or errors[1]))
    check(snap(name) == reference(name) and W.item(name).blacklistWhoClass == nil, "same result in combat: " .. snap(name))
end

print("RESULT personal_class_moved " .. passed .. " passed")
