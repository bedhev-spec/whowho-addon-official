-- Simulated: what a failing banner, sound or achievement fact leaves behind today. The code inside the call throws; the caller
-- keeps its result, raises nothing, and the next action works. Covers the achievement banner, the save reminder, the
-- Settings toggle, the alert sound, the Blacklist banner hooks and scan flushes, the group browser highlight and the
-- achievement facts the modules report.
local root=arg[1] or "."
local K=dofile(root.."/tests/addon/hidden_errors_support.lua")()
local check,collect,thrower,heard=K.check,K.collect,K.thrower,K.heard
local H=dofile(root.."/tests/addon/harness.lua")
local R=dofile(root.."/tests/addon/save_reminder_support.lua")(root)
local Bn=dofile(root.."/tests/addon/banner_support.lua")(root)
local MIN=60

-- Achievement banner: a frame that cannot be built shows nothing and is not retried; another banner still shows.
do
    local built=0
    local r=R.login{timers=true,settled=true,env=function(e)
        local create=e.CreateFrame
        e.CreateFrame=function(kind,name,...)
            if name=="WhowhoAchievementBanner" then built=built+1; error("build down",0) end
            return create(kind,name,...)
        end
    end}
    local reports=collect(r.s)
    r.enter(); r.advance(15)
    check(pcall(r.report,"testBanner"),"a banner earned while the frame cannot be built is not raised")
    r.advance(15)
    check(built==1 and r.title()==nil,"the build ran and threw; no achievement banner shows")
    heard(reports,"build down",1)
    r.report("testBanner"); r.advance(15)
    check(built==1 and #reports==0,"the failed build is not retried, and not reported again")
    r.change(); r.advance(45*MIN)
    check(r.shown(),"another banner, the save reminder, still shows")
end

-- Achievement banner steps after it is on screen: each one throws alone; the banner and the other steps stand.
local STEPS={
    {"markAnnounced",function(r,t) r.p.Achievements.markAnnounced=t.fn end,function(r,real) r.p.Achievements.markAnnounced=real end,function(r) return r.p.Achievements.markAnnounced end},
    {"playUnlock",function(r,t) r.p.manual.achievementSound.playUnlock=t.fn end,function(r,real) r.p.manual.achievementSound.playUnlock=real end,function(r) return r.p.manual.achievementSound.playUnlock end},
    {"RefreshAchievements",function(r,t) r.p.Shell.RefreshAchievements=t.fn end,function(r,real) r.p.Shell.RefreshAchievements=real end,function(r) return r.p.Shell.RefreshAchievements end},
}
for _,step in ipairs(STEPS) do
    local name,set,restore,get=step[1],step[2],step[3],step[4]
    local r=R.login{timers=true,settled=true}
    local reports=collect(r.s)
    local p=r.p
    local seen={mark=0,sound=0,refresh=0}
    local mark,sound,refresh=p.Achievements.markAnnounced,p.manual.achievementSound.playUnlock,p.Shell.RefreshAchievements
    p.Achievements.markAnnounced=function(...) seen.mark=seen.mark+1; return mark(...) end
    p.manual.achievementSound.playUnlock=function(...) seen.sound=seen.sound+1; if sound then return sound(...) end end
    p.Shell.RefreshAchievements=function(...) seen.refresh=seen.refresh+1; if refresh then return refresh(...) end end
    local real=get(r)
    local fail=thrower(name.." down")
    set(r,fail)
    r.report("testBanner")
    check(pcall(r.enter),name..": the banner is not raised")
    r.advance(15)
    check(fail.calls>=1,name..": the step ran and threw")
    heard(reports,name.." down",fail.calls)
    check(r.title()=="False Alarm",name..": the banner is on screen: "..tostring(r.title()))
    check(seen.mark==(name=="markAnnounced" and 0 or 1) and seen.sound==(name=="playUnlock" and 0 or 1) and seen.refresh==(name=="RefreshAchievements" and 0 or 1),
        name..": the other steps still ran ("..seen.mark..","..seen.sound..","..seen.refresh..")")
    restore(r,real)
    r.advance(8+1)
    check(r.title()==nil,name..": the banner ends")
    p.AchievementBanner.enqueueUpdate("9.9.9")
    r.advance(30+1)
    check(r.title()=="Version 9.9.9",name..": the next banner shows")
end

-- Save reminder: a card that cannot be built shows nothing and is not retried; an achievement banner still shows.
do
    local built=0
    local r=R.login{timers=true,settled=true,env=function(e)
        local create=e.CreateFrame
        e.CreateFrame=function(kind,name,...)
            if name=="WhowhoSaveReminder" then built=built+1; error("build down",0) end
            return create(kind,name,...)
        end
    end}
    local reports=collect(r.s)
    r.enter(); r.advance(15)
    r.change()
    check(pcall(r.advance,45*MIN),"a due reminder that cannot be built is not raised")
    check(built==1 and not r.shown(),"the build ran and threw; no reminder shows")
    heard(reports,"build down",1)
    r.advance(45*MIN)
    check(built==1,"the failed build is not retried")
    r.report("testBanner"); r.advance(1)
    check(r.title()=="False Alarm","an achievement banner still shows")
end

-- Settings toggle: a throwing reminder refresh keeps the new setting; the next toggle works.
do
    local r=R.login{timers=true,settled=true}
    local reports=collect(r.s)
    local p=r.p
    p.Toggle(); p.Shell.nav.settings:Click(); p.Shell.settingsTabs.general:Click()
    local toggle=p.Shell.saveReminder
    check(toggle:IsVisible() and toggle:GetChecked() and p.db.saveReminder~=false,"fixture: the reminder is on")
    local fail=thrower("refresh down")
    local real=p.SaveReminder.refresh
    p.SaveReminder.refresh=fail.fn
    check(pcall(toggle.Click,toggle),"a throwing refresh is not raised out of the click")
    check(fail.calls==1 and p.db.saveReminder==false and not toggle:GetChecked(),"the refresh ran and threw; the setting is off")
    heard(reports,"refresh down",1)
    p.SaveReminder.refresh=real
    toggle:Click()
    check(p.db.saveReminder==true and toggle:GetChecked(),"the next toggle turns it on")
end

-- Alert sound: an ownership check that throws plays nothing; the next play works.
do
    local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
    local plays=0
    e.C_Sound={PlaySoundWithOptions=function() plays=plays+1; return true end}
    s:event("ADDON_LOADED","WhoWho")
    local reports=collect(s)
    local sound=p.manual.alertSound
    check(sound.enabled() and sound.volume()>0,"fixture: the alert sound is on")
    local fail=thrower("owner down")
    -- The handler asks for a sound itself while the play lock is held: it plays nothing and the lock is not left behind.
    local inner
    s.errorHandler=function(err) reports[#reports+1]=err; inner=sound.preview() end
    check(pcall(sound.playBanner,fail.fn),"a throwing ownership check is not raised")
    check(fail.calls==1 and plays==0,"the check ran and threw; nothing was played")
    check(inner==false,"a sound asked for inside the report is refused by the lock")
    heard(reports,"owner down",1)
    sound.playBanner(function() return true end)
    check(plays==1,"the next play is heard")
end

-- Blacklist banner: a throwing stage hook skips only itself; the banner shows and the next hook runs.
do
    local p,s,e,A=Bn.fresh()
    local reports=collect(s)
    e.C_Sound={PlaySoundWithOptions=function() return true end}
    local fail=thrower("stage down")
    local after=0
    p.BlacklistBanner.onStage(fail.fn)
    p.BlacklistBanner.onStage(function() after=after+1 end)
    local entry=s:add("Bad Person","g1")
    check(pcall(s.set,s,"target",entry.fullName,entry.guid,true),"a throwing hook is not raised out of the target event")
    check(fail.calls==1 and after==1,"the failing hook ran and threw; the next one ran")
    heard(reports,"stage down",1)
    check(e.WhowhoBlacklistLiveBanner and e.WhowhoBlacklistLiveBanner:IsShown(),"the alert shows")
    s:set("target",nil,nil,true); s:tick(10)
    local other=s:add("Worse Person","g2")
    s:set("target",other.fullName,other.guid,true)
    check(fail.calls==2 and after==2 and e.WhowhoBlacklistLiveBanner:IsShown(),"the next alert shows too")
    heard(reports,"stage down",1)
end

-- Blacklist scan that fails: the repaint flushes after the failure throw too; the scan's error is the one raised, and the next scan works.
do
    local p,s,e,A=Bn.fresh()
    local reports=collect(s)
    e.C_Sound={PlaySoundWithOptions=function() return true end}
    local entry=s:add("Bad Person","g1")
    local ledger=A.encounterLedger
    local lookup,classFlush,seenFlush=thrower("lookup down"),thrower("class flush down"),thrower("seen flush down")
    local realLookup,realClass,realRevision=p.GuildBlacklist.bannerLookup,ledger.classRevision,ledger.revision
    p.GuildBlacklist.bannerLookup=function(...)
        ledger.classRevision,ledger.revision=classFlush.fn,seenFlush.fn
        return lookup.fn(...)
    end
    local ok,err=pcall(s.set,s,"target",entry.fullName,entry.guid,true)
    check(not ok and err=="lookup down","the scan's own error is the one raised out of the event")
    p.GuildBlacklist.bannerLookup,ledger.classRevision,ledger.revision=realLookup,realClass,realRevision
    check(#reports==2 and reports[1]=="class flush down" and reports[2]=="seen flush down","each secondary error is reported once, the scan's own error is raised")
    for i=#reports,1,-1 do reports[i]=nil end
    check(lookup.calls>=1 and classFlush.calls>=1 and seenFlush.calls>=1,"the scan and both flushes ran and threw")
    s:set("target",nil,nil,true)
    s:tick(70)
    s:set("target",entry.fullName,entry.guid,true)
    check(e.WhowhoBlacklistLiveBanner and e.WhowhoBlacklistLiveBanner:IsShown(),"the next scan shows the alert")
end

-- Group browser tooltip: a throwing undo or reset still leaves the hook and the data change quiet; the next hover shows the lines.
do
    local T=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
    local L=dofile(root.."/tests/addon/lfg_support.lua")()
    local TIP="LFGBrowseSearchEntryTooltip_UpdateAndShow"
    local WIDTH,HEIGHT=210,137
    local b=T.bus()
    local c=b:client("Spec User",{shared={version=1,scopes={}}})
    b:advance(5)
    local p,s,e=c.p,c.s,c.e
    e.hooksecurefunc=function(name,fn)
        if name~="LFGBrowseSearchEntry_Update" and name~=TIP then return end
        local original=assert(e[name],"hooksecurefunc: no such function "..name)
        e[name]=function(...) original(...); fn(...) end
    end
    e.LFGBrowseSearchEntry_Update=function() end
    e[TIP]=function(self) self:SetWidth(WIDTH); self:SetHeight(HEIGHT); self:Show() end
    local panel=e.CreateFrame("Frame")
    panel:SetSize(WIDTH,HEIGHT)
    panel:Hide()
    s:event("ADDON_LOADED","Blizzard_GroupFinder_VanillaStyle")
    local reports=collect(s)
    T.add(c,"Veyra Ashfall",nil,"note",{"fraud"})
    L.listing(s,1,"Veyra Ashfall",{"Veyra Ashfall"})
    local function lines()
        for _,node in ipairs(panel.children) do
            if node.kind=="Frame" and node.shown then
                for _,child in ipairs(node.children) do if child.kind=="FontString" then return child:GetText() end end
            end
        end
    end
    e[TIP](panel,1)
    check(lines()~=nil,"fixture: the hovered listing shows its lines")

    -- The hover fails and its undo fails too.
    local read,hide=p.LfgRead.listing,p.LfgPanel.hide
    local work,undo=thrower("hover down"),thrower("undo down")
    p.LfgRead.listing=work.fn
    p.LfgPanel.hide=undo.fn
    check(pcall(e[TIP],panel,1),"a failing hover and undo are not raised into Blizzard's chain")
    p.LfgRead.listing,p.LfgPanel.hide=read,hide
    check(work.calls>=1 and undo.calls==1,"the hover and its undo ran and threw")
    check(#reports==2,"the hover failure and the undo failure are each reported once ("..#reports..")")
    local both=(reports[1]=="undo down" and reports[2]=="hover down") or (reports[1]=="hover down" and reports[2]=="undo down")
    check(both,"with their own texts")
    for i=#reports,1,-1 do reports[i]=nil end
    p.Signals.setClock(function() return 3000 end)
    e[TIP](panel,1)
    check(lines()~=nil,"the next hover shows the lines")

    -- A data change fails and the reset of the tooltip fails too.
    local show=p.LfgPanel.show
    local reset=thrower("reset down")
    p.LfgRead.listing=work.fn
    p.LfgPanel.show=reset.fn
    check(pcall(p.Signals.emit,"bookChanged"),"a failing refresh and reset are not raised out of the signal")
    check(#reports==2,"the refresh failure and the reset failure are each reported once ("..#reports..")")
    local both2=(reports[1]=="reset down" and reports[2]=="hover down") or (reports[1]=="hover down" and reports[2]=="reset down")
    check(both2,"with their own texts")
    for i=#reports,1,-1 do reports[i]=nil end
    p.LfgRead.listing,p.LfgPanel.show=read,show
    check(reset.calls==1,"the reset ran and threw")
    p.Signals.setClock(function() return 3100 end)
    p.Signals.emit("bookChanged")
    check(lines()~=nil,"the next data change shows the lines")
end

-- Achievement facts: the engine's report throws; each module keeps its own result and the next fact is counted.
-- failing(p,kind): the report of one fact kind (any kind when nil) throws "report down"; the others reach the engine.
local function failing(p,kind)
    local t={calls=0,passed=0}
    local real=p.Achievements.report
    p.Achievements.report=function(fact,...)
        if kind==nil or fact.kind==kind then t.calls=t.calls+1; error("report down",0) end
        t.passed=t.passed+1
        return real(fact,...)
    end
    function t.restore() p.Achievements.report=real end
    return t
end
-- counting(p,kind): the report is passed on and the facts of that kind are counted.
local function counting(p,kind)
    local t={calls=0}
    local real=p.Achievements.report
    p.Achievements.report=function(fact,...)
        if kind==nil or fact.kind==kind then t.calls=t.calls+1 end
        return real(fact,...)
    end
    function t.restore() p.Achievements.report=real end
    return t
end

-- Address book: a save publishes and reports the roster fact; a throwing report keeps the save.
do
    local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho")
    local reports=collect(s)
    local A=p.manual
    local fail=failing(p,"roster")
    local saved=A.save(nil,"friend","Ari North","",nil)
    fail.restore()
    check(fail.calls>=1,"the roster fact reached the engine call and threw")
    heard(reports,"report down",fail.calls)
    check(saved and A.store.get(saved.id) and e.WhowhoAddressBookDB.regions[3][saved.id],"the Friend is saved and published")
    local ok=counting(p,"roster")
    local second=A.save(nil,"friend","Bea North","",nil)
    ok.restore()
    check(second and A.store.get(second.id) and ok.calls>=1,"the next save works and reports its fact")
end

-- Encounter ledger: a throwing fact keeps the stored row.
do
    local cfg={region=3,time=1000}
    local p,s=H.fresh(root,nil,nil,cfg)
    s:event("ADDON_LOADED","WhoWho")
    local reports=collect(s)
    local L=p.manual.encounterLedger
    local function meet(n,start)
        local id=assert(L.start({id=n,name="Person"..string.char(64+n).." Name",guid="g"..n},3,start))
        L.observe(id,true,false,0,"Elwynn",nil,false,false)
        L.stop(id,60)
        return id
    end
    local fail=failing(p,"encounter")
    local ok=pcall(meet,1,1000)
    fail.restore()
    check(ok and fail.calls==1,"the encounter fact threw and the stop was not raised")
    heard(reports,"report down",1)
    local rows=0
    L.eachStored(3,function() rows=rows+1 end)
    check(rows==1,"the encounter is stored")
    local count=counting(p,"encounter")
    check(pcall(meet,2,2000),"the next encounter is stored")
    count.restore()
    check(count.calls==1,"the next encounter reports its fact")
end

-- The Fellowship: a throwing fact earns nothing now; the next roster event earns it.
do
    local p,s,e=H.fresh(root,nil,nil,{region=3,time=1000})
    local w={units={},members=0}
    e.issecrettable=function() return false end
    e.InCombatLockdown=function() return false end
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return w.members end
    e.GetNumGroupMembers=function() return w.members end
    e.C_Secrets={ShouldUnitIdentityBeSecret=function() return false end}
    e.UnitExists=function(unit) return w.units[unit]~=nil end
    e.UnitIsPlayer=function() return true end
    e.UnitIsUnit=function() return false end
    e.GetUnitName=function(unit) return w.units[unit].name end
    e.UnitGUID=function(unit) return w.units[unit].guid end
    e.C_Timer={NewTimer=function() return {} end}
    s:event("ADDON_LOADED","WhoWho")
    local reports=collect(s)
    local A=p.manual
    local names={"Ari North","Bea North","Cia North","Dax North"}
    for i,name in ipairs(names) do
        assert(A.save(nil,"friend",name,"note",nil))
        w.units["party"..i]={name=name,guid="Player-1-0000000"..i}
    end
    w.members=4
    local fail=failing(p,"friendGroup")
    check(pcall(s.event,s,"GROUP_ROSTER_UPDATE"),"a throwing fact is not raised out of the roster event")
    fail.restore()
    check(fail.calls>=1 and p.Achievements.state("friend.fellowship")~="earned","the fact threw; nothing is earned")
    heard(reports,"report down",fail.calls)
    s:event("GROUP_ROSTER_UPDATE")
    check(p.Achievements.state("friend.fellowship")=="earned","the next roster event earns it")
end

-- Friend zones: a throwing fact keeps the check; the next sighting is counted.
do
    local p,s,e=H.fresh(root,{automaticTarget=false,automaticMouseover=false,automaticNameplates=false},nil,{region=3,time=1000})
    local w={target=nil,zone="Elwynn",day="2026-11-20"}
    e.issecrettable=function() return false end
    e.InCombatLockdown=function() return false end
    e.UnitExists=function(unit) return unit=="player" or w.target~=nil end
    e.UnitIsPlayer=function() return true end
    e.UnitIsConnected=function() return true end
    e.UnitIsVisible=function() return true end
    e.GetUnitName=function(unit) if unit=="player" then return "Current Character" end return w.target.name end
    e.UnitGUID=function(unit) if unit=="player" then return "Player-1-00000001" end return w.target.guid end
    e.GetRealZoneText=function() return w.zone end
    e.C_ChatInfo={InChatMessagingLockdown=function() return false end}
    e.GetPlayerInfoByGUID=function() return nil,nil end
    e.UnitClass=function() return "Mage","MAGE" end
    e.UnitLevel=function() return 42 end
    e.date=function() return w.day.." 12:30" end
    e.C_CreatureInfo={GetClassInfo=function() return {classFile="MAGE"} end}
    s:event("ADDON_LOADED","WhoWho")
    local reports=collect(s)
    local A=p.manual
    assert(A.save(nil,"friend","Ari North","note",nil))
    assert(A.save(nil,"friend","Bea North","note",nil))
    local function meet(first,guid)
        w.target={name=first.." North",guid=guid}
        return A.targetCheck.check(A.store.find(3,first.." North"))
    end
    local fail=failing(p,"friendSeen")
    local message=meet("Ari","Player-1-0000000A")
    fail.restore()
    check(fail.calls==1 and message=="Target observed.","the zone fact threw and the check is observed")
    heard(reports,"report down",1)
    check(e.WhowhoAchievementDB.regions[3].seen==nil or e.WhowhoAchievementDB.regions[3].seen["Player-1-0000000A"]==nil,"the sighting is not stored")
    -- Called directly: the check's own guard no longer stands between the call and the report.
    w.target={name="Ari North",guid="Player-1-0000000A"}
    local direct=failing(p,"friendSeen")
    check(pcall(A.friendZones.seen,3,"Player-1-0000000A","2026-11-20 12:30","target"),"a throwing fact is not raised out of the zone report")
    direct.restore()
    check(direct.calls==1,"the zone fact ran and threw")
    heard(reports,"report down",1)
    local count=counting(p,"friendSeen")
    message=meet("Bea","Player-1-0000000B")
    count.restore()
    check(message=="Target observed." and count.calls==1 and e.WhowhoAchievementDB.regions[3].seen["Player-1-0000000B"],"the next sighting is stored")
end

-- Settings: a throwing palette fact keeps the new color; the next change reports.
do
    local p,s,e=H.fresh(root,nil,nil,{region=3,time=1000})
    e.C_Sound={PlaySoundWithOptions=function() return true end}
    s:event("ADDON_LOADED","WhoWho")
    local reports=collect(s)
    p.Toggle()
    local S=p.Shell
    S.nav.settings:Click()
    local fail=failing(p,"palette")
    check(pcall(S.interfaceColorChoices.umber.Click,S.interfaceColorChoices.umber),"a throwing fact is not raised out of the click")
    fail.restore()
    check(fail.calls==1 and p.db.interfaceColor=="umber","the fact threw and the color changed")
    heard(reports,"report down",1)
    local count=counting(p,"palette")
    S.interfaceColorChoices.beige:Click()
    count.restore()
    check(p.db.interfaceColor=="beige" and count.calls==1,"the next change takes effect and reports")
end

-- Achievements.fail: the error is reported as it is; a handler that reports a fact from inside neither loops nor loses the queue.
do
    local p,s=H.fresh(root,nil,nil,{region=3,time=1000})
    s:event("ADDON_LOADED","WhoWho")
    local E=p.Achievements
    local delivered,boom={},{}
    local reports={}
    local nested=false
    s.errorHandler=function(err)
        reports[#reports+1]=err
        if not nested then nested=true; E.report({kind="testSound",region=3}) end
    end
    E.listen(function(id) delivered[#delivered+1]=id; if id=="whowho.test-banner" then error(boom,0) end end)
    E.reportAll({{kind="testBanner",region=3}})
    check(#reports==1 and rawequal(reports[1],boom),"the listener's error reaches the handler as the original value, once")
    check(E.lastError:find("^listener: ")~=nil,"lastError keeps its text")
    local function at(id) for i,v in ipairs(delivered) do if v==id then return i end end end
    check(at("whowho.test-banner") and at("whowho.test-sound") and at("whowho.test-banner")<at("whowho.test-sound"),"the fact reported from the handler is delivered, after the failing one: "..table.concat(delivered,","))
    E.report({kind="palette",region=3})
    check(at("whowho.true-colors"),"the engine is not left emitting: the next fact is delivered")
end

K.finish("hidden-errors-banners")
