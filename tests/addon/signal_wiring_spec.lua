-- Signal wiring: each real emitting path reaches its UI target through Bootstrap's subscriptions. Simulated; no client proof.
local root=arg[1] or "."
local R=dofile(root.."/tests/addon/save_reminder_support.lua")(root)
local G=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
local Bn=dofile(root.."/tests/addon/banner_support.lua")(root)
local GR=dofile(root.."/tests/addon/group_recorder_support.lua")(root)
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

    -- A save from code refreshes the book once; the class lookup of a Save click is a separate step.
    local ari=assert(A.save(nil,"friend","Ari North","",nil))
    check(n.marks==1 and n.books==1,"a save marks the data changed and tells the sightings the book changed")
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

    -- A failing target is reported once, as raised; the data was written, the later handler ran and the emitter finished.
    local cara=assert(A.save(nil,"friend","Cara North","",nil))
    local reports,failure={},{}
    r.s.errorHandler=function(err) reports[#reports+1]=err end
    local later=0
    p.Signals.on("friendsChanged",function() later=later+1 end)
    p.Shell.RefreshFriends=function() error(failure) end
    local ok,published=pcall(A.publishPlayerEvidence,{source="chat",name=cara.fullName,guid="Player-1-0000003",region=3,class="MAGE",at=100})
    check(ok and published==true,"a failing Shell refresh does not break the emitter")
    check(#reports==1 and reports[1]==failure,"a failing Shell refresh is reported once, with its own error")
    check(later==1,"a handler after the failing one still runs")
    check(A.store.get(cara.id).lastKnown.class.value=="MAGE","the class evidence was stored before the refresh failed")
    p.Shell.RefreshFriends=function() n.friends=n.friends+1 end
    reset()
    check(A.setFavorite(A.store.get(cara.id),true) and A.store.get(cara.id).favorite==true and n.books>=1 and #reports==1,
        "the next change is saved and reports nothing")

    -- A failing reminder never breaks a save; each failed mark is reported once.
    reports={}
    p.SaveReminder.mark=function() error("reminder down",0) end
    local dee=A.save(nil,"friend","Dee North","",nil)
    check(dee and A.store.get(dee.id),"a failing SaveReminder.mark does not break the save")
    check(#reports==1 and reports[1]=="reminder down","the failed mark of a save is reported once")
    -- Marks that fail in a row back off, so each later one comes after the wait: the clock moves between them.
    r.config.time=r.config.time+1
    check(A.setFavorite(A.store.get(dee.id),true),"a favourite change still saves while the mark fails")
    r.config.time=r.config.time+1
    check(A.delete(A.store.get(dee.id)),"nor does a delete")
    check(#reports==3,"each failed mark is reported once")
    reports={}
    r.config.time=r.config.time+1
    p.SaveReminder=nil
    check(A.save(nil,"friend","Eve North","",nil),"a missing SaveReminder does not break the save")
    check(#reports==1 and tostring(reports[1]):find("SaveReminder",1,true),"a missing SaveReminder is reported once")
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

    -- A failing Shell refresh is reported once; the sightings rescan still runs and the add finishes.
    log={}
    local reports,failure={},{}
    a.s.errorHandler=function(err) reports[#reports+1]=err end
    a.p.Shell.RefreshGuildBlacklist=function() log[#log+1]="shell"; error(failure) end
    local ok,result=pcall(a.g.add,"Other Pal",{"spam"},nil,scope)
    check(ok and result=="shared" and table.concat(log,",")=="shell,sightings","a failing Shell refresh does not skip the sightings rescan")
    check(#reports==1 and reports[1]==failure,"a failing Shell refresh is reported once, with its own error")

    log={}
    reports={}
    a.p.Shell.RefreshGuildBlacklist=function() log[#log+1]="shell" end
    a.p.SaveReminder.mark=function() error("reminder down",0) end
    check(a.g.add("Third Pal",{"spam"},nil,scope)=="shared" and table.concat(log,",")=="shell,sightings",
        "a failing SaveReminder.mark neither breaks the Guild add nor skips its notifications")
    check(#reports==1 and reports[1]=="reminder down","the failed mark of a Guild add is reported once")
    check(a.g.remove("Third Pal",scope)=="removed","nor a Guild removal")
    check(#reports==2,"the failed mark of a Guild removal is reported once")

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

    -- A failing count-line repaint is reported once; the reply still counts and the next reply repaints.
    local default,reports,failure=req.s.errorHandler,{},{}
    req.s.errorHandler=function(err) reports[#reports+1]=err end
    req.p.Shell.RefreshGuildPeers=function() error(failure) end
    req.s:event("CHAT_MSG_ADDON","WhowhoGuildBL1","A|3:101|"..nonce,"GUILD","Third Peer")
    check(#reports==1 and reports[1]==failure,"a failing count-line repaint is reported once, with its own error")
    check(req.g.peerCount(peerScope)==3,"a failing count-line repaint still counts the reply")
    local later={}
    req.p.Shell.RefreshGuildPeers=function(...) later[#later+1]={...} end
    req.s:event("CHAT_MSG_ADDON","WhowhoGuildBL1","A|3:101|"..nonce,"GUILD","Fourth Peer")
    check(#later==1 and later[1][1]==peerScope and req.g.peerCount(peerScope)==4 and #reports==1,
        "the next reply repaints the count line without a new report")
    req.s.errorHandler=default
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
    local repaints,settled,reports=0,{},{}
    s.errorHandler=function(err) reports[#reports+1]=err end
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
    -- A missing WhoSettled is skipped; a failing WhoSettled or repaint is reported once and the Who still ends.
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
    check(#reports==0,"a missing WhoSettled reports nothing")
    local thrown,failure=0,{}
    S.WhoSettled=function() thrown=thrown+1; error(failure) end
    repaints=0
    check(finishWho("Third Name"),"a failing WhoSettled does not reach the Who caller")
    check(thrown==1 and not filter and repaints==1,"a failing WhoSettled leaves the Who ended and repainted")
    check(#reports==1 and reports[1]==failure,"a failing WhoSettled is reported once, with its own error")
    S.WhoSettled=nil
    reports={}
    local repaintFailure={}
    S.RefreshFriends=function() repaints=repaints+1; error(repaintFailure) end
    repaints=0
    check(finishWho("Fourth Name"),"a failing Friends repaint does not reach the Who caller")
    -- Two reports: the Friend save before the Who, and the repaint when the Who ends.
    check(repaints==1 and not filter and #reports==2 and reports[1]==repaintFailure and reports[2]==repaintFailure,
        "a failing Friends repaint is reported once per emit and the Who still ended")
    S.RefreshFriends=function() repaints=repaints+1 end
    repaints=0
    check(finishWho("Fifth Name") and repaints==1 and not filter and #reports==2,"the next Who ends and repaints without a new report")
    check(s.forbiddenCalls==0,"no guarded native call during the Who scenario")
end

-- Group recorder: a batch that wrote repaints the Friends list; a failing repaint is reported once and the data stays written.
do
    local r=GR.boot()
    local repaints,reports,failure=0,{},{}
    r.p.Shell.RefreshFriends=function() repaints=repaints+1 end
    r.party({GR.member(1)})
    r.settle()
    check(repaints==1 and r.row(GR.guid(1))~=nil,"a group batch that wrote repaints the Friends list once")
    r.config.time=r.config.time+5
    r.settle()
    check(repaints==1,"a batch that changed nothing repaints nothing")
    r.s.errorHandler=function(err) reports[#reports+1]=err end
    r.p.Shell.RefreshFriends=function() error(failure) end
    r.party({GR.member(1),GR.member(2)})
    r.settle()
    check(#reports==1 and reports[1]==failure and r.row(GR.guid(2))~=nil,"a failing repaint is reported once and the member was recorded")
end

print(("RESULT signal wiring %d checks passed"):format(count))
