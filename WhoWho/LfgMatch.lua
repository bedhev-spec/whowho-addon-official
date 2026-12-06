-- Group listings: names in, Blacklist and Friend matches out. Frame-free; the two lookups are passed in by the caller.
local P = WhowhoPreview
local M = {}
P.LfgMatch = M

-- A name worth looking up: two complete parts and none of the characters a real name never has (colour codes).
function M.usable(name)
    local N = P.CharacterName
    return type(name) == "string" and N.IsComplete(name) and not N.Unsupported(name)
end

local function copy(ids)
    local out = {}
    for index, id in ipairs(ids) do out[index] = id end
    return out
end

-- entries: {name=} in listing order. lookups: personal(name) gives nil, "friend", or "blacklist" with its reason ids;
-- guild(name) gives the reason ids of a Guild Blacklist player or nil. The name goes to them untouched, so folding is theirs.
-- A Friend is never a Blacklist match, Guild Blacklist included. Personal wins over Guild, as in the sighting banner.
-- Returns {name=, kind="friend"|"blacklist", source="personal"|"guild", reasonIds=} (source and reasons for the Blacklist
-- only): Blacklist matches first, then Friends, each in listing order.
function M.find(entries, lookups)
    lookups = lookups or {}
    local matches, friends = {}, {}
    for _, entry in ipairs(entries or {}) do
        local name = entry.name
        if M.usable(name) then
            local kind, ids
            if lookups.personal then kind, ids = lookups.personal(name) end
            if kind == "friend" then
                friends[#friends + 1] = {name = name, kind = "friend"}
            else
                local source = "personal"
                if kind ~= "blacklist" then source, ids = "guild", lookups.guild and lookups.guild(name) end
                if ids then matches[#matches + 1] = {name = name, kind = "blacklist", source = source, reasonIds = copy(ids)} end
            end
        end
    end
    for _, friend in ipairs(friends) do matches[#matches + 1] = friend end
    return matches
end
