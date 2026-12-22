-- Achievement engine: callers report facts, the engine alone matches rules, saves unlocks and
-- hands new ones to one listener. Frame-free; the only clock and region reads are injected at init.
-- Facts apply synchronously and never throw into the caller; the listener only gets an emit queue.
local P = WhowhoPreview
local E = {}
P.Achievements = E

local Catalog, Rules, Store = P.AchievementCatalog, P.AchievementRules, P.AchievementStore

local store, region, regionNow, clock
local index, ids, progress, queue = {}, {}, {}, {}
local listener, emitting

-- Last swallowed error and where it happened (/dump WhowhoPreview.Achievements.lastError); the error itself also goes to the error handler.
-- It never raises, so a failure inside flush or a guard cannot leave emitting set.
function E.fail(where, err)
    -- Text, hidden-value check and cut in one protected step: a hidden value or a failing tostring gives the fallback, never an error.
    local ok, text = pcall(function()
        local hidden = type(issecretvalue) == "function" and issecretvalue
        if hidden and hidden(err) then return nil end
        local plain = tostring(err)
        if hidden and hidden(plain) then return nil end
        return string.sub(plain, 1, 200)
    end)
    E.lastError = where .. ": " .. (ok and type(text) == "string" and text or "(unreadable error)")
    P.Signals.try(error, err, 0)
end

-- pcall that records a failure instead of dropping it.
local function guard(where, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then E.fail(where, err) end
end

-- A veteran-only row is hidden unless the save belongs to a veteran.
local function hiddenRow(row)
    return row.veteran == true and not (store and store.veteran())
end

-- Rows by fact kind, in catalog order; pending and hidden rows never enter.
local function buildIndex()
    index, ids = {}, {}
    for _, row in ipairs(Catalog.list) do
        local rule = Rules.rules[row.rule]
        if rule and not hiddenRow(row) then
            ids[#ids + 1] = row.id
            for kind in pairs(rule.kinds) do
                if Rules.listens(row, kind) then
                    index[kind] = index[kind] or {}
                    table.insert(index[kind], row)
                end
            end
        end
    end
end

-- Binds the engine to its saved table and region. Returns the table for the global (nil without
-- a table to keep). The engine stays off for a bad region, an unreadable save or a bad bucket.
-- Called from the listener it changes nothing and returns the table it was given.
function E.init(options)
    if emitting then return type(options) == "table" and options.saved or nil end
    store, region, regionNow, clock = nil, nil, nil, nil
    progress, queue, listener, emitting = {}, {}, nil, false
    if type(options) ~= "table" then buildIndex(); return nil end
    local keep, opened = Store.open(options.saved)
    -- The verdict is recorded as soon as the save is readable, even if the region is not.
    if opened then opened.recordVeteran(options.veteran) end
    if opened and opened.usable(options.region) and type(options.regionNow) == "function"
        and type(options.now) == "function" then
        store, region, regionNow, clock = opened, options.region, options.regionNow, options.now
    end
    buildIndex()
    return keep
end

local function earn(id, at)
    if store.earn(region, id, at) then queue[#queue + 1] = id end
end

local function measured(row, rule, summary, at)
    local n = rule.measure(summary, row)
    if type(n) ~= "number" then return end
    progress[row.id] = n
    if n >= row.target then earn(row.id, at) end
end

local function keyed(row, rule, fact, at)
    local key = rule.key(fact, row)
    if type(key) ~= "string" then return end
    if row.target <= 1 or store.addKey(region, row.id, key, row.target) >= row.target then earn(row.id, at) end
end

-- A friendSeen fact gains moved and dayZones from the stored rows; nil when they cannot be read,
-- or when every zone rule is earned (nothing left to learn, so no more rows are written).
local function derive(fact)
    if fact.kind ~= "friendSeen" then return fact end
    local open = false
    for _, row in ipairs(index.friendSeen or {}) do
        if not store.isEarned(region, row.id) then open = true end
    end
    if not open then return nil end
    local moved, dayZones = store.noteSeen(region, fact.guid, fact.zone, fact.day)
    if moved == nil then return nil end
    return {kind=fact.kind, region=region, zone=fact.zone, moved=moved, dayZones=dayZones}
end

-- Runs one fact through the rules that listen to its kind; a throwing matcher skips that row.
local function apply(fact, at)
    if fact.region ~= region then return end
    fact = derive(fact)
    if not fact then return end
    local rows, summary = index[fact.kind], nil
    for _, row in ipairs(rows or {}) do
        if not store.isEarned(region, row.id) then
            local rule = Rules.rules[row.rule]
            if rule.measure then
                if summary == nil then
                    summary = Rules.summarize(fact.store, region) or false
                end
                if summary then guard("measure", measured, row, rule, summary, at) end
            else
                guard("key", keyed, row, rule, fact, at)
            end
        end
    end
end

local function body(list)
    if not store or regionNow() ~= region then return end
    local at = clock()
    if not Store.validTime(at) then return end
    for _, fact in ipairs(list) do guard("apply", apply, fact, at) end
end

-- A report made by the listener lands in the queue; the running loop delivers it next.
local function flush()
    if emitting or not listener then return end
    emitting = true
    while #queue > 0 do
        local id = table.remove(queue, 1)
        guard("listener", listener, id)
    end
    emitting = false
end

function E.reportAll(list)
    guard("report", body, list)
    flush()
end

function E.report(fact) E.reportAll({fact}) end

-- One listener. Replaces the queue with every earned, unannounced id (catalog order).
-- Refused (false) from inside the listener, so the running loop stays intact.
function E.listen(fn)
    if emitting or type(fn) ~= "function" then return false end
    listener = fn
    queue = store and store.unannounced(region, ids) or {}
    flush()
    return true
end

-- Call once the unlock is on screen; it will not be emitted again after a reload.
function E.markAnnounced(id)
    return store ~= nil and store.markAnnounced(region, id)
end

-- True for a row the page must skip, in its rows and in every "N of M" count (veteran-only row, non-veteran save).
function E.hidden(id)
    local row = Catalog.byId[id]
    return row ~= nil and hiddenRow(row)
end

-- "earned", at / "progress", n, target / "locked". Progress of a measure lives in memory only.
function E.state(id)
    local row = Catalog.byId[id]
    local rule = row and Rules.rules[row.rule]
    if not store or not rule then return "locked" end
    if store.isEarned(region, id) then return "earned", store.earnedAt(region, id) end
    local n = rule.key and row.target > 1 and store.keyCount(region, id) or progress[id] or 0
    if n > 0 then return "progress", n, row.target end
    return "locked"
end
