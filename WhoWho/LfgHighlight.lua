-- Group browser highlight: a red (leader) or amber (member only) overlay on listings that hold a Blacklist player,
-- and the hover panel naming them. Post-hooks Blizzard's row update and hover panel; nothing is written on a Blizzard frame.
local P = WhowhoPreview
local A = P.manual
local C = P.colors
local member = A.nativeRead.member
local H = {}
P.LfgHighlight = H

local BROWSER, UPDATE = "Blizzard_GroupFinder_VanillaStyle", "LFGBrowseSearchEntry_Update"
local TOOLTIP = "LFGBrowseSearchEntryTooltip_UpdateAndShow"
local overlays = setmetatable({}, {__mode = "k"})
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

-- Matches of one listing, leaders first; none with the setting off, or for a delisted, own or unreadable listing.
local function matches(id, lookups)
    if P.db and P.db.lfgHighlight == false then return {} end
    local listing = type(id) == "number" and P.LfgRead.listing(id)
    if not listing or listing.delisted or listing.own then return {} end
    return P.LfgMatch.find(listing.names, lookups or H.lookups(A.region))
end

-- Paints one browse row for its current listing; no match, delisted, own or unreadable listings hide the overlay.
local function paint(row, lookups)
    local found = matches(member(row, "resultID"), lookups)[1]
    local overlay = overlays[row]
    if not found then
        if overlay then overlay:Hide() end
        return
    end
    if not overlay then
        overlay = row:CreateTexture(nil, "BACKGROUND", nil, 7)
        overlay:SetAllPoints(row)
        overlays[row] = overlay
    end
    local color = found.leader and C.danger or C.warning
    overlay:SetColorTexture(color[1], color[2], color[3], found.leader and .6 or .4)
    overlay:Show()
end

local function clear(row)
    local overlay = overlays[row]
    if overlay then overlay:Hide() end
end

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

-- Blizzard's hover panel is shown for a listing: ours follows, or hides.
local function showPanel(panel, id)
    if not A.nativeRead.safeTable(panel) then return end
    local list = A.nativeRead.readable(id) and matches(id) or {}
    P.LfgPanel.show(panel, list)
end

-- The hover panel is optional: without Blizzard's function, or if its hook fails, only the panel is off.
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

-- The setting changed: repaint the visible rows at once, and an off setting hides the hover panel.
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
