-- Every Save click that leaves a resolved Friend or Blacklist entry without a class looks it up (local reads, then Who)
-- inside the click, from the entry's state alone; a save made by code sends no Who. Simulated widgets and Who; these
-- cases do not establish in-game behavior.
local root = arg[1] or "."
local W = dofile(root .. "/tests/addon/who_click_support.lua")(root)
local config, p, s, e, sends, timers = W.config, W.p, W.s, W.e, W.sends, W.timers
local A, S, form, guild = W.A, W.S, W.form, W.guild
local flush, chat, answer, q, tick, record, item, nearby, counted = W.flush, W.chat, W.answer, W.q, W.tick, W.record, W.item, W.nearby, W.counted
local cases = 0

local function typed(section, name)
    S.SetSection(section); S.addButton:Click(); form.formName:SetText(name)
    if section == "blacklist" then form.reasonOptions.other:Click() end
    return counted(function() form.formSave:Click() end)
end
local function fromMenu(section)
    local buttons = {}
    W.menu(nil, {CreateButton=function(_, caption, action) buttons[caption] = action end}, {unit="target"})
    buttons[p.L(section == "blacklist" and "WhoWho: Add to Blacklist" or "WhoWho: Add to Friends")]()
end

-- Ends the pending Who with no row: the entry stays classless.
local function settleEmpty()
    W.rows = {}
    assert(chat("0 players total")); flush()
    assert(not W.filter)
end
-- One Who inside the click for name, none lost to the hardware-event rule.
local function asksOnce(name, label, act)
    local sent, lost = counted(act)
    assert(sent == 1 and lost == 0 and sends[#sends].name == q(name) and W.filter, label)
end
local function captureErrors()
    local errs = {}
    s.errorHandler = function(err) errs[#errs+1] = tostring(err) end
    return errs
end

-- Guild page "also personal": the new classless personal entry looks its class up inside the click.
do
    cases = cases + 1
    tick(); W.target = nil
    S.nav.guildBlacklist:Click(); S.addButton:Click()
    form.formName:SetText("Pia Guildboth"); form.reasonOptions.other:Click(); form.guildShare:Click()
    asksOnce("Pia Guildboth", "the personal entry of a Guild add asks Who in the click", function() form.formSave:Click() end)
    assert(not form.form:IsShown() and record("Pia Guildboth").membership == "blacklist" and guild.adds[#guild.adds].name == "Pia Guildboth")
    answer("Pia Guildboth")
    assert(item("Pia Guildboth").blacklistWhoClass == "SHAMAN", "the Who class lands on the personal entry")

end

do
    cases = cases + 1
    -- Existing but classless: looked up like a new one.
    tick()
    assert(A.save(nil, "blacklist", "Quin Existing", "", nil, {"other"}))
    S.nav.guildBlacklist:Click(); S.addButton:Click()
    form.formName:SetText("Quin Existing"); form.reasonOptions.other:Click(); form.guildShare:Click()
    asksOnce("Quin Existing", "an existing classless personal entry is looked up too", function() form.formSave:Click() end)
    settleEmpty()

end

do
    cases = cases + 1
    -- The guild side fails after the personal entry was saved: the form stays and the lookup still ran.
    tick()
    local add = p.GuildBlacklist.add
    p.GuildBlacklist.add = function() return "limit" end
    S.nav.guildBlacklist:Click(); S.addButton:Click()
    form.formName:SetText("Rina Failing"); form.reasonOptions.other:Click(); form.guildShare:Click()
    asksOnce("Rina Failing", "a failed guild add keeps the personal lookup", function() form.formSave:Click() end)
    assert(form.form:IsShown() and record("Rina Failing"))
    p.GuildBlacklist.add = add
    form.formCancel:Click()
    settleEmpty()
end

-- A player-menu add whose name was retyped has no evidence for the new name: it looks up like any typed add.
do
    cases = cases + 1
    tick(); nearby("Sven Menu", "MAGE")
    S.SetSection("blacklist")
    fromMenu("blacklist"); assert(form.form:IsShown())
    form.formName:SetText("Rune Retyped"); form.reasonOptions.other:Click()
    asksOnce("Rune Retyped", "a retyped Blacklist menu add asks Who", function() form.formSave:Click() end)
    assert(record("Rune Retyped").lastKnown == nil, "the menu's class is not given to another name")
    answer("Rune Retyped")
    assert(item("Rune Retyped").blacklistWhoClass == "SHAMAN")

end

do
    cases = cases + 1
    tick(); S.SetSection("friend")
    fromMenu("friend"); assert(form.form:IsShown())
    form.formName:SetText("Rune Friend")
    asksOnce("Rune Friend", "a retyped Friend menu add asks Who", function() form.formSave:Click() end)
    answer("Rune Friend")
    assert(item("Rune Friend").class == "SHAMAN" and record("Rune Friend").lastKnown == nil)
    W.target = nil
end

-- A menu add whose class could not be read (the local read fails) falls through to Who, Friend and Blacklist.
-- The unit is gone again by the click, as when the target changes while the form is open; a unit still in view
-- would be a fresh sighting, which skips Who.
do
    cases = cases + 1
    tick()
    W.target = {name="Tess Unreadable", guid="G-Tess", faction="Alliance"} -- no class token
    S.SetSection("friend")
    fromMenu("friend"); W.target = nil
    asksOnce("Tess Unreadable", "a menu Friend without a readable class asks Who", function() form.formSave:Click() end)
    answer("Tess Unreadable")
    assert(item("Tess Unreadable").class == "SHAMAN")

end

do
    cases = cases + 1
    tick(); W.target = {name="Ugo Unreadable", guid="G-Ugo", faction="Alliance"}
    S.SetSection("blacklist")
    fromMenu("blacklist"); W.target = nil; form.reasonOptions.other:Click()
    asksOnce("Ugo Unreadable", "a menu Blacklist entry without a readable class asks Who",
        function() form.formSave:Click() end)
    answer("Ugo Unreadable")
    assert(item("Ugo Unreadable").blacklistWhoClass == "SHAMAN")
    W.target = nil
end

-- No evidence at all (the shell add flow with just a name), and a Group pane add with no recorded class: Blacklist asks Who.
do
    cases = cases + 1
    tick(); W.target = nil
    S.OpenPlayerAdd("blacklist", "Vera Plain"); form.reasonOptions.other:Click()
    asksOnce("Vera Plain", "an add with a name only asks Who", function() form.formSave:Click() end)
    settleEmpty()

end

do
    cases = cases + 1
    tick()
    S.OpenPlayerAdd("blacklist", "Wade Grouped", {region=3, name="Wade Grouped", guid="Player-1-00009902",
        source="Player menu", at=config.time, faction="Alliance"})
    form.reasonOptions.other:Click()
    asksOnce("Wade Grouped", "a Group pane Add to Blacklist without a class asks Who", function() form.formSave:Click() end)
    answer("Wade Grouped")
    assert(item("Wade Grouped").blacklistWhoClass == "SHAMAN")
end

-- Edit and move of a classless entry: any Save click that leaves it classless looks it up.
do
    cases = cases + 1
    tick(); W.target = nil
    typed("friend", "Xena Plain"); settleEmpty()
    assert(item("Xena Plain").class == nil)
    S.SetSection("friend"); S.Select(item("Xena Plain"))
    tick()
    asksOnce("Xena Plain", "editing a classless Friend asks Who", function()
        S.editButton:Click(); form.formNote:SetText("Edited"); form.formSave:Click()
    end)
    settleEmpty()

    tick()
    S.Select(item("Xena Plain"))
    asksOnce("Xena Plain", "moving a classless Friend to the Blacklist asks Who", function()
        S.moveButton:Click(); form.reasonOptions.other:Click(); form.formSave:Click()
    end)
    assert(record("Xena Plain").membership == "blacklist" and not form.form:IsShown())
    settleEmpty()

    -- The move back is its own click on the toolbar button (it hides nothing): a classless Friend is looked up.
    tick()
    S.SetSection("blacklist"); S.Select(item("Xena Plain"))
    asksOnce("Xena Plain", "moving a classless entry back to Friends asks Who", function() S.moveButton:Click() end)
    assert(record("Xena Plain").membership == "friend")
    settleEmpty()
end

-- A Friend that already has its class keeps the local-only status check its add always ran (same attempt, same
-- detail text, no Who): typed add with the player in view, and a player-menu quick add.
do
    cases = cases + 1
    tick(); nearby("Cora Classed", "MAGE")
    local sent = typed("friend", "Cora Classed")
    local attempt = A.targetCheck.attempts[record("Cora Classed").id]
    assert(sent == 0 and attempt and attempt.message == "Target observed." and attempt.warning == false and attempt.observed == true,
        "a classed typed Friend gets the same check attempt as before")
    assert(S.detail.attempt:GetText() == "You targeted them." and S.detail.current:GetText() == "Seen online"
        and item("Cora Classed").class == "MAGE", "and shows it in the detail")

    tick(); nearby("Dino Classed", "PRIEST")
    S.SetSection("friend")
    sent = counted(function() fromMenu("friend"); form.formSave:Click() end)
    attempt = A.targetCheck.attempts[record("Dino Classed").id]
    assert(sent == 0 and attempt and attempt.message == "Target observed." and attempt.observed == true,
        "a classed menu Friend gets the local check as before")
    assert(S.detail.attempt:GetText() == "You targeted them." and item("Dino Classed").class == "PRIEST")

    -- An edit or a move ran no check then and runs none now.
    tick()
    S.Select(item("Cora Classed"))
    local before = A.targetCheck.attempts[record("Cora Classed").id]
    sent = counted(function() S.editButton:Click(); form.formNote:SetText("Edited"); form.formSave:Click() end)
    assert(sent == 0 and A.targetCheck.attempts[record("Cora Classed").id] == before, "editing a classed Friend runs no check")
    W.target = nil
end

-- Existing and already classed: the Guild add leaves the personal entry alone and asks nothing.
do
    cases = cases + 1
    tick(); nearby("Ines Classed", "MAGE")
    typed("blacklist", "Ines Classed"); W.target = nil
    local before = record("Ines Classed")
    assert(before.lastKnown.class.value == "MAGE")
    S.nav.guildBlacklist:Click(); S.addButton:Click()
    form.formName:SetText("Ines Classed"); form.reasonOptions.other:Click(); form.guildShare:Click()
    local adds = #guild.adds
    local sent = counted(function() form.formSave:Click() end)
    assert(sent == 0 and not W.filter and #guild.adds == adds + 1 and record("Ines Classed").updatedAt == before.updatedAt
        and record("Ines Classed").lastKnown.class.value == "MAGE", "a classed personal entry is left alone")
end

-- D1 B: a Guild add with a Personal entry hands that entry to the add after its local lookup, so a GUID-checked class
-- reaches the guild; a Who class, or none, does not. The backend's own gate is pinned in guild_class_share_spec.
local function guildAdd(name)
    S.nav.guildBlacklist:Click(); S.addButton:Click()
    form.formName:SetText(name); form.reasonOptions.other:Click(); form.guildShare:Click()
    local adds = #guild.adds
    local sent = counted(function() form.formSave:Click() end)
    assert(#guild.adds == adds + 1 and guild.adds[#guild.adds].name == name, "fixture: the guild add ran")
    return guild.adds[#guild.adds], sent
end
local function classOf(personal) return personal and personal.lastKnown and personal.lastKnown.class and personal.lastKnown.class.value end

do
    cases = cases + 1
    tick(); nearby("Maya Existing", "MAGE")
    typed("blacklist", "Maya Existing"); W.target = nil
    local add = guildAdd("Maya Existing")
    assert(add.personalId == record("Maya Existing").id and classOf(add.personal) == "MAGE",
        "an existing classed Personal entry goes with the add")
end

do
    cases = cases + 1
    tick(); nearby("Nico Nearby", "MAGE")
    local add, sent = guildAdd("Nico Nearby")
    assert(sent == 0 and not W.filter, "no Who: the class was read locally")
    assert(add.personalId == record("Nico Nearby").id and classOf(add.personal) == "MAGE",
        "a class read nearby in the click is on the entry when the add runs")
    W.target = nil
end

do
    cases = cases + 1
    tick(); W.target = nil
    typed("blacklist", "Wren Whoseen"); answer("Wren Whoseen")
    assert(record("Wren Whoseen").whoSeen.class == "SHAMAN" and not record("Wren Whoseen").lastKnown, "fixture: a Who class only")
    local add = guildAdd("Wren Whoseen")
    assert(add.personalId and classOf(add.personal) == nil, "a Who class is no GUID-checked class")
end

do
    cases = cases + 1
    tick(); W.target = nil
    S.nav.guildBlacklist:Click(); S.addButton:Click()
    form.formName:SetText("Gil Guildonly"); form.reasonOptions.other:Click()
    form.formSave:Click()
    local add = guild.adds[#guild.adds]
    assert(add.name == "Gil Guildonly" and add.personalId == nil and not record("Gil Guildonly"), "a Guild-only add has no Personal entry")
end

-- The Who half stays after the add: it asks in the click, and its answer never reaches the guild.
do
    cases = cases + 1
    tick(); W.target = nil
    local add, sent = guildAdd("Vera Wholater")
    assert(sent == 1 and W.filter, "no local class: Who is asked in the click")
    assert(add.personalId == record("Vera Wholater").id and classOf(add.personal) == nil, "the add went out classless")
    local adds = #guild.adds
    answer("Vera Wholater")
    assert(item("Vera Wholater").blacklistWhoClass == "SHAMAN" and #guild.adds == adds and classOf(add.personal) == nil,
        "the Who class lands on the Personal entry only: no second add, no class in the first")
end

-- A Friend saved while a search hides it is shown with the result of its check, not the pre-check object.
do
    cases = cases + 1
    tick(); nearby("Edda Hidden", "MAGE")
    S.SetSection("friend"); S.searchBox:SetText("zzzz")
    S.addButton:Click(); form.formName:SetText("Edda Hidden"); form.formSave:Click()
    assert(S.selected.fullName == "Edda Hidden" and S.selected.class == "MAGE", "the selected row carries the class")
    assert(S.detail.attempt:GetText() == "You targeted them." and S.detail.current:GetText() == "Seen online",
        "and the detail shows the check result")
    S.searchBox:SetText(""); W.target = nil
end

-- A Friend with a class at save time (Group pane evidence) keeps its status check and sends no Who.
do
    cases = cases + 1
    tick(); W.target = nil
    S.OpenPlayerAdd("friend", "Fay Evidence", {region=3, name="Fay Evidence", guid="Player-1-00009903",
        source="Player menu", at=config.time, class="MAGE", faction="Alliance"})
    local sent = counted(function() form.formSave:Click() end)
    local attempt = A.targetCheck.attempts[record("Fay Evidence").id]
    assert(sent == 0 and not W.filter and item("Fay Evidence").class == "MAGE", "the class is kept and Who is not asked")
    assert(attempt and attempt.message == "Class found locally.", "and the add's status check ran")
end

-- The form closing during the commit does not cancel the check of the saved entry.
do
    cases = cases + 1
    tick(); W.target = nil
    local armed = true
    p.Signals.on("userDataChanged", function() if armed then armed = false; form.form:Hide() end end)
    S.SetSection("friend"); S.addButton:Click(); form.formName:SetText("Gale Hidden")
    form.formSave:Click()
    assert(not armed and not form.form:IsShown() and record("Gale Hidden"), "fixture: the form closed during the commit")
    assert(A.targetCheck.attempts[record("Gale Hidden").id], "the saved Friend was still checked")
    assert(not W.filter, "no Who: the closed form ended the click's hardware event")
end

-- A throwing Blacklist lookup on the Guild also-personal path is reported; the save and the page still finish.
do
    cases = cases + 1
    tick(); W.target = nil
    local errs = captureErrors()
    local request, refreshes = A.whoLookup.requestBlacklist, 0
    A.whoLookup.requestBlacklist = function() error("simulated lookup failure") end
    local refresh = S.RefreshGuildBlacklist
    S.RefreshGuildBlacklist = function(...) refreshes = refreshes + 1; return refresh(...) end
    S.nav.guildBlacklist:Click(); S.addButton:Click()
    form.formName:SetText("Hope Throwing"); form.reasonOptions.other:Click(); form.guildShare:Click()
    local adds = #guild.adds
    form.formSave:Click()
    A.whoLookup.requestBlacklist, S.RefreshGuildBlacklist = request, refresh
    assert(#errs == 1 and errs[1]:find("simulated lookup failure", 1, true), "the failure is reported once")
    assert(not form.form:IsShown() and record("Hope Throwing") and #guild.adds == adds + 1 and refreshes >= 1,
        "both entries are saved and the guild page refreshed")
    s.errorHandler = function(err) print("FAIL unexpected reported error: " .. tostring(err)) end
end

-- A Blacklist add whose class is found while saving still resets a stale footer.
do
    cases = cases + 1
    tick(); nearby("Joss Local", "PRIEST")
    S.SetSection("blacklist"); S.footer:SetText("STALE FOOTER")
    typed("blacklist", "Joss Local")
    assert(item("Joss Local").blacklistSavedClass == "PRIEST" and S.footer:GetText() ~= "STALE FOOTER", "the footer is reset")
    W.target = nil
end

-- The step acts only on the entry that was saved: another region or another name gets no check and no Who.
do
    cases = cases + 1
    tick(); W.target = nil
    assert(A.save(nil, "friend", "Pax Probe", "", nil)); A.refresh()
    local row = item("Pax Probe")
    local function copy(key, value)
        local c = {}
        for k, v in pairs(row) do c[k] = v end
        c[key] = value
        return c
    end
    local function idle(label, saved)
        local sent = counted(function() S.StartSavedLookup(saved) end)
        assert(sent == 0 and not W.filter and A.targetCheck.attempts[row.id] == nil, label)
    end
    idle("another region", copy("region", 4))
    idle("another name", copy("fullName", "Pax Other"))
    idle("the same name under another id (deleted and added again)", copy("id", row.id + 9999))
    local region = A.region
    A.region = 4
    idle("the current region changed", row)
    A.region = region
    local sent = counted(function() S.StartSavedLookup(row) end)
    assert(sent == 1 and A.targetCheck.attempts[row.id], "the saved entry itself is checked")
    settleEmpty()
end

-- The form closing during the commit ends the click's hardware event: only local reads run, Who is not even attempted
-- (a refused attempt would still start the 20 s wait), so the next real Save can ask at once.
do
    cases = cases + 1
    tick(); W.target = nil
    local armed = true
    p.Signals.on("userDataChanged", function() if armed then armed = false; form.form:Hide() end end)
    S.SetSection("friend"); S.addButton:Click(); form.formName:SetText("Ivy Lostclick")
    local sent, lost = counted(function() form.formSave:Click() end)
    assert(not armed and not form.form:IsShown() and record("Ivy Lostclick"), "fixture: the form closed during the commit")
    assert(A.targetCheck.attempts[record("Ivy Lostclick").id], "the local check ran")
    assert(sent == 0 and lost == 0 and not W.filter, "and no Who was attempted")
    sent = typed("friend", "Ivy Nextfriend")
    assert(sent == 1 and W.filter, "a later real Save click asks Who without waiting")
    settleEmpty()

    tick(); armed = true
    S.SetSection("blacklist"); S.addButton:Click(); form.formName:SetText("Ivo Lostclick"); form.reasonOptions.other:Click()
    sent, lost = counted(function() form.formSave:Click() end)
    assert(not armed and record("Ivo Lostclick") and sent == 0 and lost == 0 and not W.filter,
        "a Blacklist entry whose click is gone is not sent to Who either")
    sent = typed("blacklist", "Ivo Nextentry")
    assert(sent == 1 and W.filter, "and the next Blacklist Save asks at once")
    settleEmpty()
end

-- A Blacklist entry that already has its class is not looked up, and its save still resets the footer.
do
    cases = cases + 1
    tick(); nearby("Kit Classed", "MAGE")
    typed("blacklist", "Kit Classed"); W.target = nil
    S.Select(item("Kit Classed"))
    S.footer:SetText("STALE FOOTER")
    local sent = counted(function() S.editButton:Click(); form.formNote:SetText("Edited"); form.formSave:Click() end)
    assert(sent == 0 and not W.filter and S.footer:GetText() ~= "STALE FOOTER", "the classed edit asks nothing and resets the footer")
end

-- The Guild page: the form closing during the also-personal save ends the click, so the personal entry gets local reads
-- only and no Who is attempted (a refused attempt would start the wait); the next real Save asks at once.
do
    cases = cases + 1
    tick(); W.target = nil
    local armed = true
    p.Signals.on("userDataChanged", function() if armed then armed = false; form.form:Hide() end end)
    S.nav.guildBlacklist:Click(); S.addButton:Click()
    form.formName:SetText("Lia Guildlost"); form.reasonOptions.other:Click(); form.guildShare:Click()
    local sent, lost = counted(function() form.formSave:Click() end)
    assert(not armed and not form.form:IsShown() and record("Lia Guildlost"), "fixture: the form closed during the personal save")
    assert(sent == 0 and lost == 0 and not W.filter, "no Who was attempted for the personal entry")
    sent = typed("blacklist", "Lia Nextentry")
    assert(sent == 1 and W.filter, "a later real Save click asks Who without waiting")
    settleEmpty()
end

-- A classed menu Friend gets the local-only check, not the Who-capable one: with the unit gone by the click, the
-- local check reports the guild data line, where the typed check would have reported the class as found.
do
    cases = cases + 1
    tick(); nearby("Mona Menu", "MAGE")
    S.SetSection("friend"); fromMenu("friend"); W.target = nil
    local sent = counted(function() form.formSave:Click() end)
    local attempt = A.targetCheck.attempts[record("Mona Menu").id]
    assert(sent == 0 and not W.filter and item("Mona Menu").class == "MAGE", "the class is kept and no Who goes out")
    assert(attempt and attempt.message == "Guild data unavailable for this Friend." and attempt.warning == true,
        "the menu add's own local check ran")
end

-- What the step returns: nothing for a Friend, a lookup for a classless Blacklist entry, false when it cannot be looked up.
do
    cases = cases + 1
    tick(); W.target = nil
    assert(S.StartSavedLookup(item("Kit Classed")) == false, "a Blacklist entry that has its class is not looked up")
    assert(S.StartSavedLookup(item("Cora Classed")) == nil, "a Friend gets no Blacklist lookup")
    local canCheck = A.whoLookup.canCheckBlacklist
    A.whoLookup.canCheckBlacklist = function() return false end
    assert(S.StartSavedLookup(item("Vera Plain")) == false, "nor one whose name cannot be sent to Who")
    A.whoLookup.canCheckBlacklist = canCheck
    local lookup = S.StartSavedLookup(item("Vera Plain"))
    assert(type(lookup) == "table" and lookup.record.fullName == "Vera Plain", "a classless entry gets its lookup")
    settleEmpty()
end

-- A throw inside the Blacklist lookup is reported and never leaves the lookup busy: the next Save asks Who at once.
-- (1) before anything is sent, (2) after the Who was registered but before it was sent, (3) when its result is handled.
do
    cases = cases + 1
    tick(); W.target = nil
    local errs = captureErrors()
    local try, armed = A.tryBlacklistMetadata, true
    A.tryBlacklistMetadata = function(...)
        if armed then armed = false; error("simulated metadata failure") end
        return try(...)
    end
    S.SetSection("blacklist"); S.addButton:Click(); form.formName:SetText("Nell Throwing"); form.reasonOptions.other:Click()
    local sent = counted(function() form.formSave:Click() end)
    A.tryBlacklistMetadata = try
    assert(not armed and #errs == 1 and errs[1]:find("simulated metadata failure", 1, true), "the failure is reported once")
    assert(sent == 0 and record("Nell Throwing") and not form.form:IsShown(), "and the save finished")
    tick()
    sent = typed("blacklist", "Nell Next")
    assert(sent == 1 and W.filter, "the next Save asks Who: nothing is left busy")
    settleEmpty()
    s.errorHandler = function(err) print("FAIL unexpected reported error: " .. tostring(err)) end
end

do
    cases = cases + 1
    tick(); W.target = nil
    local errs = captureErrors()
    assert(A.save(nil, "blacklist", "Orla Faction", "", nil, {"other"}))
    local id = record("Orla Faction").id
    assert(A.store.observeBlacklist(id, {region=3, name="Orla Faction", guid="G-Orla", source="Target", at=config.time, faction="Alliance"}))
    A.refresh()
    local nativeFaction = A.playerFaction
    -- Only once the Who is registered (its chat filter is up), so the throw lands inside the request.
    A.playerFaction = function(...)
        if W.filter then error("simulated faction failure") end
        return nativeFaction(...)
    end
    local sent0 = #sends
    S.StartSavedLookup(item("Orla Faction"))
    A.playerFaction = nativeFaction
    assert(#errs == 1 and errs[1]:find("simulated faction failure", 1, true), "the failure is reported once")
    assert(not W.filter and #sends == sent0, "the half-started Who sent nothing and left no chat filter behind")
    tick()
    local sent = typed("blacklist", "Orla Next")
    assert(sent == 1 and W.filter, "the next Save asks Who: neither the lookup nor the Who is left busy")
    settleEmpty()
    s.errorHandler = function(err) print("FAIL unexpected reported error: " .. tostring(err)) end
end

do
    cases = cases + 1
    tick(); W.target = nil
    typed("blacklist", "Pia Resulting")
    local refresh = A.refresh
    A.refresh = function() A.refresh = refresh; error("simulated refresh failure") end
    local ok, err = pcall(answer, "Pia Resulting")
    A.refresh = refresh
    assert(not ok and tostring(err):find("simulated refresh failure", 1, true), "the failure while handling the result is raised")
    assert(not W.filter, "and the finished Who is closed")
    tick()
    local sent = typed("blacklist", "Pia Next")
    assert(sent == 1 and W.filter, "the next Save asks Who: the failed result left nothing busy")
    settleEmpty()
end

-- A throw after the Who was sent does not cancel it: the search stays pending and its result is still taken.
do
    cases = cases + 1
    tick(); W.target = nil
    local errs = captureErrors()
    local refresh, sent0 = A.refresh, #sends
    A.refresh = function(...)
        if #sends > sent0 then A.refresh = refresh; error("simulated repaint failure") end
        return refresh(...)
    end
    local sent = typed("friend", "Quill Sent")
    A.refresh = refresh
    assert(sent == 1 and #errs == 1 and errs[1]:find("simulated repaint failure", 1, true), "the failure is reported once")
    assert(W.filter and A.whoLookup.running(record("Quill Sent").id), "the sent Who is still pending")
    answer("Quill Sent")
    assert(item("Quill Sent").class == "SHAMAN", "and its result is taken")
    s.errorHandler = function(err) print("FAIL unexpected reported error: " .. tostring(err)) end
end

-- A throw while the Who panel is muted (the search was refused, then its handling fails) puts the panel back
-- and leaves nothing busy.
do
    cases = cases + 1
    tick(); W.target = nil
    local errs = captureErrors()
    local panel = {events={WHO_LIST_UPDATE=true}}
    function panel:IsForbidden() return false end
    function panel:IsVisible() return false end
    function panel:IsEventRegistered(event) return self.events[event] == true end
    function panel:UnregisterEvent(event) self.events[event] = nil end
    function panel:RegisterEvent(event) self.events[event] = true end
    e.LFGWhoListFrame = panel
    local refresh = A.refresh
    A.refresh = function(...)
        if W.refused > 0 then A.refresh = refresh; error("simulated handling failure") end
        return refresh(...)
    end
    W.refuseSend = true
    local sent = typed("blacklist", "Rhea Muted")
    W.refuseSend = false
    A.refresh = refresh
    assert(W.refused == 1 and sent == 0 and #errs == 1 and errs[1]:find("simulated handling failure", 1, true),
        "the refused search fails while handled, and the failure is reported once")
    assert(panel.events.WHO_LIST_UPDATE == true, "the Who panel is listening again")
    assert(not W.filter and record("Rhea Muted"), "no chat filter is left behind")
    tick()
    sent = typed("blacklist", "Rhea Next")
    assert(sent == 1 and W.filter and panel.events.WHO_LIST_UPDATE == nil, "the next Save asks Who (muting the panel again)")
    settleEmpty()
    assert(panel.events.WHO_LIST_UPDATE == true, "and gives the panel back")
    e.LFGWhoListFrame = nil
    s.errorHandler = function(err) print("FAIL unexpected reported error: " .. tostring(err)) end
end

-- A save made by code never sends Who or runs a check: sync, imports and moves have no click to carry it.
do
    cases = cases + 1
    tick(); W.target = nil
    local sent = counted(function()
        assert(A.save(nil, "friend", "Yara Coded", "", nil))
        assert(A.save(nil, "blacklist", "Zed Coded", "", nil, {"other"}))
        local friend = assert(A.save(nil, "friend", "Abel Coded", "", nil))
        assert(A.save(friend, "blacklist", "Abel Coded", "", nil, {"other"}, true))
        assert(A.move(item("Abel Coded")))
    end)
    assert(sent == 0 and not W.filter, "a save or move from code sends no Who")
    assert(A.targetCheck.attempts[record("Yara Coded").id] == nil, "and runs no check")
end

-- The check after a save never fails silently: a throw reaches the error handler and the save still completes.
do
    cases = cases + 1
    tick(); W.target = nil
    local errs = captureErrors()
    local check = A.checkFriend
    A.checkFriend = function() error("simulated check failure") end
    S.SetSection("friend"); S.addButton:Click(); form.formName:SetText("Bea Failing"); form.formSave:Click()
    A.checkFriend = check
    assert(#errs == 1 and errs[1]:find("simulated check failure", 1, true), "the failure is reported once")
    assert(not form.form:IsShown() and record("Bea Failing") and S.selected.fullName == "Bea Failing", "and the save completes")
    s.errorHandler = function(err) print("FAIL unexpected reported error: " .. tostring(err)) end
end

assert(s.forbiddenCalls == 0)
print(string.format("RESULT class-lookup-save %d passed 0 failed", cases))
