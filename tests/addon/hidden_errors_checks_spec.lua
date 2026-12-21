-- Simulated: what a failing check leaves behind today. The code inside the call throws; the caller keeps its result, raises
-- nothing, and the next action works. Covers the chat mute filter, the player menu, the Friend checks (target, group,
-- guild, mouseover, nameplate) and the group re-read after a save.
local root=arg[1] or "."
local K=dofile(root.."/tests/addon/hidden_errors_support.lua")()
local check,collect,thrower,heard=K.check,K.collect,K.thrower,K.heard
local H=dofile(root.."/tests/addon/harness.lua")
local T=dofile(root.."/tests/addon/presence_absent_support.lua")(root)

-- Chat mute: a throwing match lets the whisper through, releases the filter, and the next whisper is hidden.
do
    local p,s,e=H.fresh(root,{muteBlacklistWhispers=true},{484,800},{region=3,time=110})
    local callbacks={}
    local selfGuid,guid="Player-1234-000000AA","Player-1234-000000AB"
    e.GetLocale=function() return "enUS" end
    e.UnitGUID=function() return selfGuid end
    e.Enum={PermanentChatChannelType={Zone=1,Custom=3}}
    e.C_ChatInfo={GetGeneralChannelID=function() return 59 end,GetChannelInfoFromIdentifier=function() return {} end}
    e.ChatFrameUtil.AddMessageEventFilter=function(event,callback) callbacks[event]=callback end
    s:event("ADDON_LOADED","WhoWho")
    local reports=collect(s)
    local A=p.manual
    assert(A.store.add({region=3,fullName="Elan North",identityState="resolved",membership="blacklist",guid=guid,reasonIds={"other"}},100))
    A.refresh()
    local filter=callbacks.CHAT_MSG_WHISPER
    local function whisper() return filter({},"CHAT_MSG_WHISPER","hello","Elan North",nil,nil,nil,nil,nil,nil,nil,nil,nil,guid) end
    check(A.chatMute.available() and whisper()==true and A.chatMute.hidesWhisper("Elan North",guid)==true,"fixture: a muted whisper is hidden")
    local fail=thrower("standing down")
    local real=p.SavedStanding.of
    p.SavedStanding.of=fail.fn
    -- The handler runs while the filter is busy: a whisper that arrives inside the report passes unfiltered, nothing else changes.
    local inside
    s.errorHandler=function(err) reports[#reports+1]=err; if inside==nil then inside=whisper() end end
    local result,hides=whisper(),A.chatMute.hidesWhisper("Elan North",guid)
    p.SavedStanding.of=real
    check(fail.calls==2,"the match ran and threw in the filter and in the hide check ("..fail.calls..")")
    check(result==false and hides==false,"a throwing match lets the whisper through")
    check(inside==false,"a whisper arriving inside the report is not filtered")
    heard(reports,"standing down",2,"each throwing match is reported with its own text")
    check(whisper()==true and A.chatMute.hidesWhisper("Elan North",guid)==true,"the next whisper is hidden")
end

-- Player menu: a throwing form open leaves the button usable; the next click opens the form.
do
    local W=dofile(root.."/tests/addon/who_click_support.lua")(root)
    local reports=collect(W.s)
    local p=W.p
    W.nearby("Sven Menu","MAGE")
    local buttons={}
    W.menu(nil,{CreateButton=function(_,caption,action) buttons[caption]=action end},{unit="target"})
    local add=buttons[p.L("WhoWho: Add to Friends")]
    check(type(add)=="function","fixture: the menu offers Add to Friends")
    local fail=thrower("open down")
    local real=p.Shell.OpenPlayerAdd
    p.Shell.OpenPlayerAdd=fail.fn
    check(pcall(add),"a throwing form open is not raised out of the menu click")
    p.Shell.OpenPlayerAdd=real
    check(fail.calls==1 and not W.form.form:IsShown(),"the form open ran and threw; no form is shown")
    heard(reports,"open down",1)
    add()
    check(W.form.form:IsShown() and W.form.formName:GetText()=="Sven Menu","the next click opens the form")
end

-- Group, guild and Recent Allies check with the Friend listed nowhere: a throwing note of the absence changes nothing the player sees.
do
    local db,ids=T.seed(1)
    local function world()
        local p,s,e,t,config=T.setup(db,100)
        local reports=collect(s)
        t.unitCount=1; t.units.party1={name="Other North",guid="g9",online=true}
        t.rows={T.guild("Other North","g9",true)}
        e.IsInGroup=function() return true end
        e.GetNumGroupMembers=function() return 2 end
        return p,t,config,reports,s
    end
    -- name: "groupLeft" or "noteAbsent". Returns what the check says, whether the note ran, and the world.
    -- again: the handler starts another check of the Friend while the first still runs; its answer is kept in again.answer.
    local function run(name,text,again)
        local p,t,config,reports,s=world()
        local relog=p.manual.relogRefresh
        local fail=thrower(text or "note down")
        local real=relog[name]
        relog[name]=text and fail.fn or function() fail.calls=fail.calls+1 end
        local record=p.manual.store.get(ids[1])
        if again then s.errorHandler=function(err) reports[#reports+1]=err; again.answer=again.answer or p.manual.targetCheck.check(record) end end
        local message,eligible=p.manual.targetCheck.check(record)
        relog[name]=real
        return message,eligible,fail.calls,p,t,record,config,reports
    end
    for _,name in ipairs({"groupLeft","noteAbsent"}) do
        local base,baseEligible,baseCalls=run(name,nil)
        check(baseCalls==1 and base~=nil,name..": fixture: the absence is noted once by a quiet check")
        local again={}
        local message,eligible,calls,p,t,record,config,reports=run(name,"note down",again)
        check(calls==1,name..": the note ran and threw")
        heard(reports,"note down",1)
        check(again.answer=="Target check already in progress.","a check started by the handler is refused while this one runs")
        check(message==base and eligible==baseEligible and eligible==true,name..": the check says what it says without the failure ("..tostring(message)..")")
        local attempt=p.manual.targetCheck.attempts[ids[1]]
        check(attempt and attempt.message==base and not p.manual.targetCheck.busy,name..": the attempt is kept and the check is not busy")
        -- Next: the same Friend is checked again and the note runs.
        local ran=0
        local relog=p.manual.relogRefresh
        local real=relog[name]
        relog[name]=function(...) ran=ran+1; return real(...) end
        config.time=config.time+10
        p.manual.targetCheck.check(record)
        relog[name]=real
        check(ran==1,name..": the next check runs and notes the absence")
    end
end

-- Target check on a Friend in view: a throwing zone report or group re-read after it keeps the observation.
do
    local db,ids=T.seed(4)
    local p,s,e,t,config=T.setup(db,100)
    local reports=collect(s)
    e.UnitIsPlayer=function() return true end
    e.date=function() return "2026-11-18 12:30" end
    local A=p.manual
    local function look(id,name,guid,classless)
        t.units.target={name=name,guid=guid,online=true}
        e.UnitClass=function() if classless then return nil end return "Mage","MAGE" end
        e.UnitLevel=function() if classless then return nil end return 42 end
        config.time=config.time+10
        return A.targetCheck.check(A.store.get(id))
    end
    local seen=thrower("zone down")
    local real=A.friendZones.seen
    A.friendZones.seen=seen.fn
    -- The handler starts another check while this one runs: it is refused, and nothing of this one is lost.
    local nested
    s.errorHandler=function(err) reports[#reports+1]=err; nested=nested or A.targetCheck.check(A.store.get(ids[2])) end
    local message,eligible=look(ids[1],"Person1 North","g1")
    A.friendZones.seen=real
    check(seen.calls==1,"the zone report ran and threw")
    heard(reports,"zone down",1)
    check(nested=="Target check already in progress.","a check started by the handler is refused while this one runs")
    check(message=="Target observed." and eligible==false and A.targetCheck.observations[ids[1]].level==42,"the observation is kept and reported")
    check(not A.targetCheck.busy and A.targetCheck.attempts[ids[1]].observed==true,"the check is not busy and the attempt is observed")
    local calls=0
    A.friendZones.seen=function(...) calls=calls+1; return real(...) end
    message=look(ids[2],"Person2 North","g2")
    A.friendZones.seen=real
    check(message=="Target observed." and calls==1,"the next check runs and reports the zone")

    -- No class or level: the group re-read after the check throws; the check still says observed.
    local reader=A.unitReader
    local roster=thrower("group down")
    local realRoster=reader.groupRoster
    reader.groupRoster=roster.fn
    nested=nil
    message=look(ids[3],"Person3 North","g3",true)
    reader.groupRoster=realRoster
    check(roster.calls==1,"the group re-read ran and threw")
    heard(reports,"group down",1)
    check(nested=="Target check already in progress.","a check started by the handler is refused while this one runs")
    check(message=="Target observed." and not A.targetCheck.busy and A.targetCheck.attempts[ids[3]].observed==true,"the check still says observed and is not busy")
    local reads=0
    reader.groupRoster=function(...) reads=reads+1; return realRoster(...) end
    message=look(ids[4],"Person4 North","g4",true)
    reader.groupRoster=realRoster
    check(message=="Target observed." and reads>=1,"the next check runs its group re-read")
end

-- Mouseover check: a throwing setting read arms no timer; a throwing repaint after a published check keeps it.
do
    local p,s,e=H.fresh(root,{automaticTarget=false,automaticMouseover=true},nil,{region=3,time=100})
    p.BlacklistBanner.installSightings=function() end
    local clock,units,timers=0,{},{}
    e.C_Timer={NewTimer=function(delay,fn)
        local timer={due=clock+delay,fn=fn}
        function timer:Cancel() self.cancelled=true end
        timers[#timers+1]=timer
        return timer
    end}
    local function advance(to)
        clock=to
        for _,timer in ipairs(timers) do
            if not timer.fired and not timer.cancelled and timer.due<=clock then timer.fired=true; timer.fn() end
        end
    end
    e.issecrettable=function() return false end
    e.InCombatLockdown=function() return false end
    e.C_Secrets={ShouldUnitIdentityBeSecret=function() return false end}
    e.GetTime=function() return clock end
    e.IsInRaid=function() return false end
    e.C_Club={GetGuildClubId=function() end}
    e.C_RecentAllies={IsSystemSupported=function() return false end}
    e.UnitExists=function(unit) return units[unit]~=nil end
    e.UnitIsPlayer=function() return true end
    e.GetUnitName=function(unit) return units[unit].name end
    e.UnitGUID=function(unit) return units[unit].guid end
    e.UnitClass=function() return "Mage","MAGE" end
    e.UnitLevel=function() return 42 end
    e.date=function() return "2026-11-18 12:30" end
    e.UnitIsConnected=function() return true end
    s:event("ADDON_LOADED","WhoWho")
    local reports=collect(s)
    local A=p.manual
    p.manual.friendGroup.recheck=function() end
    local function save(name) return assert(A.store.add({fullName=name,region=3,identityState="resolved",membership="friend",note=""},100)) end
    local a,b,c=save("Ari North"),save("Bea North"),save("Cia North")
    A.refresh()
    local function hover(name,guid)
        units.mouseover={name=name,guid=guid}
        s:event("UPDATE_MOUSEOVER_UNIT")
    end
    check(A.automaticMouseoverEnabled(),"fixture: the mouseover check is on")

    local fail=thrower("setting down")
    local real=A.automaticMouseoverEnabled
    A.automaticMouseoverEnabled=fail.fn
    check(pcall(hover,"Ari North","a"),"a throwing setting read is not raised out of the event")
    A.automaticMouseoverEnabled=real
    check(fail.calls==1 and #timers==0,"the setting read ran and threw; no check was armed")
    heard(reports,"setting down",1)
    clock=1
    hover("Ari North","a"); advance(1.25)
    check(#timers==1 and A.targetCheck.observations[a.id] and A.targetCheck.observations[a.id].level==42,"the next hover arms and runs the check")

    local repaint=thrower("repaint down")
    local realRepaint=p.Shell.RefreshFriends
    p.Shell.RefreshFriends=repaint.fn
    clock=3
    hover("Bea North","b"); advance(3.25)
    p.Shell.RefreshFriends=realRepaint
    check(repaint.calls==1,"the repaint ran and threw")
    heard(reports,"repaint down",1)
    check(A.targetCheck.observations[b.id] and A.targetCheck.observations[b.id].level==42 and not A.targetCheck.busy,"the observation is kept and the check is not busy")
    clock=6
    hover("Cia North","c"); advance(6.25)
    check(A.targetCheck.observations[c.id] and A.targetCheck.observations[c.id].level==42,"the next hover checks again")

    -- A setting read that keeps failing is read on every hover; the reports stay limited.
    local steady=thrower("setting down for good")
    A.automaticMouseoverEnabled=steady.fn
    for _=1,1000 do clock=clock+.1; hover("Ari North","a") end
    A.automaticMouseoverEnabled=real
    check(steady.calls==1000,"every hover read the setting")
    print("1000 hovers over 100 s with a failing setting read: "..#reports.." reports")
    check(#reports==3 and p.Signals.unreported>=1,"the session budget lets one text out 3 times, the rest is counted ("..#reports..")")
    for i=#reports,1,-1 do reports[i]=nil end
end

-- Nameplate check: a throwing zone report keeps the sighting; the next plate is seen.
do
    local p,s,e=H.fresh(root,nil,{484,800},{region=3,time=100})
    local units,frames={},{}
    local function plate(unit)
        if not units[unit] then return end
        frames[unit]=frames[unit] or {GetUnit=function() return unit end,IsForbidden=function() return false end,IsVisible=function() return true end}
        return frames[unit]
    end
    e.GetTime=function() return 100 end
    e.InCombatLockdown=function() return false end
    e.C_Secrets={ShouldUnitIdentityBeSecret=function() return false end}
    e.UnitExists=function(unit) return units[unit]~=nil end
    e.UnitIsPlayer=function() return true end
    e.UnitIsUnit=function() return false end
    e.UnitFactionGroup=function() return "Alliance" end
    e.GetUnitName=function(unit) return units[unit].name end
    e.UnitGUID=function(unit) return units[unit].guid end
    e.UnitClass=function() return "Mage","MAGE" end
    e.UnitLevel=function() return 42 end
    e.date=function() return "2026-11-19 12:30" end
    e.UnitIsConnected=function() return true end
    e.C_NamePlate={GetNamePlateForUnit=function(unit) return plate(unit) end,GetNamePlates=function() return {} end}
    e.C_Timer={NewTimer=function() return {Cancel=function() end} end}
    s:event("ADDON_LOADED","WhoWho")
    local reports=collect(s)
    local A=p.manual
    p.BlacklistBanner.sightingsNameplateEvent=function() end
    local function save(name) return assert(A.save(nil,"friend",name,"",nil)).id end
    local ari,bea=save("Ari North"),save("Bea North")
    local function item(id) for _,record in ipairs(A.records) do if record.id==id then return record end end end
    units.nameplate1={name="Ari North",guid="Player-1-0000000A"}
    units.nameplate2={name="Bea North",guid="Player-1-0000000B"}
    local fail=thrower("zone down")
    local real=A.friendZones.seen
    A.friendZones.seen=fail.fn
    check(pcall(s.event,s,"NAME_PLATE_UNIT_ADDED","nameplate1"),"a throwing zone report is not raised out of the event")
    A.friendZones.seen=real
    check(fail.calls==1,"the zone report ran and threw")
    heard(reports,"zone down",1)
    check(item(ari).source=="Nameplate" and item(ari).presence~=nil,"the sighting is kept and shown")
    local calls=0
    A.friendZones.seen=function(...) calls=calls+1; return real(...) end
    s:event("NAME_PLATE_UNIT_ADDED","nameplate2")
    A.friendZones.seen=real
    check(item(bea).source=="Nameplate" and calls==1,"the next plate is seen and reports its zone")
end

-- Friend save: a throwing group re-read after the publish keeps the save.
do
    local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho")
    local reports=collect(s)
    local A=p.manual
    local fail=thrower("group down")
    local real=A.friendGroup.recheck
    A.friendGroup.recheck=fail.fn
    local saved=A.save(nil,"friend","Ari North","",nil)
    A.friendGroup.recheck=real
    check(fail.calls==1,"the group re-read ran and threw")
    heard(reports,"group down",1)
    check(saved and A.store.get(saved.id) and e.WhowhoAddressBookDB.regions[3][saved.id],"the Friend is saved and published")
    local calls=0
    A.friendGroup.recheck=function(...) calls=calls+1; return real(...) end
    local second=A.save(nil,"friend","Bea North","",nil)
    A.friendGroup.recheck=real
    check(second and A.store.get(second.id) and calls>=1,"the next save works and re-reads the group")
end

K.finish("hidden-errors-checks")
