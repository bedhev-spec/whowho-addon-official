-- Group recorder: writes who the player groups with, and where, into GroupStore.
-- Reads nothing in battlegrounds, arenas or groups the instance queue assembled.
local P = WhowhoPreview
local A = P.manual
local read, member = A.nativeRead.read, A.nativeRead.member
local reader = A.unitReader
local recorder = {}
A.groupRecorder = recorder

local RETRIES, DELAY = 3, 2
-- An open group from an earlier login is picked up again only within this many seconds of its last write.
local RESUME_WINDOW = 3600
local FIELDS = {class=true, level=true, faction=true}
local revision = 0
-- True while a read found members whose names are not loaded: UNIT_NAME_UPDATE then re-reads.
local waiting = false
-- The open group: id, the member guids and instance ids already written, the (guid, instance) pairs credited.
-- A reload rebuilds it from the store.
local session
-- The latest day used: a clock set back must not earn another day point.
local lastDay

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

-- Battlegrounds and arenas write nothing; an unreadable instance type cannot be ruled out.
local function barred(kind)
    return kind == nil or kind == "pvp" or kind == "arena"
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
    session = nil
    if not id then
        local group = openSaved(s, region)
        if group then
            id = group.id
            if group.endAt < now - RESUME_WINDOW then at = group.endAt end
        end
    end
    return id ~= nil and s.endGroup(region, id, at) == true
end

-- The open group from a previous login, when it is recent and every member now in the group is recorded in it.
local function resume(s, region, members, now)
    local group = openSaved(s, region)
    if not group or math.abs(now - group.endAt) > RESUME_WINDOW then return end
    local known = {}
    for _, entry in ipairs(group.members) do
        if type(entry) == "table" and type(entry.guid) == "string" then known[entry.guid] = true end
    end
    for _, one in ipairs(members) do
        if not known[one.guid] then return end
    end
    return {id=group.id, members=known, played={}, credited={}}
end

-- Writes one read batch; returns whether anything a screen shows changed.
local function write(s, region, kind, members, place, instance, now, day)
    local changed = false
    -- A group the store no longer holds open (cleared, or closed elsewhere) is not written to.
    if session and s.openGroupId(region) ~= session.id then session = nil end
    if not session then
        session = resume(s, region, members, now)
        if not session then
            local id = s.beginGroup(region, {kind=kind, place=place}, now)
            if not id then return false end
            session, changed = {id=id, members={}, played={}, credited={}}, true
        end
    end
    local credited = false
    for _, one in ipairs(members) do
        local info = {guid=one.guid, name=one.name, kind=kind, role=reader.role(one.token)}
        local meta = reader.playerMetadata(one.token, nil, FIELDS)
        if meta then info.class, info.level, info.faction = meta.class, meta.level, meta.faction end
        local fresh = not session.members[one.guid]
        if fresh then info.place = place end
        local point = s.noteMember(region, info, now, day)
        if point ~= nil then
            if point then changed = true end
            if s.groupMember(region, session.id, {guid=one.guid, name=one.name, class=info.class, joinedIn=place}, now) and fresh then
                session.members[one.guid], changed = true, true
            end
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
    return changed
end

-- One read of the roster. Returns changed, unresolved (a member could not be read yet).
local function batch(s, region)
    local iname, kind, id = reader.instance()
    if barred(kind) then return end
    local prefix, count = reader.groupRoster()
    if not prefix or read(InCombatLockdown) ~= false then return end
    local now, day = clock()
    if not now then return end
    if count == 0 or (prefix == "raid" and count == 1) then return finish(s, region, now) end
    if reader.homeGroup() ~= true then return end
    local members, unresolved = {}, false
    for i = 1, count do
        local token = prefix .. i
        local name, guid, issue = reader.playerIdentity(token)
        if name then
            members[#members + 1] = {token=token, name=name, guid=guid}
        elseif issue ~= "self" and issue ~= "absent" and issue ~= "non-player" then
            unresolved = true
        end
    end
    if #members == 0 then return false, unresolved end
    local inside = (kind == "party" or kind == "raid") and type(iname) == "string" and iname ~= ""
    local instance = inside and type(id) == "number" and {id=id, name=iname} or nil
    local place = inside and iname or reader.zone()
    if not place then return false, true end
    -- Each write would trim: the trim runs once, after the batch.
    s.batching = true
    local ok, changed = pcall(write, s, region, prefix, members, place, instance, now, day)
    s.batching = false
    s.trim(now)
    if not ok then error(changed, 0) end
    return changed, unresolved
end

local run
local timed
-- The timer callback is guarded like the events: a throw repeats every 2 s, so it backs off.
local function later(left, mine)
    local after = member(C_Timer, "After")
    timed = timed or P.Signals.guard(function(l, m) run(l, m) end)
    if type(after) == "function" then pcall(after, DELAY, function() timed(left, mine) end) end
end

-- A newer event bumps revision, which retires the older timers and retries.
function run(left, mine)
    if mine ~= revision then return end
    local s, region = store(), A.region
    -- Without the address book the store keeps every row (none is a Friend's), so nothing is written.
    if not A.store or not s or not region or not s.usable(region) then waiting = false; return end
    local changed, unresolved = batch(s, region)
    waiting = unresolved == true
    if changed then P.Signals.emit("groupsChanged") end
    if unresolved and left > 0 then later(left - 1, mine) end
end

-- False when a read could not write or close anything: solo with no open group, or a group that is not a home group.
local function wanted()
    local s, region = store(), A.region
    local prefix, count = reader.groupRoster()
    if prefix == nil or s == nil or region == nil or not A.store then return false end
    return (count > 0 and reader.homeGroup() == true) or session ~= nil or s.openGroupId(region) ~= nil
end

-- Roster events restart one timer; the read runs when it fires.
function recorder.schedule()
    revision = revision + 1
    if wanted() then later(RETRIES, revision) end
end

-- Reads now; combat end calls it for a read skipped in combat.
function recorder.recheck()
    revision = revision + 1
    if wanted() then run(RETRIES, revision) end
end

-- Leaving the home group ends the session at once; an instance group going away is only a roster change.
function recorder.left(category)
    local s, region = store(), A.region
    local home = reader.homeCategory()
    local other = A.nativeRead.readable(category) and type(category) == "number" and home ~= nil and category ~= home
    local _, kind = reader.instance()
    if s and region and s.usable(region) and not other and not barred(kind) then
        local now = clock()
        if now and finish(s, region, now) then P.Signals.emit("groupsChanged") end
    end
    recorder.schedule()
end

-- Leaving the world (/reload, logout, loading screen) stamps the open group as seen now, so a quiet group still resumes.
function recorder.leaving()
    local s, region = store(), A.region
    if not (session and s and region and s.usable(region) and s.openGroupId(region) == session.id) then return end
    local _, kind = reader.instance()
    if barred(kind) then return end
    local now = clock()
    if now then s.touchGroup(region, session.id, now) end
end

function recorder.install()
    if recorder.frame or type(CreateFrame) ~= "function" then return end
    local frame = CreateFrame("Frame")
    recorder.frame = frame
    -- A throw repeats per roster event: the work backs off (per event name). A skipped event reads again on the next run.
    local missed = false
    local work = P.Signals.guardEach(function(event, arg)
        if event == "UNIT_NAME_UPDATE" and not missed then run(0, revision)
        elseif event == "GROUP_LEFT" then recorder.left(arg)
        elseif event == "PLAYER_REGEN_ENABLED" or missed then recorder.recheck()
        else recorder.schedule() end
        missed = false
    end, function() missed = true end)
    frame:SetScript("OnEvent", function(_, event, arg)
        if event == "PLAYER_LEAVING_WORLD" then pcall(recorder.leaving); return end
        if event == "UNIT_NAME_UPDATE" then
            -- No revision bump: an unrelated unit must not retire the armed retry.
            if not waiting or type(arg) ~= "string" or (type(issecretvalue) == "function" and issecretvalue(arg)) then return end
            if not (arg:match("^party%d$") or arg:match("^raid%d+$")) then return end
        end
        work(event, arg)
    end)
    for _, event in ipairs({"GROUP_ROSTER_UPDATE", "GROUP_LEFT", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "UNIT_NAME_UPDATE"}) do
        pcall(frame.RegisterEvent, frame, event)
    end
end
