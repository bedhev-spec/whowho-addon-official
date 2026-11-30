-- Simulated Forever units, frames and ordinary plate events.
-- Group joins: a hidden GUID defers the first roster baseline; an unlisted member's join is dismissed.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/nameplate_support.lua")(root)
local check,party,ally,hostile,allyGuid,hostileGuid=T.check,T.party,T.ally,T.hostile,T.allyGuid,T.hostileGuid

-- An empty GUID is hidden, not an identity: a roster that holds one is no baseline, so a later read is not a join.
do
    local s=party()
    s.e.GetNumSubgroupMembers=function() return 2 end
    s.units.party1={name=ally,guid=allyGuid,faction="Horde"}
    s.units.party2={name=hostile,guid="",faction="Horde"}
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(1)
    s.units.party2.guid=hostileGuid
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(1)
    check(s.sounds()==0,"a member whose GUID was empty is not a join once it reads")
end

do
    local s=party()
    s:add(ally,allyGuid)
    local record=s:add(hostile,hostileGuid)
    s:members()
    s:unit("target",hostile,hostileGuid,"Horde")
    s:unit("target")
    check(s.sounds()==1,"the first banner shows")
    assert(s.A.store.delete(record.id,3,record.fullName,record.guid))
    s.A.refresh()
    s:members(hostile)
    s:wait(1)
    s:add(hostile,hostileGuid)
    s:wait(2)
    check(s.sounds()==1,"a member who joined while unlisted does not bypass the cooldown once listed")
end

print(("RESULT simulated Blacklist party joins %d checks passed"):format(T.count()))
