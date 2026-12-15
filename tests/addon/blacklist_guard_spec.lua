-- Warning on a blacklisted player's group invite or whisper. Simulated; the client's payloads are unverified.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,shown=T.check,T.shown

local function world(options)
    options=options or {}
    local p,s,e,A,w=T.guildWorld()
    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    w.sounds=function() return sounds end
    w.live=function() return e.WhowhoBlacklistLiveBanner end
    function w.invite(name,guid) s:event("PARTY_INVITE_REQUEST",name,false,false,false,false,false,false,guid) end
    function w.whisper(name,guid) s:event("CHAT_MSG_WHISPER","hi",name,"","","","",0,0,"",0,0,guid) end
    function w.clear() p.BlacklistBanner.hideLive() end
    return p,s,e,A,w
end

do
    local p,s,e,A,w=world()
    s:add("Rex Hunter","gp1")
    s:add("Old Friend","gf1",nil,"friend")
    w.listed["Old Friend"]=true
    s:add("Guild Person","gg1",nil,"friend")

    -- Personal entry: invite.
    w.invite("Rex Hunter","gp1")
    local live=w.live()
    check(shown(live) and live.character:GetText()=="Rex Hunter","a Personal entry's invite shows the banner")
    check(live.reasons:GetText():find("^Invited you · ") and w.sounds()==1,"the banner names the action and plays the sound")
    -- A duplicate event for the same invite does nothing more.
    w.clear()
    w.invite("Rex Hunter","gp1")
    check(not shown(live) and w.sounds()==1,"a duplicate invite event warns once")
    s.advance(2)
    w.invite("Rex Hunter","gp1")
    check(shown(live) and w.sounds()==2,"a later invite warns again")

    -- Whisper from the same player, then the cooldown.
    w.clear(); s.advance(2)
    w.whisper("Rex Hunter","gp1")
    check(shown(live) and live.reasons:GetText():find("^Whispered you · ") and w.sounds()==3,"a Personal entry's whisper warns")
    w.clear(); s.advance(10)
    w.whisper("Rex Hunter","gp1")
    check(not shown(live) and w.sounds()==3,"a second whisper inside 30 s is silent")
    s.advance(21)
    w.whisper("Rex Hunter","gp1")
    check(shown(live) and w.sounds()==4,"a whisper after 30 s warns again")

    -- Guild Blacklist only.
    w.clear()
    w.invite("Guild Person","gg1")
    check(shown(live) and live.character:GetText()=="Guild Person" and live.reasons:GetText():find("Guild Blacklist",1,true),
        "a Friend who is on the Guild Blacklist still gets the Guild warning")
    w.clear()
    w.listed={["Guild Only"]=true}
    s.advance(40)
    w.whisper("Guild Only","gg2")
    check(shown(live) and live.reasons:GetText():find("^Whispered you · Guild Blacklist"),"a Guild entry's whisper warns")

    -- Friend only and unlisted players give nothing.
    w.clear(); w.listed={}
    local before=w.sounds()
    w.invite("Old Friend","gf1"); w.whisper("Nobody Here","gn1"); w.invite("Nobody Here","gn1")
    check(not shown(live) and w.sounds()==before,"a Friend off the Guild list and an unlisted player give nothing")

    -- A renamed saved player is found by GUID.
    w.invite("New Name","gp1")
    check(shown(live) and live.character:GetText()=="New Name","a renamed saved player matches by GUID")
    w.clear()

    -- One-part name, with and without GUID; unreadable values.
    s.advance(40)
    before=w.sounds()
    w.invite("Rex","")
    w.invite("Rex",nil)
    w.invite(s.secret,"gp1")
    w.invite("Rex Hunter",s.secret)
    w.whisper(s.secret,"gp1")
    w.invite(nil,"gp1")
    check(not shown(live) and w.sounds()==before,"a one-part name and unreadable values match nothing")
    -- Without a GUID the saved GUID cannot be confirmed: the shared identity rule gives no match.
    w.invite("Rex Hunter",nil)
    check(not shown(live),"a two-part name without a GUID does not match an entry that holds a GUID")

    -- The warning fades and hides by itself.
    s.advance(5)
    w.invite("Rex Hunter","gp1")
    check(shown(live),"fixture: a warning to time out")
    local timer
    for _,node in ipairs(s.nodes) do
        if node.handlers and node.handlers.OnUpdate and node~=s.observer and node~=live then timer=node end
    end
    check(timer,"the guard owns a timer frame")
    timer.handlers.OnUpdate(timer,5)
    check(shown(live),"the banner holds for a while")
    timer.handlers.OnUpdate(timer,5)
    check(not shown(live) and not timer.handlers.OnUpdate,"the banner is hidden after its hold and the timer stops")

    -- Switch off: nothing, whatever the event.
    s.advance(40)
    before=w.sounds()
    p.db.guardWarn=false
    w.invite("Rex Hunter","gp1"); w.whisper("Rex Hunter","gp1")
    check(not shown(live) and w.sounds()==before,"with the switch off nothing is shown")
    p.db.guardWarn=true

    -- A muted whisper gives no warning; an invite still does.
    p.db.muteBlacklistWhispers=true
    A.chatMute.available=function() return true end
    s.advance(40)
    w.whisper("Rex Hunter","gp1")
    check(not shown(live) and w.sounds()==before,"a whisper that chat mute hides gives no warning")
    w.invite("Rex Hunter","gp1")
    check(shown(live) and w.sounds()==before+1,"the invite from a muted player still warns")
    p.db.muteBlacklistWhispers=false
    w.clear(); s.advance(40)
    w.whisper("Rex Hunter","gp1")
    check(shown(live),"an unmuted whisper warns")

    -- A test banner is not replaced; a thrown error is reported, never raised.
    w.clear(); s.advance(40)
    local reported
    s.errorHandler=function(err) reported=err end
    local real=p.BlacklistSightingRead.savedSighting
    p.BlacklistSightingRead.savedSighting=function() error("boom",0) end
    w.invite("Rex Hunter","gp1")
    p.BlacklistSightingRead.savedSighting=real
    check(not shown(live),"a throwing match shows nothing and does not raise")
    s.advance(5)
    w.invite("Rex Hunter","gp1")
    check(shown(live),"the next event still works after a throw")
    check(reported=="boom","the error is reported through the signal handler")
end

do
    -- Old save: no guardWarn key loads as on; a saved false stays off and the Settings switch shows and changes it.
    local p,s,e=T.fresh()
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
    local f,fs,fe=T.H.fresh(root,nil,nil,{region=3,time=100})
    fe.GetLocale=function() return "frFR" end
    fs:event("ADDON_LOADED","WhoWho")
    for english,french in pairs({["Invited you"]="Vous a invité",["Whispered you"]="Vous a chuchoté",
        ["Warn when a blacklisted player invites or whispers you"]="Avertir quand un joueur de la liste noire vous invite ou vous chuchote",
        ["Invites and whispers"]="Invitations et chuchotements"}) do
        check(f.L(english)==french,"French text for "..english)
    end
end

print("RESULT blacklist-guard simulated "..T.count().." passed; no client capability established")
