-- Group recorder dwell: a player is written only after the stay in the home party. Simulated; no client proof.
local root=arg[1] or "."
local R=dofile(root.."/tests/addon/group_recorder_support.lua")(root)
local STAY=R.STAY
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local G1,G2,G3=R.guid(1),R.guid(2),R.guid(3)
-- Armed timers not run yet whose delay is the dwell wait, not the 2 s retry.
local function dwellTimers(r)
    local n=0
    for _,t in ipairs(r.timers) do if not t.done and t.delay~=2 then n=n+1 end end
    return n
end

-- A party that ends after 30 s records nothing, and its timer is harmless afterwards.
do
    local r=R.boot()
    local sig=r.countSignal()
    r.party({R.member(1),R.member(2)})
    r.fire(); r.run()
    r.config.time=r.config.time+30
    r.party({})
    r.s:event("GROUP_LEFT",1)
    r.run()
    check(#r.groups()==0 and r.row(G1)==nil and r.row(G2)==nil and sig.emits==0,"a 30 s party leaves no group, no row, no signal")
    check(r.pending()==0,"a solo player with nothing open arms no timer")
end

-- A party that lasts the stay is recorded, and the group starts when the party formed.
do
    local r=R.boot()
    local formed=r.config.time
    r.party({R.member(1),R.member(2)})
    r.fire(); r.run()
    check(dwellTimers(r)==1 and r.timers[#r.timers].delay==STAY,"one timer waits for the stay")
    r.config.time=formed+STAY-1
    r.fire(); r.run()
    check(#r.groups()==0 and r.row(G1)==nil,"one second short is not enough")
    r.config.time=formed+STAY
    r.run()
    local g=r.groups()[1]
    check(#r.groups()==1 and #g.members==2 and g.startAt==formed and g.endAt==formed+STAY and g.open==true,"the stay records the group from when the party formed")
    check(r.row(G1).days==1 and r.row(G2).days==1,"each member gets the day point")
end

-- The timer reads with no roster event; a newer event retires it; a read in combat waits for combat end.
do
    local r=R.boot()
    local n=r.countReads()
    r.party({R.member(1)})
    r.fire(); r.run()
    r.config.time=r.config.time+STAY
    r.w.combat=true
    r.run()
    check(n.reads==1 and r.row(G1)==nil,"the timer reads nothing in combat")
    r.w.combat=false
    r.s:event("PLAYER_REGEN_ENABLED")
    check(n.reads==2 and r.row(G1)~=nil and #r.groups()==1,"combat end reads again and records")
end
do
    local r=R.boot()
    local n=r.countReads()
    r.party({R.member(1)})
    r.fire(); r.run()
    r.config.time=r.config.time+STAY
    check(n.reads==1,"fixture: one read so far")
    r.run()
    check(n.reads==2 and r.row(G1)~=nil,"the timer alone triggers the read")
    r.run()
    check(n.reads==2,"and records once")
    local m=R.boot()
    local k=m.countReads()
    m.party({R.member(1)})
    m.fire(); m.run()
    m.fire()
    m.config.time=m.config.time+STAY
    m.run()
    check(k.reads==2 and m.row(G1)~=nil,"the older timer is retired by the newer event: one read for the second round")
end

-- A stranger who joins a recorded group for 30 s and leaves is not added.
do
    local r=R.boot()
    r.party({R.member(1),R.member(2)})
    r.settle()
    check(#r.groups()==1 and #r.groups()[1].members==2,"fixture: the real group is recorded")
    r.party({R.member(1),R.member(2),R.member(3)})
    r.fire(); r.run()
    r.config.time=r.config.time+30
    r.party({R.member(1),R.member(2)})
    r.fire(); r.run()
    r.config.time=r.config.time+STAY+80
    r.run()
    check(r.row(G3)==nil and #r.groups()[1].members==2 and #r.groups()==1,"the stranger is not recorded")
    check(r.row(G1).days==1 and r.groups()[1].open==true,"the group goes on")
end

-- A stranger who stays the set time joins the same group.
do
    local r=R.boot()
    r.party({R.member(1),R.member(2)})
    r.settle()
    local id=r.groups()[1].id
    r.party({R.member(1),R.member(2),R.member(3)})
    r.settle()
    check(#r.groups()==1 and r.groups()[1].id==id and #r.groups()[1].members==3 and r.row(G3)~=nil,"a long-staying newcomer is added to the open group")
end

-- A member who leaves and rejoins restarts the count.
do
    local r=R.boot()
    r.party({R.member(1),R.member(2)})
    r.settle()
    r.party({R.member(1),R.member(2),R.member(3)})
    r.fire(); r.run()
    r.config.time=r.config.time+STAY-20
    r.party({R.member(1),R.member(2)})
    r.fire(); r.run()
    r.config.time=r.config.time+10
    r.party({R.member(1),R.member(2),R.member(3)})
    r.fire(); r.run()
    r.config.time=r.config.time+STAY-20
    r.fire(); r.run()
    check(r.row(G3)==nil,"longer than the stay in all, but not since rejoining: not recorded")
    r.config.time=r.config.time+20
    r.run()
    check(r.row(G3)~=nil and #r.groups()[1].members==3,"a full stay since rejoining: recorded")
end
-- Leaving the group clears the counts: the same stranger in a later party starts over.
do
    local r=R.boot()
    r.party({R.member(1)})
    r.fire(); r.run()
    r.config.time=r.config.time+STAY-20
    r.party({})
    r.s:event("GROUP_LEFT",1)
    r.config.time=r.config.time+100
    r.party({R.member(1)})
    r.fire(); r.run()
    r.config.time=r.config.time+50
    r.fire(); r.run()
    check(r.row(G1)==nil and #r.groups()==0,"50 s into the new party: nothing, whatever happened before")
end

-- Two members arrive at different times: the timer is armed for the next one, and a read at its due time records it.
do
    local r=R.boot()
    local t0=r.config.time
    r.party({R.member(1)})
    r.fire(); r.run()
    r.config.time=t0+50
    r.party({R.member(1),R.member(2)})
    r.fire(); r.run()
    check(dwellTimers(r)==1 and r.timers[#r.timers].delay==STAY-50,"fixture: the timer waits for the earlier member")
    r.config.time=t0+STAY
    r.run()
    local g=r.groups()[1]
    check(#g.members==1 and g.members[1].guid==G1 and g.startAt==t0 and r.row(G2)==nil,"the first member is recorded after its stay, the second not yet")
    check(dwellTimers(r)==1,"and the next due is armed")
    r.config.time=t0+STAY+50
    r.run()
    check(#r.groups()[1].members==2 and r.row(G2)~=nil and r.groups()[1].startAt==t0,"the second is recorded one stay after it arrived")
end

-- After /reload: members recorded in the resumed group keep updating at once; a newcomer waits the stay, then gets run credit inside.
do
    local first=R.boot()
    first.party({R.member(1),R.member(2)})
    first.settle()
    local saved=R.copy(first.e.WhowhoGroupDB)
    local id=first.groups()[1].id
    local r=R.boot({group=R.copy(saved)})
    r.config.time=first.config.time+20
    r.party({R.member(1),R.member(2),R.member(3)})
    r.dungeon("Deadmines",36)
    r.s:event("PLAYER_ENTERING_WORLD",false,true)
    r.run()
    check(#r.groups()==1 and r.groups()[1].id==id,"the group resumes")
    check(r.row(G1).playedIn[1].id==36 and r.row(G2).runs==1,"recorded members are credited at once")
    check(r.row(G3)==nil and #r.groups()[1].members==2,"the newcomer is not written yet")
    r.config.time=r.config.time+STAY
    r.run()
    check(r.row(G3)~=nil and r.row(G3).playedIn[1].id==36 and r.row(G3).runs==1 and #r.groups()[1].members==3 and r.groups()[1].id==id,
        "after the stay the newcomer joins the group and gets the run credit")
end

-- Timed runs below (r.advance): a timer runs only when the clock reaches its due time.

-- A roster event while a member waits retires the timer; its own read arms a new one, so the stay still records.
do
    local r=R.boot()
    local t0=r.config.time
    r.party({R.member(1)})
    r.fire(); r.advance(t0+2)
    r.fire(); r.advance(t0+64)
    r.advance(t0+STAY+1)
    check(r.row(G1)==nil,"fixture: nothing before the stay")
    r.advance(t0+STAY+2)
    check(r.row(G1)~=nil and r.groups()[1].startAt==t0+2,"a roster event mid-wait: the member is still recorded after the stay")
end

-- A timer that fires while the server clock reads a second short arms again.
do
    local r=R.boot()
    local t0=r.config.time
    local lag=0
    r.e.GetServerTime=function() return r.config.time-lag end
    r.party({R.member(1)})
    r.fire(); r.advance(t0+2)
    lag=1
    r.advance(t0+STAY+2)
    check(r.row(G1)==nil,"fixture: the clock reads one second short when the timer fires")
    r.advance(t0+STAY+3)
    check(r.row(G1)~=nil,"the timer arms again and records a second later")
end

-- Name retries read again but arm one dwell timer for the revision.
do
    local r=R.boot()
    local t0=r.config.time
    r.party({R.member(1),R.member(2,{name="Unknown"})})
    r.fire(); r.advance(t0+8)
    check(dwellTimers(r)==1,"three retries, one dwell timer, got "..dwellTimers(r))
    r.advance(t0+STAY+2)
    check(r.row(G1)~=nil and #r.groups()[1].members==1,"which records the readable member")
end

-- A clock set back an hour: the count restarts from the new time instead of waiting the hour.
do
    local r=R.boot()
    local t0=r.config.time+10000
    r.config.time=t0
    r.party({R.member(1)})
    r.fire(); r.advance(t0+2)
    local back=t0-3600
    r.config.time=back
    r.fire(); r.advance(back+2)
    r.advance(back+STAY+1)
    check(r.row(G1)==nil,"fixture: nothing before the stay")
    r.advance(back+STAY+2)
    check(r.row(G1)~=nil and r.groups()[1].startAt==back+2,"the member is recorded one stay after the clock went back")
end

-- A party that empties by roster events alone, with no GROUP_LEFT: the count starts over when it forms again.
do
    local r=R.boot()
    local t0=r.config.time
    r.party({R.member(1)})
    r.fire(); r.advance(t0+2)
    r.advance(t0+100)
    r.party({})
    r.fire(); r.advance(t0+102)
    r.party({R.member(1)})
    r.fire(); r.advance(t0+STAY+103)
    check(r.row(G1)==nil,"nothing written yet: no group was open")
    r.advance(t0+STAY+104)
    check(r.row(G1)~=nil and r.groups()[1].startAt==t0+104,"recorded one stay after the party formed again")
end
-- A party gone with no roster event: combat end finds no group and the count starts over too.
do
    local r=R.boot()
    local t0=r.config.time
    r.party({R.member(1)})
    r.fire(); r.advance(t0+100)
    r.party({})
    r.s:event("PLAYER_REGEN_ENABLED")
    r.party({R.member(1)})
    r.fire(); r.advance(t0+STAY+101)
    check(r.row(G1)==nil,"the count started over at the new read")
    r.advance(t0+STAY+102)
    check(r.row(G1)~=nil and r.groups()[1].startAt==t0+102,"recorded one stay after it")
end
-- A read where no member can be read (loading screen) keeps the counts: the slots may still hold the same players.
do
    local r=R.boot()
    local t0=r.config.time
    r.party({R.member(1),R.member(2)})
    r.fire(); r.advance(t0+60)
    r.party({R.member(1,{name="Unknown"}),R.member(2,{name="Unknown"})})
    r.fire(); r.advance(t0+62)
    r.party({R.member(1),R.member(2)})
    r.fire(); r.advance(t0+STAY+1)
    check(r.row(G1)==nil,"nothing before the stay since the first read")
    r.advance(t0+STAY+2)
    check(r.row(G1)~=nil and r.row(G2)~=nil and r.groups()[1].startAt==t0+2,"both recorded one stay after the first read")
end
-- One member unreadable for a read does not restart that member's count; the others are unaffected.
do
    local r=R.boot()
    local t0=r.config.time
    r.party({R.member(1),R.member(2)})
    r.fire(); r.advance(t0+100)
    r.party({R.member(1,{name="Unknown"}),R.member(2)})
    r.fire(); r.advance(t0+102)
    r.party({R.member(1),R.member(2)})
    r.fire(); r.advance(t0+103)
    r.advance(t0+STAY+1)
    check(r.row(G1)==nil and r.row(G2)==nil,"fixture: nothing before the stay")
    r.advance(t0+STAY+2)
    local g=r.groups()[1]
    check(#r.groups()==1 and #g.members==2 and r.row(G1)~=nil and r.row(G2)~=nil and g.startAt==t0+2,
        "both are recorded one stay after they arrived, in one group")
end
-- A member who really left (roster read with no unreadable slot) and returns starts the count over.
do
    local r=R.boot()
    local t0=r.config.time
    r.party({R.member(1),R.member(2)})
    r.fire(); r.advance(t0+100)
    r.party({R.member(2)})
    r.fire(); r.advance(t0+102)
    r.party({R.member(1),R.member(2)})
    r.fire(); r.advance(t0+STAY+102)
    check(r.row(G2)~=nil and #r.groups()==1 and r.row(G1)==nil,"fixture: member 2 recorded, the returner counted from 104")
    r.advance(t0+STAY+104)
    check(r.row(G1)~=nil and #r.groups()==1 and #r.groups()[1].members==2,"the returner is recorded one stay after returning")
end
-- More players gone than unreadable slots: someone left, so the unreadable one's count starts over too.
do
    local r=R.boot()
    local t0=r.config.time
    r.party({R.member(1),R.member(2),R.member(3)})
    r.fire(); r.advance(t0+100)
    r.party({R.member(1,{name="Unknown"}),R.member(2)})
    r.fire(); r.advance(t0+102)
    r.party({R.member(1),R.member(2)})
    r.fire(); r.advance(t0+103)
    r.advance(t0+STAY+2)
    check(r.row(G1)==nil and r.row(G3)==nil and r.row(G2)~=nil,"fixture: only member 2 recorded")
    r.advance(t0+STAY+103)
    check(r.row(G1)==nil,"member 1 counted from the read where it came back")
    r.advance(t0+STAY+104)
    check(r.row(G1)~=nil,"recorded one stay after that read")
end
-- A roster shrunk to one unreadable slot holds two absent players: one of them left, so both counts start over.
do
    local r=R.boot()
    local t0=r.config.time
    r.party({R.member(1),R.member(2)})
    r.fire(); r.advance(t0+60)
    r.party({R.member(1,{name="Unknown"})})
    r.fire(); r.advance(t0+62)
    r.party({R.member(1)})
    r.fire(); r.advance(t0+STAY+5)
    check(r.row(G1)==nil and r.row(G2)==nil,"nothing is written one stay after the first read")
    r.advance(t0+STAY+63)
    check(r.row(G1)==nil,"member 1 is counted from the read where it came back")
    r.advance(t0+STAY+64)
    check(r.row(G1)~=nil,"recorded one stay after that read")
end
-- A companion slot is not a player who may be loading: a partner who left and comes back much later starts over.
do
    local r=R.boot()
    local t0=r.config.time
    r.e.UnitIsPlayer=function(unit) local u=r.w.units[unit]; return not (u and u.npc) end
    local companion=R.member(3,{npc=true})
    r.party({R.member(1),R.member(2),companion})
    r.fire(); r.advance(t0+50)
    r.party({R.member(2),companion})
    r.fire(); r.advance(t0+STAY+2)
    check(r.row(G2)~=nil and r.row(G1)==nil,"fixture: member 2 recorded, member 1 left before the stay")
    r.config.time=t0+600
    r.party({R.member(1),R.member(2),companion})
    r.fire(); r.advance(t0+601+STAY)
    check(r.row(G1)==nil,"the returner is not recorded at once")
    r.advance(t0+602+STAY)
    check(r.row(G1)~=nil and #r.groups()==1,"recorded one stay after the return")
end
-- Each way a slot can fail to read may still hold a player who is loading, so it keeps that player's count; a companion does not.
for _,state in ipairs({"absent","unavailable","unsafe","secret name","Unknown name","non-player"}) do
    local r=R.boot()
    local t0=r.config.time
    local broken=false
    r.e.UnitIsPlayer=function(unit)
        if unit=="party2" and broken and state=="unavailable" then return r.s.secret end
        return not (unit=="party2" and broken and state=="non-player")
    end
    r.party({R.member(1),R.member(2)})
    r.fire(); r.advance(t0+60)
    local second=R.member(2,{secretIdentity=state=="unsafe",secretName=state=="secret name",name=state=="Unknown name" and "Unknown" or nil})
    r.party({R.member(1),second})
    if state=="absent" then r.party({R.member(1)}); r.w.members=2 end
    broken=true
    r.fire(); r.advance(t0+62)
    broken=false
    r.party({R.member(1),R.member(2)})
    r.fire(); r.advance(t0+STAY+5)
    check(r.row(G1)~=nil,state..": fixture: member 1 recorded one stay after the first read")
    if state=="non-player" then
        check(r.row(G2)==nil,state..": not a player who may be loading: member 2 starts over")
        r.advance(t0+STAY+64)
        check(r.row(G2)~=nil,state..": recorded one stay after the read where it came back")
    else
        check(r.row(G2)~=nil and #r.groups()==1,state..": member 2 keeps its count and is recorded one stay after the first read")
    end
end
-- The same when no player is readable: the roster is only a companion after the partner left.
do
    local r=R.boot()
    local t0=r.config.time
    r.e.UnitIsPlayer=function(unit) local u=r.w.units[unit]; return not (u and u.npc) end
    local companion=R.member(3,{npc=true})
    r.party({R.member(1),companion})
    r.fire(); r.advance(t0+50)
    r.party({companion})
    r.fire(); r.advance(t0+52)
    r.party({R.member(1),companion})
    r.fire(); r.advance(t0+STAY+5)
    check(r.row(G1)==nil,"the returner is not recorded: only a companion could have held the slot")
    r.advance(t0+STAY+54)
    check(r.row(G1)~=nil,"recorded one stay after the return")
end
-- The same with a group open: the empty roster ends it and the stranger's count starts over.
do
    local r=R.boot()
    local t0=r.config.time
    r.party({R.member(1),R.member(2)})
    r.fire(); r.advance(t0+STAY+2)
    check(#r.groups()==1,"fixture: the party is recorded")
    r.party({R.member(1),R.member(2),R.member(3)})
    r.fire(); r.advance(t0+STAY+80)
    r.party({})
    r.fire(); r.advance(t0+STAY+82)
    check(r.groups()[1].open==nil,"fixture: the empty roster ends the group")
    r.party({R.member(3)})
    r.fire(); r.advance(t0+2*STAY+83)
    check(r.row(G3)==nil,"the stranger is not written: the count started over")
    r.advance(t0+2*STAY+84)
    check(r.row(G3)~=nil and #r.groups()==2,"recorded one stay after the new party formed")
end
-- The same after a reload, with the saved group open and a stranger waiting.
do
    local first=R.boot()
    first.party({R.member(1),R.member(2)})
    first.fire(); first.advance(first.config.time+STAY+2)
    local r=R.boot({group=R.copy(first.e.WhowhoGroupDB)})
    local t0=first.config.time+20
    r.config.time=t0
    r.party({R.member(3)})
    r.s:event("PLAYER_ENTERING_WORLD",false,true); r.advance(t0+100)
    r.party({})
    r.fire(); r.advance(t0+102)
    check(r.groups()[1].open==nil,"fixture: the empty roster closes the saved group")
    r.party({R.member(3)})
    r.fire(); r.advance(t0+STAY+103)
    check(r.row(G3)==nil,"the stranger's count started over")
    r.advance(t0+STAY+104)
    check(r.row(G3)~=nil,"recorded one stay after the new party formed")
end

-- A read that throws once at the dwell timer is tried again 2 s later, with no roster event.
do
    local r=R.boot()
    local t0=r.config.time
    local s=r.store()
    local note=s.noteMember
    r.party({R.member(1)})
    r.fire(); r.advance(t0+2)
    s.noteMember=function() s.noteMember=note; error("boom",0) end
    local ok,err=pcall(r.advance,t0+STAY+2)
    check(not ok and err=="boom" and r.row(G1)==nil,"fixture: the dwell read throws once")
    r.advance(t0+STAY+4)
    check(r.row(G1)~=nil and #r.groups()==1,"the retry records the member")
end
-- A fault that stays: the read and one retry, then nothing until the next event.
do
    local r=R.boot()
    local t0=r.config.time
    local s=r.store()
    local note,calls=s.noteMember,0
    r.party({R.member(1)})
    r.fire(); r.advance(t0+2)
    s.noteMember=function() calls=calls+1; error("boom",0) end
    pcall(r.advance,t0+STAY+2)
    pcall(r.advance,t0+STAY+4)
    r.advance(t0+600)
    check(calls==2 and r.pending()==0,"two reads, then no timer left, got "..calls)
    s.noteMember=note
    r.fire(); r.advance(t0+602)
    check(r.row(G1)~=nil,"the next roster event records the member")
end
-- A timer run the back-off skips comes back 2 s later instead of being dropped.
do
    local r=R.boot()
    local t0=r.config.time
    local clock=100
    r.e.GetTime=function() return clock end
    local s=r.store()
    local note=s.noteMember
    r.party({R.member(1)})
    r.fire(); r.advance(t0+2)
    s.noteMember=function() error("boom",0) end
    pcall(r.advance,t0+STAY+2)
    pcall(r.advance,t0+STAY+4)
    s.noteMember=note
    r.fire(); r.advance(t0+STAY+10)
    check(r.row(G1)==nil and r.pending()==1,"fixture: the back-off skips the reads and keeps one timer")
    r.fire(); r.advance(t0+STAY+16)
    check(r.pending()==1,"a newer event retires the older skipped run: one timer left")
    clock=clock+1
    r.advance(t0+STAY+18)
    check(r.row(G1)~=nil,"once the wait ends the skipped read runs and records")
end

print(string.format("RESULT group-recorder-dwell %d passed 0 failed",count))
