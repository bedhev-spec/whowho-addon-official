-- Achievement store: frame-free, mutates the saved table in place (WhowhoAchievementDB).
-- Rows are checked where they are used, type first; anything unreadable is kept as is.
local P = WhowhoPreview
local S = {}
P.AchievementStore = S

local function positiveInteger(value)
    return type(value) == "number" and value >= 1 and value % 1 == 0
end

-- Same test as the encounter ledger's stamp: a finite whole number of seconds, 0 or more.
local function timestamp(value)
    return type(value) == "number" and value >= 0 and value < math.huge and value % 1 == 0
end

S.validTime = timestamp

local SEEN_CAP = 1000

local function count(set)
    local n = 0
    for _ in pairs(set) do n = n + 1 end
    return n
end

-- Returns the table to keep and a store, or the original table and nil (engine off).
function S.open(saved)
    if saved == nil then saved = {version=1, regions={}}
    elseif type(saved) ~= "table" or saved.version ~= 1 or type(saved.regions) ~= "table" then
        return saved, nil
    end
    local regions = saved.regions
    local store = {}

    -- The region's bucket, or nil when the region is unusable. create adds a missing bucket.
    local function bucket(region, create)
        if not positiveInteger(region) then return nil end
        local b = regions[region]
        if b == nil then
            if not create then return nil end
            b = {earned={}, keys={}}
            regions[region] = b
            return b
        end
        if type(b) ~= "table" or (b.earned ~= nil and type(b.earned) ~= "table")
            or (b.keys ~= nil and type(b.keys) ~= "table") then return nil end
        if create then b.earned, b.keys = b.earned or {}, b.keys or {} end
        return b
    end

    function store.veteran() return saved.veteran == true end
    -- Records the veteran flag once and never re-guesses it. hint: older WhoWho data existed at the first load.
    -- A save that already earned Thanks belongs to a veteran.
    function store.recordVeteran(hint)
        if type(saved.veteran) == "boolean" then return end
        local flag = hint == true
        for _, b in pairs(regions) do
            if type(b) == "table" and type(b.earned) == "table" and b.earned["whowho.thanks"] ~= nil then flag = true end
        end
        saved.veteran = flag
    end
    -- False for a region that is not a positive integer or whose bucket has the wrong type.
    function store.usable(region)
        return positiveInteger(region) and (regions[region] == nil or bucket(region) ~= nil)
    end
    -- Any non-nil row counts as earned, even one this build cannot read.
    function store.isEarned(region, id)
        local b = bucket(region)
        return b ~= nil and b.earned ~= nil and b.earned[id] ~= nil
    end
    -- The unlock time of a readable row, else nil.
    function store.earnedAt(region, id)
        local b = bucket(region)
        local row = b and b.earned and b.earned[id]
        return type(row) == "table" and type(row.at) == "number" and row.at or nil
    end
    -- True only when newly earned; an existing row is never written over.
    function store.earn(region, id, at)
        if type(id) ~= "string" or not timestamp(at) then return false end
        local b = bucket(region, true)
        if not b or b.earned[id] ~= nil then return false end
        b.earned[id] = {at=at, announced=false}
        return true
    end
    -- Only a readable row can be marked.
    function store.markAnnounced(region, id)
        local b = bucket(region)
        local row = b and b.earned and b.earned[id]
        if type(row) ~= "table" then return false end
        row.announced = true
        return true
    end
    -- Adds key to the id's set, never beyond cap. Returns the set size (0 when unusable).
    function store.addKey(region, id, key, cap)
        if type(id) ~= "string" or type(key) ~= "string" or not positiveInteger(cap) then return 0 end
        local b = bucket(region, true)
        if not b then return 0 end
        local set = b.keys[id]
        if set == nil then set = {}; b.keys[id] = set end
        if type(set) ~= "table" then return 0 end
        local size = count(set)
        if set[key] == nil and size < cap then set[key] = true; size = size + 1 end
        return size
    end
    function store.keyCount(region, id)
        local b = bucket(region)
        local set = b and b.keys and b.keys[id]
        return type(set) == "table" and count(set) or 0
    end
    -- Records where a friend was met: seen[guid] = {zone=last zone, day=calendar day, zones=today's zones, max 3}.
    -- Returns moved (last zone differed) and the zones met today, or nil when unusable.
    -- Rows stop at SEEN_CAP friends: a new friend beyond it is judged without being stored.
    function store.noteSeen(region, guid, zone, day)
        if type(guid) ~= "string" or guid == "" or type(zone) ~= "string" or zone == "" or #zone > 100
            or type(day) ~= "string" or not day:match("^%d%d%d%d%-%d%d%-%d%d$") then return nil end
        local b = bucket(region, true)
        if not b then return nil end
        if b.seen == nil then b.seen = {} end
        local seen = b.seen
        if type(seen) ~= "table" then return nil end
        local row = seen[guid]
        if row == nil then
            row = {}
            if count(seen) < SEEN_CAP then seen[guid] = row end
        end
        if type(row) ~= "table" or (row.zones ~= nil and type(row.zones) ~= "table") then return nil end
        local moved = type(row.zone) == "string" and row.zone ~= zone
        if row.day ~= day or row.zones == nil then row.day, row.zones = day, {} end
        local zones = row.zones
        if zones[zone] == nil and count(zones) < 3 then zones[zone] = true end
        row.zone = zone
        return moved, count(zones)
    end
    -- Earned ids that still wait for their announcement, in the order given.
    function store.unannounced(region, ids)
        local list, b = {}, bucket(region)
        if not b or not b.earned or type(ids) ~= "table" then return list end
        for _, id in ipairs(ids) do
            local row = b.earned[id]
            if type(row) == "table" and row.announced == false then list[#list + 1] = id end
        end
        return list
    end
    return saved, store
end
