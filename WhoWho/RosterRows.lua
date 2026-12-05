-- Roster row and status rendering, shared by the list and the detail pane.
local P=WhowhoPreview
local R={}
P.RosterRows=R
local L,C=P.L,P.colors
local roster=P.RosterModel
local roleNames=P.roleNames
local rosterRoleIconGap,classMarkerGap=3,6
local rankIconSize,rankIconGap=16,4

function R.ClassName(token)
    if not token then return L("Class unknown") end
    return L(token:sub(1,1) .. token:sub(2):lower())
end
local displayText=P.DisplayText
R.DisplayText=displayText
local presence=roster.Presence

-- "Seen online" is green in every state; an offline listing keeps its own tint.
function R.PresenceColor(state,caption)
    if caption=="Seen online" then return C.online end
    if state=="Listed" then return C.listedOffline end
    return C.body
end
local placeLabel=P.PlaceLabel
local function sameOwner(a,b,guild)
    if a==b then return true end
    if not a or not b then return false end
    -- Guild records are rebuilt on refresh. Their IDs include the guild scope.
    if guild then return a.id==b.id end
    return roster.SameIdentity(a,b)
end
local function invalidateRowBinding(row)
    row.binding=(row.binding or 0)+1
end
function R.ClearHover(row)
    for _,button in pairs({row,row.copyButton,row.inviteButton,row.deleteButton,row.favoriteButton}) do
        P.ResetButtonFeedback(button)
    end
    if row.statusHover then P.HideTooltip(row.statusHover) end
    if row.rankHover then P.HideTooltip(row.rankHover) end
end
local unknownPresenceHint="No verified online/offline information is available for this player."
function R.PresenceHint(record)
    local state,_,when=presence(record)
    if state=="Seen" then
        local date=P.FormatDate(when)
        if not date or date=="" then return L("Last known status. It may have changed.") end
        return L("Seen online %s. It may have changed.",date)
    end
    if state=="Unknown" then return L(unknownPresenceHint) end
    if state=="Listed" or state=="Checked" then return L("Last known status. It may have changed.") end
end
function R.BindPresenceHover(hover,label,record)
    if not hover then return end
    local hint=record and R.PresenceHint(record)
    if hover.presenceHint~=hint then P.HideTooltip(hover) end
    hover.presenceHint=hint
    hover:ClearAllPoints()
    hover:SetPoint("TOPLEFT",label,"TOPLEFT"); hover:SetPoint("BOTTOMRIGHT",label,"BOTTOMRIGHT")
    hover:SetShown(hint~=nil)
end
-- Technical check messages in plain words. Found/failed results get a short text; results with no data
-- read "Not checked" and keep the how-to for a tooltip. Anything not listed passes through unchanged.
local checkText,checkHint={}, {}
local function plain(table,text,keys) for _,key in ipairs(keys) do table[key]=text end end
plain(checkText,"You targeted them.",{"Target observed."})
plain(checkText,"Found in your party.",{"Party report found."})
plain(checkText,"Found in your raid.",{"Raid report found."})
plain(checkText,"Found in your guild.",{"Guild report found."})
plain(checkText,"Found in Recent Allies.",{"Recent Allies report."})
plain(checkText,"Found through Who.",{"Exact Who result found."})
plain(checkText,"No longer in your guild roster.",{"Guild roster no longer lists the selected Friend."})
plain(checkText,"Who found no exact match.",{"No exact Who result."})
plain(checkText,"Who gave no clear answer.",{"No fresh exact Who result."})
plain(checkText,"Another search took over. Try again.",{"Who check yielded to another search."})
plain(checkText,"Changed during the check. Try again.",{"Target changed during the check; try again.",
    "Party changed during the check; try again.","Raid changed during the check; try again.",
    "Guild changed during the check; try again.","Recent Allies changed during the check; try again."})
plain(checkText,"More than one player has this name. Nothing was saved.",{"Group identity is ambiguous.","Guild identity is ambiguous."})
plain(checkText,"Identity conflict. Nothing was saved.",{"Target identity conflicts with a saved Friend.",
    "Target identity conflicts with the saved Friend.","Target identity conflicts with an earlier observation.",
    "Guild identity conflicts with the saved Friend.","Recent Allies identity conflicts with the saved Friend.",
    "Party identity conflicts with the saved Friend.","Raid identity conflicts with the saved Friend."})
plain(checkHint,"Target this friend, then check again.",{"No target selected.","Non-player target skipped.",
    "Target the selected saved Friend and check again."})
plain(checkHint,"Close the Who tab, then check again.",{"Close the Who tab before checking this Friend."})
plain(checkHint,"Checks pause during combat. Try again after combat.",{"Checks paused during combat."})
plain(checkHint,"The game gave no readable answer. Try again in a moment, or target this friend.",{
    "Group data unavailable for this Friend.","Party data unavailable for this Friend.","Raid data unavailable for this Friend.",
    "Guild data not ready for this Friend.","Group identity unavailable.","Guild identity unavailable.",
    "Target unavailable or unreadable.","Target identity safety unavailable.","Target identity unavailable.",
    "Combat status unavailable.","Region changed or unavailable.","Target check unavailable: time unreadable.",
    "Target check unavailable; try again.","Who check unavailable.","Who could not register its chat filter.",
    "Who could not start its timer."})
-- These two also come back when the read worked but the Friend is not listed or the player has no guild.
plain(checkHint,"Could not confirm this Friend in your group, guild or Recent Allies. Target this friend, then check again.",{
    "Guild data unavailable for this Friend.","Recent Allies data unavailable for this Friend."})
-- Returns the English key for the Checked value and, when nothing was checked, the how-to key for its tooltip.
function R.CheckResult(message)
    if checkHint[message] then return "Not checked",checkHint[message] end
    return checkText[message] or message
end
function R.BindCheckHover(hover,label,hint)
    if hover.checkHint~=hint then P.HideTooltip(hover) end
    hover.checkHint=hint
    hover:ClearAllPoints()
    hover:SetPoint("TOPLEFT",label,"TOPLEFT"); hover:SetPoint("BOTTOMRIGHT",label,"BOTTOMRIGHT")
    hover:SetShown(hint~=nil)
end
-- Noon-ish yesterday from the clock fields: now-86400 lands two days back in the hour after a 23 hour day.
local function yesterdayOf(now)
    local t=P.manual.nativeRead.read(date,"*t",now)
    if type(t)=="table" and type(t.hour)=="number" and type(t.min)=="number" and type(t.sec)=="number" then
        return now-t.hour*3600-t.min*60-t.sec-43200
    end
    return now-86400
end
-- Recent times read "Today 13:28" or "Yesterday 13:28"; older or time-less values keep the date format.
function R.RecentDate(value)
    local text=P.FormatDate(value)
    if type(text)~="string" then return text end
    local day,clock=text:match("^(%d%d/%d%d/%d%d%d%d) (%d%d:%d%d)$")
    local now=day and P.manual.encounterLedger.now()
    if not now then return text end
    local function dayOf(at) return (P.FormatDate(at) or ""):match("^%S+") end
    if day==dayOf(now) then return L("Today %s",clock) end
    if day==dayOf(yesterdayOf(now)) then return L("Yesterday %s",clock) end
    return text
end
-- After the name: the rank icon (Friends of rank 2 or more), then the "(?)" marker. Both come out of the name's width.
function R.FitName(row, width, showClass)
    local unknown=showClass and row.record~=nil and not row.record.class
    local icon=row.rankTip~=nil
    row.classMarker:SetShown(unknown)
    row.rankIcon:SetShown(icon); row.rankHover:SetShown(icon)
    local taken=(icon and rankIconGap+rankIconSize or 0)+(unknown and classMarkerGap+row.classMarker:GetWidth() or 0)
    if taken>0 then width=math.max(1,math.min(math.ceil(row.name:GetUnboundedStringWidth()),width-taken)) end
    row.name:SetWidth(width)
    row.rankIcon:ClearAllPoints(); row.rankIcon:SetPoint("LEFT",row.name,"RIGHT",rankIconGap,0)
    row.classMarker:ClearAllPoints()
    if icon then row.classMarker:SetPoint("LEFT",row.rankIcon,"RIGHT",classMarkerGap,0)
    else row.classMarker:SetPoint("LEFT",row.name,"RIGHT",classMarkerGap,0) end
end

-- Line under the name. Friends: "Class Level · note". Compact rows fold Role in and split the line around the
-- coloured Status label: prefix "Class Level · Role ·", Status, suffix "· note" (see R.PlaceSubLine).
-- Blacklists: the reasons.
local maxReasons=2
local function subLine(record,blacklist,compact)
    local parts={}
    local function add(text) if text and text~="" then parts[#parts+1]=text end end
    if blacklist then
        local ids=record.reasonIds
        local head=P.manual.validReasons(ids) and P.manual.reasonText({unpack(ids,1,maxReasons)}," · ") or ""
        if head~="" then
            add(head)
            if #ids>maxReasons then add("+" .. (#ids-maxReasons)) end
        end
        local tail=head~="" and table.concat(parts," · ",2) or ""
        return table.concat(parts," · "),"",head,tail
    else
        add(R.ClassName(record.class) .. (record.level and (" " .. record.level) or ""))
        local note=record.note and record.note:match("[^\r\n]+")
        if compact then
            add(record.role and L(roleNames[record.role] or ""))
            return table.concat(parts," · ") .. " ·",note and ("· " .. note) or ""
        end
        add(note)
    end
    return table.concat(parts," · "),""
end

-- Blacklist sub-line too wide: cut the reasons with "…" and keep "+N" whole when it fits.
-- Runs in PlaceSubLine, after Arrange has set the width of this paint.
local function fitReasons(row,width)
    local line,head,tail=row.reasonLine,row.reasonHead,row.reasonTail
    if tail=="" or head=="" then return line end
    local function wide(text) row.note:SetText(text); return row.note:GetUnboundedStringWidth()>width end
    if not wide(line) then return line end
    local cut=#head
    while cut>1 do
        cut=cut-1
        while cut>1 and head:byte(cut+1)>=128 and head:byte(cut+1)<192 do cut=cut-1 end
        local piece=head:sub(1,cut):gsub("%s*\194\183%s*$",""):gsub("%s+$","")
        local text=piece .. "… · " .. tail
        if piece~="" and not wide(text) then return text end
    end
    return line
end

local subGap=4
-- Compact Friends rows: Status sits in the sub-line after the prefix, same colour and tooltip as the column.
-- The Status keeps its full width; the prefix truncates first, then the suffix gets what is left (it hides at 0,
-- since a zero-width label would size itself to its text).
function R.PlaceSubLine(row)
    local compact=row.record~=nil and row.section=="friend" and row.compact==true
    local kind=compact and "meta" or "body"
    if row.statusType~=kind then row.statusType=kind; P.Type(row.status,kind) end
    local width=row.subWidth
    if row.reasonLine then row.note:SetText(fitReasons(row,width)) end
    row.note:SetWidth(width)
    row.note:SetShown(true)
    row.suffix:Hide()
    if not compact then return end
    local statusWidth=math.min(math.ceil(row.status:GetUnboundedStringWidth()),width)
    local prefix=math.min(math.ceil(row.note:GetUnboundedStringWidth()),math.max(0,width-statusWidth-subGap))
    row.note:SetShown(prefix>0)
    if prefix>0 then row.note:SetWidth(prefix) end
    local x=prefix>0 and prefix+subGap or 0
    row.status:ClearAllPoints(); row.status:SetPoint("LEFT",row.note,"LEFT",x,0)
    row.status:SetSize(statusWidth,16)
    local rest=width-x-statusWidth-subGap
    if rest>=4 and row.suffix:GetText()~="" then
        row.suffix:ClearAllPoints(); row.suffix:SetPoint("LEFT",row.status,"RIGHT",subGap,0)
        row.suffix:SetSize(rest,16); row.suffix:Show()
    end
end

local function bindClick(row,button,action)
    local pressed
    button:HookScript("OnMouseDown",function(_,key)
        if key=="LeftButton" then
            pressed={record=row.record,owner=row.inputOwner,binding=row.binding,muted=row.chatMuted}
        end
    end)
    button:SetScript("OnClick",function(self,key)
        local press=pressed
        pressed=nil
        -- Keep a stale press until release so it cannot look like a direct click on the new owner.
        if press and (not press.record or press.owner~=row.inputOwner) then return end
        action(row,self,key,press)
    end)
end

function R.Bind(row,record,section,selectedId,actionAvailable,inviteIssue,chatMuted)
    local guild=section=="guildBlacklist"
    local personal=section=="blacklist"
    local blacklist=personal or guild
    local previous=row.record
    if row.section~=section or not sameOwner(previous,record,guild) then
        row.inputOwner=(row.inputOwner or 0)+1
    end
    if previous~=record then
        R.ClearHover(row)
        invalidateRowBinding(row)
    end
    row.record,row.section=record,section
    if personal then
        row.chatMuted=chatMuted
        P.SetEnabled(row.inviteButton,actionAvailable)
        row.muteIcon:SetVertexColor(unpack(actionAvailable and C.body or C.disabled))
    elseif section=="friend" then
        row.inviteIssue=inviteIssue
        P.SetEnabled(row.inviteButton,actionAvailable)
        row.inviteIcon:SetVertexColor(unpack(actionAvailable and C.body or C.disabled))
    else
        row.inviteButton:Disable()
    end
    if row.muteSlash then row.muteSlash:SetShown(personal and row.chatMuted==true or false) end
    row.copyButton:SetShown(not guild); row.inviteButton:SetShown(not guild)
    if row.deleteButton then
        local enabled=not guild or actionAvailable==true
        P.SetEnabled(row.deleteButton,enabled)
        row.deleteGlyph:SetVertexColor(unpack(enabled and C.deleteGlyph or C.disabled))
    end
    if row.favoriteButton then
        local show=record and record.membership=="friend" and record.identityState~="unresolved"
        row.favoriteButton:SetShown(show==true)
        if show then
            local x=record.favorite and 32 or 0
            row.favoriteGlyph:SetTexCoord((x+4)/64,(x+28)/64,4/32,28/32)
            row.favoriteGlyph:SetVertexColor(unpack(record.favorite and C.favorite or C.muted))
        end
    end
    if record then
        row.copyButton:SetEnabled(record.identityState~="unresolved")
        row.selected=record.id==selectedId
        row.selectedColor=C.friendSelected
        P.UpdateButton(row)
        row.leadingEdge:SetShown(row.selected)
        P.SetPaletteFill(row.rule,C.line)
        row.name:SetText(guild and displayText(record.fullName) or record.fullName)
        if blacklist then
            row.name:SetTextColor(P.NameColor(personal and record or nil,true,roster.DisplayClass(record,personal)))
        else
            row.name:SetTextColor(P.NameColor(record,true))
        end
        -- Compact Friends rows fold Role and Status into the sub-line.
        local compact=not blacklist and row.compact==true
        row.role:SetText(blacklist and "" or L(roleNames[record.role] or ""))
        P.ShowRoleIcon(row.roleIcon,not blacklist and not compact and record.role or nil)
        local line,suffix,head,tail=subLine(record,blacklist,compact)
        row.note:SetText(line); row.suffix:SetText(suffix)
        if blacklist then row.reasonLine,row.reasonHead,row.reasonTail=line,head,tail else row.reasonLine=nil end
        if blacklist then
            row.status:SetText("")
        else
            local state,caption=presence(record)
            row.status:SetText(L(caption))
            row.status:SetTextColor(unpack(R.PresenceColor(state,caption)))
        end
        R.BindPresenceHover(row.statusHover,row.status,not blacklist and record or nil)
        row.inviteIcon:SetShown(section=="friend"); row.muteIcon:SetShown(section=="blacklist")
        local rank=not blacklist and P.FriendRankUi.info(record) or nil
        local tip=rank and rank.rank>=2 and P.FriendRankUi.tip(rank) or nil
        if row.rankTip~=tip then P.HideTooltip(row.rankHover) end
        row.rankTip=tip
        if tip then row.rankIcon:SetTexture(P.FriendRankUi.badge(rank.rank)) end
        row:Show()
    else
        row.rankTip=nil
        row.selected=false
        row.copyButton:Disable()
        row.name:SetText("")
        row.role:SetText("")
        row.roleIcon:Hide()
        row.note:SetText("")
        row.reasonLine=nil
        row.suffix:SetText("")
        row.status:SetText("")
        row.name:SetTextColor(P.NameColor())
        row:Hide()
    end
end

local function createRow(parent,actions)
    local row=P.Button(parent,"",638,P.LayoutMetrics.rowHeight,nil,"row")
    bindClick(row,row,actions.select)
    row:HookScript("OnHide",function() row.inputOwner=(row.inputOwner or 0)+1 end)
    P.RosterRowChrome(row)
    -- Edge to edge, a bottom rule, unlike the inset Encounters rows.
    row.background:ClearAllPoints(); row.background:SetPoint("TOPLEFT"); row.background:SetPoint("BOTTOMRIGHT",0,1)
    row.rule:ClearAllPoints(); row.rule:SetPoint("BOTTOMLEFT"); row.rule:SetPoint("BOTTOMRIGHT")
    row.name=placeLabel(row,"",22,-9,"name",C.text); row.name:SetHeight(22); row.name:SetJustifyV("MIDDLE"); row.name:SetWordWrap(false)
    row.classMarker=P.Label(row,"(?)","meta",C.muted)
    row.classMarker:SetPoint("LEFT",row.name,"RIGHT",classMarkerGap,0)
    row.classMarker:SetWidth(math.ceil(row.classMarker:GetUnboundedStringWidth()))
    row.classMarker:Hide()
    row.rankIcon=row:CreateTexture(nil,"ARTWORK")
    row.rankIcon:SetSize(rankIconSize,rankIconSize)
    row.rankIcon:Hide()
    row.role=P.Label(row,"","meta",C.body)
    row.roleIcon=P.RoleIcon(row,row.role,17,rosterRoleIconGap)
    row.note=placeLabel(row,"",22,-32,"meta",C.muted); row.note:SetHeight(16); row.note:SetWordWrap(false)
    row.status=P.Label(row,"","body",C.body)
    row.suffix=placeLabel(row,"",22,-32,"meta",C.muted); row.suffix:SetWordWrap(false); row.suffix:SetJustifyV("MIDDLE"); row.suffix:Hide()
    for _,caption in ipairs({row.role,row.status}) do
        caption:SetHeight(24); caption:SetJustifyH("LEFT"); caption:SetJustifyV("MIDDLE"); caption:SetWordWrap(false)
    end
    do
        row.favoriteButton=P.Button(row,"",34,34,nil,"action")
        bindClick(row,row.favoriteButton,actions.favorite)
        row.favoriteButton:SetPoint("LEFT",6,0)
        row.favoriteButton:HookScript("OnEnter",function(self)
            if row.record and not actions.blocked() then
                P.ShowTooltip(self,L(row.record.favorite and "Remove from Favorites" or "Add to Favorites"))
            end
        end)
        row.favoriteButton:HookScript("OnLeave",function(self) P.HideTooltip(self) end)
        row.favoriteGlyph=row.favoriteButton:CreateTexture(nil,"ARTWORK")
        row.favoriteGlyph:SetSize(22,22); row.favoriteGlyph:SetPoint("CENTER")
        row.favoriteGlyph:SetTexture(P.media.."LedgerFavorite.tga")
        -- Hit area only (tooltip and row selection): a P.Button would paint a hover fill.
        row.statusHover=CreateFrame("Button",nil,row); row.statusHover:SetPoint("TOPLEFT",row.status,"TOPLEFT"); row.statusHover:SetPoint("BOTTOMRIGHT",row.status,"BOTTOMRIGHT")
        bindClick(row,row.statusHover,actions.select)
        row.statusHover:SetScript("OnEnter",function(self)
            local record=row.record
            local hint=record and R.PresenceHint(record)
            if hint and not actions.blocked() then P.ShowTooltip(self,hint) end
        end)
        row.statusHover:SetScript("OnLeave",function(self) P.HideTooltip(self) end)
        -- Hover for the rank icon: the badge must not read as a PvP rank.
        row.rankHover=CreateFrame("Button",nil,row); row.rankHover:SetAllPoints(row.rankIcon)
        bindClick(row,row.rankHover,actions.select)
        row.rankHover:SetScript("OnEnter",function(self) if row.rankTip and not actions.blocked() then P.ShowTooltip(self,row.rankTip) end end)
        row.rankHover:SetScript("OnLeave",function(self) P.HideTooltip(self) end)
    end
    row.copyButton=P.CopyNameButton(row,"")
    bindClick(row,row.copyButton,actions.copy)
    row.copyButton:SetPoint("RIGHT",-52,0)
    row.copyButton:HookScript("OnEnter",function(self)
        if actions.blocked() then R.ClearHover(row)
        elseif row.record then P.ShowTooltip(self,L("Copy %s",row.record.fullName)) end
    end)
    row.copyButton:HookScript("OnLeave",function(self) P.HideTooltip(self) end)
    row.inviteButton=P.Button(row,"",34,34,nil,"action"); row.inviteButton:SetPoint("RIGHT",-8,0); row.inviteButton:Disable()
    do
        bindClick(row,row.inviteButton,actions.inviteOrMute)
        row.inviteButton:HookScript("OnHide",function() invalidateRowBinding(row) end)
        row.inviteButton:ClearAllPoints(); row.inviteButton:SetPoint("RIGHT",-80,0)
        row.copyButton:ClearAllPoints(); row.copyButton:SetPoint("RIGHT",-44,0)
        row.deleteButton=P.Button(row,"",34,34,nil,"action")
        bindClick(row,row.deleteButton,actions.delete)
        row.deleteButton:SetPoint("RIGHT",-8,0)
        row.deleteGlyph=P.ActionGlyph(row.deleteButton,"close",22,C.deleteGlyph); row.deleteGlyph:SetPoint("CENTER")
        P.Tooltip(row.deleteButton,L("Delete entry"))
    end
    row.inviteIcon=P.ActionGlyph(row.inviteButton,"plus",20,C.disabled); row.inviteIcon:SetPoint("CENTER",row.inviteButton,"CENTER",0,0)
    row.muteIcon=P.ActionGlyph(row.inviteButton,"mute",18,C.disabled); row.muteIcon:SetPoint("CENTER",row.inviteButton,"CENTER",0,0)
    do
        row.muteSlash=row.inviteButton:CreateLine(nil,"OVERLAY")
        row.muteSlash:SetStartPoint("CENTER",row.inviteButton,-6,-6)
        row.muteSlash:SetEndPoint("CENTER",row.inviteButton,6,6)
        row.muteSlash:SetThickness(2)
        row.muteSlash:SetColorTexture(unpack(C.body))
        row.muteSlash:Hide()
    end
    row.inviteButton:HookScript("OnEnter",function(self)
        if not row.record or actions.blocked() then return end
        if row.section=="friend" then
            P.ShowTooltip(self,row.inviteIssue and L(row.inviteIssue) or L("Invite %s",row.record.fullName))
        else
            local caption="Chat muting unavailable for %s"
            if self:IsEnabled() then
                caption=row.chatMuted and "Chat muted · Unmute %s" or "Mute chat from %s"
            end
            P.ShowTooltip(self,L(caption,row.record.fullName))
        end
    end)
    row.inviteButton:HookScript("OnLeave",function(self) P.HideTooltip(self) end)
    row:HookScript("OnEnter",function(self) if actions.blocked() then R.ClearHover(self) end end)
    -- Focus is per frame: a child takes it from the row, so the row fill follows the pointer rectangle instead.
    local function syncHover() row.hovered=row:IsEnabled() and row:IsMouseOver() and not actions.blocked(); row.paintFeedback(row) end
    for _,child in ipairs({row.favoriteButton,row.statusHover,row.rankHover,row.copyButton,row.inviteButton,row.deleteButton}) do
        child:HookScript("OnEnter",function() if not actions.blocked() then row.hovered=row:IsEnabled(); row.paintFeedback(row) end end)
        child:HookScript("OnLeave",syncHover)
    end
    row:HookScript("OnLeave",syncHover)
    return row
end

function R.Create(parent,actions)
    local rows={}
    for i=1,10 do rows[i]=createRow(parent,actions) end
    return rows
end
