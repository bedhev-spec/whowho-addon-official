-- Simulated: errors that used to be caught and dropped now reach the error handler once (with a back-off), and
-- the state the drop used to corrupt is kept (relog source pending, update banner unread, last-seen repaint).
-- The paths around them are pinned in dropped_errors_pins_spec.lua.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local Bn=dofile(root.."/tests/addon/banner_support.lua")(root)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function collect(s)
    local reports={}
    s.errorHandler=function(err) reports[#reports+1]=err end
    return reports
end
local function copy(value)
    if type(value)~="table" then return value end
    local out={}
    for k,v in pairs(value) do out[k]=copy(v) end
    return out
end

-- Relog cycle on recording ports. real=true keeps the real RosterRefresh attempt (wrapped by `wrap`), else a scripted one.
local function relog(real,wrap)
    local p,s,e=H.fresh(root,{relogRefresh=false},nil,{region=3,time=100})
    e.InCombatLockdown=function() return false end
    s:event("ADDON_LOADED","WhoWho")
    local t={p=p,s=s,e=e,on={},attempts={},reports=collect(s),inGuild=true}
    e.IsInGuild=function() return t.inGuild end
    e.C_Club={GetGuildClubId=function() return 5 end}
    p.RelogCycle.install({
        register=function(event) t.on[event]=true; return true end,
        unregister=function(event) t.on[event]=nil end,
        whoEnteringWorld=function() return true end,
    })
    t.script=function() return false,false end
    local attempt=p.manual.relogRefresh.attempt
    p.manual.relogRefresh.attempt=function(source,own)
        t.attempts[#t.attempts+1]=source
        if real then return attempt(source,wrap and wrap(own) or own) end
        return t.script(#t.attempts,source,own)
    end
    p.manual.refresh=function() end
    p.Shell.RefreshFriends=function() end
    p.RelogCycle.start(true)
    function t.login() p.RelogCycle.onEvent("PLAYER_ENTERING_WORLD",true,false) end
    function t.count(source)
        local n=0
        for _,name in ipairs(t.attempts) do if name==source then n=n+1 end end
        return n
    end
    return t
end

-- Scripted attempt that throws: one report, Guild stays pending and is retried by the next event; Recent Allies is unaffected.
do
    local t=relog()
    t.script=function(_,source) if source=="Guild" then error("guild down",0) end return true,false end
    t.login()
    check(#t.reports==1 and t.reports[1]=="guild down","a throwing attempt is reported once")
    check(t.on.CLUB_MEMBERS_UPDATED and t.on.INITIAL_CLUBS_LOADED and not t.on.RECENT_ALLIES_DATA_READY,"Guild stays pending, Recent Allies finished")
    t.script=function() return true,false end
    t.p.RelogCycle.onEvent("PLAYER_REGEN_ENABLED")
    check(t.count("Guild")==2 and t.count("Recent Allies")==1,"the next event retries only the failed source")
    check(not next(t.on),"a retry that succeeds ends the run")
end

-- A persistent failure stays bounded by the report back-off.
do
    local t=relog()
    t.script=function(_,source) if source=="Guild" then error("guild down",0) end return true,false end
    t.login()
    for _=1,50 do t.p.RelogCycle.onEvent("PLAYER_REGEN_ENABLED") end
    check(t.count("Guild")==51 and #t.reports>=1 and #t.reports<=3,"50 more failures at one instant report at most twice more ("..#t.reports..")")
end

-- Real RosterRefresh, failure before any read: reported once (not again by RelogCycle), the source stays pending.
do
    local t=relog(true,function() return function() error("current down",0) end end)
    t.login()
    check(#t.reports==2 and t.reports[1]=="current down" and t.reports[2]=="current down","fixture: each source's failed attempt is reported")
    check(t.count("Guild")==1 and t.on.CLUB_MEMBERS_UPDATED and t.on.RECENT_ALLIES_DATA_READY,"both sources stay pending after a failure before any read")
    -- Persistent: each source is tried three times, then stopped for the session; the reports stay bounded.
    for _=1,50 do t.p.RelogCycle.onEvent("PLAYER_REGEN_ENABLED") end
    check(t.count("Guild")==3 and t.count("Recent Allies")==3 and not next(t.on),"persistent failures stop each source after three tries")
    check(#t.reports<=8,"persistent real failures are bounded ("..#t.reports..")")
end

-- Real RosterRefresh, failure after the snapshot was read: reported, the source stays pending and a later event reads it again.
do
    local t=relog(true)
    local store=t.p.manual.store
    t.e.C_RecentAllies={IsSystemSupported=function() return true end,IsSystemEnabled=function() return true end,
        IsRecentAllyDataReady=function() return true end,
        GetRecentAllies=function() return {{characterData={fullName="Recent North",guid="r1",classID=8,level=42},stateData={isOnline=true}}} end}
    local find=store.find
    store.find=function() error("find down",0) end
    t.login()
    local failed=0
    for _,err in ipairs(t.reports) do if err=="find down" then failed=failed+1 end end
    check(#t.reports==1 and failed==1,"a failure after the read is reported once, by RosterRefresh only ("..#t.reports..")")
    check(t.on.RECENT_ALLIES_DATA_READY,"a failed apply keeps Recent Allies pending")
    store.find=find
    t.p.RelogCycle.onEvent("PLAYER_REGEN_ENABLED")
    check(t.count("Recent Allies")==2 and not t.on.RECENT_ALLIES_DATA_READY,"the next event reads it again and the source then finishes")
end
-- Real RosterRefresh, an apply that keeps failing: three reads, then the source stops for the session (reported once more).
local function allies(t)
    local reads=0
    t.e.C_RecentAllies={IsSystemSupported=function() return true end,IsSystemEnabled=function() return true end,
        IsRecentAllyDataReady=function() return true end,
        GetRecentAllies=function()
            reads=reads+1
            return {{characterData={fullName="Recent North",guid="r1",classID=8,level=42},stateData={isOnline=true}}}
        end}
    return function() return reads end
end
local function stopped(reports)
    local n=0
    for _,err in ipairs(reports) do if tostring(err):find("stopped",1,true) then n=n+1 end end
    return n
end
do
    local t=relog(true)
    local reads=allies(t)
    t.p.manual.store.find=function() error("find down",0) end
    t.login()
    for _=1,50 do t.p.RelogCycle.onEvent("PLAYER_REGEN_ENABLED") end
    check(t.count("Recent Allies")==3 and reads()==3,"a persistent apply failure reads the roster three times, then no more ("..reads()..")")
    check(not t.on.RECENT_ALLIES_DATA_READY,"the stopped source is finished: its events are released")
    check(stopped(t.reports)==1 and #t.reports-1<=2,"the stop is reported once on top of the back-off-bounded failures ("..#t.reports..")")
    -- The stop holds for the session: a new run does not read it either.
    t.p.RelogCycle.start(true); t.login()
    check(reads()==3,"a later run does not read the stopped source")
end
-- No error handler: each failure's report raises, yet three failures in a row still stop the source.
do
    local t=relog(true)
    local reads=allies(t)
    t.p.manual.store.find=function() error("find down",0) end
    t.e.geterrorhandler=nil
    local attempt=t.p.manual.relogRefresh.attempt
    local raised=0
    for _=1,3 do if not pcall(attempt,"Recent Allies",function() return true end) then raised=raised+1 end end
    check(raised>=1 and reads()==3,"fixture: without a handler a report raises, and three failures read three times")
    local ok,done=pcall(attempt,"Recent Allies",function() return true end)
    check(ok and done==true and reads()==3,"the fourth attempt is stopped without a read")
end
-- A transient failure followed by a success resets the count.
do
    local t=relog(true)
    local reads=allies(t)
    local store=t.p.manual.store
    local find=store.find
    local attempt=t.p.manual.relogRefresh.attempt
    local function go(fail)
        store.find=fail and function() error("find down",0) end or find
        attempt("Recent Allies",function() return true end)
    end
    go(true); go(true); go(false)
    check(reads()==3,"fixture: two failures and a success read three times")
    go(true); go(true)
    check(reads()==5 and stopped(t.reports)==0,"the success reset the count: two more failures do not stop the source")
    go(true)
    check(stopped(t.reports)==1,"the third failure in a row stops it")
    go(false)
    check(reads()==6,"fixture: the stopping attempt itself read")
    go(false)
    check(reads()==6,"nothing is read after the stop")
end
-- A repaint that throws does not drop the collected failures, and the scan flag is released.
do
    local t=relog()
    t.script=function(_,source)
        if source=="Guild" then error("guild down",0) end
        return false,true
    end
    t.p.manual.refresh=function() error("refresh down",0) end
    local emits=0
    t.p.Signals.on("friendsChanged",function() emits=emits+1 end)
    t.login()
    check(emits==1,"a throwing repaint still tells the Friends list (friendsChanged)")
    local seen={}
    for _,err in ipairs(t.reports) do seen[tostring(err)]=true end
    check(#t.reports==2 and seen["guild down"] and seen["refresh down"],"the failed attempt and the failed repaint are both reported")
    t.script=function() return true,false end
    t.p.RelogCycle.onEvent("PLAYER_REGEN_ENABLED")
    check(t.count("Guild")==2,"the scan flag was released")
end
-- No error handler at all: the report raises, but the scan flag is released and the other source's result is shown.
do
    local t=relog()
    local order={}
    t.p.manual.refresh=function() order[#order+1]="refresh" end
    t.script=function(_,source)
        if source=="Guild" then error("guild down",0) end
        return false,true
    end
    t.e.geterrorhandler=nil
    local ok=pcall(t.login)
    check(not ok,"fixture: without a handler the report is raised, not dropped")
    check(table.concat(order,",")=="refresh","the other source's result is still shown")
    t.script=function() return true,false end
    pcall(t.p.RelogCycle.onEvent,"PLAYER_REGEN_ENABLED")
    check(t.count("Guild")==2,"the scan flag was released: a later event scans again")
end

-- Update banner on a virtual clock.
local HOLD,GRACE=8,15
local SETTLED={version=1,veteran=true,regions={[3]={earned={["whowho.new-chapter"]={at=1,announced=true}},keys={}}}}
local function login(prefs,ach)
    local p,s,e=H.fresh(root,prefs,{484,800},{region=3,time=1000})
    local rig={now=0,timers={},errors={},p=p,s=s,e=e}
    e.geterrorhandler=function() return function(err) rig.errors[#rig.errors+1]=err end end
    e.InCombatLockdown=function() return false end
    e.C_Timer={NewTimer=function(delay,cb)
        local t={due=rig.now+delay,cb=cb}
        function t:Cancel() self.cancelled=true end
        rig.timers[#rig.timers+1]=t
        return t
    end}
    e.C_Sound={PlaySoundWithOptions=function() end}
    e.WhowhoAchievementDB=copy(ach or SETTLED)
    s:event("ADDON_LOADED","WhoWho")
    function rig.advance(dt)
        local target=rig.now+dt
        while true do
            local nextTimer
            for _,t in ipairs(rig.timers) do
                if not t.cancelled and not t.fired and t.due<=target and (not nextTimer or t.due<nextTimer.due) then nextTimer=t end
            end
            if not nextTimer then break end
            rig.now=nextTimer.due; nextTimer.fired=true; nextTimer.cb()
        end
        rig.now=target
    end
    function rig.title()
        local f=e.WhowhoAchievementBanner
        return f and f:IsShown() and f.title:GetText() or nil
    end
    function rig.enter() s:event("PLAYER_ENTERING_WORLD"); s:event("LOADING_SCREEN_DISABLED"); rig.advance(GRACE) end
    function rig.click()
        local f=e.WhowhoAchievementBanner
        f.pointerOver=true
        f.scripts.OnMouseUp(f,"LeftButton")
    end
    function rig.seen() return e.WhowhoPreviewDB.changelogSeen end
    function rig.version() return p.Changelog.entries[1].version end
    return rig
end
local OLD={leaderboardNoticeSeen=true}

-- A failed or refused switch to the change log is reported (failures only) and leaves the update unread; it returns next login.
for _,case in ipairs({"Open","SetSection","SelectTab","scrim"}) do
    local r=login(copy(OLD))
    r.enter()
    check(r.title()~=nil and r.seen()==r.version(),"fixture: the update banner shows and is marked seen ("..case..")")
    local S=r.p.Shell
    if case=="SelectTab" then S.Open(); S.settings.SelectTab=function() error("tab down",0) end
    elseif case=="scrim" then S.Open(); S.SetSection("friend"); S.scrim:Show()
    else S[case]=function() error(case.." down",0) end end
    r.click()
    check(r.title()==nil,"the banner still ends ("..case..")")
    if case=="scrim" then check(#r.errors==0,"a refused switch is not an error")
    else check(#r.errors==1 and tostring(r.errors[1]):find(case=="SelectTab" and "tab down" or case.." down",1,true),"the failure is reported once ("..case..")") end
    check(r.seen()==nil,"the update stays unread ("..case..")")
    local again=login(copy(r.e.WhowhoPreviewDB))
    again.enter()
    check(again.title()=="Version "..again.version(),"the banner comes back at the next login ("..case..")")
end

-- The window already on Settings and the section switch throwing: reported, and the change log was not confirmed shown, so unread.
do
    local r=login(copy(OLD))
    r.enter()
    local S=r.p.Shell
    S.Open(); S.SetSection("settings")
    S.SetSection=function() error("switch down",0) end
    r.click()
    check(#r.errors==1 and tostring(r.errors[1]):find("switch down",1,true) and r.seen()==nil,"a throwing switch is reported once and leaves the update unread")
end

-- An update shown for a version already marked read: a failed click must not mark it unread.
do
    local current=login().version()
    local quiet=copy(SETTLED)
    quiet.regions[3].earned["whowho.thanks"]={at=1,announced=true}
    local r=login({leaderboardNoticeSeen=true,changelogSeen=current},quiet)
    r.enter()
    r.p.AchievementBanner.enqueueUpdate(current)
    check(r.title()=="Version "..current,"fixture: the update shows for the version already read: "..tostring(r.title()))
    r.p.Shell.Open=function() error("open down",0) end
    r.click()
    check(#r.errors==1 and r.seen()==current,"a failed click leaves a read version read")
end

-- A different version shown after a first one restores its own before value, not the first one's.
do
    local quiet=copy(SETTLED)
    quiet.regions[3].earned["whowho.thanks"]={at=1,announced=true}
    local r=login(copy(OLD),quiet)
    r.enter()
    local first=r.version()
    check(r.title()=="Version "..first and r.seen()==first,"fixture: the first update shows")
    r.advance(HOLD); r.advance(30)
    r.p.AchievementBanner.enqueueUpdate("9.9.9")
    check(r.title()=="Version 9.9.9" and r.seen()=="9.9.9","fixture: the second version shows")
    r.p.Shell.Open=function() error("open down",0) end
    r.click()
    check(r.seen()==first,"a failed click restores the value from before the second version, not the first one's")
end

-- A click that shows the change log keeps the update read.
do
    local r=login(copy(OLD))
    r.enter()
    r.click()
    check(r.seen()==r.version() and #r.errors==0 and r.p.Shell.section=="settings","a shown change log stays read, nothing reported")
end

-- A banner pulled back and shown again restores the value from before the first show.
do
    local r=login(copy(OLD))
    r.s:event("PLAYER_ENTERING_WORLD"); r.s:event("LOADING_SCREEN_DISABLED"); r.advance(GRACE-.1)
    r.p.BlacklistBanner.showLive("Chromie","Griefing")
    r.advance(.2)
    r.p.BlacklistBanner.hideLive()
    r.advance(.5)
    check(r.title()~=nil and r.seen()==r.version(),"fixture: the update shows after the alert")
    r.p.BlacklistBanner.showLive("Chromie","Griefing")
    r.p.BlacklistBanner.hideLive()
    r.advance(.5)
    check(r.title()~=nil,"fixture: it returns after being pulled back")
    r.p.Shell.Open=function() error("open down",0) end
    r.click()
    check(r.seen()==nil,"the value from before the first show is restored")
end

-- Achievements banner: a throwing section switch is reported once.
do
    local current=login().version()
    local r=login({leaderboardNoticeSeen=true,changelogSeen=current})
    r.p.Achievements.report({kind="testBanner",region=3})
    r.enter()
    r.p.Shell.SetSection=function() error("section down",0) end
    r.click()
    check(#r.errors==1 and r.errors[1]:find("section down") and r.seen()==current,"a throwing Achievements switch is reported once and changes nothing else")
end

-- Last-seen repaint: a first scan that changes nothing emits nothing.
do
    local p,s=Bn.fresh()
    collect(s)
    local emits=0
    p.Signals.on("blacklistLastSeenChanged",function() emits=emits+1 end)
    s:set("target","Nobody Known","nobody",true)
    s:tick(.25)
    check(emits==0,"a scan that wrote nothing to the ledger emits nothing")
end

-- Last-seen repaint: a scan that throws after writing the ledger still repaints once; nothing repeats it.
do
    local p,s,e,A=Bn.fresh()
    local first=s:add("First Person","first")
    e.UnitFactionGroup=function() return "Horde" end
    e.UnitClass=function() return "Mage","MAGE" end
    e.GetRealZoneText=function() return "Durotar" end
    collect(s)
    local emits=0
    p.Signals.on("blacklistLastSeenChanged",function() emits=emits+1 end)
    local observe=A.encounterLedger.observe
    local fail=true
    A.encounterLedger.observe=function(...)
        local result=observe(...)
        if fail then error("scan down",0) end
        return result
    end
    local mark=A.encounterLedger.revision()
    local ok=pcall(s.set,s,"target",first.fullName,first.guid,true)
    check(A.encounterLedger.revision()>mark and not ok,"fixture: the scan wrote the ledger, then threw")
    check(emits==1,"the repaint of a throwing scan is not lost")
    fail=false
    local settled=A.encounterLedger.revision()
    s:tick(.01)
    check(A.encounterLedger.revision()~=settled or emits==1,"nothing is emitted for a change that was already emitted")
end

-- Player menu: each failed button is reported; the other one is still built.
for _,failing in ipairs({"WhoWho: Add to Friends","WhoWho: Add to Blacklist"}) do
    local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
    e.InCombatLockdown=function() return false end
    e.UnitClass=function() return nil end
    e.UnitLevel=function() return nil end
    e.UnitExists=function() return true end
    e.UnitIsPlayer=function() return true end
    e.GetUnitName=function() return "Élodie Pâlemont" end
    e.UnitGUID=function() return "g1" end
    e.C_Secrets={ShouldUnitIdentityBeSecret=function() return false end}
    local tags={}
    e.Menu={ModifyMenu=function(tag,callback) tags[tag]=callback end}
    s:event("ADDON_LOADED","WhoWho")
    local reports=collect(s)
    p.manual.playerMenu.install()
    local built={}
    local ok=pcall(tags.MENU_UNIT_PLAYER,nil,{CreateButton=function(_,title)
        if title==failing then error(failing.." down",0) end
        built[#built+1]=title
        return {}
    end},{unit="target"})
    check(ok and #built==1 and #reports==1 and reports[1]==failing.." down","a failing button is reported once and the other is built: "..failing)
    for _=1,30 do tags.MENU_UNIT_PLAYER(nil,{CreateButton=function() error("menu down",0) end},{unit="target"}) end
    check(#reports<=5,"a menu that always fails reports with a back-off ("..#reports..")")
end

-- Guild delete: a throwing backend is reported once and the dialog still says unavailable.
do
    local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho")
    p.Toggle()
    local S=p.Shell
    local reports=collect(s)
    p.GuildBlacklistActions.context=function() return "token",nil,"guild-a" end
    p.GuildBlacklist.remove=function() error("backend fault",0) end
    S.deleteBodyEnd=0
    S.deleteTarget={guild=true,name="Alpha Stone",scope="guild-a"}
    S.deleteDialog:Show()
    S.deleteConfirm:Click()
    check(#reports==1 and reports[1]=="backend fault","a throwing guild remove is reported once")
    check(S.deleteDialog:IsShown() and S.deleteError:GetText()=="Deleting is unavailable.","the dialog still reports the failure")
end

print(string.format("RESULT dropped-errors %d passed 0 failed",count))
