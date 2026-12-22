-- Simulated: work a back-off skipped is made up by the next run that goes through, inside the guard.
-- The make-up work backs off too: a resync that throws is not repeated per event.
local root=arg[1] or "."
local N=dofile(root.."/tests/addon/nameplate_support.lua")(root)
local GS=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local HOUR,CAP=3600,30
local hostile,hostileGuid=N.hostile,N.hostileGuid

local function upvalue(fn,key)
    for i=1,debug.getinfo(fn,"u").nups do
        local name,value=debug.getupvalue(fn,i)
        if name==key then return value,i end
    end
    error("missing upvalue: "..key)
end
-- Replaces a local the function reaches (the cell is shared with its other users) by make(real).
local function replace(fn,key,make)
    local real,index=upvalue(fn,key)
    debug.setupvalue(fn,index,make(real))
end
local function guid(i) return ("Player-701-%08x"):format(1000+i) end
-- thrown: how often the failing work ran (the back-off pace); errors: how many of those the client saw (the session budget allows 3).
local function bounded(thrown,errors,label)
    check(thrown>=50 and thrown<=150,label..": an hour of a throwing make-up runs the failing work "..thrown.." times")
    check(errors<=3,label..": and raises "..errors.." errors to the client, within the session budget")
end

-- The sightings observer's guarded world-event function; key is a local it calls.
local function worldFault(s,key)
    local onEvent=s.observer:GetScript("OnEvent")
    local onWorld=upvalue(onEvent,"onWorldEvent")
    local inner=upvalue(upvalue(onWorld,"guardedWorldEvent"),"fn")
    local f={armed=false,mute=false,runs=0,thrown=0,onEvent=onEvent,onWorld=onWorld}
    replace(inner,key,function(real)
        return function(...)
            if f.armed then f.thrown=f.thrown+1; error(key.." throw",0) end
            if f.mute then return end
            f.runs=f.runs+1
            return real(...)
        end
    end)
    return f
end
local function fire(s,event,...) return pcall(s.event,s,event,...) end

-- Target and mouseover resets happen even when the event is skipped.
for _,case in ipairs({{"PLAYER_TARGET_CHANGED","target"},{"UPDATE_MOUSEOVER_UNIT","mouseover"}}) do
    local event,token=case[1],case[2]
    local s=N.fresh()
    local f=worldFault(s,"sample")
    f.armed=true
    check(not fire(s,event) and not fire(s,event),token..": fixture: two throws in a row start the wait")
    f.armed=false
    local retry=upvalue(f.onEvent,"retry")
    retry.units[token]={at=1e9}
    upvalue(f.onEvent,"requested")[token]=nil
    f.mute=true
    check(fire(s,event),token..": an event during the wait raises nothing")
    check(retry.units[token]==nil,token..": the skipped event clears the old unit's retry wait")
    check(upvalue(f.onEvent,"requested")[token]==true,token..": and asks for the new unit's read")
end

-- The block clamp of a running episode happens for a skipped event too.
do
    local s=N.fresh()
    s:add(hostile,hostileGuid)
    local f=worldFault(s,"sample")
    s:unit("target",hostile,hostileGuid,"Horde")
    local episodes,limits=upvalue(f.onWorld,"episodes"),upvalue(f.onWorld,"limits")
    check(next(episodes)~=nil,"fixture: the target started an episode")
    f.armed=true
    check(not fire(s,"GROUP_ROSTER_UPDATE") and not fire(s,"GROUP_ROSTER_UPDATE"),"fixture: two throws start the wait")
    f.armed,f.mute=false,true
    for _,episode in pairs(episodes) do episode.blocks=limits.blockedLimit end
    check(fire(s,"GROUP_ROSTER_UPDATE"),"a roster event during the wait raises nothing")
    for _,episode in pairs(episodes) do
        check(episode.blocks==limits.blockedLimit-1,"the skipped event still clamps the block count")
    end
end

-- A zone event skipped during a wait: the next run seeds the plates first, once, and a throwing seed backs off.
do
    local s=N.fresh()
    s:add(hostile,hostileGuid)
    local frame=s:plate("nameplate1",hostile,hostileGuid,"Horde",{noEvent=true})
    s.e.C_NamePlate.GetNamePlates=function() return {frame} end
    local f=worldFault(s,"seedPlates")
    f.armed=true
    check(not fire(s,"ZONE_CHANGED_NEW_AREA") and not fire(s,"ZONE_CHANGED_NEW_AREA"),"zone: fixture: two throws start the wait")
    f.armed=false
    check(fire(s,"ZONE_CHANGED_NEW_AREA"),"zone: an event during the wait raises nothing")
    check(s.sounds()==0 and f.runs==0,"zone: fixture: the skipped event seeded nothing")
    s:tick(1)
    check(fire(s,"GROUP_ROSTER_UPDATE") and f.runs==1 and s.sounds()==1,"zone: the next run of any world event seeds the missed plate")
    for _=1,5 do s:tick(1); fire(s,"GROUP_ROSTER_UPDATE") end
    check(f.runs==1,"zone: and seeds once")
end
do
    local s=N.fresh()
    local f=worldFault(s,"seedPlates")
    f.armed=true
    local errors=0
    for _=1,2 do if not fire(s,"ZONE_CHANGED_NEW_AREA") then errors=errors+1 end end
    fire(s,"ZONE_CHANGED_NEW_AREA")
    for _=1,HOUR do
        s:tick(1)
        if not fire(s,"GROUP_ROSTER_UPDATE") then errors=errors+1 end
    end
    bounded(f.thrown,errors,"zone seed")
    f.armed=false
    for _=1,CAP+1 do s:tick(1); fire(s,"GROUP_ROSTER_UPDATE") end
    check(f.runs==1,"zone: the seed runs once when the throw stops")
end

-- Plates: a fresh world with a list of the frames on screen and a fault in the friend check's event read.
local function plateWorld()
    local s=N.fresh()
    s:add(hostile,hostileGuid)
    local w={s=s,frames={}}
    s.e.C_NamePlate.GetNamePlates=function()
        local out={}
        for _,frame in pairs(w.frames) do out[#out+1]=frame end
        return out
    end
    function w.add(token,name,id,faction)
        w.frames[token]=s:plate(token,name,id,faction,{noEvent=true})
        return pcall(s.event,s,"NAME_PLATE_UNIT_ADDED",token)
    end
    function w.remove(token)
        w.frames[token]=nil
        return pcall(s.removePlate,s,token)
    end
    local friends=s.A.nameplateCheck
    local onEvent,seed=friends.onEvent,friends.seed
    w.armed,w.seeds,w.only=false,0,nil
    friends.onEvent=function(event,...)
        if w.armed and (not w.only or w.only==event) then error("event throw",0) end
        return onEvent(event,...)
    end
    friends.seed=function(...) w.seeds=w.seeds+1; return seed(...) end
    function w.resync(make)
        local real=s.B.sightingsPlatesResync
        w.resyncs=0
        s.B.sightingsPlatesResync=function(...)
            if w.resyncThrows then w.thrown=(w.thrown or 0)+1; error("resync throw",0) end
            w.resyncs=w.resyncs+1
            return real(...)
        end
    end
    return w
end

-- An ADDED event skipped during a wait: the next plate event reads every plate first.
do
    local w=plateWorld()
    local s=w.s
    w.armed=true
    check(not w.add("nameplate1","Ally 1",guid(1),"Alliance") and not w.add("nameplate2","Ally 2",guid(2),"Alliance"),
        "plate: fixture: two throws start the wait")
    check(w.add("nameplate3",hostile,hostileGuid,"Horde"),"plate: an event during the wait raises nothing")
    check(s.sounds()==0 and w.seeds==0,"plate: fixture: the skipped plate is not seen yet")
    w.armed=false
    s:tick(1)
    check(w.add("nameplate4","Ally 4",guid(4),"Alliance"),"plate: the next event raises nothing")
    check(s.sounds()==1,"plate: the plate that was skipped is seen")
    check(w.seeds==1,"plate: the friend check read the plates again")
    s:tick(1)
    w.add("nameplate5","Ally 5",guid(5),"Alliance")
    check(w.seeds==1,"plate: and only once")
end

-- A REMOVED event skipped during a wait: the stale plate goes with the next resync.
do
    local w=plateWorld()
    local s=w.s
    check(w.add("nameplate1",hostile,hostileGuid,"Horde") and s.sounds()==1,"removed: fixture: the plate is seen")
    local plates=upvalue(s.B.sightingsNameplateEvent,"plates")
    check(plates.nameplate1~=nil,"removed: fixture: the plate is remembered")
    w.armed,w.only=true,"NAME_PLATE_UNIT_REMOVED"
    check(not w.remove("nameplate8") and not w.remove("nameplate9"),"removed: fixture: two throws start the wait")
    check(w.remove("nameplate1"),"removed: an event during the wait raises nothing")
    check(plates.nameplate1~=nil,"removed: fixture: the skipped removal left the plate behind")
    w.armed=false
    s:tick(1)
    check(w.remove("nameplate7"),"removed: the next event raises nothing")
    check(plates.nameplate1==nil,"removed: the stale plate is gone")
end

-- The dispatch state of a skipped event is retired as a run would retire it.
do
    local w=plateWorld()
    local s=w.s
    local loader
    for _,frame in ipairs(s.nodes) do
        if frame.events.NAME_PLATE_UNIT_ADDED and frame.scripts.OnEvent and pcall(upvalue,frame.scripts.OnEvent,"onNameplate") then
            loader=frame
        end
    end
    assert(loader,"the loader frame")
    local skip=upvalue(upvalue(loader.scripts.OnEvent,"onNameplate"),"skipped")
    w.armed=true
    w.add("nameplate1","Ally 1",guid(1),"Alliance"); w.add("nameplate2","Ally 2",guid(2),"Alliance")
    upvalue(skip,"nameplateDispatch").nameplate3={}
    check(w.add("nameplate3","Ally 3",guid(3),"Alliance"),"dispatch: an event during the wait raises nothing")
    check(upvalue(skip,"nameplateDispatch").nameplate3==nil,"dispatch: a skipped event retires the in-flight read of its plate")
    upvalue(skip,"nameplateDispatch").nameplate1={}
    loader.scripts.OnEvent(loader,"NAME_PLATE_UNIT_ADDED","target")
    check(next((upvalue(skip,"nameplateDispatch")))==nil,"dispatch: a skipped event of a unit that is no plate retires them all")
end

-- A resync that throws is backed off, not repeated per event; it runs once when the throw stops.
do
    local w=plateWorld()
    local s=w.s
    w.resync()
    w.armed=true
    w.add("nameplate1","Ally 1",guid(1),"Alliance"); w.add("nameplate2","Ally 2",guid(2),"Alliance")
    w.add("nameplate3",hostile,hostileGuid,"Horde")
    w.armed,w.resyncThrows=false,true
    w.thrown=0
    local errors=0
    for i=1,HOUR do
        s:tick(1)
        if not w.add("nameplate"..(4+i%3),"Ally "..i,guid(i),"Alliance") then errors=errors+1 end
    end
    bounded(w.thrown,errors,"plate resync")
    w.resyncThrows=false
    for i=1,CAP+1 do s:tick(1); w.add("nameplate"..(4+i%3),"Ally "..i,guid(i),"Alliance") end
    check(w.resyncs==1 and s.sounds()==1,"plate: the resync runs once when the throw stops and finds the plate")
end

-- Guild: a peer message skipped during a wait asks the guild to sync again, once, inside the guard.
local function guildWorld()
    local b=GS.bus()
    local c=b:client("Receiver")
    b:advance(5)
    local node
    for _,frame in ipairs(c.s.nodes) do
        if frame.events.CHAT_MSG_ADDON and frame.scripts.OnEvent then node=frame end
    end
    assert(node,"the Guild Blacklist listener frame")
    local w={b=b,node=node,errors=0,thrown=0,armed=false,asked=0,askThrows=false}
    local receive=upvalue(upvalue(node.scripts.OnEvent,"guardedReceive"),"fn")
    local real,index=upvalue(receive,"currentState")
    debug.setupvalue(receive,index,function(...)
        if w.armed then error("state throw",0) end
        return real(...)
    end)
    local request=c.g.requestSync
    c.g.requestSync=function(...)
        if w.askThrows then w.thrown=w.thrown+1; error("sync throw",0) end
        w.asked=w.asked+1
        return request(...)
    end
    function w.message(prefix,hold)
        if not hold then b.time=b.time+1 end
        if not pcall(node.scripts.OnEvent,node,"CHAT_MSG_ADDON",prefix or "WhowhoGuildBL1","Q|3:101|1.1","GUILD","Peer") then
            w.errors=w.errors+1
            return false
        end
        return true
    end
    return w
end
do
    local w=guildWorld()
    w.armed=true
    w.message(nil,true); w.message(nil,true)
    check(w.errors==2,"guild: fixture: two throws in a row start the wait")
    w.armed=false
    check(w.message(nil,true) and w.asked==0,"guild: a message during the wait is skipped and asks nothing yet")
    check(w.message(nil) and w.asked==1,"guild: the next message that goes through asks the guild to sync")
    w.message(); w.message()
    check(w.asked==1,"guild: and only once")
end
do
    local w=guildWorld()
    w.armed=true
    w.message(nil,true); w.message(nil,true)
    w.armed=false
    check(w.message("OtherAddon",true) and w.message(nil) and w.asked==0,"guild: a skipped message of another addon asks nothing")
end
do
    local w=guildWorld()
    w.armed=true
    w.message(nil,true); w.message(nil,true)
    w.armed,w.askThrows=false,true
    w.message(nil,true)
    w.thrown=0
    for _=1,HOUR do w.message() end
    bounded(w.thrown,w.errors-2,"guild sync")
    w.askThrows=false
    for _=1,CAP+1 do w.message() end
    check(w.asked==1,"guild: the sync is asked once when the throw stops")
end

-- Fellowship: a roster event skipped during a wait is rechecked by the next run, even a name update.
local function fellowshipWorld()
    local _,s,_,A=T.fresh()
    local frame=A.friendGroup.frame
    A.unitReader.groupRoster=function() return "party",4 end
    A.unitReader.playerIdentity=function() return nil,nil,"loading" end
    local recheck=A.friendGroup.recheck
    local w={s=s,armed=false,rechecks=0,thrown=0}
    A.friendGroup.recheck=function(...)
        if w.armed then w.thrown=w.thrown+1; error("recheck throw",0) end
        w.rechecks=w.rechecks+1
        return recheck(...)
    end
    function w.roster() return pcall(frame.scripts.OnEvent,frame,"GROUP_ROSTER_UPDATE") end
    function w.names() return pcall(frame.scripts.OnEvent,frame,"UNIT_NAME_UPDATE","party1") end
    -- A roster event rechecks and finds names still loading, so name updates pass the filter; then one skipped event.
    check(w.roster() and w.rechecks==1,"fellowship: fixture: a roster event rechecks")
    w.armed=true
    check(not w.roster() and not w.roster(),"fellowship: fixture: two throws in a row start the wait")
    w.armed=false
    check(w.roster() and w.rechecks==1,"fellowship: a roster event during the wait raises nothing and rechecks nothing yet")
    s.advance(1)
    return w
end
do
    local w=fellowshipWorld()
    check(w.names() and w.rechecks==2,"fellowship: the next run, a name update, rechecks the group")
    check(w.names() and w.rechecks==2,"fellowship: and only once")
end
do
    local w=fellowshipWorld()
    w.armed=true
    w.thrown=0
    local errors=0
    for _=1,HOUR do
        w.s.advance(1)
        if not w.names() then errors=errors+1 end
    end
    bounded(w.thrown,errors,"fellowship")
    w.armed=false
    local before=w.rechecks
    for _=1,CAP+1 do w.s.advance(1); w.names() end
    check(w.rechecks==before+1,"fellowship: the recheck runs once when the throw stops")
end

print(("RESULT skipped work recover %d checks passed"):format(count))
