-- Saved standing: one frame-free answer to "is this player saved, and how?" for every surface.
-- S.of reads the personal and the guild answer; each surface then applies one named policy below.
local _, namespace = ...
local P = WhowhoPreview
local S = {}
P.SavedStanding = S

local function saved(record)
    return record and record.identityState == "resolved"
        and (record.membership == "friend" or record.membership == "blacklist") and record or nil
end

-- store, region, name, optional guid, optional guild lookup (G.bannerLookup's closure). Returns
-- {record=, kind="friend"|"blacklist", byGuid=, conflict=, reasonIds=, valid=, guild={id=, reasons=, ids=, class=}}.
-- The GUID decides first: the resolved record holding it is the player under whatever name it was saved (byGuid when
-- that name differs). Without one, the name lookup; a name held by another player's record is a conflict, never a match.
-- A one-part name never resolves. The guild answer is read for any non-conflicting name, by the name as seen.
function S.of(store, region, name, guid, guildLookup)
    local standing = {}
    if not store or not region or not P.CharacterName.IsComplete(name) then return standing end
    local record = guid and saved(store.findByGuid(region, guid))
    if record then
        local key = P.GuildBlacklistName.Key
        standing.byGuid = key(record.fullName) ~= key(name)
    else
        local found, issue = store.find(region, name, guid)
        if issue == "conflict" then standing.conflict = true; return standing end
        record = saved(found)
    end
    if record then
        standing.record, standing.kind = record, record.membership
        if record.membership == "blacklist" then
            standing.reasonIds = record.reasonIds
            standing.valid = namespace.AddressBook.validReasons(record.reasonIds)
        end
    end
    if guildLookup then
        local id, reasons, ids, class = guildLookup(name)
        if id then standing.guild = {id=id, reasons=reasons, ids=ids or {}, class=class} end
    end
    return standing
end

-- Display policy (tooltip, Group pane, LFG after its own validity rule): a saved record wins, Friend and Blacklist alike;
-- else the Guild Blacklist (a conflict has neither). Returns kind, source ("personal"|"guild"), reason ids.
function S.display(standing)
    if standing.record then return standing.kind, "personal", standing.reasonIds end
    if standing.guild then return "blacklist", "guild", standing.guild.ids end
end

-- Highlight policy (LFG): display, but a Personal Blacklist entry without valid reasons gives no ids (it marks nobody) and
-- still hides the Guild row.
function S.highlight(standing)
    local kind, source, ids = S.display(standing)
    if kind == "blacklist" and source == "personal" and not standing.valid then return kind, source end
    return kind, source, ids
end

-- Alert policy (banner): a saved Blacklist entry alerts as itself; otherwise the Guild row alerts, a Friend's included.
-- Returns "personal" or "guild".
function S.alert(standing)
    if standing.kind == "blacklist" then return "personal" end
    if standing.guild then return "guild" end
end
