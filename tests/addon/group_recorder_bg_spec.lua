-- Group recorder battleground rule: nothing is read or written in a battleground or arena, nor for a group
-- the instance queue assembled. Simulated; no client proof.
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

-- Solo queue: a raid that exists only in the instance category, type pvp. Nothing happens, before or after.
do
    local r=R.boot()
    local n=r.countReads()
    local sig=r.countSignal()
    bgRaid(r)
    r.w.home,r.w.instGroup,r.w.itype,r.w.iname,r.w.iid=false,true,"pvp","Warsong Gulch",489
    local before=R.copy(r.e.WhowhoGroupDB)
    r.s:event("PLAYER_ENTERING_WORLD",false,false)
    for _=1,5 do r.fire() end
    r.run()
    r.s:event("GROUP_LEFT",2)
    r.run()
    check(n.reads==0 and sig.emits==0,"a solo-queue battleground reads nothing and emits nothing")
    check(same(r.e.WhowhoGroupDB,before) and #r.groups()==0,"and writes nothing")
    r.w.itype,r.w.iname,r.w.iid="none","Eastern Kingdoms",0
    r.w.home,r.w.instGroup,r.w.raid,r.w.members,r.w.units=false,false,false,0,{}
    r.settle()
    check(n.reads==0 and same(r.e.WhowhoGroupDB,before),"after leaving, with no group, nothing is written")
end

-- An arena is a battleground too.
do
    local r=R.boot()
    local n=r.countReads()
    r.party({R.member(1),R.member(2)})
    r.w.itype,r.w.iname,r.w.iid="arena","Nagrand Arena",559
    r.settle()
    check(n.reads==0 and #r.groups()==0 and r.row(G1)==nil,"an arena reads and writes nothing even in a home party")
    r.w.itype,r.w.iname,r.w.iid="none","Eastern Kingdoms",0
    r.settle()
    check(#r.groups()==1 and r.row(G1)~=nil,"once outside, the party is recorded")
end

-- A group the instance queue assembled (no home group) is skipped outside a battleground too, type unknown included.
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
    check(n.reads==4 and #r.groups()==1 and r.row(G1).playedIn[1].id==36,"the same group as a home group is recorded: read when it appears, again at 120 s")
end

-- A premade party: recorded outside, nothing inside the battleground, recorded again after, in the same group.
do
    local r=R.boot()
    local sig=r.countSignal()
    r.party({R.member(1),R.member(2)})
    r.settle()
    local id=r.groups()[1].id
    check(#r.groups()==1 and r.row(G1)~=nil and sig.emits==1,"fixture: the party was recorded outside")
    r.config.time=r.config.time+100
    local n=r.countReads()
    bgRaid(r)
    r.w.home,r.w.instGroup,r.w.itype,r.w.iname,r.w.iid=true,true,"pvp","Warsong Gulch",489
    r.s:event("PLAYER_ENTERING_WORLD",false,false)
    r.fire(); r.fire()
    r.run()
    check(n.reads==0,"inside the battleground nothing is read")
    local inside=R.copy(r.e.WhowhoGroupDB)
    r.s:event("GROUP_LEFT",1)
    r.run()
    check(same(r.e.WhowhoGroupDB,inside) and r.groups()[1].open==true,"a leave event inside a battleground ends nothing")
    r.config.time=r.config.time+600
    r.w.itype,r.w.iname,r.w.iid="none","Eastern Kingdoms",0
    r.w.instGroup=false
    r.party({R.member(1),R.member(2)})
    r.s:event("GROUP_LEFT",2)
    r.run()
    check(n.reads==2 and sig.emits==1,"after the battleground the party is read again")
    check(#r.groups()==1 and r.groups()[1].id==id and r.groups()[1].open==true and #r.groups()[1].members==2,"it is still the same open group")
    check(r.row(G1).days==1 and r.groups()[1].endAt==r.config.time,"no second point; the group's end time moved on")
end

-- Leaving the world inside a battleground or arena writes nothing; outside, the open group is stamped again.
for _,kind in ipairs({"pvp","arena"}) do
    local r=R.boot()
    r.party({R.member(1),R.member(2)})
    r.settle()
    local start=r.config.time
    r.config.time=start+600
    bgRaid(r)
    r.w.itype,r.w.iname,r.w.iid=kind,"Warsong Gulch",489
    local before=R.copy(r.e.WhowhoGroupDB)
    r.s:event("PLAYER_LEAVING_WORLD")
    check(same(r.e.WhowhoGroupDB,before) and r.groups()[1].endAt==start,"leaving the world in a "..kind.." writes nothing")
    r.w.itype,r.w.iname,r.w.iid="none","Eastern Kingdoms",0
    r.s:event("PLAYER_LEAVING_WORLD")
    check(r.groups()[1].endAt==start+600 and r.groups()[1].open==true,"leaving outside stamps the open group")
end

-- A premade that left its home party inside the battleground: the empty roster after it ends the group.
do
    local r=R.boot()
    r.party({R.member(1)})
    r.settle()
    bgRaid(r)
    r.w.itype="pvp"
    r.settle()
    check(r.groups()[1].open==true,"still open inside the battleground")
    r.w.itype="none"
    r.w.home,r.w.instGroup,r.w.raid,r.w.members,r.w.units=false,false,false,0,{}
    r.settle()
    check(r.groups()[1].open==nil,"no group left afterwards: the old one ends")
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
        "as a home group again, the new lineup is recorded after 120 s in a new group; the old one ends")
end

print(string.format("RESULT group-recorder-bg %d passed 0 failed",count))
