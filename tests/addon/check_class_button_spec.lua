-- Simulated widgets and Who; these cases do not establish in-game behavior.
-- The "Check class" button (the Check status slot) on a classless Guild row and a classless Personal Blacklist row:
-- local reads then Who inside the click, results into the row, and every refusal or stale result.
local root = arg[1] or "."
local W = dofile(root .. "/tests/addon/who_click_support.lua")(root)
local config, p, s, e, sends = W.config, W.p, W.s, W.e, W.sends
local A, S, guild = W.A, W.S, W.guild
local flush, chat, answer, q, tick, item, nearby = W.flush, W.chat, W.answer, W.q, W.tick, W.item, W.nearby
local ledger = A.encounterLedger
local L = p.L
local cases = 0
local function check(cond, msg) assert(cond, msg); cases = cases + 1 end

local key = p.GuildBlacklistName.Key
local function cached(name)
    local entry = e.WhowhoEncounterDB.guildClasses["3:" .. key(name)]
    return entry
end
-- The guild fixture's scope can be changed to play a guild change.
local scope, status = "guild-a", "ready"
p.GuildBlacklist.context = function() return scope, status, "read:" .. scope end
local function listed(...)
    guild.entries = {}
    for _, name in ipairs({...}) do guild.entries[#guild.entries + 1] = {name=name, reasonIds={"spam"}} end
    S.nav.guildBlacklist:Click()
    S.RefreshGuildBlacklist()
end
local function guildRow(name)
    for _, row in ipairs(S.rows) do
        if row.record and row.record.fullName == name and row:IsVisible() then return row end
    end
end
local function pickGuild(name)
    S.nav.guildBlacklist:Click()
    S.RefreshGuildBlacklist()
    local row = assert(guildRow(name), name)
    row:Click()
    assert(S.selected and S.selected.fullName == name)
end
local function button() return S.checkStatus:IsShown() and S.checkStatus:IsEnabled() end
-- Clicks the button; returns Who sent and Who dropped for a lost click.
local function press()
    local sent, was = #sends, W.blocked
    S.checkStatus:Click()
    return #sends - sent, W.blocked - was
end
local function footer() return S.footer:GetText() end
local function settleEmpty()
    W.rows = {}
    assert(chat("0 players total")); flush()
    assert(not W.filter)
end
local function personal(name, faction)
    local saved = assert(A.save(nil, "blacklist", name, "", nil, {"other"}))
    if faction then
        assert(A.store.observeBlacklist(saved.id, {region=3, name=name, guid="G-" .. name, source="Target", at=100, faction=faction}))
    end
    A.refresh()
    return item(name)
end
local function pickPersonal(name)
    S.SetSection("blacklist")
    S.Refresh()
    S.Select(assert(item(name)))
end
local tips = {}
local showTip = p.ShowTooltip
p.ShowTooltip = function(owner, text) tips[#tips + 1] = text end

-- Visible only where a class is missing; Friends keep their own use of the slot.
do
    W.target = nil
    listed("Gil Classed", "Gil Classless")
    guild.entries[1].class = "MAGE"
    S.RefreshGuildBlacklist()
    pickGuild("Gil Classless")
    check(button(), "a classless Guild row offers Check class")
    S.checkStatus.scripts.OnEnter(S.checkStatus)
    check(tips[#tips] == "Check class", "its tooltip names the action: " .. tostring(tips[#tips]))
    pickGuild("Gil Classed")
    check(not S.checkStatus:IsShown(), "a Guild row with a class hides it")

    local classless = personal("Aria Classless")
    pickPersonal("Aria Classless")
    check(button() and A.whoLookup.canCheckBlacklist(item("Aria Classless")), "a classless Personal entry offers Check class")
    assert(A.store.observeBlacklist(classless.id, {region=3, name="Aria Classless", guid="G-A", source="Target", at=100, class="MAGE"}))
    A.refresh(); pickPersonal("Aria Classless")
    check(not S.checkStatus:IsShown(), "a Personal entry with a class hides it")
    local who = personal("Wanda Whoclass")
    assert(A.store.observeWho(who.id, 3, "Wanda Whoclass", 100, "SHAMAN"))
    A.refresh(); pickPersonal("Wanda Whoclass")
    check(not S.checkStatus:IsShown(), "a Personal entry with a Who class hides it")

    S.SetSection("friend")
    assert(A.save(nil, "friend", "Fred Friend", ""))
    A.refresh(); S.Refresh(); S.Select(item("Fred Friend"))
    check(S.checkStatus:IsShown() and S.checkStatus:IsEnabled(), "a Friend keeps Check status")
    S.checkStatus.scripts.OnEnter(S.checkStatus)
    check(tips[#tips] ~= "Check class", "and its own tooltip")
end

-- The button follows what the request would accept: a guild that is not ready offers none, and offers it again when ready.
do
    tick(); W.target = nil
    listed("Uma Paused")
    pickGuild("Uma Paused")
    check(button(), "setup: offered while the guild is ready")
    status = "unavailable"
    p.Signals.emit("guildChanged")
    check(S.selected and S.selected.fullName == "Uma Paused" and not S.checkStatus:IsShown(), "an unavailable guild hides it on the guild status signal")
    status = "ready"
    p.Signals.emit("guildChanged")
    check(button(), "and ready again shows it")
    local sent = press()
    check(sent == 1 and W.filter and footer() == L("Checking Who…"), "a click then asks Who: " .. tostring(footer()))
    settleEmpty()
end

-- The slot is named for what it does on the selected row.
do
    tick(); tick()
    listed("Vik Label")
    pickGuild("Vik Label")
    check(S.checkStatus.label:GetText() == "Check class", "a classless Guild row names it Check class")
    S.SetSection("friend")
    S.Refresh(); S.Select(item("Fred Friend"))
    check(S.checkStatus.label:GetText() == "Check status", "a Friend keeps Check status")
    personal("Wen Label")
    pickPersonal("Wen Label")
    check(S.checkStatus.label:GetText() == "Check class", "a classless Personal entry names it Check class")
end

-- One Who at a time across both kinds of row: the other waits, nothing is sent, and it asks once the first is done.
do
    local function crossed(first, second, label)
        tick(); tick()
        first.show()
        check(press() == 1 and W.filter, label .. ": setup, the first asks Who")
        second.show()
        local sent = press()
        check(sent == 0 and footer() == L(A.whoLookup.cooldownMessage), label .. ": the second waits: " .. tostring(footer()))
        settleEmpty()
        sent = press()
        check(sent == 0 and footer() == L(A.whoLookup.cooldownMessage) and not W.filter, label .. ": still inside the window")
        config.time = config.time + 15
        sent = press()
        check(sent == 1 and W.filter, label .. ": it asks once the window is over")
        settleEmpty()
    end
    personal("Xan Cross")
    listed("Yel Cross")
    crossed({show=function() pickPersonal("Xan Cross") end}, {show=function() pickGuild("Yel Cross") end}, "Personal then Guild")
    personal("Zed Cross")
    listed("Abe Cross")
    crossed({show=function() pickGuild("Abe Cross") end}, {show=function() pickPersonal("Zed Cross") end}, "Guild then Personal")
end

-- Guild row, Who: sent inside the click, the class reaches the row and the button goes.
do
    tick(); W.target = nil
    listed("Dana Guildy", "Eli Other")
    pickGuild("Dana Guildy")
    local sent, lost = press()
    check(sent == 1 and lost == 0 and sends[#sends].name == q("Dana Guildy") and W.filter, "one Who in the click, none lost")
    check(footer() == L("Checking Who…"), "the footer shows the search: " .. tostring(footer()))
    check(button(), "the button stays until a class arrives")
    answer("Dana Guildy")
    local entry = cached("Dana Guildy")
    check(entry and entry.class == "SHAMAN" and entry.who == true and entry.guid == nil, "the Who class is cached with no GUID")
    check(footer() == L("Class found through Who."), "the footer says so: " .. tostring(footer()))
    check(guildRow("Dana Guildy").name.textColor[1] ~= p.colors.text[1], "the row name takes the class colour")
    check(S.selected.class == "SHAMAN" and not S.checkStatus:IsShown(), "the row shows the class and the button is gone")
    check(not guildRow("Eli Other").record.class, "another row is untouched")
end

-- A second click on the row whose Who is running waits.
do
    tick(); tick()
    listed("Dora Twice")
    pickGuild("Dora Twice")
    check(press() == 1 and W.filter, "setup: the first click asks Who")
    local sent = press()
    check(sent == 0 and footer() == L("Who check already running."), "a second click waits: " .. tostring(footer()))
    settleEmpty()
end

-- The second click does not take the footer from the running check: its answer still ends visibly.
do
    tick(); tick()
    listed("Dora Thrice")
    pickGuild("Dora Thrice")
    check(press() == 1 and W.filter, "setup: the first click asks Who")
    check(press() == 0 and footer() == L("Who check already running."), "the second click waits")
    check(press() == 0, "and a third")
    answer("Dora Thrice")
    check(footer() == L("Class found through Who."), "the answer reaches the footer: " .. tostring(footer()))
    check(S.selected.class == "SHAMAN", "and the row shows the class")
    check(press() == 0 and footer() ~= L("Who check already running."), "a click after the answer is not told a check is running")
end

-- A Personal entry: the same, and settling with no class ends visibly too.
do
    tick(); tick()
    personal("Vera Twice")
    pickPersonal("Vera Twice")
    check(press() == 1 and W.filter, "setup: the first click asks Who")
    check(press() == 0 and footer() == L("Who check already running."), "the second click waits")
    settleEmpty()
    check(footer() == L("No exact Who result."), "the Personal answer reaches the footer: " .. tostring(footer()))
end

-- Another notice took the footer between the two clicks: the second click still answers, and the answer still ends visibly.
do
    tick(); tick()
    listed("Dora Foreign")
    pickGuild("Dora Foreign")
    check(press() == 1 and W.filter, "setup: the first click asks Who")
    S.footer:SetText("Foreign notice")
    check(press() == 0 and footer() == L("Who check already running."), "the second click is answered: " .. tostring(footer()))
    answer("Dora Foreign")
    check(footer() == L("Class found through Who."), "the first check still ends visibly: " .. tostring(footer()))
end

-- A check started by the save flow is never live: a click on its entry meanwhile is answered, not swallowed.
do
    tick(); tick()
    personal("Sam Saved")
    pickPersonal("Sam Saved")
    local lookup = S.StartSavedLookup(item("Sam Saved"))
    check(lookup and not lookup.live and W.filter, "setup: the save flow's check waits on Who and is not live")
    check(press() == 0 and footer() == L("Who check already running."), "the click is answered: " .. tostring(footer()))
    settleEmpty()
end

-- Guild row, local evidence first: a read of that player wins and no Who goes out.
do
    tick(); tick()
    listed("Fay Nearby")
    pickGuild("Fay Nearby")
    W.target = {name="Fay Nearby", guid="Player-3-0000A1B2", class="MAGE", className="Mage", faction="Alliance"}
    local sent = press()
    local entry = cached("Fay Nearby")
    check(sent == 0 and not W.filter and entry and entry.class == "MAGE" and entry.guid == "Player-3-0000A1B2" and not entry.who,
        "a targeted player is read locally: GUID-checked, no Who")
    check(footer() == L("Class found locally.") and S.selected.class == "MAGE" and not S.checkStatus:IsShown(), "and the row shows it")
    W.target = nil
end

-- Refusals send nothing and leave nothing busy; once the condition clears the same click asks Who.
do
    local function refusedThenAsks(name, expect, setup, clear)
        tick()
        listed(name)
        pickGuild(name)
        setup()
        local sent = press()
        check(sent == 0 and not W.filter and footer() == L(expect), name .. ": " .. tostring(footer()))
        check(not cached(name) and button(), name .. ": the row is unchanged and still offers the check")
        clear()
        sent = press()
        check(sent == 1 and W.filter and footer() == L("Checking Who…"), name .. ": the follow-up asks Who: " .. tostring(footer()))
        settleEmpty()
    end
    refusedThenAsks("Gus Combat", "Who is unavailable during combat.",
        function() e.InCombatLockdown = function() return true end end,
        function() e.InCombatLockdown = function() return false end end)
    refusedThenAsks("Hana Tab", "Close the Who tab before checking class.",
        function() e.LFGWhoListFrame = {IsForbidden=function() return false end, IsVisible=function() return true end,
            IsEventRegistered=function() return false end} end,
        function() e.LFGWhoListFrame = nil end)

    -- Cooldown with no Who running; busy state of another row.
    tick()
    listed("Ivo First", "Jade Second")
    pickGuild("Ivo First")
    check(press() == 1, "setup: a Who goes out")
    pickGuild("Jade Second")
    local sent = press()
    check(sent == 0 and footer() == L(A.whoLookup.cooldownMessage), "a second row waits while one runs: " .. tostring(footer()))
    settleEmpty()
    sent = press()
    check(sent == 0 and footer() == L(A.whoLookup.cooldownMessage) and not W.filter, "and inside the window after it")
    config.time = config.time + 15
    sent = press()
    check(sent == 1 and W.filter, "past the window the click asks Who")
    settleEmpty()

    -- A one-part name is refused before anything is read.
    listed("Solo")
    pickGuild("Solo")
    check(not S.checkStatus:IsShown(), "a one-part name never offers the check")
    local before = #sends
    check(A.whoLookup.requestGuild({membership="guildBlacklist", fullName="Solo", id="x", scope="guild-a"}, function() end)
        == "The Blacklist entry or local match changed. Try again." and #sends == before, "and a direct request is refused")
end

-- Results after the row is gone, the guild changed or the region changed are dropped, even when the row was already read.
do
    local rowOf = function(name) return {{fullName=name, level=41, raceStr="Tauren", classStr="Shaman", area="X", fullGuildName="", filename="SHAMAN"}} end
    -- The answer is taken (filter) and the context changes before the request settles.
    local told
    local function dropped(name, change, restore, label, between, kept)
        tick(); tick()
        listed(name)
        pickGuild(name)
        local notices = 0
        told = nil
        local record = S.selected
        local got = A.whoLookup.requestGuild(record, function(_, message) notices = notices + 1; told = message end)
        check(got == "Checking Who…", label .. ": setup " .. tostring(got))
        check(W.filter, label .. ": a Who is pending")
        W.rows = rowOf(name)
        chat(("[41:%s]: Level 41 Tauren Shaman - X"):format(name)); chat("1 players total")
        if between then between() end
        change()
        flush()
        restore()
        for _, handle in ipairs(W.timers) do if not handle.cancelled and handle.callback then pcall(handle.callback) end end
        check((cached(name) ~= nil) == (kept == true), label .. ": the class is cached only when kept")
        check(not W.filter, label .. ": nothing is left pending")
        return notices
    end
    local other = {{name="Someone Else", reasonIds={"spam"}}}
    -- A Guild Who check always ends with a message, even when its entry is gone.
    check(dropped("Kai Removed", function() guild.entries = other end, function() end, "removed row") == 1 and told == "The Blacklist entry or local match changed. Try again.",
        "a removed row is told so: " .. tostring(told))
    check(dropped("Lia Guildchange", function() scope = "guild-b" end, function() scope = "guild-a" end, "guild change") == 1
        and told == "The Blacklist entry or local match changed. Try again.", "a changed guild is told so: " .. tostring(told))
    -- Ready is needed to ask, not to accept: the entry is still listed in the same guild, so the class is kept.
    check(dropped("Pat Paused", function() status = "unavailable" end, function() status = "ready" end, "guild not ready", nil, true) == 1
        and told == "Class found through Who.", "a guild that paused is still told the result: " .. tostring(told))
    dropped("Max Region", function() config.region = 4 end, function() config.region = 3 end, "region change")
    dropped("Ned Interrupted", function() end, function() end, "another search",
        function() e.C_FriendList.SendWho("Someone Else", 2) end)
    -- A sighting that gives the row a class first also wins over the late Who row.
    tick(); tick()
    listed("Nia Sighted")
    pickGuild("Nia Sighted")
    check(press() == 1 and W.filter, "setup")
    assert(ledger.cacheGuildClass(3, "Nia Sighted", "MAGE", "G-seen", ledger.now()))
    answer("Nia Sighted")
    local entry = cached("Nia Sighted")
    check(entry.class == "MAGE" and entry.guid == "G-seen" and not entry.who, "a sighting during the Who is not replaced by its row")
    check(footer() == L("Who result became unavailable."), "and the row is not announced as found: " .. tostring(footer()))
end

-- A click's Who answer: ready is needed to ask, not to accept. Same guild and still listed (under any spelling of the
-- name) keeps the class and ends on a message; a removed entry ends on a message and caches nothing.
do
    local function asked(name)
        tick(); tick(); W.target = nil
        listed(name)
        pickGuild(name)
        check(press() == 1 and W.filter, name .. ": setup, Who asked")
    end
    asked("Pru Flicker")
    status = "unavailable"; p.Signals.emit("guildChanged")
    answer("Pru Flicker")
    local entry = cached("Pru Flicker")
    check(entry and entry.class == "SHAMAN" and entry.who == true, "a paused guild still caches the answered class")
    check(footer() == L("Class found through Who."), "and the footer says so: " .. tostring(footer()))
    status = "ready"; p.Signals.emit("guildChanged")

    asked("Rob Removed")
    guild.entries = {{name="Someone Else", reasonIds={"spam"}}}
    answer("Rob Removed")
    check(not cached("Rob Removed") and not W.filter, "a removed entry caches nothing")
    check(footer() == L("The Blacklist entry or local match changed. Try again."), "and the footer is not left on the search: " .. tostring(footer()))
    -- The follow-up: the next check on a listed row asks Who again.
    asked("Sal Next")
    check(button(), "a listed classless row still offers the check")
    settleEmpty()

    -- The real flow: the guild signal repaints the page and clears the selection, yet the footer that showed the
    -- search still ends on the message (the visible text, not the callback).
    local gone = L("The Blacklist entry or local match changed. Try again.")
    asked("Rex Repainted")
    guild.entries = {{name="Someone Else", reasonIds={"spam"}}}
    p.Signals.emit("guildChanged")
    check(S.selected == nil, "setup: the repaint cleared the selection")
    answer("Rex Repainted")
    check(not cached("Rex Repainted") and footer() == gone, "a removed entry, repainted: the footer ends on the message: " .. tostring(footer()))
    asked("Sam Scoped")
    scope = "guild-b"; p.Signals.emit("guildChanged")
    answer("Sam Scoped")
    scope = "guild-a"; p.Signals.emit("guildChanged")
    check(not cached("Sam Scoped") and footer() == gone, "a guild change, repainted: the footer ends on the message: " .. tostring(footer()))
    -- Another selected row keeps its footer.
    tick(); tick(); W.target = nil
    listed("Ula Away", "Vin Chosen")
    pickGuild("Ula Away")
    check(press() == 1 and W.filter, "setup: Who asked")
    pickGuild("Vin Chosen")
    local kept = footer()
    guild.entries = {{name="Vin Chosen", reasonIds={"spam"}}}
    answer("Ula Away")
    check(kept == L("Checking Who…") and footer() == L("Manual checks use target, group, guild and Recent Allies.") and footer() ~= gone,
        "another selected row: the answer is not shown on it and the search text is not kept: " .. tostring(footer()))
    -- It never overwrites a notice that is not this check's.
    asked("Tom Shown")
    guild.entries = {{name="Someone Else", reasonIds={"spam"}}}
    p.Signals.emit("guildChanged")
    S.footer:SetText("Another notice")
    answer("Tom Shown")
    check(footer() == "Another notice", "a footer that no longer shows this search is left alone: " .. tostring(footer()))
    S.ResetFooter()

    -- Sending still needs a ready guild: one that pauses while the click reads locally asks no Who, and asks once ready.
    tick(); tick(); W.target = nil
    listed("Ted Pausing")
    pickGuild("Ted Pausing")
    local resolve = A.playerEvidence.resolve
    A.playerEvidence.resolve = function() status = "unavailable" end
    local sent = press()
    A.playerEvidence.resolve = resolve
    check(sent == 0 and not W.filter and footer() == L("The Blacklist entry or local match changed. Try again."),
        "a guild that paused before the send is refused: " .. tostring(footer()))
    status = "ready"; p.Signals.emit("guildChanged")
    tick()
    check(button() and press() == 1 and W.filter, "and ready again asks Who")
    settleEmpty()

    -- A Who answer to the spelling the click sent still finds the row once the list spells it otherwise.
    asked("Liz Casey")
    guild.entries = {{name="Liz casey", reasonIds={"spam"}}}
    answer("Liz Casey")
    entry = cached("Liz Casey")
    check(entry and entry.class == "SHAMAN" and cached("Liz casey") == entry, "a respelled entry keeps the answered class")
    check(footer() == L("Class found through Who."), "and the footer says so: " .. tostring(footer()))
    local spelled = guild.entries[1]
    check(A.whoLookup.requestGuild({membership="guildBlacklist", id=S.selected.id, scope="guild-a", fullName="Liz Casey"}, function() end)
        == "The Blacklist entry or local match changed. Try again.", "the row has its class now: a stale request is refused")
    spelled.class = nil
end

-- Who found a class that nothing stored (a GUID entry of a class this build does not know): not announced as found.
do
    tick(); tick(); W.target = nil
    listed("Tia Newclass")
    local seeded = {class="NEWCLASS", guid="g", at=1}
    e.WhowhoEncounterDB.guildClasses["3:" .. key("Tia Newclass")] = seeded
    pickGuild("Tia Newclass")
    check(button(), "setup: an unknown cached class gives no class, the button shows")
    check(press() == 1 and W.filter, "setup: Who asked")
    answer("Tia Newclass", "MAGE")
    check(footer() ~= L("Class found through Who.") and footer() ~= L("Checking Who…"), "nothing was stored, nothing is announced: " .. tostring(footer()))
    check(cached("Tia Newclass") == seeded and seeded.class == "NEWCLASS" and seeded.guid == "g" and seeded.at == 1, "the cache is unchanged")
    check(button(), "the row still offers the check")
    tick()
    check(press() == 1 and W.filter, "and the follow-up asks Who again")
    settleEmpty()
end

-- A valid empty answer is neutral on every list: no amber.
do
    tick(); tick(); W.target = nil
    listed("Una Nobody")
    pickGuild("Una Nobody")
    check(press() == 1 and W.filter, "setup: Who asked")
    settleEmpty()
    check(footer() == L("No exact Who result."), "the empty answer ends on its message: " .. tostring(footer()))
    check(S.footer.textColor[1] == p.colors.muted[1] and S.footer.textColor[2] == p.colors.muted[2], "Guild: neutral, not amber")
    tick(); tick()
    personal("Vic Nobody")
    pickPersonal("Vic Nobody")
    check(press() == 1 and W.filter, "setup: Who asked for the Personal entry")
    settleEmpty()
    check(footer() == L("No exact Who result.") and S.footer.textColor[1] == p.colors.muted[1] and S.footer.textColor[2] == p.colors.muted[2],
        "Personal: neutral, not amber")
end

-- A Who answer whose chat frames disagree on the class is discarded on every list, a Friend's too.
do
    tick(); tick(); W.target = nil
    S.SetSection("friend")
    local saved = assert(A.save(nil, "friend", "Gwen Frames", ""))
    A.refresh(); S.Refresh(); S.Select(item("Gwen Frames"))
    check(press() == 1 and W.filter, "setup: a Friend check asks Who")
    local line = "[41:Gwen Frames]: Level 41 Tauren Shaman - Stranglethorn Vale"
    local row = {fullName="Gwen Frames", level=41, raceStr="Tauren", classStr="Shaman", area="Stranglethorn Vale", fullGuildName="", filename="SHAMAN"}
    local other = {}
    W.rows = {row}
    assert(chat(line) and chat("1 players total"))
    W.rows = {{fullName="Gwen Frames", level=41, raceStr="Tauren", classStr="Shaman", area="Stranglethorn Vale", fullGuildName="", filename="MAGE"}}
    assert(W.filter(other, "CHAT_MSG_SYSTEM", line))
    W.filter(other, "CHAT_MSG_SYSTEM", "1 players total")
    flush()
    check(not W.filter, "the check ended")
    check(A.targetCheck.attempts[saved.id].message == "No fresh exact Who result.", "the answer is discarded: " .. tostring(A.targetCheck.attempts[saved.id].message))
    local view = item("Gwen Frames")
    check(not view.class and not view.presenceReport, "no class and no presence were stored")
    -- The follow-up: agreeing frames are accepted.
    tick()
    S.Select(item("Gwen Frames"))
    check(press() == 1 and W.filter, "the next check asks Who")
    answer("Gwen Frames")
    check(item("Gwen Frames").class == "SHAMAN", "and agreeing frames give the class")
end

-- A Personal click whose pane went stale (the entry has a class by now) ends on a message and a repaint.
do
    local function stale(name, twin, give)
        tick(); tick(); W.target = nil
        personal(name, "Alliance")
        pickPersonal(name)
        check(button(), name .. ": setup, the offer is shown")
        give(item(name))
        check(not A.whoLookup.canCheckBlacklist(item(name)) and S.checkStatus:IsShown(), name .. ": setup, the pane is stale")
        local sent = press()
        check(sent == 0 and not W.filter, name .. ": nothing is sent")
        check(footer() == L("The Blacklist entry or local match changed. Try again."), name .. ": a message, not silence: " .. tostring(footer()))
        check(not S.checkStatus:IsShown(), name .. ": the pane is repainted, the offer is gone")
        -- The follow-up: a classless entry still asks Who.
        personal(twin); pickPersonal(twin)
        tick()
        check(button() and press() == 1 and W.filter, name .. ": the follow-up asks Who")
        settleEmpty()
    end
    stale("Wes Saved", "Wes Twin", function(row)
        assert(A.store.observeBlacklist(row.id, {region=3, name=row.fullName, guid="G-" .. row.fullName, source="Target", at=100, class="MAGE"}))
        A.refresh()
    end)
    stale("Xia Cached", "Xia Twin", function(row)
        assert(ledger.cacheGuildClass(3, row.fullName, "MAGE", "G-" .. row.fullName, ledger.now()))
        A.refresh()
    end)
end

-- Local evidence needs a GUID: a read without one goes to Who.
do
    tick(); tick()
    listed("Rae Noguid")
    pickGuild("Rae Noguid")
    local resolve = A.playerEvidence.resolve
    A.playerEvidence.resolve = function() return {class="MAGE", validate=function() return true end} end
    local sent = press()
    A.playerEvidence.resolve = resolve
    check(sent == 1 and W.filter and not cached("Rae Noguid"), "a class read without a GUID is not cached: Who is asked")
    settleEmpty()
end

-- A renamed Friend met under the new name gives that Guild row its class (the newest encounter's GUID, as the banner would
-- read it): the button goes and the stale request is refused. The classless row beside it still asks Who.
do
    tick(); tick(); W.target = nil
    assert(A.save(nil, "friend", "Olga Oldname", ""))
    assert(A.observe(item("Olga Oldname"), "G-Olga", "Target", 100, "MAGE", nil, function() return true end))
    listed("Nina Newname", "Zane Zeroclass")
    pickGuild("Nina Newname")
    check(button() and not guildRow("Nina Newname").record.class, "rename: setup, nothing links the new name to the Friend yet")
    local seenId = assert(ledger.start({id=1, guild=true, name="Nina Newname", guid="G-Olga"}, 3, 5000))
    ledger.observe(seenId, true, false, 0, "Durotar", nil, false, false, nil, nil)
    ledger.stop(seenId, 0)
    pickGuild("Nina Newname")
    check(S.selected.class == "MAGE" and not S.checkStatus:IsShown(), "rename: the row has the Friend's class and no button")
    local stale = {membership="guildBlacklist", id=S.selected.id, scope=S.selected.scope, fullName="Nina Newname"}
    local told
    local sent = W.counted(function()
        local returned = A.whoLookup.requestGuild(stale, function(_, message) told = message end)
        told = told or returned
    end)
    check(sent == 0 and not W.filter and told == "The Blacklist entry or local match changed. Try again.",
        "rename: a stale request is refused with a message, nothing is sent: " .. tostring(told))
    pickGuild("Zane Zeroclass")
    check(button() and press() == 1 and W.filter, "rename: the follow-up asks Who for the classless row")
    settleEmpty()
end

-- A Personal or Friend record that gains or loses a class repaints the open Guild page: the row colour and the button
-- follow. Each case goes through the real emitter, never a hand-sent signal.
do
    local function coloured(name) return guildRow(name).name.textColor[1] ~= p.colors.text[1] end
    local repaints = 0
    local refresh = S.Refresh
    S.Refresh = function(...) repaints = repaints + 1; return refresh(...) end
    local function counting(act) local before = repaints; act(); return repaints - before end
    local function repainted(name, label, gain)
        tick(); tick(); W.target = nil
        listed(name, "Zoe Neighbour")
        pickGuild(name)
        check(button() and not coloured(name), label .. ": setup, a classless row offers Check class")
        check(counting(gain) == 1, label .. ": one repaint")
        check(coloured(name) and S.selected.class == "MAGE" and not S.checkStatus:IsShown(), label .. ": colour and button follow")
        check(not coloured("Zoe Neighbour"), label .. ": another row is untouched")
        -- The guard and the follow-up: the stale click is refused, and another classless row still asks Who.
        local sent = W.counted(function() check(A.whoLookup.requestGuild(S.selected, function() end) ==
            "The Blacklist entry or local match changed. Try again.", label .. ": a request on the classed row is refused") end)
        check(sent == 0 and not W.filter, label .. ": nothing is sent")
        pickGuild("Zoe Neighbour")
        check(button() and press() == 1 and W.filter, label .. ": the follow-up asks Who for the classless row")
        settleEmpty()
    end
    local pers = personal("Rhea Repaint")
    repainted("Rhea Repaint", "Personal evidence", function()
        assert(A.publishPlayerEvidence({source="chat", name="Rhea Repaint", guid="G-Rhea", region=3, class="MAGE", at=100}))
    end)
    local friend = assert(A.save(nil, "friend", "Finn Repaint", ""))
    repainted("Finn Repaint", "Friend observe", function()
        assert(A.observe(item("Finn Repaint"), "G-Finn", "Target", 100, "MAGE", nil, function() return true end))
    end)
    -- Deleting the entry that gave the class takes it away again.
    tick(); tick()
    local gone = personal("Dax Deleted")
    assert(A.store.observeBlacklist(gone.id, {region=3, name="Dax Deleted", guid="G-Dax", source="Target", at=100, class="MAGE"}))
    A.refresh()
    listed("Dax Deleted")
    pickGuild("Dax Deleted")
    check(coloured("Dax Deleted") and not button(), "delete: setup, the personal class colours the row")
    check(counting(function() assert(A.delete(item("Dax Deleted"))) end) == 1, "delete: one repaint")
    check(not coloured("Dax Deleted") and button(), "delete: the row is plain and offers Check class again")

    -- Nothing that changes no class repaints: a roster refresh, and any signal on another page.
    check(counting(function() A.refresh(); A.refresh() end) == 0, "an unchanged Guild page is not repainted by a roster refresh")
    S.SetSection("friend")
    check(counting(function() p.Signals.emit("friendsChanged") end) == 1, "a signal on the Friends page repaints it once")
    check(counting(function() p.Signals.emit("blacklistMetadataChanged"); A.refresh() end) == 0, "and the other signals not at all")
    local built, records = 0, p.GuildBlacklistActions.records
    p.GuildBlacklistActions.records = function(...) built = built + 1; return records(...) end
    p.Signals.emit("friendsChanged"); p.Signals.emit("blacklistMetadataChanged"); A.refresh()
    p.GuildBlacklistActions.records = records
    check(built == 0, "off the Guild page no Guild rows are built")
    S.SetSection("blacklist")
    check(counting(function() p.Signals.emit("friendsChanged"); A.refresh() end) == 0, "the Personal page is not repainted by a Friend signal")

    -- A Guild add with also Personal while the page is open: the entry that gains a class mid-save repaints once,
    -- the save still completes, and the lookup still runs inside the click.
    tick(); tick()
    listed("Una Already")
    S.nav.guildBlacklist:Click(); S.addButton:Click()
    W.form.formName:SetText("Una Already"); W.form.reasonOptions.other:Click(); W.form.guildShare:Click()
    nearby("Una Already", "MAGE")
    local adds = #guild.adds
    check(counting(function() W.form.formSave:Click() end) == 1, "also Personal: one repaint")
    check(not W.form.form:IsShown() and #guild.adds == adds + 1 and A.store.find(3, "Una Already").membership == "blacklist",
        "also Personal: the form closed, the Guild list and the Personal entry both saved")
    check(item("Una Already").blacklistSavedClass == "MAGE" and coloured("Una Already"), "also Personal: the row shows the class read in the click")
    W.target = nil

    -- A hidden window repaints nothing and builds no rows. Opening it shows the class; so does a repaint made while
    -- hidden, which must also count as the last paint.
    local function evidence(name, guid)
        assert(A.publishPlayerEvidence({source="chat", name=name, guid=guid, region=3, class="MAGE", at=100}))
    end
    local function hiddenChange(name, guid)
        tick(); tick()
        personal(name)
        listed(name)
        pickGuild(name)
        S.window:Hide()
        local rebuilt, rows = 0, p.GuildBlacklistActions.records
        p.GuildBlacklistActions.records = function(...) rebuilt = rebuilt + 1; return rows(...) end
        local n = counting(function() evidence(name, guid) end)
        p.GuildBlacklistActions.records = rows
        check(n == 0 and rebuilt == 0, name .. ": hidden, nothing is rebuilt or painted")
    end
    hiddenChange("Hal Hidden", "G-Hal")
    S.Open()
    check(coloured("Hal Hidden") and not S.checkStatus:IsShown(), "a window opened after the change shows the class")
    hiddenChange("Ida Hidden", "G-Ida")
    S.Refresh()
    S.window:Show()
    check(counting(function() A.refresh() end) == 0 and coloured("Ida Hidden"), "a paint made while hidden is the last paint")
    S.Open()
    -- Opening an already shown window repaints too: the reopen sync is the other repaint and does not run then.
    tick(); tick()
    local quiet = personal("Mel Quiet")
    listed("Mel Quiet")
    pickGuild("Mel Quiet")
    assert(A.store.observeBlacklist(quiet.id, {region=3, name="Mel Quiet", guid="G-Mel", source="Target", at=100, class="MAGE"}))
    check(not coloured("Mel Quiet"), "setup: a change with no signal leaves the page stale")
    S.Open()
    check(coloured("Mel Quiet"), "opening a shown window repaints the Guild page")

    -- records() re-enters a newer paint: the outer call drops its older rows and paints nothing more.
    tick(); tick()
    local late = personal("Lou Late")
    listed("Lou Late")
    pickGuild("Lou Late")
    local fired, rows = false, p.GuildBlacklistActions.records
    p.GuildBlacklistActions.records = function(...)
        local old = table.pack(rows(...))
        if not fired then
            fired = true
            assert(A.store.observeBlacklist(late.id, {region=3, name="Lou Late", guid="G-Lou", source="Target", at=100, class="MAGE"}))
            S.Refresh()
        end
        return table.unpack(old, 1, old.n)
    end
    check(counting(function() S.RefreshGuildClasses() end) == 1 and fired, "a re-entered paint is the only one")
    p.GuildBlacklistActions.records = rows
    check(coloured("Lou Late") and counting(function() A.refresh() end) == 0, "and its rows stay the last paint")

    -- records() hides the window: the outer call paints nothing, and opening it later shows the class.
    tick(); tick()
    local shy = personal("Sue Shy")
    listed("Sue Shy")
    pickGuild("Sue Shy")
    assert(A.store.observeBlacklist(shy.id, {region=3, name="Sue Shy", guid="G-Sue", source="Target", at=100, class="MAGE"}))
    local read = p.GuildBlacklistActions.records
    p.GuildBlacklistActions.records = function(...)
        local out = table.pack(read(...))
        S.window:Hide()
        return table.unpack(out, 1, out.n)
    end
    check(counting(function() S.RefreshGuildClasses() end) == 0, "a window hidden while the rows are read is not repainted")
    p.GuildBlacklistActions.records = read
    S.Open()
    check(coloured("Sue Shy"), "and opening it shows the class")
    S.Refresh = refresh
end

-- One resolver (EncounterLedger.guildRowClass): a Personal entry that is also Guild-listed shows the class the Guild row
-- shows, in the row, the detail, the banner and the Check class offer. Nothing is written back to the saved entry.
do
    local function sharedFor(region)
        return function(name)
            for _, entry in ipairs(guild.entries) do
                if key(entry.name) == key(name) then return "guild-a:" .. key(name), "", {}, entry.class end
            end
        end
    end
    local originalLookup = p.GuildBlacklist.bannerLookup
    p.GuildBlacklist.bannerLookup = sharedFor
    local function coloured(frame) return frame.name.textColor[1] ~= p.colors.text[1] end
    local R = p.BlacklistSightingRead
    local name, guid = "Quill Ranked", "G-Quill"
    tick(); tick(); W.target = nil
    local pers = personal(name)
    assert(A.store.observeWho(pers.id, 3, name, 100, "WARRIOR"))
    A.refresh()
    check(item(name).blacklistWhoClass == "WARRIOR" and not A.whoLookup.canCheckBlacklist(item(name)), "a saved Who class alone shows and hides the offer")
    listed(name)
    guild.entries[1].class = "MAGE"
    p.Signals.emit("guildChanged")
    check(item(name).blacklistWhoClass == "WARRIOR", "the player's own saved Who class outranks the shared class on the Personal item")
    check(ledger.guildRowClass(3, name, "MAGE") == "MAGE", "while the Guild row keeps the shared class above Who")
    assert(ledger.cacheGuildClass(3, name, "PRIEST", guid, ledger.now()))
    p.Signals.emit("guildClassChanged")
    local personalItem = item(name)
    check(personalItem.blacklistWhoClass == "PRIEST" and p.RosterModel.DisplayClass(personalItem, true) == "PRIEST",
        "and the cached unit read outranks both (shared stays below it)")
    check(personalItem.blacklistSavedClass == nil and A.store.get(pers.id).lastKnown == nil, "nothing is written to the saved entry")
    check(not A.whoLookup.canCheckBlacklist(personalItem), "no Check class offer once a source has a class")
    check(R.savedSighting(A.store, 3, name, guid, p.GuildBlacklist.bannerLookup(3)).hint == "PRIEST", "the Personal banner falls back to it")
    pickPersonal(name)
    check(coloured(S.rows[1]) and not S.checkStatus:IsShown() and S.selected.blacklistWhoClass == "PRIEST", "Personal row and detail agree")
    pickGuild(name)
    check(coloured(guildRow(name)) and S.selected.class == "PRIEST" and not S.checkStatus:IsShown(), "and the Guild row agrees")
    -- The guard and the follow-up: a request for a Personal row that has a class is refused, a classless one still asks.
    local sent = W.counted(function() check(A.whoLookup.requestBlacklist(item(name), function() end) ==
        "The Blacklist entry or local match changed. Try again.", "a request for a classed Personal row is refused") end)
    check(sent == 0 and not W.filter, "nothing is sent")
    personal("Fel Classless")
    pickPersonal("Fel Classless")
    check(button() and press() == 1 and W.filter, "a classless Personal row still asks Who")
    settleEmpty()

    -- A class the Guild page reads locally reaches the Personal entry of the same player, which stops offering the check.
    tick(); tick()
    local linked = personal("Gus Linked")
    listed("Gus Linked")
    pickGuild("Gus Linked")
    W.target = {name="Gus Linked", guid="Player-3-0000C3D4", class="MAGE", className="Mage", faction="Alliance"}
    check(press() == 0 and footer() == L("Class found locally."), "the Guild page reads the class locally: " .. tostring(footer()))
    W.target = nil
    check(item("Gus Linked").blacklistWhoClass == "MAGE" and not A.whoLookup.canCheckBlacklist(item("Gus Linked")),
        "the Personal entry of that player takes it")

    -- A cached class of another GUID is another player: a Personal entry with a known GUID takes the cache of its own only.
    tick(); tick()
    assert(A.store.add({fullName="Hank Guided", region=3, guid="G2", identityState="resolved", membership="blacklist",
        reasonIds={"other"}, note=""}, 100))
    A.refresh()
    assert(ledger.cacheGuildClass(3, "Hank Guided", "PRIEST", "G1", ledger.now()))
    p.Signals.emit("guildClassChanged")
    check(item("Hank Guided").blacklistWhoClass == nil and A.whoLookup.canCheckBlacklist(item("Hank Guided")),
        "the cache of another GUID gives a Personal entry nothing")
    assert(ledger.cacheGuildClass(3, "Hank Guided", "PRIEST", "G2", ledger.now() + 1))
    p.Signals.emit("guildClassChanged")
    check(item("Hank Guided").blacklistWhoClass == "PRIEST", "and the cache of its own GUID is taken")

    -- A shown Personal page recolours on both signals without a new pick.
    local function personalRow(name)
        for _, row in ipairs(S.rows) do
            if row.record and row.record.fullName == name and row:IsVisible() then return row end
        end
    end
    tick(); tick()
    personal("Pat Shared"); personal("Pat Cached")
    S.SetSection("blacklist"); S.searchBox:SetText("Pat"); S.Refresh()
    local plain = {shared=personalRow("Pat Shared").name.textColor[1], cached=personalRow("Pat Cached").name.textColor[1]}
    check(plain.shared ~= .5 and plain.cached ~= .5, "setup: both rows have the no-class colour")
    guild.entries = {{name="Pat Shared", reasonIds={"spam"}, class="MAGE"}}
    p.Signals.emit("guildChanged")
    check(personalRow("Pat Shared").name.textColor[1] == .5, "a shared class recolours the shown Personal row on guildChanged")
    assert(ledger.cacheGuildClass(3, "Pat Cached", "MAGE", "G-Pat", ledger.now()))
    p.Signals.emit("guildClassChanged")
    check(personalRow("Pat Cached").name.textColor[1] == .5, "a cached class recolours it on guildClassChanged")
    -- Cost: a signal that changes no Personal class repaints nothing, and with no classless Blacklist entry it rebuilds nothing.
    local paints, paint = 0, S.Refresh
    S.Refresh = function(...) paints = paints + 1; return paint(...) end
    p.Signals.emit("guildChanged"); p.Signals.emit("guildClassChanged")
    S.Refresh = paint
    check(paints == 0, "an unchanged Personal page is not repainted by the guild signals")
    local records, rebuilds, rebuild = A.records, 0, A.refresh
    A.records = {}
    A.refresh = function(...) rebuilds = rebuilds + 1; return rebuild(...) end
    p.Signals.emit("guildChanged"); p.Signals.emit("guildClassChanged")
    A.records, A.refresh = records, rebuild
    check(rebuilds == 0, "with no classless Blacklist entry the roster is not rebuilt")
    S.searchBox:SetText("")
    p.GuildBlacklist.bannerLookup = originalLookup
end

-- Cache rules: sighting over Who, Who never over a GUID entry, ranking below the shared class.
do
    local now = ledger.now()
    check(ledger.cacheGuildClass(3, "Pia Rules", "SHAMAN", nil, now) == true, "a Who row is cached")
    check(select(3, ledger.guildClass(3, "Pia Rules")) == true, "and read back as a Who class")
    check(ledger.guildRowClass(3, "Pia Rules", nil) == "SHAMAN", "alone it shows")
    check(ledger.guildRowClass(3, "Pia Rules", "WARLOCK") == "WARLOCK", "below the shared class")
    check(ledger.cacheGuildClass(3, "Pia Rules", "PRIEST", nil, now + 1) == true and ledger.guildClass(3, "Pia Rules") == "PRIEST",
        "a later Who row replaces it")
    check(ledger.cacheGuildClass(3, "Same Class", "MAGE", nil, now) == true and ledger.cacheGuildClass(3, "Same Class", "MAGE", "G-2", now + 1) == true,
        "a unit read replaces a Who class even when the class is the same")
    check(ledger.cacheGuildClass(3, "Pia Rules", "MAGE", "G-1", now + 2) == true, "a unit read replaces a Who class")
    check(ledger.cacheGuildClass(3, "Pia Rules", "MAGE", "G-1", now + 2) == false, "the same class and GUID again changes nothing")
    check(ledger.cacheGuildClass(3, "Pia Rules", "MAGE", "G-9", now + 2) == true and cached("Pia Rules").guid == "G-9",
        "the same class under a new GUID is a change")
    check(ledger.cacheGuildClass(3, "Pia Rules", "MAGE", "G-1", now + 2) == true and cached("Pia Rules").guid == "G-1", "and back")
    local entry = cached("Pia Rules")
    check(entry.guid == "G-1" and entry.who == nil and entry.class == "MAGE", "and clears the mark")
    check(ledger.guildRowClass(3, "Pia Rules", "WARLOCK") == "MAGE", "above the shared class then")
    check(ledger.cacheGuildClass(3, "Pia Rules", "SHAMAN", nil, now + 3) == false and cached("Pia Rules").class == "MAGE",
        "a Who row never replaces an entry with a GUID")
    check(ledger.cacheGuildClass(3, "Solo", "SHAMAN", nil, now) == nil and ledger.cacheGuildClass(3, "Pia Rules", "BOGUS", nil, now) == nil
        and ledger.cacheGuildClass(3, "Pia Rules", "MAGE", "", now) == nil and ledger.cacheGuildClass(3, "Pia Rules", "MAGE", "G-1", nil) == nil,
        "one-part names, unknown classes, empty GUIDs and a missing time are refused")
    -- The same through a sighting: the ledger's own write replaces a Who entry.
    check(ledger.cacheGuildClass(3, "Quin Sighted", "SHAMAN", nil, now))
    local id = assert(ledger.start({id=1, guild=true, name="Quin Sighted", guid="G-q"}, 3, now))
    ledger.observe(id, true, false, 0, "Durotar", nil, false, false, "ROGUE", nil)
    ledger.stop(id, 0)
    entry = cached("Quin Sighted")
    check(entry.class == "ROGUE" and entry.guid == "G-q" and entry.who == nil, "a sighting replaces a Who entry")
end

-- Load rules: a GUID-less entry is kept only when it is a Who entry; an older build keeps the key.
do
    local now = 5000
    local saved = {version=1, nextId=1, regions={}, guildClasses={
        ["3:who ok"]={class="MAGE", who=true, at=now},
        ["3:no guid"]={class="MAGE", at=now},
        ["3:who false"]={class="MAGE", who=false, at=now},
        ["3:who guid"]={class="MAGE", who=true, guid="G", at=now},
    }}
    ledger.init(saved)
    local kept = {}
    for k in pairs(saved.guildClasses) do kept[#kept + 1] = k end
    table.sort(kept)
    check(table.concat(kept, "|") == "3:who guid|3:who ok", "only Who entries may lack a GUID: " .. table.concat(kept, "|"))
    check(ledger.guildClass(3, "Who Ok") == "MAGE" and select(3, ledger.guildClass(3, "Who Ok")), "a loaded Who entry reads back")
    -- A kept entry with both a GUID and the Who mark is healed by a unit read of the same GUID and class.
    check(select(3, ledger.guildClass(3, "Who Guid")) == true and saved.guildClasses["3:who guid"].guid == "G", "setup: a GUID entry marked Who")
    check(ledger.cacheGuildClass(3, "Who Guid", "MAGE", "G", now) == true and saved.guildClasses["3:who guid"].who == nil
        and select(3, ledger.guildClass(3, "Who Guid")) == false, "the same GUID and class clears the stray mark")
    check(ledger.cacheGuildClass(3, "Who Guid", "MAGE", "G", now) == false, "and then changes nothing")
    local T = dofile(root .. "/tests/addon/banner_support.lua")(root)
    local legacy = T.legacyLoad(p, T.deepCopy(saved))
    check(legacy and legacy.guildClasses["3:who ok"].who == true, "an older build keeps the Who entry")
end

-- Personal row: the same button runs the existing Personal lookup.
do
    tick(); tick(); W.target = nil
    local entry = personal("Rex Personal")
    pickPersonal("Rex Personal")
    local sent, lost = press()
    check(sent == 1 and lost == 0 and sends[#sends].name == q("Rex Personal") and W.filter, "one Who in the click, none lost")
    check(footer() == L("Checking Who…"), "the footer shows the search")
    answer("Rex Personal")
    check(item("Rex Personal").blacklistWhoClass == "SHAMAN" and footer() == L("Class found through Who."),
        "the class reaches the Personal row")
    check(not S.checkStatus:IsShown(), "and the button is gone")

    tick(); tick()
    personal("Sia Nearby")
    pickPersonal("Sia Nearby")
    nearby("Sia Nearby", "MAGE")
    sent = press()
    check(sent == 0 and item("Sia Nearby").blacklistSavedClass == "MAGE" and footer() == L("Class found locally."),
        "a targeted player is read locally: no Who")
    W.target = nil

    tick(); tick()
    personal("Tom Combat")
    pickPersonal("Tom Combat")
    e.InCombatLockdown = function() return true end
    sent = press()
    check(sent == 0 and not W.filter and footer() == L("Who is unavailable during combat."), "combat: no Who")
    e.InCombatLockdown = function() return false end
    sent = press()
    check(sent == 1 and W.filter, "and the follow-up asks Who")
    settleEmpty()
end

-- An opposite-faction Personal entry says what the click can do, as a Friend does: Who is refused, the nearby read is not.
do
    local localOnly = L("Who can't look up this player from your faction. Target them to check what's visible.")
    local function tip() S.checkStatus.scripts.OnEnter(S.checkStatus); return tips[#tips] end
    tick(); tick(); W.target = nil
    personal("Hal Horde", "Horde")
    pickPersonal("Hal Horde")
    check(button() and tip() == localOnly, "an other-faction Personal entry names the local-only check: " .. tostring(tips[#tips]))
    local sent, lost = press()
    check(sent == 0 and lost == 0 and not W.filter and footer() == L("Who unavailable for the other faction."),
        "nobody nearby: the click ends on the other-faction message: " .. tostring(footer()))
    check(button(), "and the entry still offers the check")
    nearby("Hal Horde", "MAGE")
    W.target.faction = "Horde"
    sent = press()
    check(sent == 0 and footer() == L("Class found locally.") and item("Hal Horde").blacklistSavedClass == "MAGE",
        "the follow-up: a player nearby is read locally: " .. tostring(footer()))
    W.target = nil
    -- The same faction, or none known, keeps the plain label; so does a Guild row.
    personal("Sam Same", "Alliance")
    pickPersonal("Sam Same")
    check(tip() == "Check class", "a same-faction entry keeps Check class: " .. tostring(tips[#tips]))
    personal("Nia Nofaction")
    pickPersonal("Nia Nofaction")
    check(tip() == "Check class", "an entry with no known faction keeps Check class")
    W.playerFaction = "Horde"
    A.refresh(); pickPersonal("Hal Horde")
    check(tip() == "Check class", "faction follows the player: Horde sees its own as plain")
    W.playerFaction = "Alliance"
    A.refresh()
    listed("Gus Guild")
    pickGuild("Gus Guild")
    check(tip() == "Check class", "a Guild row, which carries no faction, keeps Check class")
end

-- The footer never keeps a finished check's progress: an answer that cannot be painted resets it.
do
    local progress = L("Checking Who…")
    local function asked(name)
        tick(); tick(); W.target = nil
        listed(name)
        pickGuild(name)
        check(press() == 1 and W.filter and footer() == progress, name .. ": setup, Who asked")
    end
    asked("Wyn Elsewhere")
    S.SetSection("friend")
    answer("Wyn Elsewhere")
    check(cached("Wyn Elsewhere"), "another page: the class is still cached")
    pickGuild("Wyn Elsewhere")
    check(footer() ~= progress, "another page: back on the Guild page the footer is not the search: " .. tostring(footer()))
    check(S.selected.class == "SHAMAN" and not S.checkStatus:IsShown(), "and the row shows the class")
    asked("Xia Hidden")
    S.window:Hide()
    answer("Xia Hidden")
    S.Open()
    check(cached("Xia Hidden") and footer() == L("Manual checks use target, group, guild and Recent Allies."),
        "a hidden window: reopened, the footer is the default, not the search: " .. tostring(footer()))
    -- A notice that is not this check's stays; the follow-up shows a result when the window is open.
    asked("Yul Notice")
    S.footer:SetText("Another notice")
    S.SetSection("friend")
    answer("Yul Notice")
    check(footer() == "Another notice", "a foreign footer text is left alone: " .. tostring(footer()))
    S.ResetFooter()
    asked("Zed Visible")
    answer("Zed Visible")
    check(footer() == L("Class found through Who."), "an open window still shows the result: " .. tostring(footer()))
end

-- A Personal entry deleted during its check: the visible footer says so, and nothing is written.
do
    local gone = L("The Blacklist entry or local match changed. Try again.")
    local function deleted(name, end_)
        tick(); tick(); W.target = nil
        personal(name)
        pickPersonal(name)
        check(press() == 1 and W.filter and footer() == L("Checking Who…"), name .. ": setup, Who asked")
        assert(A.delete(item(name)))
        S.Select(nil) -- what RosterDelete does with the selected row
        check(S.selected == nil and footer() == L("Checking Who…"), name .. ": setup, repainted, selection cleared")
        end_(name)
        check(footer() == gone, name .. ": the footer ends on the message: " .. tostring(footer()))
        check(not A.store.find(3, name) and not W.filter and not A.whoLookup.hasReports() and not item(name),
            name .. ": nothing was written, no report kept")
    end
    deleted("Ona Deleted", function(name) answer(name) end)
    deleted("Pim Timeout", function()
        for _, handle in ipairs(W.timers) do if not handle.cancelled and handle.callback then pcall(handle.callback) end end
    end)
    -- The follow-up: another Personal entry asks Who as usual.
    tick(); tick()
    personal("Qui Next")
    pickPersonal("Qui Next")
    check(button() and press() == 1 and W.filter, "the next Personal check asks Who")
    settleEmpty()
end

-- Nothing reaches guildmates: a Who class in the cache changes no packet and no shared row.
do
    local T = dofile(root .. "/tests/addon/guild_sync_support.lua")(root)
    local b = T.bus()
    local c = b:client("Who Sender")
    b:advance(5)
    local row = T.add(c, "Listed Subject", nil)
    T.check(T.share(c, row, (c.g.context())) == "shared", "setup: a classless row is shared")
    b:advance(5)
    local before, packets = T.rows(c)["Listed Subject"], #b.packets
    T.check(c.a.encounterLedger.cacheGuildClass(3, "Listed Subject", "SHAMAN", nil, c.e.GetServerTime()) == true, "setup: cached")
    b:advance(60)
    local after = T.rows(c)["Listed Subject"]
    T.check(#b.packets == packets and after.class == nil and after.rev == before.rev, "a Who class sends no packet and keeps the shared row")
    cases = cases + T.count()
end

p.ShowTooltip = showTip
assert(s.forbiddenCalls == 0)
print(("RESULT check_class_button %d passed in simulation"):format(cases))
