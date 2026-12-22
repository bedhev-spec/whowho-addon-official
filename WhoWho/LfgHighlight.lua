-- Group browser highlight: a red bar on each side of listings that hold a Blacklist player and green corner brackets on those that
-- hold a Friend (leader or member), and the lines naming them in Blizzard's hover tooltip. Post-hooks Blizzard's row update and tooltip; our textures sit on the row and no Lua field is set on a Blizzard frame.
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
-- One paint guard per row and listing: a row that keeps failing on one listing backs off alone.
local guards = setmetatable({}, {__mode = "k"})
-- nil before install, then "waiting" (browser not loaded), "on" or "off" (feature unavailable for the session).
local state
local report = P.Signals.reporter()

-- The two LfgMatch lookups for a region (no GUID in the browser: names only). The Personal one answers SavedStanding.highlight;
-- a Personal Blacklist entry without valid reasons answers "blacklist" with no ids: no match, and LfgMatch never asks the Guild
-- one behind it. No Guild lookup while the guild state is unsettled: callers ask again on every paint.
function H.lookups(region)
    local store = A.store
    local S = P.SavedStanding
    local guild = P.GuildBlacklist.bannerLookup(region)
    return {
        personal = store and function(name)
            local kind, source, ids = S.highlight(S.of(store, region, name))
            if source == "personal" then return kind, ids end
        end,
        guild = guild and function(name)
            local id, _, ids = guild(name)
            if id then return ids or {} end
        end,
    }
end

-- Matches of one listing, Blacklist first; none with the setting off, or for a delisted, own or unreadable listing.
local function matches(id, lookups)
    if P.db and P.db.lfgHighlight == false then return {} end
    local listing = type(id) == "number" and P.LfgRead.listing(id)
    if not listing or listing.delisted or listing.own then return {} end
    return P.LfgMatch.find(listing.names, lookups or H.lookups(A.region))
end

-- The Blacklist bars: BAR wide on the left and right edges of the row's visible bar, BAR_INSET short of its top and bottom. The inset
-- clears the bracket arms on that side (their inset EDGE plus ARM), so a row with both marks shows both.
local BAR, BAR_INSET = 4, 12
-- Corner brackets: the corner point and its inset from the bar's corner.
local CORNERS = {{"TOPLEFT", EDGE, -EDGE}, {"TOPRIGHT", -EDGE, -EDGE}, {"BOTTOMLEFT", EDGE, EDGE}, {"BOTTOMRIGHT", -EDGE, EDGE}}
local ARM = 8

-- A texture on the row, overlay layer sublevel 7 (above the bar), in the given colour and its alpha.
local function texture(row, color)
    local t = row:CreateTexture(nil, "OVERLAY", nil, 7)
    t:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
    return t
end

-- The row's visible ResultBG bar is the anchor; the row when it has none.
local function anchorOf(row)
    local bg = member(row, "ResultBG")
    return A.nativeRead.safeTable(bg) and bg or row
end

local function buildBar(row)
    local anchor = anchorOf(row)
    local left, right = texture(row, C.lfgBlacklist), texture(row, C.lfgBlacklist)
    left:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, -BAR_INSET)
    left:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMLEFT", BAR, BAR_INSET)
    right:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", 0, -BAR_INSET)
    right:SetPoint("BOTTOMLEFT", anchor, "BOTTOMRIGHT", -BAR, BAR_INSET)
    return {left, right}
end

-- Eight arms, two per corner: ARM long and EDGE thick.
local function buildBrackets(row)
    local anchor, list = anchorOf(row), {}
    for _, corner in ipairs(CORNERS) do
        for _, size in ipairs({{ARM, EDGE}, {EDGE, ARM}}) do
            local arm = texture(row, C.lfgFriend)
            arm:SetPoint(corner[1], anchor, corner[1], corner[2], corner[3])
            arm:SetSize(size[1], size[2])
            list[#list + 1] = arm
        end
    end
    return list
end

local function setShown(list, on)
    if list then for _, region in ipairs(list) do region:SetShown(on) end end
end

-- The red bar and the green brackets, each built when first needed and kept per row.
local function show(row, red, green)
    local own = frames[row]
    if not own then
        if not (red or green) then return end
        own = {}
        frames[row] = own
    end
    if red and not own.red then own.red = buildBar(row) end
    if green and not own.green then own.green = buildBrackets(row) end
    setShown(own.red, red)
    setShown(own.green, green)
end

-- Paints one browse row for its current listing: the red bar for any Blacklist player, green brackets for any Friend, both for both.
-- No match, delisted, own or unreadable listings hide everything.
local function paint(row, lookups)
    local red, green = false, false
    for _, found in ipairs(matches(member(row, "resultID"), lookups)) do
        if found.kind == "friend" then green = true else red = true end
    end
    show(row, red, green)
end

local function clear(row) show(row, false, false) end

-- A post-hook runs inside Blizzard's chain: a failure, and one of undo itself, is reported and never raised; undo leaves nothing painted.
-- undo runs inside the guarded call, before the error leaves it, so it also runs when the guard swallows the error past the session budget.
local function shielded(work, undo)
    local guarded = P.Signals.guard(function(...)
        local ok, err = pcall(work, ...)
        if ok then return end
        P.Signals.try(undo, ...)
        error(err, 0)
    end, undo)
    return function(...)
        local ok, err = pcall(guarded, ...)
        if ok then return end
        -- Signals.report raises only when no error handler exists; the guard spent err when it raised it.
        pcall(P.Signals.report, err, true)
    end
end

-- The row's own guard, used by the hook and by repaint; its values hold no reference to the row.
-- Blizzard reuses a row for another listing: that starts a new guard, so a healthy listing paints at once.
local function guardOf(row)
    local id = member(row, "resultID")
    local own = guards[row]
    if not own or own.id ~= id then
        own = {id = id, run = shielded(paint, clear)}
        guards[row] = own
    end
    return own.run
end

-- The listing id of each tooltip's last Blizzard show, so the lines can follow a data change. Weak: no frame is kept alive.
local shown = setmetatable({}, {__mode = "k"})

-- The undo of the tooltip hook: our lines and the listing they follow go together, so a data change cannot redraw an old listing.
local function hideLines(tooltip)
    shown[tooltip] = nil
    P.LfgPanel.hide(tooltip)
end

local function lines(tooltip, id, refresh)
    P.LfgPanel.show(tooltip, A.nativeRead.readable(id) and matches(id) or {}, refresh)
end

-- Blizzard's hover tooltip is shown for a listing: our lines follow, or hide.
local function showPanel(tooltip, id)
    if not A.nativeRead.safeTable(tooltip) then return end
    shown[tooltip] = A.nativeRead.readable(id) and type(id) == "number" and id or nil
    lines(tooltip, id)
end

-- A tooltip open while the data changes gets its lines again for the same listing; a hidden one is left alone.
local function refreshTooltips()
    for tooltip, id in pairs(shown) do
        if A.nativeRead.read(member(tooltip, "IsShown"), tooltip) == true then
            local ok, err = pcall(lines, tooltip, id, true)
            -- The tooltip still carries our size: showing no lines hides ours and restores Blizzard's.
            if not ok then
                P.Signals.try(P.LfgPanel.show, tooltip, {}, true)
                pcall(P.Signals.report, err)
            end
        end
    end
end

-- The tooltip lines are optional: without Blizzard's function, or if its hook fails, only they are off.
local function hook()
    if type(hooksecurefunc) ~= "function" or type(LFGBrowseSearchEntry_Update) ~= "function" then state = "off"; return end
    state = pcall(hooksecurefunc, UPDATE, function(row) if A.nativeRead.safeTable(row) then guardOf(row)(row) end end) and "on" or "off"
    pcall(hooksecurefunc, TOOLTIP, shielded(showPanel, hideLines))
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
        P.Signals.try(hook)
    end)
    frame:RegisterEvent("ADDON_LOADED")
end

-- The setting changed: repaint the visible rows at once, and an off setting hides the tooltip lines.
function H.refresh()
    if P.db and P.db.lfgHighlight == false then P.LfgPanel.hideAll() end
    H.repaint()
end

-- Repaints the rows on screen, and the lines of an open tooltip, with our own paint; Blizzard's update is never called from here.
-- A hidden browser is skipped: Blizzard rebuilds the rows (and runs its update) when it is shown again.
-- Each row has its own guard: a failing row is reported and cleared, backs off alone, and the walk goes on.
function H.repaint()
    if state ~= "on" then return end
    if A.nativeRead.read(member(LFGBrowseFrame, "IsShown"), LFGBrowseFrame) == false then return end
    refreshTooltips()
    local box = member(LFGBrowseFrame, "ScrollBox")
    local each = member(box, "ForEachFrame")
    if type(each) ~= "function" then return end
    -- A throwing walk or lookup is reported here, with back-off; the rows it already painted stay.
    local ok, err = pcall(function()
        local lookups = H.lookups(A.region)
        each(box, function(row) if A.nativeRead.safeTable(row) then guardOf(row)(row, lookups) end end)
    end)
    if not ok then pcall(report, err) end
end
