-- Group recorder, the raid rule: a home group is a raid after 120 s as a raid; a match is its own kind.
-- Simulated; no client proof.
local root=arg[1] or "."
local R=dofile(root.."/tests/addon/group_recorder_support.lua")(root)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local G3=R.guid(3)
local function wait(r,seconds) r.advance(r.config.time+seconds) end
local function formed(opts)
    local r=R.boot(opts)
    r.party({R.member(1),R.member(2)}); r.fire(); wait(r,2); wait(r,120)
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

-- A raid of strangers joined for the full stay is saved as a raid, with the default and a longer stay.
for _,stay in ipairs({120,300}) do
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
    r.party({R.member(1),R.member(3)}); r.fire(); wait(r,2); wait(r,120)
    local g=r.groups()
    check(#g==1 and g[1].id==id and g[1].kind=="raid" and r.row(G3)~=nil,"the saved raid stays a raid after a reload")
end

-- A battleground and an arena keep their match kind, whatever the roster prefix.
for _,case in ipairs({{"pvp","battleground","Warsong Gulch",489,true},{"arena","arena","Nagrand Arena",559,false}}) do
    local r=R.boot()
    r.w.home,r.w.instGroup,r.w.itype,r.w.iname,r.w.iid=false,true,case[1],case[3],case[4]
    local list={R.member(1),R.member(2),R.member(3)}
    if case[5] then r.raid(list) else r.party(list) end
    r.fire(); r.run(); r.advance(r.config.time+122); r.fire(); r.run(); wait(r,300)
    local g=r.pvp()
    check(#g==1 and g[1].kind==case[2] and #r.groups()==0,case[2].." keeps its match kind")
end

print(string.format("RESULT group-recorder-raid %d passed 0 failed",count))
