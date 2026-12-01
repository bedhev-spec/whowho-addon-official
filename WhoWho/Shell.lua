-- Main window: frame, tabs and list controller. Reads and writes go through the address book.
local P = WhowhoPreview
local L=P.L
local S = {}
P.Shell = S
local C = P.colors
local D = P.LayoutMetrics
local caseMargins={16,72,16,40}
local roleNames=P.roleNames
local roster,rows=P.RosterModel,P.RosterRows
local paintRevision=0
local guildScope,guildWriteToken
local function guildPage() return S.section=="guildBlacklist" end
local function blacklistPage() return S.section=="blacklist" or guildPage() end
local displayText=P.DisplayText
local function guildContext()
    local backend=P.GuildBlacklist
    if backend then return backend.context() end
end
local function guildRecords()
    local token,status,scope=guildContext()
    if not scope then return {},nil,status end

    local backend=P.GuildBlacklist
    local entries=backend.list()
    local peers=token and backend.peerCount and backend.peerCount(token)
    local records={}
    for i,entry in ipairs(entries) do
        local key=P.GuildBlacklistName.Key(entry.name)
        records[i]={id=scope.."\0"..key,scope=scope,searchKey=key,fullName=entry.name,membership="guildBlacklist",
            class=entry.class,reasonIds=entry.reasonIds,note=entry.note and backend.canShareNote(entry.note) and entry.note or nil}
    end
    local checked,checkedStatus,checkedScope=guildContext()
    if checkedScope~=scope then return {},nil,checkedStatus end
    return records,scope,checkedStatus,checked==token and peers or nil,checked
end
local placeLabel=P.PlaceLabel
local edit=P.Field
local function fieldText(field)
    local value=field:GetText()
    value=P.manual.text(value)
    return value or ""
end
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
        if self.scrollbar then self.scrollbar:SetValue(offset) end
    end)
    view.content=content
    return view,label
end
local function rosterPointerBlocked()
    return S.scrim:IsShown() or (S.filterMenu:IsShown() and S.filterMenu:IsMouseOver())
end
local function selectRow(row)
    local record=row.record
    if not record or not row:IsVisible() or rosterPointerBlocked() then return end
    if guildPage() then
        local revision=paintRevision
        if S.searchBox:HasFocus() then S.searchBox:ClearFocus() end
        local _,_,scope=guildContext()
        if revision~=paintRevision or row.record~=record or not guildPage() or not row:IsVisible()
            or rosterPointerBlocked() then return end
        if scope~=record.scope then S.Refresh(); return end
    end
    S.compactDetail=true
    S.Select(record)
end
local function colorName(label,record,whiteRosterName,verifiedClass)
    label:SetTextColor(P.NameColor(record,whiteRosterName,verifiedClass))
end
-- A peer can delete and re-add the entry, so its open confirmation closes once it is unlisted.
local function closeStaleGuildDelete()
    local target=S.deleteTarget
    if not (target and target.guild) then return end
    local records,scope,status=guildRecords()
    -- Unsettled membership lists nothing and says nothing about the entry.
    if not scope and status~="no_guild" then return end
    local key=P.GuildBlacklistName.Key(target.name)
    for _,record in ipairs(records) do
        if record.searchKey==key then return end
    end
    S.deleteDialog:Hide()
end
local function paintPeers(peers)
    S.guildPeers:SetText(L("WhoWho guildmates detected: %s",type(peers)=="number" and peers or "—"))
end
function S.RefreshGuildPeers(token)
    if not (S.guildPeers and guildPage() and S.window:IsVisible() and S.guildPeers:IsShown()) then return end
    local revision=paintRevision
    local peers=P.GuildBlacklist.peerCount(token)
    -- The native clock read can re-enter and repaint the page; that paint is newer.
    if revision==paintRevision then paintPeers(peers) end
end
function S.RefreshGuildBlacklist()
    closeStaleGuildDelete()
    if S.editor then S.editor.RefreshGuildShare() end
    if guildPage() and S.window and S.window:IsVisible() then S.Refresh() end
    if S.settings and S.settings.RefreshGuildAvailability then S.settings:RefreshGuildAvailability() end
    if S.settings and S.window and S.section=="settings" then S.settings:RefreshSummary() end
end
local function requestGuildSync()
    local backend=P.GuildBlacklist
    if guildPage() and S.window:IsVisible() and backend and backend.requestSync then
        backend.requestSync()
        S.RefreshGuildBlacklist()
    end
end
function S.RefreshBlacklistMetadata()
    if S.window and S.window:IsVisible() and S.section=="blacklist" then S.Refresh() end
end
local deleteBusy = false
local function showDeleteError(issue)
    S.deleteDialog:SetHeight(97+S.deleteBodyEnd)
    S.deleteError:ClearAllPoints()
    S.deleteError:SetPoint("TOP",0,-(3+S.deleteBodyEnd))
    S.deleteError:SetText(L(issue))
end
-- Title format (one %s for the name) and body for each list.
local function deleteCopy(membership)
    local body
    if membership=="guildBlacklist" then body=L("Removed for the whole guild.")
    elseif membership=="blacklist" then body=L("Its encounters stay for 30 days.")
    else body=L("Removed from your friends list.") end
    return L("Delete %s?"),body
end
local function showDeleteDialog(record, target, issue)
    S.deleteTarget=target
    local guild=record.membership=="guildBlacklist"
    local blacklist=record.membership=="blacklist"
    local name=displayText(record.fullName)
    local r,g,b,a
    if guild then r,g,b,a=P.NameColor(nil,true,roster.DisplayClass(record,false))
    else r,g,b,a=P.NameColor(record,nil,blacklist and roster.DisplayClass(record,true) or nil) end
    local title,body=deleteCopy(record.membership)
    if issue then
        title,body=L("Could not delete entry"),name
    else
        -- The name keeps its class color inside the title.
        title=title:format(string.format("|cff%02x%02x%02x%s|r",math.floor(r*255+.5),math.floor(g*255+.5),math.floor(b*255+.5),name))
    end
    -- An explicit height clips the wrapped text and the measure with it, so measure unconstrained.
    S.deleteHeading:SetHeight(0)
    S.deleteHeading:SetText(title)
    local headingHeight=math.max(24,math.ceil(S.deleteHeading:GetStringHeight()))
    S.deleteHeading:SetHeight(headingHeight)
    S.deleteRule:ClearAllPoints()
    S.deleteRule:SetPoint("TOPLEFT",24,-(headingHeight+30)); S.deleteRule:SetPoint("TOPRIGHT",-24,-(headingHeight+30))
    S.deleteMessage:SetText(body)
    if issue then S.deleteMessage:SetTextColor(r,g,b,a) else S.deleteMessage:SetTextColor(unpack(C.muted)) end
    local bodyTop=headingHeight+38
    local bodyHeight=math.max(48,math.ceil(S.deleteMessage:GetStringHeight()))
    S.deleteMessage:ClearAllPoints()
    S.deleteMessage:SetPoint("TOP",0,-bodyTop)
    S.deleteMessage:SetHeight(bodyHeight)
    S.deleteBodyEnd=bodyTop+bodyHeight
    S.deleteDialog:SetHeight(70+S.deleteBodyEnd)
    S.deleteError:SetText("")
    S.deleteConfirm:SetShown(not issue)
    P.SetEnabled(S.deleteConfirm,not issue)
    S.deleteCancel.label:SetText(L(issue and "Close" or "Cancel"))
    S.deleteCancel:ClearAllPoints()
    S.deleteCancel:SetPoint("BOTTOM",issue and 0 or -(S.deleteConfirm:GetWidth()+12)/2,24)
    if issue then showDeleteError(issue) end
    S.deleteDialog:Show()
    S.deleteDialog:Raise()
end
local function deleteRecord(target)
    local ok, issue
    if target.guild then
        -- A paused transport resumes with a new write token; the read scope still identifies the same guild.
        local token,_,scope=guildContext()
        local called,result
        if token and scope==target.scope then called,result=pcall(P.GuildBlacklist.remove,target.name,token) end
        ok=called and (result=="removed" or result=="missing")
        issue="Deleting is unavailable."
    else
        ok,issue=P.manual.delete(target)
    end
    if ok then S.deleteDialog:Hide(); S.Select(nil) end
    return ok,issue
end
local function quickDeleteTime()
    local now=P.manual.nativeRead.read(GetTime)
    if type(now)=="number" and now==now and now>=0 and now<math.huge then return now end
end
local function renderBlacklistLastSeen(record)
    local A=P.manual
    local ledger=A.encounterLedger
    local store,revision=A.store,ledger.revision()
    local at,zone=ledger.latestBlacklistObservation(record)
    local text=at and P.FormatDate(at)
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
local function renderRecord(record, resetScroll)
    local d=S.detail
    if resetScroll then
        d.nameView:SetVerticalScroll(0); d.reasonView:SetVerticalScroll(0); d.noteView:SetVerticalScroll(0)
    end
    local guild,blacklist=guildPage(),blacklistPage()
    P.SetEnabled(S.editButton,not guild and record~=nil and P.manual.store~=nil)
    S.editButton:SetShown(not guild and record~=nil)
    S.editButton.icon:SetVertexColor(unpack(S.editButton:IsEnabled() and C.body or C.disabled))
    local draft=record and record.identityState=="unresolved"
    S.checkStatus:SetShown(not blacklist and record~=nil)
    do
        P.SetEnabled(S.checkStatus,P.manual.store~=nil and record~=nil and record.membership=="friend" and not draft)
        P.SetGlyph(S.checkStatus.icon,"checkStatus",S.checkStatus:IsEnabled() and C.muted or C.disabled)
    end
    if S.moveButton then
        P.SetEnabled(S.moveButton,not guild and record~=nil and not draft and P.manual.store~=nil)
        S.moveButton:SetShown(not guild and record~=nil)
        local toBlacklist=record==nil or record.membership=="friend"
        S.moveButton.tip=L(toBlacklist and "Move to Blacklist" or "Make friend")
        P.SetGlyph(S.moveButton.icon,toBlacklist and "blacklist" or "friends",S.moveButton:IsEnabled() and C.body or C.disabled)
    end
    d.attempt:SetTextColor(unpack(C.body))
    -- With nothing selected the pane shows only its one-line prompt.
    for _,field in ipairs({d.role,d.heading,d.current,d.attemptLabel,d.attempt,d.observationLabel,d.observation}) do
        field:SetShown(not blacklist and record~=nil)
    end
    d.meta:SetShown(record~=nil)
    d.nameView:SetShown(record~=nil); d.prompt:SetShown(record==nil)
    d.rule1:SetShown(record~=nil)
    d.rule2:SetShown(not blacklist or record~=nil)
    d.reasonLabel:SetShown(blacklist and record~=nil or false)
    d.reasonView:SetShown(blacklist and record~=nil or false)
    d.reasonLabel:SetText(L(guild and "Shared reasons" or "Reasons"))
    d.noteLabel:SetShown(not blacklist or record~=nil)
    d.noteView:SetShown(not blacklist or record~=nil)
    d.noteLabel:SetText(L(guild and "Shared note" or blacklist and "Personal note" or "Note"))
    local hasNote=record and record.note and record.note~=""
    d.noteCount:SetText(hasNote and not blacklist and (P.CharacterName.CountScalars(record.note) or #record.note).." / 256" or "")
    P.SetEnabled(S.addNote,S.editButton:IsEnabled())
    d.reasons:SetText(""); d.reasonLabels=nil
    if d.affiliation then
        local affiliation=not blacklist and record and (record.faction or record.quickAddFaction) or nil
        if affiliation and record.localChecksOnly then affiliation=affiliation.." · "..L("Local checks only") end
        if blacklist and not guild and record then affiliation=L(record.blacklistFaction or "Unknown") end
        if not blacklist and record and record.ruleset then
            local ruleset=L(record.ruleset)
            affiliation=affiliation and affiliation.." · "..ruleset or ruleset
        end
        d.factionLabel:SetShown(blacklist and not guild and record~=nil or false)
        d.affiliation:SetText(affiliation or "")
        d.affiliation:SetShown(affiliation~=nil)
    end
    if not record then
        rows.BindPresenceHover(d.statusHover,d.current,nil); rows.BindCheckHover(d.attemptHover,d.attempt,nil)
        d.name:SetText(""); d.prompt:SetText(L(guild and "Select a guild entry to see details" or blacklist and "Select an entry to see details" or "Select a friend to see details")); d.meta:SetText(""); d.role:SetText(""); d.note:SetText(""); d.current:SetText(""); d.observation:SetText(""); d.attempt:SetText(""); d.icon:Hide()
        if blacklist and not guild then renderBlacklistLastSeen(nil) end
    else
        local class=roster.DisplayClass(record,blacklist and not guild)
        d.name:SetText(guild and displayText(record.fullName) or record.fullName)
        -- Guild colors rely only on the shared class, while personal rows keep the established white fallback.
        colorName(d.name,not guild and record or nil,true,blacklist and class or nil)
        d.meta:SetText(blacklist and rows.ClassName(class) or L("%s  ·  Level %s",rows.ClassName(class),tostring(record.level or "?")))
        d.role:SetText(blacklist and "" or L(roleNames[record.role] or "No role"))
        local note=record.note and record.note~="" and record.note or L(guild and "No shared note." or "No note")
        d.note:SetText(guild and displayText(note) or note)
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
            if not guild and P.manual.validReasons(ids) and #ids>0 then
                d.reasonLabels={}
                for i,id in ipairs(ids) do d.reasonLabels[i]=P.manual.reasonLabel(id) end
            end
            d.icon:Hide()
            rows.BindPresenceHover(d.statusHover,d.current,nil); rows.BindCheckHover(d.attemptHover,d.attempt,nil)
            if not guild then renderBlacklistLastSeen(record) end
            return
        end
        local state,caption=roster.Presence(record)
        -- Last seen shows the online time when the status rests on it, else the sighting.
        local observation=record.onlineAt or record.observed
        observation=observation and rows.RecentDate(observation) or L("Never")
        d.observationLabel:SetText(L("Last seen"))
        local checked,checkHint=rows.CheckResult(record.attempt or "Not checked")
        local attempt=P.FormatDate(L(checked))
        -- A check that found nothing is "Not checked", not a failure: only real failures stay amber.
        if record.membership=="friend" and not draft and not checkHint and record.attemptWarning then d.attempt:SetTextColor(unpack(C.warning)) end
        local color=rows.PresenceColor(state,caption)
        d.current:SetText(L(caption))
        d.current:SetTextColor(unpack(color)); d.observation:SetText(observation); d.attempt:SetText(draft and L("Edit to add the full name.") or attempt)
        rows.BindCheckHover(d.attemptHover,d.attempt,not draft and checkHint and L(checkHint) or nil)
        rows.BindPresenceHover(d.statusHover,d.current,record)
        P.ShowRoleIcon(d.icon,record.role)
    end
end
function S.Select(record)
    P.ClearTooltip()
    S.selected=record; S.selectedId=record and record.id or nil
    S.Refresh(true)
end
local friendsChangedWhileHidden=false
function S.RefreshFriends()
    if not S.window then return end
    if S.section=="settings" then S.settings:RefreshSummary() end
    if S.section~="friend" then return end
    if S.window:IsVisible() then S.Refresh() else friendsChangedWhileHidden=true end
end
-- "Today"/"Yesterday" go stale at local midnight: while shown, one timer per day repaints the detail.
-- shortcut: DST days of 25 h fire an hour early (harmless re-arm), 23 h days an hour late once; the next show or repaint corrects it.
local midnightGeneration=0
local function watchMidnight(w)
    local arm
    local function fire(mine)
        if mine~=midnightGeneration then return end
        renderRecord(S.selected,false); S.ArrangeRecordText()
        arm(true)
    end
    -- again: re-arming from a timer, so an unreadable clock retries instead of stopping the watch.
    function arm(again)
        midnightGeneration=midnightGeneration+1
        local mine=midnightGeneration
        local nr=P.manual.nativeRead
        local newTimer=nr.member(C_Timer,"NewTimer")
        if type(newTimer)~="function" then return end
        local now=P.manual.encounterLedger.now()
        local t=now and nr.read(date,"*t",now)
        if type(t)~="table" or type(t.hour)~="number" or type(t.min)~="number" or type(t.sec)~="number" then
            if again then pcall(newTimer,60,function() if mine==midnightGeneration then arm(true) end end) end
            return
        end
        pcall(newTimer,86400-(t.hour*3600+t.min*60+t.sec)+1,function() fire(mine) end)
    end
    w:HookScript("OnShow",function() arm(false) end)
    w:HookScript("OnHide",function() midnightGeneration=midnightGeneration+1 end)
end
local function refreshAgedRecords()
    if P.manual.refreshSightingAge() then
        S.RefreshFriends()
        S.RefreshBlacklistMetadata()
    end
end
-- The page holding the first shown row; the final row's page reads pages/pages.
function S.RosterPage(total,size,pages) return S.offset>=total-size and pages or math.floor(S.offset/size)+1 end
-- Entries on this page before search and filters.
local function pageCount(records,section)
    local all=0
    for _,record in ipairs(records) do if record.membership==section then all=all+1 end end
    return all
end
-- The same totals as the page headers, for Settings. Nil while the guild list is unavailable.
function S.PageCount(section)
    if section=="guildBlacklist" then
        local _,_,scope=guildContext()
        return scope and #P.GuildBlacklist.list() or nil
    end
    return pageCount(S.records,section)
end
-- The total; "N of M" only while search or a filter narrows. The pager shows the page.
local function countText(total,all)
    local friends=S.section=="friend"
    if total<all then
        if friends then return L(all==1 and "%d of %d friend" or "%d of %d friends",total,all) end
        return L(all==1 and "%d of %d entry" or "%d of %d entries",total,all)
    end
    if friends then return L(total==1 and "%d friend" or "%d friends",total) end
    return L(total==1 and "%d entry" or "%d entries",total)
end
local function emptyText(guild,status,scope,records,all)
    if guild then
        if status=="no_guild" then return "You’re not in a guild. Guild sync is unavailable."
        elseif not scope then return "Guild Blacklist is unavailable."
        elseif #records==0 then return "No shared entries from your guild yet." end
    end
    if all==0 then return S.section=="friend" and "No friends yet" or "No entries yet" end
    return S.section=="friend" and "No friends match" or "No entries match"
end
local function paintNav()
    for key,button in pairs(S.nav) do
        button.selected=key==S.section; P.UpdateButton(button)
        P.Type(button.label,S.navFrame:GetWidth()==D.compactNavWidth and (button.selected and "compactSelected" or "compactNav") or (button.selected and "action" or "nav"))
        button.label:SetTextColor(unpack(button.selected and C.text or C.body))
        P.SetPaletteTint(button.icon,button.selected and C.copper or C.muted)
    end
end
function S.Refresh(resetSelectionScroll)
    if not S.window then return end
    local guild,blacklist=guildPage(),blacklistPage()
    local personal=blacklist and not guild
    paintRevision=paintRevision+1
    local revision=paintRevision
    local inviteContext=S.section=="friend" and P.manual.invite.context()
    local records,scope,status,peers,writeToken=S.records
    if guild then records,scope,status,peers,writeToken=guildRecords() end
    if revision~=paintRevision then return end
    if guild and not scope and S.searchBox:HasFocus() then
        S.searchBox:ClearFocus()
        if revision~=paintRevision then return end
    end
    if guild and scope~=guildScope then
        guildScope=scope
        S.offset=0; S.selected=nil; S.selectedId=nil; S.compactDetail=false
    end
    guildWriteToken=writeToken
    friendsChangedWhileHidden=false
    P.ClearTooltip()
    local query=fieldText(S.searchBox)
    local searchKey
    if guild then
        searchKey=function(text)
            return P.CharacterName.CountScalars(text) and P.GuildBlacklistName.Key(text)
        end
    end
    local favoriteCount
    S.filtered,favoriteCount=roster.Filter(records,{
        section=S.section, query=query, searchKey=searchKey, roleFilter=not blacklist and S.roleFilter,
        statusFilter=not blacklist and S.statusFilter, classFilter=S.classFilter,
        sortByName=true, descending=not S.sortByName,
        favoritesFirst=S.section=="friend", personalBlacklist=personal,
    })
    local anyBlacklist=S.section=="blacklist" or guild
    S.pageTitle:SetText(L(guild and "Guild Blacklist" or personal and "Personal Blacklist" or anyBlacklist and "Blacklist" or "Friends"))
    S.addButton.label:SetText(L(anyBlacklist and "Add entry" or "Add friend"))
    P.FitButton(S.addButton,112)
    if S.guildPeers then
        local showPeers=guild and scope~=nil
        if S.guildPeers:IsShown()~=showPeers then S.facetLayoutDirty=true end
        if showPeers then paintPeers(peers) else S.guildPeers:SetText("") end
        S.guildPeers:SetShown(showPeers)
    end
    local active=not guild and S.RefreshFilterMenu(blacklist) or 0
    local inline=S.section=="friend" or S.section=="blacklist"
    for key,link in pairs(S.facetLinks or {}) do
        link:SetShown(inline and (S.section=="friend" or key=="classFilter") or false)
    end
    if inline and not (S.layoutMode=="compact" and S.compactDetail) and not S.list:IsShown() then
        S.list:Show()
        S.facetLayoutDirty=true
    end
    if revision~=paintRevision then return end
    local visibleRows=S.RosterRowCount(); S.visibleRows=visibleRows
    if favoriteCount>0 then visibleRows=math.max(1,visibleRows-1) end
    local state=P.RosterModel.Reconcile(S.filtered,{
        selected=S.selected, selectedId=S.selectedId, revealSaved=S.revealSaved, savedOutside=S.savedOutside,
        offset=S.offset, visibleRows=visibleRows, compactDetail=S.compactDetail,
    })
    local selectionChanged=state.selected~=S.selected
    S.selected=state.selected; S.selectedId=state.selectedId; S.offset=state.offset
    S.revealSaved=state.revealSaved; S.savedOutside=state.savedOutside; S.compactDetail=state.compactDetail
    -- A guild snapshot can replace the selected row while preserving its scoped identity.
    local resetScroll=resetSelectionScroll or (not guild and selectionChanged and S.selected~=nil)
    if resetSelectionScroll or selectionChanged or guild then renderRecord(S.selected,resetScroll) end
    if revision~=paintRevision then return end
    for i,row in ipairs(S.rows) do
        local record=i<=visibleRows and S.filtered[S.offset+i] or nil
        local available,inviteIssue,muted
        row.compact=S.compactRows
        if guild then
            available=writeToken~=nil
        elseif personal then
            local mute=P.manual.chatMute
            available=mute.available() and mute.canMute(record)
            muted=available and mute.muted(record)
        elseif inviteContext then
            inviteIssue=P.manual.invite.issue(record,inviteContext)
            available=inviteIssue==nil
        end
        if revision~=paintRevision then return end
        rows.Bind(row,record,S.section,S.selectedId,available,inviteIssue,muted)
    end
    local total,all=#S.filtered,pageCount(records,S.section)
    -- The wheel moves one row at a time, so the last page is the one that shows the final row.
    local size=math.max(1,visibleRows); S.pageSize=size
    local pages=math.max(1,math.ceil(total/size))
    S.pager:SetPage(S.RosterPage(total,size,pages),pages,S.offset>0,S.offset<total-size)
    S.count:SetText(countText(total,all))
    S.ArrangeRoster(S.count:GetStringWidth())
    S.ArrangeFavoriteRows(favoriteCount,visibleRows,total)
    for _,row in ipairs(S.rows) do
        rows.FitName(row,row.subWidth,not blacklist)
        rows.PlaceSubLine(row)
    end
    local rosterPage=S.section=="friend" or S.section=="blacklist" or guild
    local noResults=total==0 and rosterPage
    S.emptyLabel:SetText(L(emptyText(guild,status,scope,records,all))); S.emptyLabel:SetShown(noResults)
    -- Clearing search or filters only helps when the page holds entries they hide.
    local hidden=noResults and all>0
    local canSearch=not guild or scope~=nil
    S.searchBox:SetShown(canSearch); S.filterToggle:SetShown(not guild and not inline); S.sortButton:SetShown(canSearch)
    if S.resetFacets then S.resetFacets:SetShown(inline and active>0 or false) end
    if not canSearch then S.filterMenu:Hide() end
    S.clearSearch:SetShown(hidden and canSearch and query~="")
    S.searchClear:SetShown(blacklist and canSearch and not noResults and query~="" or false)
    S.clearFilters:SetShown(hidden and canSearch and active>0)
    if S.guildPeers then
        P.SetEnabled(S.addButton,guild and writeToken~=nil and type(P.GuildBlacklist.add)=="function"
            or (not guild and P.manual.store~=nil))
    end
    S.emptyAdd.label:SetText(L(anyBlacklist and "Add entry" or "Add friend")); S.emptyAdd:SetWidth(S.addButton:GetWidth())
    P.SetEnabled(S.emptyAdd,S.addButton:IsEnabled()); S.emptyAdd:SetShown(noResults and all==0 and not guild)
    S.savedNotice:SetText(L(S.revealReason or "Saved outside current results")); S.savedNotice:SetShown(S.savedOutside==true); S.returnResults:SetShown(S.savedOutside==true)
    S.editButton.tip=L(anyBlacklist and "Edit entry" or "Edit friend")
    S.ArrangeRecordText()
    local compact=S.layoutMode=="compact"
    S.list:SetShown(rosterPage and not (compact and S.compactDetail))
    S.details:SetShown(rosterPage and (not compact or S.compactDetail))
    S.settings:SetShown(S.section=="settings"); S.encounters:SetShown(S.section=="encounters")
    S.achievements:SetShown(S.section=="achievements")
    S.backButton:SetShown(rosterPage and compact and S.compactDetail)
    S.addButton:SetShown(rosterPage)
    if S.UpdateBatchRefresh then S.UpdateBatchRefresh() end
    S.searchLabel:SetText(L(guild and "Search guild blacklist" or anyBlacklist and "Search blacklist" or "Search friends"))
    S.columnInvite:SetText(L(anyBlacklist and "Mute" or "Invite"))
    S.backButton.label:SetText(L(guild and "Back to list" or anyBlacklist and "Back to blacklist" or "Back to friends")); P.FitButton(S.backButton,0)
    S.sortButton.label:SetText(L(S.sortByName and "Character · A–Z" or "Character · Z–A"))
    paintNav()
    if S.editor then S.editor.RefreshNameColor() end
    if S.section=="settings" then S.settings:RefreshSummary() end
end
function S.SetSection(section)
    if S.scrim and S.scrim:IsShown() then return end
    if section==S.section then
        if S.compactDetail and S.layoutMode=="compact" then
            S.compactDetail=false; if S.savedOutside then S.revealSaved=false; S.savedOutside=false; S.Select(nil) else S.Refresh() end
        end
        return
    end
    P.ClearTooltip()
    if S.editor then S.editor.Hide(); S.copyDialog:Hide(); S.filterMenu:Hide() end
    local previous=S.section
    if S.searchBox:HasFocus() then S.searchBox:ClearFocus() end
    if S.section~=previous then return end
    S.pageFilters[S.section]={role=S.roleFilter,class=S.classFilter,status=S.statusFilter,facet=S.filterFacet,
        query=fieldText(S.searchBox),offset=S.offset,selected=not S.savedOutside and S.selected or nil,
        sorted=S.sortByName}
    local filters=S.pageFilters[section] or {}
    S.roleFilter=filters.role; S.classFilter=filters.class; S.statusFilter=filters.status
    S.sortByName=filters.sorted~=false
    S.filterFacet=filters.facet or (section=="friend" and "roleFilter" or "classFilter")
    S.section=section; S.compactDetail=false; S.revealSaved=false; S.savedOutside=false
    S.switchingPage=true
    S.searchBox:SetText(filters.query or "")
    S.switchingPage=false; S.lastQuery=fieldText(S.searchBox)
    S.offset=filters.offset or 0
    S.Select(filters.selected)
    if section=="guildBlacklist" then requestGuildSync() end
end
function S.OpenEncounter(episode,ownsBanner)
    local A=P.manual
    local ledger,store,region=A.encounterLedger,A.store,A.region
    local id,key=episode.id,episode.key
    local function owns()
        return A.nativeRead.read(GetCurrentRegion)==region and A.store==store and A.region==region and ownsBanner()
    end
    if not ownsBanner() then return end
    local now=ledger.now()
    if not owns() or not ledger.matchesGroup(region,now,id,key) then return end
    S.Open()
    if S.scrim:IsShown() or not owns() or not ledger.matchesGroup(region,now,id,key) then return end
    S.SetSection("encounters")
    if S.section=="encounters" and ownsBanner() then S.encounters:Refresh(id,episode,owns) end
end
local function openEncounterGuildEntry(row,ownsSelection)
    local ledger=P.manual.encounterLedger
    local key=P.GuildBlacklistName.Key(row.name)
    if not key or not ledger.guildReasonIds(row) or not ownsSelection() or S.scrim:IsShown() then return end
    S.SetSection("guildBlacklist")
    if not ownsSelection() or S.section~="guildBlacklist" or S.scrim:IsShown() or not ledger.guildReasonIds(row) then return end
    for _,record in ipairs((guildRecords())) do
        if record.searchKey==key then
            S.revealReason="Entry outside current results"
            S.revealSaved,S.savedOutside,S.compactDetail=true,false,true
            S.Select(record)
            return
        end
    end
end
local function openEncounterBlacklist(row,ownsSelection)
    local ledger=P.manual.encounterLedger
    if row.playerId>=1e9 then return openEncounterGuildEntry(row,ownsSelection) end
    if not ledger.blacklistRecord(row) or not ownsSelection() or S.scrim:IsShown() then return end
    S.SetSection("blacklist")
    local record=ledger.blacklistRecord(row)
    if not record or not ownsSelection() or S.section~="blacklist" or S.scrim:IsShown() then return end
    S.revealReason="Entry outside current results"
    S.revealSaved,S.savedOutside,S.compactDetail=true,false,true
    S.Select(record)
end
-- shownBatch: message on refreshStatus now. supersededBatch: message a newer footer text replaced; it stays hidden until the batch message changes.
local shownBatch,supersededBatch
local function createBatchRefreshControls(w,list)
    local help="Checks your group, guild, and Recent Allies. Check status can also try Who for an eligible Friend."
    do
        local batch=P.manual.batchRefresh
        S.refreshStatus=placeLabel(w,"",24,-689,"meta",C.muted)
        S.refreshStatus:SetWordWrap(false)
        -- Icon-only: the name, help and countdown live in the tooltip.
        S.refreshButton=P.Button(list,"",32,32,function(button)
            if S.section~="friend" or not button:IsVisible() or rosterPointerBlocked() then return end
            supersededBatch=nil
            batch.run()
            S.Refresh()
        end)
        S.refreshNow=S.refreshButton
        local function tip()
            local busy,seconds=batch.state()
            local line=busy and L("Refreshing…") or seconds==nil and L("Refresh is unavailable right now.")
                or seconds>0 and L("Ready in %d s",seconds)
            return L("Refresh rosters").."\n"..L(help)..(line and "\n"..line or "")
        end
        P.Tooltip(S.refreshButton,tip)
        local elapsed=0
        local function tick(_,delta)
            elapsed=elapsed+delta
            if elapsed>=0.25 then
                elapsed=0
                S.UpdateBatchRefresh()
            end
        end
        function S.UpdateBatchRefresh()
            local button=S.refreshButton
            button:SetShown(S.section=="friend")
            if not button:IsVisible() then
                button:SetScript("OnUpdate",nil)
                elapsed=0
                S.refreshStatus:Hide(); shownBatch=nil
                S.footer:Show()
                return
            end
            local busy,seconds,message,issue=batch.state()
            local cooling=seconds and seconds>0
            if GameTooltip:GetOwner()==button and GameTooltip:IsShown() then P.ShowTooltip(button,tip()) end
            local enabled=seconds~=nil and not busy and not cooling
            if button:IsEnabled()~=enabled then P.SetEnabled(button,enabled) end
            button:SetScript("OnUpdate",cooling and tick or nil)
            local status=L(message or "")
            if S.refreshStatus:GetText()~=status then S.refreshStatus:SetText(status) end
            P.SetPaletteText(S.refreshStatus,issue and C.warning or C.muted)
            if message~=supersededBatch then supersededBatch=nil end
            local show=message~=nil and supersededBatch==nil
            shownBatch=show and message or nil
            S.refreshStatus:SetShown(show)
            S.footer:SetShown(not show)
        end
        w:HookScript("OnShow",S.UpdateBatchRefresh)
        w:HookScript("OnShow",function()
            local needsVisibleLayout=S.facetLayoutHidden and S.list:IsVisible()
                and (S.section=="friend" or S.section=="blacklist")
            if needsVisibleLayout then S.facetLayoutDirty=true end
            if needsVisibleLayout or friendsChangedWhileHidden then S.Refresh() end
        end)
        w:HookScript("OnHide",S.UpdateBatchRefresh)
        watchMidnight(w)
    end
    S.refreshButton.iconOnly=true; S.refreshButton.label:Hide()
    P.ButtonIcon(S.refreshButton,"refreshAll",22)
end
local guildShareNotice
function S.ResetFooter()
    S.footer:SetText(L(P.manual.error or "Manual checks use target, group, guild and Recent Allies."))
    S.footer:SetTextColor(unpack(P.manual.error and C.warning or C.muted))
    guildShareNotice=nil
end
-- Amber is for a failure or refusal; pass issue=true for those only.
local function showFooter(message,issue)
    local text=L(message)
    S.footer:SetText(text); S.footer:SetTextColor(unpack(issue and C.warning or C.muted)); S.footer:Show()
    if shownBatch then supersededBatch,shownBatch=shownBatch,nil; S.refreshStatus:Hide() end
    return text
end
local function copyRosterRow(row)
    if not guildPage() and row.record and not rosterPointerBlocked() then S.Copy(row.record) end
end
local favoriting,muting=false,false
local function favoriteRosterRow(row,_,_,press)
    local record=row.record
    if not record or record.membership~="friend" or favoriting or rosterPointerBlocked() then return end
    if press and press.record.favorite~=record.favorite then return end
    favoriting=true
    local saved,issue=P.manual.setFavorite(record,not record.favorite)
    favoriting=false
    if saved then S.Refresh()
    else showFooter(issue,true) end
end
local function inviteOrMuteRosterRow(row,button,key,press)
    local record=row.record
    if guildPage() or not record then return end
    if S.section=="blacklist" then
        local binding,muted=row.binding,row.chatMuted
        if key~="LeftButton" or muting or (press and (press.binding~=binding or press.muted~=muted)) then return end
        muting=true
        local saved,issue=P.manual.setChatMuted(record,muted,function()
            return button:IsVisible() and not rosterPointerBlocked()
        end,function()
            return S.section=="blacklist" and row.binding==binding and row.chatMuted==muted
        end)
        muting=false
        if saved then S.Refresh(); return end
        showFooter(issue,true)
        return
    end
    if rosterPointerBlocked() then return end
    local sent,message=P.manual.invite.request(record)
    showFooter(message,not sent)
end
local function requestGuildDelete(row,record)
    local owner=row.inputOwner
    local token,_,scope=guildContext()
    if row.inputOwner~=owner or not guildPage() or not row:IsVisible() or rosterPointerBlocked() then return end
    if not token or scope~=record.scope then S.Refresh(); return end
    showDeleteDialog(record,{guild=true,name=record.fullName,scope=record.scope})
    -- Can refresh and rebind rows at once, so the dialog target is captured first.
    requestGuildSync()
end
local function deleteRosterRow(row,_,_,press)
    local record=row.record
    local guild=guildPage()
    -- Guild records are rebuilt on refresh; bindClick already rejects a press whose row changed entry.
    if not record or (not guild and press and press.record~=record) or deleteBusy or rosterPointerBlocked() then return end
    if guild then
        deleteBusy=true
        requestGuildDelete(row,record)
        deleteBusy=false
        return
    end
    local target={id=record.id,region=record.region,fullName=record.fullName,guid=record.guid,membership=record.membership}
    deleteBusy=true
    if P.db.skipDeleteConfirmation then
        local now=quickDeleteTime()
        if row.record==record and not rosterPointerBlocked() then
            local last=row.lastQuickDelete
            if not now then
                showDeleteDialog(record,target)
            elseif last==true or (last and now<last) then
                row.lastQuickDelete=now
            elseif not last or now-last>=0.5 then
                -- A second click on this button can hit a different entry after the row rebinds.
                local ok,issue=deleteRecord(target)
                if ok then row.lastQuickDelete=quickDeleteTime() or true else showDeleteDialog(record,nil,issue) end
            end
        end
    else
        showDeleteDialog(record,target)
    end
    deleteBusy=false
end
local function lookupSavedBlacklistClass(record)
    if not P.manual.whoLookup.canCheckBlacklist(record) then return end
    local notified, previousText
    local progress={["Class found locally."]=true,["Class found through Who."]=true,["Checking Who…"]=true,
        ["Who check already running."]=true,["Who result has no class."]=true}
    local function notify(subject,message)
        notified=true
        if S.window:IsVisible() and S.section=="blacklist" and S.selected and roster.SameIdentity(S.selected,subject)
            and S.selected.updatedAt==subject.updatedAt and (not previousText or S.footer:GetText()==previousText) then
            previousText=showFooter(message,not progress[message])
        end
    end
    local message=P.manual.whoLookup.requestBlacklist(record,notify)
    S.RefreshBlacklistMetadata()
    if message or not notified then notify(record,message or "Who check unavailable.") end
end
local function shareGuildBlacklist(saved,scope,approval)
    local backend=P.GuildBlacklist
    if not approval or not backend or not P.manual.store then return "unavailable" end
    local record=P.manual.store.get(saved.id)
    if not record or record.region~=saved.region or record.fullName~=saved.fullName
        or record.guid~=saved.guid or record.membership~="blacklist" then return "unavailable" end
    local ok,result=pcall(backend.share,record,scope,approval)
    return ok and result or "unavailable"
end
local guildAddErrors={
    limit="Guild Blacklist is full.",
    invalid_name="Enter two name parts separated by a space.",
    invalid_reasons="Select at least one reason before saving.",
    invalid_note="This note cannot be shared with your guild.",
    self="You can't add your current character.",
}
-- add never returns "deleted"; only share does.
local function personalSaveMessage(result)
    return result=="limit" and "Saved to your Blacklist. Guild list full."
        or result=="deleted" and "Saved to your Blacklist. Deleted from guild list."
        or "Saved to your Blacklist. Guild sharing unavailable."
end
local function saveGuildBlacklist(name,reasons,sharedNote,scope,alsoPersonal,note,ownsSave)
    local backend=P.GuildBlacklist
    local A=P.manual
    local region=A.region
    local unavailable="Guild Blacklist is unavailable."
    if not backend or not backend.add then return nil,unavailable end
    local personal
    local function ownsPersonal()
        if not personal then return true end
        local current=A.store and A.store.get(personal.id)
        return current and current.region==personal.region and current.fullName==personal.fullName
            and current.guid==personal.guid and current.membership=="blacklist"
    end
    local function ownsGuild()
        if ownsSave and not ownsSave() then return false end
        local current,status=backend.context()
        local nativeRegion=A.nativeRead.read(GetCurrentRegion)
        return nativeRegion==region and A.region==region and (not ownsSave or ownsSave())
            and current==scope and status=="ready" and guildPage() and S.editor.IsShown()
            and S.list:IsVisible() and ownsPersonal()
    end
    if not ownsGuild() then return nil,unavailable end
    local personalSaved=false
    if alsoPersonal then
        local existing=A.store and A.store.find(A.region,name)
        if existing and existing.membership~="blacklist" then return nil,"Uncheck personal Blacklist or remove the Friends entry first." end
        personal=existing
        if not ownsGuild() then return nil,unavailable end
        if not existing then
            local saved,issue=A.save(nil,"blacklist",name,note,nil,reasons,nil,nil,ownsGuild)
            if not saved then return nil,issue end
            personal=saved
        end
        personalSaved=true
    end
    local ok,result
    if ownsGuild() then ok,result=pcall(backend.add,name,reasons,sharedNote,scope,ownsGuild) end
    if ok and (result=="shared" or result=="unchanged") then
        S.RefreshGuildBlacklist()
        return true
    end
    if personalSaved and ownsPersonal() then
        return nil,personalSaveMessage(result)
    end
    return nil,guildAddErrors[result] or unavailable
end
function S.Create()
    if S.window then return end
    S.records = P.manual.records; S.pageFilters={}; S.section = "friend"; S.offset = 0; S.sortByName=true; S.rows = {}; S.nav = {}
    local w = CreateFrame("Frame", "WhowhoPreviewWindow", UIParent)
    S.window = w; w:SetSize(D.windowWidth,D.windowHeight); w:SetPoint("CENTER"); w:SetFrameStrata("DIALOG"); w:SetToplevel(true); w:SetMovable(true); w:SetClampedToScreen(true); w:EnableMouse(true); w:RegisterForDrag("LeftButton")
    w:SetScript("OnDragStart", function(self) self:StartMoving() end)
    w:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); local point, _, relativePoint, x, y = self:GetPoint(); P.db.position={point=point, relativePoint=relativePoint, x=x, y=y} end)
    w:SetScript("OnMouseDown", function(self) self:Raise() end)
    do
        local ageElapsed=0
        w:HookScript("OnUpdate",function(_,elapsed)
            ageElapsed=ageElapsed+elapsed
            if ageElapsed<1 then return end
            ageElapsed=0
            refreshAgedRecords()
        end)
    end
    w:SetScript("OnHide", function() P.ClearTooltip(); if S.editor then S.editor.Hide(); S.copyDialog:Hide(); if S.deleteDialog then S.deleteDialog:Hide() end; S.filterMenu:Hide(); S.settings:CancelScale() end end)
    P.TintCaseMaterial(P.Material(w,"Case",caseMargins))
    local rim=CreateFrame("Frame",nil,w); rim:SetAllPoints(w); rim:SetFrameLevel(w:GetFrameLevel()+3)
    P.Material(rim,"Rim",{20,20,20,20})
    if P.db.position then local p=P.db.position; w:ClearAllPoints(); w:SetPoint(p.point, UIParent, p.relativePoint, p.x, p.y) end
    w:SetScale(P.db.scale or 1); w:Hide()
    table.insert(UISpecialFrames, "WhowhoPreviewWindow")
    local badge = w:CreateTexture(nil, "ARTWORK"); badge:SetSize(58,58); badge:SetPoint("TOPLEFT",24,-7); badge:SetTexture(P.media.."MascotBadge.tga")
    local brand=P.Label(w,"WhoWho","brand",C.text); brand:SetPoint("LEFT",badge,"RIGHT",12,0)
    -- Footer band: neutral fill under the panes with a bronze top rule.
    S.footerBand=w:CreateTexture(nil,"BORDER"); P.SetPaletteFill(S.footerBand,C.raised)
    S.footerBand:SetPoint("TOPLEFT",D.frameInset,-(D.headerHeight+D.paneHeight)); S.footerBand:SetPoint("BOTTOMRIGHT",-D.frameInset,D.frameInset)
    S.footerRule=w:CreateTexture(nil,"ARTWORK"); P.SetPaletteFill(S.footerRule,C.copper); S.footerRule:SetHeight(1)
    S.footerRule:SetPoint("TOPLEFT",S.footerBand,"TOPLEFT"); S.footerRule:SetPoint("TOPRIGHT",S.footerBand,"TOPRIGHT")
    local headerRule=w:CreateTexture(nil,"BORDER"); headerRule:SetPoint("TOPRIGHT",-57,-21); headerRule:SetSize(1,30); headerRule:SetColorTexture(unpack(C.line))
    S.closeButton=P.Button(w,"",36,36,function() w:Hide() end,"action"); S.closeButton:SetPoint("TOPRIGHT",-12,-18); P.ButtonIcon(S.closeButton,"close",25)
    local nav=CreateFrame("Frame",nil,w); S.navFrame=nav
    P.Material(nav,"Rail")
    local railTint=nav:CreateTexture(nil,"BACKGROUND",nil,1)
    railTint:SetAllPoints(nav); railTint:SetAlpha(.62)
    P.SetPaletteFill(railTint,C.railTint)
    P.PaneEdge(nav,"RIGHT")
    local sections={{"friend","Friends","friends"},{"blacklist","Blacklist","blacklist"},{"encounters","Encounters","encounters"},{"settings","Settings","settings"}}
    table.insert(sections,3,{"guildBlacklist","Guild Blacklist","guildBlacklist","Guild\nBlacklist"})
    table.insert(sections,5,{"achievements","Achievements","trophy","Achieve-\nments"})
    for i,item in ipairs(sections) do
        local button=P.Button(nav,L(item[2]),140,38,function() S.SetSection(item[1]) end,"nav")
        button.caption=item[2]; button.compactCaption=item[4]
        button.icon=P.Glyph(button,item[3],22,C.muted); button.index=i
        S.nav[item[1]]=button
        button:HookScript("OnEnter",function(self) if nav:GetWidth()==D.compactNavWidth then P.ShowTooltip(self,L(item[2])) end end)
        button:HookScript("OnLeave",function(self) P.HideTooltip(self) end)
    end
    local list=CreateFrame("Frame",nil,w); S.list=list; list:SetPoint("TOPLEFT",D.frameInset+D.wideNavWidth,-D.headerHeight); list:SetSize(D.windowWidth-2*D.frameInset-D.wideNavWidth-D.wideDetailWidth,D.paneHeight); P.Paint(list,C.panel)
    S.rosterHeader=P.PageHeader(list,65)
    S.pageTitle=placeLabel(list,"Friends",24,-23,"page",C.text)
    S.count=P.Label(list,"","small",C.muted); S.count:SetHeight(34); S.count:SetJustifyV("MIDDLE"); S.count:SetWordWrap(false)
    do
        S.guildPeers=placeLabel(list,"",24,-64,"meta",C.muted)
        S.guildPeers:Hide()
    end
    S.searchBox=edit(list,310,36); S.searchBox:SetPoint("TOPLEFT",24,-78); S.lastQuery=""
    S.searchBox:SetScript("OnTextChanged",function(self)
        if S.searchLabel then S.searchLabel:SetShown(fieldText(self)=="" and not self:HasFocus()) end
        if S.switchingPage then return end
        -- The client refires this script during layout without a text change; that must not reset scroll.
        local query=fieldText(self)
        if query==S.lastQuery then return end
        S.lastQuery=query
        S.offset=0; S.revealSaved=false; S.savedOutside=false; S.Refresh()
    end)
    S.searchBox:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    S.searchBox:SetTextInsets(36,12,4,4); S.searchIcon=P.Glyph(S.searchBox,"search",20,C.muted); S.searchIcon:SetPoint("LEFT",10,0)
    S.searchLabel=placeLabel(S.searchBox,"Search friends",36,-10,"small",C.muted)
    S.searchClear=P.Button(S.searchBox,"",28,28,function()
        if not rosterPointerBlocked() then S.searchBox:SetText("") end
    end,"action")
    S.searchClear:SetPoint("RIGHT",-4,0); P.ButtonIcon(S.searchClear,"close",16)
    P.Tooltip(S.searchClear,L("Clear search")); S.searchClear:Hide()
    S.searchBox:HookScript("OnEditFocusGained",function() S.searchLabel:Hide() end)
    S.searchBox:HookScript("OnEditFocusLost",function(self) S.searchLabel:SetShown(fieldText(self)=="") end)
    S.addButton=P.Button(list,L("Add friend"),136,34,function(self)
        if not self:IsVisible() or rosterPointerBlocked() then return end
        if guildPage() then
            local expected,revision=guildWriteToken,paintRevision
            if S.searchBox:HasFocus() then S.searchBox:ClearFocus() end
            local token,status=guildContext()
            if not expected or token~=expected or status~="ready" then S.Refresh(); return end
            if revision==paintRevision and guildPage() and self:IsVisible() and not rosterPointerBlocked() then
                S.editor.Open(nil,"blacklist",nil,nil,nil,token)
            end
            return
        end
        if S.section=="blacklist" then
            local A = P.manual
            local store,region=A.store,A.region
            local name,guid=A.playerAddIdentity("target",store,region)
            local evidence,changed
            if name then evidence,changed=A.captureBlacklistMetadata("target",store,region,name,guid,"Target") end
            if S.scrim:IsShown() or S.section~="blacklist" then return end
            if name and not changed then S.editor.OpenForPlayer("blacklist",name,evidence); return end
        end
        S.editor.Open(nil,S.section,fieldText(S.searchBox),#S.filtered==0)
    end,"Primary"); S.addButton:SetPoint("TOPRIGHT",-24,-25); P.ButtonIcon(S.addButton,"plus")
    P.CreateRosterFilters(list,S)
    S.emptyLabel=placeLabel(list,"No friends yet",40,-175,"body",C.muted)
    S.clearSearch=P.Button(list,L("Clear search"),120,30,function() S.searchBox:SetText("") end); S.clearSearch:SetPoint("TOPLEFT",40,-205)
    P.RoundButton(S.clearSearch); P.FitButton(S.clearSearch,0)
    -- Anchored to Clear search so Layout's empty-state offset moves both.
    S.emptyAdd=P.Button(list,L("Add friend"),136,34,function() S.addButton:Click() end,"Primary")
    S.emptyAdd:SetPoint("TOPLEFT",S.clearSearch,"TOPLEFT"); P.ButtonIcon(S.emptyAdd,"plus"); S.emptyAdd:Hide()
    S.sortButton=P.Button(list,L("Character · A–Z"),190,30,function()
        if S.scrim:IsShown() or S.filterMenu:IsShown() then return end
        S.sortByName=not S.sortByName
        S.offset=0
        S.Refresh()
    end,"action")
    S.sortButton:SetPoint("TOPLEFT",32,-118)
    P.Type(S.sortButton.label,"column")
    S.sortButton.label:ClearAllPoints()
    S.sortButton.label:SetPoint("LEFT",8,0)
    S.sortCaret=P.ActionGlyph(S.sortButton,"caret",14,C.muted)
    S.sortCaret:SetPoint("LEFT",S.sortButton.label,"RIGHT",6,0)
    S.columnRole=placeLabel(list,"Role",300,-123,"column",C.muted)
    S.columnPresence=placeLabel(list,"Status",369,-123,"column",C.muted)
    S.columnCopy=P.Label(list,L("Copy"),"column",C.muted); S.columnCopy:SetPoint("TOP",list,"TOPRIGHT",-87,-123)
    S.columnInvite=P.Label(list,L("Invite"),"column",C.muted); S.columnInvite:SetPoint("TOP",list,"TOPRIGHT",-43,-123)
    S.columnCopy:Hide(); S.columnInvite:Hide()
    S.rosterRule=P.Rule(list,24,149,24)
    do
        S.favoriteBand=P.SectionBand(list); S.otherFriendsBand=P.SectionBand(list)
        S.favoriteBand:Hide(); S.otherFriendsBand:Hide()
    end
    S.rows=rows.Create(list,{
        blocked=rosterPointerBlocked, select=selectRow, copy=copyRosterRow,
        favorite=favoriteRosterRow, inviteOrMute=inviteOrMuteRosterRow, delete=deleteRosterRow,
    })
    S.pager=P.Pager(list,function(page)
        if rosterPointerBlocked() then return end
        -- Step by the shown page (the wheel leaves the offset off the page grid); the last page starts at the end offset.
        local size,total=S.pageSize,#S.filtered
        local current=S.RosterPage(total,size,math.max(1,math.ceil(total/size)))
        local target=math.max(1,page>S.pager.page and current+1 or current-1)
        S.offset=math.max(0,math.min((target-1)*size,total-size))
        S.Refresh()
    end,rosterPointerBlocked)
    list:EnableMouseWheel(true); list:SetScript("OnMouseWheel",function(_, delta) if not rosterPointerBlocked() then S.offset=S.offset-delta; S.Refresh() end end)
    S.footer=placeLabel(w,"",24,-689,"meta",C.muted)
    createBatchRefreshControls(w,list)
    local details=CreateFrame("Frame",nil,w); S.details=details; details:SetPoint("TOPLEFT",D.windowWidth-D.frameInset-D.wideDetailWidth,-D.headerHeight); details:SetSize(D.wideDetailWidth,D.paneHeight); S.detailsPaper=P.Material(details,"Paper"); S.blacklistDetailsBackground=P.Paint(details,C.raised)
    S.blacklistDetailsBackground:Hide(); P.PaneEdge(details,"LEFT")
    S.backButton=P.Button(details,L("Back"),90,32,function() S.compactDetail=false; if S.savedOutside then S.revealSaved=false; S.savedOutside=false; S.Select(nil) else S.Refresh() end end)
    P.ButtonIcon(S.backButton,"back"); P.RoundButton(S.backButton); S.backButton:Hide()
    S.savedNotice=placeLabel(details,"Saved outside current results",24,-485,"small",C.muted)
    S.returnResults=P.Button(details,L("Return to results"),138,34,function() S.revealSaved=false; S.savedOutside=false; S.compactDetail=false; S.Select(nil) end); S.returnResults:SetPoint("BOTTOMLEFT",24,70)
    P.RoundButton(S.returnResults); P.FitButton(S.returnResults,0)
    local d={}; S.detail=d
    d.noteEdge,d.noteFill=P.NoteInset(details)
    d.nameView,d.name=readable(details,"record",C.text)
    d.meta=placeLabel(details,"",25,-64,"body",C.body)
    d.prompt=placeLabel(details,"",25,-64,"body",C.muted); d.prompt:SetWordWrap(true); d.prompt:SetJustifyV("TOP")
    do
        d.affiliation=placeLabel(details,"",25,-88,"small",C.muted)
        d.affiliation:Hide()
        d.factionLabel=placeLabel(details,"Faction",25,0,"small",C.muted); d.factionLabel:Hide()
    end
    d.role=P.Label(details,"","body",C.body); d.role:SetHeight(24); d.role:SetPoint("LEFT",d.meta,"RIGHT",32,0); d.role:SetJustifyH("LEFT")
    d.icon=P.RoleIcon(details,d.role,18,4)
    d.reasonLabel=placeLabel(details,"Reasons",25,0,"small",C.muted)
    d.reasonView,d.reasons=readable(details,"body",C.body)
    d.noteView,d.note=readable(details,"body",C.body)
    do
        local bar=CreateFrame("Slider",nil,details)
        bar:SetOrientation("VERTICAL"); bar:SetWidth(12)
        bar:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
        P.SetPaletteTint(bar:GetThumbTexture(),C.controlBorder)
        bar:SetScript("OnValueChanged",function(_,value) d.noteView:SetVerticalScroll(value) end)
        bar:Hide(); d.noteView.scrollbar=bar
    end
    d.heading=placeLabel(details,"Status",25,-177,"small",C.muted)
    do
        d.statusHover=CreateFrame("Frame",nil,details); d.statusHover:EnableMouse(true)
        d.statusHover:SetScript("OnEnter",function(self) local hint=S.selected and rows.PresenceHint(S.selected); if hint and not rosterPointerBlocked() then P.ShowTooltip(self,hint) end end)
        d.statusHover:SetScript("OnLeave",function(self) P.HideTooltip(self) end)
    end
    d.current=placeLabel(details,"",49,-215,"body",C.body)
    d.current:SetHeight(24); d.current:SetJustifyV("MIDDLE")
    d.observationLabel=placeLabel(details,"Last seen",25,-248,"small",C.muted)
    d.observation=placeLabel(details,"",116,-247,"body",C.body)
    d.attemptLabel=placeLabel(details,"Checked",25,-274,"small",C.muted)
    d.attempt=placeLabel(details,"",116,-273,"body",C.body)
    d.attemptHover=CreateFrame("Frame",nil,details); d.attemptHover:EnableMouse(true); d.attemptHover:Hide()
    d.attemptHover:SetScript("OnEnter",function(self) if self.checkHint and not rosterPointerBlocked() then P.ShowTooltip(self,self.checkHint) end end)
    d.attemptHover:SetScript("OnLeave",function(self) P.HideTooltip(self) end)
    d.noteLabel=placeLabel(details,"Personal note",25,-336,"small",C.muted)
    d.rule1=P.Rule(details,25,160,25); d.rule2=P.Rule(details,25,319,25)
    -- Friends detail: dotted row rules, note count and the empty-note box.
    d.leaders=P.Dashes(details,1,3,C.rowRule); d.reasonChips=P.ChipFlow(details); d.boxDashes=P.Dashes(details,4,3,C.line)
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
    function S.EditSelected() if S.selected and not guildPage() and not rosterPointerBlocked() then S.editor.Open(S.selected,S.section,fieldText(S.searchBox),#S.filtered==0) end end
    S.editButton=toolbarButton("edit",S.EditSelected)
    do
        S.moveButton=toolbarButton("blacklist",function()
            if not S.selected or guildPage() or rosterPointerBlocked() then return end
            if S.selected.membership=="friend" then S.editor.Open(S.selected,"blacklist",fieldText(S.searchBox),false,true); return end
            local moved, issue=P.manual.move(S.selected)
            if not moved then showFooter(issue,true); return end
            S.SetSection(moved.membership); S.revealSaved=true; S.Select(moved)
        end)
        P.SetEnabled(S.addButton,P.manual.store~=nil)
    end
    do
        S.checkStatus=P.BorderedIconButton(details,L("Check status"),20,"checkStatus",14,function()
            local record=S.selected
            if not record or record.membership~="friend" or rosterPointerBlocked() then return end
            local message=P.manual.checkFriend(record)
            S.Refresh(); renderRecord(S.selected,false); S.ArrangeRecordText()
            local shown=S.selected
            local text,hint=rows.CheckResult(message)
            showFooter(hint or text,not hint and shown and shown.attempt==message and shown.attemptWarning)
        end)
        S.checkStatus:HookScript("OnEnter",function(self)
            if S.selected and S.selected.localChecksOnly then
                P.ShowTooltip(self,L("Who can't look up this player from your faction. Target them to check what's visible."))
            else
                P.ShowTooltip(self,L("Checks local sources, then tries Who for this saved Friend."))
            end
        end)
        S.checkStatus:HookScript("OnLeave",function(self) P.HideTooltip(self) end)
    end
    do
        P.RoundButton(S.addButton,true)
        P.RoundButton(S.emptyAdd,true)
        P.RoundButton(S.refreshButton)
    end
    S.settings=P.CreateSettings(w,S)
    S.encounters=P.CreateEncounterPane(w,openEncounterBlacklist,rosterPointerBlocked)
    S.achievements=P.CreateAchievementPane(w)
    S.scrim=CreateFrame("Frame",nil,w)
    S.scrim:SetAllPoints(w)
    -- Keep the scrim above the filter menu's child choices as well as its triggers.
    S.scrim:SetFrameLevel(S.filterMenu:GetFrameLevel()+2)
    S.scrim:EnableMouse(true); S.scrim:EnableMouseWheel(true)
    S.scrim:SetScript("OnMouseWheel",function() end)
    -- A click outside closes the delete and copy dialogs, not the editor (typed text would be lost); dialogs are mouse-enabled, so inside clicks never reach here.
    S.scrim:SetScript("OnMouseDown",function()
        if S.deleteDialog and S.deleteDialog:IsShown() then S.deleteDialog:Hide() end
        if S.copyDialog:IsShown() then S.copyDialog:Hide() end
    end)
    local dim=P.Material(S.scrim,"Case",caseMargins)
    dim:SetVertexColor(0,0,0,.70)
    S.scrim:Hide()
    S.copyDialog=P.CreateDialog(w,"WhowhoPreviewCopyDialog",S.scrim); S.copyDialog:SetSize(456,206)
    placeLabel(S.copyDialog,"Copy name",24,-19,"record",C.text)
    S.copyRule=P.Rule(S.copyDialog,24,54,24)
    S.copyBox=edit(S.copyDialog,408,36); S.copyBox:SetPoint("TOPLEFT",24,-68)
    P.BindPalette(S.copyBox,function(box) box:SetHighlightColor(unpack(C.selection)) end)
    S.copyHint=placeLabel(S.copyDialog,"The name is selected. Copy it with your system shortcut.",24,-121,"small",C.muted); S.copyHint:SetWidth(408); S.copyHint:SetWordWrap(true); S.copyHint:SetJustifyV("TOP")
    -- Grow past 206 so a wrapped hint stays 12px above Close (hint top 121, Close 32 + 24 from the bottom).
    S.copyDialog:SetScript("OnShow",function() P.ClearTooltip(); S.filterMenu:Hide(); S.scrim:Show(); S.copyDialog:SetHeight(math.max(206,189+math.ceil(S.copyHint:GetStringHeight()))) end)
    S.copyDialog:SetScript("OnHide",function() S.copyBox:ClearFocus(); if not S.editor or not S.editor.IsShown() then S.scrim:Hide() end end); S.copyBox:SetScript("OnEscapePressed",function() S.copyDialog:Hide() end); S.copyBox:SetScript("OnEnterPressed",function() S.copyDialog:Hide() end)
    do
        S.deleteDialog=P.CreateDialog(w,"WhowhoPreviewDeleteDialog",S.scrim); S.deleteDialog:SetSize(384,180)
        S.deleteHeading=P.Label(S.deleteDialog,"","record",C.text); P.FontSize(S.deleteHeading,16); S.deleteHeading:SetPoint("TOP",0,-19); S.deleteHeading:SetSize(336,24); S.deleteHeading:SetJustifyH("CENTER"); S.deleteHeading:SetWordWrap(true); S.deleteHeading:SetNonSpaceWrap(true)
        S.deleteRule=P.Rule(S.deleteDialog,24,54,24)
        S.deleteMessage=P.Label(S.deleteDialog,"","body",C.text); S.deleteMessage:SetPoint("TOP",0,-62); S.deleteMessage:SetSize(336,48); S.deleteMessage:SetJustifyH("CENTER"); S.deleteMessage:SetJustifyV("MIDDLE"); S.deleteMessage:SetWordWrap(true); S.deleteMessage:SetNonSpaceWrap(true)
        S.deleteError=P.Label(S.deleteDialog,"","action",C.warning); S.deleteError:SetSize(336,25); S.deleteError:SetJustifyH("CENTER"); S.deleteError:SetWordWrap(true)
        S.deleteDialog:SetScript("OnShow",function() P.ClearTooltip(); S.filterMenu:Hide(); S.scrim:Show() end)
        S.deleteDialog:SetScript("OnHide",function() S.deleteTarget=nil; if not S.editor or not S.editor.IsShown() then S.scrim:Hide() end end)
        S.deleteConfirm=P.Button(S.deleteDialog,L("Delete"),100,34,function()
            local target=S.deleteTarget; if not target or deleteBusy then return end
            S.deleteTarget=nil
            P.SetEnabled(S.deleteConfirm,false)
            deleteBusy=true
            local ok, issue=deleteRecord(target)
            if not ok then showDeleteError(issue) end
            deleteBusy=false
        end,"Destructive"); S.deleteConfirm:SetPoint("BOTTOM",56,24)
        S.deleteCancel=P.Button(S.deleteDialog,L("Cancel"),100,34,function() S.deleteDialog:Hide() end); S.deleteCancel:SetPoint("BOTTOM",-56,24)
        P.RoundButton(S.deleteConfirm,true); P.RoundButton(S.deleteCancel)
        P.ButtonIcon(S.deleteConfirm,"trash",16); P.FitButton(S.deleteConfirm)
    end
    local copyClose=P.Button(S.copyDialog,L("Close"),100,30,function() S.copyDialog:Hide() end); copyClose:SetPoint("BOTTOMRIGHT",-24,24)
    P.RoundButton(copyClose)
    S.editor=P.EditorDialog.Create(w,{
        backdrop=S.scrim,
        records=S.records, save=P.manual.save,
        saveGuild=saveGuildBlacklist,
        onShow=function()
            if guildShareNotice and S.footer:GetText()==guildShareNotice then S.ResetFooter() end
            P.ClearTooltip(); S.filterMenu:Hide(); S.scrim:Show()
        end,
        onHide=function() if not S.copyDialog:IsShown() then S.scrim:Hide() end end,
        onSaved=function(record,guildScope,approval,lookupClass)
            local result=guildScope and shareGuildBlacklist(record,guildScope,approval)
            if S.section~=record.membership then S.SetSection(record.membership) end
            S.revealReason="Saved outside current results"; S.revealSaved=true; S.savedOutside=false; S.Select(record)
            if lookupClass then S.ResetFooter(); lookupSavedBlacklistClass(record) end
            if result and result~="shared" and result~="unchanged" then
                guildShareNotice=showFooter(personalSaveMessage(result),true)
            end
        end,
        onOpenDuplicate=function(target)
            if S.section~=target.membership then S.SetSection(target.membership) end
            S.revealReason="Existing record outside current results"; S.revealSaved=true; S.savedOutside=false; S.compactDetail=true; S.Select(target)
        end,
    })
    S.Layout(); S.Select(S.records[1])
end
function S.Open()
    S.Create()
    local reopening=not S.window:IsShown()
    S.window:Show(); S.window:Raise()
    refreshAgedRecords()
    S.RefreshBlacklistMetadata(); S.RefreshBlacklistLastSeen()
    if S.section=="encounters" then S.encounters:Refresh() end
    if S.section=="achievements" then S.achievements:Refresh() end
    S.RefreshGuildBlacklist()
    if reopening then requestGuildSync() end
end
-- Hook for the unlock banner: repaints the Achievements page only while it is on screen.
function S.RefreshAchievements()
    if S.achievements and S.achievements:IsVisible() then S.achievements:Refresh() end
end
function S.OpenPlayerAdd(section, name, evidence, owns)
    S.Open()
    if (owns and not owns()) or S.scrim:IsShown() then return end
    S.SetSection(section)
    if owns and (not owns() or S.section~=section or S.scrim:IsShown()) then return end
    S.editor.OpenForPlayer(section,name,evidence,true)
end
function S.Toggle() S.Create(); if S.window:IsShown() then S.window:Hide() else S.Open() end end
function S.Copy(record)
    if not record or record.membership=="guildBlacklist" or record.identityState=="unresolved" or S.scrim:IsShown() then return end
    S.copyBox:SetText(record.fullName); S.copyDialog:Show(); S.copyDialog:Raise(); S.copyBox:SetFocus(); S.copyBox:HighlightText(0,-1)
end
