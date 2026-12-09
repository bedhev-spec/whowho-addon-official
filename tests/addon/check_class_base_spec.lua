-- Simulated widgets and Who; these cases do not establish in-game behavior.
-- Characterization before the "Check class" button: the detail panes of Guild and Personal Blacklist rows, and the
-- Personal lookup (requestBlacklist, StartSavedLookup) that the button will reuse, called inside a click.
local root = arg[1] or "."
local H = dofile(root .. "/tests/addon/harness.lua")
local config = {region=3, time=100}
local p, s, e = H.fresh(root, nil, nil, config)
local cases = 0
local sends, timers, deferred, blocked = {}, {}, {}, 0
local refuseSend, refused = false, 0
local firstFrame = {}
local filter, rows, target = nil, {}, nil
local playerFaction = "Alliance"
e.InCombatLockdown = function() return false end
e.UnitExists = function(unit) return unit == "player" or unit == "target" and target ~= nil end
e.UnitIsPlayer = e.UnitExists
e.GetUnitName = function() return target and target.name end
e.UnitGUID = function() return target and target.guid end
e.UnitClass = function() return target and target.className, target and target.class end
e.UnitClassBase = function() return target and target.class end
e.UnitLevel = function() return 42 end
e.UnitIsConnected = function() return true end
e.UnitFactionGroup = function(unit)
    if unit == "player" then return playerFaction end
    return target and target.faction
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
        if s.click and s.click.lost then blocked = blocked + 1; return "blocked" end
        if refuseSend then refused = refused + 1; error("simulated native rejection") end
        sends[#sends+1] = {name=name, origin=origin}
    end,
    GetNumWhoResults=function() return #rows, #rows end,
    GetWhoInfo=function(i) return rows[i] end,
}
e.hooksecurefunc = function(api, key, callback)
    local original = api[key]
    api[key] = function(...)
        if original(...) == "blocked" then return end
        callback(...)
    end
end
e.ChatFrameUtil = {
    AddMessageEventFilter=function(_, callback) filter = callback end,
    RemoveMessageEventFilter=function(_, callback) if filter == callback then filter = nil end end,
}
e.C_Timer = {
    NewTimer=function(_, callback)
        local handle = { callback=callback, Cancel=function(self) self.cancelled=true end }
        timers[#timers+1] = handle
        return handle
    end,
    After=function(_, callback) deferred[#deferred+1] = callback end,
}
local menu
e.Menu = { ModifyMenu=function(tag, handler) if tag == "MENU_UNIT_PLAYER" then menu = handler end end }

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
    local callbacks = deferred
    deferred = {}
    for _, callback in ipairs(callbacks) do callback() end
end
local function chat(text) return filter and filter(firstFrame, "CHAT_MSG_SYSTEM", text) or false end
-- A Who answer with one row for name.
local function answer(name, file)
    rows = {{fullName=name, level=41, raceStr="Tauren", classStr="Shaman", area="Stranglethorn Vale",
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
    target = {name=name, guid="G-" .. name, class=class, className=class:sub(1, 1) .. class:sub(2):lower(), faction="Alliance"}
end
-- Runs act and returns how many Who calls it sent and how many the client dropped for a lost click.
local function counted(act)
    local sent, was = #sends, blocked
    act()
    return #sends - sent, blocked - was
end
local function typed(section, name)
    S.SetSection(section); S.addButton:Click(); form.formName:SetText(name)
    if section == "blacklist" then form.reasonOptions.other:Click() end
    return counted(function() form.formSave:Click() end)
end
local function fromMenu(section)
    local buttons = {}
    menu(nil, {CreateButton=function(_, caption, action) buttons[caption] = action end}, {unit="target"})
    buttons[p.L(section == "blacklist" and "WhoWho: Add to Blacklist" or "WhoWho: Add to Friends")]()
end

local function visibleButtons(parent, out)
    out = out or {}
    for _, child in ipairs(parent.children or {}) do
        if child.kind == "Button" and child:IsVisible() and child.label then out[#out + 1] = child.label:GetText() end
        visibleButtons(child, out)
    end
    return out
end
local function hasButton(parent, caption)
    for _, text in ipairs(visibleButtons(parent)) do if text == caption then return true end end
    return false
end
local function select_(row) S.Select(row); return S.selected end
local probe = e.CreateFrame("Button", "CheckClassProbe", e.UIParent); probe:Enable()
-- Runs act inside a click of the probe, like a real button handler; returns the Who calls sent and the ones the client dropped.
local function inClick(act)
    local sent, was = #sends, blocked
    probe:SetScript("OnClick", function() act() end)
    probe:Click()
    return #sends - sent, blocked - was
end
local function personal(name, faction)
    local saved = assert(A.save(nil, "blacklist", name, "", nil, {"other"}))
    if faction then
        assert(A.store.observeBlacklist(saved.id, {region=3, name=name, guid="G-" .. name, source="Target", at=100, faction=faction}))
    end
    A.refresh()
    return item(name)
end
local function settleEmpty()
    rows = {}
    assert(chat("0 players total")); flush()
    assert(not filter)
end

-- Detail panes: no class button on a Guild or Personal Blacklist row today; the status check is Friend only.
do
    cases = cases + 1
    target = nil
    local classless = personal("Aria Classless")
    S.SetSection("blacklist")
    select_(classless)
    assert(not S.checkStatus:IsShown() and S.editButton:IsShown() and S.moveButton:IsShown(), "personal pane: edit and move, no status check")
    assert(not hasButton(S.details, "Check class"), "no class button on a classless Personal entry")
    local noClass = S.detail.meta:GetText()
    assert(noClass == "Class unknown  ·  Unknown", "a classless entry reads unknown: " .. noClass)
    assert(A.whoLookup.canCheckBlacklist(classless), "the entry is eligible for the existing lookup")

    assert(A.store.observeBlacklist(classless.id, {region=3, name="Aria Classless", guid="G-A", source="Target", at=100, class="MAGE", faction="Alliance"}))
    A.refresh()
    select_(item("Aria Classless"))
    assert(S.detail.meta:GetText():find("Mage") and S.detail.meta:GetText():find("Alliance"), "a saved class shows with the faction")
    assert(not A.whoLookup.canCheckBlacklist(item("Aria Classless")), "an entry with a class is not eligible")

    guild.entries = {{name="Gil Classed", class="MAGE", reasonIds={"spam"}}, {name="Gil Classless", reasonIds={"spam"}}}
    S.nav.guildBlacklist:Click()
    for _, name in ipairs({"Gil Classed", "Gil Classless"}) do
        local row
        for _, r in ipairs(S.rows) do if r.record and r.record.fullName == name and r:IsVisible() then row = r end end
        assert(row, name .. " row")
        row:Click()
        assert(S.selected and S.selected.fullName == name)
        assert(not S.checkStatus:IsShown() and not S.editButton:IsShown() and not S.moveButton:IsShown(),
            "guild pane: no edit, move or status check")
        assert(not hasButton(S.details, "Check class"), "no class button on a Guild row")
        local meta = S.detail.meta:GetText()
        assert(meta == (name == "Gil Classed" and "Mage" or "Class unknown"), name .. " meta: " .. meta)
    end
end

-- The Personal lookup, called inside a click: Who goes out in the click; refusals send nothing.
do
    cases = cases + 1
    S.SetSection("blacklist"); target = nil; tick()
    local entry = personal("Bela Probe")
    local notes = {}
    local message
    local sent, lost = inClick(function() message = A.whoLookup.requestBlacklist(entry, function(_, m) notes[#notes + 1] = m end) end)
    assert(sent == 1 and lost == 0 and sends[#sends].name == q("Bela Probe") and message == "Checking Who…" and filter,
        "one Who in the click, none lost")
    assert(A.whoLookup.requestBlacklist(entry, function() end) == "Who check already running.", "a second request waits")
    answer("Bela Probe")
    assert(item("Bela Probe").blacklistWhoClass == "SHAMAN" and notes[#notes] == "Class found through Who.", "the class reaches the row")
    assert(not A.whoLookup.canCheckBlacklist(item("Bela Probe")), "and the entry is no longer eligible")

    -- The same call after the clicked frame was hidden loses the hardware event.
    tick()
    local late = personal("Cleo Hidden")
    local _, dropped = inClick(function()
        probe:Hide(); probe:Show()
        A.whoLookup.requestBlacklist(late, function() end)
    end)
    assert(dropped == 1 and #sends >= 1, "a send after the hide is dropped by the client rule")
    pcall(A.whoLookup.cancel)
    A.whoLookup.enterWorld()
end

-- Local evidence settles without Who; refusals send nothing.
do
    cases = cases + 1
    tick(); S.SetSection("blacklist")
    local near = personal("Dara Nearby")
    nearby("Dara Nearby", "MAGE")
    local message
    local sent = inClick(function() message = A.whoLookup.requestBlacklist(near, function() end) end)
    assert(sent == 0 and message == "Class found locally." and item("Dara Nearby").blacklistSavedClass == "MAGE" and not filter,
        "a targeted player is read locally and no Who is sent")
    target = nil

    local function refused(name, expect, setup, teardown, faction)
        tick()
        local entry = personal(name, faction)
        if setup then setup() end
        local got
        local sentNow = inClick(function() got = A.whoLookup.requestBlacklist(entry, function() end) end)
        if teardown then teardown() end
        assert(sentNow == 0 and got == expect and not filter, name .. ": " .. tostring(got))
        pcall(A.whoLookup.cancel); A.whoLookup.enterWorld()
    end
    refused("Edda Combat", "Who is unavailable during combat.",
        function() e.InCombatLockdown = function() return true end end,
        function() e.InCombatLockdown = function() return false end end)
    refused("Fenn Tab", "Close the Who tab before checking class.",
        function() e.LFGWhoListFrame = {IsForbidden=function() return false end, IsVisible=function() return true end,
            IsEventRegistered=function() return false end} end,
        function() e.LFGWhoListFrame = nil end)
    refused("Gwen Horde", "Who unavailable for the other faction.", nil, nil, "Horde")
    -- Cooldown: a Who sent just now.
    tick()
    local first = personal("Hale First")
    local cool = personal("Ines Second")
    inClick(function() A.whoLookup.requestBlacklist(first, function() end) end)
    settleEmpty()
    local got
    local sentNow = inClick(function() got = A.whoLookup.requestBlacklist(cool, function() end) end)
    assert(sentNow == 0 and got == A.whoLookup.cooldownMessage, "a Who just sent cools down the next: " .. tostring(got))

    -- A one-part name and an entry that already has a class are refused before any read.
    local none, why = A.save(nil, "blacklist", "Solo", "", nil, {"other"}, true)
    assert(not none and why == "Enter a full two-part name.", "a one-part name cannot be saved to the Blacklist")
    assert(not A.whoLookup.canCheckBlacklist({membership="blacklist", identityState="resolved", fullName="Solo"}),
        "a one-part name is never eligible")
    assert(A.whoLookup.requestBlacklist({membership="blacklist"}, function() end) == "The Blacklist entry or local match changed. Try again.")
end

-- Results that arrive after the entry is gone, or in another region, are dropped.
do
    cases = cases + 1
    S.SetSection("blacklist"); tick(); tick()
    local gone = personal("Jana Deleted")
    inClick(function() A.whoLookup.requestBlacklist(gone, function() end) end)
    assert(filter)
    assert(A.delete(item("Jana Deleted")))
    answer("Jana Deleted")
    assert(not item("Jana Deleted") and not filter, "a deleted entry takes no result")

    tick(); tick()
    local moved = personal("Kira Region")
    inClick(function() A.whoLookup.requestBlacklist(moved, function() end) end)
    assert(filter)
    config.region = 4
    rows = {{fullName="Kira Region", level=41, raceStr="Tauren", classStr="Shaman", area="X", fullGuildName="", filename="SHAMAN"}}
    chat("[41:Kira Region]: Level 41 Tauren Shaman - X"); chat("1 players total"); flush()
    config.region = 3
    for _, handle in ipairs(timers) do if not handle.cancelled and handle.callback then pcall(handle.callback) end end
    assert(not item("Kira Region").blacklistWhoClass and A.store.find(3, "Kira Region").whoSeen == nil, "another region takes no result")
    pcall(A.whoLookup.cancel); A.whoLookup.enterWorld()
end

-- The move to the Blacklist already looks the class up through StartSavedLookup (the Personal path the button reuses).
do
    cases = cases + 1
    tick(); tick(); target = nil
    S.SetSection("friend")
    local saved = assert(A.save(nil, "friend", "Lio Mover", ""))
    A.refresh()
    local moved = assert(A.save(item("Lio Mover"), "blacklist", "Lio Mover", "", nil, {"other"}, true))
    A.refresh()
    local lookup, row
    local sentMove = inClick(function() lookup, row = S.StartSavedLookup(moved) end)
    assert(sentMove == 1 and lookup and row.membership == "blacklist", "a moved classless entry asks Who in the click")
    settleEmpty()
end

assert(s.forbiddenCalls == 0)
print(("RESULT check_class_base %d passed in simulation"):format(cases))
