-- Group browser hover panel: a frame of ours under Blizzard's, one line per Blacklist match, hidden with Blizzard's.
-- Our frames and hook flags live in weak tables; nothing is written on a Blizzard frame.
local P = WhowhoPreview
local A = P.manual
local C = P.colors
local Pn = {}
P.LfgPanel = Pn

local MAX_LINES, WIDTH_CAP, PAD = 5, 380, 8
local panels = setmetatable({}, {__mode = "k"})
local hooked = setmetatable({}, {__mode = "k"})

function Pn.hide(panel)
    local own = panels[panel]
    if own then own.frame:Hide() end
end

function Pn.hideAll()
    for _, own in pairs(panels) do own.frame:Hide() end
end

local function lineFor(match)
    local line = P.L(match.leader and "Leader" or "Member") .. " · " .. match.name
    local reasons = A.reasonText(match.reasonIds)
    return reasons ~= "" and line .. ": " .. reasons or line
end

-- The client skips SetText with unchanged text: clear first so a new width lays the lines out again.
local function setText(label, text)
    label:SetText("")
    label:SetText(text)
end

local function build()
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetFrameStrata("TOOLTIP")
    frame:SetClampedToScreen(true)
    local fill = frame:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints(frame)
    P.SetPaletteFill(fill, C.panel)
    local label = P.Label(frame, "", "small", C.text)
    label:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, -PAD)
    label:SetJustifyH("LEFT")
    return {frame = frame, label = label}
end

-- matches: LfgMatch.find output, leaders first. None, or a panel we cannot hook: hidden.
function Pn.show(panel, matches)
    if #matches == 0 then Pn.hide(panel); return end
    local own = panels[panel]
    if not own then own = build(); panels[panel] = own end
    -- Hook after a successful build: a throwing build must not be retried against a hooked panel.
    if not hooked[panel] then
        if not pcall(panel.HookScript, panel, "OnHide", Pn.hide) then return end
        hooked[panel] = true
    end
    local lines = {}
    for index = 1, math.min(#matches, MAX_LINES) do lines[index] = lineFor(matches[index]) end
    local extra = #matches - MAX_LINES
    if extra == 1 then lines[#lines + 1] = P.L("+1 more")
    elseif extra > 1 then lines[#lines + 1] = P.L("+%d more", extra) end
    local text = table.concat(lines, "\n")
    local label = own.label
    label:SetWidth(0)
    setText(label, text)
    local width = math.min(math.ceil(label:GetStringWidth()) + 2, WIDTH_CAP)
    label:SetWidth(width)
    setText(label, text)
    own.frame:SetSize(width + 2 * PAD, label:GetStringHeight() + 2 * PAD)
    own.frame:ClearAllPoints()
    own.frame:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", 0, -2)
    own.frame:Show()
end
