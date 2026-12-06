-- Simulated Forever transport only: guild membership, leave erase and scope capacity.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
local H,check,bus,add,rows,share,event,detailPackets,seededCache,removed,sentBy,ME,guildCache,kept,erased,member,recorded,guildEvent,relog,longTimers,fullCache,scopes=T.H,T.check,T.bus,T.add,T.rows,T.share,T.event,T.detailPackets,T.seededCache,T.removed,T.sentBy,T.ME,T.guildCache,T.kept,T.erased,T.member,T.recorded,T.guildEvent,T.relog,T.longTimers,T.fullCache,T.scopes

-- Leaving a guild erases its saved list; every assertion reads the saved table.
do
    local b=bus()
    local db=guildCache()
    local a=b:client("Guild Member",{shared=db})
    check(db.members==nil,"a single reading records no membership")
    b:advance(2)
    a.g.context()
    check(db.members==nil,"two readings under three seconds apart record nothing")
    b:advance(3)
    check(member(db)=="3:101" and db.version==1,"a second reading with no event between records membership")

    local fresh={version=1,scopes={}}
    local c=b:client("List Later",{shared=fresh,character="Late Lister",guild=404})
    b:advance(5)
    check(fresh.members==nil,"a guild without a saved list records nothing")
    event(c,"E|3:404|,0,Valid Name")
    check(member(fresh,"3:Late Lister")=="3:404","the first saved list records an already confirmed membership")

    local settled=guildCache()
    local d=b:client("Event Member",{shared=settled})
    guildEvent(d,101)
    b:advance(0.8)
    check(member(settled)=="3:101","a settled reading after a guild event records at once")
end

do
    local b,a,db=recorded()
    local start=#b.packets
    guildEvent(a,false)
    b:advance(299)
    check(kept(db) and member(db)=="3:101","no guild keeps the list for the first five minutes")
    b:advance(2)
    check(erased(db) and member(db)==nil,"leaving while playing erases rows, removal records and membership")
    b:advance(120)
    check(#b.packets==start,"the erase sends nothing")
    local again=relog(b,a,db,{guild=101})
    check(again.g.context() and not next(rows(again)) and erased(db),"the erased save loads in a fresh client")
    check(again.g.add("Listed Subject",{"spam"},nil,(again.g.context()))=="shared","a rejoin starts a new list")
    b:advance(5)
    check(db.scopes["3:101"]["Listed Subject"] and member(db)=="3:101","the rejoined guild is recorded again")
end

do
    local b,a,db=recorded()
    guildEvent(a,false)
    b:advance(30)
    guildEvent(a,101)
    b:advance(600)
    check(kept(db) and member(db)=="3:101","a momentary no guild keeps the list")

    local login=relog(b,a,db,{guild=false})
    b:advance(30)
    login.guild=101
    b:advance(600)
    check(kept(db),"no guild at login keeps the list when the guild reads back, with no event")
    relog(b,login,db,{inGuild=false})
    b:advance(600)
    check(kept(db),"IsInGuild false with a usable club ID is not no guild")
end

for _, away in ipairs({false,202}) do
    local b,a,db=recorded()
    relog(b,a,db,{guild=away})
    b:advance(299)
    check(kept(db),"an offline change keeps the list for five minutes: "..tostring(away))
    b:advance(2)
    check(erased(db) and member(db)==nil,"an offline leave or guild change erases after five minutes: "..tostring(away))
end

do
    local b,a,db=recorded()
    relog(b,a,db,{guild=303})
    b:advance(301)
    check(erased(db) and member(db)=="3:303",
        "an offline move to a listed guild erases the old list before recording the new one")
end

do
    local b,a,db=recorded()
    local start=#b.packets
    guildEvent(a,202)
    check(kept(db),"an unsettled guild change keeps the list")
    b:advance(0.8)
    check(erased(db) and member(db)==nil,"joining another guild while playing erases at once")
    b:advance(120)
    check(#b.packets==start+1 and b.packets[#b.packets].message:match("^Q|3:202|"),
        "the erase sends nothing beyond the new guild's startup query")

    local quiet,silent,quietDB=recorded()
    silent.guild=202
    silent.g.context()
    check(kept(quietDB),"a guild change with no event is not conclusive")
    quiet:advance(301)
    check(erased(quietDB),"a guild change with no event erases after five minutes")

    local late,stale,staleDB=recorded()
    stale.inGuild=true
    guildEvent(stale,nil)
    late:advance(61)
    stale.inGuild,stale.guild=nil,202
    stale.g.context()
    check(kept(staleDB),"the follow-up reading ends the immediate window")

    local again,home,homeDB=recorded()
    guildEvent(home,101)
    again:advance(30)
    home.guild=202
    home.g.context()
    check(kept(homeDB),"a settled reading of the recorded guild ends the immediate window")

    local switch,online,onlineDB=recorded()
    guildEvent(online,false)
    switch:advance(5)
    guildEvent(online,202)
    switch:advance(0.8)
    check(erased(onlineDB),"a leave then a join while playing erases the old list at once")
end

do
    local b,a,db=recorded()
    local login=relog(b,a,db,{guild=202})
    login.s:event("PLAYER_GUILD_UPDATE","player")
    b:advance(0.8)
    check(kept(db),"a guild event at login does not trust one other guild reading")
    b:advance(298)
    check(kept(db),"the login mismatch keeps the list for five minutes")
    b:advance(2)
    check(erased(db),"the login mismatch erases after a matching reading")

    local world,c,cache=recorded()
    c.s:event("PLAYER_LEAVING_WORLD")
    c.guild=202
    c.s:event("PLAYER_ENTERING_WORLD",false,false)
    c.s:event("PLAYER_GUILD_UPDATE","player")
    world:advance(0.8)
    check(kept(cache),"a loading screen forgets that the recorded guild was read")
    world:advance(302)
    check(erased(cache),"the mismatch after a loading screen erases after five minutes")

    local first=bus()
    local fresh=guildCache()
    local d=first:client("Event Recorded",{shared=fresh})
    -- Hold back send timers: their own readings would also close the window.
    local after=d.e.C_Timer.After
    d.e.C_Timer.After=function(delay,fn) if delay>=0.75 then after(delay,fn) end end
    guildEvent(d,101)
    first:advance(0.8)
    d.guild=202
    d.g.context()
    check(kept(fresh) and member(fresh)=="3:101","the reading that first records a guild ends the window")
    guildEvent(d,202)
    first:advance(0.8)
    check(erased(fresh),"the reading that first records a guild counts as read in it")
end

do
    local b,a,db=recorded()
    local readName=a.e.UnitNameUnmodified
    a.guild=202
    a.e.UnitNameUnmodified=function()
        a.e.UnitNameUnmodified=readName
        guildEvent(a,202)
        return readName()
    end
    a.g.context()
    check(kept(db) and member(db)=="3:101","an event during the name read neither erases nor records")
    b:advance(0.8)
    check(erased(db),"the interrupted reading leaves the event to its own settlement")

    local fresh=guildCache()
    local c=b:client("Unrecorded Member",{shared=fresh})
    local read=c.e.UnitNameUnmodified
    c.e.UnitNameUnmodified=function()
        c.e.UnitNameUnmodified=read
        guildEvent(c,303)
        return read()
    end
    c.g.context()
    check(fresh.members==nil,"an interrupted name read records nothing")
    b:advance(0.8)
    check(member(fresh)=="3:303","the settlement of that event records the new guild")
end

do
    local b,a,db=recorded()
    guildEvent(a,false)
    b:advance(20)
    guildEvent(a,101)
    b:advance(20)
    guildEvent(a,false)
    b:advance(270)
    check(kept(db),"a rejoin drops the first leave timer")
    b:advance(32)
    check(erased(db),"the second leave has its own five minutes")
end

do
    local b,a,db=recorded()
    guildEvent(a,false)
    b:advance(30)
    a.s:event("PLAYER_LEAVING_WORLD")
    b:advance(600)
    check(kept(db),"nothing is erased during a loading screen")
    a.s:event("PLAYER_ENTERING_WORLD",false,false)
    b:advance(299)
    check(kept(db),"a loading screen restarts the five minutes")
    b:advance(2)
    check(erased(db),"the leave is still found after the loading screen")
end

for _, away in ipairs({false,202}) do
    local b,a,db=recorded()
    guildEvent(a,101)
    b:advance(10)
    a.guild=away
    b:advance(49)
    check(kept(db),"the old guild still read after the event keeps the list: "..tostring(away))
    b:advance(302)
    check(erased(db),"the follow-up reading finds a lagging leave: "..tostring(away))
end

do
    local b,a=recorded()
    local timers=longTimers(a)
    guildEvent(a,101)
    b:advance(1)
    check(#timers==1 and timers[1]==59.25,"a recorded guild gets one follow-up reading a minute after the event")

    local db=guildCache()
    local c=b:client("Unlisted Member",{shared=db,character="Unlisted Member",guild=404})
    b:advance(5)
    local none=longTimers(c)
    guildEvent(c,404)
    b:advance(1)
    check(#none==0 and member(db,"3:Unlisted Member")==nil,"without a recorded guild no follow-up is scheduled")
    c.guild=303
    c.g.context()
    check(member(db,"3:Unlisted Member")==nil,"with no follow-up one later reading records nothing")
end

do
    local b,a,db=recorded()
    guildEvent(a,false)
    b:advance(30)
    a.s:event("PLAYER_LEAVING_WORLD")
    b:advance(10)
    a.s:event("PLAYER_ENTERING_WORLD",false,false)
    b:advance(261)
    check(kept(db),"a loading screen drops the pending leave timer")

    local late,c,cache=recorded()
    guildEvent(c,101)
    late:advance(1)
    c.s:event("PLAYER_LEAVING_WORLD")
    c.s:event("PLAYER_ENTERING_WORLD",false,false)
    c.guild=202
    c.g.context()
    check(kept(cache),"one other guild reading after a loading screen keeps the list")

    local relogged,d,saved=recorded()
    local login=relog(relogged,d,saved,{guild=false})
    relogged:advance(299)
    login.guild=202
    relogged:advance(2)
    check(kept(saved),"a timer reading that differs from the first mismatch erases nothing")
end

do
    local b=bus()
    local db=guildCache()
    local first=b:client("First Alt",{shared=db,character="First Alt"})
    b:advance(5)
    first.online=false
    local second=b:client("Second Alt",{shared=db,character="Second Alt"})
    b:advance(5)
    check(member(db,"3:First Alt")=="3:101" and member(db,"3:Second Alt")=="3:101","both alts are recorded")
    guildEvent(second,202)
    b:advance(120)
    check(kept(db) and member(db,"3:Second Alt")==nil and member(db,"3:First Alt")=="3:101",
        "an alt still recorded in the guild keeps its list")
    second.online=false
    b:client("First Alt",{shared=db,character="First Alt",guild=false})
    b:advance(301)
    check(erased(db) and member(db,"3:First Alt")==nil,"the last recorded character erases the list")
end

do
    local b=bus()
    local db=guildCache()
    b:client("Never Recorded",{shared=db,guild=false})
    b:advance(600)
    check(kept(db) and db.members==nil,"an rc.2 save loses nothing for a guild never seen")

    for _, bad in ipairs({5,"text",{[ME]="4:101"},{[ME]="3:101x"},{[ME]=true},{["4:Current Character"]="4:101"},
        {["3:Onlyone"]="3:101",[7]="3:101"}}) do
        local cache=guildCache(bad)
        local c=b:client("Bad Members",{shared=cache,guild=false})
        b:advance(600)
        check(kept(cache) and cache.members==bad,"bad membership entries erase nothing")
        c.online=false
    end
    local replaced=guildCache(5)
    local c=b:client("Replaced Members",{shared=replaced})
    check(c.g.context() and replaced.members==5,"a non-table membership value does not reject the store")
    b:advance(5)
    check(member(replaced)=="3:101","the next write replaces a non-table membership value")
    c.online=false
    local junk=guildCache({[ME]="junk",["3:Bad Alt"]="4:101"})
    local d=b:client("Junk Members",{shared=junk})
    b:advance(5)
    guildEvent(d,202)
    b:advance(0.8)
    check(erased(junk),"bad entries neither block recording nor protect a list")
end

for _, failure in ipairs({"throw","missing"}) do
    for _, away in ipairs({false,202}) do
        local b,a,db=recorded()
        if failure=="throw" then a.timerThrows=true else a.e.C_Timer.After=nil end
        guildEvent(a,away)
        a.s:event("INITIAL_CLUBS_LOADED")
        a.g.context()
        b:advance(600)
        a.g.context()
        check(kept(db),"a "..failure.." timer never erases: "..tostring(away))
    end
end

for _, unknown in ipairs({"name","guild","region","secret club","failing club","no club"}) do
    local b,a,db=recorded()
    a.guild=false
    if unknown=="name" then a.e.UnitNameUnmodified=function() error("unreadable") end
    elseif unknown=="guild" then a.e.IsInGuild=function() return a.s.secret end
    elseif unknown=="region" then a.e.GetCurrentRegion=function() return a.s.secret end
    elseif unknown=="secret club" then a.e.C_Club.GetGuildClubId=function() return a.s.secret end
    elseif unknown=="failing club" then a.e.C_Club.GetGuildClubId=function() error("unreadable") end
    else a.inGuild,a.guild=true,nil end
    a.s:event("PLAYER_GUILD_UPDATE","player")
    b:advance(350)
    a.g.context()
    b:advance(350)
    check(kept(db) and member(db)=="3:101","unknown membership keeps the list: "..unknown)
end

do
    local b,a,db=recorded()
    guildEvent(a,false)
    b:advance(30)
    a.character="Other Person"
    b:advance(280)
    check(kept(db),"a leave timer cannot erase for another character name")
end

do
    local b=bus()
    local db={version=1,scopes={},members={[ME]="3:101"}}
    for club=101,164 do db.scopes["3:"..club]={} end
    local a=b:client("Scope Slot",{shared=db})
    b:advance(2)
    guildEvent(a,202)
    b:advance(0.8)
    check(db.scopes["3:101"]==nil and a.g.add("New Subject",{"spam"},nil,(a.g.context()))=="shared"
        and db.scopes["3:202"],"the erased list frees its scope slot")
end

-- At the cap, only a list no recorded character points to makes room: fewest entries first.
do
    local b=bus()
    local db=fullCache({["3:Other Alt"]="3:101"})
    local a=b:client("Full Cache",{shared=db,guild=202})
    check(a.g.add("New Subject",{"spam"},nil,(a.g.context()))=="shared" and db.scopes["3:202"] and scopes(db)==64,
        "a full cache makes room for a new guild")
    check(db.scopes["3:101"] and db.scopes["3:117"]==nil and db.removed["3:117"]==nil and db.scopes["3:102"],
        "the claimed list stays and the smallest unclaimed list goes with its removals")
    check(a.g.add("Second Subject",{"spam"},nil,(a.g.context()))=="shared" and scopes(db)==64 and db.scopes["3:102"],
        "a saved list erases nothing more")
    a.online=false
    local again=b:client("Full Cache",{shared=db,guild=202})
    check(#again.g.list()==2,"the cache still loads after the eviction")
end

do
    local b=bus()
    local members={}
    for club=101,164 do members["3:Alt "..string.char(65+club%26,97+math.floor(club/26))]="3:"..club end
    local db=fullCache(members)
    local a=b:client("Claimed Cache",{shared=db,guild=202})
    check(a.g.add("New Subject",{"spam"},nil,(a.g.context()))=="limit" and db.scopes["3:202"]==nil
        and db.scopes["3:117"] and scopes(db)==64,"a fully claimed cache erases nothing")
end

do
    local b=bus()
    local db=fullCache()
    local a=b:client("Removal First",{shared=db,guild=202})
    event(a,"X|3:202|12800,1,Gone Person")
    check(db.scopes["3:202"]==nil and db.scopes["3:117"] and scopes(db)==64,"a removal alone erases no list")
    event(a,"E|3:202|,0,Kept Person")
    event(a,"E|3:202|,0,Gone Person")
    check(db.scopes["3:202"] and db.removed["3:202"]["Gone Person"] and not rows(a)["Gone Person"] and rows(a)["Kept Person"],
        "a removal received before the list is saved still holds")
end

do
    local b=bus()
    local db={version=1,scopes={}}
    for club=101,132 do db.scopes["3:"..club]={["Listed Subject"]={rev=0}} end
    local a=b:client("Upgraded Save",{shared=db,guild=202})
    check(a.g.add("New Subject",{"spam"},nil,(a.g.context()))=="shared","a 32 list save has room after the upgrade")
    local count=0
    for _ in pairs(db.scopes) do count=count+1 end
    check(count==33,"upgrading erases no saved list")
end

-- A character waiting for its old guild's erase still keeps the guild it is in.
do
    local b=bus()
    local db=guildCache({[ME]="3:101",["3:First Alt"]="3:303"})
    local a=b:client("Guild Member",{shared=db,guild=303})
    b:advance(10)
    check(member(db)=="3:101" and db.joined[ME]=="3:303","the new guild is noted while the old one awaits its erase")
    a.online=false
    local alt=b:client("First Alt",{shared=db,character="First Alt",guild=false})
    b:advance(301)
    check(db.scopes["3:303"] and member(db,"3:First Alt")==nil,"an alt leaving cannot erase the noted guild")
    alt.online=false
    b:client("Guild Member",{shared=db,guild=303})
    b:advance(301)
    check(db.scopes["3:101"]==nil and member(db)=="3:303" and db.joined[ME]==nil,
        "after the old guild's erase the new one is recorded and the note is gone")
end

do
    local b=bus()
    local db=guildCache({[ME]="3:101"})
    local a=b:client("Guild Member",{shared=db,guild=303})
    b:advance(10)
    check(db.joined[ME]=="3:303","setup: new guild noted")
    relog(b,a,db,{guild=101})
    b:advance(1)
    check(db.joined[ME]==nil and member(db)=="3:101","reading the old guild again drops the note")
end

for _, bad in ipairs({5,"text",{[ME]="4:303"},{[ME]=true}}) do
    local b=bus()
    local db=guildCache({["3:First Alt"]="3:303"})
    db.joined=bad
    b:client("First Alt",{shared=db,character="First Alt",guild=false})
    b:advance(301)
    check(db.scopes["3:303"]==nil and db.scopes["3:101"],"a bad note keeps nothing and the save still loads")
end

do
    local b=bus()
    local db=fullCache({["3:Other Alt"]="3:101"})
    db.joined={["3:Other Alt"]="3:117"}
    local a=b:client("Noted Cache",{shared=db,guild=202})
    check(a.g.add("New Subject",{"spam"},nil,(a.g.context()))=="shared" and db.scopes["3:117"] and scopes(db)==64,
        "a noted guild's list is not erased to make room")
end

-- The count line follows each new guildmate while the sample is still collecting.
do
    local b=bus()
    local a=b:client("Live Counter")
    b:advance(5)
    local S=a.p.Shell
    local full,rescans,lines=0,0,0
    local refresh,rescan,line=S.RefreshGuildBlacklist,a.p.BlacklistBanner.sightingsGuildChanged,S.RefreshGuildPeers
    S.RefreshGuildBlacklist=function() full=full+1; refresh() end
    a.p.BlacklistBanner.sightingsGuildChanged=function() rescans=rescans+1; rescan() end
    S.RefreshGuildPeers=function(token) lines=lines+1; line(token) end
    a.p.Toggle()
    S.nav.guildBlacklist:Click()
    local scope=a.g.context()
    b:advance(25)
    local nonce=assert(b.packets[#b.packets].message:match("^Q|3:101|(0%d+%.%d+)$"))
    local function ack(sender,value) event(a,"A|3:101|"..(value or nonce),nil,nil,sender) end
    local function shows(text) return S.guildPeers:GetText()=="WhoWho guildmates detected: "..text end
    check(a.g.peerCount(scope)==nil and shows("—"),"no reply yet reports no count")
    full,rescans=0,0
    ack("Peer One")
    check(a.g.peerCount(scope)==1 and shows("1") and lines==1,"the first reply paints at once")
    ack("Peer One")
    ack("Wrong Nonce","01.99999")
    check(a.g.peerCount(scope)==1 and lines==1,"duplicate and wrong-nonce replies do not repaint")
    ack("Peer Two")
    check(a.g.peerCount(scope)==2 and shows("2") and lines==2 and full==0 and rescans==0,
        "a counted reply repaints the line without a list rebuild or sighting rescan")
    S.nav.friend:Click()
    local before=S.guildPeers:GetText()
    ack("Peer Three")
    check(a.g.peerCount(scope)==3 and S.guildPeers:GetText()==before,"another page is not repainted")
    S.nav.guildBlacklist:Click()
    check(shows("3"),"returning to the page shows the running count")
    S.Toggle()
    ack("Peer Four")
    check(a.g.peerCount(scope)==4 and shows("3"),"a hidden window is not repainted")
    b:advance(12)
    lines=0
    ack("Too Late")
    check(a.g.peerCount(scope)==4 and lines==0,"a late reply neither counts nor repaints")
end

do
    local b=bus()
    local a=b:client("Empty Window")
    b:advance(5)
    a.p.Toggle()
    local S=a.p.Shell
    S.nav.guildBlacklist:Click()
    b:advance(36)
    check(S.guildPeers:GetText()=="WhoWho guildmates detected: —","an open window without replies shows no count")
    b:advance(7)
    check(S.guildPeers:GetText()=="WhoWho guildmates detected: 0","zero appears only when the window ends empty")
end

do
    local b=bus()
    local a=b:client("Crowded Guild")
    b:advance(5)
    local scope=a.g.context()
    check(a.g.requestSync(),"a sample is queued for the capped window")
    b:advance(25)
    local nonce=assert(b.packets[#b.packets].message:match("^Q|3:101|(0%d+%.%d+)$"))
    local lines=0
    a.p.Shell.RefreshGuildPeers=function() lines=lines+1 end
    for index=1,1024 do event(a,"A|3:101|"..nonce,nil,nil,"Member "..index) end
    check(a.g.peerCount(scope)==1024 and lines==1024,"each distinct guildmate raises the running count once")
    event(a,"A|3:101|"..nonce,nil,nil,"Over Cap")
    event(a,"A|3:101|"..nonce,nil,nil,"Further Over Cap")
    check(a.g.peerCount(scope)==nil and lines==1024,"over-cap replies drop the count and do not repaint")
end

do
    -- The n-th read of a native function runs act; act may return "nil" to make that read unreadable.
    local function armRead(c, name, n, act)
        local original, calls=c.e[name],0
        c.e[name]=function(...)
            calls=calls+1
            if calls==n and act(c)=="nil" then return nil end
            return original(...)
        end
        return function() c.e[name]=original end
    end
    local function unreadable() return "nil" end
    local function rotate(c)
        c.s:event("ADDON_RESTRICTION_STATE_CHANGED",5,2)
        c.s:event("ADDON_RESTRICTION_STATE_CHANGED",5,0)
    end
    local function persisted(c, name)
        local cache=c.e.WhowhoGuildBlacklistDB
        local scope=cache and cache.scopes and cache.scopes["3:101"]
        return scope and scope[name] ~= nil
    end

    local handlers={
        {name="details",packet=detailPackets("3:101","1.1","0|fraud|Midread Probe|")[1],
            landed=function(c) return rows(c)["Midread Probe"] end,
            reads={{"GetTime",2,unreadable},{"GetServerTime",2,unreadable},{"GetServerTime",2,rotate}}},
        {name="removals",packet="X|3:101|12800,1,Midread Probe",
            landed=function(c) return removed(c,"Midread Probe") end,
            reads={{"GetServerTime",2,unreadable},{"GetServerTime",2,rotate}}},
        {name="entries",packet="E|3:101|MAGE,12799,Midread Probe",
            landed=function(c) return rows(c)["Midread Probe"] end,
            reads={{"GetServerTime",2,unreadable},{"GetServerTime",2,rotate}}},
    }
    for _, handler in ipairs(handlers) do
        local controlBus=bus()
        local control=controlBus:client("Mid Read Control")
        controlBus:advance(5)
        event(control,handler.packet)
        check(handler.landed(control),handler.name.." packet lands when every native read succeeds")
        for index, case in ipairs(handler.reads) do
            local b=bus()
            local a=b:client("Mid Read "..handler.name..index)
            b:advance(5)
            local disarm=armRead(a,case[1],case[2],case[3])
            event(a,handler.packet)
            disarm()
            check(not handler.landed(a),handler.name.." packet is dropped when its "..case[1].." read fails or loses ownership")
        end
    end

    for _, handler in ipairs({
        {name="details",packet=handlers[1].packet,stored=function(c) return persisted(c,"Midread Probe") end},
        {name="removals",packet=handlers[2].packet,stored=function(c) return removed(c,"Midread Probe") end},
        {name="entries",packet=handlers[3].packet,stored=function(c) return persisted(c,"Midread Probe") end},
    }) do
        local b=bus()
        local a=b:client("Silent "..handler.name)
        b:advance(5)
        local disarm=armRead(a,"GetServerTime",2,function(c) c.guild=202 end)
        event(a,handler.packet)
        disarm()
        check(not handler.stored(a),handler.name.." packet is not stored under the old guild after a silent guild change")
    end

    do
        local function stalled(packet)
            local b=bus()
            local a=b:client("Stalled Holder",{shared=seededCache(2)})
            a.e.math.random=function(low, high)
                if low then return math.random(low,high) end
                return 0.99
            end
            b:advance(60)
            local start=#b.packets
            event(a,"H|3:101|7.1",nil,nil,"Asker")
            b:advance(1)
            event(a,"H|3:101|7.2",nil,nil,"Asker")
            local disarm=armRead(a,"GetTime",2,unreadable)
            b:advance(10)
            disarm()
            b:advance(10)
            if packet then event(a,packet) end
            b:advance(150)
            return sentBy(b,a,start,"^E|")
        end
        check(stalled(nil)==0,"a failed clock read in the send step leaves the pending reply unscheduled")
        for _, case in ipairs({
            {"details",detailPackets("3:101","1.1","0|fraud|Other Probe|")[1]},
            {"removals","X|3:101|12800,1,Other Probe"},
            {"entries","E|3:101|MAGE,12799,Other Probe"},
        }) do
            check(stalled(case[2])==2,"a "..case[1].." packet reschedules a pending followup")
        end
    end

    do
        local b=bus()
        local c=b:client("Receiver Notifies")
        b:advance(5)
        local refreshes=0
        c.p.Shell.RefreshGuildBlacklist=function() refreshes=refreshes+1 end
        event(c,detailPackets("3:101","1.1","0|fraud|Detail Probe|")[1])
        check(rows(c)["Detail Probe"] and refreshes==1 and persisted(c,"Detail Probe"),
            "a details row is saved and announced once")
        event(c,"E|3:101|MAGE,12799,Entry Probe")
        check(rows(c)["Entry Probe"] and refreshes==2 and persisted(c,"Entry Probe"),
            "a class row is saved and announced once")
        c.guild=202
        event(c,"E|3:101|MAGE,12799,Other Probe")
        check(refreshes==3 and not rows(c)["Other Probe"],"a silent guild change seen on receive is announced once and the packet is dropped")
    end

    for _, case in ipairs({{"snapshot",false},{"push",true}}) do
        local b=bus()
        local a=b:client("Queued "..case[1])
        b:advance(60)
        local saved=add(a,"Queued Subject","ROGUE")
        check(share(a,saved,a.g.context())=="shared","the row is queued for peers")
        if not case[2] then
            b:advance(10)
            event(a,"H|3:101|7.1",nil,nil,"Asker")
        end
        local start=#b.packets
        event(a,string.format("E|3:101|ROGUE,%d,Queued Subject",math.floor(b.time*128)+128))
        b:advance(30)
        check(sentBy(b,a,start,"^E|")==0,
            "a covering class from a peer clears the queued "..case[1].." row")
    end

    local function holder(rowCount)
        local b=bus()
        local a=b:client("Cache Holder",{shared=seededCache(rowCount or 2)})
        b:advance(60)
        return b, a
    end
    local function replies(b, a, start) return sentBy(b,a,start,"^E|") end

    for _, case in ipairs({
        {"H|3:101|111111111111.22222222222",1,"a 24-byte nonce"},
        {"H|3:101|111111111111.222222222222",0,"a 25-byte nonce"},
        {"H|3:101|abc",0,"a non-numeric nonce"},
        {"Q|3:101|1.2.3",0,"a nonce with two dots"},
        {"H|3:101|12",0,"a nonce without a dot"},
    }) do
        local b, a=holder()
        local start=#b.packets
        event(a,case[1],nil,nil,"Asker")
        b:advance(20)
        check(replies(b,a,start)==case[2],case[3].." is "..(case[2]==1 and "answered" or "ignored"))
    end

    do
        local b, a=holder()
        local start=#b.packets
        event(a,"H|3:101|7.1",nil,nil,"Asker")
        b:advance(20)
        check(replies(b,a,start)==1,"a new request is answered")
        event(a,"H|3:101|7.1",nil,nil,"Asker")
        b:advance(150)
        check(replies(b,a,start)==1,"a repeated request nonce is not answered again")
        event(a,"H|3:101|7.2",nil,nil,"Asker")
        b:advance(150)
        check(replies(b,a,start)==2,"a new nonce after the cooldown is answered")
    end

    for _, case in ipairs({{"H|3:101|01.5",0},{"Q|3:101|01.5",1},{"Q|3:101|5.1",0}}) do
        local b, a=holder()
        local start=#b.packets
        event(a,case[1],nil,nil,"Asker")
        b:advance(20)
        check(sentBy(b,a,start,"^A|")==case[2],case[1].." acknowledges only a marked query")
    end

    do
        local b, a=holder()
        local start=#b.packets
        event(a,"Q|3:101|01.1",nil,nil,"First Asker")
        event(a,"Q|3:101|01.2",nil,nil,"Second Asker")
        b:advance(20)
        check(sentBy(b,a,start,"^A|3:101|01%.1$")==1 and sentBy(b,a,start,"^A|3:101|01%.2$")==1,
            "each asker gets its own acknowledgement")
    end

    do
        local b, a=holder()
        check(a.g.requestSync(),"an explicit sync is queued")
        local start=#b.packets
        event(a,"H|3:101|7.1",nil,nil,"Asker")
        b:advance(20)
        check(sentBy(b,a,start,"^Q|3:101|0%d+%.%d+$")==1 and sentBy(b,a,start,"^Q|3:101|[1-9]")==0,
            "a request does not turn a queued sample into a plain query")
    end

    do
        local b, a=holder()
        local start=#b.packets
        event(a,"Q|3:101|9.1",nil,nil,"Asker")
        b:advance(20)
        check(replies(b,a,start)==1,"a plain query is answered by a scheduled reply")
    end

    do
        local b, a=holder()
        local start=#b.packets
        local disarm=armRead(a,"GetTime",2,rotate)
        event(a,"H|3:101|7.1",nil,nil,"Asker")
        disarm()
        b:advance(30)
        check(replies(b,a,start)==0,"a request is not answered after ownership is lost at the first read")
        event(a,"H|3:101|7.1",nil,nil,"Asker")
        b:advance(30)
        check(replies(b,a,start)==1,"a request dropped for lost ownership is not remembered")
    end

    do
        local b, a=holder()
        local start=#b.packets
        local disarm=armRead(a,"GetTime",4,rotate)
        event(a,"H|3:101|7.1",nil,nil,"Asker")
        disarm()
        b:advance(30)
        check(replies(b,a,start)==0,"a request is not answered after ownership is lost while scheduling its pull")
    end

    do
        local b, a=holder()
        local start=#b.packets
        local disarm=armRead(a,"GetTime",2,unreadable)
        event(a,"H|3:101|7.1",nil,nil,"Asker")
        disarm()
        b:advance(30)
        check(replies(b,a,start)==0,"a request is dropped when the clock cannot be read")
    end

    do
        local b, a=holder()
        local late=0
        a.e.math.random=function(low, high)
            if low then return math.random(low,high) end
            return late
        end
        local start=#b.packets
        late=0.99
        event(a,"H|3:101|7.1",nil,nil,"Asker")
        b:advance(3)
        check(replies(b,a,start)==0,"the reply waits for its stagger")
        b:advance(1)
        check(replies(b,a,start)==1,"the reply goes out after its stagger")
    end

    do
        local b, a=holder()
        local late=0
        a.e.math.random=function(low, high)
            if low then return math.random(low,high) end
            return late
        end
        local start=#b.packets
        event(a,"H|3:101|7.1",nil,nil,"Asker")
        b:advance(5)
        event(a,"H|3:101|7.2",nil,nil,"Asker")
        late=0.99
        b:advance(5)
        event(a,"H|3:101|7.3",nil,nil,"Asker")
        b:advance(81)
        check(replies(b,a,start)==2,"a later request keeps the first followup time")
    end

    do
        local function detailed(count)
            local cache={version=1,scopes={["3:101"]={}}}
            for index=1,count do cache.scopes["3:101"]["Seed"..index.." Subject"]={rev=0,reasonIds={"spam"}} end
            return cache
        end
        local function pass(second)
            local b=bus()
            local a=b:client("Slow Holder",{shared=detailed(100)})
            b:advance(60)
            local start=#b.packets
            event(a,"H|3:101|7.1",nil,nil,"Asker")
            if second then
                b:advance(100)
                check(sentBy(b,a,start,"^D|")<100,"the first snapshot is still sending")
                event(a,"H|3:101|7.2",nil,nil,"Asker")
            end
            b:advance(600)
            return sentBy(b,a,start,"^D|"), sentBy(b,a,start,"^E|")
        end
        local singleD, singleE=pass(false)
        local doubleD, doubleE=pass(true)
        check(doubleD==2*singleD and doubleE==2*singleE,
            "a request during an unfinished snapshot waits for it instead of restarting it")
    end
end

-- The banner lookup also hands back the row's reason ids for the encounter detail.
do
    local b=bus()
    local a=b:client("First Sender")
    b:advance(5)
    local scope=a.g.context()
    check(a.g.add("Lookup Only",{"fraud","spam"},"",scope)=="shared","the lookup row is listed")
    local lookup=a.g.bannerLookup(3)
    local id,text,ids=lookup("lookup only")
    check(id and text~="" and ids and ids[1]=="fraud" and ids[2]=="spam" and #ids==2,
        "a listed name returns its reason ids with the text")
    ids[1]="other"
    local _,_,again=lookup("lookup only")
    check(again[1]=="fraud","the returned reason ids are detached from the store")
    check(lookup("Other Name")==nil,"an unlisted name returns nothing")
    local classy=bus():client("Class Row",{shared={version=1,scopes={["3:101"]={["Classy Subject"]={class="MAGE",rev=1,reasonIds={"spam"}}}}}})
    check(select(4,classy.g.bannerLookup(3)("classy subject"))=="MAGE","the banner lookup returns the row class as its fourth value")
end

-- A failing Shell refresh is reported (once per notification); the settle timer still runs and the move completes.
do
    local b,a,db=recorded()
    local reports,failure={},{}
    a.s.errorHandler=function(err) reports[#reports+1]=err end
    a.p.Shell.RefreshGuildBlacklist=function() error(failure) end
    guildEvent(a,202)
    check(kept(db) and #reports==1 and reports[1]==failure,"a guild event with a failing Shell refresh is reported once")
    b:advance(0.8)
    check(erased(db) and member(db)==nil,"the settle timer still ran: the old guild's list is erased")
    local scope=a.g.context()
    check(scope~=nil and #reports==2 and reports[2]==failure,"the new guild is settled; the settled change is reported once more")
    a.p.Shell.RefreshGuildBlacklist=function() end
    check(a.g.add("After Failure",{"spam"},nil,scope)=="shared" and #reports==2,"a later add works and reports nothing")
end

-- A paint reading a guild change first must not swallow guildChanged.
for _, read in ipairs({"context","list","requestSync"}) do
    local b=bus()
    local a=b:client("Paint First")
    b:advance(5)
    local heard=0
    a.p.Signals.on("guildChanged",function() heard=heard+1 end)
    a.guild=202
    a.g[read]()
    check(heard==0,read..": no notify inside the getter call")
    a.g[read]()
    b:advance(0.1)
    check(heard==1,read..": the change reaches listeners once on the next frame")
    check(a.g.context()~=nil and (b:advance(1) or heard==1),read..": no repeat once seen")
end

-- A write path reading the change first also tells listeners, once, on the next frame.
for _, write in ipairs({"add","remove","share"}) do
    local b=bus()
    local a=b:client("Write First")
    b:advance(5)
    local scope=a.g.context()
    local heard=0
    a.p.Signals.on("guildChanged",function() heard=heard+1 end)
    a.guild=202
    if write=="add" then a.g.add("Some One",{"spam"},nil,scope)
    elseif write=="remove" then a.g.remove("Some One",scope)
    else a.g.share({name="Some One",reasonIds={"spam"}},scope,true) end
    check(heard==0,write..": no notify inside the write call")
    b:advance(0.1)
    check(heard==1,write..": the change reaches listeners once on the next frame")
end

-- Two changes on one client are each heard (a stuck pending flag would drop the second); a same-frame pair is heard once.
do
    local b=bus()
    local a=b:client("Two Changes")
    b:advance(5)
    local heard=0
    a.p.Signals.on("guildChanged",function() heard=heard+1 end)
    a.guild=202; a.g.context(); b:advance(0.1)
    a.guild=303; a.g.context(); b:advance(0.1)
    check(heard==2,"two changes, one per frame, are heard twice")
    a.guild=404; a.g.context()
    a.guild=505; a.g.list()
    b:advance(0.1)
    check(heard==3,"two changes in one frame are heard once")
end

-- A change first seen by the post-check read inside a handler or the flush is heard on the next frame, never inside it.
local function lateChange(site,k)
    local b=bus()
    local a=b:client("Late Reader")
    b:advance(10)
    a.g.context()
    local inZero,outside,heard=false,0,0
    local after=a.e.C_Timer.After
    a.e.C_Timer.After=function(delay,fn)
        if delay ~= 0 then return after(delay,fn) end
        return after(delay,function() inZero=true; fn(); inZero=false end)
    end
    a.p.Signals.on("guildChanged",function() heard=heard+1; if not inZero then outside=outside+1 end end)
    local calls,armed=0,false
    a.e.C_Club.GetGuildClubId=function()
        if armed then calls=calls+1; if calls==k then a.guild=202 end end
        return a.guild
    end
    local message=site
    if site=="flush" then a.g.requestSync()
    elseif site=="ack" then
        a.g.requestSync(); b:advance(25)
        message="A|3:101|"..assert(b.packets[#b.packets].message:match("^Q|3:101|(0%d+%.%d+)$"))
    end
    armed=true
    if site=="flush" then b:advance(60) else event(a,message,nil,nil,"Peer One") end
    b:advance(0.1)
    return outside,heard
end
local lateCases={{"E|3:101|MAGE,12799,Late Probe",3},{"E|3:101|MAGE,12799,Late Probe",4},{"Q|3:101|1.5",3},{"Q|3:101|1.5",4},
    {"flush",3},{"flush",9},
    {"X|3:101|12800,1,Late Probe",3},{"X|3:101|12800,1,Late Probe",4},
    {detailPackets("3:101","1.1","0|fraud|Late Probe|")[1],3},{detailPackets("3:101","1.1","0|fraud|Late Probe|")[1],4},
    {"ack",3},{"ack",4}}
for _, case in ipairs(lateCases) do
    local outside,heard=lateChange(case[1],case[2])
    check(outside==0 and heard==1,case[1]:sub(1,1).." read "..case[2]..": heard once, only on the next frame")
end

-- A failed zero-delay timer must not leave the pending flag set: the next change is still heard.
do
    local b=bus()
    local a=b:client("Timer Fault")
    b:advance(5)
    local heard=0
    a.p.Signals.on("guildChanged",function() heard=heard+1 end)
    a.timerThrows=true
    a.guild=202; a.g.context()
    a.timerThrows=false
    b:advance(0.1)
    local before=heard
    a.guild=303; a.g.context(); b:advance(0.1)
    check(heard==before+1,"after a failed timer the next change is still heard once")
end

check(H.forbiddenCalls==0,"the fake bus never invokes real native actions")
print(string.format("RESULT guild-blacklist-sync membership %d passed",T.count()))
