-- Simulated widgets and native reads. Real game defaults and placement need client validation.
-- Banner and encounters: encounter ledger rows, pane layout and tabs, queued episodes.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh,shown,visibleField,checkTabs=T.check,T.fresh,T.shown,T.visibleField,T.checkTabs

do
    local p,s,e,A=fresh()
    local first=s:add("First Person","first")
    local zone,zoneReads=s.secret,0
    e.GetRealZoneText=function() zoneReads=zoneReads+1; return zone end
    s:set("target","First Person","wrong",true)
    local ledger=A.encounterLedger
    check(#ledger.snapshot(3,100).Now==0 and zoneReads==0,"an incompatible GUID cannot create or sample an encounter")
    s:set("target","First Person","first",true)
    local a=ledger.snapshot(3,100).Now[1]
    check(a and a.playerId==first.id and a.startedAt==100 and a.target and not a.endedAt and not a.zone,
        "the exact observed player owns one active encounter")
    check(not e.WhowhoEncounterDB.regions[3],"active encounter data stays outside SavedVariables")
    s:tick(2)
    zone="Cité Écarlate"
    s:set("mouseover","First Person","first",true)
    check(a.lastObservedAt==102 and a.zone=="Cité Écarlate","a readable localized zone belongs to the qualified sighting")
    zone="Orgrimmar"
    s:set("target",nil,nil,true)
    s:tick(6.5)
    check(not shown(e.WhowhoBlacklistLiveBanner) and not a.endedAt and a.target and a.mouseover,
        "one row merges both sources and stays active after its banner fades")
    s:set("mouseover",nil,nil,true)
    s:tick(4)
    s:set("target","First Person","first",true)
    check(#ledger.snapshot(3,112).Now==1 and not a.endedAt,"a verified return within the grace keeps the original ID")
    s:tick(2.5)
    s:set("target",nil,nil,true)
    s:tick(4.75)
    check(not a.endedAt,"absence grace is still active before five seconds")
    s:tick(.25)
    check(a.lastObservedAt==112 and a.endedAt==115 and e.WhowhoEncounterDB.regions[3][1]==a,
        "history uses the actual clear timestamp, excluding the grace")
    check(a.zone=="Orgrimmar","history keeps the zone from the latest verified observation")
    check(#ledger.snapshot(3,3714).Now==1 and #ledger.snapshot(3,3715).Recent==1
        and #ledger.snapshot(3,86514).Recent==1 and #ledger.snapshot(3,86515).Earlier==1,
        "rolling hour and day boundaries use encounter ends")
    check(#ledger.snapshot(4,120).Now==0,"history is scoped to the validated region")

    s:set("target","First Person","first",true)
    local b=ledger.snapshot(3,120).Now[1]
    check(b.id>a.id and not b.endedAt and not shown(e.WhowhoBlacklistLiveBanner),
        "an encounter starting during cooldown has a distinct ID and no alert")
    s:tick(2)
    s:event("PLAYER_LOGOUT")
    check(b.endedAt==122 and #e.WhowhoEncounterDB.regions[3]==1,
        "logout persists a short repeat into its existing counted encounter")
    s:event("PLAYER_LEAVING_WORLD")
    check(#e.WhowhoEncounterDB.regions[3]==1,"world exit after logout cannot duplicate history")
    local _,_,restored,restoredA=fresh(nil,nil,e.WhowhoEncounterDB)
    local history=restoredA.encounterLedger.snapshot(3,122).Now
    check(#history==1 and history[1].id==a.id and history[1].startedAt==100 and history[1].endedAt==122
        and history[1].lastObservedAt==b.lastObservedAt and history[1].zone=="Orgrimmar"
        and restored.WhowhoEncounterDB.nextId>b.id,"reload restores the counted start and latest verified place")
end

do
    local _,_,e,A=fresh()
    local player={id=1,name="First Person",guid="first"}
    local function record(ledger,at,place,lastObserved,elapsed)
        local id=assert(ledger.start(player,3,at))
        ledger.observe(id,true,false,lastObserved or 0,place)
        ledger.stop(id,elapsed or 0)
        return id
    end
    local first=record(A.encounterLedger,100,"Durotar")
    record(A.encounterLedger,300,"Durotar",10,20)
    local _,_,restored,restoredA=fresh(nil,nil,e.WhowhoEncounterDB)
    local ledger=restoredA.encounterLedger
    local shorter=record(ledger,699,"Orgrimmar")
    local groups,_,byId=ledger.groups(3,699)
    local rows=restored.WhowhoEncounterDB.regions[3]
    check(#rows==1 and rows[1].startedAt==100 and rows[1].lastObservedAt==699 and rows[1].zone=="Orgrimmar",
        "a repeat after reload inherits the last counted start and advances its verified Last seen time and place")
    check(#groups==1 and groups[1].count==1 and byId[shorter]==byId[first],
        "the short-repeat ID and canonical ID resolve to exactly the same display row")
    local boundary=record(ledger,700,"Orgrimmar")
    groups,_,byId=ledger.groups(3,700)
    check(#rows==2 and #groups==1 and groups[1].count==2 and byId[first]==byId[boundary],
        "an episode exactly ten minutes from the counted start is counted and grouped in the same zone")
    local otherZone=record(ledger,1300,"Durotar")
    local other=assert(ledger.start({id=2,name=player.name,guid="other"},3,1301))
    ledger.observe(other,true,false,0,"Orgrimmar")
    local renamed=assert(ledger.start({id=1,name="Different Person",guid=player.guid},3,1302))
    ledger.observe(renamed,true,false,0,"Orgrimmar")
    groups,_,byId=ledger.groups(3,1302)
    -- Rule change: a saved player is its id and GUID, so a sighting under another name joins the same history entry.
    check(#groups==2 and byId[other]~=byId[first] and byId[renamed]==byId[first] and byId[otherZone]==byId[first],
        "only matching verified identities group across zones; a renamed sighting of the same id and GUID joins them")
    check(#ledger.groups(4,1302)==0,"grouped rows and aliases are confined to the active region")
    groups,_,byId=ledger.groups(3,4300)
    -- The renamed sighting (Orgrimmar, 1302) repeats the Durotar one inside the merge window: same player, so it replaces it.
    check(byId[first].section=="Now" and byId[first].row.lastObservedAt==1302 and byId[first].count==3
        and byId[first].recent[1].zone=="Orgrimmar" and byId[first].recent[2].zone=="Orgrimmar",
        "the latest counted encounter supplies tab and zone while earlier encounters retain their places")
end

do
    local saved={id=1,playerId=1,region=3,name="First Person",guid="first",zone="Durotar",
        startedAt=100,lastObservedAt=120,endedAt=125,target=true}
    local p,_,e,A=fresh(nil,nil,{version=1,nextId=2,regions={[3]={saved}}})
    local player={id=1,name=saved.name,guid=saved.guid}
    local ledger=A.encounterLedger
    e.GetServerTime=function() return 110 end
    p.Toggle()
    p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    local stale=assert(ledger.start(player,3,110))
    ledger.observe(stale,false,true,0,"Orgrimmar")
    local groups,_,byId=ledger.groups(3,110)
    check(#groups==1 and groups[1].row==saved and not byId[stale] and not pane:Refresh(stale),
        "a stale active episode cannot select the retained row from another place")
    ledger.stop(stale,20)
    groups,_,byId=ledger.groups(3,110)
    check(#groups==1 and groups[1].count==1 and not byId[stale] and not pane:Refresh(stale)
        and saved.zone=="Durotar" and saved.lastObservedAt==120 and saved.endedAt==125 and not saved.mouseover,
        "stale observation data stays out of storage and never aliases to the retained row")

    local catchesUp=assert(ledger.start(player,3,110))
    ledger.observe(catchesUp,true,false,10,"Orgrimmar")
    groups,_,byId=ledger.groups(3,120)
    check(#groups==1 and groups[1].count==1 and byId[catchesUp].row.zone=="Orgrimmar" and pane:Refresh(catchesUp),
        "equally recent verified evidence can select its actual place")
    ledger.stop(catchesUp,10)
    check(pane:Refresh(catchesUp) and saved.zone=="Orgrimmar","an accepted repeat resolves after stopping")
    local moved=assert(ledger.start(player,3,126))
    ledger.observe(moved,true,false,0,"Silvermoon City")
    ledger.stop(moved,0)
    groups,_,byId=ledger.groups(3,126)
    check(#groups==1 and groups[1].count==1 and byId[moved].row.zone=="Silvermoon City"
        and not byId[catchesUp] and not pane:Refresh(catchesUp),
        "a later place change cannot redirect the earlier episode's alias")
end

do
    local function historic(id,region,name,guid,zone,at)
        return {id=id,playerId=1,region=region,name=name,guid=guid,zone=zone,
            startedAt=at,lastObservedAt=at,endedAt=at,target=true}
    end
    local a=historic(1,3,"First Person","first","Durotar",100)
    local b=historic(2,3,"First Person","first","Durotar",120)
    local c=historic(3,3,"First Person","first",nil,140)
    local d=historic(4,4,"First Person","first","Durotar",115)
    local p,_,e,A=fresh(nil,nil,{version=1,nextId=5,regions={[3]={a,b,c},[4]={d}}})
    local ledger=A.encounterLedger
    local entries,_,byId=ledger.groups(3,140)
    check(#e.WhowhoEncounterDB.regions[3]==3 and #entries==1 and byId[1]==byId[2] and byId[1].count==3
        and byId[1].row==c and byId[3]==byId[1],"legacy records project into one character row without a migration")
    check(#ledger.groups(4,140)==1,"legacy history with the same identity and place in another region stays independent")
    p.Toggle()
    p.Shell.SetSection("encounters")
    check(p.Shell.encounters:Refresh(1),"an older historical ID can select its newer grouped representative")
    local selected
    for _,child in ipairs(p.Shell.encounters.children) do if child.entry and child.selected then selected=child end end
    check(selected and selected.count:GetText()=="3 encounters","a repeated group shows its count in the selected row")
end

do
    local p,s,e,A=fresh()
    local now=100000
    e.GetServerTime=function() return now end
    local ledger=A.encounterLedger
    local player=s:add("First Person","first")
    local function record(id,at,active)
        local episode=assert(ledger.start({id=id,name=player.fullName,guid=id==player.id and player.guid or "test"..id},3,at))
        ledger.observe(episode,true,false,0,"Durotar")
        if not active then ledger.stop(episode,0) end
        return episode
    end
    local hourId=record(player.id,now-3599)
    local recentId=record(2,now-86399)
    local earlyId=record(3,now-86400)
    record(4,now-3600)
    local activeId=record(5,now-86401,true)
    p.Toggle()
    p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    local function button(text)
        for _,child in ipairs(pane.children) do
            if child.kind=="Button" and child.label:GetText()==text then return child end
        end
    end
    local function rows()
        local visible={}
        for _,child in ipairs(pane.children) do
            if child.entry and child:IsVisible() then visible[#visible+1]=child end
        end
        return visible
    end
    local function visibleId(id)
        for _,row in ipairs(rows()) do if row.entry.row.id==id then return row end end
    end
    local hour,recent,earlier=button("Last hour"),button("Recent"),button("Earlier")
    local action,prev,nextPage=button("View Blacklist entry"),button("Previous"),button("Next")
    local function checkFits(expectedRows,footer)
        local visible=rows()
        local last=visible[#visible]
        local _,_,y=last:GetPoint()
        local _,_,footerInset=footer:GetPoint()
        check(#visible==expectedRows and pane:GetHeight()-footerInset-footer:GetHeight()+y-last:GetHeight()>=8,
            "the requested number of full rows fits above the reserved footer")
    end
    check(hour.selected and visibleId(activeId) and visibleId(hourId) and #rows()==2,
        "the initial newest tab shows active and under-one-hour groups")
    checkTabs(p,pane,{"Last hour","Recent","Earlier"},1)
    recent:Click()
    check(recent.selected and #rows()==2 and visibleId(recentId),"exactly one hour is Recent")
    earlier:Click()
    check(earlier.selected and #rows()==1 and visibleId(earlyId),"exactly twenty-four hours is Earlier")
    for _,example in ipairs({
        {hour,"The player is currently targeted or under your cursor, or the encounter ended less than 1 hour ago."},
        {recent,"The encounter ended at least 1 hour ago and less than 24 hours ago."},
        {earlier,"The encounter ended at least 24 hours ago."},
    }) do
        local tab=example[1]
        check(s:routePointer({tab},"OnEnter")==tab and e.GameTooltip:GetOwner()==tab
            and e.GameTooltip:GetText()==example[2],"hover explains the English tab range")
        s:fire(tab,"OnLeave")
        check(not e.GameTooltip:IsShown(),"leaving a tab clears its tooltip")
    end

    assert(pane:Refresh(hourId))
    local selected=assert(visibleId(hourId))
    check(selected.selected and action:IsVisible() and action:IsEnabled(),"an exact saved group enables its detail action")
    s:fire(action,"OnMouseDown","LeftButton")
    now=now+1
    pane:Refresh()
    check(recent.selected and visibleId(hourId).selected and not visibleId(recentId),"a visible exact selection follows the hour boundary")
    action:Click()
    check(p.Shell.section=="encounters","an action pressed in the previous time tab expires when the selection moves")
    assert(pane:Refresh(recentId))
    check(earlier.selected and visibleId(recentId).selected,"the previous Recent group crosses into Earlier at 24 hours")

    s:routePointer({earlier},"OnEnter")
    e.GetServerTime=function() return nil end
    pane:Refresh()
    check(earlier.selected and earlier.label:GetText()=="Ended" and visibleId(recentId).selected
        and not e.GameTooltip:IsShown(),"the third tab retains the selected completed group and clears old help when the clock is lost")
    checkTabs(p,pane,{"Last hour","Recent","Ended"},3)
    s:routePointer({earlier},"OnEnter")
    check(e.GameTooltip:GetText()=="The current time is unavailable. This tab shows completed encounters of unknown age.",
        "the Ended tab explains unavailable ages")
    recent:Click()
    check(recent.selected and #rows()==0 and not action:IsVisible(),"manual selection keeps an empty tab and clears previous details")
    pane:Refresh()
    check(recent.selected,"an unchanged refresh preserves an empty manual tab")
    hour:Click()
    check(#rows()==1 and visibleId(activeId),"active groups stay accessible without a clock")
    e.GetServerTime=function() return now end
    pane:Refresh()
    check(hour.selected and earlier.label:GetText()=="Earlier","clock recovery restores Earlier and keeps the manual tab")

    local oldest=record(60,now-8000)
    for i=61,70 do record(i,now-3600-i) end
    local _,_,byId=ledger.groups(3,now)
    p.Shell.SetSection("friend")
    check(pane:Refresh(oldest,{id=oldest,key=byId[hourId].episodeKeys[hourId]},function() return true end)==false,
        "a mismatched place/identity selects nothing in a hidden pane")
    check(not pane:Refresh(oldest,{id=oldest,key=byId[oldest].episodeKeys[oldest]},function() return false end),
        "a lost owner selects nothing in a hidden pane")
    p.Shell.SetSection("encounters")
    pane:Refresh(oldest,{id=oldest,key=byId[oldest].episodeKeys[oldest]},function() return true end)
    check(visibleId(oldest).selected,"fixture: a row is selected")
    check(pane:Refresh(oldest,{id=oldest,key=byId[oldest].episodeKeys[oldest]},function() return false end)==nil
        and visibleId(oldest).selected,"a lost owner leaves the selection alone")
    check(pane:Refresh(oldest,{id=oldest,key=byId[hourId].episodeKeys[hourId]},function() return true end)==false
        and not visibleId(oldest).selected and not action:IsVisible(),"a mismatched place clears the selection")
    pane:Refresh(oldest,{id=oldest,key=byId[oldest].episodeKeys[oldest]},function() return true end)
    check(recent.selected and visibleId(oldest).selected and prev:IsEnabled(),
        "exact navigation opens a hidden pane on the requested tab and later page")
    s:routePointer({recent,pane},"OnMouseWheel",1)
    check(recent.selected and not visibleId(oldest) and not action:IsVisible(),
        "wheel paging stays in the same tab and clears the off-page selection")
    while prev:IsEnabled() do prev:Click() end
    check(recent.selected and not prev:IsEnabled(),"Previous stops at the tab's first page")
    checkFits(2,nextPage)

    local first=rows()[1]
    first.time.IsTruncated=function() return true end
    s:fire(first,"OnEnter")
    s:fire(first,"OnMouseDown","LeftButton")
    assert(e.GameTooltip:GetOwner()==first)
    nextPage:Click()
    first:Click()
    check(not first.selected and not e.GameTooltip:IsShown() and rows()[1]==first,
        "paging reuses a row and cancels its old press and owned tooltip")
    local anchor=rows()[1].entry.row.id
    record(71,now-3600)
    pane:Refresh()
    check(visibleId(anchor),"passive insertion keeps the previous first visible group in view")
    hour:Click()
    recent:Click()
    check(visibleId(anchor) and rows()[1].entry.key~=nil,"switching tabs retains the page cursor for each tab")

    first=rows()[1]
    anchor=first.entry.row.id
    s:fire(first,"OnMouseDown","LeftButton")
    p.ShowTooltip(e.UIParent,"Other tooltip")
    pane:SetSize(380,520)
    pane:Arrange(380)
    first:Click()
    check(not first.selected and e.GameTooltip:GetOwner()==e.UIParent and e.GameTooltip:IsShown()
        and visibleId(anchor),"resizing cancels an old press, preserves another tooltip and keeps the leading group visible")
    -- The compact and wide layouts both reserve footer space even when no row is selected.
    prev:Click()
    prev:Click()
    -- 520 px stacked under the Friends-like header: the 24 px pager still leaves one row.
    checkFits(1,nextPage)
    pane:SetSize(380,740)
    pane:Arrange(380)
    -- The 740 px stacked pane fits five 62 px rows: the switch sits in the title band and takes no row.
    checkFits(5,nextPage)
    pane:SetSize(1040,608)
    pane:Arrange(1040)
    checkFits(7,nextPage)
    first=rows()[1]
    first.zone.IsTruncated=function() return true end
    s:fire(first,"OnEnter")
    s:fire(first,"OnMouseDown","LeftButton")
    pane:Hide()
    pane:Show()
    first:Click()
    check(not first.selected and not e.GameTooltip:IsShown(),"hiding Encounters clears pending row input")

    s.region(4); A.region=4
    pane:Refresh()
    check(hour.selected and #rows()==0 and not prev:IsVisible() and not action:IsVisible(),
        "an empty new region starts in Last hour with cleared paging and selection")
    s.region(3); A.region=3
    pane:Refresh()
    check(hour.selected and visibleId(activeId),"returning to a region chooses its newest populated tab")
end

do
    local p,s,e,A=fresh()
    local now=100000
    e.GetServerTime=function() return now end
    local saved=s:add("First Person","first")
    local former=s:add("Former Friend","former",nil,"friend")
    assert(A.store.observe(former.id,3,former.fullName,former.guid,"Target",now,"WARLOCK",nil))
    assert(A.store.move(former.id,"blacklist",now,{"other"}))
    A.refresh()
    assert(A.store.observeBlacklist(saved.id,{region=3,name=saved.fullName,guid=saved.guid,class="MAGE",faction="Horde",
        source="Target",at=100}))
    A.refresh()
    local ledger=A.encounterLedger
    local function record(player,guid,at)
        local id=assert(ledger.start({id=player.id,name=player.fullName,guid=guid},3,at))
        ledger.observe(id,true,false,0,"Durotar")
        ledger.stop(id,0)
        return id
    end
    local unknown=record(saved,"wrong-guid",now-86400)
    local oldClass=record(former,former.guid,now-10)
    local exact=record(saved,saved.guid,now-5)
    e.UnitClass=function() error("rendering encounters must not scan units") end
    local colors={MAGE={r=.4,g=.8,b=1},WARLOCK={r=.8,g=.6,b=1}}
    e.C_ClassColor={GetClassColor=function(class) return colors[class] end}
    p.Toggle()
    p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    local function row(id)
        for _,child in ipairs(pane.children) do
            if child.entry and child:IsVisible() and child.entry.row.id==id then return child end
        end
    end
    local hour,earlier
    for _,child in ipairs(pane.children) do
        if child.kind=="Button" and child.label:GetText()=="Last hour" then hour=child end
        if child.kind=="Button" and child.label:GetText()=="Earlier" then earlier=child end
    end
    local neutral=p.colors.text[1]
    local slot=row(exact)
    local function selectedName()
        local caption=assert(visibleField(pane,function(text) return text=="Last 3 Encounters" end))
        return assert(visibleField(caption:GetParent(),function(text) return text==saved.fullName end))
    end
    check(slot.name.textColor[1]==.4 and row(oldClass).name.textColor[1]==.8,
        "Encounters uses exact durable class evidence from Blacklist sightings and former Friends")
    local colorReads=0
    e.C_ClassColor.GetClassColor=function(class) colorReads=colorReads+1; return colors[class] end
    assert(pane:Refresh(exact))
    check(selectedName().textColor[1]==.4 and colorReads==2,
        "the selected Encounter title uses its row's validated color without another native color read")
    earlier:Click()
    check(row(unknown)==slot and slot.name.textColor[1]==neutral and slot.time:GetText():match(" · Unknown$"),
        "a reused row with the same name but a conflicting GUID cannot inherit class or faction")
    hour:Click()
    assert(pane:Refresh(exact))
    colors.MAGE=setmetatable(s.secret,{__index=function() error("protected color accessed") end})
    pane:Refresh()
    check(slot.name.textColor[1]==neutral and selectedName().textColor[1]==neutral,
        "restricted native class colors restore readable name ink in the row and selected title")
    colors.MAGE={r=.4,g=.8,b=1}
    pane:Refresh()
    check(slot.name.textColor[1]==.4 and selectedName().textColor[1]==.4,
        "readable verified color can return on refresh without changing selection")
    assert(A.store.observeBlacklist(saved.id,{region=3,name=saved.fullName,guid=saved.guid,class="WARLOCK",
        source="Target",at=101}))
    A.refresh()
    pane:Refresh()
    check(slot.name.textColor[1]==.8 and selectedName().textColor[1]==.8,
        "replacing saved class evidence repaints the selected title without changing its layout")
    assert(A.store.observeBlacklist(saved.id,{region=3,name=saved.fullName,guid=saved.guid,class="MAGE",
        source="Target",at=102}))
    A.refresh()
    e.C_ClassColor.GetClassColor=function(class)
        if class=="MAGE" then earlier:Click(); assert(pane:Refresh(unknown)) end
        return colors[class]
    end
    pane:Refresh()
    check(earlier.selected and row(unknown)==slot and slot.name.textColor[1]==neutral
        and selectedName().textColor[1]==neutral and slot.time:GetText():match(" · Unknown$"),
        "a native color returned after tab navigation cannot repaint a rebound row or title")
    e.C_ClassColor.GetClassColor=function(class) return colors[class] end
    hour:Click()
    assert(pane:Refresh(exact))
    local removed
    e.C_ClassColor.GetClassColor=function(class)
        if class=="MAGE" then removed=A.store.delete(saved.id,3,saved.fullName,saved.guid) end
        return colors[class]
    end
    pane:Refresh()
    check(removed and row(exact)==slot and slot.name.textColor[1]==.4 and selectedName().textColor[1]==.4,
        "losing the saved record during a native color read keeps the encounter's own class color in row and title")
    e.C_ClassColor.GetClassColor=function(class) return colors[class] end
    local replacement=s:add(saved.fullName,"replacement")
    assert(A.store.observeBlacklist(replacement.id,{region=3,name=replacement.fullName,guid=replacement.guid,class="WARLOCK",
        source="Target",at=100}))
    A.refresh()
    pane:Refresh()
    check(row(exact)==slot and slot.name.textColor[1]==.4 and selectedName().textColor[1]==.4,
        "a newly saved matching name with a different ID and GUID cannot recolor retained history")
end

do
    local recent={id=1,playerId=1,region=3,name="First Person",guid="first",zone="Durotar",
        startedAt=100,lastObservedAt=100,endedAt=100,target=true}
    local p,s,e=fresh(nil,nil,{version=1,nextId=2,regions={[3]={recent}}})
    e.GetServerTime=function() return 3700 end
    p.Toggle()
    p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    local chosen
    for _,child in ipairs(pane.children) do
        if child.kind=="Button" and child.selected and child.label:IsShown() then chosen=child.label:GetText() end
    end
    check(chosen=="Recent","the initial tab skips a newer window with no rows")
end

for _,unavailable in ipairs({false,function() error("input setter unavailable") end}) do
    local p,s,e=fresh()
    local create=e.CreateFrame
    e.CreateFrame=function(kind,...)
        local frame=create(kind,...)
        if kind=="Button" then frame.SetMouseMotionEnabled=unavailable end
        return frame
    end
    p.Toggle()
    p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    local hour,recent
    for _,child in ipairs(pane.children) do
        if child.kind=="Button" and child.label:GetText()=="Last hour" then hour=child end
        if child.kind=="Button" and child.label:GetText()=="Recent" then recent=child end
    end
    check(hour and recent and hour:IsVisible() and hour.selected,"tabs and defaults work without mouse-motion help")
    s:routePointer({recent},"OnEnter")
    recent:Click()
    check(recent.selected and not e.GameTooltip:IsShown(),"a missing or denied motion setter keeps tab clicks available")
end

for _,initialClockAvailable in ipairs({true,false}) do
    local p,s,e,A=fresh()
    local first=s:add("First Person","first")
    local second=s:add("Second Person","second")
    e.GetRealZoneText=function() return "Durotar" end
    s:set("target",first.fullName,first.guid,true)
    s.advance(1)
    local wallClock=e.GetServerTime
    if not initialClockAvailable then e.GetServerTime=function() return nil end end
    s:set("target",second.fullName,second.guid,true)
    e.GetServerTime=wallClock
    if not initialClockAvailable then s:event("PLAYER_TARGET_CHANGED") end
    local active=A.encounterLedger.snapshot(3,101).Now
    local episode=assert(active[1])
    assert(episode.playerId==second.id and not episode.endedAt)
    s:set("target",nil,nil,true)
    s:tick(5)
    check(episode.endedAt==101,"the queued target is persisted before the first banner fades")
    s:tick(2.5)
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.character:GetText()==second.fullName,"the ended sighting still displays within the queue lifetime")
    local function clickBanner()
        s.advance(.6)
        s:routePointer({live},"OnMouseDown","LeftButton")
        s:routePointer({live},"OnMouseUp","LeftButton")
    end
    s.region(e.secret)
    clickBanner()
    check(not p.Shell.window,"an unavailable region blocks opening the entry")
    s.region(3)
    e.GetServerTime=function() return nil end
    clickBanner()
    check(p.Shell.window:IsShown() and p.Shell.section=="blacklist" and p.Shell.selected.id==second.id,
        "a queued alert opens its Blacklist entry even with the current wall clock unavailable")
    check(episode.endedAt==101,"the click leaves the ended encounter as recorded")
    T.openEncounter(p,A,episode.id)
    local selected
    for _,row in ipairs(p.Shell.encounters.children) do
        if row.entry and row.selected and row:IsShown() then selected=row.entry end
    end
    check(selected and selected.row==episode and selected.section=="Ended",
        "the Encounters pane shows that exact ended row even with the current wall clock unavailable")
end

do
    local p,s,e=fresh()
    local first=s:add("First Person","first")
    local second=s:add("Second Person","second")
    s:set("target",first.fullName,first.guid,true)
    local wallClock=e.GetServerTime
    e.GetServerTime=function() return nil end
    s.advance(1)
    s:set("target",second.fullName,second.guid,true)
    s:set("target",nil,nil,true)
    s:tick(5)
    e.GetServerTime=wallClock
    s:set("target",second.fullName,second.guid,true)
    s:tick(2.5)
    local live=e.WhowhoBlacklistLiveBanner
    s.advance(.6)
    s:routePointer({live},"OnMouseDown","LeftButton")
    s:routePointer({live},"OnMouseUp","LeftButton")
    check(shown(live) and live.character:GetText()==second.fullName and p.Shell.window:IsShown()
        and p.Shell.section=="blacklist" and p.Shell.selected.id==second.id,
        "an unrecorded queued warning still displays and opens its own Blacklist entry")
end

for _,isRepeat in ipairs({false,true}) do
    local p,s,e,A=fresh()
    local player=s:add("First Person","first")
    local zone="Durotar"
    e.GetRealZoneText=function() return zone end
    s:set("target",player.fullName,player.guid,true)
    if isRepeat then
        s:set("target",nil,nil,true)
        s:tick(33)
        zone="Orgrimmar"
        s:set("target",player.fullName,player.guid,true)
    end
    local live=e.WhowhoBlacklistLiveBanner
    local episode=assert(A.encounterLedger.snapshot(3,100).Now[1])
    s:set("target",nil,nil,true)
    s:tick(5.5)
    check(shown(live) and s:routePointer({live},"OnMouseDown","LeftButton")==live,
        "a displayed warning remains clickable after its exact episode ends in the same place")
    zone="The Barrens"
    s:event("ZONE_CHANGED_NEW_AREA")
    s:set("target",player.fullName,player.guid,true)
    local _,_,byId=A.encounterLedger.groups(3,e.GetServerTime())
    check((isRepeat and not byId[episode.id]) or (not isRepeat and byId[episode.id].row.zone==zone),
        "the short repeat either loses the old alias or remaps the counted ID to the new place")
    s:fire(live,"OnMouseUp","LeftButton")
    check(shown(live) and p.Shell.window:IsShown() and p.Shell.section=="blacklist" and p.Shell.selected.id==player.id,
        "the old warning stays visible and its click opens the entry, whatever happened to its encounter")
    p.Shell.window:Hide()
    s:fire(live,"OnMouseUp","LeftButton")
    check(not p.Shell.window:IsShown(),"a second release with no press opens nothing")
    s:set("target",nil,nil,true)
    s:tick(5)
    s:set("target",player.fullName,player.guid,true)
    check(not shown(live),"the warning fades normally and losing navigation does not reset cooldown")
end

-- A real left click on the live banner once it counts a second player: the product path to Encounters.
local function countedClick(s,e,p,player)
    local other=s:add("Second Person","second")
    s:set("mouseover",other.fullName,other.guid,true)
    s:tick(.25); s:tick(.4)
    local live=e.WhowhoBlacklistLiveBanner
    assert(live.more:GetText()=="+1 other nearby" and live.groupProgress)
    s.advance(.6)
    s:routePointer({live},"OnMouseDown","LeftButton")
    s:routePointer({live},"OnMouseUp","LeftButton")
    assert(p.Shell.section=="encounters")
end

for _,oldGroupSurvives in ipairs({false,true}) do
    local p,s,e,A=fresh()
    local player=s:add("First Person","first")
    local zone="Durotar"
    e.GetRealZoneText=function() return zone end
    if oldGroupSurvives then
        s:set("target",player.fullName,player.guid,true)
        s:set("target",nil,nil,true)
        s:tick(601)
    end
    zone="The Barrens"
    s:set("target",player.fullName,player.guid,true)
    countedClick(s,e,p,player)
    local pane=p.Shell.encounters
    local function selected()
        for _,row in ipairs(pane.children) do
            if row.entry and row.selected and row:IsShown() then return row.entry end
        end
    end
    assert(selected().row.zone==zone)
    zone="Durotar"
    s:event("ZONE_CHANGED_NEW_AREA")
    pane:Refresh()
    check(selected().row.zone==zone,"the open selection follows the same physical episode's verified place")
    s:set("target",nil,nil,true)
    s:tick(5.5)
    zone="Orgrimmar"
    s:event("ZONE_CHANGED_NEW_AREA")
    s:set("target",player.fullName,player.guid,true)
    pane:Refresh()
    local group=selected()
    check(not group,"an invalidated warning releases its selection even when older encounters exist")
end

for _,worldExit in ipairs({false,true}) do
    local p,s,e,A=fresh()
    local player=s:add("First Person","first")
    local zone="Durotar"
    e.GetRealZoneText=function() return zone end
    s:set("target",player.fullName,player.guid,true)
    countedClick(s,e,p,player)
    local pane=p.Shell.encounters
    local function selected()
        for _,row in ipairs(pane.children) do
            if row.entry and row.selected and row:IsShown() then return row.entry.row end
        end
    end
    local original=assert(selected())
    assert(original.zone==zone and not original.endedAt)
    if not worldExit then p.Toggle() end
    zone="Orgrimmar"
    s.advance(1)
    local changedAt=e.GetServerTime()
    s:event("ZONE_CHANGED_NEW_AREA")
    if worldExit then
        s:event("PLAYER_LEAVING_WORLD")
        pane:Refresh()
    else
        s:set("target",nil,nil,true)
        s:tick(5.5)
        p.Toggle()
    end
    local row=selected()
    check(row and row.id==original.id and row.zone==zone and row.endedAt==changedAt,
        "selection keeps the same episode when its place changes and it ends before repaint")
end

do
    local p,s,e,A=fresh()
    local player=s:add("First Person","first")
    local zone="Durotar"
    e.GetRealZoneText=function() return zone end
    s:set("target",player.fullName,player.guid,true)
    s:set("target",nil,nil,true)
    s:tick(33)
    zone="Orgrimmar"
    s:set("target",player.fullName,player.guid,true)
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live),"the history throttle does not suppress an otherwise eligible fresh banner")
    local function selectedRow()
        for _,child in ipairs(p.Shell.encounters.children) do if child.entry and child.selected then return child end end
    end
    local function clickBanner()
        s.advance(.6)
        s:routePointer({live},"OnMouseDown","LeftButton")
        s:routePointer({live},"OnMouseUp","LeftButton")
    end
    clickBanner()
    check(p.Shell.section=="blacklist" and p.Shell.selected.id==player.id,"a click on the banner opens the Blacklist entry")
    local other=s:add("Second Person","second")
    s:set("mouseover",other.fullName,other.guid,true)
    s:tick(.25); s:tick(.4)
    check(live.more:GetText()=="+1 other nearby","fixture: the banner counts another player")
    clickBanner()
    check(p.Shell.section=="encounters","a click on a banner that counts others opens Encounters")
    local row=selectedRow()
    check(row and row.entry.row.playerId==player.id and row.entry.row.zone==zone
        and not row.entry.row.endedAt and row.count:GetText()=="1 encounter",
        "the pane opens the moved group of the exact active, uncounted episode")
    s:set("target",nil,nil,true)
    s:tick(5)
    check(shown(live),"the qualifying banner can outlive the physical episode's absence grace")
    clickBanner()
    check(p.Shell.section=="encounters","the banner still opens Encounters after the episode ended")
    row=selectedRow()
    check(row and row.entry.row.playerId==player.id and row.entry.row.zone==zone and row.entry.row.endedAt==134 -- the counted player moves the clock on by one second
        and #e.WhowhoEncounterDB.regions[3]==1,"the pane still resolves the exact episode after it is coalesced into storage")
    local groups={}
    for _,group in ipairs(A.encounterLedger.groups(3,139)) do
        if group.row.playerId==player.id then groups[#groups+1]=group end
    end
    check(#groups==1 and groups[1].count==1,"the coalesced zone change leaves no stale-place display row")
end

print("RESULT blacklist-banner and encounters simulated "..T.count().." passed; no client capability established")
