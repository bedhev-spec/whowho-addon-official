-- Simulated: roster row actions (copy, favorite, invite, mute) and their guards when the row buttons or RosterActions are driven directly.
local root=arg[1] or "."; local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local config={region=3,time=100}
local p,s,e=H.fresh(root,nil,{484,800},config)
local units,invites={}, {}
e.UnitExists=function(unit) return units[unit]~=nil end
e.UnitIsPlayer=function(unit) return units[unit]~=nil end
e.GetUnitName=function(unit) return units[unit] and units[unit].name end
e.UnitGUID=function(unit) if unit=="player" then return "Player-1234-000000AA" end return units[unit] and units[unit].guid end
e.UnitClass=function() return "Mage","MAGE" end
e.UnitLevel=function() return 22 end
e.UnitFactionGroup=function() return "Alliance" end
e.UnitPhaseReason=function() return nil end
e.Enum={PhaseReason={RuleSet=5},PermanentChatChannelType={Zone=1,Custom=3}}
e.IsInRaid=function() return false end
e.GetNumSubgroupMembers=function() return 0 end
e.InCombatLockdown=function() return false end
e.date=function() return "2026-11-19 12:30" end
e.C_PartyInfo={CanInvite=function() return true end,InviteUnit=function(name) invites[#invites+1]=name end}
e.GetLocale=function() return "enUS" end
e.C_ChatInfo={GetGeneralChannelID=function() return 59 end,
    GetChannelInfoFromIdentifier=function() return {name="Trade",zoneChannelID=61,localID=7,channelType=1} end}
e.ChatFrameUtil.AddMessageEventFilter=function() end
s:event("ADDON_LOADED","WhoWho")
p.Init(); p.manual.chatMute.install()
p.Toggle()
local A,S,D=p.manual,p.Shell,p.RosterActions
check(A.chatMute.available(),"fixture: chat muting is available")
assert(A.save(nil,"friend","Ari North","",nil))
assert(A.save(nil,"friend","Bea North","",nil))
local bad=assert(A.save(nil,"blacklist","Bad North","",nil,{"other"}))
A.store.get(bad.id).guid="Player-1234-000000AB"
A.refresh(); S.Refresh()

-- Counts calls to tbl[key]; hook runs inside each call before the real one.
local function spy(tbl,key,hook)
    local real,log=tbl[key],{}
    tbl[key]=function(...)
        log[#log+1]=true
        if hook then hook() end
        return real(...)
    end
    return log,function() tbl[key]=real end
end
local unblocked=function() return false end
local footers={}
local function footer(message,issue) footers[#footers+1]={message,issue} end
local function once(fn)
    local done=false
    return function() if not done then done=true; fn() end end
end

-- Copy: a mouse-over on the open filter menu blocks the click; once it is gone the same click opens the dialog.
do
    local row=S.rows[1]
    S.filterMenu:Show(); S.filterMenu.pointerOver=true
    row.copyButton:Click()
    check(not S.copyDialog:IsShown(),"a click under the open filter menu copies nothing")
    S.filterMenu:Hide(); S.filterMenu.pointerOver=false
    local section=S.section
    S.section="guildBlacklist"; row.copyButton:Click(); S.section=section
    check(not S.copyDialog:IsShown(),"a Friends row copies nothing while the guild page is selected")
    row.copyButton:Click()
    check(S.copyDialog:IsShown() and S.copyBox:GetText()=="Ari North","the same click opens the copy dialog for the row")
    S.copyDialog:Hide()
end

-- Favorite: blocked, stale press, non-friend record and reentry change nothing; the next press still works.
do
    local row=S.rows[1]
    local button=row.favoriteButton
    local record=row.record
    local calls,restore=spy(A,"setFavorite")
    S.scrim:Show(); button:Click(); S.scrim:Hide()
    check(#calls==0 and not A.store.get(record.id).favorite,"a click under the scrim saves nothing")
    D.Favorite(row,{record={favorite=not record.favorite}},unblocked,footer)
    check(#calls==0 and #footers==0,"a press that began on a differently starred row saves nothing")
    D.Favorite({record={membership="blacklist"}},nil,unblocked,footer)
    check(#calls==0,"a record outside Friends is never starred")
    restore()
    calls,restore=spy(A,"setFavorite",once(function() button:Click() end))
    button:Click()
    restore()
    check(#calls==1 and A.store.get(record.id).favorite==true,"a click raised while saving is dropped: one save, "..#calls)
    S.Refresh()
    S.rows[1].favoriteButton:Click()
    check(not A.store.get(record.id).favorite,"afterwards the next click toggles again")
    D.Favorite(S.rows[1],{record=S.rows[1].record},unblocked,footer)
    check(A.store.get(record.id).favorite==true,"a press that began on this row saves")
    -- A throw inside the save reaches the click, and the guard is released: the next click still toggles.
    S.Refresh()
    local real=A.setFavorite
    A.setFavorite=function() error("favorite boom",0) end
    local ok,err=pcall(S.rows[1].favoriteButton.Click,S.rows[1].favoriteButton)
    A.setFavorite=real
    check(not ok and err=="favorite boom" and A.store.get(record.id).favorite==true,"a throw while saving reaches the click and saves nothing")
    S.rows[1].favoriteButton:Click()
    check(not A.store.get(record.id).favorite,"after a failed save the next click toggles again")
end

-- Invite: blocked under the scrim, refused on a guild page; the same click sends once the guard is clear.
do
    S.Refresh()
    local button=S.rows[1].inviteButton
    local calls,restore=spy(A.invite,"request")
    S.scrim:Show(); button:Click(); S.scrim:Hide()
    check(#calls==0 and #invites==0,"a click under the scrim requests no invitation")
    local section=S.section
    S.section="guildBlacklist"
    D.InviteOrMute(S.rows[1],button,"LeftButton",nil,unblocked,footer)
    S.section=section
    check(#calls==0 and #invites==0 and #footers==0,"the guild page requests no invitation")
    button:Click()
    restore()
    check(#calls==1 and #invites==1 and invites[1]=="Ari North","the same click invites the row")
end

-- Mute: a stale press and a press raised while saving change nothing; the next click still works.
do
    S.SetSection("blacklist"); S.searchBox:SetText("")
    local row=S.rows[1]
    local button=row.inviteButton
    check(row.record.fullName=="Bad North" and button:IsEnabled() and row.chatMuted==false,"fixture: Bad North can be muted")
    local calls,restore=spy(A,"setChatMuted")
    D.InviteOrMute(row,button,"LeftButton",{binding=row.binding,muted=not row.chatMuted},unblocked,footer)
    check(#calls==0,"a press that began on a differently muted row saves nothing")
    D.InviteOrMute(row,button,"LeftButton",{binding=row.binding-1,muted=row.chatMuted},unblocked,footer)
    check(#calls==0,"a press that began on a rebound row saves nothing")
    restore()
    calls,restore=spy(A,"setChatMuted",once(function() button:Click() end))
    button:Click()
    restore()
    check(#calls==1 and A.store.get(bad.id).whisperMuted==true,"a click raised while saving is dropped: one save, "..#calls)
    S.rows[1].inviteButton:Click()
    check(not A.store.get(bad.id).whisperMuted,"afterwards the next click unmutes")
    -- A throw inside the save reaches the click, and the guard is released: the next click still mutes.
    local real=A.setChatMuted
    A.setChatMuted=function() error("mute boom",0) end
    local ok,err=pcall(S.rows[1].inviteButton.Click,S.rows[1].inviteButton)
    A.setChatMuted=real
    check(not ok and err=="mute boom" and not A.store.get(bad.id).whisperMuted,"a throw while saving reaches the click and mutes nothing")
    S.rows[1].inviteButton:Click()
    check(A.store.get(bad.id).whisperMuted==true,"after a failed save the next click mutes")
end

check(s.forbiddenCalls==0,"no forbidden native call")
print(("RESULT roster-actions %d passed; simulated, no client capability established"):format(count))
