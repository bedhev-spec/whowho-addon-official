-- Send Mail "To" box: WhoWho Friends of this region whose name starts with the typed text come first in Blizzard's suggestions,
-- in teal. Replaces the box's autocomplete source once (the official setter) and post-hooks the button paint. It sets no Lua field itself; Blizzard's shared AutoCompleteBox update runs after our source.
local P = WhowhoPreview
local A = P.manual
local M = {}
P.MailSuggest = M

local BOX, BLIZZARD, REPAINT = "SendMailNameEditBox", "Blizzard_MailFrame", "AutoComplete_UpdateResults"
-- Our result tables: the repaint knows them without a field on Blizzard's buttons.
local ours = setmetatable({}, {__mode = "k"})
-- nil before install, then "waiting" (mail frame not loaded), "on" or "off" (feature unavailable for the session).
local state
local report = P.Signals.reporter()

local function key(name) return P.GuildBlacklistName.Key(name) end

-- Friends of this region whose name starts with the typed text: favourites first, then by name.
local function friends(text)
    local store = A.store
    if not store or not A.region then return {} end
    local typed, list = key(text), {}
    store.eachActive(A.region, function(record)
        local name = record.fullName
        -- A "%" would break Blizzard's inline completion (the name goes into a gsub replacement).
        if record.membership == "friend" and P.LfgMatch.usable(name) and not name:find("%", 1, true) and key(name):sub(1, #typed) == typed then
            list[#list + 1] = {name = name, favorite = record.favorite == true, key = key(name)}
        end
    end)
    table.sort(list, function(a, b)
        if a.favorite ~= b.favorite then return a.favorite end
        if a.key ~= b.key then return a.key < b.key end
        return a.name < b.name
    end)
    return list
end

-- Friends, then Blizzard's entries that are not one of them (an unreadable name is kept), cut to numResults. When the list
-- overflows (Blizzard turns the last row into "..."), at most MAX-3 Friends lead so two of Blizzard's names stay visible; the rest follow.
local function merge(results, text, numResults)
    if type(text) ~= "string" or not A.nativeRead.readable(text) or text == "" or not A.nativeRead.safeTable(results) then return results end
    local list = friends(text)
    if #list == 0 then return results end
    local limit = type(numResults) == "number" and numResults or math.huge
    local max = AUTOCOMPLETE_MAX_BUTTONS or 5
    local mine, listed, theirs = {}, {}, {}
    for _, friend in ipairs(list) do
        local entry = {name = friend.name, priority = Enum.AutoCompletePriority.Friend}
        ours[entry] = true
        listed[friend.key] = true
        mine[#mine + 1] = entry
    end
    for _, entry in ipairs(results) do
        local name = A.nativeRead.member(entry, "name")
        if not (type(name) == "string" and listed[key(name)]) then theirs[#theirs + 1] = entry end
    end
    local lead = #mine
    if limit > max and #mine + #theirs > max then lead = math.min(#mine, max - 1 - math.min(#theirs, 2)) end
    local out = {}
    local function add(entry) if #out < limit then out[#out + 1] = entry end end
    for i = 1, lead do add(mine[i]) end
    for _, entry in ipairs(theirs) do add(entry) end
    for i = lead + 1, #mine do add(mine[i]) end
    return out
end

local function wrap(original)
    return function(text, numResults, ...)
        local results = original(text, numResults, ...)
        if not P.db or P.db.mailFriendSuggestions == false then return results end
        local ok, merged = pcall(merge, results, text, numResults)
        if ok then return merged end
        pcall(report, merged)
        return results
    end
end

local function colorblind()
    local ok, on = pcall(function() return CVarCallbackRegistry:GetCVarValueBool("colorblindMode") end)
    return ok and on == true
end

local TEAL = "20B2AA"
local function teal(text)
    return "|cff" .. TEAL .. text .. "|r"
end

-- Repaints the buttons of our entries; Blizzard's own entries and the colourblind label are left alone.
local function repaint(_, results, context)
    if colorblind() or type(results) ~= "table" then return end
    local max = AUTOCOMPLETE_MAX_BUTTONS or 5
    -- With more results than buttons Blizzard turns the last button into "...": leave it.
    for i = 1, #results > max and max - 1 or #results do
        local entry = results[i]
        local button = _G["AutoCompleteButton" .. i]
        if type(entry) == "table" and ours[entry] and A.nativeRead.safeTable(button) then
            button:SetText(teal(Ambiguate(entry.name, context or "all")))
        end
    end
end

local function hook()
    local box = _G[BOX]
    local setter = AutoCompleteEditBox_SetAutoCompleteSource
    if type(setter) ~= "function" or not A.nativeRead.safeTable(box) then state = "off"; return end
    local original = A.nativeRead.member(box, "autoCompleteSource")
    if type(original) ~= "function" then original = C_AutoComplete and C_AutoComplete.GetAutoCompleteResults end
    if type(original) ~= "function" then state = "off"; return end
    local params = A.nativeRead.member(box, "autoCompleteParams")
    if not A.nativeRead.safeTable(params) then
        local mail = AUTOCOMPLETE_LIST and AUTOCOMPLETE_LIST.MAIL
        params = {mail and mail.include, mail and mail.exclude}
    end
    state = pcall(setter, box, wrap(original), unpack(params)) and "on" or "off"
    if type(hooksecurefunc) == "function" and type(_G[REPAINT]) == "function" then
        pcall(hooksecurefunc, REPAINT, function(...) local ok, err = pcall(repaint, ...); if not ok then pcall(report, err) end end)
    end
end

-- Installs at once when the mail frame is loaded, else when its addon loads. Safe to call again.
function M.install()
    if state then return end
    if _G[BOX] then hook(); return end
    state = "waiting"
    local frame = CreateFrame("Frame")
    M.frame = frame
    frame:SetScript("OnEvent", function(self, _, name)
        if state ~= "waiting" or A.text(name) ~= BLIZZARD then return end
        self:UnregisterEvent("ADDON_LOADED")
        hook()
    end)
    frame:RegisterEvent("ADDON_LOADED")
end
