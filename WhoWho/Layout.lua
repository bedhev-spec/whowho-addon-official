local P=WhowhoPreview
local L=P.L
local S=P.Shell
local D=P.LayoutMetrics
local function at(widget,x,y)
    widget:ClearAllPoints(); widget:SetPoint("TOPLEFT",x,-y)
end
-- headerTop is the list header's row inset, so the detail name shares the page title's band.
local headerTop,headerHeight,actionInset=15,36,12
local rowTop,rowPitch=150,D.rowHeight
-- Friends columns, right to left: actions (invite starts 114 px in), a 16 px gap, Status, Role. The name keeps the rest.
local roleWidth,minStatusWidth,columnGap,actionsEdge,minNameWidth=84,104,8,130,120
local statusRuler
-- The Status column fits the widest caption in the current language (French "Aperçu en ligne" outgrows 104 px).
local function statusColumnWidth()
    statusRuler=statusRuler or P.Label(S.list,"","body")
    local widest=minStatusWidth
    for _,caption in ipairs(P.RosterModel.presenceChoices) do
        statusRuler:SetText(L(caption))
        widest=math.max(widest,math.ceil(statusRuler:GetUnboundedStringWidth()))
    end
    statusRuler:SetText("")
    return widest
end
local function friendColumns(rowWidth,nameX)
    local statusLeft=rowWidth-actionsEdge-statusColumnWidth()
    local roleLeft=statusLeft-columnGap-roleWidth
    return roleLeft,statusLeft,roleLeft-columnGap-nameX
end
-- Narrow lists fold Role and Status into the sub-line (plan: Fixed columns would leave the name about 38 px at 480).
local function compactRows(width)
    local _,_,nameWidth=friendColumns(width-36,52)
    return nameWidth<minNameWidth
end
local arrangedWidth,arrangedStacked,arrangedFavoriteInset,arrangedSection,arrangedCompact
local headerWidth,headerSection
local function arrangeFacetLinks(top)
    S.facetLayoutHidden=not S.list:IsVisible()
    local x=0
    local available=S.list:GetWidth()-48
    local active=S.classFilter or S.section~="blacklist" and (S.roleFilter or S.statusFilter)
    -- Shown before measuring: a hidden label may report no width.
    S.resetFacets:SetShown(active~=nil and active~=false)
    S.resetFacets:SetWidth(math.ceil(S.resetFacets.label:GetUnboundedStringWidth())+10)
    local reserve=active and S.resetFacets:GetWidth()+6 or 0
    local keys=S.section=="blacklist" and {"classFilter"} or {"roleFilter","classFilter","statusFilter"}
    for _,key in ipairs(keys) do
        local link=S.facetLinks[key]
        local width=math.min(available-30,math.ceil(link.label:GetUnboundedStringWidth())+25)
        if x+width+(key==keys[#keys] and reserve or 0)>available then x=0; top=top+26 end
        link:SetWidth(width); link.facetOffset=x
        at(link,24+x,top); x=x+width
    end
    at(S.resetFacets,24+x+6,top)
    return top+28
end
function S.RosterRowCount()
    local width=S.list:GetWidth()
    S.compactRows=S.section=="friend" and compactRows(width)
    local guild=S.section=="guildBlacklist"
    local blacklist=guild or S.section=="blacklist"
    if width~=headerWidth or S.section~=headerSection or S.facetLayoutDirty then
        headerWidth,headerSection=width,S.section
        S.facetLayoutDirty=false
        arrangedWidth=nil
        local titleWidth=math.ceil(S.pageTitle:GetUnboundedStringWidth())+2
        S.pageTitle:SetWidth(blacklist and math.min(titleWidth,width-200) or 0)
        S.pageTitle:SetWordWrap(blacklist==true)
        S.pageTitle:SetHeight(0)
        local titleHeight=math.max(headerHeight,math.ceil(S.pageTitle:GetStringHeight()))
        S.pageTitle:SetHeight(titleHeight)
        S.pageTitle:SetJustifyV("MIDDLE")
        local rowInset=headerTop
        at(S.pageTitle,24,rowInset)
        S.addButton:ClearAllPoints()
        S.addButton:SetPoint("TOPRIGHT",-24,-rowInset-(titleHeight-S.addButton:GetHeight())/2)
        local bandHeight=titleHeight+2*rowInset
        local searchTop=bandHeight+14
        local inline=S.facetLinks and (S.section=="friend" or S.section=="blacklist")
        if inline and S.section=="friend" then
            S.refreshButton:ClearAllPoints()
            if width>=470 then
                S.refreshButton:SetPoint("RIGHT",S.addButton,"LEFT",-8,0)
            else
                at(S.refreshButton,24,rowInset+titleHeight+6)
                bandHeight=rowInset+titleHeight+6+S.refreshButton:GetHeight()+4
                searchTop=bandHeight+14
            end
        end
        if guild and S.guildPeers:IsShown() then
            at(S.guildPeers,24,searchTop)
            searchTop=searchTop+math.max(16,math.ceil(S.guildPeers:GetStringHeight()))+10
        end
        S.rosterHeader:SetHeight(bandHeight)
        at(S.searchBox,24,searchTop)
        S.filterToggle:ClearAllPoints(); S.filterToggle:SetPoint("TOPRIGHT",-24,-searchTop)
        local sortTop=searchTop+40
        S.filterMenu:ClearAllPoints()
        if inline then
            sortTop=arrangeFacetLinks(searchTop+38)
            local link=S.facetLinks[S.section=="blacklist" and "classFilter" or S.filterFacet]
            S.ArrangeFilterChoices()
            S.filterMenu:SetPoint("TOPLEFT",link,"BOTTOMLEFT",-link.facetOffset,0)
        else
            S.filterMenu:SetPoint("TOPRIGHT",S.filterToggle,"BOTTOMRIGHT",0,0)
        end
        at(S.sortButton,32,sortTop)
        rowTop=sortTop+32
        S.rosterRule:ClearAllPoints()
        S.rosterRule:SetPoint("TOPLEFT",24,-rowTop+1)
        S.rosterRule:SetPoint("TOPRIGHT",-24,-rowTop+1)
        at(S.emptyLabel,40,rowTop+25)
        at(S.clearSearch,40,rowTop+65)
        at(S.clearFilters,170,rowTop+65)
    end
    -- Bottom edge of the row area; the pager (24 px, 8 px from the bottom) and the count sit below it.
    S.rowsBottom=S.list:GetHeight()-(P.PagerHeight+16)
    return math.min(#S.rows,math.floor((S.rowsBottom-rowTop)/rowPitch))
end

function S.PlacePager()
    S.pager:Place(S.list:GetWidth()-24-2*P.PagerHeight-S.pager.label:GetWidth(),8)
end

-- countWidth is the measured width of the plain count text; it decides whether the count drops below the title.
function S.ArrangeRoster(countWidth)
    local width=S.list:GetWidth()
    local guild=S.section=="guildBlacklist"
    local blacklist=guild or S.section=="blacklist"
    local compactCount=width<490 or (blacklist and width-200-S.pageTitle:GetWidth()<(countWidth or 128)+16)
    local favoriteInset=S.section=="friend" and 30 or 0
    local compact=S.section=="friend" and compactRows(width)
    if width==arrangedWidth and compact==arrangedStacked and favoriteInset==arrangedFavoriteInset
        and S.section==arrangedSection and compactCount==arrangedCompact then
        return compact,compactCount
    end
    arrangedWidth,arrangedStacked,arrangedFavoriteInset=width,compact,favoriteInset
    arrangedSection,arrangedCompact=S.section,compactCount
    S.PlacePager()
    S.searchBox:SetWidth(width-((guild or S.facetLinks) and 48 or 184))
    S.searchBox:SetTextInsets(36,blacklist and 34 or 12,4,4)
    S.emptyLabel:SetWidth(width-80); S.emptyLabel:SetWordWrap(true)
    local rowWidth,nameX=width-36,22+favoriteInset
    local roleLeft,statusLeft,columnName=friendColumns(rowWidth,nameX)
    at(S.columnRole,18+roleLeft,rowTop-27); S.columnRole:SetShown(not compact and not blacklist)
    at(S.columnPresence,18+statusLeft,rowTop-27); S.columnPresence:SetShown(not compact and not blacklist)
    local nameWidth=columnName
    if guild then nameWidth=rowWidth-50-nameX
    elseif blacklist or compact then nameWidth=rowWidth-122-nameX end
    S.count:ClearAllPoints()
    if compactCount and not (S.facetLinks and S.section=="friend") then S.count:SetPoint("BOTTOMLEFT",24,actionInset)
    elseif S.facetLinks and S.section=="friend" and width<470 then S.count:SetPoint("LEFT",S.refreshButton,"RIGHT",10,0)
    else S.count:SetPoint("LEFT",S.pageTitle,"RIGHT",16,0) end
    for _,row in ipairs(S.rows) do
        row:SetSize(rowWidth,rowPitch)
        row.name:SetWidth(nameWidth); row.note:SetWidth(nameWidth); row.subWidth=nameWidth
        at(row.name,nameX,9)
        at(row.note,nameX,32)
        local columns=not blacklist and not compact
        row.role:SetShown(columns); row.status:SetShown(not blacklist)
        -- Role text leaves 20 px on its left for the role icon.
        row.role:ClearAllPoints(); row.role:SetPoint("LEFT",roleLeft+20,0); row.role:SetWidth(roleWidth-20)
        row.status:ClearAllPoints(); row.status:SetHeight(24)
        row.status:SetPoint("LEFT",statusLeft,0)
        row.status:SetPoint("RIGHT",row.inviteButton,"LEFT",-16,0)
    end
    return compact,compactCount
end

-- Both bands plus the gap (22+8+22) fit the one row Refresh reserves for them.
local bandGap=8
local function placeBand(band,caption,count,y)
    band:SetCaption(L(caption)); band:SetCount(count)
    band:SetWidth(S.list:GetWidth()-36); at(band,18,y)
    return y+P.SectionBandHeight
end
-- Favorites and Other friends bands with their counts; total is the filtered list length.
function S.ArrangeFavoriteRows(count, visibleRows, total)
    if not S.favoriteBand then return end
    local y=rowTop
    S.otherFriendsBand:Hide()
    S.favoriteBand:SetShown(count>0)
    local boundary=count-S.offset
    if count>0 then
        if boundary>0 then y=placeBand(S.favoriteBand,"Favorites",count,y)
        else y=placeBand(S.favoriteBand,"Other friends",total-count,y) end
    end
    for i,row in ipairs(S.rows) do
        if count>0 and i==boundary+1 and i>1 and i<=visibleRows and S.filtered[S.offset+i] then
            y=placeBand(S.otherFriendsBand,"Other friends",total-count,y+bandGap)
            S.otherFriendsBand:Show()
        end
        at(row,18,y)
        y=y+rowPitch
    end
end

local function textViewport(view,label,width,height)
    local textHeight=math.max(1,math.ceil(label:GetStringHeight()))
    view:SetSize(width,height)
    view.content:SetSize(width,math.max(textHeight,height))
    local limit=math.max(0,textHeight-height)
    view:EnableMouseWheel(limit>0)
    if view:GetVerticalScroll()>limit then view:SetVerticalScroll(limit) end
end

local function detailRule(line,y)
    line:ClearAllPoints(); line:SetPoint("TOPLEFT",25,-y); line:SetPoint("TOPRIGHT",-25,-y)
end

-- Edit and Move: 24 px icons, 4 px apart, 12 px under the meta line and 8 px above what follows. Hidden on guild pages.
local function arrangeToolbar(x,y)
    local edit,move=S.editButton,S.moveButton
    if not edit:IsShown() then return y+6 end
    at(edit,x,y+12)
    if move then move:ClearAllPoints(); move:SetPoint("LEFT",edit,"RIGHT",4,0) end
    return y+12+edit:GetHeight()+8
end

-- Friends row: 6 px pad, muted label left, value right, a dotted rule under the full width. The value keeps `reserve` px free for a button.
-- Returns the content height; the row takes that plus 12 px of pad and the 1 px rule.
local rowPad,labelGap=6,8
local function leaderRow(d,label,value,y,width,reserve)
    local right=25+width-reserve
    local labelWidth=math.ceil(label:GetUnboundedStringWidth())
    value:SetWordWrap(true); value:SetJustifyH("RIGHT"); value:SetWidth(0)
    local valueWidth=math.max(1,math.min(math.ceil(value:GetUnboundedStringWidth()),right-25-labelWidth-labelGap))
    value:SetWidth(valueWidth)
    local valueHeight=math.ceil(value:GetStringHeight())
    local labelHeight=math.ceil(label:GetStringHeight())
    local content=math.max(20,valueHeight)
    at(label,25,y+rowPad+math.floor((20-labelHeight)/2))
    at(value,right-valueWidth,y+rowPad+math.max(0,math.floor((content-valueHeight)/2)))
    if S.selected then d.leaders.Add(25,y+2*rowPad+content,width,false) end
    return content
end

-- Friends note, no text: a dashed box with its prompt and Add note.
local function arrangeEmptyNote(d,width,top,height)
    local dashes=d.boxDashes
    dashes.Add(25,top,width,false); dashes.Add(25,top+height-1,width,false)
    dashes.Add(25,top,height,true); dashes.Add(25+width-1,top,height,true)
    d.emptyNote:SetWidth(width); d.emptyNote:Show()
    local labelHeight=math.ceil(d.emptyNote:GetStringHeight())
    local start=top+math.max(4,math.floor((height-labelHeight-8-S.addNote:GetHeight())/2))
    at(d.emptyNote,25,start)
    at(S.addNote,25+math.floor((width-S.addNote:GetWidth())/2),start+labelHeight+8); S.addNote:Show()
end

local function arrangeManualDetail(d,width,nameY,nameHeight)
    local friends=S.section=="friend"
    local guild=S.section=="guildBlacklist"
    local y=nameY+nameHeight+6
    d.leaders.Begin(); d.boxDashes.Begin()
    d.emptyNote:Hide(); S.addNote:Hide(); d.noteCount:Hide()
    at(d.meta,25,y)
    y=y+math.max(d.meta:GetStringHeight(),friends and d.role:GetStringHeight() or 0)
    y=arrangeToolbar(25,y)
    if friends and d.affiliation:IsShown() then
        d.affiliation:SetWidth(width); d.affiliation:SetWordWrap(true)
        at(d.affiliation,25,y)
        y=y+d.affiliation:GetStringHeight()+5
    end
    detailRule(d.rule1,y+5)
    y=y+(friends and 8 or 18)
    if friends then
        d.reasonChips.Hide()
        -- Check status sits 6 px after the Status value, at the right edge.
        local rowHeight=leaderRow(d,d.heading,d.current,y,width,26)
        at(S.checkStatus,25+width-S.checkStatus:GetWidth(),y+rowPad+math.floor((rowHeight-S.checkStatus:GetHeight())/2))
        y=y+rowHeight+2*rowPad+1
        y=y+leaderRow(d,d.observationLabel,d.observation,y,width,0)+2*rowPad+1
        y=y+leaderRow(d,d.attemptLabel,d.attempt,y,width,0)+2*rowPad+1+14
    else
        at(d.reasonLabel,25,y)
        y=y+d.reasonLabel:GetStringHeight()+5
        d.reasons:SetWidth(width)
        local chips=d.reasonLabels
        d.reasonView:SetShown(d.reasonLabel:IsShown() and not chips)
        if chips then
            y=d.reasonChips.Set(chips,width,y,25)+14
        else
            d.reasonChips.Hide()
            local height=math.max(1,math.min(80,math.ceil(d.reasons:GetStringHeight())))
            at(d.reasonView,25,y); textViewport(d.reasonView,d.reasons,width,height)
            y=y+height+14
        end
    end
    local inset=S.selected~=nil
    d.noteEdge:SetShown(inset); d.noteFill:SetShown(inset)
    local bar=d.noteView.scrollbar
    -- No footer buttons: the note runs to the pane bottom, or to the saved-outside notice.
    local footer=S.savedOutside and 479 or D.paneHeight-actionInset
    at(S.savedNotice,24,485)
    S.returnResults:ClearAllPoints(); S.returnResults:SetPoint("BOTTOMLEFT",24,70)
    detailRule(d.rule2,footer); d.rule2:SetShown(inset and not guild and S.savedOutside==true)
    if not inset then d.noteLabel:Hide(); d.noteView:Hide(); bar:Hide(); return end
    d.noteLabel:Show(); d.noteView:Show()
    local noteWidth=width-26
    local noteY,height,boxTop,boxHeight
    if friends then
        -- Caption and count above a box that runs to the footer.
        local has=S.selected.note and S.selected.note~=""
        at(d.noteLabel,25,y)
        if has then
            d.noteCount:ClearAllPoints(); d.noteCount:SetPoint("TOPRIGHT",S.details,"TOPLEFT",25+width,-y); d.noteCount:Show()
        end
        boxTop=y+math.ceil(d.noteLabel:GetStringHeight())+5
        boxHeight=footer-8-boxTop
        noteY,height=boxTop+7,math.max(20,boxHeight-14)
        if not has then
            d.noteEdge:Hide(); d.noteFill:Hide(); d.noteView:Hide(); bar:Hide()
            arrangeEmptyNote(d,width,boxTop,boxHeight)
            return
        end
        d.note:SetWidth(noteWidth)
    else
        noteY=y+12+d.noteLabel:GetStringHeight()+7
        local remaining=footer-noteY-17
        d.affiliation:SetWidth(width); d.affiliation:SetWordWrap(true)
        d.observation:SetWidth(width); d.observation:SetWordWrap(true)
        if d.observation:IsShown() then remaining=remaining-d.observation:GetStringHeight()-d.observationLabel:GetStringHeight()-18 end
        if d.affiliation:IsShown() then remaining=remaining-d.affiliation:GetStringHeight()-d.factionLabel:GetStringHeight()-18 end
        d.note:SetWidth(noteWidth)
        height=math.max(20,math.min(remaining,math.ceil(d.note:GetStringHeight())+2))
        at(d.noteLabel,38,y+12)
        boxTop,boxHeight=y,noteY-y+height+10
    end
    local overflow=math.ceil(d.note:GetStringHeight())>height
    if overflow then noteWidth=noteWidth-14; d.note:SetWidth(noteWidth) end
    at(d.noteView,38,noteY)
    textViewport(d.noteView,d.note,noteWidth,height)
    at(d.noteEdge,25,boxTop); d.noteEdge:SetSize(width,boxHeight)
    if overflow then
        local contentHeight=math.ceil(d.note:GetStringHeight())
        at(bar,25+width-17,noteY); bar:SetHeight(height)
        bar:GetThumbTexture():SetSize(6,math.max(12,height*height/contentHeight))
        local offset=d.noteView:GetVerticalScroll()
        bar:SetMinMaxValues(0,contentHeight-height); bar:SetValue(offset)
    end
    bar:SetShown(overflow)
    if not friends then
        y=noteY+height+22
        if d.observation:IsShown() then
            at(d.observationLabel,25,y); y=y+d.observationLabel:GetStringHeight()+4
            at(d.observation,25,y); y=y+d.observation:GetStringHeight()+12
        end
        if d.affiliation:IsShown() then
            at(d.factionLabel,25,y); at(d.affiliation,25,y+d.factionLabel:GetStringHeight()+4)
        end
    end
end

function S.ArrangeRecordText()
    local d=S.detail
    local width=S.details:GetWidth()-50
    local shift=S.layoutMode=="compact" and 53 or 0
    local nameWidth=width
    d.name:SetWidth(nameWidth)
    d.prompt:SetWidth(width); at(d.prompt,25,23+shift) -- its first line centres on the title
    local nameHeight=math.max(1,math.min(57,math.ceil(d.name:GetStringHeight())))
    d.name:SetWidth(0); local lineHeight=math.ceil(d.name:GetStringHeight()); d.name:SetWidth(nameWidth)
    -- The first line centres like the title, then drops by the baseline gap of the smaller font (about .3 em).
    local _,titleSize=S.pageTitle:GetFont(); local _,nameSize=d.name:GetFont()
    local nameY=headerTop+shift+math.max(0,(headerHeight-lineHeight)/2)+(titleSize-nameSize)*.3
    at(d.nameView,25,nameY); textViewport(d.nameView,d.name,nameWidth,nameHeight)
    S.blacklistDetailsBackground:SetShown(true); S.detailsPaper:SetShown(false)
    arrangeManualDetail(d,width,nameY,nameHeight)
end

-- Right-hand pane width of the current layout: the roster detail and the Settings pane. None in compact.
function S.DetailWidth()
    return S.layoutMode=="wide" and D.wideDetailWidth or S.layoutMode=="intermediate" and D.intermediateDetailWidth or 0
end

function S.Layout()
    if not S.window then return end
    S.layoutViewportWidth,S.layoutViewportHeight=UIParent:GetWidth(),UIParent:GetHeight()
    local width=math.max(D.minimumWidth,math.min(D.windowWidth,(UIParent:GetWidth()-D.viewportMargin)/(P.db.scale or 1)))
    local navWidth=width<1132 and D.compactNavWidth or D.wideNavWidth
    local inset=D.frameInset
    local available=width-navWidth-2*inset
    S.layoutMode=width<952 and "compact" or width<1132 and "intermediate" or "wide"
    local compact=S.layoutMode=="compact"
    S.window:SetSize(width,D.windowHeight); at(S.navFrame,inset,D.headerHeight); S.navFrame:SetSize(navWidth,D.paneHeight)
    S.ResetFooter()
    S.footer:SetWidth(width-48); S.footer:SetWordWrap(false)
    at(S.footer,24,689)
    if S.refreshStatus then S.refreshStatus:SetWidth(width-48) end
    local narrow=navWidth==D.compactNavWidth
    local defaultHeight=narrow and 48 or 40
    -- A button with a compact caption may grow taller; later buttons shift down by the growth.
    local heights={}
    for key,button in pairs(S.nav) do
        heights[key]=defaultHeight
        if button.compactCaption then
            local text=L(narrow and button.compactCaption or button.caption)
            button.label:SetText(text)
            button.label:SetWidth(narrow and 72 or 105)
            button.label:SetWordWrap(true)
            local role=narrow and (button.selected and "compactSelected" or "compactNav")
                or (button.selected and "action" or "nav")
            P.Type(button.label,role)
            local padding=narrow and 27 or 4
            -- A one-line compact caption keeps the standard height.
            if not narrow or text:find("\n",1,true) then
                heights[key]=math.max(narrow and 60 or defaultHeight,padding+math.ceil(button.label:GetStringHeight()))
            end
        end
    end
    for key,button in pairs(S.nav) do
        local extraSpace=0
        for other,o in pairs(S.nav) do
            if o.index<button.index then extraSpace=extraSpace+heights[other]-defaultHeight end
        end
        button:SetSize(narrow and 72 or 160,heights[key])
        at(button,narrow and 4 or 12,32+(button.index-1)*(narrow and 52 or 50)+extraSpace)
        if not button.compactCaption then
            button.label:SetWidth(narrow and navWidth or 105)
            button.label:SetWordWrap(true)
        end
        button.icon:ClearAllPoints(); button.label:ClearAllPoints()
        if narrow then
            button.icon:SetPoint("TOP",0,-2); button.label:SetPoint("BOTTOM",0,3); button.label:SetJustifyH("CENTER")
        else
            button.icon:SetPoint("LEFT",15,0); button.label:SetPoint("LEFT",48,0); button.label:SetJustifyH("LEFT")
        end
    end
    local detailWidth=S.DetailWidth()
    local listWidth=compact and available or available-detailWidth
    at(S.list,inset+navWidth,D.headerHeight); S.list:SetSize(listWidth,D.paneHeight)

    if not S.facetLinks then
        S.refreshButton:ClearAllPoints(); S.refreshButton:SetPoint("BOTTOMRIGHT",-24,actionInset)
    end
    at(S.details,inset+(compact and navWidth or navWidth+listWidth),D.headerHeight)
    S.details:SetSize(compact and available or detailWidth,D.paneHeight); S.ArrangeRecordText()
    at(S.backButton,24,24)
    for _,pane in ipairs({S.settings,S.encounters,S.achievements}) do
        at(pane,inset+navWidth,D.headerHeight); pane:SetSize(available,D.paneHeight); pane:Arrange(available)
    end
    if S.filtered then S.Refresh() end
end
