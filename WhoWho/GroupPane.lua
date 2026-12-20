-- Group pane: the PvE and PvP group views of the Encounters page (one pane each). They read GroupStore and the address book; Clear list is their one write.
local P=WhowhoPreview
local L=P.L
local A=P.manual
local C=P.colors
local M=P.EncounterModel
local LM=P.LayoutMetrics
local D=P.GroupDetail
local label,clipped=P.EncounterDetail.label,P.EncounterDetail.clipped
local relativeTime=M.relativeTime
local G=P.GroupModel
local endOf=G.endOf
local inset,tabHeight,listGap=24,28,6
-- The same rhythm as the encounter pane.
local searchTop,tabTop=80,118
local slotHeight,indent,edgePad,actionSize,actionGap,chipWidth=50,30,12,28,8,84
local minName=140 -- the name keeps this much beside a Guild chip and both buttons
local pagerHeight,footerGap=P.PagerHeight,8

-- The Blacklist / PvE group / PvP group switch in the Encounters title band; pick(view) is the shell's. Paint(view) marks the current one.
-- Settings reuses it with its own items ({key,caption} pairs; the first is painted until Paint is called). pad: room around a caption.
function P.CreateViewSwitch(parent,pick,items,pad)
    local switch=CreateFrame("Frame",nil,parent)
    -- The flat skin's rounded 1 px ring; buttons sit 2 px inside so they never cover it.
    local base=P.Material(switch,"FlatFill",{5,5,5,5})
    P.SetPaletteTint(base,C.noteInset)
    local ring=P.Material(switch,"FlatEdge",{5,5,5,5},"BORDER")
    P.SetPaletteTint(ring,C.controlBorder)
    local buttons,x={},2
    items=items or {{"blacklist","Blacklist"},{"group","PvE group"},{"pvp","PvP group"}}
    for _,item in ipairs(items) do
        local view=item[1]
        local button=P.Button(switch,L(item[2]),1,LM.switchHeight-4,function(self)
            if self:IsVisible() then pick(view) end
        end,"action")
        button:SetWidth(math.ceil(button.label:GetUnboundedStringWidth())+(pad or 28))
        button:SetPoint("TOPLEFT",x,-2)
        if x>2 then
            -- A divider in the 1 px gap before this button.
            local divider=switch:CreateTexture(nil,"BORDER")
            divider:SetSize(1,LM.switchHeight-4); divider:SetPoint("TOPLEFT",x-1,-2)
            P.SetPaletteFill(divider,C.controlBorder)
        end
        P.BindPalette(button,P.UpdateButton)
        x=x+button:GetWidth()+1
        buttons[view]=button
    end
    switch:SetSize(x+1,LM.switchHeight)
    switch.buttons=buttons
    P.Dress("viewSwitch",switch,base,ring)
    function switch:Paint(view)
        for key,button in pairs(buttons) do
            local on=key==view
            button.baseColor=on and C.copper or C.clear
            P.SetPaletteText(button.label,on and C.ink or C.body)
            P.UpdateButton(button)
        end
        P.Dress("viewSwitchPaint",self,view)
    end
    switch:Paint(items[1][1])
    return switch
end

local function text(value) return type(value)=="string" and value~="" and P.DisplayText(value) or nil end
local function word(value) return type(value)=="string" and value~="" and value or nil end

-- Current facts of a member: the PvE player row, else the entry (a match shows its entry only; row still feeds Add).
-- who is the identity Add saves and savedAs checks: the row's full name, in a match only when seen after it. rows memoizes reads.
local function factsOf(member,pvp,rows,group)
    local s,region=P.GroupStore.active,A.region
    local row=rows and rows[member.guid]
    if row==nil then
        row=s and region and s.player(region,member.guid) or false
        if rows then rows[member.guid]=row end
    end
    row=row or nil
    local own=not pvp and row or nil
    local level=own and own.level
    if not (type(level)=="number" and level>=1 and level<=999 and level%1==0) then level=nil end
    local current=row and P.CharacterName.IsComplete(row.name) and row.name or nil
    if pvp and not (current and type(row.lastAt)=="number" and row.lastAt>group.endAt) then current=nil end
    local name=own and current or member.name
    return {guid=member.guid,name=name,who={guid=member.guid,name=current or member.name},
        class=own and word(own.class) or word(member.class),level=level,faction=own and word(own.faction),row=row}
end

-- The class a member row and detail show: the recorded one, else the Guild row's order (saved, cache of this GUID, shared,
-- Who), or the Personal order (own Who above shared) for a member saved as a Personal Blacklist entry (kind).
-- Display only: Add's evidence keeps facts.class. A pass's rows table keys one shared-class finder.
local finders=setmetatable({},{__mode="k"})
local function shownClass(facts,rows,kind)
    if facts.class then return facts.class end
    local region,ledger=A.region,A.encounterLedger
    if not region then return end
    local finder=rows and finders[rows] or ledger.sharedClassFinder(region)
    if rows then finders[rows]=finder end
    return ledger.guildRowClass(region,facts.name,finder(facts.name),facts.guid,nil,kind=="blacklist" and "" or nil)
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

local KIND_NAMES={raid="Raid",battleground="Battleground",arena="Arena"}
local function kindName(group) return L(KIND_NAMES[group.kind] or "Party") end
local function playersText(n) return L(P.Plural(n,"%d player","%d players"),n) end

-- "friend" or "blacklist" when a personal record holds the player (SavedStanding display policy: the GUID decides first, then
-- the name). A second true: the name belongs to another player's record, so the player is neither shown as saved nor addable.
-- A third true: no personal record, but the Guild Blacklist lists the player; they stay addable.
local function savedAs(who)
    local store,region=A.store,A.region
    if not (store and region) then return nil end
    local guildList=P.GuildBlacklist
    local lookup=type(guildList)=="table" and type(guildList.bannerLookup)=="function" and guildList.bannerLookup(region) or nil
    local standing=P.SavedStanding.of(store,region,who.name,who.guid,lookup)
    local kind,source=P.SavedStanding.display(standing)
    return source=="personal" and kind or nil,standing.conflict==true,source=="guild"
end

-- Builds a group view: tabs, search, paged bands and members, detail and Clear list. mode "pvp" reads the store's PvP list.
function P.CreateGroupPane(parent,blocked,mode)
    local pvp=mode=="pvp"
    local pane=CreateFrame("Frame",nil,parent)
    P.Paint(pane,C.panel)
    pane.header=P.PageHeader(pane,66)
    local title=label(pane,"Encounters","page")
    pane.title=title
    title:SetPoint("TOPLEFT",inset,-15); title:SetHeight(36); title:SetJustifyV("MIDDLE")
    local search=P.SearchField(pane,"Search players",160)
    local empty=label(pane,"","body",C.muted)
    empty:SetWordWrap(true)
    local tabRule=P.Rule(pane,inset,tabTop+tabHeight,inset)
    P.Dress("tabRule",tabRule,6)
    local tabs,slots,folded={},{},{}
    local current,query,selectedKey,hasGroups=1,"",nil,false
    local lastRegion,lastNow,lastEnded
    local stale=false -- a skipped refresh left the lists old
    local width,height,paneWidth,dockedWidth
    local rowTop,pageSize=0,0
    local jump=false -- a new query: move to the first tab with hits
    local detail,clear,pager

    -- Add friend / Add to Blacklist go through the shell's add flow; a saved player is never added twice.
    -- The recorded class and faction travel as menu-style evidence; no level, it goes stale. A match member is dated by the match end, whatever PvE row the GUID has.
    local function add(line,section)
        local store,region=A.store,A.region
        local facts=factsOf(line.member,pvp,nil,line.group)
        local saved,conflict=savedAs(facts.who)
        if not store or not region or saved or conflict then pane:Refresh(); return end
        local row=facts.row
        local evidence={region=region,name=facts.who.name,guid=facts.guid,source="Player menu",
            at=not pvp and row and row.lastAt or line.group.endAt,class=facts.class,faction=row and row.faction}
        P.Shell.OpenPlayerAdd(section,facts.who.name,evidence,function() return A.store==store and A.region==region end,row and row.role)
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
        button.entries,button.page,button.help={},1,G.tabHelp[index]
        if type(button.SetMouseMotionEnabled)=="function" and pcall(button.SetMouseMotionEnabled,button,true) then
            button:HookScript("OnEnter",function(self)
                if self:IsVisible() and not blocked() then P.ShowTooltip(self,L(self.help)) end
            end)
            button:HookScript("OnLeave",P.HideTooltip)
            button:HookScript("OnHide",P.HideTooltip)
        end
        tabs[index]=button
    end

    detail=D.Create(pane,function(section)
        local line=selectedKey and pane:Selected()
        if line and not blocked() then add(line,section) end
    end)

    clear=P.Button(pane,L("Clear list"),120,30,function(self)
        if not self:IsVisible() or blocked() or not self:IsEnabled() then return end
        P.GroupClear.Open(parent,mode)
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
            -- The short Guild caption is spelled out by the row's hover: the chip itself takes no mouse input.
            if self.guildTip then parts[#parts+1]=self.guildTip end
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

    -- The two buttons end `shift` px left of the right edge: a Guild chip sits to their right.
    local function placeButtons(slot,shift)
        slot.addList:ClearAllPoints(); slot.addList:SetPoint("RIGHT",-edgePad-shift,0)
        slot.addFriend:ClearAllPoints(); slot.addFriend:SetPoint("RIGHT",-edgePad-shift-actionSize-actionGap,0)
    end

    local function arrangeSlot(slot,index)
        slot:ClearAllPoints()
        slot:SetPoint("TOPLEFT",inset,-rowTop-(index-1)*slotHeight)
        slot:SetSize(width,slotHeight)
        local nameWidth=math.max(0,width-indent-edgePad-chipWidth-actionGap)
        slot.name:SetSize(nameWidth,22)
        slot.late:ClearAllPoints(); slot.late:SetPoint("TOPLEFT",indent,-LM.joinedLateTop); slot.late:SetSize(nameWidth,14)
        slot.chip:ClearAllPoints(); slot.chip:SetPoint("RIGHT",-edgePad,0)
        slot.nameWidth=nameWidth
        slot.chip:SetWidth(chipWidth)
        placeButtons(slot,0)
    end

    local function bindBand(slot,entry)
        local group=entry.group
        local names=pvp and {} or playedNames(group)
        local place=text(group.place) or L("Unknown")
        local caption=kindName(group).." · "..(#names>0 and table.concat(names,", ") or place)
        if #names>0 then caption=caption.." · "..L("Grouped in %s",place) end
        slot.band.caption:SetText(caption)
        slot.band.count:SetText(L("%s · %s",relativeTime(endOf(group,lastNow),lastNow),playersText(entry.count)))
        P.SetGlyph(slot.glyph,entry.open and "chevronDown" or "chevronRight")
    end

    local function bindMember(slot,entry,rows)
        local member=entry.member
        local facts=factsOf(member,pvp,rows,entry.group)
        slot.name:SetText(P.DisplayText(facts.name))
        local saved,conflict,guildListed=savedAs(facts.who)
        slot.name:SetTextColor(P.NameColor(nil,true,shownClass(facts,rows,saved)))
        local joined=not pvp and text(member.joinedIn) or nil
        slot.late:SetText(joined and L("joined in %s",joined) or "")
        slot.late:SetShown(joined~=nil)
        slot.name:ClearAllPoints(); slot.name:SetPoint("TOPLEFT",indent,joined and -LM.joinedNameTop or -14)
        slot.chip:SetShown(saved~=nil or guildListed)
        slot.chip.caption:SetText(saved and L(saved=="friend" and "Friend" or "Blacklist") or guildListed and L("Guild Blacklist") or "")
        -- A Guild chip leaves the buttons beside it: as wide as its text, or as the short "Guild" when the full caption would
        -- leave the name under minName. A personal chip replaces the buttons.
        local chipW,nameWidth,tip=chipWidth,slot.nameWidth,nil
        if guildListed then
            local room=width-indent-edgePad-2*actionSize-4*actionGap
            chipW=math.max(chipWidth,math.ceil(slot.chip.caption:GetUnboundedStringWidth())+16)
            if room-chipW<minName then
                slot.chip.caption:SetText(L("Guild"))
                chipW=math.ceil(slot.chip.caption:GetUnboundedStringWidth())+12
                tip=L("Guild Blacklist")
            end
            nameWidth=room-chipW
        end
        slot.guildTip=tip
        slot.chip:SetWidth(chipW)
        placeButtons(slot,guildListed and chipW+actionGap or 0)
        slot.name:SetSize(math.max(0,nameWidth),22)
        slot.late:SetSize(math.max(0,nameWidth),14)
        for _,button in ipairs({slot.addFriend,slot.addList}) do
            button:SetShown(saved==nil and not conflict)
            P.SetEnabled(button,A.store~=nil)
        end
    end

    local function bind(slot,entry,index,rows,before)
        if (slot.entry and slot.entry.key)~=(entry and entry.key) then
            clearInput(slot); clearInput(slot.addFriend); clearInput(slot.addList)
        end
        -- Every rebind starts clean: only bindMember sets the Guild caption of a row, and a vanished one drops its tooltip.
        local hadTip=slot.guildTip
        slot.guildTip=nil
        slot.entry=entry
        slot:SetShown(entry~=nil)
        if not entry then return end -- hiding the slot already drops its tooltip (OnHide)
        local band=entry.member==nil
        slot.band.topEdge:SetShown(index>1) -- the list header already draws the first line
        slot.band:SetShown(band); slot.rule:SetShown(not band and index>1 and before.member~=nil) -- the band or list header above already draws the line
        slot.background:SetAlpha(band and 0 or 1)
        for _,field in ipairs({slot.name,slot.late,slot.addFriend,slot.addList,slot.chip}) do field:SetShown(not band) end
        slot.selected=not band and (selectedKey and entry.key==selectedKey or not selectedKey and entry.found==true)
        slot.leadingEdge:SetShown(slot.selected)
        if band then bindBand(slot,entry) else bindMember(slot,entry,rows) end
        if hadTip and not slot.guildTip then P.HideTooltip(slot) end
        P.UpdateButton(slot)
    end

    -- The selected member line of the current tab, or nil.
    function pane:Selected()
        for _,entry in ipairs(selectedKey and tabs[current].entries or {}) do
            if entry.key==selectedKey then return entry end
        end
    end

    -- The facts of one member for the detail pane.
    local function detailOf(line,rows)
        local group,member=line.group,line.member
        local facts=factsOf(member,pvp,rows,group)
        local saved,conflict,guildListed=savedAs(facts.who)
        local class=shownClass(facts,rows,saved)
        local parts={}
        local className=M.className(class)
        if className then parts[#parts+1]=className end
        if facts.level then parts[#parts+1]=L("Level %d",facts.level) end
        local faction=text(facts.faction)
        if faction then parts[#parts+1]=L(faction) end
        local lines={
            L("Grouped in: %s · %s",not pvp and text(member.joinedIn) or text(group.place) or L("Unknown"),relativeTime(endOf(group,lastNow),lastNow)),
        }
        local names=pvp and {} or playedNames(group)
        for i=#names,1,-1 do lines[#lines+1]=L("Played in: %s",names[i]) end
        return {key=line.key,name=P.DisplayText(facts.name),color={P.NameColor(nil,true,class)},
            meta=table.concat(parts,"  ·  "),lines=lines,saved=saved,guild=guildListed,blocked=conflict,canAdd=A.store~=nil}
    end

    -- Binds the current page's lines to slots and refreshes tabs, pager, empty text and detail.
    function pane:PaintPage(rows)
        if not width then return end
        local tab=tabs[current]
        local pages=pageCount(tab)
        tab.page=math.min(tab.page,pages)
        local first=(tab.page-1)*pageSize
        local visible=math.max(0,math.min(pageSize,#tab.entries-first))
        for index=#slots+1,visible do arrangeSlot(createSlot(index),index) end
        local line=self:Selected()
        if not line then selectedKey=nil end -- before bind: a stale key would suppress the search marks
        for index,slot in ipairs(slots) do bind(slot,index<=visible and tab.entries[first+index] or nil,index,rows,tab.entries[first+index-1]) end
        for _,button in ipairs(tabs) do
            button.selected=button==tab
            P.UpdateButton(button)
        end
        pager:SetPage(tab.page,pages)
        local emptyText=query~="" and "No matching players." or pvp and "Your team in battlegrounds and arenas appears here."
            or "Players you group with appear here."
        empty:SetText(L(emptyText))
        empty:SetShown(#tab.entries==0)
        detail:SetPrompt(#tab.entries==0 and emptyText or "Select a player to see details")
        detail:Display(line and detailOf(line,rows) or nil)
        P.SetEnabled(clear,hasGroups and P.GroupStore.active~=nil)
    end

    -- Rebuilds the lines from the store; revealKey keeps that line's page (a folded band stays in view).
    function pane:Refresh(revealKey)
        local s,region=P.GroupStore.active,A.region
        local now=A.encounterLedger.now()
        local api=s and (pvp and s.pvp or not pvp and s)
        local groups=api and region and api.usable(region) and api.groups(region) or {}
        local fresh=lastRegion~=region
        if fresh then
            lastRegion,folded,selectedKey=region,{},nil
            for _,tab in ipairs(tabs) do tab.page=1 end
        end
        local anchor=M.firstOnPage(tabs[current].entries,tabs[current].page,pageSize)
        local rows={} -- dropped with this refresh
        local lists=G.build(groups,now,query,folded,function(member) return pvp and member.name or factsOf(member,pvp,rows).name end)
        for index,tab in ipairs(tabs) do tab.entries=lists[index] end
        if fresh then current=M.firstFilled(lists) end
        local jumping=jump; jump=false -- consumed here: a throw below must not leave it set
        if jumping then
            local first=M.firstFilled(lists)
            if #lists[current]==0 and #lists[first]>0 then current=first end
            for _,entry in ipairs(lists[current]) do
                if entry.found then revealKey=revealKey or entry.key; break end
            end
        end
        hasGroups=#groups>0
        lastNow,stale=now,false
        if lastEnded~=(now==nil) then
            lastEnded=now==nil
            P.HideTooltip(tabs[3])
            tabs[3].help=lastEnded and G.endedHelp or G.tabHelp[3]
            tabs[3].label:SetText(L(lastEnded and "Ended" or M.tabLabels[3]))
        end
        reveal(tabs[current],revealKey or selectedKey or (anchor and anchor.key))
        self:PaintPage(rows)
    end

    search:SetScript("OnTextChanged",function(self)
        local value=P.GuildBlacklistName.Key(A.text(self:GetText()) or "")
        self:UpdateHint()
        if value==query then return end
        query,selectedKey=value,nil
        for _,tab in ipairs(tabs) do tab.page=1 end
        jump=query~=""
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
