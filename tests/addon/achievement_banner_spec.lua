-- Achievement unlock banner: queue, timing, holds (world, combat, notice, Blacklist), sound, reload and stale timers.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local THANKS,BANNER,SOUND="whowho.thanks","whowho.test-banner","whowho.test-sound"

-- One login with a virtual clock. o: prefs, ach (saved achievements), combat, noTimer, soundError, noSound, locale,
-- loggedIn (already in the world), env (hook run on the environment before the addon loads).
local function login(o)
    o=o or {}
    local p,s,e=H.fresh(root,o.prefs,{484,800},{region=3,time=1000})
    local rig={now=0,timers={},sounds={},combat=o.combat==true,p=p,s=s,e=e}
    e.InCombatLockdown=function() return rig.combat end
    if o.noTimer then
        e.C_Timer={}
    else
        e.C_Timer={NewTimer=function(delay,cb)
            local t={due=rig.now+delay,cb=cb,delay=delay}
            function t:Cancel() self.cancelled=true end
            rig.timers[#rig.timers+1]=t
            return t
        end}
    end
    if not o.noSound then
        e.C_Sound={PlaySoundWithOptions=function(options)
            rig.sounds[#rig.sounds+1]=options
            if o.soundError then error("sound failed") end
        end}
    end
    if o.locale then e.GetLocale=function() return o.locale end end
    if o.loggedIn then e.IsLoggedIn=function() return true end end
    if o.env then o.env(e) end
    e.WhowhoAchievementDB=o.ach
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
    function rig.enter() s:event("PLAYER_ENTERING_WORLD") end
    function rig.report(kind) p.Achievements.report({kind=kind,region=3}) end
    function rig.announced(id)
        local row=e.WhowhoAchievementDB.regions[3].earned[id]
        return row and row.announced
    end
    return rig
end
local function seen(prefs) prefs=prefs or {}; prefs.newLookNoticeSeen=true; return prefs end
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
    check(f.EnableMouseArgs and f.EnableMouseArgs[1]==false and f.SetMovableArgs==nil,"click-through and fixed")
    check(f.caption:GetText()=="Achievement earned","caption")
    check(f.medallion.texture=="Interface\\AddOns\\WhoWho\\Media\\Achievement-general-thank-you.tga","medallion art from the catalog path")
    check(f.width==400 and f.medallion.width==68 and f.medallion.height==68,"400 wide with a 68 px medallion")
    local point,anchor,relative,x,y=f:GetPoint()
    check(point=="TOP" and anchor==r.e.UIParent and relative=="TOP" and x==0 and y==-96,"top center, 12% of the screen height down")
end

-- Timing: 3 s per banner, 30 s gap, in unlock order; a duplicate id queues once.
do
    local r=login{prefs=seen()}
    r.enter()
    r.report("testBanner"); r.report("testSound")
    r.p.AchievementBanner.enqueue(BANNER)
    check(r.title()=="Thanks for Sticking Around","the first banner is on screen")
    r.advance(2.9)
    check(r.title()=="Thanks for Sticking Around","still shown at 2.9 s")
    r.advance(.1)
    check(r.title()==nil,"hidden after 3 s")
    local gap
    for _,t in ipairs(r.timers) do if not t.cancelled and not t.fired then gap=t end end
    check(gap and gap.delay==30,"a 30 s gap timer is armed after the banner")
    r.advance(29.9)
    check(r.title()==nil,"still in the 30 s gap")
    r.advance(.1)
    check(r.title()=="False Alarm","the second banner follows the gap")
    check(r.announced(BANNER)==true and r.announced(SOUND)==false,"only the shown one is announced")
    r.advance(33.5)
    check(r.title()=="Is This Thing On?","third in order")
    r.advance(33.5)
    check(r.title()==nil and #r.sounds==3,"queue drained, one sound each (duplicate ignored)")
    check(r.announced(SOUND)==true,"third announced")
    r.advance(10)
    check(r.live()==0,"no timer left after the queue drains")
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
    t.enter()
    check(t.title()=="Thanks for Sticking Around" and t.announced(THANKS)==true,"a throwing sound module still shows")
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
    local api=r.e.C_Timer
    r.e.C_Timer={NewTimer=function(delay,cb) return {Cancel=function() end,delay=delay,cb=cb} end}
    r.p.AchievementBanner.enqueue(BANNER)
    check(r.title()=="Thanks for Sticking Around","a refused banner is kept and shown first once timers work")
    r.e.C_Timer=api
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
    c.advance(34)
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
    check(r.title()=="Thanks for Sticking Around","shown without waiting for a loading screen")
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
    r.enter()
    r.report("testBanner"); r.report("testSound")
    check(named==1,"one build attempt, not one per unlock")
    check(r.frame()==nil and r.live()==0 and r.announced(THANKS)==false and #r.sounds==0,"nothing shown, announced or armed")
end

-- Zoning: nothing starts between leaving and entering; a banner is neither dropped nor repeated.
do
    local r=login()
    r.enter()
    r.s:event("PLAYER_LEAVING_WORLD")
    r.advance(33.5)
    check(r.title()==nil,"the banner timer ended during zoning")
    r.report("testBanner")
    check(r.title()==nil and r.announced(BANNER)==false,"no banner between leaving and entering")
    r.enter()
    check(r.title()=="False Alarm","shown after entering")
    r.enter()
    r.advance(.5)
    check(#r.sounds==2 and r.title()=="False Alarm","entering again duplicates nothing")
    r.advance(3)
    check(r.title()==nil and #r.sounds==2,"each banner shown once")
end

-- Blacklist alerts win: held while one is visible, resumed after; one on screen pulls the banner back.
do
    local r=login{prefs=seen()}
    r.enter()
    r.advance(34)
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
    r.advance(33.5)
    check(r.title()==nil and r.live()==0,"drained")
end

-- Order after a pull-back: the pulled banner returns first, the queue behind it keeps its order.
do
    local r=login{prefs=seen()}
    r.enter()
    r.report("testBanner"); r.report("testSound")
    r.p.BlacklistBanner.showLive("Chromie","Griefing")
    check(r.title()==nil,"pulled back")
    r.p.BlacklistBanner.hideLive()
    r.advance(.5)
    check(r.title()=="Thanks for Sticking Around","the pulled banner is first again")
    r.advance(33.5)
    check(r.title()=="False Alarm","then the next queued")
    r.advance(33.5)
    check(r.title()=="Is This Thing On?","then the last")
    check(#r.sounds==3,"one sound each")
end

-- A Blacklist alert during the gap neither shortens nor restarts it.
do
    local r=login{prefs=seen()}
    r.enter()
    r.advance(3)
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
    r.advance(34)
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
    r.advance(34)
    r.report("testBanner")
    local hold
    for _,t in ipairs(r.timers) do if not t.cancelled and not t.fired then hold=t end end
    check(hold and hold.delay==3,"a 3 s hold timer is armed")
    r.p.BlacklistBanner.showLive("Chromie","Griefing")
    check(hold.cancelled==true,"pulling the banner back cancels its timer")
    hold.cb()
    check(r.title()==nil and r.live()==1,"the stale callback does nothing (one poll timer only)")
    r.p.BlacklistBanner.hideLive()
    r.advance(.5)
    check(r.title()=="False Alarm","queue unaffected")
    r.advance(34)
    -- Pulled back while zoning: no timer is armed to replace the hold, so the cancel must come from the pull.
    r.report("testSound")
    local armed
    for _,t in ipairs(r.timers) do if not t.cancelled and not t.fired then armed=t end end
    r.s:event("PLAYER_LEAVING_WORLD")
    r.p.BlacklistBanner.showLive("Chromie","Griefing")
    check(armed.cancelled==true and r.live()==0 and r.title()==nil,"a pulled banner leaves no timer behind")
    armed.cb()
    check(r.title()==nil and r.live()==0,"its late callback does nothing")
    r.advance(33.5)
    check(r.live()==0,"clean")
end

-- The new-look notice goes first; banners wait until it closes.
do
    local r=login{prefs={scale=1,minimapAngle=100}}
    local notice=r.e.WhowhoPreviewNewLookNotice
    check(notice and notice:IsShown(),"the notice shows at login")
    r.enter()
    check(r.title()==nil and r.announced(THANKS)==false,"no banner behind the notice")
    r.advance(5)
    check(r.title()==nil and r.live()==1,"one poll timer while the notice is up")
    check(r.p.NewLookNotice.waiting()==true,"the notice is waiting")
    r.s:event("PLAYER_REGEN_ENABLED")
    check(r.title()==nil and r.live()==1,"an event during the poll leaves one poll timer")
    notice:Hide()
    check(r.p.NewLookNotice.waiting()==false,"closed notice is not waiting")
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
    local r=login{prefs={scale=1,minimapAngle=100},env=function(e) e.UISpecialFrames=nil end}
    local notice=r.e.WhowhoPreviewNewLookNotice
    check(not (notice and notice:IsShown()) and r.p.NewLookNotice.waiting()==false,"the notice failed and is not waiting")
    r.enter()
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
    check(r.p.NewLookNotice.waiting()==false,"no registered waiter ("..mode.."): the notice is not waiting")
    r.enter()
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
    check(r.title()=="Thanks for Sticking Around","an unarmed poll leaves the banner free to show")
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
    again.advance(33.5)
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
    check(calls==1,"one refresh for the banner shown")
    r.advance(33.5)
    check(calls==2,"one refresh per shown banner")
    r.p.Shell.RefreshAchievements=function() error("page broke") end
    r.advance(33.5)
    check(r.title()=="Is This Thing On?" and r.announced(SOUND)==true,"a failing hook breaks nothing")
    r.advance(40)
    r.report("palette")
    check(r.title()=="True Colors","an idle queue still shows the unlock when the hook fails")
end

-- Plaque identity: round gold-rimmed fill, warm field, text roles with fixed slots.
do
    local r=login{prefs=seen()}
    r.enter()
    local f,C=r.frame(),r.p.colors
    local function same(a,b) for i=1,#b do if math.abs(a[i]-b[i])>1e-9 then return false end end return #a==#b end
    check(f.fill.texture:find("LedgerRoundFill.tga",1,true) and f.rim.texture:find("LedgerRoundEdge.tga",1,true) and f.rimInner.texture:find("LedgerRoundEdge.tga",1,true),"round fill and edge, not the Blacklist chamfer")
    check(f.fill.sliceMargins[1]==32 and f.rim.sliceMargins[4]==32 and f.rimInner.sliceMargins[2]==32,"nine-slice margin 32")
    check(same(f.fill.vertexColor,{C.rewardField[1],C.rewardField[2],C.rewardField[3],.95}),"warm field at 95 %")
    check(same(f.rim.vertexColor,C.reward) and same(f.rimInner.vertexColor,{C.reward[1],C.reward[2],C.reward[3],.35}),"gold outer rim, inner rim at 35 %")
    check(f.rimInner.points[1][4]==4 and f.rimInner.points[1][5]==-4 and f.rimInner.points[2][4]==-4 and f.rimInner.points[2][5]==4,"inner rim inset 4 px")
    check(same(C.reward,{224/255,176/255,96/255,1}) and same(C.rewardField,{23/255,20/255,15/255,1}),"reward tokens")
    local m=f.medallion.points[1]
    check(m[1]=="LEFT" and m[4]==14 and m[5]==0,"medallion 14 px from the left, centred")
    check(f.caption.width==280 and f.caption.height==16 and f.caption.SetWordWrapArgs[1]==false and same(f.caption.textColor,C.reward),"caption: fixed 16 px slot, one line, gold")
    check(select(2,f.caption:GetFont())==12 and f.caption.points[1][4]==96 and f.caption.points[1][5]==-14,"caption: 12 px at (96,-14)")
    check(f.title.width==280 and f.title.height==26 and f.title.SetWordWrapArgs[1]==false and select(2,f.title:GetFont())==20 and same(f.title.textColor,C.text),"title: fixed 26 px slot, no wrap, Gelasio 20")
    check(f.title.points[1][2]==f.caption and f.title.points[1][3]=="BOTTOMLEFT" and f.title.points[1][5]==-2,"title 2 px under the caption")
    check(f.rule.width==280 and f.rule.SetWordWrapArgs[1]==true and f.rule.SetMaxLinesArgs[1]==2 and f.rule.justifyV=="TOP" and same(f.rule.textColor,C.muted),"rule: wraps to 2 lines, muted")
    check(select(2,f.rule:GetFont())==13 and f.rule.points[1][2]==f.title and f.rule.points[1][5]==-4,"rule: 13 px, 4 px under the title")
    check(f.rule:GetText()=="Use WhoWho 1.0.","the rule line shows under the title")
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
        r.advance(34)
        local f=r.frame()
        if lines~=nil then f.rule.GetNumLines=lines end
        r.p.AchievementBanner.enqueue(id)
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
    r.enter(); r.advance(34)
    local f=r.frame()
    f.rule.GetStringHeight=function() return 51 end
    r.p.AchievementBanner.enqueue(short)
    check(f.height==112,"three measured lines clamp to 2: 112 tall")
    r.advance(33.5)
    f.rule.GetNumLines=function() return nil end
    f.rule.GetStringHeight=function() return 0 end
    r.p.AchievementBanner.enqueue(mid)
    check(f.height==112,"no usable measure assumes 2 lines")
end

-- Caption fix: after Show every label is cleared, then set again, so the client lays it out.
do
    local r=login{prefs=seen()}
    r.enter()
    r.advance(34)
    local f=r.frame()
    local log={}
    local function wrap(node,name,tag)
        local orig=node[name]
        node[name]=function(self,v) log[#log+1]=tag..":"..tostring(v); return orig(self,v) end
    end
    wrap(f,"Show","Show")
    for _,key in ipairs({"caption","title","rule"}) do wrap(f[key],"SetText",key) end
    r.report("testBanner")
    local function at(entry,from) for i=from or 1,#log do if log[i]==entry then return i end end end
    local show=at("Show:nil")
    check(show~=nil,"the banner is shown")
    for _,key in ipairs({"caption","title","rule"}) do
        local clear=at(key..":",show)
        check(clear~=nil and at(key..":"..f[key]:GetText(),clear)~=nil,key.." is cleared then set again after Show")
    end
    check(f.caption:GetText()=="Achievement earned" and f.title:GetText()=="False Alarm","texts kept")
end

-- French.
do
    local r=login{locale="frFR"}
    r.enter()
    local f=r.frame()
    check(f.caption:GetText()=="Succès obtenu" and f.title:GetText()=="Merci d’être resté","French caption and title")
end

print(string.format("RESULT achievement-banner %d passed 0 failed",count))
