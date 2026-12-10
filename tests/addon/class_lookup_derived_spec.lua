-- A class the entry shows from a name-only source (guild shared, cache, Who note) does not stop the local read after a
-- Save: the read fills lastKnown (class and faction), and Who is asked only when nothing shows. Simulated widgets and
-- Who; these cases do not establish in-game behavior.
local root = arg[1] or "."
local W = dofile(root .. "/tests/addon/who_click_support.lua")(root)
local p, e, sends = W.p, W.e, W.sends
local A, S, form, guild = W.A, W.S, W.form, W.guild
local tick, item, nearby, counted = W.tick, W.item, W.nearby, W.counted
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

local function known(name)
    local last = A.store.find(3, name).lastKnown
    return last and last.class and last.class.value, last and last.faction and last.faction.value
end
local function typed(name)
    S.SetSection("blacklist"); S.addButton:Click(); form.formName:SetText(name); form.reasonOptions.other:Click()
    return counted(function() form.formSave:Click() end)
end
local function whoCache(name) e.WhowhoEncounterDB.guildClasses["3:" .. key(name)] = {class="WARRIOR", who=true, at=100} end

-- Each name-only source, target readable: the read lands on the entry and no Who goes out.
for _, case in ipairs({
    {"Dora Shared", function(name) shared[key(name)] = "WARLOCK" end, "guild shared class"},
    {"Dina Whocache", whoCache, "cached Who class"},
}) do
    cases = cases + 1
    tick(); nearby(case[1], "MAGE"); case[2](case[1])
    local sent = typed(case[1])
    local class, faction = known(case[1])
    assert(class == "MAGE" and faction == "Alliance", case[3] .. ": the local read fills the saved class and faction")
    assert(sent == 0, case[3] .. ": no Who once the local read found the class")
    assert(item(case[1]).blacklistSavedClass == "MAGE" and not A.whoLookup.canCheckBlacklist(item(case[1])), case[3] .. ": the row shows the read class")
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

-- A name-only class shows and nobody is readable: nothing to save, and no Who.
do
    cases = cases + 1
    tick(); W.target = nil; shared[key("Nora Nobody")] = "WARLOCK"
    local sent = typed("Nora Nobody")
    local class = known("Nora Nobody")
    assert(sent == 0 and class == nil, "no Who and no saved class while the shared class shows")
    assert(item("Nora Nobody").blacklistWhoClass == "WARLOCK", "the shared class still shows")
end

-- Nothing shows and nobody is readable: Who is asked once.
do
    cases = cases + 1
    tick(); W.target = nil
    local sent = typed("Pele Plain")
    assert(sent == 1 and sends[#sends].name == W.q("Pele Plain"), "a name with no class from any source asks Who")
end

assert(W.s.forbiddenCalls == 0)
print(string.format("RESULT class-lookup-derived %d passed 0 failed", cases))
