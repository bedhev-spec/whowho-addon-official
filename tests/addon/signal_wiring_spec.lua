-- Signal wiring: each real emitting path reaches its UI target through Bootstrap's subscriptions. Simulated; no client proof.
local root=arg[1] or "."
local R=dofile(root.."/tests/addon/save_reminder_support.lua")(root)
local G=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
local Bn=dofile(root.."/tests/addon/banner_support.lua")(root)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

-- Manual book: bookChanged, friendsChanged, blacklistMetadataChanged, userDataChanged.
do
    local r=R.login()
    local p,A=r.p,r.p.manual
    local n={marks=0,friends=0,metas=0,books=0}
    -- Replaced after load: the subscriptions must find these at call time.
    p.SaveReminder.mark=function() n.marks=n.marks+1 end
    p.Shell.RefreshFriends=function() n.friends=n.friends+1 end
    p.Shell.RefreshBlacklistMetadata=function() n.metas=n.metas+1 end
    p.BlacklistBanner.sightingsBookChanged=function() n.books=n.books+1 end
    local function reset() n.marks,n.friends,n.metas,n.books=0,0,0,0 end

    -- A save refreshes the book twice, on dev as well.
    local ari=assert(A.save(nil,"friend","Ari North","",nil))
    check(n.marks==1 and n.books==2,"a save marks the data changed and tells the sightings the book changed")
    local bad=assert(A.save(nil,"blacklist","Bad North","",nil,{"other"}))

    reset()
    check(A.publishPlayerEvidence({source="chat",name=ari.fullName,guid="Player-1-0000001",region=3,class="MAGE",at=100})==true,
        "fixture: Friend class evidence is published")
    check(n.friends==1 and n.metas==0 and n.books==0 and n.marks==0,
        "Friend metadata repaints the Friends list only, without a book or save signal")
    reset()
    check(A.publishPlayerEvidence({source="chat",name=bad.fullName,guid="Player-1-0000002",region=3,class="MAGE",at=100})==true,
        "fixture: Blacklist class evidence is published")
    check(n.metas==1 and n.friends==0 and n.books==0 and n.marks==0,
        "Blacklist metadata repaints the Blacklist metadata only")

    -- Every successful change marks the reminder exactly once.
    A.chatMute={available=function() return true end,canMute=function() return true end,muted=function() return false end}
    reset()
    check(A.setChatMuted(A.store.get(bad.id),false,function() return true end,function() return true end),"fixture: a chat mute change succeeds")
    check(n.marks==1,"a chat mute change marks the data changed once")
    reset()
    check(A.delete(A.store.get(ari.id)),"fixture: a delete succeeds")
    check(n.marks==1,"a delete marks the data changed once")

    -- A failing target propagates like the direct call did; the data was already written.
    local cara=assert(A.save(nil,"friend","Cara North","",nil))
    p.Shell.RefreshFriends=function() error("shell down") end
    local ok,err=pcall(A.publishPlayerEvidence,{source="chat",name=cara.fullName,guid="Player-1-0000003",region=3,class="MAGE",at=100})
    check(not ok and tostring(err):find("shell down",1,true),"a failing Shell refresh propagates to the emitter")
    check(A.store.get(cara.id).lastKnown.class.value=="MAGE","the class evidence was stored before the refresh failed")

    -- A failing reminder never breaks a save.
    p.SaveReminder.mark=function() error("reminder down") end
    local dee=A.save(nil,"friend","Dee North","",nil)
    check(dee and A.store.get(dee.id),"a failing SaveReminder.mark does not break the save")
    check(A.setFavorite(A.store.get(dee.id),true) and A.delete(A.store.get(dee.id)),"nor a favourite change or a delete")
    p.SaveReminder=nil
    check(A.save(nil,"friend","Eve North","",nil),"a missing SaveReminder does not break the save")
end

-- Guild Blacklist: guildChanged order and error, guildPeersChanged, userDataChanged.
do
    local b=G.bus()
    local a=b:client("Signal Writer")
    b:advance(5)
    local scope=assert(a.g.context())
    local log,marks={},0
    a.p.SaveReminder.mark=function() marks=marks+1 end
    a.p.Shell.RefreshGuildBlacklist=function() log[#log+1]="shell" end
    a.p.BlacklistBanner.sightingsGuildChanged=function() log[#log+1]="sightings" end
    check(a.g.add("Guild Pal",{"spam"},nil,scope)=="shared","fixture: a Guild add is shared")
    check(table.concat(log,",")=="shell,sightings","the Guild list repaints before the sightings rescan")
    check(marks==1,"a Guild add marks the data changed")
    marks=0
    check(a.g.remove("Guild Pal",scope)=="removed","fixture: a Guild removal succeeds")
    check(marks==1,"a Guild removal marks the data changed once")

    log={}
    a.p.Shell.RefreshGuildBlacklist=function() log[#log+1]="shell"; error("shell down") end
    local ok=pcall(a.g.add,"Other Pal",{"spam"},nil,scope)
    check(not ok and table.concat(log,",")=="shell","an error in the Shell refresh skips the sightings rescan")

    log={}
    a.p.Shell.RefreshGuildBlacklist=function() log[#log+1]="shell" end
    a.p.SaveReminder.mark=function() error("reminder down") end
    check(a.g.add("Third Pal",{"spam"},nil,scope)=="shared" and table.concat(log,",")=="shell,sightings",
        "a failing SaveReminder.mark neither breaks the Guild add nor skips its notifications")
    check(a.g.remove("Third Pal",scope)=="removed","nor a Guild removal")

    -- Either target may be missing (before its install, or removed): the other still runs.
    log={}
    a.p.Shell.RefreshGuildBlacklist=nil
    check(a.g.add("Fourth Pal",{"spam"},nil,scope)=="shared" and table.concat(log,",")=="sightings",
        "a missing Shell refresh does not stop the sightings rescan")
    log={}
    a.p.Shell.RefreshGuildBlacklist=function() log[#log+1]="shell" end
    a.p.BlacklistBanner.sightingsGuildChanged=nil
    check(a.g.add("Fifth Pal",{"spam"},nil,scope)=="shared" and table.concat(log,",")=="shell",
        "a missing sightings hook does not stop the Shell refresh")

    -- Peer count line: one repaint per distinct reply, carrying the scope token.
    local c=G.bus()
    local req=c:client("Count Requester")
    c:client("First Respondent")
    local peerScope=assert(req.g.context())
    local tokens={}
    req.p.Shell.RefreshGuildPeers=function(...) tokens[#tokens+1]={...} end
    c:advance(5)
    check(req.g.requestSync(),"fixture: the count query is queued")
    c:advance(25)
    local nonce
    for _,packet in ipairs(c.packets) do
        if packet.client==req then nonce=packet.message:match("^Q|3:101|(0%d+%.%d+)$") or nonce end
    end
    check(nonce,"fixture: the count query was sent")
    req.s:event("CHAT_MSG_ADDON","WhowhoGuildBL1","A|3:101|"..nonce,"GUILD","Fake Peer")
    check(#tokens==1 and #tokens[1]==1 and tokens[1][1]==peerScope,"a peer reply repaints the count line with the scope token")
    req.s:event("CHAT_MSG_ADDON","WhowhoGuildBL1","A|3:101|"..nonce,"GUILD","Fake Peer")
    check(#tokens==1,"a duplicate reply does not repaint")
    req.p.Shell.RefreshGuildPeers=nil
    req.s:event("CHAT_MSG_ADDON","WhowhoGuildBL1","A|3:101|"..nonce,"GUILD","Other Peer")
    check(req.g.peerCount(peerScope)==2,"a missing count-line refresh still counts the reply")
end

-- Sightings scan: blacklistMetadataChanged and blacklistLastSeenChanged.
do
    local p,s,e,A=Bn.fresh()
    local first=s:add("First Person","first")
    e.UnitFactionGroup=function() return "Horde" end
    e.UnitClass=function() return "Mage","MAGE" end
    e.GetRealZoneText=function() return "Durotar" end
    p.Toggle()
    p.Shell.SetSection("blacklist")
    p.Shell.Select(first)
    local metas,lastSeen=0,0
    p.Shell.RefreshBlacklistMetadata=function() metas=metas+1 end
    p.Shell.RefreshBlacklistLastSeen=function() lastSeen=lastSeen+1 end
    local store=A.store
    s:set("target",first.fullName,first.guid,true)
    check(A.store~=store,"fixture: the scan saved the target's metadata")
    check(metas==1,"a saved scan repaints the Blacklist metadata")
    check(lastSeen==1,"a scan that moved the encounter ledger repaints the last-seen line")
end

-- Who lookup: friendsChanged and whoSettled with their arguments.
do
    local config={region=3,time=100}
    local p,s,e=Bn.H.fresh(root,nil,nil,config)
    local sends,deferred,rows={},{},{}
    local filter
    local firstFrame,secondFrame={},{}
    e.InCombatLockdown=function() return false end
    e.UnitExists=function(unit) if unit=="target" then return s.secret end return unit=="player" end
    e.UnitIsPlayer=e.UnitExists
    e.UnitClass=function() return "Mage","MAGE" end
    e.UnitLevel=function() return 42 end
    e.Enum={SocialWhoOrigin={Chat=2},GameRule={IngameWhoListDisabled=5}}
    e.C_GameRules={IsGameRuleActive=function() return false end}
    e.GetTime=function() return config.time end
    e.UnitIsConnected=function() return true end
    e.date=function() return "2026-11-19 12:30" end
    e.WHO_NUM_RESULTS="%d players total"
    e.RAID_CLASS_COLORS={SHAMAN={}}
    e.C_FriendList={
        SendWho=function(name,origin) sends[#sends+1]={name=name,origin=origin} end,
        GetNumWhoResults=function() return #rows,#rows end,
        GetWhoInfo=function(i) return rows[i] end,
    }
    e.hooksecurefunc=function(api,key,callback)
        local original=api[key]
        api[key]=function(...) original(...); callback(...) end
    end
    e.ChatFrameUtil={
        AddMessageEventFilter=function(event,callback) filter=callback end,
        RemoveMessageEventFilter=function() filter=nil end,
    }
    e.C_Timer={
        NewTimer=function(_,callback) return {callback=callback,Cancel=function() end} end,
        After=function(_,callback) deferred[#deferred+1]=callback end,
    }
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    local A,S=p.manual,p.Shell
    S.addButton:Click(); S.editor.controls.formName:SetText("Ornek Val"); S.editor.controls.formSave:Click()
    local id=S.selectedId
    check(#sends==1 and filter,"fixture: adding a Friend starts a Who")
    local repaints,settled=0,{}
    S.RefreshFriends=function() repaints=repaints+1 end
    S.WhoSettled=function(subject,attempt) settled[#settled+1]={subject=subject,attempt=attempt} end
    local attempt=A.targetCheck.attempts[id]
    rows={}
    filter(firstFrame,"CHAT_MSG_SYSTEM","0 players total"); filter(secondFrame,"CHAT_MSG_SYSTEM","0 players total")
    local callbacks=deferred; deferred={}
    for _,callback in ipairs(callbacks) do callback() end
    check(not filter and #settled==1 and settled[1].subject.id==id and next(settled[1].subject,"id")==nil
        and settled[1].attempt==attempt and attempt~=nil,
        "a finished Who tells the footer: a bare {id=...} subject and the attempt")
    check(repaints==1,"a finished Who repaints the Friends list")
    -- Missing or throwing WhoSettled is ignored; a throwing repaint reaches the Who caller.
    local function finishWho(name,expectError)
        config.time=config.time+20
        S.addButton:Click(); S.editor.controls.formName:SetText(name); S.editor.controls.formSave:Click()
        check(filter,"fixture: "..name.." starts a Who")
        repaints=0
        filter(firstFrame,"CHAT_MSG_SYSTEM","0 players total"); filter(secondFrame,"CHAT_MSG_SYSTEM","0 players total")
        local pending=deferred; deferred={}
        local okAll,err=true,nil
        for _,callback in ipairs(pending) do
            local ok,e=pcall(callback)
            if not ok then okAll,err=false,e end
        end
        return okAll,err
    end
    S.WhoSettled=nil
    repaints=0
    check(finishWho("Mid Name"),"a missing WhoSettled does not break the Who end")
    check(not filter and repaints==1,"a missing WhoSettled does not stop the Who from ending or repainting")
    local thrown=0
    S.WhoSettled=function() thrown=thrown+1; error("settled down") end
    repaints=0
    check(finishWho("Third Name"),"a throwing WhoSettled does not reach the Who caller")
    check(thrown==1 and not filter and repaints==1,"a throwing WhoSettled is swallowed and the Who still ends and repaints")
    S.WhoSettled=nil
    S.RefreshFriends=function() repaints=repaints+1; error("repaint down") end
    repaints=0
    local okWho,errWho=finishWho("Fourth Name")
    check(not okWho and tostring(errWho):find("repaint down",1,true) and repaints==1 and not filter,
        "a throwing Friends repaint reaches the Who caller after the Who ended")
    check(s.forbiddenCalls==0,"no guarded native call during the Who scenario")
end

print(("RESULT signal wiring %d checks passed"):format(count))
