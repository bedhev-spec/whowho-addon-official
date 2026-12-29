local P=WhowhoPreview
local L=P.L
local S=P.Shell
local D=P.LayoutMetrics
local function at(widget,x,y)
    widget:ClearAllPoints(); widget:SetPoint("TOPLEFT",x,-y)
end
local headerTop,headerHeight,actionInset=P.RecordDetail.headerTop,P.RecordDetail.headerHeight,P.RecordDetail.actionInset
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
    local active=S.classFilter or S.section~="blacklist" and not S.live and (S.roleFilter or S.statusFilter)
    -- Shown before measuring: a hidden label may report no width.
    S.resetFacets:SetShown(active~=nil and active~=false)
    S.resetFacets:SetWidth(math.ceil(S.resetFacets.label:GetUnboundedStringWidth())+10)
    local reserve=active and S.resetFacets:GetWidth()+6 or 0
    local keys=(S.section=="blacklist" or S.live) and {"classFilter"} or {"roleFilter","classFilter","statusFilter"}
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
        -- The Guild view switch (placed by Shell) takes its own line when the list is too narrow for it beside Add entry.
        if guild and S.guildSwitch and width<D.guildSwitchMin then searchTop=searchTop+D.switchHeight+10 end
        if guild and S.guildPeers:IsShown() then
            at(S.guildPeers,24,searchTop)
            searchTop=searchTop+math.max(16,math.ceil(S.guildPeers:GetStringHeight()))+10
        end
        S.rosterHeader:SetHeight(bandHeight)
        -- The Friends segment: left of Refresh where the title band has room, else on its own line under it.
        local switch=S.friendsSwitch
        if switch:IsShown() then
            switch:ClearAllPoints()
            if width>=680 then switch:SetPoint("RIGHT",S.refreshButton,"LEFT",-12,0)
            else at(switch,24,searchTop); searchTop=searchTop+D.switchHeight+10 end
        end
        at(S.searchBox,24,searchTop)
        S.filterToggle:ClearAllPoints(); S.filterToggle:SetPoint("TOPRIGHT",-24,-searchTop)
        local sortTop=searchTop+40
        S.filterMenu:ClearAllPoints()
        if inline then
            sortTop=arrangeFacetLinks(searchTop+38)
            local link=S.facetLinks[(S.section=="blacklist" or S.live) and "classFilter" or S.filterFacet]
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
    at(S.columnRole,18+roleLeft,rowTop-27)
    S.columnRole:SetShown(not compact and not blacklist and S.listView~="battlenet")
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
        at(row.name,nameX,D.rowNameTop)
        at(row.note,nameX,D.rowNoteTop)
        local columns=not blacklist and not compact
        -- A Battle.net row's sub-line also takes the empty Role column.
        row.roleRoom=columns and roleWidth+columnGap or 0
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
-- Favorites and Other friends bands with their counts; total is the filtered list length, all the page total.
function S.ArrangeFavoriteRows(count, visibleRows, total, all)
    if not S.favoriteBand then return end
    local y=rowTop
    S.otherFriendsBand:Hide()
    S.favoriteBand:SetShown(count>0)
    S.rosterRule:SetShown(count<=0 and all>0) -- the band has its own top edge; no rule over an empty page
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


-- Right-hand pane width of the current layout: the roster detail and the Settings pane. None in compact.
function S.DetailWidth()
    return S.layoutMode=="wide" and D.wideDetailWidth or S.layoutMode=="intermediate" and D.intermediateDetailWidth or 0
end

function S.Layout()
    if not S.window then return end
    S.layoutViewportWidth,S.layoutViewportHeight=UIParent:GetWidth(),UIParent:GetHeight()
    local width=math.max(D.minimumWidth,math.min(D.windowWidth,(UIParent:GetWidth()-D.viewportMargin)/P.EffectiveScale()))
    local navWidth=width<1132 and D.compactNavWidth or D.wideNavWidth
    local inset=D.frameInset
    local available=width-navWidth-2*inset
    S.layoutMode=width<952 and "compact" or width<1132 and "intermediate" or "wide"
    local compact=S.layoutMode=="compact"
    S.window:SetSize(width,D.windowHeight); at(S.navFrame,inset,D.headerHeight); S.navFrame:SetSize(navWidth,D.paneHeight)
    S.ResetFooter()
    S.footer:SetWidth(width-48); S.footer:SetWordWrap(false)
    at(S.footer,24,D.footerTop())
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
        at(button,narrow and 4 or 12,D.navTop+(button.index-1)*(narrow and 52 or 50)+extraSpace)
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
    for _,pane in ipairs({S.settings,S.encounters,S.achievements,S.leaderboard}) do
        at(pane,inset+navWidth,D.headerHeight); pane:SetSize(available,D.paneHeight); pane:Arrange(available)
    end
    if S.filtered then S.Refresh() end
end
local function finite(value)
    return type(value)=="number" and value==value and value~=math.huge and value~=-math.huge
end
function P.ScaleLimits()
    local maximum=1.5
    local width,height=UIParent:GetWidth(),UIParent:GetHeight()
    if finite(width) and finite(height) and width>0 and height>0 then
        maximum=math.max(0.1,math.min(maximum,(width-D.viewportMargin)/D.minimumWidth,(height-D.viewportMargin)/D.windowHeight))
    end
    return math.min(0.5,maximum),maximum
end
-- absolute: the slider's fixed range, for the saved choice; otherwise the current viewport's range.
local function clampScale(value,absolute)
    local low,high=0.5,1.5
    if not absolute then low,high=P.ScaleLimits() end
    return math.max(low,math.min(high,finite(value) and value or 1))
end
-- P.Init sanitizes the saved scale in a boot step, once P.db exists.
P.ClampScale=clampScale
-- P.db.scale is the user's choice; this is what the window shows on the current viewport.
function P.EffectiveScale() return clampScale(P.db.scale) end
-- Applies the effective scale to the window without touching the saved choice.
function P.ApplyScale()
    local value=P.EffectiveScale()
    local shell=P.Shell
    if shell.window then
        local changed=shell.appliedScale~=value
        if changed then shell.appliedScale=value; shell.window:SetScale(value) end
        if changed or shell.layoutViewportWidth~=UIParent:GetWidth() or shell.layoutViewportHeight~=UIParent:GetHeight() then shell.Layout() end
        shell.settings:SyncScale(value)
    end
end
-- Stores the user's choice (slider only) and applies it.
function P.SetScale(value)
    P.db.scale=clampScale(value,true)
    P.ApplyScale()
end
