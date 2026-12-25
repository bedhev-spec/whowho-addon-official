-- Group recorder, battlegrounds and arenas next to the home group: a match is its own group in the PvP list; the home group
-- (PvE list) stays open through it and continues after; an instance-queue group outside a match is still not read. Simulated; no client proof.
local root=arg[1] or "."
local R=dofile(root.."/tests/addon/group_recorder_support.lua")(root)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local G1,G2=R.guid(1),R.guid(2)
local function same(a,b)
    if type(a)~="table" or type(b)~="table" then return a==b end
    for k,v in pairs(a) do if not same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function bgRaid(r)
    r.raid({R.member(1),R.member(2),R.member(3),R.member(4),R.member(5)})
end

-- Solo queue: a raid that exists only in the instance category, type pvp. The team is recorded as a match group, never as a PvE one.
do
    local r=R.boot()
    local sig=r.countSignal()
    bgRaid(r)
    r.w.home,r.w.instGroup,r.w.itype,r.w.iname,r.w.iid=false,true,"pvp","Warsong Gulch",489
    r.s:event("PLAYER_ENTERING_WORLD",false,false)
    r.settle()
    local g=r.pvp()
    check(#g==1 and g[1].kind=="battleground" and g[1].place=="Warsong Gulch" and #g[1].members==5 and g[1].open==true,"a solo-queue battleground records its team as one match group")
    check(#r.groups()==0 and r.row(G1)==nil and sig.emits>=1,"the PvE list and the player rows stay empty, and the screens are told")
    r.w.itype,r.w.iname,r.w.iid="none","Eastern Kingdoms",0
    r.w.home,r.w.instGroup,r.w.raid,r.w.members,r.w.units=false,false,false,0,{}
    r.s:event("PLAYER_ENTERING_WORLD",false,false)
    check(r.pvp()[1].open==nil and #r.groups()==0,"leaving it closes the match group and writes no PvE group")
end

-- An arena in a home party: a match group of kind arena; once outside, the party is recorded as a PvE group as usual.
do
    local r=R.boot()
    r.party({R.member(1),R.member(2)})
    r.w.itype,r.w.iname,r.w.iid="arena","Nagrand Arena",559
    r.settle()
    local g=r.pvp()
    check(#g==1 and g[1].kind=="arena" and g[1].place=="Nagrand Arena" and #g[1].members==2 and #r.groups()==0 and r.row(G1)==nil,
        "an arena in a home party is recorded as a match group only")
    r.w.itype,r.w.iname,r.w.iid="none","Eastern Kingdoms",0
    r.s:event("PLAYER_ENTERING_WORLD",false,false)
    r.settle()
    check(r.pvp()[1].open==nil and #r.groups()==1 and r.row(G1)~=nil,"once outside, the match group is closed and the party is recorded as a PvE group")
end

-- A group the instance queue assembled (no home group) is skipped outside a match, type unknown included.
do
    local r=R.boot()
    local n=r.countReads()
    r.party({R.member(1),R.member(2)})
    r.w.home,r.w.instGroup=false,true
    r.dungeon("Deadmines",36)
    r.settle()
    check(n.reads==0 and #r.groups()==0 and r.row(G1)==nil,"an instance-only group is not read")
    r.fire()
    check(r.pending()==0,"and arms no timer")
    r.e.GetInstanceInfo=function() return nil end
    r.settle()
    check(n.reads==0 and #r.groups()==0,"an unknown instance type is not read either")
    r.e.GetInstanceInfo=function() return "Deadmines","party",0,"",5,0,false,36 end
    r.e.IsInGroup=function() return nil end
    r.settle()
    check(n.reads==0 and #r.groups()==0,"an unreadable group category is not read")
    r.e.IsInGroup=function(category) return category==r.e.LE_PARTY_CATEGORY_HOME end
    r.settle()
    check(n.reads==4 and #r.groups()==1 and r.row(G1).playedIn[1].id==36,"the same group as a home group is recorded: read when it appears, again after the stay")
end

-- An unreadable instance type reads nothing, even with a team-sized roster.
do
    local r=R.boot()
    local n=r.countReads()
    bgRaid(r)
    r.w.home,r.w.instGroup=false,true
    r.e.GetInstanceInfo=function() return nil end
    r.settle()
    check(n.reads==0 and #r.pvp()==0 and #r.groups()==0,"an unreadable type is neither a match nor a home group")
end

-- A premade party: recorded outside; the match is a group of its own; the party's group stays open and carries on afterwards.
do
    local r=R.boot()
    local sig=r.countSignal()
    r.party({R.member(1),R.member(2)})
    r.settle()
    local id=r.groups()[1].id
    check(#r.groups()==1 and r.row(G1)~=nil and sig.emits==1,"fixture: the party was recorded outside")
    local before=R.copy(r.groups()[1])
    r.config.time=r.config.time+100
    bgRaid(r)
    r.w.home,r.w.instGroup,r.w.itype,r.w.iname,r.w.iid=true,true,"pvp","Warsong Gulch",489
    r.s:event("PLAYER_ENTERING_WORLD",false,false)
    r.settle()
    check(#r.pvp()==1 and #r.pvp()[1].members==5 and r.pvp()[1].open==true,"inside, the whole team is a match group")
    check(same(r.groups()[1],before) and r.groups()[1].open==true,"the party's own group is untouched and still open")
    r.s:event("GROUP_LEFT",1)
    r.run()
    check(r.pvp()[1].open==true and r.groups()[1].open==true,"a leave event inside a match ends neither group")
    r.config.time=r.config.time+600
    r.w.itype,r.w.iname,r.w.iid="none","Eastern Kingdoms",0
    r.w.instGroup=false
    r.party({R.member(1),R.member(2)})
    r.s:event("PLAYER_ENTERING_WORLD",false,false)
    r.s:event("GROUP_LEFT",2)
    r.run()
    check(r.pvp()[1].open==nil,"after the match its group is closed")
    check(#r.groups()==1 and r.groups()[1].id==id and r.groups()[1].open==true and #r.groups()[1].members==2,"the party's group is the same open group")
    check(r.row(G1).days==1 and r.groups()[1].endAt==r.config.time,"no second point; the group's end time moved on")
end

-- Leaving the world inside a match stamps the match group only; outside, the open home group is stamped.
for _,kind in ipairs({"pvp","arena"}) do
    local r=R.boot()
    r.party({R.member(1),R.member(2)})
    r.settle()
    local start=r.config.time
    r.config.time=start+600
    bgRaid(r)
    r.w.itype,r.w.iname,r.w.iid=kind,"Warsong Gulch",489
    r.settle()
    local written=r.pvp()[1].endAt
    r.config.time=r.config.time+90
    r.s:event("PLAYER_LEAVING_WORLD")
    check(r.groups()[1].endAt==start and r.pvp()[1].endAt==r.config.time and r.pvp()[1].endAt>written,"leaving the world in a "..kind.." stamps the match group only")
    r.w.itype,r.w.iname,r.w.iid="none","Eastern Kingdoms",0
    r.party({R.member(1),R.member(2)})
    r.s:event("PLAYER_LEAVING_WORLD")
    check(r.groups()[1].endAt==r.config.time and r.groups()[1].open==true,"leaving outside stamps the open home group")
end

-- A premade that left its home party inside the match: when the match is over and no group is left, the old group ends.
do
    local r=R.boot()
    r.party({R.member(1)})
    r.settle()
    bgRaid(r)
    r.w.itype="pvp"
    r.settle()
    check(r.groups()[1].open==true and r.pvp()[1].open==true,"both groups are open inside the match")
    r.w.itype="none"
    r.w.home,r.w.instGroup,r.w.raid,r.w.members,r.w.units=false,false,false,0,{}
    r.settle()
    check(r.groups()[1].open==nil and r.pvp()[1].open==nil,"no group left afterwards: both end")
end

-- An open home group, then a group the instance queue assembled: nothing is read or written until the home group is back.
do
    local r=R.boot()
    r.party({R.member(1),R.member(2)})
    r.settle()
    local before=R.copy(r.e.WhowhoGroupDB)
    r.dungeon("Deadmines",36)
    r.w.home,r.w.instGroup=false,true
    r.party({R.member(3),R.member(4)})
    r.config.time=r.config.time+60
    local n=r.countReads()
    r.settle()
    check(n.reads==0 and same(r.e.WhowhoGroupDB,before) and r.groups()[1].open==true,"an instance-queue group reads and writes nothing while a home group is open")
    r.w.home,r.w.instGroup=true,false
    r.settle()
    local g=r.groups()
    check(n.reads==4 and r.row(R.guid(3))~=nil and #g==2 and #g[1].members==2 and g[1].open==true and g[2].open==nil and #g[2].members==2,
        "as a home group again, the new lineup is recorded after the stay in a new group; the old one ends")
end

print(string.format("RESULT group-recorder-bg %d passed 0 failed",count))
