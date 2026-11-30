-- Simulated Forever units, frames and ordinary plate events.
-- Plate events: the 256 plate cap, reads that something overtakes, seed, skipped and retried plates.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/nameplate_support.lua")(root)
local check,fresh,polling,party,ally,hostile,allyGuid,hostileGuid,addEvent,removeEvent=T.check,T.fresh,T.polling,T.party,T.ally,T.hostile,T.allyGuid,T.hostileGuid,T.addEvent,T.removeEvent

local function upvalue(fn,key)
    for i=1,debug.getinfo(fn,"u").nups do
        local name,value=debug.getupvalue(fn,i)
        if name==key then return value end
    end
    error("missing upvalue: "..key)
end

local function guid(i) return ("Player-701-%08x"):format(1000+i) end

-- Wraps a client call so its first use also runs fire.
local function onFirst(owner,key,fire)
    local call,fired=owner[key],false
    owner[key]=function(...)
        if not fired then fired=true; fire() end
        return call(...)
    end
end

-- 256 other players are on screen and remembered, and the listed one is not yet.
local function crowded()
    local s=fresh()
    s:add(hostile,hostileGuid)
    for i=1,256 do s:plate("nameplate"..i,"Ally "..i,guid(i),"Alliance") end
    s:plate("nameplate257",hostile,hostileGuid,"Horde",{noEvent=true})
    return s
end

do
    local s=crowded()
    s:event(addEvent,"nameplate257")
    s:tick(10)
    check(s.sounds()==0 and not s:live(),"the 257th plate is not remembered")
    s:event(removeEvent,"nameplate7")
    s:event(addEvent,"nameplate257")
    check(s.sounds()==1,"a removed plate frees its place")
end

do
    local s=crowded()
    s:event(removeEvent,"nameplate7")
    s:event(removeEvent,"nameplate7")
    s:event(removeEvent,"nameplate999")
    s:plate("nameplate258","Ally 258",guid(258),"Alliance")
    s:event(addEvent,"nameplate257")
    s:tick(10)
    check(s.sounds()==0,"a repeated or unknown removal frees no place")
end

do
    local s=crowded()
    s.e.C_NamePlate.GetNamePlates=function() return {s.e.C_NamePlate.GetNamePlateForUnit("nameplate257",false)} end
    s.B.sightingsNameplatesChanged(false)
    s.B.sightingsNameplatesChanged(true)
    check(s.sounds()==1,"turning the plates off forgets them all, so a seed has room")
end

do
    local s=fresh()
    s:add(hostile,hostileGuid)
    local list={}
    for i=1,20 do list[i]=s:plate("nameplate"..i,"Ally "..i,guid(i),"Alliance",{noEvent=true}) end
    s.e.C_NamePlate.GetNamePlates=function() return list end
    for _=1,14 do s:event("ZONE_CHANGED_NEW_AREA") end
    s:plate("nameplate30",hostile,hostileGuid,"Horde")
    check(s.sounds()==1,"seeding again does not count the same plates twice")
end

-- A read that something overtakes stores nothing and schedules no retry.
local changes={
    revision=function(s) s:event(removeEvent,"nameplate9") end,
    removed=function(s) s:event(removeEvent,"nameplate1") end,
    off=function(s) s.B.sightingsNameplatesChanged(false) end,
    toggle=function(s) s.B.sightingsNameplatesChanged(false); s.B.sightingsNameplatesChanged(true) end,
    leave=function(s) s:event("PLAYER_LEAVING_WORLD") end,
    store=function(s) local copy={}; for k,v in pairs(s.A.store) do copy[k]=v end; s.A.store=copy end,
    region=function(s) s.A.region=1 end,
}
local hooks={
    frame=function(s,fire)
        local reader,read,calls=s.A.unitReader,s.A.unitReader.playerPlate,0
        reader.playerPlate=function(...)
            local frame=read(...)
            calls=calls+1
            if calls==1 then fire() end
            return frame
        end
    end,
    identity=function(s,fire) onFirst(s.e,"GetUnitName",fire) end,
    recheck=function(s,fire)
        local reader,read,calls=s.A.unitReader,s.A.unitReader.playerPlate,0
        reader.playerPlate=function(...)
            calls=calls+1
            if calls==2 then fire() end
            return read(...)
        end
    end,
}
for _,hook in ipairs({"frame","identity","recheck"}) do
    for _,change in ipairs({"revision","removed","off","toggle","leave","store","region"}) do
        for _,hidden in ipairs({false,true}) do
            if not hidden or hook=="frame" then
                local s=fresh()
                s:add(hostile,hostileGuid)
                s:plate("nameplate1",hostile,hostileGuid,"Horde",{noEvent=true,hidden=hidden})
                s.e.C_NamePlate.GetNamePlates=function() return {} end
                hooks[hook](s,function() changes[change](s) end)
                s:event(addEvent,"nameplate1")
                s:tick(10)
                check(s.sounds()==0 and not s:live() and not polling(s),
                    (hidden and "an unreadable " or "a ").."plate overtaken by "..change.." after its "..hook.." read is neither kept nor retried")
            end
        end
    end
end

do
    local s=fresh()
    s:add(hostile,hostileGuid)
    s:plate("nameplate1",hostile,hostileGuid,"Horde",{noEvent=true})
    local asked=0
    local frameOf=s.e.C_NamePlate.GetNamePlateForUnit
    s.e.C_NamePlate.GetNamePlateForUnit=function(...) asked=asked+1; return frameOf(...) end
    onFirst(s.e,"IsInInstance",function() s:event(removeEvent,"nameplate9") end)
    s:event(addEvent,"nameplate1")
    check(asked==0 and s.sounds()==0,"a plate read overtaken before it starts asks for no frame")
end

-- Seed: stops once overtaken, and the frame order is not assumed.
local function seeding()
    local s=fresh()
    s:add(hostile,hostileGuid)
    local first=s:plate("nameplate1",ally,allyGuid,"Alliance",{noEvent=true})
    local second=s:plate("nameplate2",hostile,hostileGuid,"Horde",{noEvent=true})
    s.e.C_NamePlate.GetNamePlates=function() return {first,second} end
    local asked={count=0}
    for _,frame in ipairs({first,second}) do
        local unit=frame.GetUnit
        frame.GetUnit=function() asked.count=asked.count+1; return unit() end
    end
    return s,asked,{first,second}
end
do
    local s,asked=seeding()
    onFirst(s.e,"GetUnitName",function() s:event(removeEvent,"nameplate9") end)
    s:event("ZONE_CHANGED_NEW_AREA")
    check(asked.count==1 and s.sounds()==0,"a seed overtaken while reading a plate does not go on to the next frame")
end
do
    local s,asked,frames=seeding()
    for _,frame in ipairs(frames) do onFirst(frame,"GetUnit",function() s:event(removeEvent,"nameplate9") end) end
    s:event("ZONE_CHANGED_NEW_AREA")
    check(asked.count==1 and s.sounds()==0,"a seed overtaken while reading a frame's unit remembers nothing more")
end

-- A frame replaced behind the addon's back stops its plate being read.
do
    local s=fresh()
    s:add(hostile,hostileGuid)
    local frame=s:plate("nameplate1",hostile,hostileGuid,"Horde")
    check(s.sounds()==1,"the plate alerts")
    local frames=s.e.C_NamePlate.GetNamePlates()
    frames.nameplate1={IsVisible=frame.IsVisible,IsForbidden=frame.IsForbidden,GetUnit=frame.GetUnit}
    local reads=s.reads()
    for _=1,40 do s:tick(1) end
    check(s.reads()==reads,"a plate whose frame was replaced is not read again")
end

-- Forgetting a plate also forgets what was last read from it.
do
    local s=fresh()
    s:add(hostile,hostileGuid)
    s:plate("nameplate1",hostile,hostileGuid,"Horde")
    check(s.A.store.find(3,hostile,hostileGuid).lastKnown.class.value=="MAGE","the plate's class is saved")
    s:event(removeEvent,"nameplate1")
    s.e.UnitClass=function() return nil,"PRIEST" end
    s:tick(40)
    s:event(addEvent,"nameplate1")
    check(s.A.store.find(3,hostile,hostileGuid).lastKnown.class.value=="PRIEST","a plate added again is read afresh")
end

-- Plates that are not a match or not a player.
do
    local s=fresh()
    s:add(hostile,hostileGuid)
    s:plate("nameplate1",hostile,hostileGuid,"Horde",{noEvent=true})
    s.e.UnitIsUnit=function(unit,other) return unit=="nameplate1" and other=="player" end
    s:event(addEvent,"nameplate1")
    s:tick(10)
    check(s.sounds()==0 and not polling(s),"the player's own plate is not retried")
end

do
    local s=fresh()
    s:add(hostile)
    s:plate("nameplate1",hostile,"Creature-0-1","Horde")
    s:tick(10)
    check(s.sounds()==0 and not polling(s),"a plate whose GUID is not a player's is neither alerted nor retried")
end

do
    local s=fresh()
    s:add(hostile,hostileGuid)
    assert(s.A.store.add({fullName=ally,guid=allyGuid,region=3,identityState="resolved",membership="friend"},100))
    s:plate("nameplate1",ally,allyGuid,"Alliance")
    local plates=upvalue(s.B.sightingsNameplateEvent,"plates")
    check(plates.nameplate1 and plates.nameplate1.record==nil,"a Friends entry does not match a plate")
end

do
    local s=fresh()
    s:add(hostile,hostileGuid)
    assert(s.A.store.add({fullName=hostile,guid=hostileGuid,region=1,identityState="resolved",
        membership="blacklist",reasonIds={"other"}},100))
    s:plate("nameplate1",hostile,hostileGuid,"Horde")
    local plates=upvalue(s.B.sightingsNameplateEvent,"plates")
    check(plates.nameplate1.record~=nil,"a plate matches its Blacklist entry")
    s.A.region=1
    s.B.sightingsBookChanged()
    check(plates.nameplate1.record==nil,"and not an entry of another region")
end

-- Skipped plates are read once something is listed, and only while they are still skipped.
do
    local s=fresh()
    s:plate("nameplate1",ally,allyGuid,"Alliance")
    local reads=s.reads()
    s.A.refresh()
    local plates=upvalue(s.B.sightingsNameplateEvent,"plates")
    check(s.reads()==reads and not plates.nameplate1,"skipped plates are not read while nothing is listed")
    s:add(ally,allyGuid)
    check(s:live() and upvalue(s.B.sightingsNameplateEvent,"retry").skipped.nameplate1==nil,
        "a skipped plate is read once its player is listed, and is no longer skipped")
end

do
    local s=fresh()
    s:plate("nameplate1",hostile,hostileGuid,"Horde")
    s:plate("nameplate2",ally,allyGuid,"Alliance")
    local retry=upvalue(s.B.sightingsNameplateEvent,"retry")
    onFirst(s.e,"GetUnitName",function()
        for _,token in ipairs({"nameplate1","nameplate2"}) do
            if retry.skipped[token] then s:event(removeEvent,token); break end
        end
    end)
    for _,record in ipairs({{hostile,hostileGuid},{ally,allyGuid}}) do
        assert(s.A.store.add({fullName=record[1],guid=record[2],region=3,identityState="resolved",
            membership="blacklist",reasonIds={"other"}},100))
    end
    s.A.refresh()
    s:tick(10)
    check(s.sounds()==0 and not s:live(),"a skipped plate removed while another is read is not read")
end

-- A plate that cannot be read is retried against the guild list too, and its wait ends once it is read.
do
    local s=fresh({guildRows={["ari creek"]={rev=0,reasonIds={"griefing"}}}})
    s:plate("nameplate1",ally,allyGuid,"Alliance",{restricted=true})
    s.units.nameplate1.restricted=false
    s:tick(3)
    check(s:live() and s.sounds()==1,"a retried plate matches through the guild list")
end

do
    local s=fresh()
    s:add(hostile,hostileGuid)
    s:plate("nameplate1",hostile,hostileGuid,"Horde",{restricted=true})
    local retry=upvalue(s.B.sightingsNameplateEvent,"retry")
    check(retry.units.nameplate1 and retry.plates.nameplate1,"an unreadable plate waits")
    s.units.nameplate1.restricted=false
    s:tick(3)
    check(s.sounds()==1 and not retry.units.nameplate1 and not retry.plates.nameplate1,"a plate read at last has no wait left")
end

do
    local s=fresh()
    s:add(hostile,hostileGuid)
    local frame=s:plate("nameplate1","Bram",hostileGuid,"Horde")
    s:tick(3)
    s.e.C_NamePlate.GetNamePlates=function() return {frame} end
    s.B.sightingsNameplatesChanged(false)
    s.B.sightingsNameplatesChanged(true)
    local times,reads={},s.reads()
    for second=1,12 do
        s:tick(1)
        if s.reads()>reads then times[#times+1]=second; reads=s.reads() end
    end
    check(times[1]==3,"turning the plates off and on restarts their waits")
end

-- A slot whose GUID could not be read keeps its waits when the GUID appears.
do
    local s=party()
    s:add(hostile,hostileGuid)
    s.units.party1={name="Bram"}
    s.e.GetNumSubgroupMembers=function() return 1 end
    s:event("GROUP_ROSTER_UPDATE")
    s:tick(1)
    s.units.party1.guid=hostileGuid
    s:event("GROUP_ROSTER_UPDATE")
    local reads,times=s.reads(),{}
    for second=2,4 do
        s:tick(1)
        if s.reads()>reads then times[#times+1]=second; reads=s.reads() end
    end
    -- The group settles at 2, and the slot's own retry is due at 3.
    check(table.concat(times,",")=="2,3","a GUID that first shows up later does not restart the slot's waits")
end

-- Nothing pending reads no guild list.
do
    local s=fresh()
    s:add(hostile,hostileGuid)
    s:unit("target",hostile,hostileGuid,"Horde")
    local lookups=0
    local G=s.e.WhowhoPreview.GuildBlacklist
    local lookup=G.bannerLookup
    G.bannerLookup=function(...) lookups=lookups+1; return lookup(...) end
    for _=1,20 do s:tick(.25) end
    check(lookups<=20,"a poll with no plate waiting reads the guild list once, for the scan")
end

print(("RESULT simulated Blacklist plate events %d checks passed"):format(T.count()))
