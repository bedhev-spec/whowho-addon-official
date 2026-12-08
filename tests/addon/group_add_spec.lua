-- Simulated widgets only: adding a grouped player to Friends or the Blacklist. Each guard is tested with the action it leads to.
local root=arg[1] or "."
local W=dofile(root.."/tests/addon/group_pane_support.lua")(root)
local T=W.T
local check=T.check
local M="Maelis Thornvale"

local function seeded()
    local c=W.world()
    W.seed(c)
    c.show(1280)
    return c
end
local function selectedRole(editor)
    for role,button in pairs(editor.controls.roleOptions) do
        if button.selected then return role end
    end
end
local function record(c,name)
    return c.p.manual.store.find(3,name)
end
-- Back on the Encounters page, Group view, with the list repainted.
local function back(c)
    c.p.Shell.SetSection("encounters")
    c.p.Shell.SetEncountersView("group")
end

-- Add friend: the editor opens on Friends with the name and the recorded role; saving succeeds; the row shows the chip.
do
    local c=seeded()
    local S=c.p.Shell
    local slot=c.slot(M)
    check(slot.addFriend:IsShown() and record(c,M)==nil,"the stranger starts unsaved with the button offered")
    c.press(slot.addFriend)
    local editor=S.editor
    check(editor.IsShown() and S.section=="friend" and editor.controls.formTitle:GetText()=="Add friend",
        "the button opens the Add friend editor on the Friends page")
    check(editor.controls.formName:GetText()==M,"the editor holds the player's name")
    check(selectedRole(editor)=="HEALER","it preselects the recorded role")
    editor.controls.formSave:Click()
    check(not editor.IsShown(),"the save closes the editor")
    local saved=assert(record(c,M),"the player is saved")
    check(saved.membership=="friend" and saved.role=="HEALER","the saved Friend carries the recorded role")
    back(c)
    slot=c.slot(M)
    check(slot.chip:IsShown() and slot.chip.caption:GetText()=="Friend" and not slot.addFriend:IsShown() and not slot.addList:IsShown(),
        "the row now shows the Friend chip and no buttons")
    check(c.slot("Brakk Ironjaw").addFriend:IsShown(),"another stranger keeps the buttons")
end

-- The role can be changed or cleared in the editor before saving.
do
    local c=seeded()
    local S=c.p.Shell
    c.press(c.slot("Brakk Ironjaw").addFriend)
    check(selectedRole(S.editor)=="TANK","Brakk was a tank")
    S.editor.controls.roleOptions.TANK:Click()
    check(selectedRole(S.editor)==nil,"a click clears the role")
    S.editor.controls.formSave:Click()
    check(record(c,"Brakk Ironjaw").role==nil,"the Friend saves without a role")
end

-- A player with no recorded role opens with none.
do
    local c=seeded()
    local S=c.p.Shell
    c.tab("Recent"):Click()
    c.press(c.slot("Fenwick Aldertree").addFriend)
    check(S.editor.IsShown() and selectedRole(S.editor)==nil,"no recorded role, none preselected")
    S.editor.controls.formSave:Click()
    check(record(c,"Fenwick Aldertree").membership=="friend","the Friend saves")
    back(c)
    c.tab("Recent"):Click()
    check(c.slot("Fenwick Aldertree").chip.caption:GetText()=="Friend","and shows the chip")
end

-- Add to Blacklist: the editor opens on the Blacklist without the role; saving succeeds; the row shows the chip.
do
    local c=seeded()
    local S=c.p.Shell
    c.press(c.slot("Brakk Ironjaw").addList)
    local editor=S.editor
    check(editor.IsShown() and S.section=="blacklist" and editor.controls.formTitle:GetText()=="Add entry",
        "the button opens the Blacklist editor")
    check(editor.controls.formName:GetText()=="Brakk Ironjaw" and not editor.controls.roleOptions.TANK.selected
        and selectedRole(editor)==nil,"it holds the name and ignores the recorded tank role")
    editor.controls.formSave:Click()
    check(editor.IsShown() and not record(c,"Brakk Ironjaw"),"a Blacklist entry without a reason is refused")
    editor.controls.reasonOptions.other:Click()
    editor.controls.formSave:Click()
    check(not editor.IsShown(),"with a reason the save closes the editor")
    local saved=assert(record(c,"Brakk Ironjaw"),"the player is saved")
    check(saved.membership=="blacklist" and saved.role==nil,"the entry is on the Blacklist and carries no role")
    back(c)
    local slot=c.slot("Brakk Ironjaw")
    check(slot.chip:IsShown() and slot.chip.caption:GetText()=="Blacklist" and not slot.addList:IsShown(),
        "the row now shows the Blacklist chip")
end

-- The detail pane buttons take the same path, for the selected player.
do
    local c=seeded()
    local S=c.p.Shell
    c.press(c.slot(M))
    local detail=c.detail()
    local function named(text)
        return assert(W.find(detail,function(f) return f.kind=="Button" and f:IsVisible() and f.label:GetText()==text end))
    end
    named("Add friend"):Click()
    check(S.editor.IsShown() and S.editor.controls.formName:GetText()==M and selectedRole(S.editor)=="HEALER",
        "Add friend in the detail opens the editor with the name and role")
    S.editor.controls.formSave:Click()
    check(record(c,M).membership=="friend","the save succeeds")
    back(c)
    check(c.slot(M).chip.caption:GetText()=="Friend" and c.has(c.facts(),"Friend"),"the row and the detail show the chip")
    c.press(c.slot("Brakk Ironjaw"))
    named("Add to Blacklist"):Click()
    check(S.editor.IsShown() and S.section=="blacklist" and S.editor.controls.formName:GetText()=="Brakk Ironjaw",
        "Add to Blacklist in the detail opens the Blacklist editor")
    S.editor.controls.reasonOptions.other:Click()
    S.editor.controls.formSave:Click()
    check(record(c,"Brakk Ironjaw").membership=="blacklist","the save succeeds")
end

-- A player saved after the row was drawn is not added a second time; the row repaints with its chip.
do
    local c=seeded()
    local S=c.p.Shell
    c.tab("Earlier"):Click()
    local slot=c.slot("Rosalind Pike")
    -- The book change signal never reaches the pane here, so the button is stale when it is pressed.
    S.RefreshGroups=function() end
    c.s:fire(slot.addFriend,"OnMouseDown","LeftButton")
    c.s:add("Rosalind Pike",W.guid(15),nil,"friend")
    check(slot.addFriend:IsShown(),"the stale button is still on screen")
    slot.addFriend:Click()
    check(not S.editor.IsShown() and S.section=="encounters","a stale button opens no editor")
    check(c.slot("Rosalind Pike").chip:IsShown() and c.slot("Rosalind Pike").chip.caption:GetText()=="Friend","and the row shows the chip")
end

-- A Friend saved under another name holds this GUID: the player is that Friend (the GUID decides), so the chip shows and no Add is offered anywhere.
do
    local c=W.world()
    W.seed(c)
    c.s:add("Maelis Renamed",W.guid(1),nil,"friend")
    local store=c.p.manual.store
    local _,issue=store.find(3,M,W.guid(1))
    check(issue=="conflict","the book reports the renamed save as a conflict")
    c.show(1280)
    local S=c.p.Shell
    local slot=c.slot(M)
    check(not slot.addFriend:IsShown() and not slot.addList:IsShown() and slot.chip:IsShown() and slot.chip.caption:GetText()=="Friend",
        "the row offers no Add button and shows the Friend chip")
    c.press(slot)
    local detail=c.detail()
    check(not W.find(detail,function(f) return f.kind=="Button" and f:IsVisible() and f.label
        and (f.label:GetText()=="Add friend" or f.label:GetText()=="Add to Blacklist") end),
        "the detail offers no Add button either")
    check(c.has(c.facts(),"Friend"),"and shows the Friend chip")
    -- A stale press on a button drawn before the conflict opens nothing.
    local stale=c.slot("Brakk Ironjaw")
    S.RefreshGroups=function() end
    c.s:fire(stale.addFriend,"OnMouseDown","LeftButton")
    c.s:add("Brakk Renamed",W.guid(2),nil,"blacklist")
    stale.addFriend:Click()
    check(not S.editor.IsShown() and S.section=="encounters","a stale press on a player saved under another name opens no editor")
    check(store.find(3,"Brakk Ironjaw")==nil,"and saves nothing")
end

-- A press that began on another row does not add that row's player.
do
    local c=seeded()
    local S=c.p.Shell
    local slot=c.slot(M)
    c.s:fire(slot.addFriend,"OnMouseDown","LeftButton")
    c.tab("Recent"):Click()
    slot.addFriend:Click()
    check(not S.editor.IsShown(),"a press from another list does not carry over")
    c.tab("Last hour"):Click()
    slot.addFriend:Click()
    check(not S.editor.IsShown(),"the click needs its own press")
end

-- The recorded identity travels with the add: a Friend gets the GUID and class, a Blacklist entry the class; no stale level.
do
    local c=seeded()
    local S=c.p.Shell
    c.press(c.slot(M).addFriend)
    S.editor.controls.formSave:Click()
    local friend=assert(record(c,M),"the Friend is saved")
    check(friend.lastKnown and friend.lastKnown.guid==W.guid(1) and friend.lastKnown.class.value=="PRIEST",
        "the Friend carries the recorded GUID and class")
    check(friend.lastKnown.level==nil,"and no level, which the group list recorded long ago")
    local seen=c.store.player(3,W.guid(1)).lastAt
    check(friend.lastKnown.class.source=="Player menu" and friend.lastKnown.class.at==seen,
        "the Friend class is sourced from the player menu path at the last sighting")
    back(c)
    c.press(c.slot("Brakk Ironjaw").addList)
    S.editor.controls.reasonOptions.other:Click()
    S.editor.controls.formSave:Click()
    local listed=assert(record(c,"Brakk Ironjaw"),"the Blacklist entry is saved")
    check(listed.membership=="blacklist" and listed.lastKnown and listed.lastKnown.guid==W.guid(2)
        and listed.lastKnown.class.value=="WARRIOR","the Blacklist entry carries the recorded GUID and class")
    local brakk=c.store.player(3,W.guid(2))
    check(listed.lastKnown.class.source=="Player menu" and listed.lastKnown.class.at==brakk.lastAt,
        "the Blacklist class carries its source and the last sighting time")
    check(listed.lastKnown.faction and listed.lastKnown.faction.value==brakk.faction
        and listed.lastKnown.faction.source=="Player menu" and listed.lastKnown.faction.at==brakk.lastAt,
        "and the recorded faction with the same source and time")
end

-- A member recorded without a class still saves, by name.
do
    local c=W.world()
    c.group{kind="party",place="Westfall",ago=60,members={W.member("Wanda Nameless",30,nil,{level=false})}}
    c.show(1280)
    local S=c.p.Shell
    c.press(c.slot("Wanda Nameless").addFriend)
    check(S.editor.IsShown(),"a classless member still opens the editor")
    S.editor.controls.formSave:Click()
    local saved=record(c,"Wanda Nameless")
    check(not S.editor.IsShown() and saved and saved.membership=="friend","and saves")
    check(not (saved.lastKnown and saved.lastKnown.class),"with no class invented")
    back(c)
    c.press(c.slot("Wanda Nameless").addList)
    check(S.editor.IsShown()==false,"a saved member opens no second editor")
end

-- The shell entry: the role fills the Friends editor only, and only a known role.
do
    local c=W.world()
    c.show(1280)
    local S=c.p.Shell
    S.OpenPlayerAdd("friend","Dax North",nil,nil,"DAMAGER")
    check(S.editor.IsShown() and selectedRole(S.editor)=="DAMAGER","a role fills the Friends editor")
    S.editor.Hide()
    S.editor.Hide()
    S.OpenPlayerAdd("friend","Eli North",nil,nil,"BOGUS")
    check(S.editor.IsShown() and selectedRole(S.editor)==nil,"an unknown role is ignored")
    S.editor.controls.formSave:Click()
    check(not S.editor.IsShown() and record(c,"Eli North").membership=="friend" and record(c,"Eli North").role==nil,
        "and the Friend still saves, without a role")
    S.OpenPlayerAdd("blacklist","Dax North",nil,nil,"TANK")
    check(S.editor.IsShown() and selectedRole(S.editor)==nil,"a Blacklist entry takes no role")
    S.editor.Hide()
    S.OpenPlayerAdd("friend","Dax North")
    check(S.editor.IsShown() and selectedRole(S.editor)==nil,"callers without a role keep no role")
    S.editor.Hide()
    S.OpenPlayerAdd("friend","Dax North",nil,function() return false end,"TANK")
    check(not S.editor.IsShown(),"a caller that no longer owns the request opens nothing")
    S.OpenPlayerAdd("friend","Dax",nil,nil,"TANK")
    check(not S.editor.IsShown(),"a one-part name opens nothing")
end

print(string.format("RESULT group-add %d passed",T.count()))
