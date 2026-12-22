-- Group recorder: writes who the player groups with, and where, into GroupStore.
-- Two lanes: the home group (PvE list), and the player's own team in a battleground or arena (PvP list, one group per match).
-- The home lane reads nothing for groups the instance queue assembled; the match lane never writes player rows or instances.
-- A player is written only after the Groups setting's stay (5, 10 or 15 min) in the home party, so short swap parties and passers-by leave no trace.
-- One group is one lineup: a newcomer joins the open group, unless a member recorded in it has left; then a new group starts.
-- A raid is one group per raid: its roster moves all night, so the swap rule applies to parties only.
-- A home group is a raid only after 120 s of raid reads, for a new group and an existing one alike: the kind is saved, so a /reload keeps it.
local P = WhowhoPreview
local A = P.manual
local read, member = A.nativeRead.read, A.nativeRead.member
local reader = A.unitReader
local recorder = {}
A.groupRecorder = recorder

local RETRIES, DELAY = 3, 2
local HOLD = RETRIES * DELAY
-- Seconds a player must stay in the party before being recorded: layer-swap parties and one-mob groups are short.
-- Read live from the setting at each check, never cached.
local function minDwell() return P.SavedSettings.groupDwell(P.db and P.db.groupDwell) end
-- Seconds the roster must read as a raid before a home group is a raid: a mistaken party-raid-party switch marks nothing.
local RAID_DWELL = 120
-- An open group from an earlier login is picked up again only within this many seconds of its last write.
local RESUME_WINDOW = 3600
local FIELDS = {class=true, level=true, faction=true}
local revision = 0
-- True while a read found members whose names are not loaded: UNIT_NAME_UPDATE then re-reads.
local waiting = false
-- The open group: id, kind, the member guids and instance ids already written and the (guid, instance) pairs credited.
-- A reload rebuilds it from the store.
local session
-- Server time of the first raid read of the current home stretch; a party read ends it. Not per group: a group begun
-- during the stretch counts it too. Home lane only.
local raidSince
-- guid -> server time first seen in the home party, for players not yet recorded. Memory only, never saved.
-- Kept through reads where the player's slot is unreadable; dropped when the player is gone from the roster.
local seen = {}
-- The dwell timer armed (revision:due), so one pending member arms one timer.
local armed
-- Server time of the first read that held newcomers back for a name still loading; the wait ends HOLD seconds later,
-- whatever roster events come meanwhile. A read with nothing to hold clears it. Parties only: a raid never holds.
local holdSince
-- True while the one extra retry timer of a held read is armed.
local pending = false
-- The latest day used: a clock set back must not earn another day point.
local lastDay
-- The module locals above (session, seen, holdSince) belong to the lane in use ("pve" or "pvp"); useLane parks them and
-- restores the other lane's, so a match never touches the home group's state.
local lane, parked = "pve", {}
local function useLane(side)
    if side == lane then return end
    parked[lane] = {session=session, seen=seen, holdSince=holdSince}
    local saved = parked[side] or {}
    session, seen, holdSince, lane = saved.session, saved.seen or {}, saved.holdSince, side
    parked[side] = nil
end
local function forgetAll()
    seen, raidSince = {}, nil
    for _, saved in pairs(parked) do saved.seen = {} end
end

local function store() return P.GroupStore.active end

-- Server time and calendar day, or nil when either is unreadable.
local function clock()
    local now = read(GetServerTime)
    if type(now) ~= "number" or now < 0 or now % 1 ~= 0 then return end
    local day = read(date, "%Y-%m-%d", now)
    if type(day) ~= "string" or not day:match("^%d%d%d%d%-%d%d%-%d%d$") then return end
    if lastDay and day < lastDay then day = lastDay end
    lastDay = day
    return now, day
end

-- The match lane's view of the store: the calls the shared code makes, on the PvP list. The PvE-only calls (instances, played,
-- markRaid) are absent, so a stray one fails loudly. Batching and trim stay on the base store.
local function pvpView(s)
    local v = s.pvp
    return {openGroupId=v.open, groups=v.groups, beginGroup=v.begin, groupMember=v.member, touchGroup=v.touch,
        endGroup=v["end"], noteMember=v.noteMember}
end

-- A copy of the open group saved by the store, or nil.
local function openSaved(s, region)
    local id = s.openGroupId(region)
    for _, group in ipairs(id and s.groups(region) or {}) do
        if group.id == id then return group end
    end
end

-- Ends the open group. One left by an earlier login ended when it was last written, not now.
local function finish(s, region, now)
    local id, at = session and session.id, now
    session, seen, holdSince, raidSince = nil, {}, nil, nil
    if not id then
        local group = openSaved(s, region)
        if group then
            id = group.id
            if group.endAt < now - RESUME_WINDOW then at = group.endAt end
        end
    end
    return id ~= nil and s.endGroup(region, id, at) == true
end

-- Closes the match group at its last write and drops the match lane's memory. Returns whether a group closed.
local function endMatch(s, region)
    local back = lane
    useLane("pvp")
    local v = pvpView(s)
    local saved = openSaved(v, region)
    session, seen, holdSince = nil, {}, nil
    useLane(back)
    return saved ~= nil and v.endGroup(region, saved.id, saved.endAt) == true
end

-- The open group saved by a previous login, when recent, and the guids recorded in it.
local function savedOpen(s, region, now)
    local group, known = openSaved(s, region), {}
    if not group or math.abs(now - group.endAt) > RESUME_WINDOW then return nil, known end
    for _, entry in ipairs(group.members) do
        if type(entry) == "table" and type(entry.guid) == "string" then known[entry.guid] = true end
    end
    return group, known
end

-- Forgets first-seen times of players absent from this read, unless slots that may hold a player (people) could hold them all:
-- a name still loading must not restart the dwell. More absent players than unreadable slots means someone left.
local function forget(here, people)
    local gone = {}
    for guid in pairs(seen) do
        if not here[guid] then gone[#gone + 1] = guid end
    end
    if #gone <= people then return end
    for _, guid in ipairs(gone) do seen[guid] = nil end
end

-- Splits members into those to write (recorded already, or the set stay in the party) and the rest.
-- Returns them, when the earliest newcomer among them arrived (nil: none), when the next pending one is due,
-- and the guids read in this very read (seen also keeps unreadable ones).
local function dwell(members, known, now, people)
    local here, ready, first, due = {}, {}, nil, nil
    local need = minDwell()
    for _, one in ipairs(members) do
        local at = math.min(seen[one.guid] or now, now)
        seen[one.guid], here[one.guid] = at, true
        if known[one.guid] then
            ready[#ready + 1] = one
        elseif now - at >= need then
            ready[#ready + 1] = one
            if not first or at < first then first = at end
        elseif not due or at + need < due then
            due = at + need
        end
    end
    forget(here, people)
    return ready, first, due, here
end

-- Writes one read batch; returns whether anything a screen shows changed, and when a pending member is due.
-- unknown: slots read without an identity, each may still hold a recorded member; retry: those whose name may still load.
-- people: the unknown slots that are not known non-players (a companion never held a player).
-- The third result is true when newcomers were held back this read.
-- match: "battleground" or "arena" in the match lane (kind is then only the roster prefix): one group per match, treated as a raid.
local function write(s, region, kind, members, unknown, retry, people, place, instance, now, day, match)
    local changed = false
    -- A group the store no longer holds open (cleared, or closed elsewhere) is not written to.
    if session and s.openGroupId(region) ~= session.id then session = nil end
    local group, known
    if session then known = session.members else group, known = savedOpen(s, region, now) end
    -- A match group, live or from an earlier login, is this match only on the same map and kind: otherwise it ends where it was
    -- last written and the players start their stay again (a missed loading-screen event must not merge two matches).
    local old = session or group
    if match and old and (old.place ~= place or old.kind ~= match) then
        local saved = session and openSaved(s, region) or group
        if saved and s.endGroup(region, saved.id, saved.endAt) then changed = true end
        session, seen, group, known = nil, {}, nil, {}
    end
    if not match then raidSince = kind == "raid" and math.min(raidSince or now, now) or nil end
    local dwelt = raidSince ~= nil and now - raidSince >= RAID_DWELL
    local ready, first, due, here = dwell(members, known, now, people)
    if #ready == 0 then
        holdSince = nil
        return changed, due
    end
    if not session and group then session = {id=group.id, kind=group.kind, place=group.place, members=known, played={}, credited={}} end
    -- A group read as a raid for RAID_DWELL s becomes a raid (kept and saved) and stays one when shrunk to a party.
    if session and not match and session.kind ~= "raid" and dwelt then
        session.kind = "raid"
        if s.markRaid(region, session.id) then changed = true end
    end
    -- A raid group never swaps.
    local raid = match ~= nil or (session ~= nil and session.kind == "raid")
    -- Left: a recorded member missing from the read, with no unreadable slot left that could be them.
    local missing = 0
    for guid in pairs(known) do
        if not here[guid] then missing = missing + 1 end
    end
    local hold = false
    -- A newcomer at the set stay while a name still loads could be the replacement for the one who left: written now, it would
    -- sit in the old group's lineup. It waits for the retry or name event; only recorded members are written meanwhile.
    if not raid and first and missing > 0 and missing <= unknown and missing > unknown - retry then
        holdSince = math.min(holdSince or now, now)
        hold = now - holdSince < HOLD
    else
        holdSince = nil
    end
    if hold then
        local kept = {}
        for _, one in ipairs(ready) do
            if known[one.guid] then kept[#kept + 1] = one end
        end
        ready = kept
        if #ready == 0 then return false, due, true end
    end
    -- A group begun before RAID_DWELL s of raid reads is a party, whatever this read shows.
    local gkind = match or (dwelt and "raid" or "party")
    if first and (not session or (not raid and missing > unknown)) then
        -- A new lineup: the group starts when its first newcomer arrived. Beginning it ends the old one at its last write.
        local id = s.beginGroup(region, {kind=gkind, place=place}, first)
        if not id then return false, due end
        session, changed = {id=id, kind=gkind, place=place, members={}, played={}, credited={}}, true
    end
    local credited = false
    for _, one in ipairs(ready) do
        local info = {guid=one.guid, name=one.name, kind=kind, role=reader.role(one.token)}
        local meta = reader.playerMetadata(one.token, nil, FIELDS)
        if meta then info.class, info.level, info.faction = meta.class, meta.level, meta.faction end
        local fresh = not session.members[one.guid]
        if fresh then info.place = place end
        local point = s.noteMember(region, info, now, day)
        if point ~= nil then
            if point then changed = true end
            local added, updated = s.groupMember(region, session.id, {guid=one.guid, name=one.name, class=info.class, joinedIn=place}, now)
            if added and fresh then session.members[one.guid], changed = true, true end
            if updated then changed = true end
            if instance and reader.visible(one.token) then
                local run, dayPoint = s.noteInstance(region, one.guid, instance, now, day)
                if run ~= nil then
                    local key = one.guid .. ":" .. instance.id
                    if run or dayPoint or not session.credited[key] then changed = true end
                    session.credited[key], credited = true, true
                end
            end
        end
    end
    if credited and not session.played[instance.id] and s.groupPlayed(region, session.id, instance, now) then
        session.played[instance.id], changed = true, true
    end
    -- The wait rides the dwell timer: the 120 s point gets a timer even when no roster event comes.
    if raidSince and not dwelt and session and session.kind ~= "raid" and (not due or raidSince + RAID_DWELL < due) then
        due = raidSince + RAID_DWELL
    end
    return changed, due, hold
end

-- One read of the roster. Returns changed, unresolved (a member could not be read yet), due (a member reaches the dwell),
-- seconds to it, and whether newcomers were held back.
local function batch(s, region)
    local iname, kind, id = reader.instance()
    if kind == nil then return end -- an unreadable type cannot be ruled out
    local match = kind == "pvp" and "battleground" or kind == "arena" and "arena" or nil
    useLane(match and "pvp" or "pve")
    if match then raidSince = nil end -- the home raid stretch does not survive a match
    -- The first read outside a match closes its group, at its last write: it needs the PvP list only, and no roster.
    if not match and s.pvp.usable(region) and endMatch(s, region) then P.Signals.emit("groupsChanged") end
    -- Each lane needs its own list: a bad PvE list never stops a match, nor a bad PvP list the home group.
    if not (match and s.pvp.usable(region) or not match and s.usable(region)) then return end
    local prefix, count = reader.groupRoster()
    if not prefix or read(InCombatLockdown) ~= false then return end
    local now, day = clock()
    if not now then return end
    if count == 0 or (prefix == "raid" and count == 1) then
        -- A roster of 0 or 1 does not end a match: members may be loading in.
        if match then return false end
        return finish(s, region, now)
    end
    if not match and reader.homeGroup() ~= true then return end
    local members, unknown, retry, people = {}, 0, 0, 0
    for i = 1, count do
        local token = prefix .. i
        local name, guid, issue = reader.playerIdentity(token)
        if name then
            members[#members + 1] = {token=token, name=name, guid=guid}
        elseif issue ~= "self" then
            -- Only an unreadable name is retried, but no slot without an identity ever counts as a leave.
            unknown = unknown + 1
            if issue ~= "non-player" then people = people + 1 end
            if issue ~= "absent" and issue ~= "non-player" then retry = retry + 1 end
        end
    end
    local unresolved = retry > 0
    if #members == 0 then forget({}, people); return false, unresolved end
    local named = type(iname) == "string" and iname ~= ""
    local inside = (kind == "party" or kind == "raid") and named
    local instance = inside and type(id) == "number" and {id=id, name=iname} or nil
    -- A match is named after its map: with no readable name nothing is compared or written (the zone text may differ). Read again.
    if match and not named then return false, true end
    -- Read now, when members are first written (after the stay), not where the party formed.
    local place = (inside or match) and iname or reader.zone()
    if not place then return false, true end
    -- Each write would trim: the trim runs once, after the batch.
    s.batching = true
    local ok, changed, due, hold = pcall(write, match and pvpView(s) or s, region, prefix, members, unknown, retry, people, place, instance, now, day, match)
    s.batching = false
    s.trim(now)
    if not ok then error(changed, 0) end
    return changed, unresolved, due, due and math.max(due - now, 1), hold
end

local run
local timed
-- The timer callback is guarded like the events: a throw repeats every 2 s, so it backs off.
-- A run the back-off skips is tried again in 2 s: a waiting member may have no other timer.
local function later(left, mine, delay, key)
    local after = member(C_Timer, "After")
    timed = timed or P.Signals.guard(function(l, m) run(l, m) end, function(l, m) if m == revision then later(l, m) end end)
    if type(after) == "function" then
        pcall(after, delay or DELAY, function()
            if key == "hold" then pending = false elseif key and armed == key then armed = nil end
            timed(left, mine)
        end)
    end
end

-- A newer event bumps revision, which retires the older timers and retries.
function run(left, mine)
    if mine ~= revision then return end
    local s, region = store(), A.region
    -- Without the address book the store keeps every row (none is a Friend's), so nothing is written.
    -- Each lane checks its own list in batch.
    if not A.store or not s or not region or not (s.usable(region) or s.pvp.usable(region)) then waiting = false; return end
    local ok, changed, unresolved, due, wait, hold = pcall(batch, s, region)
    if not ok then
        -- A quiet party may send no event: a read that throws is tried once more (left -1 marks that try).
        if left >= 0 then later(-1, mine) end
        error(changed, 0)
    end
    waiting = unresolved == true
    if changed then P.Signals.emit("groupsChanged") end
    if unresolved and left > 0 then later(left - 1, mine)
    -- The dwell timer and name events run with no retries left: a held read gets one timer to read again.
    elseif hold and not pending then pending = true; later(0, mine, nil, "hold") end
    -- No roster event may come: a timer reads when the earliest pending member reaches the dwell.
    if due and armed ~= mine .. ":" .. due then
        armed = mine .. ":" .. due
        later(0, mine, wait, armed)
    end
end

-- False when a read could not write or close anything: solo with no open group, or a group that is not a home group.
-- A battleground or arena counts as a group whenever a roster is there.
local function wanted()
    local s, region = store(), A.region
    local prefix, count = reader.groupRoster()
    if prefix == nil or s == nil or region == nil or not A.store then return false end
    local _, kind = reader.instance()
    if (kind == "pvp" or kind == "arena") and count > 0 then return true end
    if count > 0 and reader.homeGroup() == true then return true end
    return session ~= nil or s.openGroupId(region) ~= nil or s.pvp.open(region) ~= nil
end

-- Saves the stay setting (a choice of SavedSettings) and re-reads: a due time armed under the old value is retired.
function recorder.setDwell(value)
    if not P.db or P.SavedSettings.groupDwell(value) ~= value then return false end
    P.db.groupDwell = value
    recorder.schedule()
    return true
end

-- Roster events restart one timer; the read runs when it fires.
function recorder.schedule()
    revision, pending = revision + 1, false
    if wanted() then later(RETRIES, revision) else forgetAll() end
end

-- Reads now; combat end calls it for a read skipped in combat.
function recorder.recheck()
    revision, pending = revision + 1, false
    if wanted() then run(RETRIES, revision) else forgetAll() end
end

-- Leaving the home group ends the session at once; an instance group going away is only a roster change.
-- Inside a battleground or arena nothing ends: the match group ends when the match does.
function recorder.left(category)
    local s, region = store(), A.region
    local home = reader.homeCategory()
    local other = A.nativeRead.readable(category) and type(category) == "number" and home ~= nil and category ~= home
    local _, kind = reader.instance()
    if s and region and s.usable(region) and not other and kind ~= nil and kind ~= "pvp" and kind ~= "arena" then
        local now = clock()
        useLane("pve")
        if now and finish(s, region, now) then P.Signals.emit("groupsChanged") end
    end
    recorder.schedule()
end

-- Leaving the world (/reload, logout, loading screen) stamps the open group as seen now, so a quiet group still resumes.
function recorder.leaving()
    local s, region = store(), A.region
    if not (s and region) then return end
    local _, kind = reader.instance()
    if kind == nil then return end
    local match = kind == "pvp" or kind == "arena"
    if not (match and s.pvp.usable(region) or not match and s.usable(region)) then return end
    useLane(match and "pvp" or "pve")
    local t = match and pvpView(s) or s
    if not (session and t.openGroupId(region) == session.id) then return end
    local now = clock()
    if now then t.touchGroup(region, session.id, now) end
end

-- A loading screen that is not a /reload or a login ends the match group: a new match, or the way out of the old one.
-- Both arguments must be readable and false; anything else counts as a reload, so a missing argument never splits a match
-- (the first read outside a match still closes it).
function recorder.entering(initial, reload)
    local function plain(value) return type(issecretvalue) ~= "function" or not issecretvalue(value) end
    if not (plain(initial) and plain(reload) and initial == false and reload == false) then return end
    local s, region = store(), A.region
    if s and region and s.pvp.usable(region) and endMatch(s, region) then P.Signals.emit("groupsChanged") end
end

function recorder.install()
    if recorder.frame or type(CreateFrame) ~= "function" then return end
    local frame = CreateFrame("Frame")
    recorder.frame = frame
    -- A throw repeats per roster event: the work backs off (per event name). A skipped event reads again on the next run.
    local missed = false
    local work = P.Signals.guardEach(function(event, arg, reload)
        if event == "UNIT_NAME_UPDATE" and not missed then run(0, revision)
        elseif event == "GROUP_LEFT" then recorder.left(arg)
        elseif event == "PLAYER_ENTERING_WORLD" then recorder.entering(arg, reload); recorder.schedule()
        elseif event == "PLAYER_REGEN_ENABLED" or missed then recorder.recheck()
        else recorder.schedule() end
        missed = false
    end, function() missed = true end)
    frame:SetScript("OnEvent", function(_, event, arg, reload)
        if event == "PLAYER_LEAVING_WORLD" then P.Signals.try(recorder.leaving); return end
        if event == "UNIT_NAME_UPDATE" then
            -- No revision bump: an unrelated unit must not retire the armed retry.
            if not waiting or type(arg) ~= "string" or (type(issecretvalue) == "function" and issecretvalue(arg)) then return end
            if not (arg:match("^party%d$") or arg:match("^raid%d+$")) then return end
        end
        work(event, arg, reload)
    end)
    for _, event in ipairs({"GROUP_ROSTER_UPDATE", "GROUP_LEFT", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "UNIT_NAME_UPDATE"}) do
        pcall(frame.RegisterEvent, frame, event)
    end
end
