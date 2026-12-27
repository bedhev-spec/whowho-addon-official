-- Record detail pane (Friends, Personal and Guild Blacklist): widgets, filling and arrangement, hung on the Shell table.
local P=WhowhoPreview
local L=P.L
local S=P.Shell
local C=P.colors
local D=P.LayoutMetrics
local roleNames=P.roleNames
local roster,rows=P.RosterModel,P.RosterRows
local R={}
P.RecordDetail=R
-- headerTop is the list header's row inset, so the detail name shares the page title's band. Layout reads them from here.
R.headerTop,R.headerHeight,R.actionInset=15,36,12
local headerTop,headerHeight,actionInset=R.headerTop,R.headerHeight,R.actionInset
-- Shell helpers handed over by R.Create.
local placeLabel,rosterPointerBlocked,showFooter,fieldText
local whoFooter
local function at(widget,x,y)
    widget:ClearAllPoints(); widget:SetPoint("TOPLEFT",x,-y)
end
local guildPage,blacklistPage,displayText=S.GuildPage,S.BlacklistPage,rows.DisplayText
-- Title and note keep their full text in the existing record. Overflow can be
-- read with the wheel while Back and Edit keep their own places.
local function readable(parent,role,color)
    local view=CreateFrame("ScrollFrame",nil,parent)
    local content=CreateFrame("Frame",nil,view)
    view:SetScrollChild(content)
    local label=placeLabel(content,"",0,0,role,color)
    label:SetWordWrap(true); label:SetNonSpaceWrap(true); label:SetJustifyV("TOP")
    view:SetScript("OnMouseWheel",function(self,delta)
        local limit=math.max(0,content:GetHeight()-self:GetHeight())
        local offset=math.min(limit,math.max(0,self:GetVerticalScroll()-delta*32))
        self:SetVerticalScroll(offset)
        if self.scrollbar then P.SettingsControls.syncBar(self,offset) end
    end)
    view.content=content
    return view,label
end
local function colorName(label,record,whiteRosterName,verifiedClass)
    label:SetTextColor(P.NameColor(record,whiteRosterName,verifiedClass))
end
local function renderBlacklistLastSeen(record)
    local A=P.manual
    local ledger=A.encounterLedger
    local store,revision=A.store,ledger.revision()
    local seen,zone=ledger.latestBlacklistObservation(record)
    local text=seen and P.FormatDate(seen)
    if text and zone then text=text.." · "..zone:gsub("|","||") end
    if not text and record and record.source and record.observed then text=P.FormatDate(record.observed) end
    if S.section~="blacklist" or S.selected~=record or A.store~=store or ledger.revision()~=revision then return end
    local d=S.detail
    local shown,value=text~=nil,text or ""
    local changed=d.observation:IsShown()~=shown or d.observation:GetText()~=value
    d.observationLabel:SetText(L("Last seen"))
    d.observationLabel:SetShown(shown)
    d.observation:SetShown(shown)
    d.observation:SetText(value)
    return changed
end
function S.RefreshBlacklistLastSeen()
    if S.section~="blacklist" or not S.details or not S.details:IsVisible() then return end
    if renderBlacklistLastSeen(S.selected) then S.ArrangeRecordText() end
end
-- The empty pane's hint: nothing to select while the page itself holds no entries (a filter with no match still has some).
function S.PaintPrompt()
    if S.selected or not S.detail then return end
    local guild,blacklist=guildPage(),blacklistPage()
    S.detail.prompt:SetText(L(S.listEmpty and "No entries yet" or guild and "Select a guild entry to see details" or blacklist and "Select an entry to see details" or "Select a friend to see details"))
end
-- A note as shown: without hidden characters; nil when nothing visible is left.
local function shownNote(note)
    local text=type(note)=="string" and P.CharacterName.StripHidden(note) or nil
    return text~="" and text or nil
end
-- Imported notes, each under a muted "From import" caption (a colour escape rebuilt on a theme change); escaped, so they draw as text.
local function importedText(record)
    local list=record and record.importedNotes
    if type(list)~="table" or #list==0 then return end
    local m=C.muted
    local caption=string.format("|cff%02x%02x%02x%s|r\n",math.floor(m[1]*255+.5),math.floor(m[2]*255+.5),math.floor(m[3]*255+.5),L("From import"))
    local parts={}
    for _,text in ipairs(list) do
        local shown=shownNote(text)
        if shown then parts[#parts+1]=caption..displayText(shown) end
    end
    if #parts>0 then return table.concat(parts,"\n\n") end
end
-- The note box text: own note, then the imported ones. Imported only: no "No note" line above them. Also tells if the own note is real.
local function boxText(record,guild)
    local own=shownNote(record.note)
    local real=own~=nil
    local extra=not guild and importedText(record) or nil
    if extra then return real and own.."\n\n"..extra or extra,real,true end
    local text=own or L(guild and "No shared note." or "No note")
    return guild and displayText(text) or text,real,false
end
local function renderRecord(record, resetScroll)
    local d=S.detail
    -- A Battle.net row is nothing saved: no edit, move, check or note.
    local battlenet=record~=nil and record.membership=="battlenet"
    local friend=record and S.live and S.live[record.id]
    S.addBattleNet:SetShown(battlenet and not record.saved and P.manual.store~=nil)
    if resetScroll then
        d.nameView:SetVerticalScroll(0); d.reasonView:SetVerticalScroll(0); d.noteView:SetVerticalScroll(0)
    end
    local guild,blacklist=guildPage(),blacklistPage()
    P.SetEnabled(S.editButton,not guild and not battlenet and record~=nil and P.manual.store~=nil)
    S.editButton:SetShown(not guild and not battlenet and record~=nil)
    S.editButton.icon:SetVertexColor(unpack(S.editButton:IsEnabled() and C.body or C.disabled))
    local draft=record and record.identityState=="unresolved"
    -- The same button asks a Blacklist row's class, and only while the row shows none.
    local lookup=P.manual.whoLookup
    local classCheck=blacklist and record~=nil and (guild and lookup.canCheckGuild(record) or not guild and lookup.canCheckBlacklist(record)) or false
    S.checkStatus:SetShown(record~=nil and not battlenet and (not blacklist or classCheck))
    -- The slot's name follows what it does for this row (it is an icon; the label is its accessible name).
    S.checkStatus.label:SetText(L(classCheck and "Check class" or "Check status"))
    do
        P.SetEnabled(S.checkStatus,classCheck or P.manual.store~=nil and record~=nil and record.membership=="friend" and not draft)
        P.SetGlyph(S.checkStatus.icon,"refreshAll",S.checkStatus:IsEnabled() and C.body or C.disabled)
    end
    if S.moveButton then
        P.SetEnabled(S.moveButton,not guild and not battlenet and record~=nil and not draft and P.manual.store~=nil)
        S.moveButton:SetShown(not guild and not battlenet and record~=nil)
        local toBlacklist=record==nil or record.membership=="friend"
        S.moveButton.tip=L(toBlacklist and "Move to Blacklist" or "Make friend")
        P.SetGlyph(S.moveButton.icon,toBlacklist and "blacklist" or "friends",S.moveButton:IsEnabled() and C.body or C.disabled)
    end
    d.attempt:SetTextColor(unpack(C.text))
    -- With nothing selected the pane shows only its one-line prompt.
    for _,field in ipairs({d.role,d.heading,d.current,d.attemptLabel,d.attempt,d.observationLabel,d.observation}) do
        field:SetShown(not blacklist and record~=nil)
    end
    d.meta:SetShown(record~=nil)
    d.nameView:SetShown(record~=nil); d.prompt:SetShown(record==nil)
    d.rule1:SetShown(record~=nil and not blacklist)
    d.rule2:SetShown(not blacklist or record~=nil)
    d.reasonLabel:SetShown(blacklist and record~=nil or false)
    d.reasonView:SetShown(blacklist and record~=nil or false)
    d.reasonLabel:SetText(L(guild and "Shared reasons" or "Reasons"))
    d.noteLabel:SetShown(not battlenet and (not blacklist or record~=nil))
    d.noteView:SetShown(not battlenet and (not blacklist or record~=nil))
    d.noteLabel:SetText(L(guild and "Shared note" or blacklist and "Personal note" or "Note"))
    local shown=record and shownNote(record.note)
    d.noteCount:SetText(shown and not blacklist and (P.CharacterName.CountScalars(shown) or #shown).." / 256" or "")
    P.SetEnabled(S.addNote,S.editButton:IsEnabled())
    d.reasons:SetText(""); d.reasonLabels=nil
    if d.affiliation then
        local affiliation=not blacklist and record and (record.faction or record.quickAddFaction) or nil
        if affiliation and record.localChecksOnly then affiliation=affiliation.." · "..L("Local checks only") end
        if not blacklist and record and record.ruleset then
            local ruleset=L(record.ruleset)
            affiliation=affiliation and affiliation.." · "..ruleset or ruleset
        end
        d.affiliation:SetText(affiliation or "")
        d.affiliation:SetShown(affiliation~=nil)
    end
    if not record then
        rows.BindPresenceHover(d.statusHover,d.current,nil); rows.BindCheckHover(d.attemptHover,d.attempt,nil)
        d.name:SetText(""); S.PaintPrompt(); d.meta:SetText(""); d.metaLine=nil; d.role:SetText(""); d.note:SetText(""); d.current:SetText(""); d.observation:SetText(""); d.attempt:SetText(""); d.icon:Hide()
        if blacklist and not guild then renderBlacklistLastSeen(nil) end
    else
        local class=roster.DisplayClass(record,blacklist and not guild,friend)
        d.name:SetText(guild and displayText(record.fullName) or record.fullName)
        -- Blacklist names take the class the row shows (EncounterLedger.guildRowClass order); Friends keep the white fallback.
        local liveClass=friend and (battlenet or not record.class)
        colorName(d.name,not guild and record or nil,true,(blacklist or liveClass) and class or nil)
        -- Personal entries add the faction after the class; the guild list shares no faction.
        local meta=rows.ClassName(class)
        if blacklist and not guild then meta=meta.."  ·  "..L(record.blacklistFaction or "Unknown") end
        local level=record.level or friend and friend.level
        d.metaLine=not blacklist and not battlenet and L("%s  ·  Level %s",rows.ClassName(class),tostring(level or "?")) or nil
        if battlenet and level then meta=L("%s  ·  Level %s",meta,tostring(level)) end
        d.meta:SetText(d.metaLine and d.metaLine.."  ·" or meta)
        d.role:SetText((blacklist or battlenet) and "" or L(roleNames[record.role] or "No role"))
        local text,real,imported=boxText(record,guild)
        d.note:SetText(text); d.noteImported=imported
        P.SetPaletteText(d.note,guild and not real and C.muted or C.body) -- the placeholder must not read as a note
        if blacklist then
            local reasons=P.manual.reasonText(record.reasonIds)
            if reasons=="" then
                if guild then reasons=L("No shared reasons.")
                elseif record.reasonIds==nil or (type(record.reasonIds)=="table" and next(record.reasonIds)==nil) then
                    reasons=L("No reason recorded. Edit to choose one.")
                else reasons=L("Edit to choose a valid reason.") end
            end
            d.reasons:SetText(reasons)
            local ids=record.reasonIds
            if P.manual.validReasons(ids) and #ids>0 then
                d.reasonLabels={}
                for i,id in ipairs(ids) do d.reasonLabels[i]=P.manual.reasonLabel(id) end
            end
            d.icon:Hide()
            rows.BindPresenceHover(d.statusHover,d.current,nil); rows.BindCheckHover(d.attemptHover,d.attempt,nil)
            if not guild then renderBlacklistLastSeen(record) end
            return
        end
        local state,caption=roster.Presence(record,friend)
        if friend then
            -- Live rows: Zone and BattleTag take the place of Last seen and Checked; a missing one is left out.
            d.current:SetText(L(caption)); d.current:SetTextColor(unpack(rows.PresenceColor(state,caption)))
            for _,line in ipairs({{d.observationLabel,d.observation,"Zone",friend.zone},{d.attemptLabel,d.attempt,"BattleTag",friend.battleTag}}) do
                local label,value,name,text=unpack(line,1,4)
                label:SetText(L(name)); value:SetText(text and displayText(text) or "")
                label:SetShown(text~=nil); value:SetShown(text~=nil)
            end
            rows.BindCheckHover(d.attemptHover,d.attempt,nil); rows.BindPresenceHover(d.statusHover,d.current,nil)
            P.ShowRoleIcon(d.icon,record.role)
            return
        end
        -- Last seen shows the online time when the status rests on it, else the sighting.
        local observation=record.onlineAt or record.observed
        observation=observation and rows.RecentDate(observation) or L("Never")
        d.observationLabel:SetText(L("Last seen")); d.attemptLabel:SetText(L("Checked"))
        local checked,checkHint=rows.CheckResult(record.attempt or "Not checked")
        local attempt=P.FormatDate(L(checked))
        -- A check that found nothing is "Not checked", not a failure: only real failures stay amber.
        if record.membership=="friend" and not draft and not checkHint and record.attemptWarning then d.attempt:SetTextColor(unpack(C.warning)) end
        local color=rows.PresenceColor(state,caption)
        if color==C.body then color=C.text end -- detail values read brighter than the list column
        d.current:SetText(L(caption))
        d.current:SetTextColor(unpack(color)); d.observation:SetText(observation); d.attempt:SetText(draft and L("Edit to add the full name.") or attempt)
        rows.BindCheckHover(d.attemptHover,d.attempt,not draft and checkHint and L(checkHint) or nil)
        rows.BindPresenceHover(d.statusHover,d.current,record)
        P.ShowRoleIcon(d.icon,record.role)
    end
end
S.RenderRecord=renderRecord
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
    -- A Battle.net row has no buttons but keeps their room, so Status stays where a Friend's is.
    if S.selected and S.selected.membership=="battlenet" then return y+12+edit:GetHeight()+8 end
    if not edit:IsShown() then return y+6 end
    at(edit,x,y+12)
    if move then move:ClearAllPoints(); move:SetPoint("LEFT",edit,"RIGHT",4,0) end
    return y+12+edit:GetHeight()+8
end

-- Friends row: 6 px pad, muted label left, semibold value right, a solid rule under the full width.
-- Returns the content height; the row takes that plus 12 px of pad and the 1 px rule.
local rowPad,labelGap=6,8
local function leaderRow(d,label,value,y,width)
    local right=25+width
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
    local y=nameY+nameHeight+6+D.headGap
    d.leaders.Begin(); d.boxDashes.Begin()
    d.emptyNote:Hide(); S.addNote:Hide(); d.noteCount:Hide()
    at(d.meta,25,y)
    local stacked=false
    if friends and d.metaLine then -- the role never truncates: it drops under the meta (no trailing dot) when it does not fit
        local gap=d.icon:IsShown() and 24 or 8
        local roleWidth=math.ceil(d.role:GetUnboundedStringWidth()) -- whole pixels: a fractional width ellipsizes with word wrap off
        d.meta:SetText(d.metaLine.."  ·")
        stacked=d.meta:GetStringWidth()+gap+roleWidth>width
        d.role:ClearAllPoints()
        if stacked then
            d.meta:SetText(d.metaLine)
            d.role:SetPoint("TOPLEFT",d.meta,"BOTTOMLEFT",d.icon:IsShown() and 22 or 0,0)
        else
            d.role:SetPoint("LEFT",d.meta,"RIGHT",gap,0)
        end
        d.role:SetWidth(roleWidth)
    end
    y=y+(stacked and d.meta:GetStringHeight()+d.role:GetHeight() or math.max(d.meta:GetStringHeight(),friends and d.role:GetStringHeight() or 0))
    y=arrangeToolbar(25,y)
    if friends and d.affiliation:IsShown() then
        d.affiliation:SetWidth(width); d.affiliation:SetWordWrap(true)
        at(d.affiliation,25,y)
        y=y+d.affiliation:GetStringHeight()+5
    end
    local seenRow=not friends and d.observation:IsShown()
    if friends then detailRule(d.rule1,y+5); y=y+8 elseif not seenRow then y=y+4 end
    if seenRow then y=y+leaderRow(d,d.observationLabel,d.observation,y,width)+2*rowPad+1+12 end
    if friends then
        d.reasonChips.Hide()
        y=y+leaderRow(d,d.heading,d.current,y,width)+2*rowPad+1
        if d.observation:IsShown() then y=y+leaderRow(d,d.observationLabel,d.observation,y,width)+2*rowPad+1 end
        if d.attempt:IsShown() then y=y+leaderRow(d,d.attemptLabel,d.attempt,y,width)+2*rowPad+1 end
        y=y+14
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
    local inset=S.selected~=nil and S.selected.membership~="battlenet"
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
    do
        -- Caption (and the Friends count) above a box that runs to the footer. A Guild note always fills the box: it holds the "No shared note." line.
        local has=guild or shownNote(S.selected.note) or d.noteImported
        at(d.noteLabel,25,y)
        if has and friends then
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
    end
    local overflow=math.ceil(d.note:GetStringHeight())>height
    if overflow then noteWidth=noteWidth-14; d.note:SetWidth(noteWidth) end
    at(d.noteView,38,noteY)
    textViewport(d.noteView,d.note,noteWidth,height)
    at(d.noteEdge,25,boxTop); d.noteEdge:SetSize(width,boxHeight)
    if overflow then
        local contentHeight=math.ceil(d.note:GetStringHeight())
        at(bar,25+width-17,noteY); bar:SetHeight(height)
        P.SettingsControls.sizeThumb(bar,height,contentHeight)
        local offset=d.noteView:GetVerticalScroll()
        P.SettingsControls.syncBar(d.noteView,offset,contentHeight-height)
    end
    bar:SetShown(overflow)
end
function S.ArrangeRecordText()
    local d=S.detail
    local width=S.details:GetWidth()-50
    local compact=S.layoutMode=="compact"
    local shift=compact and 53 or 0
    -- Check status sits at the right edge of the name's first line; a name wraps before it.
    local nameWidth=S.checkStatus:IsShown() and width-32 or width
    d.name:SetWidth(nameWidth)
    d.prompt:SetWidth(width); at(d.prompt,25,23+shift) -- its first line centres on the title
    local nameHeight=math.max(1,math.min(57,math.ceil(d.name:GetStringHeight())))
    local lineHeight=P.FirstLine(d.name)
    -- The first line centres like the title, then drops by the baseline gap of the smaller font (about .3 em).
    local _,titleSize=S.pageTitle:GetFont(); local _,nameSize=d.name:GetFont()
    local nameY=headerTop+shift+math.max(0,(headerHeight-lineHeight)/2)+(titleSize-nameSize)*.3
    -- In a band the first line centres in it, the prompt too.
    nameY=D.headAt(not compact,lineHeight,nameY,shift)
    local promptLine,promptY=lineHeight,23+shift
    if S.selected==nil then
        promptLine=P.FirstLine(d.prompt)
        promptY=D.headAt(not compact,promptLine,promptY,shift)
        at(d.prompt,25,promptY)
    end
    at(d.nameView,25,nameY); textViewport(d.nameView,d.name,nameWidth,nameHeight)
    at(S.checkStatus,25+width-S.checkStatus:GetWidth(),nameY+math.floor((lineHeight-S.checkStatus:GetHeight())/2))
    S.blacklistDetailsBackground:SetShown(true); S.detailsPaper:SetShown(false)
    if S.selected then P.Dress("detailHead",S.details,nameY,lineHeight,nameHeight,not compact)
    else P.Dress("detailHead",S.details,promptY,promptLine,math.ceil(d.prompt:GetStringHeight()),not compact) end
    arrangeManualDetail(d,width,nameY,nameHeight)
end
-- Opens the Add friend form for the card's Battle.net friend; Save writes what a player menu add does, nothing about Battle.net.
local function addBattleNet(button)
    local record=S.selected
    if not button:IsVisible() or rosterPointerBlocked() or not record or record.membership~="battlenet" or record.saved then return end
    local friend=S.live and S.live[record.id]
    if not friend then return end
    local A=P.manual
    local store,region=A.store,A.region
    -- No `connected`: a Battle.net status is not "Seen online".
    local direct={store=store,region=region,name=friend.name,guid=friend.guid,source="Player menu",
        class=friend.class,level=friend.level,faction=friend.faction,at=A.nativeRead.read(GetServerTime)}
    -- `observation` is what colors the name in the form.
    S.editor.OpenForPlayer("friend",friend.name,{quickAdd=true,name=friend.name,guid=friend.guid,source="Player menu",store=store,region=region,
        observation=direct,direct=direct})
end
-- Builds the detail widgets inside the window `w`; ctx hands over the Shell helpers they use.
function R.Create(w,ctx)
    placeLabel,rosterPointerBlocked,showFooter,fieldText=ctx.placeLabel,ctx.rosterPointerBlocked,ctx.showFooter,ctx.fieldText
    local details=CreateFrame("Frame",nil,w); S.details=details; details:SetPoint("TOPLEFT",D.windowWidth-D.frameInset-D.wideDetailWidth,-D.headerHeight); details:SetSize(D.wideDetailWidth,D.paneHeight); S.detailsPaper=P.Material(details,"Paper"); S.blacklistDetailsBackground=P.Paint(details,C.raised)
    P.Dress("detailPane",details,S.blacklistDetailsBackground)
    S.blacklistDetailsBackground:Hide(); P.PaneEdge(details,"LEFT")
    S.backButton=P.Button(details,L("Back"),90,32,function() S.compactDetail=false; if S.savedOutside then S.revealSaved=false; S.savedOutside=false; S.Select(nil) else S.Refresh() end end)
    P.ButtonIcon(S.backButton,"back"); P.RoundButton(S.backButton); S.backButton:Hide()
    S.savedNotice=placeLabel(details,"Saved outside current results",24,-485,"small",C.muted)
    S.returnResults=P.Button(details,L("Return to results"),138,34,function() S.revealSaved=false; S.savedOutside=false; S.compactDetail=false; S.Select(nil) end); S.returnResults:SetPoint("BOTTOMLEFT",24,70)
    P.RoundButton(S.returnResults); P.FitButton(S.returnResults,0)
    local d={}; S.detail=d
    S.addBattleNet=P.Button(details,L("Add to WhoWho"),96,34,addBattleNet); S.addBattleNet:SetPoint("BOTTOMLEFT",25,24)
    P.RoundButton(S.addBattleNet,true); S.addBattleNet:Hide()
    d.noteEdge,d.noteFill=P.NoteInset(details)
    d.nameView,d.name=readable(details,"record",C.text)
    d.meta=placeLabel(details,"",25,-64,"body",C.body)
    d.prompt=placeLabel(details,"",25,-64,"body",C.muted); d.prompt:SetWordWrap(true); d.prompt:SetJustifyV("TOP")
    do
        d.affiliation=placeLabel(details,"",25,-88,"small",C.muted)
        d.affiliation:Hide()
    end
    d.role=P.Label(details,"","body",C.body); d.role:SetHeight(24); d.role:SetPoint("LEFT",d.meta,"RIGHT",24,0); d.role:SetJustifyH("LEFT"); d.role:SetWordWrap(false)
    d.icon=P.RoleIcon(details,d.role,18,4)
    d.reasonLabel=placeLabel(details,"Reasons",25,0,"column",C.muted)
    d.reasonView,d.reasons=readable(details,"body",C.body)
    d.noteView,d.note=readable(details,"body",C.body)
    P.SettingsControls.scrollBar(details,d.noteView)
    -- The caption colour is an escape inside the text, so a theme change rebuilds it.
    P.BindPalette(d.noteView,function()
        local record=S.selected
        if record and d.noteImported then d.note:SetText((boxText(record,guildPage()))) end
    end)
    d.heading=placeLabel(details,"Status",25,-177,"small",C.muted)
    do
        d.statusHover=CreateFrame("Frame",nil,details); d.statusHover:EnableMouse(true)
        d.statusHover:SetScript("OnEnter",function(self) local hint=S.selected and not (S.live and S.live[S.selected.id]) and rows.PresenceHint(S.selected); if hint and not rosterPointerBlocked() then P.ShowTooltip(self,hint) end end)
        d.statusHover:SetScript("OnLeave",function(self) P.HideTooltip(self) end)
    end
    d.current=placeLabel(details,"",49,-215,"action",C.text)
    d.observationLabel=placeLabel(details,"Last seen",25,-248,"small",C.muted)
    d.observation=placeLabel(details,"",116,-247,"action",C.text)
    d.attemptLabel=placeLabel(details,"Checked",25,-274,"small",C.muted)
    d.attempt=placeLabel(details,"",116,-273,"action",C.text)
    d.attemptHover=CreateFrame("Frame",nil,details); d.attemptHover:EnableMouse(true); d.attemptHover:Hide()
    d.attemptHover:SetScript("OnEnter",function(self) if self.checkHint and not rosterPointerBlocked() then P.ShowTooltip(self,self.checkHint) end end)
    d.attemptHover:SetScript("OnLeave",function(self) P.HideTooltip(self) end)
    d.noteLabel=placeLabel(details,"Personal note",25,-336,"column",C.muted)
    d.rule1=P.Rule(details,25,160,25); d.rule2=P.Rule(details,25,319,25)
    -- Friends detail: solid row rules (one run per line), note count and the empty-note box.
    d.leaders=P.Dashes(details,math.huge,0,C.rowRule); d.reasonChips=P.ChipFlow(details); d.boxDashes=P.Dashes(details,4,3,C.line)
    d.noteCount=placeLabel(details,"",0,0,"small",C.muted); d.noteCount:SetJustifyH("RIGHT")
    d.emptyNote=placeLabel(details,"No note yet",0,0,"body",C.muted); d.emptyNote:SetJustifyH("CENTER"); d.emptyNote:Hide()
    S.addNote=P.Button(details,L("Add note"),90,32,function() S.EditSelected() end); P.ButtonIcon(S.addNote,"plus"); P.RoundButton(S.addNote); S.addNote:Hide()
    -- Detail toolbar: 24 px icon-only buttons; .tip names the action and follows the record.
    local function toolbarButton(glyph,click)
        local button=P.BorderedIconButton(details,"",24,glyph,16,click)
        button:HookScript("OnEnter",function(self) if self.tip then P.ShowTooltip(self,self.tip) end end)
        button:HookScript("OnLeave",function(self) P.HideTooltip(self) end)
        return button
    end
    -- A move keeps the current list: select the neighbour of the moved entry, or nothing when none is left.
    function S.SelectAfterMove(moved)
        local index
        for i,record in ipairs(S.filtered) do if record.id==moved.id then index=i; break end end
        -- Shown outside the results (not in the list): fall back to the first row.
        local nextRecord=index and (S.filtered[index+1] or S.filtered[index-1]) or S.filtered[1]
        S.revealSaved,S.savedOutside,S.compactDetail=false,false,false
        S.Select(nextRecord)
        showFooter(moved.membership=="friend" and "Moved to Friends." or "Moved to Blacklist.")
    end
    function S.EditSelected() if S.selected and S.selected.membership~="battlenet" and not guildPage() and not rosterPointerBlocked() then S.editor.Open(S.selected,S.section,fieldText(S.searchBox),#S.filtered==0) end end
    S.editButton=toolbarButton("edit",S.EditSelected)
    do
        S.moveButton=toolbarButton("blacklist",function()
            if not S.selected or S.selected.membership=="battlenet" or guildPage() or rosterPointerBlocked() then return end
            if S.selected.membership=="friend" then S.editor.Open(S.selected,"blacklist",fieldText(S.searchBox),false,true); return end
            local moved, issue=P.manual.move(S.selected)
            if not moved then showFooter(issue,true); return end
            local _,fresh=S.StartSavedLookup(moved)
            S.SelectAfterMove(fresh)
        end)
        P.SetEnabled(S.addButton,P.manual.store~=nil)
    end
    -- A Who still running leaves its progress text in the footer; the settled result replaces that text only.
    function S.WhoSettled(subject,attempt)
        local held=whoFooter
        if not held or held.id~=subject.id then return end
        whoFooter=nil
        if S.footer:GetText()~=held.text then return end
        if not attempt then S.ResetFooter(); return end
        local text,hint=rows.CheckResult(attempt.message)
        S.footer:SetText(L(hint or text))
        S.footer:SetTextColor(unpack(not hint and attempt.warning and C.warning or C.muted))
    end
    do
        S.checkStatus=P.BorderedIconButton(details,L("Check status"),24,"refreshAll",16,function()
            local record=S.selected
            if not record or record.membership=="battlenet" or rosterPointerBlocked() then return end
            if record.membership~="friend" then S.CheckClass(record); return end
            local message=P.manual.checkFriend(record)
            S.Refresh(); renderRecord(S.selected,false); S.ArrangeRecordText()
            local shown=S.selected
            local text,hint=rows.CheckResult(message)
            local footer=showFooter(hint or text,not hint and shown and shown.attempt==message and shown.attemptWarning)
            whoFooter=P.manual.whoLookup.running(record.id) and {id=record.id,text=footer} or nil
        end)
        S.checkStatus:HookScript("OnEnter",function(self)
            local selected=S.selected
            local friend=selected and selected.membership=="friend"
            -- Friend and Personal Blacklist rows of the other faction read the same: Who refuses them.
            local localOnly=selected and (friend and selected.localChecksOnly or not friend and P.manual.whoLookup.otherFaction(selected))
            if localOnly then
                P.ShowTooltip(self,L("Who can't look up this player from your faction. Target them to check what's visible."))
            elseif selected and not friend then
                P.ShowTooltip(self,L("Check class"))
            else
                P.ShowTooltip(self,L("Checks local sources, then tries Who for this saved Friend."))
            end
        end)
        S.checkStatus:HookScript("OnLeave",function(self) P.HideTooltip(self) end)
    end
end
