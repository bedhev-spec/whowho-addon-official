-- Simulated sources: a typed Friend save finds the player (target, mouseover, nameplate, group, guild roster, Recent Allies,
-- native Friends, chat cache) and keeps the guid and verified class without sending Who; a name nothing local matches
-- still sends Who in the same click.
local root = arg[1] or "."
local H = dofile(root .. "/tests/addon/harness.lua")
local config = {region=3, time=100}
local p, s, e = H.answered(root, nil, nil, config)
local sends, timers, deferred = {}, {}, {}
local filter, rows = nil, {}
local units = {player={name="Current Character", guid="Player-12-012345"}}
local function player(fullName, guid, class)
    return {name=fullName, guid=guid, class=class, level=23, faction="Horde"}
end
-- The unit and class stubs shared by the English and the French client.
local function stubUnits(env)
    env.InCombatLockdown = function() return false end
    env.UnitExists = function(token) return units[token] ~= nil end
    env.UnitIsPlayer = function(token) return units[token] ~= nil end
    env.UnitGUID = function(token) return units[token] and units[token].guid end
    env.GetUnitName = function(token) return units[token] and units[token].name end
    env.UnitClass = function(token) return nil, units[token] and units[token].class end
    env.UnitLevel = function(token) return units[token] and units[token].level end
    env.UnitIsConnected = function() return true end
    env.UnitFactionGroup = function(token) return units[token] and units[token].faction end
    env.C_Secrets.ShouldUnitIdentityBeSecret = function() return false end
    env.RAID_CLASS_COLORS = {MAGE={}, WARRIOR={}, DRUID={}, SHAMAN={}}
    env.IsInRaid = function() return false end
end
stubUnits(e)
local partySize = 0
e.GetNumSubgroupMembers = function() return partySize end
e.Enum = {SocialWhoOrigin={Chat=2}, GameRule={IngameWhoListDisabled=5}}
e.C_GameRules = {IsGameRuleActive=function() return false end}
e.GetTime = function() return config.time end
e.date = function() return "2026-11-19 12:30" end
e.WHO_NUM_RESULTS = "%d players total"
e.WHO_TAG_EXACT = "x-"
e.C_NameUtil = {ReplaceSurnameSeparatorWithLinkSeparator=function(name) return (name:gsub(" ", "-")) end}
e.C_FriendList = {
    SendWho=function(name, origin) sends[#sends+1] = {name=name, origin=origin} end,
    GetNumWhoResults=function() return #rows, #rows end,
    GetWhoInfo=function(i) return rows[i] end,
}
e.hooksecurefunc = function(api, key, callback)
    local original = api[key]
    api[key] = function(...) original(...); callback(...) end
end
e.ChatFrameUtil = {
    AddMessageEventFilter=function(_, callback) filter = callback end,
    RemoveMessageEventFilter=function(_, callback) if filter == callback then filter = nil end end,
}
e.C_Timer = {
    NewTimer=function(_, callback)
        local handle = {callback=callback, Cancel=function(self) self.cancelled=true end}
        timers[#timers+1] = handle
        return handle
    end,
    After=function(_, callback) deferred[#deferred+1] = callback end,
}
local shown = true
local frame = {IsForbidden=function() return false end, IsVisible=function() return shown end,
    GetUnit=function() return "nameplate1" end}
e.C_NamePlate = {GetNamePlates=function() return {frame} end,
    GetNamePlateForUnit=function() return frame end}

s:event("ADDON_LOADED", "WhoWho"); p.Toggle()
s:event("PLAYER_ENTERING_WORLD", true, false)
local A, S = p.manual, p.Shell
A.automaticNameplatesEnabled = function() return true, 0 end
local form = S.editor.controls

local function addFriend(name)
    config.time = config.time + 100
    S.SetSection("friend")
    S.addButton:Click(); form.formName:SetText(name); form.formSave:Click()
    return S.selectedId
end
-- Ends the pending Who without an answer.
local function settle()
    local handle = timers[#timers]
    if handle and not handle.cancelled then handle.callback() end
    local callbacks = deferred
    deferred = {}
    for _, callback in ipairs(callbacks) do callback() end
end
local function saved(id) return A.store.get(id) end
local function found(id, guid, class)
    local k = saved(id).lastKnown
    return k and k.guid == guid and k.class and k.class.value == class
end

-- Each source: guid and class saved at once, no Who.
for _, case in ipairs({
    {"Target", "Élodie Pâlemont", "Player-12-ABCDE1", function(u) units.target = u end, function() units.target = nil end},
    {"Mouseover", "Luc Ardent", "Player-12-ABCDE2", function(u) units.mouseover = u end, function() units.mouseover = nil end},
    {"Nameplate", "Maëlys Boisclair", "Player-12-ABCDE3", function(u) units.nameplate1 = u end, function() units.nameplate1 = nil end},
    {"Group", "Océane Valbrume", "Player-12-ABCDE4", function(u) units.party1 = u; partySize = 1 end,
        function() units.party1 = nil; partySize = 0 end},
}) do
    local source, name, guid, put, clear = case[1], case[2], case[3], case[4], case[5]
    put(player(name, guid, "MAGE"))
    local before = #sends
    local id = addFriend(name)
    assert(S.selected.fullName == name)
    assert(#sends == before, source .. ": no Who is sent for a player found nearby")
    assert(found(id, guid, "MAGE"), source .. ": the guid and the verified class are saved")
    assert(S.selected.class == "MAGE" and S.selected.level == 23, source)
    assert(saved(id).whoSeen == nil, source .. ": no Who note")
    if source == "Mouseover" or source == "Nameplate" then
        assert(S.detail.attempt:GetText() == "Class found locally.", source .. ": the check line")
        assert(A.targetCheck.attempts[id].warning == false, source .. ": a hit is not a warning")
        for i, component in ipairs(p.colors.text) do assert(S.detail.attempt.textColor[i] == component, source .. ": plain color") end
    end
    clear()
    -- The save is on disk: a reload shows the class with no Who.
    local p2, s2 = H.answered(root, nil, nil, {region=3, time=config.time, db=e.WhowhoAddressBookDB})
    s2:event("ADDON_LOADED", "WhoWho"); p2.Toggle()
    local item
    for _, row in ipairs(p2.manual.records) do if row.fullName == name then item = row end end
    assert(item and item.class == "MAGE" and item.level == 23, source .. ": reload")
end

-- The French client shows the same line in French.
do
    local p3, s3, e3 = H.answered(root, nil, nil, {region=3, time=config.time})
    stubUnits(e3)
    e3.GetNumSubgroupMembers = function() return 0 end
    e3.GetLocale = function() return "frFR" end
    s3:event("ADDON_LOADED", "WhoWho"); p3.Toggle()
    units.mouseover = player("Cédric Valmont", "Player-12-ABCDF1", "MAGE")
    local S3 = p3.Shell
    S3.addButton:Click(); S3.editor.controls.formName:SetText("Cédric Valmont"); S3.editor.controls.formSave:Click()
    assert(S3.selected.fullName == "Cédric Valmont" and S3.selected.class == "MAGE")
    assert(S3.detail.attempt:GetText() == "Classe trouvée localement.", "French check line")
    units.mouseover = nil
end

-- Nothing local matches: the Who goes out in the same click.
do
    local before = #sends
    local id = addFriend("Zoé Hautrive")
    assert(#sends == before + 1 and sends[#sends].name == "x-Zoé-Hautrive", "Who is sent for an unknown name")
    assert(saved(id).lastKnown == nil and saved(id).guid == nil)
    settle()
end

-- A guid owned by another record is never taken.
do
    local ownerName, ownerGuid = "Aël Brunefeuille", "Player-12-ABCDE5"
    units.mouseover = player(ownerName, ownerGuid, "DRUID")
    local ownerId = addFriend(ownerName)
    assert(found(ownerId, ownerGuid, "DRUID"))
    settle()
    units.mouseover = player("Tyraël Lumenoire", ownerGuid, "WARRIOR")
    local before = #sends
    local id = addFriend("Tyraël Lumenoire")
    assert(S.selected.fullName == "Tyraël Lumenoire" and saved(id).lastKnown == nil and saved(id).guid == nil,
        "the typed record gets nothing from a guid another record owns")
    assert(found(ownerId, ownerGuid, "DRUID") and saved(ownerId).fullName == ownerName, "the owner keeps its guid and class")
    assert(#sends == before + 1, "the Who still goes out")
    settle()
    units.mouseover = nil
end

-- A nearby player with another name is not this Friend.
do
    units.mouseover = player("Isolde Brumevent", "Player-12-ABCDE6", "SHAMAN")
    local before = #sends
    local id = addFriend("Ïsolde Brumevent")
    assert(saved(id).lastKnown == nil and #sends == before + 1, "an accent makes another name")
    settle()
    units.mouseover = nil
end

-- A one-part name resolves nothing.
do
    units.mouseover = player("Solo", "Player-12-ABCDE7", "SHAMAN")
    local before = #sends
    local id = addFriend("Solo")
    assert(not id or saved(id).lastKnown == nil and saved(id).guid == nil)
    assert(#sends == before, "a one-part name sends no Who")
    units.mouseover = nil
end

-- The other sources: guild roster, Recent Allies, native Friends and the chat cache keep guid and class and send no Who.
do
    local member, ally, friend
    e.Enum.ClubMemberPresence = {Online=1, Offline=3}
    e.C_CreatureInfo = {GetClassInfo=function(id) return {classFile=id == 1 and "WARRIOR" or "MAGE"} end}
    e.C_Club = {GetGuildClubId=function() return 7 end, AreMembersReady=function() return true end,
        GetClubMembers=function() return member and {1} or {} end, GetMemberInfo=function() return member end}
    e.C_RecentAllies = {IsSystemSupported=function() return true end, IsSystemEnabled=function() return true end,
        IsRecentAllyDataReady=function() return true end,
        GetRecentAllyByFullName=function(name) return ally and ally.fullName == name and {characterData=ally, stateData={isOnline=true}} or nil end}
    e.LOCALIZED_CLASS_NAMES_MALE = {MAGE="Mage", WARRIOR="Guerrier", DRUID="Druide"}
    e.LOCALIZED_CLASS_NAMES_FEMALE = {MAGE="Mage", WARRIOR="Guerrière", DRUID="Druidesse"}
    e.C_FriendList.IsLegacyFriendSystemEnabled = function() return true end
    e.C_FriendList.GetFriendInfo = function(name) return friend and friend.name == name and friend or nil end
    e.GetPlayerInfoByGUID = function() return nil, "DRUID" end
    e.C_ChatInfo = {InChatMessagingLockdown=function() return false end}
    A.playerEvidence.install()
    local function check(label, name, guid, class)
        local before = #sends
        local id = addFriend(name)
        assert(S.selected.fullName == name and #sends == before, label .. ": no Who is sent")
        assert(found(id, guid, class), label .. ": the guid and the verified class are saved")
        assert(saved(id).whoSeen == nil and S.selected.class == class, label)
        settle()
    end
    member = {name="Gwenaëlle Rivebrune", guid="Player-12-ABCD01", classID=1, level=51, presence=1}
    check("Guild roster", "Gwenaëlle Rivebrune", "Player-12-ABCD01", "WARRIOR")
    member = nil
    ally = {fullName="Thibault Mareval", guid="Player-12-ABCD02", classID=2, level=36}
    check("Recent Allies", "Thibault Mareval", "Player-12-ABCD02", "MAGE")
    ally = nil
    friend = {name="Anaïs Ventclair", guid="Player-12-ABCD03", className="Guerrière", level=31, connected=false}
    check("Native Friends", "Anaïs Ventclair", "Player-12-ABCD03", "WARRIOR")
    friend = nil
    s:event("CHAT_MSG_GUILD", s.secret, "Rémi Lanvert", nil, nil, nil, nil, nil, nil, nil, nil, nil, "Player-12-ABCD04")
    check("Chat cache", "Rémi Lanvert", "Player-12-ABCD04", "DRUID")
end

-- The nearby lookup is a layer above the saved Friend: a stale attempt (replaced while the save publishes) is left alone.
do
    local name, guid = "Gaëtan Mirevent", "Player-12-ABCD21"
    local id = addFriend(name)
    assert(#sends > 0 and saved(id).lastKnown == nil)
    settle()
    units.mouseover = player(name, guid, "MAGE")
    local item
    for _, row in ipairs(A.records) do if row.id == id then item = row end end
    local engine, before = p.Achievements, #sends
    p.Achievements = {report=function(fact)
        if fact.kind == "roster" then
            for key, attempt in pairs(A.targetCheck.attempts) do
                A.targetCheck.attempts[key] = {id=attempt.id, region=attempt.region, name=attempt.name, guid=attempt.guid,
                    message="Replaced.", warning=false}
            end
        end
    end}
    config.time = config.time + 100
    local message = A.checkFriend(item, true)
    p.Achievements = engine
    assert(found(id, guid, "MAGE"), "the class is saved")
    assert(message ~= "Class found locally." and A.targetCheck.attempts[id].message == "Replaced." and #sends == before,
        "a replaced attempt gets neither the found line nor a Who")
    units.mouseover = nil
end

-- resolve itself refuses a guid another record owns.
do
    local owner = assert(A.store.find(3, "Aël Brunefeuille"))
    local ownerGuid = owner.lastKnown.guid
    units.mouseover = player("Nouveau Nom", ownerGuid, "WARRIOR")
    assert(A.playerEvidence.resolve("Nouveau Nom", A.store, 3, nil, nil) == nil, "a guid owned by another record is no evidence")
    units.mouseover = player("Nouveau Nom", "Player-12-ABCD22", "WARRIOR")
    local fine = A.playerEvidence.resolve("Nouveau Nom", A.store, 3, nil, nil)
    assert(fine and fine.guid == "Player-12-ABCD22" and fine.class == "WARRIOR", "a free guid is evidence")
    units.mouseover = nil
end

-- The Blacklist keeps its own path: the nearby player is found, the class saved, no Who.
do
    units.mouseover = player("Sélène Vertepierre", "Player-12-ABCDE8", "WARRIOR")
    local before = #sends
    config.time = config.time + 100
    S.SetSection("blacklist")
    S.addButton:Click(); form.formName:SetText("Sélène Vertepierre"); form.reasonOptions.other:Click(); form.formSave:Click()
    assert(S.selected.fullName == "Sélène Vertepierre" and S.selected.blacklistSavedClass == "WARRIOR", "a typed Blacklist entry gets its class locally")
    assert(#sends == before, "and sends no Who")
    units.mouseover = nil
end

assert(s.forbiddenCalls == 0)
print("RESULT typed_friend_nearby 40 passed in simulation")
