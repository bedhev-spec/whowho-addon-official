-- Shared rig for the save_reminder specs: one login driven by a virtual clock (the OnUpdate of the reminder clock frame).
return function(root)
local H=dofile(root.."/tests/addon/harness.lua")
local T={H=H,count=0}
function T.check(cond,msg)
    T.count=T.count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

-- o: prefs, combat, loggedIn (already in the world), reload (false = no ReloadUI), db, env (hook run before the addon loads).
function T.login(o)
    o=o or {}
    local prefs=o.prefs or {}
    if prefs.newLookNoticeSeen==nil then prefs.newLookNoticeSeen=true end
    local p,s,e=H.fresh(root,prefs,{484,800},{region=3,time=1000,db=o.db})
    local rig={combat=o.combat==true,reloads=0,p=p,s=s,e=e}
    e.InCombatLockdown=function() return rig.combat end
    if o.reload~=false then e.ReloadUI=function() rig.reloads=rig.reloads+1 end end
    if o.loggedIn then e.IsLoggedIn=function() return true end end
    if o.env then o.env(e) end
    s:event("ADDON_LOADED","WhoWho")
    function rig.clock() return e.WhowhoSaveReminderClock end
    -- Ticks the reminder clock in steps of up to a second; a clock with no OnUpdate set ticks nothing.
    function rig.advance(dt)
        local left=dt
        while left>0 do
            local step=math.min(1,left)
            left=left-step
            local f=rig.clock()
            local fn=f and f.scripts.OnUpdate
            if fn then fn(f,step) end
        end
    end
    -- Whether the clock is running (an OnUpdate is set).
    function rig.running() return rig.clock().scripts.OnUpdate~=nil end
    function rig.enter() s:event("PLAYER_ENTERING_WORLD") end
    function rig.leave() s:event("PLAYER_LEAVING_WORLD") end
    function rig.endCombat() rig.combat=false; s:event("PLAYER_REGEN_ENABLED") end
    function rig.shown() return p.SaveReminder.shown() end
    -- A committed Friend add through the real save path (names are letters only).
    local names={"Ari","Bea","Cal","Dee","Eff","Fox","Gus","Hal"}
    local added=0
    function rig.change()
        added=added+1
        assert(p.manual.save(nil,"friend",names[added].." North","",nil))
    end
    return rig
end
return T
end
