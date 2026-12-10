-- Simulated Forever transport only: wire handling, read scope, malformed bodies and snapshot transfer.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
local H,check,bus,add,rows,share,event,detailPackets=T.H,T.check,T.bus,T.add,T.rows,T.share,T.event,T.detailPackets

do
    local b=bus()
    local first={version=1,scopes={["3:101"]={["First Subject"]={rev=0}}}}
    local second={version=1,scopes={["3:101"]={["Second Subject"]={rev=0}}}}
    local a=b:client("First Cache",{shared=first})
    b:advance(5)
    local peer=b:client("Second Cache",{shared=second})
    b:advance(35)
    check(rows(a)["Second Subject"] and rows(peer)["First Subject"],"nonempty disjoint caches converge in either login order")
    local before=#b.packets
    b:advance(100)
    check(#b.packets==before,"reactive query does not trigger any more queries or snapshots")
end
do
    local b=bus()
    local a=b:client("Faulty Timer")
    a.locked=true
    check(a.g.context()==nil,"locked context hides pending startup")
    a.locked=false
    a.timerThrows=true
    local token,state=a.g.context()
    check(token==nil and state=="unavailable","a failed timer cannot expose stale ready consent")
end

for _, failure in ipairs({"throw","missing"}) do
    local b=bus()
    local shared={version=1,scopes={
        ["3:101"]={["Prior Member"]={rev=0}}, ["3:202"]={["New Member"]={rev=0}},
    }}
    local a=b:client("Membership Timer",{shared=shared})
    b:advance(5)
    local oldToken,_,oldRead=a.g.context()
    local after=a.e.C_Timer.After
    if failure=="throw" then a.timerThrows=true else a.e.C_Timer.After=nil end
    a.s:event("PLAYER_GUILD_UPDATE","player")
    a.timerThrows=false
    a.e.C_Timer.After=after
    local baseline=#b.packets
    b:advance(5)
    a.s:event("INITIAL_CLUBS_LOADED")
    a.s:event("PLAYER_GUILD_UPDATE","player")
    b:advance(1)
    local token,status,readScope=a.g.context()
    check(oldToken and oldRead and not token and status=="unavailable" and not readScope and not next(rows(a)),
        "a readiness signal cannot reopen the stale guild after a "..failure.." timer")
    event(a,"E|3:101|,0,Unverified Subject")
    check(#b.packets==baseline and not shared.scopes["3:101"]["Unverified Subject"],
        "failed settlement accepts neither old-scope transport nor writes")
    a.guild=202
    a.s:event("INITIAL_CLUBS_LOADED")
    local newToken,_,newRead=a.g.context()
    check(newToken and newToken~=oldToken and newRead~=oldRead and rows(a)["New Member"] and not rows(a)["Prior Member"],
        "the readiness signal restores only the newly confirmed guild")
    b:advance(5)
    check(#b.packets==baseline+1 and b.packets[#b.packets].message:match("^H|3:202|"),
        "recovery schedules only the new guild's startup work")
end

do
    local b=bus()
    local a=b:client("Membership Without Guild",{shared={version=1,scopes={["3:101"]={["Former Member"]={rev=0}}}}})
    a.timerThrows=true
    a.s:event("PLAYER_GUILD_UPDATE","player")
    a.guild=false
    a.s:event("INITIAL_CLUBS_LOADED")
    local token,status,scope=a.g.context()
    check(not token and status=="no_guild" and not scope and not next(rows(a)),
        "confirmed guild absence resolves a failed settlement without exposing cached rows")
end

for _, failure in ipairs({"throw","unreadable","unexpected"}) do
    local b=bus()
    local a=b:client("Paused Sender")
    local peer=b:client("Paused Receiver")
    b:advance(5)
    local saved=add(a,"Retry Subject","MAGE","Shared note")
    local oldToken,_,oldRead=a.g.context()
    check(oldRead and a.g.add("Blocked Add",{"other"},nil,oldRead)=="unavailable",
        "the verified read scope never authorizes writes")
    local attempts=0
    a.sendResult=function(message)
        if not message:match("^E|") then return 0 end
        attempts=attempts+1
        if failure=="throw" then error("temporary transport exception") end
        if failure=="unreadable" then return a.s.secret end
        return 99
    end
    check(share(a,saved,oldToken,true)=="shared","local queued share precedes the simulated send failure")
    b:advance(0)
    local token,status,readScope=a.g.context()
    check(attempts==1 and not token and status=="unavailable" and readScope==oldRead
        and rows(a)[saved.fullName] and not rows(peer)[saved.fullName],
        "a "..failure.." send leaves verified rows readable without claiming delivery")
    check(not a.g.requestSync() and a.g.add("Blocked Add",{"other"},nil,oldToken)=="unavailable",
        "the readable scope cannot authorize outgoing work while transport is paused")
    if failure=="throw" then a.sendResult=nil end
    b:advance(16)
    local newToken,_,newRead=a.g.context()
    check(newToken and newToken~=oldToken and newRead==oldRead and rows(a)[saved.fullName],
        "send recovery rotates the write token and keeps roster identity")
    if failure=="throw" then
        check(rows(peer)[saved.fullName] and rows(peer)[saved.fullName].note=="Shared note",
            "eligible class and detail work retries and delivers after the exception clears")
    else
        local received=rows(peer)[saved.fullName]
        check(attempts==3 and (not received or received.class==nil),
            "persistent failures exhaust their own budget without falsely transferring class evidence")
        a.sendResult=nil
        check(a.g.requestSync(),"sender can start another explicit sync after retry exhaustion")
        b:advance(35)
        check(peer.g.requestSync(),"peer can request catch-up after the transient fault clears")
        b:advance(100)
        check(rows(peer)[saved.fullName].class=="MAGE","fresh peer catch-up can deliver the retained cache")
    end
end

do
    local b=bus()
    local a=b:client("Failed Sample")
    b:advance(5)
    local attempts=0
    a.sendResult=function(message)
        local nonce=message:match("^Q|3:101|(0%d+%.%d+)$")
        if not nonce then return 0 end
        attempts=attempts+1
        event(a,"A|3:101|"..nonce,nil,nil,"Premature Response")
        return a.s.secret
    end
    check(a.g.requestSync(),"an explicit request can fail after a synchronous response")
    b:advance(55)
    local token=assert(a.g.context())
    check(attempts==3 and a.g.peerCount(token)==nil,"three unreadable native results cannot produce a peer count")
end

do
    local b=bus()
    local a=b:client("Interrupted Sample")
    b:advance(5)
    local scope=a.g.context()
    check(a.g.requestSync(),"the marked query starts during the startup cooldown")
    b:advance(25)
    local nonce=b.packets[#b.packets].message:match("^Q|3:101|(0%d+%.%d+)$")
    check(nonce and a.g.peerCount(scope)==nil,"the sent query awaits acknowledgments")

    local saved=add(a,"Sample Subject","MAGE")
    a.sendResult=function(message) return message:match("^E|") and 99 or 0 end
    check(share(a,saved,scope)=="shared","a share can send during the observation window")
    b:advance(1.25)
    check(not a.g.context(),"the unexpected share result pauses transport")
    event(a,"A|3:101|"..nonce,nil,nil,"Interrupted Response")
    a.sendResult=nil
    b:advance(16)
    local recovered=assert(a.g.context())
    check(recovered~=scope and a.g.peerCount(recovered)==nil,
        "an observation interrupted by transport recovery cannot report a zero count")

    check(a.g.requestSync(),"the recovered transport can queue a fresh observation")
    b:advance(14)
    local fresh=b.packets[#b.packets].message:match("^Q|3:101|(0%d+%.%d+)$")
    check(fresh and fresh~=nonce,"the new observation owns a fresh nonce")
    event(a,"A|3:101|"..nonce,nil,nil,"Late Interrupted Response")
    event(a,"A|3:101|"..fresh,nil,nil,"Current Response")
    b:advance(12)
    check(a.g.peerCount(recovered)==1,"only acknowledgments for the new observation count")
    b:advance(60)
    check(a.g.peerCount(recovered)==nil,"the fresh observation expires normally")
end

do
    local b=bus()
    local a=b:client("Reentrant Failed Sender")
    b:advance(5)
    local oldToken,_,oldRead=a.g.context()
    local saved=add(a,"Prior Retry")
    check(share(a,saved,oldToken)=="shared","send work starts in the original guild")
    local attempts=0
    a.sendResult=function(message)
        if message:match("^E|3:101|") then
            attempts=attempts+1
            a.guild=202
            a.s:event("PLAYER_GUILD_UPDATE","player")
            error("failed send after reassignment")
        end
        return 0
    end
    b:advance(12)
    local newToken,_,newRead=a.g.context()
    check(attempts==1 and newToken and newToken~=oldToken and newRead~=oldRead and not next(rows(a)),
        "reentrant scope loss discards stale failure ownership and never retries the old guild send")
    check(b.packets[#b.packets].message:match("^Q|3:202|"),"the replacement scope can still start sync")
end

for _, work in ipairs({"snapshot","followup","deferred followup"}) do
    local b=bus()
    local a=b:client("Pending Cache Holder",{shared={version=1,scopes={["3:101"]={["Cached Subject"]={rev=0}}}}})
    b:advance(5)
    event(a,"Q|3:101|42.1")
    if work~="snapshot" then
        b:advance(8)
        event(a,"Q|3:101|42.2")
        if work=="followup" then b:advance(81) end
    end
    local before=#b.packets
    a.locked=true
    if work=="deferred followup" then
        check(not a.g.context(),"early lockdown suspends a scheduled followup")
        b:advance(20)
    else
        b:advance(7)
    end
    check(#b.packets==before,"temporary chat lockdown suppresses pending "..work.." traffic")
    a.locked=false
    b:advance(work=="deferred followup" and 100 or 16)
    check(#b.packets==before+1 and b.packets[#b.packets].message=="E|3:101|,0,Cached Subject",
        work.."-only work resumes from a bounded readiness timer without an external refresh")
    b:advance(120)
    check(#b.packets==before+1,"readiness recovery does not start an extra query or periodic snapshot")
end
do
    local b=bus()
    local a=b:client("First Sender")
    local peer=b:client("Listening Peer")
    local pulls, pushes=0,0
    a.sendResult=function(message)
        if message:sub(1,1) == "Q" then
            pulls=pulls+1
            return pulls==1 and 3 or 0
        end
        if message:match("^D|") then return 0 end
        pushes=pushes+1
        return pushes<3 and 3 or 0
    end
    b:advance(0)
    check(pulls==1 and pushes==0,"startup pull enters backoff")
    local saved=add(a,"Independent Subject")
    check(share(a,saved,a.g.context())=="shared","live share queues during pull backoff")
    b:advance(14)
    check(pushes==3 and rows(peer)[saved.fullName],"a throttled pull cannot consume a live packet's last retry")
    check(pulls==2,"interleaved work resumes the throttled pull with its own budget")
end

do
    local b=bus()
    local a=b:client("Opt In Sender")
    local peer=b:client("Current Client")
    local legacy=b:client("Legacy Client",{legacy=true})
    b:advance(5)
    local saved=add(a,"Shared Subject","DRUID","Guild note",{"other","camping"})
    local scope=a.g.context()
    local approvedReasons=saved.reasonIds
    saved.note,saved.reasonIds="Forged caller note",{"harassment"}
    check(a.g.share(saved,scope,{reasonIds=approvedReasons,note=saved.note})=="shared",
        "an explicit guild save accepts the verified record")
    b:advance(4)
    local current, previous=rows(peer)[saved.fullName],rows(legacy)[saved.fullName]
    check(current.note==nil and table.concat(current.reasonIds,",")=="camping,other",
        "a mismatched note is omitted and matching reasons use catalog order")
    check(previous.class=="DRUID" and #previous.reasonIds==0 and previous.note==nil,"R50 E processing still receives name and class")
    current.reasonIds[1]="mutated"
    check(rows(peer)[saved.fullName].reasonIds[1]=="camping","returned reason arrays are detached from the cache")

    local start=#b.packets
    check(a.g.share(saved,scope,true)=="unchanged","a bare boolean never approves a note")
    check(a.g.share(saved,scope,{reasonIds=approvedReasons,note="Guild note"})=="shared",
        "later explicit note consent can update an existing row")
    b:advance(4)
    check(#b.packets==start+1 and b.packets[start+1].message:match("^D|")
        and rows(peer)[saved.fullName].note=="Guild note","adding a note sends one details frame without redundant legacy row")
    local personal=assert(a.a.save(saved,"blacklist",saved.fullName,"New private text",nil,{"spam","griefing"}))
    check(share(a,personal,scope,false)=="shared","new explicit reasons extend the guild row")
    b:advance(4)
    current=rows(peer)[saved.fullName]
    check(current.note=="Guild note" and table.concat(current.reasonIds,",")=="griefing,camping,spam,other",
        "an unchecked save unions reasons and keeps the existing opt-in note")
    local privateReceiver=b:client("Details Check")
    event(privateReceiver,b.packets[#b.packets].message)
    check(rows(privateReceiver)[saved.fullName].note==nil,"reason-only live update does not resend an earlier guild note")
    privateReceiver.online=false
    check(share(a,personal,scope,true)=="shared","explicit consent can replace the prior note")
    b:advance(5)
    local public=rows(peer)[saved.fullName]
    check(public.note=="New private text" and public.class=="DRUID"
        and #public.reasonIds==4,"note replacement leaves class and accumulated reasons intact")
    event(peer,"E|3:101|MAGE,1,"..saved.fullName)
    b:advance(2)
    check(rows(peer)[saved.fullName].note==public.note,"legacy packets cannot clear the note")
    for _, packet in ipairs(detailPackets("3:101","1.1","1|fraud|"..saved.fullName.."|Earlier note")) do
        event(peer,packet)
    end
    check(rows(peer)[saved.fullName].note==public.note and rows(peer)[saved.fullName].reasonIds[3]=="fraud",
        "an older note loses independently and its valid reason still merges")
end

do
    local b=bus()
    local a=b:client("Long Note Sender")
    local peer=b:client("Long Note Peer")
    b:advance(5)
    local markup="\n|Tfoo|t\r\t"
    local note=string.rep("🌙",256-#markup)..markup
    local longest=string.rep("🌙",256)
    local name=string.rep("é",78).." Fox"
    local reasons={}
    for _, reason in ipairs(a.a.reasons) do reasons[#reasons+1]=reason.id end
    local saved=add(a,name,"MAGE",note,reasons)
    check(a.g.canShareNote(note) and a.g.canShareNote(longest) and not a.g.canShareNote(longest.."x")
        and not a.g.canShareNote("a\000b") and not a.g.canShareNote("a\194\128b")
        and not a.g.canShareNote("a\128") and not a.g.canShareNote(" \r\n\t\194\160"),
        "note validator accepts literal markup and whitespace within the UTF-8 size bound")
    local detailSends, attempts={},0
    local last
    a.sendResult=function(message)
        if not message:match("^D|") then return 0 end
        if message ~= last then
            last,attempts=message,0
            detailSends[#detailSends+1]=message
        end
        attempts=attempts+1
        return attempts==1 and 3 or 0
    end
    check(share(a,saved,a.g.context(),true)=="shared","long note shares without truncation")
    b:advance(3)
    check(rows(peer)[name].class=="MAGE" and rows(peer)[name].note==nil,"incomplete note transfer leaves the legacy row available")
    b:advance(120)
    check(#detailSends > 2 and rows(peer)[name].note==note and #rows(peer)[name].reasonIds==#reasons,
        "all fragments retry independently and converge to exact full UTF-8 note and catalog")
    local reordered=b:client("Reordered Receiver")
    for i=#detailSends,1,-1 do
        event(reordered,detailSends[i])
        if i==#detailSends then event(reordered,detailSends[i]) end
    end
    check(rows(reordered)[name].note==note and rows(reordered)[name].class==nil,
        "reordered and duplicated details converge even before the legacy row")
    event(reordered,"E|3:101|MAGE,1,"..name)
    check(rows(reordered)[name].class=="MAGE" and rows(reordered)[name].note==note,
        "later legacy class evidence preserves and upgrades an earlier details row")
    a.sendResult=nil
    local full=assert(a.a.save(saved,"blacklist",name,longest,nil,reasons))
    check(share(a,full,a.g.context(),true)=="shared","full 1024-byte note replaces the previous note")
    b:advance(35)
    check(rows(peer)[name].note==longest,"all 256 four-byte scalars are delivered")
    a.online,peer.online,reordered.online=false,false,false
    local reloaded=b:client("Relogged Holder",{shared=peer.e.WhowhoGuildBlacklistDB})
    check(rows(reloaded)[name].note==longest,"guild details survive reload")
    b:advance(5)
    local fresh=b:client("Fresh After Reload")
    b:advance(30)
    check(rows(fresh)[name].note==longest and rows(fresh)[name].class=="MAGE"
        and not fresh.a.store.find(3,name),"a relogged peer catches up a new client without a personal side effect")
end

do
    local b=bus()
    local a=b:client("Detail Guard")
    b:advance(2)
    local invalid={
        "0|unknown|Bad Subject|", "0|spam,spam|Bad Subject|", "0|spam,|Bad Subject|",
        "0|spam|Onepart|", "0|spam|Bad Subject|No revision", "1|spam|Bad Subject|",
        "999999999999||Bad Subject|Future note", "1|spam|Bad Subject|Bad\000note",
        "1|spam|Bad Subject|"..string.rep("x",257),
    }
    for i, body in ipairs(invalid) do
        for _, packet in ipairs(detailPackets("3:101","1."..i,body)) do event(a,packet) end
    end
    local body="1|spam|Guarded Subject|"..string.rep("x",150)
    local frames=detailPackets("3:101","2.1",body)
    event(a,frames[1])
    event(a,frames[2],nil,nil,"Different Sender")
    event(a,frames[3])
    check(#a.g.list()==0 and a.e.WhowhoGuildBlacklistDB==nil,"malformed bodies and cross-sender fragments do not write")
    local replacement=frames[1]:gsub("..$","ff")
    event(a,replacement)
    event(a,frames[2])
    check(#a.g.list()==0,"conflicting fragments invalidate this transfer token")
    b:advance(241)
    event(a,frames[2])
    event(a,frames[3])
    check(#a.g.list()==0,"expired first fragment cannot complete a later transfer")
    event(a,(frames[1]:gsub("3:101","3:202")))
    check(#a.g.list()==0,"fragments from another guild are ignored")
    event(a,frames[1])
    check(rows(a)["Guarded Subject"].note==string.rep("x",150),"a complete transfer with one live sender and scope can be replayed")

    local olderTie=detailPackets("3:101","2.2","2|spam|Guarded Subject|Alpha")[1]
    local newerTie=detailPackets("3:101","2.3","2|spam|Guarded Subject|Zeta")[1]
    event(a,newerTie)
    event(a,olderTie)
    check(rows(a)["Guarded Subject"].note=="Zeta","same-revision notes resolve to the bytewise greater value regardless of order")
end

do
    local b=bus()
    local a=b:client("Concurrent Local Edit")
    local peer=b:client("Concurrent Edit Peer")
    b:advance(5)
    local saved=add(a,"Edited Subject","MAGE","Approved draft",{"other"})
    local approved={reasonIds=saved.reasonIds,note=saved.note}
    local scope=a.g.context()
    local getServerTime=a.e.GetServerTime
    local changed
    a.e.GetServerTime=function()
        a.e.GetServerTime=getServerTime
        changed=assert(a.a.save(saved,"blacklist",saved.fullName,"Private replacement",nil,{"spam"}))
        return getServerTime()
    end
    check(a.g.share(saved,scope,approved)=="shared","reentrant edit still allows exact verified name and class")
    b:advance(5)
    local row=rows(peer)[saved.fullName]
    check(row.class=="MAGE" and row.note==nil and #row.reasonIds==0,
        "reentrant same-ID edit cannot replace the approved reason IDs or note")
    check(a.a.store.get(saved.id).note==changed.note,"reentrant local edit stays personal")
    check(share(a,changed,scope,true)=="shared","matching consent for the edited draft can add details later")
    b:advance(5)
    row=rows(peer)[saved.fullName]
    check(row.note==changed.note and row.reasonIds[1]=="spam","fresh consent publishes precisely its approved saved details")
end

do
    local b=bus()
    local a=b:client("Queued Note Sender")
    local peer=b:client("Queued Note Peer")
    b:advance(5)
    local allowed=add(a,"Queued Subject",nil,string.rep("Allowed ",40):sub(1,250),{"other"})
    local scope=a.g.context()
    check(share(a,allowed,scope,true)=="shared","explicit note is queued for a scoped fragmented send")
    b:advance(1.3)
    a.locked=true
    check(a.g.context()==nil,"sender observes lockdown partway through a transfer")
    b:advance(245)
    a.locked=false
    scope=a.g.context()
    local personal=assert(a.a.save(allowed,"blacklist",allowed.fullName,"Unshared replacement",nil,{"spam"}))
    check(share(a,personal,scope)=="shared","unchecked update replaces the queued reasons under fresh scope")
    b:advance(10)
    local row=rows(peer)[allowed.fullName]
    check(row.note==allowed.note and table.concat(row.reasonIds,",")=="spam,other",
        "resuming sends the captured opted-in note from its first fragment and the additional reason")
end

do
    local b=bus()
    local note=string.rep("Shared ",33)
    local seeded={version=1,scopes={[ "3:101" ]={
        ["Cached Note"]={class="MAGE",rev=12799,reasonIds={"other"},note=note,noteRev=12799},
    }}}
    local a=b:client("First Equivalent Cache",{shared=seeded})
    local peer=b:client("Second Equivalent Cache",{shared=seeded})
    b:advance(200)
    local start=#b.packets
    local newcomer=b:client("Equivalent Cache Requester")
    b:advance(16)
    local completed=0
    for index=start+1,#b.packets do
        local packet=b.packets[index]
        if packet.client==a or packet.client==peer then
            local part, total=packet.message:match("^D|[^|]+|[^|]+|(%d+)|(%d+)|")
            if part and part==total then completed=completed+1 end
        end
    end
    check(completed==1 and rows(newcomer)["Cached Note"].note==note,
        "one equivalent cached peer completes the snapshot while the other drops its redundant queued details")
end

for _, reverse in ipairs({false,true}) do
    local b=bus()
    local lower, preferred="élodie moon7","Élodie Moon7"
    local a=b:client("First Spelling")
    local peer=b:client("Second Spelling")
    local observer=b:client("Case Observer")
    b:advance(5)
    local records={
        add(a,lower,"MAGE","Alpha note",{"spam"}),
        add(peer,preferred,"ROGUE","Zeta note",{"fraud"}),
    }
    local forged={}
    for key, value in pairs(records[1]) do forged[key]=value end
    forged.fullName=preferred
    check(share(a,forged,a.g.context(),true)=="invalid_record",
        "guild case equality cannot authorize a mismatched personal record")
    local clients={a,peer}
    for _, index in ipairs(reverse and {2,1} or {1,2}) do
        local sender=clients[index]
        check(share(sender,records[index],sender.g.context(),true)=="shared",
            "both spellings queue independently before any network arrival")
    end
    b:advance(8)
    for _, client in ipairs({a,peer,observer}) do
        local entry=client.g.list()[1]
        check(#client.g.list()==1 and entry.name==preferred and entry.class=="ROGUE"
            and entry.note=="Zeta note" and table.concat(entry.reasonIds,",")=="fraud,spam",
            "concurrent aliases converge to one row with deterministic display, class, note, and reason union")
        local persisted=client.e.WhowhoGuildBlacklistDB.scopes["3:101"]
        check(persisted[preferred] and not persisted[lower],"saved keys use the selected original spelling")
    end
    check(a.a.store.get(records[1].id).fullName==lower and a.a.store.get(records[1].id).note=="Alpha note"
        and peer.a.store.get(records[2].id).fullName==preferred and #records[2].reasonIds==1
        and not observer.a.store.find(3,preferred),
        "case convergence leaves exact personal records and a passive observer's address book alone")
    event(observer,"E|3:101|,0,Elodie Moon7|,0,Élodie Moon8")
    check(#observer.g.list()==3 and rows(observer)["Elodie Moon7"] and rows(observer)["Élodie Moon8"],
        "distinct accents and digits retain separate guild identities")
end

do
    local b=bus()
    local preferred, alias="Élodie Moon","élodie moon"
    local first={class="DRUID",rev=12797,reasonIds={"fraud"},note="Newer note",noteRev=12798}
    local second={class="ROGUE",rev=12799,reasonIds={"spam"},note="Older note",noteRev=12796}
    for _, reverse in ipairs({false,true}) do
        local cache={version=1,scopes={["3:101"]={}}}
        local raw=cache.scopes["3:101"]
        if reverse then raw[alias],raw[preferred]=second,first
        else raw[preferred],raw[alias]=first,second end
        local client=b:client("Reloaded Alias",{shared=cache})
        local entry=client.g.list()[1]
        local persisted=cache.scopes["3:101"]
        check(#client.g.list()==1 and entry.name==preferred and entry.class=="ROGUE"
            and entry.note=="Newer note" and table.concat(entry.reasonIds,",")=="fraud,spam"
            and persisted[preferred] and not persisted[alias] and not client.a.store.find(3,preferred),
            "the v1 cache upgrade merges class, reasons and note independently in either label order")
        client.online=false
    end
    local firstWire, secondWire="MAGE,12798,"..preferred,"ROGUE,12799,"..alias
    for _, payload in ipairs({firstWire.."|"..secondWire,secondWire.."|"..firstWire}) do
        local client=b:client("Batched Alias")
        event(client,"E|3:101|"..payload)
        check(#client.g.list()==1 and rows(client)[preferred].class=="ROGUE",
            "one legacy E packet merges two case variants regardless of order")
        client.online=false
    end
end

do
    local b=bus()
    local sender=b:client("Case Only Sender")
    local observer=b:client("Case Only Observer")
    local lower, preferred="élodie moon","Élodie Moon"
    b:advance(5)
    local record=add(sender,preferred,"MAGE","Private text")
    local initial="E|3:101|MAGE,12799,"..lower
    event(sender,initial)
    event(observer,initial)
    local knownReasons=detailPackets("3:101","6.1","0|spam|"..lower.."|")[1]
    event(sender,knownReasons)
    event(observer,knownReasons)
    local before=#b.packets
    check(share(sender,record,sender.g.context(),false)=="shared",
        "a case-only share queues the preferred spelling with no class or consented detail change")
    b:advance(4)
    check(rows(observer)[preferred].class=="MAGE" and not rows(observer)[lower]
        and #b.packets==before+1 and b.packets[before+1].message=="E|3:101|MAGE,12799,"..preferred,
        "an unchanged class and private note still propagate the preferred label in an E row")
end

do
    local b=bus()
    local name="Clock Subject"
    local function cache()
        return {version=1,scopes={["3:101"]={[name]={class="MAGE",rev=12798,note="Old",noteRev=12798}}}}
    end
    local ahead=b:client("Clock Ahead",{shared=cache(),clockOffset=1})
    local behind=b:client("Clock Behind",{shared=cache()})
    local observer=b:client("Clock Observer",{shared=cache()})
    b:advance(120)
    local own=add(ahead,name,"MAGE","Latest approved note",{"spam"})
    local other=add(behind,name,"MAGE","Concurrent note",{"fraud"})
    check(share(ahead,own,ahead.g.context(),true)=="shared"
        and share(behind,other,behind.g.context(),true)=="shared",
        "one-second-skewed peers can both approve note and reason updates on an existing row")
    b:advance(0)
    for _, client in ipairs({ahead,behind,observer}) do
        local entry=rows(client)[name]
        check(entry.note==own.note and table.concat(entry.reasonIds,",")=="fraud,spam",
            "immediate details propagate both reasons and the valid one-second-ahead note")
    end
    local later=assert(behind.a.save(other,"blacklist",name,"Replacement while still behind",nil,{"other"}))
    check(share(behind,later,behind.g.context(),true)=="shared",
        "receiving an ahead note still allows a local approved save in the same clock second")
    b:advance(4)
    check(ahead.a.store.observeBlacklist(own.id,{region=3,name=name,guid=own.lastKnown.guid,source="Target",
        class="DRUID",at=ahead.e.GetServerTime()}),"ahead peer refreshes its verified class")
    check(share(ahead,own,ahead.g.context(),false)=="shared","one-second-ahead peer shares its updated class")
    b:advance(0)
    for _, client in ipairs({ahead,behind,observer}) do
        local entry=rows(client)[name]
        check(entry.class=="DRUID" and entry.note==later.note and table.concat(entry.reasonIds,",")=="fraud,spam,other",
            "immediate ahead class and monotonic local note updates converge under bounded clock skew")
    end
    check(share(behind,later,behind.g.context(),false)=="unchanged","a class read before the row's class is not sent: nothing changes")
    b:advance(0)
    check(rows(ahead)[name].class=="DRUID" and rows(observer)[name].class=="DRUID" and rows(behind)[name].class=="DRUID",
        "one-second-behind local class evidence does not supersede an accepted newer tick (D-3: only a newer read replaces a class)")
    -- A read taken after the row's class replaces it and is broadcast at once, without waiting for the clock to catch up.
    b:advance(2)
    check(behind.a.store.observeBlacklist(later.id,{region=3,name=name,guid=other.lastKnown.guid,source="Target",
        class="ROGUE",at=behind.e.GetServerTime()}),"the behind peer reads another class later")
    check(share(behind,later,behind.g.context(),false)=="shared","a read newer than the row's class is shared")
    b:advance(0)
    check(rows(ahead)[name].class=="ROGUE" and rows(observer)[name].class=="ROGUE" and rows(behind)[name].class=="ROGUE",
        "monotonic local class evidence is broadcast without waiting for the clock to catch up")
end

do
    local b=bus()
    local name="Future Guard"
    local holder=b:client("Snapshot Holder",{shared={version=1,scopes={["3:101"]={
        [name]={class="MAGE",rev=12798,reasonIds={"spam"},note="Current note",noteRev=12798},
    }}}})
    b:advance(120)
    local observer=b:client("Snapshot Requester")
    b:advance(0)
    event(holder,"E|3:101|ROGUE,549755813887,"..name.."|DRUID,12799,Unrelated Subject|ROGUE,549755813887,Empty Alias")
    local forgedNote=detailPackets("3:101","7.1","999999999999|fraud,spam|"..name.."|Far future")[1]
    event(holder,forgedNote)
    local oversized=detailPackets("3:101","7.2","99999999999999999999|other|"..name.."|Oversized")[1]
    event(holder,oversized)
    local row=rows(holder)[name]
    check(row.class=="MAGE" and row.note=="Current note" and table.concat(row.reasonIds,",")=="fraud,spam,other"
        and rows(holder)["Unrelated Subject"].class=="DRUID" and not rows(holder)["Empty Alias"],
        "far-future metadata leaves valid details and unrelated records intact")
    b:advance(15)
    local snapshot=rows(observer)[name]
    check(snapshot and snapshot.class=="MAGE" and snapshot.note=="Current note",
        "discarded future metadata cannot suppress a queued valid class or note snapshot")
end

check(H.forbiddenCalls==0,"the fake bus never invokes real native actions")
print(string.format("RESULT guild-blacklist-sync wire %d passed",T.count()))
