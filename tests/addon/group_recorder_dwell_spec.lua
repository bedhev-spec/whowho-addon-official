-- Group recorder dwell: a player is written only after 120 s in the home party. Simulated; no client proof.
local root=arg[1] or "."
local R=dofile(root.."/tests/addon/group_recorder_support.lua")(root)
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

-- A party that lasts 120 s is recorded, and the group starts when the party formed.
do
    local r=R.boot()
    local formed=r.config.time
    r.party({R.member(1),R.member(2)})
    r.fire(); r.run()
    check(dwellTimers(r)==1 and r.timers[#r.timers].delay==120,"one timer waits for the 120 s")
    r.config.time=formed+119
    r.fire(); r.run()
    check(#r.groups()==0 and r.row(G1)==nil,"119 s is not enough")
    r.config.time=formed+120
    r.run()
    local g=r.groups()[1]
    check(#r.groups()==1 and #g.members==2 and g.startAt==formed and g.endAt==formed+120 and g.open==true,"120 s records the group from when the party formed")
    check(r.row(G1).days==1 and r.row(G2).days==1,"each member gets the day point")
end

-- The timer reads with no roster event; a newer event retires it; a read in combat waits for combat end.
do
    local r=R.boot()
    local n=r.countReads()
    r.party({R.member(1)})
    r.fire(); r.run()
    r.config.time=r.config.time+120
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
    r.config.time=r.config.time+120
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
    m.config.time=m.config.time+120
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
    r.config.time=r.config.time+200
    r.run()
    check(r.row(G3)==nil and #r.groups()[1].members==2 and #r.groups()==1,"the stranger is not recorded")
    check(r.row(G1).days==1 and r.groups()[1].open==true,"the group goes on")
end

-- A stranger who stays 120 s joins the same group.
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
    r.config.time=r.config.time+100
    r.party({R.member(1),R.member(2)})
    r.fire(); r.run()
    r.config.time=r.config.time+10
    r.party({R.member(1),R.member(2),R.member(3)})
    r.fire(); r.run()
    r.config.time=r.config.time+100
    r.fire(); r.run()
    check(r.row(G3)==nil,"210 s in all, but only 100 s since rejoining: not recorded")
    r.config.time=r.config.time+20
    r.run()
    check(r.row(G3)~=nil and #r.groups()[1].members==3,"120 s since rejoining: recorded")
end
-- Leaving the group clears the counts: the same stranger in a later party starts over.
do
    local r=R.boot()
    r.party({R.member(1)})
    r.fire(); r.run()
    r.config.time=r.config.time+100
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
    check(dwellTimers(r)==1 and r.timers[#r.timers].delay==70,"fixture: the timer waits for the earlier member")
    r.config.time=t0+120
    r.run()
    local g=r.groups()[1]
    check(#g.members==1 and g.members[1].guid==G1 and g.startAt==t0 and r.row(G2)==nil,"the first member is recorded at 120 s, the second not yet")
    check(dwellTimers(r)==1,"and the next due is armed")
    r.config.time=t0+170
    r.run()
    check(#r.groups()[1].members==2 and r.row(G2)~=nil and r.groups()[1].startAt==t0,"the second is recorded 120 s after it arrived")
end

-- After /reload: members recorded in the resumed group keep updating at once; a newcomer waits 120 s, then gets run credit inside.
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
    r.config.time=r.config.time+120
    r.run()
    check(r.row(G3)~=nil and r.row(G3).playedIn[1].id==36 and r.row(G3).runs==1 and #r.groups()[1].members==3 and r.groups()[1].id==id,
        "after 120 s the newcomer joins the group and gets the run credit")
end

print(string.format("RESULT group-recorder-dwell %d passed 0 failed",count))
