-- Simulated widgets only: a group member's name and class follow the GUID. The store refreshes a known entry; the pane shows the PvE player row's
-- current facts (name, class, level, faction), and a match only its own entry's.
local root=arg[1] or "."
local W=dofile(root.."/tests/addon/group_pane_support.lua")(root)
local T=W.T
local check=T.check
local m=W.member
local DAY="2026-12-05"

local function entry(group,guid)
    for _,e in ipairs(group.members) do if e.guid==guid then return e end end
end
-- One read of a member: the player row and the group entry, as the recorder writes them.
local function put(c,id,at,info)
    assert(c.store.noteMember(3,{guid=info.guid,name=info.name,class=info.class,level=info.level,faction=info.faction,kind="party",
        place="Westfall"},at,DAY)~=nil)
    assert(c.store.groupMember(3,id,{guid=info.guid,name=info.name,class=info.class,joinedIn="Westfall"},at))
end
local function open(c,name)
    c.e.UIParent:SetSize(1280,800)
    c.p.Toggle()
    c.p.Shell.Layout()
    c.p.Shell.SetSection("encounters")
    c.p.Shell.SetEncountersView(name)
    c.pane=name=="pvp" and c.p.Shell.pvpGroups or c.p.Shell.groups
end
local function color(slot) return slot.name.textColor end
local function same(a,b) return a[1]==b[1] and a[2]==b[2] and a[3]==b[3] end
local function save(c)
    c.p.Shell.editor.controls.formSave:Click()
end

-- Store: a known member's class is filled when it was unreadable, and never replaced by a missing or unreadable one.
do
    local c=W.world()
    local s=c.store
    local id=assert(s.beginGroup(3,{kind="party",place="Westfall"},100))
    check(s.groupMember(3,id,{guid=W.guid(1),name="Ari North"},110) and entry(s.groups(3)[1],W.guid(1)).class==nil,"first write: no class")
    check(s.groupMember(3,id,{guid=W.guid(1),name="Ari North",class="MAGE"},120) and entry(s.groups(3)[1],W.guid(1)).class=="MAGE",
        "a later readable class fills the entry")
    for _,bad in ipairs({false,"",{},12,string.rep("x",33)}) do
        check(s.groupMember(3,id,{guid=W.guid(1),name="Ari North",class=bad},130)==true and entry(s.groups(3)[1],W.guid(1)).class=="MAGE",
            "an unreadable class ("..type(bad)..") keeps the known one")
    end
    check(s.groupMember(3,id,{guid=W.guid(1),name="Ari North"},140) and entry(s.groups(3)[1],W.guid(1)).class=="MAGE","a missing class keeps it")
    check(#s.groups(3)[1].members==1 and s.groups(3)[1].endAt==140,"still one entry, and the group end follows")
end

-- Store: a rename between writes reaches the entry, in place; a refused write renames nothing.
do
    local c=W.world()
    local s=c.store
    local id=assert(s.beginGroup(3,{kind="party",place="Westfall"},100))
    assert(s.groupMember(3,id,{guid=W.guid(1),name="Ari North",class="MAGE"},110))
    assert(s.groupMember(3,id,{guid=W.guid(2),name="Bea North",class="ROGUE",joinedIn="Deadmines"},112))
    check(s.groupMember(3,id,{guid=W.guid(1),name="Ari Renamed",class="MAGE"},120)==true,"the same GUID under a new name")
    local g=s.groups(3)[1]
    check(#g.members==2 and g.members[1].guid==W.guid(1) and g.members[1].name=="Ari Renamed" and g.members[2].name=="Bea North"
        and g.members[2].joinedIn=="Deadmines","the entry takes the new name in place; the others and joinedIn stay")
    check(s.groupMember(3,id,{guid=W.guid(1),name="Ari"},130)==false and s.groups(3)[1].members[1].name=="Ari Renamed",
        "a one-part name is refused and renames nothing")
    check(s.groupMember(3,id+1,{guid=W.guid(1),name="Ari Other"},130)==false and s.groups(3)[1].members[1].name=="Ari Renamed",
        "a write to another group renames nothing")
    -- The same on the PvP list.
    local pvp=s.pvp
    local pid=assert(pvp.begin(3,{kind="battleground",place="Warsong Gulch"},200))
    assert(pvp.member(3,pid,{guid=W.guid(1),name="Ari North"},210))
    assert(pvp.member(3,pid,{guid=W.guid(1),name="Ari Renamed",class="MAGE"},220))
    local e=pvp.groups(3)[1].members[1]
    check(#pvp.groups(3)[1].members==1 and e.name=="Ari Renamed" and e.class=="MAGE","a PvP entry takes the new name and a later class")
end

-- PvE: a class unreadable at first and readable later shows in the row, the detail and Add.
do
    local c=W.world()
    local id=assert(c.store.beginGroup(3,{kind="party",place="Westfall"},c.now-900))
    put(c,id,c.now-900,{guid=W.guid(1),name="Ari North"})
    put(c,id,c.now-300,{guid=W.guid(1),name="Ari North",class="MAGE",level=33,faction="Horde"})
    assert(c.store.endGroup(3,id,c.now-300))
    open(c,"group")
    local slot=c.slot("Ari North")
    check(same(color(slot),{c.p.NameColor(nil,true,"MAGE")}),"the row takes the class colour")
    c.press(slot)
    check(c.facts()[2]=="Mage  ·  Level 33  ·  Horde","the detail names the class: "..table.concat(c.facts()," | "))
    c.press(slot.addList)
    c.p.Shell.editor.controls.reasonOptions.other:Click()
    save(c)
    local listed=assert(c.p.manual.store.find(3,"Ari North"),"saved")
    check((listed.lastKnown.class or {}).value=="MAGE","Add carries the class")
end

-- PvE: a rename between writes shows the new name in the row, the detail and Add; the save sticks to the GUID and the chip follows.
do
    local c=W.world()
    local id=assert(c.store.beginGroup(3,{kind="party",place="Westfall"},c.now-900))
    put(c,id,c.now-900,{guid=W.guid(1),name="Ari North",class="MAGE"})
    put(c,id,c.now-300,{guid=W.guid(1),name="Ari Renamed",class="MAGE"})
    assert(c.store.endGroup(3,id,c.now-300))
    open(c,"group")
    check(#c.slots()==2 and c.words()[2]=="Ari Renamed" and not c.slot("Ari North"),"the row shows the new name, once")
    c.press(c.slot("Ari Renamed"))
    check(c.facts()[1]=="Ari Renamed","the detail shows the new name")
    c.press(c.slot("Ari Renamed").addFriend)
    check(c.p.Shell.editor.IsShown() and c.p.Shell.editor.controls.formName:GetText()=="Ari Renamed","Add opens with the new name")
    save(c)
    local friend=assert(c.p.manual.store.find(3,"Ari Renamed"),"the Friend is saved under the new name")
    check(friend.lastKnown.guid==W.guid(1) and (friend.lastKnown.class or {}).value=="MAGE" and not c.p.manual.store.find(3,"Ari North"),
        "with the GUID and class, and not under the old one")
    c.p.Shell.SetSection("encounters")
    c.p.Shell.SetEncountersView("group")
    local saved=c.slot("Ari Renamed")
    check(saved.chip:IsShown() and saved.chip.caption:GetText()=="Friend" and not saved.addFriend:IsShown() and not saved.addList:IsShown(),
        "the row then shows the Friend chip, no conflict")
end

-- PvE: an older group whose entry holds the old name shows the current name from the player row; a row name that is not a full name is ignored.
do
    local c=W.world()
    local old=assert(c.store.beginGroup(3,{kind="party",place="Westfall"},c.now-7200))
    put(c,old,c.now-7200,{guid=W.guid(1),name="Ari North",class="MAGE",level=30,faction="Horde"})
    assert(c.store.endGroup(3,old,c.now-7200))
    local new=assert(c.store.beginGroup(3,{kind="party",place="Duskwood"},c.now-600))
    put(c,new,c.now-600,{guid=W.guid(1),name="Ari Renamed",class="MAGE",level=31,faction="Horde"})
    assert(c.store.endGroup(3,new,c.now-600))
    check(entry(c.store.groups(3)[2],W.guid(1)).name=="Ari North","fixture: the older entry keeps the old name")
    open(c,"group")
    check(c.words()[2]=="Ari Renamed","the newest group shows the current name")
    c.pane:Refresh()
    c.press(c.tab("Recent"))
    local row=c.words()
    check(row[1]:find("Westfall",1,true) and row[2]=="Ari Renamed","the older group's member shows the current name too: "..table.concat(row," | "))
    c.press(c.slot("Ari Renamed"))
    check(c.facts()[1]=="Ari Renamed" and c.facts()[2]=="Mage  ·  Level 31  ·  Horde","and the current level: "..table.concat(c.facts()," | "))
    c.e.WhowhoGroupDB.regions[3].players[W.guid(1)].name="Ari"
    c.pane:Refresh()
    check(c.words()[2]=="Ari North","a row name that is not complete falls back to the entry's")
end

-- PvE Add: the date is the row's last sighting, not the group end, and the faction and role come from the row; no level.
do
    local c=W.world()
    local id=assert(c.store.beginGroup(3,{kind="party",place="Westfall"},c.now-900))
    put(c,id,c.now-900,{guid=W.guid(1),name="Ari North",class="MAGE",level=33,faction="Horde"})
    assert(c.store.endGroup(3,id,c.now-800))
    assert(c.store.noteMember(3,{guid=W.guid(1),name="Ari North",class="MAGE",level=34,faction="Horde",role="HEALER"},c.now-60,DAY)~=nil)
    local row=c.store.player(3,W.guid(1))
    check(row.lastAt==c.now-60 and c.store.groups(3)[1].endAt==c.now-800,"fixture: the row's sighting differs from the group end")
    open(c,"group")
    c.press(c.slot("Ari North").addList)
    c.p.Shell.editor.controls.reasonOptions.other:Click()
    save(c)
    local known=assert(c.p.manual.store.find(3,"Ari North"),"saved").lastKnown
    check((known.class or {}).at==c.now-60 and known.faction and known.faction.value=="Horde" and known.faction.at==c.now-60 and known.level==nil,
        "the Blacklist entry carries class and faction at the row's sighting, and no level")
    local c2=W.world()
    local id2=assert(c2.store.beginGroup(3,{kind="party",place="Westfall"},c2.now-900))
    put(c2,id2,c2.now-900,{guid=W.guid(2),name="Bea North",class="ROGUE"})
    assert(c2.store.noteMember(3,{guid=W.guid(2),name="Bea North",class="ROGUE",role="TANK"},c2.now-60,DAY)~=nil)
    open(c2,"group")
    c2.press(c2.slot("Bea North").addFriend)
    local editor=c2.p.Shell.editor
    local role
    for name,button in pairs(editor.controls.roleOptions) do if button.selected then role=name end end
    check(role=="TANK","a Friend Add preselects the row's role")
end

-- PvP: the detail shows the match entry's facts only, though the GUID has a PvE row with a level and a faction; Add keeps the class from the match.
do
    local c=W.world()
    local id=assert(c.store.beginGroup(3,{kind="party",place="Westfall"},c.now-3000))
    put(c,id,c.now-3000,{guid=W.guid(63),name="Rook Pveold",class="ROGUE",level=40,faction="Horde"})
    assert(c.store.endGroup(3,id,c.now-3000))
    local pid=assert(c.store.pvp.begin(3,{kind="battleground",place="Warsong Gulch"},c.now-600))
    assert(c.store.pvp.member(3,pid,{guid=W.guid(63),name="Rook Embergale",class="WARRIOR"},c.now-600))
    assert(c.store.pvp["end"](3,pid,c.now-600))
    open(c,"pvp")
    c.press(c.band(1))
    local slot=c.slot("Rook Embergale")
    check(slot and not c.slot("Rook Pveold") and same(color(slot),{c.p.NameColor(nil,true,"WARRIOR")}),"the row shows the match name and class")
    c.press(slot)
    local facts=c.facts()
    check(facts[1]=="Rook Embergale" and facts[2]=="Warrior" and facts[3]=="Grouped in: Warsong Gulch · 10 min ago",
        "the PvP detail has no PvE level or faction: "..table.concat(facts," | "))
    c.press(slot.addFriend)
    save(c)
    local friend=assert(c.p.manual.store.find(3,"Rook Embergale"),"saved under the match name")
    check((friend.lastKnown.class or {}).value=="WARRIOR" and (friend.lastKnown.class or {}).at==c.now-600 and friend.lastKnown.guid==W.guid(63),
        "Add carries the match class, dated by the match end")
end

-- Two groups of one GUID, renamed between them: the older entry keeps the old name, the row shows the current one.
local function renamedWorld()
    local c=W.world()
    local old=assert(c.store.beginGroup(3,{kind="party",place="Westfall"},c.now-7200))
    put(c,old,c.now-7200,{guid=W.guid(1),name="Ari North",class="MAGE"})
    assert(c.store.endGroup(3,old,c.now-7200))
    local new=assert(c.store.beginGroup(3,{kind="party",place="Duskwood"},c.now-600))
    put(c,new,c.now-600,{guid=W.guid(1),name="Ari Renamed",class="MAGE"})
    assert(c.store.endGroup(3,new,c.now-600))
    check(entry(c.store.groups(3)[2],W.guid(1)).name=="Ari North","fixture: the older entry keeps the old name")
    open(c,"group")
    return c
end

-- Search agrees with the screen: the current name marks the older group's row; the old name marks nothing.
do
    local c=renamedWorld()
    local box=assert(W.find(c.pane,function(f) return f.kind=="EditBox" end))
    box:SetText("renamed")
    local marked=0
    for _,caption in ipairs({"Last hour","Recent"}) do
        c.tab(caption):Click()
        local slot=c.slot("Ari Renamed")
        check(slot and slot.entry.found,"the current name marks the row in "..caption)
        marked=marked+1
    end
    check(marked==2,"both groups' rows are marked")
    box:SetText("north")
    check(#c.slots()==0,"the old name matches no row: "..table.concat(c.words()," | "))
    box:SetText("")
    check(c.p.GroupModel.build({{id=1,kind="party",place="Westfall",endAt=10,played={},members={{guid=W.guid(1),name="Ari North"}}}},20,"renamed",{},
        function() return "Ari Renamed" end)[1][2].found==true,"the model takes the name source")
end

-- Add checks the saved state by the name on screen: a name-only Friend under the old name does not stop Add for the renamed row.
do
    local c=renamedWorld()
    c.s:add("Ari North",nil,nil,"friend")
    c.pane:Refresh()
    c.tab("Recent"):Click()
    local slot=c.slot("Ari Renamed")
    check(slot and slot.addFriend:IsShown() and not slot.chip:IsShown(),"the row offers Add for the current name")
    c.press(slot.addFriend)
    check(c.p.Shell.editor.IsShown() and c.p.Shell.editor.controls.formName:GetText()=="Ari Renamed","Add opens the editor with the current name")
end

-- Store: a known member's write says whether the entry changed.
do
    local c=W.world()
    local s=c.store
    local id=assert(s.beginGroup(3,{kind="party",place="Westfall"},100))
    local ok,changed=s.groupMember(3,id,{guid=W.guid(1),name="Ari North"},110)
    check(ok==true and not changed,"a new member reports no update (the caller knows it is new)")
    ok,changed=s.groupMember(3,id,{guid=W.guid(1),name="Ari North"},120)
    check(ok==true and changed==false,"an identical write changes nothing")
    ok,changed=s.groupMember(3,id,{guid=W.guid(1),name="Ari Renamed"},130)
    check(ok==true and changed==true,"a rename changes the entry")
    ok,changed=s.groupMember(3,id,{guid=W.guid(1),name="Ari Renamed",class="MAGE"},140)
    check(ok==true and changed==true,"a class fill changes it")
    ok,changed=s.groupMember(3,id,{guid=W.guid(1),name="Ari Renamed",class="MAGE"},150)
    check(ok==true and changed==false,"the same class again changes nothing")
    ok,changed=s.groupMember(3,id,{guid=W.guid(1),name="Ari Renamed"},160)
    check(ok==true and changed==false,"a missing class changes nothing")
    ok,changed=s.groupMember(3,id,{guid=W.guid(1),name="Ari"},170)
    check(ok==false and not changed,"a refused write changes nothing")
end

-- One refresh reads each GUID's player row once, in a PvE search (name hits, rows, detail) and in the PvP view.
do
    local c=W.world()
    for g=1,3 do
        local members={m("Ari North",1,"MAGE"),m("Bea North",2,"MAGE"),m("Cia North",3,"MAGE")}
        c.group{kind="party",place="Place"..g,ago=g*60,members=members}
    end
    open(c,"group")
    local box=assert(W.find(c.pane,function(f) return f.kind=="EditBox" end))
    local reads=0
    local real=c.store.player
    c.store.player=function(...) reads=reads+1; return real(...) end
    box:SetText("north")
    check(reads<=3 and reads>0 and c.slot("Ari North").entry.found,"a search refresh reads each GUID's row once: "..reads.." reads for 3 GUIDs")
    reads=0
    c.pane:Refresh()
    check(reads<=3,"and a plain refresh too: "..reads)
    c.press(c.slot("Bea North"))
    reads=0
    c.pane:Refresh()
    check(reads<=3,"also with a selection and its detail: "..reads)
    c.store.player=real
end
do
    local c=W.world()
    for g=1,3 do
        local pid=assert(c.store.pvp.begin(3,{kind="battleground",place="Gulch"..g},c.now-g*60))
        for n,name in ipairs({"Ari North","Bea North","Cia North"}) do assert(c.store.pvp.member(3,pid,{guid=W.guid(n),name=name,class="MAGE"},c.now-g*60)) end
        assert(c.store.pvp["end"](3,pid,c.now-g*60))
    end
    open(c,"pvp")
    local box=assert(W.find(c.pane,function(f) return f.kind=="EditBox" end))
    local reads=0
    local real=c.store.player
    c.store.player=function(...) reads=reads+1; return real(...) end
    box:SetText("zzz")
    check(#c.slots()==0 and reads==0,"a PvP search that matches nothing reads no player row: "..reads)
    box:SetText("north")
    check(reads<=3 and c.slot("Ari North").entry.found,"a PvP search refresh reads each GUID's row once: "..reads.." reads for 3 GUIDs")
    reads=0
    c.pane:Refresh()
    check(reads<=3,"and a plain PvP refresh too: "..reads)
    c.store.player=real
end

-- PvP Add saves the current identity: the PvE row's name when it was seen after the match; the match name when it was not.
do
    local c=W.world()
    local function pvpGroup(guid,name,ago,rowName,rowAt)
        local pid=assert(c.store.pvp.begin(3,{kind="battleground",place="Warsong Gulch"},c.now-ago))
        assert(c.store.pvp.member(3,pid,{guid=guid,name=name,class="WARRIOR"},c.now-ago))
        assert(c.store.pvp["end"](3,pid,c.now-ago))
        assert(c.store.noteMember(3,{guid=guid,name=rowName,class="WARRIOR",kind="party",place="Westfall"},rowAt,DAY)~=nil)
    end
    -- Newer row: renamed after the match.
    pvpGroup(W.guid(63),"Rook Old",900,"Rook New",c.now-60)
    open(c,"pvp")
    c.press(c.band(1))
    local slot=c.slot("Rook Old")
    check(slot and not c.slot("Rook New"),"the PvP row still shows the match name")
    c.press(slot.addFriend)
    check(c.p.Shell.editor.IsShown() and c.p.Shell.editor.controls.formName:GetText()=="Rook New","Add opens the editor with the current name")
    save(c)
    local friend=assert(c.p.manual.store.find(3,"Rook New"),"the Friend is saved under the current name")
    check(friend.lastKnown.guid==W.guid(63) and not c.p.manual.store.find(3,"Rook Old"),"with the GUID, and not under the match name")
    c.p.Shell.SetSection("encounters")
    c.p.Shell.SetEncountersView("pvp")
    check(c.slot("Rook Old").chip:IsShown() and c.slot("Rook Old").chip.caption:GetText()=="Friend" and not c.slot("Rook Old").addFriend:IsShown(),
        "the PvP row then shows the Friend chip, no conflict")
end
do
    local c=W.world()
    local pid=assert(c.store.pvp.begin(3,{kind="battleground",place="Warsong Gulch"},c.now-900))
    assert(c.store.pvp.member(3,pid,{guid=W.guid(64),name="Sable Old",class="HUNTER"},c.now-900))
    assert(c.store.pvp["end"](3,pid,c.now-900))
    assert(c.store.noteMember(3,{guid=W.guid(64),name="Sable New",class="HUNTER",kind="party",place="Westfall"},c.now-900,DAY)~=nil)
    open(c,"pvp")
    c.press(c.band(1))
    c.press(c.slot("Sable Old").addFriend)
    check(c.p.Shell.editor.IsShown() and c.p.Shell.editor.controls.formName:GetText()=="Sable Old",
        "a row seen no later than the match end does not override the match name")
end

-- A PvE row name that is not a full name never reaches a PvP row, Add or the saved check: the match entry's name stays.
do
    local c=W.world()
    local pid=assert(c.store.pvp.begin(3,{kind="battleground",place="Warsong Gulch"},c.now-900))
    assert(c.store.pvp.member(3,pid,{guid=W.guid(63),name="Rook Embergale",class="WARRIOR"},c.now-900))
    assert(c.store.pvp["end"](3,pid,c.now-900))
    assert(c.store.noteMember(3,{guid=W.guid(63),name="Rook Newname",class="WARRIOR",kind="party",place="Westfall"},c.now-60,DAY)~=nil)
    c.e.WhowhoGroupDB.regions[3].players[W.guid(63)].name="Rook"
    open(c,"pvp")
    c.press(c.band(1))
    local slot=c.slot("Rook Embergale")
    check(slot and not c.slot("Rook"),"the row keeps the match name")
    c.press(slot.addFriend)
    check(c.p.Shell.editor.IsShown() and c.p.Shell.editor.controls.formName:GetText()=="Rook Embergale","Add opens with the match name, not the one-part name")
    save(c)
    check(c.p.manual.store.find(3,"Rook Embergale") and not c.p.manual.store.find(3,"Rook"),"and saves it under the match name")
    c.p.Shell.SetSection("encounters")
    c.p.Shell.SetEncountersView("pvp")
    check(c.slot("Rook Embergale").chip:IsShown() and c.slot("Rook Embergale").chip.caption:GetText()=="Friend","the row then shows the chip")
end

-- PvE: the player row's class (newer than the entry's) colours the row and names the class in the detail.
do
    local c=W.world()
    local id=assert(c.store.beginGroup(3,{kind="party",place="Westfall"},c.now-900))
    put(c,id,c.now-900,{guid=W.guid(1),name="Ari North",class="MAGE",level=33,faction="Horde"})
    assert(c.store.endGroup(3,id,c.now-900))
    assert(c.store.noteMember(3,{guid=W.guid(1),name="Ari North",class="PRIEST",level=34,faction="Horde",kind="party",place="Westfall"},c.now-60,DAY)~=nil)
    check(entry(c.store.groups(3)[1],W.guid(1)).class=="MAGE","fixture: the entry class is older")
    open(c,"group")
    local slot=c.slot("Ari North")
    check(same(color(slot),{c.p.NameColor(nil,true,"PRIEST")}) and not same(color(slot),{c.p.NameColor(nil,true,"MAGE")}),"the row colour follows the row's class")
    c.press(slot)
    check(c.facts()[2]=="Priest  ·  Level 34  ·  Horde","the detail follows the row's class and level: "..table.concat(c.facts()," | "))
    -- A row level that is not a whole number from 1 to 999 is not shown.
    local row=c.e.WhowhoGroupDB.regions[3].players[W.guid(1)]
    for _,bad in ipairs({0,1000,12.5,-3}) do
        row.level=bad
        c.pane:Refresh()
        check(c.facts()[2]=="Priest  ·  Horde","a row level of "..bad.." is not shown: "..table.concat(c.facts()," | "))
    end
    for _,good in ipairs({1,999}) do
        row.level=good
        c.pane:Refresh()
        check(c.facts()[2]=="Priest  ·  Level "..good.."  ·  Horde","a row level of "..good.." is shown")
    end
end

-- After a rename the detail chip follows the current name: a Friend saved under it shows in the detail, not a conflict.
do
    local c=renamedWorld()
    c.s:add("Ari Renamed",W.guid(1),nil,"friend")
    c.pane:Refresh()
    c.tab("Recent"):Click()
    local slot=c.slot("Ari Renamed")
    check(slot and slot.chip:IsShown() and slot.chip.caption:GetText()=="Friend","the row shows the Friend chip")
    c.press(slot)
    local facts=c.facts()
    check(c.has(facts,"Friend") and not c.has(facts,"Add friend") and not c.has(facts,"Add to Blacklist"),
        "the detail shows the Friend chip and no Add button: "..table.concat(facts," | "))
end

-- A player saved under the old name and seen under a new one is that saved player: the GUID decides, so the chip shows and Add is hidden.
for _,kind in ipairs({"friend","blacklist"}) do
    local caption=kind=="friend" and "Friend" or "Blacklist"
    local function noAdd(c,slot,where)
        check(slot and slot.chip:IsShown() and slot.chip.caption:GetText()==caption and not slot.addFriend:IsShown() and not slot.addList:IsShown(),
            where.." row: the "..caption.." chip, no Add button")
        c.press(slot)
        local facts=c.facts()
        check(c.has(facts,caption) and not c.has(facts,"Add friend") and not c.has(facts,"Add to Blacklist"),
            where.." detail: the "..caption.." chip, no Add button: "..table.concat(facts," | "))
    end
    local c=W.world()
    local id=assert(c.store.beginGroup(3,{kind="party",place="Westfall"},c.now-900))
    put(c,id,c.now-300,{guid=W.guid(1),name="Ari Renamed",class="MAGE"})
    assert(c.store.endGroup(3,id,c.now-300))
    c.s:add("Ari North",W.guid(1),nil,kind)
    open(c,"group")
    noAdd(c,c.slot("Ari Renamed"),"PvE "..kind)
    local d=W.world()
    local pid=assert(d.store.pvp.begin(3,{kind="battleground",place="Warsong Gulch"},d.now-900))
    assert(d.store.pvp.member(3,pid,{guid=W.guid(1),name="Ari Renamed",class="MAGE"},d.now-900))
    assert(d.store.pvp["end"](3,pid,d.now-900))
    d.s:add("Ari North",W.guid(1),nil,kind)
    open(d,"pvp")
    d.press(d.band(1))
    noAdd(d,d.slot("Ari Renamed"),"PvP "..kind)
    -- A stale Add press (either button) on a row drawn before the save opens nothing: the check and the action agree.
    for _,button in ipairs({"addFriend","addList"}) do
        local e=W.world()
        local eid=assert(e.store.beginGroup(3,{kind="party",place="Westfall"},e.now-900))
        put(e,eid,e.now-300,{guid=W.guid(1),name="Ari Renamed",class="MAGE"})
        assert(e.store.endGroup(3,eid,e.now-300))
        open(e,"group")
        local slot=e.slot("Ari Renamed")
        e.p.Shell.RefreshGroups=function() end
        e.s:fire(slot[button],"OnMouseDown","LeftButton")
        e.s:add("Ari North",W.guid(1),nil,kind)
        slot[button]:Click()
        check(not e.p.Shell.editor.IsShown(),"a stale "..button.." press on a saved "..caption.." opens no editor")
        check(not e.p.manual.store.find(3,"Ari Renamed") or e.p.manual.store.find(3,"Ari Renamed").membership==kind,"and adds nothing")
    end
end

-- A name-only record under the current name makes the detail show the chip too (the detail checks the current name, not the entry's).
do
    local c=renamedWorld()
    c.s:add("Ari Renamed",nil,nil,"friend")
    c.pane:Refresh()
    c.tab("Recent"):Click()
    c.press(c.slot("Ari Renamed"))
    local facts=c.facts()
    check(c.has(facts,"Friend") and not c.has(facts,"Add friend"),"the detail shows the Friend chip for a name-only record: "..table.concat(facts," | "))
end

-- The conflict rule still holds without a GUID match: another player's record under this name blocks both the chip and Add; a name-only record is the saved player.
do
    local c=W.world()
    local id=assert(c.store.beginGroup(3,{kind="party",place="Westfall"},c.now-900))
    put(c,id,c.now-300,{guid=W.guid(1),name="Ari Renamed",class="MAGE"})
    assert(c.store.endGroup(3,id,c.now-300))
    c.s:add("Ari Renamed",W.guid(9),nil,"friend")
    open(c,"group")
    local slot=c.slot("Ari Renamed")
    check(slot and not slot.chip:IsShown() and not slot.addFriend:IsShown() and not slot.addList:IsShown(),
        "a Friend under this name with another GUID: no chip, no Add")
    c.press(slot)
    check(not c.has(c.facts(),"Friend") and not c.has(c.facts(),"Add friend"),"and nothing in the detail")
    local d=W.world()
    local did=assert(d.store.beginGroup(3,{kind="party",place="Westfall"},d.now-900))
    put(d,did,d.now-300,{guid=W.guid(1),name="Ari Renamed",class="MAGE"})
    assert(d.store.endGroup(3,did,d.now-300))
    d.s:add("Ari Renamed",nil,nil,"friend")
    open(d,"group")
    local named=d.slot("Ari Renamed")
    check(named and named.chip:IsShown() and named.chip.caption:GetText()=="Friend" and not named.addFriend:IsShown(),"a name-only Friend is the saved player")
    -- The same conflict in the PvP view.
    local e=W.world()
    local pid=assert(e.store.pvp.begin(3,{kind="battleground",place="Warsong Gulch"},e.now-900))
    assert(e.store.pvp.member(3,pid,{guid=W.guid(1),name="Ari Renamed",class="MAGE"},e.now-900))
    assert(e.store.pvp["end"](3,pid,e.now-900))
    e.s:add("Ari Renamed",W.guid(9),nil,"friend")
    open(e,"pvp")
    e.press(e.band(1))
    local row=e.slot("Ari Renamed")
    check(row and not row.chip:IsShown() and not row.addFriend:IsShown() and not row.addList:IsShown(),"PvP: a Friend under this name with another GUID: no chip, no Add")
    e.press(row)
    check(not e.has(e.facts(),"Friend") and not e.has(e.facts(),"Add friend") and not e.has(e.facts(),"Add to Blacklist"),"and nothing in the PvP detail")
end

-- A record that holds the GUID only through lastKnown (no own GUID) is found by GUID too; an own GUID takes precedence in the index (`guid or lastKnown.guid`).
do
    local c=W.world()
    local record=c.s:add("Ari North",nil,nil,"friend")
    check(c.p.manual.store.findByGuid(3,W.guid(1))==nil,"fixture: a name-only record holds no GUID")
    check(c.p.manual.store.observe(record.id,3,"Ari North",W.guid(1),"Player menu",200,"MAGE"),"an observation gives it a lastKnown GUID")
    local held=c.p.manual.store.findByGuid(3,W.guid(1))
    check(held and held.id==record.id and held.guid==nil and held.lastKnown.guid==W.guid(1),"findByGuid finds it through lastKnown")
    local id=assert(c.store.beginGroup(3,{kind="party",place="Westfall"},c.now-900))
    put(c,id,c.now-300,{guid=W.guid(1),name="Ari Renamed",class="MAGE"})
    put(c,id,c.now-300,{guid=W.guid(2),name="Bea North",class="ROGUE"})
    assert(c.store.endGroup(3,id,c.now-300))
    open(c,"group")
    local slot=c.slot("Ari Renamed")
    check(slot and slot.chip:IsShown() and slot.chip.caption:GetText()=="Friend" and not slot.addFriend:IsShown() and not slot.addList:IsShown(),
        "the renamed sighting shows the Friend chip through the lastKnown GUID")
    local other=c.slot("Bea North")
    check(other and other.addFriend:IsShown() and not other.chip:IsShown(),"another GUID is not matched")
    local own=c.s:add("Cia North",W.guid(3),nil,"friend")
    check(c.p.manual.store.findByGuid(3,W.guid(3)).id==own.id,"a record with its own GUID is found by it")
end

print(string.format("RESULT group-member-current %d passed",T.count()))
