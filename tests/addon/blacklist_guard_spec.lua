-- Warning on a blacklisted player's group invite or whisper. Simulated; the client's payloads are unverified.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,shown=T.check,T.shown

-- mute: install a chat filter registry so chat mute really hides whispers.
local function world(mute)
    local prepare=mute and function(e)
        e.ChatFrameUtil.AddMessageEventFilter=function() return true end
        e.C_ChatInfo={GetGeneralChannelID=function() return 59 end}
    end
    local p,s,e,A,w=T.guildWorld(nil,prepare)
    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    w.sounds=function() return sounds end
    w.live=function() return e.WhowhoBlacklistLiveBanner end
    function w.invite(name,guid) s:event("PARTY_INVITE_REQUEST",name,false,false,false,false,false,false,guid) end
    function w.whisper(name,guid) s:event("CHAT_MSG_WHISPER","hi",name,"","","","",0,0,"",0,0,guid) end
    function w.clear() p.BlacklistBanner.hideLive() end
    -- The guard's own timer frame: an OnUpdate holder that is neither the sightings observer nor the banner.
    function w.timer()
        local found
        for _,node in ipairs(s.nodes) do
            if node.handlers and node.handlers.OnUpdate and node~=s.observer and node~=w.live() then found=node end
        end
        return found
    end
    return p,s,e,A,w
end

do
    local p,s,e,A,w=world()
    local B=p.BlacklistBanner
    s:add("Rex Hunter","gp1")
    s:add("Old Friend","gf1",nil,"friend")
    w.listed["Old Friend"]=true
    s:add("Guild Person","gg1",nil,"friend")
    check(A.blacklistGuard.available(),"the guard is available once its events are registered")

    w.invite("Rex Hunter","gp1")
    local live=w.live()
    check(shown(live) and live.character:GetText()=="Rex Hunter","a Personal entry's invite shows the banner")
    check(live.reasons:GetText():find("^Invited you · ") and w.sounds()==1,"the banner names the action and plays the sound")
    w.clear()
    w.invite("Rex Hunter","gp1")
    check(not shown(live) and w.sounds()==1,"a duplicate invite event warns once")
    s.advance(2)
    w.invite("Rex Hunter","gp1")
    check(shown(live) and w.sounds()==2,"a later invite warns again")

    w.clear(); s.advance(2)
    w.whisper("Rex Hunter","gp1")
    check(shown(live) and live.reasons:GetText():find("^Whispered you · ") and w.sounds()==3,"a Personal entry's whisper warns")
    w.clear(); s.advance(10)
    w.whisper("Rex Hunter","gp1")
    check(not shown(live) and w.sounds()==3,"a second whisper inside 30 s is silent")
    s.advance(21)
    w.whisper("Rex Hunter","gp1")
    check(shown(live) and w.sounds()==4,"a whisper after 30 s warns again")

    w.clear()
    w.invite("Guild Person","gg1")
    check(shown(live) and live.character:GetText()=="Guild Person" and live.reasons:GetText():find("Guild Blacklist",1,true),
        "a Friend who is on the Guild Blacklist still gets the Guild warning")
    w.clear()
    w.listed={["Guild Only"]=true}
    s.advance(40)
    w.whisper("Guild Only","gg2")
    check(shown(live) and live.reasons:GetText():find("^Whispered you · Guild Blacklist"),"a Guild entry's whisper warns")

    w.clear(); w.listed={}
    local before=w.sounds()
    w.invite("Old Friend","gf1"); w.whisper("Nobody Here","gn1"); w.invite("Nobody Here","gn1")
    check(not shown(live) and w.sounds()==before,"a Friend off the Guild list and an unlisted player give nothing")

    w.invite("New Name","gp1")
    check(shown(live) and live.character:GetText()=="New Name","a renamed saved player matches by GUID")
    w.clear()

    s.advance(40)
    before=w.sounds()
    w.invite("Rex","")
    w.invite("Rex",nil)
    w.invite(s.secret,"gp1")
    w.invite("Rex Hunter",s.secret)
    w.whisper(s.secret,"gp1")
    w.invite(nil,"gp1")
    check(not shown(live) and w.sounds()==before,"a one-part name and unreadable values match nothing")
    -- A secret string (not a table) must be refused too.
    local real=e.issecretvalue
    e.issecretvalue=function(v) return v=="SECRET-STRING" or real(v) end
    w.invite("Rex Hunter","SECRET-STRING")
    w.invite("SECRET-STRING","gp1")
    w.whisper("SECRET-STRING","gp1")
    check(not shown(live) and w.sounds()==before,"a secret string name or GUID matches nothing")
    e.issecretvalue=real
    w.invite("Rex Hunter",nil)
    check(not shown(live),"a two-part name without a GUID does not match an entry that holds a GUID")

    -- The warning fades and hides by itself, once, and the timer stops.
    s.advance(5)
    w.invite("Rex Hunter","gp1")
    check(shown(live),"fixture: a warning to time out")
    local timer=w.timer()
    check(timer,"the guard owns a timer frame")
    local alphas={}
    live.SetAlpha=function(_,alpha) alphas[#alphas+1]=alpha end
    timer.handlers.OnUpdate(timer,5)
    check(shown(live) and #alphas==0,"the banner holds for a while")
    timer.handlers.OnUpdate(timer,3.25)
    check(shown(live) and alphas[#alphas]>0 and alphas[#alphas]<1,"then fades")
    timer.handlers.OnUpdate(timer,5)
    check(not shown(live) and not timer.handlers.OnUpdate and not B.liveOwner(),"and hides, and the timer stops")

    -- A hidden UI does not leave the banner stuck.
    s.advance(5)
    w.invite("Rex Hunter","gp1")
    e.UIParent:Hide()
    timer=w.timer()
    timer.handlers.OnUpdate(timer,9)
    check(not shown(live) and not timer.handlers.OnUpdate,"the timer finishes while the UI is hidden")
    e.UIParent:Show()

    -- Another owner takes the live frame: the guard's timer stops and leaves it alone.
    s.advance(5)
    w.invite("Rex Hunter","gp1")
    timer=w.timer()
    timer.handlers.OnUpdate(timer,8.2)
    B.showLive("Other Name","Other",nil)
    local other=B.liveOwner()
    live.SetAlpha=function(_,alpha) alphas[#alphas+1]=alpha end
    alphas={}
    timer.handlers.OnUpdate(timer,1)
    check(shown(live) and #alphas==0 and B.liveOwner()==other and not timer.handlers.OnUpdate,
        "a banner another owner paints is not faded or hidden by the guard")
    w.clear()

    -- Prune keeps the cooldown table small.
    local handle
    for i=1,debug.getinfo(A.blacklistGuard.onEvent,"u").nups do
        local name,value=debug.getupvalue(A.blacklistGuard.onEvent,i)
        if name=="handle" then handle=value end
    end
    local last=T.upvalue(handle,"lastWarned")
    s.advance(40)
    w.invite("Rex Hunter","gp1")
    s.advance(35)
    w.invite("Rex Hunter","gp1")
    local n=0 for _ in pairs(last) do n=n+1 end
    check(n==1,"expired cooldown entries are pruned")
    w.clear()

    -- Switch off: nothing, whatever the event.
    s.advance(40)
    before=w.sounds()
    p.db.guardWarn=false
    w.invite("Rex Hunter","gp1"); w.whisper("Rex Hunter","gp1")
    check(not shown(live) and w.sounds()==before,"with the switch off nothing is shown")
    p.db.guardWarn=true

    -- A throwing match is reported, never raised; the next event works.
    local reported
    s.errorHandler=function(err) reported=err end
    local match=p.BlacklistSightingRead.savedSighting
    p.BlacklistSightingRead.savedSighting=function() error("boom",0) end
    w.invite("Rex Hunter","gp1")
    p.BlacklistSightingRead.savedSighting=match
    check(not shown(live) and reported=="boom","a throwing match shows nothing, is reported and does not raise")
    s.advance(5)
    w.invite("Rex Hunter","gp1")
    check(shown(live),"the next event still works after a throw")
    w.clear()

    -- Reentrancy: an event raised while one is handled is dropped.
    s.advance(5)
    before=w.sounds()
    w.listed={["Guild Only"]=true}
    p.BlacklistSightingRead.savedSighting=function(...)
        w.invite("Guild Only","gg2")
        return match(...)
    end
    w.invite("Rex Hunter","gp1")
    p.BlacklistSightingRead.savedSighting=match
    check(w.sounds()==before+1 and live.character:GetText()=="Rex Hunter","a nested event is dropped")
    w.clear()

    -- A book, region or client region that changed during the match shows nothing.
    s.advance(5)
    before=w.sounds()
    local book,region=A.store,A.region
    for _,change in ipairs({
        function() A.store={} end,
        function() A.region=4 end,
        function() s.region(4) end}) do
        p.BlacklistSightingRead.savedSighting=function(...) local r=match(...); change(); return r end
        w.invite("Rex Hunter","gp1")
        p.BlacklistSightingRead.savedSighting=match
        A.store,A.region=book,region; s.region(region)
        check(not shown(live) and w.sounds()==before,"a changed book or region shows nothing")
        s.advance(2)
    end

    -- A party or raid instance shows nothing.
    e.IsInInstance=function() return true,"raid" end
    w.invite("Rex Hunter","gp1")
    check(not shown(live) and w.sounds()==before,"inside a raid instance nothing is shown")
    e.IsInInstance=function() return false,"none" end

    -- The Test banner stays; no cooldown is burned.
    B.toggleTest()
    local sounds=w.sounds()
    w.invite("Rex Hunter","gp1")
    check(B.testShown() and not shown(live) and w.sounds()==sounds and not B.liveOwner(),
        "with the Test banner shown nothing changes")
    B.hideTest()
    w.invite("Rex Hunter","gp1")
    check(shown(live) and w.sounds()==sounds+1,"the same invite warns once the Test banner is gone")
    w.clear()

    -- Typed entries without a GUID: an empty GUID string is no shared cooldown key.
    s.advance(40)
    for _,name in ipairs({"Typed One","Typed Two"}) do
        assert(A.store.add({region=3,fullName=name,identityState="resolved",membership="blacklist",reasonIds={"other"}},100))
    end
    A.refresh()
    w.whisper("Typed One","")
    local first=shown(live)
    w.clear()
    w.whisper("Typed Two","")
    check(first and shown(live) and live.character:GetText()=="Typed Two","an empty GUID shares no cooldown between players")
    w.clear()

    -- Not ready or malformed input stops before any match (no error is raised or reported).
    s.advance(40)
    local silent=0
    s.errorHandler=function() silent=silent+1 end
    before=w.sounds()
    A.store=nil; w.invite("Rex Hunter","gp1"); A.store=book
    A.region=nil; w.invite("Rex Hunter","gp1"); A.region=region
    w.invite(5,nil); w.invite("",nil); w.whisper("Rex-Hunter","gp1")
    check(silent==0 and not shown(live) and w.sounds()==before,"no store, region or usable name: nothing, no error")
    -- A saved GUID the client marks secret matches nothing.
    local real2=e.issecretvalue
    e.issecretvalue=function(v) return v=="gp1" or real2(v) end
    w.invite("Rex Hunter","gp1")
    e.issecretvalue=real2
    check(not shown(live) and silent==0,"a GUID read as secret is never matched, even when it equals a saved GUID")

    -- A throwing tick is backed off; the skipped frames still count toward the banner's age.
    s.advance(40)
    s.errorHandler=function() end
    w.invite("Rex Hunter","gp1")
    timer=w.timer()
    local alphaAt=B.alphaAt
    B.alphaAt=function() error("tick boom",0) end
    for _=1,3 do pcall(timer.handlers.OnUpdate,timer,1) end
    B.alphaAt=alphaAt; s.advance(1)
    timer.handlers.OnUpdate(timer,5.6)
    check(not shown(live),"frames skipped by the back-off still age the banner")
    w.clear()
end

do
    -- Chat mute: a muted Personal whisper is silent; Friend-on-Guild and Guild-only whispers are warned; invites always are.
    local p,s,e,A,w=world(true)
    local live=w.live
    local guid="Player-1234-000000AB"
    s:add("Mute Me",guid)
    s:add("Guild Friend","Player-1234-000000AC",nil,"friend")
    w.listed={["Guild Friend"]=true,["Guild Only"]=true}
    check(A.chatMute.available() and p.db.muteBlacklistWhispers==false,"fixture: chat mute is installed")
    w.whisper("Mute Me",guid)
    check(shown(live()),"an unmuted entry's whisper warns")
    w.clear(); s.advance(40)
    p.db.muteBlacklistWhispers=true
    local before=w.sounds()
    w.whisper("Mute Me",guid)
    check(not shown(live()) and w.sounds()==before,"a whisper chat mute hides gives no warning")
    w.invite("Mute Me",guid)
    check(shown(live()),"an invite from a muted player still warns")
    w.clear()
    w.whisper("Guild Friend","Player-1234-000000AC")
    check(shown(live()) and live().reasons:GetText():find("Guild Blacklist",1,true),"a Friend on the Guild list is warned though mute is on")
    w.clear()
    w.whisper("Guild Only","Player-1234-000000AD")
    check(shown(live()),"a Guild-only player is warned though mute is on")
    w.clear()

    -- A hyphenated chat author is read by the shared helper; mute keeps its own rule.
    s.advance(40)
    p.db.muteBlacklistWhispers=false
    e.RegionalUniqueNamesEnabled=function() return true end
    e.C_NameUtil={ReplaceSurnameSeparatorWithLinkSeparator=function(name) return (name:gsub(" ","-")) end}
    w.whisper("Mute-Me",guid)
    check(shown(live()) and live().character:GetText()=="Mute Me","a First-Second chat author is matched under its plain name")
    w.clear()
end

do
    -- Not installed filter: an entry marked muted still warns.
    local p,s,e,A,w=world()
    p.db.muteBlacklistWhispers=true
    s:add("Mute Me","gm1")
    w.whisper("Mute Me","gm1")
    check(not A.chatMute.available() and shown(w.live()),"without a chat filter a muted entry's whisper still warns")
end

do
    -- Sightings and guard share the frame: neither hides or fades the other's banner.
    local p,s,e,A,w=world()
    local B=p.BlacklistBanner
    s:add("Rex Hunter","gp1")
    s:add("Target One","gt1")
    s:add("Target Two","gt2")
    local live=w.live
    -- A sightings banner at age ~7 s; the guard takes the frame; the guard banner keeps its own full hold.
    s:set("target","Target One","gt1",true)
    s:tick(.1)
    check(shown(live()) and live().character:GetText()=="Target One","fixture: a sightings banner")
    s:tick(7)
    w.invite("Rex Hunter","gp1")
    check(live().character:GetText()=="Rex Hunter","the guard banner takes the frame")
    local timer=w.timer()
    s:tick(2)
    check(shown(live()) and live().character:GetText()=="Rex Hunter","sightings does not hide the guard banner")
    timer.handlers.OnUpdate(timer,7)
    check(shown(live()),"the guard banner holds its full time")
    timer.handlers.OnUpdate(timer,1.6)
    check(not shown(live()),"and the guard hides it")
    s:set("target",nil,nil,true); s:tick(6)

    -- A sightings banner shown in the guard's fade window keeps its full hold.
    s.advance(100)
    w.invite("Rex Hunter","gp1")
    timer=w.timer()
    timer.handlers.OnUpdate(timer,8.2)
    s:set("target","Target Two","gt2",true)
    s:tick(.1)
    check(shown(live()) and live().character:GetText()=="Target Two","a sightings banner arrives in the fade window")
    timer.handlers.OnUpdate(timer,1)
    check(shown(live()) and not timer.handlers.OnUpdate,"the guard timer stops without touching it")
    s:tick(6)
    check(shown(live()),"it keeps its full hold")
    s:tick(3)
    check(not shown(live()),"and sightings hides it afterwards")
    s:set("target",nil,nil,true); s:tick(6)

    -- A queued sighting is served once the guard takes the frame from the one on display.
    s.advance(100)
    s:set("target","Target One","gt1",true)
    s:tick(.1)
    s:set("mouseover","Target Two","gt2",true)
    s:tick(.1)
    w.invite("Rex Hunter","gp1")
    s:tick(.5)
    check(shown(live()) and live().character:GetText()=="Target Two","a queued sighting is not left waiting")

    -- Nothing polls once the guard took the frame: the dropped state itself must wake the queue.
    s:set("target",nil,nil,true); s:set("mouseover",nil,nil,true); s:tick(6)
    s.advance(100)
    s:set("mouseover","Target One","gt1",true)
    s:tick(.1)
    s:set("target","Target Two","gt2",true)
    s:tick(.1)
    s:set("mouseover",nil,nil,true)
    s:tick(.1)
    check(live().character:GetText()=="Target One","fixture: the first banner is still shown, the second waits")
    w.invite("Rex Hunter","gp1")
    s:tick(.5)
    check(shown(live()) and live().character:GetText()=="Target Two","a queued sighting is served though nothing else polls")
    s:set("target",nil,nil,true); s:tick(6)
end

do
    -- Sightings events leave a guard banner alone.
    local p,s,e,A,w=world()
    local B=p.BlacklistBanner
    s:add("Rex Hunter","gp1")
    w.invite("Rex Hunter","gp1")
    local owner=B.liveOwner()
    check(shown(w.live()) and owner,"fixture: a guard banner with sightings idle")
    s:event("PLAYER_LEAVING_WORLD")
    check(shown(w.live()) and B.liveOwner()==owner,"leaving the world does not hide a banner sightings never painted")
    s:event("PLAYER_ENTERING_WORLD")
    check(shown(w.live()) and B.liveOwner()==owner,"entering the world does not either")
end

do
    -- Input guards, cooldown keys and install without a book.
    local p,s,e,A,w=world()
    local live=w.live
    s:add("Rex Hunter","gp1")
    s:add("Other Rex","gp2")
    local silent=0
    s.errorHandler=function() silent=silent+1 end
    local real=e.issecretvalue
    for _,secret in ipairs({"Rex Hunter","gp1"}) do
        e.issecretvalue=function(v) return v==secret or real(v) end
        w.invite("Rex Hunter","gp1"); w.whisper("Rex Hunter","gp1")
        check(not shown(live()) and w.sounds()==0 and silent==0,"a secret string equal to the saved "..secret.." matches nothing")
    end
    e.issecretvalue=real
    for _,guid in ipairs({5,true,{}}) do
        w.invite("Rex Hunter",guid); w.whisper("Rex Hunter",guid)
    end
    w.invite("","gp1"); w.whisper("","gp1")
    check(not shown(live()) and w.sounds()==0 and silent==0,"a non-string GUID or an empty name matches nothing, with no error")

    -- The cooldown is per GUID: another sender is not silenced; a rename of the same GUID is.
    w.whisper("Rex Hunter","gp1")
    check(shown(live()) and w.sounds()==1,"fixture: first whisper warns")
    w.clear()
    w.whisper("Other Rex","gp2")
    check(shown(live()) and w.sounds()==2,"a whisper from another GUID is not on the first sender's cooldown")
    w.clear()
    w.whisper("New Name","gp1")
    check(not shown(live()) and w.sounds()==2,"the same GUID under another name shares one cooldown")

    local guard=A.blacklistGuard
    guard.install(function() return false end)
    local book=A.store
    A.store=nil
    check(guard.install(function() return true end)==false and not guard.available(),"install without a book leaves the guard unavailable")
    A.store=book
end

do
    -- Auto-decline of group invites.
    local p,s,e,A,w=world()
    local B=p.BlacklistBanner
    local live=w.live
    s:add("Rex Hunter","gp1")
    s:add("Guild Friend","gf1",nil,"friend")
    w.listed={["Guild Friend"]=true,["Guild Only"]=true}
    local log={}
    e.DeclineGroup=function() log[#log+1]="decline" end
    e.StaticPopup_Hide=function(which) log[#log+1]="hide:"..tostring(which) end
    e.print=function(text) log[#log+1]="print:"..text end
    local errors=0
    s.errorHandler=function() errors=errors+1 end
    local function invite(name,guid)
        s.advance(2); w.clear(); log={}
        w.invite(name,guid)
        return table.concat(log,"|")
    end
    local done="decline|hide:PARTY_INVITE|print:Declined a group invite from "
    check(A.blacklistGuard.declineAvailable() and p.db.guardDeclineInvites==false,"declining is available and off by default")
    check(invite("Rex Hunter","gp1")=="" and shown(live()),"with the switch off the invite is only warned")

    p.db.guardDeclineInvites=true
    check(invite("Rex Hunter","gp1")==done.."Rex Hunter.","a Personal entry is declined: decline, hide, then one chat line")
    check(shown(live()),"and warned too")
    check(invite("Guild Only","gg2")==done.."Guild Only.","a Guild entry is declined")
    check(invite("Guild Friend","gf1")=="" and shown(live()) and live().reasons:GetText():find("Guild Blacklist",1,true),
        "a Friend on the Guild list is warned and not declined")
    check(invite("Nobody Here","gn1")=="","an unlisted player is not declined")
    check(invite("Rex","gp1")=="" and invite("Rex",nil)=="" and invite("Rex Hunter",nil)=="","a one-part name or a missing GUID is not declined")
    check(invite(s.secret,"gp1")=="" and invite("Rex Hunter",s.secret)=="" and invite(nil,"gp1")=="","unreadable values are not declined")
    check(invite("Rex Hunter",5)=="" and invite("Rex Hunter",{})=="" and invite("","gp1")=="","a non-string GUID or an empty name is not declined")
    local real=e.issecretvalue
    for _,secret in ipairs({"Rex Hunter","gp1"}) do
        e.issecretvalue=function(v) return v==secret or real(v) end
        check(invite("Rex Hunter","gp1")=="","a secret string "..secret.." is not declined")
    end
    e.issecretvalue=real
    check(invite("New Name","gp1")==done.."New Name.","a renamed saved player is declined by GUID")
    check(errors==0,"no error was reported")

    -- Whispers never decline.
    s.advance(40); log={}
    w.whisper("Rex Hunter","gp1")
    check(#log==0 and shown(live()),"a whisper is warned, never declined")

    -- One event, one decline; a nested event is dropped.
    s.advance(40); w.clear(); log={}
    e.DeclineGroup=function() log[#log+1]="decline"; w.invite("Rex Hunter","gp1") end
    w.invite("Rex Hunter","gp1"); w.invite("Rex Hunter","gp1")
    check(#log==3 and log[1]=="decline" and log[2]=="hide:PARTY_INVITE" and log[3]:find("^print:"),
        "a duplicate or nested event declines once")
    e.DeclineGroup=function() log[#log+1]="decline" end

    -- Later invites: another player untouched, the same one declined again after the window.
    check(invite("Rex Hunter","gp1")==done.."Rex Hunter.","the same player is declined again after the window")
    check(invite("Nobody Here","gn1")=="","an unlisted player stays untouched afterwards")

    -- The decline does not depend on the warning.
    p.db.guardWarn=false
    local before=w.sounds()
    check(invite("Rex Hunter","gp1")==done.."Rex Hunter." and not shown(live()) and w.sounds()==before,
        "with the warning off the invite is declined with no banner")
    p.db.guardWarn=true
    e.IsInInstance=function() return true,"raid" end
    check(invite("Rex Hunter","gp1")==done.."Rex Hunter." and not shown(live()),"inside an instance it is declined with no banner")
    e.IsInInstance=function() return false,"none" end
    B.toggleTest()
    check(invite("Rex Hunter","gp1")==done.."Rex Hunter." and B.testShown() and not B.liveOwner(),
        "with the Test banner shown it is declined and the Test banner stays")
    B.hideTest()

    -- A missing or throwing decline leaves the popup alone, prints nothing and still warns.
    local saved=e.DeclineGroup
    for _,broken in ipairs({false,"throw"}) do
        e.DeclineGroup=broken and function() error("no decline",0) end or nil
        check(invite("Rex Hunter","gp1")=="" and shown(live()) and errors==0,
            "a "..(broken and "throwing" or "missing").." DeclineGroup keeps the popup, prints nothing and still warns")
        check(broken or not A.blacklistGuard.declineAvailable(),"declining is unavailable without DeclineGroup")
    end
    e.DeclineGroup=saved
    -- A missing or throwing hide still prints the line.
    e.StaticPopup_Hide=function() error("no hide",0) end
    check(invite("Rex Hunter","gp1")=="decline|print:Declined a group invite from Rex Hunter.","a throwing hide still prints the line")
    e.StaticPopup_Hide=nil
    check(invite("Rex Hunter","gp1")=="decline|print:Declined a group invite from Rex Hunter.","a missing hide still prints the line")
    check(errors==0,"no error reached the event loop")

    -- A secret function is never called; a throwing print is swallowed.
    local called=0
    e.DeclineGroup=function() called=called+1 end
    e.StaticPopup_Hide=function() called=called+10 end
    local real=e.issecretvalue
    e.issecretvalue=function(v) return rawequal(v,e.DeclineGroup) or real(v) end
    check(invite("Rex Hunter","gp1")=="" and called==0,"a DeclineGroup the client marks secret is not called")
    e.issecretvalue=function(v) return rawequal(v,e.StaticPopup_Hide) or real(v) end
    check(invite("Rex Hunter","gp1")=="print:Declined a group invite from Rex Hunter." and called==1,"a secret StaticPopup_Hide is not called")
    e.issecretvalue=real
    e.StaticPopup_Hide=function(which) log[#log+1]="hide:"..tostring(which) end
    e.print=function() error("no chat",0) end
    check(invite("Rex Hunter","gp1")=="hide:PARTY_INVITE" and called==2,"a throwing print is swallowed")
    check(errors==0,"and nothing is reported")
    e.print=function(text) log[#log+1]="print:"..text end

    -- No saved value (as in a broken save table) means off.
    p.db.guardDeclineInvites=nil
    called=0
    check(invite("Rex Hunter","gp1")=="" and called==0,"a missing key never declines")
    p.db.guardDeclineInvites=true

    -- Dedupe holds with no banner: warning off, then a banner-less instance.
    e.DeclineGroup=function() log[#log+1]="decline" end
    p.db.guardWarn=false
    s.advance(2); log={}
    w.invite("Rex Hunter","gp1"); w.invite("Rex Hunter","gp1")
    local count=0 for _,line in ipairs(log) do if line=="decline" then count=count+1 end end
    check(count==1,"a duplicate event with the warning off declines once")
    p.db.guardWarn=true

    -- The role-invite popup closes after the group popup; absent, secret or throwing is harmless.
    local line="print:Declined a group invite from Rex Hunter."
    local popup={}
    e.LFGInvitePopup=popup
    e.StaticPopupSpecial_Hide=function(frame) log[#log+1]=rawequal(frame,popup) and "special" or "special?" end
    check(invite("Rex Hunter","gp1")=="decline|hide:PARTY_INVITE|special|"..line,"the role popup is closed after the group popup")
    e.DeclineGroup=function() log[#log+1]="decline"; error("fail",0) end
    check(invite("Rex Hunter","gp1")=="decline","the role popup is not closed when the decline failed")
    e.DeclineGroup=function() log[#log+1]="decline" end
    e.StaticPopupSpecial_Hide=function() error("no special",0) end
    check(invite("Rex Hunter","gp1")=="decline|hide:PARTY_INVITE|"..line,"a throwing role popup close still prints the line")
    e.StaticPopupSpecial_Hide=function() log[#log+1]="special" end
    e.LFGInvitePopup=nil
    check(invite("Rex Hunter","gp1")=="decline|hide:PARTY_INVITE|"..line,"an absent role popup is skipped")
    e.LFGInvitePopup=popup
    local real=e.issecretvalue
    for _,secret in ipairs({popup,e.StaticPopupSpecial_Hide}) do
        e.issecretvalue=function(v) return rawequal(v,secret) or real(v) end
        check(invite("Rex Hunter","gp1")=="decline|hide:PARTY_INVITE|"..line,"a secret role popup global is skipped")
    end
    e.issecretvalue=real
    e.StaticPopupSpecial_Hide=nil
    check(invite("Rex Hunter","gp1")=="decline|hide:PARTY_INVITE|"..line,"a missing StaticPopupSpecial_Hide is skipped")
    check(errors==0,"none of that reached the error handler")

    -- A banner fault is reported once and does not block the decline.
    local show=B.showLive
    B.showLive=function() error("banner boom",0) end
    local reported={}
    s.errorHandler=function(err) reported[#reported+1]=err end
    check(invite("Rex Hunter","gp1")=="decline|hide:PARTY_INVITE|"..line and #reported==1 and reported[1]=="banner boom",
        "a throwing banner is reported once and the invite is still declined")
    B.showLive=show
    s.errorHandler=function() errors=errors+1 end
end

do
    -- The decline switch in Settings follows the saved key and the client's functions.
    local p,s,e,A,w=world()
    e.DeclineGroup=function() end
    p.Toggle()
    p.Shell.nav.settings:Click(); p.Shell.settingsTabs.alerts:Click()
    local toggle=p.Shell.guardDeclineInvites
    check(toggle.label:GetText()=="Decline group invites from blacklisted players" and toggle:IsEnabled(),"the decline switch is shown")
    toggle:Click()
    check(p.db.guardDeclineInvites==true,"the switch turns declining on")
    toggle:Click()
    check(p.db.guardDeclineInvites==false,"and off")
    A.blacklistGuard.install(function() return false end)
    check(not A.blacklistGuard.declineAvailable(),"declining is unavailable when the events were not registered")
    local q,qs,qe=T.fresh()
    q.Toggle()
    q.Shell.nav.settings:Click(); q.Shell.settingsTabs.alerts:Click()
    check(not q.Shell.guardDeclineInvites:IsEnabled(),"without DeclineGroup the switch is unavailable")
    local f,fs,fe=T.H.fresh(root,nil,nil,{region=3,time=100})
    fe.GetLocale=function() return "frFR" end
    fs:event("ADDON_LOADED","WhoWho")
    check(f.L("Decline group invites from blacklisted players")=="Refuser les invitations de groupe des joueurs de la liste noire"
        and f.L("Declined a group invite from %s.")=="Invitation de groupe de %s refusée."
        and f.L("Declining invites is unavailable.")=="Le refus des invitations est indisponible.","French text for the decline")
end

do
    -- Old save: no guardWarn key loads as on; a saved false stays off and the Settings switch shows and changes it.
    local p=T.fresh()
    check(p.db.guardWarn==true,"a save without guardWarn loads as on")
    p.Toggle()
    p.Shell.nav.settings:Click(); p.Shell.settingsTabs.alerts:Click()
    local toggle=p.Shell.guardWarn
    check(toggle.label:GetText()=="Warn when a blacklisted player invites or whispers you","the switch has its caption")
    toggle:Click()
    check(p.db.guardWarn==false,"the Settings switch turns the warning off")
    toggle:Click()
    check(p.db.guardWarn==true,"and on again")
    local q=T.fresh({guardWarn=false})
    check(q.db.guardWarn==false,"a saved false stays off")
    -- A refused registration leaves the guard unavailable.
    check(q.manual.blacklistGuard.install(function() return false end)==false and not q.manual.blacklistGuard.available(),
        "a refused registration makes the guard unavailable")
    for _,only in ipairs({"PARTY_INVITE_REQUEST","CHAT_MSG_WHISPER"}) do
        check(not q.manual.blacklistGuard.install(function(event) return event==only end) and not q.manual.blacklistGuard.available(),
            "one refused event makes the guard unavailable")
    end
    local f,fs,fe=T.H.fresh(root,nil,nil,{region=3,time=100})
    fe.GetLocale=function() return "frFR" end
    fs:event("ADDON_LOADED","WhoWho")
    for english,french in pairs({["Invited you"]="Vous a invité",["Whispered you"]="Vous a chuchoté",
        ["Warn when a blacklisted player invites or whispers you"]="Avertir quand un joueur de la liste noire vous invite ou vous chuchote",
        ["Invites and whispers"]="Invitations et chuchotements",["Warnings are unavailable."]="Les avertissements sont indisponibles."}) do
        check(f.L(english)==french,"French text for "..english)
    end
end

do
    -- Module loaded, client refusing: the rows are off and say unavailable, not "restart the game".
    local function rows(french,refused)
        local p,s,e
        if french then
            p,s,e=T.H.fresh(root,nil,nil,{region=3,time=100})
            e.GetLocale=function() return "frFR" end
            s:event("ADDON_LOADED","WhoWho")
        else p=T.fresh() end
        if refused then p.manual.blacklistGuard.install(function() return false end) end
        p.Toggle()
        p.Shell.nav.settings:Click(); p.Shell.settingsTabs.alerts:Click()
        return p.Shell.guardWarn,p.Shell.guardDeclineInvites
    end
    for _,french in ipairs({false,true}) do
        local warnings=french and "Les avertissements sont indisponibles." or "Warnings are unavailable."
        local declining=french and "Le refus des invitations est indisponible." or "Declining invites is unavailable."
        local warn,decline=rows(french,true)
        check(not warn:IsEnabled() and warn.help:IsShown() and warn.help:GetText()==warnings,"refused events: the warning row reads "..warnings)
        check(not decline:IsEnabled() and decline.help:GetText()==declining,"refused events: the decline row reads "..declining)
        local _,noDecline=rows(french,false)
        check(not noDecline:IsEnabled() and noDecline.help:IsShown() and noDecline.help:GetText()==declining,"no DeclineGroup: the decline row reads "..declining)
    end
end

print("RESULT blacklist-guard simulated "..T.count().." passed; no client capability established")
