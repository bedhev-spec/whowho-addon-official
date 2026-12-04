-- Loads last: restores saved settings, wires client events and the logout flush.
local addonName = ...
local P = WhowhoPreview
local D = P.LayoutMetrics
local loader
local inviteEvents = {}
local nameplateDispatch = {}
local whoEnteringWorld
local function register(event)
    local ok, registered=pcall(loader.RegisterEvent,loader,event)
    if not ok then return false end
    local checked, secret=pcall(issecretvalue,registered)
    return checked and secret==false and registered==true
end
local function unregister(event)
    pcall(loader.UnregisterEvent,loader,event)
end
-- Services emit these signals. Targets are looked up at call time: specs and the client replace these fields after load.
-- The sightings hooks exist only after their install, so they are guarded.
P.Signals.on("bookChanged",function()
    local hook=P.BlacklistBanner.sightingsBookChanged
    if hook then hook() end
end)
P.Signals.on("nameplateSettingChanged",function(enabled)
    local hook=P.BlacklistBanner.sightingsNameplatesChanged
    if hook then hook(enabled) end
end)
P.Signals.on("friendsChanged",function()
    local S=P.Shell
    if S then S.RefreshFriends() end
end)
P.Signals.on("blacklistMetadataChanged",function()
    local S=P.Shell
    if S then S.RefreshBlacklistMetadata() end
end)
P.Signals.on("blacklistLastSeenChanged",function() P.Shell.RefreshBlacklistLastSeen() end)
-- WhoSettled exists only once the detail pane is built; a missing or failing one is ignored.
P.Signals.on("whoSettled",function(id,attempt) pcall(P.Shell.WhoSettled,{id=id},attempt) end)
-- Shell first, then the sightings scan: an error in the first skips the second.
P.Signals.on("guildChanged",function()
    local refresh=P.Shell.RefreshGuildBlacklist
    if refresh then refresh() end
end)
P.Signals.on("guildChanged",function()
    local hook=P.BlacklistBanner.sightingsGuildChanged
    if hook then hook() end
end)
P.Signals.on("guildPeersChanged",function(token)
    local refresh=P.Shell.RefreshGuildPeers
    if refresh then refresh(token) end
end)
-- Emitters wrap this in pcall: a save must not fail because the reminder does.
P.Signals.on("userDataChanged",function() P.SaveReminder.mark() end)
P.AutomaticChecks.install({register=register,unregister=unregister,held=function(event) return inviteEvents[event] end})
P.RelogCycle.install({register=register,unregister=unregister,whoEnteringWorld=function() return whoEnteringWorld end})
local function finite(value)
    return type(value)=="number" and value==value and value~=math.huge and value~=-math.huge
end
function P.ScaleLimits()
    local maximum=1.5
    local width,height=UIParent:GetWidth(),UIParent:GetHeight()
    if finite(width) and finite(height) and width>0 and height>0 then
        maximum=math.max(0.1,math.min(maximum,(width-D.viewportMargin)/D.minimumWidth,(height-D.viewportMargin)/D.windowHeight))
    end
    return math.min(0.5,maximum),maximum
end
local function clampScale(value)
    local low,high=P.ScaleLimits()
    return math.max(low,math.min(high,finite(value) and value or 1))
end
function P.SetScale(value)
    value=clampScale(value)
    local changed=P.db.scale~=value
    if changed then P.db.scale=value end
    local S=P.Shell
    if S.window then
        if changed then S.window:SetScale(value) end
        if changed or S.layoutViewportWidth~=UIParent:GetWidth() or S.layoutViewportHeight~=UIParent:GetHeight() then S.Layout() end
        S.settings:SyncScale(value)
    end
end
function P.SetInterfaceColor(value)
    P.db.interfaceColor=P.ApplyInterfaceColor(value)
end
function P.Init()
    if P.initialized then return end
    if not P.addonLoaded then return end
    if type(WhowhoPreviewDB) ~= "table" then WhowhoPreviewDB={} end
    local old=WhowhoPreviewDB
    -- An older save, with settings or address book data, gets the new-look notice once.
    local existing=next(old)~=nil or type(WhowhoAddressBookDB)=="table" and next(WhowhoAddressBookDB)~=nil
    -- Older WhoWho data before the achievement save exists: the player is a veteran (recorded once).
    local function used(saved) return type(saved)=="table" and next(saved)~=nil end
    local veteran=used(old) or used(WhowhoAddressBookDB) or used(WhowhoGuildBlacklistDB) or used(WhowhoEncounterDB)
    local scale=clampScale(old.scale)
    WhowhoPreviewDB=P.SavedSettings.restore(old,scale,P.version)
    local automaticTarget=P.db.automaticTarget~=false
    local automaticMouseover=P.db.automaticMouseover~=false
    local automaticNameplates=P.db.automaticNameplates~=false
    local relogRefresh=P.db.relogRefresh~=false
    P.SetInterfaceColor(old.interfaceColor)
    P.InitLanguage()
    P.BlacklistBanner.setOpacity(old.bannerOpacity)
    P.db.bannerPosition=P.BlacklistBanner.savedPosition(old.bannerPosition)
    UIParent:HookScript("OnSizeChanged",P.BlacklistBanner.resize)
    do
        P.manual.alertSound.setVolume(old.alertSoundVolume==nil and 100 or old.alertSoundVolume)
        P.manual.alertSound.setEnabled(old.alertSoundEnabled==nil or old.alertSoundEnabled==true)
        -- Missing achievement keys start from the alert sound setup, then stay independent.
        local alertSound=P.manual.alertSound
        P.manual.achievementSound.setVolume(old.achievementSoundVolume==nil and alertSound.volume() or old.achievementSoundVolume)
        P.manual.achievementSound.setEnabled(old.achievementSoundEnabled==nil and alertSound.enabled() or old.achievementSoundEnabled==true)
        P.manual.batchRefresh.restore(old.refreshReadyAt)
        P.manual.init()
        P.manual.encounterLedger.init(WhowhoEncounterDB)
    end
    P.initialized=true
    do
        P.BlacklistBanner.installSightings()
        P.manual.playerEvidence.install()
        P.manual.playerMenu.install()
        P.manual.playerTooltip.install()
        P.manual.chatMute.install()
        P.GuildBlacklist.install()
        if P.manual.store then
            register("PLAYER_LOGOUT")
            local canMonitor=register("PLAYER_LEAVING_WORLD") and register("PLAYER_REGEN_DISABLED")
            local enteringWorld=canMonitor and register("PLAYER_ENTERING_WORLD")
            if canMonitor and P.manual.whoLookup.install(enteringWorld) then
                whoEnteringWorld=enteringWorld
            else
                unregister("PLAYER_LEAVING_WORLD")
                unregister("PLAYER_REGEN_DISABLED")
                unregister("PLAYER_ENTERING_WORLD")
            end
        end
        if P.manual.invite.install(P.Shell.RefreshFriends) then
            for _, event in ipairs({"PLAYER_TARGET_CHANGED","UPDATE_MOUSEOVER_UNIT"}) do
                inviteEvents[event]=register(event)
            end
        end
    end
    if automaticTarget then P.manual.setAutomaticTarget(true) end
    if automaticMouseover then P.manual.setAutomaticMouseover(true) end
    if automaticNameplates then P.manual.setAutomaticNameplates(true) end
    P.RelogCycle.start(relogRefresh)
    P.Launcher.Create()
    -- Last, in one pcall: nothing in the achievement sweep can break boot.
    local sweepOk,sweepErr=pcall(function()
        local A=P.manual
        local region=A.region
        local read=A.nativeRead.read
        WhowhoAchievementDB=P.Achievements.init{saved=WhowhoAchievementDB,veteran=veteran,region=region,regionNow=A.currentRegion,
            now=function() return read(GetServerTime) end}
        local facts={{kind="load",region=region}}
        local color=P.db.interfaceColor
        if color~=P.defaultInterfaceColor then facts[#facts+1]={kind="palette",region=region} end
        if A.store then facts[#facts+1]={kind="roster",region=region,store=A.store} end
        local ledger=A.encounterLedger
        if ledger and ledger.available() then
            ledger.eachStored(region,function(fact) facts[#facts+1]=fact end)
        end
        P.Achievements.reportAll(facts)
    end)
    if not sweepOk then pcall(function() P.Achievements.fail("sweep",sweepErr) end) end
    -- Apart from the sweep: a failing sweep step must not disable The Fellowship.
    pcall(P.manual.friendGroup.install)
    pcall(P.NewLookNotice.start,existing)
    -- Apart: a failing install must not skip listen, nor the reverse.
    pcall(function() P.AchievementBanner.install() end)
    pcall(function() P.SaveReminder.install() end)
    local listenOk,listenErr=pcall(function() P.AchievementBanner.listen(P.Achievements.listen) end)
    if not listenOk then pcall(function() P.Achievements.fail("listen",listenErr) end) end
end
function P.Toggle()
    -- A user-invoked slash command can expose the read-only error even when
    -- the secret checker is absent and the event's addon name cannot be read.
    if not P.addonLoaded and type(issecretvalue)~="function" then P.addonLoaded=true end
    P.Init(); if P.initialized then P.Shell.Toggle() end
end
SLASH_WHOWHOPREVIEW1="/wwpreview"
SlashCmdList.WHOWHOPREVIEW=function() P.Toggle() end
loader=CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent",function(self,event,addon,extra)
    if event=="PLAYER_LOGOUT" then
        pcall(P.manual.flushOnline)
        return
    end
    if event=="PLAYER_LEAVING_WORLD" or event=="PLAYER_REGEN_DISABLED" then
        P.manual.whoLookup.cancel(event=="PLAYER_REGEN_DISABLED")
        return
    end
    if event=="PLAYER_TARGET_CHANGED" then
        if inviteEvents[event] then P.manual.invite.invalidate() end
        if P.manual.targetCheck.onTargetChanged() or inviteEvents[event] then P.Shell.RefreshFriends() end
        return
    end
    if event=="UPDATE_MOUSEOVER_UNIT" then
        if inviteEvents[event] then P.manual.invite.invalidate(); P.Shell.RefreshFriends() end
        P.manual.targetCheck.onMouseoverChanged(P.Shell.RefreshFriends)
        return
    end
    if event=="NAME_PLATE_UNIT_ADDED" or event=="NAME_PLATE_UNIT_REMOVED" then
        local A,B=P.manual,P.BlacklistBanner
        local active,generation=A.automaticNameplatesEnabled()
        if not active then return end
        local token=A.unitReader.nameplateToken(addon) and addon
        if not token then nameplateDispatch={} end
        local owner={}
        nameplateDispatch[token]=owner
        -- A nested removal or reuse retires this event before the second observer reads it.
        local changed=A.nameplateCheck.onEvent(event,addon)
        local enabled,currentGeneration=A.automaticNameplatesEnabled()
        if enabled and generation==currentGeneration and nameplateDispatch[token]==owner and B.sightingsNameplateEvent then
            B.sightingsNameplateEvent(event,addon)
        end
        if nameplateDispatch[token]==owner then nameplateDispatch[token]=nil end
        if changed then P.Shell.RefreshFriends() end
        return
    end
    if event=="PLAYER_ENTERING_WORLD" or event=="PLAYER_REGEN_ENABLED" or P.RelogCycle.handles(event) then
        if event=="PLAYER_ENTERING_WORLD" then P.manual.whoLookup.enterWorld() end
        P.RelogCycle.onEvent(event,addon,extra)
        return
    end
    addon=P.manual.text(addon)
    if addon==addonName then P.addonLoaded=true; P.Init(); self:UnregisterEvent("ADDON_LOADED") end
end)
