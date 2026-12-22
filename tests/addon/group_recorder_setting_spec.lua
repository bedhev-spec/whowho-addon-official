-- Group recorder stay setting (groupDwell: 300, 600 or 900 s, default 600): when members are recorded, live changes, the swap rule and the raid switch.
-- Simulated; no client proof.
local root=arg[1] or "."
local R=dofile(root.."/tests/addon/group_recorder_support.lua")(root)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local G1,G2,G3=R.guid(1),R.guid(2),R.guid(3)
local function wait(r,seconds) r.advance(r.config.time+seconds) end
local function roster(r,list) r.party(list); r.fire(); wait(r,2) end
-- Members 1 and 2 read at once (no timer delay), so their stay starts at the returned time.
local function joined(r)
    local t0=r.config.time
    r.party({R.member(1),R.member(2)}); r.fire(); r.run()
    return t0
end
local function setDwell(r,value) return r.p.manual.groupRecorder.setDwell(value) end

-- A fresh boot records after 600 s: 599 s is not enough.
do
    local r=R.boot({dwell=false})
    check(r.p.db.groupDwell==600,"fixture: a fresh save holds the default stay of 600")
    local t0=joined(r)
    r.advance(t0+599)
    check(r.row(G1)==nil and #r.groups()==0,"599 s is not enough by default")
    r.advance(t0+600)
    check(r.row(G1)~=nil and r.row(G2)~=nil and #r.groups()==1,"600 s records by default")
    check(r.groups()[1].startAt==t0,"the group starts when the party formed")
end

-- Each choice sets when members are recorded.
for _,seconds in ipairs({300,600,900}) do
    local r=R.boot({dwell=seconds})
    local t0=joined(r)
    check(r.timers[#r.timers].delay==seconds,seconds.." s: the dwell timer waits the chosen time")
    r.advance(t0+seconds-1)
    check(r.row(G1)==nil and #r.groups()==0,seconds.." s: one second short records nobody")
    r.advance(t0+seconds)
    check(r.row(G1)~=nil and r.row(G2)~=nil and #r.groups()==1 and r.groups()[1].startAt==t0,seconds.." s: recorded at the chosen time, from when the party formed")
end

-- Roster reads before the stay is up record nobody (a read is not only the due timer).
for _,case in ipairs({{300,{150,299}},{600,{150,299,599}},{900,{150,599,899}}}) do
    local seconds,reads=case[1],case[2]
    local r=R.boot({dwell=seconds})
    local t0=joined(r)
    for _,at in ipairs(reads) do
        r.advance(t0+at)
        r.fire(); r.run()
        check(r.row(G1)==nil and r.row(G2)==nil and #r.groups()==0,seconds.." s: a roster read at "..at.." s records nobody")
    end
    r.advance(t0+seconds)
    check(r.row(G1)~=nil and #r.groups()==1,seconds.." s: recorded at the set time")
end

-- A value that is not a choice reads as 600, whatever is in memory.
for _,bad in ipairs({0,60,120,299,601,901,1200,-300,"300",true,false,{}}) do
    local r=R.boot({dwell=bad})
    local t0=joined(r)
    r.advance(t0+599)
    check(r.row(G1)==nil,"a stay of "..tostring(bad)..": 599 s records nobody")
    r.advance(t0+600)
    check(r.row(G1)~=nil,"a stay of "..tostring(bad)..": reads as 600 s")
end
do
    local r=R.boot({dwell=false})
    r.p.db.groupDwell=nil
    local t0=joined(r)
    r.advance(t0+599)
    check(r.row(G1)==nil,"no stay set: 599 s records nobody")
    r.advance(t0+600)
    check(r.row(G1)~=nil,"no stay set: reads as 600 s")
end

-- setDwell saves a choice and refuses anything else.
do
    local r=R.boot({dwell=false})
    check(setDwell(r,900)==true and r.p.db.groupDwell==900,"setDwell saves a choice")
    for _,bad in ipairs({0,120,299,601,901,"300",true,{}}) do
        check(setDwell(r,bad)==false and r.p.db.groupDwell==900,"setDwell refuses "..tostring(bad).." and keeps the saved value")
    end
    check(setDwell(r,300)==true and r.p.db.groupDwell==300,"setDwell saves 300")
end

-- Lowering mid-stay records the player who already stayed that long, at the next read (a plain roster event is enough).
do
    local r=R.boot({dwell=600})
    local t0=joined(r)
    r.advance(t0+300)
    check(r.row(G1)==nil,"fixture: 300 s into a 600 s stay, nobody recorded")
    r.p.db.groupDwell=300
    r.fire(); r.run()
    check(r.row(G1)~=nil and r.row(G2)~=nil and #r.groups()==1 and r.groups()[1].startAt==t0,"the next read records them, from when the party formed")
end
-- Lowering through the setting re-reads on its own: a quiet group needs no roster event.
do
    local r=R.boot({dwell=600})
    local t0=joined(r)
    r.advance(t0+300)
    check(setDwell(r,300),"fixture: the setting is lowered")
    r.advance(t0+305)
    check(r.row(G1)~=nil and #r.groups()==1,"the read the setting asks for records them with no roster event")
end
-- Lowering below the time already spent does not record a player who stayed less.
do
    local r=R.boot({dwell=600})
    local t0=joined(r)
    r.advance(t0+100)
    setDwell(r,300)
    r.advance(t0+299)
    check(r.row(G1)==nil,"100 s in, a lowered 300 s stay records nobody at 299 s")
    r.advance(t0+300)
    check(r.row(G1)~=nil,"it records at 300 s from the start")
end

-- Raising never removes anyone already recorded, and a pending player waits the new time.
do
    local r=R.boot({dwell=300})
    local t0=joined(r)
    r.advance(t0+300)
    local id=r.groups()[1].id
    check(r.row(G1)~=nil and r.row(G2)~=nil,"fixture: recorded under 300 s")
    check(setDwell(r,600),"fixture: the setting is raised")
    r.advance(t0+1000)
    local g=r.groups()
    check(#g==1 and g[1].id==id and #g[1].members==2 and r.row(G1)~=nil and r.row(G2)~=nil,"raising removes nobody and keeps the group")
    roster(r,{R.member(1),R.member(2),R.member(3)})
    local arrived=r.config.time
    r.advance(arrived+599)
    check(r.row(G3)==nil,"a newcomer after the raise is not recorded at 599 s")
    r.advance(arrived+600)
    check(r.row(G3)~=nil and #r.groups()==1 and #r.groups()[1].members==3,"it is recorded at 600 s, in the same group")
end
do
    local r=R.boot({dwell=300})
    local t0=joined(r)
    r.advance(t0+60)
    setDwell(r,600)
    r.advance(t0+300)
    check(r.row(G1)==nil,"raised mid-stay: the old 300 s no longer records a pending player")
    r.advance(t0+600)
    check(r.row(G1)~=nil,"raised mid-stay: recorded at the new time")
end

-- The swap rule follows the setting: a leaver plus a newcomer who stays the set time is a new group.
for _,seconds in ipairs({300,600,900}) do
    local r=R.boot({dwell=seconds})
    roster(r,{R.member(1),R.member(2)})
    wait(r,seconds)
    local old=r.groups()[1]
    check(#r.groups()==1 and old.open==true,seconds.." s: fixture, one open group")
    roster(r,{R.member(1)})
    wait(r,seconds)
    roster(r,{R.member(1),R.member(3)})
    local arrived=r.config.time
    r.advance(arrived+seconds-1)
    check(#r.groups()==1 and r.row(G3)==nil,seconds.." s: a newcomer one second short starts nothing")
    r.advance(arrived+seconds)
    local g=r.groups()
    check(#g==2 and g[1].open==true and g[1].startAt==arrived and g[2].id==old.id and g[2].open==nil and r.row(G3)~=nil,seconds.." s: at the set time a new group starts and the old one ends")
end

-- The party-to-raid switch keeps its own 120 s whatever the setting.
for _,seconds in ipairs({300,600,900}) do
    local r=R.boot({dwell=seconds})
    roster(r,{R.member(1),R.member(2)})
    wait(r,seconds)
    local id=r.groups()[1].id
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2)
    wait(r,118)
    check(r.groups()[1].id==id and r.groups()[1].kind=="party",seconds.." s: 118 s as a raid marks nothing")
    wait(r,2)
    check(r.groups()[1].id==id and r.groups()[1].kind=="raid",seconds.." s: the group is a raid after 120 s")
end

print(string.format("RESULT group-recorder-setting %d passed 0 failed",count))
