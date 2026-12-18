-- Page headers, note insets, text fields, tooltips, role icons and dialogs.
local P = WhowhoPreview
local C = P.colors
local I = P.ThemeInternal
local rgb,repaint,tintToReference,clearTint = I.rgb,I.repaint,I.tintToReference,I.clearTint
function P.PageHeader(parent,height)
    local band=parent:CreateTexture(nil,"BORDER",nil,-2)
    band:SetPoint("TOPLEFT"); band:SetPoint("TOPRIGHT"); band:SetHeight(height)
    P.SetPaletteFill(band,C.header)
    local rule=parent:CreateTexture(nil,"BORDER")
    rule:SetHeight(1); rule:SetColorTexture(unpack(C.line))
    rule:SetPoint("BOTTOMLEFT",band,"BOTTOMLEFT",0,0)
    rule:SetPoint("BOTTOMRIGHT",band,"BOTTOMRIGHT",0,0)
    P.Dress("pageHeader",band,rule,parent)
    return band
end
-- Text and scroll frames stay with their owning pane. The two textures never receive input.
function P.NoteInset(parent)
    local edge=parent:CreateTexture(nil,"BORDER",nil,-2)
    edge:SetColorTexture(unpack(C.line))
    local fill=parent:CreateTexture(nil,"BORDER",nil,-1)
    fill:SetPoint("TOPLEFT",edge,"TOPLEFT",1,-1)
    fill:SetPoint("BOTTOMRIGHT",edge,"BOTTOMRIGHT",-1,1)
    P.SetPaletteFill(fill,C.noteInset)
    P.Dress("noteInset",edge,fill,parent)
    return edge,fill
end
local fieldReference,focusReference=rgb("718086"),rgb("9CDCE0")
local function setFieldSkin(box,focused)
    if P.Dress("field",box,focused) then return end
    local skin=box.fieldSkin
    local enabled=box:IsEnabled()
    skin:SetTexture(P.media..(not enabled and "LedgerDisabled.tga" or focused and "LedgerFocus.tga" or "LedgerField.tga"))
    if enabled then
        local color,reference=C.controlBorder,fieldReference
        if focused then color,reference=C.copper,focusReference end
        P.BindPalette(skin,function(self) tintToReference(self,color,reference) end)
    else
        repaint[skin]=nil
        clearTint(skin)
    end
end
function P.SetFieldEnabled(box,enabled)
    box:SetEnabled(enabled)
    setFieldSkin(box,box:HasFocus())
end
function P.Field(parent,width,height,multiline)
    local box=CreateFrame("EditBox",nil,parent)
    box:SetFontObject("GameFontHighlight"); P.Type(box,"body"); P.Dress("fieldFont",box)
    box:SetSize(width,height); box:SetAutoFocus(false)
    box:SetTextColor(unpack(C.text)); box:SetTextInsets(12,12,4,4)
    box.fieldSkin=P.Material(multiline and parent or box,"Field",{4,4,4,4})
    setFieldSkin(box,false)
    box:SetScript("OnEditFocusGained",function(self) setFieldSkin(self,true) end)
    box:SetScript("OnEditFocusLost",function(self) setFieldSkin(self,false) end)
    if multiline then box:SetMultiLine(true) end
    return box
end
-- Search box shared by the list pages: magnifier, and a placeholder shown only while empty and unfocused.
function P.SearchField(parent,placeholder,width)
    local box=P.Field(parent,width,36)
    box:SetTextInsets(36,12,4,4)
    box.icon=P.Glyph(box,"search",20,C.muted); box.icon:SetPoint("LEFT",10,0)
    box.hint=P.PlaceLabel(box,placeholder,36,-10,"small",C.muted); box.hint:SetWordWrap(false)
    function box:UpdateHint() self.hint:SetShown((P.manual.text(self:GetText()) or "")=="" and not self:HasFocus()) end
    box:HookScript("OnEditFocusGained",function(self) self.hint:Hide() end)
    box:HookScript("OnEditFocusLost",function(self) self.hint:SetShown((P.manual.text(self:GetText()) or "")=="") end)
    return box
end
local tooltipOwner
function P.HideTooltip(owner)
    if owner and GameTooltip:GetOwner() == owner then GameTooltip:Hide() end
    if tooltipOwner == owner then tooltipOwner = nil end
end
function P.ClearTooltip()
    P.HideTooltip(tooltipOwner)
end
function P.ShowTooltip(owner, text, anchor)
    P.ClearTooltip()
    tooltipOwner = owner
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    GameTooltip:SetText(text, 1, 0.9, 0.7, 1, true)
    GameTooltip:Show()
end
function P.Tooltip(frame, text, anchor)
    frame:HookScript("OnEnter", function(self)
        local shown=text
        if type(text)=="function" then shown=text() end
        if shown then P.ShowTooltip(self, shown, anchor) end
    end)
    frame:HookScript("OnLeave", function(self) P.HideTooltip(self) end)
end

local roleSuffix = {TANK="tank", HEALER="heal", DAMAGER="dps"}
local roleAtlasPrefixes = {"groupfinder-icon-role-micro-", "groupfinder-icon-role-large-"}
P.roleNames = { TANK="Tank", HEALER="Healer", DAMAGER="DPS" }
function P.RoleIcon(parent, label, size, gap, role)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size, size)
    icon:SetVertexColor(1,1,1,1)
    label:SetJustifyV("MIDDLE")
    icon:SetPoint("RIGHT", label, "LEFT", -gap, 0)
    P.ShowRoleIcon(icon, role)
    return icon
end
local function bindRoleAtlas(icon, atlas)
    if icon:SetAtlas(atlas, false) == false then return false end
    return icon:GetAtlas() == atlas
end
function P.ShowRoleIcon(icon, role)
    icon:Hide()
    local suffix = roleSuffix[role]
    if not suffix or not icon.SetAtlas or not icon.GetAtlas then return end
    for _, prefix in ipairs(roleAtlasPrefixes) do
        -- Silent on purpose: a refused atlas is the expected miss, the next candidate or no icon follows.
        local ok, bound = pcall(bindRoleAtlas, icon, prefix .. suffix)
        if ok and bound then icon:Show(); return end
    end
end
-- Keep the outside press owned until release so it cannot activate another control.
function P.DismissOutside(menu, owner)
    local shield=CreateFrame("Frame",nil,owner)
    shield:SetAllPoints(UIParent); shield:SetFrameLevel(menu:GetFrameLevel()-1)
    shield:EnableMouse(true); shield:EnableMouseWheel(true); shield:Hide()
    shield:SetScript("OnMouseUp",function() menu:Hide() end)
    shield:SetScript("OnMouseWheel",function() end)
    menu:EnableMouse(true)
    menu:HookScript("OnShow",function() shield:Show() end)
    menu:HookScript("OnHide",function() shield:Hide() end)
    return shield
end

function P.CreateDialog(parent, name, backdrop)
    local f = CreateFrame("Frame", name, parent)
    f:SetSize(460, 260); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(backdrop and backdrop:GetFrameLevel()+1 or parent:GetFrameLevel()+10)
    f:SetToplevel(true); f:EnableMouse(true)
    -- White fill cut to the thin rim's outer octagon, tinted like the old sheet (242C30 by default).
    f.fill=P.Material(f,"DialogFill",{20,20,20,20}); P.SetPaletteTint(f.fill,C.raised)
    local rim=CreateFrame("Frame",nil,f); rim:SetAllPoints(f); rim:SetFrameLevel(f:GetFrameLevel()+3)
    f.rim=P.Material(rim,"RimThin",{20,20,20,20}); f:Hide()
    P.Dress("dialog",f)
    table.insert(UISpecialFrames, name)
    return f
end
