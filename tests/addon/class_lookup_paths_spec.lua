-- Characterization: where a class comes from after each way of saving a personal entry, and when the save click
-- sends Who. Simulated widgets and Who; these cases do not establish in-game behavior. A classless Guild "also
-- personal" entry and a classless Group add are in class_lookup_save_spec, a retyped player-menu add in player_menu_spec.
local root = arg[1] or "."
local H = dofile(root .. "/tests/addon/harness.lua")
local config = {region=3, time=100}
local p, s, e = H.answered(root, nil, nil, config)
local cases = 0
local sends, timers, deferred, blocked = {}, {}, {}, 0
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

-- Typed Friend, nobody nearby: the click sends one Who and the answer's class is kept.
do
    cases = cases + 1
    tick(); target = nil
    local sent, lost = typed("friend", "Aël Typed")
    assert(sent == 1 and lost == 0 and sends[#sends].name == q("Aël Typed") and filter, "the typed Friend asks Who inside the click")
    assert(not form.form:IsShown() and S.selected.fullName == "Aël Typed")
    answer("Aël Typed")
    assert(record("Aël Typed").whoSeen.class == "SHAMAN" and item("Aël Typed").class == "SHAMAN", "the Who class is saved")
    assert(record("Aël Typed").lastKnown == nil, "a Who class is not guid-verified evidence")
end

-- Typed Friend with the player nearby: the class is read locally and no Who goes out.
do
    cases = cases + 1
    tick(); nearby("Nina Nearby", "MAGE")
    local sent = typed("friend", "Nina Nearby")
    assert(sent == 0 and not filter, "a Friend found nearby needs no Who")
    assert(record("Nina Nearby").lastKnown.class.value == "MAGE" and item("Nina Nearby").class == "MAGE")
    target = nil
end

-- Typed Blacklist, nobody nearby: one Who inside the click; the class from the answer is kept as a Who class.
do
    cases = cases + 1
    tick(); target = nil
    local sent, lost = typed("blacklist", "Bram Typed")
    assert(sent == 1 and lost == 0 and sends[#sends].name == q("Bram Typed") and filter)
    assert(S.footer:GetText() == "Checking Who…")
    answer("Bram Typed")
    assert(item("Bram Typed").blacklistWhoClass == "SHAMAN" and record("Bram Typed").whoSeen.class == "SHAMAN")
    assert(S.footer:GetText() == "Class found through Who.")
end

-- Typed Blacklist with the player nearby: found locally, no Who.
do
    cases = cases + 1
    tick(); nearby("Cleo Nearby", "PRIEST")
    local sent = typed("blacklist", "Cleo Nearby")
    assert(sent == 0 and not filter)
    assert(item("Cleo Nearby").blacklistSavedClass == "PRIEST", "the class is read from the target")
    target = nil
end

-- Player menu add on the target, same name, class read from the unit: kept without a Who, Friend and Blacklist.
do
    cases = cases + 1
    tick(); nearby("Dara Menu", "WARRIOR")
    S.SetSection("friend")
    local sent = counted(function() fromMenu("friend"); assert(form.form:IsShown()); form.formSave:Click() end)
    assert(sent == 0 and not filter and not form.form:IsShown(), "a menu Friend with its class sends no Who")
    assert(record("Dara Menu").lastKnown.class.value == "WARRIOR" and item("Dara Menu").class == "WARRIOR")

    tick(); nearby("Edda Menu", "PRIEST")
    sent = counted(function()
        fromMenu("blacklist"); assert(form.form:IsShown()); form.reasonOptions.other:Click(); form.formSave:Click()
    end)
    assert(sent == 0 and not filter and not form.form:IsShown(), "a menu Blacklist entry with its class sends no Who")
    assert(record("Edda Menu").lastKnown.class.value == "PRIEST" and item("Edda Menu").blacklistSavedClass == "PRIEST")
    target = nil
end

-- Edit of an existing entry: a classless Blacklist entry asks Who in the click; one with a class does not.
-- A Friend that has a class keeps it and sends no Who.
do
    cases = cases + 1
    tick(); target = nil
    assert(A.save(nil, "blacklist", "Fay Classless", "", nil, {"other"}))
    S.SetSection("blacklist"); S.Select(item("Fay Classless"))
    local sent, lost = counted(function() S.editButton:Click(); form.formNote:SetText("Edited"); form.formSave:Click() end)
    assert(sent == 1 and lost == 0 and sends[#sends].name == q("Fay Classless") and record("Fay Classless").note == "Edited")
    answer("Fay Classless")
    assert(item("Fay Classless").blacklistWhoClass == "SHAMAN")

    tick()
    sent = counted(function() S.editButton:Click(); form.formNote:SetText("Edited twice"); form.formSave:Click() end)
    assert(sent == 0 and not filter and record("Fay Classless").note == "Edited twice", "an entry with a Who class asks Who no more")
    assert(item("Fay Classless").blacklistWhoClass == "SHAMAN")

    tick(); nearby("Gil Classed", "MAGE")
    typed("friend", "Gil Classed"); target = nil
    assert(item("Gil Classed").class == "MAGE")
    S.SetSection("friend"); S.Select(item("Gil Classed"))
    sent = counted(function() S.editButton:Click(); form.formNote:SetText("Edited"); form.formSave:Click() end)
    assert(sent == 0 and not filter and record("Gil Classed").note == "Edited" and item("Gil Classed").class == "MAGE",
        "editing a Friend that has a class sends no Who and keeps the class")

    tick(); nearby("Hana Classed", "PRIEST")
    typed("blacklist", "Hana Classed"); target = nil
    S.Select(item("Hana Classed"))
    sent = counted(function() S.editButton:Click(); form.formNote:SetText("Edited"); form.formSave:Click() end)
    assert(sent == 0 and not filter and item("Hana Classed").blacklistSavedClass == "PRIEST",
        "editing a Blacklist entry that has a class sends no Who and keeps the class")
end

-- Move: the class (verified and Who) travels both ways; the move to the Blacklist reads no new class.
do
    cases = cases + 1
    tick(); nearby("Ivo Mover", "MAGE")
    typed("friend", "Ivo Mover"); target = nil
    local id = record("Ivo Mover").id
    S.SetSection("friend"); S.Select(item("Ivo Mover"))
    local sent = counted(function()
        S.moveButton:Click(); assert(form.form:IsShown()); form.reasonOptions.other:Click(); form.formSave:Click()
    end)
    assert(sent == 0 and not filter and A.store.get(id).membership == "blacklist", "a classed Friend moves without Who")
    assert(A.store.get(id).lastKnown.class.value == "MAGE" and item("Ivo Mover").blacklistSavedClass == "MAGE")
    S.SetSection("blacklist"); S.Select(item("Ivo Mover"))
    sent = counted(function() S.moveButton:Click() end)
    assert(sent == 0 and not filter and A.store.get(id).membership == "friend" and item("Ivo Mover").class == "MAGE",
        "and back to Friends")

    tick(); target = nil
    typed("friend", "Jun Mover"); answer("Jun Mover")
    local jid = record("Jun Mover").id
    S.SetSection("friend"); S.Select(item("Jun Mover"))
    sent = counted(function()
        S.moveButton:Click(); form.reasonOptions.other:Click(); form.formSave:Click()
    end)
    assert(sent == 0 and A.store.get(jid).membership == "blacklist" and A.store.get(jid).whoSeen.class == "SHAMAN"
        and item("Jun Mover").blacklistWhoClass == "SHAMAN", "a Who class moves with the entry and is not asked again")
end

-- A duplicate name opens the existing entry: no save, no Who.
do
    cases = cases + 1
    tick(); nearby("Kai Twin", "MAGE")
    typed("friend", "Kai Twin"); target = nil
    local before = #A.records
    S.SetSection("blacklist"); S.addButton:Click(); form.formName:SetText("Kai Twin"); form.reasonOptions.other:Click()
    local sent = counted(function() form.formSave:Click() end)
    assert(sent == 0 and form.form:IsShown() and form.formSave.label:GetText() == p.L("Open existing") and #A.records == before,
        "a duplicate offers Open existing and saves nothing")
    sent = counted(function() form.formSave:Click() end)
    assert(sent == 0 and not form.form:IsShown() and S.selected.fullName == "Kai Twin" and S.section == "friend" and #A.records == before,
        "Open existing selects the entry and sends no Who")
end

-- The owner changes during the click: before the commit nothing is saved; after it the entry stays and is still looked up (it is the current entry).
do
    cases = cases + 1
    tick(); target = nil
    S.SetSection("blacklist"); S.addButton:Click(); form.formName:SetText("Lena Owner"); form.reasonOptions.other:Click()
    local clock, armed = e.GetServerTime, true
    e.GetServerTime = function()
        if armed then armed = false; form.formNote:SetText("Changed during the click") end
        return clock()
    end
    local sent = counted(function() form.formSave:Click() end)
    e.GetServerTime = clock
    assert(sent == 0 and not filter and form.form:IsShown() and record("Lena Owner") == nil,
        "a draft changed before the commit saves nothing and asks no Who")

    armed = true
    p.Signals.on("userDataChanged", function()
        if armed then armed = false; form.formNote:SetText("Changed after the commit") end
    end)
    sent = counted(function() form.formSave:Click() end)
    assert(sent == 1 and filter and form.form:IsShown() and record("Lena Owner"),
        "the entry is saved, the form stays, and the saved entry is looked up once")
    rows = {}
    assert(chat("0 players total")); flush()
    form.formCancel:Click()
end

-- Group pane Add Friend, no class recorded: the pane hands the shell its evidence (Player menu source, no quickAdd flag),
-- and the Friend save asks Who inside the click like a typed one.
do
    cases = cases + 1
    tick(); target = nil
    S.OpenPlayerAdd("friend", "Wren Grouped", {region=3, name="Wren Grouped", guid="Player-1-00009901",
        source="Player menu", at=config.time, faction="Alliance"}, nil, "HEALER")
    assert(form.form:IsShown() and form.formName:GetText() == "Wren Grouped")
    local sent, lost = counted(function() form.formSave:Click() end)
    assert(sent == 1 and lost == 0 and sends[#sends].name == q("Wren Grouped") and filter and not form.form:IsShown())
    answer("Wren Grouped")
    assert(record("Wren Grouped").role == "HEALER" and item("Wren Grouped").class == "SHAMAN")
end

-- Guild page add without "also personal": the guild entry only; no personal entry, no Who.
do
    cases = cases + 1
    tick(); target = nil
    S.nav.guildBlacklist:Click(); S.addButton:Click()
    form.formName:SetText("Mira Guildonly"); form.reasonOptions.other:Click()
    local records = #A.records
    local sent = counted(function() form.formSave:Click() end)
    assert(sent == 0 and not filter and not form.form:IsShown() and #guild.adds == 1 and guild.adds[1].name == "Mira Guildonly"
        and guild.adds[1].personal == nil and #A.records == records and S.section == "guildBlacklist",
        "a guild-only add saves no personal entry and sends no Who")
end

-- Guild page add with "also personal" when the personal entry already has a class: it is kept untouched, no Who.
do
    cases = cases + 1
    tick(); nearby("Nora Both", "MAGE")
    typed("blacklist", "Nora Both"); target = nil
    local before = record("Nora Both")
    local adds = #guild.adds
    S.nav.guildBlacklist:Click(); S.addButton:Click()
    form.formName:SetText("Nora Both"); form.reasonOptions.other:Click(); form.guildShare:Click()
    local sent = counted(function() form.formSave:Click() end)
    assert(sent == 0 and not filter and not form.form:IsShown() and #guild.adds == adds + 1
        and guild.adds[#guild.adds].personal and record("Nora Both").id == before.id
        and record("Nora Both").lastKnown.class.value == "MAGE" and record("Nora Both").updatedAt == before.updatedAt,
        "the existing personal entry keeps its class and is not rewritten")
end

-- The guild entry itself never asks Who; the personal entry the checkbox creates is saved before the guild add.
do
    cases = cases + 1
    tick(); target = nil
    S.nav.guildBlacklist:Click(); S.addButton:Click()
    form.formName:SetText("Odile Both"); form.reasonOptions.other:Click(); form.guildShare:Click()
    local adds = #guild.adds
    form.formSave:Click()
    assert(#guild.adds == adds + 1 and guild.adds[#guild.adds].name == "Odile Both" and guild.adds[#guild.adds].personal
        and record("Odile Both").membership == "blacklist" and not form.form:IsShown(),
        "the personal entry exists when the guild add runs")
end

assert(s.forbiddenCalls == 0)

-- Group pane Add: the recorded class travels and no Who goes out, for Friends and for the Blacklist.
local W = dofile(root .. "/tests/addon/group_pane_support.lua")(root)
do
    cases = cases + 1
    local c = W.world()
    W.seed(c)
    c.show(1280)
    local GS = c.p.Shell
    local function slotFor(name) return c.slot(name) end
    local before = c.s.forbiddenCalls
    c.press(slotFor("Maelis Thornvale").addFriend)
    GS.editor.controls.formSave:Click()
    local friend = assert(c.p.manual.store.find(3, "Maelis Thornvale"))
    assert(friend.membership == "friend" and friend.lastKnown.class.value == "PRIEST", "Add Friend keeps the recorded class")
    GS.SetSection("encounters"); GS.SetEncountersView("group")
    c.press(slotFor("Brakk Ironjaw").addList)
    GS.editor.controls.reasonOptions.other:Click()
    GS.editor.controls.formSave:Click()
    local listed = assert(c.p.manual.store.find(3, "Brakk Ironjaw"))
    assert(listed.membership == "blacklist" and listed.lastKnown.class.value == "WARRIOR", "Add to Blacklist keeps the recorded class")
    assert(c.s.forbiddenCalls == before, "a recorded class needs no Who")
end

print(string.format("RESULT class-lookup-paths %d passed 0 failed", cases))
