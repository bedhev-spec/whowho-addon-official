-- Simulated widgets only: a group member's stored entry, row, detail, Add, search and Clear for a member whose name and class did not change.
-- These cases hold before and after member facts follow the GUID.
local root=arg[1] or "."
local W=dofile(root.."/tests/addon/group_pane_support.lua")(root)
local T=W.T
local check=T.check
local m=W.member
local DAY="2026-12-05"

local function entry(group,guid)
    for _,e in ipairs(group.members) do if e.guid==guid then return e end end
end
local function pvpGroup(c,kind,place,ago,members)
    local at=c.now-ago
    local id=assert(c.store.pvp.begin(3,{kind=kind,place=place},at))
    for _,member in ipairs(members) do assert(c.store.pvp.member(3,id,member,at)) end
    assert(c.store.pvp["end"](3,id,at))
end
local function open(c,name)
    c.e.UIParent:SetSize(1280,800)
    c.p.Toggle()
    c.p.Shell.Layout()
    c.p.Shell.SetSection("encounters")
    c.p.Shell.SetEncountersView(name)
    c.pane=name=="pvp" and c.p.Shell.pvpGroups or c.p.Shell.groups
end
local function search(c,text)
    assert(W.find(c.pane,function(f) return f.kind=="EditBox" end)):SetText(text)
end
local function color(slot) return slot.name.textColor end

-- Store entry: guid, name, class and joinedIn only when the place differs from the group's; a returning member keeps all of it.
do
    local c=W.world()
    local s=c.store
    local id=assert(s.beginGroup(3,{kind="party",place="Westfall"},100))
    check(s.groupMember(3,id,{guid=W.guid(1),name="Ari North",class="MAGE",joinedIn="Westfall"},110)==true,"a new member with a class")
    check(s.groupMember(3,id,{guid=W.guid(2),name="Bea North"},112)==true,"a new member with no class")
    check(s.groupMember(3,id,{guid=W.guid(3),name="Cia North",class="ROGUE",joinedIn="Deadmines"},114)==true,"a late joiner")
    local g=s.groups(3)[1]
    check(#g.members==3 and g.members[1].name=="Ari North" and g.members[1].class=="MAGE" and g.members[1].joinedIn==nil,
        "the first entry holds guid, name and class, no joinedIn at the group's place")
    check(g.members[2].class==nil and g.members[2].joinedIn==nil and g.members[3].joinedIn=="Deadmines" and g.members[3].class=="ROGUE",
        "a classless entry has no class key; a late joiner keeps its place")
    -- Returning member: same facts, one entry, same position, the group end moves.
    check(s.groupMember(3,id,{guid=W.guid(1),name="Ari North",class="MAGE",joinedIn="Elsewhere"},150)==true,"the same member again")
    g=s.groups(3)[1]
    check(#g.members==3 and g.members[1].guid==W.guid(1) and g.members[1].name=="Ari North" and g.members[1].class=="MAGE"
        and g.members[1].joinedIn==nil and g.endAt==150,"one entry, in place, with its first joinedIn, and the group end follows")
    -- A write that carries no class never erases a known one.
    check(s.groupMember(3,id,{guid=W.guid(1),name="Ari North"},160)==true and entry(s.groups(3)[1],W.guid(1)).class=="MAGE",
        "a known class stays when the next write has none")
    check(s.groupMember(3,id,{guid=W.guid(2),name="Bea North"},170)==true and entry(s.groups(3)[1],W.guid(2)).class==nil,
        "a member who never had a class still has none")
end

-- PvP entries are the same shape on their own list; a match writes no player row.
do
    local c=W.world()
    local pvp=c.store.pvp
    local id=assert(pvp.begin(3,{kind="battleground",place="Warsong Gulch"},100))
    check(pvp.member(3,id,{guid=W.guid(1),name="Ari North",class="MAGE"},110)==true and pvp.member(3,id,{guid=W.guid(1),name="Ari North",class="MAGE"},120)==true,
        "a PvP member and its return")
    local g=pvp.groups(3)[1]
    check(#g.members==1 and g.members[1].name=="Ari North" and g.members[1].class=="MAGE" and g.endAt==120,"one PvP entry with name and class")
    check(pvp.noteMember()==false and c.store.player(3,W.guid(1))==nil and #c.store.groups(3)==0,"and no player row, no PvE group")
end

-- Clear: groups and strangers go; the same GUID grouped again after it is a new entry with what is written then.
do
    local c=W.world()
    c.group{kind="party",place="Westfall",ago=600,members={m("Ari North",1,"MAGE")}}
    check(c.store.clear(3)==true and #c.store.groups(3)==0 and c.store.player(3,W.guid(1))==nil,"Clear drops the group and the stranger's row")
    local id=assert(c.store.beginGroup(3,{kind="party",place="Duskwood"},c.now))
    assert(c.store.noteMember(3,{guid=W.guid(1),name="Ari Renamed",class="PRIEST",kind="party",place="Duskwood"},c.now,DAY)~=nil)
    assert(c.store.groupMember(3,id,{guid=W.guid(1),name="Ari Renamed",class="PRIEST"},c.now))
    local e=c.store.groups(3)[1].members[1]
    check(#c.store.groups(3)[1].members==1 and e.name=="Ari Renamed" and e.class=="PRIEST","a member grouped again after Clear starts a fresh entry")
end

-- PvE: a member written twice with the same facts shows once in the row and the detail; Add saves them with the GUID and the last sighting.
do
    local c=W.world()
    local id=assert(c.store.beginGroup(3,{kind="party",place="Westfall"},c.now-900))
    for _,at in ipairs({c.now-900,c.now-300}) do
        assert(c.store.noteMember(3,{guid=W.guid(1),name="Ari North",class="MAGE",level=33,faction="Horde",kind="party",place="Westfall"},at,DAY)~=nil)
        assert(c.store.groupMember(3,id,{guid=W.guid(1),name="Ari North",class="MAGE",joinedIn="Westfall"},at))
    end
    assert(c.store.endGroup(3,id,c.now-300))
    open(c,"group")
    check(#c.slots()==2 and c.words()[2]=="Ari North","one row for the returning member")
    local slot=c.slot("Ari North")
    check(slot.addFriend:IsShown() and slot.addList:IsShown() and not slot.chip:IsShown(),"an unsaved member offers both buttons")
    local want={c.p.NameColor(nil,true,"MAGE")}
    local got=color(slot)
    check(got[1]==want[1] and got[2]==want[2] and got[3]==want[3],"the row name takes the class colour")
    c.press(slot)
    local facts=c.facts()
    check(facts[1]=="Ari North" and facts[2]=="Mage  ·  Level 33  ·  Horde" and facts[3]=="Grouped in: Westfall · 5 min ago",
        "the detail reads the class, the row's level and faction: "..table.concat(facts," | "))
    c.press(slot.addFriend)
    local S=c.p.Shell
    check(S.editor.IsShown() and S.editor.controls.formName:GetText()=="Ari North","Add opens the editor with the name")
    S.editor.controls.formSave:Click()
    local friend=assert(c.p.manual.store.find(3,"Ari North"),"the Friend is saved")
    local last=friend.lastKnown
    check(last and last.guid==W.guid(1) and last.class.value=="MAGE" and last.class.source=="Player menu" and last.class.at==c.now-300
        and last.level==nil,"the Friend carries the GUID and class at the last sighting, no level")
end

-- PvE search: a name hit marks that member once, case-folded; a miss shows nothing; clearing the search restores the list.
do
    local c=W.world()
    c.group{kind="party",place="Westfall",ago=600,members={m("Ari North",1,"MAGE"),m("Bea North",2,"ROGUE")}}
    open(c,"group")
    search(c,"ARI")
    check(#c.slots()==3 and c.slot("Ari North").entry.found and not c.slot("Bea North").entry.found,"a name hit keeps the band and marks the member")
    search(c,"zzz")
    check(#c.slots()==0,"a miss lists nothing")
    search(c,"")
    check(#c.slots()==3,"clearing the search lists the band again")
end

-- PvP: the row, detail and Add use the match entry; with no player row the detail has the class and no level or faction.
do
    local c=W.world()
    pvpGroup(c,"battleground","Warsong Gulch",600,{{guid=W.guid(63),name="Rook Embergale",class="WARRIOR"},{guid=W.guid(64),name="Sable Quickhand"}})
    open(c,"pvp")
    check(c.store.player(3,W.guid(63))==nil,"fixture: no player row")
    c.press(c.band(1))
    local slot=c.slot("Rook Embergale")
    local want={c.p.NameColor(nil,true,"WARRIOR")}
    local got=color(slot)
    check(slot and got[1]==want[1] and got[2]==want[2] and got[3]==want[3],"the PvP row name takes the class colour")
    c.press(slot)
    local facts=c.facts()
    check(facts[1]=="Rook Embergale" and facts[2]=="Warrior" and facts[3]=="Grouped in: Warsong Gulch · 10 min ago",
        "the PvP detail has the class only: "..table.concat(facts," | "))
    c.press(c.slot("Sable Quickhand"))
    facts=c.facts()
    check(facts[1]=="Sable Quickhand" and facts[2]=="Grouped in: Warsong Gulch · 10 min ago","a classless PvP member has no class text")
    search(c,"rook")
    check(c.slot("Rook Embergale").entry.found and not c.slot("Sable Quickhand").entry.found,"a name hit marks the PvP member")
    search(c,"")
    c.press(c.slot("Rook Embergale").addFriend)
    local S=c.p.Shell
    S.editor.controls.formSave:Click()
    local friend=assert(c.p.manual.store.find(3,"Rook Embergale"),"the PvP member is saved")
    check(friend.lastKnown.guid==W.guid(63) and friend.lastKnown.class.value=="WARRIOR" and friend.lastKnown.class.at==c.now-600
        and friend.lastKnown.faction==nil,"Add carries the GUID and class, dated by the match end, and no faction")
end

-- Clear list in the pane: the PvE confirm empties the list; the same player grouped later shows under the new group.
do
    local c=W.world()
    c.group{kind="party",place="Westfall",ago=600,members={m("Ari North",1,"MAGE")}}
    open(c,"group")
    assert(c.button("Clear list")):Click()
    local dialog=assert(c.e.WhowhoGroupClearDialog)
    assert(W.find(dialog,function(f) return f.kind=="Button" and f.label:GetText()=="Clear list" end)):Click()
    check(#c.slots()==0 and #c.store.groups(3)==0,"the confirmed Clear empties the list")
    c.group{kind="party",place="Duskwood",ago=60,members={m("Ari North",1,"PRIEST")}}
    c.pane:Refresh()
    c.press(c.slot("Ari North"))
    check(c.facts()[2]=="Priest  ·  Level 60  ·  Alliance","a member grouped again after Clear shows the new facts: "..table.concat(c.facts()," | "))
end

print(string.format("RESULT group-member-facts %d passed",T.count()))
