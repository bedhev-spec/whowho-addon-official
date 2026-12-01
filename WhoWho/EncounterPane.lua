-- Encounters pane: reads the encounter ledger and saved lists; never writes either.
local P=WhowhoPreview
local L=P.L
local A=P.manual
local E=A.encounterLedger
local C=P.colors
local M=P.EncounterModel
local tabsBySection,tabLabels,tabHelp,tabEmpty,endedHelp=M.tabsBySection,M.tabLabels,M.tabHelp,M.tabEmpty,M.endedHelp
local relativeTime,zoneName,factionName=M.relativeTime,M.zoneName,M.factionName
local inset=24
local cellInset,cellRight=22,12
local pagerHeight,footerGap=32,8
local seenWidth,countWidth,factionWidth,columnGap=96,44,72,12
-- Same rhythm as the Friends header: search 14 under the band, tab row 38 below it, list 32 under the tab rule.
local searchTop,tabTop,tabHeight,detailTop,listGap=80,118,28,103,32

local D=P.EncounterDetail
local label,clipped=D.label,D.clipped

-- Builds the Encounters page: tabs, paged rows, detail and the View/Copy actions.
function P.CreateEncounterPane(parent,openBlacklist,blocked)
    local pane=CreateFrame("Frame",nil,parent)
    P.Paint(pane,C.panel)
    pane.header=P.PageHeader(pane,66)
    local title=label(pane,"Encounters","page")
    pane.title=title
    title:SetPoint("TOPLEFT",inset,-15); title:SetHeight(36); title:SetJustifyV("MIDDLE")

    local search=P.SearchField(pane,"Search encounters",160)
    local query=""
    local empty=label(pane,"","body",C.muted)
    empty:SetWordWrap(true)
    local tabRule=P.Rule(pane,inset,tabTop+tabHeight,inset)
    local header=CreateFrame("Frame",nil,pane)
    header.name=label(header,"Character","column",C.muted)
    header.time=label(header,"Last seen","column",C.muted)
    header.zone=label(header,"Zone","column",C.muted)
    header.count=label(header,"Count","column",C.muted)
    header.faction=label(header,"Faction","column",C.muted)

    local tabs,rows={},{}
    local current,paintedTab=1,nil
    local selected,selectedEpisode,selectedSlot
    local lastRevision,lastRegion,lastTime,nextBoundary
    local width,height,stacked,rowTop,rowHeight,paneWidth
    local pageSize=0
    local paintPass,colorPass=0,0
    -- Stores the key under a left press on button.encounterPress so a click acts only on what was pressed.
    local function trackPress(button,keyAt)
        button:HookScript("OnMouseDown",function(self,key)
            if A.text(key)=="LeftButton" then self.encounterPress=keyAt(self) end
        end)
    end
    local function clearPress(button) button.encounterPress=nil end
    local viewEntry=P.Button(pane,L("View Blacklist entry"),174,34,function(button)
        local key=button.encounterPress
        button.encounterPress=nil
        if key and selected and selected.key==key and button:IsVisible() and not blocked() then
            openBlacklist(selected.row,function() return selected and selected.key==key end)
        end
    end)
    P.RoundButton(viewEntry)
    trackPress(viewEntry,function(button)
        return button:IsEnabled() and button:IsVisible() and selectedSlot and selected.key or nil
    end)
    viewEntry:HookScript("OnHide",clearPress)
    viewEntry:HookScript("OnLeave",clearPress)
    local detail,copy=D.Create(pane,function(button)
        local key=button.encounterPress
        button.encounterPress=nil
        if key and selected and selectedSlot and selected.key==key and button:IsVisible() and not blocked() then
            P.Shell.Copy({fullName=selected.row.name})
        end
    end)
    viewEntry:SetFrameLevel(detail:GetFrameLevel()+2)
    copy:HookScript("OnMouseDown",function(button,key)
        button.encounterPress=A.text(key)=="LeftButton" and selectedSlot and selected and selected.key or nil
    end)
    copy:HookScript("OnLeave",clearPress)
    copy:HookScript("OnHide",clearPress)
    local pageLabel=label(pane,"","small",C.muted)
    pageLabel:SetSize(72,pagerHeight)
    pageLabel:SetJustifyH("CENTER")

    local function clearPresses(viewOnly)
        clearPress(viewEntry)
        if not viewOnly then clearPress(copy) end
    end

    local function setSelection(group,episode)
        if (selected and selected.key)~=(group and group.key) then
            clearPresses()
        end
        selected,selectedEpisode=group,episode
    end

    local function pageCount(tab)
        return M.pageCount(#tab.entries,pageSize)
    end

    local function reveal(tab,key)
        tab.page=M.pageOf(tab.entries,key,pageSize) or tab.page
    end

    local function firstVisible(tab)
        return M.firstOnPage(tab.entries,tab.page,pageSize)
    end

    local function pageBy(pages)
        if not pane:IsVisible() or blocked() then return end
        local tab=tabs[current]
        local page=math.max(1,math.min(pageCount(tab),tab.page+pages))
        if page==tab.page then return end
        tab.page=page
        setSelection(nil)
        pane:PaintPage()
    end

    -- Square icon button; the caption stays as its name and tooltip but is not drawn.
    local function pagerButton(caption,glyph,step)
        local button=P.Button(pane,L(caption),pagerHeight,pagerHeight,function() pageBy(step) end)
        P.RoundButton(button)
        button.label:Hide()
        button:SetWidth(pagerHeight)
        button.iconOnly=true
        P.ButtonIcon(button,glyph,16)
        button:HookScript("OnEnter",function(self)
            if self:IsVisible() and not blocked() then P.ShowTooltip(self,L(caption)) end
        end)
        button:HookScript("OnLeave",P.HideTooltip)
        button:HookScript("OnHide",P.HideTooltip)
        return button
    end
    local prev=pagerButton("Previous","chevronLeft",-1)
    local nextPage=pagerButton("Next","chevronRight",1)
    pane:EnableMouseWheel(true)
    pane:SetScript("OnMouseWheel",function(_,delta)
        if delta~=0 then pageBy(delta>0 and -1 or 1) end
    end)

    for index,caption in ipairs(tabLabels) do
        local button=P.TextTab(pane,L(caption),tabHeight,function(self)
            if current==index or not self:IsVisible() or blocked() then return end
            current=index
            setSelection(nil)
            pane:PaintPage()
        end,index==3 and L("Ended") or nil)
        button.entries,button.page,button.help={},1,tabHelp[index]
        if type(button.SetMouseMotionEnabled)=="function" and pcall(button.SetMouseMotionEnabled,button,true) then
            button:HookScript("OnEnter",function(self)
                if self:IsVisible() and not blocked() then P.ShowTooltip(self,L(self.help)) end
            end)
            button:HookScript("OnLeave",P.HideTooltip)
            button:HookScript("OnHide",P.HideTooltip)
        end
        tabs[index]=button
    end

    -- Shows the selected group's detail and View button once its reason data resolves.
    local function renderSelection()
        local group,slot=selected,selectedSlot
        viewEntry:SetShown(slot~=nil and group~=nil)
        if not slot or not group then detail:Display(nil);return end
        if not pane:IsVisible() then return end
        local row=group.row
        local store=A.store
        -- Resolve metadata against the selected episode's identity.
        local record=E.blacklistRecord(row)
        local ids=record and record.reasonIds or E.guildReasonIds(row)
        local known=E.knownFor(row)
        if selected~=group or selectedSlot~=slot or not pane:IsVisible() or A.store~=store then return end
        local labels={}
        if ids and A.validReasons(ids) then
            for index,id in ipairs(ids) do labels[index]=A.reasonLabel(id) end
        end
        detail:Display(group,labels,factionName(known),M.className(M.classOf(known)))
        P.SetEnabled(viewEntry,ids~=nil)
    end

    local function clearRowInput(row)
        clearPress(row)
        P.ResetButtonFeedback(row)
        P.HideTooltip(row)
    end

    -- Wide: five columns, the name growing 87 to 157 px with the list. Stacked: name and count over one detail line.
    local function cells(frame,isHeader)
        local contentWidth=width-cellInset-cellRight
        local count=stacked and 122 or countWidth
        frame.name:ClearAllPoints()
        frame.time:ClearAllPoints()
        frame.zone:ClearAllPoints()
        frame.count:ClearAllPoints()
        frame.faction:ClearAllPoints()
        frame.count:SetJustifyH("RIGHT")
        frame.zone:SetShown(not stacked)
        frame.faction:SetShown(not stacked)
        if stacked then
            frame.name:SetPoint("TOPLEFT",cellInset,-9)
            P.Type(frame.name,"presence")
            frame.name:SetSize(contentWidth-count-columnGap,22)
            frame.time:SetPoint("TOPLEFT",cellInset,-32)
            frame.time:SetSize(contentWidth,20)
            frame.count:SetPoint("TOPRIGHT",-cellRight,-9)
            frame.count:SetSize(count,22)
        else
            local nameWidth=math.max(87,math.min(157,math.floor(87+(contentWidth-417)*.6)))
            local zoneWidth=math.max(0,contentWidth-nameWidth-seenWidth-count-factionWidth-4*columnGap)
            local cellHeight=isHeader and 22 or 24
            if not isHeader then P.Type(frame.name,"name") end
            local x=cellInset
            for _,column in ipairs({{frame.name,nameWidth},{frame.time,seenWidth},{frame.zone,zoneWidth},
                {frame.count,count},{frame.faction,factionWidth}}) do
                column[1]:SetPoint("LEFT",x,0)
                column[1]:SetSize(column[2],cellHeight)
                x=x+column[2]+columnGap
            end
        end
    end

    local function arrangeRow(row,index)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT",inset,-rowTop-(index-1)*rowHeight)
        row:SetSize(width,rowHeight)
        cells(row,false)
    end

    local function createRow(index)
        local row=P.Button(pane,"",1,1,function(button)
            local pressed=button.encounterPress
            button.encounterPress=nil
            if pressed and button.entry and button.entry.key==pressed and button:IsVisible() and not blocked() then
                setSelection(button.entry)
                pane:PaintPage()
            end
        end,"row")
        trackPress(row,function(button) return button:IsVisible() and button.entry and button.entry.key or nil end)
        row:HookScript("OnLeave",clearRowInput)
        row:HookScript("OnHide",clearRowInput)
        row:HookScript("OnEnter",function(button)
            if button.entry and not blocked() then
                local parts={}
                -- Wide rows clip the name, age and zone; stacked rows clip the name and the detail line.
                for _,field in ipairs(stacked and {button.name,button.time} or {button.name,button.time,button.zone}) do
                    if clipped(field,true) then parts[#parts+1]=field==button.zone and button.place or field:GetText() end
                end
                if #parts>0 then P.ShowTooltip(button,table.concat(parts,"\n")) end
            end
        end)
        row.label:Hide()
        row.name=label(row,"","name",C.text)
        row.time=label(row,"","small",C.muted)
        row.zone=label(row,"","small",C.muted)
        row.count=label(row,"","small",C.muted)
        row.faction=label(row,"","small",C.muted)
        P.RosterRowChrome(row)
        row.selectedColor=C.friendSelected
        rows[index]=row
        arrangeRow(row,index)
    end

    -- Last-seen cell: the age alone when wide, "age · place · faction" when stacked.
    local function seenText(slot,faction)
        local age=relativeTime(slot.entry.row.lastObservedAt,lastTime)
        return stacked and (age.." · "..slot.place.." · "..faction) or age
    end

    -- Class-colors visible rows and the detail name; aborts if the pass, rows or scope changed.
    local function renderMetadata()
        colorPass=colorPass+1
        local pass,store,region=colorPass,A.store,A.region
        for _,slot in ipairs(rows) do
            local entry=slot.entry
            if entry and slot:IsVisible() then
                local known=E.knownFor(entry.row)
                local class=M.classOf(known)
                local r,g,b,a=P.NameColor(nil,true,class)
                if colorPass~=pass or slot.entry~=entry or not slot:IsVisible() then return end
                local checkedKnown
                if known and A.store==store and A.region==region then checkedKnown=E.knownFor(entry.row) end
                if colorPass~=pass or slot.entry~=entry or not slot:IsVisible() then return end
                if A.store~=store or A.region~=region then
                    -- No newer pass has painted this scope yet.
                    for _,row in ipairs(rows) do row.name:SetTextColor(unpack(C.text)) end
                    detail:SetNameColor(unpack(C.text))
                    return
                end
                local checkedClass=M.classOf(checkedKnown)
                if not class or checkedClass~=class then r,g,b,a=unpack(C.text) end
                slot.name:SetTextColor(r,g,b,a)
                if selectedSlot==slot and selected==entry then detail:SetNameColor(r,g,b,a) end
                local faction=factionName(checkedKnown)
                slot.faction:SetText(faction)
                local time=seenText(slot,faction)
                if slot.time:GetText()~=time then
                    -- A tooltip that quotes the old age goes stale; a name-only one stays.
                    if clipped(slot.time,true) then P.HideTooltip(slot) end
                    slot.time:SetText(time)
                end
            end
        end
    end

    -- Binds the current page's entries to rows and refreshes tabs, pager and empty text.
    function pane:PaintPage()
        if not width then return end
        paintPass=paintPass+1
        local pass=paintPass
        local tab=tabs[current]
        local pages=pageCount(tab)
        local tabChanged=paintedTab~=tab
        if tabChanged then clearPresses(true) end
        paintedTab=tab
        tab.page=math.min(tab.page,pages)
        local first=(tab.page-1)*pageSize
        local visible=math.min(pageSize,#tab.entries-first)
        for index=#rows+1,visible do createRow(index) end
        local slot
        for index,row in ipairs(rows) do
            local entry=index<=visible and tab.entries[first+index] or nil
            local rebound=tabChanged or (row.entry and row.entry.key)~=(entry and entry.key)
            if rebound then
                clearRowInput(row)
                row.name:SetTextColor(unpack(C.text))
                row.faction:SetText("")
            end
            row.entry=entry
            row.selected=entry~=nil and selected==entry
            if row.selected then slot=row end
            row:SetShown(entry~=nil)
            if entry then
                local name=entry.row.name:gsub("|","||")
                if not rebound and row.name:GetText()~=name then P.HideTooltip(row) end
                row.name:SetText(name)
                row.place=zoneName(entry.row)
                row.zone:SetText(row.place)
                if rebound then row.time:SetText(seenText(row,L("Unknown"))) end
                row.count:SetText(stacked and L(entry.count==1 and "%d encounter" or "%d encounters",entry.count)
                    or tostring(entry.count))
                row.leadingEdge:SetShown(row.selected)
                P.UpdateButton(row)
            end
        end
        if selectedSlot~=slot then clearPresses() end
        selectedSlot=slot
        for _,button in ipairs(tabs) do
            button.selected=button==tab
            P.UpdateButton(button)
        end
        prev:SetShown(pages>1)
        nextPage:SetShown(pages>1)
        pageLabel:SetText(pages>1 and L("%d of %d",tab.page,pages) or "")
        P.SetEnabled(prev,tab.page>1)
        P.SetEnabled(nextPage,tab.page<pages)
        local emptyText=not E.available() and "Encounter history is unavailable."
            or (query~="" and "No matching encounters.")
            or (current==3 and not lastTime and "No completed encounters.")
            or tabEmpty[current]
        empty:SetText(L(emptyText))
        empty:SetShown(#tab.entries==0)
        header:SetShown(visible>0 and not stacked)
        local priorColorPass=colorPass
        renderSelection()
        if paintPass==pass and colorPass==priorColorPass then renderMetadata() end
    end

    -- Rebuilds groups and tabs when the ledger, region or clock moved, else only recolors; false if id is gone.
    function pane:Refresh(id,episode,owns)
        local now=E.now()
        if owns and not owns() then return end
        local region,revision=A.region,E.revision()
        local regionChanged=lastRegion~=region
        local clockChanged=(now==nil)~=(lastTime==nil) or (now and lastTime and now<lastTime)
        if not id and not (regionChanged or lastRevision~=revision or clockChanged
            or (now and nextBoundary and now>=nextBoundary)) then
            lastTime=now
            local pass,priorColorPass=paintPass,colorPass
            if selected then renderSelection() end
            if paintPass==pass and colorPass==priorColorPass then renderMetadata() end
            return
        end
        local groups,boundary,byId,byKey=E.groups(region,now)
        local group=byId[id]
        if id and (not group or (episode and group.episodeKeys[id]~=episode.key)) then return false end

        if group and not M.matches(group,query) then
            query=""
            search:SetText("")
        end
        local anchor=not regionChanged and firstVisible(tabs[current])
        local lists=M.bucket(groups,query)
        for index,tab in ipairs(tabs) do
            tab.entries=lists[index]
            if regionChanged then tab.page=1 end
        end
        if regionChanged then
            current=M.firstFilled(lists)
        elseif not id and selected then
            group=M.reselect(byKey,selected,selectedEpisode)
            episode=selectedEpisode
        end
        setSelection(group,group and episode)
        if group then current=tabsBySection[group.section] end
        reveal(tabs[current],group and group.key or (anchor and anchor.key))

        local finalTab=tabs[3]
        local help=now and tabHelp[3] or endedHelp
        if finalTab.help~=help then
            P.HideTooltip(finalTab)
            finalTab.help=help
            finalTab.label:SetText(L(now and tabLabels[3] or "Ended"))
        end
        lastRegion,lastRevision,lastTime,nextBoundary=region,revision,now,boundary
        self:PaintPage()
        return group~=nil
    end

    search:SetScript("OnTextChanged",function(self)
        local value=(A.text(self:GetText()) or ""):lower()
        self:UpdateHint()
        if value==query then return end
        query=value
        lastRevision=nil
        for _,tab in ipairs(tabs) do tab.page=1 end
        setSelection(nil)
        pane:Refresh()
    end)
    search:SetScript("OnEscapePressed",function(self) self:SetText("");self:ClearFocus() end)
    search:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)

    function pane:Arrange(available)
        local paneHeight=self:GetHeight()
        if paneWidth==available and height==paneHeight then return end
        local tab=tabs[current]
        local anchor=firstVisible(tab)
        paneWidth,height=available,paneHeight
        local split=available>=830
        local detailWidth=split and math.min(385,math.floor(available*.38)) or available-2*inset
        local detailHeight=split and height-detailTop-16 or math.min(222,math.floor(height*.40)-10)
        width=available-2*inset-(split and detailWidth+16 or 0)
        stacked=not split
        search:SetWidth(width)
        search:ClearAllPoints()
        search:SetPoint("TOPLEFT",inset,-searchTop)
        local listTop=tabTop+tabHeight
        -- Same extent as the row rules (6 px in from the list edges), so the tab rule and the first row rule line up.
        tabRule:ClearAllPoints()
        tabRule:SetPoint("TOPLEFT",inset+6,-listTop)
        tabRule:SetWidth(width-12)
        rowTop,rowHeight=listTop+(stacked and 2 or listGap),stacked and 62 or 50
        local pagerBottom=split and 16 or detailHeight+26
        local footerTop=pagerBottom+pagerHeight
        detail:Arrange(split and available-detailWidth-inset or inset,split and detailTop or height-detailHeight-16,detailWidth,detailHeight)
        viewEntry:ClearAllPoints();viewEntry:SetPoint("BOTTOMRIGHT",detail,"BOTTOMRIGHT",-10,8)
        pageSize=math.max(0,math.floor((height-footerTop-footerGap-rowTop)/rowHeight))
        reveal(tab,selected and selected.key or (anchor and anchor.key))

        clearPresses()
        for index,row in ipairs(rows) do
            clearRowInput(row)
            arrangeRow(row,index)
        end
        local tabX=inset
        for _,button in ipairs(tabs) do
            P.HideTooltip(button)
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT",tabX,-tabTop)
            tabX=tabX+button:GetWidth()+6
        end
        prev:ClearAllPoints()
        prev:SetPoint("BOTTOMLEFT",inset,pagerBottom)
        pageLabel:ClearAllPoints()
        pageLabel:SetPoint("LEFT",prev,"RIGHT",0,0)
        nextPage:ClearAllPoints()
        nextPage:SetPoint("BOTTOMLEFT",inset+pagerHeight+pageLabel:GetWidth(),pagerBottom)
        empty:SetWidth(width-32)
        empty:ClearAllPoints()
        empty:SetPoint("TOPLEFT",inset+16,-(listTop+listGap+25))
        header:ClearAllPoints()
        header:SetPoint("TOPLEFT",inset,-(listTop+4))
        header:SetSize(width,22)
        if not stacked then cells(header,true) end
        self:PaintPage()
    end

    local elapsed=0
    pane:SetScript("OnUpdate",function(self,delta)
        elapsed=elapsed+delta
        if elapsed>=1 then elapsed=0; self:Refresh() end
    end)
    pane:SetScript("OnShow",function(self) self:Refresh() end)
    pane:SetScript("OnHide",function()
        paintPass=paintPass+1
        colorPass=colorPass+1
        search:ClearFocus()
        clearPresses()
        for _,tab in ipairs(tabs) do P.HideTooltip(tab) end
        for _,row in ipairs(rows) do clearRowInput(row) end
    end)
    return pane
end
