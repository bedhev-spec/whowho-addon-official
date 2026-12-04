-- Row actions of the roster: copy, favorite, invite or mute. Shell state is read through P.Shell at call time.
local P = WhowhoPreview
local R = {}
P.RosterActions = R
local function guildPage() return P.Shell.GuildPage() end
local favoriting,muting=false,false
-- The Shell passes its pointer guard and footer writer (Shell locals) to each action.
function R.Copy(row,rosterPointerBlocked)
    local S=P.Shell
    if not guildPage() and row.record and not rosterPointerBlocked() then S.Copy(row.record) end
end
function R.Favorite(row,press,rosterPointerBlocked,showFooter)
    local S=P.Shell
    local record=row.record
    if not record or record.membership~="friend" or favoriting or rosterPointerBlocked() then return end
    if press and press.record.favorite~=record.favorite then return end
    favoriting=true
    local saved,issue=P.manual.setFavorite(record,not record.favorite)
    favoriting=false
    if saved then S.Refresh()
    else showFooter(issue,true) end
end
function R.InviteOrMute(row,button,key,press,rosterPointerBlocked,showFooter)
    local S=P.Shell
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
