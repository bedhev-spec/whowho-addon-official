-- Group recorder: roles, instance points, late joiners, combat, debounce, retries, reload, signal. Simulated; no client proof.
local root=arg[1] or "."
local R=dofile(root.."/tests/addon/group_recorder_support.lua")(root)
local STAY=R.STAY
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local G1,G2,G3=R.guid(1),R.guid(2),R.guid(3)
local function size(list) local n=0; for _ in pairs(list or {}) do n=n+1 end; return n end

-- Role: recorded, NONE and a hidden role ignored, a known role never erased, a different one replaces it.
do
    local r=R.boot()
    r.party({R.member(1,{role="TANK"}),R.member(2,{role="NONE"}),R.member(3,{role="SECRET"})})
    r.settle()
    check(r.row(G1) and r.row(G1).role=="TANK","a TANK role is recorded")
    check(r.row(G2) and r.row(G2).role==nil,"NONE stores nothing")
    check(r.row(G3) and r.row(G3).role==nil,"a hidden role stores nothing and the member is still recorded")
    r.w.units.party1.role="NONE"; r.settle()
    check(r.row(G1).role=="TANK","a later NONE does not erase a known role")
    r.w.units.party1.role="SECRET"; r.settle()
    check(r.row(G1).role=="TANK","a later hidden role does not erase it either")
    r.w.units.party1.role="HEALER"; r.settle()
    check(r.row(G1).role=="HEALER","a different assigned role replaces it")
    check(r.row(G1).class=="MAGE" and r.row(G1).level==60 and r.row(G1).faction=="Alliance","class, level and faction are recorded")
end

-- Join outside, then enter a dungeon: played and run points for the visible member only.
do
    local r=R.boot()
    r.party({R.member(1),R.member(2)})
    r.settle()
    local g=r.groups()[1]
    check(#r.groups()==1 and g.kind=="party" and g.place=="Westfall" and g.open==true and #g.members==2,"a party forms a group in the zone it formed")
    check(r.row(G1).groupedIn.place=="Westfall" and r.row(G1).days==1 and r.row(G1).playedIn==nil and (r.row(G1).runs or 0)==0,
        "outside: the day point and the place, no run")
    r.dungeon("Deadmines",36)
    r.w.units.party1.visible=true; r.w.units.party2.visible=false
    r.config.time=r.config.time+60
    r.settle()
    check(r.row(G1).playedIn[1].id==36 and r.row(G1).playedIn[1].name=="Deadmines" and r.row(G1).runs==1,"a visible member gets played and the run point")
    check(r.row(G2).playedIn==nil and (r.row(G2).runs or 0)==0,"a member outside the dungeon gets neither")
    g=r.groups()[1]
    check(#g.played==1 and g.played[1].id==36 and g.played[1].name=="Deadmines","the group played the dungeon")
    check(r.row(G1).days==1 and r.row(G1).groupedIn.place=="Westfall","no second day point, groupedIn stays where the group formed")
    r.w.units.party2.visible=true
    r.settle()
    check(r.row(G2).playedIn[1].id==36 and r.row(G2).runs==1,"the member who then enters is credited")
    check(r.row(G1).runs==1 and #r.groups()[1].played==1,"a repeated read adds no point and no second line")
end

-- A member who joins inside a dungeon records where; one who leaves early stays.
do
    local r=R.boot()
    r.party({R.member(1)})
    r.settle()
    r.dungeon("Deadmines",36)
    r.party({R.member(1),R.member(2),R.member(3)})
    r.settle()
    local g=r.groups()[1]
    local joined={}
    for _,m in ipairs(g.members) do joined[m.guid]=m.joinedIn or false end
    check(#g.members==3 and joined[G1]==false and joined[G2]=="Deadmines" and joined[G3]=="Deadmines","late joiners carry joinedIn, the first member does not")
    check(r.row(G2).groupedIn.place=="Deadmines","a late joiner's place is the dungeon")
    r.party({R.member(1),R.member(3)})
    r.settle()
    g=r.groups()[1]
    check(#g.members==3 and r.row(G2)~=nil and r.row(G2).days==1,"a member who left early stays in the group and keeps the row")
    check(#r.groups()==1,"the same group goes on")
end

-- Combat: no read; combat end reads.
do
    local r=R.boot()
    local n=r.countReads()
    r.party({R.member(1),R.member(2)})
    r.w.combat=true
    r.settle()
    check(n.reads==0 and #r.groups()==0 and r.row(G1)==nil,"in combat nothing is read or written")
    r.w.combat=false
    r.s:event("PLAYER_REGEN_ENABLED")
    check(n.reads==2 and #r.groups()==0 and r.pending()==1,"combat end reads the roster; the members have not stayed long enough yet")
    r.config.time=r.config.time+STAY
    r.run()
    check(n.reads==4 and #r.groups()==1 and r.row(G1)~=nil,"the dwell timer then records them")
end

-- Debounce: many roster events give one read; a newer event retires the older retry.
do
    local r=R.boot()
    local n=r.countReads()
    r.party({R.member(1),R.member(2)})
    for _=1,6 do r.fire() end
    check(r.pending()==6,"each event arms a timer")
    r.run()
    check(n.reads==2 and #r.groups()==0 and r.pending()==1,"six events read the two members once, and arm one dwell timer")
end
do
    local r=R.boot()
    r.party({R.member(1,{name="Unknown"})})
    r.settle()
    check(r.pending()==1 and #r.groups()==0,"an unloaded name arms a retry and writes nothing")
    local n=r.countReads()
    r.fire()
    r.run()
    check(n.reads==1,"the newer event reads once and the older retry is inert, got "..n.reads)
    check(r.pending()==1,"the newer read arms its own retry")
end

-- Late names: retried three times, dropped after that; a name event reads again.
do
    local r=R.boot()
    r.party({R.member(1,{name="Unknown"})})
    r.settle()
    r.run(); r.run()
    check(r.pending()==1,"third retry armed")
    r.run()
    check(r.pending()==0 and r.row(G1)==nil,"three retries, then no more")
    local n=r.countReads()
    for _,unit in ipairs({"target","mouseover","nameplate3","player","partypet1"}) do r.s:event("UNIT_NAME_UPDATE",unit) end
    check(n.reads==0,"no read waits for names: name events do nothing")
    r.fire(); r.run()
    check(r.pending()==1,"a new roster event waits for names again")
    r.w.units.party1.name=R.member(1).name
    n.reads=0
    for _,unit in ipairs({"target","partypet1"}) do r.s:event("UNIT_NAME_UPDATE",unit) end
    check(n.reads==0 and r.row(G1)==nil,"unrelated units read nothing while a read waits")
    r.s:event("UNIT_NAME_UPDATE","party1")
    check(r.row(G1)==nil and #r.groups()==0,"the member's late name is read without a roster event and starts the stay count")
    r.config.time=r.config.time+STAY
    r.run()
    check(r.row(G1)~=nil and #r.groups()==1,"the timers then record the member")
    r.run()
    check(r.row(G1).days==1,"the armed retry adds nothing")
end

-- Self, one-part names and hidden values are skipped without error.
do
    local r=R.boot()
    r.raid({R.member(1),R.member(2,{name="Ruth"}),R.member(3,{secretName=true}),R.member(4,{secretIdentity=true})})
    r.settle()
    check(r.row(R.SELF)==nil,"the player's own character is never recorded")
    check(r.row(G1)~=nil and r.groups()[1].kind=="raid","a raid member is recorded in a raid group")
    check(r.row(G2)==nil and r.row(G3)==nil and r.row(R.guid(4))==nil,"a one-part name, a hidden name and a hidden identity are not recorded")
    check(#r.groups()[1].members==1,"the group lists the one readable member")
    check(r.pending()==1,"the unreadable ones are retried")
end
do
    local r=R.boot()
    r.party({R.member(1),R.member(2)})
    r.dungeon(r.s.secret,36)
    r.settle()
    check(r.row(G1)~=nil and r.groups()[1].place=="Westfall" and r.row(G1).playedIn==nil,"a hidden instance name falls back to the zone and credits no run")
    r.w.itype=r.s.secret; r.w.iname="Deadmines"
    r.config.time=r.config.time+10
    local n=r.countReads()
    r.settle()
    check(n.reads==0,"a hidden instance type reads nothing")
    r.w.itype="party"; r.w.iid=r.s.secret
    r.settle()
    check(r.row(G1).playedIn==nil and r.groups()[1].place=="Westfall","a hidden instance id records the group but no run")
    r.w.iid=36
    r.settle()
    check(r.row(G1).playedIn[1].id==36 and r.row(G1).runs==1,"readable again: the run is credited")
end

-- GROUP_LEFT ends the group; an empty roster does too; an instance group leaving does not.
do
    local r=R.boot()
    local sig=r.countSignal()
    r.party({R.member(1),R.member(2)})
    r.settle()
    r.config.time=r.config.time+30
    r.s:event("GROUP_LEFT",2)
    check(r.groups()[1].open==true and r.groups()[1].endAt==1000,"leaving an instance group keeps the home group open")
    r.party({})
    r.s:event("GROUP_LEFT",1)
    check(r.groups()[1].open==nil and r.groups()[1].endAt==1030,"GROUP_LEFT ends the group at the time it left")
    check(sig.emits==2,"the group start and the end each emit once, got "..sig.emits)
    r.run()
    check(#r.groups()==1,"the later read adds nothing")
    r.party({R.member(3)})
    r.settle()
    check(#r.groups()==2 and r.groups()[1].open==true and #r.groups()[1].members==1,"the next group is a new one")
    r.party({})
    r.settle()
    check(r.groups()[1].open==nil,"an empty roster ends the group")
    check(r.pending()==0,"a solo player with nothing open arms no timer")
    r.fire()
    check(r.pending()==0,"and neither does a roster event")
end

-- A group cleared from the store while it is open is started again.
do
    local r=R.boot()
    r.party({R.member(1)})
    r.settle()
    r.store().clear(3)
    check(#r.groups()==0,"fixture: the groups were cleared")
    r.config.time=r.config.time+10
    r.settle()
    check(#r.groups()==1 and #r.groups()[1].members==1 and r.groups()[1].open==true,"the member is written into a fresh group")
end

-- Signal: once per writing batch, not for a batch that changes nothing shown.
do
    local r=R.boot()
    local sig=r.countSignal()
    r.party({R.member(1),R.member(2)})
    r.settle()
    check(sig.emits==1,"the first batch emits once, got "..sig.emits)
    r.config.time=r.config.time+5
    r.settle()
    check(sig.emits==1,"a batch that changes nothing emits nothing, got "..sig.emits)
    r.party({R.member(1),R.member(2),R.member(3)})
    r.settle()
    check(sig.emits==2,"a new member emits once")
    r.dungeon("Deadmines",36)
    r.settle()
    check(sig.emits==3,"entering a dungeon emits once")
    r.config.time=r.config.time+5
    r.settle()
    check(sig.emits==3,"the same dungeon again emits nothing")
    r.config.time=r.config.time+86400; r.w.day="2026-12-06"
    r.settle()
    check(sig.emits==4 and r.row(G1).days==2,"a new day's point emits once")
    r.w.day="2026-12-05"
    r.settle()
    check(sig.emits==4 and r.row(G1).days==2,"a clock set back earns no point and emits nothing")
    r.w.day="2026-12-06"
    r.settle()
    check(r.row(G1).days==2,"the same day again earns none")
    r.config.time=r.config.time+86400; r.w.day="2026-12-07"
    r.settle()
    check(r.row(G1).days==3,"the next day after the set-back earns its point")
end

-- Trim runs once per writing batch, after the writes.
do
    local r=R.boot()
    r.config.time=100*86400
    local s=r.store()
    s.noteMember(3,{guid="Player-1-0000099",name="Old Stranger"},1,"2026-01-01")
    check(s.player(3,"Player-1-0000099")~=nil,"fixture: the old row is there")
    local trims,during=0,{}
    local trim=s.trim
    s.trim=function(...) trims=trims+1; return trim(...) end
    local note=s.noteMember
    s.noteMember=function(...) during[#during+1]=s.batching; return note(...) end
    r.party({R.member(1),R.member(2),R.member(3)})
    r.fire(); r.run()
    trims=0
    r.config.time=r.config.time+STAY
    r.run()
    check(trims==1 and #during==3 and during[1]==true and during[2]==true and during[3]==true,"three members, one trim, writes held back")
    check(s.batching==false and s.player(3,"Player-1-0000099")==nil,"the trim ran after the batch and dropped the old row")
end

-- Reload inside a group: the open group goes on, no second day point.
do
    local first=R.boot()
    first.party({R.member(1),R.member(2)})
    first.settle()
    local saved=R.copy(first.e.WhowhoGroupDB)
    local id=first.groups()[1].id
    local second=R.boot({group=R.copy(saved)})
    second.party({R.member(1),R.member(2)})
    second.config.time=second.config.time+20
    second.s:event("PLAYER_ENTERING_WORLD",false,true)
    second.run()
    check(#second.groups()==1 and second.groups()[1].id==id and second.groups()[1].open==true,"the open group goes on after a reload")
    check(second.row(G1).days==1 and second.row(G2).days==1,"no second day point")
    check(#second.groups()[1].members==2,"no duplicate members")
    local third=R.boot({group=R.copy(saved)})
    third.party({R.member(4),R.member(5)})
    third.s:event("PLAYER_ENTERING_WORLD",false,true)
    third.run()
    check(#third.groups()==1 and third.groups()[1].open==true,"strangers after a reload wait the stay: the old group stays open meanwhile")
    third.config.time=third.config.time+STAY
    third.run()
    check(#third.groups()==2 and third.groups()[1].open==true and third.groups()[2].open==nil,"another group after a reload closes the old one and starts a new one")
    local fourth=R.boot({group=R.copy(saved)})
    fourth.s:event("PLAYER_ENTERING_WORLD",false,true)
    check(fourth.pending()==1,"the open group of the last login still arms a read to close it")
    fourth.run()
    check(fourth.groups()[1].open==nil,"a login alone closes the old group")
end

-- An open group from an earlier login: resumed only within an hour of its last write; older ones close at their own end.
do
    local first=R.boot()
    first.party({R.member(1),R.member(2)})
    first.settle()
    local saved=R.copy(first.e.WhowhoGroupDB)
    local old=first.groups()[1]
    local function login(seconds,list,day)
        local r=R.boot({group=R.copy(saved)})
        r.config.time=old.endAt+seconds
        r.w.day=day or "2026-12-05"
        if list then r.party(list) end
        r.s:event("PLAYER_ENTERING_WORLD",false,true)
        r.run()
        -- Members the old group does not hold are written after the stay.
        if list and seconds>3600 then r.config.time=r.config.time+STAY; r.run() end
        return r
    end
    local days3=3*86400
    local r=login(days3,nil,"2026-12-08")
    check(#r.groups()==1 and r.groups()[1].open==nil and r.groups()[1].endAt==old.endAt,"a login days later alone closes the old group at its own end")
    r.party({R.member(3)})
    r.settle()
    check(#r.groups()==2 and r.groups()[1].open==true and r.groups()[1].endAt==old.endAt+days3+STAY,"and a later party is a new group, written once it has stayed")
    r=login(days3,{R.member(1)},"2026-12-08")
    check(#r.groups()==2 and r.groups()[1].id~=old.id and r.groups()[1].open==true and #r.groups()[1].members==1,"a subset party days later is a new group")
    check(r.groups()[2].id==old.id and r.groups()[2].open==nil and r.groups()[2].endAt==old.endAt,"the old group stays closed at its own end")
    r=login(days3,{R.member(1),R.member(2)},"2026-12-08")
    check(#r.groups()==2 and r.groups()[1].id~=old.id and r.groups()[2].endAt==old.endAt,"the same members days later are a new group too")
    r=login(3600,{R.member(1)})
    check(#r.groups()==1 and r.groups()[1].id==old.id and r.groups()[1].open==true,"a subset party within the hour resumes the group")
    r=login(3601,{R.member(1)})
    check(#r.groups()==2 and r.groups()[1].id~=old.id and r.groups()[2].endAt==old.endAt,"one second past the hour starts a new group")
    r=login(-500,{R.member(1),R.member(2)})
    check(#r.groups()==1 and r.groups()[1].id==old.id and r.groups()[1].open==true,"a clock set back resumes the group")
    r=login(3601,nil)
    check(r.groups()[1].open==nil and r.groups()[1].endAt==old.endAt,"closing past the hour keeps the old end")
    r=login(3600,nil)
    check(r.groups()[1].open==nil and r.groups()[1].endAt==old.endAt+3600,"closing within the hour ends it now")

    -- An open group stamped far in the future is not resumed by a subset party.
    local future=R.copy(saved)
    future.regions[3].groups[1].endAt=old.endAt+10*86400
    local fr=R.boot({group=future})
    fr.config.time=old.endAt+20
    fr.party({R.member(1)})
    fr.s:event("PLAYER_ENTERING_WORLD",false,true)
    fr.run()
    fr.config.time=fr.config.time+STAY; fr.run()
    check(#fr.groups()==2 and fr.groups()[1].id~=old.id and fr.groups()[1].open==true,"a group written in the future is not resumed")
end

-- A raid or party whose members are all readable arms no retry and waits for no name.
do
    local r=R.boot()
    r.raid({R.member(1),R.member(2)})
    r.settle()
    check(#r.groups()==1 and #r.groups()[1].members==2,"fixture: the raid is recorded")
    check(r.pending()==0,"the player's own slot arms no retry")
    local n=r.countReads()
    for _,unit in ipairs({"raid1","raid2","party1"}) do r.s:event("UNIT_NAME_UPDATE",unit) end
    check(n.reads==0,"a name event reads nothing while no read waits for names, got "..n.reads)
    r.w.units.raid2.name="Unknown"
    r.fire(); r.run()
    check(r.pending()==1,"fixture: an unloaded name waits again")
    r.w.units.raid2.name=R.member(2).name
    r.s:event("UNIT_NAME_UPDATE","raid2")
    check(n.reads>0,"and then a name event reads")
end
do
    local r=R.boot()
    r.party({R.member(1),R.member(2)})
    r.w.members=3
    r.settle()
    check(#r.groups()[1].members==2 and r.pending()==0,"an absent slot arms no retry")
    local other=R.boot()
    other.party({R.member(1),R.member(2)})
    other.e.UnitIsPlayer=function(unit) return unit~="party2" end
    other.settle()
    check(#other.groups()[1].members==1 and other.pending()==0,"a non-player slot arms no retry")
end

-- A live session idle past the resume window, then the party ends: it ends now, not at its last write.
for _, how in ipairs({"left","empty"}) do
    local r=R.boot()
    r.party({R.member(1),R.member(2)})
    r.settle()
    local at=r.config.time+7200
    r.config.time=at
    r.party({})
    if how=="left" then r.s:event("GROUP_LEFT",1) else r.settle() end
    check(r.groups()[1].open==nil and r.groups()[1].endAt==at,"an idle live session ends now ("..how..")")
end

-- A raid of the player alone ends the group.
do
    local r=R.boot()
    r.party({R.member(1)})
    r.settle()
    check(r.groups()[1].open==true,"fixture: the group is open")
    r.config.time=r.config.time+30
    r.raid({})
    r.settle()
    check(r.groups()[1].open==nil and r.groups()[1].endAt==1030 and r.pending()==0,"a raid with only the player ends the group")
end

-- No readable place: nothing is written and the read is retried.
do
    local r=R.boot()
    r.w.zone=nil
    r.party({R.member(1)})
    r.settle()
    check(#r.groups()==0 and r.row(G1)==nil and r.pending()==1,"no zone name: nothing written, a retry armed")
    r.w.zone="Westfall"
    r.run()
    r.config.time=r.config.time+STAY
    r.run()
    check(#r.groups()==1 and r.groups()[1].place=="Westfall" and r.row(G1)~=nil,"the retry reads the party, which is recorded after the stay")
end

-- Only the three assigned roles count.
do
    local r=R.boot()
    r.party({R.member(1,{role="TANK"}),R.member(2,{role="NONE"}),R.member(3,{role="GARBAGE"}),R.member(4,{role="SECRET"})})
    local reader=r.p.manual.unitReader
    check(reader.role("party1")=="TANK" and reader.role("party2")==nil and reader.role("party3")==nil and reader.role("party4")==nil,
        "a role is returned only when it is TANK, HEALER or DAMAGER")
    r.w.units.party2.role="HEALER"; r.w.units.party3.role="DAMAGER"
    check(reader.role("party2")=="HEALER" and reader.role("party3")=="DAMAGER","HEALER and DAMAGER too")
end

-- A hidden or missing visibility credits no run.
do
    local r=R.boot()
    r.party({R.member(1),R.member(2)})
    r.dungeon("Deadmines",36)
    r.e.UnitIsVisible=function(unit) if unit=="party1" then return r.s.secret end end
    r.settle()
    check(r.row(G1)~=nil and r.row(G1).playedIn==nil and (r.row(G1).runs or 0)==0 and r.row(G2).playedIn==nil and (r.row(G2).runs or 0)==0,
        "a hidden or missing visibility credits no run")
    check(#r.groups()[1].played==0,"and the group played nothing")
    r.e.UnitIsVisible=function() return true end
    r.config.time=r.config.time+10
    r.settle()
    check(r.row(G1).playedIn[1].id==36 and r.row(G1).runs==1 and #r.groups()[1].played==1,"visible again: the run is credited")
end

-- A write that throws reaches the caller; the batch is still closed and trimmed.
do
    local r=R.boot()
    local s=r.store()
    local note,trim,trims=s.noteMember,s.trim,0
    s.trim=function(...) trims=trims+1; return trim(...) end
    s.noteMember=function() error("boom",0) end
    r.party({R.member(1)})
    r.fire(); r.run()
    trims=0
    r.config.time=r.config.time+STAY
    local ok,err=pcall(r.run)
    check(not ok and err=="boom","a throw in a write reaches the caller")
    check(s.batching==false and trims==1,"the batch is closed and trimmed after the throw")
    s.noteMember=note
    r.settle()
    check(#r.groups()==1 and r.row(G1)~=nil and #r.groups()[1].members==1,"the next read records the party")
end

-- It never calls into BlacklistParty.
do
    local r=R.boot()
    local touched=0
    r.p.BlacklistParty=setmetatable({},{__index=function() touched=touched+1 end,__newindex=function() touched=touched+1 end})
    r.party({R.member(1),R.member(2)})
    r.settle()
    r.dungeon("Deadmines",36)
    r.settle()
    r.s:event("GROUP_LEFT",1)
    check(touched==0 and r.row(G1)~=nil,"a whole session never touches BlacklistParty")
end

-- Leaving the world stamps the open group: a quiet group still resumes after /reload; a logout keeps its real last time.
do
    local first=R.boot()
    first.party({R.member(1),R.member(2)})
    first.settle()
    local id,at=first.groups()[1].id,first.config.time+7200
    first.config.time=at
    first.s:event("PLAYER_LEAVING_WORLD")
    check(first.groups()[1].endAt==at and first.groups()[1].open==true,"leaving the world stamps the open group now and keeps it open")
    first.config.time=at-500
    first.s:event("PLAYER_LEAVING_WORLD")
    check(first.groups()[1].endAt==at,"a clock set back never moves the end time back")
    local saved=R.copy(first.e.WhowhoGroupDB)

    local second=R.boot({group=R.copy(saved)})
    second.party({R.member(1),R.member(2)})
    second.config.time=at+20
    second.s:event("PLAYER_ENTERING_WORLD",false,true)
    second.run()
    check(#second.groups()==1 and second.groups()[1].id==id and second.groups()[1].open==true,"a group quiet for 2 h is resumed after the reload")
    check(second.row(G1).days==1 and second.row(G2).days==1 and #second.groups()[1].members==2,"no second day point and no duplicate member")

    local third=R.boot({group=R.copy(saved)})
    third.config.time=at+3*86400
    third.w.day="2026-12-08"
    third.s:event("PLAYER_ENTERING_WORLD",false,true)
    third.run()
    check(#third.groups()==1 and third.groups()[1].open==nil and third.groups()[1].endAt==at,"a logout while grouped, a login days later alone: closed at the leaving time")
end

-- Nothing to stamp: no session, a session the store closed, no store.
do
    local r=R.boot()
    r.s:event("PLAYER_LEAVING_WORLD")
    check(#r.groups()==0 and next(r.e.WhowhoGroupDB.regions)==nil,"no session: nothing is written")
    r.party({R.member(1),R.member(2)})
    r.settle()
    local saved=R.copy(r.e.WhowhoGroupDB)
    local reloaded=R.boot({group=R.copy(saved)})
    reloaded.config.time=reloaded.config.time+7200
    reloaded.s:event("PLAYER_LEAVING_WORLD")
    check(reloaded.groups()[1].endAt==saved.regions[3].groups[1].endAt,"a group saved by an earlier login, not yet read again, is not stamped")
    r.store().endGroup(3,r.groups()[1].id,r.config.time)
    r.config.time=r.config.time+7200
    r.s:event("PLAYER_LEAVING_WORLD")
    check(r.groups()[1].open==nil and r.groups()[1].endAt==1000,"a group the store closed is not stamped")
    r.fire(); r.run()
    check(r.groups()[1].open==true and #r.groups()==2,"the next read opens a new group")
end

-- A timer run that throws backs off like an event does: from the second failure later runs are skipped for a while.
do
    local r=R.boot()
    local clock=100
    r.e.GetTime=function() return clock end
    local s=r.store()
    local note,calls=s.noteMember,0
    r.party({R.member(1)})
    r.fire(); r.run()
    r.config.time=r.config.time+STAY
    s.noteMember=function() calls=calls+1; error("boom",0) end
    local errors=0
    for _=1,4 do
        r.fire()
        if not pcall(r.run) then errors=errors+1 end
    end
    check(calls==2 and errors==2,"after the second failure the next timer runs are skipped")
    clock=clock+1
    r.fire()
    local ok=pcall(r.run)
    check(calls==3 and not ok,"once the wait is over the timer run goes again")
    s.noteMember=note
    clock=clock+100
    r.settle()
    check(r.row(G1)~=nil and #r.groups()==1,"and records the party when the write works")
end

-- No address book open: the store would keep every row, so nothing is armed or written until it opens.
do
    local r=R.boot()
    local book=r.p.manual.store
    check(book~=nil,"fixture: the address book is open")
    r.p.manual.store=nil
    r.party({R.member(1),R.member(2)})
    r.fire()
    check(r.pending()==0,"no timer without the address book")
    r.s:event("PLAYER_REGEN_ENABLED")
    r.run()
    check(#r.groups()==0 and r.row(G1)==nil,"a read without the address book writes nothing")
    r.p.manual.store=book
    r.settle()
    check(#r.groups()==1 and r.row(G1)~=nil and r.row(G2)~=nil,"once the book opens the next burst records")
end

-- No store (feature off): events write nothing and arm no timer.
do
    local r=R.boot({group={version=2,regions={}}})
    check(r.store()==nil,"fixture: an unreadable table turns the store off")
    r.party({R.member(1)})
    r.fire()
    check(r.pending()==0,"no timer without a store")
    r.run()
    r.s:event("PLAYER_LEAVING_WORLD")
    check(r.pending()==0 and r.e.WhowhoGroupDB.version==2,"leaving the world without a store writes nothing")
end

print(string.format("RESULT group-recorder %d passed 0 failed",count))
