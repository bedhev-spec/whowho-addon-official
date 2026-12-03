-- Achievement rules: pure matchers over a roster summary or a fact. No native calls.
-- Measure rules read a summary (state); key rules read a fact (accumulating).
local P = WhowhoPreview
local R = {}
P.AchievementRules = R

local ROLES = {TANK=true, HEALER=true, DAMAGER=true}

-- Adds value to set once, when the allowed table lists it.
local function mark(sum, set, counter, value, allowed)
    if type(value) == "string" and allowed[value] and not set[value] then
        set[value] = true
        sum[counter] = sum[counter] + 1
    end
end

-- One pass over the region's records; the callback only reads (the records are live).
-- Returns nil when the store cannot be read.
function R.summarize(store, region)
    if type(store) ~= "table" or type(store.eachActive) ~= "function" then return nil end
    local sum = {friends=0, blacklist=0, classes={}, classCount=0, roles={}, roleCount=0, former=0, again=0}
    -- Read at call time: a hash set, so count keys, never #.
    local forever = P.GuildBlacklist and P.GuildBlacklist.classes or {}
    local function visit(record)
        if type(record) ~= "table" or record.region ~= region or record.identityState == "unresolved"
            or not P.CharacterName.IsComplete(record.fullName) then return end
        if record.membership == "blacklist" then
            sum.blacklist = sum.blacklist + 1
            local entered = type(record.entered) == "table" and record.entered or {}
            if type(entered.friend) == "number" and entered.friend >= 1 then sum.former = sum.former + 1 end
            if type(entered.blacklist) == "number" and entered.blacklist >= 2 then sum.again = sum.again + 1 end
        elseif record.membership == "friend" then
            sum.friends = sum.friends + 1
            local class = type(record.lastKnown) == "table" and record.lastKnown.class
            mark(sum, sum.classes, "classCount", type(class) == "table" and class.value, forever)
            mark(sum, sum.roles, "roleCount", record.role, ROLES)
        end
    end
    if store.eachActive(region, visit) ~= true then return nil end
    return sum
end

local ROSTER = {roster=true}
local ENCOUNTER = {encounter=true}
local SEEN = {friendSeen=true}
local ONCE = {load=true, testBanner=true, testSound=true, palette=true, changelog=true, blacklistRemoved=true, friendGroup=true}

-- Personal and guild progress never mix.
local function scoped(fact, arg)
    if arg ~= "personal" and arg ~= "guild" then return false end
    return (fact.guild == true) == (arg == "guild")
end

-- kinds: fact kinds the rule listens to; byArg: the catalog row's arg picks the kind.
R.rules = {
    friendCount = {kinds=ROSTER, measure=function(sum) return sum.friends end},
    blacklistCount = {kinds=ROSTER, measure=function(sum) return sum.blacklist end},
    friendClass = {kinds=ROSTER, measure=function(sum, entry) return sum.classes[entry.arg] and 1 or 0 end},
    friendClasses = {kinds=ROSTER, measure=function(sum) return sum.classCount end},
    friendRole = {kinds=ROSTER, measure=function(sum, entry) return sum.roles[entry.arg] and 1 or 0 end},
    friendRoles = {kinds=ROSTER, measure=function(sum) return sum.roleCount end},
    once = {kinds=ONCE, byArg=true, key=function() return "once" end},
    metAgain = {kinds=ENCOUNTER, key=function(fact, entry)
        if fact.again and scoped(fact, entry.arg) then return "again" end
    end},
    -- History counters count from the version that added them on (AddressBook entered).
    formerFriend = {kinds=ROSTER, measure=function(sum) return sum.former end},
    blacklistedAgain = {kinds=ROSTER, measure=function(sum) return sum.again end},
    -- friendSeen carries the derived fields of AchievementStore.noteSeen.
    friendZone = {kinds=SEEN, key=function(fact)
        if type(fact.zone) == "string" and fact.zone ~= "" then return fact.zone end
    end},
    friendMoved = {kinds=SEEN, key=function(fact) if fact.moved == true then return "moved" end end},
    friendDay = {kinds=SEEN, key=function(fact)
        if type(fact.dayZones) == "number" and fact.dayZones >= 3 then return "day" end
    end},
    -- near: the stored row has a target, mouseover or nameplate flag (not roster only).
    zone = {kinds=ENCOUNTER, key=function(fact, entry)
        if fact.near == true and scoped(fact, entry.arg) and type(fact.zone) == "string" and fact.zone ~= "" then
            return fact.zone
        end
    end},
}

-- True when the catalog row's rule listens to this fact kind.
function R.listens(entry, kind)
    local rule = type(entry) == "table" and R.rules[entry.rule]
    if not rule or not rule.kinds[kind] then return false end
    return not rule.byArg or entry.arg == kind
end
