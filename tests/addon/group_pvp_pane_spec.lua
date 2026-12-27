-- Simulated widgets only: the PvP group view of the Encounters page, the three-way switch, per-view state, Clear scope and the narrow title.
local root=arg[1] or "."
local W=dofile(root.."/tests/addon/group_pane_support.lua")(root)
local T=W.T
local check=T.check
local m=W.member

local function equal(list,want)
    if #list~=#want then return false end
    for i,text in ipairs(want) do if list[i]~=text then return false end end
    return true
end
-- A PvP group through the store's own calls: spec as in c.group (kind battleground or arena, members with an optional joinedIn).
local function pvpGroup(c,spec)
    local at=c.now-spec.ago
    local id=assert(c.store.pvp.begin(3,{kind=spec.kind,place=spec.place},at))
    for _,member in ipairs(spec.members) do
        assert(c.store.pvp.member(3,id,{guid=member.guid,name=member.name,class=member.class,joinedIn=member.joinedIn},at))
    end
    assert(c.store.pvp["end"](3,id,at))
    return id
end
-- The standard PvP seed (all Last hour): an arena written first, so the newer battleground lists first.
local function seedPvp(c)
    c.arena=pvpGroup(c,{kind="arena",place="Nagrand Arena",ago=20*60,members={m("Quillon Aster",61,"MAGE"),m("Pell Brightwater",62,"ROGUE",{joinedIn="Elsewhere"})}})
    c.bg=pvpGroup(c,{kind="battleground",place="Warsong Gulch",ago=10*60,members={m("Rook Embergale",63,"WARRIOR"),m("Sable Quickhand",64,"HUNTER"),
        m("Tamsin Oakhart",65,"DRUID")}})
end
local function world(language)
    local c=W.world()
    language=language==true and "frFR" or language
    if language and language~="enUS" then
        c.e.GetLocale=function() return language end
        c.p.InitLanguage()
    end
    return c
end
-- Opens the window on the page and picks a view; c.pane follows.
local function view(c,name)
    local S=c.p.Shell
    S.SetEncountersView(name)
    c.pane=({blacklist=S.encounters,group=S.groups,pvp=S.pvpGroups})[name]
    return c.pane
end
local function open(c,name,viewport)
    if viewport then c.e.UIParent:SetSize(viewport,800) end
    c.p.Toggle()
    c.p.Shell.Layout()
    c.p.Shell.SetSection("encounters")
    return view(c,name)
end
local function searchBox(pane) return assert(W.find(pane,function(f) return f.kind=="EditBox" end)) end
local function dialogTexts(dialog)
    local texts={}
    for _,child in ipairs(dialog.children) do if child.kind=="FontString" then texts[#texts+1]=child:GetText() end end
    return texts
end
local function confirmButton(c,dialog)
    local text=c.p.L("Clear list")
    return assert(W.find(dialog,function(f) return f.kind=="Button" and f.label:GetText()==text end))
end

-- The list: bands in the store's order; a battleground starts folded, an arena open; no "Grouped in" on the band.
do
    local c=world()
    W.seed(c)
    seedPvp(c)
    open(c,"pvp",1280)
    check(equal(c.words(),{"Battleground · Warsong Gulch | 10 min ago · 3 players","Arena · Nagrand Arena | 20 min ago · 2 players","Quillon Aster","Pell Brightwater"}),
        "the PvP view lists its own groups only: the battleground folded, the arena open")
    check(not c.has(c.words(),"Westfall") and #c.store.groups(3)==4 and #c.store.pvp.groups(3)==2,"PvE groups stay out of it")
    c.press(c.band(1))
    check(c.band(1).entry.open and c.slot("Rook Embergale") and c.slot("Tamsin Oakhart"),"a click unfolds the battleground")
    c.press(c.band(2))
    check(c.band(2).entry.open==false and not c.slot("Quillon Aster"),"and folds the arena")
    c.press(c.band(1))
    check(c.band(1).entry.open==false and not c.slot("Rook Embergale"),"and folds the battleground again")
    check(c.tab("Last hour").selected and c.tab("Recent") and c.tab("Earlier"),"the PvP view has the three time tabs")
    -- A joinedIn the store kept and a played line a save carries are not shown for a match.
    c.e.WhowhoGroupDB.regions[3].pvpGroups[1].played={{id=36,name="Deadmines"}}
    c.pane:Refresh()
    check(c.band(1).band.caption:GetText()=="Battleground · Warsong Gulch","a played line does not change the band caption")
    c.press(c.band(1))
    c.press(c.slot("Rook Embergale"))
    check(not c.has(c.facts(),"Played in: Deadmines") and c.has(c.facts(),"Rook Embergale"),"the detail has no Played in line")
    c.press(c.band(2))
    check(c.slot("Pell Brightwater") and not c.slot("Pell Brightwater").late:IsShown() and c.slot("Pell Brightwater").late:GetText()=="","a member has no joined in line")
    c.press(c.slot("Pell Brightwater"))
    check(c.has(c.facts(),"Grouped in: Nagrand Arena · 20 min ago"),"the detail names the arena, not a joined-in place: "..table.concat(c.facts(),"|"))
    -- The PvE view still shows the same fields it always did.
    view(c,"group")
    check(c.band(1).band.caption:GetText()=="Party · Deadmines · Grouped in Westfall","the PvE view is unchanged")
end

-- Search: a place or a name; a match opens the band and marks the member; the kind names are French in French.
do
    local c=world()
    seedPvp(c)
    open(c,"pvp",1280)
    local search=searchBox(c.pane)
    search:SetText("warsong")
    check(c.band(1).entry.open and #c.slots()==4 and c.band(1).band.caption:GetText():find("Warsong Gulch",1,true),"a place match shows that group, open")
    search:SetText("pell")
    check(c.band(1).band.caption:GetText():find("Nagrand Arena",1,true) and c.slot("Pell Brightwater").entry.found,"a name match marks the member")
    search:SetText("")
    local f=world(true)
    seedPvp(f)
    open(f,"pvp",1280)
    check(f.band(1).band.caption:GetText()=="Champ de bataille · Warsong Gulch" and f.band(2).band.caption:GetText()=="Arène · Nagrand Arena",
        "French kind names: "..f.band(1).band.caption:GetText().." / "..f.band(2).band.caption:GetText())
end

-- Empty texts, EN and FR; Clear list is off with nothing to clear.
for _,locale in ipairs({"enUS","frFR","deDE"}) do local french=locale=="frFR"
    local c=world(locale)
    W.seed(c)
    open(c,"pvp",1280)
    local tag=({enUS="EN",frFR="FR",deDE="DE"})[locale]
    local want=french and "Votre équipe en champ de bataille et en arène apparaît ici." or c.p.L("Your team in battlegrounds and arenas appears here.")
    local empty=W.find(c.pane,function(f) return f.kind=="FontString" and f:IsVisible() and f:GetText()==want end)
    check(empty and #c.slots()==0 and not c.button(c.p.L("Clear list")):IsEnabled(),tag.." the PvP view has its own empty text and nothing to clear")
    check(c.has(c.facts(),want),tag.." the detail pane carries it")
    view(c,"group")
    check(#c.slots()>0 and c.button(c.p.L("Clear list")):IsEnabled(),tag.." the PvE view is not empty and can be cleared")
    local pveEmpty=c.p.L("Players you group with appear here.")
    check(not W.find(c.pane,function(f) return f.kind=="FontString" and f:IsVisible() and f:GetText()==pveEmpty end),tag.." and shows its own text only when empty")
end

-- Per-view state: tab, search, selection, page and fold are kept by each pane.
do
    local c=world()
    W.seed(c)
    seedPvp(c)
    open(c,"group",1280)
    c.tab("Recent"):Click()
    searchBox(c.pane):SetText("fen")
    local pveWords=c.words()
    view(c,"pvp")
    check(c.tab("Last hour").selected and searchBox(c.pane):GetText()=="" and #c.slots()==4,"the PvP pane has its own tab and search")
    c.press(c.slot("Quillon Aster"))
    check(c.pane:Selected() and c.pane:Selected().member.name=="Quillon Aster","a PvP member is selected")
    c.press(c.band(1)) -- unfold the battleground
    view(c,"group")
    check(c.tab("Recent").selected and searchBox(c.pane):GetText()=="fen" and equal(c.words(),pveWords) and not c.pane:Selected(),
        "the PvE pane kept its tab, search and has no selection")
    view(c,"pvp")
    check(c.pane:Selected() and c.pane:Selected().member.name=="Quillon Aster" and c.band(1).entry.open and c.tab("Last hour").selected,
        "the PvP pane kept its selection and its fold")
    -- Paging: a short pane pages the PvP list on its own.
    local many={}
    for i=1,10 do many[i]=m("Extra Player"..string.char(64+i),70+i,"PRIEST") end
    pvpGroup(c,{kind="arena",place="Ruins of Lordaeron",ago=5*60,members=many})
    c.pane:SetSize(c.pane:GetWidth(),c.pane:GetHeight()-300)
    c.pane:Arrange(c.pane:GetWidth())
    local before=c.words()
    c.s:routePointer({c.pane},"OnMouseWheel",-1)
    check(not equal(before,c.words()),"the wheel pages the PvP list")
    view(c,"group")
    check(c.tab("Recent").selected and searchBox(c.pane):GetText()=="fen" and equal(c.words(),pveWords),"paging the PvP list leaves the PvE pane alone")
end

-- Both lists refresh: a signal repaints the shown pane and marks the other, which catches up when shown.
do
    local c=world()
    W.seed(c)
    seedPvp(c)
    open(c,"pvp",1280)
    local reads={pve=0,pvp=0}
    local pveReal,pvpReal=c.store.groups,c.store.pvp.groups
    c.store.groups=function(...) reads.pve=reads.pve+1; return pveReal(...) end
    c.store.pvp.groups=function(...) reads.pvp=reads.pvp+1; return pvpReal(...) end
    pvpGroup(c,{kind="arena",place="Dalaran Sewers",ago=60,members={m("Wren Ashdown",81,"PALADIN")}})
    c.group{kind="party",place="Duskwood",ago=30,members={m("Brakk Ironjaw",2,"WARRIOR")}}
    c.p.Signals.emit("groupsChanged")
    check(reads.pvp==1 and reads.pve==0 and c.band(1).band.caption:GetText():find("Dalaran Sewers",1,true),"the shown PvP pane repaints and the hidden PvE pane does not")
    c.p.Signals.emit("bookChanged")
    check(reads.pvp==2 and reads.pve==0,"a book change refreshes the shown pane only")
    view(c,"group")
    check(reads.pve==1 and c.band(1).band.caption:GetText():find("Duskwood",1,true),"the PvE pane catches up when shown")
    view(c,"pvp")
    check(reads.pvp==3,"and the PvP pane when shown again")
    c.p.Shell.RefreshGroupsSkipped()
    check(reads.pvp==3,"a skipped refresh reads nothing")
    c.store.pvp.groups=pvpReal
    c.store.groups=pveReal
end

-- A refresh skipped by the signal guard leaves each pane stale: the next minute check repaints the shown one.
do
    local c=world()
    W.seed(c)
    seedPvp(c)
    open(c,"pvp",1280)
    pvpGroup(c,{kind="arena",place="Dalaran Sewers",ago=60,members={m("Wren Ashdown",81,"PALADIN")}})
    c.s:fire(c.pane,"OnUpdate",1)
    check(not c.band(1).band.caption:GetText():find("Dalaran Sewers",1,true),"without a mark a quiet tick repaints nothing")
    c.p.Shell.RefreshGroupsSkipped()
    c.s:fire(c.pane,"OnUpdate",1)
    check(c.band(1).band.caption:GetText():find("Dalaran Sewers",1,true),"a skipped refresh makes the PvP pane repaint on the next tick")
    c.group{kind="party",place="Duskwood",ago=30,members={m("Brakk Ironjaw",2,"WARRIOR")}}
    c.p.Shell.RefreshGroupsSkipped()
    view(c,"group")
    c.s:fire(c.pane,"OnUpdate",1)
    check(c.band(1).band.caption:GetText():find("Duskwood",1,true),"and the PvE pane")
end

-- Clear on the PvP view drops PvP groups only; the dialog says so; the PvE view clears PvE and keeps PvP.
for _,locale in ipairs({"enUS","frFR","deDE"}) do local french=locale=="frFR"
    local c=world(locale)
    W.seed(c)
    seedPvp(c)
    open(c,"pvp",1280)
    local tag=({enUS="EN",frFR="FR",deDE="DE"})[locale]
    local L=c.p.L
    local clear=assert(c.button(L("Clear list")))
    check(clear:IsEnabled(),tag.." Clear list is available with PvP groups listed")
    clear:Click()
    local dialog=assert(c.e.WhowhoGroupClearDialog)
    local texts=dialogTexts(dialog)
    check(dialog:IsShown() and c.has(texts,L("Clear the PvP group list?")) and c.has(texts,L("All PvP groups are removed. Your PvE groups and players stay."))
        and not c.has(texts,L("Clear the PvE group list?")),tag.." the PvP dialog names its list and says PvE stays")
    check(french==(L("Clear the PvP group list?")=="Vider la liste Groupe JcJ ?") and (not french or L("All PvP groups are removed. Your PvE groups and players stay.")
        =="Tous les groupes JcJ sont supprimés. Vos groupes JcE et vos joueurs restent."),tag.." the texts are localized")
    check(#c.store.pvp.groups(3)==2 and #c.store.groups(3)==4,tag.." asking clears nothing")
    W.find(dialog,function(f) return f.kind=="Button" and f.label:GetText()==L("Cancel") end):Click()
    check(not dialog:IsShown() and #c.store.pvp.groups(3)==2,tag.." Cancel keeps everything")
    local sClear=0
    local realClear=c.store.clear
    c.store.clear=function(...) sClear=sClear+1; return realClear(...) end
    clear:Click()
    confirmButton(c,dialog):Click()
    check(not dialog:IsShown() and #c.store.pvp.groups(3)==0 and sClear==0,tag.." confirming empties the PvP list and calls no PvE clear")
    check(#c.store.groups(3)==4 and c.store.player(3,W.guid(1))~=nil and c.store.player(3,W.guid(4))~=nil,tag.." PvE groups and player rows stay")
    check(#c.slots()==0 and not clear:IsEnabled(),tag.." the PvP view is empty and Clear list is off")
    c.store.clear=realClear
    -- The PvE view: its own dialog texts, and it keeps the PvP list.
    seedPvp(c)
    view(c,"group")
    c.button(L("Clear list")):Click()
    texts=dialogTexts(dialog)
    check(c.has(texts,L("Clear the PvE group list?")) and c.has(texts,L("All PvE groups and their players are removed. Your Friends’ rows and PvP groups stay."))
        and not c.has(texts,L("Clear the PvP group list?")),tag.." the PvE dialog has its own texts again")
    check(french==(L("Clear the PvE group list?")=="Vider la liste Groupe JcE ?") and (not french or L("All PvE groups and their players are removed. Your Friends’ rows and PvP groups stay.")
        =="Tous les groupes JcE et leurs joueurs sont supprimés. Les lignes de vos amis et les groupes JcJ restent."),tag.." and they are localized")
    confirmButton(c,dialog):Click()
    check(#c.store.groups(3)==0 and #c.store.pvp.groups(3)==2 and c.store.player(3,W.guid(1))==nil,tag.." a PvE clear keeps the PvP groups")
end

-- A confirmation for another store or region clears neither list; a bad PvP list turns only the PvP view off.
do
    local c=world()
    W.seed(c)
    seedPvp(c)
    open(c,"pvp",1280)
    c.button("Clear list"):Click()
    local dialog=c.e.WhowhoGroupClearDialog
    local _,newer=c.p.GroupStore.open({version=1,regions={}},{})
    assert(newer.pvp.begin(3,{kind="arena",place="Nagrand Arena"},c.now))
    confirmButton(c,dialog):Click()
    check(not dialog:IsShown() and #newer.pvp.groups(3)==1 and #c.store.pvp.groups(3)==2,"a confirmation for another store clears neither")
    c.p.GroupStore.active=c.store
    c.button("Clear list"):Click()
    c.p.manual.region=4
    local cleared=0
    local real=c.store.pvp.clear
    c.store.pvp.clear=function(...) cleared=cleared+1; return real(...) end
    confirmButton(c,dialog):Click()
    c.p.manual.region=3
    c.store.pvp.clear=real
    check(not dialog:IsShown() and cleared==0 and #c.store.pvp.groups(3)==2,"a confirmation for another region clears nothing")
    -- A bad-typed PvP list: the PvP view is empty and cannot be cleared; the PvE view works.
    c.e.WhowhoGroupDB.regions[3].pvpGroups="junk"
    c.pane:Refresh()
    check(#c.slots()==0 and not c.button("Clear list"):IsEnabled(),"a bad PvP list shows an empty PvP view with Clear list off")
    view(c,"group")
    check(#c.slots()>0 and c.button("Clear list"):IsEnabled() and c.e.WhowhoGroupDB.regions[3].pvpGroups=="junk","the PvE view still works and leaves the bad list as it is")
end

-- A PvP confirm picks the PvP list by mode: with no PvP calls it clears nothing, and never the PvE list.
do
    local c=world()
    W.seed(c)
    seedPvp(c)
    open(c,"pvp",1280)
    c.button("Clear list"):Click()
    local dialog=c.e.WhowhoGroupClearDialog
    local pvpCalls,pveClears=c.store.pvp,0
    local realClear=c.store.clear
    c.store.clear=function(...) pveClears=pveClears+1; return realClear(...) end
    c.store.pvp=nil
    confirmButton(c,dialog):Click()
    c.store.pvp=pvpCalls
    check(not dialog:IsShown() and pveClears==0 and #c.store.groups(3)==4 and #c.store.pvp.groups(3)==2,"a PvP confirm without PvP calls clears nothing and never falls back to the PvE clear")
    c.store.pvp=nil
    c.pane:Refresh()
    check(#c.slots()==0 and not c.button("Clear list"):IsEnabled(),"and the PvP view shows no PvE groups in its place")
    c.store.pvp=pvpCalls
    c.store.clear=realClear
end

-- Add friend / Add to Blacklist on a PvP member that has no player row.
do
    local c=world()
    seedPvp(c)
    open(c,"pvp",1280)
    local S=c.p.Shell
    check(c.store.player(3,W.guid(61))==nil,"a PvP member has no player row")
    local slot=c.slot("Quillon Aster")
    check(slot.addFriend:IsShown() and slot.addList:IsShown() and slot.addFriend:IsEnabled(),"the row offers both buttons")
    c.press(slot.addFriend)
    check(S.editor.IsShown() and S.section=="friend" and S.editor.controls.formName:GetText()=="Quillon Aster","Add friend opens the editor with the name")
    S.editor.Hide()
    view(c,"pvp")
    S.SetSection("encounters")
    c.press(c.slot("Quillon Aster").addList)
    check(S.editor.IsShown() and S.section=="blacklist" and S.editor.controls.formName:GetText()=="Quillon Aster","Add to Blacklist opens the editor with the name")
    S.editor.Hide()
    S.SetSection("encounters")
    view(c,"pvp")
    c.press(c.slot("Pell Brightwater"))
    local detail=c.detail()
    local add=assert(W.find(detail,function(f) return f.kind=="Button" and f:IsVisible() and f.label:GetText()=="Add friend" end))
    add:Click()
    check(S.editor.IsShown() and S.editor.controls.formName:GetText()=="Pell Brightwater","the detail button works too")
    S.editor.Hide()
    c.p.manual.store.add({region=3,fullName="Quillon Aster",membership="friend",identityState="resolved",guid=W.guid(61),note="No note"},c.now)
    S.SetSection("encounters")
    view(c,"pvp")
    local saved=c.slot("Quillon Aster")
    check(saved.chip:IsShown() and not saved.addFriend:IsShown() and saved.chip.caption:GetText()=="Friend","a saved player shows the chip")
end

-- A PvP Add carries the recorded class and faction, dated by the match end even when the GUID has an older PvE row.
do
    local c=world()
    seedPvp(c)
    assert(c.store.noteMember(3,{guid=W.guid(63),name="Rook Embergale",class="WARRIOR",faction="Horde"},c.now-5000,"2026-12-01")~=nil)
    assert(c.store.noteMember(3,{guid=W.guid(64),name="Sable Quickhand",class="HUNTER",faction="Horde"},c.now-5000,"2026-12-01")~=nil)
    open(c,"pvp",1280)
    local S=c.p.Shell
    local ended=c.store.pvp.groups(3)[1].endAt
    check(c.store.player(3,W.guid(63)).lastAt~=ended and ended==c.now-600,"fixture: the PvE row is older than the match")
    c.press(c.band(1))
    c.press(c.slot("Rook Embergale").addFriend)
    S.editor.controls.formSave:Click()
    local friend=assert(c.p.manual.store.find(3,"Rook Embergale"),"the Friend is saved")
    local last=friend.lastKnown
    check(last and last.guid==W.guid(63) and last.class.value=="WARRIOR" and last.class.source=="Player menu" and last.class.at==ended,
        "the Friend carries the class, dated by the match end")
    check(last.level==nil,"and no level")
    S.SetSection("encounters")
    view(c,"pvp")
    c.press(c.slot("Sable Quickhand").addList)
    S.editor.controls.reasonOptions.other:Click()
    S.editor.controls.formSave:Click()
    local listed=assert(c.p.manual.store.find(3,"Sable Quickhand"),"the Blacklist entry is saved")
    local known=listed.lastKnown
    check(known.class.value=="HUNTER" and known.class.at==ended and known.faction and known.faction.value=="Horde"
        and known.faction.source=="Player menu" and known.faction.at==ended,"a Blacklist entry carries the class and the faction, dated by the match end")
end

-- A PvE Add is dated at the player row's last sighting, not at the group's end.
do
    local c=world()
    c.group{kind="party",place="Westfall",ago=20*60,members={m("Kell Dawnfield",90,"ROGUE")}}
    c.group{kind="party",place="Duskwood",ago=19*60,members={m("Ysa Fernbrook",91,"MAGE")}}
    assert(c.store.noteMember(3,{guid=W.guid(90),name="Kell Dawnfield",class="ROGUE",faction="Horde"},c.now-300,"2026-12-05")~=nil)
    assert(c.store.noteMember(3,{guid=W.guid(91),name="Ysa Fernbrook",class="MAGE",faction="Horde"},c.now-300,"2026-12-05")~=nil)
    open(c,"group",1280)
    local S=c.p.Shell
    local row=c.store.player(3,W.guid(90))
    local ended=c.store.groups(3)[2].endAt
    check(row.lastAt==c.now-300 and ended==c.now-20*60 and row.lastAt~=ended,"fixture: the row's last sighting is later than the group's end")
    c.press(c.slot("Kell Dawnfield").addFriend)
    S.editor.controls.formSave:Click()
    local friend=assert(c.p.manual.store.find(3,"Kell Dawnfield"),"the Friend is saved")
    check(friend.lastKnown.class.value=="ROGUE" and friend.lastKnown.class.source=="Player menu" and friend.lastKnown.class.at==row.lastAt,
        "the Friend class is dated at the row's last sighting")
    S.SetSection("encounters")
    view(c,"group")
    c.press(c.slot("Ysa Fernbrook").addList)
    S.editor.controls.reasonOptions.other:Click()
    S.editor.controls.formSave:Click()
    local listed=assert(c.p.manual.store.find(3,"Ysa Fernbrook"),"the Blacklist entry is saved")
    local at=c.store.player(3,W.guid(91)).lastAt
    check(listed.lastKnown.class.at==at and listed.lastKnown.faction.value=="Horde" and listed.lastKnown.faction.at==at and at~=c.store.groups(3)[1].endAt,
        "the Blacklist class and faction are dated at the row's last sighting")
end

-- The switch: three buttons EN and FR, each picks its pane; the footer says what each view records.
for _,locale in ipairs({"enUS","frFR","deDE"}) do local french=locale=="frFR"
    local c=world(locale)
    local S=c.p.Shell
    c.p.Toggle()
    S.Layout()
    S.SetSection("encounters")
    local tag=({enUS="EN",frFR="FR",deDE="DE"})[locale]
    local buttons={}
    for _,child in ipairs(S.viewSwitch.children) do if child.kind=="Button" then buttons[#buttons+1]=child end end
    local names=french and {"Liste noire","Groupe JcE","Groupe JcJ"} or {c.p.L("Blacklist"),c.p.L("PvE group"),c.p.L("PvP group")}
    check(#buttons==3,tag.." the switch has three buttons")
    for i,name in ipairs(names) do check(buttons[i].label:GetText()==name,tag.." button "..i.." reads "..name) end
    local manual=c.p.L("Manual checks use target, group, guild and Recent Allies.")
    local pveFooter=c.p.L("Players you group with are recorded here for 30 days.")
    local pvpFooter=c.p.L("Your team in battlegrounds and arenas is recorded here for 30 days.")
    check(french==(pvpFooter=="Votre équipe en champ de bataille et en arène est enregistrée ici pendant 30 jours.")
        and (locale~="enUS" or pvpFooter=="Your team in battlegrounds and arenas is recorded here for 30 days."),tag.." the PvP footer is localized")
    buttons[3]:Click()
    check(S.encountersView=="pvp" and S.pvpGroups:IsShown() and not S.groups:IsShown() and not S.encounters:IsShown() and S.footer:GetText()==pvpFooter,
        tag.." PvP group shows the PvP pane and its footer")
    buttons[2]:Click()
    check(S.encountersView=="group" and S.groups:IsShown() and not S.pvpGroups:IsShown() and S.footer:GetText()==pveFooter,tag.." PvE group shows its pane and footer")
    buttons[1]:Click()
    check(S.encountersView=="blacklist" and S.encounters:IsShown() and not S.pvpGroups:IsShown() and S.footer:GetText()==manual,tag.." Blacklist restores the usual footer")
    buttons[3]:Click()
    S.SetSection("friend")
    check(not S.pvpGroups:IsShown() and not S.groups:IsShown() and S.footer:GetText()==manual,tag.." another page hides every pane and restores the footer")
    S.SetSection("encounters")
    check(S.pvpGroups:IsShown() and S.footer:GetText()==pvpFooter,tag.." the PvP choice lasts for the session")
    S.scrim:Show()
    buttons[2]:Click()
    check(S.encountersView=="pvp",tag.." a dialog open over the page blocks the switch")
    S.scrim:Hide()
    S.SetEncountersView("nonsense")
    check(S.encountersView=="blacklist","an unknown view falls back to Blacklist")
    S.footer:SetText("Saved")
    S.SetEncountersView("pvp")
    check(S.footer:GetText()=="Saved",tag.." a notice outlives a switch to PvP")
end

-- Switch pad: the Encounters switch uses 20 px around each caption; the default stays 28 (Settings).
do
    local c=world(true)
    local S=c.p.Shell
    c.p.Toggle()
    S.Layout()
    local buttons={}
    for _,child in ipairs(S.viewSwitch.children) do if child.kind=="Button" then buttons[#buttons+1]=child end end
    for _,button in ipairs(buttons) do
        check(button:GetWidth()==math.ceil(button.label:GetUnboundedStringWidth())+20,"an Encounters switch button has a 20 px pad")
    end
    local parent=c.e.CreateFrame("Frame",nil,c.e.UIParent)
    local items={{"a","Alpha"},{"b","Beta"}}
    local wide=c.p.CreateViewSwitch(parent,function() end,items)
    local tight=c.p.CreateViewSwitch(parent,function() end,items,20)
    check(wide:GetWidth()-tight:GetWidth()==16,"the default pad is 28: two buttons are 16 px wider than at 20")
    -- A divider sits in the 1 px gap between adjacent buttons: 3 items, 2 dividers.
    local three=c.p.CreateViewSwitch(parent,function() end,{{"a","Alpha"},{"b","Beta"},{"c","Gamma"}})
    local btn,dividers={},{}
    for _,child in ipairs(three.children) do
        if child.kind=="Button" then btn[#btn+1]=child
        elseif child.kind=="Texture" and child:GetWidth()==1 then dividers[#dividers+1]=child end
    end
    check(#btn==3 and #dividers==2,"a 3-item switch has 2 dividers, got "..#dividers)
    for i,d in ipairs(dividers) do
        local _,dx,dy=d:GetPoint()
        local _,bx=btn[i+1]:GetPoint()
        local _,px=btn[i]:GetPoint()
        check(dx==bx-1 and dx==px+btn[i]:GetWidth() and dy==-2 and d:GetHeight()==btn[i]:GetHeight(),"divider "..i.." fills the gap between buttons "..i.." and "..(i+1))
    end
end

-- The 472 px minimum window in French: the three-item switch fits the list and the title is hidden, not truncated.
for _,locale in ipairs({"enUS","frFR","deDE"}) do local french=locale=="frFR"
    local c=world(locale)
    local S=c.p.Shell
    c.e.UIParent:SetSize(480,800)
    c.p.Toggle()
    S.Layout()
    S.SetSection("encounters")
    local tag=({enUS="EN",frFR="FR",deDE="DE"})[locale]
    local left=S.encounters:GetWidth()-24
    local _,_,_,x=S.viewSwitch:GetPoint()
    check(S.layoutMode=="compact" and S.viewSwitch:GetWidth()<=S.encounters:GetWidth()-48 and x-S.viewSwitch:GetWidth()>=24 and x<=left,
        tag.." the switch fits inside the list at the minimum window: "..S.viewSwitch:GetWidth().." of "..(S.encounters:GetWidth()-48))
    for _,name in ipairs({"blacklist","group","pvp"}) do
        local pane=view(c,name)
        local room=x-S.viewSwitch:GetWidth()-12-24
        check(not pane.title:IsShown() and pane.title:GetWidth()==math.max(1,room) and room<pane.title:GetUnboundedStringWidth(),
            tag.." "..name.." the title does not fit and is hidden (room "..room..", title "..pane.title:GetUnboundedStringWidth()..")")
    end
end

-- The title shows when its width equals the room and hides one pixel over.
do
    local c=world()
    local S=c.p.Shell
    c.e.UIParent:SetSize(480,800)
    c.p.Toggle()
    S.Layout()
    S.SetSection("encounters")
    for _,pane in ipairs({S.encounters,S.groups,S.pvpGroups}) do
        local _,_,_,x=S.viewSwitch:GetPoint()
        local room=x-S.viewSwitch:GetWidth()-12-24
        for _,case in ipairs({{room-.5,true},{room,true},{room+.5,false},{room+1,false}}) do
            pane.title.GetUnboundedStringWidth=function() return case[1] end
            S.encounters:Arrange(S.encounters:GetWidth())
            check(pane.title:IsShown()==case[2],"a title "..case[1].." wide in a room of "..room..(case[2] and " shows" or " is hidden"))
        end
        pane.title.GetUnboundedStringWidth=nil
    end
end

-- With room, every pane shows its title.
do
    local c=world()
    open(c,"pvp",1500)
    local S=c.p.Shell
    for _,pane in ipairs({S.encounters,S.groups,S.pvpGroups}) do
        check(pane.title:IsShown() and pane.title:GetWidth()>=pane.title:GetUnboundedStringWidth(),"a wide window shows the title")
    end
end

print(string.format("RESULT group-pvp-pane %d passed",T.count()))
