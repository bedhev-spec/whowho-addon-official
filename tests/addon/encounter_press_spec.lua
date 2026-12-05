-- Simulated widgets only: Encounters View, Copy and row presses act on what a left press began and nothing stale.
local root=arg[1] or "."
local S=dofile(root.."/tests/addon/encounter_support.lua")(root)
local T,world=S.T,S.world
local check=T.check

local names={"Aria Stone","Bram Stone","Cora Stone"}
local function setup(ages)
    local c=world(names,nil)
    c.ids={}
    for i,age in ipairs(ages or {100,200,300}) do c.ids[i]=c.record(c.people[i],age) end
    c.open()
    -- Three rows must fit in the stacked pane: 674 px keeps what 640 px held before the 34 px switch row.
    c.pane:SetSize(380,674); c.pane:Arrange(380)
    assert(c.pane:Refresh(c.ids[1]))
    c.view=assert(c.button("View Blacklist entry"))
    c.copy=assert(c.button("Copy name"))
    c.rowA,c.rowB,c.rowC=c.rowFor(c.ids[1]),c.rowFor(c.ids[2]),c.rowFor(c.ids[3])
    assert(c.rowA and (c.rowB and c.rowC or #c.ids==1))
    local Shell=c.p.Shell
    -- Each kind: the control, and whether its action ran (the pane starts with Aria selected).
    c.kinds={
        View={btn=c.view,acted=function() return Shell.section=="blacklist" end},
        Copy={btn=c.copy,acted=function() return Shell.copyDialog:IsShown() end},
        Row={btn=c.rowB,acted=function() return c.rowB.selected==true end},
    }
    return c
end
local order={"View","Copy","Row"}

-- Only a left press arms a control, and the click that follows runs once.
for _,name in ipairs(order) do
    local c=setup()
    local k=c.kinds[name]
    check(not k.acted(),name.." starts idle")
    c.down(k.btn,"RightButton"); k.btn:Click()
    check(not k.acted(),name.." ignores a click after a right press")
    k.btn:Click()
    check(not k.acted(),name.." ignores a click with no press")
    c.down(k.btn,"LeftButton"); k.btn:Click()
    check(k.acted(),name.." acts on a click after a left press")
end

-- A press is spent by the click that follows it: a second click needs a new press.
do
    local c=setup()
    c.down(c.copy); c.copy:Click()
    check(c.kinds.Copy.acted(),"Copy opens its dialog after a press")
    c.p.Shell.copyDialog:Hide()
    check(not c.p.Shell.scrim:IsShown(),"the dialog closes")
    c.copy:Click()
    check(not c.kinds.Copy.acted(),"Copy needs a new press after the dialog closes")
end
do
    local c=setup()
    c.down(c.rowB); c.rowB:Click()
    check(c.rowB.selected,"a pressed row selects")
    assert(c.pane:Refresh(c.ids[1]))
    check(c.rowA.selected and not c.rowB.selected,"another group is selected")
    c.rowB:Click()
    check(not c.rowB.selected,"a row needs a new press after selecting")
end
do
    -- The entry leaves the Blacklist after the press: the click finds nothing to open and still spends the press.
    local c=setup()
    local person=c.people[1]
    c.down(c.view)
    assert(c.A.store.move(person.id,"friend",c.now))
    c.A.refresh()
    c.view:Click()
    check(c.p.Shell.section=="encounters","a stale View press opens nothing")
    assert(c.A.store.move(person.id,"blacklist",c.now,{"other"}))
    c.A.refresh()
    c.pane:Refresh()
    check(c.view:IsEnabled(),"the restored entry enables View again")
    c.view:Click()
    check(c.p.Shell.section=="encounters","a View press is spent even when it opened nothing")
end

-- A press dies with the state it began in; each case changes one thing, then clicks without a new press.
local function stale(name,kind,change,actedAfter)
    local c=setup()
    local k=c.kinds[kind]
    c.down(k.btn)
    change(c,k)
    k.btn:Click()
    check(k.acted()==(actedAfter or false),"a "..kind.." press does not survive "..name)
end
for _,kind in ipairs({"View","Copy"}) do
    stale("leaving the control",kind,function(c,k) c.s:fire(k.btn,"OnLeave") end)
    stale("the pane hiding",kind,function(c) c.pane:Hide(); c.pane:Show() end)
    stale("a layout change",kind,function(c) c.pane:SetSize(380,500); c.pane:Arrange(380) end)
    stale("the selected row moving",kind,function(c)
        c.record(c.people[3],10)
        c.pane:Refresh()
    end)
end
stale("leaving the row","Row",function(c,k) c.s:fire(k.btn,"OnLeave") end)
-- View and rows of a closed window cannot be pressed.
for _,kind in ipairs({"View","Row"}) do
    local c=setup()
    local k=c.kinds[kind]
    c.p.Toggle()
    c.down(k.btn)
    c.p.Toggle()
    k.btn:Click()
    check(not k.acted(),"a "..kind.." press on a closed window does not arm it")
end
do
    -- A disabled View ignores presses, so enabling it later does not arm it.
    local c=setup()
    local person=c.people[1]
    assert(c.A.store.move(person.id,"friend",c.now))
    c.A.refresh()
    c.pane:Refresh()
    check(not c.view:IsEnabled() and c.view:IsVisible(),"an entry off the Blacklist disables View")
    c.down(c.view)
    assert(c.A.store.move(person.id,"blacklist",c.now,{"other"}))
    c.A.refresh()
    c.pane:Refresh()
    check(c.view:IsEnabled(),"the entry is listed again")
    c.view:Click()
    check(not c.kinds.View.acted(),"a View press made while disabled does not arm it")
end
do
    -- The selection changes twice while the selected row keeps its place: only the selection change can clear the press.
    local c=setup()
    assert(c.pane:Refresh(c.ids[2]) and c.rowB.selected)
    c.down(c.view)
    c.down(c.copy)
    local cora=c.record(c.people[3],150)
    assert(c.pane:Refresh(cora) and c.rowB.selected and c.rowB.entry.row.name==names[3],"another group takes the row")
    local bram=c.record(c.people[2],120)
    assert(c.pane:Refresh(bram) and c.rowB.selected and c.rowB.entry.row.name==names[2],"the first group is back in the row")
    c.copy:Click()
    check(not c.kinds.Copy.acted(),"a Copy press does not survive another selection")
    c.view:Click()
    check(not c.kinds.View.acted(),"a View press does not survive another selection")
end
do
    -- The selected group crosses into the next time tab and keeps its row: only the tab change can clear the View press.
    local c=setup({100})
    check(c.rowA.selected and c.button("Last hour").selected,"the selected group starts in the first tab")
    c.down(c.view)
    c.down(c.copy)
    c.now=c.now+3600
    c.pane:Refresh()
    check(c.button("Recent").selected and c.rowA.selected and c.rowA:IsVisible(),"the group moved to Recent in the same row")
    c.view:Click()
    check(not c.kinds.View.acted(),"a View press does not survive a time tab change")
    c.copy:Click()
    check(c.kinds.Copy.acted(),"a Copy press survives a time tab change that keeps the selection")
end
do
    -- Hiding Copy alone (the client hides it with its parent) drops its press.
    local c=setup()
    c.down(c.copy)
    c.copy:Hide(); c.copy:Show()
    c.copy:Click()
    check(not c.kinds.Copy.acted(),"a Copy press does not survive Copy hiding")
end

print(string.format("RESULT encounter-press %d passed",T.count()))
