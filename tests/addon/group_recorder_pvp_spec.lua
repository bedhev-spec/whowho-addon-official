-- Group recorder, the match lane: one PvP group per battleground or arena, the player's own team, after the stay setting;
-- no player rows, instances or points. Simulated; no client proof.
local root=arg[1] or "."
local R=dofile(root.."/tests/addon/group_recorder_support.lua")(root)
local STAY=R.STAY
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local G1=R.guid(1)
local function team(from,to)
    local list={}
    for i=from or 1,to or 5 do list[#list+1]=R.member(i) end
    return list
end
-- A solo-queue battleground (or arena with a party roster): the world, then the roster.
local function enter(r,kind,name,id,list)
    r.w.home,r.w.instGroup,r.w.itype,r.w.iname,r.w.iid=false,true,kind,name,id
    if kind=="arena" then r.party(list) else r.raid(list) end
end
local function leave(r)
    r.w.home,r.w.instGroup,r.w.itype,r.w.iname,r.w.iid=false,false,"none","Eastern Kingdoms",0
    r.w.raid,r.w.members,r.w.units=false,0,{}
end
local function names(group)
    local out={}
    for i,m in ipairs(group.members) do out[i]=m.guid end
    return table.concat(out,",")
end

-- The stay setting (5, 10 or 15 min) decides when the team is written, in a battleground and in an arena.
for _,stay in ipairs({300,600,900}) do
    for _,kind in ipairs({"pvp","arena"}) do
        local r=R.boot({dwell=stay})
        local start=r.config.time
        enter(r,kind,kind=="pvp" and "Warsong Gulch" or "Nagrand Arena",kind=="pvp" and 489 or 559,team(1,kind=="pvp" and 5 or 2))
        r.fire(); r.run()
        r.advance(start+stay-1)
        check(#r.pvp()==0,kind.." "..stay.." s: one second short records nothing")
        r.advance(start+stay)
        local g=r.pvp()
        check(#g==1 and #g[1].members==(kind=="pvp" and 5 or 2) and g[1].startAt==start and g[1].endAt==start+stay and g[1].open==true,
            kind.." "..stay.." s: the team is recorded as one group from when it formed")
        check(g[1].kind==(kind=="pvp" and "battleground" or "arena") and g[1].place==(kind=="pvp" and "Warsong Gulch" or "Nagrand Arena"),
            kind.." "..stay.." s: the group has the match kind and its map as place")
    end
end

-- No player rows, no instances, no points; the PvE list is untouched; the base store's PvE-only calls are never made.
do
    local r=R.boot()
    local s=r.store()
    local calls={}
    for _,name in ipairs({"noteInstance","groupPlayed","markRaid","noteMember","beginGroup","groupMember"}) do
        local real=s[name]
        s[name]=function(...) calls[name]=(calls[name] or 0)+1; return real(...) end
    end
    local stubbed=0
    local realStub=s.pvp.noteMember
    s.pvp.noteMember=function(...) stubbed=stubbed+1; check(realStub(...)==false,"the PvP stub returns false"); return false end
    enter(r,"pvp","Warsong Gulch",489,team())
    r.settle()
    r.config.time=r.config.time+400 -- longer than the raid stay: a match must never be marked as a raid
    r.fire(); r.run()
    local g=r.pvp()[1]
    check(g and #g.members==5 and #g.played==0 and g.kind=="battleground","the match group has its members and no played line")
    check(next(calls)==nil and stubbed>=5,"the base store is never called for PvE rows, instances or raid marks; the PvP stub is")
    check(r.row(G1)==nil and #r.groups()==0 and s.batching==false,"no player row, no PvE group, and batching is back off")
    check(r.e.WhowhoGroupDB.regions[3].players==nil or next(r.e.WhowhoGroupDB.regions[3].players)==nil,"the saved players table is empty")
end

-- One group per match: joins and leaves never start another, even a whole new team.
do
    local r=R.boot()
    enter(r,"pvp","Warsong Gulch",489,team(1,3))
    r.settle()
    local id=r.pvp()[1].id
    r.raid({R.member(1),R.member(2),R.member(4)})
    r.settle()
    check(#r.pvp()==1 and r.pvp()[1].id==id and names(r.pvp()[1])==R.guid(1)..","..R.guid(2)..","..R.guid(3)..","..R.guid(4),"a leave and a join keep one group; the newcomer is added")
    r.raid({R.member(5),R.member(6)})
    r.settle()
    check(#r.pvp()==1 and r.pvp()[1].id==id and #r.pvp()[1].members==6 and r.pvp()[1].open==true,"a whole new roster is still the same group")
    local a=R.boot()
    enter(a,"arena","Nagrand Arena",559,team(1,2))
    a.settle()
    local aid=a.pvp()[1].id
    a.party({R.member(3),R.member(4)})
    a.settle()
    check(#a.pvp()==1 and a.pvp()[1].id==aid and #a.pvp()[1].members==4,"an arena party replaced in full is not a swap: one group")
end

-- A premade in a home party across the queue: the home group stays; solo queue has none; the match group is separate.
do
    local r=R.boot()
    r.party({R.member(1),R.member(2)})
    r.settle()
    local home=r.groups()[1].id
    r.w.home,r.w.instGroup,r.w.itype,r.w.iname,r.w.iid=true,true,"pvp","Warsong Gulch",489
    r.raid(team())
    r.settle()
    check(#r.pvp()==1 and r.pvp()[1].id~=home and #r.groups()==1 and r.groups()[1].id==home and r.groups()[1].open==true,"a premade: a match group beside the open home group")
    check(r.pvp()[1].id>home,"the two lists share one id counter")
end

-- A roster of 0 or 1 does not end a match; the team coming back continues the same group.
do
    local r=R.boot()
    enter(r,"pvp","Warsong Gulch",489,team())
    r.settle()
    local id=r.pvp()[1].id
    r.raid({})
    r.settle()
    check(r.pvp()[1].open==true and #r.pvp()==1,"a roster of just the player (1) does not end the match")
    r.w.members,r.w.units=0,{}
    r.settle()
    check(r.pvp()[1].open==true,"nor does a roster of 0")
    r.raid(team())
    r.settle()
    check(#r.pvp()==1 and r.pvp()[1].id==id and r.pvp()[1].open==true,"the team back is the same group")
    -- A newcomer already waiting keeps its first-seen time through such a read.
    local arrived=r.config.time
    r.raid(team(1,6))
    r.fire(); r.run()
    r.config.time=arrived+60
    r.raid({})
    r.fire(); r.run()
    r.raid(team(1,6))
    r.config.time=arrived+STAY+5
    r.fire(); r.run()
    check(#r.pvp()[1].members==6 and r.pvp()[1].members[6].guid==R.guid(6),"a one-player roster does not restart the stay of a waiting newcomer")
end

-- A loading screen that is not a reload or a login ends the match at its last write; the next match is a new group.
do
    local r=R.boot()
    local sig=r.countSignal()
    enter(r,"pvp","Warsong Gulch",489,team())
    r.settle()
    local written=r.pvp()[1].endAt
    local first=r.pvp()[1].id
    r.config.time=r.config.time+500
    r.s:event("PLAYER_ENTERING_WORLD",false,true)
    r.s:event("PLAYER_ENTERING_WORLD",true,false)
    r.s:event("PLAYER_ENTERING_WORLD")
    r.s:event("PLAYER_ENTERING_WORLD",r.s.secret,false)
    r.s:event("PLAYER_ENTERING_WORLD",false,nil)
    r.s:event("PLAYER_ENTERING_WORLD",nil,false)
    r.s:event("PLAYER_ENTERING_WORLD",false,r.s.secret)
    check(r.pvp()[1].open==true,"a reload, a login and missing or secret arguments end nothing")
    -- A Lua comparison of a secret with false cannot raise, so the guard is pinned by treating false itself as secret: nothing ends.
    local realSecret=r.e.issecretvalue
    r.e.issecretvalue=function(value) return value==false or realSecret(value) end
    r.s:event("PLAYER_ENTERING_WORLD",false,false)
    r.e.issecretvalue=realSecret
    check(r.pvp()[1].open==true,"arguments the client calls secret are never compared")
    local emitted=sig.emits
    r.s:event("PLAYER_ENTERING_WORLD",false,false)
    check(r.pvp()[1].open==nil and r.pvp()[1].endAt==written and sig.emits==emitted+1,"a loading screen ends it at its last write and tells the screens")
    r.w.iname,r.w.iid="Arathi Basin",461
    r.settle()
    local g=r.pvp()
    check(#g==2 and g[1].id>first and g[1].place=="Arathi Basin" and g[1].open==true and g[2].open==nil and g[2].place=="Warsong Gulch",
        "a second battleground is a second group")
    r.s:event("PLAYER_ENTERING_WORLD",false,false)
    check(#r.pvp()==2 and r.pvp()[1].open==nil,"and the same again with another match")
end

-- The same map twice: the loading screen resets everyone's stay, so nobody is written before it in the second match.
do
    local r=R.boot()
    enter(r,"pvp","Warsong Gulch",489,team())
    r.settle()
    local first=r.pvp()[1].id
    r.s:event("PLAYER_ENTERING_WORLD",false,false)
    local t0=r.config.time
    r.fire(); r.run()
    check(#r.pvp()==1 and r.pvp()[1].id==first and r.pvp()[1].open==nil,"fixture: the first match ended and the same team is back")
    r.advance(t0+STAY-1)
    check(#r.pvp()==1,"nobody is written before the stay of the second match")
    r.advance(t0+STAY)
    check(#r.pvp()==2 and r.pvp()[1].open==true and #r.pvp()[1].members==5,"after the stay it is a second group")
end

-- Two matches with no loading screen event between them (a missed or odd event): a new map is a new group, and the stay restarts.
do
    local r=R.boot()
    enter(r,"pvp","Warsong Gulch",489,team())
    r.settle()
    local written=r.pvp()[1].endAt
    r.config.time=written+300
    local t0=r.config.time
    r.w.iname,r.w.iid="Arathi Basin",461
    local sig=r.countSignal()
    r.fire(); r.run()
    check(#r.pvp()==1 and r.pvp()[1].open==nil and r.pvp()[1].endAt==written and sig.emits==1,"a map change closes the live group at its last write and tells the screens")
    r.advance(t0+STAY-1)
    check(#r.pvp()==1,"nobody keeps the first-seen time of the old match")
    r.advance(t0+STAY)
    local g=r.pvp()
    check(#g==2 and g[1].place=="Arathi Basin" and g[1].open==true and #g[1].members==5 and g[2].place=="Warsong Gulch" and g[2].open==nil,
        "the new map is a second group")
end

-- A read where the map name is unreadable changes nothing: same group, and a waiting newcomer keeps its first-seen time.
do
    local r=R.boot()
    enter(r,"pvp","Warsong Gulch",489,team())
    r.settle()
    local id=r.pvp()[1].id
    local t0=r.config.time
    r.raid(team(1,6))
    r.fire(); r.run()
    r.config.time=t0+60
    r.w.iname=nil
    local n=r.countReads()
    r.fire(); r.run()
    check(#r.pvp()==1 and r.pvp()[1].id==id and r.pvp()[1].open==true and #r.pvp()[1].members==5,"a read with no map name leaves the group as it is")
    check(n.reads>=1 and #r.groups()==0,"and writes no home group under the zone name")
    r.w.iname="Warsong Gulch"
    r.config.time=t0+STAY+5
    r.fire(); r.run()
    check(#r.pvp()==1 and r.pvp()[1].id==id and #r.pvp()[1].members==6 and r.pvp()[1].members[6].guid==R.guid(6),
        "the newcomer is written at its own stay in the same group")
end

-- An unreadable map name is read again by the timer alone: once it is readable the waiting newcomer is written, with no new event.
do
    local r=R.boot()
    enter(r,"pvp","Warsong Gulch",489,team())
    r.settle()
    local id=r.pvp()[1].id
    local t0=r.config.time
    r.raid(team(1,6))
    r.fire(); r.run()
    r.config.time=t0+STAY+10
    r.w.iname=nil
    r.fire(); r.run()
    check(#r.pvp()[1].members==5 and r.pending()>0,"fixture: the name is hidden, nothing is written and a retry waits")
    r.w.iname="Warsong Gulch"
    r.run()
    check(#r.pvp()==1 and r.pvp()[1].id==id and #r.pvp()[1].members==6 and r.pvp()[1].members[6].guid==R.guid(6),
        "the retry alone writes the newcomer into the same group")
end

-- Without a loading screen event, the first read whose type is no longer a match ends the group at its last write.
do
    local r=R.boot()
    enter(r,"pvp","Warsong Gulch",489,team())
    r.settle()
    local written=r.pvp()[1].endAt
    r.config.time=r.config.time+500
    leave(r)
    r.fire(); r.run()
    check(r.pvp()[1].open==nil and r.pvp()[1].endAt==written,"the first read outside ends the group at its last write, not now")
    r.fire(); r.run()
    check(#r.pvp()==1,"and nothing more happens")
end

-- A /reload or a login inside the match resumes the open group; known members need no new stay.
do
    local r=R.boot()
    enter(r,"pvp","Warsong Gulch",489,team())
    r.settle()
    local id=r.pvp()[1].id
    local saved=R.copy(r.e.WhowhoGroupDB)
    for _,args in ipairs({{false,true},{true,false}}) do
        local again=R.boot({group=R.copy(saved)})
        again.config.time=r.config.time+60
        enter(again,"pvp","Warsong Gulch",489,team())
        again.s:event("PLAYER_ENTERING_WORLD",args[1],args[2])
        again.settle()
        check(#again.pvp()==1 and again.pvp()[1].id==id and again.pvp()[1].open==true and #again.pvp()[1].members==5
            and again.pvp()[1].endAt>=r.config.time+60,"a "..(args[2] and "reload" or "login").." resumes the same group and refreshes its end")
        again.raid(team(1,6))
        again.fire(); again.run()
        check(#again.pvp()==1 and again.pvp()[1].id==id and again.pvp()[1].open==true,"a later roster event keeps the resumed group: same id, still open")
    end
end

-- A saved open match group is resumed only on the same map and kind; otherwise it ends where it was last written and a new one starts.
do
    local r=R.boot()
    enter(r,"pvp","Warsong Gulch",489,team())
    r.settle()
    local id,written=r.pvp()[1].id,r.pvp()[1].endAt
    local saved=R.copy(r.e.WhowhoGroupDB)
    local cases={
        {label="another map",place="Arathi Basin",kind="pvp",edit=function() end,newPlace="Arathi Basin",newKind="battleground"},
        {label="another kind",place="Warsong Gulch",kind="pvp",edit=function(db) db.regions[3].pvpGroups[1].kind="arena" end,newPlace="Warsong Gulch",newKind="battleground"},
    }
    for _,case in ipairs(cases) do
        local db=R.copy(saved)
        case.edit(db)
        local again=R.boot({group=db})
        again.config.time=written+60
        enter(again,case.kind,case.place,489,team())
        again.s:event("PLAYER_ENTERING_WORLD",false,true)
        local sig=again.countSignal()
        again.fire(); again.run()
        check(again.pvp()[1].open==nil and again.pvp()[1].endAt==written and sig.emits==1,case.label..": the first read already closes the old group and tells the screens")
        again.settle()
        local g=again.pvp()
        check(#g==2 and g[2].id==id and g[2].open==nil and g[2].endAt==written and #g[2].members==5,case.label..": the old group ends where it was last written and takes no new write")
        check(g[1].id>id and g[1].open==true and g[1].place==case.newPlace and g[1].kind==case.newKind and #g[1].members==5,case.label..": a new group records the team")
    end
    local same=R.boot({group=R.copy(saved)})
    same.config.time=written+60
    enter(same,"pvp","Warsong Gulch",489,team())
    same.s:event("PLAYER_ENTERING_WORLD",false,true)
    same.settle()
    check(#same.pvp()==1 and same.pvp()[1].id==id and same.pvp()[1].open==true,"the same map and kind resumes it")
end

-- Each lane needs its own list: a bad PvE list never stops a match, and a bad PvP list never stops the home group.
do
    local bad={version=1,regions={[3]={players={},groups="junk"}}}
    local r=R.boot({group=R.copy(bad)})
    r.party({R.member(1),R.member(2)})
    r.settle()
    check(#r.pvp()==0 and r.e.WhowhoGroupDB.regions[3].groups=="junk" and r.row(G1)==nil,"fixture: a bad PvE list records no home group and is left as it is")
    enter(r,"pvp","Warsong Gulch",489,team())
    r.settle()
    check(#r.pvp()==1 and #r.pvp()[1].members==5 and r.e.WhowhoGroupDB.regions[3].groups=="junk","a bad PvE list does not stop a match")
    r.config.time=r.config.time+30
    r.s:event("PLAYER_LEAVING_WORLD")
    check(r.pvp()[1].endAt==r.config.time,"and leaving the world still stamps it")
    local stamped=r.pvp()[1].endAt
    r.config.time=r.config.time+400
    leave(r)
    r.fire(); r.run()
    check(r.pvp()[1].open==nil and r.pvp()[1].endAt==stamped and r.e.WhowhoGroupDB.regions[3].groups=="junk","a corrupt PvE list does not keep a finished match open")
    local worse=R.boot({group={version=1,regions={[3]={players={},groups={},pvpGroups="junk"}}}})
    worse.party({R.member(1),R.member(2)})
    worse.settle()
    check(#worse.groups()==1 and #worse.groups()[1].members==2 and worse.row(G1)~=nil,"a bad PvP list does not stop the home group")
    enter(worse,"pvp","Warsong Gulch",489,team())
    local n=worse.countReads()
    worse.settle()
    check(n.reads==0 and worse.e.WhowhoGroupDB.regions[3].pvpGroups=="junk" and worse.groups()[1].open==true,"a match with a bad PvP list reads nothing, leaves it as it is and keeps the home group")
    worse.s:event("PLAYER_LEAVING_WORLD")
    worse.s:event("PLAYER_ENTERING_WORLD",false,false)
    check(worse.e.WhowhoGroupDB.regions[3].pvpGroups=="junk","leaving and loading screens leave it as it is")
end

-- A match group left open by an earlier login is closed by the first read outside a match, at its last write.
do
    local r=R.boot()
    enter(r,"pvp","Warsong Gulch",489,team())
    r.settle()
    local written=r.pvp()[1].endAt
    local again=R.boot({group=R.copy(r.e.WhowhoGroupDB)})
    again.config.time=written+900
    leave(again)
    again.fire(); again.run()
    check(again.pvp()[1].open==nil and again.pvp()[1].endAt==written,"a saved open match group ends at its last write once the player is outside")
end

-- A home group left right after a match, with no read between: the leave uses the home group's own state.
do
    local r=R.boot()
    r.party({R.member(1),R.member(2)})
    r.settle()
    local home=r.groups()[1].id
    r.w.home,r.w.instGroup,r.w.itype,r.w.iname,r.w.iid=true,true,"pvp","Warsong Gulch",489
    r.raid(team())
    r.settle()
    r.w.home,r.w.instGroup,r.w.itype,r.w.iname,r.w.iid=true,false,"none","Eastern Kingdoms",0
    r.party({R.member(1),R.member(2)})
    r.s:event("GROUP_LEFT",r.e.LE_PARTY_CATEGORY_HOME)
    check(r.groups()[1].id==home and r.groups()[1].open==nil,"the home group ends on its own leave event")
    check(r.pvp()[1].open==true,"and the match group is left to its own end")
end

-- A pending newcomer of the home group does not outlive a match with nothing left to read: its first-seen time is forgotten.
do
    local r=R.boot()
    r.party({R.member(1),R.member(2)})
    r.fire(); r.run()
    r.config.time=r.config.time+60
    enter(r,"pvp","Warsong Gulch",489,team(3,5))
    r.settle()
    leave(r)
    r.s:event("PLAYER_ENTERING_WORLD",false,false)
    check(r.pvp()[1].open==nil and #r.groups()==0,"fixture: the match ended and nothing is open")
    r.config.time=r.config.time+3000
    r.w.home,r.w.instGroup=true,false
    r.party({R.member(1),R.member(2)})
    r.fire(); r.run()
    check(#r.groups()==0 and r.row(G1)==nil,"the same players much later wait for a whole new stay")
end

-- A PvP Clear while the match runs: the next read starts a new group with the team that is still there.
do
    local r=R.boot()
    enter(r,"pvp","Warsong Gulch",489,team())
    r.settle()
    local id=r.pvp()[1].id
    check(r.store().pvp.clear(3)==true and #r.pvp()==0,"fixture: the match group was cleared")
    r.config.time=r.config.time+30
    r.fire(); r.run()
    local g=r.pvp()
    check(#g==1 and g[1].id>id and #g[1].members==5 and g[1].open==true,"the next read starts a new group with the team")
end

-- GROUP_LEFT inside a match ends nothing, home category or not.
do
    local r=R.boot()
    enter(r,"pvp","Warsong Gulch",489,team())
    r.settle()
    for _,category in ipairs({1,2}) do
        r.s:event("GROUP_LEFT",category)
        r.run()
    end
    check(r.pvp()[1].open==true and #r.pvp()==1,"a group left event in a match does not end it")
end

-- Combat: a read waits for combat end, then records.
do
    local r=R.boot()
    local n=r.countReads()
    enter(r,"pvp","Warsong Gulch",489,team())
    r.fire(); r.run()
    r.w.combat=true
    r.config.time=r.config.time+STAY
    local reads=n.reads
    r.run()
    check(n.reads==reads and #r.pvp()==0,"nothing is read or written in combat")
    r.w.combat=false
    r.s:event("PLAYER_REGEN_ENABLED")
    check(#r.pvp()==1 and #r.pvp()[1].members==5,"combat end reads again and records")
end

-- Hidden identities write nothing; readable ones beside them are written.
do
    local r=R.boot()
    local sig=r.countSignal()
    enter(r,"pvp","Warsong Gulch",489,{R.member(1,{secretIdentity=true}),R.member(2,{secretName=true})})
    r.settle()
    check(#r.pvp()==0 and sig.emits==0,"a team whose identities are secret writes nothing")
    enter(r,"pvp","Warsong Gulch",489,{R.member(1),R.member(2,{secretIdentity=true}),R.member(3,{secretName=true})})
    r.settle()
    check(#r.pvp()==1 and names(r.pvp()[1])==G1,"a readable member is written, the hidden ones are not")
end

-- An unreadable instance type reads nothing.
do
    local r=R.boot()
    local n=r.countReads()
    enter(r,"pvp","Warsong Gulch",489,team())
    r.e.GetInstanceInfo=function() return nil end
    r.settle()
    check(n.reads==0 and #r.pvp()==0 and #r.groups()==0,"an unreadable type reads and writes nothing")
end

-- Changing the stay re-arms the wait: a shorter one records a team that has been there long enough.
do
    local r=R.boot({dwell=600})
    local start=r.config.time
    enter(r,"pvp","Warsong Gulch",489,team())
    r.fire(); r.run()
    r.advance(start+STAY+30)
    check(#r.pvp()==0,"fixture: 600 s is not over")
    check(r.p.manual.groupRecorder.setDwell(STAY)==true,"the stay is changed to 5 min")
    r.run()
    check(#r.pvp()==1 and #r.pvp()[1].members==5,"the shorter stay records the team that is already there")
end

print(string.format("RESULT group-recorder-pvp %d passed 0 failed",count))
