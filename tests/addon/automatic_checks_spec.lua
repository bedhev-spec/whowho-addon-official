-- Automatic target, mouseover and nameplate settings: event ownership, rollback, ordering, reentrancy. Simulated; no client proof.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local AUTO={"PLAYER_TARGET_CHANGED","UPDATE_MOUSEOVER_UNIT","NAME_PLATE_UNIT_ADDED","NAME_PLATE_UNIT_REMOVED"}
local SIX={"automaticTargetEnabled","setAutomaticTarget","automaticMouseoverEnabled","setAutomaticMouseover","automaticNameplatesEnabled","setAutomaticNameplates"}

-- One logged timeline per world: client (un)registrations and the hooks the settings call, in call order.
local function world(opts)
    opts=opts or {}
    local p,s,e=H.fresh(root,{automaticTarget=false,automaticMouseover=false,automaticNameplates=false},nil,{region=3,time=100})
    e.C_NamePlate={GetNamePlateForUnit=function() end}
    e.C_Timer={NewTimer=function() return {Cancel=function() end} end}
    if opts.invite then e.C_PartyInfo.CanInvite=function() return true end end
    local w={p=p,s=s,e=e,log={},on={},fail={},changed={seed=true,cancel=true}}
    for _,frame in ipairs(s.nodes) do if frame.events.ADDON_LOADED then w.loader=frame end end
    s:event("ADDON_LOADED","WhoWho")
    local A=p.manual
    w.A=A
    local function note(name,...)
        w.log[#w.log+1]=name
        if w.on[name] then w.on[name](...) end
    end
    local register,unregister=w.loader.RegisterEvent,w.loader.UnregisterEvent
    w.loader.RegisterEvent=function(self,event)
        for _,name in ipairs(AUTO) do if name==event then w.log[#w.log+1]="R:"..event end end
        if w.fail[event] then return false end
        return register(self,event)
    end
    w.loader.UnregisterEvent=function(self,event)
        for _,name in ipairs(AUTO) do if name==event then w.log[#w.log+1]="U:"..event end end
        return unregister(self,event)
    end
    p.BlacklistBanner.sightingsNameplatesChanged=function(enabled) note("sightings "..tostring(enabled),enabled) end
    A.nameplateCheck.seed=function() note("seed"); return w.changed.seed end
    A.nameplateCheck.cancel=function() note("cancel"); return w.changed.cancel end
    A.targetCheck.cancelMouseover=function() note("cancelMouseover") end
    p.Shell.RefreshFriends=function() note("RefreshFriends") end
    return w
end
-- Registered automatic events, then the timeline since the last take.
local function registered(w)
    local t={}
    for _,event in ipairs(AUTO) do if w.loader.events[event] then t[#t+1]=event end end
    return table.concat(t,",")
end
local function take(w)
    local text=table.concat(w.log,";")
    w.log={}
    return text
end
local function state(w,name)
    local enabled,generation=w.A["automatic"..name.."Enabled"]()
    return tostring(enabled).."/"..tostring(generation)
end

-- The six functions appear when Bootstrap.lua loads, not when AutomaticChecks.lua does: readers test for them.
local before,after,moduleBefore={},{},nil
local realLoadfile=loadfile
loadfile=function(path,mode,env)
    local chunk=assert(realLoadfile(path,mode,env))
    if not path:match("Bootstrap%.lua$") then return chunk end
    return function(...)
        local _,E=debug.getupvalue(chunk,1)
        local P=E.WhowhoPreview
        moduleBefore=type(P.AutomaticChecks)
        for _,name in ipairs(SIX) do before[name]=type(P.manual[name]) end
        local result=chunk(...)
        for _,name in ipairs(SIX) do after[name]=type(P.manual[name]) end
        return result
    end
end
local w=world()
loadfile=realLoadfile
check(moduleBefore=="table","AutomaticChecks is loaded before Bootstrap runs")
for _,name in ipairs(SIX) do
    check(before[name]=="nil",name.." does not exist before Bootstrap.lua has run")
    check(after[name]=="function",name.." exists once Bootstrap.lua has run")
end

-- Enabling registers the setting's events; disabling unregisters them; the unregister comes before the hook.
check(registered(w)=="","fixture: no automatic event is registered at first")
check(w.A.setAutomaticTarget(true) and registered(w)=="PLAYER_TARGET_CHANGED" and take(w)=="R:PLAYER_TARGET_CHANGED","enabling Target registers its event")
check(w.A.setAutomaticTarget(false) and registered(w)=="" and take(w)=="U:PLAYER_TARGET_CHANGED","disabling Target unregisters it")
check(w.A.setAutomaticMouseover(true) and registered(w)=="UPDATE_MOUSEOVER_UNIT" and take(w)=="R:UPDATE_MOUSEOVER_UNIT","enabling Mouseover registers its event")
check(w.A.setAutomaticMouseover(false) and registered(w)=="" and take(w)=="U:UPDATE_MOUSEOVER_UNIT;cancelMouseover",
    "disabling Mouseover unregisters, then cancels the pending hover")

-- Nameplates: both events, then the sightings hook, then seed or cancel, then the Friends refresh only when it changed something.
do
    local seen
    w.on["sightings true"]=function() seen={db=w.p.db.automaticNameplates,state=state(w,"Nameplates"),events=registered(w)} end
    check(w.A.setAutomaticNameplates(true),"Nameplates enable succeeds")
    check(take(w)=="R:NAME_PLATE_UNIT_ADDED;R:NAME_PLATE_UNIT_REMOVED;sightings true;seed;RefreshFriends","enable order: events, sightings hook, seed, Friends refresh")
    check(seen.db==true and seen.state=="true/1" and seen.events=="NAME_PLATE_UNIT_ADDED,NAME_PLATE_UNIT_REMOVED",
        "the sightings hook sees the setting already stored and registered")
    w.on["sightings true"]=nil
    w.on["sightings false"]=function() seen={db=w.p.db.automaticNameplates,state=state(w,"Nameplates"),events=registered(w)} end
    check(w.A.setAutomaticNameplates(false),"Nameplates disable succeeds")
    check(take(w)=="U:NAME_PLATE_UNIT_ADDED;U:NAME_PLATE_UNIT_REMOVED;sightings false;cancel;RefreshFriends","disable order: events, sightings hook, cancel, Friends refresh")
    check(seen.db==false and seen.state=="false/2" and seen.events=="","on disable the hook sees the events already unregistered")
    w.on["sightings false"]=nil
    w.changed.seed=false; w.changed.cancel=nil
    check(w.A.setAutomaticNameplates(true) and take(w)=="R:NAME_PLATE_UNIT_ADDED;R:NAME_PLATE_UNIT_REMOVED;sightings true;seed","no Friends refresh when the seed changed nothing")
    check(w.A.setAutomaticNameplates(false) and take(w)=="U:NAME_PLATE_UNIT_ADDED;U:NAME_PLATE_UNIT_REMOVED;sightings false;cancel","nor when the cancel returned nil")
    w.changed.seed=true; w.changed.cancel=true
    -- The sightings hook is optional and looked up at call time.
    w.p.BlacklistBanner.sightingsNameplatesChanged=nil
    check(w.A.setAutomaticNameplates(true) and take(w)=="R:NAME_PLATE_UNIT_ADDED;R:NAME_PLATE_UNIT_REMOVED;seed;RefreshFriends","a missing sightings hook is skipped")
    check(w.A.setAutomaticNameplates(false),"fixture: Nameplates off again"); take(w)
end

-- Generation: one bump per effective change; a repeat is true without work.
do
    local target=world()
    check(state(target,"Target")=="false/0","generation starts at 0")
    check(target.A.setAutomaticTarget(true) and state(target,"Target")=="true/1","enable bumps once")
    take(target)
    check(target.A.setAutomaticTarget(true)==true and state(target,"Target")=="true/1" and take(target)=="","a repeat enable changes nothing and registers nothing")
    check(target.A.setAutomaticTarget(false) and state(target,"Target")=="false/2","disable bumps once")
    take(target)
    check(target.A.setAutomaticTarget(false)==true and state(target,"Target")=="false/2" and take(target)=="","a repeat disable changes nothing and unregisters nothing")
end

-- Events held by the invite listener are neither registered nor unregistered by the settings.
do
    local held=world({invite=true})
    check(registered(held)=="PLAYER_TARGET_CHANGED,UPDATE_MOUSEOVER_UNIT","fixture: the invite listener holds the Target and Mouseover events")
    check(held.A.setAutomaticTarget(true) and state(held,"Target")=="true/1" and held.p.db.automaticTarget==true and take(held)=="","Target on: nothing registered again")
    check(held.A.setAutomaticTarget(false) and held.p.db.automaticTarget==false and take(held)=="" and registered(held):find("PLAYER_TARGET_CHANGED",1,true),
        "Target off: the held event stays registered")
    check(held.A.setAutomaticMouseover(true) and take(held)=="","Mouseover on: nothing registered again")
    check(held.A.setAutomaticMouseover(false) and take(held)=="cancelMouseover" and registered(held):find("UPDATE_MOUSEOVER_UNIT",1,true),
        "Mouseover off: the held event stays registered and the hook still runs")
    check(held.A.setAutomaticNameplates(true) and take(held)=="R:NAME_PLATE_UNIT_ADDED;R:NAME_PLATE_UNIT_REMOVED;sightings true;seed;RefreshFriends",
        "events nobody holds register as usual")
end

-- A failed registration rolls everything back; the next attempt works.
do
    local f=world()
    f.fail.NAME_PLATE_UNIT_REMOVED=true
    check(f.A.setAutomaticNameplates(true)==false,"a failed second registration refuses the enable")
    check(take(f)=="R:NAME_PLATE_UNIT_ADDED;R:NAME_PLATE_UNIT_REMOVED;U:NAME_PLATE_UNIT_ADDED;U:NAME_PLATE_UNIT_REMOVED","the first event is unregistered again, no hook runs")
    check(registered(f)=="" and state(f,"Nameplates")=="false/0" and f.p.db.automaticNameplates==false,"the setting stays off with generation and stored value untouched")
    f.fail.NAME_PLATE_UNIT_REMOVED=nil
    check(f.A.setAutomaticNameplates(true) and state(f,"Nameplates")=="true/1" and f.p.db.automaticNameplates==true,"a retry after the failure succeeds")
    f.fail.PLAYER_TARGET_CHANGED=true
    check(f.A.setAutomaticTarget(true)==false and f.p.db.automaticTarget==false and state(f,"Target")=="false/0","a failed single registration leaves Target off and unstored")
    f.fail.PLAYER_TARGET_CHANGED=nil
    check(f.A.setAutomaticTarget(true),"Target retries cleanly")
end

-- An unavailable client API refuses the enable but never blocks a disable.
do
    local a=world()
    a.e.C_NamePlate={}
    check(a.A.setAutomaticNameplates(true)==false and take(a)=="" and state(a,"Nameplates")=="false/0" and a.p.db.automaticNameplates==false,
        "Nameplates unavailable: refused with nothing registered or stored")
    a.e.C_Timer={}
    check(a.A.setAutomaticMouseover(true)==false and take(a)=="" and state(a,"Mouseover")=="false/0" and a.p.db.automaticMouseover==false,
        "Mouseover unavailable: refused with nothing registered or stored")
    a.e.C_NamePlate={GetNamePlateForUnit=function() end}
    check(a.A.setAutomaticNameplates(true),"fixture: Nameplates on while available"); take(a)
    a.e.C_NamePlate={}
    check(a.A.setAutomaticNameplates(false) and registered(a)=="","a disable works after the API disappeared")
    -- Availability is the function captured when Bootstrap loaded, not a later replacement.
    a.A.nameplateCheck.available=function() return false end
    a.A.targetCheck.mouseoverAvailable=function() return false end
    a.e.C_NamePlate={GetNamePlateForUnit=function() end}
    a.e.C_Timer={NewTimer=function() end}
    check(a.A.setAutomaticNameplates(true) and a.A.setAutomaticMouseover(true),"replacing the availability checks after load changes nothing")
end

-- A set made while its own hook runs is refused; other settings are not blocked.
do
    local r=world()
    local inner
    r.on["sightings true"]=function()
        inner={off=r.A.setAutomaticNameplates(false),on=r.A.setAutomaticNameplates(true),other=r.A.setAutomaticTarget(true)}
    end
    check(r.A.setAutomaticNameplates(true) and inner.off==false and inner.on==false,"a set from inside the hook is refused")
    check(inner.other==true and state(r,"Target")=="true/1","another setting can change from inside the hook")
    check(state(r,"Nameplates")=="true/1","the refused sets left the setting alone")
    r.on["sightings true"]=nil
    take(r)
    check(r.A.setAutomaticNameplates(false) and state(r,"Nameplates")=="false/2","the setting is usable again after the hook returns")
end

-- Without a store nothing can change.
do
    local n=world()
    local store=n.A.store
    n.A.store=nil
    check(not n.A.setAutomaticTarget(true) and not n.A.setAutomaticMouseover(true) and not n.A.setAutomaticNameplates(true),"no store: every enable is refused")
    check(take(n)=="" and registered(n)=="" and n.p.db.automaticTarget==false and n.p.db.automaticNameplates==false,"no store: nothing registered or stored")
    n.A.store=store
    check(n.A.setAutomaticTarget(true),"the store back: the enable works")
end

-- A sightings hook runs behind a signal: its error is reported (once, as raised), not raised, so the setter finishes its work.
-- A step the setter calls itself (seed, cancel) that fails reaches the caller and skips what follows it; the change stays and
-- the setting is released: it can be turned off and on again. A set made while the failing step runs is still refused.
do
    local x=world()
    local reports={}
    x.s.errorHandler=function(err) reports[#reports+1]=err end
    x.on["sightings true"]=function() error("hook-sightings",0) end
    local ok,res,err=pcall(x.A.setAutomaticNameplates,true)
    check(ok and res==true,"a sightings hook error does not reach the caller")
    check(#reports==1 and reports[1]=="hook-sightings","a sightings hook error is reported once, unchanged")
    check(take(x)=="R:NAME_PLATE_UNIT_ADDED;R:NAME_PLATE_UNIT_REMOVED;sightings true;seed;RefreshFriends","the seed and the Friends refresh still run")
    check(state(x,"Nameplates")=="true/1" and x.p.db.automaticNameplates==true and registered(x)=="NAME_PLATE_UNIT_ADDED,NAME_PLATE_UNIT_REMOVED",
        "the setting is enabled and stored")
    x.on["sightings true"]=nil
    check(x.A.setAutomaticNameplates(false) and state(x,"Nameplates")=="false/2" and x.p.db.automaticNameplates==false and registered(x)=="",
        "the setting can be turned off after the error")
    check(take(x)=="U:NAME_PLATE_UNIT_ADDED;U:NAME_PLATE_UNIT_REMOVED;sightings false;cancel;RefreshFriends","the disable runs the full order")
    check(x.A.setAutomaticNameplates(true) and state(x,"Nameplates")=="true/3" and registered(x)=="NAME_PLATE_UNIT_ADDED,NAME_PLATE_UNIT_REMOVED",
        "and turned on again")
    check(x.A.setAutomaticTarget(true) and state(x,"Target")=="true/1","other settings still work")

    local y=world()
    y.on["seed"]=function() error("seed-down",0) end
    ok,err=pcall(y.A.setAutomaticNameplates,true)
    check(ok==false and err=="seed-down" and take(y)=="R:NAME_PLATE_UNIT_ADDED;R:NAME_PLATE_UNIT_REMOVED;sightings true;seed",
        "a seed error skips the Friends refresh")
    y.on["seed"]=nil
    check(y.A.setAutomaticNameplates(false) and state(y,"Nameplates")=="false/2","a seed error leaves the setting usable")

    -- The guard holds while the failing hook runs, and releases once it has failed.
    local z=world()
    local inner
    z.on["seed"]=function()
        inner={off=z.A.setAutomaticNameplates(false),on=z.A.setAutomaticNameplates(true)}
        error("seed-down",0)
    end
    ok,err=pcall(z.A.setAutomaticNameplates,true)
    check(ok==false and err=="seed-down" and inner.off==false and inner.on==false,"a set inside a failing hook is refused")
    check(state(z,"Nameplates")=="true/1","the refused sets left the setting alone")
    z.on["seed"]=nil
    check(z.A.setAutomaticNameplates(false) and state(z,"Nameplates")=="false/2","the setting is released after the failing hook")

    -- Disable-side hooks: a failing cancel or cancelMouseover leaves the setting off, stored and usable.
    local c=world()
    check(c.A.setAutomaticNameplates(true),"fixture: Nameplates on"); take(c)
    c.on["cancel"]=function() error("cancel-down",0) end
    ok,err=pcall(c.A.setAutomaticNameplates,false)
    check(ok==false and err=="cancel-down" and state(c,"Nameplates")=="false/2" and c.p.db.automaticNameplates==false and registered(c)=="",
        "a cancel error leaves Nameplates off, stored and unregistered")
    c.on["cancel"]=nil
    check(c.A.setAutomaticNameplates(true) and state(c,"Nameplates")=="true/3","Nameplates can be turned on again after a cancel error")

    local m=world()
    check(m.A.setAutomaticMouseover(true),"fixture: Mouseover on"); take(m)
    m.on["cancelMouseover"]=function() error("hover-down",0) end
    ok,err=pcall(m.A.setAutomaticMouseover,false)
    check(ok==false and err=="hover-down" and state(m,"Mouseover")=="false/2" and m.p.db.automaticMouseover==false and registered(m)=="",
        "a cancelMouseover error leaves Mouseover off, stored and unregistered")
    m.on["cancelMouseover"]=nil
    check(m.A.setAutomaticMouseover(true) and state(m,"Mouseover")=="true/3","Mouseover can be turned on again after a cancelMouseover error")
end

print(("RESULT automatic checks %d checks passed"):format(count))
