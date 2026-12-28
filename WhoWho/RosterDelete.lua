-- Delete flow of a roster row: confirmation dialog, quick delete, stale guild confirmation. Shell state is read through P.Shell at call time.
local P = WhowhoPreview
local R = {}
P.RosterDelete = R
local L,C=P.L,P.colors
local roster,displayText=P.RosterModel,P.DisplayText
local function guildPage() return P.Shell.GuildPage() end
local report=P.Signals.reporter()
-- A peer can delete and re-add the entry, so its open confirmation closes once it is unlisted.
local function closeStaleGuildDelete()
    local S=P.Shell
    local target=S.deleteTarget
    if not (target and target.guild) then return end
    local records,scope,status=P.GuildBlacklistActions.records()
    -- Unsettled membership lists nothing and says nothing about the entry.
    if not scope and status~="no_guild" then return end
    local key=P.GuildBlacklistName.Key(target.name)
    for _,record in ipairs(records) do
        if record.searchKey==key then return end
    end
    S.deleteDialog:Hide()
end
local deleteBusy = false
-- Clears the flag even when fn throws, so one error cannot block every later delete; the error still reaches the client.
local function whileBusy(fn,...)
    deleteBusy=true
    local ok,err=pcall(fn,...)
    deleteBusy=false
    if not ok then error(err,0) end
end
local function showDeleteError(issue)
    local S=P.Shell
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
    local S=P.Shell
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
    S.deleteMessage:SetHeight(0)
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
    S.deleteConfirm:ClearAllPoints()
    S.deleteConfirm:SetPoint("BOTTOM",(S.deleteCancel:GetWidth()+12)/2,24)
    if issue then showDeleteError(issue) end
    S.deleteDialog:Show()
    S.deleteDialog:Raise()
end
local function deleteRecord(target)
    local S=P.Shell
    local ok, issue
    if target.guild then
        -- A paused transport resumes with a new write token; the read scope still identifies the same guild.
        local token,_,scope=P.GuildBlacklistActions.context()
        local called,result
        if token and scope==target.scope then called,result=pcall(P.GuildBlacklist.remove,target.name,token) end
        -- The dialog says "unavailable"; the fault itself goes to the error handler.
        if called==false then report(result) end
        ok=called and (result=="removed" or result=="missing")
        issue="Deleting is unavailable."
    else
        ok,issue=P.manual.delete(target)
    end
    if ok then
        S.deleteDialog:Hide()
        -- Another row going away keeps the selection; Reconcile drops it if it vanished too.
        if target.id and S.selectedId==target.id then S.revealSaved=false; S.savedOutside=false; S.compactDetail=false; S.Select(nil)
        else S.Refresh() end
    end
    return ok,issue
end
local function quickDeleteTime()
    local now=P.manual.nativeRead.read(GetTime)
    if type(now)=="number" and now==now and now>=0 and now<math.huge then return now end
end
R.Now=quickDeleteTime
local function requestGuildDelete(row,record,rosterPointerBlocked,requestGuildSync)
    local S=P.Shell
    local owner=row.inputOwner
    local token,_,scope=P.GuildBlacklistActions.context()
    if row.inputOwner~=owner or not guildPage() or not row:IsVisible() or rosterPointerBlocked() then return end
    if not token or scope~=record.scope then S.Refresh(); return end
    showDeleteDialog(record,{guild=true,name=record.fullName,scope=record.scope})
    -- Can refresh and rebind rows at once, so the dialog target is captured first.
    requestGuildSync()
end
local function deleteFriendRow(row,record,rosterPointerBlocked)
    local target={id=record.id,region=record.region,fullName=record.fullName,guid=record.guid,membership=record.membership}
    if P.db.skipDeleteConfirmation then
        local now=quickDeleteTime()
        if row.record==record and not rosterPointerBlocked() then
            local last=row.lastQuickDelete
            local moved=P.Shell.movedAt -- Battle.net may have just put another Friend under a resting pointer
            -- A move whose time could not be read counts from this click.
            if moved==true and now then moved=now; P.Shell.movedAt=now end
            if not now or moved and now-moved<1 then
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
end
local function deleteRosterRow(row,press,rosterPointerBlocked,requestGuildSync)
    local record=row.record
    local guild=guildPage()
    -- Guild records are rebuilt on refresh; bindClick already rejects a press whose row changed entry.
    if not record or record.membership=="battlenet" or (not guild and press and press.record~=record) or deleteBusy or rosterPointerBlocked() then return end
    if guild then whileBusy(requestGuildDelete,row,record,rosterPointerBlocked,requestGuildSync)
    else whileBusy(deleteFriendRow,row,record,rosterPointerBlocked) end
end

-- S.Create calls this after the copy dialog, so frame order, levels and the shared scrim stay as they were.
function R.Create(w)
    local S=P.Shell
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
        whileBusy(function()
            local ok, issue=deleteRecord(target)
            if not ok then showDeleteError(issue) end
        end)
    end,"Destructive")
    S.deleteCancel=P.Button(S.deleteDialog,L("Cancel"),100,34,function() S.deleteDialog:Hide() end)
    P.RoundButton(S.deleteConfirm,true); P.RoundButton(S.deleteCancel)
    P.ButtonIcon(S.deleteConfirm,"trash",16); P.FitButton(S.deleteConfirm)
end
R.CloseStaleGuild=closeStaleGuildDelete
-- The Shell passes its pointer guard and guild sync request; they are Shell locals.
R.Row=deleteRosterRow
