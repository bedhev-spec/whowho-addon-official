-- Simulated Forever units, frames and ordinary plate events.
-- Party joins, cooldown bypass and rejoin.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/nameplate_support.lua")(root)
local check,fresh,polling,grouped,party,guilded,ally,hostile,allyGuid,hostileGuid,addEvent,removeEvent,unpack=T.check,T.fresh,T.polling,T.grouped,T.party,T.guilded,T.ally,T.hostile,T.allyGuid,T.hostileGuid,T.addEvent,T.removeEvent,T.unpack

for _,case in ipairs({
    {source="party",late="name"},
    {source="party",late="secrecy"},
    {source="target",late="secrecy"},
    {source="nameplate",late="name"},
    {source="nameplate",late="secrecy"},
}) do
    local s=fresh()
    s:add(hostile,hostileGuid)
    local label=case.source.." late "..case.late
    local unit={name=case.late=="name" and "Bram" or hostile,guid=hostileGuid,faction="Horde",
        restricted=case.late=="secrecy"}
    local token=case.source=="party" and "party1" or case.source=="nameplate" and "nameplate1" or "target"
    if case.source=="nameplate" then
        s:plate(token,unit.name,hostileGuid,"Horde",{restricted=unit.restricted})
        unit=s.units[token]
    else
        s.units[token]=unit
        if case.source=="party" then grouped(s) end
        s:event(case.source=="party" and "GROUP_ROSTER_UPDATE" or "PLAYER_TARGET_CHANGED")
    end
    for _=1,5 do s:tick(1) end
    check(not s:live() and polling(s),label..": the unreadable unit stays under observation")
    unit.name,unit.restricted=hostile,false
    s:tick(10)
    check(s:live() and s.sounds()==1,label..": alerts without another event")
end

do
    local s=fresh()
    s:add(hostile,hostileGuid)
    s:plate("nameplate1","Bram",hostileGuid,"Horde")
    check(polling(s),"an unreadable plate is retried")
    s:removePlate("nameplate1")
    s:tick(1)
    check(not polling(s) and not s:live(),"removing the unreadable plate stops the retry")
    s:plate("nameplate1","A Boar","Creature-1","Horde",{player=false})
    check(not polling(s),"a non-player plate is never retried")
    s:unit("target",ally,allyGuid,"Alliance")
    check(not polling(s),"a readable unlisted unit needs no retry")
end

do
    local s=fresh()
    s:add(hostile,hostileGuid)
    s:plate("nameplate1","Bram",hostileGuid,"Horde")
    s.instance("party")
    s:event("ZONE_CHANGED_NEW_AREA")
    s:tick(1)
    check(not polling(s),"a dungeon stops the retry")
end

do
    local s=party()
    s:add(hostile,hostileGuid)
    s:members()
    s:unit("target",hostile,hostileGuid,"Horde")
    s:unit("target")
    s:wait(10)
    s:members(hostile)
    s:wait(1)
    check(s.sounds()==2,"joining during the cooldown alerts again")
    s:wait(10)
    s:members()
    s:wait(6)
    s:members(hostile)
    s:wait(2)
    check(s.sounds()==2,"only one join bypasses the cooldown per 30 seconds")
    s:members()
    s:wait(40)
    s:members(hostile)
    check(s.sounds()==3,"a later rejoin alerts")
    s:wait(10)
    s.units.party1.name="Bram"
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(40)
    s.units.party1.name=hostile
    s:wait(2)
    check(s.sounds()==3,"an unreadable member has not left")
end

do
    local s=party()
    s:members(hostile)
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(2)
    check(s.sounds()==0,"blacklisting a current member is not a join")
end

do
    local s=party()
    s:members()
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    s:members(hostile)
    check(s.sounds()==1,"a join inside the new-entry cooldown alerts")
end

do
    local s=party()
    s:add(hostile,hostileGuid)
    s:members(hostile)
    s:wait(40)
    s.instance("party")
    s:event("PLAYER_LEAVING_WORLD")
    s:event("PLAYER_ENTERING_WORLD")
    s:wait(40)
    s.instance(nil)
    s.units.party1.name="Bram"
    s:event("PLAYER_LEAVING_WORLD")
    s:event("PLAYER_ENTERING_WORLD")
    s:wait(2)
    s.units.party1.name=hostile
    s:wait(2)
    check(s.sounds()==1,"a late-readable member is not alerted again after an instance")
end

do
    local s=fresh()
    s:add(hostile,hostileGuid)
    s:unit("target",hostile,hostileGuid,"Horde")
    s:event("PLAYER_LEAVING_WORLD")
    s.units.target=nil
    s:event("PLAYER_ENTERING_WORLD")
    for _=1,40 do s:tick(1) end
    s:unit("target",hostile,hostileGuid,"Horde")
    check(s.sounds()==2,"an ordinary loading screen does not mute a later sighting")
end

do
    local s=party()
    s:add(hostile,hostileGuid)
    s:members()
    s:members(hostile)
    s:wait(10)
    s:members()
    s:wait(6)
    s:members(hostile)
    check(s.sounds()==2,"a join without a cooldown keeps the bypass for the rejoin")
end

do
    local s=party()
    s:members(ally)
    local before=s.reads()
    s:unit("target")
    check(s.reads()==before,"a target change does not re-read the group")
end

do
    local s=fresh()
    s:plate("nameplate1","Bram",hostileGuid,"Horde")
    s:add(hostile,hostileGuid)
    check(polling(s),"the first list entry starts retrying an unreadable plate")
    s.units.nameplate1.name=hostile
    s:tick(3)
    check(s.sounds()==1,"the retried plate alerts")
end

do
    local s=fresh()
    s.B.sightingsNameplatesChanged(false)
    s:add(hostile,hostileGuid)
    s:plate("nameplate1","Bram",hostileGuid,"Horde",{noEvent=true})
    s:tick(1)
    s.B.sightingsNameplatesChanged(true)
    check(polling(s),"enabling nameplates starts retrying an unreadable plate")
    s.units.nameplate1.name=hostile
    s:tick(3)
    check(s.sounds()==1,"a plate retried after enabling alerts")
end

-- A member without a readable name must not hide other members' leaves.
for _,hiding in ipairs({"name","secrecy"}) do
    local s=party()
    s:members()
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    s:members(ally,hostile)
    s:wait(40)
    if hiding=="name" then s.units.party1.name="Ari" else s.units.party1.restricted=true end
    s:event("GROUP_ROSTER_UPDATE")
    s.units.party2=nil
    s.e.GetNumSubgroupMembers=function() return 1 end
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(40)
    s.units.party2={name=hostile,guid=hostileGuid,faction="Horde"}
    s.e.GetNumSubgroupMembers=function() return 2 end
    s:event("GROUP_ROSTER_UPDATE")
    check(s.sounds()==2,"a rejoin alerts while another member hides its "..hiding)
end

do
    local s=party()
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    s.units.party1={name="Ari",guid=allyGuid}
    s.e.GetNumSubgroupMembers=function() return 1 end
    s:event("GROUP_ROSTER_UPDATE")
    s.units.party2={name=hostile,guid=hostileGuid}
    s.e.GetNumSubgroupMembers=function() return 2 end
    s:event("GROUP_ROSTER_UPDATE")
    check(s.sounds()==1,"a join is seen although the first roster had an unreadable name")
end

do
    local s=party()
    s:members()
    s.units.party1={name="Bram",guid=hostileGuid}
    s.e.GetNumSubgroupMembers=function() return 1 end
    s:event("GROUP_ROSTER_UPDATE")
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    s.units.party1.name=hostile
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(2)
    check(s.sounds()==0,"a member who joined before any list entry is not a join when blacklisted")
end

do
    local s=party()
    s:members()
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    s.e.UIParent:Hide()
    s:members(hostile)
    s:event("PLAYER_LEAVING_WORLD")
    s.e.UIParent:Show()
    s:event("PLAYER_ENTERING_WORLD")
    s:wait(2)
    check(s.sounds()==1,"an unshown join alert survives a loading screen")
end

do
    local s=party()
    s:add(ally,allyGuid)
    s:members()
    s:members(hostile)
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(2)
    check(s.sounds()==0,"an unlisted member's join is dismissed before they are listed")
end

do
    local s=party()
    s:members()
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    s.units.party1={name=hostile,guid=hostileGuid,player=false}
    s.e.GetNumSubgroupMembers=function() return 1 end
    s:event("GROUP_ROSTER_UPDATE")
    s.units.party1.player=true
    s:wait(2)
    check(s.sounds()==1,"a join is kept until the member reads as a player")
end

do
    local s=party()
    s:members()
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    s.e.UIParent:Hide()
    s:members(hostile)
    s:members()
    s:wait(6)
    s.e.UIParent:Show()
    s:members(hostile)
    s:wait(2)
    check(s.sounds()==1,"an unshown join does not spend the bypass")
end

do
    local s=party()
    s:add(hostile,hostileGuid)
    s:members()
    s.units.party1={name=hostile,guid=hostileGuid,faction="Horde"}
    s.e.GetNumSubgroupMembers=function() return 1 end
    s:event("PLAYER_TARGET_CHANGED")
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(10)
    check(s.sounds()==1,"a roster read before its event does not alert twice")
end

do
    local s=fresh()
    s:add(hostile,hostileGuid)
    local later=0
    local now=s.e.GetTime
    s.e.GetTime=function() return now()+later end
    s.e.UIParent:Hide()
    s:unit("target",hostile,hostileGuid,"Horde")
    later=13
    s:event("UPDATE_MOUSEOVER_UNIT")
    s.e.UIParent:Show()
    s:tick(.25)
    s:tick(.25)
    check(s.sounds()==1,"an alert expired by a hidden event is queued again")
end

do
    local s=fresh()
    s:add(hostile,hostileGuid)
    local shows=0
    s.B.showLive=function() shows=shows+1; return function() return false end end
    s:unit("target",hostile,hostileGuid,"Horde")
    for _=1,100 do s:tick(.01) end
    check(shows<=6,"a banner that never becomes visible is not retried every frame")
end

do
    local s=guilded()
    s:unit("target",ally,allyGuid,"Alliance")
    s:unit("target")
    s:event("PLAYER_GUILD_UPDATE","player")
    check(s:live(),"an unsettled guild membership keeps the visible Guild banner")
    s:settle()
    s:tick(1)
    check(s:live() and s.sounds()==1,"the same Guild keeps its banner without a replay")
    s.guild(false)
    s:settle()
    check(not s:live(),"leaving the guild removes its banner")
end

do
    local s=guilded()
    local club=s.e.C_Club.GetGuildClubId
    s.e.C_Club.GetGuildClubId=function() return nil end
    s:event("PLAYER_GUILD_UPDATE","player")
    s:settle()
    s.e.IsInRaid=function() return false end
    s.e.GetNumSubgroupMembers=function() return 1 end
    s.units.party1={name=ally,guid=allyGuid}
    s:event("GROUP_ROSTER_UPDATE")
    s:settle()
    check(not s:live(),"an unreadable guild cannot alert")
    s.e.C_Club.GetGuildClubId=club
    s:settle()
    check(s:live() and s.sounds()==1,"a late guild ID alerts a listed member without another event")
end

-- A member already grouped when listed has not joined.
do
    local s=party()
    s:members()
    s.instance("party")
    s:event("ZONE_CHANGED_NEW_AREA")
    s:members(hostile)
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    s.instance(nil)
    s:event("ZONE_CHANGED_NEW_AREA")
    s:wait(2)
    check(s.sounds()==0,"a member who joined inside an instance before being listed is not a join")
end

do
    local s=party()
    s:add(ally,allyGuid)
    s:members()
    s.units.party1={name="Bram",guid=hostileGuid}
    s.e.GetNumSubgroupMembers=function() return 1 end
    s:event("GROUP_ROSTER_UPDATE")
    local record=s:add(hostile,hostileGuid)
    record.guid=nil
    assert(s.B.deferNewBlacklist(record,s.A.store))
    s.units.party1.name=hostile
    s:wait(2)
    check(s.sounds()==0,"an unreadable member listed before the name resolves is not a join")
end

do
    local s=party()
    s:members(hostile)
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    s:members()
    s:wait(2)
    s:members(hostile)
    check(s.sounds()==0,"a leave shorter than the grace is not a rejoin")
end

do
    local s=party()
    s:members()
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    s.units.party1={name="Bram",guid=hostileGuid}
    s.e.GetNumSubgroupMembers=function() return 1 end
    s:event("GROUP_ROSTER_UPDATE")
    s.units.party1=nil
    s.e.GetNumSubgroupMembers=function() return 0 end
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(2)
    s.units.party1={name=hostile,guid=hostileGuid}
    s.e.GetNumSubgroupMembers=function() return 1 end
    s:event("GROUP_ROSTER_UPDATE")
    check(s.sounds()==0,"leaving drops a pending join")
end

do
    local s=party()
    s:members()
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    s.units.party1={name=hostile}
    s.e.GetNumSubgroupMembers=function() return 1 end
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(3)
    s.units.party1.guid=hostileGuid
    s:wait(7)
    check(s.sounds()==1,"a GUID read by a retry is still a join")
end

do
    local s=party()
    s:members(hostile)
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    s.units.party1.restricted=true
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(6)
    s.units.party1.restricted=false
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(2)
    check(s.sounds()==0,"a hidden member has not left")
end

do
    local s=party()
    s:members()
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    s:members(hostile)
    s:wait(31)
    s:event("PLAYER_LEAVING_WORLD")
    s:event("PLAYER_ENTERING_WORLD")
    s:wait(2)
    check(s.sounds()==1,"a shown join is not restored by a loading screen")
end

do
    local s=party()
    s:members()
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    assert(s.B.deferNewBlacklist(s:add(ally,allyGuid),s.A.store))
    s:members(hostile,ally)
    s:wait(1)
    s:wait(1)
    check(s.sounds()==1 and s.e.WhowhoBlacklistLiveBanner.more:IsShown(),"joins inside a cooldown share one banner")
    s:members()
    s:wait(6)
    s:members(ally)
    s:wait(12)
    check(s.sounds()==1,"a grouped join banner spends the bypass")
end

-- The roster settle is a one-shot trigger: one inside the wait after a failed scan must still read the member.
do
    local s=fresh()
    s:add(hostile,hostileGuid)
    local unit={name=hostile,guid=hostileGuid,faction="Horde",restricted=true}
    s.units.party1=unit
    grouped(s)
    local real,armed=s.A.encounterLedger.revision,false
    s.A.encounterLedger.revision=function(...)
        if armed then error("scan throw",0) end
        return real(...)
    end
    s:event("GROUP_ROSTER_UPDATE")
    -- The settle read is due at 1 s; a scan failing at 0.8 s holds update scans until 1.05 s, across it.
    for _=1,80 do s:tick(.01) end
    check(s.sounds()==0,"the hidden member has not alerted yet")
    armed=true
    local told,standard={},s.errorHandler
    s.errorHandler=function(err) told[#told+1]=err end
    check(not pcall(s.event,s,"PLAYER_TARGET_CHANGED"),"the scan fails before the roster settle")
    armed=false
    s.errorHandler=standard
    check(#told==1 and told[1]=="scan throw","the flush after the failed scan reports its own failure")
    unit.restricted=false
    for _=1,120 do s:tick(.01) end
    check(s.sounds()==1,"the member alerts before the 3 s retry, without a new event")
    for _=1,800 do s:tick(.01) end
    check(s.sounds()==1,"the wait scan does not alert again")
end

print(("RESULT simulated Blacklist nameplate party %d checks passed"):format(T.count()))
