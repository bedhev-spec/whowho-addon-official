-- Simulated: a throw in a repeating script or event handler (window and pane ticks, refresh button, save reminder,
-- Fellowship and invite events) backs off instead of repeating. An hour of failures runs the work at the back-off pace, and the session
-- budget lets at most 3 errors of one text out.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local R=dofile(root.."/tests/addon/save_reminder_support.lua")(root)
local check=T.check
local HOUR,CAP=3600,30

-- Runs `step` once a `dt` of session time for `seconds`; counts the calls that raise, as the client would.
local function run(w,seconds,dt,step)
    for _=1,seconds/dt do
        w.advance(dt)
        if not pcall(step,dt) then w.errors=w.errors+1 end
    end
end
-- A function of `owner` that throws while w.armed and counts the calls that go through.
local function thrower(w,owner,name)
    local real=owner[name]
    owner[name]=function(...)
        if w.armed then w.thrown=w.thrown+1; error(name.." throw",0) end
        w.ran=w.ran+1
        return real(...)
    end
    return real
end
local function world(advance)
    return {errors=0,ran=0,thrown=0,armed=false,advance=advance}
end
local function bounded(w,label)
    -- The work runs (and fails) at the back-off pace; the session budget lets at most 3 of those errors out.
    check(w.thrown>=100 and w.thrown<=150,label..": an hour of a persistent throw runs the failing work "..w.thrown.." times")
    check(w.errors<=3,label..": and raises "..w.errors.." errors to the client, within the session budget")
end
-- After the throw stops, the work comes back within the cap and raises nothing more.
local function recovers(w,label,step,dt,until_)
    w.armed=false
    local ran,errors,waited=w.ran,w.errors,0
    while not until_() and waited<2*CAP do run(w,dt,dt,step); waited=waited+dt end
    check(until_() and waited<=CAP+.5+dt,label..": the work comes back within the cap ("..string.format("%.2f",waited).." s)")
    run(w,10,dt,step)
    check(w.errors==errors and w.ran>ran,label..": and raises nothing more")
end

-- The window's aged-record refresh, once a second while the window is open.
do
    local p,s=T.fresh()
    p.Toggle()
    local win=p.Shell.window
    local w=world(s.advance)
    thrower(w,p.manual,"refreshSightingAge")
    local function step(dt) win.scripts.OnUpdate(win,dt) end
    run(w,10,1,step)
    check(w.ran==10 and w.errors==0,"window tick: fixture: the refresh runs once a second")
    w.armed=true
    run(w,HOUR,1,step)
    bounded(w,"window tick")
    local ran=w.ran
    recovers(w,"window tick",step,1,function() return w.ran>ran end)
end

-- The Encounters page repaints once a second while it is visible.
do
    local p,s=T.fresh()
    p.Toggle()
    p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    local w=world(s.advance)
    thrower(w,pane,"Refresh")
    local function step(dt) pane.scripts.OnUpdate(pane,dt) end
    run(w,10,1,step)
    check(w.ran==10 and w.errors==0,"encounters tick: fixture: the page repaints once a second")
    w.armed=true
    run(w,HOUR,1,step)
    bounded(w,"encounters tick")
    local ran=w.ran
    recovers(w,"encounters tick",step,1,function() return w.ran>ran end)
end

-- The refresh button ticks every 0.25 s while it cools down; a throw before it disarms leaves it armed.
do
    local p,s,e=T.fresh()
    p.Toggle()
    local S=p.Shell
    p.db.refreshReadyAt=e.GetServerTime()+30
    S.UpdateBatchRefresh()
    local button=S.refreshButton
    check(button:GetScript("OnUpdate")~=nil,"refresh button: fixture: the cooldown arms the tick")
    local w=world(s.advance)
    local real=thrower(w,S,"UpdateBatchRefresh")
    local function step(dt) local tick=button:GetScript("OnUpdate"); if tick then tick(button,dt) end end
    w.armed=true
    run(w,HOUR,.25,step)
    bounded(w,"refresh button")
    check(button:GetScript("OnUpdate")~=nil,"refresh button: the failing script stayed armed")
    recovers(w,"refresh button",step,.25,function() return button:GetScript("OnUpdate")==nil end)
    check(button:IsEnabled(),"refresh button: the cooldown ended and the button is ready")
    S.UpdateBatchRefresh=real
end

-- The save reminder clock: an attempt every 2 s while it is due and blocked.
do
    local r=R.login()
    r.enter()
    r.change()
    local w=world(function(dt) r.config.time=r.config.time+dt end)
    thrower(w,r.p.AchievementBanner,"active")
    local function step(dt) r.advance(dt) end
    w.armed=true
    run(w,45*60,.5,step)
    local before=w.errors
    run(w,HOUR,.5,step)
    w.errors=w.errors-before
    bounded(w,"save reminder")
    check(not r.shown(),"save reminder: fixture: the reminder is held while it throws")
    recovers(w,"save reminder",step,.5,function() return r.shown() end)
end

-- The Fellowship listener re-reads the group on every roster event.
do
    local p,s,e,A=T.fresh()
    local frame=A.friendGroup.frame
    local w=world(s.advance)
    thrower(w,A.unitReader,"groupRoster")
    local function step() frame.scripts.OnEvent(frame,"GROUP_ROSTER_UPDATE") end
    run(w,10,1,step)
    check(w.ran>=10 and w.errors==0,"fellowship: fixture: each roster event reads the group")
    w.armed=true
    run(w,HOUR,1,step)
    bounded(w,"fellowship")
    local ran=w.ran
    recovers(w,"fellowship",step,1,function() return w.ran>ran end)
    -- Name updates of other units are filtered before the guard: they cannot reset a failing roster event.
    w.armed=true
    w.errors,w.thrown=0,0
    for _=1,HOUR/2 do
        w.advance(1); if not pcall(frame.scripts.OnEvent,frame,"GROUP_ROSTER_UPDATE") then w.errors=w.errors+1 end
        w.advance(1); frame.scripts.OnEvent(frame,"UNIT_NAME_UPDATE","target")
    end
    bounded(w,"fellowship with name updates between")
    -- Two kinds of roster event, one failing: the failing kind backs off and the other is never held.
    w.errors,w.ran,w.armed=0,0,false
    local kind
    local reads=0
    local realRoster=A.unitReader.groupRoster
    A.unitReader.groupRoster=function(...)
        reads=reads+1
        if kind=="GROUP_ROSTER_UPDATE" then error("roster throw",0) end
        return realRoster(...)
    end
    local combat=0
    for _=1,HOUR/2 do
        w.advance(1); kind="GROUP_ROSTER_UPDATE"
        if not pcall(frame.scripts.OnEvent,frame,kind) then w.errors=w.errors+1 end
        w.advance(1); kind="PLAYER_REGEN_ENABLED"
        local before=reads
        frame.scripts.OnEvent(frame,kind)
        if reads>before then combat=combat+1 end
    end
    bounded(w,"fellowship with a second kind of event")
    check(combat==HOUR/2,"fellowship: the failing roster events never hold the combat-end ones")
end

-- The invite listener refreshes Friends on roster and combat events; a skipped event still invalidates its contexts.
do
    local config={region=3,time=100}
    local p,s,e=H.fresh(root,nil,nil,config)
    e.C_PartyInfo.CanInvite=function() return true end
    local w=world(function(dt) config.time=config.time+dt end)
    local kindNow
    p.Shell.RefreshFriends=function() w.ran=w.ran+1; if w.armed and kindNow~="PLAYER_REGEN_ENABLED" then w.thrown=w.thrown+1; error("refresh throw",0) end end
    s:event("ADDON_LOADED","WhoWho")
    local node
    for _,frame in ipairs(s.nodes) do
        if frame.events.GROUP_ROSTER_UPDATE and frame.events.PLAYER_REGEN_DISABLED and frame.scripts.OnEvent then node=frame end
    end
    assert(node,"the invite listener frame")
    local function step() node.scripts.OnEvent(node,"GROUP_ROSTER_UPDATE") end
    local function revision() return p.manual.invite.context().revision end
    run(w,10,1,step)
    check(w.ran==10 and w.errors==0,"invite events: fixture: each event refreshes Friends")
    w.armed=true
    local before=revision()
    run(w,HOUR,1,step)
    bounded(w,"invite events")
    check(revision()-before==HOUR,"invite events: every event, skipped or not, invalidates the invite contexts")
    local ran=w.ran
    recovers(w,"invite events",step,1,function() return w.ran>ran end)
    -- Two kinds of event, one failing: the failing kind backs off and the other still refreshes Friends.
    w.errors,w.thrown,w.armed=0,0,true
    local combat=0
    for _=1,HOUR/2 do
        w.advance(1); kindNow="GROUP_ROSTER_UPDATE"
        if not pcall(node.scripts.OnEvent,node,kindNow) then w.errors=w.errors+1 end
        w.advance(1); kindNow="PLAYER_REGEN_ENABLED"
        local before=w.ran
        node.scripts.OnEvent(node,kindNow)
        if w.ran>before then combat=combat+1 end
    end
    bounded(w,"invite events with a second kind of event")
    check(combat==HOUR/2,"invite events: the failing roster events never hold the combat-end ones")
end

print(("RESULT frame handler back-off %d checks passed"):format(T.count()))
