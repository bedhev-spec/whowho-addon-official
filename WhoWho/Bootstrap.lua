-- Loads last: restores saved settings, wires client events and the logout flush.
local addonName = ...
local P = WhowhoPreview
local loader
local inviteEvents = {}
local nameplateDispatch = {}
local whoEnteringWorld
-- Hot events: a throw repeats per event, so each branch backs off on its own. The loader itself is never guarded.
-- A throw reaches the guard only if the inner code rethrows (Roster refresh). Target, hover and nameplate checks report through
-- Signals.reporter so the work keeps running; the check, invite and batch buttons report once through Signals.report.
-- A skipped target or mouseover event still invalidates a pending invite, which reads that revision.
local function invalidateInvite(event)
    if inviteEvents[event] then P.manual.invite.invalidate() end
end
local onTarget=P.Signals.guard(function(event)
    invalidateInvite(event)
    if P.manual.targetCheck.onTargetChanged() or inviteEvents[event] then P.Shell.RefreshFriends() end
end,invalidateInvite)
local onMouseover=P.Signals.guard(function(event)
    if inviteEvents[event] then P.manual.invite.invalidate(); P.Shell.RefreshFriends() end
    P.manual.targetCheck.onMouseoverChanged(P.Shell.RefreshFriends)
end,invalidateInvite)
-- Plate events skipped during a wait leave plates unseen or stale: the next run reads every plate again first.
local platesMissed=false
local function resyncPlates()
    local B=P.BlacklistBanner
    if B.sightingsPlatesResync then B.sightingsPlatesResync() end
    if P.manual.nameplateCheck.seed() then P.Shell.RefreshFriends() end
    platesMissed=false
end
-- A skipped event retires the same dispatch a run would.
local function skipNameplate(_,unit)
    platesMissed=true
    if P.manual.unitReader.nameplateToken(unit) then nameplateDispatch[unit]=nil else nameplateDispatch={} end
end
local onNameplate=P.Signals.guardEach(function(event,unit)
    local A,B=P.manual,P.BlacklistBanner
    local active,generation=A.automaticNameplatesEnabled()
    if not active then return end
    if platesMissed then resyncPlates() end
    local token=A.unitReader.nameplateToken(unit) and unit
    if not token then nameplateDispatch={} end
    local owner={}
    nameplateDispatch[token]=owner
    -- A nested removal or reuse retires this event before the second observer reads it.
    local changed=A.nameplateCheck.onEvent(event,unit)
    local enabled,currentGeneration=A.automaticNameplatesEnabled()
    if enabled and generation==currentGeneration and nameplateDispatch[token]==owner and B.sightingsNameplateEvent then
        B.sightingsNameplateEvent(event,unit)
    end
    if nameplateDispatch[token]==owner then nameplateDispatch[token]=nil end
    if changed then P.Shell.RefreshFriends() end
end,skipNameplate)
local function register(event)
    local ok, registered=pcall(loader.RegisterEvent,loader,event)
    if not ok then return false end
    local checked, secret=pcall(issecretvalue,registered)
    return checked and secret==false and registered==true
end
local function unregister(event)
    pcall(loader.UnregisterEvent,loader,event)
end
-- Boot step after the commit point: a failure is reported and the next step still runs. Callers pass a closure, so a module that failed to load fails inside the pcall.
local function step(fn)
    local ok,err=pcall(fn)
    if not ok then P.Signals.report(err) end
end
-- Back-off for repeating callbacks reads the session clock; an unreadable clock skips nothing.
P.Signals.setClock(function() return P.manual.nativeRead.read(GetTime) end)
-- Services emit these signals. Targets are looked up at call time: specs and the client replace these fields after load.
-- The sightings hooks exist only after their install, so they are guarded.
-- A skipped handler (backing off after repeated errors) still keeps its trigger: the sightings hooks named Skipped.
P.Signals.on("bookChanged",function()
    local hook=P.BlacklistBanner.sightingsBookChanged
    if hook then hook() end
end,function()
    local hook=P.BlacklistBanner.sightingsBookSkipped
    if hook then hook() end
end)
-- Carries the setting itself and is emitted only by the Settings toggle and the boot step, so it is never skipped.
P.Signals.on("nameplateSettingChanged",function(enabled)
    local hook=P.BlacklistBanner.sightingsNameplatesChanged
    if hook then hook(enabled) end
end,false)
P.Signals.on("friendsChanged",function() P.Shell.RefreshFriends() end)
-- A Personal entry with no saved class takes a cached or shared class (guildRowClass) when the roster is built. Rebuild it
-- (no bookChanged) only while such an entry exists, and repaint the Personal page only when a resolved class changed.
local function classlessBlacklist()
    local seen={}
    for _,item in ipairs(P.manual.records) do
        if item.membership=="blacklist" and not item.blacklistSavedClass then seen[#seen+1]=item.id..":"..(item.blacklistWhoClass or "") end
    end
    return #seen>0 and table.concat(seen,"|") or nil
end
local function rebuildSharedClasses()
    local before=P.manual.store and classlessBlacklist()
    if not before then return end
    P.manual.refresh(nil,true)
    if classlessBlacklist()~=before then P.Shell.RefreshBlacklistMetadata() end
end
local function repaintEncounterClasses() P.Shell.RefreshEncounterClasses() end
P.Signals.on("guildChanged",rebuildSharedClasses)
P.Signals.on("guildClassChanged",rebuildSharedClasses)
P.Signals.on("guildChanged",repaintEncounterClasses)
P.Signals.on("guildClassChanged",repaintEncounterClasses)
-- A Friend or Personal record, or a sighting that moves the name's GUID, can give a Guild row its class (EncounterLedger.guildRowClass).
local function repaintGuildClasses() P.Shell.RefreshGuildClasses() end
P.Signals.on("friendsChanged",repaintGuildClasses)
P.Signals.on("blacklistMetadataChanged",repaintGuildClasses)
P.Signals.on("bookChanged",repaintGuildClasses)
-- A scan tick moves the ledger often; it matters here only when a name's derived GUID changed.
P.Signals.on("blacklistLastSeenChanged",function() P.Shell.RefreshGuildClasses(true) end)
-- Group points change what a Friend row shows.
P.Signals.on("groupsChanged",function() P.Shell.RefreshFriends() end)
-- The Group pane repaints while shown: a new group, or a saved or Guild-listed player whose chip changes.
local function groupsSkipped() P.Shell.RefreshGroupsSkipped() end
P.Signals.on("groupsChanged",function() P.Shell.RefreshGroups() end,groupsSkipped)
P.Signals.on("bookChanged",function() P.Shell.RefreshGroups() end,groupsSkipped)
P.Signals.on("guildChanged",function() P.Shell.RefreshGroups() end,groupsSkipped)
P.Signals.on("guildClassChanged",function() P.Shell.RefreshGroups() end,groupsSkipped)
P.Signals.on("blacklistMetadataChanged",function() P.Shell.RefreshBlacklistMetadata() end)
P.Signals.on("blacklistLastSeenChanged",function() P.Shell.RefreshBlacklistLastSeen() end)
-- A new GUID under a Personal entry's name may change its class: rebuild, and repaint only if a shown class differs.
P.Signals.on("blacklistLastSeenChanged",function()
    if P.Shell.PersonalPageShown() and P.manual.classesMoved() then rebuildSharedClasses() end
end)
-- WhoSettled exists only once the detail pane is built; a failing one is reported by the signal.
P.Signals.on("whoSettled",function(id,attempt)
    local settled=P.Shell.WhoSettled
    if settled then settled({id=id},attempt) end
end)
-- Shell first, then the sightings scan: a failing refresh is reported and the scan still runs.
P.Signals.on("guildChanged",function()
    local refresh=P.Shell.RefreshGuildBlacklist
    if refresh then refresh() end
end)
P.Signals.on("guildChanged",function()
    local hook=P.BlacklistBanner.sightingsGuildChanged
    if hook then hook() end
end,function()
    local hook=P.BlacklistBanner.sightingsGuildSkipped
    if hook then hook() end
end)
-- A class cached for a guild-listed player recolours its Guild row; no rescan, unlike guildChanged. The page repaints
-- only if a painted class differs: another signal of the same scan may have painted it already.
P.Signals.on("guildClassChanged",function()
    local refresh=P.Shell.RefreshGuildBlacklist
    if refresh then refresh(true) end
end)
P.Signals.on("guildPeersChanged",function(token)
    local refresh=P.Shell.RefreshGuildPeers
    if refresh then refresh(token) end
end)
-- The leaderboard and its page are optional: an update applied with /reload does not load new files.
-- guildEntryAdded is rare and user driven, so it is never skipped.
P.Signals.on("guildEntryAdded",function(scope)
    local board=P.GuildLeaderboard
    if board then board.added(scope) end
end,false)
P.Signals.on("guildChanged",function()
    local board=P.GuildLeaderboard
    if board then board.contextChanged() end
end)
local function repaintLeaderboard()
    local refresh=P.Shell.RefreshLeaderboard
    if refresh then refresh() end
end
P.Signals.on("leaderboardChanged",repaintLeaderboard)
-- Your Friend and Blacklist totals come from the address book.
P.Signals.on("bookChanged",repaintLeaderboard)
-- A failing reminder is reported by the signal; the save that emitted it carries on.
P.Signals.on("userDataChanged",function() P.SaveReminder.mark() end)
-- The group browser repaints its visible rows when the Blacklists change; a skipped call can leave a row stale until the next signal or Blizzard update.
-- No userDataChanged: every edit that emits it also emits bookChanged (Friends, Blacklist) or guildChanged (Guild), so it would walk the rows twice.
local function repaintBrowser()
    local lfg=P.LfgHighlight
    if lfg then lfg.repaint() end
end
P.Signals.on("bookChanged",repaintBrowser)
P.Signals.on("guildChanged",repaintBrowser)
P.AutomaticChecks.install({register=register,unregister=unregister,held=function(event) return inviteEvents[event] end})
P.RelogCycle.install({register=register,unregister=unregister,whoEnteringWorld=function() return whoEnteringWorld end})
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
    -- The saved global keeps the loaded table until the restores finish: a retry or logout after a throw still sees it.
    -- The scale is clamped by a step below: the clamp lives in Layout, which may have failed to load.
    P.SavedSettings.restore(old,old.scale)
    local automaticTarget=P.db.automaticTarget~=false
    local automaticMouseover=P.db.automaticMouseover~=false
    local automaticNameplates=P.db.automaticNameplates~=false
    local relogRefresh=P.db.relogRefresh~=false
    -- Before any widget exists. Without the art start changes nothing and the saved choice stays.
    step(function() if P.db.theme=="forever" then P.ForeverSkin.start() end end)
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
        P.manual.init(true)
        P.manual.encounterLedger.init(WhowhoEncounterDB)
    end
    WhowhoPreviewDB=P.db
    P.initialized=true
    -- Done is marked, so a throw must not skip the steps below: each runs under step.
    -- Only the slider's absolute range: the viewport clamp is applied on display, never saved.
    -- A failed clamp keeps a finite saved scale as it was.
    step(function() P.db.scale=P.ClampScale(P.db.scale,true) end)
    -- The roster is built once here, after the ledger's class cache has loaded (no signal). A step, so a throw
    -- cannot fail the boot once the ledger save is non-empty (a retry would count a fresh install as a veteran).
    step(function() if P.manual.store then P.manual.refresh(nil,true) end end)
    step(function() P.BlacklistBanner.installSightings() end)
    step(function() P.manual.playerEvidence.install() end)
    step(function() P.manual.playerMenu.install() end)
    step(function() P.manual.playerTooltip.install() end)
    step(function() P.manual.chatMute.install() end)
    step(function() P.manual.blacklistGuard.install(register) end)
    step(function() P.GuildBlacklist.install() end)
    step(function() if P.GuildLeaderboard then P.GuildLeaderboard.install() end end)
    step(function()
        if P.manual.store then
            register("PLAYER_LOGOUT")
            local canMonitor=register("PLAYER_LEAVING_WORLD") and register("PLAYER_REGEN_DISABLED")
            local enteringWorld=canMonitor and register("PLAYER_ENTERING_WORLD")
            -- A throwing install releases its events like a refused one, then is reported by the step.
            local ok,installed=true,false
            if canMonitor then ok,installed=pcall(function() return P.manual.whoLookup.install(enteringWorld) end) end
            if ok and installed then
                whoEnteringWorld=enteringWorld
            else
                unregister("PLAYER_LEAVING_WORLD")
                unregister("PLAYER_REGEN_DISABLED")
                unregister("PLAYER_ENTERING_WORLD")
            end
            if not ok then error(installed,0) end
        end
    end)
    step(function()
        if P.manual.invite.install(P.Shell.RefreshFriends) then
            for _, event in ipairs({"PLAYER_TARGET_CHANGED","UPDATE_MOUSEOVER_UNIT"}) do
                inviteEvents[event]=register(event)
            end
        end
    end)
    -- No reader after an update applied with /reload.
    step(function()
        if P.manual.battleNet then P.manual.battleNet.install(function() P.Shell.RefreshBattleNet() end) end
    end)
    if automaticTarget then step(function() P.manual.setAutomaticTarget(true) end) end
    if automaticMouseover then step(function() P.manual.setAutomaticMouseover(true) end) end
    if automaticNameplates then step(function() P.manual.setAutomaticNameplates(true) end) end
    step(function() P.RelogCycle.start(relogRefresh) end)
    step(function() P.Launcher.Create() end)
    step(function() P.GameOptions.install() end)
    -- Beside the achievement store: an unreadable table turns the group list off and is kept as it is.
    -- Without a readable address book or a name every row counts as a Friend's, so nothing is trimmed.
    step(function()
        local A=P.manual
        WhowhoGroupDB=P.GroupStore.open(WhowhoGroupDB,{
            isFriend=function(region,guid,name)
                if not A.store or not name then return true end
                -- The guid's owner first (a rename keeps the Friend); else the name, which find refuses when the named record has a different guid.
                -- A typed Friend may have no guid yet, so a stranger with that name is kept too.
                local record=A.store.findByGuid(region,guid)
                if not record then record=A.store.find(region,name,guid) end
                return record~=nil and record.membership=="friend"
            end,
            now=function() return A.nativeRead.read(GetServerTime) end})
    end)
    -- The sweep and listen failures go to Achievements.fail: kept in lastError and reported once.
    local sweepOk,sweepErr=pcall(function()
        local A=P.manual
        local region=A.region
        local read=A.nativeRead.read
        WhowhoAchievementDB=P.Achievements.init{saved=WhowhoAchievementDB,veteran=veteran,region=region,regionNow=A.currentRegion,
            now=function() return read(GetServerTime) end}
        local facts={{kind="load",region=region}}
        local color=P.db.interfaceColor
        -- The WoW Forever theme counts as other colors, but only while it runs.
        if color~=P.defaultInterfaceColor or P.skin then facts[#facts+1]={kind="palette",region=region} end
        if A.store then facts[#facts+1]={kind="roster",region=region,store=A.store} end
        local ledger=A.encounterLedger
        if ledger and ledger.available() then
            ledger.eachStored(region,function(fact) facts[#facts+1]=fact end)
        end
        P.Achievements.reportAll(facts)
    end)
    if not sweepOk then pcall(function() P.Achievements.fail("sweep",sweepErr) end) end
    -- Apart from the sweep: a failing sweep step must not disable The Fellowship.
    step(function() P.manual.friendGroup.install() end)
    step(function() P.manual.groupRecorder.install() end)
    step(function() P.NewLookNotice.start(existing) end)
    -- Apart: a failing install must not skip listen, nor the reverse.
    step(function() P.AchievementBanner.install() end)
    step(function() P.SaveReminder.install() end)
    step(function() P.LfgHighlight.install() end)
    step(function() P.MailSuggest.install() end)
    -- A new change log version shows its banner once; a fresh install is marked seen without one.
    step(function()
        local entry=P.Changelog.entries[1]
        local version=entry and entry.version
        if type(version)~="string" or P.db.changelogSeen==version then return end
        if existing then P.AchievementBanner.enqueueUpdate(version) else P.db.changelogSeen=version end
    end)
    -- ADDON_LOADED comes before PLAYER_LOGIN, so the greeting registers in time; it fires once per login or reload.
    step(function() register("PLAYER_LOGIN") end)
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
loader:SetScript("OnEvent",function(self,event,addon,extra,...)
    if event=="PLAYER_LOGIN" then
        unregister(event)
        step(function()
            print(P.L("%s %s by %s. Type %s to open the addon.","|cff9CDCE0WhoWho|r",P.version,"|cffF48CBAFozzy|r","|cffffff00"..SLASH_WHOWHOPREVIEW1.."|r"))
        end)
        return
    end
    if event=="PLAYER_LOGOUT" then
        P.Signals.try(P.manual.flushOnline)
        return
    end
    if event=="PLAYER_LEAVING_WORLD" or event=="PLAYER_REGEN_DISABLED" then
        P.manual.whoLookup.cancel(event=="PLAYER_REGEN_DISABLED")
        return
    end
    if event=="PARTY_INVITE_REQUEST" or event=="CHAT_MSG_WHISPER" then P.manual.blacklistGuard.onEvent(event,addon,extra,...); return end
    if event=="PLAYER_TARGET_CHANGED" then onTarget(event); return end
    if event=="UPDATE_MOUSEOVER_UNIT" then onMouseover(event); return end
    if event=="NAME_PLATE_UNIT_ADDED" or event=="NAME_PLATE_UNIT_REMOVED" then onNameplate(event,addon); return end
    if event=="PLAYER_ENTERING_WORLD" or event=="PLAYER_REGEN_ENABLED" or P.RelogCycle.handles(event) then
        if event=="PLAYER_ENTERING_WORLD" then P.manual.whoLookup.enterWorld() end
        P.RelogCycle.onEvent(event,addon,extra)
        return
    end
    addon=P.manual.text(addon)
    if addon==addonName then P.addonLoaded=true; P.Init(); self:UnregisterEvent("ADDON_LOADED") end
end)
