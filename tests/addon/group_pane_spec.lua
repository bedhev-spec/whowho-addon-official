-- Simulated widgets only: the Group view of the Encounters page: list, tabs, search, paging, chips, detail, Clear list, the switch.
local root=arg[1] or "."
local W=dofile(root.."/tests/addon/group_pane_support.lua")(root)
local T=W.T
local check=T.check
local M="Maelis Thornvale"

local function seeded(viewport)
    local c=W.world()
    W.seed(c)
    c.show(viewport)
    return c
end
local function equal(list,want)
    if #list~=#want then return false end
    for i,text in ipairs(want) do if list[i]~=text then return false end end
    return true
end

-- Lists: newest group first in each time tab, one band per group with its members under it; a raid starts folded.
do
    local c=seeded(1280)
    check(equal(c.words(),{"Party · Deadmines · Grouped in Westfall | 12 min ago · 4 players",M,"Brakk Ironjaw","Sylra Duskwhisper","Tovin Marlowe"}),
        "Last hour lists the party band, then its four members")
    c.tab("Recent"):Click()
    check(equal(c.words(),{"Raid · Molten Core · Grouped in Ironforge | 5 h ago · 8 players",
        "Party · Stormwind City | 7 h ago · 1 player","Fenwick Aldertree"}),
        "Recent lists the newer raid first and keeps it folded; a party of one shows its single member")
    c.tab("Earlier"):Click()
    check(equal(c.words(),{"Party · Zul'Farrak, Uldaman · Grouped in Stranglethorn Vale | 3 d ago · 2 players","Kaelen Brightforge","Rosalind Pike"}),
        "Earlier lists the old party with the instances it played")
    check(c.pane:IsShown() and not c.p.Shell.encounters:IsShown(),"the Group pane is the one shown")
end

-- Fold: a band click toggles its members; a raid opens on request and folds again; the page stays on the band.
do
    local c=seeded(1280)
    c.tab("Recent"):Click()
    local raid=c.band(1)
    check(raid.entry.open==false and #c.slots()==3,"the raid band starts folded")
    local shut=raid.glyph.texCoord[1]
    c.press(raid)
    check(c.band(1).entry.open and c.band(1).entry.group.kind=="raid" and #c.slots()==8,"a click opens the raid; the page holds the band and seven members")
    check(c.band(1).glyph.texCoord[1]~=shut,"the open band draws the other chevron")
    check(c.slot("Odrik Stonehelm") and not c.slot("Isolde Farrow"),"the eighth member waits on the next page")
    c.press(c.band(1))
    check(equal(c.words(),{"Raid · Molten Core · Grouped in Ironforge | 5 h ago · 8 players",
        "Party · Stormwind City | 7 h ago · 1 player","Fenwick Aldertree"}),"a second click folds it again")
    c.press(c.band(2))
    check(equal(c.words(),{"Raid · Molten Core · Grouped in Ironforge | 5 h ago · 8 players",
        "Party · Stormwind City | 7 h ago · 1 player"}),"a party folds too")
    c.press(c.band(2))
    check(c.slot("Fenwick Aldertree"),"and opens again")
    -- A press that began on another entry does not fold this one.
    c.s:fire(c.band(1),"OnMouseDown","LeftButton")
    c.tab("Earlier"):Click()
    c.tab("Recent"):Click()
    c.band(1):Click()
    check(c.band(1).entry.open==false,"a click without its own press does nothing")
end

-- A late joiner says where they joined; the others have no such line.
do
    local c=seeded(1280)
    local late=c.slot("Sylra Duskwhisper")
    check(late.late:IsShown() and late.late:GetText()=="joined in Deadmines","the late joiner reads where they joined")
    check(not c.slot(M).late:IsShown() and c.slot(M).late:GetText()=="","a member from the start has no joined line")
    check(select(3,late.name:GetPoint())==-7 and select(3,c.slot(M).name:GetPoint())==-14,"a name with a second line sits higher")
end

-- Search: it matches member names, keeps only the bands with a match and opens them.
do
    local c=seeded(1280)
    local search=assert(W.find(c.pane,function(f) return f.kind=="EditBox" end))
    search:SetText("IRONJAW")
    check(equal(c.words(),{"Party · Deadmines · Grouped in Westfall | 12 min ago · 4 players",M,"Brakk Ironjaw","Sylra Duskwhisper","Tovin Marlowe"}),
        "a match keeps its whole band, case-folded")
    c.tab("Recent"):Click()
    local empty=assert(W.find(c.pane,function(f) return f.kind=="FontString" and f:IsVisible() and f:GetText()=="No matching players." end))
    check(#c.slots()==0 and empty,"the other tabs lose their bands and say so")
    search:SetText("odrik")
    check(#c.slots()==8 and c.band(1).entry.open and c.band(1).entry.group.kind=="raid" and not c.band(2),
        "a member of the folded raid opens it and drops the unmatched party")
    local pager=assert(W.find(c.pane,function(f) return f.kind=="FontString" and f:IsVisible() and f:GetText()=="1 of 2" end))
    check(pager,"the opened raid pages")
    search:SetText("")
    check(c.band(1).entry.open==false and #c.slots()==3,"clearing the search folds the raid back")
    c.tab("Last hour"):Click()
    search:SetText("zzz")
    check(#c.slots()==0,"no match, no band")
    c.s:fire(search,"OnEscapePressed")
    check(search:GetText()=="" and #c.slots()==5,"Escape clears the search")
end

-- Paging: the narrow pane holds three lines; a band continues on the next page without its band row.
do
    local c=seeded()
    check(c.pane:IsVisible() and #c.slots()==3,"the 480 px pane holds three lines")
    local label=assert(W.find(c.pane,function(f) return f.kind=="FontString" and f:IsVisible() and f:GetText()=="1 of 2" end))
    check(label,"two pages for five lines")
    check(equal(c.words(),{"Party · Deadmines · Grouped in Westfall | 12 min ago · 4 players",M,"Brakk Ironjaw"}),"page one starts with the band")
    c.button("Next"):Click()
    check(equal(c.words(),{"Sylra Duskwhisper","Tovin Marlowe"}),"page two continues with the other members")
    c.s:routePointer({c.pane},"OnMouseWheel",1)
    check(#c.slots()==3 and c.slot(M),"the wheel pages back")
    c.s:routePointer({c.pane},"OnMouseWheel",-1)
    check(c.slot("Tovin Marlowe") and not c.slot(M),"and forward")
    c.button("Previous"):Click()
    c.tab("Recent"):Click()
    check(#c.slots()==3 and c.slot("Fenwick Aldertree"),"a tab opens on its first page")
end

-- Time tabs bucket on the group's end time; the minute turn moves a group on; no clock puts every group under Ended.
do
    local c=seeded(1280)
    check(c.tab("Last hour").selected and not c.tab("Recent").selected,"the first tab shows first")
    c.store.groups=(function(real)
        return function(...) c.reads=(c.reads or 0)+1; return real(...) end
    end)(c.store.groups)
    c.s:fire(c.pane,"OnUpdate",1)
    check((c.reads or 0)==0,"a second inside the same minute rebuilds nothing")
    c.now=c.now+3600
    c.s:fire(c.pane,"OnUpdate",1)
    check(c.reads==1 and #c.slots()==0,"an hour on, the group left the first tab")
    c.tab("Recent"):Click()
    check(c.band(1).entry.group.id==c.g1,"it moved to Recent, newest first")
    local last,real=c.tab("Earlier"),c.e.GetServerTime
    c.e.GetServerTime=function() return nil end
    c.pane:Refresh()
    last:Click()
    check(last.label:GetText()=="Ended" and c.band(1) and c.band(1).entry.group.id==c.g1,
        "without a clock every group sits under Ended")
    c.e.GetServerTime=real
    c.pane:Refresh()
    check(last.label:GetText()=="Earlier","the clock brings the tab name back")
end

-- Each time tab explains which groups it lists; the third says so when the clock is missing; leaving hides it.
do
    local c=seeded(1280)
    for _,example in ipairs({
        {"Last hour","You are in this group now, or it ended less than 1 hour ago."},
        {"Recent","The group ended at least 1 hour ago and less than 24 hours ago."},
        {"Earlier","The group ended at least 24 hours ago."},
    }) do
        local tab=c.tab(example[1])
        c.s:routePointer({tab},"OnEnter")
        check(c.e.GameTooltip:IsShown() and c.e.GameTooltip:GetOwner()==tab and c.e.GameTooltip:GetText()==example[2],
            example[1].." hover explains its range")
        c.s:fire(tab,"OnLeave")
        check(not c.e.GameTooltip:IsShown(),example[1].." leave hides the tooltip")
    end
    local real=c.e.GetServerTime
    c.e.GetServerTime=function() return nil end
    c.pane:Refresh()
    c.s:routePointer({c.tab("Ended")},"OnEnter")
    check(c.e.GameTooltip:GetText()=="The current time is unavailable. This tab shows groups of unknown age.","without a clock the third tab says so")
    c.e.GetServerTime=real
    c.pane:Refresh()
    check(not c.e.GameTooltip:IsShown(),"the clock coming back drops the stale help")
    c.s:routePointer({c.tab("Earlier")},"OnEnter")
    check(c.e.GameTooltip:GetText()=="The group ended at least 24 hours ago.","the clock coming back restores the third range help")
    c.s:fire(c.tab("Earlier"),"OnLeave")
    -- Hiding the hovered tab or the pane takes the tooltip with it.
    local tab=c.tab("Recent")
    c.s:routePointer({tab},"OnEnter")
    check(c.e.GameTooltip:IsShown(),"the hovered tab shows its help")
    c.s:fire(tab,"OnHide")
    check(not c.e.GameTooltip:IsShown(),"hiding the hovered tab hides the tooltip")
    c.s:routePointer({tab},"OnEnter")
    check(c.e.GameTooltip:IsShown(),"hovering again shows it")
    c.pane:Hide()
    check(not c.e.GameTooltip:IsShown(),"hiding the pane hides the tooltip")
    -- A shown scrim blocks the help.
    c.pane:Show()
    c.p.Shell.scrim:Show()
    c.s:fire(c.tab("Recent"),"OnEnter")
    check(not c.e.GameTooltip:IsShown(),"a blocked pointer shows no tab help")
    c.p.Shell.scrim:Hide()
    c.s:fire(c.tab("Recent"),"OnEnter")
    check(c.e.GameTooltip:IsShown(),"with the scrim gone the tab help shows again")
    c.s:fire(c.tab("Recent"),"OnLeave")
end

-- Saved players show a fixed-width chip instead of the add buttons.
do
    local c=seeded(1280)
    local friend,listed,plain=c.slot("Tovin Marlowe"),c.slot("Sylra Duskwhisper"),c.slot(M)
    check(friend.chip:IsShown() and friend.chip.caption:GetText()=="Friend" and not friend.addFriend:IsShown() and not friend.addList:IsShown(),
        "a Friend shows the Friend chip and no buttons")
    check(listed.chip:IsShown() and listed.chip.caption:GetText()=="Blacklist" and not listed.addFriend:IsShown(),
        "a Blacklisted player shows the Blacklist chip")
    check(friend.chip:GetWidth()==listed.chip:GetWidth() and friend.chip:GetWidth()==84,"both chips share one width")
    check(not plain.chip:IsShown() and plain.addFriend:IsShown() and plain.addList:IsShown(),"a stranger shows the two buttons")
    check(plain.addFriend:GetWidth()==28 and plain.addFriend:GetHeight()==28 and plain.addList:GetWidth()==28,"the buttons are 28 px targets")
    check(plain.addFriend.icon.texCoord[1]==(0*32+4)/128 and plain.addList.icon.texCoord[1]==(1*32+4)/128,
        "they draw the Friends and Blacklist glyphs")
    c.s:fire(plain.addFriend,"OnEnter")
    check(c.e.GameTooltip:IsShown() and c.e.GameTooltip:GetText()=="Add friend","the first button is named")
    c.s:fire(plain.addFriend,"OnLeave")
    c.s:fire(plain.addList,"OnEnter")
    check(c.e.GameTooltip:GetText()=="Add to Blacklist","the second button is named")
    c.s:fire(plain.addList,"OnLeave")
    -- A saved player shows the chip as soon as the book changes, without a reopen.
    c.s:add("Brakk Ironjaw",W.guid(2),nil,"friend")
    c.p.Signals.emit("bookChanged")
    check(c.slot("Brakk Ironjaw").chip:IsShown() and c.slot("Brakk Ironjaw").chip.caption:GetText()=="Friend"
        and not c.slot("Brakk Ironjaw").addFriend:IsShown(),"a book change repaints the chips while shown")
end

-- Detail: name, "Class · Level · Faction", grouped in, group, and one played line per instance, newest first.
do
    local c=seeded(1280)
    local facts=c.facts()
    check(c.has(facts,"Select a player to see details"),"nothing selected, the detail says so")
    c.press(c.slot(M))
    facts=c.facts()
    check(facts[1]==M and facts[2]=="Priest  ·  Level 60  ·  Alliance" and facts[3]=="Grouped in: Westfall · 12 min ago"
        and facts[4]=="Played in: Deadmines" and not c.has(facts,"Group: Party · 4 players"),
        "the detail reads the player's facts, with no Group line: "..table.concat(facts," | "))
    check(c.slot(M).selected and c.slot(M).leadingEdge:IsShown() and not c.slot("Brakk Ironjaw").selected,"the selected row is marked")
    local detail=c.detail()
    local buttons={}
    for _,child in ipairs(detail.children) do if child.kind=="Button" and child:IsVisible() then buttons[#buttons+1]=child.label:GetText() end end
    check(equal(buttons,{"Add friend","Add to Blacklist"}),"an unsaved player offers the two buttons")
    c.press(c.slot("Sylra Duskwhisper"))
    facts=c.facts()
    check(c.has(facts,"Grouped in: Deadmines · 12 min ago") and c.has(facts,"Blacklist"),"a late joiner is grouped where they joined; a saved player shows the chip")
    buttons={}
    for _,child in ipairs(detail.children) do if child.kind=="Button" and child:IsVisible() then buttons[#buttons+1]=child.label:GetText() end end
    check(#buttons==0,"and no buttons")
    c.tab("Earlier"):Click()
    c.press(c.slot("Rosalind Pike"))
    facts=c.facts()
    check(facts[2]=="Shaman  ·  Level 45  ·  Alliance" and facts[4]=="Played in: Uldaman" and facts[5]=="Played in: Zul'Farrak",
        "several instances list newest first: "..table.concat(facts," | "))
    -- A member whose player row is gone still shows from the group entry.
    c.store.player=function() return nil end
    c.pane:Refresh()
    facts=c.facts()
    check(facts[1]=="Rosalind Pike" and facts[2]=="Shaman" and facts[3]=="Grouped in: Stranglethorn Vale · 3 d ago",
        "a missing player row falls back to the group entry: "..table.concat(facts," | "))
end

-- A press that began on a row the list has since moved does not select the row now under it.
do
    local c=seeded(1280)
    c.tab("Recent"):Click()
    local slot=c.slot("Fenwick Aldertree")
    c.s:fire(slot,"OnMouseDown","LeftButton")
    c.press(c.band(1))
    check(slot.entry.member and slot.entry.member.name~="Fenwick Aldertree","the unfolded raid took over the slot")
    slot:Click()
    check(c.pane:Selected()==nil and c.has(c.facts(),"Select a player to see details"),"a stale press selects nothing")
    c.s:fire(slot,"OnMouseDown","LeftButton")
    slot:Click()
    check(c.pane:Selected()==slot.entry,"a fresh press selects")
end

-- A dialog over the page blocks the list; a selection the search hides is gone when the search clears; the pane opens on a filled tab.
do
    local c=seeded(1280)
    local S=c.p.Shell
    local slot=c.slot(M)
    S.scrim:Show()
    c.press(slot)
    check(c.pane:Selected()==nil,"a click under the scrim selects nothing")
    S.scrim:Hide()
    c.press(slot)
    check(c.pane:Selected()~=nil,"and works again without it")
    local search=assert(W.find(c.pane,function(f) return f.kind=="EditBox" end))
    search:SetText("odrik")
    search:SetText("")
    c.tab("Last hour"):Click() -- the search jumped to the raid's tab and clearing keeps it
    check(c.pane:Selected()==nil and not c.slot(M).selected,"a selection hidden by the search does not come back")
    c.press(c.slot(M))
    c.now=c.now+3600
    c.s:fire(c.pane,"OnUpdate",1)
    check(c.pane:Selected()==nil and c.has(c.facts(),"No matching players.")==false,"a group that moved to another tab drops its selection")
    c.now=c.now-3600
    c.pane:Refresh()
    check(c.pane:Selected()==nil and not c.slot(M).selected,"and does not get it back")
    local old=W.world()
    old.group{kind="party",place="Westfall",ago=3*86400,members={W.member(M,1,"PRIEST")}}
    old.show(1280)
    check(old.tab("Earlier").selected and #old.slots()==2,"with only an old group the pane opens on Earlier")
end

-- Rows the pane cannot show are dropped: a group with no member, and a member with no name or no GUID.
do
    local c=seeded(1280)
    local real=c.store.groups
    c.store.groups=function(...)
        local list={table.unpack(real(...))}
        list[#list+1]={id=901,kind="party",place="Duskwood",played={},endAt=c.now-30,members={}}
        list[#list+1]={id=902,kind="party",place="Redridge",played={},endAt=c.now-40,members={{guid=W.guid(77)},{name="No Guid"}}}
        list[#list+1]={id=903,kind="party",place="Elwynn Forest",played={},endAt=c.now-50,members={{guid=W.guid(78)},
            {guid=W.guid(79),name="Hale Valorn"}}}
        return list
    end
    c.pane:Refresh()
    local words=c.words()
    check(#words==7 and words[1]:find("Party · Deadmines",1,true) and words[6]:find("Elwynn Forest",1,true)
        and words[6]:find("1 player",1,true) and words[7]=="Hale Valorn",
        "an empty group and a group of unusable members get no band; a nameless member is not counted: "..table.concat(words," | "))
    local search=assert(W.find(c.pane,function(f) return f.kind=="EditBox" end))
    search:SetText("duskwood")
    check(#c.slots()==0,"the search does not bring an empty group back")
end

-- A band click while a search is on changes nothing, and does not change how the band comes back when the search clears.
do
    local c=seeded(1280)
    c.tab("Recent"):Click()
    local search=assert(W.find(c.pane,function(f) return f.kind=="EditBox" end))
    search:SetText("fenwick")
    check(c.band(1).entry.open and c.slot("Fenwick Aldertree"),"a match opens its band")
    c.press(c.band(1))
    check(c.band(1).entry.open and c.slot("Fenwick Aldertree"),"a band click during the search folds nothing")
    search:SetText("")
    check(c.slot("Fenwick Aldertree") and c.band(2).entry.open,"the party is still open when the search clears")
    c.press(c.band(2))
    check(c.band(2).entry.open==false and not c.slot("Fenwick Aldertree"),"and a click now folds it")
end

-- A dialog over the page also blocks paging and the tabs; each works again once it closes.
do
    local c=seeded()
    local S=c.p.Shell
    local function page() return W.find(c.pane,function(f) return f.kind=="FontString" and f:IsVisible() and f:GetText()=="1 of 2" end) end
    S.scrim:Show()
    c.s:routePointer({c.pane},"OnMouseWheel",-1)
    check(page() and c.slot(M),"the wheel does not page under the scrim")
    c.tab("Recent"):Click()
    check(c.tab("Last hour").selected and not c.tab("Recent").selected and c.slot(M),"a tab click under the scrim changes nothing")
    S.scrim:Hide()
    c.s:routePointer({c.pane},"OnMouseWheel",-1)
    check(not page() and c.slot("Tovin Marlowe"),"the wheel pages again without it")
    c.tab("Recent"):Click()
    check(c.tab("Recent").selected and not c.tab("Last hour").selected and c.slot("Fenwick Aldertree"),"and the tab opens")
end

-- Without an address book the add buttons are off, in the row and in the detail, and a press adds nothing; with it they work.
do
    local c=seeded(1280)
    local S=c.p.Shell
    local A=c.p.manual
    local store=A.store
    c.press(c.slot(M))
    local function named(text)
        return assert(W.find(c.detail(),function(f) return f.kind=="Button" and f:IsVisible() and f.label:GetText()==text end))
    end
    A.store=nil
    c.pane:Refresh()
    check(not named("Add friend"):IsEnabled() and not named("Add to Blacklist"):IsEnabled(),"the detail buttons are off without a book")
    check(not c.slot(M).addFriend:IsEnabled() and not c.slot(M).addList:IsEnabled(),"and so are the row buttons")
    named("Add friend"):Click()
    check(not S.editor.IsShown(),"a press on a disabled detail button opens no editor")
    A.store=store
    c.pane:Refresh()
    check(named("Add friend"):IsEnabled() and named("Add to Blacklist"):IsEnabled(),"the buttons come back with the book")
    named("Add friend"):Click()
    check(S.editor.IsShown() and S.editor.controls.formName:GetText()==M,"and the press opens the editor")
end

-- Clear list asks first; confirming drops groups and strangers but keeps a Friend's row.
do
    local c=seeded(1280)
    local clear=assert(c.button("Clear list"))
    check(clear:IsEnabled(),"Clear list is available with groups listed")
    clear:Click()
    local dialog=assert(c.e.WhowhoGroupClearDialog)
    check(dialog:IsShown() and c.p.Shell.scrim:IsShown() and #c.store.groups(3)==4 and c.store.player(3,W.guid(1)),
        "the click only asks; nothing is cleared yet")
    local texts={}
    for _,child in ipairs(dialog.children) do if child.kind=="FontString" then texts[#texts+1]=child:GetText() end end
    check(c.has(texts,"Clear the PvE group list?") and c.has(texts,"All PvE groups and their players are removed. Your Friends’ rows and PvP groups stay."),
        "the dialog names the action and says Friends' rows stay")
    local cancel=assert(W.find(dialog,function(f) return f.kind=="Button" and f.label:GetText()=="Cancel" end))
    cancel:Click()
    check(not dialog:IsShown() and not c.p.Shell.scrim:IsShown() and #c.store.groups(3)==4,"Cancel closes it and keeps everything")
    clear:Click()
    c.p.Shell.scrim:Show()
    c.s:fire(c.p.Shell.scrim,"OnMouseDown")
    check(not dialog:IsShown() and #c.store.groups(3)==4,"a click outside closes it too")
    clear:Click()
    local confirm=assert(W.find(dialog,function(f) return f.kind=="Button" and f.label:GetText()=="Clear list" end))
    confirm:Click()
    check(not dialog:IsShown() and #c.store.groups(3)==0 and c.store.player(3,W.guid(1))==nil and c.store.player(3,W.guid(4)),
        "confirming empties the groups and the strangers; the Friend's row stays")
    check(#c.slots()==0 and not clear:IsEnabled(),"the list is empty and Clear list is off")
    local empty=assert(W.find(c.pane,function(f) return f.kind=="FontString" and f:IsVisible() and f:GetText()=="Players you group with appear here." end))
    check(empty,"the empty state says where players appear")
    check(c.has(c.facts(),"Select a player to see details")==false and c.has(c.facts(),"Players you group with appear here."),
        "the detail pane carries the empty state too")
end

-- Confirming Clear tells the panes (groupsChanged) and keeps the PvP groups; Cancel tells nothing.
do
    local c=seeded(1280)
    assert(c.store.pvp.begin(3,{kind="battleground",place="Warsong Gulch"},c.now))
    local emits=0
    c.p.Signals.on("groupsChanged",function() emits=emits+1 end)
    local dialog
    c.button("Clear list"):Click()
    dialog=c.e.WhowhoGroupClearDialog
    W.find(dialog,function(f) return f.kind=="Button" and f.label:GetText()=="Cancel" end):Click()
    check(emits==0 and #c.store.groups(3)==4,"Cancel emits nothing")
    c.button("Clear list"):Click()
    W.find(dialog,function(f) return f.kind=="Button" and f.label:GetText()=="Clear list" end):Click()
    check(emits>=1 and #c.store.groups(3)==0 and #c.store.pvp.groups(3)==1 and c.store.player(3,W.guid(4)),
        "Clear emits groupsChanged, keeps the PvP group and the Friend's row")
end

-- A confirmed Clear is a user edit: it marks the save reminder (PvE and PvP lists); Cancel does not.
do
    for _,mode in ipairs({"pve","pvp"}) do
        local c=seeded(1280)
        assert(c.store.pvp.begin(3,{kind="battleground",place="Warsong Gulch"},c.now))
        local marks=0
        local real=c.p.SaveReminder.mark
        c.p.SaveReminder.mark=function(...) marks=marks+1; return real(...) end
        local function open() c.p.GroupClear.Open(c.p.Shell.window,mode) end
        open()
        local dialog=c.e.WhowhoGroupClearDialog
        W.find(dialog,function(f) return f.kind=="Button" and f.label:GetText()=="Cancel" end):Click()
        check(marks==0,mode.." Cancel does not mark the reminder")
        open()
        W.find(dialog,function(f) return f.kind=="Button" and f.label:GetText()=="Clear list" end):Click()
        check(marks==1 and #c.store.groups(3)==(mode=="pve" and 0 or 4),mode.." a confirmed Clear marks the reminder once and clears")
    end
end

-- A confirmation that waited through a change of store is dropped, not applied to the new one.
do
    local c=seeded(1280)
    c.button("Clear list"):Click()
    local dialog=c.e.WhowhoGroupClearDialog
    local confirm=assert(W.find(dialog,function(f) return f.kind=="Button" and f.label:GetText()=="Clear list" end))
    c.s:fire(c.p.Shell.window,"OnHide")
    check(not dialog:IsShown(),"hiding the window closes the confirmation")
    c.p.Shell.window:Show()
    c.button("Clear list"):Click()
    -- A reload of the saved data replaces the store while the question is open.
    local _,newer=c.p.GroupStore.open({version=1,regions={}},{})
    assert(newer.beginGroup(3,{kind="party",place="Westfall"},c.now))
    confirm:Click()
    check(not dialog:IsShown() and #newer.groups(3)==1 and #c.store.groups(3)==4,"a confirmation for another store clears neither")
    -- A change of region while it is open drops it too.
    c.button("Clear list"):Click()
    local active=c.p.GroupStore.active
    local cleared,clearReal=0,active.clear
    active.clear=function(...) cleared=cleared+1; return clearReal(...) end
    c.p.manual.region=4
    confirm:Click()
    c.p.manual.region=3
    check(not dialog:IsShown() and cleared==0 and #active.groups(3)==1,"a confirmation for another region clears nothing")

end

-- No groups at all: the empty state, nothing selectable, Clear list off.
do
    local c=W.world()
    c.show(1280)
    local empty=assert(W.find(c.pane,function(f) return f.kind=="FontString" and f:IsVisible() and f:GetText()=="Players you group with appear here." end))
    check(empty and #c.slots()==0 and not c.button("Clear list"):IsEnabled(),"a fresh install shows the empty state")
    c.group{kind="party",place="Westfall",ago=60,members={W.member(M,1,"PRIEST")}}
    c.p.Signals.emit("groupsChanged")
    check(#c.slots()==2 and not empty:IsShown() and c.button("Clear list"):IsEnabled(),"a new group repaints the shown pane")
    c.p.Shell.SetEncountersView("blacklist")
    c.group{kind="party",place="Duskwood",ago=30,members={W.member("Brakk Ironjaw",2,"WARRIOR")}}
    local reads=0
    local real=c.store.groups
    c.store.groups=function(...) reads=reads+1; return real(...) end
    c.p.Signals.emit("groupsChanged")
    c.p.Signals.emit("bookChanged")
    check(reads==0,"a hidden pane is not repainted")
    c.p.Shell.SetEncountersView("group")
    check(reads==1 and #c.slots()==4,"it catches up when shown")
end

-- The switch: one row under the title; it shows one of three panes; a banner click lands on Blacklist.
for _,french in ipairs({false,true}) do
    local c=W.world()
    if french then
        c.e.GetLocale=function() return "frFR" end
        c.p.InitLanguage()
    end
    local S=c.p.Shell
    c.p.Toggle()
    S.SetSection("encounters")
    local tag=french and "FR" or "EN"
    local switch=S.viewSwitch
    local names={french and "Liste noire" or "Blacklist",french and "Groupe JcE" or "PvE group",french and "Groupe JcJ" or "PvP group"}
    check(S.encountersView=="blacklist" and S.encounters:IsShown() and not S.groups:IsShown() and switch:IsShown(),
        tag.." the page opens on Blacklist")
    local buttons={}
    for _,child in ipairs(switch.children) do if child.kind=="Button" then buttons[#buttons+1]=child end end
    check(#buttons==3 and buttons[1].label:GetText()==names[1] and buttons[2].label:GetText()==names[2] and buttons[3].label:GetText()==names[3],
        tag.." the switch reads "..table.concat(names," | "))
    local manual,recorded=c.p.L("Manual checks use target, group, guild and Recent Allies."),
        c.p.L("Players you group with are recorded here for 30 days.")
    check(S.footer:GetText()==manual,tag.." the Blacklist view keeps the usual footer")
    buttons[2]:Click()
    check(S.encountersView=="group" and S.groups:IsShown() and not S.encounters:IsShown() and not S.pvpGroups:IsShown(),tag.." PvE group shows its pane only")
    check(S.footer:GetText()==recorded and (french or recorded:find("30 days",1,true))
        and (not french or recorded:find("30 jours",1,true)),tag.." the PvE view says what it records: "..S.footer:GetText())
    buttons[1]:Click()
    check(S.encountersView=="blacklist" and S.encounters:IsShown() and not S.groups:IsShown(),tag.." Blacklist brings the encounters back")
    check(S.footer:GetText()==manual,tag.." and the usual footer")
    local searchY=-select(3,assert(W.find(S.encounters,function(f) return f.kind=="EditBox" end)):GetPoint())
    local groupSearchY=-select(3,assert(W.find(S.groups,function(f) return f.kind=="EditBox" end)):GetPoint())
    check(searchY==80 and groupSearchY==80,tag.." the search of both panes sits 14 px under the band: the switch takes no row")
    check(switch:GetWidth()<=S.encounters:GetWidth()-48,tag.." the switch fits the narrow pane")
    buttons[1]:Click()
    S.scrim:Show()
    buttons[2]:Click()
    check(S.encountersView=="blacklist",tag.." a dialog open over the page blocks the switch")
    S.scrim:Hide()
    buttons[2]:Click()
    check(S.encountersView=="group",tag.." and the switch works again once it closes")
    check(S.footer:GetText()==recorded,tag.." the Group footer is on")
    S.SetEncountersView("blacklist")
    S.SetSection("friend")
    check(S.footer:GetText()==manual,tag.." leaving the page restores the usual footer")
    check(not switch:IsShown() and not S.encounters:IsShown() and not S.groups:IsShown(),tag.." other pages hide the switch and both panes")
    S.SetEncountersView("group")
    check(not S.groups:IsShown() and S.footer:GetText()==manual,tag.." choosing a view elsewhere shows nothing")
    S.SetSection("encounters")
    check(S.groups:IsShown() and not S.encounters:IsShown() and S.footer:GetText()==recorded,tag.." the choice lasts for the session")
    -- A notice on screen is not replaced by a view change.
    S.footer:SetText("Saved")
    S.SetEncountersView("blacklist")
    check(S.footer:GetText()=="Saved",tag.." a notice outlives the switch")
end

-- The switch lives in the title band, right-aligned with the list, centred on the title: wide, intermediate and compact.
for _,viewport in ipairs({1500,1150,940,500}) do
    for _,french in ipairs({false,true}) do
        local c=W.world()
        if french then
            c.e.GetLocale=function() return "frFR" end
            c.p.InitLanguage()
        end
        c.e.UIParent:SetSize(viewport,800)
        local S=c.p.Shell
        c.p.Toggle()
        S.Layout()
        S.SetSection("encounters")
        local switch=S.viewSwitch
        local tag=(french and "FR " or "EN ")..S.layoutMode.." "..viewport
        local point,relative,relativePoint,x,y=switch:GetPoint()
        check(point=="TOPRIGHT" and relative==S.encounters and relativePoint=="TOPLEFT" and -y==20,
            tag.." the switch hangs from its top right corner in the title band")
        check(-y>=0 and -y+switch:GetHeight()<=66 and -y+switch:GetHeight()/2==33,
            tag.." and sits inside the 66 px band, centred on the title row (15 to 51)")
        for _,view in ipairs({"blacklist","group","pvp"}) do
            S.SetEncountersView(view)
            local pane=({blacklist=S.encounters,group=S.groups,pvp=S.pvpGroups})[view]
            local search=assert(W.find(pane,function(f) return f.kind=="EditBox" end))
            local tab=assert(W.find(pane,function(f) return f.kind=="Button" and f.underline end))
            check(x==select(2,search:GetPoint())+search:GetWidth() and select(2,search:GetPoint())==24,
                tag.." "..view.." the switch right edge is the list right edge (the search box's)")
            check(select(3,search:GetPoint())==-80 and select(3,tab:GetPoint())==-118,
                tag.." "..view.." search at 80 and tabs at 118: the list gained the switch row")
            local title=pane.title
            -- The shell caps the title at the room left of the switch: 24 in, 12 clear of the switch.
            local room=math.max(1,x-switch:GetWidth()-12-24)
            check(title:GetWidth()==room and 24+title:GetWidth()+12<=x-switch:GetWidth(),
                tag.." "..view.." the title is capped 12 px before the switch, so they never overlap")
            -- A title that does not fit is hidden, never truncated.
            check(title:IsShown()==(room>=math.ceil(title:GetUnboundedStringWidth())),tag.." "..view.." the title shows only when it fits its room")
            if french and viewport==500 then
                check(not title:IsShown(),tag.." "..view.." a narrow French title is hidden")
            end
        end
        check(x<=S.encounters:GetWidth()-24,tag.." the switch stays inside the pane")
    end
end

-- Other pages keep their headers and show no switch.
do
    local c=W.world()
    local S=c.p.Shell
    c.p.Toggle()
    S.Layout()
    for _,section in ipairs({"friend","blacklist","guildBlacklist","settings","achievements","encounters"}) do
        S.SetSection(section)
        check(S.viewSwitch:IsShown()==(section=="encounters"),section.." shows the switch only on Encounters")
    end
    check(S.settings.header:GetHeight()==66 and S.achievements.header:GetHeight()==66 and S.encounters.header:GetHeight()==66
        and S.groups.header:GetHeight()==66,"the page headers keep their 66 px height")
end

-- A Blacklist banner always opens the encounter, whatever the page showed before.
do
    local c=W.world()
    local person=c.s:add("Aria Stone","ga1")
    local id=c.record(person,100)
    c.show(1280)
    local S=c.p.Shell
    check(S.encountersView=="group" and S.groups:IsShown(),"the Group view was on")
    local _,_,byId=c.ledger.groups(3,c.now)
    S.OpenEncounter({id=id,key=byId[id].episodeKeys[id]},function() return true end)
    check(S.encountersView=="blacklist" and S.encounters:IsShown() and not S.groups:IsShown() and S.section=="encounters",
        "OpenEncounter forces Blacklist and lands on the encounter pane")
    S.OpenEncounter({id=id,key=byId[id].episodeKeys[id]},function() return false end)
    S.SetEncountersView("group")
    S.OpenEncounter({id=id,key=byId[id].episodeKeys[id]},function() return false end)
    check(S.encountersView=="group","a refused banner leaves the view alone")
end

-- Narrow window (the 480 px minimum) and French: nothing overlaps, everything stays inside the pane.
for _,french in ipairs({false,true}) do
    local c=W.world()
    W.seed(c)
    if french then
        c.e.GetLocale=function() return "frFR" end
        c.p.InitLanguage()
    end
    c.show()
    local tag=(french and "FR" or "EN").." narrow"
    local S=c.p.Shell
    check(S.layoutMode=="compact" and c.pane:GetWidth()==380,tag.." the pane is the 380 px compact one")
    local L=c.p.L
    T.checkTabs(c.p,c.pane,{L("Last hour"),L("Recent"),L("Earlier")},1)
    local width=c.pane:GetWidth()-48
    for _,slot in ipairs(c.slots()) do
        check(slot:GetWidth()==width and slot:GetHeight()==50,tag.." each line is as wide as the list")
        if slot.entry.member then
            local right=select(2,slot.name:GetPoint())+slot.name:GetWidth()
            local friendLeft=slot:GetWidth()+select(2,slot.addFriend:GetPoint())-slot.addFriend:GetWidth()
            local listLeft=slot:GetWidth()+select(2,slot.addList:GetPoint())-slot.addList:GetWidth()
            local chipLeft=slot:GetWidth()+select(2,slot.chip:GetPoint())-slot.chip:GetWidth()
            check(right<=friendLeft and right<=chipLeft and friendLeft+slot.addFriend:GetWidth()<=listLeft
                and listLeft+slot.addList:GetWidth()<=slot:GetWidth()-12,tag.." the name, the buttons and the chip do not overlap")
            check(slot.chip.caption:GetUnboundedStringWidth()<=slot.chip:GetWidth()-8,tag.." the chip text fits its chip")
        else
            local band=slot.band
            check(band.count:GetUnboundedStringWidth()+8+12+14<=slot:GetWidth()-12,tag.." the band count fits beside the fold chevron")
        end
    end
    local clear=c.button(L("Clear list"))
    local clearLeft=24+width-clear:GetWidth()
    check(clearLeft>=24+24+72+24,tag.." Clear list keeps clear of the pager")
    c.press(c.slot(M) or c.slots()[2])
    local card=c.detail()
    local cardHeight=card:GetHeight()
    check(card:IsVisible() and card:GetWidth()==width and cardHeight==222,tag.." the stacked card is as wide as the list and 222 px high")
    local function rect(button)
        local _,x,y=button:GetPoint()
        return {x,y,x+button:GetWidth(),y+button:GetHeight()}
    end
    local buttons={}
    for _,child in ipairs(card.children) do if child.kind=="Button" and child:IsVisible() then buttons[#buttons+1]=child end end
    check(#buttons==2,tag.." the card offers both buttons")
    local a,b=rect(buttons[1]),rect(buttons[2])
    check(a[1]>=0 and a[3]<=width and b[1]>=0 and b[3]<=width and (a[3]<=b[1] or b[3]<=a[1] or a[4]<=b[2] or b[4]<=a[2]),
        tag.." the buttons stay inside the card and clear of each other")
    local view=assert(W.find(card,function(f) return f.kind=="ScrollFrame" end))
    local top=math.max(a[4],b[4])
    check(-select(3,view:GetPoint())+view:GetHeight()<=cardHeight-top and view:GetHeight()>=1,tag.." the text area ends above the buttons")
end

-- An open group is current whatever its saved end: tab 1 and "Just now"; the same end on a closed group sits in Recent.
do
    local c=W.world()
    local m=W.member(M,1,"PRIEST")
    local at=c.now-2*3600
    local id=assert(c.store.beginGroup(3,{kind="party",place="Westfall"},at))
    assert(c.store.noteMember(3,{guid=m.guid,name=m.name,class=m.class,kind="party",place="Westfall"},at,"2026-12-05")~=nil)
    assert(c.store.groupMember(3,id,{guid=m.guid,name=m.name,class=m.class},at))
    c.show(1280)
    check(equal(c.words(),{"Party · Westfall | Just now · 1 player",M}),"an open group two hours old is in Last hour and reads Just now")
    c.press(c.slot(M))
    check(c.has(c.facts(),"Grouped in: Westfall · Just now"),"the detail of an open group reads Just now: "..table.concat(c.facts()," | "))
    assert(c.store.endGroup(3,id,at))
    c.p.Signals.emit("groupsChanged")
    check(#c.words()==0,"the same group closed leaves Last hour")
    c.tab("Recent"):Click()
    check(equal(c.words(),{"Party · Westfall | 2 h ago · 1 player",M}),"closed, it sits in Recent with its age")
end

-- A refresh skipped while the handler backs off is repainted on the next minute check, not lost.
do
    local c=seeded(1280)
    local real,broken=c.pane.Refresh,true
    local reports=0
    c.s.errorHandler=function() reports=reports+1 end
    c.pane.Refresh=function(self,...) if broken then error("boom",0) end return real(self,...) end
    c.p.Signals.emit("groupsChanged")
    c.p.Signals.emit("groupsChanged")
    c.p.Signals.emit("groupsChanged")
    check(reports==2,"two throws are reported; the third emit is skipped by back-off")
    broken=false
    c.group{kind="party",place="Duskwood",ago=30,members={W.member("Brakk Ironjaw",2,"WARRIOR")}}
    check(#c.slots()==5,"the new group is not shown yet")
    c.s:fire(c.pane,"OnUpdate",1)
    check(#c.slots()==7,"the next tick repaints the skipped refresh")
    c.s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
end

-- The bookChanged handler backs off on its own: its skipped refresh is repainted on the next minute check too.
do
    local c=seeded(1280)
    local real,broken=c.pane.Refresh,true
    local reports=0
    c.s.errorHandler=function() reports=reports+1 end
    c.pane.Refresh=function(self,...) if broken then error("boom",0) end return real(self,...) end
    c.p.Signals.emit("bookChanged")
    c.p.Signals.emit("bookChanged")
    c.p.Signals.emit("bookChanged")
    check(reports==2,"two bookChanged throws are reported; the third emit is skipped by back-off")
    broken=false
    c.group{kind="party",place="Duskwood",ago=30,members={W.member("Brakk Ironjaw",2,"WARRIOR")}}
    check(#c.slots()==5,"the new group is not shown yet")
    c.s:fire(c.pane,"OnUpdate",1)
    check(#c.slots()==7,"the next tick repaints the refresh skipped for bookChanged")
    c.s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
end

-- The guildClassChanged handler backs off on its own too: its skipped refresh is repainted on the next minute check.
do
    local c=seeded(1280)
    local real,broken=c.pane.Refresh,true
    local reports=0
    c.s.errorHandler=function() reports=reports+1 end
    c.pane.Refresh=function(self,...) if broken then error("boom",0) end return real(self,...) end
    c.p.Signals.emit("guildClassChanged")
    c.p.Signals.emit("guildClassChanged")
    c.p.Signals.emit("guildClassChanged")
    check(reports==2,"two guildClassChanged throws are reported; the third emit is skipped by back-off")
    broken=false
    c.group{kind="party",place="Duskwood",ago=30,members={W.member("Brakk Ironjaw",2,"WARRIOR")}}
    check(#c.slots()==5,"the new group is not shown yet")
    c.s:fire(c.pane,"OnUpdate",1)
    check(#c.slots()==7,"the next tick repaints the refresh skipped for guildClassChanged")
    c.s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
end

-- A throwing Group pane layout is reported once and the Achievements pane is still arranged.
do
    local c=seeded(1280)
    local reports,arranged={},0
    c.s.errorHandler=function(err) reports[#reports+1]=err end
    c.pane.Arrange=function() error("layout boom",0) end
    local ach=c.p.Shell.achievements
    local real=ach.Arrange
    ach.Arrange=function(...) arranged=arranged+1; return real(...) end
    c.p.Shell.Layout()
    check(#reports==1 and tostring(reports[1]):find("layout boom",1,true),"the layout error is reported once")
    check(arranged==1,"the Achievements pane is still arranged")
    c.s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
end

-- Accented capitals: query and stored text fold alike (UTF-8 aware); accents are kept, so e does not match è.
do
    local c=W.world()
    c.group{kind="party",place="Monastère Écarlate",ago=60,played={{id=1,name="Écho"}},members={W.member("Élise Durand",1,"MAGE")}}
    c.show(1280)
    local search=assert(W.find(c.pane,function(f) return f.kind=="EditBox" end))
    for _,q in ipairs({"monAstèR","Mona","MONASTÈRE","écho","ÉCHO","élise","ÉLISE"}) do
        search:SetText(q)
        check(#c.slots()==2,"the query "..q.." finds the group")
    end
    search:SetText("monastere")
    check(#c.slots()==0,"an unaccented e does not match è")
end

-- Clearing the search never jumps, even from an empty tab.
do
    local c=W.world()
    c.group{kind="party",place="Westfall",ago=60,members={W.member("Anna Vale",1)}}
    c.show(1280)
    local search=assert(W.find(c.pane,function(f) return f.kind=="EditBox" end))
    c.tab("Recent"):Click()
    search:SetText("x"); search:SetText("")
    check(c.tab("Recent").selected,"clearing from an empty tab keeps it")
end

-- Search by place and the tab jump: a new query moves to the first tab with hits, marks the found member, keeps a tab with hits.
do
    local c=seeded(1280)
    local search=assert(W.find(c.pane,function(f) return f.kind=="EditBox" end))
    local function marked()
        local n=0
        for _,slot in ipairs(c.slots()) do if slot.entry.member and slot.selected then n=n+1 end end
        return n
    end
    check(c.tab("Last hour").selected,"the pane opens on the Last hour tab")
    search:SetText("IRONFORGE")
    check(c.tab("Recent").selected and c.band(1).entry.group.kind=="raid" and c.band(1).entry.open and #c.slots()==8,
        "a place hit jumps to its tab and opens the raid (the page holds eight lines), case-folded")
    check(marked()==0,"a place hit marks no member")
    search:SetText("")
    check(c.tab("Recent").selected,"clearing the search keeps the tab")
    search:SetText("molten core")
    check(c.tab("Recent").selected and c.band(1).entry.group.kind=="raid" and marked()==0,"a played-in instance finds its group")
    search:SetText("uldaman")
    check(c.tab("Earlier").selected and c.slot("Rosalind Pike") and marked()==0,"the second instance of a group finds it too")
    search:SetText("deadmines")
    check(c.tab("Last hour").selected and #c.slots()==5 and marked()==0,"a played-in or joined-in place finds the group")
    search:SetText("kaelen")
    check(c.tab("Earlier").selected and c.slot("Kaelen Brightforge").selected and not c.slot("Rosalind Pike").selected and marked()==1,
        "a name hit in another tab switches the tab and marks the member only")
    check(c.pane:Selected()==nil,"the mark is not a selection")
    search:SetText("isolde")
    check(c.tab("Recent").selected and c.slot("Isolde Farrow") and c.slot("Isolde Farrow").selected,
        "the page holding the found member is shown")
    search:SetText("")
    c.tab("Last hour"):Click()
    search:SetText("e")
    check(c.tab("Last hour").selected,"a tab with hits stays")
    c.tab("Recent"):Click()
    search:SetText("r")
    check(c.tab("Recent").selected,"a tab with hits stays even when an earlier tab has hits too")
    c.tab("Last hour"):Click()
    search:SetText("zzz")
    check(c.tab("Last hour").selected and #c.slots()==0,"no hit anywhere keeps the tab")
    c.tab("Earlier"):Click()
    search:SetText("tovin")
    check(c.tab("Last hour").selected and c.slot("Tovin Marlowe").selected,"a new query from another tab jumps back")
end

-- A search mark yields to a real selection and returns when the selection clears; a missing place is found by "Unknown".
do
    local c=seeded(1280)
    local search=assert(W.find(c.pane,function(f) return f.kind=="EditBox" end))
    search:SetText("o")
    local function marked()
        local n=0
        for _,slot in ipairs(c.slots()) do if slot.entry.member and slot.selected then n=n+1 end end
        return n
    end
    check(marked()>1,"a broad search marks several members")
    c.press(c.slot("Tovin Marlowe"))
    check(marked()==1 and c.slot("Tovin Marlowe").selected,"a click leaves only the clicked member selected")
    c.tab("Recent"):Click(); c.tab("Last hour"):Click()
    check(marked()>1,"the marks return when the selection clears")
end
do
    local c=W.world()
    c.group{kind="party",place="Westfall",ago=60,members={W.member("Anna Vale",1)}}
    c.e.WhowhoGroupDB.regions[3].groups[1].place=nil
    c.show(1280)
    local search=assert(W.find(c.pane,function(f) return f.kind=="EditBox" end))
    search:SetText("unknown")
    check(#c.slots()==2,"a group with no place is found by the Unknown text its band shows")
end

-- A selection that leaves the tab's list at the minute turn is cleared before the bind: the remaining hit stays marked.
do
    local c=W.world()
    c.group{kind="party",place="Westfall",ago=3500,members={W.member("Anna Vale",1)}}
    c.group{kind="party",place="Duskwood",ago=10,members={W.member("Anna Cole",2)}}
    c.show(1280)
    local search=assert(W.find(c.pane,function(f) return f.kind=="EditBox" end))
    search:SetText("anna")
    c.press(c.slot("Anna Vale"))
    check(c.pane:Selected() and not c.slot("Anna Cole").selected,"a real selection yields the mark")
    c.now=c.now+200
    c.s:fire(c.pane,"OnUpdate",1)
    check(c.pane:Selected()==nil and #c.slots()==2 and c.slot("Anna Cole").selected,
        "the selected member's group left the tab: the remaining hit is marked in that paint")
end

-- A tab click drops the selection; a later refresh after a search does not jump tabs again.
do
    local c=seeded(1280)
    c.press(c.slot(M))
    check(c.pane:Selected()~=nil,"a member is selected")
    c.tab("Recent"):Click()
    c.tab("Last hour"):Click()
    check(c.pane:Selected()==nil and not c.slot(M).selected,"leaving the tab drops the selection")
    local search=assert(W.find(c.pane,function(f) return f.kind=="EditBox" end))
    search:SetText("kaelen")
    check(c.tab("Earlier").selected,"the search jumped")
    c.tab("Last hour"):Click()
    c.p.Signals.emit("groupsChanged")
    check(c.tab("Last hour").selected,"a later refresh does not jump again")
end

-- The list header already draws the first line: only the first visible slot's band has no top edge; later bands keep it.
do
    local c=seeded(1280)
    c.tab("Recent"):Click()
    local slots=c.slots()
    check(#slots>=2 and not slots[1].entry.member and slots[1].band.topEdge:IsShown()==false,"the first band draws no top line")
    check(not slots[2].entry.member and slots[2].band.topEdge:IsShown(),"the second band keeps its top line")
    local search=assert(W.find(c.pane,function(f) return f.kind=="EditBox" end))
    search:SetText("odrik")
    check(c.slots()[1].band.topEdge:IsShown()==false,"a search keeps the first band without a top line")
    local n=seeded()
    n.button("Next"):Click()
    check(n.slots()[1].entry.member~=nil,"page two starts on a member")
    n.button("Previous"):Click()
    check(n.band(1).band.topEdge:IsShown()==false,"back on page one the first band has no top line")
end

-- The band's bottom line is the only line under it: a member right after a band or at the page top hides its own rule.
do
    local c=seeded(1280)
    local slots=c.slots()
    check(slots[1].entry.member==nil and slots[2].entry.member and slots[3].entry.member,"a band is followed by two members")
    check(slots[2].rule:IsShown()==false,"the first member under a band has no rule")
    check(slots[3].rule:IsShown(),"the rule stays between two members")
    local n=seeded()
    n.button("Next"):Click()
    local first=n.slots()[1]
    check(first.entry.member~=nil and first.rule:IsShown()==false,"a member at the top of a page has no rule")
end

-- Row height 50: slot size, the joined-in line and the name offsets follow it; the page holds fewer lines.
do
    local c=seeded(1280)
    local late,plain=c.slot("Sylra Duskwhisper"),c.slot(M)
    check(late:GetHeight()==50 and plain:GetHeight()==50,"a line is 50 px high")
    check(select(3,late.late:GetPoint())==-29,"the joined-in line sits 29 px down")
    check(select(3,late.name:GetPoint())==-7 and select(3,plain.name:GetPoint())==-14,"name offsets: joined -7, plain -14")
    local s=c.slots()
    check(select(3,s[2]:GetPoint())-select(3,s[1]:GetPoint())==-50,"lines are stacked 50 px apart")
end

-- A page that starts on a band hides that band's top edge too: the list header draws the line on every page.
do
    local c=seeded()
    c.group{kind="party",place="Darkshore",ago=60,members={W.member("Ilvane Stormrider",40,"HUNTER"),W.member("Corvin Ashgrove",41,"MAGE")}}
    c.p.Signals.emit("groupsChanged")
    -- The refresh keeps the leading band in view, so the pane lands on page two, which starts on that band.
    local first=c.slots()[1]
    check(first.entry.member==nil and first.entry.group.place=="Westfall","page two starts on a band")
    check(first.band.topEdge:IsShown()==false,"page two's first band has no top line either")
    check(c.slots()[2].entry.member~=nil,"and its members follow")
    c.button("Previous"):Click()
    local words=c.words()
    check(#words==3 and words[1]:find("Darkshore",1,true) and words[2]=="Ilvane Stormrider" and words[3]=="Corvin Ashgrove",
        "page one holds the new band and its two members: "..table.concat(words," / "))
    check(c.slots()[1].band.topEdge:IsShown()==false,"page one's first band has no top line")
    c.button("Next"):Click()
    check(c.slots()[1].entry.member==nil and c.slots()[1].band.topEdge:IsShown()==false,
        "back on page two the band still has no top line")
end

-- The shipped pane height: lines are 50 px high.
do
    local wide=seeded(1280)
    wide.tab("Recent"):Click()
    wide.press(wide.band(1))
    check(#wide.slots()==8,"a wide pane holds eight 50 px lines: the raid band and seven members")
    local narrow=seeded()
    check(#narrow.slots()==3,"the 480 px pane holds three 50 px lines")
end

print(string.format("RESULT group-pane %d passed",T.count()))
