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

-- Not changes: observations, online times, class metadata and peer sync write SavedVariables but never mark.
do
    local r=login()
    local p,A,e=r.p,r.p.manual,r.e
    local ari=assert(A.save(nil,"friend","Ari North","",nil))
    local marks=0
    p.SaveReminder.mark=function() marks=marks+1 end
    local before=e.WhowhoAddressBookDB
    check(A.publishPlayerEvidence({source="chat",name=ari.fullName,guid="Player-1-0000001",region=3,class="MAGE",at=100})==true
        and e.WhowhoAddressBookDB~=before,"fixture: a metadata publish wrote")
    check(marks==0,"a metadata publish is not a change")
    before=e.WhowhoAddressBookDB
    local seen=A.observe(ari,"Player-1-0000001","Target",200,"MAGE",60,function() return true end)
    check(seen==true and e.WhowhoAddressBookDB~=before,"fixture: an observation wrote")
    check(marks==0,"an observation is not a change")
    before=e.WhowhoAddressBookDB
    A.noteOnline(ari.id,3,ari.fullName,"Player-1-0000001",300)
    check(A.flushOnline()==true and e.WhowhoAddressBookDB~=before,"fixture: the online time wrote")
    check(marks==0,"flushing online times is not a change")
end

-- Peer sync: entries and details received into the Guild Blacklist are not the user's change.
do
    local G=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
    local b=G.bus()
    local a,peer=b:client("Sender"),b:client("Receiver")
    b:advance(5)
    local record=G.add(a,"Shared Pal","MAGE")
    local marks=0
    peer.p.SaveReminder.mark=function() marks=marks+1 end
    check(G.share(a,record,assert(a.g.context()),true)=="shared","fixture: shared with details")
    b:advance(5)
    local row=G.rows(peer)["Shared Pal"]
    check(row and row.note=="private note","fixture: the peer received the entry and its details")
    check(marks==0,"received entries and details are not a change")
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
    -- Without the reminder module the Guild Blacklist still saves; each missed mark is reported once.
    local reports={}
    a.s.errorHandler=function(err) reports[#reports+1]=err end
    a.p.SaveReminder=nil
    check(a.g.add("Other Pal",{"spam"},nil,scope)=="shared" and a.g.remove("Other Pal",scope)=="removed",
        "the Guild Blacklist add and removal succeed without the reminder")
    check(#reports==2 and tostring(reports[1]):find("SaveReminder",1,true) and tostring(reports[2]):find("SaveReminder",1,true),
        "the add and the removal each report the missing reminder once")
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
    check(box:IsVisible() and box:GetChecked() and box.selected,"the checkbox is checked by default")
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

-- A long hold must not stack a second reminder: the period boundary reached while it shows is skipped.
do
    local r=login()
    r.enter(); r.change()
    r.combat=true
    r.advance(45*MIN+44*MIN+55)
    r.endCombat()
    check(r.shown(),"fixture: shown at 89:55, held 44:55 past due")
    r.advance(15)
    check(not r.shown(),"fixture: gone after 15 seconds, across the 90:00 boundary")
    r.advance(5)
    check(not r.shown(),"no second reminder right after")
    r.advance(44*MIN+45)
    check(r.shown(),"the next one comes a period after 90:00")
end

-- A long first frame (loading screen) counts for at most 1 second.
do
    local r=login()
    r.enter(); r.change()
    local f=r.clock()
    f.scripts.OnUpdate(f,3600)
    check(not r.shown(),"a huge first frame does not jump the 45 minute clock")
    r.advance(45*MIN-2)
    check(not r.shown(),"it counted 1 second")
    r.advance(1)
    check(r.shown(),"and the reminder is due 45 minutes on")
    f.scripts.OnUpdate(f,3600)
    check(r.shown(),"a huge frame does not cut the 15 seconds short")
    r.advance(13)
    check(r.shown(),"it counted 1 second")
    r.advance(1)
    check(not r.shown(),"and ends 15 seconds in")
end

-- An unreadable combat state fails closed.
do
    local unreadable=false
    local r=login{env=function(e) e.InCombatLockdown=function() if not unreadable then return false end end end}
    r.enter(); r.change()
    r.advance(45*MIN-4)
    unreadable=true
    r.advance(10)
    check(not r.shown(),"combat state unreadable: not shown")
    unreadable=false
    r.advance(2)
    check(r.shown(),"shown once it reads again")
end

-- A failing event registration cannot abort the install.
do
    local r=login{loggedIn=true,env=function(e)
        local create=e.CreateFrame
        e.CreateFrame=function(kind,name,...)
            local f=create(kind,name,...)
            if name=="WhowhoSaveReminderClock" then f.RegisterEvent=function() error("blocked") end end
            return f
        end
    end}
    r.change()
    r.advance(45*MIN)
    check(r.shown(),"install finishes when registering events fails")
end

-- Cross-module calls are guarded: without SaveReminder, saves, the achievement pump and listen still work.
do
    local boot={}
    local r=login{timers=true,env=function(e,s) e.WhowhoPreview.SaveReminder=nil; s.errorHandler=function(err) boot[#boot+1]=err end end}
    r.enter()
    check(r.p.SaveReminder==nil,"fixture: the module is absent during Init")
    check(r.p.initialized and #boot==1 and tostring(boot[1]):find("SaveReminder",1,true),"the failed reminder install is reported once and boot completes")
    local reports={}
    r.s.errorHandler=function(err) reports[#reports+1]=err end
    r.p.Signals.limits.text,r.p.Signals.limits.total=math.huge,math.huge -- this case pins one report per change; the session budget has its own spec
    r.change()
    local ari=r.p.manual.records[1]
    check(ari and ari.fullName=="Ari North","a save succeeds without the reminder")
    -- Failures in a row back off, so the changes are spread over the session clock, as a player's are.
    local function later() r.config.time=r.config.time+10 end
    later()
    check(r.p.manual.setFavorite(ari,true),"a favourite change succeeds too")
    later()
    check(r.p.manual.delete(r.p.manual.store.get(ari.id)),"and a delete")
    later()
    local bad=assert(r.p.manual.save(nil,"blacklist","Bad North","",nil,{"other"}))
    local A=r.p.manual
    local realMute=A.chatMute
    A.chatMute={available=function() return true end,canMute=function() return true end,muted=function() return false end}
    later()
    check(A.setChatMuted(A.store.get(bad.id),false,function() return true end,function() return true end),"a chat mute change succeeds too")
    A.chatMute=realMute
    -- One report per change: save, favourite, delete, second save, chat mute.
    local missing=0
    for _,err in ipairs(reports) do if tostring(err):find("SaveReminder",1,true) then missing=missing+1 end end
    check(#reports==5 and missing==5,"each change reports the missing reminder once")
    r.p.Toggle()
    r.p.Shell.nav.settings:Click()
    r.p.Shell.settingsTabs.general:Click()
    local toggle=r.p.Shell.saveReminder
    local off=toggle:GetChecked()
    check(pcall(toggle.Click,toggle) and r.p.db.saveReminder==false and toggle:GetChecked()~=off,"the Settings toggle still stores the value")
    r.advance(10*MIN)
    r.report("testBanner")
    r.advance(2)
    check(r.title()=="False Alarm","the achievement banner still pumps: listen ran although the install failed")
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

-- UIParent hidden (Alt+Z, cinematic): a due reminder waits for it.
do
    local r=login()
    r.enter(); r.change()
    r.e.UIParent:Hide()
    r.advance(45*MIN)
    check(not r.shown() and not (r.card() and r.card():IsShown()),"UIParent hidden: not shown")
    r.advance(10)
    check(not r.shown(),"still held")
    r.e.UIParent:Show()
    r.advance(2)
    check(r.shown() and r.card():IsShown(),"UIParent shown: shown at the next poll")
end

-- A reminder due across a zone waits for LOADING_SCREEN_DISABLED, not the entry.
do
    local r=login()
    r.enter(); r.change()
    r.leave()
    r.advance(45*MIN)
    r.s:event("PLAYER_ENTERING_WORLD")
    r.advance(4)
    check(not r.shown(),"entered, loading screen still up: not shown")
    r.s:event("LOADING_SCREEN_DISABLED")
    check(r.shown(),"shown when the loading screen ends")
    local f=login{env=function(e)
        local create=e.CreateFrame
        e.CreateFrame=function(...)
            local n=create(...)
            local register=n.RegisterEvent
            n.RegisterEvent=function(self,event)
                if event=="LOADING_SCREEN_DISABLED" then error("cannot register") end
                return register(self,event)
            end
            return n
        end
    end}
    f.s:event("PLAYER_ENTERING_WORLD"); f.change()
    f.leave()
    f.advance(45*MIN)
    f.s:event("PLAYER_ENTERING_WORLD")
    check(f.shown(),"event not registered: the entry releases it")
end

-- LOADING_SCREEN_DISABLED registered but never fires: the entry releases the reminder after 10 s.
do
    local r=login()
    r.enter(); r.change()
    r.leave()
    r.advance(45*MIN)
    r.s:event("PLAYER_ENTERING_WORLD")
    r.advance(9)
    check(not r.shown(),"held during the fallback")
    r.advance(1.5)
    check(r.shown(),"shown after the fallback")
    -- Off the 2 s poll phase: the fallback itself shows it at 10 s, not the next poll.
    local o=login()
    o.enter(); o.change()
    o.leave()
    o.advance(45*MIN+1)
    o.s:event("PLAYER_ENTERING_WORLD")
    o.advance(10)
    check(o.shown(),"shown at the end of the fallback")
    -- The event inside the window shows it at the event, once.
    local s=login()
    s.enter(); s.change()
    s.leave()
    s.advance(45*MIN)
    s.s:event("PLAYER_ENTERING_WORLD")
    s.advance(5)
    s.s:event("LOADING_SCREEN_DISABLED")
    check(s.shown(),"shown at the event")
    s.advance(15)
    check(not s.shown(),"hidden after its 15 s")
    s.advance(10)
    check(not s.shown(),"the fallback does not show it a second time")
    -- Leaving during the wait stays away.
    local l=login()
    l.enter(); l.change()
    l.leave()
    l.advance(45*MIN)
    l.s:event("PLAYER_ENTERING_WORLD")
    l.advance(5)
    l.leave()
    l.advance(8)
    check(not l.shown(),"leaving during the fallback: still away")
end

-- After Show every label is cleared and set again (the client skips unchanged text and lays nothing out on a frame never shown).
do
    local r=login()
    r.enter(); r.change()
    r.advance(45*MIN)
    check(r.shown(),"first show")
    r.advance(15)
    local card,log=r.card(),{}
    local function wrap(node,name,tag)
        local orig=node[name]
        node[name]=function(self,v) log[#log+1]=tag..":"..tostring(v); return orig(self,v) end
    end
    wrap(card,"Show","Show")
    for _,key in ipairs({"title","rule"}) do wrap(card[key],"SetText",key) end
    r.advance(45*MIN-10)
    check(r.shown(),"second show")
    local function at(entry,from) for i=from or 1,#log do if log[i]==entry then return i end end end
    local show=at("Show:nil")
    check(show~=nil,"the card is shown")
    for _,key in ipairs({"title","rule"}) do
        local clear=at(key..":",show)
        check(clear~=nil and at(key..":"..card[key]:GetText(),clear)~=nil,key.." is cleared then set again after Show")
    end
end

print(string.format("RESULT save-reminder %d passed 0 failed",T.count))
