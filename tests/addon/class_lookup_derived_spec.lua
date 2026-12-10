-- A class the entry shows from a name-only source (guild shared, cache, Who note or report) does not stop the local read
-- after a Save: the read fills lastKnown (class and faction), and Who is asked only when nothing shows. Simulated widgets
-- and Who; these cases do not establish in-game behavior.
local root = arg[1] or "."
local W = dofile(root .. "/tests/addon/who_click_support.lua")(root)
local p, e, sends = W.p, W.e, W.sends
local A, S, form, guild = W.A, W.S, W.form, W.guild
local tick, item, nearby, counted, answer = W.tick, W.item, W.nearby, W.counted, W.answer
local ledger = A.encounterLedger
local cases = 0
local key = p.GuildBlacklistName.Key

local shared = {}
p.GuildBlacklist.bannerLookup = function()
    return function(name)
        if shared[key(name)] then return "guild:1:" .. key(name), "Griefing", {"spam"}, shared[key(name)] end
    end
end
-- What the guild add found on the Personal entry when it ran.
local sentClass = {}
local add = p.GuildBlacklist.add
p.GuildBlacklist.add = function(name, ...)
    local personal = A.store.find(A.region, name)
    local class = personal and personal.lastKnown and personal.lastKnown.class
    sentClass[name] = class and class.value
    return add(name, ...)
end
-- A player the save does not read itself (no target): only the lookup's own evidence finds them, as a nameplate would.
-- shown[name]: the class the row showed when that read ran.
local shown, readFor = {}, {}
local resolve = A.playerEvidence.resolve
A.playerEvidence.resolve = function(name, store, region, guid, owns, skipDirect)
    if skipDirect and readFor[name] then
        shown[name] = item(name) and item(name).blacklistWhoClass or false
        return {region=region, name=name, guid="G-" .. name, class="MAGE", faction="Alliance", source="Target", at=100,
            validate=function() return true end}
    end
    return resolve(name, store, region, guid, owns, skipDirect)
end

local function known(name)
    local last = A.store.find(3, name).lastKnown
    return last and last.class and last.class.value, last and last.faction and last.faction.value
end
local function typed(name)
    S.SetSection("blacklist"); S.addButton:Click(); form.formName:SetText(name); form.reasonOptions.other:Click()
    return counted(function() form.formSave:Click() end)
end
local function whoCache(name) e.WhowhoEncounterDB.guildClasses["3:" .. key(name)] = {class="WARRIOR", who=true, at=100} end
local function footer() return S.footer:GetText() end

-- Each name-only source, a player only the lookup reads: the read runs, lands on the entry, and no Who goes out.
for _, case in ipairs({
    {"Dora Shared", function(name) shared[key(name)] = "WARLOCK" end, "WARLOCK", "guild shared class"},
    {"Dina Whocache", whoCache, "WARRIOR", "cached Who class"},
}) do
    cases = cases + 1
    tick(); W.target = nil; readFor[case[1]] = true; case[2](case[1])
    local sent = typed(case[1])
    local class, faction = known(case[1])
    assert(shown[case[1]] == case[3], case[4] .. ": the class showed before the read")
    assert(class == "MAGE" and faction == "Alliance", case[4] .. ": the local read fills the saved class and faction")
    assert(sent == 0, case[4] .. ": no Who once the local read found the class")
    assert(item(case[1]).blacklistSavedClass == "MAGE" and not A.whoLookup.canCheckBlacklist(item(case[1])), case[4] .. ": the row shows the read class")
end

-- Guild page "also Personal": the read class is on the entry when the guild add shares it.
do
    cases = cases + 1
    tick(); nearby("Gaia Guildpage", "MAGE"); shared[key("Gaia Guildpage")] = "WARLOCK"
    S.nav.guildBlacklist:Click(); S.addButton:Click()
    form.formName:SetText("Gaia Guildpage"); form.reasonOptions.other:Click(); form.guildShare:Click()
    local sent = counted(function() form.formSave:Click() end)
    assert(guild.adds[#guild.adds].name == "Gaia Guildpage", "the guild add ran")
    assert(sentClass["Gaia Guildpage"] == "MAGE", "the class read in the click is the one shared")
    assert(sent == 0, "no Who for a name that shows a shared class")
end

-- A class that shows only from a session Who report: the Guild-page add still reads and shares the player's own class.
do
    cases = cases + 1
    tick(); W.target = nil
    assert(typed("Rena Reported") == 1, "setup: a classless typed add asks Who")
    answer("Rena Reported")
    assert(item("Rena Reported").blacklistWhoClass == "SHAMAN" and not item("Rena Reported").blacklistSavedClass, "setup: the Who report shows a class")
    -- The click's guard: a stale pane object that shows no class is refused while the report stands, and sends nothing.
    local stale = {}
    for field, value in pairs(item("Rena Reported")) do stale[field] = value end
    stale.blacklistWhoClass = nil
    local refused = counted(function()
        assert(A.whoLookup.requestBlacklist(stale, function() end) == "The Blacklist entry or local match changed. Try again.",
            "a click for an entry with a Who report is refused")
    end)
    assert(refused == 0 and not W.filter, "and sends no Who")
    nearby("Rena Reported", "MAGE")
    S.nav.guildBlacklist:Click(); S.addButton:Click()
    form.formName:SetText("Rena Reported"); form.reasonOptions.other:Click(); form.guildShare:Click()
    local sent = counted(function() form.formSave:Click() end)
    local class = known("Rena Reported")
    assert(class == "MAGE" and sentClass["Rena Reported"] == "MAGE", "the read runs past the Who report and its class is shared")
    assert(sent == 0, "and no Who is sent")
end

-- A name-only class shows and nobody is readable: nothing to save, no Who, and no footer notice.
do
    cases = cases + 1
    tick(); W.target = nil; shared[key("Nora Nobody")] = "WARLOCK"
    local sent = typed("Nora Nobody")
    local class = known("Nora Nobody")
    assert(sent == 0 and class == nil, "no Who and no saved class while the shared class shows")
    assert(item("Nora Nobody").blacklistWhoClass == "WARLOCK", "the shared class still shows")
    assert(footer() ~= p.L("Class found locally.") and footer() ~= p.L("Who check unavailable."), "no notice claims a class was found: " .. tostring(footer()))
end

-- Nothing shows and nobody is readable: Who is asked once.
do
    cases = cases + 1
    tick(); W.target = nil
    local sent = typed("Pele Plain")
    assert(sent == 1 and sends[#sends].name == W.q("Pele Plain"), "a name with no class from any source asks Who")
    W.rows = {}
    assert(W.chat("0 players total")); W.flush()
    assert(not W.filter, "setup: that Who is settled")
end

-- The Check class click: the read proves a class, so no Who goes out and "Class found locally." is true.
do
    cases = cases + 1
    tick(); W.target = nil
    assert(A.save(nil, "blacklist", "Cleo Clickpath", "", nil, {"other"}))
    A.refresh()
    local row = item("Cleo Clickpath")
    assert(row.blacklistWhoClass == nil and A.whoLookup.canCheckBlacklist(row), "setup: no class shows and the button is offered")
    -- The cache holds another class for the GUID the read proves; the read's own class is the one kept.
    assert(ledger.cacheGuildClass(3, "Cleo Clickpath", "WARRIOR", "G-Cleo", ledger.now()))
    nearby("Cleo Clickpath", "MAGE")
    S.SetSection("blacklist"); S.Select(row); S.ResetFooter()
    local sent = counted(function() S.CheckClass(row) end)
    assert(sent == 0 and not W.filter, "no Who once the read found the class")
    assert(known("Cleo Clickpath") == "MAGE", "the read class is saved")
    assert(footer() == p.L("Class found locally."), "the footer says so: " .. tostring(footer()))
end

assert(W.s.forbiddenCalls == 0)
print(string.format("RESULT class-lookup-derived %d passed 0 failed", cases))
