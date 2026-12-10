-- Simulated Forever units, frames and ordinary plate events.
-- Guild rows, plate seed, skip, retry and removal.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/nameplate_support.lua")(root)
local check,fresh,polling,grouped,party,guilded,ally,hostile,allyGuid,hostileGuid,addEvent,removeEvent,unpack=T.check,T.fresh,T.polling,T.grouped,T.party,T.guilded,T.ally,T.hostile,T.allyGuid,T.hostileGuid,T.addEvent,T.removeEvent,T.unpack

for _,source in ipairs({"target","mouseover","nameplate","party","raid"}) do
    local s=fresh({guildRows={["ari creek"]={rev=0,reasonIds={"griefing"}}}})
    local e=s.e
    if source=="nameplate" then
        s:plate("nameplate1",ally,allyGuid,"Alliance")
    elseif source=="party" or source=="raid" then
        e.IsInRaid=function() return source=="raid" end
        e.GetNumGroupMembers=function() return 1 end
        e.GetNumSubgroupMembers=function() return 1 end
        s.units[source.."1"]={name=ally,guid=allyGuid,faction="Alliance"}
        s:event("GROUP_ROSTER_UPDATE")
    else
        s:unit(source,ally,allyGuid,"Alliance")
    end
    local live=e.WhowhoBlacklistLiveBanner
    check(s:live() and live.character:GetText()==ally and live.reasons:GetText()=="Guild Blacklist · Griefing"
        and s.sounds()==1,source.." uses a guild-only match and shows its source and reasons")
    s:unit("target",ally,allyGuid,"Alliance")
    check(s.sounds()==1 and not live.more:IsShown() and #s:groups()==1 and s:groups()[1].count==1,
        source.." deduplicates and records the guild-only match as one encounter")
end

do
    local s=fresh({guildRows={[ally]={rev=0,reasonIds={"griefing"}}}})
    s:add(ally,allyGuid)
    s:plate("nameplate1",ally,allyGuid,"Alliance")
    s:unit("mouseover",ally,allyGuid,"Alliance")
    local live=s.e.WhowhoBlacklistLiveBanner
    check(s:live() and live.reasons:GetText()=="Other" and s.sounds()==1,
        "a personal match wins over the guild reason and alerts once")
    check(#s:groups()==1,"the personal encounter is recorded when both lists match")
end

do
    local s=fresh({guildRows={[ally]={rev=0},[hostile]={rev=0}}})
    s:unit("target",ally,allyGuid,"Alliance")
    local live=s.e.WhowhoBlacklistLiveBanner
    check(s:live() and live.reasons:GetText()=="Guild Blacklist","older guild rows without reasons still alert")
    s:unit("mouseover",hostile,hostileGuid,"Horde")
    s:tick(.25)
    s.guild(false)
    s:tick(.25)
    check(not s:live() and s.sounds()==1,"leaving the guild cancels live and queued guild alerts")
end

do
    local s=fresh({guildRows={},guildScopes={["3:102"]={[ally]={rev=0}}}})
    s:plate("nameplate1",ally,allyGuid,"Alliance")
    check(not s:live(),"a cached row from another guild cannot alert")
    s.guild(102)
    check(s:live() and s.sounds()==1,"a settled guild switch reevaluates a visible plate in the new guild")
end

do
    local s=fresh({guildRows={[hostile]={rev=0}}})
    s:add(ally,allyGuid)
    s:unit("target",ally,allyGuid,"Alliance")
    s:unit("mouseover",hostile,hostileGuid,"Horde")
    local live=s.e.WhowhoBlacklistLiveBanner
    s:tick(.25)
    s.guild(false)
    s:tick(.18)
    check(s:live() and live.character:GetText()==ally and not live.more:IsShown(),
        "losing guild access before paint drops the guild-only count from a personal banner")
end

for _,source in ipairs({"target","nameplate"}) do
    local s=fresh({guildRows={[ally]={rev=0}}})
    local function seePlayer()
        if source=="target" then s:unit("target",ally,allyGuid,"Alliance")
        else s:plate("nameplate1",ally,allyGuid,"Alliance") end
    end
    seePlayer()
    check(s:live() and s.sounds()==1,source.." alerts once for the guild member's first sighting")
    for _=1,3 do
        s:tick(31)
        local nativeClub=s.e.C_Club.GetGuildClubId
        s.e.C_Club.GetGuildClubId=function() return nil end
        s:event("INITIAL_CLUBS_LOADED")
        s:tick(6)
        s.e.C_Club.GetGuildClubId=nativeClub
        s:event("INITIAL_CLUBS_LOADED")
        check(not s:live() and s.sounds()==1,
            source.." keeps a handled sighting across unavailable guild data and a new read lease")
    end
    if source=="target" then s:unit("target",nil)
    else s:removePlate("nameplate1") end
    s:tick(6)
    seePlayer()
    check(s:live() and s.sounds()==2,source.." alerts again after a confirmed new sighting")
end

do
    local s=fresh()
    local opposite=s:add(hostile,hostileGuid)
    local friendly=s:add(ally,allyGuid)
    s:plate("nameplate1",hostile,hostileGuid,"Horde")
    check(s:live() and s.sounds()==1,"ordinary opposite-faction plate warns with no target or mouseover")
    s:plate("nameplate2",ally,allyGuid,"Alliance")
    s:tick(8.5)
    check(s:live() and s.sounds()==2,"ordinary same-faction plate follows the same warning path")
    check(#s:groups()==2 and s:groups()[1].row.nameplate==true and not s:groups()[1].row.target
        and not s:groups()[1].row.mouseover,"the ledger preserves nameplate-only provenance")
    local known=s.A.store.get(opposite.id).lastKnown
    check(known.class.source=="Nameplate" and known.faction.value=="Horde"
        and s.A.store.get(friendly.id).lastKnown.faction.value=="Alliance","both factions save exact metadata")
    s:event("PLAYER_LEAVING_WORLD")
    local reopened=fresh({db=s.A.store.export(),history=s.e.WhowhoEncounterDB})
    check(#reopened:groups()==2 and reopened:groups()[1].row.nameplate
        and reopened.A.store.get(opposite.id).lastKnown.class.source=="Nameplate",
        "plate-only encounters and metadata reopen")
end

do
    local s=fresh()
    local primary=s:add(ally,allyGuid)
    local second=s:add(hostile,hostileGuid)
    local thirdName,thirdGuid="Cora Grove","Player-701-00000003"
    local third=s:add(thirdName,thirdGuid)
    s:unit("target",ally,allyGuid,"Alliance")
    s:plate("nameplate1",ally,allyGuid,"Alliance")
    s:plate("nameplate2",hostile,hostileGuid,"Horde")
    s:plate("nameplate3",thirdName,thirdGuid,"Alliance")
    s:tick(.25)
    local live=s.e.WhowhoBlacklistLiveBanner
    check(live.transition and not live.more:IsShown(),
        "same-poll plate arrivals are accepted together before painting")
    s:tick(.18)
    check(live.more:GetText()=="+2 others nearby" and live.character:GetText()==ally and s.sounds()==1,
        "the first painted count includes both new plates and skips the duplicate target plate")
    local found={}
    for _,group in ipairs(s:groups()) do found[group.row.playerId]=group.row end
    check(#s:groups()==3 and found[primary.id].target and found[primary.id].nameplate
        and found[second.id].nameplate and found[third.id].nameplate,
        "batched arrivals retain their three independent encounter ledgers")
end

do
    local s=fresh()
    s:add(ally,allyGuid)
    s:plate("nameplate1",ally,allyGuid,"Alliance")
    s:unit("target",ally,allyGuid,"Alliance")
    s:unit("mouseover",ally,allyGuid,"Alliance")
    s:plate("nameplate2",ally,allyGuid,"Alliance")
    s:removePlate("nameplate1")
    s:unit("target")
    s:unit("mouseover")
    s:tick(31)
    local row=s:groups()[1].row
    check(s.sounds()==1 and row.target and row.mouseover and row.nameplate
        and s.e.WhowhoEncounterDB.nextId==2,"overlapping and multiple plates preserve one physical episode")
    s:removePlate("nameplate2")
    s:tick(4)
    s:plate("nameplate2",ally,allyGuid,"Alliance")
    check(s.sounds()==1 and s.e.WhowhoEncounterDB.nextId==2,"short plate loss does not rearm a warning")
    s:removePlate("nameplate2")
    s:tick(5)
    s:plate("nameplate3",ally,allyGuid,"Alliance")
    check(s.sounds()==2 and s.e.WhowhoEncounterDB.nextId==3,"complete absence past cooldown permits a new episode")
    s:removePlate("nameplate3")
    s:tick(5)
    s:plate("nameplate4",ally,allyGuid,"Alliance")
    check(s.sounds()==2,"the same cooldown applies to a returning nameplate")
end

do
    local s=fresh()
    s:plate("nameplate1",ally,allyGuid,"Alliance")
    check(not s.observer:GetScript("OnUpdate") and not s:live(),"unmatched plates leave the observer idle")
    local before=s.reads()
    s:tick(10)
    check(s.reads()==before,"unmatched plates never poll identities")
    local record=s:add(ally,allyGuid)
    check(s:live() and s.A.store.get(record.id).lastKnown.guid==allyGuid,"a later matching book entry sees the owned plate")
end

-- Plates are not read while nothing is listed, and must not be lost by that.
do
    local s=fresh({plates={{"nameplate1",ally,allyGuid,"Alliance"}}})
    check(s.reads()==0 and not s:live(),"a seeded plate is not read while nothing is listed")
    s:add(ally,allyGuid)
    check(s:live() and s.sounds()==1,"a plate on screen at login alerts once its player is listed")
end

for _,list in ipairs({"missing","unreadable"}) do
    local s=fresh()
    local frames=s.e.C_NamePlate.GetNamePlates
    s.e.C_NamePlate.GetNamePlates=list=="unreadable" and function() return nil end or nil
    s:plate("nameplate1",ally,allyGuid,"Alliance")
    s:add(ally,allyGuid)
    check(s:live() and s.sounds()==1,"a plate seen by its event needs no plate list: "..list)
    s.e.C_NamePlate.GetNamePlates=frames
end

do
    local s=fresh()
    s:plate("nameplate1",ally,allyGuid,"Alliance")
    -- The unit and frame stay readable, so only the removal event can stop the read.
    s:event(removeEvent,"nameplate1")
    local before=s.reads()
    s:add(ally,allyGuid)
    check(s.reads()==before and not s:live(),"a removed plate is not read once its player is listed")
end

do
    local s=fresh()
    local record=s:add(hostile,hostileGuid)
    s:unit("target",nil)
    assert(s.A.delete(record))
    s:plate("nameplate1",ally,allyGuid,"Alliance",{restricted=true})
    s:add(ally,allyGuid)
    s.units.nameplate1.restricted=false
    for _=1,20 do s:tick(1) end
    check(s.sounds()==1,"a skipped plate that cannot be read yet is retried")
end

-- Unsettled guild membership cannot show that no list needs the plates.
do
    local s=fresh()
    s.e.IsInGuild=function() return true end
    s:plate("nameplate1",ally,allyGuid,"Alliance")
    check(s.reads()>0,"plates are read while guild membership is unsettled")
end

do
    local s=fresh()
    s:add(ally,allyGuid)
    local reopened=fresh({db=s.A.store.export(),plates={{"nameplate1",ally,allyGuid,"Alliance"}}})
    check(reopened:live(),"enabling the default setting seeds a currently visible ordinary plate")
    local disabled=fresh({db=s.A.store.export(),preferences={automaticNameplates=false},
        plates={{"nameplate1",ally,allyGuid,"Alliance"}}})
    check(not disabled:live(),"the saved off setting leaves existing plates alone")
    disabled.A.setAutomaticNameplates(true)
    check(disabled:live(),"turning the setting on seeds currently visible plates")
    disabled.A.setAutomaticNameplates(false)
    disabled:tick(10)
    disabled:plate("nameplate2",ally,allyGuid,"Alliance")
    disabled:unit("target",ally,allyGuid,"Alliance")
    check(disabled.sounds()==1 and disabled:groups()[1].row.target,"turning it off preserves target observations")
end

-- The setting emits behind a signal: a failing seed scan is reported once, not raised, and the scanner stays free.
do
    local s=fresh()
    s:add(ally,allyGuid)
    local d=fresh({db=s.A.store.export(),preferences={automaticNameplates=false},plates={{"nameplate1",ally,allyGuid,"Alliance"}}})
    local reports={}
    d.errorHandler=function(err) reports[#reports+1]=err end
    local ledger=d.A.encounterLedger
    local real,thrown=ledger.revision,false
    ledger.revision=function(...)
        if not thrown then thrown=true; error("scan throw",0) end
        return real(...)
    end
    local ok,result=pcall(d.A.setAutomaticNameplates,true)
    check(thrown and ok and result==true and #reports==1 and reports[1]=="scan throw","a failing seed scan is reported once and the setting is enabled")
    check(not d:live(),"the failed scan showed nothing")
    d.A.setAutomaticNameplates(false)
    d.A.setAutomaticNameplates(true)
    check(d:live() and d.sounds()==1 and #reports==1,"turning the setting off and on again seeds the plate and reports nothing")
end

do
    local s=fresh()
    s:add(ally,allyGuid)
    local before=s.reads()
    s:plate("nameplate1",ally,allyGuid,"Alliance",{forbidden=true})
    s:plate("nameplate2",ally,allyGuid,"Alliance",{restricted=true})
    s:plate("nameplate3",ally,allyGuid,"Alliance",{secretFrame=true})
    s:plate("nameplate4",ally,allyGuid,"Alliance",{player=false})
    s:plate("nameplate5",ally,allyGuid,"Alliance",{hidden=true})
    s:plate("nameplate0",ally,allyGuid,"Alliance")
    s:plate("nameplatejunk",ally,allyGuid,"Alliance")
    s:event("FORBIDDEN_NAME_PLATE_UNIT_ADDED","nameplate5")
    check(s.reads()==before and not s:live(),"forbidden, restricted, NPC, hidden or malformed plates skip identity reads")
    s:plate("nameplate6","Ari",allyGuid,"Alliance")
    s:plate("nameplate7",ally,"Creature-701-00000001","Alliance")
    check(#s:groups()==0,"one-part names and malformed player GUIDs do not resolve")
    s:region(2)
    s:plate("nameplate9",ally,allyGuid,"Alliance")
    check(#s:groups()==0,"a plate cannot create a sighting outside the validated region")
end

do
    local s=fresh()
    s:add(ally,allyGuid)
    s:add(hostile,hostileGuid)
    local flags={}
    s:plate("nameplate1",ally,allyGuid,"Alliance",flags)
    flags.forbidden=true
    s:tick(31)
    flags.forbidden=false
    s:tick(1)
    check(s.sounds()==1,"a temporary forbidden frame never rearms a continuous plate warning")
    s.units.nameplate1={name=hostile,guid=hostileGuid,faction="Horde"}
    s:tick(1)
    check(s.sounds()==1 and #s:groups()==1,"silent token recycling cannot introduce a different saved player")
    s.units.nameplate1={name=ally,guid=allyGuid,faction="Alliance"}
    s:tick(5)
    s:unit("target")
    check(s.sounds()==1 and s.e.WhowhoEncounterDB.nextId==2,
        "a recycled token cannot restore its old lease without a fresh entrance")
    -- An unsaved GUID: the hostile's own GUID would make this the hostile under a new name, which alerts (GUID decides first).
    s:plate("nameplate1",ally,"Player-701-00000003","Horde")
    check(s.sounds()==1 and #s:groups()==1,"a fresh token with the same name and another GUID cannot match")
    s:plate("nameplate1",hostile,hostileGuid,"Horde")
    check(s.sounds()==2 and #s:groups()==2,"a valid later entrance owns its new token generation")
end

do
    local s=fresh()
    s:add(ally,allyGuid)
    local hostileRecord=s:add(hostile,hostileGuid)
    s:plate("nameplate1",ally,allyGuid,"Alliance")
    s:plate("nameplate2",hostile,hostileGuid,"Horde")
    s:removePlate("nameplate2")
    s:tick(8.5)
    check(s.sounds()==1 and not s:live(),"a removed plate cannot appear from the pending warning queue")
    local zone=s.e.GetRealZoneText
    s.e.GetRealZoneText=function()
        s.e.GetRealZoneText=zone
        s:removePlate("nameplate3")
        return zone()
    end
    local nextID=s.e.WhowhoEncounterDB.nextId
    s:plate("nameplate3",hostile,hostileGuid,"Horde")
    s:tick(1)
    check(s.e.WhowhoEncounterDB.nextId==nextID and s.sounds()==1,
        "an ordinary removal during zone lookup cancels the stale sighting")
    check(s.A.store.get(hostileRecord.id).lastKnown.guid==hostileGuid,
        "the first valid observation retained correct metadata")
end

do
    local s=fresh()
    local record=s:add(ally,allyGuid)
    local show=s.B.showLive
    s.B.showLive=function(...)
        s.B.showLive=show
        s:removePlate("nameplate1")
        return show(...)
    end
    s:plate("nameplate1",ally,allyGuid,"Alliance")
    check(not s:live() and s.sounds()==0 and not s.A.store.get(record.id).lastKnown,
        "removal during presentation cancels stale warning, audio and metadata")
end

do
    local s=fresh({unsupportedEvent=removeEvent})
    s:add(ally,allyGuid)
    s:plate("nameplate1",ally,allyGuid,"Alliance")
    check(not s:live(),"a missing removal subscription disables the plate source")
    s:unit("target",ally,allyGuid,"Alliance")
    check(s:live() and s.sounds()==1,"partial plate registration leaves target warnings available")
end

do
    local s=fresh()
    local record=s:add(hostile,hostileGuid)
    local friend=assert(s.A.store.add({fullName=ally,guid=allyGuid,region=3,identityState="resolved",
        membership="friend"},100))
    s.A.refresh()
    local candidateReads=0
    local exists=s.e.UnitExists
    s.e.UnitExists=function(token)
        if token=="targettarget" then candidateReads=candidateReads+1 end
        return exists(token)
    end
    s.e.UnitTokenFromGUID=function()
        candidateReads=candidateReads+1
        return "targettarget"
    end
    s.e.C_AutoComplete={GetAutoCompleteResults=function()
        candidateReads=candidateReads+1
        return {{name=hostile}}
    end}
    s.units.targettarget={name=hostile,guid=hostileGuid,faction="Horde"}
    s:unit("target","Other North","Player-701-00000003","Alliance")
    s:event("UNIT_TARGET","target")
    s.units.targettarget={name=ally,guid=allyGuid,faction="Alliance"}
    s:event("UNIT_TARGET","target")
    s:tick(1)
    check(candidateReads==0 and not s:live() and s.sounds()==0 and #s:groups()==0
        and not s.A.store.get(record.id).lastKnown and not s.A.targetCheck.observations[friend.id],
        "unverified candidate sources stay out of live Friends and Blacklist sightings")
end

do
    local s=fresh()
    s:add(hostile,hostileGuid)
    s.instance("party")
    s:event("ZONE_CHANGED_NEW_AREA")
    local before=s.reads()
    s:plate("nameplate1",hostile,hostileGuid,"Horde",{noEvent=true})
    s.B.sightingsNameplateEvent(addEvent,"nameplate1")
    check(s.reads()==before and not s:live(),"dungeon suppression prevents plate identity reads")
    s.instance(nil)
    s:event("ZONE_CHANGED_NEW_AREA")
    check(s.sounds()==1 and #s:groups()==1,"leaving a dungeon alerts for a plate never alerted before")
    s:event("PLAYER_LEAVING_WORLD")
    s:plate("nameplate2",hostile,hostileGuid,"Horde")
    check(s.sounds()==1 and not s:live(),"events during world departure cannot warn")
end

print(("RESULT simulated Blacklist nameplate %d checks passed"):format(T.count()))
