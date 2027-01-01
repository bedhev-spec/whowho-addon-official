-- Shared rig for the save_reminder specs: one login driven by a virtual clock (the OnUpdate of the reminder clock frame).
return function(root)
local H=dofile(root.."/tests/addon/harness.lua")
local T={H=H,count=0}
function T.check(cond,msg)
    T.count=T.count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

-- o: prefs, combat, loggedIn (already in the world), reload (false = no ReloadUI), db, locale, env (hook run before the addon loads, with e and s),
-- timers (virtual C_Timer.NewTimer and a veteran achievement save, for the achievement banner), settled (that save has no award waiting).
function T.login(o)
    o=o or {}
    local prefs=o.prefs or {}
    if prefs.leaderboardNoticeSeen==nil then prefs.leaderboardNoticeSeen=true end
    -- config.time is the session clock (GetTime); specs move it to pass the back-off of a failing callback.
    local config={region=3,time=1000,db=o.db}
    local p,s,e=H.fresh(root,prefs,{484,800},config)
    -- An older save that has already seen the newest change log: no update banner.
    if prefs.changelogSeen==nil then prefs.changelogSeen=p.Changelog.entries[1].version end
    local rig={combat=o.combat==true,reloads=0,p=p,s=s,e=e,config=config}
    e.InCombatLockdown=function() return rig.combat end
    if o.reload~=false then e.ReloadUI=function() rig.reloads=rig.reloads+1 end end
    if o.loggedIn then e.IsLoggedIn=function() return true end end
    if o.locale then e.GetLocale=function() return o.locale end end
    local timers,now={},0
    if o.timers then
        e.C_Timer={NewTimer=function(delay,cb)
            local t={due=now+delay,cb=cb}
            function t:Cancel() self.cancelled=true end
            timers[#timers+1]=t
            return t
        end,After=function(delay,cb) timers[#timers+1]={due=now+delay,cb=cb} end}
        local earned={["whowho.new-chapter"]={at=1,announced=true}}
        if o.settled then earned["whowho.thanks"]={at=1,announced=true} end
        e.WhowhoAchievementDB={version=1,veteran=true,regions={[3]={earned=earned,keys={}}}}
    end
    if o.env then o.env(e,s) end
    s:event("ADDON_LOADED","WhoWho")
    function rig.clock() return e.WhowhoSaveReminderClock end
    -- Ticks the reminder clock in steps of up to half a second and runs the virtual timers due; a clock with no OnUpdate set ticks nothing.
    function rig.advance(dt)
        local left=dt
        while left>0 do
            local step=math.min(.5,left)
            left=left-step
            now=now+step
            while true do
                local nxt
                for _,t in ipairs(timers) do
                    if not t.cancelled and not t.fired and t.due<=now and (not nxt or t.due<nxt.due) then nxt=t end
                end
                if not nxt then break end
                nxt.fired=true; nxt.cb()
            end
            local f=rig.clock()
            local fn=f and f.scripts.OnUpdate
            if fn then fn(f,step) end
        end
    end
    -- Whether the clock is running (an OnUpdate is set).
    function rig.running() return rig.clock().scripts.OnUpdate~=nil end
    -- The achievement banner's title while it is on screen.
    function rig.title()
        local banner=e.WhowhoAchievementBanner
        return banner and banner:IsShown() and banner.title:GetText() or nil
    end
    function rig.card() return e.WhowhoSaveReminder end
    function rig.report(kind) p.Achievements.report({kind=kind,region=3}) end
    -- A world entry ends with the loading screen; the first one starts the 15 s achievement login grace.
    function rig.enter() s:event("PLAYER_ENTERING_WORLD"); s:event("LOADING_SCREEN_DISABLED") end
    function rig.leave() s:event("PLAYER_LEAVING_WORLD") end
    function rig.startCombat() rig.combat=true; s:event("PLAYER_REGEN_DISABLED") end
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
