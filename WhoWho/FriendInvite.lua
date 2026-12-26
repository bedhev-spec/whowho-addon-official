local P = WhowhoPreview
local A = P.manual
local read, member = A.nativeRead.read, A.nativeRead.member
local reader = A.unitReader
local invite = {}
A.invite = invite
local revision = 0
function invite.invalidate()
    revision = revision + 1
end
local function available()
    return type(member(C_PartyInfo,"InviteUnit")) == "function"
        and type(member(C_PartyInfo,"CanInvite")) == "function"
end
function invite.install(refresh)
    if not A.store or not available() then return false end
    local frame = CreateFrame("Frame")
    -- A skipped event (the handler backs off after repeated errors) still invalidates the contexts the roster change outdated.
    local work=P.Signals.guardEach(function()
        invite.invalidate()
        refresh()
    end,invite.invalidate)
    frame:SetScript("OnEvent",function(_,event) work(event) end)
    for _, event in ipairs({"GROUP_ROSTER_UPDATE","PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED"}) do
        pcall(frame.RegisterEvent,frame,event)
    end
    return true
end

local function live(store, region)
    return read(GetCurrentRegion) == region and read(InCombatLockdown) == false
        and A.store == store and A.region == region
end

local function snapshotUnit(unit, grouped)
    if read(UnitExists, unit) ~= true or read(UnitIsPlayer, unit) ~= true or not reader.identitySafe(unit) then return nil end
    local name, guid = reader.name(unit), reader.guid(unit)
    if not P.CharacterName.IsComplete(name) or type(guid) ~= "string" or guid == "" then return nil end
    local faction, otherRuleset = reader.faction(unit), reader.otherRuleset(unit)
    local raidIndex = read(UnitInRaid, unit)
    grouped = grouped or read(UnitInParty, unit) == true or (type(raidIndex) == "number" and raidIndex > 0)
    if read(UnitExists, unit) ~= true or read(UnitIsPlayer, unit) ~= true or not reader.identitySafe(unit)
        or reader.name(unit) ~= name or reader.guid(unit) ~= guid then return nil end
    return {name=name, guid=guid, faction=faction, otherRuleset=otherRuleset, grouped=grouped}
end

function invite.context()
    local context = {store=A.store, region=A.region, revision=revision, units={}}
    local api = C_PartyInfo
    context.send, context.canInvite = member(api, "InviteUnit"), member(api, "CanInvite")
    if type(context.send) ~= "function" or type(context.canInvite) ~= "function" or not context.store then
        context.issue = "Group invitations are unavailable."
        return context
    end
    if not live(context.store, context.region) then
        context.issue = "Invitations require a readable region outside combat."
        return context
    end
    context.self = A.currentCharacterName()
    if not context.self then context.issue = "Your character's name is unavailable."; return context end
    if read(context.canInvite) ~= true then
        context.issue = "You cannot invite anyone right now."
        return context
    end
    context.faction = reader.faction("player")
    local function capture(unit, grouped)
        local candidate = snapshotUnit(unit, grouped)
        if not candidate then return end
        local prior = context.units[candidate.name]
        if not prior then context.units[candidate.name] = candidate
        elseif prior.guid ~= candidate.guid then prior.conflict = true
        else prior.grouped = prior.grouped or candidate.grouped end
    end
    capture("target")
    capture("mouseover")
    local prefix, count = reader.groupRoster()
    if prefix then
        for i=1,count do capture(prefix .. i, true) end
    end
    if not live(context.store, context.region) or context.revision ~= revision then
        context.issue = "Invitation context changed. Try again."
    end
    return context
end

function invite.issue(record, context)
    if not record or record.membership ~= "friend" or record.identityState=="unresolved"
        or not P.CharacterName.IsComplete(record.fullName) then
        return "A saved Friend with a complete name is required."
    end
    if context.issue then return context.issue end
    if record.region ~= context.region or A.store ~= context.store or context.revision ~= revision then
        return "Invitation context changed. Try again."
    end
    if A.sameName(record.fullName, context.self) then return "You cannot invite your own character." end
    local unit = context.units[record.fullName]
    if not unit then
        for name, other in pairs(context.units) do
            if A.sameName(name, record.fullName) then
                if unit then return "Invitation context changed. Try again." end
                unit = other
            end
        end
    end
    if not unit then return nil end
    local match = context.store.find(context.region, record.fullName, unit.guid)
    if unit.conflict or not match or match.id ~= record.id then return "Player identity changed. Check the saved Friend." end
    if unit.grouped then return "This player is already in your group." end
    if unit.faction and context.faction and unit.faction ~= context.faction then return "This player is in the other faction." end
    if unit.otherRuleset then return "This player is in another ruleset." end
end

-- The last self check of a click, with the client's own comparison.
local function selfIssue(name, context)
    local comparison = read(strcmputf8i, name, context.self)
    if type(comparison) ~= "number" or comparison ~= comparison then return "Your character's name is unavailable." end
    if comparison == 0 then return "You cannot invite your own character." end
end

-- Why this Battle.net friend (an entry of A.battleNet.friends()) cannot be invited now, or nil.
function invite.friendIssue(friend, context)
    -- After an update with /reload the reader's file is not loaded.
    if not A.battleNet or type(member(C_BattleNet,"InviteFriend")) ~= "function" then return "Group invitations are unavailable." end
    if context.issue then return context.issue end
    if A.store ~= context.store or A.region ~= context.region or context.revision ~= revision then
        return "Invitation context changed. Try again."
    end
    if A.sameName(friend.name, context.self) then return "You cannot invite your own character." end
    for name, unit in pairs(context.units) do
        if unit.grouped and A.sameName(name, friend.name) and (not friend.guid or unit.guid == friend.guid) then
            return "This player is already in your group."
        end
    end
    -- No cross-faction groups, and the client raises no error for such an invite: this is the only check.
    if friend.faction and context.faction and friend.faction ~= context.faction then return "This player is in the other faction." end
end

local busy = false
local function request(record)
    local context = invite.context()
    local issue = invite.issue(record, context)
    if issue then return nil, issue end
    issue = selfIssue(record.fullName, context)
    if issue then return nil, issue end
    if not live(context.store, context.region) or context.revision ~= revision then
        return nil, "Invitation context changed. Try again."
    end
    local current = context.store.get(record.id)
    if not current or current.membership ~= "friend" or current.region ~= record.region
        or current.fullName ~= record.fullName or current.guid ~= record.guid then
        return nil, "Saved Friend changed. Try again."
    end
    if not pcall(context.send, current.fullName) then return nil, "The client could not request the invitation." end
    return true, P.L("Invitation requested for %s.",current.fullName)
end

-- The same character again: the account may have changed character or gone offline since the row was painted.
local function reread(friend)
    for _, row in ipairs(A.battleNet.friends() or {}) do
        if row.gameAccountID == friend.gameAccountID and row.name == friend.name
            and (not row.guid or not friend.guid or row.guid == friend.guid) then return row end
    end
end

local function requestFriend(friend)
    local context = invite.context()
    local issue = invite.friendIssue(friend, context)
    if issue then return nil, issue end
    local current = reread(friend)
    if not current then return nil, "Invitation context changed. Try again." end
    issue = invite.friendIssue(current, context) or selfIssue(current.name, context)
    if issue then return nil, issue end
    if not live(context.store, context.region) or context.revision ~= revision then
        return nil, "Invitation context changed. Try again."
    end
    if not pcall(C_BattleNet.InviteFriend, current.gameAccountID) then return nil, "The client could not request the invitation." end
    return true, P.L("Invitation requested for %s.",current.name)
end

-- One request at a time, saved Friend or Battle.net friend.
local function guarded(action, target)
    if busy then return nil, "An invitation request is in progress." end
    busy = true
    local ok, sent, message = pcall(action, target)
    busy = false
    if not ok then
        P.Signals.report(sent)
        return nil, "The client could not request the invitation."
    end
    return sent, message
end

function invite.request(record) return guarded(request, record) end
function invite.requestFriend(friend) return guarded(requestFriend, friend) end
