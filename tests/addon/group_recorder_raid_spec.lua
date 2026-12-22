-- Group recorder, the raid rule: a home group is a raid after 120 s as a raid; a match is its own kind.
-- Simulated; no client proof.
local root=arg[1] or "."
local R=dofile(root.."/tests/addon/group_recorder_support.lua")(root)
local STAY=R.STAY
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local G3=R.guid(3)
local function wait(r,seconds) r.advance(r.config.time+seconds) end
local function formed(opts)
    local r=R.boot(opts)
    r.party({R.member(1),R.member(2)}); r.fire(); wait(r,2); wait(r,STAY)
    return r
end

-- A party that stays a party is never a raid, however long.
do
    local r=formed()
    wait(r,3000)
    r.fire(); wait(r,2)
    check(#r.groups()==1 and r.groups()[1].kind=="party","a long party stays a party")
end

-- A party read as a raid for 120 s becomes a raid and stays one when it shrinks back to a party.
do
    local r=formed()
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2); wait(r,120)
    check(r.groups()[1].kind=="raid","120 s as a raid marks it")
    r.party({R.member(1)}); r.fire(); wait(r,2); wait(r,600)
    check(#r.groups()==1 and r.groups()[1].kind=="raid" and r.groups()[1].open==true,"shrunk to a party it stays a raid")
end

-- Party, raid under 120 s, party: still a party.
do
    local r=formed()
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2); wait(r,60)
    r.party({R.member(1),R.member(2)}); r.fire(); wait(r,2); wait(r,600)
    check(r.groups()[1].kind=="party","a 60 s raid blip marks nothing")
end

-- A raid of strangers joined for the full stay is saved as a raid, with each stay.
for _,stay in ipairs({300,600,900}) do
    local r=R.boot({dwell=stay})
    r.raid({R.member(1),R.member(2),R.member(3)}); r.fire(); r.run(); r.advance(r.config.time+stay+2)
    r.fire(); r.run(); wait(r,2)
    local g=r.groups()
    check(#g==1 and g[1].kind=="raid" and #g[1].members==3 and r.row(G3)~=nil,"a raid joined for "..stay.." s is saved as a raid")
end

-- A /reload keeps a saved raid: the group resumes as a raid and a swap in a party joins it.
do
    local first=formed()
    first.raid({R.member(1),R.member(2)}); first.fire(); wait(first,2); wait(first,120)
    local id=first.groups()[1].id
    first.s:event("PLAYER_LEAVING_WORLD")
    local r=R.boot({group=R.copy(first.e.WhowhoGroupDB)})
    r.config.time=first.config.time+20
    r.party({R.member(1)})
    r.s:event("PLAYER_ENTERING_WORLD",false,true); wait(r,2)
    r.party({R.member(1),R.member(3)}); r.fire(); wait(r,2); wait(r,STAY)
    local g=r.groups()
    check(#g==1 and g[1].id==id and g[1].kind=="raid" and r.row(G3)~=nil,"the saved raid stays a raid after a reload")
end

-- A battleground and an arena keep their match kind, whatever the roster prefix.
for _,case in ipairs({{"pvp","battleground","Warsong Gulch",489,true},{"arena","arena","Nagrand Arena",559,false}}) do
    local r=R.boot()
    r.w.home,r.w.instGroup,r.w.itype,r.w.iname,r.w.iid=false,true,case[1],case[3],case[4]
    local list={R.member(1),R.member(2),R.member(3)}
    if case[5] then r.raid(list) else r.party(list) end
    r.fire(); r.run(); r.advance(r.config.time+STAY+2); r.fire(); r.run(); wait(r,300)
    local g=r.pvp()
    check(#g==1 and g[1].kind==case[2] and #r.groups()==0,case[2].." keeps its match kind")
end

-- A new group whose stay completes during a 15 s raid blip is a party, and stays one after the blip.
local function blip(r)
    r.party({R.member(1),R.member(2)}); r.fire(); r.run()
    wait(r,STAY-15)
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2)
    wait(r,13)
end
do
    local r=R.boot()
    blip(r)
    local g=r.groups()
    check(#g==1 and #g[1].members==2 and g[1].kind=="party","the group begun in the blip is a party")
    r.party({R.member(1),R.member(2)}); r.fire(); wait(r,2); wait(r,600)
    check(#r.groups()==1 and r.groups()[1].kind=="party","it stays a party after the blip")
end

-- The 120 s point of a group begun in the raid stretch gets a timer: no roster event is needed.
do
    local r=R.boot()
    local sig=r.countSignal()
    blip(r)
    local before=sig.emits
    check(r.groups()[1].kind=="party" and r.pending()>0,"the raid point is armed")
    wait(r,100)
    check(r.groups()[1].kind=="party","not yet at 100 s of raid")
    wait(r,30)
    check(r.groups()[1].kind=="raid" and sig.emits==before+1,"the timer marks it and the pane is told")
end

-- A raid of strangers that shrinks to a party and then swaps keeps its raid group: it began as a raid.
do
    local r=R.boot()
    r.raid({R.member(1),R.member(2)}); r.fire(); r.run(); wait(r,STAY+5)
    local id=r.groups()[1].id
    check(r.groups()[1].kind=="raid","fixture: the group began as a raid")
    r.party({R.member(1)}); r.fire(); wait(r,2); wait(r,60)
    r.party({R.member(1),R.member(3)}); r.fire(); wait(r,2); wait(r,STAY+2)
    local g=r.groups()
    check(#g==1 and g[1].id==id and g[1].kind=="raid" and r.row(G3)~=nil,"the swap after the shrink joins the raid group")
end

-- A raid read under 120 s is no raid: a recorded member gone and a newcomer who completes the stay make a new lineup.
do
    local r=R.boot()
    r.party({R.member(1),R.member(2)}); r.fire(); r.run(); wait(r,STAY+5)
    local id=r.groups()[1].id
    r.party({R.member(1),R.member(3)}); r.fire(); r.run()
    wait(r,STAY-15)
    r.raid({R.member(1),R.member(3)}); r.fire(); wait(r,2); wait(r,15)
    local g=r.groups()
    check(#g==2 and g[1].id~=id and g[1].kind=="party" and g[2].id==id and g[2].open==nil,"a 17 s raid still swaps: the old group ends, a new party starts")
end

-- A raid group that shrank and reads as a raid again arms no 120 s timer: it is a raid already.
do
    local r=formed()
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2); wait(r,125)
    check(r.groups()[1].kind=="raid","fixture: marked")
    r.party({R.member(1),R.member(2)}); r.fire(); wait(r,2)
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2)
    check(r.pending()==0,"no timer is armed for a group that is a raid")
end

-- A battleground between home reads does not count toward the home raid stretch.
do
    local r=formed()
    r.w.home,r.w.instGroup,r.w.itype,r.w.iname,r.w.iid=false,true,"pvp","Warsong Gulch",489
    r.raid({R.member(3),R.member(4),R.member(5),R.member(6)}); r.fire(); r.run(); wait(r,STAY+5); r.fire(); r.run(); wait(r,5)
    r.w.home,r.w.instGroup,r.w.itype,r.w.iname,r.w.iid=true,false,"none","Eastern Kingdoms",0
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2)
    check(#r.pvp()==1 and r.groups()[1].kind=="party","the match's raid reads do not turn the home party into a raid")
end

-- A home raid stretch does not survive a battleground: a raid that re-forms after the match counts from its first read.
do
    local r=formed()
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2); wait(r,15)
    r.w.home,r.w.instGroup,r.w.itype,r.w.iname,r.w.iid=false,true,"pvp","Warsong Gulch",489
    r.raid({R.member(3),R.member(4),R.member(5),R.member(6)}); r.fire(); r.run(); wait(r,125); r.fire(); r.run(); wait(r,5)
    r.w.home,r.w.instGroup,r.w.itype,r.w.iname,r.w.iid=true,false,"none","Eastern Kingdoms",0
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2)
    check(r.groups()[1].kind=="party","the raid that re-forms after the match is not yet a raid")
    wait(r,100)
    check(r.groups()[1].kind=="party","not at 100 s")
    wait(r,25)
    check(r.groups()[1].kind=="raid","a raid 120 s after its first read in the home group")
end

-- /reload mid-stretch: the stretch starts again at the first read after it; a saved raid stays a raid.
do
    local first=formed()
    first.raid({R.member(1),R.member(2)}); first.fire(); wait(first,2); wait(first,60)
    first.s:event("PLAYER_LEAVING_WORLD")
    local r=R.boot({group=R.copy(first.e.WhowhoGroupDB)})
    r.config.time=first.config.time+20
    r.raid({R.member(1),R.member(2)})
    r.s:event("PLAYER_ENTERING_WORLD",false,true); wait(r,2)
    wait(r,100)
    check(r.groups()[1].kind=="party","the old 60 s do not count after a reload")
    wait(r,25)
    check(r.groups()[1].kind=="raid","120 s after the first read after the reload")
end

-- A raid read under 120 s still holds a newcomer back for a name that is loading, as a party does.
do
    local r=formed()
    r.party({R.member(1)}); r.fire(); wait(r,2); wait(r,60)
    r.party({R.member(1),R.member(3)}); r.fire(); wait(r,2)
    local arrived=r.config.time
    local id=r.groups()[1].id
    wait(r,STAY-22)
    r.raid({R.member(1),R.member(3),R.member(4,{name="Unknown"})}); r.fire()
    r.advance(arrived+STAY+1)
    local g=r.groups()
    check(#g==1 and g[1].id==id and #g[1].members==2 and r.row(G3)==nil,"the newcomer is held while the raid read is under 120 s")
end

-- A pre-conversion party member who matures in the first 120 s after the conversion, with a recorded member gone, is a party swap.
do
    local r=formed()
    local id=r.groups()[1].id
    r.party({R.member(1),R.member(3)}); r.fire(); r.run()
    wait(r,STAY-60)
    r.raid({R.member(1),R.member(3)}); r.fire(); wait(r,2)
    wait(r,60)
    local g=r.groups()
    check(#g==2 and g[1].id~=id and g[1].kind=="party" and g[2].id==id and g[2].open==nil,"the swap is a party swap")
    wait(r,65)
    check(r.groups()[1].kind=="raid","the new group is a raid 120 s after the conversion")
end

-- A 60 s gap after the last match read (a loading screen): the home raid counts from its own first read, not from the match read.
do
    local r=formed()
    r.w.home,r.w.instGroup,r.w.itype,r.w.iname,r.w.iid=false,true,"pvp","Warsong Gulch",489
    r.raid({R.member(3),R.member(4),R.member(5),R.member(6)}); r.fire(); r.run()
    r.config.time=r.config.time+60
    r.w.home,r.w.instGroup,r.w.itype,r.w.iname,r.w.iid=true,false,"none","Eastern Kingdoms",0
    r.raid({R.member(1),R.member(2)}); r.fire(); wait(r,2)
    wait(r,100)
    check(r.groups()[1].kind=="party","100 s after the first home raid read: still a party")
    wait(r,25)
    check(r.groups()[1].kind=="raid","125 s after it: a raid")
end

print(string.format("RESULT group-recorder-raid %d passed 0 failed",count))
