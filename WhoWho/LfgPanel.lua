-- Group browser hover tooltip: our Blacklist and Friend lines sit inside Blizzard's own tooltip, in a child frame of it.
-- The child hides with its parent; Blizzard sets the size from scratch on every show, so our extra height never piles up.
-- Our frames live in a weak table; the only write on a Blizzard frame is the tooltip's size.
local P = WhowhoPreview
local A = P.manual
local C = P.colors
local Pn = {}
P.LfgPanel = Pn

local MAX_LINES, WIDTH_CAP, SIDE, BOTTOM, GAP = 5, 380, 11, 10, 6
local panels = setmetatable({}, {__mode = "k"})

function Pn.hide(tooltip)
    local own = panels[tooltip]
    if own then own.frame:Hide(); own.base = nil end
end

function Pn.hideAll()
    for _, own in pairs(panels) do own.frame:Hide() end
end

local function colored(text, c)
    return string.format("|cff%02x%02x%02x%s|r", math.floor(c[1] * 255 + .5), math.floor(c[2] * 255 + .5), math.floor(c[3] * 255 + .5), text)
end

-- Friend: "Name - Friend" in green, so color is not the only cue. Blacklist: "Name - first reason +N" in red, the name alone when the record has no reason.
local function lineFor(match)
    if match.kind == "friend" then return colored(match.name .. " - " .. P.L("Friend"), C.lfgFriend) end
    local reasons = A.reasonText(match.reasonIds, " ", 1)
    return colored(reasons ~= "" and match.name .. " - " .. reasons or match.name, C.lfgBlacklistText)
end

-- The client skips SetText with unchanged text: clear first so a new width lays the lines out again.
local function setText(label, text)
    label:SetText("")
    label:SetText(text)
end

-- Inside Blizzard's tooltip: today's font and colour in every theme, so no skin while the label is made.
local ink = {unpack(C.text)}
local function build(tooltip)
    local frame = CreateFrame("Frame", nil, tooltip)
    frame:SetAllPoints(tooltip)
    local skin = P.skin
    P.skin = nil
    local made, label = pcall(P.Label, frame, "", "small", ink)
    P.skin = skin
    if not made then error(label, 0) end
    label:SetPoint("BOTTOMLEFT", tooltip, "BOTTOMLEFT", SIDE, BOTTOM)
    label:SetJustifyH("LEFT")
    return {frame = frame, label = label}
end

-- matches: LfgMatch.find output, Blacklist first so the cap drops Friends before a Blacklist player. None, or a tooltip whose size is unreadable: our lines are hidden and its size is left alone.
-- refresh: the tooltip still carries our size (Blizzard did not show it again), so the size is rebuilt from the base Blizzard gave it.
function Pn.show(tooltip, matches, refresh)
    local own = panels[tooltip]
    local base = refresh and own and own.base
    if #matches == 0 then
        if base then tooltip:SetWidth(base[1]); tooltip:SetHeight(base[2]) end
        Pn.hide(tooltip)
        return
    end
    local read, member = A.nativeRead.read, A.nativeRead.member
    local width, height
    if base then width, height = base[1], base[2]
    else width, height = read(member(tooltip, "GetWidth"), tooltip), read(member(tooltip, "GetHeight"), tooltip) end
    if type(width) ~= "number" or type(height) ~= "number" then Pn.hide(tooltip); return end
    if not own then own = build(tooltip); panels[tooltip] = own end
    own.base = {width, height}
    local lines = {}
    for index = 1, math.min(#matches, MAX_LINES) do lines[index] = lineFor(matches[index]) end
    local extra = #matches - MAX_LINES
    if extra == 1 then lines[#lines + 1] = P.L("+1 more")
    elseif extra > 1 then lines[#lines + 1] = P.L("+%d more", extra) end
    local text = table.concat(lines, "\n")
    local label = own.label
    label:SetWidth(0)
    setText(label, text)
    local labelWidth = math.min(math.ceil(label:GetStringWidth()) + 2, WIDTH_CAP)
    label:SetWidth(labelWidth)
    setText(label, text)
    tooltip:SetWidth(math.max(width, labelWidth + 2 * SIDE))
    tooltip:SetHeight(height + label:GetStringHeight() + GAP)
    own.frame:Show()
end
