-- Exact Who lookups for one Friend or Blacklist entry; an online match feeds the Friend's online time.
local P = WhowhoPreview
local A = P.manual
local read, readable, member = A.nativeRead.read, A.nativeRead.readable, A.nativeRead.member
local result = A.whoResult
local lookup = {cooldownMessage = "Who is cooling down. Try again shortly."}
A.whoLookup = lookup

local window, lifetime = 15, 300
local otherFactionMessage = "Who unavailable for the other faction."
local combatMessage = "Who is unavailable during combat."
local seenNearbyMessage = "Seen nearby in the last 5 minutes."
local identityMessage = "The Blacklist entry or local match changed. Try again."
local api, pending, lastSend, blacklistWork
local contextRevision = 0
local blacklistInWorld = true
local blacklistWorldEvents
local reports = {}
-- Class and level a Who result gave this session; a later Who that finds nothing never erases them.
local known = {}

local function number(value)
    return type(value) == "number" and value == value and value >= 0 and value < math.huge
end

local function same(record, subject)
    return record and record.membership == subject.membership and record.identityState ~= "unresolved"
        and record.id == subject.id and record.region == subject.region
        and record.fullName == subject.fullName and record.guid == subject.guid
end

local function blacklistGuid(record)
    return record.blacklistGuid or (record.lastKnown and record.lastKnown.guid)
end

local function sameBlacklist(record, subject)
    return same(record, subject) and record.createdAt == subject.createdAt and record.updatedAt == subject.updatedAt
        and blacklistGuid(record) == subject.blacklistGuid
end

local function blacklistRecord(subject)
    local record = A.store and A.store.get(subject.id)
    if sameBlacklist(record, subject) then return record end
end

-- The local read (target, plates, roster; GUID-proven, fills lastKnown) runs while the entry has no confirmed class,
-- even when a name-only class shows. Accepted limit: a renamed player's entry still reads by its saved name, which may not find them.
function lookup.canReadBlacklist(item)
    return item and item.membership == "blacklist" and item.identityState == "resolved" and not item.blacklistSavedClass
        and P.CharacterName.IsComplete(item.fullName) and not P.CharacterName.Unsupported(item.fullName)
end

-- The Check class button (and Who) wants a row that shows no class at all.
function lookup.canCheckBlacklist(item)
    return lookup.canReadBlacklist(item) and not item.blacklistWhoClass
end

-- The guild list is usable for a check only while the guild is settled and is the one the row came from.
local function guildReady(scope)
    local backend = P.GuildBlacklist
    local _, status, current = backend.context()
    return status == "ready" and current == scope
end

-- A Guild Blacklist row that shows no class (see EncounterLedger.guildRowClass for what counts), in a ready guild:
-- the button asks this. The click can still be refused later (combat, world, region, cooldown, a changed row) and says why.
function lookup.canCheckGuild(item)
    return item and item.membership == "guildBlacklist" and not item.class and guildReady(item.scope)
        and P.CharacterName.IsComplete(item.fullName) and not P.CharacterName.Unsupported(item.fullName)
end

-- Record state only: a resolved Friend with no class from any source.
function lookup.canCheckFriend(item)
    return item and item.membership == "friend" and item.identityState == "resolved" and not item.class
        and P.CharacterName.IsComplete(item.fullName) and not P.CharacterName.Unsupported(item.fullName)
end

local function currentView(subject)
    for _, item in ipairs(A.records) do
        if same(item, subject) then return item end
    end
end

-- The guild list entry behind a request: still listed, in the same guild scope, whatever the status (an answer
-- needs no ready guild; sending does, see guildReady). Names compare folded: a rewrite of the spelling is the same row.
local function guildEntry(subject)
    local backend = P.GuildBlacklist
    local _, _, current = backend.context()
    local key = P.GuildBlacklistName.Key(subject.fullName)
    if current ~= subject.scope or not key then return end
    for _, entry in ipairs(backend.list()) do
        if P.GuildBlacklistName.Key(entry.name) == key then return entry end
    end
end

local function guildClassless(subject)
    local entry = guildEntry(subject)
    return entry ~= nil and A.encounterLedger.guildRowClass(subject.region, entry.name, entry.class) == nil
end

local function otherFaction(subject)
    if subject.membership == "guildBlacklist" then return false end
    if subject.membership == "blacklist" then
        local item = blacklistRecord(subject)
        local faction = item and item.lastKnown and item.lastKnown.faction
        if not faction then return false end
        local player = A.playerFaction(subject.region)
        return player ~= nil and player ~= faction.value
    end
    local item = currentView(subject)
    if not item or not item.faction then return false end
    local player = A.playerFaction(subject.region)
    item = currentView(subject)
    return player ~= nil and item and item.faction and player ~= item.faction
end
-- The Blacklist pane words its Check class tooltip by the same fact Who refuses on.
lookup.otherFaction = otherFaction

local function context(region)
    return A.region == region and read(GetCurrentRegion) == region and read(InCombatLockdown) == false
end

local function timerCancel(timer)
    if not readable(timer) then return end
    local ok, cancel = pcall(function() return timer.Cancel end)
    if ok and readable(cancel) and type(cancel) == "function" then return cancel end
end

local function repaint()
    A.refresh()
    P.Signals.emit("friendsChanged")
end

-- Tells the footer its held Who text is done; attempt is nil when the entry is gone.
local function settled(id, attempt)
    P.Signals.emit("whoSettled", id, attempt)
end

local function ownsSubject(work)
    local subject = work.subject
    if work.guild then return subject ~= nil and guildEntry(subject) ~= nil end
    if work.blacklist then return subject and blacklistRecord(subject) ~= nil end
    return subject and A.store and same(A.store.get(subject.id), subject)
        and A.targetCheck.attempts[subject.id] == work.attempt
end

local function blacklistEligible(work)
    if work.revision ~= contextRevision or not blacklistInWorld or not work.subject then return false end
    if work.guild then return guildClassless(work.subject) end
    local record = blacklistRecord(work.subject)
    -- work.saving: a session Who report is a name-only class, and the local read of a save runs past it.
    return record and not (record.lastKnown and record.lastKnown.class) and (work.saving or not reports[record.id])
end

local function blacklistIssue(work)
    if not blacklistInWorld then return "Who is unavailable outside the world." end
    local region = work.subject and work.subject.region
    if not region then return identityMessage end
    if A.region ~= region or read(GetCurrentRegion) ~= region then return "Who could not verify your current region." end
    local combat = read(InCombatLockdown)
    if combat == true then return combatMessage end
    if combat ~= false then return "Who could not verify combat state." end
    if work.guild and not guildReady(work.subject.scope) then return identityMessage end
    if not blacklistEligible(work) then return identityMessage end
end

-- True when the saved record already holds this Who class.
local function classKept(subject, class)
    local record = A.store and A.store.get(subject.id)
    return record ~= nil and record.whoSeen ~= nil and record.whoSeen.class == class
end

local function finishBlacklist(work, message, accept)
    local subject = work.subject
    if accept and work.row and blacklistEligible(work) and context(subject.region) then
        local at = read(GetServerTime)
        local opposing = otherFaction(subject)
        if number(at) and not opposing and context(subject.region) and blacklistEligible(work) and not work.interrupted then
            if work.row.class then
                P.Signals.try(A.observeWho, subject, work.row.class, work.row.level, at, function()
                    return context(subject.region) and blacklistEligible(work) and not work.interrupted
                end)
                -- The save can reenter native readers and refresh.
                if blacklistEligible(work) and not work.interrupted then
                    reports[subject.id] = {subject=subject, at=at, class=work.row.class}
                    -- The record decides: a save, no change and a refusal behind the same class all leave it kept.
                    message = classKept(subject, work.row.class) and "Class found through Who." or "Class found, but not saved."
                end
            else
                message = "Who result has no class."
            end
        end
        if work.interrupted then message = "Who check yielded to another search." end
    end
    A.refresh()
    P.Signals.emit("blacklistMetadataChanged")
    if ownsSubject(work) then work.notify(subject, message) end
end

-- A Who row has no GUID: it fills only a Guild row that has no class, and only while the row is still that row.
local function finishGuild(work, message, accept)
    local subject = work.subject
    if accept and work.row and blacklistEligible(work) and context(subject.region) then
        local at = read(GetServerTime)
        if work.row.class then
            local changed = A.encounterLedger.cacheGuildClass(subject.region, subject.fullName, work.row.class, nil, at)
            -- Found only when the row now resolves to a class: a Who row never replaces an entry the resolver trusts.
            local entry = guildEntry(subject)
            if entry and A.encounterLedger.guildRowClass(subject.region, entry.name, entry.class) then
                message = "Class found through Who."
            end
            if changed then P.Signals.emit("guildClassChanged") end
        elseif number(at) then
            message = "Who result has no class."
        end
    end
    if ownsSubject(work) then work.notify(subject, message) end
end

-- Forever's Group Finder Who tab opens its panel on every WHO_LIST_UPDATE, which the client sends instead of
-- chat lines when a search returns many results. Safety net: our lookup mutes it.
local mutedWhoPanel

local function muteWhoPanel()
    local frame = LFGWhoListFrame
    if not readable(frame) or frame == nil then return end
    if read(function() return frame:IsEventRegistered("WHO_LIST_UPDATE") end) ~= true then return end
    if pcall(function() frame:UnregisterEvent("WHO_LIST_UPDATE") end) then mutedWhoPanel = frame end
end

local function unmuteWhoPanel()
    local frame = mutedWhoPanel
    if frame and pcall(function() frame:RegisterEvent("WHO_LIST_UPDATE") end) then mutedWhoPanel = nil end
end

-- Who rows carry no guid. The class and level go on the record as a Who note (never guid-verified: the guild
-- share and Chat fill ignore it); a guid already known for this Friend also takes the level as lastKnown.
local function keepKnown(subject, row, validate)
    if not (row.class or row.level) then return end
    local before = known[subject.id] -- a move or delete forgets it, so it is always this subject's
    known[subject.id] = {subject=subject, class=row.class or before and before.class,
        level=row.level or before and before.level}
    P.Signals.try(A.observeWho, subject, row.class, row.level, row.at, validate)
    local saved = A.store and A.store.get(subject.id)
    local guid = subject.guid or (saved and saved.lastKnown and saved.lastKnown.guid)
    if type(guid) == "string" and guid ~= "" then
        P.Signals.try(A.observe, subject, guid, "Who", row.at, nil, row.level, validate)
    end
end

-- The check lost its subject: the rows still carry the held status, so they are rebuilt too.
local function dropped(id)
    settled(id)
    repaint()
end

local function finish(work, message, accept, validNoMatch)
    if pending ~= work then return end
    pending = nil
    unmuteWhoPanel()
    if work.filter then pcall(work.remove, "CHAT_MSG_SYSTEM", work.filter) end
    if work.cancel then pcall(work.cancel, work.timer) end
    if work.blacklist then
        local ok, err = pcall(function()
            if ownsSubject(work) then (work.guild and finishGuild or finishBlacklist)(work, message, accept)
            elseif work.subject or work.lost then work.notify(work.subject or work.lost, identityMessage) end
        end)
        if blacklistWork == work then blacklistWork = nil end
        if not ok then error(err, 0) end
        return
    end
    if not ownsSubject(work) then dropped(work.id); return end
    local subject = work.subject
    local row
    if accept and work.row and context(subject.region) then
        local at = read(GetServerTime)
        local stamp = number(at) and read(date, "%Y-%m-%d %H:%M", at)
        if type(stamp) == "string" and stamp:match("^%d%d%d%d%-%d%d%-%d%d %d%d:%d%d$") then
            row = { subject=subject, at=at, stamp=stamp, class=work.row.class, level=work.row.level }
        end
    end
    if row and not context(subject.region) then row = nil end
    if not ownsSubject(work) then dropped(work.id); return end
    if row then
        A.noteOnline(subject.id, subject.region, subject.fullName, subject.guid, row.at)
        keepKnown(subject, row, function() return context(subject.region) and ownsSubject(work) end)
        -- The save can reenter native readers and refresh.
        if not ownsSubject(work) then dropped(work.id); return end
    end
    reports[subject.id] = row
    work.attempt.message = row and "Exact Who result found." or message
    work.attempt.observed = row ~= nil
    work.attempt.warning = not row and not validNoMatch
    settled(work.id, work.attempt)
    repaint()
end

local function settle(work)
    if work.interrupted then finish(work, "Who check yielded to another search."); return end
    if work.conflicted then finish(work, "No fresh exact Who result."); return end
    if work.row then finish(work, "Who result became unavailable.", true)
    elseif work.empty then finish(work, "No exact Who result.", false, true)
    else finish(work, "No fresh exact Who result.") end
end

local function defer(work)
    if work.queued then return end
    work.queued = true
    -- Keep filtering the current event on the other chat frames before closing the request.
    pcall(work.after, 0, function() settle(work) end)
end

function lookup.install(enteringWorld)
    if api then return true end
    local native = C_FriendList
    if type(member(native, "SendWho")) ~= "function" or type(hooksecurefunc) ~= "function" then return false end
    local ok = pcall(hooksecurefunc, native, "SendWho", function(name, origin)
        if blacklistWork and blacklistWork.confirmed and pending ~= blacklistWork then
            blacklistWork.interrupted = true
        end
        local at = read(GetTime)
        lastSend = number(at) and at or math.huge
        local work = pending
        if not work then return end
        if work.calling and not work.confirmed and readable(name) and readable(origin)
            and name == work.query and origin == work.origin then
            work.confirmed = true
        else
            work.interrupted = true
            defer(work)
        end
    end)
    if ok then
        api = native
        blacklistWorldEvents = enteringWorld
    end
    return ok
end

local function nativeWhoClosed()
    if not readable(LFGWhoListFrame) then return false end
    local frame = LFGWhoListFrame
    if frame == nil then return true end
    return read(function() return frame:IsForbidden() end) == false
        and read(function() return frame:IsVisible() end) == false
end

local function filter(work, chatFrame, event, message)
    if pending ~= work or work.calling or not work.confirmed or work.interrupted or work.conflicted or not readable(event) or event ~= "CHAT_MSG_SYSTEM"
        or not readable(chatFrame) or (type(chatFrame) ~= "table" and type(chatFrame) ~= "userdata") then return false end
    local at = read(GetTime)
    if not number(at) or at < work.started or at >= work.started + window or not context(work.region) then return false end
    local stage = work.sequences[chatFrame]
    if stage == "closed" then return false end
    local kind, row = result.classify(api, work.name, message, work.singleTotal, work.emptyTotal)
    if not context(work.region) or pending ~= work or work.interrupted then return false end
    if not stage and kind == "row" and not work.empty then
        work.sequences[chatFrame] = row
        return true
    end
    if stage then
        work.sequences[chatFrame] = "closed"
        if kind == "total" and row.details == stage.details and not work.empty then
            if row.class ~= stage.class or (work.row and work.row.class ~= row.class) then
                work.conflicted = true
                defer(work)
                return false
            end
            work.row = row
            defer(work)
            return true
        end
    elseif kind == "empty" and not work.row then
        work.sequences[chatFrame] = "closed"
        work.empty = true
        defer(work)
        return true
    end
    return false
end

-- Exact Who term as Blizzard's player link builds it; the raw name also matches guild and zone.
local function exactQuery(name)
    local tag = read(function() return WHO_TAG_EXACT end)
    local linked = read(member(C_NameUtil, "ReplaceSurnameSeparatorWithLinkSeparator"), name)
    if type(tag) == "string" and tag ~= "" and type(linked) == "string" and linked ~= "" then return tag .. linked end
    return name
end

local function sendRequest(work)
    local subject = work.subject
    if work.blacklist then
        local issue = blacklistIssue(work)
        if issue then return issue end
    elseif not ownsSubject(work) or not context(subject.region) then return end
    local item = not work.blacklist and currentView(subject)
    if item and item.presence == "Seen" and item.seenConnected ~= false then return seenNearbyMessage end
    if otherFaction(subject) then return otherFactionMessage, true end
    if not api or work.blacklist and not blacklistWorldEvents then
        return work.blacklist and "Who request monitoring is unavailable." or nil
    end
    if not nativeWhoClosed() then
        return work.blacklist and "Close the Who tab before checking class."
            or "Close the Who tab before checking this Friend.", true
    end
    if item and item.presenceReport and item.presenceReport.source ~= "Who" and not item.presenceReport.absent then return end
    if not P.CharacterName.IsComplete(subject.fullName) or P.CharacterName.Unsupported(subject.fullName) then
        return work.blacklist and "Who needs the exact two-part character name." or nil
    end
    local at = read(GetTime)
    if not number(at) then return work.blacklist and "Who could not read the session clock." or nil end
    if pending or (lastSend and at - lastSend < window) then return lookup.cooldownMessage, true end
    local add = member(ChatFrameUtil, "AddMessageEventFilter")
    local remove = member(ChatFrameUtil, "RemoveMessageEventFilter")
    local origin = member(member(Enum, "SocialWhoOrigin"), "Chat")
    local disabled = member(member(Enum, "GameRule"), "IngameWhoListDisabled")
    local send = member(api, "SendWho")
    local timer, after = member(C_Timer, "NewTimer"), member(C_Timer, "After")
    if type(send) ~= "function" or type(origin) ~= "number" or type(member(api, "GetNumWhoResults")) ~= "function"
        or type(member(api, "GetWhoInfo")) ~= "function" then
        return work.blacklist and "Who search is unavailable in this client." or nil
    end
    local rule
    if type(disabled) == "number" then rule = read(member(C_GameRules, "IsGameRuleActive"), disabled) end
    if rule ~= false then
        return work.blacklist and (rule == true and "Who is disabled in this game mode."
            or "Who could not verify the game rules.") or nil
    end
    if type(add) ~= "function" or type(remove) ~= "function" then
        return work.blacklist and "Who chat filtering is unavailable." or nil
    end
    if type(timer) ~= "function" or type(after) ~= "function" then
        return work.blacklist and "Who timers are unavailable." or nil
    end
    local singleTotal, emptyTotal = result.totalText(1), result.totalText(0)
    if not singleTotal or not emptyTotal or singleTotal == emptyTotal then
        return work.blacklist and "Who could not read your client's result format." or nil
    end
    if pending or (lastSend and at - lastSend < window) then return lookup.cooldownMessage, true end
    work.name, work.region, work.origin, work.started = subject.fullName, subject.region, origin, at
    work.query = exactQuery(work.name)
    work.remove, work.after, work.singleTotal, work.emptyTotal, work.sequences = remove, after, singleTotal, emptyTotal, {}
    pending = work
    work.filter = function(...) return filter(work, ...) end
    local registered = pcall(add, "CHAT_MSG_SYSTEM", work.filter)
    if pending ~= work then
        pcall(remove, "CHAT_MSG_SYSTEM", work.filter)
        return
    end
    if not registered then
        finish(work, "Who could not register its chat filter.")
        return
    end
    local created, handle = pcall(timer, window, function() settle(work) end)
    local cancel = created and timerCancel(handle)
    if pending ~= work then
        if cancel then pcall(cancel, handle) end
        return
    end
    work.timer, work.cancel = handle, cancel
    local blockedByFaction = otherFaction(subject)
    if not cancel then
        finish(work, "Who could not start its timer.")
        return
    end
    if not nativeWhoClosed() then
        finish(work, work.blacklist and "Close the Who tab before checking class."
            or "Close the Who tab before checking this Friend.")
        return
    end
    local issue = work.blacklist and blacklistIssue(work)
    if issue then
        finish(work, issue)
        return
    end
    local valid = context(subject.region) and ownsSubject(work) and (not work.blacklist or blacklistEligible(work))
    if pending ~= work then return end
    if work.interrupted then
        settle(work)
        return
    end
    if not valid then
        finish(work, work.blacklist and identityMessage or "Who check unavailable.")
        return
    end
    if blockedByFaction then
        finish(work, otherFactionMessage)
        return otherFactionMessage, true
    end
    if work.attempt then reports[subject.id] = nil end
    muteWhoPanel()
    work.calling = true
    lastSend = at
    local sent = pcall(send, work.query, origin)
    work.calling = false
    if pending ~= work then return end
    if not sent or not work.confirmed or work.interrupted then
        if work.blacklist and not work.interrupted then
            finish(work, sent and "Who could not confirm the search started." or "The client refused the Who search.")
        else settle(work) end
        if work.attempt then return work.attempt.message, work.attempt.warning end
        return
    end
    if work.blacklist then return "Checking Who…" end
    work.attempt.message = "Checking Who…"
    work.attempt.warning = false
    repaint()
    return work.attempt.message, work.attempt.warning
end

-- A throw inside must not leave the request pending: its chat filter, timer and wait would block every later Who.
-- A Who already sent stays pending and settles on its own. The error is raised again for the caller to report.
local function request(work)
    local ok, first, second = pcall(sendRequest, work)
    if ok then return first, second end
    if pending == work and not work.confirmed then P.Signals.try(finish, work, "Who check unavailable.") end
    error(first, 0)
end

function lookup.request(subject)
    if subject.membership ~= "friend" then return end
    local attempt = A.targetCheck.attempts[subject.id]
    if not attempt then return end
    return request({subject=subject, id=subject.id, attempt=attempt})
end

-- Shared by the Personal and Guild class checks: one at a time, released on every exit (a throw included); a Who that
-- was sent stays pending. step(work, owns) reads what is local, then asks Who.
-- Accepted limit: while another Blacklist/Guild check runs (its Who wait included), this one returns the cooldown message
-- before any local read, so a second entry's free nearby read waits (a save then shares no class with the guild add).
local function runBlacklist(work, step)
    local busy = blacklistWork
    if busy then
        if busy.subject and busy.subject.id == work.subject.id then return "Who check already running." end
        return lookup.cooldownMessage
    end
    blacklistWork = work
    local function owns()
        return blacklistWork == work and blacklistEligible(work)
    end
    local ok, message = pcall(function()
        local issue = blacklistIssue(work)
        if issue then return issue end
        return step(work, owns)
    end)
    if blacklistWork == work and pending ~= work then blacklistWork = nil end
    if not ok then error(message, 0) end
    return message
end

-- localOnly: read what is local and never ask Who (the click that would carry it is gone).
-- saving (a save, not the Check class click): the read runs although a name-only class shows, and that class is enough,
-- so Who is sent only when nothing shows after the local read. Returns false (no message) when a name-only class
-- already showed and the read added none.
function lookup.requestBlacklist(subject, notify, localOnly, saving)
    if not (saving and lookup.canReadBlacklist(subject) or not saving and lookup.canCheckBlacklist(subject)) then return identityMessage end
    local work = {subject=subject, blacklist=true, notify=notify, revision=contextRevision, saving=saving or nil}
    return runBlacklist(work, function(_, owns)
        local current = A.tryBlacklistMetadata(subject, owns)
        if current and work.subject and work.revision == contextRevision then
            work.subject = current
            -- A class that showed only after the read (its GUID is proven now) was found by it; one that already showed was not.
            if current.blacklistSavedClass or current.blacklistWhoClass and not subject.blacklistWhoClass then
                return "Class found locally."
            end
            if current.blacklistWhoClass then return false end
            if localOnly then return "Who check unavailable." end
            return request(work)
        end
        return blacklistIssue(work) or identityMessage
    end)
end

-- A Guild row's class: any GUID-proven local read (target, mouseover, group, nameplates, guild roster, Recent Allies,
-- Friends, chat cache, saved records), then Who. Both land in the local class cache.
function lookup.requestGuild(record, notify)
    if not lookup.canCheckGuild(record) then return identityMessage end
    local subject = {membership="guildBlacklist", id=record.id, scope=record.scope, region=A.region, fullName=record.fullName}
    local work = {subject=subject, blacklist=true, guild=true, notify=notify, revision=contextRevision}
    return runBlacklist(work, function(_, owns)
        local store = A.store
        local seen = store and A.playerEvidence.resolve(subject.fullName, store, subject.region, nil, owns)
        local at = A.encounterLedger.now()
        -- The click repaints the page itself (Shell.CheckClass), so no signal here.
        if seen and seen.class and type(seen.guid) == "string" and seen.guid ~= "" and at and owns()
            and A.encounterLedger.cacheGuildClass(subject.region, subject.fullName, seen.class, seen.guid, at) ~= nil then
            return "Class found locally."
        end
        if not owns() then return blacklistIssue(work) or identityMessage end
        return request(work)
    end)
end

function lookup.running(id)
    return pending and pending.subject and pending.subject.id == id and not pending.interrupted
end

function lookup.cancel(enteringCombat)
    contextRevision = contextRevision + 1
    if not enteringCombat then blacklistInWorld = false end
    if pending then
        local combat = pending.blacklist and combatMessage or "Who check unavailable."
        finish(pending, enteringCombat and combat or "Who check ended on world exit.")
    end
end

function lookup.enterWorld()
    blacklistInWorld = true
end

function lookup.forget(id)
    reports[id], known[id] = nil, nil
    if blacklistWork and blacklistWork.subject and blacklistWork.subject.id == id then
        blacklistWork.lost, blacklistWork.subject = blacklistWork.subject, nil -- lost: still named in the drop message
    end
    if pending and pending.subject and pending.subject.id == id then pending.subject = nil end
end

function lookup.hasReports()
    return next(reports) ~= nil
end

function lookup.apply(item, at)
    -- While a Who is out, its row carries the pre-check row, so "Unknown" does not show before the answer.
    if pending and pending.subject and same(item, pending.subject) then
        item.beforeWho = pending.subject
    end
    local kept = known[item.id]
    if kept and item.membership == "friend" and same(item, kept.subject) then
        item.class, item.level = item.class or kept.class, item.level or kept.level
        if item.class then item.evidenceName = item.fullName end
    end
    local report = reports[item.id]
    if not report then return end
    if report.subject.membership == "blacklist" then
        if not sameBlacklist(item, report.subject) or item.blacklistSavedClass
            or not at or at < report.at or at - report.at >= lifetime then
            reports[item.id] = nil
            return
        end
        item.blacklistWhoClass = report.class
        return report.at + lifetime
    end
    if not same(item, report.subject) then return end
    if not at or at < report.at or at - report.at >= lifetime then
        reports[item.id] = nil
        return
    end
    if item.localChecksOnly then return report.at + lifetime end
    local held = item.presenceReport
    if not item.presence and (not held or held.absent) then
        if not held or report.at > held.at then
            item.presenceReport = { kind="listed", online=true, source="Who", checked=report.stamp, at=report.at }
        end
        item.class, item.level = item.class or report.class, item.level or report.level
        if item.class then item.evidenceName = item.fullName end
    end
    return report.at + lifetime
end
