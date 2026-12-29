-- Achievement unlock banner: queue, timing, holds (world, combat, notice, Blacklist), sound, reload and stale timers.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local THANKS,BANNER,SOUND="whowho.thanks","whowho.test-banner","whowho.test-sound"
local HOLD=8

-- One login with a virtual clock. o: prefs, ach (saved achievements), combat, noTimer, soundError, noSound, locale,
-- loggedIn (already in the world), env (hook run on the environment before the addon loads).
local function login(o)
    o=o or {}
    -- Without prefs of its own a login has already answered the one-time window, which holds banners.
    o.prefs=o.prefs or {leaderboardNoticeSeen=true}
    local p,s,e=H.fresh(root,o.prefs,{484,800},{region=3,time=1000})
    -- An older save has already seen the newest change log: no update banner.
    if type(o.prefs)=="table" and next(o.prefs) and o.prefs.changelogSeen==nil then o.prefs.changelogSeen=p.Changelog.entries[1].version end
    local rig={now=0,timers={},sounds={},combat=o.combat==true,p=p,s=s,e=e}
    e.InCombatLockdown=function() return rig.combat end
    -- The virtual-clock timer API; r.e.C_Timer=r.timerApi brings timers back after a noTimer login.
    rig.timerApi={NewTimer=function(delay,cb)
        local t={due=rig.now+delay,cb=cb,delay=delay}
        function t:Cancel() self.cancelled=true end
        rig.timers[#rig.timers+1]=t
        return t
    end,After=function(delay,cb) rig.timers[#rig.timers+1]={due=rig.now+delay,cb=cb,delay=delay} end}
    -- noTimer: no NewTimer for the banners; the one-time window still has its next frame.
    e.C_Timer=o.noTimer and {After=rig.timerApi.After} or rig.timerApi
    if not o.noSound then
        e.C_Sound={PlaySoundWithOptions=function(options)
            rig.sounds[#rig.sounds+1]=options
            if o.soundError then error("sound failed") end
        end}
    end
    if o.locale then e.GetLocale=function() return o.locale end end
    if o.loggedIn then e.IsLoggedIn=function() return true end end
    if o.env then o.env(e,s) end
    -- Default save: a veteran who already saw A New Chapter, so Thanks is the first award.
    e.WhowhoAchievementDB=o.ach or {version=1,veteran=true,regions={[3]={earned={["whowho.new-chapter"]={at=1,announced=true}},keys={}}}}
    s:event("ADDON_LOADED","WhoWho")
    -- Runs timers due within dt, oldest first, at their own time.
    function rig.advance(dt)
        local target=rig.now+dt
        while true do
            local next
            for _,t in ipairs(rig.timers) do
                if not t.cancelled and not t.fired and t.due<=target and (not next or t.due<next.due) then next=t end
            end
            if not next then break end
            rig.now=next.due; next.fired=true; next.cb()
        end
        rig.now=target
    end
    function rig.live()
        local n=0
        for _,t in ipairs(rig.timers) do if not t.cancelled and not t.fired then n=n+1 end end
        return n
    end
    function rig.frame() return e.WhowhoAchievementBanner end
    function rig.title()
        local f=e.WhowhoAchievementBanner
        return f and f:IsShown() and f.title:GetText() or nil
    end
    -- The first entry is followed by the 15 s login grace, so a spec about anything else starts after it.
    -- World entry closes every special window; the one-time window comes on the next frame (rig.advance).
    function rig.pew() s:event("PLAYER_ENTERING_WORLD"); s:closeSpecialWindows() end
    function rig.enterRaw() rig.pew(); s:event("LOADING_SCREEN_DISABLED") end
    function rig.enter()
        local first=not rig.entered
        rig.entered=true
        rig.enterRaw()
        if first then rig.advance(15) end
    end
    function rig.report(kind) p.Achievements.report({kind=kind,region=3}) end
    function rig.announced(id)
        local row=e.WhowhoAchievementDB.regions[3].earned[id]
        return row and row.announced
    end
    return rig
end
local function seen(prefs) prefs=prefs or {}; prefs.leaderboardNoticeSeen=true; return prefs end
local function copy(value)
    if type(value)~="table" then return value end
    local out={}
    for k,v in pairs(value) do out[k]=copy(v) end
    return out
end

-- Loading screen: the first-run award waits, unannounced and silent, until the world is entered.
do
    local r=login()
    check(r.frame()==nil and #r.sounds==0 and r.announced(THANKS)==false,"nothing shows or plays before the world is entered")
    check(r.live()==0,"holding for the world starts no timer")
    r.enter()
    check(r.title()=="Thanks for Sticking Around","the first-run award shows once the world is entered")
    check(r.announced(THANKS)==true,"announced the moment it is shown")
    check(#r.sounds==1 and r.sounds[1].soundKitID==888,"the unlock sound plays once")
    local f=r.frame()
    check(f:GetFrameStrata()=="TOOLTIP","highest strata")
    check(f.EnableMouseArgs and f.EnableMouseArgs[1]==true and f.SetMovableArgs==nil,"takes the mouse, not movable")
    check(f.caption:GetText()=="Achievement earned","caption")
    check(f.medallion.texture=="Interface\\AddOns\\WhoWho\\Media\\Achievement-general-thank-you.tga","medallion art from the catalog path")
    check(f.width==400 and f.medallion.width==68 and f.medallion.height==68,"400 wide with a 68 px medallion")
    local point,anchor,relative,x,y=f:GetPoint()
    check(point=="TOP" and anchor==r.e.UIParent and relative=="TOP" and x==0 and y==-24,"top center, 3% of the screen height down")
end

-- A save from before A New Chapter gets it on its next load, through the normal banner.
do
    local r=login{ach={version=1,veteran=true,regions={[3]={earned={[THANKS]={at=5,announced=true}},keys={}}}}}
    check(r.announced("whowho.new-chapter")==false and r.frame()==nil,"waits for the world, unannounced")
    r.enter()
    check(r.title()=="A New Chapter" and r.announced("whowho.new-chapter")==true,"shown and announced like any award")
    check(r.frame().rule:GetText()=="Use WhoWho 1.0." and r.frame().medallion.texture=="Interface\\AddOns\\WhoWho\\Media\\Achievement-general-whowho-1-0.tga","1.0 rule line and art")
end

-- Timing: 8 s per banner, 30 s gap, in unlock order; a duplicate id queues once.
do
    local r=login{prefs=seen()}
    r.enter()
    r.report("testBanner"); r.report("testSound")
    r.p.AchievementBanner.enqueue(BANNER)
    check(r.title()=="Thanks for Sticking Around","the first banner is on screen")
    r.advance(HOLD-.1)
    check(r.title()=="Thanks for Sticking Around","still shown just before the hold ends")
    r.advance(.1)
    check(r.title()==nil,"hidden after the hold")
    local gap
    for _,t in ipairs(r.timers) do if not t.cancelled and not t.fired then gap=t end end
    check(gap and gap.delay==30,"a 30 s gap timer is armed after the banner")
    r.advance(29.9)
    check(r.title()==nil,"still in the 30 s gap")
    r.advance(.1)
    check(r.title()=="2 achievements earned","the two queued unlocks follow the gap as one summary")
    check(r.announced(BANNER)==true and r.announced(SOUND)==true,"both are announced when the summary shows")
    check(#r.sounds==2,"one sound for the summary")
    r.advance(HOLD)
    check(r.title()==nil,"the summary is hidden after the hold")
    r.advance(40)
    check(r.live()==0 and #r.sounds==2,"queue drained, duplicate ignored")
    r.p.AchievementBanner.enqueue(nil); r.p.AchievementBanner.enqueue("nope"); r.p.AchievementBanner.enqueue(7)
    check(r.title()==nil and r.live()==0,"bad and unknown ids are dropped")
end

-- Sound: off still shows; a failing call still shows; a missing API still shows.
do
    local r=login{prefs=seen{achievementSoundEnabled=false}}
    r.enter()
    check(r.title()=="Thanks for Sticking Around" and #r.sounds==0,"sound off: banner without sound")
    local f=login{soundError=true}
    f.enter()
    check(f.title()=="Thanks for Sticking Around" and #f.sounds==1 and f.announced(THANKS)==true,"a failing sound call still shows and announces")
    local t=login{prefs=seen()}
    t.p.manual.achievementSound.playUnlock=function() error("sound module broke") end
    local told,standard={},t.s.errorHandler
    t.s.errorHandler=function(err) told[#told+1]=err end
    t.enter()
    check(t.title()=="Thanks for Sticking Around" and t.announced(THANKS)==true,"a throwing sound module still shows")
    check(#told==1 and tostring(told[1]):find("sound module broke",1,true),"the throwing sound module is reported once")
    t.s.errorHandler=standard
    local n=login{noSound=true}
    n.enter()
    check(n.title()=="Thanks for Sticking Around","no sound API: banner still shows")
end

-- No timer API: the banner cannot be hidden again, so it is not shown and stays unannounced.
do
    local r=login{noTimer=true}
    r.enter()
    check(r.frame()==nil or not r.frame():IsShown(),"no timer: nothing shown")
    check(r.announced(THANKS)==false and #r.sounds==0,"no timer: not announced, no sound")
    -- Timers come back: the refused banner kept its place at the queue front.
    r.e.C_Timer=r.timerApi
    r.p.AchievementBanner.enqueue(BANNER)
    r.advance(1)
    check(r.title()=="2 achievements earned" and r.announced(THANKS)==true,"a refused banner is kept, and joins the next one in a summary once timers work")
end

-- Combat: held without a timer, resumed by PLAYER_REGEN_ENABLED.
do
    local r=login{combat=true}
    r.enter()
    check(r.title()==nil and r.live()==0 and r.announced(THANKS)==false,"held in combat")
    r.advance(30)
    check(r.title()==nil,"still held after time passes")
    r.combat=false
    r.s:event("PLAYER_REGEN_ENABLED")
    check(r.title()=="Thanks for Sticking Around","shown when combat ends")
    local c=login()
    c.enter()
    c.advance(HOLD+31)
    c.combat=true
    c.report("testBanner")
    check(c.title()==nil,"an unlock in combat waits")
    c.combat=false
    c.s:event("PLAYER_REGEN_ENABLED")
    check(c.title()=="False Alarm","and shows after combat")
end

-- An unreadable combat state is treated as combat.
do
    local r=login{prefs=seen()}
    r.e.InCombatLockdown=function() return nil end
    r.enter()
    check(r.title()==nil and r.announced(THANKS)==false,"unreadable combat state holds the banner")
end

-- PLAYER_REGEN_ENABLED cannot be registered: the combat hold polls instead of waiting for it.
do
    local r=login{combat=true,env=function(e)
        local create=e.CreateFrame
        e.CreateFrame=function(...)
            local f=create(...)
            local register=f.RegisterEvent
            f.RegisterEvent=function(self,event)
                if event=="PLAYER_REGEN_ENABLED" then error("cannot register") end
                return register(self,event)
            end
            return f
        end
    end}
    r.enter()
    check(r.title()==nil and r.live()==1,"held in combat behind one poll timer")
    r.advance(30)
    check(r.title()==nil and r.live()==1,"still one poll timer")
    r.combat=false
    r.advance(.5)
    check(r.title()=="Thanks for Sticking Around","the poll ends the hold")
end

-- Already in the world when the addon starts (late init): no loading screen is coming.
do
    local r=login{prefs=seen(),loggedIn=true}
    check(r.title()==nil and r.live()==1,"in the world: the login grace starts at install")
    r.advance(14.9)
    check(r.title()==nil and r.announced(THANKS)==false,"held through the grace")
    r.advance(.1)
    check(r.title()=="Thanks for Sticking Around","shown at the end of the grace, without waiting for a loading screen")
end

-- Login grace: 15 s from the first entry hold the catch-up of the boot pass; a live unlock in it still shows, and the catch-up then waits for its gap.
do
    local r=login{prefs=seen()}
    r.enterRaw()
    check(r.title()==nil and r.announced(THANKS)==false and r.live()==1,"entered: held behind one grace timer")
    r.advance(5)
    r.report("testBanner")
    check(r.title()==nil and r.live()==2,"a live unlock in the grace settles beside the grace timer")
    r.advance(1)
    check(r.title()=="False Alarm" and r.announced(BANNER)==true and r.announced(THANKS)==false and #r.sounds==1,"the live unlock shows alone; the catch-up stays held")
    -- The grace ended at 15 s, behind the live banner: its 30 s gap still holds the catch-up until 44 s.
    r.advance(HOLD+30-.1)
    check(r.title()==nil and r.announced(THANKS)==false and #r.sounds==1,"catch-up still held in the live banner's gap")
    r.advance(.1)
    check(r.title()=="Thanks for Sticking Around" and r.announced(THANKS)==true and #r.sounds==2,"the catch-up shows when the gap ends")
    r.advance(HOLD)
    check(r.title()==nil,"hidden after the hold")
    -- After the grace: zoning does not re-arm it, an unlock settles for 1 s.
    r.advance(30)
    r.s:event("PLAYER_LEAVING_WORLD"); r.enterRaw()
    check(r.live()==0,"zoning after the grace starts no hold")
    r.report("testSound")
    check(r.title()==nil and r.live()==1,"the unlock settles")
    r.advance(1)
    check(r.title()=="Is This Thing On?","shown 1 s after the unlock")
end

-- Zoning in the grace neither ends nor restarts it.
do
    local r=login{prefs=seen()}
    r.enterRaw()
    r.advance(10)
    r.s:event("PLAYER_LEAVING_WORLD"); r.enterRaw()
    r.advance(4.9)
    check(r.title()==nil and r.announced(THANKS)==false,"catch-up still held at 14.9 s")
    r.advance(.1)
    check(r.title()=="Thanks for Sticking Around" and r.announced(THANKS)==true,"the catch-up shows at 15 s")
end

-- A live unlock in the grace (a Settings tab) alerts once, while the boot catch-up stays quiet until the grace ends.
do
    local DOC,AGAIN,TRUE="whowho.whats-up-doc","blacklist.not-you-again","whowho.true-colors"
    -- Catch-up: Thanks (saved unannounced) and True Colors (found by the boot sweep: a non-default palette).
    local r=login{prefs=seen{interfaceColor="umber"}}
    r.enterRaw()
    r.advance(10)
    check(r.title()==nil and r.announced(THANKS)==false and r.announced(TRUE)==false and #r.sounds==0,"boot catch-up is held in the grace")
    r.p.Toggle(); r.p.Shell.nav.settings:Click(); r.p.Shell.settingsTabs.changelog:Click()
    check(r.announced(DOC)==false,"the Change log unlock is earned")
    r.advance(1)
    check(r.title()=="What's Up, Doc?" and r.announced(DOC)==true and #r.sounds==1,"a Settings unlock in the grace shows at once, alone")
    -- Shown at 11 s, hidden at 19 s; the grace ends at 15 s inside the 30 s gap, which ends at 49 s.
    -- A second live unlock (an encounter) arrives in the banner's hold and waits with the catch-up.
    r.advance(1)
    r.p.Achievements.report({kind="encounter",region=3,again=true})
    check(r.title()=="What's Up, Doc?" and r.announced(AGAIN)==false,"a second live unlock waits behind the shown banner")
    r.advance(HOLD+30-1.1)
    check(r.title()==nil and r.announced(AGAIN)==false and r.announced(THANKS)==false and r.announced(TRUE)==false,"the catch-up and the second unlock wait for the gap")
    r.advance(.1)
    check(r.title()=="3 achievements earned" and r.announced(AGAIN)==true and r.announced(THANKS)==true and r.announced(TRUE)==true and #r.sounds==2,"the second unlock and the catch-up show as one summary when the gap ends")
    r.advance(HOLD+40)
    check(r.title()==nil and r.live()==0 and #r.sounds==2,"nothing repeats")
end

-- The grace counts from the end of the loading screen (LOADING_SCREEN_DISABLED), not from the entry.
do
    local r=login{prefs=seen()}
    r.pew()
    r.advance(5)
    check(r.title()==nil and r.live()==1,"entered, loading screen still up: waiting for it")
    r.s:event("LOADING_SCREEN_DISABLED")
    r.advance(14.9)
    check(r.title()==nil and r.announced(THANKS)==false and r.live()==1,"14.9 s after the loading screen: still held")
    r.advance(.1)
    check(r.title()=="Thanks for Sticking Around","15 s after the loading screen: shown")
end

-- The event never comes: 10 s after the entry the screen is assumed gone and the grace starts.
do
    local r=login{prefs=seen()}
    r.pew()
    r.advance(9.9)
    check(r.live()==1,"still waiting for the event")
    r.advance(.1)
    check(r.live()==1 and r.title()==nil,"fallback: the grace timer replaces the wait")
    r.advance(14.9)
    check(r.title()==nil,"held 14.9 s after the fallback")
    r.advance(.1)
    check(r.title()=="Thanks for Sticking Around","shown 15 s after the fallback")
    -- A late event after the fallback changes nothing.
    r.s:event("LOADING_SCREEN_DISABLED")
    check(r.live()==1,"a late event starts nothing")
end

-- The event cannot be registered: the entry itself starts the grace.
do
    local r=login{prefs=seen(),env=function(e)
        local create=e.CreateFrame
        e.CreateFrame=function(...)
            local f=create(...)
            local register=f.RegisterEvent
            f.RegisterEvent=function(self,event)
                if event=="LOADING_SCREEN_DISABLED" then error("cannot register") end
                return register(self,event)
            end
            return f
        end
    end}
    r.pew()
    r.advance(14.9)
    check(r.title()==nil,"no event API: held 14.9 s from the entry")
    r.advance(.1)
    check(r.title()=="Thanks for Sticking Around","shown 15 s after the entry")
end

-- Zoning after the grace: the loading hold releases on LOADING_SCREEN_DISABLED, or after the fallback.
do
    local r=login{prefs=seen()}
    r.enter()
    r.advance(40)
    r.s:event("PLAYER_LEAVING_WORLD"); r.pew()
    r.report("testSound")
    check(r.title()==nil and r.announced(SOUND)==false and r.live()==1,"loading screen up: the unlock waits")
    r.s:event("LOADING_SCREEN_DISABLED")
    r.advance(1)
    check(r.title()=="Is This Thing On?","the loading screen ends: the unlock settles and shows")
    r.advance(HOLD+30)
    r.s:event("PLAYER_LEAVING_WORLD"); r.pew()
    r.report("testBanner")
    r.advance(9.9)
    check(r.title()==nil and r.announced(BANNER)==false,"no event: held until the fallback")
    r.advance(.1)
    check(r.title()=="False Alarm","the fallback releases the hold")
    -- A banner on screen while zoning is not waited on.
    r.s:event("PLAYER_LEAVING_WORLD"); r.pew()
    check(r.live()==1,"the entry adds no timer beside the banner's own")
end

-- Combat ending inside the fallback window or the grace does not cancel their timers.
do
    local r=login{prefs=seen()}
    r.pew(); r.advance(2)
    r.s:event("PLAYER_REGEN_ENABLED")
    r.advance(8.1)
    check(r.live()==1,"combat ended in the fallback window: the fallback still fires into the grace")
    r.advance(15)
    check(r.title()=="Thanks for Sticking Around","and the banner shows after it")
    local g=login{prefs=seen()}
    g.enterRaw(); g.advance(10)
    g.s:event("PLAYER_REGEN_ENABLED")
    g.advance(4.9)
    check(g.title()==nil,"combat ended in the grace: still held at 14.9 s")
    g.advance(.2)
    check(g.title()=="Thanks for Sticking Around","the grace ends on time")
end

-- The grace ends while zoning waits for the loading screen: the fallback keeps running and releases the hold.
do
    local r=login{prefs=seen()}
    r.enterRaw(); r.advance(9)
    r.s:event("PLAYER_LEAVING_WORLD"); r.pew()
    r.report("testBanner")
    check(r.title()==nil and r.announced(BANNER)==false,"zoning in the grace: the live unlock waits")
    r.advance(6)
    check(r.title()==nil and r.announced(THANKS)==false,"the grace ended in the fallback wait: still held")
    r.advance(4.1)
    check(r.announced(BANNER)==true and r.announced(THANKS)==true,"no event: the fallback still fires after the grace")
end

-- Zoning in the grace: the entry alone does not release a live unlock, the end of the loading screen does.
do
    local r=login{prefs=seen()}
    r.enterRaw(); r.advance(10)
    r.s:event("PLAYER_LEAVING_WORLD"); r.pew()
    r.report("testBanner")
    r.advance(2)
    check(r.title()==nil and r.announced(BANNER)==false,"entered in the grace: the unlock waits for the loading screen")
    r.s:event("LOADING_SCREEN_DISABLED")
    r.advance(1)
    check(r.title()=="False Alarm" and r.announced(THANKS)==false,"the loading screen ends: the unlock shows, the catch-up stays held")
end

-- A live unlock earned in combat inside the grace shows when combat ends, not at the grace end.
do
    local r=login{prefs=seen()}
    r.enterRaw(); r.advance(10)
    r.combat=true
    r.report("testBanner")
    check(r.title()==nil and r.announced(BANNER)==false,"in combat in the grace: held")
    r.combat=false
    r.s:event("PLAYER_REGEN_ENABLED")
    check(r.title()=="False Alarm" and r.announced(THANKS)==false,"combat ends in the grace: the unlock shows at once")
end

-- The fallback wait: one timer, cancelled on leaving, disarmed when it cannot be scheduled.
do
    local r=login{prefs=seen()}
    r.pew(); r.pew()
    check(r.live()==1,"a second entry while waiting adds no timer")
    r.advance(3)
    r.s:event("PLAYER_LEAVING_WORLD")
    check(r.live()==0,"leaving cancels the fallback")
    r.advance(30)
    check(r.live()==0 and r.title()==nil,"nothing fires after leaving")
    r.pew()
    check(r.live()==1,"the next entry waits again")
    local n=login{prefs=seen(),noTimer=true}
    n.pew()
    n.e.C_Timer=n.timerApi
    n.s:event("PLAYER_LEAVING_WORLD"); n.pew()
    check(n.live()==1,"a failed schedule does not leave the wait armed")
end

-- A reload in the grace loses nothing: nothing was announced, so the next session shows it after its own grace.
do
    local r=login{prefs=seen()}
    r.enterRaw()
    r.advance(10)
    check(r.title()==nil and r.announced(THANKS)==false,"reload at 10 s: nothing was shown or announced")
    local again=login{prefs=seen(),ach=copy(r.e.WhowhoAchievementDB)}
    again.enterRaw()
    again.advance(14.9)
    check(again.title()==nil,"the new session waits its own 15 seconds")
    again.advance(.1)
    check(again.title()=="Thanks for Sticking Around" and again.announced(THANKS)==true,"then shows what the first one held")
end

-- Combat when the grace ends: held without a timer until combat ends.
do
    local r=login{prefs=seen(),combat=true}
    r.enterRaw()
    r.advance(15)
    check(r.title()==nil and r.announced(THANKS)==false and r.live()==0,"grace over, in combat: held for the event")
    r.combat=false
    r.s:event("PLAYER_REGEN_ENABLED")
    check(r.title()=="Thanks for Sticking Around","shown when combat ends")
end

-- A frame build that throws is not retried and does not create more frames.
do
    local named=0
    local r=login{prefs=seen(),env=function(e)
        local create=e.CreateFrame
        e.CreateFrame=function(kind,name,...)
            if name=="WhowhoAchievementBanner" then named=named+1; error("build failed") end
            return create(kind,name,...)
        end
    end}
    local told,standard={},r.s.errorHandler
    r.s.errorHandler=function(err) told[#told+1]=err end
    r.enter()
    r.report("testBanner"); r.report("testSound")
    r.advance(1)
    check(named==1,"one build attempt, not one per unlock")
    check(#told==1 and tostring(told[1]):find("build failed",1,true),"the failed build is reported once")
    r.s.errorHandler=standard
    check(r.frame()==nil and r.live()==0 and r.announced(THANKS)==false and #r.sounds==0,"nothing shown, announced or armed")
end

-- Zoning: a banner on screen is pulled back, nothing starts between leaving and entering, nothing is dropped or repeated.
do
    local r=login()
    r.enter()
    check(r.title()=="Thanks for Sticking Around" and #r.sounds==1,"on screen before zoning")
    r.advance(2)
    r.s:event("PLAYER_LEAVING_WORLD")
    check(r.title()==nil and r.live()==0,"leaving pulls the banner back and stops its hold")
    -- A loading screen longer than the rest of the hold.
    r.advance(HOLD+30.5)
    r.report("testBanner")
    check(r.title()==nil and r.announced(BANNER)==false,"no banner between leaving and entering")
    r.enter()
    check(r.title()=="2 achievements earned","the pulled-back banner shows again after entering, with the new unlock")
    r.advance(HOLD-.1)
    check(r.title()=="2 achievements earned","shown for a full hold")
    r.enter()
    r.advance(.5)
    check(#r.sounds==2,"entering again duplicates nothing; the re-shown unlock stays silent")
    r.advance(HOLD+40)
    check(r.title()==nil and #r.sounds==2 and r.announced(THANKS)==true and r.announced(BANNER)==true and r.live()==0,"each shown once")
end

-- The Blacklist test banner wins like a live alert: one on screen pulls the banner back, never two at once.
do
    local r=login{prefs=seen()}
    r.enter()
    local B=r.p.BlacklistBanner
    r.advance(3)
    check(r.title()=="Thanks for Sticking Around" and #r.sounds==1,"in its hold")
    B.toggleTest()
    check(B.testShown() and r.title()==nil,"the test banner pulls the achievement banner back")
    r.advance(HOLD+31)
    check(B.testShown()~=(r.title()~=nil),"never both on screen")
    if B.testShown() then B.hideTest() end
    r.advance(.5)
    check(not B.testShown() and r.title()=="Thanks for Sticking Around","shown again once the test banner is gone")
    r.advance(HOLD+40)
    local unlock=0
    for _,o in ipairs(r.sounds) do if o.soundKitID==888 then unlock=unlock+1 end end
    check(r.title()==nil and unlock==1 and r.announced(THANKS)==true and r.live()==0,"one unlock sound, announced, nothing left")
end

-- Blacklist alerts win: held while one is visible, resumed after; one on screen pulls the banner back.
do
    local r=login{prefs=seen()}
    r.enter()
    r.advance(HOLD+31)
    local B=r.p.BlacklistBanner
    B.showLive("Chromie","Griefing")
    r.report("testBanner")
    check(r.title()==nil and r.announced(BANNER)==false,"held while a Blacklist banner is visible")
    r.advance(5)
    check(r.title()==nil,"still held")
    B.hideLive()
    r.advance(.5)
    check(r.title()=="False Alarm" and r.announced(BANNER)==true,"resumes after the Blacklist banner is gone")
    r.advance(1)
    B.showLive("Chromie","Griefing")
    check(r.title()==nil,"a Blacklist alert pulls the shown banner back")
    r.advance(10)
    check(r.title()==nil,"nothing shows over it")
    B.hideLive()
    r.advance(.5)
    check(r.title()=="False Alarm","the pulled banner returns")
    check(#r.sounds==2,"the returning banner stays silent: one sound per banner")
    r.advance(HOLD+30.5)
    check(r.title()==nil and r.live()==0,"drained")
end

-- Pull-back keeps the order: a lone banner returns alone and silent; with others queued, all come back as one summary in unlock order.
do
    local r=login{prefs=seen()}
    r.enter()
    r.p.BlacklistBanner.showLive("Chromie","Griefing")
    check(r.title()==nil,"pulled back")
    r.p.BlacklistBanner.hideLive()
    r.advance(.5)
    check(r.title()=="Thanks for Sticking Around" and #r.sounds==1,"the lone pulled banner returns alone and silent")
    local q=login{prefs=seen()}
    q.enter()
    q.report("testBanner"); q.report("testSound")
    q.p.BlacklistBanner.showLive("Chromie","Griefing")
    q.p.BlacklistBanner.hideLive()
    q.advance(.5)
    local f=q.frame()
    check(q.title()=="3 achievements earned","the pulled banner and the queue come back as one summary")
    check(f.medals[1].texture:find("general-thank-you",1,true) and f.medals[2].texture:find("general-test-alert",1,true) and f.medals[3].texture:find("general-test-sound",1,true),"medallions keep the unlock order")
    check(#q.sounds==2,"one more sound for the summary (it carries unlocks never heard)")
    q.advance(HOLD)
    check(q.title()==nil,"hidden after the hold")
end

-- A Blacklist alert during the gap neither shortens nor restarts it.
do
    local r=login{prefs=seen()}
    r.enter()
    r.advance(HOLD)
    r.report("testBanner")
    r.p.BlacklistBanner.showLive("Chromie","Griefing")
    r.advance(5)
    r.p.BlacklistBanner.hideLive()
    r.advance(.5)
    check(r.title()==nil,"the gap still runs after the alert is gone")
    r.advance(24.5)
    check(r.title()=="False Alarm","the banner shows when the original 30 s gap ends")
end

-- The Settings test banner counts as a Blacklist alert: nothing shows or plays over it.
do
    local r=login{prefs=seen()}
    r.enter()
    r.advance(HOLD+31)
    local B=r.p.BlacklistBanner
    B.toggleTest()
    check(B.testShown(),"the test banner is up")
    local before=#r.sounds
    r.report("testBanner")
    r.advance(5)
    check(r.title()==nil and r.announced(BANNER)==false and #r.sounds==before,"held behind the test banner, no sound")
    B.hideTest()
    r.advance(.5)
    check(r.title()=="False Alarm" and r.announced(BANNER)==true,"shown once the test banner is gone")
end

-- Stale timers: a cancelled hold timer firing late changes nothing.
do
    local r=login{prefs=seen()}
    r.enter()
    r.advance(HOLD+31)
    r.report("testBanner")
    r.advance(1)
    local hold
    for _,t in ipairs(r.timers) do if not t.cancelled and not t.fired then hold=t end end
    check(hold and hold.delay==HOLD,"an 8 s hold timer is armed")
    r.p.BlacklistBanner.showLive("Chromie","Griefing")
    check(hold.cancelled==true,"pulling the banner back cancels its timer")
    hold.cb()
    check(r.title()==nil and r.live()==1,"the stale callback does nothing (one poll timer only)")
    r.p.BlacklistBanner.hideLive()
    r.advance(.5)
    check(r.title()=="False Alarm","queue unaffected")
    r.advance(HOLD+31)
    -- Pulled back while zoning: no timer is armed to replace the hold, so the cancel must come from the pull.
    r.report("testSound")
    r.advance(1)
    local armed
    for _,t in ipairs(r.timers) do if not t.cancelled and not t.fired then armed=t end end
    r.s:event("PLAYER_LEAVING_WORLD")
    r.p.BlacklistBanner.showLive("Chromie","Griefing")
    check(armed.cancelled==true and r.live()==0 and r.title()==nil,"a pulled banner leaves no timer behind")
    armed.cb()
    check(r.title()==nil and r.live()==0,"its late callback does nothing")
    r.advance(HOLD+30.5)
    check(r.live()==0,"clean")
end

-- The 30 s gap ends under a hold: the next banner waits for it, then shows once, with one sound and no stacked timers.
do
    local function gapRig()
        local r=login{prefs=seen()}
        r.announces={}
        local mark=r.p.Achievements.markAnnounced
        r.p.Achievements.markAnnounced=function(id) r.announces[id]=(r.announces[id] or 0)+1; return mark(id) end
        r.enter()
        r.advance(HOLD)
        check(r.title()==nil and r.live()==1,"the first banner is gone and only the gap timer runs")
        r.report("testBanner")
        return r
    end
    -- A Blacklist alert still up when the gap ends.
    local r=gapRig()
    r.advance(17)
    r.p.BlacklistBanner.showLive("Chromie","Griefing")
    r.advance(13)
    check(r.title()==nil and r.announced(BANNER)==false and r.live()==1,"gap over, alert up: held behind one poll timer")
    r.advance(5)
    check(r.title()==nil and r.live()==1 and #r.sounds==1,"still held, no stacked timers")
    r.p.BlacklistBanner.hideLive()
    r.advance(.5)
    check(r.title()=="False Alarm" and r.announced(BANNER)==true and r.announces[BANNER]==1 and #r.sounds==2,"shown once the alert is gone, announced and heard once")
    check(r.live()==1,"only the hold timer runs")
    r.advance(HOLD)
    check(r.title()==nil and r.live()==1,"hidden, the next gap armed")
    r.advance(30)
    check(r.live()==0 and r.announces[BANNER]==1 and #r.sounds==2,"drained: nothing repeats")

    -- Zoning across the gap end: nothing starts while away; entering shows it once.
    local z=gapRig()
    z.advance(7)
    z.s:event("PLAYER_LEAVING_WORLD")
    z.advance(26)
    check(z.title()==nil and z.announced(BANNER)==false and z.live()==0,"gap over while zoning: held without a timer")
    z.advance(10)
    check(z.title()==nil and z.live()==0,"still held")
    z.enter()
    check(z.title()=="False Alarm" and z.announces[BANNER]==1 and #z.sounds==2,"entering shows it once")
    z.enter()
    z.advance(.5)
    check(z.announces[BANNER]==1 and #z.sounds==2 and z.live()==1,"entering again duplicates nothing")
    z.advance(HOLD)
    z.advance(30)
    check(z.title()==nil and z.live()==0 and z.announces[BANNER]==1,"drained")

    -- Zoning that ends inside the gap: entering does not cut the gap short.
    local y=gapRig()
    y.advance(7)
    y.s:event("PLAYER_LEAVING_WORLD")
    y.advance(5)
    y.enter()
    check(y.title()=="False Alarm" and y.announces[BANNER]==1 and #y.sounds==2 and y.live()==1,"entered mid-gap: the gap timer is dropped at the entry, shown once the loading screen ends")

    -- Combat that starts in the gap and is still on when it ends.
    local c=gapRig()
    c.advance(7)
    c.combat=true
    c.advance(26)
    check(c.title()==nil and c.announced(BANNER)==false and c.live()==0,"gap over in combat: held without a timer")
    c.advance(10)
    check(c.title()==nil and c.live()==0,"still held")
    c.combat=false
    c.s:event("PLAYER_REGEN_ENABLED")
    check(c.title()=="False Alarm" and c.announces[BANNER]==1 and #c.sounds==2,"shown once combat ends")
    c.s:event("PLAYER_REGEN_ENABLED")
    c.advance(HOLD)
    c.advance(30)
    check(c.title()==nil and c.live()==0 and c.announces[BANNER]==1 and #c.sounds==2,"drained: nothing repeats")

    -- Combat that starts and ends inside the gap: leaving it does not cut the gap short.
    local d=gapRig()
    d.advance(7)
    d.combat=true
    d.advance(5)
    d.combat=false
    d.s:event("PLAYER_REGEN_ENABLED")
    check(d.title()==nil and d.announced(BANNER)==false and d.live()==1,"combat over mid-gap: still waiting on the gap timer")
    d.advance(17.9)
    check(d.title()==nil,"nothing before the gap ends")
    d.advance(.1)
    check(d.title()=="False Alarm" and d.announces[BANNER]==1 and #d.sounds==2 and d.live()==1,"shown when the gap ends")
end

-- The new-look notice goes first; banners wait until it closes.
do
    local r=login{prefs={scale=1,minimapAngle=100}}
    r.enter()
    local notice=r.e.WhowhoPreviewNewLookNotice
    check(notice and notice:IsShown(),"the notice shows at login")
    check(r.title()==nil and r.announced(THANKS)==false,"no banner behind the notice")
    r.advance(5)
    check(r.title()==nil and r.live()==1,"one poll timer while the notice is up")
    check(r.p.NewLookNotice.waiting()==true,"the notice is waiting")
    r.s:event("PLAYER_REGEN_ENABLED")
    check(r.title()==nil and r.live()==1,"an event during the poll leaves one poll timer")
    notice:Hide()
    check(r.p.NewLookNotice.waiting()==false and r.p.db.leaderboardNoticeSeen==nil,"closed notice is not waiting, though unanswered")
    r.advance(.5)
    check(r.title()=="Thanks for Sticking Around","the banner follows once the notice closes")
end

-- An event that ends a poll but finds a combat hold leaves no timer behind.
do
    local r=login{prefs={scale=1,minimapAngle=100}}
    r.enter()
    check(r.live()==1,"poll timer behind the notice")
    r.combat=true
    r.s:event("PLAYER_REGEN_ENABLED")
    check(r.title()==nil and r.live()==0,"the old poll is cancelled when the event finds a combat hold")
end

-- A notice that cannot be built never blocks banners.
do
    local reports,default={},nil
    local r=login{prefs={scale=1,minimapAngle=100},env=function(e,s)
        default=s.errorHandler
        s.errorHandler=function(err) reports[#reports+1]=tostring(err) end
        e.UISpecialFrames=nil
    end}
    r.enter()
    r.s.errorHandler=default
    check(#reports==1 and reports[1]:find("Fields",1,true),"the notice failure (its dialog build) is reported once")
    local notice=r.e.WhowhoPreviewNewLookNotice
    check(not (notice and notice:IsShown()) and r.p.NewLookNotice.waiting()==false,"the notice failed and is not waiting")
    check(r.title()=="Thanks for Sticking Around" and r.live()==1,"the banner shows anyway")
end

-- Notice waiter lifetime: a notice that waited out combat, shows, and closes leaves nothing waiting.
do
    local r=login{prefs={scale=1,minimapAngle=100},combat=true}
    local notice
    r.enter()
    check(r.e.WhowhoPreviewNewLookNotice==nil and r.p.NewLookNotice.waiting()==true,"combat at login: the notice waits")
    r.combat=false
    r.s:event("PLAYER_REGEN_ENABLED")
    notice=r.e.WhowhoPreviewNewLookNotice
    check(notice and notice:IsShown() and r.title()==nil and r.p.NewLookNotice.waiting()==true,"the notice shows after combat, the banner waits")
    notice:Hide()
    check(r.p.NewLookNotice.waiting()==false,"a closed notice that waited is not waiting")
    r.advance(.5)
    check(r.title()=="Thanks for Sticking Around" and r.live()==1,"the banner follows with one timer")
end

-- The banner may see the end of combat before the notice does: it must still wait for the notice.
do
    local r=login{prefs={scale=1,minimapAngle=100},combat=true}
    r.enter()
    r.combat=false
    local banner
    for _,n in ipairs(r.s.nodes) do
        if n.events.PLAYER_LEAVING_WORLD and n.events.PLAYER_REGEN_ENABLED then banner=n end
    end
    check(banner~=nil,"the banner listens")
    banner.scripts.OnEvent(banner,"PLAYER_REGEN_ENABLED")
    check(r.e.WhowhoPreviewNewLookNotice==nil and r.title()==nil and r.announced(THANKS)==false,"banner handler first: nothing over the pending notice")
    r.s:event("PLAYER_REGEN_ENABLED")

    local notice=r.e.WhowhoPreviewNewLookNotice
    check(notice and notice:IsShown() and r.title()==nil and r.announced(THANKS)==false,"the notice shows, still no banner over it")
    notice:Hide()
    r.advance(.5)
    check(r.title()=="Thanks for Sticking Around","the banner shows once the notice is closed")
end

-- PLAYER_REGEN_ENABLED cannot be registered (throws, or returns false): nothing waits for it forever.
for _,mode in ipairs({"throws","false"}) do
    local r=login{prefs={scale=1,minimapAngle=100},combat=true,env=function(e)
        local create=e.CreateFrame
        e.CreateFrame=function(...)
            local f=create(...)
            local register=f.RegisterEvent
            f.RegisterEvent=function(self,event)
                if event=="PLAYER_REGEN_ENABLED" then
                    if mode=="throws" then error("cannot register") end
                    return false
                end
                return register(self,event)
            end
            return f
        end
    end}
    r.enter()
    check(r.p.NewLookNotice.waiting()==false,"no registered waiter ("..mode.."): the notice is not waiting")
    check(r.title()==nil and r.live()==1,"no registered waiter ("..mode.."): banner held behind one poll timer")
    r.advance(10)
    check(r.title()==nil and r.live()==1,"still one poll timer ("..mode..")")
    r.combat=false
    r.advance(.5)
    check(r.title()=="Thanks for Sticking Around","the poll ends the combat hold ("..mode..")")
end

-- A poll that cannot be armed leaves nothing stuck: banners show once timers work and the notice is closed.
do
    local r=login{prefs={scale=1,minimapAngle=100},noTimer=true}
    r.enter()
    check(r.title()==nil and r.announced(THANKS)==false,"noTimer: nothing shows behind the notice")
    r.e.C_Timer={NewTimer=function(delay,cb)
        local t={due=r.now+delay,cb=cb,delay=delay}
        function t:Cancel() self.cancelled=true end
        r.timers[#r.timers+1]=t
        return t
    end}
    r.e.WhowhoPreviewNewLookNotice:Hide()
    r.p.AchievementBanner.enqueue(BANNER)
    r.advance(1)
    check(r.title()=="2 achievements earned","an unarmed poll leaves the banner free to show")
end

-- Reload: a shown banner never replays; an unshown one shows once.
do
    local r=login{prefs=seen()}
    r.enter()
    r.report("testBanner")
    check(r.title()=="Thanks for Sticking Around" and r.announced(BANNER)==false,"second one still queued")
    local saved=copy(r.e.WhowhoAchievementDB)
    local prefs=copy(r.p.db)
    local again=login{prefs=prefs,ach=saved}
    again.enter()
    check(again.title()=="False Alarm","after the reload the unshown banner shows")
    again.advance(HOLD+30.5)
    check(again.title()==nil and #again.sounds==1,"the shown one does not replay")
    local third=login{prefs=copy(again.p.db),ach=copy(again.e.WhowhoAchievementDB)}
    third.enter()
    third.advance(5)
    check(third.frame()==nil and #third.sounds==0,"nothing left to show")
end

-- Reload while a banner is on screen: it was already announced and does not come back.
do
    local r=login{prefs=seen()}
    r.enter()
    r.advance(1)
    local again=login{prefs=copy(r.p.db),ach=copy(r.e.WhowhoAchievementDB)}
    again.enter()
    check(again.frame()==nil,"a banner shown before the reload is not replayed")
end

-- Page refresh hook: called once per shown banner when it exists; absent is fine.
do
    local r=login{prefs=seen()}
    local calls=0
    r.p.Shell.RefreshAchievements=function() calls=calls+1 end
    r.report("testBanner"); r.report("testSound")
    check(calls==0,"queued unlocks do not refresh the page")
    r.enter()
    check(r.title()=="3 achievements earned" and calls==1,"one refresh for the summary shown")
    r.advance(HOLD+30.5)
    r.report("palette")
    r.advance(1)
    check(r.title()=="True Colors" and calls==2,"one refresh per shown banner")
    r.p.Shell.RefreshAchievements=function() error("page broke") end
    local told,standard={},r.s.errorHandler
    r.s.errorHandler=function(err) told[#told+1]=err end
    r.advance(HOLD+30.5)
    r.p.AchievementBanner.enqueue(BANNER)
    r.advance(1)
    check(r.title()=="False Alarm" and r.announced(BANNER)==true,"a failing hook breaks nothing")
    check(#told==1 and tostring(told[1]):find("page broke",1,true),"the failing hook is reported once")
    r.s.errorHandler=standard
end

-- Frame identity: the Blacklist alert's field and rim, a gold rim light, text roles with fixed slots.
do
    local r=login{prefs=seen()}
    r.enter()
    local f,C=r.frame(),r.p.colors
    local function same(a,b) for i=1,#b do if math.abs(a[i]-b[i])>1e-9 then return false end end return #a==#b end
    check(f.interior.texture:find("LedgerBannerInterior.tga",1,true) and f.interior.layer=="BACKGROUND" and table.concat(f.interior.sliceMargins,",")=="20,20,20,20","interior is the alert field, slice 20")
    check(f.rim.texture:find("LedgerRimThin.tga",1,true) and f.rim.layer=="BORDER" and table.concat(f.rim.sliceMargins,",")=="20,20,20,20" and not f.rim.desaturated and f.rim.vertexColor==nil,"rim is the untinted bronze RimThin, slice 20")
    check(not f.interior.desaturated and f.interior.vertexColor[1]==1 and f.interior.vertexColor[3]==1,"default palette leaves the interior art as drawn")
    check(f.rimLight.texture:find("LedgerRimThin.tga",1,true) and f.rimLight.layer=="BORDER" and f.rimLight.SetBlendModeArgs[1]=="ADD" and table.concat(f.rimLight.sliceMargins,",")=="20,20,20,20","rim light: second RimThin, ADD, above the rim")
    check(same(f.rimLight.vertexColor,C.reward) and f.rimLight.SetAlphaArgs[1]==.25,"rim light: reward gold, rests at .25")
    check(f.rimLight.allPoints==f,"rim light covers the whole banner")
    check(f.fill==nil and f.rimInner==nil and C.rewardField==nil and not f.interior.texture:find("Round",1,true) and not f.rim.texture:find("Round",1,true),"no round plaque, inner rim or rewardField token")
    check(same(C.reward,{224/255,176/255,96/255,1}),"reward token")
    r.p.SetInterfaceColor("forestGreen")
    check(f.interior.desaturated and same(f.interior.vertexColor,C.teal) and not f.rim.desaturated,"an alternate palette tints the interior, not the rim")
    check(f.discs[1].desaturated and same(f.discs[1].vertexColor,C.teal),"an alternate palette tints the summary disc like the interior")
    local m=f.medallion.points[1]
    check(m[1]=="LEFT" and m[4]==14 and m[5]==0,"medallion 14 px from the left, centred")
    check(f.caption.width==280 and f.caption.height==16 and f.caption.SetWordWrapArgs[1]==false and same(f.caption.textColor,C.reward),"caption: fixed 16 px slot, one line, gold")
    check(select(2,f.caption:GetFont())==12 and f.caption.points[1][4]==96 and f.caption.points[1][5]==-14,"caption: 12 px at (96,-14)")
    check(f.title.width==280 and f.title.height==26 and f.title.SetWordWrapArgs[1]==false and select(2,f.title:GetFont())==20 and same(f.title.textColor,C.text),"title: fixed 26 px slot, no wrap, Gelasio 20")
    check(f.title.points[1][2]==f.caption and f.title.points[1][3]=="BOTTOMLEFT" and f.title.points[1][5]==-2,"title 2 px under the caption")
    check(f.rule.width==280 and f.rule.SetWordWrapArgs[1]==true and f.rule.SetMaxLinesArgs[1]==2 and f.rule.justifyV=="TOP" and same(f.rule.textColor,C.muted),"rule: wraps to 2 lines, muted")
    check(select(2,f.rule:GetFont())==13 and f.rule.points[1][2]==f.title and f.rule.points[1][5]==-4,"rule: 13 px, 4 px under the title")
    check(f.rule:GetText()=="Used WhoWho before 1.0.","the rule line shows under the title")
end

-- Rule height: 1 line = 94, 2 lines = 112; a long or unreadable rule gets 2.
do
    local short,mid
    for _,row in ipairs(login().p.AchievementCatalog.list) do
        local n=#row.line
        if n<=30 and not short then short=row.id end
        if n>40 and n<=70 and not mid then mid=row.id end
    end
    check(short and mid,"catalog has short and medium rule lines")
    local function heightOf(id,lines)
        local r=login{prefs=seen()}
        r.enter()
        r.advance(HOLD+31)
        local f=r.frame()
        if lines~=nil then f.rule.GetNumLines=lines end
        r.p.AchievementBanner.enqueue(id)
        r.advance(1)
        return f.height,f.rule:GetText()
    end
    check(heightOf(short)==94,"one rule line: 94 tall")
    check(heightOf(mid)==112,"two rule lines: 112 tall")
    check(heightOf(short,function() return 1 end)==94,"native line count 1: 94")
    check(heightOf(short,function() return 2 end)==112,"native line count 2: 112")
    check(heightOf(short,function() return 7 end)==112,"native line count clamps to 2")
    check(heightOf(short,function() return 0 end)==94,"zero lines falls back to the measured height")
    check(heightOf(short,function() return 0/0 end)==94,"NaN lines falls back to the measured height")
    check(heightOf(short,function() error("no API") end)==94,"missing line count falls back to the measured height")
    local r=login{prefs=seen()}
    r.enter(); r.advance(HOLD+31)
    local f=r.frame()
    f.rule.GetStringHeight=function() return 51 end
    r.p.AchievementBanner.enqueue(short)
    r.advance(1)
    check(f.height==112,"three measured lines clamp to 2: 112 tall")
    r.advance(HOLD+30.5)
    f.rule.GetNumLines=function() return nil end
    f.rule.GetStringHeight=function() return 0 end
    r.p.AchievementBanner.enqueue(mid)
    r.advance(1)
    check(f.height==112,"no usable measure assumes 2 lines")
end

-- Caption fix: after Show every label is cleared, then set again, so the client lays it out.
do
    local r=login{prefs=seen()}
    r.enter()
    r.advance(HOLD+31)
    local f=r.frame()
    local log={}
    local function wrap(node,name,tag)
        local orig=node[name]
        node[name]=function(self,v) log[#log+1]=tag..":"..tostring(v); return orig(self,v) end
    end
    wrap(f,"Show","Show")
    for _,key in ipairs({"caption","title","rule"}) do wrap(f[key],"SetText",key) end
    wrap(f.fxGroups[1],"Play","Play")
    r.report("testBanner")
    r.advance(1)
    local function at(entry,from) for i=from or 1,#log do if log[i]==entry then return i end end end
    local show=at("Show:nil")
    check(show~=nil,"the banner is shown")
    check(at("Play:nil",show)~=nil,"the animations play after Show")
    for _,key in ipairs({"caption","title","rule"}) do
        local clear=at(key..":",show)
        check(clear~=nil and at(key..":"..f[key]:GetText(),clear)~=nil,key.." is cleared then set again after Show")
    end
    check(f.caption:GetText()=="Achievement earned" and f.title:GetText()=="False Alarm","texts kept")
end

-- Batching: a slot with one pending unlock shows a single banner, two or more one summary.
do
    local function summaryOf(extra,o)
        o=o or {}
        o.prefs=o.prefs or seen()
        local r=login(o)
        r.report("testBanner"); r.report("testSound"); r.report("palette")
        for i=1,extra do r.p.AchievementBanner.enqueue(({"class.mage","class.rogue","class.druid","class.priest"})[i]) end
        r.enter()
        return r
    end
    local one=login{prefs=seen()}
    one.enter()
    local f=one.frame()
    check(one.title()=="Thanks for Sticking Around" and f.caption:IsShown() and f.rule:IsShown() and f.medallion:IsShown() and not f.hint:IsShown(),"one pending: single banner")
    check(not f.medals[1]:IsShown() and not f.discs[1]:IsShown() and f.height==94,"one pending: no summary pieces")

    local two=login{prefs=seen()}
    two.report("testBanner")
    two.enter()
    check(two.title()=="2 achievements earned","two pending: one summary")
    local pair=login{prefs=seen()}
    pair.p.AchievementBanner.enqueue("class.mage")
    pair.enter()
    f=pair.frame()
    check(pair.title()=="2 achievements earned" and f.medals[1].points[1][4]==27 and f.medals[2].points[1][4]==57 and not f.medals[3]:IsShown(),"two medallions centred in the slot")
    check(f.title.points[1][4]==138,"the text stays put")
    check(f.medals[1].texture:find("general-thank-you",1,true) and f.medals[2].texture:find("classe-mage",1,true),"medallion art from the catalog path, in order")

    local r=summaryOf(0)
    f=r.frame()
    check(r.title()=="4 achievements earned" and f.hint:GetText()=="See the Achievements tab.","summary title and hint")
    check(not f.caption:IsShown() and not f.rule:IsShown() and not f.medallion:IsShown() and f.hint:IsShown(),"summary hides the caption, rule and single medallion")
    check(f.height==94 and f.width==400,"summary is 400 x 94")
    check(f.title.width==238 and f.hint.width==238 and f.title.points[1][4]==138 and f.title.points[1][5]==-23,"summary text: 238 wide at x 138, centred")
    check(f.hint.points[1][2]==f.title and f.hint.points[1][5]==-4 and f.hint.height==18 and f.title.height==26,"hint 4 px under the title in fixed slots")
    check(f.hint.SetWordWrapArgs[1]==false and f.title.SetWordWrapArgs[1]==false,"summary text does not wrap")
    check(select(2,f.hint:GetFont())==13 and f.hint.textColor[1]==r.p.colors.muted[1],"hint: 13 px muted")
    local shown=0
    for i=1,3 do
        local m,d=f.medals[i],f.discs[i]
        if m:IsShown() and d:IsShown() then shown=shown+1 end
        check(m.width==52 and d.width==56 and d.height==56,"medallion 52 on a 56 disc")
        check(d.texture:find("LedgerBannerInterior.tga",1,true) and not d.sliceMargins and d.vertexColor[1]==1 and not d.desaturated,"disc is the alert field, unsliced")
        check(d.points[1][1]=="CENTER" and d.points[1][2]==m,"disc centred on its medallion")
    end
    check(shown==3 and f.medals[4]==nil,"three medallions")
    check(f.medals[1].points[1][4]==12 and f.medals[2].points[1][4]==42 and f.medals[3].points[1][4]==72,"three medallions 30 px apart in the 112 px slot")
    check(#r.sounds==1,"one sound for the whole batch")
    check(r.announced(THANKS)==true and r.announced(BANNER)==true and r.announced(SOUND)==true,"every unlock in the batch is announced")
    check(r.live()==1,"one hold timer for the batch")
    r.advance(HOLD)
    check(r.title()==nil,"the summary is hidden after the hold")
    local g
    for _,t in ipairs(r.timers) do if not t.cancelled and not t.fired then g=t end end
    check(g and g.delay==30,"then the 30 s gap")
    r.advance(30)
    check(r.live()==0 and r.title()==nil,"nothing left")

    local five=summaryOf(2)
    check(five.title()=="6 achievements earned","more pending: the count is in the title")
    f=five.frame()
    local visible=0
    for i=1,3 do if f.medals[i]:IsShown() then visible=visible+1 end end
    check(visible==3 and f.medals[4]==nil and f.medals[1].texture:find("general-thank-you",1,true),"more than three still show three medallions, first unlocks first")
    check(#five.sounds==1,"one sound")
end

-- The frame is reused: a summary then a single banner restores the single arrangement.
do
    local r=login{prefs=seen()}
    r.report("testBanner")
    r.enter()
    check(r.title()=="2 achievements earned","summary first")
    r.advance(HOLD+30.5)
    r.report("palette")
    r.advance(1)
    local f=r.frame()
    check(r.title()=="True Colors" and f.caption:IsShown() and f.rule:IsShown() and f.medallion:IsShown() and not f.hint:IsShown(),"single pieces back")
    check(not f.medals[1]:IsShown() and not f.discs[1]:IsShown() and not f.medals[2]:IsShown(),"summary pieces hidden")
    check(f.title.width==280 and f.title.points[1][2]==f.caption and f.title.points[1][3]=="BOTTOMLEFT" and f.title.points[1][5]==-2,"title back under the caption, 280 wide")
    check(f.caption.points[1][4]==96 and f.caption.points[1][5]==-14 and f.height==112,"caption back at its slot, the height its own again (two rule lines)")
end

-- Summary text is laid out after Show (clear, then set), like the single banner.
do
    local r=login{prefs=seen()}
    r.report("testBanner")
    local log={}
    local create=r.e.CreateFrame
    r.e.CreateFrame=function(kind,name,...)
        local f=create(kind,name,...)
        if name=="WhowhoAchievementBanner" then
            local function wrap(node,key,tag)
                local orig=node[key]
                node[key]=function(self,v) log[#log+1]=tag..":"..tostring(v); return orig(self,v) end
            end
            wrap(f,"Show","Show")
            local cf=f.CreateFontString
            f.CreateFontString=function(...)
                local fs=cf(...)
                wrap(fs,"SetText","text")
                return fs
            end
        end
        return f
    end
    r.enter()
    local show
    for i,e in ipairs(log) do if e=="Show:nil" then show=i end end
    local cleared,reset=0,0
    for i=(show or #log)+1,#log do
        if log[i]=="text:" then cleared=cleared+1 end
        if log[i]=="text:2 achievements earned" or log[i]=="text:See the Achievements tab." then reset=reset+1 end
    end
    check(show and cleared>=2 and reset==2,"summary title and hint cleared and set again after Show")
end

-- A Blacklist alert pulls the whole batch back; it returns together, in order, without a second sound.
do
    local r=login{prefs=seen()}
    r.report("testBanner"); r.report("testSound")
    r.enter()
    check(r.title()=="3 achievements earned" and #r.sounds==1,"summary shown")
    r.advance(1)
    r.p.BlacklistBanner.showLive("Chromie","Griefing")
    check(r.title()==nil and r.live()==1,"the summary is pulled back (only the poll timer is left)")
    r.advance(10)
    check(r.title()==nil,"nothing shows over the alert")
    r.p.BlacklistBanner.hideLive()
    r.advance(.5)
    local f=r.frame()
    check(r.title()=="3 achievements earned" and f.medals[1].texture:find("general-thank-you",1,true) and f.medals[3].texture:find("general-test-sound",1,true),"the same batch returns in order")
    check(#r.sounds==1,"and stays silent")
    r.advance(HOLD)
    check(r.title()==nil,"then a normal banner")
    -- An unlock that arrived while the batch was held joins it.
    local q=login{prefs=seen()}
    q.report("testBanner")
    q.enter()
    q.p.BlacklistBanner.showLive("Chromie","Griefing")
    q.report("testSound")
    q.p.BlacklistBanner.hideLive()
    q.advance(.5)
    check(q.title()=="3 achievements earned" and #q.sounds==2,"a late unlock joins the returning batch; the new one gets its sound")
end

-- Reload: a batch on screen is never replayed; an unlock queued behind it shows once afterwards.
do
    local r=login{prefs=seen()}
    r.report("testBanner")
    r.enter()
    check(r.title()=="2 achievements earned","summary on screen")
    r.report("palette")
    check(r.announced("whowho.true-colors")==false,"queued behind the summary, unannounced")
    local again=login{prefs=copy(r.p.db),ach=copy(r.e.WhowhoAchievementDB)}
    again.enter()
    check(again.title()=="True Colors" and #again.sounds==1,"after the reload only the unshown unlock shows, as a single")
    again.advance(HOLD+30.5)
    check(again.title()==nil,"nothing else")
    local third=login{prefs=copy(again.p.db),ach=copy(again.e.WhowhoAchievementDB)}
    third.enter()
    third.advance(5)
    check(third.frame()==nil and #third.sounds==0,"the batch does not come back")
end

-- No timer: the whole batch stays unannounced and silent, and shows together once timers work.
do
    local r=login{prefs=seen(),noTimer=true}
    r.report("testBanner"); r.report("testSound")
    r.enter()
    check(r.announced(THANKS)==false and r.announced(BANNER)==false and r.announced(SOUND)==false and #r.sounds==0,"no timer: nothing announced, no sound")
    r.e.C_Timer=r.timerApi
    r.p.AchievementBanner.enqueue("class.mage")
    r.advance(1)
    check(r.title()=="4 achievements earned" and r.announced(THANKS)==true and r.announced(SOUND)==true,"the refused batch comes back whole")
end

-- Order: every piece has its size, anchor and art before the frame shows, so nothing is drawn at a wrong size first.
do
    for _,count in ipairs({1,2}) do
        local atShow
        local r=login{prefs=seen(),env=function(e)
            local create=e.CreateFrame
            e.CreateFrame=function(kind,name,...)
                local f=create(kind,name,...)
                if name=="WhowhoAchievementBanner" then
                    local show=f.Show
                    f.Show=function(self,...)
                        local parts={}
                        for _,region in ipairs({self.medallion,self.medals[1],self.medals[2],self.discs[1],self.discs[2],self.glow}) do
                            parts[#parts+1]={width=region.width,height=region.height,points=#region.points,texture=region.texture}
                        end
                        atShow={parts=parts,playing=self.animationGroups and self.animationGroups[1].playing}
                        return show(self,...)
                    end
                end
                return f
            end
        end}
        if count==2 then r.report("testBanner") end
        r.enter()
        local p=atShow.parts
        if count==1 then
            check(p[1].width==68 and p[1].height==68 and p[1].points==1 and p[1].texture:find("general-thank-you",1,true),"single: medallion sized, anchored and painted before Show")
        else
            check(p[2].width==52 and p[3].width==52 and p[2].points==1 and p[3].points==1 and p[2].texture and p[3].texture and p[4].width==56 and p[5].points==1,"summary: medallions and discs sized, anchored and painted before Show")
        end
        check(p[6].width and p[6].points==1 and not atShow.playing,"the glow is placed and no animation has started before Show")
    end
end

-- Motion: groups are created once, played on show, stopped on hide and pull-back; they never drive anything.
do
    local r=login{prefs=seen()}
    r.enter()
    local f=r.frame()
    local C=r.p.colors
    check(f.fxGroups and #f.fxGroups==14,"14 animation groups: frame 2, medallions 7, glow 1, rim light 1, glints 3")
    local allPlaying=true
    for _,g in ipairs(f.fxGroups) do if not (g.playing and g.plays==1 and g.handlers==nil and next(g.scripts)==nil) then allPlaying=false end end
    check(allPlaying,"every group plays once on show and has no script (nothing is driven by them)")
    check(r.live()==1,"the animations add no timer: only the 8 s hold")
    local enter,exit=f.animationGroups[1],f.animationGroups[2]
    local a,s=enter.animations[1],enter.animations[2]
    check(a.type=="Alpha" and a.SetFromAlphaArgs[1]==0 and a.SetToAlphaArgs[1]==1 and a.SetDurationArgs[1]==.18 and a.SetSmoothingArgs[1]=="OUT","frame fades in 0 to 1 over .18 s")
    check(s.type=="Scale" and s.SetScaleFromArgs[1]==.96 and s.SetScaleToArgs[1]==1 and s.SetDurationArgs[1]==.18 and s.SetOriginArgs[1]=="CENTER","frame scales .96 to 1 from the centre")
    a=exit.animations[1]
    check(exit.SetToFinalAlphaArgs[1]==true and a.SetStartDelayArgs[1]==HOLD-.3 and a.SetDurationArgs[1]==.25 and a.SetFromAlphaArgs[1]==1 and a.SetToAlphaArgs[1]==0,"frame fades out in the last 0.3 s of the hold and stays out")
    check(HOLD-.3+.25<HOLD,"the fade ends before the hide timer")
    -- The medallion only fades in: no scale, so it is never larger than its slot, and no delay, so it is never shown early.
    for _,region in ipairs({f.medallion,f.medals[1],f.medals[2],f.medals[3],f.discs[1],f.discs[2],f.discs[3]}) do
        local g=region.animationGroups[1]
        local fade=g.animations[1]
        check(#region.animationGroups==1 and #g.animations==1 and fade.type=="Alpha" and fade.SetFromAlphaArgs[1]==0 and fade.SetToAlphaArgs[1]==1 and fade.SetDurationArgs[1]==.20 and fade.SetStartDelayArgs==nil,"a region fades in 0 to 1 over .2 s with no scale and no delay")
    end
    local glow=f.glow.animationGroups[1]
    check(glow.SetToFinalAlphaArgs[1]==true and glow.animations[1].SetStartDelayArgs[1]==.10 and glow.animations[1].SetToAlphaArgs[1]==.9 and glow.animations[2].SetFromAlphaArgs[1]==.9 and glow.animations[2].SetToAlphaArgs[1]==.35 and glow.animations[2].SetDurationArgs[1]==.80,"glow 0 to .9 then rests at .35")
    check(f.glow.texture:find("LedgerGlow.tga",1,true) and f.glow.SetBlendModeArgs[1]=="ADD" and f.glow.vertexColor[1]==C.reward[1] and f.glow.width==128 and f.glow.height==128,"glow: LedgerGlow, ADD, gold, 128 square")
    check(f.glow.points[1][1]=="CENTER" and f.glow.points[1][2]==f.medallion,"glow centred on the medallion")
    check(f.glow.SetAlphaArgs[1]==.35,"the glow rests at .35")
    local rim=f.rimLight.animationGroups[1]
    check(rim.SetToFinalAlphaArgs[1]==true and rim.animations[1].SetStartDelayArgs[1]==.10 and rim.animations[1].SetDurationArgs[1]==.20 and rim.animations[1].SetFromAlphaArgs[1]==0 and rim.animations[1].SetToAlphaArgs[1]==1,"rim light flashes 0 to 1 with the glow")
    check(rim.animations[2].SetOrderArgs[1]==2 and rim.animations[2].SetFromAlphaArgs[1]==1 and rim.animations[2].SetToAlphaArgs[1]==.25 and rim.animations[2].SetDurationArgs[1]==.80 and #f.rimLight.animationGroups==1,"then rests at .25")
    local clip=false
    for _,child in ipairs(f.children) do if child.SetClipsChildrenArgs then clip=true end end
    check(f.sweep==nil and f.shineWidth==nil and not clip,"no sweep texture or clip frame")
    check(#f.glints==3,"three glints")
    local delays={.30,.45,.60}
    for i,glint in ipairs(f.glints) do
        local g=glint.animationGroups[1]
        check(glint.width==18 and glint.height==18 and glint.SetAlphaArgs[1]==0 and #glint.children==2,"glint: 18 px frame of two crossed arms, hidden at rest")
        check(g.SetToFinalAlphaArgs[1]==true and g.animations[2].SetStartDelayArgs[1]==delays[i] and g.animations[2].SetScaleFromArgs[1]==.2 and g.animations[2].SetScaleToArgs[1]==1 and g.animations[2].SetDurationArgs[1]==.15,"glint "..i.." scales .2 to 1 at its delay")
        check(g.animations[3].SetOrderArgs[1]==2 and g.animations[3].SetDurationArgs[1]==.20 and g.animations[3].SetToAlphaArgs[1]==0,"glint "..i.." fades out in .20 s")
        check(glint.points[1][2]==f.glow and glint.points[1][1]=="CENTER","glint anchored to the glow")
    end
    check(f.glints[1].points[1][4]==28 and f.glints[1].points[1][5]==26 and f.glints[2].points[1][4]==-30 and f.glints[3].points[1][5]==-22,"glint offsets")
    check(f.SetAlphaArgs[1]==1,"frame alpha is 1 when playing")
    r.advance(HOLD)
    local stopped=true
    for _,g in ipairs(f.fxGroups) do if g.playing or g.stops<2 then stopped=false end end
    check(r.title()==nil and stopped,"hiding stops every group")
    check(f.glow.SetAlphaArgs[1]==.35 and f.SetAlphaArgs[1]==1,"back to the still banner")
    r.advance(30)
    r.report("palette")
    r.advance(1)
    check(r.title()=="True Colors","next banner")
    local replayed=true
    for _,g in ipairs(f.fxGroups) do if g.plays~=2 or not g.playing then replayed=false end end
    check(replayed,"the next banner replays from the start")
end

-- The glow follows the medallion slot in a summary.
do
    local r=login{prefs=seen()}
    r.report("testBanner")
    r.enter()
    local f=r.frame()
    check(r.title()=="2 achievements earned" and f.glow.width==176 and f.glow.height==128 and f.glow.points[1][2]==f and f.glow.points[1][3]=="LEFT" and f.glow.points[1][4]==68,"summary glow: 176 x 128 on the slot centre")
    check(#f.glow.points==1,"one anchor after the move")
end

-- A pulled-back banner stops its groups and replays when it returns, without a second sound.
do
    local r=login{prefs=seen()}
    r.report("testBanner")
    r.enter()
    local f=r.frame()
    r.advance(1)
    r.p.BlacklistBanner.showLive("Chromie","Griefing")
    local playing=false
    for _,g in ipairs(f.fxGroups) do if g.playing then playing=true end end
    check(r.title()==nil and not playing,"pull-back stops the groups")
    r.p.BlacklistBanner.hideLive()
    r.advance(.5)
    check(r.title()=="2 achievements earned" and f.fxGroups[1].playing and f.fxGroups[1].plays==2 and #r.sounds==1,"returns with a fresh animation, silent")
end

-- No animation API: the banner is still shown, hidden and counted once, with a still glow.
do
    local r=login{prefs=seen(),env=function(e)
        local create=e.CreateFrame
        e.CreateFrame=function(kind,name,...)
            local f=create(kind,name,...)
            if name=="WhowhoAchievementBanner" then f.CreateAnimationGroup=false end
            return f
        end
    end}
    local count=0
    local mark=r.p.Achievements.markAnnounced
    r.p.Achievements.markAnnounced=function(...) count=count+1; return mark(...) end
    r.report("testBanner")
    r.enter()
    local f=r.frame()
    check(r.title()=="2 achievements earned" and f.fxGroups==nil and count==2 and #r.sounds==1,"no animation API: shown, announced once each, one sound")
    check(f.glow.SetAlphaArgs[1]==.35 and f.rimLight.SetAlphaArgs[1]==.25 and f.glints[1].SetAlphaArgs[1]==0,"a still glow and rim, no glints")
    r.advance(HOLD)
    check(r.title()==nil,"hidden by the hold timer")
    r.advance(30)
    check(r.live()==0,"no timer left")
end

-- A group call that throws mid-way (create or Play or Stop) never breaks the banner.
do
    local n=0
    local r=login{prefs=seen(),env=function(e)
        local create=e.CreateFrame
        e.CreateFrame=function(kind,name,...)
            local f=create(kind,name,...)
            if name=="WhowhoAchievementBanner" then
                local make=f.CreateAnimationGroup
                f.CreateAnimationGroup=function(self) n=n+1; if n==2 then error("no more groups") end return make(self) end
            end
            return f
        end
    end}
    r.enter()
    check(r.title()=="Thanks for Sticking Around" and r.frame().fxGroups==nil and r.announced(THANKS)==true and #r.sounds==1,"a throwing group create leaves a still banner")
    r.advance(HOLD)
    check(r.title()==nil,"and it still hides")

    local p=login{prefs=seen()}
    p.enter()
    local f=p.frame()
    p.advance(HOLD)
    f.fxGroups[5].Play=function() error("play failed") end
    p.advance(30)
    p.report("palette")
    p.advance(1)
    check(p.title()=="True Colors" and p.announced("whowho.true-colors")==true and #p.sounds==2,"a throwing Play still shows the banner, once")
    local stopped=true
    for _,g in ipairs(f.fxGroups) do if g.playing and g~=f.fxGroups[5] then stopped=false end end
    check(stopped and f.SetAlphaArgs[1]==1 and f.glow.SetAlphaArgs[1]==.35,"a failed Play leaves the still banner")
    p.advance(HOLD)
    check(p.title()==nil,"and it still hides")

    local s=login{prefs=seen()}
    s.enter()
    f=s.frame()
    f.fxGroups[2].Stop=function() error("stop failed") end
    s.advance(HOLD)
    check(s.title()==nil,"a throwing Stop still hides the banner")
    s.advance(30)
    s.report("palette")
    s.advance(1)
    check(s.title()=="True Colors","and the queue goes on")
end

-- Settle: unlocks of one burst reach an idle slot together and make one summary; a lone unlock shows alone after the delay.
do
    local function idle()
        local r=login{prefs=seen()}
        r.enter()
        r.advance(HOLD+31)
        return r
    end
    local r=idle()
    local before=#r.sounds
    r.p.Achievements.reportAll({{kind="testBanner",region=3},{kind="testSound",region=3},{kind="palette",region=3}})
    check(r.title()==nil and r.announced(BANNER)==false and r.live()==1,"an idle slot waits one settle timer")
    local settle
    for _,t in ipairs(r.timers) do if not t.cancelled and not t.fired then settle=t end end
    check(settle and settle.delay==1,"the settle delay is 1 s")
    r.advance(.9)
    check(r.title()==nil,"nothing before the settle delay ends")
    r.advance(.1)
    check(r.title()=="3 achievements earned","a burst of three becomes one summary")
    check(#r.sounds==before+1 and r.announced(BANNER)==true and r.announced(SOUND)==true and r.announced("whowho.true-colors")==true,"one sound, all three announced")
    check(r.live()==1,"then the 8 s hold only")
    r.advance(HOLD)
    r.advance(30)
    check(r.title()==nil and r.live()==0,"nothing follows: no unlock was left behind")

    local one=idle()
    before=#one.sounds
    one.report("palette")
    check(one.title()==nil and one.announced("whowho.true-colors")==false and #one.sounds==before,"a lone unlock also settles first")
    one.advance(1)
    check(one.title()=="True Colors" and #one.sounds==before+1,"and then shows alone")

    -- A second unlock during the settle joins it with no second timer.
    local two=idle()
    two.report("palette")
    two.report("testBanner")
    check(two.live()==1,"one settle timer for the whole burst")
    two.advance(1)
    check(two.title()=="2 achievements earned","a late arrival within the settle joins")

    -- Stale callback: the fired settle timer does nothing when it runs again.
    local s=idle()
    s.report("palette")
    local t
    for _,x in ipairs(s.timers) do if not x.cancelled and not x.fired then t=x end end
    s.advance(1)
    check(s.title()=="True Colors" and s.live()==1,"settled")
    local sounds=#s.sounds
    t.cb()
    check(s.title()=="True Colors" and s.live()==1 and #s.sounds==sounds,"a stale settle callback does nothing")
    s.advance(HOLD)
    check(s.title()==nil,"the banner still hides on time")

    -- Zoning during the settle: the banner waits for the world, then shows once with the whole burst.
    local z=idle()
    z.report("palette")
    z.s:event("PLAYER_LEAVING_WORLD")
    z.report("testBanner")
    z.advance(1)
    check(z.title()==nil and z.live()==0,"settle ended while away: held without a timer")
    z.enter()
    check(z.title()=="2 achievements earned" and z.live()==1,"shown after entering, as one summary")

    -- A Blacklist alert during the settle: held behind it, then shown.
    local b=idle()
    b.report("palette")
    b.p.BlacklistBanner.showLive("Chromie","Griefing")
    b.advance(1)
    check(b.title()==nil,"the alert wins over the settle")
    b.p.BlacklistBanner.hideLive()
    b.advance(.5)
    check(b.title()=="True Colors","shown once the alert is gone")

    -- A burst arriving while blocked starts no settle timer.
    local c=idle()
    c.combat=true
    c.report("palette"); c.report("testBanner")
    check(c.live()==0,"combat: no settle timer")
    c.combat=false
    c.s:event("PLAYER_REGEN_ENABLED")
    check(c.title()=="2 achievements earned","the held burst shows as one summary after combat")
end

-- Effects never break the banner: a throwing Stop cannot leave the frame faded out, and a failing static piece leaves a plain banner.
do
    local r=login{prefs=seen()}
    r.enter()
    local f=r.frame()
    f.fxGroups[2].Stop=function() error("stop failed") end
    f.fxGroups[3].Stop=function() error("stop failed") end
    f:SetAlpha(0)
    f.glow:SetAlpha(.9)
    f.rimLight:SetAlpha(1)
    local before={}
    for i,g in ipairs(f.fxGroups) do before[i]=g.stops end
    r.p.AchievementBannerFx.stop(f)
    check(f.SetAlphaArgs[1]==1 and f.glow.SetAlphaArgs[1]==.35 and f.rimLight.SetAlphaArgs[1]==.25,"rest alpha restored before any Stop")
    local stopped=true
    for i,g in ipairs(f.fxGroups) do if i~=2 and i~=3 and g.stops~=before[i]+1 then stopped=false end end
    check(stopped,"a throwing Stop does not skip the other groups")

    local plain=login{prefs=seen()}
    local create=plain.e.CreateFrame
    plain.e.CreateFrame=function(...)
        local frame=create(...)
        local make=frame.CreateTexture
        frame.CreateTexture=function(...)
            local texture=make(...)
            texture.SetBlendMode=function() error("blend failed") end
            return texture
        end
        return frame
    end
    plain.enter()
    local g=plain.frame()
    check(plain.title()=="Thanks for Sticking Around" and plain.announced(THANKS)==true and #plain.sounds==1,"a failing static effect piece still shows, announces and plays")
    check(g.glow==nil and g.fxGroups==nil and g.interior and g.rim,"the effects are off, the frame stays")
    plain.advance(HOLD)
    check(plain.title()==nil,"it still hides")
    plain.advance(30)
    plain.report("testBanner"); plain.report("testSound")
    plain.advance(1)
    check(plain.title()=="2 achievements earned","and the next summary shows")
end

-- The rim light is drawn one sublevel above the rim, in the same layer.
do
    local sub={}
    local r=login{prefs=seen(),env=function(e)
        local create=e.CreateFrame
        e.CreateFrame=function(kind,name,...)
            local f=create(kind,name,...)
            if name=="WhowhoAchievementBanner" then
                local make=f.CreateTexture
                f.CreateTexture=function(self,n,layer,inherits,level)
                    local t=make(self,n,layer,inherits,level)
                    sub[t]=level
                    return t
                end
            end
            return f
        end
    end}
    r.enter()
    local f=r.frame()
    check(sub[f.rimLight]==1 and sub[f.rim]==nil and f.rimLight.layer==f.rim.layer,"rim light is sublevel 1 of the rim layer")
end

-- Opacity: fixed 90 % whatever the Alerts slider says; plain lettering, constant 1,-1 offset.
do
    local r=login{prefs=seen{bannerOpacity=50}}
    r.enter()
    local f,B=r.frame(),r.p.BlacklistBanner
    local function plain()
        for _,label in ipairs({f.caption,f.title,f.rule,f.hint}) do
            if label.shadowColor[4]~=0 or label.shadowOffset[1]~=1 or label.shadowOffset[2]~=-1 then return false end
        end
        return true
    end
    check(f.interior.SetAlphaArgs[1]==.9 and plain(),"a saved 50 % slider does not touch it: interior .9, plain lettering")
    check(f.rim.SetAlphaArgs==nil and f.rimLight.SetAlphaArgs[1]==.25 and f.medallion.SetAlphaArgs==nil,"only the interior has an alpha")
    for _,value in ipairs({30,50,71,72,100}) do
        B.setOpacity(value)
        check(f.interior.SetAlphaArgs[1]==.9 and plain(),value.." %: the slider never reaches the achievement banner")
    end
    check(r.title()~=nil and not B.liveShown() and not B.testShown(),"a shown achievement banner is neither a live nor a test alert")
    r.advance(HOLD)
    r.advance(30)
    r.report("palette")
    r.advance(1)
    check(r.title()=="True Colors","the next achievement is not held by its own banner")
end

-- Click: left opens the window on the Achievements page and ends the banner like its hold; other buttons are ignored (right: see the next block).
do
    local function rig(o)
        local r=login(o)
        local S=r.p.Shell
        r.opened,r.sections=0,{}
        S.Open=o and o.open or function() r.opened=r.opened+1 end
        S.RefreshAchievements=function() end
        S.SetSection=function(section) r.sections[#r.sections+1]=section end
        r.click=function(button) r.frame().pointerOver=true; r.frame().scripts.OnMouseUp(r.frame(),button or "LeftButton") end
        return r
    end
    local r=rig{prefs=seen()}
    r.enter()
    local f=r.frame()
    r.click("MiddleButton")
    check(r.title()=="Thanks for Sticking Around" and r.opened==0 and #r.sections==0,"other buttons are ignored")
    r.report("testBanner")
    r.click()
    check(r.opened==1 and r.sections[1]=="achievements" and #r.sections==1,"left click opens the window on the Achievements section")
    check(r.title()==nil and not f:IsShown(),"the banner is hidden by the click")
    check(r.announced(THANKS)==true and #r.sounds==1,"nothing re-announced or replayed")
    local gap
    for _,t in ipairs(r.timers) do if not t.cancelled and not t.fired then gap=t end end
    check(r.live()==1 and gap and gap.delay==30,"the hold timer is cancelled and the 30 s gap runs")
    r.advance(29.9)
    check(r.title()==nil,"the next banner waits out the gap")
    r.advance(.1)
    check(r.title()=="False Alarm","the queued banner follows after the gap")
    r.click()
    check(r.opened==2,"the next banner is clickable too")
    r.advance(40)
    check(r.title()==nil and r.live()==0 and #r.sounds==2,"queue drained, nothing shown twice")
    f.scripts.OnMouseUp(f,"LeftButton")
    check(r.opened==2 and r.live()==0,"a click on a hidden banner does nothing")
end

-- Right click: ends the banner like its hold and opens nothing; the gap and the queue go on; only over the banner.
do
    local r=login{prefs=seen()}
    r.enter()
    local S=r.p.Shell
    local opened=0
    S.Open=function() opened=opened+1 end
    r.report("testBanner")
    r.report("falseAlarm")
    local f=r.frame()
    check(r.title()=="Thanks for Sticking Around","the first banner shows")
    f.pointerOver=false
    f.scripts.OnMouseUp(f,"RightButton")
    check(r.title()~=nil,"a right release outside the banner does nothing")
    local hold
    for _,t in ipairs(r.timers) do if not t.cancelled and not t.fired then hold=t end end
    f.pointerOver=true
    f.scripts.OnMouseUp(f,"RightButton")
    check(r.title()==nil and not f:IsShown() and opened==0,"a right click hides it and opens no window")
    check(hold.cancelled==true,"the hold timer is cancelled")
    hold.cb()
    check(r.title()==nil and r.live()==1,"a stale hold callback does nothing: the gap still runs")
    r.advance(29.9)
    check(r.title()==nil,"the next banner waits out the gap")
    r.advance(.1)
    check(r.title()=="False Alarm","the next queued banner shows after the gap")
    f.scripts.OnMouseUp(f,"RightButton")
    check(r.title()==nil and opened==0,"and can be dismissed too")
    r.advance(40)
    check(r.live()==0 and r.title()==nil,"nothing left over")
    f.scripts.OnMouseUp(f,"RightButton")
    check(r.live()==0,"a right click on a hidden banner does nothing")
end

-- Click on a summary, in combat, with the real window closed then open, and with the page or the shell missing.
do
    local q=login{prefs=seen()}
    q.report("testBanner"); q.report("testSound")
    q.enter()
    local S=q.p.Shell
    local sections={}
    S.RefreshAchievements=function() end
    S.SetSection=function(section) sections[#sections+1]=section end
    check(q.title()=="3 achievements earned","summary on screen")
    q.combat=true
    q.frame().pointerOver=true
    q.frame().scripts.OnMouseUp(q.frame(),"LeftButton")
    check(S.window and S.window:IsShown() and sections[1]=="achievements","summary click opens the real window in combat, from closed")
    check(q.title()==nil and q.announced(BANNER)==true,"summary ended, still announced")
    local w=S.window
    q.combat=false
    q.advance(40)
    q.report("palette")
    q.advance(1.5)
    check(q.title()=="True Colors" and w:IsShown(),"a later banner shows over the open window")
    q.frame().pointerOver=true
    q.frame().scripts.OnMouseUp(q.frame(),"LeftButton")
    check(w:IsShown() and #sections==2,"click with the window already open keeps it open")

    local n=login{prefs=seen()}
    n.enter()
    local S2=n.p.Shell
    local noPage=0
    S2.Open=function() end; S2.RefreshAchievements=nil; S2.SetSection=function() noPage=noPage+1 end
    n.frame().pointerOver=true
    n.frame().scripts.OnMouseUp(n.frame(),"LeftButton")
    check(n.title()==nil and noPage==0,"no Achievements page: the window just opens, no section set, banner ends")
    local t=login{prefs=seen()}
    t.enter()
    local S3,opens,sectionReports=t.p.Shell,0,{}
    t.s.errorHandler=function(err) sectionReports[#sectionReports+1]=err end
    S3.Open=function() opens=opens+1 end; S3.RefreshAchievements=function() end; S3.SetSection=function() error("section broke") end
    t.frame().pointerOver=true
    t.frame().scripts.OnMouseUp(t.frame(),"LeftButton")
    check(t.title()==nil and opens==1,"a throwing SetSection still ends the banner, window open")
    check(#sectionReports==1 and tostring(sectionReports[1]):find("section broke",1,true),"a throwing SetSection is reported once")
    -- The banner is over before the window opens: an interrupt raised by Open finds nothing to pull back.
    local e=login{prefs=seen()}
    e.enter()
    local ef,hiddenAtOpen=e.frame()
    e.p.Shell.Open=function() hiddenAtOpen=not ef:IsShown(); e.p.AchievementBanner.interrupt() end
    e.p.Shell.RefreshAchievements=function() end; e.p.Shell.SetSection=function() end
    ef.pointerOver=true
    ef.scripts.OnMouseUp(ef,"LeftButton")
    check(hiddenAtOpen==true and e.title()==nil,"the banner is gone before Open runs; a re-entrant interrupt re-shows nothing")
    -- Release off the banner (dragged away): nothing happens, the banner stays.
    local d=login{prefs=seen()}
    d.enter()
    local dOpens=0
    d.p.Shell.Open=function() dOpens=dOpens+1 end
    d.frame().pointerOver=false
    d.frame().scripts.OnMouseUp(d.frame(),"LeftButton")
    check(dOpens==0 and d.title()~=nil,"a release off the banner does nothing")
    -- An unreadable hover (IsMouseOver throws or returns nil) counts as not over the banner.
    for _,reader in ipairs({function() error("hover broke") end,function() return nil end}) do
        local u=login{prefs=seen()}
        u.enter()
        local uOpens=0
        u.p.Shell.Open=function() uOpens=uOpens+1 end
        local uf=u.frame()
        uf.IsMouseOver=reader
        uf.scripts.OnMouseUp(uf,"LeftButton")
        check(uOpens==0 and u.title()~=nil and uf:IsShown(),"an unreadable hover leaves the banner shown and the window closed")
    end
    local m=login{prefs=seen()}
    m.enter()
    local openReports={}
    m.s.errorHandler=function(err) openReports[#openReports+1]=err end
    m.p.Shell.Open=function() error("open failed") end
    m.p.Shell.RefreshAchievements=function() end; m.p.Shell.SetSection=function() error("no") end
    m.frame().pointerOver=true
    m.frame().scripts.OnMouseUp(m.frame(),"LeftButton")
    check(m.title()==nil,"a failing open still ends the banner")
    check(#openReports==1 and tostring(openReports[1]):find("open failed",1,true),"a failing open is reported once")
    local k=login{prefs=seen()}
    k.enter()
    k.p.Shell=nil
    k.frame().pointerOver=true
    k.frame().scripts.OnMouseUp(k.frame(),"LeftButton")
    check(k.title()==nil,"no shell: nothing breaks, banner ends")
end

-- French.
do
    local r=login{locale="frFR"}
    r.enter()
    local f=r.frame()
    check(f.caption:GetText()=="Succès obtenu" and f.title:GetText()=="Merci d’être resté","French caption and title")
    local q=login{locale="frFR",prefs=seen()}
    q.report("testBanner"); q.report("testSound")
    q.enter()
    check(q.title()=="3 succès obtenus" and q.frame().hint:GetText()=="Voir l’onglet succès.","French summary title and hint")
end

-- German fits: the one-line texts in their slot, the rule in its two lines.
do
    local function oneLine(label,what) check(label:GetUnboundedStringWidth()<=label:GetWidth(),"German "..what.." fits: "..label:GetText()) end
    local r=login{locale="deDE"}
    r.enter()
    local f=r.frame()
    check(f.caption:GetText()==r.p.L("Achievement earned"),"German caption")
    oneLine(f.caption,"caption"); oneLine(f.title,"title")
    check(f.rule:GetStringHeight()<=2*math.ceil(select(2,f.rule:GetFont())*1.3),"German rule fits two lines: "..f.rule:GetText())
    local q=login{locale="deDE",prefs=seen()}
    q.report("testBanner"); q.report("testSound")
    q.enter()
    local g=q.frame()
    check(q.title()==q.p.L("%d achievements earned",3),"German summary title")
    oneLine(g.title,"summary title"); oneLine(g.hint,"summary hint")
end

-- UIParent hidden (Alt+Z, cinematic): nothing shows, is announced or plays until it is visible again.
do
    local r=login{prefs=seen()}
    r.enter()
    r.advance(HOLD+31)
    local before=#r.sounds
    r.e.UIParent:Hide()
    r.report("testBanner")
    r.advance(5)
    check(r.title()==nil and r.announced(BANNER)==false and #r.sounds==before,"UIParent hidden: not shown, not announced, no sound")
    r.e.UIParent:Show()
    r.advance(.5)
    check(r.title()=="False Alarm" and r.announced(BANNER)==true and #r.sounds==before+1,"UIParent shown: shows once with one sound")
    r.advance(HOLD)
    check(r.title()==nil and #r.sounds==before+1,"and is not repeated")
end

-- A poll or settle timer live at the world entry does not show before LOADING_SCREEN_DISABLED.
do
    for _,kind in ipairs({"poll","settle"}) do
        local r=login{prefs=seen()}
        r.enter()
        local before=#r.sounds
        r.advance(HOLD+31)
        if kind=="poll" then r.e.UIParent:Hide() end
        r.report("testBanner")
        if kind=="poll" then r.e.UIParent:Show() end
        check(r.live()==1 and r.title()==nil,kind..": a timer is pending")
        r.s:event("PLAYER_LEAVING_WORLD"); r.pew()
        r.advance(2)
        check(r.title()==nil and r.announced(BANNER)==false and r.live()==1,kind..": held across the entry, only the fallback runs")
        r.s:event("LOADING_SCREEN_DISABLED")
        r.advance(.5)
        check(r.title()=="False Alarm" and r.announced(BANNER)==true and #r.sounds==before+1,kind..": shown once the loading screen ends")
    end
    -- The event cannot be registered: the entry itself releases the hold.
    local r=login{prefs=seen(),env=function(e)
        local create=e.CreateFrame
        e.CreateFrame=function(...)
            local f=create(...)
            local register=f.RegisterEvent
            f.RegisterEvent=function(self,event)
                if event=="LOADING_SCREEN_DISABLED" then error("cannot register") end
                return register(self,event)
            end
            return f
        end
    end}
    r.pew()
    r.advance(15+HOLD+31)
    r.report("testBanner")
    r.s:event("PLAYER_LEAVING_WORLD"); r.pew()
    r.advance(1)
    check(r.title()=="False Alarm","no event API: the entry releases a pending banner")
end

-- An entry without a leaving event (idle) still holds a new unlock until the loading screen ends.
do
    local r=login{prefs=seen()}
    r.enter()
    r.advance(HOLD+31)
    r.pew()
    r.report("testBanner")
    r.advance(2)
    check(r.title()==nil and r.announced(BANNER)==false,"entry without leaving: held until the loading screen ends")
    r.s:event("LOADING_SCREEN_DISABLED")
    r.advance(1)
    check(r.title()=="False Alarm" and r.announced(BANNER)==true,"shown at LOADING_SCREEN_DISABLED")
end

-- An unreadable screen height puts the banner a fixed 24 down.
do
    local r=login{prefs=seen(),env=function(e) e.UIParent.GetHeight=function() return nil end end}
    r.enter()
    check(r.title()=="Thanks for Sticking Around","the banner still shows")
    local _,_,_,_,y=r.frame():GetPoint()
    check(y==-24,"an unreadable screen height puts the banner 24 down")
    local t=login{prefs=seen(),env=function(e) e.UIParent.GetHeight=function() return 1000 end end}
    t.enter()
    local _,_,_,_,y2=t.frame():GetPoint()
    check(y2==-30,"control: a readable height of 1000 gives 3% down")
end

print(string.format("RESULT achievement-banner %d passed 0 failed",count))
