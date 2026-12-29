-- Update banner: shown once per new change log version on the achievement banner frame; click opens Settings > Change log.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local THANKS,BANNER="whowho.thanks","whowho.test-banner"
local HOLD,GRACE=8,15
local SETTLED={version=1,veteran=true,regions={[3]={earned={["whowho.new-chapter"]={at=1,announced=true},[THANKS]={at=1,announced=true}},keys={}}}}
local function copy(value)
    if type(value)~="table" then return value end
    local out={}
    for k,v in pairs(value) do out[k]=copy(v) end
    return out
end

-- One login on a virtual clock. o: prefs (a table is an older save), ach, locale, noTimer, top (hook run on the addon table before it loads).
local function login(o)
    o=o or {}
    local p,s,e=H.fresh(root,o.prefs,{484,800},{region=3,time=1000})
    local rig={now=0,timers={},sounds={},errors={},p=p,s=s,e=e}
    e.geterrorhandler=function() return function(err) rig.errors[#rig.errors+1]=err end end
    e.InCombatLockdown=function() return false end
    rig.timerApi={NewTimer=function(delay,cb)
        local t={due=rig.now+delay,cb=cb,delay=delay}
        function t:Cancel() self.cancelled=true end
        rig.timers[#rig.timers+1]=t
        return t
    end}
    e.C_Timer=o.noTimer and {} or rig.timerApi
    e.C_Sound={PlaySoundWithOptions=function(options) rig.sounds[#rig.sounds+1]=options end}
    if o.locale then e.GetLocale=function() return o.locale end end
    e.WhowhoAchievementDB=copy(o.ach or SETTLED)
    if o.top then o.top(p) end
    s:event("ADDON_LOADED","WhoWho")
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
    function rig.frame() return e.WhowhoAchievementBanner end
    function rig.title()
        local f=e.WhowhoAchievementBanner
        return f and f:IsShown() and f.title:GetText() or nil
    end
    -- The loading screen ends: the 15 s login grace starts.
    function rig.enterRaw() s:event("PLAYER_ENTERING_WORLD"); s:event("LOADING_SCREEN_DISABLED") end
    function rig.enter() rig.enterRaw(); rig.advance(GRACE) end
    function rig.seen() return e.WhowhoPreviewDB.changelogSeen end
    function rig.version() return p.Changelog.entries[1].version end
    return rig
end
local OLD={leaderboardNoticeSeen=true}

-- An upgrade save shows the banner after the login grace, and is marked seen only when it shows.
do
    local r=login{prefs=copy(OLD)}
    local f
    check(r.seen()==nil,"an upgrade save has not seen the newest version")
    r.enterRaw()
    r.advance(GRACE-.1)
    check(r.title()==nil and r.seen()==nil,"held through the login grace, not marked seen")
    r.advance(.1)
    f=r.frame()
    check(r.title()=="Version "..r.version(),"the version shows as the title")
    check(f.caption:GetText()=="WhoWho updated" and f.rule:GetText()=="Click to open the change log.","caption and rule line")
    check(f.medallion.texture==r.p.media.."MascotBadge.tga","the window mascot as medallion")
    check(f.medallion:IsShown() and not f.hint:IsShown(),"single-banner arrangement")
    check(r.seen()==r.version(),"marked seen the moment it shows")
    check(#r.sounds==0,"no unlock sound")
    check(f:GetFrameStrata()=="TOOLTIP","same strata as the achievement banner")
    check(f.height==94,"settled to the one-line rule height")
    local playing=#f.fxGroups>0
    for _,g in ipairs(f.fxGroups) do if not (g.playing and g.plays==1) then playing=false end end
    check(playing,"the unlock animation plays")
    r.advance(HOLD)
    check(r.title()==nil,"hidden after the hold")
    r.advance(100)
    check(r.title()==nil and r.seen()==r.version(),"shown once")
    -- A second login with the saved settings of the first shows nothing.
    local again=login{prefs=copy(r.e.WhowhoPreviewDB)}
    again.enter()
    again.advance(100)
    check(again.frame()==nil or not again.frame():IsShown(),"the same version never shows twice")
end

-- French text.
do
    local r=login{prefs=copy(OLD),locale="frFR"}
    r.enter()
    local f=r.frame()
    check(f.caption:GetText()=="WhoWho mis à jour" and f.rule:GetText()=="Cliquez pour voir les nouveautés.","French caption and rule line")
    check(r.title()=="Version "..r.version(),"French title")
end

-- German fits: caption and title on one line, the rule in its two.
do
    local r=login{prefs=copy(OLD),locale="deDE"}
    r.enter()
    local f=r.frame()
    check(f.caption:GetText()==r.p.L("WhoWho updated") and f.rule:GetText()==r.p.L("Click to open the change log."),"German caption and rule line")
    for _,label in ipairs({f.caption,f.title}) do check(label:GetUnboundedStringWidth()<=label:GetWidth(),"German one line fits: "..label:GetText()) end
    check(f.rule:GetStringHeight()<=2*math.ceil(select(2,f.rule:GetFont())*1.3),"German rule fits two lines")
end

-- A fresh install is marked seen silently.
do
    local r=login()
    check(r.seen()==r.version(),"a fresh install is marked seen at boot")
    r.enter()
    r.advance(100)
    check(r.frame()==nil or not r.frame():IsShown(),"a fresh install gets no banner")
end

-- The saved value survives a reload; a value that is not a string is dropped (and the banner comes).
do
    local r=login{prefs={leaderboardNoticeSeen=true,changelogSeen="0.0.1"}}
    check(r.seen()=="0.0.1","the saved version is kept through boot")
    r.enter()
    check(r.title()=="Version "..r.version() and r.seen()==r.version(),"an older saved version shows the newest one")
    local w=login{prefs={leaderboardNoticeSeen=true,changelogSeen=7}}
    check(w.seen()==nil,"a non-string value is dropped")
    w.enter()
    check(w.title()=="Version "..w.version(),"a dropped value counts as not seen")
end

-- A reload before the banner showed keeps it pending.
do
    local r=login{prefs=copy(OLD)}
    r.enterRaw()
    r.advance(5)
    check(r.seen()==nil,"not shown yet")
    local again=login{prefs=copy(r.e.WhowhoPreviewDB)}
    again.enter()
    check(again.title()=="Version "..again.version(),"still pending after a reload")
end

-- Click: the window opens on Settings > Change log, the banner ends like its hold; a middle click does nothing.
do
    local r=login{prefs=copy(OLD)}
    r.enter()
    local f=r.frame()
    f.pointerOver=true
    f.scripts.OnMouseUp(f,"MiddleButton")
    check(r.title()~=nil and not (r.p.Shell.window and r.p.Shell.window:IsShown()),"a middle click does nothing")
    f.scripts.OnMouseUp(f,"LeftButton")
    local S=r.p.Shell
    check(S.window:IsShown() and S.section=="settings","the window opens on Settings")
    check(S.settingsTabs.changelog.selected==true and not S.settingsTabs.alerts.selected,"the Change log tab is selected")
    check(r.title()==nil and not f:IsShown(),"the banner is hidden by the click")
    check(r.seen()==r.version(),"still marked seen")
    -- The window may already be open on another Settings tab.
    S.settings:SelectTab("general")
    local q=login{prefs=copy(OLD)}
    q.enter()
    local QS=q.p.Shell
    QS.Open(); QS.SetSection("settings"); QS.settings:SelectTab("friends")
    q.frame().pointerOver=true
    q.frame().scripts.OnMouseUp(q.frame(),"LeftButton")
    check(QS.settingsTabs.changelog.selected==true,"it moves from another Settings tab to Change log")
end

-- Right click: the update banner ends without opening a window and stays seen; the achievements follow after the gap.
do
    local r=login{prefs=copy(OLD),ach={version=1,veteran=true,regions={[3]={earned={["whowho.new-chapter"]={at=1,announced=true}},keys={}}}}}
    r.p.Achievements.report({kind="testBanner",region=3})
    r.enter()
    local f=r.frame()
    local S=r.p.Shell
    check(r.title()~=nil and r.seen()==r.version(),"the update banner is up and marked seen")
    f.pointerOver=false
    f.scripts.OnMouseUp(f,"RightButton")
    check(r.title()~=nil,"a right release outside the banner does nothing")
    f.pointerOver=true
    f.scripts.OnMouseUp(f,"RightButton")
    check(r.title()==nil and not f:IsShown(),"a right click hides it")
    check(not (S.window and S.window:IsShown()),"no window opens")
    check(r.seen()==r.version(),"a dismissed update stays seen")
    r.advance(29.9)
    check(r.title()==nil,"the next banner waits out the gap")
    r.advance(.1)
    check(r.title()~=nil,"the queued achievement follows after the gap")
end

-- Pending achievements: the update shows first and alone, the achievements follow after the gap.
do
    local r=login{prefs=copy(OLD),ach={version=1,veteran=true,regions={[3]={earned={["whowho.new-chapter"]={at=1,announced=true}},keys={}}}}}
    r.p.Achievements.report({kind="testBanner",region=3})
    r.enter()
    check(r.title()=="Version "..r.version() and #r.sounds==0,"the update shows first, alone and silent")
    check(r.frame().hint:IsShown()==false,"not a summary")
    r.advance(HOLD)
    check(r.title()==nil,"hidden after the hold")
    r.advance(29.9)
    check(r.title()==nil,"the achievements wait out the gap")
    r.advance(.1)
    check(r.title()=="2 achievements earned" and #r.sounds==1,"the achievements follow as their own summary")
    local e=r.e.WhowhoAchievementDB.regions[3].earned
    check(e[THANKS].announced==true and e[BANNER].announced==true,"announced when shown")
end

-- A Blacklist alert pulls the update back; it is not marked seen until it shows.
do
    local r=login{prefs=copy(OLD)}
    r.enterRaw()
    r.advance(GRACE-.1)
    r.p.BlacklistBanner.showLive("Chromie","Griefing")
    r.advance(.2)
    check(r.title()==nil and r.seen()==nil,"held behind the alert, not marked seen")
    r.p.BlacklistBanner.hideLive()
    r.advance(.5)
    check(r.title()=="Version "..r.version() and r.seen()==r.version(),"shown after the alert, then marked seen")
    -- Pulled back while on screen: it returns.
    r.p.BlacklistBanner.showLive("Chromie","Griefing")
    check(r.title()==nil,"pulled back by a live alert")
    r.p.BlacklistBanner.hideLive()
    r.advance(.5)
    check(r.title()=="Version "..r.version(),"returns after the alert")
    r.advance(HOLD)
    check(r.title()==nil,"hidden after the hold")
    r.advance(100)
    check(r.title()==nil,"shown once more at most")
end

-- No timer: not shown, not marked seen, nothing thrown; it shows once timers work.
do
    local r=login{prefs=copy(OLD),noTimer=true}
    check(pcall(r.enter),"entering the world without timers does not throw")
    check(r.title()==nil and r.seen()==nil,"not shown and not marked seen without a timer")
    r.e.C_Timer=r.timerApi
    r.s:event("PLAYER_REGEN_ENABLED")
    check(r.title()=="Version "..r.version() and r.seen()==r.version(),"shown once timers work")
end

-- The save reminder (and anything else asking AB.active) waits while only the update is pending.
do
    local idleVersion=login().version()
    local r=login{prefs=copy(OLD)}
    local AB=r.p.AchievementBanner
    r.enterRaw()
    check(AB.active(),"active during the login grace with only the update pending")
    r.advance(GRACE)
    check(r.title()~=nil and AB.active(),"active while the update shows")
    r.advance(HOLD)
    check(r.title()==nil and AB.active(),"active in the gap after it")
    r.advance(30)
    check(not AB.active(),"free again once the gap has run")
    -- Nothing pending: the grace alone does not hold the reminder.
    local idle=login{prefs={leaderboardNoticeSeen=true,changelogSeen=idleVersion}}
    idle.enterRaw()
    check(not idle.p.AchievementBanner.active(),"a grace with nothing pending is not active")
    -- Not held for good when nothing can show it.
    local q=login{prefs=copy(OLD),noTimer=true}
    q.enter()
    check(not q.p.AchievementBanner.active(),"no timer: nothing pending that the reminder must wait for")
end

-- A refused Shell.SetSection (editor or copy dialog open) leaves the hidden Settings tab alone.
do
    local r=login{prefs=copy(OLD)}
    r.enter()
    local S=r.p.Shell
    S.Open()
    S.SetSection("settings"); S.settings:SelectTab("friends"); S.SetSection("friend")
    S.scrim:Show()
    r.frame().pointerOver=true
    r.frame().scripts.OnMouseUp(r.frame(),"LeftButton")
    check(r.title()==nil,"the click still ends the banner")
    check(S.section=="friend" and S.settingsTabs.friends.selected==true and not S.settingsTabs.changelog.selected,"a refused switch does not move the hidden Settings tab")
    S.scrim:Hide()
    S.SetSection("settings")
    check(S.settingsTabs.friends.selected==true,"Settings opens on its own tab afterwards")
end

-- Not a version: nothing queues, nothing throws.
do
    local CUR=login().version()
    for _,bad in ipairs({"",7,true,{}}) do
        local r=login{prefs={leaderboardNoticeSeen=true,changelogSeen=CUR}}
        check(pcall(r.p.AchievementBanner.enqueueUpdate,bad),"enqueueUpdate takes any value")
        r.enter()
        r.advance(100)
        check(r.frame()==nil and r.seen()==CUR,"no banner for a non-version: the frame is never even built")
    end
    local r=login{prefs={leaderboardNoticeSeen=true,changelogSeen=CUR}}
    check(pcall(r.p.AchievementBanner.enqueueUpdate),"enqueueUpdate takes nothing")
    -- A version queued once the world is entered and the grace is over shows at once.
    r.enter()
    r.p.AchievementBanner.enqueueUpdate("9.9.9")
    check(r.title()=="Version 9.9.9" and r.seen()=="9.9.9","a late enqueue shows without waiting for another trigger")
    -- The same through boot: a newest change log entry without a string version.
    for _,top in ipairs({7,""}) do
        for _,prefs in ipairs({copy(OLD),false}) do
            local q=login{prefs=prefs or nil,top=function(p) p.Changelog.entries[1].version=top end}
            check(pcall(q.enter),"boot with a non-string or empty version does not throw")
            q.advance(100)
            check(q.frame()==nil or not q.frame():IsShown(),"no banner for version "..tostring(top))
            check(q.seen()==(not prefs and top=="" and "" or nil),"only a fresh install marks an empty version, nothing else is marked")
        end
    end
    -- No change log entry at all: nothing queued, nothing marked, no error.
    local n=login{prefs=copy(OLD),top=function(p) p.Changelog.entries={} end}
    check(pcall(n.enter) and n.seen()==nil and #n.errors==0,"no entry: nothing queued or marked, no error reported")
    n.advance(100)
    check(n.frame()==nil,"no entry: no banner")
end

-- Settings tab selection: an unknown key and the open tab change nothing (a click on the open tab too); a click on another tab switches.
do
    local r=login{prefs=copy(OLD)}
    local S=r.p.Shell
    S.Open(); S.SetSection("settings"); S.settings:SelectTab("friends")
    local cancels=0
    local cancel=S.settings.CancelScale
    S.settings.CancelScale=function(...) cancels=cancels+1; return cancel(...) end
    check(pcall(S.settings.SelectTab,S.settings,"nope") and S.settingsTabs.friends.selected==true,"an unknown tab key changes nothing")
    S.settings:SelectTab("friends"); S.settingsTabs.friends:Click()
    check(cancels==0,"the open tab is not selected again")
    S.settingsTabs.general:Click()
    check(cancels==1 and S.settingsTabs.general.selected==true and not S.settingsTabs.friends.selected,"a tab click still switches")
end

print(string.format("RESULT update-banner %d passed 0 failed",count))
