-- Simulated: a throw in a hot client event (target, mouseover, nameplate) backs off instead of repeating on every event.
-- An hour of failures runs the branch at the back-off pace, and the session budget lets at most 3 errors of one text out.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local HOUR,CAP=3600,30

-- One login with the invite events registered (so target and mouseover events invalidate an invite) and the nameplate API.
local function world()
    local config={region=3,time=100}
    local p,s,e=H.fresh(root,nil,nil,config)
    e.C_PartyInfo.CanInvite=function() return true end
    e.C_Timer={NewTimer=function() return {Cancel=function() end} end}
    e.C_NamePlate={GetNamePlateForUnit=function() end,GetNamePlates=function() return {} end}
    local w={p=p,s=s,e=e,config=config,errors=0,armed=false,ran=0,thrown=0,flushes=0}
    s:event("ADDON_LOADED","WhoWho")
    p.manual.flushOnline=function() w.flushes=w.flushes+1 end
    -- Every client event runs through here; a raised error is counted, as the client would.
    function w.fire(event,...)
        if not pcall(s.event,s,event,...) then w.errors=w.errors+1; return false end
        return true
    end
    -- The invite revision moves once per invalidate, so it counts the invalidations.
    function w.revision() return p.manual.invite.context().revision end
    -- An hour of one event a second.
    function w.hour(event,...)
        for _=1,HOUR do
            w.config.time=w.config.time+1
            w.fire(event,...)
        end
    end
    -- Replaces a function of the namespace: it throws while armed and counts the calls that go through.
    function w.thrower(owner,name)
        local real=owner[name]
        owner[name]=function(...)
            if w.armed then w.thrown=w.thrown+1; error(name.." throw",0) end
            w.ran=w.ran+1
            return real(...)
        end
    end
    return w
end

local cases={
    {"target","PLAYER_TARGET_CHANGED",function(w) w.thrower(w.p.manual.targetCheck,"onTargetChanged") end,nil},
    {"mouseover","UPDATE_MOUSEOVER_UNIT",function(w) w.thrower(w.p.manual.targetCheck,"onMouseoverChanged") end,nil},
    {"nameplate","NAME_PLATE_UNIT_ADDED",function(w) w.thrower(w.p.manual.nameplateCheck,"onEvent") end,"nameplate1"},
}
for _,case in ipairs(cases) do
    local label,event,setup,unit=case[1],case[2],case[3],case[4]
    local w=world()
    setup(w)
    check(w.fire(event,unit) and w.ran==1,label..": fixture: the event reaches the branch")
    w.armed=true
    local before=w.revision()
    w.hour(event,unit)
    check(w.thrown>=100 and w.thrown<=150,label..": an hour of events with a throwing branch runs it "..w.thrown.." times")
    check(w.errors<=3,label..": and raises "..w.errors.." errors to the client, within the session budget")
    if label~="nameplate" then
        check(w.revision()-before==HOUR,label..": every event, skipped or not, still invalidates a pending invite")
    end
    -- The loader is never held: the logout flush and the world events still run during the wait.
    local errors=w.errors
    w.config.time=w.config.time+1
    w.fire(event,unit); w.fire(event,unit)
    local flushes=w.flushes
    check(w.fire("PLAYER_LOGOUT") and w.flushes==flushes+1,label..": the logout flush is not skipped during the wait")
    w.armed=false
    local ran=w.ran
    for _=1,2*CAP do
        w.config.time=w.config.time+1
        w.fire(event,unit)
        if w.ran>ran then break end
    end
    check(w.ran>ran,label..": the branch runs again within the cap once the throw stops")
    local settled=w.errors
    for _=1,10 do w.config.time=w.config.time+1; w.fire(event,unit) end
    check(w.errors==settled and w.ran>=ran+10,label..": and raises nothing more")
end

-- A throw only in one kind of event is not reset by the other kind that succeeds: added and removed plates alternate.
do
    local w=world()
    local check_=w.p.manual.nameplateCheck
    local real=check_.onEvent
    local removedRuns=0
    check_.onEvent=function(event,...)
        if w.armed and event=="NAME_PLATE_UNIT_ADDED" then w.thrown=w.thrown+1; error("added throw",0) end
        if event=="NAME_PLATE_UNIT_REMOVED" then removedRuns=removedRuns+1 end
        return real(event,...)
    end
    w.armed=true
    for _=1,HOUR/2 do
        w.config.time=w.config.time+1; w.fire("NAME_PLATE_UNIT_ADDED","nameplate1")
        w.config.time=w.config.time+1; w.fire("NAME_PLATE_UNIT_REMOVED","nameplate1")
    end
    check(w.thrown>=100 and w.thrown<=150 and w.errors<=3,"nameplates added and removed in turn: a throw only on added plates runs the branch "..w.thrown.." times in an hour, "..w.errors.." errors out")
    check(removedRuns==HOUR/2,"the wait of the failing added plates never holds the removed ones")
end

print(("RESULT loader event back-off %d checks passed"):format(count))
