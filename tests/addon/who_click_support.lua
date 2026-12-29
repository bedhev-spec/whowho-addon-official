-- Shared simulated world for the specs that drive Who from clicks (class_lookup_save, check_class_base): a Who API
-- with a chat filter and timers, a target, a guild backend fixture, and the harness click rule (a send after the
-- clicked frame was hidden is dropped). Mutable state lives on the returned table W. Simulated: no in-game behavior.
return function(root)
local H = dofile(root .. "/tests/addon/harness.lua")
local config = {region=3, time=100}
-- The one-time window is answered: the banners it holds would poll these virtual timers without end.
local p, s, e = H.fresh(root, {leaderboardNoticeSeen=true}, nil, config)
local W = {config=config, p=p, s=s, e=e, sends={}, timers={}, deferred={}, blocked=0, refuseSend=false, refused=0,
    rows={}, playerFaction="Alliance"}
local sends, timers = W.sends, W.timers
local firstFrame = {}
e.InCombatLockdown = function() return false end
e.UnitExists = function(unit) return unit == "player" or unit == "target" and W.target ~= nil end
e.UnitIsPlayer = e.UnitExists
e.GetUnitName = function() return W.target and W.target.name end
e.UnitGUID = function() return W.target and W.target.guid end
e.UnitClass = function() return W.target and W.target.className, W.target and W.target.class end
e.UnitClassBase = function() return W.target and W.target.class end
e.UnitLevel = function() return 42 end
e.UnitIsConnected = function() return true end
e.UnitFactionGroup = function(unit)
    if unit == "player" then return W.playerFaction end
    return W.target and W.target.faction
end
e.Enum = { SocialWhoOrigin={Chat=2}, GameRule={IngameWhoListDisabled=5} }
e.C_GameRules = { IsGameRuleActive=function() return false end }
e.GetTime = function() return config.time end
e.date = function() return "2026-11-19 12:30" end
e.WHO_NUM_RESULTS = "%d players total"
e.WHO_TAG_EXACT = "x-"
e.C_NameUtil = { ReplaceSurnameSeparatorWithLinkSeparator=function(name) return (name:gsub(" ", "-")) end }
e.RAID_CLASS_COLORS = { SHAMAN={}, MAGE={}, PRIEST={}, WARRIOR={} }
e.C_ClassColor = { GetClassColor=function() return {r=.5, g=.7, b=1} end }
e.IsInRaid = function() return false end
e.GetNumSubgroupMembers = function() return 0 end
e.C_FriendList = {
    SendWho=function(name, origin)
        -- Like the client: a click whose frame was hidden has lost its hardware event; the call is dropped.
        if s.click and s.click.lost then W.blocked = W.blocked + 1; return "blocked" end
        if W.refuseSend then W.refused = W.refused + 1; error("simulated native rejection") end
        sends[#sends+1] = {name=name, origin=origin}
    end,
    GetNumWhoResults=function() return #W.rows, #W.rows end,
    GetWhoInfo=function(i) return W.rows[i] end,
}
e.hooksecurefunc = function(api, key, callback)
    local original = api[key]
    api[key] = function(...)
        if original(...) == "blocked" then return end
        callback(...)
    end
end
e.ChatFrameUtil = {
    AddMessageEventFilter=function(_, callback) W.filter = callback end,
    RemoveMessageEventFilter=function(_, callback) if W.filter == callback then W.filter = nil end end,
}
e.C_Timer = {
    NewTimer=function(_, callback)
        local handle = { callback=callback, Cancel=function(self) self.cancelled=true end }
        timers[#timers+1] = handle
        return handle
    end,
    After=function(_, callback) W.deferred[#W.deferred+1] = callback end,
}
e.Menu = { ModifyMenu=function(tag, handler) if tag == "MENU_UNIT_PLAYER" then W.menu = handler end end }

s:event("ADDON_LOADED", "WhoWho"); p.Toggle()
s:event("PLAYER_ENTERING_WORLD", true, false)
local A, S = p.manual, p.Shell
local form = S.editor.controls

-- A guild backend fixture: ready, one scope, entries kept in a list.
local guild = {entries={}, adds={}}
p.GuildBlacklist = {
    canShareNote=assert(p.GuildBlacklist.canShareNote),
    context=function() return "guild-a", "ready", "read:guild-a" end,
    list=function() return guild.entries end,
    peerCount=function() end,
    requestSync=function() end,
    add=function(name, reasons, note)
        guild.adds[#guild.adds+1] = {name=name, reasons=reasons, note=note, personal=A.store and A.store.find(A.region, name)}
        guild.entries[#guild.entries+1] = {name=name, reasonIds=reasons, note=note}
        return "shared"
    end,
    share=function() return "shared" end,
}

local function flush()
    local callbacks = W.deferred
    W.deferred = {}
    for _, callback in ipairs(callbacks) do callback() end
end
local function chat(text) return W.filter and W.filter(firstFrame, "CHAT_MSG_SYSTEM", text) or false end
-- A Who answer with one row for name.
local function answer(name, file)
    W.rows = {{fullName=name, level=41, raceStr="Tauren", classStr="Shaman", area="Stranglethorn Vale",
        fullGuildName="", filename=file or "SHAMAN"}}
    assert(chat(("[41:%s]: Level 41 Tauren Shaman - Stranglethorn Vale"):format(name)) and chat("1 players total"))
    flush()
end
local function q(name) return "x-" .. name:gsub(" ", "-") end
local function tick() config.time = config.time + 60 end
local function record(name) return A.store.find(3, name) end
local function item(name)
    for _, row in ipairs(A.records) do if row.fullName == name then return row end end
end
local function nearby(name, class)
    W.target = {name=name, guid="G-" .. name, class=class, className=class:sub(1, 1) .. class:sub(2):lower(), faction="Alliance"}
end
-- Runs act and returns how many Who calls it sent and how many the client dropped for a lost click.
local function counted(act)
    local sent, was = #sends, W.blocked
    act()
    return #sends - sent, W.blocked - was
end
W.A, W.S, W.form, W.guild = A, S, form, guild
W.flush, W.chat, W.answer, W.q, W.tick, W.record, W.item, W.nearby, W.counted =
    flush, chat, answer, q, tick, record, item, nearby, counted
return W
end
