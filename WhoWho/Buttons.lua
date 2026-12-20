-- Buttons, tabs, chips and checkbox/radio choices.
local P = WhowhoPreview
local C = P.colors
local function updateButton(b)
    if P.Dress("button",b) then return end
    local enabled=b:IsEnabled()
    local hovered=enabled and b.hovered
    local pressed=hovered and b.pressed
    if b.underline then
        local selected=b.selected==true
        if b.tabSelected~=selected then
            b.tabSelected=selected
            P.FontSize(b.label,13,selected and "semi" or nil)
        end
        b.underline:SetShown(selected)
        b.background:SetColorTexture(unpack(selected and C.selected or C.clear))
        b.label:SetTextColor(unpack(pressed and C.copperHover or (hovered or selected) and C.text or C.muted))
        return
    end
    if b.rounded then
        -- Disabled reads as an outline for every kind: no fill, a faint edge, a muted label.
        local fill,edge,ink=C.clear,C.line,C.muted
        if enabled and b.rounded=="primary" then
            if b.destructive then fill,edge,ink=pressed and C.dangerPressed or hovered and C.dangerHover or C.danger,C.dangerEdge,C.text
            else fill,edge,ink=pressed and C.copperPressed or hovered and C.copperHover or C.copper,C.copperEdge,C.ink end
        elseif enabled then
            fill,edge,ink=pressed and C.secondaryPressed or hovered and C.secondaryHover or C.secondary,C.secondaryEdge,C.secondaryText
        end
        b.flatFill:SetVertexColor(unpack(fill))
        for _,part in ipairs(b.flatEdge) do part:SetVertexColor(unpack(edge)) end
        b.label:SetTextColor(unpack(ink))
        if b.icon then b.icon:SetVertexColor(unpack(not enabled and b.iconOnly and C.disabled or ink)) end
        return
    end
    if not b.skin then
        local color=b.baseColor
        if b.iconOnly then
            color=pressed and C.actionPressed or hovered and C.actionHover or color
        elseif b.selected then
            color=pressed and C.selectedPressed or hovered and C.selectedHover or b.selectedColor or C.selected
        else
            color=pressed and C.pressed or hovered and C.hover or b.marked and C.importMark or color
        end
        if b.edges then
            local edge=not enabled and C.rowRule or pressed and C.copper or C.line
            b.fill:SetVertexColor(unpack(color))
            for _,t in ipairs(b.edges) do t:SetVertexColor(unpack(edge)) end
        else
            b.background:SetColorTexture(unpack(color))
        end
        return
    end
    b.skin:SetTexture(P.media..(enabled and "LedgerButton.tga" or "LedgerDisabled.tga"))
    local color=not enabled and C.disabled or C.body
    b.label:SetTextColor(unpack(color)); if b.icon then b.icon:SetVertexColor(unpack(color)) end
    local tint=pressed and .76 or hovered and .92 or 1
    b.skin:SetVertexColor(tint,tint,tint,1)
    b.pressEdge:SetShown(pressed==true)
end
P.UpdateButton=updateButton
-- Flat skin: a white 4 px rounded fill and a 1 px edge ring, both tinted by updateButton.
local flatHeight,flatPad,iconGap=32,16,7
-- Width = icon group + label + 2 x padding, never below the width the caller asked for.
function P.FitButton(button,min)
    local width=button.label:GetUnboundedStringWidth()
    if button.icon and not button.iconOnly then width=width+button.icon:GetWidth()+iconGap end
    button:SetWidth(math.max(min or button.minWidth or 0,math.ceil(width)+2*flatPad))
end
function P.RoundButton(button,primary)
    button.rounded=primary and "primary" or "quiet"
    P.FontSize(button.label,14,primary and "semi" or nil)
    button.skin:Hide()
    button:SetHeight(flatHeight)
    button.flatFill=P.Material(button,"FlatFill",{5,5,5,5},"BACKGROUND")
    button.flatEdge={P.Material(button,"FlatEdge",{5,5,5,5},"BORDER")}
    button.pressEdge:Hide()
    button.minWidth=button:GetWidth()
    P.FitButton(button)
    P.BindPalette(button,updateButton)
end
function P.ResetButtonFeedback(button)
    button.hovered,button.pressed=false,false
    button.paintFeedback(button)
end
function P.BindButtonFeedback(button,paint)
    button.paintFeedback=paint
    button:HookScript("OnEnter",function(self)
        self.hovered=self:IsEnabled()
        paint(self)
    end)
    button:HookScript("OnLeave",P.ResetButtonFeedback)
    button:HookScript("OnHide",P.ResetButtonFeedback)
    button:HookScript("OnMouseDown",function(self,mouseButton)
        if mouseButton~="LeftButton" or not self:IsEnabled() then return end
        self.hovered,self.pressed=true,true
        paint(self)
    end)
    button:HookScript("OnMouseUp",function(self,mouseButton)
        if mouseButton~="LeftButton" or not self.pressed then return end
        self.pressed=false
        paint(self)
    end)
end
-- Both the text region and the icon use the full button's vertical center.
function P.ButtonContent(button,left,right,justify)
    local label=button.label
    label:ClearAllPoints()
    label:SetPoint("TOPLEFT",button,"TOPLEFT",left or 0,0)
    label:SetPoint("BOTTOMRIGHT",button,"BOTTOMRIGHT",-(right or 0),0)
    label:SetJustifyV("MIDDLE"); label:SetJustifyH(justify or "CENTER")
    label:SetWordWrap(false)
end
function P.Button(parent,text,width,height,click,style)
    local b=CreateFrame("Button",nil,parent)
    b.iconOnly=style=="action"
    b:SetSize(width,height)
    b.label=P.Label(b,text,"action"); P.ButtonContent(b)
    if style=="row" or style=="nav" or style=="action" then
        b.baseColor=C.clear; b.background=P.Paint(b,C.clear)
    else
        b.destructive=style=="Destructive"
        b.skin=P.Material(b,"Button",{4,4,4,4})
        b.pressEdge=b:CreateTexture(nil,"BORDER")
        b.pressEdge:SetPoint("TOPLEFT",b,"TOPLEFT",4,-2)
        b.pressEdge:SetPoint("TOPRIGHT",b,"TOPRIGHT",-4,-2)
        b.pressEdge:SetHeight(1)
        b.pressEdge:SetColorTexture(0,0,0,.4)
    end
    P.BindButtonFeedback(b,updateButton)
    if click then b:SetScript("OnClick",click) end
    if style=="row" or style=="nav" then P.BindPalette(b,updateButton) else updateButton(b) end
    return b
end
function P.TextTab(parent,caption,height,onClick,alternate)
    local b=P.Button(parent,caption,1,height,onClick,"nav")
    local label=b.label
    -- Keep the centered caption at its native size. Only the hit box and underline are sized.
    label:ClearAllPoints(); label:SetPoint("CENTER",b,"CENTER")
    local function measure(weight)
        P.FontSize(label,13,weight)
        local width=label:GetUnboundedStringWidth()
        if alternate then
            label:SetText(alternate)
            width=math.max(width,label:GetUnboundedStringWidth())
            label:SetText(caption)
        end
        return width
    end
    local normalWidth=measure()
    b:SetWidth(math.ceil(math.max(normalWidth,measure("semi")))+16)
    b.underline=b:CreateTexture(nil,"ARTWORK")
    b.underline:SetPoint("BOTTOMLEFT"); b.underline:SetPoint("BOTTOMRIGHT")
    b.underline:SetHeight(2); P.SetPaletteFill(b.underline,C.copper)
    updateButton(b)
    return b
end
function P.ButtonIcon(button,glyph,size)
    button.icon=P.ActionGlyph(button,glyph,size or 16,C.body)
    if button.iconOnly then
        button.icon:SetPoint("CENTER",button,"CENTER",0,0)
    else
        -- One natural-width caption anchor centers the whole icon + gap + text group.
        -- Its native width follows later caption changes, including Filters (3) and Mute chat.
        button.label:ClearAllPoints()
        button.label:SetPoint("CENTER",button,"CENTER",(button.icon:GetWidth()+iconGap)/2,0)
        button.icon:SetPoint("RIGHT",button.label,"LEFT",-iconGap,0)
    end
    updateButton(button)
    return button.icon
end
-- Icon-only button with the flat skin's rounded 1 px edge (line; copper pressed, rowRule disabled). The caption is hidden.
function P.BorderedIconButton(parent,caption,box,glyph,iconSize,click)
    local b=P.Button(parent,caption,box,box,click,"action")
    b.label:Hide(); P.ButtonIcon(b,glyph,iconSize)
    b.fill=P.Material(b,"FlatFill",{5,5,5,5},"BACKGROUND")
    b.edges={P.Material(b,"FlatEdge",{5,5,5,5},"BORDER")}
    P.BindPalette(b,updateButton)
    return b
end
-- Wrapping 20 px chips (caption on a bordered fill); Set lays labels out from x0,y and returns the bottom edge.
local chipHeight,chipPad,chipGap=20,8,6
function P.ChipFlow(parent)
    local pool,flow={},{}
    local function chip(index)
        if pool[index] then return pool[index] end
        local frame=CreateFrame("Frame",nil,parent)
        frame:SetHeight(chipHeight)
        local edge=P.Paint(frame,C.controlBorder)
        local inner=frame:CreateTexture(nil,"BORDER")
        inner:SetPoint("TOPLEFT",1,-1); inner:SetPoint("BOTTOMRIGHT",-1,1)
        P.SetPaletteFill(inner,C.hover)
        frame.text=P.Label(frame,"","meta",C.body)
        frame.text:SetPoint("CENTER")
        frame.text:SetWordWrap(false)
        P.Dress("chip",frame,edge,inner)
        pool[index]=frame
        return frame
    end
    function flow.Set(labels,w,y,x0)
        local x,rowY=0,y
        for index,text in ipairs(labels) do
            local frame=chip(index)
            frame.text:SetText(text)
            local width=math.min(w,math.ceil(frame.text:GetUnboundedStringWidth())+2*chipPad)
            if x>0 and x+width>w then x=0; rowY=rowY+chipHeight+chipGap end
            frame:ClearAllPoints(); frame:SetPoint("TOPLEFT",(x0 or 0)+x,-rowY); frame:SetWidth(width)
            frame:Show()
            x=x+width+chipGap
        end
        for index=#labels+1,#pool do pool[index]:Hide() end
        return rowY+chipHeight
    end
    function flow.Hide() for _,frame in ipairs(pool) do frame:Hide() end end
    return flow
end
function P.SetEnabled(button,enabled)
    button:SetEnabled(enabled)
    if enabled then updateButton(button) else P.ResetButtonFeedback(button) end
end
-- Shared checkbox ("check") and radio ("radio") for row-style buttons that own a label and background.
-- Setting button.selected then calling P.PaintChoice fills the box with the accent.
function P.Choice(button,kind)
    local radio=kind=="radio"
    local box=CreateFrame("Frame",nil,button)
    box:SetSize(radio and 18 or 17,radio and 18 or 17); box:SetPoint("LEFT",1,0)
    local slice=not radio and {5,5,5,5} or nil
    button.box=box
    box.fill=P.Material(box,radio and "RoundFill" or "FlatFill",slice,"BACKGROUND")
    box.edge=P.Material(box,radio and "RoundEdge" or "FlatEdge",slice,"BORDER")
    if radio then
        button.mark=box:CreateTexture(nil,"ARTWORK")
        button.mark:SetTexture(P.media.."LedgerRoundFill.tga"); button.mark:SetSize(8,8); button.mark:SetPoint("CENTER")
        P.SetPaletteTint(button.mark,C.ink)
    else
        button.mark=P.Glyph(box,"online",16,C.ink); button.mark:SetPoint("CENTER")
    end
    button.mark:SetShown(button.selected==true)
    P.Dress("choice",button,radio)
    P.BindPalette(button,P.PaintChoice)
end
function P.SetChoice(button,on)
    button.selected=on==true
    button.mark:SetShown(button.selected)
    P.PaintChoice(button)
end
function P.PaintChoice(button)
    if P.Dress("choicePaint",button) then return end
    local enabled=button:IsEnabled()
    local active=enabled and button.hovered
    if button.background then button.background:SetColorTexture(unpack(C.clear)) end
    button.label:SetTextColor(unpack(active and C.text or enabled and C.body or C.muted))
    local box=button.box
    if not box then return end
    local fill,edge=C.noteInset,active and C.body or enabled and C.controlBorder or C.line
    if button.selected then fill,edge=C.copper,C.copperEdge end
    box.fill:SetVertexColor(unpack(fill)); box.edge:SetVertexColor(unpack(edge))
    box:SetAlpha(enabled and 1 or .6)
end
function P.BindChoice(button)
    P.BindButtonFeedback(button,P.PaintChoice)
    P.PaintChoice(button)
end
function P.CopyNameButton(parent,caption,onClick,size,iconSize)
    local button=P.Button(parent,caption,size or 34,size or 34,onClick,"action")
    button.label:Hide()
    P.ButtonIcon(button,"copy",iconSize or 22)
    return button
end
