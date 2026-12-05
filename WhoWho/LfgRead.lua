-- Group browser listings: leader and member names of one search result, read through NativeRead.
local P = WhowhoPreview
local A = P.manual
local read, member, safeTable = A.nativeRead.read, A.nativeRead.member, A.nativeRead.safeTable
local R = {}
P.LfgRead = R

-- Forever raids hold 40.
R.MAX_MEMBERS = 40

-- Listing for a result id: names (leader first, each {name=, leader=}), delisted, own. Nil when the client gives nothing.
-- Only usable two-part names are kept: a secret, missing, one-part or colour-coded name is skipped.
function R.listing(id)
    local info = read(member(C_LFGList, "GetSearchResultInfo"), id)
    if not safeTable(info) then return end
    local names, byName = {}, {}
    local function add(name, leader)
        if not P.LfgMatch.usable(name) then return end
        if byName[name] then return end
        byName[name] = true
        names[#names + 1] = {name = name, leader = leader}
    end
    add(member(info, "leaderName"), true)
    local count = member(info, "numMembers")
    if type(count) ~= "number" or count ~= count then count = 0 end
    local getPlayer = member(C_LFGList, "GetSearchResultPlayerInfo")
    for index = 1, math.min(math.floor(count), R.MAX_MEMBERS) do
        local player = read(getPlayer, id, index)
        if safeTable(player) then add(member(player, "name"), member(player, "isLeader") == true) end
    end
    return {names = names, delisted = member(info, "isDelisted") == true, own = member(info, "hasSelf") == true}
end
