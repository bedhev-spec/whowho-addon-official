-- Group listings: names in, Blacklist matches out. Frame-free; the two lookups are passed in by the caller.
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

-- entries: {name=, leader=} in listing order. lookups: personal(name) and guild(name), each the reason ids of a saved
-- Blacklist player or nil; the name goes to them untouched, so folding is theirs. Personal wins, as in the sighting banner.
-- Returns {name=, source="personal"|"guild", leader=, reasonIds=}, leaders first.
function M.find(entries, lookups)
    lookups = lookups or {}
    local matches, members = {}, {}
    for _, entry in ipairs(entries or {}) do
        local name = entry.name
        if M.usable(name) then
            local source, ids = "personal", lookups.personal and lookups.personal(name)
            if not ids then source, ids = "guild", lookups.guild and lookups.guild(name) end
            if ids then
                local found = {name = name, source = source, leader = entry.leader == true, reasonIds = copy(ids)}
                local list = found.leader and matches or members
                list[#list + 1] = found
            end
        end
    end
    for _, found in ipairs(members) do matches[#matches + 1] = found end
    return matches
end
