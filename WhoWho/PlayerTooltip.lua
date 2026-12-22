-- Mark the primary world or unit-frame tooltip only when it belongs to the player it shows.
local P = WhowhoPreview
local A = P.manual
local read, member, safeTable, readable = A.nativeRead.read, A.nativeRead.member, A.nativeRead.safeTable, A.nativeRead.readable
local playerTooltip = {}
A.playerTooltip = playerTooltip

-- Own copies: another theme may rewrite the palette, tooltips look the same in both.
local function copy(color) return {color[1], color[2], color[3], color[4]} end
local labels = {
    friend = {"Friend", copy(P.colors.online), copy(P.colors.lfgFriend)},
    blacklist = {"Blacklisted", copy(P.colors.deleteGlyph), copy(P.colors.lfgBlacklistText)},
}
local installed, registered, rendering
local rim, rimReady, rimAttempted, rimOwner, rimLayout, rimBase
local rimRevision = 0
local rimPieces = {
    "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
    "TopEdge", "BottomEdge", "LeftEdge", "RightEdge",
}
-- The dimensions that make a piece thicker.
local rimThickness = {
    TopLeftCorner = "WH", TopRightCorner = "WH", BottomLeftCorner = "WH", BottomRightCorner = "WH",
    TopEdge = "H", BottomEdge = "H", LeftEdge = "W", RightEdge = "W",
}

local function clearRim()
    rimRevision = rimRevision + 1
    rimOwner = nil
    if rim then pcall(rim.Hide, rim) end
end

function playerTooltip.enabled()
    return P.db.tooltipMembership == true
end

function playerTooltip.available()
    return registered == true
end

function playerTooltip.setEnabled(value)
    if type(value) ~= "boolean" or not registered then return false end
    P.db.tooltipMembership = value
    if not value then clearRim() end
    return true
end

-- Line 1 is the label and first reason; line 2 (if any) is the second reason, then a "+N" for the rest.
local function blacklistText(text, ids)
    if not A.validReasons(ids) then return text end
    local rest = {}
    for i = 2, #ids do rest[#rest + 1] = ids[i] end
    return text .. " · " .. A.reasonLabel(ids[1]), #rest > 0 and A.reasonText(rest, " · ", 1) or nil
end

-- The Guild lookup of a region; nil while guild membership is unsettled or outside a guild.
local function guildLookup(region)
    local G = P.GuildBlacklist
    if type(G) ~= "table" or type(G.bannerLookup) ~= "function" then return end
    return (G.bannerLookup(region))
end

-- Reason ids of the Guild Blacklist row for a full name, else nil; nil too while guild membership is unsettled.
local function guildReasons(region, name)
    local lookup = P.CharacterName.IsComplete(name) and guildLookup(region)
    if not lookup then return end
    local id, _, ids = lookup(name)
    if id then return ids or {} end
end

-- The shown player: standing, then kind and source by the display policy. A GUID match shows its record under any saved name.
local function standingOf(store, region, name, guid)
    local S = P.SavedStanding
    local standing = S.of(store, region, name, guid, guildLookup(region))
    local kind, source = S.display(standing)
    return standing, kind, source
end

local function isPrimary(tooltip, data)
    local primary = read(member(tooltip, "GetPrimaryTooltipData"), tooltip)
    return safeTable(primary) and safeTable(data) and rawequal(primary, data)
end

local function safeTooltip(tooltip)
    return read(member(tooltip, "IsForbidden"), tooltip) == false
end

local function canAnchor(frame)
    return read(member(frame, "IsAnchoringRestricted"), frame) == false
        and read(member(frame, "IsAnchoringSecret"), frame) == false
end

local unitTokens = {"mouseover", "target"}

-- Party/raid frames build the tooltip with GetUnit(token) while "mouseover" is still stale.
local function frameToken(tooltip)
    local info = read(member(tooltip, "GetPrimaryTooltipInfo"), tooltip)
    if member(info, "getterName") ~= "GetUnit" then return end
    local token = member(member(info, "getterArgs"), 1)
    if type(token) == "string" and token ~= "" then return token end
end

-- Unit frames build the tooltip for a frame token or "target" while "mouseover" can lag; match by tooltip guid.
local function tooltipUnit(tooltip, data, store, region)
    local want = member(data, "guid")
    if not readable(want) then return end
    local tokens, first = {}, frameToken(tooltip)
    if first and first ~= "mouseover" and first ~= "target" then tokens[1] = first end
    for _, token in ipairs(unitTokens) do tokens[#tokens + 1] = token end
    for _, token in ipairs(tokens) do
        local seen = A.unitReader.guid(token)
        -- Skip a token whose GUID differs from the tooltip GUID; the read returns nil when unreadable.
        if seen == want then
            local name, guid = A.playerAddIdentity(token, store, region)
            if name and guid == want then return token, name, guid end
        end
    end
end

local function rimSource(tooltip, data)
    if not safeTooltip(tooltip) or not canAnchor(tooltip) then return end
    local info = read(member(tooltip, "GetPrimaryTooltipInfo"), tooltip)
    local owner = member(info, "tooltipData")
    local getter = member(info, "getterName")
    if (getter ~= "GetWorldCursor" and getter ~= "GetUnit") or not safeTable(owner)
        or not safeTable(data) or not rawequal(owner, data) then return end
    local slice = member(tooltip, "NineSlice")
    if not canAnchor(slice) then return end
    local layout = read(member(slice, "GetFrameLayoutType"), slice)
    if layout == "TooltipDefaultLayout" or layout == "TooltipDefaultDarkLayout" then return slice, layout end
end

local function createRim(tooltip)
    rimAttempted = true
    local hook = member(tooltip, "HookScript")
    if not readable(hooksecurefunc) or type(hooksecurefunc) ~= "function"
        or type(member(tooltip, "ClearHandlerInfo")) ~= "function"
        or read(hook, tooltip, "OnHide", clearRim) ~= true
        or read(hook, tooltip, "OnTooltipCleared", clearRim) ~= true
        or not pcall(hooksecurefunc, tooltip, "ClearHandlerInfo", clearRim) then return end

    local frame = read(CreateFrame, "Frame", nil, tooltip)
    if not safeTable(frame) then return end
    rim = frame
    frame:Hide()
    frame:EnableMouse(false)
    frame:EnableMouseWheel(false)
    rimReady = true
end

local function ownsRim(tooltip, owner, revision)
    local store, region, data = owner.store, owner.region, owner.data
    if A.store ~= store or A.region ~= region or revision ~= rimRevision or not playerTooltip.enabled() then return false end
    local ledger = A.encounterLedger
    local now = owner.membership == "blacklist" and ledger.now() or nil
    local token, name, guid = tooltipUnit(tooltip, data, store, region)
    if token ~= owner.token or name ~= owner.name or guid ~= owner.guid then return false end
    local slice, layout = rimSource(tooltip, data)
    if not rawequal(slice, owner.slice) or layout ~= owner.layout or not isPrimary(tooltip, data)
        or member(data, "guid") ~= guid or read(GetCurrentRegion) ~= region then return false end
    local standing, kind, source = standingOf(store, region, name, guid)
    if owner.membership == "guild" then
        return source == "guild"
            and A.store == store and A.region == region and revision == rimRevision and playerTooltip.enabled()
    end
    local record = standing.record
    return source == "personal" and record.id == owner.id and kind == owner.membership
        and (owner.membership ~= "blacklist" or ledger.matchesBlacklistGuid(record, guid, now))
        and A.store == store and A.region == region and revision == rimRevision and playerTooltip.enabled()
end

local function positive(value)
    return type(value) == "number" and value > 0 and value < math.huge
end

-- The layout's own piece sizes, read before any growth; nil unless every thickness is readable.
local function rimSizes()
    local sizes = {}
    for name, dims in pairs(rimThickness) do
        local piece = member(rim, name)
        local w, h = read(member(piece, "GetWidth"), piece), read(member(piece, "GetHeight"), piece)
        if (dims:find("W") and not positive(w)) or (dims:find("H") and not positive(h)) then return end
        sizes[name] = {w, h}
    end
    return sizes
end

-- One physical pixel in rim units (PixelUtil's factor over the effective scale); nil when unreadable.
local function rimPixel()
    local factor = read(member(PixelUtil, "GetPixelToUIUnitFactor"))
    local scale = read(member(rim, "GetEffectiveScale"), rim)
    if positive(factor) and positive(scale) then return factor / scale end
end

-- Outer edge one pixel past the NineSlice and each piece one pixel thicker, so the inner edge stays put.
-- Without a readable pixel size or layout size the border is the NineSlice's own.
local function placeRim(slice)
    rim:ClearAllPoints()
    rimBase = rimBase or rimSizes()
    local px = rimBase and rimPixel()
    if px and not P.Signals.try(function()
        rim:SetPoint("TOPLEFT", slice, "TOPLEFT", -px, px)
        rim:SetPoint("BOTTOMRIGHT", slice, "BOTTOMRIGHT", px, -px)
    end) then
        px = nil
        rim:ClearAllPoints()
    end
    if not px then rim:SetAllPoints(slice) end
    if not rimBase then return end
    for name, size in pairs(rimBase) do
        local piece = member(rim, name)
        local dims = rimThickness[name]
        if dims:find("W") then read(member(piece, "SetWidth"), piece, size[1] + (px or 0)) end
        if dims:find("H") then read(member(piece, "SetHeight"), piece, size[2] + (px or 0)) end
    end
end

local function showRim(tooltip, owner, color, revision)
    if revision ~= rimRevision or not playerTooltip.enabled() then return end
    local slice, layout = rimSource(tooltip, owner.data)
    if not slice then return end
    owner.slice, owner.layout = slice, layout
    local level = read(member(slice, "GetFrameLevel"), slice)
    if type(level) ~= "number" or not (level >= 0 and level < math.huge) then return end
    if rimLayout ~= layout then
        local apply = member(NineSliceUtil, "ApplyLayoutByName")
        if type(apply) ~= "function" then return end
        if not rimAttempted then createRim(tooltip) end
        if not rimReady or revision ~= rimRevision or not pcall(apply, rim, layout) then return end
        rimBase = nil
        local disableSharpening = member(NineSliceUtil, "DisableSharpening")
        if type(disableSharpening) == "function" then pcall(disableSharpening, rim) end
    end
    local center = member(rim, "Center")
    local hide = member(center, "Hide")
    if type(hide) ~= "function" then return end
    hide(center)
    for _, name in ipairs(rimPieces) do
        local piece = member(rim, name)
        local atlas = read(member(piece, "GetAtlas"), piece)
        local tint, desaturate = member(piece, "SetVertexColor"), member(piece, "SetDesaturated")
        if type(atlas) ~= "string" or atlas == "" or type(tint) ~= "function" or type(desaturate) ~= "function" then return end
        desaturate(piece, true)
        tint(piece, color[1], color[2], color[3], 1)
    end
    rimLayout = layout
    rim:SetFrameLevel(level + 1)
    placeRim(slice)
    if not ownsRim(tooltip, owner, revision) then return end
    rimOwner = owner
    rim:Show()
    if revision ~= rimRevision then clearRim() end
end

local function render(tooltip, data, revision)
    if not playerTooltip.enabled() or not safeTooltip(tooltip) or not isPrimary(tooltip, data) then return end

    local store, region = A.store, A.region
    local token, name, guid = tooltipUnit(tooltip, data, store, region)
    if not token then return end

    local standing, kind, source = standingOf(store, region, name, guid)
    local record = standing.record
    local label = kind and labels[kind]
    if not label then return end
    local ledger = A.encounterLedger
    local now = kind == "blacklist" and source == "personal" and ledger.now() or nil

    local addLine = member(tooltip, "AddLine")
    if type(addLine) ~= "function" or not safeTooltip(tooltip)
        or read(GetCurrentRegion) ~= region or not A.unitReader.identitySafe(token)
        or A.unitReader.guid(token) ~= guid
        or not isPrimary(tooltip, data) or member(data, "guid") ~= guid
        or A.store ~= store or A.region ~= region or revision ~= rimRevision or not playerTooltip.enabled() then return end
    local color = label[2]
    local text, second = P.L(label[1])
    if source == "guild" then
        local ids = guildReasons(region, name)
        if ids == nil then return end
        text, second = blacklistText(text, ids)
    elseif kind == "blacklist" then
        if not ledger.matchesBlacklistGuid(record,guid,now) then return end
        text, second = blacklistText(text, record.reasonIds)
    end
    local owner = {token=token, store=store, region=region, data=data, name=name, guid=guid, id=record and record.id, membership=source == "guild" and "guild" or kind}
    addLine(tooltip, text, color[1], color[2], color[3])
    if second then addLine(tooltip, second, color[1], color[2], color[3]) end
    showRim(tooltip, owner, label[3], revision)
end

local report = P.Signals.reporter()
local function annotate(tooltip, data)
    if not registered or not safeTable(tooltip) or not rawequal(tooltip, GameTooltip) or rendering then return end
    rendering = true
    local ok, err = pcall(function()
        local owner = rimOwner
        if owner and safeTable(data) and safeTable(owner.data) and not rawequal(owner.data, data)
            and ownsRim(tooltip, owner, rimRevision) and rimOwner == owner then return end
        clearRim()
        render(tooltip, data, rimRevision)
    end)
    rendering = false
    if not ok then clearRim(); report(err) end
end

function playerTooltip.install()
    if installed or not A.store then return end
    local register = member(TooltipDataProcessor, "AddTooltipPostCall")
    local unitType = member(member(Enum, "TooltipDataType"), "Unit")
    if type(register) ~= "function" or type(unitType) ~= "number" then return end
    installed = true
    registered = pcall(register, unitType, annotate)
end
