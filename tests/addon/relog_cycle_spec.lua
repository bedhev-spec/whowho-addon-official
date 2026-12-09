-- Simulated: drives P.RelogCycle with recording ports and a scripted attempt; no client capability is established.
-- The full boot flow (login, reload, readiness, guildless) is covered by relog_refresh_spec.lua.
local root=arg[1] or "."; local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local PROVIDERS={"CLUB_MEMBERS_UPDATED","INITIAL_CLUBS_LOADED","RECENT_ALLIES_CACHE_UPDATE","RECENT_ALLIES_DATA_READY"}
local function join(list)
    local copy={}
    for i,v in ipairs(list) do copy[i]=v end
    table.sort(copy)
    return table.concat(copy,",")
end
local function with(...)
    local list={}
    for _,v in ipairs(PROVIDERS) do list[#list+1]=v end
    for _,v in ipairs({...}) do list[#list+1]=v end
    return join(list)
end
local function keys(set)
    local list={}
    for key in pairs(set) do list[#list+1]=key end
    return join(list)
end
-- Only the first-run achievement banner may use timers.
local function bannerTimers(old)
    return setmetatable({NewTimer=function(delay)
        if delay~=8 and delay~=.5 and delay~=30 and delay~=120 and delay~=10 then error("unexpected timer "..tostring(delay)) end
        return {Cancel=function() end}
    end}, getmetatable(old))
end

-- A booted addon with the relog setting off, then P.RelogCycle re-installed on recording ports.
local function scenario(who)
    local p,s,e=H.fresh(root,{relogRefresh=false},nil,{region=3,time=100})
    e.C_Timer=bannerTimers(e.C_Timer)
    s:event("ADDON_LOADED","WhoWho")
    local t={A=p.manual,p=p,e=e,s=s,log={},on={},attempts={},order={},who=who,regs=0,inGuild=true,club=5}
    e.IsInGuild=function() return t.inGuild end
    e.C_Club={GetGuildClubId=function() return t.club end}
    p.RelogCycle.install({
        register=function(event)
            t.regs=t.regs+1
            t.log[#t.log+1]="+"..event
            if t.refuse and t.refuse[event] then return false end
            t.on[event]=true
            if t.onRegister then t.onRegister(t.regs) end
            return true
        end,
        unregister=function(event) t.log[#t.log+1]="-"..event; t.on[event]=nil end,
        whoEnteringWorld=function() return t.who end,
    })
    t.script=function() return false,false end
    p.manual.relogRefresh.attempt=function(source,own)
        t.attempts[#t.attempts+1]=source
        return t.script(#t.attempts,source,own)
    end
    p.manual.refresh=function() t.order[#t.order+1]="refresh" end
    p.Shell.RefreshFriends=function() t.order[#t.order+1]="friends" end
    function t.start(enabled) p.RelogCycle.start(enabled) end
    function t.event(...) p.RelogCycle.onEvent(...) end
    function t.login() p.RelogCycle.onEvent("PLAYER_ENTERING_WORLD",true,false) end
    -- Sorted entries of one kind ("+" registered, "-" unregistered) logged after a mark.
    function t.since(mark,kind)
        local list={}
        for i=mark+1,#t.log do if t.log[i]:sub(1,1)==kind then list[#list+1]=t.log[i]:sub(2) end end
        return join(list)
    end
    return t
end

-- handles is true for the four provider events and nothing else.
do
    local t=scenario(true)
    for _,event in ipairs(PROVIDERS) do check(t.p.RelogCycle.handles(event)==true,event.." is a provider event") end
    for _,event in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_REGEN_ENABLED","ADDON_LOADED","PLAYER_LOGOUT","NAME_PLATE_UNIT_ADDED",""}) do
        check(t.p.RelogCycle.handles(event)==false,event.." is not a provider event")
    end
end

-- start: a refused setting registers nothing and starts no run.
do
    local t=scenario(false)
    local calls=0
    t.p.manual.setRelogRefresh=function() calls=calls+1; return false end
    t.start(true)
    check(calls==1 and #t.log==0,"a refused setting registers nothing")
    t.login(); t.event("CLUB_MEMBERS_UPDATED",5)
    check(#t.attempts==0 and #t.log==0,"a refused setting starts no run")
end
-- start: a disabled saved setting never asks the setting to turn on.
do
    local t=scenario(false)
    local calls=0
    local real=t.p.manual.setRelogRefresh
    t.p.manual.setRelogRefresh=function(value) calls=calls+1; return real(value) end
    t.start(false)
    t.login()
    check(calls==0 and #t.log==0 and #t.attempts==0 and not t.A.relogRefreshEnabled(),"a disabled setting starts nothing")
end
-- start: without Who, the run listens for PLAYER_ENTERING_WORLD and gives it up once the login starts.
do
    local t=scenario(false)
    t.start(true)
    check(#t.log==1 and t.log[1]=="+PLAYER_ENTERING_WORLD" and t.A.relogRefreshEnabled(),"start registers PLAYER_ENTERING_WORLD once")
    local mark=#t.log
    t.login()
    check(t.since(mark,"-")=="PLAYER_ENTERING_WORLD","the login releases PLAYER_ENTERING_WORLD")
    check(t.since(mark,"+")==with("PLAYER_REGEN_ENABLED") and keys(t.on)==with("PLAYER_REGEN_ENABLED"),"the login registers the provider events and combat end")
end
-- start: no PLAYER_ENTERING_WORLD, no run.
do
    local t=scenario(false)
    t.refuse={PLAYER_ENTERING_WORLD=true}
    t.start(true)
    check(#t.log==1,"the refused registration is the only call")
    t.login(); t.event("CLUB_MEMBERS_UPDATED",5)
    check(#t.log==1 and #t.attempts==0,"a refused PLAYER_ENTERING_WORLD starts no run")
end
-- start and stop: when Who holds PLAYER_ENTERING_WORLD it is neither registered nor released.
do
    local t=scenario(true)
    t.start(true)
    check(#t.log==0 and t.A.relogRefreshEnabled(),"Who holding the event needs no registration")
    t.script=function() return true,false end
    t.login()
    check(#t.attempts==2 and keys(t.on)=="","finished providers stop the run and release their events")
    for _,entry in ipairs(t.log) do check(entry~="-PLAYER_ENTERING_WORLD","a Who-held event is never released") end
end
-- The Who port is read at each use, never copied at install.
do
    local t=scenario(false)
    t.start(true); t.who=true
    local mark=#t.log
    t.login()
    check(t.since(mark,"-")=="","a later Who hold keeps PLAYER_ENTERING_WORLD at the login")
end
do
    local t=scenario(true)
    t.start(true); t.who=false
    local mark=#t.log
    t.login()
    check(t.since(mark,"-")=="PLAYER_ENTERING_WORLD","a later Who release frees PLAYER_ENTERING_WORLD at the login")
end
do
    local t=scenario(false)
    t.start(true); t.who=true
    local mark=#t.log
    t.A.setRelogRefresh(false)
    check(t.since(mark,"-")==with("PLAYER_REGEN_ENABLED"),"a later Who hold keeps PLAYER_ENTERING_WORLD at the stop")
end
do
    local t=scenario(true)
    t.start(true); t.who=false
    local mark=#t.log
    t.A.setRelogRefresh(false)
    check(t.since(mark,"-")==with("PLAYER_REGEN_ENABLED","PLAYER_ENTERING_WORLD"),"a later Who release frees PLAYER_ENTERING_WORLD at the stop")
end

-- Turning the setting off mid-run releases exactly the run's events; late provider events do nothing.
for _,who in ipairs({false,true}) do
    local t=scenario(who)
    t.start(true); t.login()
    check(keys(t.on)==with("PLAYER_REGEN_ENABLED"),"the run is listening")
    local mark=#t.log
    check(t.A.setRelogRefresh(false)==true and t.p.db.relogRefresh==false and not t.A.relogRefreshEnabled(),"the setting is saved off")
    local expected=who and with("PLAYER_REGEN_ENABLED") or with("PLAYER_REGEN_ENABLED","PLAYER_ENTERING_WORLD")
    check(t.since(mark,"-")==expected and t.since(mark,"+")=="" and keys(t.on)=="","stop releases exactly its events")
    local stopped=#t.log
    for _,event in ipairs(PROVIDERS) do t.event(event,5) end
    t.event("PLAYER_REGEN_ENABLED"); t.login()
    check(#t.attempts==2 and #t.log==stopped,"late events after the stop do nothing")
    t.A.setRelogRefresh(false)
    check(#t.log==stopped,"a second stop releases nothing")
end
-- With no run, events do nothing.
do
    local t=scenario(true)
    t.login(); t.event("CLUB_MEMBERS_UPDATED",5); t.event("PLAYER_REGEN_ENABLED")
    check(#t.attempts==0 and #t.log==0,"no run, no work")
end
-- Before the login starts the run, provider events and combat end do not scan; a zone change does not start it.
do
    local t=scenario(true)
    t.start(true)
    t.event("CLUB_MEMBERS_UPDATED",5); t.event("PLAYER_REGEN_ENABLED"); t.event("INITIAL_CLUBS_LOADED")
    t.event("PLAYER_ENTERING_WORLD",false,false)
    check(#t.attempts==0 and #t.log==0,"an unstarted run waits for the login")
    t.login()
    check(#t.attempts==2,"the login then scans both sources")
end

-- A provider finishing in a nested event is scanned once; the wake rescan covers the other source.
do
    local t=scenario(true)
    t.start(true)
    t.script=function(n)
        if n==1 then t.event("RECENT_ALLIES_CACHE_UPDATE") end
        return n>1,false
    end
    t.login()
    check(table.concat(t.attempts,",")=="Guild,Recent Allies,Guild","a nested wake rescans once and never a finished source")
    check(keys(t.on)=="","every source finished: the run stopped")
end
-- The wake rescan is bounded to one extra pass.
do
    local t=scenario(true)
    t.start(true)
    t.script=function(n,source)
        if source=="Guild" and n<=9 then t.event("CLUB_MEMBERS_UPDATED",5) end
        return false,false
    end
    t.login()
    check(table.concat(t.attempts,",")=="Guild,Recent Allies,Guild,Recent Allies","two passes at most")
    check(keys(t.on)==with("PLAYER_REGEN_ENABLED"),"the unfinished run keeps listening")
end
-- A nested event for the same source makes the in-flight attempt stale.
do
    local t=scenario(true)
    t.start(true)
    local before,after
    t.script=function(n,_,own)
        if n==1 then before=own(); t.event("CLUB_MEMBERS_UPDATED",5); after=own() end
        return false,false
    end
    t.login()
    check(before==true and after==false,"a nested event of the same source retires the ownership")
end
-- An event for the other source leaves the in-flight attempt owned.
do
    local t=scenario(true)
    t.start(true)
    local before,after
    t.script=function(n,source,own)
        if n==2 and source=="Recent Allies" then before=own(); t.event("CLUB_MEMBERS_UPDATED",5); after=own() end
        return false,false
    end
    t.login()
    check(before==true and after==true,"a nested event of the other source keeps the ownership")
end
-- A second login or reload event after the run started does nothing.
do
    local t=scenario(true)
    t.start(true); t.login()
    local attempts,logged=#t.attempts,#t.log
    t.login(); t.event("PLAYER_ENTERING_WORLD",false,true)
    check(attempts==2 and #t.attempts==attempts and #t.log==logged,"a repeated login event neither scans nor registers again")
end
-- Without the address book the setting is refused: nothing is saved and a running cycle is not stopped.
do
    local t=scenario(true)
    t.start(true); t.login()
    t.A.store=nil
    local mark=#t.log
    check(t.A.setRelogRefresh(false)==false and t.p.db.relogRefresh==true,"no store: turning the setting off is refused and not saved")
    check(#t.log==mark and keys(t.on)==with("PLAYER_REGEN_ENABLED"),"no store: the running cycle keeps its events")
    t.p.db.relogRefresh=false
    check(t.A.setRelogRefresh(true)==false and t.p.db.relogRefresh==false,"no store: turning the setting on is refused and not saved")
end

-- A run replaced while an attempt is in flight is left alone, and the new run is untouched by the old one.
do
    local t=scenario(true)
    t.start(true)
    local before,after
    t.script=function(n,_,own)
        if n==1 then
            before=own()
            t.A.setRelogRefresh(false); t.start(true); t.login()
            after=own()
            return true,true
        end
        return false,false
    end
    t.login()
    check(before==true and after==false,"a replaced run loses ownership")
    check(table.concat(t.attempts,",")=="Guild,Guild,Recent Allies","the old run stops scanning; only the new run scans the rest")
    check(keys(t.on)==with("PLAYER_REGEN_ENABLED"),"the old run does not release the new run's events")
    check(table.concat(t.order,",")=="refresh,friends","the old attempt's applied result is still shown once")
end
-- An old run whose sources all finished does not stop the run that replaced it.
do
    local t=scenario(true)
    t.start(true)
    t.script=function(n)
        if n==1 then t.event("CLUB_MEMBERS_UPDATED",5); return false,false end
        if n==2 then return true,false end
        if n==3 then
            t.inGuild=false; t.club=nil
            t.event("INITIAL_CLUBS_LOADED")
            t.A.setRelogRefresh(false); t.start(true)
        end
        return false,false
    end
    t.login()
    check(#t.attempts==3,"three attempts on the old run")
    t.login()
    check(#t.attempts==5 and keys(t.on)==with("PLAYER_REGEN_ENABLED"),"the replacement run still starts")
end
-- A stop while the login registers events stops the registration at once.
for _,case in ipairs({{stopAt=1,registered=1},{stopAt=4,registered=4},{stopAt=5,registered=5}}) do
    local t=scenario(true)
    t.start(true)
    t.regs=0
    t.onRegister=function(n) if n==case.stopAt then t.A.setRelogRefresh(false) end end
    local mark=#t.log
    t.login()
    local registered=0
    for i=mark+1,#t.log do if t.log[i]:sub(1,1)=="+" then registered=registered+1 end end
    check(registered==case.registered,"registration stops after the stop at call "..case.stopAt)
    check(keys(t.on)=="" and #t.attempts==0,"the stopped login leaves nothing registered or scanned at call "..case.stopAt)
end
-- A stop while the guildless check reads the club ends that event; the replacement run keeps its events.
do
    local t=scenario(true)
    t.start(true); t.login()
    t.inGuild=false
    t.e.C_Club.GetGuildClubId=function()
        t.A.setRelogRefresh(false); t.start(true); t.login()
        return nil
    end
    t.event("INITIAL_CLUBS_LOADED")
    check(#t.attempts==4 and keys(t.on)==with("PLAYER_REGEN_ENABLED"),"the old guildless check leaves the new run alone")
end

-- The Friends list refreshes once after a scan that applied something, and not otherwise.
do
    local t=scenario(true)
    t.start(true)
    t.script=function() return true,true end
    t.login()
    check(table.concat(t.order,",")=="refresh,friends","two applied sources refresh once, roster first")
end
do
    local t=scenario(true)
    t.start(true)
    t.script=function() return true,false end
    t.login()
    check(#t.order==0,"nothing applied refreshes nothing")
end
do
    local t=scenario(true)
    t.start(true)
    t.script=function(_,source) return false,source=="Recent Allies" end
    t.login()
    check(table.concat(t.order,",")=="refresh,friends" and keys(t.on)==with("PLAYER_REGEN_ENABLED"),"an applied source that is not done refreshes and keeps listening")
end
-- Rule change (R6): a failing attempt is reported and its source stays pending (it used to finish silently); it applies nothing.
do
    local t=scenario(true)
    local reports={}
    t.s.errorHandler=function(err) reports[#reports+1]=err end
    t.start(true)
    t.script=function(_,source) if source=="Guild" then error("boom",0) end return false,false end
    t.login()
    check(#t.order==0 and #t.attempts==2,"a failed attempt applies nothing")
    check(#reports==1 and reports[1]=="boom","a failed attempt is reported once")
    check(keys(t.on)==with("PLAYER_REGEN_ENABLED"),"a failed Guild attempt keeps its events: the source stays pending")
end
-- An attempt failing with an empty error stays pending too (pcall returns no message then) and is still reported.
do
    local t=scenario(true)
    local reports=0
    t.s.errorHandler=function() reports=reports+1 end
    t.start(true)
    t.script=function(_,source) if source=="Guild" then error(nil) end return false,false end
    t.login()
    check(#t.order==0 and reports==1 and keys(t.on)==with("PLAYER_REGEN_ENABLED"),"an empty error is reported and the source stays pending")
end

print(("RESULT relog cycle %d checks passed"):format(count))
