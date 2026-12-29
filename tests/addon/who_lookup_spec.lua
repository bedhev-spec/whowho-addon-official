-- Simulated Who and widget APIs. These cases do not establish native routing.
local root = arg[1] or "."
local H = dofile(root .. "/tests/addon/harness.lua")
local config = {region=3, time=100}
local p, s, e = H.answered(root, nil, nil, config)
local sends, timers, deferred = {}, {}, {}
local firstFrame, secondFrame = {}, {}
local filter, target, rows = nil, nil, {}
local duringSend, blocked = nil, 0
local targetUnreadable, unreadableIdentityReads = true, 0
e.InCombatLockdown = function() return false end
e.UnitExists = function(unit)
    if unit == "target" and targetUnreadable then return s.secret end
    return unit == "player" or unit == "target" and target ~= nil
end
e.UnitIsPlayer = e.UnitExists
e.GetUnitName = function()
    if targetUnreadable then unreadableIdentityReads=unreadableIdentityReads+1 end
    return target and target.fullName
end
e.UnitGUID = function()
    if targetUnreadable then unreadableIdentityReads=unreadableIdentityReads+1 end
    return target and target.guid
end
e.UnitClass = function() return "Mage", "MAGE" end
e.UnitLevel = function() return 42 end
e.Enum = { SocialWhoOrigin={Chat=2}, GameRule={IngameWhoListDisabled=5} }
e.C_GameRules = { IsGameRuleActive=function() return false end }
e.GetTime = function() return config.time end
e.UnitIsConnected = function() return true end
e.date = function() return "2026-11-19 12:30" end
e.WHO_NUM_RESULTS = "%d players total"
e.WHO_TAG_EXACT = "x-"
e.C_NameUtil = { ReplaceSurnameSeparatorWithLinkSeparator=function(name) return (name:gsub(" ", "-")) end }
local function q(name) return "x-" .. name:gsub(" ", "-") end
e.RAID_CLASS_COLORS = { SHAMAN={} }
e.C_FriendList = {
    SendWho=function(name, origin)
        -- Like the client: a click whose frame was hidden has lost its hardware event; the call is dropped, no error.
        if s.click and s.click.lost then blocked = blocked + 1; return "blocked" end
        sends[#sends+1] = {name=name, origin=origin}
        if duringSend then duringSend(name, origin) end
    end,
    GetNumWhoResults=function() return #rows, #rows end,
    GetWhoInfo=function(i) return rows[i] end,
}
e.hooksecurefunc = function(api, key, callback)
    local original = api[key]
    api[key] = function(...)
        if original(...) == "blocked" then return end -- a blocked call runs no hook
        callback(...)
    end
end
e.ChatFrameUtil = {
    AddMessageEventFilter=function(event, callback) assert(event == "CHAT_MSG_SYSTEM" and not filter); filter=callback end,
    RemoveMessageEventFilter=function(event, callback) assert(event == "CHAT_MSG_SYSTEM" and filter == callback); filter=nil end,
}
e.C_Timer = {
    NewTimer=function(delay, callback)
        assert(delay == 15)
        local handle = { callback=callback, Cancel=function(self) self.cancelled=true end }
        timers[#timers+1] = handle
        return handle
    end,
    After=function(delay, callback) assert(delay == 0); deferred[#deferred+1]=callback end,
}
local function flush()
    local callbacks = deferred
    deferred = {}
    for _, callback in ipairs(callbacks) do callback() end
end
local function chat(frame, text)
    return filter and filter(frame, "CHAT_MSG_SYSTEM", text) or false
end
local function lookupRow(name)
    return { fullName=name, level=41, raceStr="Tauren", classStr="Shaman", area="Stranglethorn Vale",
        fullGuildName="", filename="SHAMAN" }
end

s:event("ADDON_LOADED", "WhoWho"); p.Toggle()
local A, S = p.manual, p.Shell
local function attemptColor(color)
    for i, component in ipairs(color) do assert(S.detail.attempt.textColor[i]==component) end
end
assert(#sends == 0 and not filter)
local form = S.editor.controls
S.addButton:Click(); form.formName:SetText("Ornek Val"); form.formSave:Click()
local id = S.selectedId
assert(#sends == 1 and sends[1].name == q("Ornek Val") and sends[1].origin == 2 and filter and blocked == 0,
    "an unreadable target must not prevent Add Friend from reaching Who")
assert(unreadableIdentityReads == 0)
assert(S.detail.attempt:GetText() == "Checking Who…")
attemptColor(p.colors.text)
S.checkStatus:Click(); assert(#sends == 1)

rows = { lookupRow("Ornek Val") }
local line = "[41:Ornek Val]: Level 41 Tauren Shaman - Stranglethorn Vale"
assert(not chat(firstFrame, "1 players total"))
assert(not chat(firstFrame, "Ornek Val completed a quest"))
assert(chat(firstFrame, line) and chat(secondFrame, line))
assert(chat(firstFrame, "1 players total") and chat(secondFrame, "1 players total"))
assert(not chat(firstFrame, "1 players total"))
flush()
assert(not filter and timers[1].cancelled and S.selectedId == id)
assert(S.detail.current:GetText() == "Seen online" and S.selected.presenceReport.source == "Who" and p.RosterModel.Presence(S.selected) == "Listed")
assert(S.detail.attempt:GetText()=="Found through Who.")
assert(S.selected.onlineAt==100, "an exact Who result that lists the Friend online records the online time")
do -- The Who report is timed: a later online proof replaces it.
    local at=S.selected.presenceReport.at
    assert(type(at)=="number", "the Who report carries its time")
    local later={}; for k,v in pairs(S.selected) do later[k]=v end
    later.onlineAt=at+1
    assert(p.RosterModel.Presence(later)=="Seen", "a Who report older than a newer proof shows Seen")
end
-- Who names carry no guid; a Friend the book has not identified yet keeps that time only for the session.
do
    local before=A.store
    assert(A.flushOnline()==false and A.store==before and A.store.get(id).lastKnown==nil, "a Who time for an unidentified Friend is not saved")
end
attemptColor(p.colors.text)
assert(S.selected.class == "SHAMAN" and S.selected.level == 41 and A.store.get(id).lastKnown == nil)
e.IsInRaid=function() return false end
e.GetNumSubgroupMembers=function() return 0 end
S.refreshNow:Click()
assert(S.refreshStatus:GetText()=="Roster status found for 0 of 1 Friend." and S.refreshStatus.textColor[1]==p.colors.muted[1])
assert(#sends==1 and S.selectedId==id and S.detail.current:GetText()=="Seen online" and S.selected.presenceReport.source=="Who",
    "a roster miss keeps the Who result and sends no additional Who request")

config.time=120
local attempt=A.targetCheck.attempts[id]
A.targetCheck.attempts[id]=nil
assert(not A.whoLookup.request(S.selected) and #sends==1, "Who cannot start without a current Friend attempt")
A.targetCheck.attempts[id]=attempt
S.checkStatus:Click(); assert(#sends == 2 and S.detail.current:GetText() == "Seen online")
assert(unreadableIdentityReads == 0)
targetUnreadable=false
-- A previously populated global result and an update event alone establish no new observation.
s:event("WHO_LIST_UPDATE")
timers[#timers].callback(); assert(S.detail.current:GetText() == "Seen online" and not filter)
assert(S.detail.attempt:GetText()=="Who gave no clear answer.")
attemptColor(p.colors.warning)

config.time=140
S.checkStatus:Click(); assert(#sends == 3)
rows = {}
assert(chat(firstFrame, "0 players total") and chat(secondFrame, "0 players total"))
flush()
assert(not filter and S.detail.current:GetText() == "Seen online" and S.detail.attempt:GetText() == "Who found no exact match.")
attemptColor(p.colors.text)

config.time=160
S.checkStatus:Click(); assert(#sends == 4)
rows = {lookupRow("Ornek Val")}
assert(chat(firstFrame, line) and chat(firstFrame, "1 players total"))
e.C_FriendList.SendWho("Second Person", 2)
assert(not chat(secondFrame, line) and not chat(secondFrame, "1 players total"))
flush()
assert(not filter and S.detail.current:GetText() == "Seen online")
assert(S.detail.attempt:GetText() == "Another search took over. Try again.")

config.time=180
S.checkStatus:Click(); assert(#sends == 6 and filter)
assert(A.delete(S.selected)); S.Refresh()
local replacement = assert(A.save(nil, "friend", "Ornek Val", "", nil))
assert(replacement.id ~= id and #sends == 6)
assert(chat(firstFrame, line) and chat(firstFrame, "1 players total"))
flush()
assert(not filter and not A.whoLookup.hasReports())

config.time=200
target = {fullName="Ornek Val", guid="different-source"}
S.Select(A.records[1]); S.checkStatus:Click()
assert(S.detail.current:GetText() == "Seen online" and S.selected.presence == "Seen" and #sends == 6 and not filter)
target = nil
config.time=520
s:fire(S.window,"OnUpdate",1)
S.checkStatus:Click(); assert(#sends == 7 and filter)
assert(chat(firstFrame,line) and chat(firstFrame,"1 players total"))
flush()
assert(S.detail.current:GetText() == "Seen online")
config.time=820
s:fire(S.window,"OnUpdate",1)
-- The expired Who report yields to the online time the earlier Who result recorded.
assert(S.detail.current:GetText() == "Seen online" and S.selected.onlineAt and not A.whoLookup.hasReports())

config.time=840
e.LFGWhoListFrame={IsForbidden=function() return false end, IsVisible=function() return true end}
S.checkStatus:Click(); assert(#sends == 7 and not filter)
assert(S.detail.attempt:GetText() == "Not checked")
attemptColor(p.colors.text) -- a check that found nothing is not amber
e.LFGWhoListFrame=nil
S.checkStatus:Click(); assert(#sends == 8 and filter)
s:event("PLAYER_LEAVING_WORLD")
assert(not filter and S.detail.current:GetText() == "Seen online")

config.time=860
e.ChatFrameUtil.AddMessageEventFilter=function(_, callback)
    s:event("PLAYER_LEAVING_WORLD")
    filter=callback
end
e.ChatFrameUtil.RemoveMessageEventFilter=function(_, callback)
    if filter == callback then filter=nil end
end
S.checkStatus:Click(); assert(#sends == 8 and not filter)
e.ChatFrameUtil.AddMessageEventFilter=function(_, callback) filter=callback end
config.time=880
S.checkStatus:Click(); assert(#sends == 9 and filter)
-- The same row remains in the global list. Only the new pair can satisfy the check.
assert(chat(firstFrame, line) and chat(firstFrame, "1 players total"))
flush()
assert(S.detail.current:GetText() == "Seen online" and not filter)

config.time=900
local nestedRowHidden, nestedTotalHidden
duringSend=function(name, origin)
    duringSend=nil
    e.C_FriendList.SendWho(name, origin)
    nestedRowHidden=chat(firstFrame, line)
    nestedTotalHidden=chat(firstFrame, "1 players total")
end
S.checkStatus:Click()
flush()
assert(#sends == 11 and nestedRowHidden == false and nestedTotalHidden == false)
assert(not filter and S.detail.current:GetText() == "Seen online")
assert(S.detail.attempt:GetText() == "Another search took over. Try again.")

config.time=905
S.addButton:Click(); form.formName:SetText("New Friend"); form.formSave:Click()
assert(S.selected.fullName == "New Friend" and #sends == 11 and not filter)
assert(not S.selected.onlineAt, "a Friend without a Who result has no online time")
local cooldownRecord=S.selected
assert(S.detail.attempt:GetText()==p.L(A.whoLookup.cooldownMessage),
    "Add Friend must surface the localized Who cooldown in Last check")
attemptColor(p.colors.warning)
assert(S.detail.attemptLabel.textColor[1]==p.colors.muted[1])
S.Select(replacement)
assert(S.detail.attempt:GetText()=="Another search took over. Try again.")
attemptColor(p.colors.warning)
S.Select(cooldownRecord)
attemptColor(p.colors.warning)
S.Select(nil)
assert(S.detail.attempt:GetText()=="")
attemptColor(p.colors.text)
S.Select(cooldownRecord)
config.time=920
S.checkStatus:Click(); assert(#sends == 12 and sends[12].name == q("New Friend") and filter)
assert(S.detail.attempt:GetText()=="Checking Who…")
attemptColor(p.colors.text)
s:event("PLAYER_LEAVING_WORLD")

config.time=940
local playerFaction="Alliance"
target={fullName="Opposing Friend",guid="opposing-friend",faction="Horde"}
e.UnitFactionGroup=function(unit)
    if unit=="player" then return playerFaction end
    return target and target.faction
end
e.UnitClass=function() return "Priest","PRIEST" end
S.addButton:Click(); form.formName:SetText("Opposing Friend"); form.formSave:Click()
assert(S.selected.fullName=="Opposing Friend" and S.detail.current:GetText()=="Seen online")
assert(S.detail.affiliation:GetText()=="Horde · Local checks only")
assert(S.selected.class=="PRIEST" and S.selected.level==42)
assert(S.checkStatus:IsEnabled() and #sends==12 and not filter)
s:fire(S.checkStatus,"OnEnter")
assert(e.GameTooltip:GetText():find("Who can't look up this player",1,true))
s:fire(S.checkStatus,"OnLeave"); assert(not e.GameTooltip:IsShown())
target.faction=nil
config.time=950
S.checkStatus:Click()
assert(S.detail.current:GetText()=="Seen online" and S.selected.faction=="Horde" and #sends==12)
target=nil
config.time=960
S.checkStatus:Click()
assert(S.detail.attempt:GetText()==p.L("Seen nearby in the last 5 minutes.") and #sends==12,"a fresh sighting of an other-faction Friend says seen nearby")
config.time=1250
s:fire(S.window,"OnUpdate",1)
S.checkStatus:Click()
assert(S.detail.current:GetText()=="Seen online" and S.selected.class=="PRIEST" and S.selected.observed)
assert(S.detail.attempt:GetText()=="Who unavailable for the other faction." and #sends==12 and not filter)
attemptColor(p.colors.warning)
playerFaction=s.secret
S.checkStatus:Click()
assert(#sends==13 and sends[13].name==q("Opposing Friend") and filter)
assert(S.detail.affiliation:GetText()=="Horde","unreadable player faction should keep normal lookup")
s:event("PLAYER_LEAVING_WORLD")

local inCombat=false
e.InCombatLockdown=function() return inCombat end
local opposingLine="[41:Opposing Friend]: Level 41 Tauren Shaman - Stranglethorn Vale"
rows={lookupRow("Opposing Friend")}
for _,completedPair in ipairs({false,true}) do
    config.time=config.time+20
    local previousSends=#sends
    S.checkStatus:Click()
    assert(#sends==previousSends+1 and filter and A.whoLookup.running(S.selectedId))
    local oldFilter, timer=filter, timers[#timers]
    if completedPair then
        assert(chat(firstFrame,opposingLine) and chat(firstFrame,"1 players total") and #deferred==1)
    end
    inCombat=true
    s:event("PLAYER_REGEN_DISABLED")
    assert(not filter and timer.cancelled and not A.whoLookup.running(S.selectedId),
        "combat entry immediately closes the active Who request")
    inCombat=false
    s:event("PLAYER_REGEN_ENABLED")
    assert(not chat(secondFrame,opposingLine) and not chat(secondFrame,"1 players total")
        and not oldFilter(secondFrame,"CHAT_MSG_SYSTEM",opposingLine),
        "late Who chat is visible after combat")
    flush()
    timer.callback()
    assert(#sends==previousSends+1 and not A.whoLookup.hasReports() and S.detail.current:GetText()=="Seen online"
        and S.detail.attempt:GetText()=="Not checked",
        "leaving combat cannot retry a cancelled Who request or publish a previously completed pair")
    attemptColor(p.colors.text) -- a check that found nothing is not amber
end

local function checkFailure(owner,key,override,caption)
    config.time=config.time+16
    local original,previousSends=owner[key],#sends
    owner[key]=override
    S.checkStatus:Click()
    owner[key]=original
    assert(#sends==previousSends and not filter and not A.whoLookup.running(S.selectedId))
    assert(S.detail.attempt:GetText()==caption)
    attemptColor(caption=="Not checked" and p.colors.text or p.colors.warning)
end
checkFailure(e.C_FriendList,"SendWho",function() error("simulated rejection") end,"Who gave no clear answer.")
checkFailure(e.C_FriendList,"SendWho",function() end,"Who gave no clear answer.")
checkFailure(e.C_Timer,"NewTimer",function() end,"Not checked")
inCombat=true
S.checkStatus:Click()
assert(S.detail.attempt:GetText()=="Not checked")
attemptColor(p.colors.text) -- a check that found nothing is not amber
inCombat=false

for _,unavailableEvent in ipairs({"PLAYER_REGEN_DISABLED","PLAYER_LEAVING_WORLD","PLAYER_ENTERING_WORLD"}) do
    local p2,s2,e2=H.answered(root,nil,nil,{region=3,time=100})
    local loader
    for _,node in ipairs(s2.nodes) do
        if node.events.ADDON_LOADED then loader=node; break end
    end
    assert(loader)
    local register=loader.RegisterEvent
    loader.RegisterEvent=function(self,event)
        local registered=register(self,event)
        if event==unavailableEvent then return false end
        return registered
    end
    e2.InCombatLockdown=function() return false end
    e2.C_FriendList={SendWho=function() error("unexpected Who send") end}
    local hooked=false
    e2.hooksecurefunc=function() hooked=true end
    s2:event("ADDON_LOADED","WhoWho")
    if unavailableEvent=="PLAYER_ENTERING_WORLD" then
        assert(p2.initialized and hooked and loader.events.PLAYER_REGEN_DISABLED and loader.events.PLAYER_LEAVING_WORLD,
            "a failed world-entry listener preserves monitoring for Friends")
        local entry=assert(p2.manual.save(nil,"blacklist","Blocked Character","",nil,{"other"}))
        assert(p2.manual.whoLookup.requestBlacklist(entry,function() end)=="Who request monitoring is unavailable.")
    else
        assert(p2.initialized and not hooked and not loader.events.PLAYER_REGEN_DISABLED
            and not loader.events.PLAYER_LEAVING_WORLD and loader.events.PLAYER_TARGET_CHANGED,
            "failed cancellation prerequisites roll back only Who events and never install its send hook")
    end
    assert(s2.forbiddenCalls==0)
end

local function addBlacklist(name)
    S.SetSection("blacklist")
    S.addButton:Click()
    form.formName:SetText(name)
    form.reasonOptions.other:Click()
    form.formSave:Click()
end
local function saveBlacklistEdit(note)
    S.editButton:Click()
    assert(S.editor.IsShown())
    if note then form.formNote:SetText(note) end
    form.formSave:Click()
    assert(not S.editor.IsShown())
end
-- The saved Who class outlives the session report and an edit. Later cases need a class-less entry again:
-- reopen the book without that record's Who note.
local function dropWhoNote(id)
    local namespace
    for i=1,debug.getinfo(A.init,"u").nups do
        local name,value=debug.getupvalue(A.init,i)
        if name=="namespace" then namespace=value end
    end
    local book=A.store.export()
    assert(book.regions[3][id].whoSeen.class=="SHAMAN")
    book.regions[3][id].whoSeen=nil
    A.store=namespace.AddressBook.open(book); A.refresh(); S.RefreshBlacklistMetadata()
end
local function exactBlacklist(name, file)
    rows={lookupRow(name)}
    rows[1].filename=file
    local line=("[41:%s]: Level 41 Tauren Shaman - Stranglethorn Vale"):format(name)
    assert(chat(firstFrame,line) and chat(firstFrame,"1 players total"))
end

assert(A.relogRefreshEnabled(), "coverage uses the default relog refresh setting")
s:event("PLAYER_ENTERING_WORLD",true,false)
S.SetSection("blacklist")
S.ResetFooter()
assert(S.footer.textColor[1]==p.colors.muted[1])
e.C_ClassColor={GetClassColor=function(token)
    return token=="SHAMAN" and {r=.5,g=.7,b=1} or {r=.65,g=.8,b=.95}
end}
playerFaction="Alliance"
config.time=1350
local before=#sends
addBlacklist("Pasted Character")
local pasted=S.selectedId
assert(#sends==before+1 and sends[#sends].name==q("Pasted Character") and S.selected.blacklistWhoClass==nil)
assert(blocked==0, "the typed Blacklist add sends its Who inside the Save click, before the form hides")
-- Progress is not an issue, so it stays muted.
assert(S.footer:GetText()=="Checking Who…" and S.footer.textColor[1]==p.colors.muted[1])
-- Rule change: the slot is named for what it does on this row.
assert(S.checkStatus.label:GetText()=="Check class" and S.checkStatus:IsShown() and S.checkStatus:IsEnabled(),
    "a classless Blacklist entry offers Check class in the same slot")
assert(S.detail.name.textColor[1]==1)
S.editButton:Click()
form.formCancel:Click()
assert(#sends==before+1 and filter and S.footer:GetText()=="Checking Who…")
rows={lookupRow("Different Character")}
assert(not chat(firstFrame,"[41:Different Character]: Level 41 Tauren Shaman - Stranglethorn Vale"))
assert(not chat(firstFrame,"1 players total"))
timers[#timers].callback()
assert(not filter and not S.selected.blacklistWhoClass)

config.time=1355
saveBlacklistEdit()
assert(#sends==before+1 and S.footer:GetText()=="Who is cooling down. Try again shortly.")
assert(S.footer.textColor[1]==p.colors.warning[1])
config.time=1370
saveBlacklistEdit()
assert(#sends==before+2 and sends[#sends].name==q("Pasted Character"))
exactBlacklist("Pasted Character","SHAMAN")
flush()
assert(S.selectedId==pasted and S.selected.blacklistWhoClass=="SHAMAN" and S.detail.name.textColor[1]==.5)
assert(S.rows[1].name.textColor[1]==.5 and not S.checkStatus:IsShown())
assert(S.selected.blacklistFaction==nil and S.selected.presenceReport==nil and A.store.get(pasted).lastKnown==nil)
assert(S.footer:GetText()=="Class found through Who." and S.footer.textColor[1]==p.colors.muted[1])
S.rows[1].deleteButton:Click()
assert(S.deleteDialog:IsShown() and S.deleteHeading:GetText():find("|cff80",1,true) and #sends==before+2,
    "Delete uses the displayed temporary Who class without starting another lookup")
S.deleteCancel:Click()
S.facetLinks.classFilter:Click()
local classes=S.filterChoices.classFilter
assert(not S.filterToggle:IsVisible() and classes.ALL:IsVisible() and S.sortButton:GetParent()==S.list)
assert(not S.filters.roleFilter:IsVisible() and not S.filters.statusFilter:IsVisible())
assert(not S.filterChoices.roleFilter.TANK:IsVisible() and not S.filterChoices.statusFilter["Seen online"]:IsVisible())
classes.SHAMAN:Click()
assert(S.filtered[1].id==pasted and S.rows[1].name.textColor[1]==.5)
assert(not S.filterMenu:IsShown() and S.facetLinks.classFilter.label:GetText()=="Class: Shaman")
S.facetLinks.classFilter:Click()
classes.UNASSIGNED:Click()
assert(#S.filtered==0)
S.facetLinks.classFilter:Click(); classes.ALL:Click()

addBlacklist("Pasted Character")
assert(form.formSave.label:GetText()=="Open existing" and #sends==before+2)
form.formSave:Click()
assert(S.selectedId==pasted and #sends==before+2)
config.time=1670
s:fire(S.window,"OnUpdate",1)
-- The Who class is saved on the record, so it outlives the five-minute report (it used to expire here).
assert(S.selectedId==pasted and S.detail.name.textColor[1]==.5 and S.rows[1].name.textColor[1]==.5 and not S.checkStatus:IsShown())
S.rows[1].deleteButton:Click()
assert(S.deleteDialog:IsShown() and S.deleteHeading:GetText():find("|cff80",1,true) and #sends==before+2,
    "Delete keeps the saved Who class after the report expires")
S.deleteCancel:Click()
dropWhoNote(pasted)
assert(S.rows[1].name.textColor[1]==1 and not S.selected.blacklistWhoClass)

saveBlacklistEdit()
assert(#sends==before+3 and filter)
exactBlacklist("Pasted Character",nil)
flush()
assert(not S.selected.blacklistWhoClass and S.footer:GetText()=="Who result has no class.")
assert(S.footer.textColor[1]==p.colors.muted[1])

config.time=1690
saveBlacklistEdit()
assert(#sends==before+4 and filter)
exactBlacklist("Pasted Character","SHAMAN")
e.C_FriendList.SendWho("Native Search",2)
flush()
assert(#sends==before+5 and not filter and not S.selected.blacklistWhoClass)
assert(S.footer:GetText()=="Who check yielded to another search.")
assert(S.footer.textColor[1]==p.colors.warning[1])

config.time=1710
saveBlacklistEdit()
local getServerTime=e.GetServerTime
exactBlacklist("Pasted Character","SHAMAN")
e.GetServerTime=function()
    e.GetServerTime=getServerTime
    e.C_FriendList.SendWho("Native During Settle",2)
    return getServerTime()
end
flush()
assert(not filter and not S.selected.blacklistWhoClass and S.footer:GetText()=="Who check yielded to another search.")

for _,event in ipairs({"PLAYER_REGEN_DISABLED","PLAYER_LEAVING_WORLD"}) do
    config.time=config.time+20
    saveBlacklistEdit()
    local timer, oldFilter = timers[#timers], filter
    assert(oldFilter)
    exactBlacklist("Pasted Character","SHAMAN")
    s:event(event)
    assert(not filter and timer.cancelled)
    flush(); timer.callback()
    assert(not S.selected.blacklistWhoClass and A.store.get(pasted).lastKnown==nil)
end
config.time=1770
before=#sends
saveBlacklistEdit()
assert(#sends==before and not filter and S.footer:GetText()=="Who is unavailable outside the world.",
    "world exit blocks a new Blacklist request until entry")
s:event("PLAYER_ENTERING_WORLD",false,false)
saveBlacklistEdit()
assert(#sends==before+1 and filter, "Who retains world-entry events after default relog refresh starts at login")
exactBlacklist("Pasted Character","SHAMAN")
saveBlacklistEdit("Edited during Who")
assert(S.footer:GetText()=="Who is cooling down. Try again shortly.")
flush()
assert(#sends==before+1 and not S.selected.blacklistWhoClass and A.store.get(pasted).note=="Edited during Who"
    and S.footer:GetText()=="Who is cooling down. Try again shortly.")

config.time=1790
saveBlacklistEdit()
assert(#sends==before+2 and filter)
exactBlacklist("Pasted Character","SHAMAN")
target={fullName="Pasted Character",guid="verified-guid",faction="Alliance"}
local store=A.store
local evidence=A.captureBlacklistMetadata("target",store,3,target.fullName,target.guid,"Target")
assert(A.saveBlacklistObservations(store,3,{{id=pasted,evidence=evidence}},function() return A.store==store end))
flush(); S.RefreshBlacklistMetadata()
assert(S.selected.blacklistSavedClass=="PRIEST" and not S.selected.blacklistWhoClass and not S.checkStatus:IsShown())
S.facetLinks.classFilter:Click(); classes.PRIEST:Click()
assert(S.filtered[1].id==pasted and S.rows[1].name.textColor[1]==1)
S.nav.friend:Click()
assert(not S.filterMenu:IsShown() and S.filterToggle.label:GetText()=="Filters")
S.nav.blacklist:Click()
assert(S.classFilter=="PRIEST" and S.filtered[1].id==pasted and S.filterToggle.label:GetText()=="Filters (1)")
S.facetLinks.classFilter:Click(); classes.ALL:Click()
config.time=1810
target=nil
saveBlacklistEdit("Persistent class")
assert(#sends==before+2 and not filter and S.selected.blacklistSavedClass=="PRIEST")

target={fullName="Other Faction",guid="other-faction",faction="Horde"}
e.UnitClass=function() return nil end
addBlacklist("Other Faction")
assert(#sends==before+2 and S.selected.blacklistFaction=="Horde" and not S.selected.blacklistWhoClass)
assert(S.footer:GetText()=="Who unavailable for the other faction.")
target=nil
saveBlacklistEdit()
assert(#sends==before+2 and not filter)

config.time=1830
e.UnitClass=function() return "Priest","PRIEST" end
-- Typed name, then the target appears: the post-save lookup finds the class locally.
S.SetSection("blacklist"); S.addButton:Click()
form.formName:SetText("Seen Locally"); form.reasonOptions.other:Click()
target={fullName="Seen Locally",guid="seen-locally",faction="Alliance"}
form.formSave:Click()
assert(#sends==before+2 and S.selected.blacklistSavedClass=="PRIEST" and not S.checkStatus:IsShown())
assert(S.footer:GetText()=="Class found locally." and S.footer.textColor[1]==p.colors.muted[1])
target=nil
-- A real double request cannot reach the footer (edits forget the record), so stub the seam.
local requestBlacklist=A.whoLookup.requestBlacklist
A.whoLookup.requestBlacklist=function() return "Who check already running." end
addBlacklist("Running Twin")
A.whoLookup.requestBlacklist=requestBlacklist
assert(S.footer:GetText()=="Who check already running." and S.footer.textColor[1]==p.colors.muted[1])

local function refusedBeforeSend(owner, key, replacement, message)
    local original, sent = owner[key], #sends
    owner[key]=replacement
    saveBlacklistEdit()
    owner[key]=original
    assert(#sends==sent and not filter and S.footer:GetText()==message, S.footer:GetText())
    assert(S.footer.textColor[1]==p.colors.warning[1] and not S.selected.blacklistWhoClass)
end
config.time=1850
for _, record in ipairs(A.records) do
    if record.fullName=="Other Faction" then S.Select(record); break end
end
assert(S.selected.fullName=="Other Faction")
playerFaction="Horde"
refusedBeforeSend(e, "InCombatLockdown", function() return true end, "Who is unavailable during combat.")
refusedBeforeSend(e, "InCombatLockdown", function() return s.secret end, "Who could not verify combat state.")
local getCurrentRegion=e.GetCurrentRegion
e.GetCurrentRegion=function() return 1 end
assert(A.whoLookup.requestBlacklist(S.selected,function() end)=="Who could not verify your current region.")
e.GetCurrentRegion=getCurrentRegion
refusedBeforeSend(A, "tryBlacklistMetadata", function() end, "The Blacklist entry or local match changed. Try again.")
refusedBeforeSend(e, "GetTime", function() return s.secret end, "Who could not read the session clock.")
refusedBeforeSend(e.C_GameRules, "IsGameRuleActive", function() return s.secret end, "Who could not verify the game rules.")
refusedBeforeSend(e.C_GameRules, "IsGameRuleActive", function() return true end, "Who is disabled in this game mode.")
refusedBeforeSend(e.C_FriendList, "GetWhoInfo", nil, "Who search is unavailable in this client.")
refusedBeforeSend(e.ChatFrameUtil, "AddMessageEventFilter", nil, "Who chat filtering is unavailable.")
refusedBeforeSend(e, "WHO_NUM_RESULTS", "Unformatted total", "Who could not read your client's result format.")
local timerCount=#timers
refusedBeforeSend(e.ChatFrameUtil, "AddMessageEventFilter", function(_, callback)
    filter=callback
    error("simulated filter error after registration")
end, "Who could not register its chat filter.")
assert(#timers==timerCount, "failure to register chat must not start a Who timer")
refusedBeforeSend(e.C_Timer, "NewTimer", function() return s.secret end, "Who could not start its timer.")
refusedBeforeSend(e.C_FriendList, "SendWho", function() error("simulated native rejection") end, "The client refused the Who search.")
config.time=1870
refusedBeforeSend(e.C_FriendList, "SendWho", function() end, "Who could not confirm the search started.")

config.time=1890
local beforeMove=#sends
S.SetSection("friend")
for _, record in ipairs(A.records) do
    if record.fullName=="New Friend" then S.Select(record); break end
end
assert(S.selected.fullName=="New Friend" and S.checkStatus:IsShown() and S.checkStatus:IsEnabled())
S.moveButton:Click()
form.reasonOptions.other:Click()
form.formSave:Click()
assert(S.section=="friend" and not (S.selected and S.selected.fullName=="New Friend"), "a move keeps the Friends list")
S.nav.blacklist:Click()
for _, record in ipairs(S.filtered) do if record.fullName=="New Friend" then S.Select(record) end end
assert(S.section=="blacklist" and S.selected.fullName=="New Friend" and S.checkStatus:IsShown(), "the moved classless entry offers Check class")
assert(#sends==beforeMove+1 and sends[#sends].name==q("New Friend") and filter and blocked==0,
    "moving a Friend that has no class looks it up inside the Save click")
rows={}
assert(chat(firstFrame,"0 players total")); flush()
beforeMove=#sends -- that Who found nothing: the entry is still classless

config.time=1910
saveBlacklistEdit()
assert(#sends==beforeMove+1 and filter)
exactBlacklist("New Friend","SHAMAN")
flush()
assert(S.selected.blacklistWhoClass=="SHAMAN" and not S.selected.blacklistSavedClass)
config.time=1930
saveBlacklistEdit("Who class already known")
assert(#sends==beforeMove+1 and not filter and S.selected.note=="Who class already known",
    "editing a row that already showed a Who class does not start another search")

config.time=1950
dropWhoNote(S.selectedId)
saveBlacklistEdit()
assert(#sends==beforeMove+2 and filter and not S.selected.blacklistWhoClass)
S.editButton:Click()
assert(S.editor.IsShown())
exactBlacklist("New Friend","SHAMAN")
flush()
assert(S.editor.IsShown() and S.selected.blacklistWhoClass=="SHAMAN" and form.formName.textColor[1]==.5,
    "an exact Who result received after opening Edit updates the name color")
config.time=1970
form.formNote:SetText("Who completed while editing")
form.formSave:Click()
assert(#sends==beforeMove+2 and not filter and S.selected.note=="Who completed while editing",
    "a Who result received during editing avoids another search after the cooldown")

S.nav.settings:Click()
S.settingsTabs.friends:Click()
local toggle=S.automaticTarget
local function toggleColor(color)
    for i,component in ipairs(color) do assert(toggle.children[2].color[i]==component) end
end
assert(not toggle.scripts.OnMouseDown and not toggle.scripts.OnMouseUp)
local initial=p.manual.automaticTargetEnabled()
s:fire(toggle,"OnEnter"); toggleColor(p.colors.hover)
for _,checked in ipairs({not initial,initial}) do
    toggle:Click()
    assert(toggle:GetChecked()==checked and p.manual.automaticTargetEnabled()==checked)
    assert(toggle.selected==checked)
    toggleColor(p.colors.hover)
end
s:fire(toggle,"OnLeave"); toggleColor(p.colors.raised)
s:fire(toggle,"OnEnter"); toggleColor(p.colors.hover)
toggle:Hide(); toggleColor(p.colors.raised)
toggle:Show(); toggleColor(p.colors.raised)
toggle:Disable()
s:fire(toggle,"OnEnter"); toggleColor(p.colors.raised)
toggle:Click(); assert(toggle:GetChecked()==initial)
toggle:Enable()
S.SetSection("friend")
S.searchBox:SetText("Ornek Val")
S.rows[1]:Click()
assert(S.selected.fullName=="Ornek Val")
config.time=config.time+20
local refresh=A.refresh
local cancelled,previousSends=false,#sends
A.refresh=function(...)
    if not cancelled and A.whoLookup.running(S.selectedId) then
        cancelled=true
        A.whoLookup.cancel(true)
    end
    return refresh(...)
end
S.checkStatus:Click()
A.refresh=refresh
assert(cancelled and #sends==previousSends+1 and not filter and timers[#timers].cancelled)
assert(S.detail.attempt:GetText()=="Not checked")
attemptColor(p.colors.text) -- a check that found nothing is not amber

-- A fresh sighting of a connected player skips Who and says so; a disconnected one still runs it.
do
    local connected=true
    e.UnitIsConnected=function() return connected end
    local function sight()
        target={fullName="Ornek Val",guid="different-source"}
        config.time=config.time+20
        local count=#sends
        S.checkStatus:Click()
        target=nil
        assert(#sends==count and not filter)
        config.time=config.time+20
        S.checkStatus:Click()
        return count
    end
    local count=sight()
    assert(S.selected.seenConnected==true and #sends==count and not filter
        and S.detail.attempt:GetText()=="Seen nearby in the last 5 minutes.",
        "a fresh connected sighting skips Who and says so")
    assert(S.detail.attempt:GetText()==p.L("Seen nearby in the last 5 minutes."))
    attemptColor(p.colors.text)
    -- The seen check runs before the Who-tab gate.
    e.LFGWhoListFrame={IsForbidden=function() return false end, IsVisible=function() return true end}
    S.checkStatus:Click()
    assert(#sends==count and not filter and S.detail.attempt:GetText()==p.L("Seen nearby in the last 5 minutes."),
        "a fresh connected sighting beats the open Who tab message")
    e.LFGWhoListFrame=nil
    connected=false
    -- The Seen-nearby result must not start the Who cooldown: a disconnected sighting right after still sends.
    count=#sends
    target={fullName="Ornek Val",guid="different-source"}
    S.checkStatus:Click(); target=nil
    assert(#sends==count and S.selected.seenConnected==false)
    S.checkStatus:Click()
    assert(#sends==count+1 and filter and S.detail.attempt:GetText()~=p.L(A.whoLookup.cooldownMessage),"Seen nearby leaves the Who cooldown untouched")
    timers[#timers].callback()
    count=sight()
    assert(S.selected.seenConnected==false and #sends==count+1 and filter,
        "a disconnected sighting falls through to Who")
    timers[#timers].callback()
    e.UnitIsConnected=function() return true end
end

do -- A broad search routes many results to WHO_LIST_UPDATE, which the Group Finder Who tab answers with
   -- ShowUIPanel(LFGParentFrame). Neither adding the Friend nor the personal refresh may open it.
    local panel={events={WHO_LIST_UPDATE=true}, opened=0}
    function panel:IsForbidden() return false end
    function panel:IsVisible() return false end
    function panel:IsEventRegistered(event) return self.events[event]==true end
    function panel:RegisterEvent(event) self.events[event]=true end
    function panel:UnregisterEvent(event) self.events[event]=nil end
    e.LFGWhoListFrame=panel
    local function clientAnswersInUI()
        rows={}
        if panel.events.WHO_LIST_UPDATE then panel.opened=panel.opened+1 end
    end
    config.time=config.time+100
    local count=#sends
    S.addButton:Click(); form.formName:SetText("Fictif Inconnu"); form.formSave:Click()
    assert(#sends==count+1 and sends[#sends].name==q("Fictif Inconnu") and filter)
    assert(not panel.events.WHO_LIST_UPDATE, "the Who tab does not hear the lookup's own result")
    clientAnswersInUI()
    timers[#timers].callback()
    assert(panel.opened==0 and panel.events.WHO_LIST_UPDATE and not filter,
        "adding a made-up Friend opens no Group Finder and gives the Who tab its event back")
    config.time=config.time+20
    S.checkStatus:Click()
    assert(#sends==count+2 and sends[#sends].name==q("Fictif Inconnu") and not panel.events.WHO_LIST_UPDATE)
    clientAnswersInUI()
    timers[#timers].callback()
    assert(panel.opened==0 and panel.events.WHO_LIST_UPDATE and not filter,
        "the personal refresh of a made-up Friend opens no Group Finder after the timeout")
    config.time=config.time+20
    S.checkStatus:Click(); assert(#sends==count+3 and not panel.events.WHO_LIST_UPDATE)
    s:event("PLAYER_LEAVING_WORLD")
    assert(panel.events.WHO_LIST_UPDATE and not filter, "a cancelled lookup gives the Who tab its event back")
    s:event("PLAYER_ENTERING_WORLD")
    e.LFGWhoListFrame=nil
end

do -- The Blacklist lookup mutes the Group Finder Who tab like the Friend one, and only restores what it muted.
    local panel={events={WHO_LIST_UPDATE=true}, registerFails=false}
    function panel:IsForbidden() return false end
    function panel:IsVisible() return false end
    function panel:IsEventRegistered(event) return self.events[event]==true end
    function panel:RegisterEvent(event)
        if self.registerFails then error("register failed") end
        self.events[event]=true
    end
    function panel:UnregisterEvent(event) self.events[event]=nil end
    e.LFGWhoListFrame=panel
    local function startBlacklistLookup(name)
        config.time=config.time+100
        local count=#sends
        local entry=assert(A.save(nil,"blacklist",name,"",nil,{"other"}))
        assert(A.whoLookup.requestBlacklist(entry,function() end)=="Checking Who…")
        assert(#sends==count+1 and filter, "the Blacklist lookup sends a Who: "..tostring(S.footer:GetText()))
        assert(sends[#sends].name==q(name) and sends[#sends].origin==2, "the Blacklist class check sends the exact query")
    end
    startBlacklistLookup("Probe Alpha")
    assert(not panel.events.WHO_LIST_UPDATE, "the Who tab does not hear the Blacklist lookup's result")
    timers[#timers].callback()
    assert(panel.events.WHO_LIST_UPDATE and not filter, "the Who tab gets its event back after the Blacklist lookup")

    panel.events.WHO_LIST_UPDATE=nil
    startBlacklistLookup("Probe Beta")
    timers[#timers].callback()
    assert(not panel.events.WHO_LIST_UPDATE and not filter, "an event the Who tab had already dropped is not re-registered")
    panel.events.WHO_LIST_UPDATE=true

    startBlacklistLookup("Probe Gamma")
    panel.registerFails=true
    timers[#timers].callback()
    assert(not panel.events.WHO_LIST_UPDATE and not filter, "a failed restore leaves the event off")
    panel.registerFails=false
    startBlacklistLookup("Probe Delta")
    timers[#timers].callback()
    assert(panel.events.WHO_LIST_UPDATE and not filter, "the next lookup restores the event the failed restore left off")
    e.LFGWhoListFrame=nil
end

do -- A failing metadata repaint when a Blacklist Who ends is reported once; the lookup still notifies and ends.
    local default=s.errorHandler
    local reports,failure={},{}
    local refresh,repaints,notes=S.RefreshBlacklistMetadata,0,{}
    local function lookup(name)
        config.time=config.time+100
        local entry=assert(A.save(nil,"blacklist",name,"",nil,{"other"}))
        local count=#sends
        s.errorHandler=function(err) reports[#reports+1]=err end
        assert(A.whoLookup.requestBlacklist(entry,function(_,message) notes[#notes+1]=message end)=="Checking Who…")
        assert(#sends==count+1 and filter, "fixture: the lookup sends a Who")
    end
    lookup("Probe Echo")
    reports={}
    S.RefreshBlacklistMetadata=function() repaints=repaints+1; error(failure) end
    local ok=pcall(timers[#timers].callback)
    assert(ok and not filter, "a failing metadata repaint does not reach the Who end")
    assert(repaints==1 and #reports==1 and reports[1]==failure, "a failing metadata repaint is reported once, with its own error")
    assert(#notes==1, "a failing metadata repaint leaves the lookup's notify run")
    S.RefreshBlacklistMetadata=refresh
    lookup("Probe Foxtrot")
    reports={}
    assert(pcall(timers[#timers].callback) and not filter and #notes==2 and #reports==0 and repaints==1,
        "the next Blacklist Who ends and notifies without a new report")
    s.errorHandler=default
end

-- A lowercase-typed name classifies against the client's capitalized Who row.
rows = { lookupRow("Veyra Ashfall") }
local cased = A.whoResult.classify(e.C_FriendList, "veyra ashfall", "[41:Veyra Ashfall]: Level 41 Tauren Shaman - Stranglethorn Vale")
assert(cased == "row", "the Who row line classifies across case")
assert(A.whoResult.classify(e.C_FriendList, "veyra ashfall", "1 players total", "1 players total") == "total", "the Who total classifies across case")
do -- The exact query: tag plus link-separator name; the raw name only when either piece is unusable.
    local function addFriend(name)
        config.time=config.time+100
        S.SetSection("friend"); S.addButton:Click(); form.formName:SetText(name); form.formSave:Click()
        return #sends
    end
    local function ends() timers[#timers].callback() end
    S.searchBox:SetText(""); S.Refresh()
    local n=addFriend("Tag Present")
    assert(sends[n].name=="x-Tag-Present", "tag and converted name are joined"); ends()

    local tag, convert = e.WHO_TAG_EXACT, e.C_NameUtil.ReplaceSurnameSeparatorWithLinkSeparator
    e.WHO_TAG_EXACT=nil
    n=addFriend("Tag Missing")
    assert(sends[n].name=="Tag Missing", "no tag sends the raw name"); ends()
    e.WHO_TAG_EXACT=tag

    e.C_NameUtil.ReplaceSurnameSeparatorWithLinkSeparator=nil
    n=addFriend("Convert Missing")
    assert(sends[n].name=="Convert Missing", "no converter sends the raw name"); ends()
    e.C_NameUtil.ReplaceSurnameSeparatorWithLinkSeparator=function() return 7 end
    n=addFriend("Convert Number")
    assert(sends[n].name=="Convert Number", "a non-string conversion sends the raw name"); ends()
    e.C_NameUtil.ReplaceSurnameSeparatorWithLinkSeparator=function() return "" end
    n=addFriend("Convert Empty")
    assert(sends[n].name=="Convert Empty", "an empty conversion sends the raw name"); ends()
    local hidden, isSecret = "hidden-name", e.issecretvalue
    e.issecretvalue=function(v) return v==hidden or isSecret(v) end
    e.C_NameUtil.ReplaceSurnameSeparatorWithLinkSeparator=function() return hidden end
    n=addFriend("Convert Secret")
    e.issecretvalue=isSecret
    assert(sends[n].name=="Convert Secret", "a hidden conversion sends the raw name"); ends()
    e.C_NameUtil.ReplaceSurnameSeparatorWithLinkSeparator=function() error("converter failed") end
    n=addFriend("Convert Error")
    assert(sends[n].name=="Convert Error", "a throwing conversion sends the raw name"); ends()
    e.C_NameUtil.ReplaceSurnameSeparatorWithLinkSeparator=convert
    e.issecretvalue=function(v) return v==hidden or isSecret(v) end
    e.WHO_TAG_EXACT=hidden
    n=addFriend("Tag Secret")
    e.issecretvalue=isSecret
    e.WHO_TAG_EXACT=tag
    assert(sends[n].name=="Tag Secret", "a hidden tag sends the raw name"); ends()
    e.WHO_TAG_EXACT=""
    n=addFriend("Tag Empty")
    assert(sends[n].name=="Tag Empty", "an empty tag sends the raw name"); ends()
    e.WHO_TAG_EXACT=tag

    -- A namesake no longer clouds the answer: the fake Who answers by the text it was sent.
    n=addFriend("Bea Cole")
    assert(sends[n].name=="x-Bea-Cole")
    local function whoAnswers(query)
        local bea="[41:Bea Cole]: Level 41 Tauren Shaman - Stranglethorn Vale"
        if query=="Bea Cole" then
            rows={lookupRow("Bea Cole"),lookupRow("Obea Colerton")}
            chat(firstFrame,bea)
            chat(firstFrame,"[41:Obea Colerton]: Level 41 Tauren Shaman - Stranglethorn Vale")
            chat(firstFrame,"2 players total")
        else
            rows={lookupRow("Bea Cole")}
            chat(firstFrame,bea); chat(firstFrame,"1 players total")
        end
    end
    whoAnswers(sends[n].name)
    flush()
    local attempt=A.targetCheck.attempts[S.selectedId]
    assert(not filter and attempt.message=="Exact Who result found." and attempt.observed, "a namesake leaves the exact answer clear")
    assert(S.selected.fullName=="Bea Cole" and S.detail.attempt:GetText()=="Found through Who.")

    -- Many results go to the UI, not chat: the Who tab stays closed and the lookup ends at its timeout.
    local panel={events={WHO_LIST_UPDATE=true}, opened=0}
    function panel:IsForbidden() return false end
    function panel:IsVisible() return false end
    function panel:IsEventRegistered(event) return self.events[event]==true end
    function panel:RegisterEvent(event) self.events[event]=true end
    function panel:UnregisterEvent(event) self.events[event]=nil end
    e.LFGWhoListFrame=panel
    n=addFriend("Many Matches")
    rows={lookupRow("A One"),lookupRow("B Two"),lookupRow("C Three"),lookupRow("D Four")}
    if panel.events.WHO_LIST_UPDATE then panel.opened=panel.opened+1 end
    assert(panel.opened==0 and not panel.events.WHO_LIST_UPDATE and filter and A.whoLookup.running(S.selectedId))
    ends()
    assert(panel.opened==0 and panel.events.WHO_LIST_UPDATE and not filter and A.targetCheck.attempts[S.selectedId].message=="No fresh exact Who result.",
        "UI-routed results end at the timeout and the Who tab hears events again")
    e.LFGWhoListFrame=nil
end

-- A saved Blacklist name Who cannot carry is not offered a check, so no Who is sent and no wrong advice shows.
do
    local function entry(name)
        return {membership="blacklist", identityState="resolved", fullName=name}
    end
    local checks = A.whoLookup.canCheckBlacklist
    assert(checks(entry("Fine Name")) and checks(entry("Zoë D'Arcy")), "supported names stay checkable")
    assert(checks(entry(("A"):rep(156) .. " Bar")), "the 160-byte limit itself is allowed")
    assert(not checks(entry(("A"):rep(157) .. " Bar")), "one byte over the limit is refused")
    assert(checks(entry("bryan stone")) and not checks(entry("Fo|o Bar")), "a saved lowercase name is checkable, a legacy bar name is not")
    assert(not checks(entry("Fo|o Bar")) and not checks(entry('Fo"o Bar')) and not checks(entry(("A"):rep(161) .. " Bar")),
        "bars, quotes and over-length names are not checkable")
    local sent = #sends
    assert(A.whoLookup.requestBlacklist(entry("Fo|o Bar")) and #sends == sent, "a refused name sends no Who request")
    -- A Friend saved before the editor refused such names never reaches a Who query either.
    local legacy = assert(A.save(nil, "friend", "Fo|o Bar", "", nil))
    A.targetCheck.check(legacy) -- a save from code runs no check; this gives the Friend its attempt
    local attempt = A.targetCheck.attempts[legacy.id]
    assert(attempt, "the legacy Friend has a current check attempt")
    sent = #sends
    assert(A.whoLookup.request(legacy) == nil and #sends == sent, "a legacy bar name sends no Who request")
end

-- Existing behaviour (the base passes too, not part of the Save-order fix): a blocked Blacklist Who ends with its
-- message and does not strand the lookup for that player.
do
    local function view(name)
        local saved = assert(A.save(nil, "blacklist", name, "", nil, {"other"}))
        for _, item in ipairs(A.records) do if item.id == saved.id then return item end end
    end
    local function run(...) return A.whoLookup.requestBlacklist(...) end
    local twin, notes = view("Blocked Twin"), {}
    local button = e.CreateFrame("Button", nil, e.UIParent)
    button:SetScript("OnClick", function(self)
        self:Hide() -- the clicked frame is hidden first, so its hardware event is gone
        run(twin, function(_, message) notes[#notes+1] = message end)
    end)
    config.time = config.time + 30
    local sent, was = #sends, blocked
    button:Click()
    assert(blocked == was + 1 and #sends == sent and not filter and notes[1] == "Who could not confirm the search started.",
        "a blocked Who ends with its message")
    config.time = config.time + 30
    assert(run(twin, function() end) == "Checking Who…" and #sends == sent + 1, "existing behaviour: a lookup after a blocked one for the same player is accepted")
    timers[#timers].callback()
    assert(not filter)

    -- Hiding a frame that is not the clicked one or its ancestor keeps the event (client probe C).
    local other, plain = e.CreateFrame("Frame", nil, e.UIParent), e.CreateFrame("Button", nil, e.UIParent)
    plain:SetScript("OnClick", function() other:Hide(); run(twin, function() end) end)
    config.time = config.time + 30
    plain:Click()
    assert(blocked == was + 1 and #sends == sent + 2, "hiding an unrelated frame does not end the hardware event")
    timers[#timers].callback()
end

-- Every Blacklist save that looks up a class sends its Who inside the Save click, before the form (the Save
-- button's parent) hides: edit, player-menu add with a typed name, and a save with the guild-share approval.
do
    local function inClick(label, name, act)
        config.time = config.time + 30
        local sent, was = #sends, blocked
        act()
        assert(#sends == sent + 1 and sends[#sends].name == q(name) and blocked == was and filter, label)
        exactBlacklist(name, "SHAMAN"); flush()
        assert(S.selected.fullName == name and S.selected.blacklistWhoClass == "SHAMAN", label .. ": class found")
        assert(not form.form:IsShown(), label .. ": the form closed after the Who")
    end
    S.SetSection("blacklist")
    target = nil
    local entry = assert(A.save(nil, "blacklist", "Edit Target", "", nil, {"other"}))
    for _, item in ipairs(A.records) do if item.id == entry.id then S.Select(item) end end
    inClick("edit", "Edit Target", function()
        S.editButton:Click(); form.formNote:SetText("Edited"); form.formSave:Click()
    end)
    inClick("player menu", "Typed Name", function()
        S.OpenPlayerAdd("blacklist", "Menu Name")
        form.formName:SetText("Typed Name"); form.reasonOptions.other:Click(); form.formSave:Click()
    end)

    local real, shared = p.GuildBlacklist, {}
    p.GuildBlacklist = {
        canShareNote=real.canShareNote,
        context=function() return "guild-a", "ready", "read:guild-a" end,
        list=function() return {} end,
        peerCount=function() end,
        requestSync=function() end,
        share=function(record, scope, approval)
            local saved = A.store.get(record.id) -- the store is what the real share reads its class from
            local known = saved.lastKnown and saved.lastKnown.class
            shared[#shared+1] = {name=record.fullName, scope=scope, approval=approval, class=known and known.value}
            return "shared"
        end,
    }
    local function addShared(name)
        S.SetSection("blacklist"); S.addButton:Click()
        form.formName:SetText(name); form.reasonOptions.other:Click()
        assert(form.guildShare:IsVisible()); form.guildShare:Click()
        return form.formSave
    end
    local save = addShared("Shared Typed")
    inClick("guild share", "Shared Typed", function() save:Click() end)
    assert(#shared == 1 and shared[1].name == "Shared Typed" and shared[1].scope == "guild-a" and shared[1].class == nil,
        "the share goes out after the lookup started; no class is known yet")

    -- A class found locally inside the click is already saved when the share reads it.
    local unitClass, faction = e.UnitClass, playerFaction
    e.UnitClass = function() return "Mage", "MAGE" end
    playerFaction = "Alliance"
    config.time = config.time + 30
    save = addShared("Shared Local")
    target = {fullName="Shared Local", guid="shared-local", faction="Alliance"}
    local sent, was = #sends, blocked
    save:Click()
    assert(#sends == sent and blocked == was and S.footer:GetText() == "Class found locally.")
    assert(#shared == 2 and shared[2].name == "Shared Local" and shared[2].class == "MAGE",
        "the guild row carries the class the lookup found inside the click")
    target, e.UnitClass, playerFaction, p.GuildBlacklist = nil, unitClass, faction, real
end

-- A saved Blacklist row's lookup shows its notices only while that row is still selected on the open Blacklist page
-- and the footer is untouched; an early or missing notice is still shown once the row is selected. A page or window
-- that cannot show the answer does not keep the search text either.
do
    S.SetSection("blacklist")
    local function typed(name, sameTime)
        if not sameTime then config.time = config.time + 30 end
        addBlacklist(name)
        assert(filter and S.footer:GetText() == "Checking Who…", name)
    end
    local function late(name) exactBlacklist(name, "SHAMAN"); flush() end
    local function classOf(name)
        for _, item in ipairs(A.records) do if item.fullName == name then return item.blacklistWhoClass end end
    end
    config.time = config.time + 30
    local defaultText = p.L("Manual checks use target, group, guild and Recent Allies.")
    local other = assert(A.save(nil, "blacklist", "Other Row", "", nil, {"other"}))
    typed("Late One", true) -- saved at the same time as the other row, so only the identity tells them apart
    for _, item in ipairs(A.records) do if item.id == other.id then S.Select(item) end end
    local text = S.footer:GetText()
    late("Late One")
    assert(classOf("Late One") == "SHAMAN" and text == "Checking Who…" and S.footer:GetText() == defaultText,
        "another selected row: the answer is not shown on it and the search text is not kept")

    S.SetSection("blacklist")
    typed("Late Two")
    S.nav.friend:Click(); text = S.footer:GetText()
    late("Late Two")
    assert(classOf("Late Two") == "SHAMAN" and text == "Checking Who…" and S.footer:GetText() == defaultText,
        "another page cannot show the answer: the footer is not left on the search")
    S.nav.blacklist:Click()

    typed("Late Three")
    S.window:Hide(); text = S.footer:GetText()
    late("Late Three")
    assert(classOf("Late Three") == "SHAMAN" and text == "Checking Who…" and S.footer:GetText() == defaultText,
        "a closed window cannot show the answer: the footer is not left on the search")
    S.window:Show()

    S.SetSection("blacklist")
    typed("Late Four")
    S.ResetFooter(); text = S.footer:GetText()
    late("Late Four")
    assert(classOf("Late Four") == "SHAMAN" and S.footer:GetText() == text and text ~= "Class found through Who.",
        "a footer changed since the notice keeps its text")

    -- The row is gone before the Who call returns: the lookup ends with the identity message, like a Guild drop.
    S.SetSection("blacklist")
    config.time = config.time + 30
    duringSend = function()
        for _, item in ipairs(A.records) do
            if item.fullName == "Gone Midway" then A.whoLookup.forget(item.id) end
        end
        A.whoLookup.cancel()
    end
    local sent = #sends
    addBlacklist("Gone Midway")
    duringSend = nil
    A.whoLookup.enterWorld()
    assert(#sends == sent + 1 and S.footer:GetText() == "The Blacklist entry or local match changed. Try again.", S.footer:GetText())

    -- An entry Who cannot query is saved without a lookup or a notice (stub the seam: the form refuses such names).
    config.time = config.time + 30
    sent = #sends
    local canCheck = A.whoLookup.canReadBlacklist
    A.whoLookup.canReadBlacklist = function() return false end
    addBlacklist("Unchecked Name")
    A.whoLookup.canReadBlacklist = canCheck
    text = S.footer:GetText()
    S.ResetFooter()
    assert(#sends == sent and S.selected.fullName == "Unchecked Name" and S.footer:GetText() == text,
        "an unchecked entry shows no lookup notice: " .. text)
end

-- Harness click model: hiding the clicked frame or an ancestor ends the hardware event; hiding a hidden frame does not.
do
    local parent = e.CreateFrame("Frame", nil, e.UIParent)
    local child = e.CreateFrame("Button", nil, parent)
    local function lost(act)
        child:SetScript("OnClick", act)
        local seen
        child:SetScript("OnClick", function() act(); seen = s.click.lost end)
        child:Click()
        return seen
    end
    assert(lost(function() child:Hide() end) and not child:IsShown(), "hiding the clicked frame ends the event")
    child:Show()
    assert(lost(function() parent:Hide() end) and not parent:IsShown(), "hiding an ancestor ends the event")
    assert(not lost(function() parent:Hide() end), "hiding an already hidden ancestor changes nothing")
    parent:Show()
    assert(not lost(function() end), "a click that hides nothing keeps the event")
end

assert(s.forbiddenCalls == 0)
print("RESULT Friends and Blacklist Who fallback, exact pairing, cancellation, expiry, faction checks and toggle feedback passed in simulation")
