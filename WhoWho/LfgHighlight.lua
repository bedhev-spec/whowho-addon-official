-- Group browser highlight: a red frame on listings that hold a Blacklist player (leader or member),
-- and the lines naming them in Blizzard's hover tooltip. Post-hooks Blizzard's row update and tooltip; no field is written on a Blizzard frame.
local P = WhowhoPreview
local A = P.manual
local C = P.colors
local member = A.nativeRead.member
local H = {}
P.LfgHighlight = H

local BROWSER, UPDATE = "Blizzard_GroupFinder_VanillaStyle", "LFGBrowseSearchEntry_Update"
local TOOLTIP = "LFGBrowseSearchEntryTooltip_UpdateAndShow"
local EDGE = 2
local frames = setmetatable({}, {__mode = "k"})
-- nil before install, then "waiting" (browser not loaded), "on" or "off" (feature unavailable for the session).
local state

-- The two LfgMatch lookups for a region. No Guild lookup while the guild state is unsettled: callers ask again on every paint.
function H.lookups(region)
    local store = A.store
    local guild = P.GuildBlacklist.bannerLookup(region)
    return {
        personal = store and function(name)
            local record = store.find(region, name)
            if record and record.membership == "blacklist" then return record.reasonIds or {} end
        end,
        guild = guild and function(name)
            local id, _, ids = guild(name)
            if id then return ids or {} end
        end,
    }
end

-- Matches of one listing; none with the setting off, or for a delisted, own or unreadable listing.
local function matches(id, lookups)
    if P.db and P.db.lfgHighlight == false then return {} end
    local listing = type(id) == "number" and P.LfgRead.listing(id)
    if not listing or listing.delisted or listing.own then return {} end
    return P.LfgMatch.find(listing.names, lookups or H.lookups(A.region))
end

-- Top, bottom, left and right edge: each spans two corners of the row's visible bar and is EDGE thick.
local EDGES = {
    {"TOPLEFT", "TOPLEFT", 0, 0, "BOTTOMRIGHT", "TOPRIGHT", 0, -EDGE},
    {"TOPLEFT", "BOTTOMLEFT", 0, EDGE, "BOTTOMRIGHT", "BOTTOMRIGHT", 0, 0},
    {"TOPLEFT", "TOPLEFT", 0, 0, "BOTTOMRIGHT", "BOTTOMLEFT", EDGE, 0},
    {"TOPLEFT", "TOPRIGHT", -EDGE, 0, "BOTTOMRIGHT", "BOTTOMRIGHT", 0, 0},
}

-- Four edge textures on the row, anchored to its ResultBG bar (the row when it has none); overlay layer, above the bar.
local function build(row)
    local bg = member(row, "ResultBG")
    local anchor = A.nativeRead.safeTable(bg) and bg or row
    local c = C.lfgBlacklist
    local edges = {}
    for index, e in ipairs(EDGES) do
        local edge = row:CreateTexture(nil, "OVERLAY", nil, 7)
        edge:SetColorTexture(c[1], c[2], c[3], 1)
        edge:SetPoint(e[1], anchor, e[2], e[3], e[4])
        edge:SetPoint(e[5], anchor, e[6], e[7], e[8])
        edges[index] = edge
    end
    return edges
end

local function show(row, on)
    local edges = frames[row]
    if on and not edges then edges = build(row); frames[row] = edges end
    if edges then for _, edge in ipairs(edges) do edge:SetShown(on) end end
end

-- Paints one browse row for its current listing; no match, delisted, own or unreadable listings hide the frame.
local function paint(row, lookups)
    show(row, matches(member(row, "resultID"), lookups)[1] ~= nil)
end

local function clear(row) show(row, false) end

-- A post-hook runs inside Blizzard's chain: a failure is reported, never raised, and undo leaves nothing painted.
local function shielded(work, undo)
    local guarded = P.Signals.guard(work, undo)
    return function(...)
        local ok, err = pcall(guarded, ...)
        if ok then return end
        pcall(undo, ...)
        -- Signals.report raises only when no error handler exists.
        pcall(P.Signals.report, err)
    end
end

-- Blizzard's hover tooltip is shown for a listing: our lines follow, or hide.
local function showPanel(tooltip, id)
    if not A.nativeRead.safeTable(tooltip) then return end
    local list = A.nativeRead.readable(id) and matches(id) or {}
    P.LfgPanel.show(tooltip, list)
end

-- The tooltip lines are optional: without Blizzard's function, or if its hook fails, only they are off.
local function hook()
    if type(hooksecurefunc) ~= "function" or type(LFGBrowseSearchEntry_Update) ~= "function" then state = "off"; return end
    state = pcall(hooksecurefunc, UPDATE, shielded(function(row) paint(row) end, clear)) and "on" or "off"
    pcall(hooksecurefunc, TOOLTIP, shielded(showPanel, P.LfgPanel.hide))
end

-- Hooks at once when Blizzard's browser is loaded, else when its addon loads. Safe to call again.
function H.install()
    if state then return end
    if type(LFGBrowseSearchEntry_Update) == "function" then hook(); return end
    state = "waiting"
    local frame = CreateFrame("Frame")
    H.frame = frame
    frame:SetScript("OnEvent", function(self, _, name)
        if state ~= "waiting" or A.text(name) ~= BROWSER then return end
        self:UnregisterEvent("ADDON_LOADED")
        hook()
    end)
    frame:RegisterEvent("ADDON_LOADED")
end

-- The setting changed: repaint the visible rows at once, and an off setting hides the tooltip lines.
function H.refresh()
    if P.db and P.db.lfgHighlight == false then P.LfgPanel.hideAll() end
    H.repaint()
end

-- Repaints the rows on screen with our own paint; Blizzard's update is never called from here.
-- A hidden browser is skipped: Blizzard rebuilds the rows (and runs its update) when it is shown again.
-- Each row is shielded on its own: a failing row is reported and cleared, the walk goes on.
function H.repaint()
    if state ~= "on" then return end
    local isShown = member(LFGBrowseFrame, "IsShown")
    if type(isShown) == "function" then
        local ok, shown = pcall(isShown, LFGBrowseFrame)
        if ok and not shown then return end
    end
    local box = member(LFGBrowseFrame, "ScrollBox")
    local each = member(box, "ForEachFrame")
    if type(each) ~= "function" then return end
    local lookups = H.lookups(A.region)
    each(box, function(row) shielded(paint, clear)(row, lookups) end)
end
