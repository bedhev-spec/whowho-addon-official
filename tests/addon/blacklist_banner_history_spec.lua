-- Simulated widgets and native reads. Real game defaults and placement need client validation.
-- Banner and encounters: place and time, banner mouse, raid context, paging and retention.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh,shown,known,visibleField,H=T.check,T.fresh,T.shown,T.known,T.visibleField,T.H

do
    local p,s,e,A=fresh()
    p.Toggle()
    p.Shell.SetSection("encounters")
    local ledger,pane=A.encounterLedger,p.Shell.encounters
    local player={id=1,name="Élodie Pâlemont",guid="one"}
    local zone="The Royal Exchange of the Silvermoon City Guard"
    local first=ledger.start(player,3,100)
    ledger.observe(first,true,false,0,zone)
    ledger.stop(first,0)
    local later=ledger.start(player,3,700)
    ledger.observe(later,true,false,0,zone)
    assert(pane:Refresh(later))
    local function verifyCells(expectHeader)
        local selected,header
        for _,child in ipairs(pane.children) do
            if child.entry and child.selected then selected=child end
            if not child.entry and child.count and child.count:GetText()=="Count" then header=child end
        end
        local name,time,zoneLabel,count=selected.name,selected.time,selected.zone,selected.count
        local function isAge(text)
            return text and (text=="Just now" or text:match("^%d+ min ago$") or text:match("^%d+ h ago$") or text:match("^%d+ d ago$"))
        end
        local detailAge=(time:GetText():match("^(.-) · "..zone:gsub("%p","%%%0").." · Unknown$"))
        check(header and header:IsShown()==expectHeader and name:GetStringHeight()<=name:GetHeight()
            and count:GetStringWidth()<=count:GetWidth()
            and count:GetText()==(expectHeader and "2" or "2 encounters")
            and isAge(expectHeader and time:GetText() or detailAge)
            and zoneLabel:GetText()==zone and zoneLabel:IsShown()==expectHeader
            and selected:GetWidth()==(expectHeader and header:GetWidth() or pane:GetWidth()-48),
            "the grouped row fits its list and preserves full names, places and counts")
        local rulePoint,ruleLeft=selected.rule:GetPoint()
        local ruleEnd,ruleRight=selected.rule:GetPoint(2)
        local fillPoint,fillLeft,fillTop=selected.background:GetPoint()
        local fillEnd,fillRight,fillBottom=selected.background:GetPoint(2)
        local edgePoint,edgeFill,edgeTop=selected.leadingEdge:GetPoint()
        local edgeEnd,edgeEndFill,edgeBottom=selected.leadingEdge:GetPoint(2)
        check(selected.rule:GetParent()==selected and rulePoint=="TOPLEFT" and ruleLeft==6
            and ruleEnd=="TOPRIGHT" and ruleRight==-6
            and fillPoint=="TOPLEFT" and fillLeft==6 and fillTop==-4
            and fillEnd=="BOTTOMRIGHT" and fillRight==-6 and fillBottom==4,
            "row divider and fill use the roster insets")
        check(selected.leadingEdge:IsShown() and selected.leadingEdge:GetWidth()==3
            and edgePoint=="TOPLEFT" and edgeFill==selected.background and edgeTop=="TOPLEFT"
            and edgeEnd=="BOTTOMLEFT" and edgeEndFill==edgeFill and edgeBottom=="BOTTOMLEFT",
            "the selection mark shares the fill's left edge and height")
        local edgeColor,copper=selected.leadingEdge.color,p.colors.copper
        check(edgeColor and edgeColor[1]==copper[1] and edgeColor[2]==copper[2] and edgeColor[3]==copper[3],
            "the Encounters selection edge is copper like Friends and Blacklist")
        local namePoint,nameX,nameY=name:GetPoint()
        local timePoint,timeX,timeY=time:GetPoint()
        local countPoint,countX,countY=count:GetPoint()
        if expectHeader then
            local zoneX=select(2,zoneLabel:GetPoint())
            local factionX=select(2,selected.faction:GetPoint())
            check(namePoint=="LEFT" and timePoint=="LEFT" and countPoint=="LEFT" and nameX==22
                and nameY==0 and timeY==0 and countY==0
                and timeX==nameX+name:GetWidth()+12 and zoneX==timeX+time:GetWidth()+12
                and countX==zoneX+zoneLabel:GetWidth()+12 and factionX==countX+count:GetWidth()+12
                and name:GetWidth()>=87 and name:GetWidth()<=157
                and header.name:GetText()=="Character" and header.zone:GetText()=="Zone"
                and header.name:GetWidth()==name:GetWidth() and header.time:GetWidth()==time:GetWidth()
                and header.zone:GetWidth()==zoneLabel:GetWidth() and header.count:GetWidth()==count:GetWidth()
                and select(2,header.zone:GetPoint())==zoneX
                and header.count.justifyH=="RIGHT" and count.justifyH=="RIGHT"
                and header.faction:GetText()=="Faction" and selected.faction:GetText()=="Unknown"
                and selected.faction:GetWidth()==header.faction:GetWidth()
                and factionX+selected.faction:GetWidth()<=selected:GetWidth(),
                "wide headers align five bounded columns and right-align the count")
        else
            check(namePoint=="TOPLEFT" and timePoint=="TOPLEFT" and countPoint=="TOPRIGHT" and nameX==22 and nameX==timeX and countX==-12
                and countY==nameY and -timeY>=name:GetHeight() and -timeY+time:GetHeight()<=selected:GetHeight()
                and name:GetWidth()+count:GetWidth()<selected:GetWidth() and count.justifyH=="RIGHT",
                "stacked rows put the detail line beneath the name and the right-aligned count")
        end
        e.GameTooltip:Hide()
        s:fire(selected,"OnEnter")
        local detail=expectHeader and zoneLabel or time
        check(e.GameTooltip:IsShown()==(detail:GetUnboundedStringWidth()>detail:GetWidth())
            and (not e.GameTooltip:IsShown() or e.GameTooltip:GetText():find(zone,1,true)),
            "only a clipped place needs a hover tooltip, and it shows the full place")
        s:fire(selected,"OnLeave")
        name.IsTruncated=function() return true end
        s:fire(selected,"OnEnter")
        check(e.GameTooltip:IsShown() and e.GameTooltip:GetText():find(player.name,1,true),
            "hover recovers the exact text when the native widget reports clipping")
        s:fire(selected,"OnLeave")
        name.IsTruncated=nil
    end
    verifyCells(false)
    e.UIParent:SetSize(1280,800)
    p.Shell.Layout()
    verifyCells(true)
end

do
    -- Age reads lastObservedAt, not startedAt: the two differ by 2 h.
    local p,s,e,A=fresh()
    p.Toggle()
    p.Shell.SetSection("encounters")
    local ledger,pane=A.encounterLedger,p.Shell.encounters
    local id=ledger.start({id=1,name="Élodie Pâlemont",guid="one"},3,700)
    ledger.observe(id,true,false,7200,"Durotar")
    s.advance(8100)
    assert(pane:Refresh(id))
    local function age()
        for _,child in ipairs(pane.children) do
            if child.entry and child.selected then return child.time:GetText() end
        end
    end
    check((age() or ""):match("^5 min ago"),"the stacked row ages from the last observation, got "..tostring(age()))
    e.UIParent:SetSize(1280,800)
    p.Shell.Layout()
    check(age()=="5 min ago","the wide row ages from the last observation, got "..tostring(age()))
end

do
    local p,s,e,A=fresh()
    local zone,raid,group="Durotar"
    e.GetRealZoneText=function() return zone end
    e.UnitInRaid=function() return raid end
    e.UnitInParty=function() return group end
    s:add("Border Person","border")
    s:set("target","Border Person","border",true)
    local ledger=A.encounterLedger
    local row=ledger.snapshot(3,100).Now[1]
    check(row.lastObservedAt==100 and row.zone=="Durotar","the initial time and zone describe one observation")
    s:tick(70)
    zone,raid="Orgrimmar",1
    s:event("ZONE_CHANGED_NEW_AREA")
    check(ledger.snapshot(3,170).Now[1]==row and row.lastObservedAt==170 and row.zone=="Orgrimmar"
        and not row.groupContext,"a continuous target gets the new zone on the zone event, even within the same second")

    zone=s.secret
    s.advance(1)
    local getTime=e.GetTime
    e.GetTime=function() return nil end
    s:event("ZONE_CHANGED_NEW_AREA")
    check(row.lastObservedAt==170 and row.zone=="Orgrimmar","an unstamped event keeps the previous observation pair")
    e.GetTime=getTime
    s:event("ZONE_CHANGED_NEW_AREA")
    check(row.lastObservedAt==171 and not row.zone and row.groupContext=="Raid",
        "an unavailable zone falls back to exact raid membership at the same timestamp")
    zone,raid,group="  ",nil,true
    s.advance(1)
    s:event("ZONE_CHANGED_NEW_AREA")
    check(row.lastObservedAt==172 and not row.zone and row.groupContext=="Group",
        "the next observation replaces raid context with exact group membership")
    zone,group=nil,s.secret
    s.advance(1)
    s:event("ZONE_CHANGED_NEW_AREA")
    check(row.lastObservedAt==173 and not row.zone and not row.groupContext,
        "an observation without a readable place clears the previous fallback")
    ledger.observe(row.id,true,false,72,"Durotar")
    check(row.lastObservedAt==173 and not row.zone,"older evidence cannot overwrite the paired observation")

    zone="Caverns of Time"
    s.advance(1)
    s:event("ZONE_CHANGED_NEW_AREA")
    s.advance(66)
    s:set("target",nil,nil,true)
    s:tick(5)
    p.Toggle()
    p.Shell.SetSection("encounters")
    check(p.Shell.encounters:Refresh(row.id) and row.endedAt==240,
        "the inactive row still opens by ID and records its actual end")
    local pane=p.Shell.encounters
    local caption=assert(visibleField(pane,function(text) return text=="Last 3 Encounters" end))
    local function fact(text)
        return visibleField(caption:GetParent(),function(value) return value==text end)
    end
    check(not fact("Sources") and not fact("Mouseover") and not fact("Target"),"detection methods stay out of encounter details")
    local displayed=fact("1 encounter")
    check(displayed and fact(e.date("%H:%M",174)..string.char(10)..e.date("%d/%m/%Y",174)) and fact("Caverns of Time")
        and fact(e.date("%H:%M",240)),
        "the last-encounter line distinguishes observed time, place, and end time")
    local content=caption:GetParent()
    local viewWidth=content:GetWidth()
    local fits=true
    local lines={}
    for _,child in ipairs(content.children) do
        if child.kind=="FontString" and child:IsShown() and child:GetText():match("%d%d:%d%d") then
            lines[#lines+1]=child
            local _,size=child:GetFont()
            for part in (child:GetText()..string.char(10)):gmatch("([^"..string.char(10).."]*)"..string.char(10)) do
                if #part*size*.56>child:GetWidth() then fits=false end
            end
            local _,x=child:GetPoint()
            if x+child:GetWidth()>viewWidth then fits=false end
        end
    end
    check(p.Shell.encounters:GetWidth()==380 and #lines>=2 and fits and displayed:GetStringHeight()<=displayed:GetHeight(),
        "every timestamp line fits its column inside the detail at the minimum pane width")
end

do
    local p,s,e=fresh()
    local player=s:add("First Person","first")
    e.GetRealZoneText=function() return "Durotar" end
    s:set("target",player.fullName,player.guid,true)
    p.Toggle()
    p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    local row
    for _,child in ipairs(pane.children) do
        if child.entry then row=child; break end
    end
    assert(row)
    row.time.IsTruncated=function() return true end
    s:fire(row,"OnEnter")
    local old=row.time:GetText()
    assert(e.GameTooltip:IsShown() and e.GameTooltip:GetOwner()==row and e.GameTooltip:GetText()==old)
    s:fire(row,"OnMouseDown","LeftButton")
    s.advance(65)
    pane:Refresh()
    check(row.time:GetText()~=old and not e.GameTooltip:IsShown(),
        "a same-place repaint dismisses the owned tooltip when its clipped Last seen changes")
    row:Click()
    check(row.selected,"the same-place repaint preserves a pending row click")
    s:fire(row,"OnEnter")
    check(e.GameTooltip:GetText()==row.time:GetText(),"hovering again shows the current Last seen")
    p.ShowTooltip(e.UIParent,"Other tooltip")
    s.advance(65)
    s:event("ZONE_CHANGED_NEW_AREA")
    pane:Refresh()
    check(e.GameTooltip:IsShown() and e.GameTooltip:GetOwner()==e.UIParent,
        "a same-place repaint preserves another tooltip owner's content")
end

do
    local zone="The Caverns of Time | South Entrance"
    local function observation(id,at,place)
        return {id=id,region=3,playerId=1,name="First Person",guid="first",target=true,
            startedAt=at,lastObservedAt=at,endedAt=at,zone=place}
    end
    local older=observation(1,30,"Orgrimmar")
    older.endedAt=96
    local exact=observation(2,60,zone)
    -- Rule change: the same id and GUID under another name is the same player (a rename), so it counts.
    local renamed=observation(4,71,"Mulgore")
    renamed.name="First Other"
    -- Rule change: a Personal row of the saved GUID under another id is the same player (a re-add), so it counts.
    local otherId=observation(5,72,"Feralas")
    otherId.playerId=42
    -- Newer than every counted row, so only the GUID and region rules keep them out of Last seen.
    local badGuid=observation(3,74,"Durotar")
    badGuid.guid="wrong"
    local badRegion=observation(6,75,"Tanaris")
    badRegion.region=4
    local history={version=1,nextId=7,regions={[3]={older,exact,renamed,otherId,badGuid},[4]={badRegion}}}
    local p,s,e,A=fresh(nil,nil,history)
    local saved=s:add("First Person","first")
    local function dateText(at) return e.date("%d/%m/%Y %H:%M",at) end
    p.Toggle()
    local S=p.Shell
    S.SetSection("blacklist")
    local before=s.reads()
    S.rows[1]:Click()
    local field=S.detail.observation
    check(S.layoutMode=="compact" and S.selectedId==saved.id and S.details:IsVisible()
        and S.checkStatus:IsShown() and S.checkStatus:IsEnabled(),
        "compact Blacklist detail of a classless entry offers Check class instead of the Friend status action")
    check(S.detail.observationLabel:GetText()=="Last seen" and field:IsVisible()
        and field:GetText()==dateText(72).." · Feralas" and s.reads()==before,
        "selecting a saved entry uses its latest retained observation time and zone without a unit search")
    local _,_,fieldY=field:GetPoint()
    local _,_,notesY=S.detail.noteEdge:GetPoint()
    check(field.SetWordWrapArgs[1] and -fieldY+field:GetStringHeight()<=-notesY,
        "compact Blacklist positions Last seen above the note without overlap")

    e.GetRealZoneText=function() return "Ashenvale" end
    s.advance(22)
    s:set("target","First Person","first",true)
    check(field:GetText()==dateText(122).." · Ashenvale",
        "the visible detail updates on a newer physical observation")
    p.Toggle()
    e.GetRealZoneText=function() return nil end
    e.UnitInParty=function() return true end
    s.advance(60)
    s:event("ZONE_CHANGED_NEW_AREA")
    before=s.reads()
    p.Toggle()
    check(field:GetText()==dateText(182) and s.reads()==before,
        "reopening shows the latest time alone when its observation lacks a zone")
    s:event("PLAYER_LOGOUT")
    local restored,rs,re=fresh(nil,nil,e.WhowhoEncounterDB)
    rs:add("First Person","first")
    re.UIParent:SetSize(1280,800)
    restored.Toggle()
    local R=restored.Shell
    R.SetSection("blacklist"); R.rows[1]:Click()
    check(R.layoutMode~="compact" and R.detail.observation:IsVisible()
        and R.detail.observation:GetText()==re.date("%d/%m/%Y %H:%M",182)
        and R.checkStatus:IsVisible(),
        "wide Blacklist keeps the date of a persisted zone-less observation (and offers Check class: no class yet)")

    assert(A.delete(saved))
    local replacement=s:add("First Person","first")
    check(replacement.id~=saved.id,"re-add has a fresh record ID")
    S.backButton:Click()
    S.rows[1]:Click()
    check(S.selectedId==replacement.id and field:IsShown() and field:GetText()==dateText(182),
        "a re-added exact name and GUID shows the player's earlier observation again")
end

do
    local p,s,e,A=fresh()
    s:add("First Person","first")
    s:set("target","First Person","first",true)
    local ledger=A.encounterLedger
    local first=ledger.snapshot(3,100).Now[1]
    s.units.target.restricted=true
    s:event("PLAYER_TARGET_CHANGED")
    s:tick(5)
    check(first.endedAt==100,"an unavailable sole source cannot assert an ongoing encounter indefinitely")
    s.units.target.restricted=false
    s:event("PLAYER_TARGET_CHANGED")
    check(not ledger.snapshot(3,105).Now[1].endedAt and not shown(e.WhowhoBlacklistLiveBanner),
        "fresh exact evidence can start history without rearming a continuous alert")
    s:tick(1)
    e.IsInInstance=function() return true,"party" end
    s:event("ZONE_CHANGED_NEW_AREA")
    check(ledger.snapshot(3,106).Now[1].endedAt==106,"instance suspension closes active evidence")
    s:tick(20)
    s:event("PLAYER_TARGET_CHANGED")
    check(#e.WhowhoEncounterDB.regions[3]==1,"short repeats and suspended events add no count")
end

do
    -- A right click closes the alert without navigating, and the encounter stays recorded.
    local p,s,e,A=fresh()
    s:add("First Person","first")
    e.GetRealZoneText=function() return "Orgrimmar" end
    s:set("target","First Person","first",true)
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live),"fixture: a sightings alert is up")
    local recorded=#A.encounterLedger.snapshot(3,nil).Now
    s:routePointer({live},"OnMouseDown","RightButton")
    s:routePointer({live},"OnMouseUp","RightButton")
    check(not p.Shell.window,"a right click does not navigate")
    check(not shown(live),"a right click hides the alert")
    check(recorded>=1 and #A.encounterLedger.snapshot(3,nil).Now==recorded,"the encounter row is still recorded")
end

do
    local p,s,e,A=fresh()
    local first=s:add("First Person","first")
    local second=s:add("Second Person","second")
    local ctrl=false
    e.IsControlKeyDown=function() return ctrl end
    e.GetRealZoneText=function() return "Orgrimmar" end
    s:set("target","First Person","first",true)
    local live=e.WhowhoBlacklistLiveBanner
    local function modifier(value)
        ctrl=value
        s:event("MODIFIER_STATE_CHANGED","LCTRL",value and 1 or 0)
    end
    local function press(widgetEvent,button)
        return s:routePointer({live},widgetEvent,button or "LeftButton")
    end
    check(press("OnMouseDown")==live,"a visible alert takes the mouse without Ctrl")
    press("OnMouseUp")
    check(not p.Shell.window,"a left click in the first half second after the paint opens nothing")

    s.advance(.6)
    press("OnMouseDown")
    s:set("mouseover","Second Person","second",true)
    s:tick(8.5)
    press("OnMouseUp")
    check(not p.Shell.window and live.character:GetText()=="Second Person",
        "mouse-up cannot activate a replacement banner")
    s.advance(.6)
    press("OnMouseDown")
    modifier(true)
    modifier(false)
    press("OnMouseUp")
    check(p.Shell.section=="blacklist" and p.Shell.window:IsShown() and p.Shell.selected.id==second.id,
        "a complete left click opens the Blacklist entry, even if Ctrl was pressed and released in between")
    local third=s:add("Third Person","third")
    s:set("mouseover",third.fullName,third.guid,true)
    s:tick(.25); s:tick(.4)
    check(live.more:GetText()=="+1 other nearby","fixture: the alert counts another player")
    s.advance(.6)
    press("OnMouseDown")
    press("OnMouseUp")
    check(p.Shell.section=="encounters" and p.Shell.encountersView=="blacklist","a click on the counted alert opens Encounters")
    local action,selected
    for _,child in ipairs(p.Shell.encounters.children) do
        if child.label and child.label:GetText()=="View Blacklist entry" then action=child end
        if child.entry and child.selected then selected=child end
    end
    check(action and action:IsEnabled() and selected.name:GetText()=="Second Person"
        and selected.time:GetText():match("^.+ · Orgrimmar · Unknown$") and selected.zone:GetText()=="Orgrimmar"
        and not selected.source,
        "the pane selection binds to the exact clicked encounter")
    s:fire(action,"OnMouseDown","LeftButton"); action:Click()
    check(p.Shell.section=="blacklist" and p.Shell.selected.id==second.id and #p.Shell.filtered==3,
        "View Blacklist entry reveals the exact current entry in the ordinary list")

    p.Shell.SetSection("encounters")
    assert(A.store.delete(second.id,3,second.fullName,second.guid))
    s:add("Second Person","replacement")
    s:fire(action,"OnMouseDown","LeftButton"); action:Click()
    check(p.Shell.section=="encounters","an old encounter cannot open a newly added same-name entry")
    p.Shell.encounters:Refresh()
    check(not action:IsEnabled() and A.store.get(first.id)~=nil,"the stale action visibly disables without altering other entries")
    s:event("PLAYER_LEAVING_WORLD")
    p.Shell.encounters:Refresh()
    check(selected.time:GetText():match("^.+ · Orgrimmar · Unknown$"),
        "the completed observation shows its age and zone in the same field")
end

do
    local p,s,e,A=fresh()
    local cases={{"Zone Person","zone","Orgrimmar"},{"Raid Person","raid","Raid"},
        {"Group Person","group","Group"},{"Unknown Person","unknown","Unknown"}}
    local reads=0
    e.GetRealZoneText=function()
        return s.units.target.guid=="zone" and "Orgrimmar" or s.secret
    end
    e.UnitInRaid=function(unit)
        check(unit=="target","raid context is checked only for the observed unit")
        reads=reads+1
        local guid=s.units[unit].guid
        return (guid=="zone" or guid=="raid") and 1 or nil
    end
    e.UnitInParty=function(unit)
        check(unit=="target","party context is checked only for the observed unit")
        local guid=s.units[unit].guid
        return guid=="group" and true or s.secret
    end
    for _,example in ipairs(cases) do s:add(example[1],example[2]) end
    for i,example in ipairs(cases) do
        s:set("target",example[1],example[2],true)
        if i==1 then check(reads==0,"a known zone takes precedence over group checks") end
    end
    p.Toggle()
    p.Shell.SetSection("encounters")
    local displayed={}
    local pane=p.Shell.encounters
    local more
    repeat
        for _,child in ipairs(pane.children) do
            if child.kind=="Button" and child.entry and child:IsShown() then
                displayed[child.entry.row.name]=child.zone:GetText()
            elseif child.label and child.label:GetText()=="Next" then
                more=child
            end
        end
        if not more or not more:IsEnabled() then break end
        more:Click()
    until false
    for _,example in ipairs(cases) do
        check(displayed[example[1]]==(example[3]=="Orgrimmar" and example[3] or "Unknown"),
            "Zone shows only a read zone and never a group type for "..example[1])
    end
    s:event("PLAYER_LEAVING_WORLD")
    local _,_,_,restoredA=fresh(nil,nil,e.WhowhoEncounterDB)
    local history=restoredA.encounterLedger.snapshot(3,100).Now
    check(#history==4 and history[1].groupContext==nil and history[2].groupContext=="Group"
        and history[3].groupContext=="Raid" and history[4].zone=="Orgrimmar",
        "all verified Last seen locations survive reload without guessing missing evidence")
end

do
    local _,s,e,A=fresh()
    s:add("Original Person","original")
    s:add("Replacement Person","replacement")
    e.UnitInRaid=function()
        if s.units.target.guid=="original" then
            s:set("target","Replacement Person","replacement",true)
            return 1
        end
    end
    s:set("target","Original Person","original",true)
    s:tick(.25)
    local rows=A.encounterLedger.snapshot(3,100).Now
    check(#rows==1 and rows[1].name=="Replacement Person" and not rows[1].groupContext,
        "nested target replacement cannot attach a stale raid result to either encounter")
end

do
    local _,s,e,A=fresh()
    s:add("Original Person","original")
    s:add("Replacement Person","replacement")
    e.GetRealZoneText=function() return "Durotar" end
    s:set("target","Original Person","original",true)
    local original=A.encounterLedger.snapshot(3,100).Now[1]
    e.GetRealZoneText=function()
        if s.units.target.guid=="original" then s:set("target","Replacement Person","replacement",true) end
        return "Orgrimmar"
    end
    s.advance(3)
    s:event("ZONE_CHANGED_NEW_AREA")
    s:tick(.25)
    local rows=A.encounterLedger.snapshot(3,103).Now
    check(#rows==2 and rows[1].name=="Replacement Person" and rows[1].zone=="Orgrimmar"
        and original.lastObservedAt==100 and original.zone=="Durotar",
        "a nested target change during the zone read leaves the prior observation intact")
end

do
    local p,s,e,A=fresh()
    p.Toggle()
    p.Shell.SetSection("encounters")
    local ledger,pane=A.encounterLedger,p.Shell.encounters
    for i,name in ipairs({"One","Two","Three","Four","Five","Six","Seven"}) do
        local id=ledger.start({id=i,name=name.." Person",guid="g"..i},3,90+i)
        ledger.observe(id,true,false,0,"Durotar")
        ledger.stop(id,0)
    end
    check(pane:Refresh(7),"the selected row opens on the first page")
    local nextPage,pageLabel
    for _,child in ipairs(pane.children) do
        if child.label and child.label:GetText()=="Next" then nextPage=child end
        if child.kind=="FontString" and child:GetText()=="1 of 4" then pageLabel=child end
    end
    assert(nextPage and pageLabel)
    nextPage:Click()
    check(pageLabel:GetText()=="2 of 4","paging can move away from a selected row")

    local newest=ledger.start({id=8,name="Eight Person",guid="g8"},3,100)
    ledger.observe(newest,true,false,0,"Orgrimmar")
    s:fire(pane,"OnUpdate",1)
    check(pageLabel:GetText()=="2 of 4","a background encounter update preserves the current page")
    local _,_,byId=ledger.groups(3,100)
    pane:Refresh(newest,{id=newest,key=byId[newest].episodeKeys[newest]},function() return true end)
    local function visibleSelection(id)
        for _,child in ipairs(pane.children) do
            if child.selected and child.entry and child.entry.row.id==id and child:IsShown() then return true end
        end
    end
    check(pageLabel:GetText()=="1 of 4" and visibleSelection(newest),
        "explicit encounter navigation reveals the exact requested row")
    check(pane:Refresh(1) and pageLabel:GetText()=="4 of 4" and visibleSelection(1),
        "an explicit refresh with an ID can reveal a row on another page")
    e.GetServerTime=function() return 30*86400+96 end
    s:fire(pane,"OnUpdate",1)
    check(pageLabel:GetText()=="" and not nextPage:IsShown() and pane:Refresh(newest),
        "background retention clamps the page when the page count shrinks")
end

do
    local p,s,e,A=fresh()
    local ledger=A.encounterLedger
    for i=1,502 do
        local id=ledger.start({id=i,name="First Person",guid="test"..i},3,i)
        ledger.observe(id,true,false,0)
        ledger.stop(id,0)
    end
    local rows=e.WhowhoEncounterDB.regions[3]
    check(#rows==500 and rows[1].id==502 and rows[500].id==3,"count retention keeps the 500 newest rows")
    ledger.snapshot(3,30*86400+3)
    check(#rows==499 and rows[499].id==4,"age retention drops the entry at exactly 30 days")
    local row=rows[1]
    check(ledger.snapshot(3,nil).Ended[1]==row and not row.zone,
        "older rows without a zone remain available without guessing the current time")
    local damaged={version=1,nextId=503,regions={[3]={row,row}}}
    local _,_,restored,A2=fresh(nil,nil,damaged)
    check(not A2.encounterLedger.available() and restored.WhowhoEncounterDB==damaged,
        "duplicate persisted IDs fail closed while preserving their original saved data")

    local noncanonical={}
    for key,value in pairs(row) do noncanonical[key]=value end
    local nameWithNbsp="First\194\160Person"
    noncanonical.name=nameWithNbsp
    local history={version=1,nextId=503,regions={[3]={noncanonical}}}
    local _,_,saved,restoredA=fresh(nil,nil,history)
    check(not restoredA.encounterLedger.available() and saved.WhowhoEncounterDB==history
        and noncanonical.name==nameWithNbsp,"persisted encounter names require the exact separator")
end

print("RESULT blacklist-banner and encounters simulated "..T.count().." passed; no client capability established")
