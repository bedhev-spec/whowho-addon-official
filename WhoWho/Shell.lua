-- Main window: frame, tabs and list controller. Reads and writes go through the address book.
local P = WhowhoPreview
local L=P.L
local S = {}
P.Shell = S
local C = P.colors
local D = P.LayoutMetrics
local caseMargins={16,72,16,40}
local roster,rows=P.RosterModel,P.RosterRows
local paintRevision=0
local guildScope,guildWriteToken
S.encountersView="blacklist" -- "blacklist", "group" (PvE) or "pvp": which pane the Encounters page shows; this session only
S.friendsView="whowho" -- "whowho", "battlenet" or "all": the Friends page's list; this session only
function S.GuildPage() return S.section=="guildBlacklist" end
function S.BlacklistPage() return S.section=="blacklist" or S.GuildPage() end
local guildPage,blacklistPage=S.GuildPage,S.BlacklistPage
local placeLabel=P.PlaceLabel
local edit=P.Field
local function fieldText(field)
    local value=field:GetText()
    value=P.manual.text(value)
    return value or ""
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
        local _,_,scope=P.GuildBlacklistActions.context()
        if revision~=paintRevision or row.record~=record or not guildPage() or not row:IsVisible()
            or rosterPointerBlocked() then return end
        if scope~=record.scope then S.Refresh(); return end
    end
    S.compactDetail=true
    S.Select(record)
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
-- classOnly: only a row's class moved, so the page repaints only if the painted classes differ (RefreshGuildClasses).
function S.RefreshGuildBlacklist(classOnly)
    P.RosterDelete.CloseStaleGuild()
    if S.editor then S.editor.RefreshGuildShare() end
    if classOnly then S.RefreshGuildClasses()
    elseif guildPage() and S.window and S.window:IsVisible() then S.Refresh() end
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
-- Only the shown Personal page follows the newest GUID seen under a classless GUID-less row's name (Bootstrap, S.Refresh).
function S.PersonalPageShown() return S.window~=nil and S.window:IsVisible() and S.section=="blacklist" end
local report=P.Signals.reporter()
-- The page paints anyway: rebuild first when a name's GUID moved. A throwing build must not stop the paint of the old rows.
local function rebuildMovedClasses()
    local ok,err=pcall(function() if P.manual.classesMoved() then P.manual.refresh(nil,true) end end)
    if not ok then report(err) end
end
-- Ids and classes of the Guild rows last painted: bookChanged fires on every roster refresh, so repaint only on a difference.
local paintedGuild
local sep=string.char(31)
local function guildSignature(records)
    local parts={}
    for i,record in ipairs(records) do parts[i]=record.id..sep..(record.class or "") end
    return table.concat(parts,sep)
end
-- A Personal or Friend record changed: a Guild row's class may come from it. Hidden, S.Open repaints the page.
-- holdersOnly (a sighting tick): skip unless some name's derived GUID moved since the last such check.
local seenHolders
function S.RefreshGuildClasses(holdersOnly)
    if not (guildPage() and S.window and S.window:IsVisible()) then return end
    local changes
    if holdersOnly then
        changes=P.manual.encounterLedger.holderChanges()
        if changes==seenHolders then return end
    end
    local revision=paintRevision
    local records=P.GuildBlacklistActions.records()
    if revision~=paintRevision or not guildPage() or not S.window:IsVisible() then return end
    if guildSignature(records)~=paintedGuild then S.Refresh() end
    -- Marked only once the check and any repaint finished: a throw above retries on the next signal.
    if holdersOnly then seenHolders=changes end
end
-- The Encounters list recolours its rows when a class cache or shared class changed (it only recolours: no rebuild).
function S.RefreshEncounterClasses()
    if S.section=="encounters" and S.encountersView=="blacklist" and S.encounters and S.encounters:IsVisible() then
        S.encounters:Refresh()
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
        S.RenderRecord(S.selected,false); S.ArrangeRecordText()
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
        local _,_,scope=P.GuildBlacklistActions.context()
        return scope and #P.GuildBlacklist.list() or nil
    end
    return pageCount(S.records,section)
end
-- The total; "N of M" only while search or a filter narrows. The pager shows the page.
local function countText(total,all)
    local friends=S.section=="friend"
    if total<all then
        if friends then return L(P.Plural(all,"%d of %d friend","%d of %d friends"),total,all) end
        return L(P.Plural(all,"%d of %d entry","%d of %d entries"),total,all)
    end
    if friends then return L(P.Plural(total,"%d friend","%d friends"),total) end
    return L(P.Plural(total,"%d entry","%d entries"),total)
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
    local compact=S.navFrame:GetWidth()==D.compactNavWidth
    for key,button in pairs(S.nav) do
        button.selected=key==S.section or key=="guildBlacklist" and S.section=="guildLeaderboard"; P.UpdateButton(button)
        P.Type(button.label,compact and (button.selected and "compactSelected" or "compactNav") or (button.selected and "action" or "nav"))
        button.label:SetTextColor(unpack(button.selected and C.text or C.body))
        P.SetPaletteTint(button.icon,button.selected and C.copper or C.muted)
        P.Dress("nav",button)
    end
end
-- What the last Battle.net or All paint showed, in any order: events come in bursts and mostly change nothing here.
local paintedFriends
local paintedSwitch -- whether the last Friends paint offered the list switch
local function friendsSignature(friends)
    local parts={}
    for i,f in ipairs(friends) do
        parts[i]=table.concat({f.name,f.guid or "",f.class or "",f.level or "",f.zone or "",f.faction or "",
            f.battleTag or "",f.status,f.gameAccountID},sep)
    end
    table.sort(parts)
    return table.concat(parts,"\n")
end
-- Battle.net events: repaint the Friends page only when the segment or what a live view painted would differ.
function S.RefreshBattleNet()
    if not S.window or S.section~="friend" then return end
    if not S.window:IsVisible() then friendsChangedWhileHidden=true; return end
    local reader=P.manual.battleNet
    local available=reader.available()
    if available==S.friendsSwitch:IsShown() then
        if not available or S.friendsView=="whowho" then return end
        local friends=reader.friends()
        if friends and friendsSignature(friends)==paintedFriends then return end
    end
    S.Refresh()
end
local function holderId(name,guid)
    local A=P.manual
    return A.store and A.store.holderId(A.region,name,guid)
end
-- Another list from the top: a saved entry shown outside the old one is dismissed.
local function restartList()
    S.offset=0; S.revealSaved=false; S.savedOutside=false
end
-- One switch for both Guild views, held to the list's corner so it never moves: left of Add entry, else under the title.
local function paintGuildViews()
    local switch=S.guildSwitch
    if not switch then return end
    local board=S.section=="guildLeaderboard"
    S.leaderboard:SetShown(board)
    switch:SetShown(board or guildPage() and not (S.layoutMode=="compact" and S.compactDetail))
    switch:Paint(S.section)
    switch:ClearAllPoints()
    local width=S.list:GetWidth()
    if width>=D.guildSwitchMin then switch:SetPoint("TOPRIGHT",S.list,"TOPLEFT",width-24-S.addButton:GetWidth()-12,-D.switchTop)
    else switch:SetPoint("TOPLEFT",S.list,"TOPLEFT",24,-D.underTitle) end
end
-- The leaderboard changed: only a page on screen repaints; showing it paints the rest.
function S.RefreshLeaderboard()
    if S.leaderboard and S.leaderboard:IsVisible() then S.leaderboard:Refresh() end
    if S.settings then S.settings:RefreshSharing() end
end
function S.SetFriendsView(view)
    S.friendsView=(view=="battlenet" or view=="all") and view or "whowho"
    restartList(); S.filterMenu:Hide()
    S.Refresh()
end
function S.Refresh(resetSelectionScroll)
    if not S.window then return end
    local guild,blacklist=guildPage(),blacklistPage()
    local personal=blacklist and not guild
    paintRevision=paintRevision+1
    local revision=paintRevision
    local inviteContext=S.section=="friend" and P.manual.invite.context()
    local records,scope,status,peers,writeToken=S.records
    -- S.records is the book's own table, rebuilt in place; a native read in that build can repaint first.
    if personal then rebuildMovedClasses() end
    if guild then records,scope,status,peers,writeToken=P.GuildBlacklistActions.records() end
    if revision~=paintRevision then return end
    -- The Battle.net views list other rows than the saved ones; live maps their row ids to the friends shown.
    local view,listRecords,live,friends,switchShown="whowho",records,nil,nil,false
    if S.section=="friend" then
        -- No reader after an update applied with /reload.
        local reader=P.manual.battleNet
        switchShown=reader~=nil and reader.available()
        if switchShown and S.friendsView~="whowho" then
            friends=reader.friends()
            if friends then
                view=S.friendsView
                listRecords,live=roster.FriendRows(view,records,friends,P.manual.region,holderId)
            else switchShown=false end
        end
        if revision~=paintRevision then return end
        -- The switch coming or going moves the rows; stamped before anything can throw.
        if paintedSwitch~=nil and paintedSwitch~=switchShown then S.movedAt=P.RosterDelete.Now() or true end
        if not switchShown and S.friendsView~="whowho" then S.friendsView="whowho"; restartList() end
    end
    local previousLive=S.live
    S.live=live
    -- Battle.net, not the player, changed this list since it was last painted; a paint that threw counts as changed.
    local changed=previousLive~=nil and friends~=nil and friendsSignature(friends)~=paintedFriends
    -- Cleared until this paint finishes (below): a throw midway leaves the page unmarked, so the next class signal repaints it.
    paintedGuild,paintedFriends=nil,nil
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
    -- Role and Presence are WhoWho's own filters.
    local ownFilters=not blacklist and not live
    S.filtered,favoriteCount=roster.Filter(listRecords,{
        section=S.section, query=query, searchKey=searchKey, roleFilter=ownFilters and S.roleFilter,
        statusFilter=ownFilters and S.statusFilter, classFilter=S.classFilter,
        sortByName=true, descending=not S.sortByName,
        favoritesFirst=S.section=="friend" and not live, personalBlacklist=personal, live=live,
    })
    local anyBlacklist=S.section=="blacklist" or guild
    S.pageTitle:SetText(L(guild and "Guild" or personal and "Personal Blacklist" or anyBlacklist and "Blacklist" or "Friends"))
    -- The leaderboard hides this button, but the view switch stands beside its place: same caption, same width.
    S.addButton.label:SetText(L((anyBlacklist or S.section=="guildLeaderboard") and "Add entry" or "Add friend"))
    P.FitButton(S.addButton,112)
    if S.guildPeers then
        local showPeers=guild and scope~=nil
        if S.guildPeers:IsShown()~=showPeers then S.facetLayoutDirty=true end
        if showPeers then paintPeers(peers) else S.guildPeers:SetText("") end
        S.guildPeers:SetShown(showPeers)
    end
    if S.friendsSwitch:IsShown()~=switchShown or S.listView~=view then S.facetLayoutDirty=true end
    S.listView=view
    S.friendsSwitch:SetShown(switchShown); S.friendsSwitch:Paint(view)
    local active=not guild and S.RefreshFilterMenu(blacklist) or 0
    local inline=S.section=="friend" or S.section=="blacklist"
    for key,link in pairs(S.facetLinks or {}) do
        link:SetShown(inline and (S.section=="friend" and not live or key=="classFilter") or false)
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
    -- Battle.net rows are new tables on each build: the same id is the same person.
    local samePerson=state.selected and S.selected and state.selected.membership=="battlenet"
        and state.selected.id==S.selected.id
    S.selected=state.selected; S.selectedId=state.selectedId; S.offset=state.offset
    S.revealSaved=state.revealSaved; S.savedOutside=state.savedOutside; S.compactDetail=state.compactDetail
    -- A guild snapshot can replace the selected row while preserving its scoped identity.
    local resetScroll=resetSelectionScroll or (not guild and selectionChanged and not samePerson and S.selected~=nil)
    -- live or previousLive: the same saved record can gain, change or lose its live data.
    if resetSelectionScroll or selectionChanged or guild or live or previousLive then
        S.RenderRecord(S.selected,resetScroll)
    end
    if revision~=paintRevision then return end
    for i,row in ipairs(S.rows) do
        local record=i<=visibleRows and S.filtered[S.offset+i] or nil
        local available,inviteIssue,muted
        row.compact=S.compactRows
        local friend=live and record and live[record.id]
        if guild then
            available=writeToken~=nil
        elseif personal then
            local mute=P.manual.chatMute
            available=mute.available() and mute.canMute(record)
            muted=available and mute.muted(record)
        elseif inviteContext then
            if friend then inviteIssue=P.manual.invite.friendIssue(friend,inviteContext)
            else inviteIssue=P.manual.invite.issue(record,inviteContext) end
            available=inviteIssue==nil
        end
        if revision~=paintRevision then return end
        local owner=row.inputOwner
        rows.Bind(row,record,S.section,S.selectedId,available,inviteIssue,muted,friend)
        -- A quick delete asks just after Battle.net gives any row another person.
        if changed and row.inputOwner~=owner then S.movedAt=P.RosterDelete.Now() or true end
    end
    local total,all=#S.filtered,live and #listRecords or pageCount(records,S.section)
    -- An empty Battle.net list has nothing to add: it keeps the ordinary detail prompt.
    local noBattleNet=view=="battlenet" and all==0
    S.listEmpty=all==0 and not noBattleNet and (not guild or scope~=nil)
    -- The wheel moves one row at a time, so the last page is the one that shows the final row.
    local size=math.max(1,visibleRows); S.pageSize=size
    local pages=math.max(1,math.ceil(total/size))
    S.pager:SetPage(S.RosterPage(total,size,pages),pages,S.offset>0,S.offset<total-size)
    S.count:SetText(countText(total,all))
    S.ArrangeRoster(S.count:GetStringWidth())
    S.ArrangeFavoriteRows(favoriteCount,visibleRows,total,all)
    for _,row in ipairs(S.rows) do
        rows.FitName(row,row.subWidth,not blacklist)
        rows.PlaceSubLine(row)
    end
    local rosterPage=S.section=="friend" or S.section=="blacklist" or guild
    local noResults=total==0 and rosterPage
    S.emptyLabel:SetText(L(noBattleNet and "No Battle.net friends in Forever right now"
        or emptyText(guild,status,scope,records,all)))
    S.emptyLabel:SetShown(noResults)
    S.PaintPrompt() -- the hint follows the list count on every repaint, not only when the selection changes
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
    P.SetEnabled(S.emptyAdd,S.addButton:IsEnabled()); S.emptyAdd:SetShown(noResults and all==0 and not guild and not noBattleNet)
    S.savedNotice:SetText(L(S.revealReason or "Saved outside current results")); S.savedNotice:SetShown(S.savedOutside==true); S.returnResults:SetShown(S.savedOutside==true)
    S.editButton.tip=L(anyBlacklist and "Edit entry" or "Edit friend")
    S.ArrangeRecordText()
    local compact=S.layoutMode=="compact"
    S.list:SetShown(rosterPage and not (compact and S.compactDetail))
    S.details:SetShown(rosterPage and (not compact or S.compactDetail))
    S.settings:SetShown(S.section=="settings"); S.PaintEncounters()
    S.achievements:SetShown(S.section=="achievements")
    paintGuildViews()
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
    -- A nested paint (a stale paint finishing after a newer one) leaves the newer one's mark.
    if guild and revision==paintRevision then paintedGuild=guildSignature(records) end
    if friends and revision==paintRevision then paintedFriends=friendsSignature(friends) end
    -- Marked only once the rows have moved: after a throw, the repaint that moves them stamps again.
    if S.section=="friend" and revision==paintRevision then paintedSwitch=switchShown end
end
local defaultFooter -- the footer line when no notice replaces it
-- The Encounters page shows one of its three panes under one switch; a hidden pane keeps its state.
function S.PaintEncounters()
    local page,view=S.section=="encounters",S.encountersView
    S.encounters:SetShown(page and view=="blacklist"); S.groups:SetShown(page and view=="group"); S.pvpGroups:SetShown(page and view=="pvp")
    S.viewSwitch:SetShown(page); S.viewSwitch:Paint(S.encountersView)
    if S.footer and S.footer:GetText()==defaultFooter then S.ResetFooter() end -- a notice on screen stays
end
function S.SetEncountersView(view)
    S.encountersView=(view=="group" or view=="pvp") and view or "blacklist"
    if S.pvpGroups then P.ClearTooltip(); S.PaintEncounters() end
end
-- The group pane the current view shows, or nil on Blacklist.
local function shownGroupPane() return S.encountersView=="group" and S.groups or S.encountersView=="pvp" and S.pvpGroups or nil end
function S.RefreshGroups()
    for _,pane in ipairs({S.groups,S.pvpGroups}) do
        if pane:IsVisible() then pane:Refresh() end
    end
end
-- A skipped refresh leaves the panes stale: the next minute check or show repaints them.
function S.RefreshGroupsSkipped()
    for _,pane in ipairs({S.groups,S.pvpGroups}) do pane:MarkStale() end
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
    if section=="guildLeaderboard" then P.GuildLeaderboard.ask() end
end
local function guildRecord(key)
    for _,record in ipairs((P.GuildBlacklistActions.records())) do
        if record.searchKey==key then return record end
    end
end
-- The Battle.net list cannot show a Friend just saved or opened: back to WhoWho.
local function showSavedFriend(record)
    if record.membership=="friend" and S.friendsView=="battlenet" then S.friendsView="whowho"; S.offset=0 end
end
-- A Friend who is in the live list stays on the Battle.net view after a save.
local function listedLive(record)
    for _,friend in ipairs(P.manual.battleNet.friends() or {}) do
        if holderId(friend.name,friend.guid)==record.id then return true end
    end
end
local function revealEntry(record)
    S.revealReason="Entry outside current results"
    S.revealSaved,S.savedOutside,S.compactDetail=true,false,true
    S.Select(record)
end
local function openEncounterGuildEntry(row,ownsSelection)
    local ledger=P.manual.encounterLedger
    local key=P.GuildBlacklistName.Key(row.name)
    if not key or not ledger.guildReasonIds(row) or not ownsSelection() or S.scrim:IsShown() then return end
    S.SetSection("guildBlacklist")
    if not ownsSelection() or S.section~="guildBlacklist" or S.scrim:IsShown() or not ledger.guildReasonIds(row) then return end
    local record=guildRecord(key)
    if record then revealEntry(record) end
end
local function openEncounterBlacklist(row,ownsSelection)
    local ledger=P.manual.encounterLedger
    -- The page of the reasons the pane shows: the Personal entry first, else the Guild one.
    local function personal()
        local record=ledger.blacklistRecord(row)
        return record and record.reasonIds and record
    end
    if not personal() then return openEncounterGuildEntry(row,ownsSelection) end
    if not ownsSelection() or S.scrim:IsShown() then return end
    S.SetSection("blacklist")
    local record=personal()
    if not record or not ownsSelection() or S.section~="blacklist" or S.scrim:IsShown() then return end
    S.revealReason="Entry outside current results"
    S.revealSaved,S.savedOutside,S.compactDetail=true,false,true
    S.Select(record)
end
local guildShareNotice
-- A group view explains what it records; every other page keeps the manual-checks line.
function S.ResetFooter()
    local view=S.section=="encounters" and S.encountersView
    defaultFooter=L(P.manual.error or view=="group" and "Players you group with are recorded here for 30 days."
        or view=="pvp" and "Your team in battlegrounds and arenas is recorded here for 30 days."
        or "Manual checks use target, group, guild and Recent Allies.")
    S.footer:SetText(defaultFooter)
    S.footer:SetTextColor(unpack(P.manual.error and C.warning or C.muted))
    guildShareNotice=nil
end
-- Amber is for a failure or refusal; pass issue=true for those only.
local function showFooter(message,issue)
    local text=L(message)
    S.footer:SetText(text); S.footer:SetTextColor(unpack(issue and C.warning or C.muted)); S.footer:Show()
    P.BatchRefreshControls.Supersede()
    return text
end
local function copyRosterRow(row) P.RosterActions.Copy(row,rosterPointerBlocked) end
local function favoriteRosterRow(row,_,_,press) P.RosterActions.Favorite(row,press,rosterPointerBlocked,showFooter) end
local function inviteOrMuteRosterRow(row,button,key,press) P.RosterActions.InviteOrMute(row,button,key,press,rosterPointerBlocked,showFooter) end
local function deleteRosterRow(row,_,_,press) P.RosterDelete.Row(row,press,rosterPointerBlocked,requestGuildSync) end
-- The saved entry's current roster row: same id and name, current region. Nil once it was deleted, renamed or replaced.
local function currentRow(saved)
    local A=P.manual
    for _,row in ipairs(A.records) do
        if saved and row.id==saved.id and row.fullName==saved.fullName and A.region==saved.region then return row end
    end
end
-- Starts a Personal or Guild class check for record with request(record,notify,localOnly) and returns its lookup:
-- the footer notices (held in lookup.early until lookup.live) and the first message. Guild rows have no updatedAt.
local progress={["Class found locally."]=true,["Class found through Who."]=true,["Checking Who…"]=true,
    ["Who check already running."]=true,["Who result has no class."]=true,["No exact Who result."]=true}
-- The lookup waiting on Who, by record id: a second click's "already running" goes through it, so it keeps the footer.
local waiting={}
local function runClassLookup(record,request,localOnly,saving)
    local lookup,previousText={}
    local guild=record.membership=="guildBlacklist"
    function lookup.notify(subject,message)
        if not lookup.live then lookup.early=message; return end
        local first=waiting[record.id]
        local running=message=="Who check already running." and first and first~=lookup and first
        if running and first.ownsFooter() then return first.notify(subject,message) end
        if waiting[record.id]==lookup and message~="Checking Who…" then waiting[record.id]=nil end
        local shown=S.selected
        local same=shown and (guild and shown.id==subject.id
            or not guild and roster.SameIdentity(shown,subject) and shown.updatedAt==subject.updatedAt)
        -- Later notices also reach a footer whose selection a repaint cleared (a removed row, a guild change).
        local mine=previousText and S.footer:GetText()==previousText and (same or not shown) or not previousText and same
        local onPage=S.window:IsVisible() and S.section==(guild and "guildBlacklist" or "blacklist")
        if onPage and mine then
            previousText=showFooter(message,not progress[message])
        elseif previousText and S.footer:GetText()==previousText then
            -- Not shown here (hidden, another page or row): never keep this check's "Checking Who…".
            S.ResetFooter(); previousText=nil
        end
        -- The footer is now this notice, not the running check's: that check takes it over to end visibly.
        if running and previousText then running.adopt(previousText) end
    end
    -- True while the footer still shows this check's own text.
    function lookup.ownsFooter() return previousText~=nil and S.footer:GetText()==previousText end
    function lookup.adopt(text) previousText=text end
    lookup.record=record
    local ok,message=pcall(request,record,lookup.notify,localOnly,saving)
    if ok then
        lookup.message=message
        if message=="Checking Who…" then waiting[record.id]=lookup end
    else P.Signals.report(message); lookup.message="Who check unavailable." end
    return lookup
end
-- After a save, finds the class of a Friend or Blacklist entry that has none: local reads first, then Who. It decides
-- from the entry itself and runs inside the Save click, because Who needs that click. It only acts on the entry that
-- was saved (see currentRow), whether or not the form is still open.
-- Returns the Blacklist lookup (its footer notices wait in lookup.early until the row is selected); nil when there is
-- nothing to do (a Friend, whatever happened, or no current entry); false for a Blacklist entry that cannot be looked
-- up: it already has a confirmed class, or its name is incomplete or unsupported.
-- localOnly: the click is gone because the form closed, so Who is skipped. button: the Check class click, not a save.
local function lookupStep(saved,statusCheck,localOnly,button)
    local A=P.manual
    local record=currentRow(saved)
    if not record or record.identityState~="resolved" then return end
    if record.membership=="friend" then
        -- No class: local reads, then Who. A class already kept: the add's old local-only status check, never Who.
        local run
        if A.whoLookup.canCheckFriend(record) or statusCheck=="friend" then run=A.checkFriend
        elseif statusCheck=="menu" then run=A.targetCheck.check end
        if run then
            local ok,err=pcall(run,record,true,localOnly)
            if not ok then P.Signals.report(err) end
        end
        return
    end
    if record.membership~="blacklist" then return end
    if not A.whoLookup.canReadBlacklist(record) then return false end
    local lookup=runClassLookup(record,A.whoLookup.requestBlacklist,localOnly,not button)
    -- false: a name-only class already showed and the read added none, so there is nothing to say.
    if lookup.message~=false then return lookup end
    return false
end
-- Returns the lookup (see above) and the refreshed row, which the caller shows instead of the pre-check object.
local function startSavedLookup(saved,statusCheck,localOnly,button)
    local lookup=lookupStep(saved,statusCheck,localOnly,button)
    return lookup,currentRow(saved) or saved
end
local function showSavedBlacklistLookup(lookup)
    lookup.live=true
    if guildPage() then S.RefreshGuildBlacklist() else S.RefreshBlacklistMetadata() end
    lookup.notify(lookup.record,lookup.early or lookup.message or "Who check unavailable.")
end
S.StartSavedLookup=startSavedLookup
-- The Check class button: the lookup starts in this click, before anything is hidden or repainted (Who needs it).
function S.CheckClass(record)
    local lookup
    if record.membership=="guildBlacklist" then
        lookup=runClassLookup(record,P.manual.whoLookup.requestGuild)
        -- A local read wrote the cache with no signal: Personal entries of that player take the class on the next rebuild.
        if P.manual.store then P.manual.refresh(nil,true) end
    else lookup=startSavedLookup(record,nil,nil,true) end
    if lookup then showSavedBlacklistLookup(lookup); return end
    -- The pane went stale (the entry has a class by now, or changed): say so and show the current state.
    S.Refresh(); showFooter("The Blacklist entry or local match changed. Try again.",true)
end
local function saveGuildBlacklist(name,reasons,sharedNote,scope,alsoPersonal,note,ownsSave)
    local function ownsView() return guildPage() and S.editor.IsShown() and S.list:IsVisible() end
    -- The lookup runs before the add so a class it reads locally in this click reaches the guild; its Who half answers later.
    local function lookupFirst(personal) startSavedLookup(personal,nil,not S.editor.IsShown()) end
    local ok,issue=P.GuildBlacklistActions.save(name,reasons,sharedNote,scope,alsoPersonal,note,ownsSave,ownsView,lookupFirst)
    if ok then S.RefreshGuildBlacklist(); return true end
    return nil,issue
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
        -- A throw here repeats every second while the window is open: it backs off.
        local refreshAged=P.Signals.guard(refreshAgedRecords)
        w:HookScript("OnUpdate",function(_,elapsed)
            ageElapsed=ageElapsed+elapsed
            if ageElapsed<1 then return end
            ageElapsed=0
            refreshAged()
        end)
    end
    w:SetScript("OnHide", function() P.ClearTooltip(); if S.editor then S.editor.Hide(); S.copyDialog:Hide(); if S.deleteDialog then S.deleteDialog:Hide() end; S.filterMenu:Hide(); S.settings:CancelScale() end end)
    local caseArt=P.Material(w,"Case",caseMargins)
    P.TintCaseMaterial(caseArt)
    local rim=CreateFrame("Frame",nil,w); rim:SetAllPoints(w); rim:SetFrameLevel(w:GetFrameLevel()+3)
    local rimArt=P.Material(rim,"Rim",{20,20,20,20})
    if P.db.position then local p=P.db.position; w:ClearAllPoints(); w:SetPoint(p.point, UIParent, p.relativePoint, p.x, p.y) end
    S.appliedScale=P.EffectiveScale(); w:SetScale(S.appliedScale); w:Hide()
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
    P.Dress("window",w,{case=caseArt,rim=rimArt,badge=badge,brand=brand,headerRule=headerRule,footerRule=S.footerRule,closeButton=S.closeButton})
    local nav=CreateFrame("Frame",nil,w); S.navFrame=nav
    P.Material(nav,"Rail")
    local railTint=nav:CreateTexture(nil,"BACKGROUND",nil,1)
    railTint:SetAllPoints(nav); railTint:SetAlpha(.62)
    P.SetPaletteFill(railTint,C.railTint)
    P.PaneEdge(nav,"RIGHT")
    local sections={{"friend","Friends","friends"},{"blacklist","Blacklist","blacklist"},{"encounters","Encounters","encounters"},{"settings","Settings","settings"}}
    table.insert(sections,3,{"guildBlacklist","Guild","guildBlacklist"})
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
    S.searchBox=P.SearchField(list,"Search friends",310); S.searchBox:SetPoint("TOPLEFT",24,-78); S.lastQuery=""
    S.searchIcon,S.searchLabel=S.searchBox.icon,S.searchBox.hint
    S.searchBox:SetScript("OnTextChanged",function(self)
        self:UpdateHint()
        if S.switchingPage then return end
        -- The client refires this script during layout without a text change; that must not reset scroll.
        local query=fieldText(self)
        if query==S.lastQuery then return end
        S.lastQuery=query
        S.offset=0; S.revealSaved=false; S.savedOutside=false; S.Refresh()
    end)
    S.searchBox:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    S.searchClear=P.Button(S.searchBox,"",28,28,function()
        if not rosterPointerBlocked() then S.searchBox:SetText("") end
    end,"action")
    S.searchClear:SetPoint("RIGHT",-4,0); P.ButtonIcon(S.searchClear,"close",16)
    P.Tooltip(S.searchClear,L("Clear search")); S.searchClear:Hide()
    S.addButton=P.Button(list,L("Add friend"),136,34,function(self)
        if not self:IsVisible() or rosterPointerBlocked() then return end
        if guildPage() then
            local expected,revision=guildWriteToken,paintRevision
            if S.searchBox:HasFocus() then S.searchBox:ClearFocus() end
            local token,status,scope=P.GuildBlacklistActions.context()
            if not expected or token~=expected or status~="ready" or not scope then S.Refresh(); return end
            if revision==paintRevision and guildPage() and self:IsVisible() and not rosterPointerBlocked() then
                S.editor.Open(nil,"blacklist",nil,nil,nil,scope)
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
    end); S.addButton:SetPoint("TOPRIGHT",-24,-25); P.ButtonIcon(S.addButton,"plus")
    P.CreateRosterFilters(list,S)
    S.friendsSwitch=P.CreateViewSwitch(list,function(view)
        if not rosterPointerBlocked() then S.SetFriendsView(view) end
    end,{{"whowho","WhoWho"},{"battlenet","Battle.net"},{"all","All"}},24)
    S.friendsSwitch:Hide()
    S.emptyLabel=placeLabel(list,"No friends yet",40,-175,"body",C.muted)
    S.clearSearch=P.Button(list,L("Clear search"),120,30,function() S.searchBox:SetText("") end); S.clearSearch:SetPoint("TOPLEFT",40,-205)
    P.RoundButton(S.clearSearch); P.FitButton(S.clearSearch,0)
    -- Anchored to Clear search so Layout's empty-state offset moves both.
    S.emptyAdd=P.Button(list,L("Add friend"),136,34,function() S.addButton:Click() end)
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
    P.Dress("rosterColumns",{S.columnRole,S.columnPresence})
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
    S.footer=placeLabel(w,"",24,-D.footerTop(),"meta",C.muted)
    P.BatchRefreshControls.Create(w,list,rosterPointerBlocked,watchMidnight,function() return friendsChangedWhileHidden end)
    P.RecordDetail.Create(w,{placeLabel=placeLabel,rosterPointerBlocked=rosterPointerBlocked,showFooter=showFooter,fieldText=fieldText})
    do
        P.RoundButton(S.addButton,true)
        P.RoundButton(S.emptyAdd,true)
        P.RoundButton(S.refreshButton)
    end
    S.settings=P.CreateSettings(w,S)
    S.encounters=P.CreateEncounterPane(w,openEncounterBlacklist,rosterPointerBlocked)
    S.groups=P.CreateGroupPane(w,rosterPointerBlocked)
    S.pvpGroups=P.CreateGroupPane(w,rosterPointerBlocked,"pvp")
    do
        -- The switch sits in the title band, right-aligned with the list; a title too long for the room left is hidden (the nav names the page).
        local function placeSwitch()
            local listWidth=S.encounters.listWidth
            if not (S.viewSwitch and listWidth) then return end
            local right=24+listWidth
            S.viewSwitch:ClearAllPoints()
            S.viewSwitch:SetPoint("TOPRIGHT",S.encounters,"TOPLEFT",right,-D.switchTop)
            local room=math.max(1,right-S.viewSwitch:GetWidth()-12-24)
            for _,pane in ipairs({S.encounters,S.groups,S.pvpGroups}) do
                pane.title:SetWidth(room); pane.title:SetShown(room>=math.ceil(pane.title:GetUnboundedStringWidth()))
            end
        end
        -- Layout arranges the encounter pane only: the group panes take their box and width from it.
        local arrange=S.encounters.Arrange
        function S.encounters:Arrange(available)
            arrange(self,available)
            placeSwitch()
            for _,pane in ipairs({S.groups,S.pvpGroups}) do
                pane:ClearAllPoints(); pane:SetPoint("TOPLEFT",self,"TOPLEFT"); pane:SetSize(self:GetWidth(),self:GetHeight())
                -- A throwing group pane must not skip the panes laid out after this one.
                local ok,err=pcall(pane.Arrange,pane,available)
                if not ok then P.Signals.report(err) end
            end
        end
        S.viewSwitch=P.CreateViewSwitch(w,function(view)
            if not rosterPointerBlocked() then S.SetEncountersView(view) end
        end,nil,20) -- three captions: a 20 px pad keeps the French switch inside the 472 px window
        placeSwitch()
        S.viewSwitch:Hide()
    end
    S.achievements=P.CreateAchievementPane(w)
    -- After an update applied with /reload the new files are missing: the Guild page stays as it was.
    if P.GuildLeaderboard and P.CreateLeaderboardPane then
        S.leaderboard=P.CreateLeaderboardPane(w)
        S.guildSwitch=P.CreateViewSwitch(w,function(view)
            if not rosterPointerBlocked() then S.SetSection(view) end
        end,{{"guildBlacklist","Blacklist"},{"guildLeaderboard","Leaderboard"}},24)
        S.guildSwitch:SetFrameLevel(w:GetFrameLevel()+2) -- above both pages' header bands
        S.guildSwitch:Hide()
    end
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
    P.RosterDelete.Create(w)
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
        startLookup=startSavedLookup,
        onSaved=function(record,guildScope,approval,moving,lookup)
            local result=guildScope and P.GuildBlacklistActions.share(record,guildScope,approval)
            if moving then S.SelectAfterMove(record)
            else
                if not (S.friendsView=="battlenet" and listedLive(record)) then showSavedFriend(record) end
                if S.section~=record.membership then S.SetSection(record.membership) end
                S.revealReason="Saved outside current results"; S.revealSaved=true; S.savedOutside=false; S.Select(record)
            end
            -- A move keeps its "Moved to ..." footer; its lookup still runs and saves what it finds.
            if not moving and (lookup~=nil or record.membership=="blacklist") then
                S.ResetFooter(); if lookup then showSavedBlacklistLookup(lookup) end
            end
            if result and result~="shared" and result~="unchanged" then
                guildShareNotice=showFooter(P.GuildBlacklistActions.personalSaveMessage(result),true)
            end
        end,
        onOpenDuplicate=function(target)
            showSavedFriend(target)
            if S.section~=target.membership then S.SetSection(target.membership) end
            S.revealReason="Existing record outside current results"; S.revealSaved=true; S.savedOutside=false; S.compactDetail=true; S.Select(target)
        end,
    })
    S.Layout(); S.Select(S.records[1])
end
function S.Open()
    S.Create()
    P.ApplyScale() -- re-clamp and relayout when the viewport changed while closed
    local reopening=not S.window:IsShown()
    S.window:Show(); S.window:Raise()
    refreshAgedRecords()
    S.RefreshBlacklistMetadata(); S.RefreshBlacklistLastSeen()
    if S.section=="encounters" then (shownGroupPane() or S.encounters):Refresh() end
    if S.section=="achievements" then S.achievements:Refresh() end
    S.RefreshGuildBlacklist()
    if reopening then requestGuildSync() end
    if S.section=="guildLeaderboard" then
        S.leaderboard:Refresh()
        if reopening then P.GuildLeaderboard.ask() end
    end
end
-- Hook for the unlock banner: repaints the Achievements page only while it is on screen.
function S.RefreshAchievements()
    if S.achievements and S.achievements:IsVisible() then S.achievements:Refresh() end
    S.RefreshLeaderboard() -- an unlock changes your Achievers total
end
-- role (Friends only) pre-selects the Role of the new Friend.
function S.OpenPlayerAdd(section, name, evidence, owns, role)
    S.Open()
    if (owns and not owns()) or S.scrim:IsShown() then return end
    S.SetSection(section)
    if owns and (not owns() or S.section~=section or S.scrim:IsShown()) then return end
    S.editor.OpenForPlayer(section,name,evidence,role)
end
-- Opens the window on a page for the player a banner named; the entry is looked up again after each step.
-- encounters: open the Encounters page, Blacklist view, instead of the entry.
local function openFromBanner(saved,ownsBanner,encounters)
    local A=P.manual
    local store,region=A.store,A.region
    local section=saved.guild and "guildBlacklist" or "blacklist"
    local function find()
        if saved.guild then return guildRecord(P.GuildBlacklistName.Key(saved.name)) end
        for _,record in ipairs(A.records) do
            if record.id==saved.id and record.region==region and record.membership=="blacklist" then return record end
        end
    end
    local function owns()
        return A.nativeRead.read(GetCurrentRegion)==region and A.store==store and A.region==region and ownsBanner()
    end
    if not find() or not owns() or S.scrim and S.scrim:IsShown() then return end
    S.Open()
    if S.scrim:IsShown() or not owns() then return end
    local target=encounters and "encounters" or section
    if encounters then S.SetEncountersView("blacklist") end
    S.SetSection(target)
    if S.section~=target or S.scrim:IsShown() or not owns() then return end
    if encounters then
        local encounter=saved.encounter
        -- Id 0 (ledger ids start at 1) finds no group, so the page clears an earlier pick.
        S.encounters:Refresh(encounter and encounter.id or 0,encounter,owns)
        return
    end
    local record=find()
    if record then revealEntry(record) end
end
function S.OpenBlacklistEntry(saved,ownsBanner) openFromBanner(saved,ownsBanner) end
-- A banner that counts other players opens Encounters, with the shown player's row selected when it was recorded, else none.
function S.OpenEncounters(saved,ownsBanner) openFromBanner(saved,ownsBanner,true) end
-- Opens the window on Settings > General with the leaderboard's sharing switch in view.
function S.OpenSharingSetting()
    S.Open()
    if S.scrim:IsShown() then return end
    S.SetSection("settings")
    if S.section=="settings" then S.settings:ShowSharing() end
end
function S.Toggle() S.Create(); if S.window:IsShown() then S.window:Hide() else S.Open() end end
function S.Copy(record)
    if not record or record.membership=="guildBlacklist" or record.identityState=="unresolved" or S.scrim:IsShown() then return end
    S.copyBox:SetText(record.fullName); S.copyDialog:Show(); S.copyDialog:Raise(); S.copyBox:SetFocus(); S.copyBox:HighlightText(0,-1)
end
