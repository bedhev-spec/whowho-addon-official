-- Shared helpers for the lfg_*_spec family: group browser listings and the real Blacklist lookups for a region.
-- Helper bodies are unindented on purpose so they match their original text.
return function()
-- Fills the harness fake: id, leader name, member names (a name may be a table {name=, isLeader=}) and extra info fields.
local function listing(s, id, leader, members, extra)
local players={}
for index,member in ipairs(members or {}) do
    players[index]=type(member)=="table" and member or {name=member,isLeader=member==leader}
end
local info={leaderName=leader,numMembers=#players,isDelisted=false,hasSelf=false}
for key,value in pairs(extra or {}) do info[key]=value end
s.listings[id]={info=info,players=players}
return s.listings[id]
end

-- The two lookups LfgMatch takes: the production wiring itself, so the agreement specs exercise the real function.
local function lookups(p, region)
return p.LfgHighlight.lookups(region)
end
return {listing=listing,lookups=lookups}
end
