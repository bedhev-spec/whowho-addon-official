-- Simulated Forever units, frames and ordinary plate events.
-- Plate and guild retry waits, invisible banner and the upvalue guard.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/nameplate_support.lua")(root)
local check,fresh,polling,grouped,party,guilded,ally,hostile,allyGuid,hostileGuid,addEvent,removeEvent,unpack=T.check,T.fresh,T.polling,T.grouped,T.party,T.guilded,T.ally,T.hostile,T.allyGuid,T.hostileGuid,T.addEvent,T.removeEvent,T.unpack

do
    local s=fresh()
    s:add(hostile,hostileGuid)
    local flags={hidden=true}
    s:plate("nameplate1",hostile,hostileGuid,"Horde",flags)
    flags.hidden=false
    s:tick(3)
    check(s.sounds()==1,"a plate whose frame appears late alerts")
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
    s.e.C_Club.GetGuildClubId=club
    s.e.WhowhoPreview.GuildBlacklist.context()
    s:settle()
    check(s:live() and s.sounds()==1,"a UI read before the retry does not swallow the alert")
end

-- A personal entry keeps the scan running while guild membership is unsettled.
for _,personal in ipairs({false,true}) do
    local s=guilded()
    if personal then s:add(hostile,hostileGuid) end
    local size=0
    s.e.IsInRaid=function() return false end
    s.e.GetNumSubgroupMembers=function() return size end
    s:event("GROUP_ROSTER_UPDATE")
    s:unit("target",ally,allyGuid,"Alliance")
    s:unit("target")
    for _=1,10 do s:tick(1) end
    s:event("PLAYER_GUILD_UPDATE","player")
    size=1
    s.units.party1={name=ally,guid=allyGuid}
    s:event("GROUP_ROSTER_UPDATE")
    s:settle()
    for _=1,2 do s:tick(1) end
    check(s.sounds()==2,"a Guild-listed join survives unsettled membership")
end

-- An unreadable unit is retried after 3, 6, 12, 24, 48 and 84 seconds, then left to events.
do
    local s=party()
    s:add(hostile,hostileGuid)
    s.units.party1={name="Bram",guid=hostileGuid}
    s.e.GetNumSubgroupMembers=function() return 1 end
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(1)
    local times,reads={},s.reads()
    for second=2,400 do
        s:tick(1)
        if s.reads()>reads then times[#times+1]=second; reads=s.reads() end
    end
    check(table.concat(times,",")=="3,9,21,45,93,177","the retry follows its six waits")
    check(not polling(s),"the retry stops after the sixth wait")
    s.units.party1.name=hostile
    s:event("PLAYER_TARGET_CHANGED")
    check(s.sounds()==1,"a later event still reads a unit that used up its retries")
end

do
    local s=party()
    s:add(hostile,hostileGuid)
    s.units.party1={name="Ari",guid=allyGuid}
    s.e.GetNumSubgroupMembers=function() return 1 end
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(200)
    s.units.party2={name="Bram",guid=hostileGuid}
    s.e.GetNumSubgroupMembers=function() return 2 end
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(2)
    s.units.party2.name=hostile
    s:wait(1)
    check(s.sounds()==1,"a new unreadable member has its own retries")
end

do
    local s=fresh()
    s:add(hostile,hostileGuid)
    s:plate("nameplate1","Bram",hostileGuid,"Horde")
    for _=1,200 do s:tick(1) end
    check(not polling(s),"an unreadable plate stops being retried")
    s:removePlate("nameplate1")
    s:plate("nameplate1","Bram",hostileGuid,"Horde")
    s.units.nameplate1.name=hostile
    s:tick(3)
    check(s.sounds()==1,"a plate added again has its retries back")
end

do
    local s=guilded()
    local waits={}
    local capture=s.e.C_Timer.After
    s.e.C_Timer.After=function(delay,fn) if delay>=3 then waits[#waits+1]=delay end; capture(delay,fn) end
    s.e.C_Club.GetGuildClubId=function() return nil end
    s:event("PLAYER_GUILD_UPDATE","player")
    for _=1,20 do s:settle() end
    check(table.concat(waits,",")=="3,6,12,24,48,84","the guild ID retry follows the same waits and stops")
    s:event("PLAYER_GUILD_UPDATE","player")
    for _=1,3 do s:settle() end
    check(#waits>6,"a guild event restarts the guild ID retry")
end

do
    local s=fresh()
    s:add(hostile,hostileGuid)
    local shows=0
    s.B.showLive=function() shows=shows+1; return function() return false end end
    s:unit("target",hostile,hostileGuid,"Horde")
    for _=1,1000 do s:tick(.25) end
    check(shows<=60,"a banner that never becomes visible stops being retried")
end

for _,leave in ipairs({"emptying the list","an instance"}) do
    local s=fresh()
    local record=s:add(hostile,hostileGuid)
    s:unit("target","Bram",hostileGuid,"Horde")
    s:tick(1)
    if leave=="an instance" then
        s.instance("party")
        s:event("ZONE_CHANGED_NEW_AREA")
    else
        assert(s.A.store.delete(record.id,3,record.fullName,record.guid))
        s.A.refresh()
    end
    for _=1,40 do s:tick(.1) end
    check(not polling(s),leave.." before a retry is due stops the retry")
end

do
    local s=fresh()
    s:add(hostile,hostileGuid)
    s:add(ally,allyGuid)
    s:plate("nameplate1",hostile,hostileGuid,"Horde")
    s:plate("nameplate2","Ari",allyGuid,"Alliance")
    s:tick(.25)
    s.units.nameplate2.name=ally
    for _=1,4 do s:tick(.25) end
    local live=s.e.WhowhoBlacklistLiveBanner
    check(live.more:IsShown() and live.more:GetText()=="+1 other nearby","a plate read inside the group window joins the banner")
    for _=1,60 do s:tick(.25) end
    check(s.sounds()==1,"a plate read inside the group window does not alert again")
end

do
    local s=party()
    s:add(hostile,hostileGuid)
    s:add(ally,allyGuid)
    s:members()
    s:unit("target",hostile,hostileGuid,"Horde")
    s:unit("mouseover",ally,allyGuid,"Horde")
    s:tick(.25)
    s:tick(.25)
    s:members(ally)
    for _=1,4 do s:tick(.25) end
    local live=s.e.WhowhoBlacklistLiveBanner
    check(live.more:GetText()=="+1 other nearby","a counted player who joins is not counted twice")
    for _=1,120 do s:tick(.25) end
    check(s.sounds()==2,"the join of a counted player gets its own banner")
end

do
    local s=fresh()
    s:add(hostile,hostileGuid)
    s:unit("target",ally,allyGuid,"Alliance")
    s:tick(100)
    s:plate("nameplate1","Bram",hostileGuid,"Horde")
    local times,reads={},s.reads()
    for second=1,10 do
        s:tick(1)
        if s.reads()>reads then times[#times+1]=second; reads=s.reads() end
    end
    check(table.concat(times,",")=="3,9","the first plate wait after an idle period is 3 seconds")
end

do
    local s=guilded()
    local timers={}
    s.e.C_Timer.After=function(delay,fn) timers[#timers+1]={delay=delay,fn=fn} end
    local function run(short)
        local due=timers
        timers={}
        for _,timer in ipairs(due) do
            if short and timer.delay>=3 then timers[#timers+1]=timer else timer.fn() end
        end
    end
    local function waits()
        local delays={}
        for _,timer in ipairs(timers) do delays[#delays+1]=timer.delay end
        return table.concat(delays,",")
    end
    s.e.C_Club.GetGuildClubId=function() return nil end
    s:event("PLAYER_GUILD_UPDATE","player")
    for _=1,6 do run() end
    s:event("PLAYER_GUILD_UPDATE","player")
    run(true)
    check(waits()=="84,3","a guild event restarts the guild ID waits while a long wait is pending")
    run()
    check(waits()=="6","the retired long wait does not read the guild ID again")
end

do
    local s=fresh()
    s:plate("nameplate1",hostile,hostileGuid,"Horde")
    s.units.nameplate1.restricted=true
    s:add(hostile,hostileGuid)
    s.units.nameplate1.restricted=false
    s:tick(3)
    check(s.sounds()==1,"a stored plate that cannot be read during a scan is retried")
end

for _,source in ipairs({"target","mouseover","nameplate"}) do
    local s=fresh()
    s:add(hostile,hostileGuid)
    local show=s.B.showLive
    local shows=0
    s.B.showLive=function() shows=shows+1; return function() return false end end
    if source=="nameplate" then s:plate("nameplate1",hostile,hostileGuid,"Horde")
    else s:unit(source,hostile,hostileGuid,"Horde") end
    for _=1,400 do s:tick(.25) end
    local settled=shows
    for _=1,800 do s:tick(.25) end
    check(settled<=48 and shows==settled,source..": an invisible banner stops being retried")
    s:event("PLAYER_TARGET_CHANGED")
    for _=1,100 do s:tick(.25) end
    check(shows==settled+1,source..": a game event gives one more attempt")
    s.B.showLive=show
    s:event("PLAYER_TARGET_CHANGED")
    s:tick(.25)
    check(s.sounds()==1,source..": the alert shows once the banner can appear")
end

do
    local s=party()
    s:add(hostile,hostileGuid)
    s.units.party1={name="Ari",guid=allyGuid}
    s.e.GetNumSubgroupMembers=function() return 1 end
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(200)
    s.units.party1={name="Bram",guid=hostileGuid}
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(2)
    s.units.party1.name=hostile
    s:wait(1)
    check(s.sounds()==1,"another member in the same slot has its own retries")
end

do
    local s=fresh()
    s:add(hostile,hostileGuid)
    s:unit("target","Ari",allyGuid,"Horde")
    for _=1,200 do s:tick(1) end
    s:unit("target","Bram",hostileGuid,"Horde")
    s:tick(2)
    s.units.target.name=hostile
    s:tick(1)
    check(s.sounds()==1,"a new target has its own retries")
end

do
    local s=guilded()
    s.e.C_Club.GetGuildClubId=function() return nil end
    s:event("PLAYER_GUILD_UPDATE","player")
    for _=1,20 do s:settle() end
    local added=0
    local capture=s.e.C_Timer.After
    s.e.C_Timer.After=function(delay,fn) if delay>=3 then added=added+1 end; capture(delay,fn) end
    s:event("PLAYER_ENTERING_WORLD")
    check(added==1,"entering the world restarts the used-up guild ID waits")
end

do
    local s=party()
    s:add(hostile,hostileGuid)
    s:members(hostile)
    s.units.party1=nil
    s:event("GROUP_ROSTER_UPDATE")
    s:tick(.25)
    check(s:live(),"a briefly empty group slot keeps the visible banner")
end

do
    local s=party()
    s:add(hostile,hostileGuid)
    s:members(ally,ally,ally,ally)
    local reads=s.reads()
    s:plate("nameplate1","Bram",hostileGuid,"Horde")
    check(s.reads()-reads<=6,"an unreadable plate does not read the whole group again")
    s.units.nameplate1.name=hostile
    s:tick(3)
    check(s.sounds()==1,"that plate is still retried")
end

do
    -- A failed scan makes updates wait one poll; a retry or rearm tick inside that wait must still scan once it ends.
    local function failing(s)
        local real,armed=s.A.encounterLedger.revision,false
        s.A.encounterLedger.revision=function(...)
            if armed then error("scan throw",0) end
            return real(...)
        end
        return function()
            armed=true
            -- The failed scan's flush throws the same error: it is reported, the scan's error is the one raised.
            local told,standard={},s.errorHandler
            s.errorHandler=function(err) told[#told+1]=err end
            local ok=pcall(s.event,s,"PLAYER_TARGET_CHANGED")
            s.errorHandler=standard
            armed=false
            assert(#told>=1 and told[1]=="scan throw","the flush after the failed scan reports its failure")
            return not ok
        end
    end

    local s=fresh()
    s:add(hostile,hostileGuid)
    s:plate("nameplate1",hostile,hostileGuid,"Horde",{restricted=true})
    local fail=failing(s)
    s:tick(1)
    s:tick(1)
    s:tick(.85)
    check(fail(),"a scan fails just before the plate retry wait ends")
    s.units.nameplate1.restricted=false
    for _=1,3 do s:tick(.05) end
    check(s.sounds()==0,"the retry tick inside the wait does not scan the plate yet")
    for _=1,5 do s:tick(.05) end
    check(s.sounds()==1,"the plate read by that retry tick alerts when the wait ends, without a new event")
    for _=1,20 do s:tick(1) end
    check(s.sounds()==1,"that plate alerts once")

    s=fresh({guildRows={},guildLive=true})
    s:unit("target",ally,allyGuid,"Alliance")
    s:tick(.25)
    assert(s.A.save(nil,"blacklist",ally,"",nil,{"other"}))
    s:event("PLAYER_TARGET_CHANGED")
    s:tick(.25)
    fail=failing(s)
    for _=1,1793 do s:tick(.05) end
    check(s.sounds()==0 and fail(),"a scan fails just before the new-entry cooldown ends")
    for _=1,3 do s:tick(.05) end
    check(s.sounds()==0,"the rearm tick inside the wait does not scan yet")
    for _=1,5 do s:tick(.05) end
    check(s.sounds()==1,"the forced rearm scan alerts when the wait ends, without a new event")
    for _=1,20 do s:tick(1) end
    check(s.sounds()==1,"the rearm alerts once")
end

do
    -- The one retry is spent by the first failure, so a second failure in a row leaves only the wait gate to keep a tick that falls inside its wait.
    local s=fresh()
    s:add(hostile,hostileGuid)
    s:plate("nameplate1",hostile,hostileGuid,"Horde",{restricted=true})
    local armed,throws=false,0
    local real=s.A.encounterLedger.revision
    s.A.encounterLedger.revision=function(...)
        if armed then throws=throws+1; error("scan throw",0) end
        return real(...)
    end
    for _=1,52 do s:tick(.05) end
    armed=true
    -- Each failed scan's flush throws the same error and is reported.
    local told,standard={},s.errorHandler
    s.errorHandler=function(err) told[#told+1]=err end
    -- The first failure at 2.6 s waits until 2.85 s; the retry scan then fails too and waits until 3.35 s; the plate retry falls at 3 s.
    check(not pcall(s.event,s,"PLAYER_TARGET_CHANGED"),"the first scan fails before the plate retry")
    local errors=0
    for _=1,6 do
        if not pcall(s.tick,s,.05) then errors=errors+1 end
    end
    -- The pace is the throws of the scan reads (4: the event scan and its flush, the retry scan and its flush); what reaches the client
    -- is limited by the session budget to 3 errors of one text.
    check(throws==4 and errors<=3,"the retry scan fails too, with its wait covering the plate retry ("..throws.." throws)")
    armed=false
    s.errorHandler=standard
    check(#told>=1 and told[1]=="scan throw","the flush after the failed scans reports its failure")
    s.units.nameplate1.restricted=false
    for _=1,4 do s:tick(.05) end
    check(s.sounds()==0,"the plate retry tick inside that wait does not scan yet")
    for _=1,10 do s:tick(.05) end
    check(s.sounds()==1,"the plate read by that tick alerts when the wait ends, without a new event")
    for _=1,20 do s:tick(1) end
    check(s.sounds()==1,"that plate alerts once")
end

do
    -- A scan that throws loses the one-shot it consumed: one more scan is requested, once until a scan succeeds.
    -- Returns the arming function and a counter of the scan reads that threw: the retry pace is counted by those, not by what reaches
    -- the client (the session budget lets at most 3 errors of one text out).
    local function throwing(s)
        local real,armed,thrown=s.A.encounterLedger.observe,false,0
        s.A.encounterLedger.observe=function(...)
            if armed then
                if armed==1 then armed=false end
                thrown=thrown+1
                error("scan throw",0)
            end
            return real(...)
        end
        return function(mode) armed=mode end,function() return thrown end
    end
    local function throwsOver(s,seconds,thrown)
        local before=thrown()
        for _=1,seconds*20 do pcall(s.tick,s,.05) end
        return thrown()-before
    end

    local s=fresh()
    s:add(hostile,hostileGuid)
    s:plate("nameplate1",hostile,hostileGuid,"Horde",{restricted=true})
    local arm=throwing(s)
    s:tick(2.9)
    s.units.nameplate1.restricted=false
    arm(1)
    -- The plate retry at 3 s is the scan that throws once.
    local errors,during=0,nil
    for _=1,40 do
        if not pcall(s.tick,s,.05) then errors,during=errors+1,s.sounds() end
    end
    check(errors==1 and during==0,"the plate retry scan throws once and alerts nothing")
    check(s.sounds()==1,"the plate alerts after the wait, without a new event")
    for _=1,20 do s:tick(1) end
    check(s.sounds()==1,"that plate alerts once")

    -- A throw that never stops while idle is retried once, not on every poll.
    s=fresh()
    s:add(hostile,hostileGuid)
    s:add(ally,allyGuid)
    local thrown
    arm,thrown=throwing(s)
    for round,who in ipairs({{hostile,hostileGuid},{ally,allyGuid}}) do
        arm(true)
        check(not pcall(s.unit,s,"target",who[1],who[2],"Horde"),"round "..round..": the event scan throws")
        check(throwsOver(s,10,thrown)==1,"round "..round..": the retry throws once more, then the scanner goes quiet")
        arm(false)
        s:unit("target",nil)
        s:unit("target",who[1],who[2],"Horde")
        check(s.sounds()==round,"round "..round..": a later scan alerts once the throw stops")
        -- Let the banner close: a shown banner is polled, which is not idle.
        for _=1,30 do s:tick(1) end
    end
end

do
    -- Forever runs Lua 5.1 (60 upvalues per function); the Fengari runner would accept more.
    local s=fresh()
    local seen,worst={},0
    local function walk(fn)
        if seen[fn] then return end
        seen[fn]=true
        local n=0
        for i=1,255 do
            local name,value=debug.getupvalue(fn,i)
            if not name then break end
            if name~="_ENV" then
                n=n+1
                if type(value)=="function" and debug.getinfo(value,"S").what=="Lua" then walk(value) end
            end
        end
        worst=math.max(worst,n)
    end
    walk(s.observer.scripts.OnEvent)
    walk(s.B.sightingsBookChanged)
    print("largest sighting upvalue count "..worst)
    check(worst<=44,"sighting functions keep headroom under the Lua 5.1 upvalue limit")
end

print(("RESULT simulated Blacklist nameplate retry %d checks passed"):format(T.count()))
