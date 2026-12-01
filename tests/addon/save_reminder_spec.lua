-- Save reminder: change tracking at the commit points, the 45 min clock, the setting and the holds.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/save_reminder_support.lua")(root)
local check,login=T.check,T.login
local MIN=60

-- Commit points (mark spied): committed changes count, failed saves and drafts do not.
do
    local r=login()
    local p,A=r.p,r.p.manual
    local marks=0
    p.SaveReminder.mark=function() marks=marks+1 end
    local function counted(n,msg) check(marks==n,msg.." (marks="..marks..", want "..n..")") end
    local ari=assert(A.save(nil,"friend","Ari North","",nil))
    counted(1,"a Friend add is a change")
    ari=assert(A.save(ari,"friend",ari.fullName,"a note",nil))
    counted(2,"a Friend note edit is a change")
    assert(A.setFavorite(ari,true))
    counted(3,"a favourite change is a change")
    local bad=assert(A.save(nil,"blacklist","Bad North","",nil,{"other"}))
    counted(4,"a Personal Blacklist add is a change")
    bad=assert(A.save(bad,"blacklist",bad.fullName,"",nil,{"spam"}))
    counted(5,"a Blacklist reasons edit is a change")
    local moved=assert(A.save(A.store.get(ari.id),"blacklist",ari.fullName,"a note",nil,{"other"},true))
    counted(6,"a move to the Blacklist is a change")
    assert(A.move(moved))
    counted(7,"a move back to Friends is a change")
    A.chatMute={available=function() return true end,canMute=function() return true end,muted=function() return false end}
    assert(A.setChatMuted(A.store.get(bad.id),false,function() return true end,function() return true end))
    counted(8,"a chat mute change is a change")
    assert(A.delete(A.store.get(bad.id)))
    counted(9,"a delete is a change")
    -- Not committed: invalid names, a lost ownership check, a missing record.
    check(not A.save(nil,"blacklist","One","",nil,{"other"}),"fixture: a one-part Blacklist name is refused")
    check(not A.save(nil,"friend","Zed North","",nil,nil,false,nil,function() return false end),
        "fixture: a lost ownership check refuses the save")
    check(not A.setFavorite(nil,true),"fixture: no record to favourite")
    check(not A.delete(bad),"fixture: a deleted record cannot be deleted again")
    counted(9,"failed saves leave the count unchanged")
end

-- Guild Blacklist commit points, through the real module.
do
    local G=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
    local b=G.bus()
    local a=b:client("Writer")
    b:advance(5)
    local record=G.add(a,"Shared Pal","MAGE")
    local marks=0
    a.p.SaveReminder.mark=function() marks=marks+1 end
    local scope=assert(a.g.context())
    check(a.g.add("Guild Pal",{"spam"},nil,scope)=="shared" and marks==1,"a direct Guild Blacklist add is a change")
    check(a.g.add("One",{"spam"},nil,scope)=="invalid_name" and marks==1,"a refused add is not a change")
    local shared=G.share(a,record,scope,false)
    check(shared=="shared" and marks==2,"sharing a Personal entry is a change")
    check(a.g.remove("Guild Pal",scope)=="removed" and marks==3,"a Guild Blacklist removal is a change")
    check(a.g.remove("Guild Pal",scope)~="removed" and marks==3,"removing a missing entry is not a change")
end

-- Clock: first reminder 45 min after the first change, then every 45 min while unsaved.
do
    local r=login()
    r.enter()
    check(not r.running() and not r.shown(),"no change, no clock")
    r.advance(10*MIN)
    r.change()
    check(r.running(),"the first change starts the clock")
    r.advance(20*MIN)
    r.change()
    local forbidden=r.s.forbiddenCalls
    r.advance(25*MIN-1)
    check(not r.shown(),"a later change does not restart the clock: nothing before 45 minutes after the first")
    r.advance(1)
    check(r.shown(),"the reminder is due 45 minutes after the first change")
    r.advance(15-1)
    check(r.shown(),"it stays up 15 seconds")
    r.advance(1)
    check(not r.shown(),"and then goes")
    r.advance(45*MIN-15-1)
    check(not r.shown(),"not again before the next 45 minutes")
    r.advance(1)
    check(r.shown(),"it repeats 45 minutes after the previous one")
    r.advance(15)
    r.advance(45*MIN-15)
    check(r.shown(),"and keeps repeating while changes stay unsaved")
    check(r.s.forbiddenCalls==forbidden,"no native timer or other forbidden call")
end

-- The close button dismisses until the next 45 minutes.
do
    local r=login()
    r.enter(); r.change()
    r.advance(45*MIN)
    check(r.shown(),"fixture: shown")
    r.advance(5)
    r.p.SaveReminder.close()
    check(not r.shown(),"close dismisses it")
    r.advance(10)
    check(not r.shown(),"and it stays dismissed")
    r.advance(45*MIN-15-1)
    check(not r.shown(),"until the next period")
    r.advance(1)
    check(r.shown(),"which shows it again, with a full 15 seconds")
    r.advance(14)
    check(r.shown(),"fixture: the old show count does not cut it short")
    r.p.SaveReminder.close(); r.p.SaveReminder.close()
    check(not r.shown(),"closing twice is harmless")
end

-- A load starts clean: the next session has no clock and nothing unsaved.
do
    local r=login()
    r.enter(); r.change()
    local fresh=login()
    fresh.enter()
    check(not fresh.running(),"a new load has no pending reminder")
    fresh.advance(3*60*MIN)
    check(not fresh.shown(),"a new load never shows a stale reminder")
end

-- Setting: on by default, saves without the key load on, off stops everything, on again resumes.
do
    check(login().p.db.saveReminder==true,"on by default")
    check(login{prefs={scale=1}}.p.db.saveReminder==true,"a save without the key loads on")
    check(login{prefs={saveReminder=false}}.p.db.saveReminder==false,"a saved off stays off")
    local r=login{prefs={saveReminder=false}}
    r.enter(); r.change()
    check(not r.running(),"off: a change starts no clock")
    r.advance(3*60*MIN)
    check(not r.shown(),"off: never shown")
    r.p.db.saveReminder=true
    r.p.SaveReminder.refresh()
    check(r.running(),"on again with unsaved changes resumes the clock")
    r.advance(45*MIN-1)
    check(not r.shown(),"a fresh 45 minutes: not before")
    r.advance(1)
    check(r.shown(),"the reminder comes 45 minutes after turning it on")
    r.p.db.saveReminder=false
    r.p.SaveReminder.refresh()
    check(not r.shown() and not r.running(),"turning it off hides it and stops the clock")
    r.advance(3*60*MIN)
    check(not r.shown(),"and it stays quiet")
    r.p.db.saveReminder=true
    r.p.SaveReminder.refresh()
    r.advance(20*MIN)
    r.p.SaveReminder.refresh()
    r.advance(25*MIN)
    check(r.shown(),"refreshing while on does not restart the clock")
end

-- Off then on mid-wait: the clock counts a fresh 45 minutes from turning it on.
do
    local r=login()
    r.enter(); r.change()
    r.advance(30*MIN)
    r.p.db.saveReminder=false; r.p.SaveReminder.refresh()
    r.p.db.saveReminder=true; r.p.SaveReminder.refresh()
    r.advance(45*MIN-1)
    check(not r.shown(),"resumed with a fresh clock, not the old 30 minutes")
    r.advance(1)
    check(r.shown(),"and due 45 minutes after turning it on")
end

-- The Settings checkbox flips the key and the clock.
do
    local r=login()
    local S=r.p.Shell
    r.p.Toggle()
    r.enter(); r.change()
    S.nav.settings:Click(); S.settingsTabs.general:Click()
    local box=S.saveReminder
    check(box:IsVisible() and box:GetChecked() and box.state:GetText()=="On","the checkbox shows On by default")
    box:Click()
    check(r.p.db.saveReminder==false and not r.running() and not box:GetChecked(),"clicking turns it off and stops the clock")
    box:Click()
    check(r.p.db.saveReminder==true and r.running(),"clicking again resumes it")
end

-- The setting is read when the reminder falls due: off without a refresh never shows, and the missed one is not replayed.
do
    local r=login()
    r.enter(); r.change()
    r.p.db.saveReminder=false
    r.advance(45*MIN)
    check(not r.shown(),"off at the due time: not shown")
    r.p.db.saveReminder=true
    r.s:event("PLAYER_REGEN_ENABLED")
    check(not r.shown(),"the missed reminder is dropped, not replayed")
end

-- Holds: combat waits for the end of combat, a loading screen for the world.
do
    local r=login{combat=true}
    r.change()
    r.advance(45*MIN)
    check(not r.shown(),"never in combat or before the world is entered")
    r.enter()
    check(not r.shown(),"still held in combat after the loading screen")
    r.endCombat()
    check(r.shown(),"shown when combat ends")
    r.leave()
    check(not r.shown(),"a loading screen takes it down")
    r.advance(60)
    check(not r.shown(),"it does not show during the loading screen")
    r.enter()
    check(r.shown(),"it returns once the world is entered")
    r.advance(14)
    check(r.shown(),"with a fresh 15 seconds")
    r.advance(1)
    check(not r.shown(),"and then goes")
    r.advance(10*MIN)
    check(not r.shown(),"a missed reminder does not repeat before the next period")
end

-- Before the first loading screen ends nothing shows, even out of combat.
do
    local r=login()
    r.change()
    r.advance(45*MIN)
    check(not r.shown(),"held until the world is entered")
    r.enter()
    check(r.shown(),"shown on entering the world")
end

-- A combat hold also polls every 2 seconds, in case the end-of-combat event is missed.
do
    local r=login()
    r.enter(); r.change()
    r.combat=true
    r.advance(45*MIN)
    check(not r.shown(),"held in combat")
    r.combat=false
    r.advance(1)
    check(not r.shown(),"the poll is every 2 seconds")
    r.advance(1)
    check(r.shown(),"shown at the first poll after combat")
end

-- Late install (already in the world): no loading screen to wait for.
do
    local r=login{loggedIn=true}
    r.change()
    r.advance(45*MIN)
    check(r.shown(),"already in the world: shown without a loading screen event")
end

print(string.format("RESULT save-reminder %d passed 0 failed",T.count))
