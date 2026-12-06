-- Simulated: an error inside work that guards a busy flag is released, then reported; it is never swallowed.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

-- Unit world with timers, one saved Friend and the error handler counted.
local function world(prefs)
    local w={clock=100,units={},timers={},reports={},armed=false,calls=0}
    local p,s,e=H.fresh(root,prefs or {automaticTarget=false,automaticMouseover=false},nil,{region=3,time=100})
    w.p,w.s,w.e=p,s,e
    e.C_Timer={NewTimer=function(_,fn) local t={fn=fn}; function t:Cancel() end; w.timers[#w.timers+1]=t; return t end}
    e.issecrettable=function() return false end
    e.InCombatLockdown=function() return false end
    e.C_Secrets={ShouldUnitIdentityBeSecret=function() return false end}
    e.GetTime=function() return w.clock end
    e.C_NamePlate={GetNamePlateForUnit=function() end,GetNamePlates=function() return {} end}
    e.UnitExists=function(unit) return w.units[unit]~=nil end
    e.UnitIsPlayer=function() return true end
    e.GetUnitName=function(unit) return w.units[unit].name end
    e.UnitGUID=function(unit) return w.units[unit].guid end
    e.UnitClass=function() return "Mage","MAGE" end
    e.UnitLevel=function() return 42 end
    e.date=function() return "2026-11-18 12:30" end
    e.UnitIsConnected=function() return true end
    s:event("ADDON_LOADED","WhoWho")
    p.manual.friendGroup.recheck=function() end
    w.friend=assert(p.manual.store.add({fullName="Ari North",region=3,identityState="resolved",membership="friend",note=""},100))
    p.manual.refresh()
    s.errorHandler=function(err) w.reports[#w.reports+1]=tostring(err) end
    -- Fires an event as the client would: a raised error is counted.
    function w.fire(event,...)
        if not pcall(s.event,s,event,...) then w.raised=(w.raised or 0)+1; return false end
        return true
    end
    -- Wraps a namespace function: from the nth call while armed it throws.
    function w.throwAfter(owner,name,n)
        local real=owner[name]
        local calls=0
        owner[name]=function(...)
            calls=calls+1
            if w.armed and calls>=n then error(name.." down",0) end
            return real(...)
        end
    end
    return w
end

-- Target event: the throw reaches the loader guard (counted as raised), the flag is released, the next event works.
do
    local w=world()
    local A=w.p.manual
    assert(A.setAutomaticTarget(true))
    w.units.target={name="Ari North",guid="a"}
    w.armed=false
    local calls=0
    local real=A.automaticTargetEnabled
    A.automaticTargetEnabled=function() calls=calls+1; if w.armed and calls%2==0 then error("settings down",0) end return real() end
    w.armed=true
    check(not w.fire("PLAYER_TARGET_CHANGED") and w.raised==1,"target: a throw in the automatic read is raised to the loader guard")
    check(A.targetCheck.busy==false,"target: the busy flag is released after the throw")
    w.armed=false
    check(w.fire("PLAYER_TARGET_CHANGED") and A.targetCheck.observations[w.friend.id],"target: the next event still observes the Friend")
    -- Persistent fault: raised errors stay bounded.
    w.armed=true; w.raised=0
    for _=1,3600 do w.clock=w.clock+1; w.fire("PLAYER_TARGET_CHANGED") end
    check(w.raised>=20 and w.raised<=150,"target: an hour of throwing events raises "..w.raised.." errors, bounded by the back-off")
end

-- Mouseover timer: no loader guard above the callback, so one module guard raises with back-off.
do
    local w=world()
    local A=w.p.manual
    assert(A.setAutomaticMouseover(true))
    w.units.mouseover={name="Ari North",guid="a"}
    local real=A.automaticMouseoverEnabled
    local calls=0
    A.automaticMouseoverEnabled=function() calls=calls+1; if w.armed and calls%2==0 then error("hover down",0) end return real() end
    local function hover()
        w.s:event("UPDATE_MOUSEOVER_UNIT")
        local t=w.timers[#w.timers]
        w.clock=w.clock+.3
        return pcall(t.fn)
    end
    w.armed=true
    local ok,err=hover()
    check(not ok and tostring(err):find("hover down"),"mouseover: a throw in the hover work is raised from the timer callback")
    check(A.targetCheck.busy==false,"mouseover: the busy flag is released after the throw")
    local raised=0
    for _=1,3600 do w.clock=w.clock+1; if not hover() then raised=raised+1 end end
    check(raised>=20 and raised<=200,"mouseover: an hour of throwing hovers raises "..raised.." errors, bounded by the back-off")
    w.armed=false
    w.clock=w.clock+1000
    check(hover() and A.targetCheck.observations[w.friend.id],"mouseover: the next hover still observes the Friend")
end

-- Manual check button: the player message stays and the error is reported.
do
    local w=world()
    local A=w.p.manual
    w.units.target={name="Ari North",guid="a"}
    local real=A.store.get
    local calls=0
    A.store.get=function(...) calls=calls+1; if calls==1 then error("store down",0) end return real(...) end
    local message=A.targetCheck.check(w.friend)
    check(message=="Target check unavailable; try again.","button: the player message is kept")
    check(#w.reports==1 and w.reports[1]:find("store down"),"button: the error is reported")
    check(A.targetCheck.busy==false and A.targetCheck.check(w.friend)~="Target check already in progress.","button: the follow-up check runs")
end

-- Nameplate: the observer error is reported, never raised, so the Blacklist observer still runs.
do
    local w=world({automaticTarget=false,automaticMouseover=false})
    local A=w.p.manual
    local B=w.p.BlacklistBanner
    local alerts=0
    B.sightingsNameplateEvent=function() alerts=alerts+1 end
    w.armed=true
    w.throwAfter(A.targetCheck,"observeNameplate",1)
    check(w.fire("NAME_PLATE_UNIT_ADDED","nameplate1"),"nameplate: the throw is not raised to the loader")
    check(#w.reports==1 and w.reports[1]:find("observeNameplate down"),"nameplate: the observer error is reported")
    check(alerts==1,"nameplate: the Blacklist observer still runs after the throw")
    check(A.targetCheck.busy==false,"nameplate: the busy flag is released")
    for _=1,3600 do w.clock=w.clock+1; w.fire("NAME_PLATE_UNIT_ADDED","nameplate1") end
    check(#w.reports>=20 and #w.reports<=150,"nameplate: an hour of throwing plates reports "..#w.reports.." errors, bounded by the back-off")
    check(alerts>=3600,"nameplate: every plate event still reaches the Blacklist observer")
end

-- Friend invite button: message kept, error reported, next request runs.
do
    local w=world()
    local A=w.p.manual
    local issue=A.invite.issue
    A.invite.issue=function() error("issue down",0) end
    local sent,message=A.invite.request(w.friend)
    check(sent==nil and message=="The client could not request the invitation.","invite: the player message is kept")
    check(#w.reports==1 and w.reports[1]:find("issue down"),"invite: the error is reported")
    A.invite.issue=function() return "Invitation context changed. Try again." end
    local _,second=A.invite.request(w.friend)
    check(second=="Invitation context changed. Try again.","invite: the busy flag is released, the next request runs")
    A.invite.issue=issue
end

-- Roster refresh: the manual read rethrows (Batch run catches it and reports), and the busy flag is released.
do
    local w=world()
    local A=w.p.manual
    local ok,err=pcall(A.relogRefresh.manual,function() error("current down",0) end)
    check(not ok and err=="current down","roster: a throw in the manual read is rethrown")
    local again,second=pcall(A.relogRefresh.manual,function() return true end)
    check(again,"roster: the next manual read runs")
    -- Batch run keeps its message and reports.
    local realManual=A.relogRefresh.manual
    A.relogRefresh.manual=function() error("manual down",0) end
    w.e.InCombatLockdown=function() return false end
    A.batchRefresh.run()
    local _,_,text=A.batchRefresh.state()
    check(text=="Refresh interrupted. Try again.","batch: the player message is kept")
    check(#w.reports==1 and w.reports[1]:find("manual down"),"batch: the error is reported")
    A.relogRefresh.manual=realManual
end

print(("RESULT report swallowed errors %d checks passed"):format(count))
