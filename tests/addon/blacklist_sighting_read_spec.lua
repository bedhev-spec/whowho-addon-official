-- Simulated widgets and native reads. Real game defaults and placement need client validation.
-- Sighting reads: sample identity, guild suppression, raid slots and group context.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh,shown,guildWorld=T.check,T.fresh,T.shown,T.guildWorld

-- The class a Personal entry learns from a player read first as a Guild match proves it was read as a new sighting.
do
    local _,s,_,A=guildWorld()
    s:set("target","Guild Person","gp",true)
    local personal=s:add("Guild Person","gp")
    local known=A.store.get(personal.id).lastKnown
    check(known and known.class and known.class.value=="MAGE" and known.faction.value=="Horde",
        "a Personal entry added for a Guild-listed player is read again under its own id")
end

-- A guild match is the same sighting only with the same folded name key, displayed name and GUID.
for _,case in ipairs({{"another displayed name","GUILD PERSON","gp",2,0},{"another GUID","Guild Person","gp2",1,1}}) do
    local _,s,_,_,world=guildWorld()
    s:set("target","Guild Person","gp",true)
    s:set("target",case[2],case[3],true)
    for _=1,12 do s:tick(1) end
    check(#world.groups("gp")==case[4] and #world.groups("gp2")==case[5],
        case[1].." under the same key starts its own encounter")
end

-- A Personal entry that cannot match this GUID still owns its name: a Guild listing of it adds no match.
do
    local _,s,e,_,world=guildWorld()
    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    e.UnitClass=function() return nil end
    e.UnitFactionGroup=function() return nil end
    s:add("Guild Person",nil)
    world.meet("Guild Person","gp")
    check(sounds==1,"the Personal entry alerts first")
    s:tick(60)
    world.meet("Guild Person","gp2")
    s:tick(10)
    check(sounds==1 and not shown(e.WhowhoBlacklistLiveBanner),"another GUID with a Personal entry's name is not a Guild match")
end

-- A counted raid slot that is not a player yet is read again without any event.
do
    local _,s,e=fresh()
    e.IsInRaid=function() return true end
    e.GetNumGroupMembers=function() return 1 end
    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    s:add("Raid Person","raid")
    s:event("GROUP_ROSTER_UPDATE")
    for _=1,2 do s:tick(1) end
    s:set("raid1","Raid Person","raid")
    for _=1,6 do s:tick(1) end
    check(sounds==1,"a raid slot filled later is alerted without another event")
end

-- Without a readable place, the group context is exact: only true party membership counts.
for _,case in ipairs({{false,nil},{true,"Group"}}) do
    local _,s,e,A=fresh()
    e.GetRealZoneText=function() return nil end
    e.UnitInRaid=function() return nil end
    e.UnitInParty=function() return case[1] end
    s:add("Border Person","border")
    s:set("target","Border Person","border",true)
    local row=A.encounterLedger.snapshot(3,e.GetServerTime()).Now[1]
    check(row and row.groupContext==case[2] and not row.zone,"UnitInParty "..tostring(case[1]).." gives group context "..tostring(case[2]))
end

print("RESULT blacklist-sighting reads simulated "..T.count().." passed")
