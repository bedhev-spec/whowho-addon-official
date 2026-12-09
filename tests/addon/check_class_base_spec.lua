-- Simulated widgets and Who; these cases do not establish in-game behavior.
-- Characterization before the "Check class" button: the detail panes of Guild and Personal Blacklist rows, and the
-- Personal lookup (requestBlacklist, StartSavedLookup) that the button will reuse, called inside a click.
local root = arg[1] or "."
local W = dofile(root .. "/tests/addon/who_click_support.lua")(root)
local config, p, s, e, sends = W.config, W.p, W.s, W.e, W.sends
local A, S, form, guild = W.A, W.S, W.form, W.guild
local flush, chat, answer, q, tick, record, item, nearby = W.flush, W.chat, W.answer, W.q, W.tick, W.record, W.item, W.nearby
local cases = 0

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
    local sent, was = #sends, W.blocked
    probe:SetScript("OnClick", function() act() end)
    probe:Click()
    return #sends - sent, W.blocked - was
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
    W.rows = {}
    assert(chat("0 players total")); flush()
    assert(not W.filter)
end
local function ask(entry)
    local got
    local sent, dropped = inClick(function() got = A.whoLookup.requestBlacklist(entry, function() end) end)
    return sent, got, dropped
end

-- Detail panes: no class button on a Guild or Personal Blacklist row today.
do
    cases = cases + 1
    W.target = nil
    local classless = personal("Aria Classless")
    S.SetSection("blacklist")
    select_(classless)
    assert(S.editButton:IsShown() and S.moveButton:IsShown(), "personal pane: edit and move")
    assert(not S.checkStatus:IsShown() and not hasButton(S.details, "Check class"), "personal pane: no class check")
    local noClass = S.detail.meta:GetText()
    assert(noClass == "Class unknown  ·  Unknown", "a classless entry reads unknown: " .. noClass)
    assert(A.whoLookup.canCheckBlacklist(classless), "the entry is eligible for the existing lookup")

    assert(A.store.observeBlacklist(classless.id, {region=3, name="Aria Classless", guid="G-A", source="Target", at=100, class="MAGE", faction="Alliance"}))
    A.refresh()
    select_(item("Aria Classless"))
    assert(S.detail.meta:GetText():find("Mage") and S.detail.meta:GetText():find("Alliance"), "a saved class shows with the faction")
    assert(not A.whoLookup.canCheckBlacklist(item("Aria Classless")), "an entry with a class is not eligible")
    assert(not S.checkStatus:IsShown(), "personal pane with a class: no class check")

    guild.entries = {{name="Gil Classed", class="MAGE", reasonIds={"spam"}}, {name="Gil Classless", reasonIds={"spam"}}}
    S.nav.guildBlacklist:Click()
    for _, name in ipairs({"Gil Classed", "Gil Classless"}) do
        local row
        for _, r in ipairs(S.rows) do if r.record and r.record.fullName == name and r:IsVisible() then row = r end end
        assert(row, name .. " row")
        row:Click()
        assert(S.selected and S.selected.fullName == name)
        assert(not S.editButton:IsShown() and not S.moveButton:IsShown(), "guild pane: no edit or move")
        assert(not S.checkStatus:IsShown() and not hasButton(S.details, "Check class"), "guild pane: no class check")
        local meta = S.detail.meta:GetText()
        assert(meta == (name == "Gil Classed" and "Mage" or "Class unknown"), name .. " meta: " .. meta)
    end
end

-- The Personal lookup, called inside a click: Who goes out in the click.
do
    cases = cases + 1
    S.SetSection("blacklist"); W.target = nil; tick()
    local entry = personal("Bela Probe")
    local notes, message = {}
    local sent, lost = inClick(function() message = A.whoLookup.requestBlacklist(entry, function(_, m) notes[#notes + 1] = m end) end)
    assert(sent == 1 and lost == 0 and sends[#sends].name == q("Bela Probe") and message == "Checking Who…" and W.filter,
        "one Who in the click, none lost")
    assert(A.whoLookup.requestBlacklist(entry, function() end) == "Who check already running.", "a second request waits")
    answer("Bela Probe")
    assert(item("Bela Probe").blacklistWhoClass == "SHAMAN" and notes[#notes] == "Class found through Who.", "the class reaches the row")
    assert(not A.whoLookup.canCheckBlacklist(item("Bela Probe")), "and the entry is no longer eligible")

    -- A click whose frame was hidden before the call has lost its hardware event: the client drops the send.
    tick()
    local late = personal("Cleo Hidden")
    local before = #sends
    local gotLate
    local sentLate, dropped = inClick(function()
        probe:Hide(); probe:Show()
        gotLate = A.whoLookup.requestBlacklist(late, function() end)
    end)
    assert(sentLate == 0 and dropped == 1 and #sends == before and not W.filter, "a send after the hide is dropped and nothing stays pending")
    tick()
    local sentLive, got = ask(late)
    assert(sentLive == 1 and got == "Checking Who…" and W.filter, "a later live click sends")
    settleEmpty()
end

-- Local evidence settles without Who.
do
    cases = cases + 1
    tick(); S.SetSection("blacklist")
    local near = personal("Dara Nearby")
    nearby("Dara Nearby", "MAGE")
    local sent, message = ask(near)
    assert(sent == 0 and message == "Class found locally." and item("Dara Nearby").blacklistSavedClass == "MAGE" and not W.filter,
        "a targeted player is read locally and no Who is sent")
    W.target = nil
end

-- Each refusal sends nothing and leaves nothing busy: once the condition clears the same entry asks Who.
do
    cases = cases + 1
    S.SetSection("blacklist"); W.target = nil
    local function refusedThenAsks(name, expect, setup, clear, faction)
        tick()
        local entry = personal(name, faction)
        setup()
        local sent, got = ask(entry)
        assert(sent == 0 and got == expect and not W.filter, name .. ": " .. tostring(got))
        clear()
        sent, got = ask(item(name))
        assert(sent == 1 and got == "Checking Who…" and W.filter, name .. ": the follow-up asks once it clears: " .. tostring(got))
        settleEmpty()
    end
    refusedThenAsks("Edda Combat", "Who is unavailable during combat.",
        function() e.InCombatLockdown = function() return true end end,
        function() e.InCombatLockdown = function() return false end end)
    refusedThenAsks("Fenn Tab", "Close the Who tab before checking class.",
        function() e.LFGWhoListFrame = {IsForbidden=function() return false end, IsVisible=function() return true end,
            IsEventRegistered=function() return false end} end,
        function() e.LFGWhoListFrame = nil end)
    refusedThenAsks("Gwen Horde", "Who unavailable for the other faction.",
        function() end, function() W.playerFaction = "Horde" end, "Horde")
    W.playerFaction = "Alliance"

    -- Cooldown with no Who running: a Who just sent holds the next one for the window, then it goes out.
    tick()
    local first, cool = personal("Hale First"), personal("Ines Second")
    assert(ask(first) == 1)
    settleEmpty()
    local sent, got = ask(cool)
    assert(sent == 0 and got == A.whoLookup.cooldownMessage and not W.filter, "right after a Who: " .. tostring(got))
    config.time = config.time + 14
    sent, got = ask(cool)
    assert(sent == 0 and got == A.whoLookup.cooldownMessage, "still inside the window: " .. tostring(got))
    config.time = config.time + 1
    sent, got = ask(cool)
    assert(sent == 1 and got == "Checking Who…" and W.filter, "the window over: " .. tostring(got))
    settleEmpty()

    -- A one-part name and an entry that already has a class are never asked.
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
    ask(gone)
    assert(W.filter)
    assert(A.delete(item("Jana Deleted")))
    answer("Jana Deleted")
    assert(not item("Jana Deleted") and not W.filter, "a deleted entry takes no result")

    tick(); tick()
    local moved = personal("Kira Region")
    ask(moved)
    assert(W.filter)
    config.region = 4
    W.rows = {{fullName="Kira Region", level=41, raceStr="Tauren", classStr="Shaman", area="X", fullGuildName="", filename="SHAMAN"}}
    chat("[41:Kira Region]: Level 41 Tauren Shaman - X"); chat("1 players total"); flush()
    config.region = 3
    for _, handle in ipairs(W.timers) do if not handle.cancelled and handle.callback then pcall(handle.callback) end end
    assert(not item("Kira Region").blacklistWhoClass and A.store.find(3, "Kira Region").whoSeen == nil, "another region takes no result")
    pcall(A.whoLookup.cancel); A.whoLookup.enterWorld()
end

-- The move to the Blacklist already looks the class up through StartSavedLookup (the Personal path the button reuses).
do
    cases = cases + 1
    tick(); tick(); W.target = nil
    S.SetSection("friend")
    assert(A.save(nil, "friend", "Lio Mover", ""))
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
