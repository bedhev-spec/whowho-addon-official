-- Group recorder -> store: the member entry and the player row a read writes, for members whose name and class do not change.
-- Holds before and after member facts follow the GUID. Simulated reads; no client proof.
local root=arg[1] or "."
local R=dofile(root.."/tests/addon/group_recorder_support.lua")(root)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local G1,G2=R.guid(1),R.guid(2)
local function entry(group,guid)
    for _,e in ipairs(group.members) do if e.guid==guid then return e end end
end

-- A new member: the group entry and the player row carry the same name and class; a classless member has no class key.
do
    local r=R.boot()
    r.party({R.member(1),R.member(2,{class=false})})
    r.settle()
    local g=r.groups()[1]
    local one,two=entry(g,G1),entry(g,G2)
    check(#g.members==2 and one and one.name=="Ari North" and one.class=="MAGE" and one.joinedIn==nil,"the entry holds name and class")
    check(r.row(G1).name=="Ari North" and r.row(G1).class=="MAGE","and the player row the same")
    check(two and two.name=="Bea North" and two.class==nil and r.row(G2) and r.row(G2).name=="Bea North" and r.row(G2).class==nil,
        "an unreadable class is written as no class, and the member is still recorded")
end

-- A returning member (same facts, read again): one entry, nothing changed, the class kept.
do
    local r=R.boot()
    r.party({R.member(1),R.member(2)})
    r.settle()
    r.config.time=r.config.time+60
    r.settle()
    local g=r.groups()[1]
    check(#g.members==2 and entry(g,G1).name=="Ari North" and entry(g,G1).class=="MAGE" and #r.groups()==1,"a second read adds no entry")
    check(r.row(G1).name=="Ari North" and r.row(G1).class=="MAGE" and r.row(G1).days==1,"and no second day point")
    -- A later read that cannot see the class keeps the one recorded.
    r.w.units.party1.class=false
    r.config.time=r.config.time+60
    r.settle()
    check(entry(r.groups()[1],G1).class=="MAGE" and r.row(G1).class=="MAGE","a read with no class keeps the recorded class")
end

-- The match lane writes the same entry on the PvP list and no player row.
do
    local r=R.boot()
    r.w.home,r.w.instGroup,r.w.itype,r.w.iname,r.w.iid=false,true,"pvp","Warsong Gulch",489
    r.raid({R.member(1),R.member(2)})
    r.settle()
    local g=r.pvp()[1]
    check(g and #g.members==2 and entry(g,G1).name=="Ari North" and entry(g,G1).class=="MAGE","a match entry holds name and class")
    check(r.row(G1)==nil and #r.groups()==0,"and no player row, no PvE group")
end

-- A class unreadable at the first read and readable at the next fills the entry and the row; a rename shows in both.
do
    local r=R.boot()
    r.party({R.member(1,{class=false}),R.member(2)})
    r.settle()
    check(entry(r.groups()[1],G1).class==nil,"fixture: the first read has no class")
    r.w.units.party1.class="MAGE"
    r.config.time=r.config.time+60
    r.settle()
    check(entry(r.groups()[1],G1).class=="MAGE" and r.row(G1).class=="MAGE","a later readable class fills the entry and the row")
    r.w.units.party2.name="Bea Renamed"
    r.config.time=r.config.time+60
    r.settle()
    local g=r.groups()[1]
    check(#g.members==2 and entry(g,G2).name=="Bea Renamed" and r.row(G2).name=="Bea Renamed" and #r.groups()==1,
        "a rename between reads shows in the entry and the row, in the same group")
end

print(string.format("RESULT group-member-recorder %d passed",count))
