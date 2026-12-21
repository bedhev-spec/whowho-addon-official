-- Group store: frame-free, mutates the saved table in place (WhowhoGroupDB).
-- Callers pass values they already read, plus the clock and the calendar day. Rows are checked where used; an unreadable row is kept as is.
local P = WhowhoPreview
local S = {}
P.GroupStore = S

local MAX_AGE, MAX_PLAYERS = 30 * 86400, 300
local MAX_PLAYED, MAX_DAY_RUNS = 5, 3
local ROLES = {TANK=true, HEALER=true, DAMAGER=true}
local KINDS = {party=true, raid=true}
-- One list of groups in a region bucket. PvP lives in its own list so matches never push PvE groups out; alone: it is judged apart from players and groups.
local PVE = {field="groups", kinds=KINDS, groups=60, members=80}
local PVP = {field="pvpGroups", kinds={battleground=true, arena=true}, groups=30, members=80, alone=true}

local function whole(value, low)
    return type(value) == "number" and value >= low and value < math.huge and value % 1 == 0
end
local function text(value, max) return type(value) == "string" and value ~= "" and #value <= max end
local function dayKey(value) return type(value) == "string" and value:match("^%d%d%d%d%-%d%d%-%d%d$") ~= nil end
local function count(set)
    local n = 0
    for _ in pairs(set) do n = n + 1 end
    return n
end
local function copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for key, item in pairs(value) do out[key] = copy(item) end
    return out
end
-- A complete two-part name and a GUID: the only identity a row is made for.
local function identity(guid, name) return text(guid, 100) and P.CharacterName.IsComplete(name) end

-- A player row whose counters and lists have the types this build writes.
local function readable(row)
    return type(row) == "table" and (row.days == nil or whole(row.days, 0)) and (row.runs == nil or whole(row.runs, 0))
        and (row.playedIn == nil or type(row.playedIn) == "table") and (row.dayRuns == nil or type(row.dayRuns) == "table")
        and (row.groupedIn == nil or type(row.groupedIn) == "table") and (row.day == nil or type(row.day) == "string")
end
local function readableGroup(group)
    return type(group) == "table" and whole(group.endAt, 0) and type(group.members) == "table" and type(group.played) == "table"
end
-- Members carry no timestamp and are appended in join order, so the head is the longest-held entry: it goes first.
local function capMembers(group, limit)
    local members = group.members
    for _ = 1, #members - limit do table.remove(members, 1) end
end
-- A bucket's players and groups have the types this build writes; the PvP list is judged apart.
local function pveReadable(b) return (b.players == nil or type(b.players) == "table") and (b.groups == nil or type(b.groups) == "table") end
local function pvpReadable(b) return b.pvpGroups == nil or type(b.pvpGroups) == "table" end

-- The day point: +1 the first time a player is seen on a later calendar day than the row's. Returns whether it was earned.
local function rollDay(row, day)
    if row.day == day or (dayKey(row.day) and day <= row.day) then return false end
    row.day, row.dayRuns = day, {}
    row.days = (row.days or 0) + 1
    return true
end

-- Returns the table to keep and a store, or the original table and nil (feature off).
-- options: isFriend(region, guid, name) keeps a Friend's row through trim and clear; now() lets open trim.
-- store.batching = true holds back the trim of each write: the caller sets it false and calls store.trim(now) once.
function S.open(saved, options)
    S.active = nil
    if saved == nil then saved = {version=1, regions={}}
    elseif type(saved) ~= "table" or saved.version ~= 1 or type(saved.regions) ~= "table" then
        return saved, nil
    end
    options = type(options) == "table" and options or {}
    local regions, store = saved.regions, {}

    -- The region's bucket, or nil when the region is unusable. create adds what is missing. alone names the PvP list:
    -- it is judged and created by itself, so a bad PvP list never blocks PvE and the reverse.
    local function bucket(region, create, alone)
        if not whole(region, 1) then return nil end
        local b = regions[region]
        if b == nil then
            if not create then return nil end
            b = {players={}, groups={}}
            if alone then b[alone] = {} end
            regions[region] = b
            return b
        end
        if type(b) ~= "table" then return nil end
        if alone then
            if not pvpReadable(b) then return nil end
            if create then b[alone] = b[alone] or {} end
        else
            if not pveReadable(b) then return nil end
            if create then b.players, b.groups = b.players or {}, b.groups or {} end
        end
        return b
    end
    -- A throwing predicate keeps the row.
    local function friend(region, guid, row)
        if type(options.isFriend) ~= "function" then return false end
        local ok, yes = P.Signals.try(options.isFriend, region, guid, type(row) == "table" and row.name or nil)
        return not ok or yes == true
    end

    local function trimPlayers(region, b, now)
        local players, cutoff, total = b.players, now - MAX_AGE, 0
        if not players then return end
        for guid, row in pairs(players) do
            if type(row) == "table" and whole(row.lastAt, 0) then
                if row.lastAt < cutoff and not friend(region, guid, row) then players[guid] = nil
                else total = total + 1 end
            end
        end
        if total <= MAX_PLAYERS then return end
        local list = {}
        for guid, row in pairs(players) do
            if type(row) == "table" and whole(row.lastAt, 0) then list[#list + 1] = {guid=guid, at=row.lastAt} end
        end
        table.sort(list, function(a, b2) if a.at ~= b2.at then return a.at > b2.at end return tostring(a.guid) < tostring(b2.guid) end)
        for i = MAX_PLAYERS + 1, #list do
            local guid = list[i].guid
            if not friend(region, guid, players[guid]) then players[guid] = nil end
        end
    end
    local function trimGroups(list, lim, now)
        if not list then return end
        local cutoff, i = now - MAX_AGE, 1
        while i <= #list do
            if readableGroup(list[i]) and list[i].endAt < cutoff then table.remove(list, i)
            else
                if readableGroup(list[i]) then capMembers(list[i], lim.members) end
                i = i + 1
            end
        end
        i = #list
        while #list > lim.groups and i >= 2 do
            if readableGroup(list[i]) then table.remove(list, i) end
            i = i - 1
        end
    end
    local function trim(region, b, now)
        if store.batching then return end
        if pveReadable(b) then
            trimPlayers(region, b, now)
            trimGroups(b.groups, PVE, now)
        end
        if pvpReadable(b) then trimGroups(b.pvpGroups, PVP, now) end
    end
    -- Every region whose bucket is a table, for an open or a caller that has no write to follow.
    function store.trim(now)
        if not whole(now, 0) then return end
        for region, b in pairs(regions) do
            if whole(region, 1) and type(b) == "table" then trim(region, b, now) end
        end
    end

    -- False for a region that is not a positive integer or whose bucket has the wrong type.
    function store.usable(region) return whole(region, 1) and (regions[region] == nil or bucket(region) ~= nil) end
    -- A copy of the player's row, or nil.
    function store.player(region, guid)
        local b = bucket(region)
        local row = b and b.players and text(guid, 100) and b.players[guid]
        return type(row) == "table" and copy(row) or nil
    end

    -- How many readable player rows the region holds.
    function store.playerCount(region)
        local b, n = bucket(region), 0
        for _, row in pairs(b and b.players or {}) do
            if readable(row) then n = n + 1 end
        end
        return n
    end

    -- info: guid, name, and optional class, level, faction, role, kind, place (where the player was grouped).
    -- Returns true when the day point was earned, false when not, nil when the member was not recorded.
    function store.noteMember(region, info, now, day)
        if type(info) ~= "table" or not identity(info.guid, info.name) or not whole(now, 0) or not dayKey(day) then return nil end
        local b = bucket(region, true)
        if not b then return nil end
        local row = b.players[info.guid]
        if row ~= nil and not readable(row) then return nil end
        row = row or {}
        row.name = info.name
        if text(info.class, 32) then row.class = info.class end
        if whole(info.level, 1) and info.level <= 999 then row.level = info.level end
        if text(info.faction, 32) then row.faction = info.faction end
        if ROLES[info.role] then row.role = info.role end
        if KINDS[info.kind] then row.kind = info.kind end
        if text(info.place, 100) then row.groupedIn = {place=info.place, at=now} end
        row.lastAt = now
        local point = rollDay(row, day)
        b.players[info.guid] = row
        trim(region, b, now)
        return point
    end
    -- instance: id and name. The player must have a readable row. Returns whether the run point was earned and whether the day point was.
    function store.noteInstance(region, guid, instance, now, day)
        if not text(guid, 100) or type(instance) ~= "table" or not whole(instance.id, 1) or not text(instance.name, 100)
            or not whole(now, 0) or not dayKey(day) then return nil end
        local b = bucket(region)
        local row = b and b.players and b.players[guid]
        if not readable(row) then return nil end
        local dayEarned = rollDay(row, day)
        local list = row.playedIn or {}
        row.playedIn = list
        local line
        for i = 1, #list do
            if type(list[i]) == "table" and list[i].id == instance.id then line = table.remove(list, i); break end
        end
        line = line or {}
        line.id, line.name, line.at = instance.id, instance.name, now
        table.insert(list, 1, line)
        for i = #list, MAX_PLAYED + 1, -1 do table.remove(list, i) end
        local runs, earned = row.dayRuns or {}, false
        row.dayRuns = runs
        if runs[instance.id] == nil and count(runs) < MAX_DAY_RUNS then
            runs[instance.id] = true
            row.runs = (row.runs or 0) + 1
            earned = true
        end
        row.lastAt = now
        trim(region, b, now)
        return earned, dayEarned
    end

    local function openGroup(list, id)
        for _, group in ipairs(list or {}) do
            if readableGroup(group) and group.open == true and (id == nil or group.id == id) then return group end
        end
    end
    local function touch(group, now) if now > group.endAt then group.endAt = now end end

    -- The group calls of one list (PvE or PvP). The other list's open group is never read or closed.
    local function groupApi(lim)
        local api, field = {}, lim.field
        local function find(region, create) return bucket(region, create, lim.alone and field) end
        local function openIn(region, id)
            local b = find(region)
            return b and openGroup(b[field], id)
        end
        -- Starts a group (info: kind, place) and returns its id. A group of this list left open before is closed.
        function api.begin(region, info, now)
            if type(info) ~= "table" or not lim.kinds[info.kind] or not text(info.place, 100) or not whole(now, 0) then return nil end
            local b = find(region, true)
            if not b then return nil end
            local id = whole(b.nextGroupId, 1) and b.nextGroupId or 1
            -- The id counter is shared: an id is never reused across the two lists.
            for _, name in ipairs({PVE.field, PVP.field}) do
                for _, group in ipairs(type(b[name]) == "table" and b[name] or {}) do
                    if type(group) == "table" then
                        if name == field then group.open = nil end
                        if whole(group.id, 1) and group.id >= id then id = group.id + 1 end
                    end
                end
            end
            b.nextGroupId = id + 1
            table.insert(b[field], 1, {id=id, startAt=now, endAt=now, kind=info.kind, place=info.place, played={}, members={}, open=true})
            trim(region, b, now)
            return id
        end
        -- The id of the open group, or nil.
        function api.open(region)
            local group = openIn(region)
            return group and group.id or nil
        end
        -- member: guid, name, class and joinedIn (kept only when it differs from the group's place).
        -- A known member takes the current name and a readable class; a missing or unreadable class never erases one.
        -- Returns whether the write was taken, and for a known member whether the entry changed (a screen then needs a repaint).
        function api.member(region, id, member, now)
            local group = whole(now, 0) and type(member) == "table" and identity(member.guid, member.name) and openIn(region, id)
            if not group then return false end
            for _, entry in ipairs(group.members) do
                if type(entry) == "table" and entry.guid == member.guid then
                    local changed = entry.name ~= member.name
                    entry.name = member.name
                    if text(member.class, 32) and entry.class ~= member.class then entry.class, changed = member.class, true end
                    touch(group, now)
                    return true, changed
                end
            end
            local entry = {guid=member.guid, name=member.name}
            if text(member.class, 32) then entry.class = member.class end
            if text(member.joinedIn, 100) and member.joinedIn ~= group.place then entry.joinedIn = member.joinedIn end
            group.members[#group.members + 1] = entry
            capMembers(group, lim.members)
            touch(group, now)
            return true
        end
        -- Moves the open group's end time forward to now; false when the group is not open.
        function api.touch(region, id, now)
            local group = whole(now, 0) and openIn(region, id)
            if not group then return false end
            touch(group, now)
            return true
        end
        api["end"] = function(region, id, now)
            local group = whole(now, 0) and openIn(region, id)
            if not group then return false end
            touch(group, now)
            group.open = nil
            return true
        end
        -- Copies of the readable groups, newest first.
        function api.groups(region)
            local b, list = find(region), {}
            for _, group in ipairs(b and b[field] or {}) do
                if readableGroup(group) then list[#list + 1] = copy(group) end
            end
            return list
        end
        return api
    end

    -- The PvE calls keep their names.
    local pve = groupApi(PVE)
    store.beginGroup, store.openGroupId, store.groupMember = pve.begin, pve.open, pve.member
    store.touchGroup, store.endGroup, store.groups = pve.touch, pve["end"], pve.groups
    -- instance: id and name; one line per instance id.
    function store.groupPlayed(region, id, instance, now)
        local b = bucket(region)
        local group = b and whole(now, 0) and type(instance) == "table" and whole(instance.id, 1) and text(instance.name, 100) and openGroup(b.groups, id)
        if not group then return false end
        for _, line in ipairs(group.played) do
            if type(line) == "table" and line.id == instance.id then touch(group, now); return true end
        end
        group.played[#group.played + 1] = {id=instance.id, name=instance.name}
        touch(group, now)
        return true
    end
    -- Marks the open group a raid (a party that stayed raid). Returns whether it changed.
    function store.markRaid(region, id)
        local b = bucket(region)
        local group = b and whole(id, 1) and openGroup(b.groups, id)
        if not group or group.kind == "raid" then return false end
        group.kind = "raid"
        return true
    end
    -- Drops every group and every player row that is not a current Friend's. PvP groups stay.
    function store.clear(region)
        local b = bucket(region)
        if not b then return false end
        for guid, row in pairs(b.players or {}) do
            if not friend(region, guid, row) then b.players[guid] = nil end
        end
        if b.groups then b.groups = {} end
        return true
    end

    -- PvP groups: the same calls on their own list (store.pvp["end"] closes one). A match records no player rows.
    local pvp = groupApi(PVP)
    store.pvp = pvp
    -- Must return false, not nil: the recorder writes members only when the point is not nil.
    function pvp.noteMember() return false end
    -- False for a region that is not a positive integer or whose PvP list has the wrong type.
    function pvp.usable(region) return whole(region, 1) and (regions[region] == nil or bucket(region, false, PVP.field) ~= nil) end
    -- Drops every PvP group and nothing else.
    function pvp.clear(region)
        local b = bucket(region, false, PVP.field)
        if not b then return false end
        if b.pvpGroups then b.pvpGroups = {} end
        return true
    end

    if type(options.now) == "function" then
        local ok, now = P.Signals.try(options.now)
        if ok then store.trim(now) end
    end
    S.active = store
    return saved, store
end
