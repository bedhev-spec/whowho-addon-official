-- Group pane: the Group view of the Encounters page. It reads GroupStore and the address book; Clear list is its one write.
local P=WhowhoPreview
local L=P.L
local A=P.manual
local C=P.colors
local M=P.EncounterModel
local LM=P.LayoutMetrics
local D=P.GroupDetail
local label,clipped=P.EncounterDetail.label,P.EncounterDetail.clipped
local relativeTime=M.relativeTime
-- A group you are still in is current: its end is now. Without a clock the saved end stands.
local function endOf(group,now) return group.open==true and now or group.endAt end
local inset,tabHeight,listGap=24,28,6
-- The same rhythm as the encounter pane, one switch row lower.
local searchTop,tabTop=80+LM.switchRow,118+LM.switchRow
local slotHeight,indent,edgePad,actionSize,actionGap,chipWidth=44,30,12,28,8,84
local pagerHeight,footerGap=P.PagerHeight,8

-- The Blacklist / Group switch under the Encounters title; pick(view) is the shell's. Paint(view) marks the current one.
function P.CreateViewSwitch(parent,pick)
    local switch=CreateFrame("Frame",nil,parent)
    P.Paint(switch,C.controlBorder)
    local buttons,x={},1
    for _,item in ipairs({{"blacklist","Blacklist"},{"group","Group"}}) do
        local view=item[1]
        local button=P.Button(switch,L(item[2]),1,LM.switchHeight-2,function(self)
            if self:IsVisible() then pick(view) end
        end,"action")
        button:SetWidth(math.ceil(button.label:GetUnboundedStringWidth())+28)
        button:SetPoint("TOPLEFT",x,-1)
        P.BindPalette(button,P.UpdateButton)
        x=x+button:GetWidth()+1
        buttons[view]=button
    end
    switch:SetSize(x,LM.switchHeight)
    function switch:Paint(view)
        for key,button in pairs(buttons) do
            local on=key==view
            button.baseColor=on and C.copper or C.noteInset
            P.SetPaletteText(button.label,on and C.ink or C.body)
            P.UpdateButton(button)
        end
    end
    switch:Paint("blacklist")
    return switch
end

local function text(value) return type(value)=="string" and value~="" and P.DisplayText(value) or nil end

-- The members that can be shown: a name and a GUID.
local function membersOf(group)
    local list={}
    for _,m in ipairs(group.members) do
        if type(m)=="table" and type(m.guid)=="string" and type(m.name)=="string" then list[#list+1]=m end
    end
    return list
end

-- Instance names in the order they were entered.
local function playedNames(group)
    local names={}
    for _,line in ipairs(group.played) do
        local name=type(line)=="table" and text(line.name)
        if name then names[#names+1]=name end
    end
    return names
end

local function kindName(group) return L(group.kind=="raid" and "Raid" or "Party") end
local function playersText(n) return L(P.Plural(n,"%d player","%d players"),n) end

-- "friend" or "blacklist" when the player is saved (by name and GUID), else nil. A second true: the book holds
-- the name or the GUID under another entry (a renamed save), so the player is neither shown as saved nor addable.
local function savedAs(member)
    local store,region=A.store,A.region
    if not (store and region) then return nil end
    local record,issue=store.find(region,member.name,member.guid)
    local membership=record and record.membership
    return (membership=="friend" or membership=="blacklist") and membership or nil,issue=="conflict"
end

-- The three tab lists of lines: a band per group, then its members unless folded. A match unfolds its group.
-- shortcut: a group wider than one page continues on the next page without its band; no sticky band yet.
local function build(groups,now,query,folded)
    local lists={{},{},{}}
    for _,group in ipairs(groups) do
        local members=type(group.id)=="number" and membersOf(group) or {}
        local hit=query==""
        for _,m in ipairs(hit and {} or members) do
            local key=P.GuildBlacklistName.Key(m.name)
            if key and key:find(query,1,true) then hit=true; break end
        end
        if hit and #members>0 then
            local list=lists[M.tabAt(now,endOf(group,now))]
            local shut=folded[group.id]
            if shut==nil then shut=group.kind=="raid" end
            local open=query~="" or not shut
            list[#list+1]={key="g"..group.id,group=group,count=#members,open=open}
            if open then
                for _,m in ipairs(members) do
                    list[#list+1]={key="m"..group.id..":"..m.guid,group=group,member=m,count=#members}
                end
            end
        end
    end
    return lists
end

-- Builds the Group view: tabs, search, paged bands and members, detail and Clear list.
function P.CreateGroupPane(parent,blocked)
    local pane=CreateFrame("Frame",nil,parent)
    P.Paint(pane,C.panel)
    pane.header=P.PageHeader(pane,66)
    local title=label(pane,"Encounters","page")
    title:SetPoint("TOPLEFT",inset,-15); title:SetHeight(36); title:SetJustifyV("MIDDLE")
    local search=P.SearchField(pane,"Search players",160)
    local empty=label(pane,"","body",C.muted)
    empty:SetWordWrap(true)
    local tabRule=P.Rule(pane,inset,tabTop+tabHeight,inset)
    local tabs,slots,folded={},{},{}
    local current,query,selectedKey,hasGroups=1,"",nil,false
    local lastRegion,lastNow,lastEnded
    local stale=false -- a skipped refresh left the lists old
    local width,height,paneWidth,dockedWidth
    local rowTop,pageSize=0,0
    local detail,clear,pager

    -- Add friend / Add to Blacklist go through the shell's add flow; a saved player is never added twice.
    -- The recorded class and faction travel as menu-style evidence; no level, it goes stale.
    local function add(line,section)
        local member,store,region=line.member,A.store,A.region
        local saved,conflict=savedAs(member)
        if not store or not region or saved or conflict then pane:Refresh(); return end
        local s=P.GroupStore.active
        local row=s and s.player(region,member.guid)
        local evidence={region=region,name=member.name,guid=member.guid,source="Player menu",
            at=row and row.lastAt or line.group.endAt,class=type(member.class)=="string" and member.class or nil,
            faction=row and row.faction}
        P.Shell.OpenPlayerAdd(section,member.name,evidence,function() return A.store==store and A.region==region end,
            row and row.role)
    end

    -- A press is armed by a left press on the control and dropped by leaving it, hiding it or rebinding its slot.
    local function clearInput(frame)
        frame.armed=nil
        P.ResetButtonFeedback(frame)
        P.HideTooltip(frame)
    end
    local function trackPress(button)
        button:HookScript("OnMouseDown",function(self,key)
            if A.text(key)=="LeftButton" then self.armed=true end
        end)
        button:HookScript("OnLeave",function(self) self.armed=nil end)
    end
    -- The slot's entry when the click follows its own press and nothing blocks the pointer.
    local function pressed(button,slot)
        local armed,entry=button.armed,slot.entry
        button.armed=nil
        return armed and entry and button:IsVisible() and not blocked() and entry or nil
    end

    local function pageCount(tab) return M.pageCount(#tab.entries,pageSize) end
    local function reveal(tab,key) tab.page=M.pageOf(tab.entries,key,pageSize) or tab.page end
    local function pageBy(pages)
        if not pane:IsVisible() or blocked() then return end
        local tab=tabs[current]
        local page=math.max(1,math.min(pageCount(tab),tab.page+pages))
        if page==tab.page then return end
        tab.page,selectedKey=page,nil
        pane:PaintPage()
    end
    pager=P.Pager(pane,function(page) pageBy(page-tabs[current].page) end,blocked)
    pane:EnableMouseWheel(true)
    pane:SetScript("OnMouseWheel",function(_,delta)
        if delta~=0 then pageBy(delta>0 and -1 or 1) end
    end)

    for index,caption in ipairs(M.tabLabels) do
        local button=P.TextTab(pane,L(caption),tabHeight,function(self)
            if current==index or not self:IsVisible() or blocked() then return end
            current,selectedKey=index,nil
            pane:PaintPage()
        end,index==3 and L("Ended") or nil)
        button.entries,button.page={},1
        tabs[index]=button
    end

    detail=D.Create(pane,function(section)
        local line=selectedKey and pane:Selected()
        if line and not blocked() then add(line,section) end
    end)

    -- The confirmation of Clear list, built on first use: it needs the shell's scrim.
    local dialog
    local function confirmation()
        if dialog then return dialog end
        local S=P.Shell
        dialog=P.CreateDialog(parent,"WhowhoGroupClearDialog",S.scrim)
        dialog:SetSize(384,180)
        local heading=P.Label(dialog,L("Clear the Group list?"),"record",C.text)
        P.FontSize(heading,16)
        heading:SetPoint("TOP",0,-19); heading:SetSize(336,24); heading:SetJustifyH("CENTER"); heading:SetWordWrap(true)
        P.Rule(dialog,24,54,24)
        local message=P.Label(dialog,L("All groups and players are removed. Your Friends’ rows stay."),"body",C.text)
        message:SetPoint("TOP",0,-62); message:SetWidth(336); message:SetJustifyH("CENTER"); message:SetJustifyV("MIDDLE")
        message:SetWordWrap(true); message:SetNonSpaceWrap(true)
        message:SetHeight(0)
        local bodyHeight=math.max(48,math.ceil(message:GetStringHeight()))
        message:SetHeight(bodyHeight)
        dialog:SetHeight(132+bodyHeight)
        local cancel=P.Button(dialog,L("Cancel"),100,34,function() dialog:Hide() end)
        cancel:SetPoint("BOTTOM",-56,24)
        local confirm=P.Button(dialog,L("Clear list"),100,34,function()
            local target=dialog.target
            dialog:Hide()
            local s,region=P.GroupStore.active,A.region
            if target and s==target.store and region==target.region and s.clear(region) then
                P.Signals.emit("groupsChanged")
            end
        end,"Destructive")
        confirm:SetPoint("BOTTOM",56,24)
        P.RoundButton(confirm,true); P.RoundButton(cancel)
        P.ButtonIcon(confirm,"trash",16); P.FitButton(confirm)
        dialog:SetScript("OnShow",function() P.ClearTooltip(); S.filterMenu:Hide(); S.scrim:Show() end)
        dialog:SetScript("OnHide",function()
            dialog.target=nil
            if not S.editor or not S.editor.IsShown() then S.scrim:Hide() end
        end)
        -- A click outside, or hiding the window, closes it as the delete dialog does.
        S.scrim:HookScript("OnMouseDown",function() dialog:Hide() end)
        parent:HookScript("OnHide",function() dialog:Hide() end)
        return dialog
    end
    clear=P.Button(pane,L("Clear list"),120,30,function(self)
        if not self:IsVisible() or blocked() or not self:IsEnabled() then return end
        local box=confirmation()
        box.target={store=P.GroupStore.active,region=A.region}
        box:Show(); box:Raise()
    end)
    P.RoundButton(clear); P.FitButton(clear,0)

    -- One slot shows a band or a member: name, the "joined in" line, and the add buttons or the saved chip.
    local function createSlot(index)
        local slot=P.Button(pane,"",1,1,function(self)
            local entry=pressed(self,self)
            if not entry then return end
            if entry.member then
                selectedKey=entry.key
                pane:PaintPage()
            elseif query=="" then
                folded[entry.group.id]=entry.open
                pane:Refresh(entry.key)
            end
        end,"row")
        trackPress(slot)
        slot:HookScript("OnLeave",clearInput)
        slot:HookScript("OnHide",clearInput)
        slot:HookScript("OnEnter",function(self)
            if not self.entry or blocked() then return end
            local parts={}
            for _,field in ipairs(self.entry.member and {self.name,self.late} or {self.band.caption}) do
                if field:IsShown() and clipped(field,true) then parts[#parts+1]=field:GetText() end
            end
            if #parts>0 then P.ShowTooltip(self,table.concat(parts,"\n")) end
        end)
        slot.label:Hide()
        P.RosterRowChrome(slot)
        slot.selectedColor=C.friendSelected
        local band=P.SectionBand(slot)
        band:SetPoint("TOPLEFT",6,-8); band:SetPoint("BOTTOMRIGHT",-6,4)
        band:EnableMouse(false)
        slot.band=band
        slot.glyph=P.Glyph(band,"chevronRight",12,C.muted)
        slot.glyph:SetPoint("LEFT",8,0)
        band.count:Show()
        band.caption:ClearAllPoints()
        band.caption:SetPoint("LEFT",slot.glyph,"RIGHT",6,0); band.caption:SetPoint("RIGHT",band.count,"LEFT",-8,0)
        band.caption:SetWordWrap(false)
        P.SetPaletteText(band.caption,C.body)
        band.count:SetWordWrap(false)
        slot.name=label(slot,"","name",C.text)
        slot.late=label(slot,"","small",C.muted)
        for _,item in ipairs({{"addFriend","friends","Add friend","friend"},{"addList","blacklist","Add to Blacklist","blacklist"}}) do
            local button=P.Button(slot,"",actionSize,actionSize,function(self)
                local entry=pressed(self,slot)
                if entry and entry.member then add(entry,item[4]) end
            end,"action")
            P.ButtonIcon(button,item[2],16)
            P.Tooltip(button,L(item[3]))
            trackPress(button)
            button:HookScript("OnHide",clearInput)
            slot[item[1]]=button
        end
        slot.chip=D.chip(slot,chipWidth)
        slots[index]=slot
        return slot
    end

    local function arrangeSlot(slot,index)
        slot:ClearAllPoints()
        slot:SetPoint("TOPLEFT",inset,-rowTop-(index-1)*slotHeight)
        slot:SetSize(width,slotHeight)
        local nameWidth=math.max(0,width-indent-edgePad-chipWidth-actionGap)
        slot.name:SetSize(nameWidth,22)
        slot.late:ClearAllPoints(); slot.late:SetPoint("TOPLEFT",indent,-27); slot.late:SetSize(nameWidth,14)
        slot.addList:ClearAllPoints(); slot.addList:SetPoint("RIGHT",-edgePad,0)
        slot.addFriend:ClearAllPoints(); slot.addFriend:SetPoint("RIGHT",-edgePad-actionSize-actionGap,0)
        slot.chip:ClearAllPoints(); slot.chip:SetPoint("RIGHT",-edgePad,0)
    end

    local function bindBand(slot,entry)
        local group=entry.group
        local names=playedNames(group)
        local place=text(group.place) or L("Unknown")
        local caption=kindName(group).." · "..(#names>0 and table.concat(names,", ") or place)
        if #names>0 then caption=caption.." · "..L("Grouped in %s",place) end
        slot.band.caption:SetText(caption)
        slot.band.count:SetText(L("%s · %s",relativeTime(endOf(group,lastNow),lastNow),playersText(entry.count)))
        P.SetGlyph(slot.glyph,entry.open and "chevronDown" or "chevronRight")
    end

    local function bindMember(slot,entry)
        local member=entry.member
        local class=type(member.class)=="string" and member.class or nil
        slot.name:SetText(P.DisplayText(member.name))
        slot.name:SetTextColor(P.NameColor(nil,true,class))
        local joined=text(member.joinedIn)
        slot.late:SetText(joined and L("joined in %s",joined) or "")
        slot.late:SetShown(joined~=nil)
        slot.name:ClearAllPoints(); slot.name:SetPoint("TOPLEFT",indent,joined and -5 or -11)
        local saved,conflict=savedAs(member)
        slot.chip:SetShown(saved~=nil)
        slot.chip.caption:SetText(saved and L(saved=="friend" and "Friend" or "Blacklist") or "")
        for _,button in ipairs({slot.addFriend,slot.addList}) do
            button:SetShown(saved==nil and not conflict)
            P.SetEnabled(button,A.store~=nil)
        end
    end

    local function bind(slot,entry)
        if (slot.entry and slot.entry.key)~=(entry and entry.key) then
            clearInput(slot); clearInput(slot.addFriend); clearInput(slot.addList)
        end
        slot.entry=entry
        slot:SetShown(entry~=nil)
        if not entry then return end
        local band=entry.member==nil
        slot.band:SetShown(band); slot.rule:SetShown(not band)
        slot.background:SetAlpha(band and 0 or 1)
        for _,field in ipairs({slot.name,slot.late,slot.addFriend,slot.addList,slot.chip}) do field:SetShown(not band) end
        slot.selected=not band and entry.key==selectedKey
        slot.leadingEdge:SetShown(slot.selected)
        if band then bindBand(slot,entry) else bindMember(slot,entry) end
        P.UpdateButton(slot)
    end

    -- The selected member line of the current tab, or nil.
    function pane:Selected()
        for _,entry in ipairs(selectedKey and tabs[current].entries or {}) do
            if entry.key==selectedKey then return entry end
        end
    end

    -- The facts of one member for the detail pane.
    local function detailOf(line)
        local group,member=line.group,line.member
        local s,region=P.GroupStore.active,A.region
        local row=s and region and s.player(region,member.guid) or {}
        local class=type(member.class)=="string" and member.class or nil
        local parts={}
        local className=M.className(class)
        if className then parts[#parts+1]=className end
        local level=row.level
        if type(level)=="number" and level>=1 and level<=999 and level%1==0 then parts[#parts+1]=L("Level %d",level) end
        local faction=text(row.faction)
        if faction then parts[#parts+1]=L(faction) end
        local lines={
            L("Grouped in: %s · %s",text(member.joinedIn) or text(group.place) or L("Unknown"),relativeTime(endOf(group,lastNow),lastNow)),
            L("Group: %s · %s",kindName(group),playersText(line.count)),
        }
        local names=playedNames(group)
        for i=#names,1,-1 do lines[#lines+1]=L("Played in: %s",names[i]) end
        local saved,conflict=savedAs(member)
        return {key=line.key,name=P.DisplayText(member.name),color={P.NameColor(nil,true,class)},
            meta=table.concat(parts,"  ·  "),lines=lines,saved=saved,blocked=conflict,canAdd=A.store~=nil}
    end

    -- Binds the current page's lines to slots and refreshes tabs, pager, empty text and detail.
    function pane:PaintPage()
        if not width then return end
        local tab=tabs[current]
        local pages=pageCount(tab)
        tab.page=math.min(tab.page,pages)
        local first=(tab.page-1)*pageSize
        local visible=math.max(0,math.min(pageSize,#tab.entries-first))
        for index=#slots+1,visible do arrangeSlot(createSlot(index),index) end
        for index,slot in ipairs(slots) do bind(slot,index<=visible and tab.entries[first+index] or nil) end
        for _,button in ipairs(tabs) do
            button.selected=button==tab
            P.UpdateButton(button)
        end
        pager:SetPage(tab.page,pages)
        local line=self:Selected()
        if not line then selectedKey=nil end
        local emptyText=query~="" and "No matching players." or "Players you group with appear here."
        empty:SetText(L(emptyText))
        empty:SetShown(#tab.entries==0)
        detail:SetPrompt(#tab.entries==0 and emptyText or "Select a player to see details")
        detail:Display(line and detailOf(line) or nil)
        P.SetEnabled(clear,hasGroups and P.GroupStore.active~=nil)
    end

    -- Rebuilds the lines from the store; revealKey keeps that line's page (a folded band stays in view).
    function pane:Refresh(revealKey)
        local s,region=P.GroupStore.active,A.region
        local now=A.encounterLedger.now()
        local groups=s and region and s.usable(region) and s.groups(region) or {}
        local fresh=lastRegion~=region
        if fresh then
            lastRegion,folded,selectedKey=region,{},nil
            for _,tab in ipairs(tabs) do tab.page=1 end
        end
        local anchor=M.firstOnPage(tabs[current].entries,tabs[current].page,pageSize)
        local lists=build(groups,now,query,folded)
        for index,tab in ipairs(tabs) do tab.entries=lists[index] end
        if fresh then current=M.firstFilled(lists) end
        hasGroups=#groups>0
        lastNow,stale=now,false
        if lastEnded~=(now==nil) then
            lastEnded=now==nil
            tabs[3].label:SetText(L(lastEnded and "Ended" or M.tabLabels[3]))
        end
        reveal(tabs[current],revealKey or selectedKey or (anchor and anchor.key))
        self:PaintPage()
    end

    search:SetScript("OnTextChanged",function(self)
        local value=P.GuildBlacklistName.Key(A.text(self:GetText()) or "")
        self:UpdateHint()
        if value==query then return end
        query,selectedKey=value,nil
        for _,tab in ipairs(tabs) do tab.page=1 end
        pane:Refresh()
    end)
    search:SetScript("OnEscapePressed",function(self) self:SetText("");self:ClearFocus() end)
    search:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)

    -- Same split as the encounter pane: the detail docks at the right edge, or stacks under the list.
    function pane:Arrange(available)
        local paneHeight=self:GetHeight()
        local docked=P.Shell.DetailWidth()
        if paneWidth==available and height==paneHeight and dockedWidth==docked then return end
        local tab=tabs[current]
        local anchor=M.firstOnPage(tab.entries,tab.page,pageSize)
        paneWidth,height,dockedWidth=available,paneHeight,docked
        local split=available>=830
        local detailWidth=split and (docked>0 and docked or LM.intermediateDetailWidth) or available-2*inset
        local detailHeight=split and height or math.min(222,math.floor(height*.40)-10)
        width=available-2*inset-(split and detailWidth or 0)
        search:SetWidth(width)
        search:ClearAllPoints(); search:SetPoint("TOPLEFT",inset,-searchTop)
        local listTop=tabTop+tabHeight
        tabRule:ClearAllPoints(); tabRule:SetPoint("TOPLEFT",inset+6,-listTop); tabRule:SetWidth(width-12)
        rowTop=listTop+listGap
        local pagerBottom=split and 16 or detailHeight+26
        detail:Arrange(split and available-detailWidth or inset,split and 0 or height-detailHeight-16,detailWidth,detailHeight,split)
        pageSize=math.max(0,math.floor((height-pagerBottom-pagerHeight-footerGap-rowTop)/slotHeight))
        reveal(tab,selectedKey or (anchor and anchor.key))
        for index,slot in ipairs(slots) do
            clearInput(slot)
            arrangeSlot(slot,index)
        end
        local tabX=inset
        for _,button in ipairs(tabs) do
            P.HideTooltip(button)
            button:ClearAllPoints(); button:SetPoint("TOPLEFT",tabX,-tabTop)
            tabX=tabX+button:GetWidth()+6
        end
        pager:Place(inset,pagerBottom)
        clear:ClearAllPoints(); clear:SetPoint("BOTTOMRIGHT",pane,"BOTTOMLEFT",inset+width,pagerBottom-4)
        empty:SetWidth(width-32)
        empty:ClearAllPoints(); empty:SetPoint("TOPLEFT",inset+16,-(listTop+listGap+25))
        self:PaintPage()
    end

    -- Time moves the tabs and the ages: rebuild when the minute turns (a missing clock only once).
    local elapsed=0
    function pane:MarkStale() stale=true end
    local refreshPage=P.Signals.guard(function(self)
        local now=A.encounterLedger.now()
        local same=(now==nil)==(lastNow==nil) and (now==nil or math.floor(now/60)==math.floor(lastNow/60))
        if stale or not same then self:Refresh() end
    end)
    pane:SetScript("OnUpdate",function(self,delta)
        elapsed=elapsed+delta
        if elapsed>=1 then elapsed=0; refreshPage(self) end
    end)
    pane:SetScript("OnShow",function(self) self:Refresh() end)
    pane:SetScript("OnHide",function()
        search:ClearFocus()
        for _,tab in ipairs(tabs) do P.HideTooltip(tab) end
        for _,slot in ipairs(slots) do
            clearInput(slot); clearInput(slot.addFriend); clearInput(slot.addList)
        end
    end)
    return pane
end
