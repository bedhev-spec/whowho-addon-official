-- Group recorder lineups: a newcomer joins the open group unless a recorded member has left; then a new group starts.
-- Timed runs (r.advance). Simulated; no client proof.
local root=arg[1] or "."
local R=dofile(root.."/tests/addon/group_recorder_support.lua")(root)
local STAY=R.STAY
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local G1,G2,G3,G4=R.guid(1),R.guid(2),R.guid(3),R.guid(4)
local function wait(r,seconds) r.advance(r.config.time+seconds) end
-- A roster change: the event, then its read 2 s later.
local function roster(r,list) r.party(list); r.fire(); wait(r,2) end
local function lineup(group)
    local set={}
    for _,m in ipairs(group.members) do set[m.guid]=true end
    return set,#group.members
end
-- The player with members 1 and 2, recorded: one open group.
local function formed(opts)
    local r=R.boot(opts)
    roster(r,{R.member(1),R.member(2)})
    wait(r,STAY)
    return r
end

-- A newcomer with nobody gone joins the same group.
do
    local r=formed()
    local id=r.groups()[1].id
    roster(r,{R.member(1),R.member(2),R.member(3)})
    wait(r,STAY)
    local g=r.groups()
    check(#g==1 and g[1].id==id and #g[1].members==3 and g[1].open==true,"a newcomer with nobody gone joins the open group")
end

-- A leave with no newcomer: the record does not change, the leaver stays listed, the end time moves on.
do
    local r=formed()
    local old=R.copy(r.groups()[1])
    roster(r,{R.member(1)})
    wait(r,900)
    r.fire(); wait(r,2)
    local g=r.groups()
    check(#g==1 and g[1].id==old.id and g[1].open==true,"a leave alone keeps the same group")
    local set,n=lineup(g[1])
    check(n==2 and set[G1] and set[G2],"the leaver stays listed")
    check(g[1].startAt==old.startAt and g[1].place==old.place and g[1].kind==old.kind,"start, place and kind do not change")
    check(g[1].endAt==r.config.time and g[1].endAt>old.endAt,"the player still there moves its end time on")
end

-- A leave, then a newcomer who stays the set time: a new group with who stayed and the newcomer; the old one ends.
do
    local r=formed()
    local old=R.copy(r.groups()[1])
    local sig=r.countSignal()
    roster(r,{R.member(1)})
    wait(r,600)
    roster(r,{R.member(1),R.member(3)})
    local arrived=r.config.time
    wait(r,STAY-1)
    check(#r.groups()==1 and r.row(G3)==nil and sig.emits==0,"fixture: nothing changes before the newcomer's stay")
    wait(r,1)
    local g=r.groups()
    check(#g==2 and g[1].open==true and g[2].id==old.id and g[2].open==nil,"a new group starts and the old one ends")
    local set,n=lineup(g[1])
    check(n==2 and set[G1] and set[G3],"the new group holds the player who stayed and the newcomer")
    set,n=lineup(g[2])
    check(n==2 and set[G1] and set[G2],"the old group keeps its lineup, the leaver included")
    check(g[1].startAt==arrived and g[2].endAt==arrived,"the new group starts when the newcomer arrived; the old one ends at its last write")
    check(g[2].startAt==old.startAt and g[2].place==old.place and g[1].kind=="party" and g[1].place=="Westfall","the old group keeps its start; the new one has a kind and a place")
    check(r.row(G1).days==1 and r.row(G3).days==1 and sig.emits==1,"no second day point; one signal for the swap")
end
-- The leave comes while the newcomer already waits: still a new lineup; the old group ends at the read that saw the leave.
do
    local r=formed()
    roster(r,{R.member(1),R.member(2),R.member(3)})
    local arrived=r.config.time
    wait(r,30)
    roster(r,{R.member(1),R.member(3)})
    local seenLeft=r.config.time
    r.advance(arrived+STAY)
    local g=r.groups()
    local set,n=lineup(g[1])
    check(#g==2 and n==2 and set[G1] and set[G3] and g[1].startAt==arrived and g[2].endAt==seenLeft,"a leave during the wait: a new group from the newcomer's arrival")
end

-- A recorded member who comes back is no newcomer: written at once, same group, the newcomer then joins it.
do
    local r=formed()
    local id=r.groups()[1].id
    roster(r,{R.member(1)})
    wait(r,300)
    roster(r,{R.member(1),R.member(2)})
    check(r.row(G2).lastAt==r.config.time and #r.groups()==1,"the member is back: written at once, same group")
    roster(r,{R.member(1)})
    roster(r,{R.member(1),R.member(3)})
    wait(r,60)
    roster(r,{R.member(1),R.member(3),R.member(2)})
    wait(r,STAY-60)
    local g=r.groups()
    check(#g==1 and g[1].id==id and #g[1].members==3,"back before the newcomer's stay: nobody is gone, so the newcomer joins")
    check(r.row(G2).days==1,"no second day point")
end

-- A live group quiet past the resume window still knows its members: two newcomers replacing both make a new group.
do
    local r=formed()
    local id=r.groups()[1].id
    wait(r,7200)
    roster(r,{R.member(3),R.member(4)})
    wait(r,STAY)
    local g=r.groups()
    local set,n=lineup(g[1])
    check(#g==2 and g[2].id==id and g[2].open==nil and n==2 and set[G3] and set[G4],"a new group, the old one ended")
end

-- Newcomers who stay under the set time after a leave start no group.
do
    local r=formed()
    local id=r.groups()[1].id
    roster(r,{R.member(1)})
    roster(r,{R.member(1),R.member(3)})
    wait(r,STAY-60)
    roster(r,{R.member(1)})
    roster(r,{R.member(1),R.member(4)})
    wait(r,STAY-20)
    roster(r,{R.member(1)})
    wait(r,600)
    local g=r.groups()
    check(#g==1 and g[1].id==id and g[1].open==true and #g[1].members==2,"ping-pong newcomers: the same group goes on")
    check(r.row(G3)==nil and r.row(G4)==nil,"and they are not recorded")
end

-- Two newcomers after a leave make one new group, together or one after the other.
do
    local r=formed()
    roster(r,{R.member(1)})
    roster(r,{R.member(1),R.member(3),R.member(4)})
    wait(r,STAY)
    local g=r.groups()
    local set,n=lineup(g[1])
    check(#g==2 and n==3 and set[G1] and set[G3] and set[G4],"two newcomers together: one new group with both")
    local q=formed()
    roster(q,{R.member(1)})
    roster(q,{R.member(1),R.member(3)})
    wait(q,30)
    roster(q,{R.member(1),R.member(3),R.member(4)})
    wait(q,STAY-30)
    check(#q.groups()==2 and #q.groups()[1].members==2,"fixture: the first newcomer starts the new group")
    wait(q,32)
    g=q.groups()
    set,n=lineup(g[1])
    check(#g==2 and n==3 and set[G4],"the second joins that new group: still one new group")
    -- Both qualify in one read (combat held the reads): the new group starts when the first one arrived.
    local c=formed()
    roster(c,{R.member(1)})
    roster(c,{R.member(1),R.member(3)})
    local arrived=c.config.time
    wait(c,30)
    roster(c,{R.member(1),R.member(3),R.member(4)})
    c.w.combat=true
    wait(c,STAY+80)
    c.w.combat=false
    c.s:event("PLAYER_REGEN_ENABLED")
    g=c.groups()
    check(#g==2 and #g[1].members==3 and g[1].startAt==arrived,"two newcomers in one read: one group from the earlier arrival")
end

-- A swap inside a dungeon: the new group played it, the newcomer gets the run, who stayed earns no second point.
do
    local r=formed()
    r.dungeon("Deadmines",36)
    r.fire(); wait(r,2)
    check(#r.groups()[1].played==1 and r.row(G1).runs==1,"fixture: the old group played the dungeon")
    roster(r,{R.member(1)})
    roster(r,{R.member(1),R.member(3)})
    wait(r,STAY)
    local g=r.groups()
    check(#g==2 and g[1].place=="Deadmines" and #g[1].played==1 and g[1].played[1].id==36,"the new group played the dungeon too")
    check(r.row(G3).runs==1 and r.row(G3).playedIn[1].id==36,"the newcomer gets the run credit")
    check(r.row(G1).runs==1 and r.row(G1).days==1,"the player who stayed earns no second run or day point")
end

-- A slot read without an identity is no leave; once every slot reads, the same leave makes the swap.
for _,how in ipairs({"unreadable","absent","non-player"}) do
    local r=formed()
    local id=r.groups()[1].id
    if how=="unreadable" then
        r.party({R.member(1),R.member(2,{name="Unknown"}),R.member(3)})
    elseif how=="absent" then
        r.party({R.member(1),R.member(3)}); r.w.members=3
    else
        r.party({R.member(1),R.member(3),R.member(2)})
        r.e.UnitIsPlayer=function(unit) return unit~="party3" end
    end
    -- An unreadable slot holds the newcomer back until the wait ends (a few seconds); the others are never retried.
    r.fire(); wait(r,STAY+2)
    check((#r.groups()[1].members==3)==(how~="unreadable"),"an "..how.." slot "..(how=="unreadable" and "holds the newcomer back" or "does not hold the newcomer back"))
    wait(r,8)
    check(#r.groups()==1 and r.groups()[1].id==id and #r.groups()[1].members==3,"an "..how.." slot may hold the member: the newcomer joins")
    r.e.UnitIsPlayer=function() return true end
    roster(r,{R.member(1),R.member(3)})
    roster(r,{R.member(1),R.member(3),R.member(4)})
    wait(r,STAY)
    check(#r.groups()==2 and #r.groups()[1].members==3,"every slot readable ("..how.."): the newcomer makes the swap")
end

-- A newcomer reaches the stay while another newcomer's name is still loading: the newcomer waits for the name.
-- Bea left; the loading slot may be the replacement, so Cia must not join the old group and then sit in two lineups.
local function ready(name)
    local r=formed()
    roster(r,{R.member(1)})
    wait(r,60)
    roster(r,{R.member(1),R.member(3)})
    local arrived=r.config.time
    wait(r,STAY-6)
    r.party({R.member(1),R.member(3),R.member(4,{name=name or "Unknown"})}); r.fire()
    return r,arrived
end
do
    local r,arrived=ready()
    local id=r.groups()[1].id
    r.advance(arrived+STAY+1)
    local g=r.groups()
    local set,n=lineup(g[1])
    check(#g==1 and g[1].id==id and n==2 and set[G1] and set[G2] and r.row(G3)==nil,"the stay is up with a name loading: the newcomer is held back, the old lineup stays")
    check(g[1].endAt==arrived+STAY and r.row(G1).lastAt==arrived+STAY,"a recorded member is still written meanwhile")
    r.w.units.party3.name="Dax North"
    r.s:event("UNIT_NAME_UPDATE","party3")
    g=r.groups()
    set,n=lineup(g[1])
    check(#g==2 and n==2 and set[G1] and set[G3] and g[2].id==id and g[2].open==nil,"the name loads: a new group starts with the newcomer")
    wait(r,STAY+5)
    g=r.groups()
    set,n=lineup(g[1])
    check(#g==2 and n==3 and set[G1] and set[G3] and set[G4],"the second newcomer joins the new group")
    set,n=lineup(g[2])
    check(n==2 and set[G1] and set[G2] and not set[G3] and not set[G4],"the old group never held a newcomer")
end

-- The name never loads: the held read is retried a few times only, then the newcomer joins the old group.
do
    local r,arrived=ready()
    r.advance(arrived+STAY+1)
    local timers=#r.timers
    check(#r.groups()[1].members==2,"fixture: held once the stay is up")
    wait(r,3)
    check(#r.groups()[1].members==2,"still held on the first retry")
    wait(r,10)
    local g=r.groups()
    check(#g==1 and #g[1].members==3 and r.row(G3)~=nil,"the wait ends: the newcomer joins the old group")
    check(#r.timers-timers<=4 and r.pending()==0,"the wait arms a few timers only, none left over")
    wait(r,600)
    check(#r.groups()==1 and #r.timers-timers<=4,"nothing more is armed later")
end

-- Name events during the wait (other units loading) read again but arm no further timers.
do
    local r,arrived=ready()
    r.advance(arrived+STAY+1)
    local timers=#r.timers
    for _=1,5 do r.s:event("UNIT_NAME_UPDATE","party3") end
    check(#r.groups()[1].members==2 and #r.timers==timers,"name events during the wait arm no timer pile")
end

-- The same wait through the roster-event retries (the read already had its retries left).
do
    local r=formed()
    roster(r,{R.member(1)})
    wait(r,60)
    roster(r,{R.member(1),R.member(3)})
    wait(r,STAY-3)
    r.party({R.member(1),R.member(3),R.member(4,{name="Unknown"})}); r.fire(); wait(r,2)
    check(#r.groups()[1].members==2,"fixture: held on the first read")
    wait(r,4)
    check(#r.groups()[1].members==2,"held through the retries")
    wait(r,4)
    check(#r.groups()==1 and #r.groups()[1].members==3,"the retries end: the newcomer joins the old group")
end

-- The recorded member is back before the wait ends: nobody is gone, so the newcomer joins.
do
    local r,arrived=ready()
    r.advance(arrived+STAY+1)
    r.party({R.member(1),R.member(2),R.member(3)}); r.fire(); wait(r,2)
    local g=r.groups()
    check(#g==1 and #g[1].members==3 and r.row(G3)~=nil,"the member is back: nobody is gone, the newcomer joins")
end

-- A slot that is absent or not a player is never retried: next to a loading name it does not hold the newcomer back more.
do
    local r=formed()
    roster(r,{R.member(1)})
    wait(r,60)
    roster(r,{R.member(1),R.member(3)})
    local arrived=r.config.time
    wait(r,STAY-6)
    r.party({R.member(1),R.member(3),R.member(4,{name="Unknown"})}); r.w.members=4; r.fire()
    r.advance(arrived+STAY+1)
    local g=r.groups()
    check(#g==1 and #g[1].members==3 and r.row(G3)~=nil,"an absent slot may hold the member: the newcomer joins at once")
end

-- A raid is one group: a party turned raid keeps its group, and a swap in the raid joins it instead of starting another.
-- Held for 120 s the group becomes a raid, and the kind is saved.
do
    local r=formed()
    local id=r.groups()[1].id
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2)
    check(#r.groups()==1 and r.groups()[1].id==id and r.groups()[1].kind=="party","turning the party into a raid keeps the group, still a party")
    r.raid({R.member(1)}); r.fire(); wait(r,2)
    r.raid({R.member(1),R.member(3)}); r.fire(); wait(r,STAY+2)
    local g=r.groups()
    check(#g==1 and g[1].id==id and g[1].kind=="raid" and g[1].open==true and #g[1].members==3 and r.row(G3)~=nil,"a swap in the converted raid joins the same group, now a raid")
end

-- A party that stayed a raid for 120 s, then shrunk back to a party: it was a raid, so a swap still joins the group.
do
    local r=formed()
    local id=r.groups()[1].id
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2); wait(r,120)
    roster(r,{R.member(1)})
    wait(r,60)
    roster(r,{R.member(1),R.member(3)})
    wait(r,STAY+2)
    local g=r.groups()
    check(#g==1 and g[1].id==id and g[1].kind=="raid" and #g[1].members==3 and r.row(G3)~=nil,"a swap after the converted raid shrank to a party joins the group")
end

-- A mistaken party-raid-party switch (30 s as a raid) marks nothing: the group stays a party and the swap rule applies.
do
    local r=formed()
    local id=r.groups()[1].id
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2); wait(r,30)
    roster(r,{R.member(1),R.member(2)})
    wait(r,200)
    check(r.groups()[1].kind=="party","a short raid leaves the kind alone")
    roster(r,{R.member(1)})
    wait(r,60)
    roster(r,{R.member(1),R.member(3)})
    wait(r,STAY+2)
    local g=r.groups()
    check(#g==2 and g[1].id~=id and g[1].open==true and g[1].kind=="party" and r.row(G3)~=nil,"a swap then starts a new group")
    check(g[2].id==id and g[2].open==nil and g[2].kind=="party","the old group ended as a party")
end

-- The raid time restarts after a party read: two raid stretches of 70 s are not one of 140 s.
do
    local r=formed()
    local id=r.groups()[1].id
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2); wait(r,70)
    roster(r,{R.member(1),R.member(2)})
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2); wait(r,70)
    check(r.groups()[1].kind=="party","70 s twice is not 120 s")
    wait(r,60)
    check(r.groups()[1].id==id and r.groups()[1].kind=="raid","the second stretch alone reaches 120 s")
end

-- A raid with no roster event for 120 s is still marked: the timer reads it.
do
    local r=formed()
    local sig=r.countSignal()
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2)
    local before=sig.emits
    wait(r,100)
    check(r.groups()[1].kind=="party" and sig.emits==before,"not yet at 100 s")
    wait(r,25)
    check(r.groups()[1].kind=="raid" and sig.emits==before+1,"the timer marks it and the pane is told")
    local at=r.pending()
    wait(r,600)
    check(r.pending()==at and sig.emits==before+1,"nothing more is armed or emitted")
end

-- A read with nobody to write (only a newcomer in the party) ends the raid stretch too.
do
    local r=formed()
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2); wait(r,100)
    r.party({R.member(3)}); r.fire(); wait(r,2)
    wait(r,22)
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2)
    check(r.groups()[1].kind=="party","a read with nobody to write restarts the raid time")
    wait(r,125)
    check(r.groups()[1].kind=="raid","it marks 120 s after the new stretch")
end

-- The raid timer never delays a newcomer's dwell timer that is due sooner.
do
    local r=formed()
    roster(r,{R.member(1),R.member(2),R.member(3)})
    local arrived=r.config.time
    wait(r,STAY-70)
    r.raid({R.member(1),R.member(2),R.member(3)}); r.fire(); wait(r,2)
    r.advance(arrived+STAY+5)
    check(r.groups()[1].kind=="party" and r.row(G3)~=nil,"the newcomer is written after its stay, before the raid is marked")
end

-- A clock set back while raid restarts the count instead of marking early.
do
    local r=formed()
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2); wait(r,100)
    r.config.time=r.config.time-500
    r.fire(); wait(r,2)
    check(r.groups()[1].kind=="party","a backward clock does not mark")
    wait(r,125)
    check(r.groups()[1].kind=="raid","it marks 120 s after the clamped start")
end

-- A group begun as a raid is never marked again.
do
    local r=R.boot()
    local store,calls=r.store(),0
    local mark=store.markRaid
    store.markRaid=function(...) calls=calls+1; return mark(...) end
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2); wait(r,STAY)
    check(#r.groups()==1 and r.groups()[1].kind=="raid" and calls==0,"a raid from the start is not marked")
end

-- /reload after the mark: the saved kind is a raid, so a swap in a party joins the group.
do
    local first=formed()
    local id=first.groups()[1].id
    first.raid({R.member(1),R.member(2)}); first.fire(); wait(first,2); wait(first,120)
    check(first.groups()[1].kind=="raid","fixture: marked before the reload")
    first.s:event("PLAYER_LEAVING_WORLD")
    local r=R.boot({group=R.copy(first.e.WhowhoGroupDB)})
    r.config.time=first.config.time+20
    r.party({R.member(1)})
    r.s:event("PLAYER_ENTERING_WORLD",false,true); wait(r,2)
    r.party({R.member(1),R.member(3)}); r.fire(); wait(r,2); wait(r,STAY)
    local g=r.groups()
    check(#g==1 and g[1].id==id and g[1].kind=="raid" and r.row(G3)~=nil,"a converted raid keeps its group after a reload")
end

-- /reload before the 120 s: still a party group, so the swap rule applies.
do
    local first=formed()
    local id=first.groups()[1].id
    first.raid({R.member(1),R.member(2)}); first.fire(); wait(first,2); wait(first,30)
    first.s:event("PLAYER_LEAVING_WORLD")
    local r=R.boot({group=R.copy(first.e.WhowhoGroupDB)})
    r.config.time=first.config.time+20
    r.party({R.member(1)})
    r.s:event("PLAYER_ENTERING_WORLD",false,true); wait(r,2)
    r.party({R.member(1),R.member(3)}); r.fire(); wait(r,2); wait(r,STAY)
    local g=r.groups()
    check(#g==2 and g[1].id~=id and g[2].kind=="party","an unmarked party swaps after the reload")
end

-- A raid's roster: the player with raiders 1..n, named without clashing with the six fixed names.
local function raider(n) return R.member(n,{name="Ra"..string.char(97+math.floor(n/26))..string.char(97+n%26).." North"}) end
local function raiders(from,to)
    local list={}
    for n=from,to do list[#list+1]=raider(n) end
    return list
end

-- A 20-player raid over an evening, twelve swaps: one group holding everybody who stayed the set time.
do
    local r=R.boot()
    r.raid(raiders(1,19)); r.fire(); wait(r,2); wait(r,STAY)
    local id=r.groups()[1].id
    check(#r.groups()==1 and #r.groups()[1].members==19 and r.groups()[1].kind=="raid","fixture: the raid is one group of 19")
    for i=1,12 do
        local list=raiders(i+1,19)
        for n=20,19+i do list[#list+1]=raider(n) end
        r.raid(list); r.fire(); wait(r,2)
        wait(r,600)
    end
    local g=r.groups()
    check(#g==1 and g[1].id==id and g[1].open==true,"twelve swaps in a raid leave one open group")
    check(#g[1].members==31 and r.row(R.guid(31))~=nil and r.row(R.guid(1))~=nil,"every raider who stayed is in it, the leavers included")
end

-- A raid shrunk to a party keeps its group: it began as a raid.
do
    local r=R.boot()
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2); wait(r,STAY)
    local id=r.groups()[1].id
    roster(r,{R.member(1)})
    wait(r,60)
    roster(r,{R.member(1),R.member(3)})
    wait(r,STAY+2)
    local g=r.groups()
    check(#g==1 and g[1].id==id and g[1].kind=="raid" and #g[1].members==3 and r.row(G3)~=nil,"a swap after the raid shrank to a party joins the raid's group")
end

-- A raid never holds a newcomer for a name still loading: no swap can follow, so the wait would only delay the record.
do
    local r=R.boot()
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2); wait(r,STAY)
    r.raid({R.member(1)}); r.fire(); wait(r,60)
    r.raid({R.member(1),R.member(3)}); r.fire(); wait(r,2)
    local arrived=r.config.time
    wait(r,STAY-6)
    r.raid({R.member(1),R.member(3),R.member(4,{name="Unknown"})}); r.fire()
    r.advance(arrived+STAY+1)
    check(#r.groups()==1 and #r.groups()[1].members==3 and r.row(G3)~=nil,"a loading name does not hold a raid newcomer back")
end

-- /reload in a raid: the saved raid group resumes and a swap after it joins it.
do
    local first=R.boot()
    first.raid({R.member(1),R.member(2)}); first.fire(); wait(first,2); wait(first,STAY)
    local id=first.groups()[1].id
    first.raid({R.member(1)}); first.fire(); wait(first,2)
    first.s:event("PLAYER_LEAVING_WORLD")
    local r=R.boot({group=R.copy(first.e.WhowhoGroupDB)})
    r.config.time=first.config.time+20
    r.raid({R.member(1)})
    r.s:event("PLAYER_ENTERING_WORLD",false,true); wait(r,2)
    check(#r.groups()==1 and r.groups()[1].id==id and r.groups()[1].open==true,"fixture: the raid group resumes")
    r.raid({R.member(1),R.member(3)}); r.fire(); wait(r,2); wait(r,STAY)
    local g=r.groups()
    check(#g==1 and g[1].id==id and #g[1].members==3 and r.row(G3)~=nil,"a swap after the reload joins the resumed raid group")
end

-- /reload of a raid group, back as a party: the saved kind still keeps the group.
do
    local first=R.boot()
    first.raid({R.member(1),R.member(2)}); first.fire(); wait(first,2); wait(first,STAY)
    local id=first.groups()[1].id
    first.s:event("PLAYER_LEAVING_WORLD")
    local r=R.boot({group=R.copy(first.e.WhowhoGroupDB)})
    r.config.time=first.config.time+20
    r.party({R.member(1)})
    r.s:event("PLAYER_ENTERING_WORLD",false,true); wait(r,2)
    r.party({R.member(1),R.member(3)}); r.fire(); wait(r,2); wait(r,STAY)
    local g=r.groups()
    check(#g==1 and g[1].id==id and g[1].kind=="raid" and r.row(G3)~=nil,"a swap in a party after the reload joins the saved raid group")
end

-- Leaving the group while the newcomer waits ends the old group now and writes no newcomer.
do
    local r=formed()
    roster(r,{R.member(1)})
    roster(r,{R.member(1),R.member(3)})
    wait(r,60)
    r.party({}); r.s:event("GROUP_LEFT",1)
    local g=r.groups()
    check(#g==1 and g[1].open==nil and g[1].endAt==r.config.time and r.row(G3)==nil,"the old group ends now; the newcomer is not written")
    wait(r,STAY+80)
    check(#r.groups()==1,"no group starts later")
end

-- In combat the swap waits for combat end; the new group still starts when the newcomer arrived.
do
    local r=formed()
    roster(r,{R.member(1)})
    roster(r,{R.member(1),R.member(3)})
    local arrived=r.config.time
    r.w.combat=true
    wait(r,STAY+30)
    check(#r.groups()==1,"in combat nothing is written")
    r.w.combat=false
    r.s:event("PLAYER_REGEN_ENABLED")
    check(#r.groups()==2 and r.groups()[1].startAt==arrived,"combat end makes the swap")
end

-- /reload after the leave: the same group resumes and moves on; a newcomer then still makes the swap.
do
    local first=formed()
    local id=first.groups()[1].id
    roster(first,{R.member(1)})
    first.s:event("PLAYER_LEAVING_WORLD")
    local r=R.boot({group=R.copy(first.e.WhowhoGroupDB)})
    r.config.time=first.config.time+20
    r.party({R.member(1)})
    r.s:event("PLAYER_ENTERING_WORLD",false,true); wait(r,2)
    local g=r.groups()
    check(#g==1 and g[1].id==id and g[1].open==true and g[1].endAt==r.config.time and #g[1].members==2,"the group resumes, the leaver still listed")
    roster(r,{R.member(1),R.member(3)})
    local arrived=r.config.time
    wait(r,STAY)
    g=r.groups()
    check(#g==2 and g[1].startAt==arrived and g[2].id==id and g[2].open==nil,"a newcomer after the reload makes the swap")
end
-- /reload while the newcomer waits: the old group resumes and the count starts over.
do
    local first=formed()
    local id=first.groups()[1].id
    roster(first,{R.member(1)})
    roster(first,{R.member(1),R.member(3)})
    wait(first,60)
    first.s:event("PLAYER_LEAVING_WORLD")
    local r=R.boot({group=R.copy(first.e.WhowhoGroupDB)})
    r.config.time=first.config.time+20
    r.party({R.member(1),R.member(3)})
    r.s:event("PLAYER_ENTERING_WORLD",false,true); wait(r,2)
    local back=r.config.time
    check(#r.groups()==1 and r.groups()[1].id==id and r.row(G3)==nil,"the old group resumes; the newcomer is not written")
    r.advance(back+STAY-1)
    check(#r.groups()==1,"the newcomer's count started over")
    r.advance(back+STAY)
    local g=r.groups()
    check(#g==2 and g[1].startAt==back and g[2].id==id and g[2].open==nil and r.row(G1).days==1,"one stay later the swap is made, no second day point")
end
-- Roster events every 4 s with a slot that never reads: the newcomer still joins a few seconds after the wait began.
do
    local r,arrived=ready()
    local joined
    for _=1,12 do
        wait(r,4); r.fire()
        if not joined and #r.groups()[1].members==3 then joined=r.config.time end
    end
    check(joined and joined<=arrived+STAY+8,"roster events do not restart the wait for a slot that never reads")
end
do
    local r,arrived=ready()
    local joined
    for _=1,12 do
        wait(r,4); r.s:event("PLAYER_REGEN_ENABLED")
        if not joined and #r.groups()[1].members==3 then joined=r.config.time end
    end
    check(joined and joined<=arrived+STAY+8,"combat-end reads do not restart the wait either")
end

-- After a wait ends, a later newcomer with the slot still unread is held back again.
do
    local r,arrived=ready()
    r.advance(arrived+STAY+15)
    check(#r.groups()[1].members==3,"the first newcomer joined once the wait ended")
    r.advance(arrived+STAY+80)
    roster(r,{R.member(1),R.member(3),R.member(4,{name="Unknown"}),R.member(5)})
    local later=r.config.time
    r.advance(later+STAY+1)
    check(#r.groups()[1].members==3,"a later newcomer is held back, the old wait does not count")
    r.advance(later+STAY+15)
    check(#r.groups()[1].members==4,"the later newcomer joins when its own wait ends")
end

-- A clock set back during the wait does not make it longer.
do
    local r,arrived=ready()
    r.advance(arrived+STAY+1)
    check(#r.groups()[1].members==2,"the newcomer is held back")
    r.config.time=r.config.time-100
    r.fire()
    r.advance(r.config.time+130)
    check(#r.groups()[1].members==3,"a clock set back does not extend the wait")
end
-- A clock set back after a combat gap: a newcomer who already stayed long is not held for a fresh wait.
do
    local r=formed()
    roster(r,{R.member(1)}); wait(r,60)
    roster(r,{R.member(1),R.member(3),R.member(4,{name="Unknown"})}); wait(r,60)
    r.w.combat=true; wait(r,STAY+120); r.w.combat=false
    r.s:event("PLAYER_REGEN_ENABLED"); wait(r,1)
    check(#r.groups()[1].members==2,"the long-staying newcomer is held back at combat end")
    r.config.time=r.config.time-100
    r.fire(); wait(r,12)
    check(#r.groups()[1].members==3,"a clock set back after combat does not restart the wait")
end
-- A hold that ended with nobody ready does not carry over: a later newcomer is held on its own wait.
do
    local r=formed()
    roster(r,{R.member(1)}); wait(r,60)
    roster(r,{R.member(1),R.member(3),R.member(4,{name="Unknown"})}); wait(r,STAY+5)
    check(#r.groups()[1].members==2,"newcomer 3 is held back")
    r.party({R.member(5),R.member(4,{name="Unknown"}),R.member(6,{name="Unknown"})}); r.fire()
    local at=r.config.time
    r.advance(at+STAY+3)
    check(#r.groups()==1 and r.row(R.guid(5))==nil,"a later newcomer is not written when its stay is up")
    r.advance(at+STAY+20)
    check(r.row(R.guid(5))~=nil,"the later newcomer is written once its own wait ends")
end
-- /reload with names not loaded: the newcomer who stays the set time joins the saved group once the wait for the names ends.
do
    local first=formed()
    local id=first.groups()[1].id
    local r=R.boot({group=R.copy(first.e.WhowhoGroupDB)})
    r.config.time=first.config.time+20
    r.party({R.member(1,{name="Unknown"}),R.member(2,{name="Unknown"}),R.member(3)})
    r.s:event("PLAYER_ENTERING_WORLD",false,true); wait(r,STAY+2)
    check(#r.groups()[1].members==2,"the newcomer is held back while the names load")
    wait(r,8)
    local g=r.groups()
    check(#g==1 and g[1].id==id and g[1].open==true and #g[1].members==3,"the saved group resumes and the newcomer joins it")
end
-- /reload after the swap: the new group resumes and both of its members are written at once.
do
    local first=formed()
    roster(first,{R.member(1)})
    roster(first,{R.member(1),R.member(3)})
    wait(first,STAY)
    local id=first.groups()[1].id
    local r=R.boot({group=R.copy(first.e.WhowhoGroupDB)})
    r.config.time=first.config.time+20
    r.party({R.member(1),R.member(3)})
    r.s:event("PLAYER_ENTERING_WORLD",false,true); wait(r,2)
    local g=r.groups()
    check(#g==2 and g[1].id==id and g[1].open==true and g[1].endAt==r.config.time and #g[1].members==2,"the new group resumes")
    check(r.row(G1).days==1 and r.row(G3).days==1,"no second day point")
end

print(string.format("RESULT group-recorder-lineup %d passed 0 failed",count))
