-- Shared Settings widgets and layout helpers; the pane in Settings.lua composes them.
local P=WhowhoPreview
local C=P.colors
local L=P.L

local defaultRow={padding=8,lineGap=3,minHeight=56}

local function position(widget,x,y)
    widget:ClearAllPoints(); widget:SetPoint("TOPLEFT",x,-y)
end

-- A click on the rail outside the thumb puts the thumb's centre under the cursor.
-- A native track click may already move the value before OnMouseDown (see Settings.lua scale slider); then the thumb is
-- under the cursor and this returns early. The Lua jump is the fallback; both map to the same value.
local function jumpToCursor(bar)
    local top,thumbHeight=bar:GetTop(),bar:GetThumbTexture():GetHeight()
    local lo,hi=bar:GetMinMaxValues()
    local travel=bar:GetHeight()-thumbHeight
    if not top or travel<=0 or hi<=lo then return end
    local _,cursor=GetCursorPosition()
    local offset=top-cursor/bar:GetEffectiveScale()
    local thumbTop=(bar:GetValue()-lo)/(hi-lo)*travel
    if offset>=thumbTop and offset<=thumbTop+thumbHeight then return end
    local fraction=math.max(0,math.min(1,(offset-thumbHeight/2)/travel))
    bar:SetValue(math.floor(lo+fraction*(hi-lo)+.5))
end

-- Brighter while the pointer is over the bar or a press is held.
local function paintThumb(bar)
    P.SetPaletteTint(bar:GetThumbTexture(),(bar.hovered or bar.pressed) and C.text or C.muted)
end

-- Ledger scrollbar for a ScrollFrame, hidden until its owner shows it: a dark rail with a lighter thumb.
-- Raised above the view's content and widened so no row swallows the grab.
local function scrollBar(parent,view)
    local bar=CreateFrame("Slider",nil,parent)
    bar:SetOrientation("VERTICAL"); bar:SetWidth(12)
    bar:SetValueStep(1); bar:SetObeyStepOnDrag(true)
    -- EnableMouse is required: Blizzard's MinimalSliderTemplate sets it explicitly.
    bar:EnableMouse(true); bar:SetHitRectInsets(-4,-4,0,0)
    -- Above the scroll-child rows, below the modal scrim.
    bar:SetFrameLevel(view:GetFrameLevel()+5)
    bar.rail=bar:CreateTexture(nil,"BACKGROUND")
    bar.rail:SetPoint("TOPLEFT",2,0); bar.rail:SetPoint("BOTTOMRIGHT",-2,0)
    -- C.line is the same dark grey on every palette; controlTrack is as bright as the thumb on most.
    P.SetPaletteFill(bar.rail,C.line)
    bar:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
    paintThumb(bar)
    -- Programmatic range/value syncs must not scroll the view again.
    bar:SetScript("OnValueChanged",function(_,value) if not view.syncing then view:SetVerticalScroll(math.max(0,value)) end end)
    bar:SetScript("OnEnter",function(self) self.hovered=true; paintThumb(self) end)
    -- A release outside the bar may not reach OnMouseUp: a leave without the button held ends the press.
    bar:SetScript("OnLeave",function(self) self.hovered=false; self.pressed=self.pressed and IsMouseButtonDown("LeftButton"); paintThumb(self) end)
    bar:SetScript("OnMouseDown",function(self,button)
        if button~="LeftButton" then return end
        self.pressed=true; paintThumb(self); jumpToCursor(self)
    end)
    bar:SetScript("OnMouseUp",function(self) self.pressed=false; paintThumb(self) end)
    bar:SetScript("OnHide",function(self) self.hovered=false; self.pressed=false; paintThumb(self) end)
    bar:Hide(); view.scrollbar=bar
    return bar
end

-- Thumb length follows the visible share but stays 24..75 % of the track: a long thumb leaves no room to drag.
local function sizeThumb(bar,viewHeight,bodyHeight)
    local length=math.min(math.floor(viewHeight*.75),math.max(24,math.floor(viewHeight*viewHeight/bodyHeight)))
    bar:GetThumbTexture():SetSize(6,math.min(viewHeight,math.max(1,length)))
end

-- Range and value change together under the guard: the client clamps and fires OnValueChanged on a new range.
local function syncBar(view,offset,range)
    view.syncing=true
    if range then view.scrollbar:SetMinMaxValues(0,range) end
    view.scrollbar:SetValue(offset); view.syncing=false
end

local contentTop=123
local function scrollPage(parent)
    local view=CreateFrame("ScrollFrame",nil,parent)
    view:SetPoint("TOPLEFT",0,-contentTop)
    view:SetClipsChildren(true)
    local content=CreateFrame("Frame",nil,view)
    view:SetScrollChild(content)
    scrollBar(parent,view)
    view:SetScript("OnMouseWheel",function(self,delta)
        local offset=math.max(0,math.min(self:GetVerticalScrollRange(),self:GetVerticalScroll()-32*delta))
        self:SetVerticalScroll(offset)
        syncBar(view,offset)
    end)
    return view,content
end

local function arrangeScroll(view,content,width,viewHeight,bodyHeight)
    content:SetSize(width,bodyHeight)
    view:SetSize(width,viewHeight)
    local limit=math.max(0,bodyHeight-viewHeight)
    view:EnableMouseWheel(limit>0)
    view:SetVerticalScroll(math.min(view:GetVerticalScroll(),limit))
    local bar=view.scrollbar
    bar:SetShown(limit>0)
    if limit>0 then
        bar:ClearAllPoints(); bar:SetPoint("TOPRIGHT",view,"TOPRIGHT",-6,0); bar:SetHeight(viewHeight)
        sizeThumb(bar,viewHeight,bodyHeight)
    end
    -- Whole-number range: the bar steps by 1, so a fractional end would be out of reach of a drag.
    syncBar(view,view:GetVerticalScroll(),math.ceil(limit))
end

local function paintSwatch(button)
    local checked=not not button:GetChecked()
    button.mark:SetShown(checked)
    button.ring:SetShown(checked or button.hovered==true)
    button.ring:SetVertexColor(unpack(checked and C.text or C.muted))
end

-- Achievement fact for a Settings action; the engine is optional and never breaks the handler.
local function report(kind)
    local engine=P.Achievements
    if engine then pcall(function() engine.report({kind=kind,region=P.manual.region}) end) end
end

local swatchHitSize,swatchGap=30,8
local function interfaceSwatch(parent,preset)
    local button=CreateFrame("CheckButton",nil,parent)
    button:SetSize(swatchHitSize,swatchHitSize)
    local circle=CreateFrame("Frame",nil,button)
    circle:SetSize(20,20); circle:SetPoint("CENTER")
    local fill=P.Material(circle,"RoundFill")
    fill:SetVertexColor(unpack(preset.swatch))
    button.ring=P.Material(circle,"RoundEdge",nil,"ARTWORK")
    -- Outside the circle, so a pale swatch cannot swallow the ring.
    button.ring:ClearAllPoints(); button.ring:SetSize(26,26); button.ring:SetPoint("CENTER")
    button.mark=P.Glyph(circle,"online",12,preset.swatchInk)
    button.mark:SetPoint("CENTER")
    button:SetScript("OnClick",function(self)
        local before=P.db.interfaceColor
        P.SetInterfaceColor(preset.id)
        self:SetChecked(true)
        if P.db.interfaceColor~=before then report("palette") end
    end)
    P.BindButtonFeedback(button,paintSwatch)
    P.Tooltip(button,L(preset.label))
    button:HookScript("OnHide",P.HideTooltip)
    P.BindPalette(button,function(self,id)
        self:SetChecked(id==preset.id)
        paintSwatch(self)
    end)
    return button
end

local function label(text,role,color,parent)
    local f=P.Label(parent,L(text),role,color)
    f:SetJustifyH("LEFT")
    return f
end

local function slider(parent,enabled)
    local control=CreateFrame("Slider",nil,parent)
    control:SetSize(142,24); control:SetOrientation("HORIZONTAL")
    local track=control:CreateTexture(nil,"BACKGROUND")
    track:SetPoint("LEFT",0,0); track:SetPoint("RIGHT",0,0); track:SetHeight(3)
    P.SetPaletteFill(track,enabled and C.controlTrack or C.line)
    control:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
    local thumb=control:GetThumbTexture(); thumb:SetSize(10,16); P.SetPaletteTint(thumb,enabled and C.copper or C.disabled)
    -- Filled part of the track, up to the handle; a disabled slider stays unfilled.
    control.fill=control:CreateTexture(nil,"BORDER")
    control.fill:SetPoint("LEFT",0,0); control.fill:SetPoint("RIGHT",thumb,"CENTER",0,0); control.fill:SetHeight(3)
    P.SetPaletteFill(control.fill,C.copper)
    control.fill:SetShown(enabled)
    if not enabled then control:Disable() end
    return control
end

local function toggleRow(arrange,parent,caption,description,unavailable,get,set,available,onChanged)
    local control=CreateFrame("CheckButton",nil,parent)
    local edge=P.Paint(control,C.line)
    local surface=control:CreateTexture(nil,"BACKGROUND",nil,1)
    surface:SetPoint("TOPLEFT",edge,"TOPLEFT",1,-1)
    surface:SetPoint("BOTTOMRIGHT",edge,"BOTTOMRIGHT",-1,1)
    P.SetPaletteFill(surface,C.raised)
    control:SetScript("OnEnter",function(self)
        if self:IsEnabled() then P.SetPaletteFill(surface,C.hover); self.hovered=true; P.PaintChoice(self) end
    end)
    local function clearHover() P.SetPaletteFill(surface,C.raised); control.hovered=false; P.PaintChoice(control) end
    control:SetScript("OnLeave",clearHover)
    control:SetScript("OnHide",clearHover)
    local heading=label(caption,"body",C.text,control)
    local help=label("","small",C.muted,control)
    control.label=heading; control.help=help
    P.Choice(control,"check")
    local function sync(canToggle)
        canToggle=canToggle==true
        local on=canToggle and get()
        control:SetChecked(on)
        control.box:SetShown(canToggle)
        P.SetChoice(control,on)
        local detail
        if canToggle then detail=description else detail=unavailable end
        help:SetText(detail and L(detail) or "")
        help:SetShown(detail~=nil)
    end
    control:SetScript("OnClick",function()
        local before=get()
        local changed=set(not before)
        sync(changed)
        arrange()
        local after=get()
        if changed and before~=after and onChanged then onChanged(after) end
    end)
    control:SetEnabled(available)
    sync(available)
    return {control=control,heading=heading,help=help}
end

local function arrangeSlider(x,caption,control,percent,y,limit,maxWidth)
    local gap,percentWidth=8,40
    local sliderX=x+math.ceil(caption:GetUnboundedStringWidth())+gap
    local sliderWidth=math.max(1,math.min(maxWidth or 240,limit-sliderX-percentWidth-gap))
    position(caption,x,y)
    caption:SetHeight(32); caption:SetJustifyV("MIDDLE")
    position(control,sliderX,y+4); control:SetWidth(sliderWidth)
    position(percent,sliderX+sliderWidth+gap,y)
    percent:SetHeight(32); percent:SetJustifyV("MIDDLE")
    percent:SetWidth(percentWidth); percent:SetJustifyH("RIGHT")
    return sliderX+sliderWidth+gap+percentWidth
end

local function arrangeToggle(x,content,row,y,layout)
    layout=layout or defaultRow
    local textWidth=content-54
    row.heading:SetWidth(textWidth); row.heading:SetWordWrap(true)
    row.help:SetWidth(textWidth); row.help:SetWordWrap(true)
    local headingHeight=math.ceil(row.heading:GetStringHeight())
    local hasHelp=row.help:IsShown()
    local helpOffset=headingHeight+layout.lineGap
    local textHeight=hasHelp and helpOffset+math.ceil(row.help:GetStringHeight()) or headingHeight
    local minHeight=hasHelp and layout.minHeight or layout.singleLineHeight or layout.minHeight
    local height=math.max(minHeight,textHeight+2*layout.padding)
    local headingY=(layout.center or not hasHelp) and math.floor((height-textHeight)/2) or layout.padding
    position(row.control,x,y); row.control:SetSize(content,height)
    -- Floor removes the half-unit offset of odd-height rows; the box border is in its .tga, so it cannot vanish.
    row.control.box:ClearAllPoints()
    row.control.box:SetPoint("TOPRIGHT",row.control,"TOPRIGHT",-14,-math.floor((height-row.control.box:GetHeight())/2))
    position(row.heading,14,headingY)
    position(row.help,14,headingY+helpOffset)
    return y+height
end

-- Volume slider with its % label (control.percent) for one sound channel.
local function soundSlider(parent,channel,available)
    local control=slider(parent,available)
    control:SetMinMaxValues(0,100)
    control:SetValueStep(1); control:SetObeyStepOnDrag(true)
    control:SetValue(channel.volume())
    control.percent=label(channel.volume().."%","body",C.body,parent)
    control:SetScript("OnValueChanged",function(_,value)
        control.percent:SetText(channel.setVolume(value).."%")
    end)
    return control
end

-- Flat Test sound button; earns the testSound fact only when the sound played.
local function testSoundButton(parent,channel,available)
    local button=P.Button(parent,L("Test sound"),1,32,function()
        if channel.preview() then report("testSound") end
    end)
    P.RoundButton(button)
    P.SetEnabled(button,available)
    return button
end

-- Right-hand pane in the roster detail frame: raised fill, left edge. A section is a title, an optional
-- meta line and label/value rows (small muted label, semibold value, solid rule), laid out by Arrange.
local rowPad=6
local function sidePane(parent)
    local side=CreateFrame("Frame",nil,parent)
    P.Paint(side,C.raised); P.PaneEdge(side,"LEFT")
    side.sections={}
    function side:Section(key,title,meta,captions)
        local s=CreateFrame("Frame",nil,self)
        s.title=label(title,"record",C.text,s)
        if meta then s.meta=P.Label(s,meta,"meta",C.muted); s.meta:SetJustifyH("LEFT") end
        s.rows={}
        for i,caption in ipairs(captions or {}) do
            local value=P.Label(s,"","action",C.text); value:SetJustifyH("RIGHT")
            local rule=s:CreateTexture(nil,"BORDER")
            rule:SetHeight(1); P.SetPaletteFill(rule,C.rowRule)
            s.rows[i]={caption=label(caption,"small",C.muted,s),value=value,rule=rule}
        end
        self.sections[key]=s
        return s
    end
    -- Sets s.bottom, the y under the last row, for content that follows.
    function side:Arrange(width,height)
        local inner=width-50
        for _,s in pairs(self.sections) do
            s:ClearAllPoints(); s:SetPoint("TOPLEFT"); s:SetSize(width,height)
            s.title:SetWidth(inner); position(s.title,25,23)
            local y=23+math.ceil(s.title:GetStringHeight())+8
            if s.meta then
                s.meta:SetWidth(inner); position(s.meta,25,y)
                y=y+math.ceil(s.meta:GetStringHeight())+10
            end
            for _,row in ipairs(s.rows) do
                row.caption:SetWidth(inner-60); position(row.caption,25,y+rowPad)
                row.value:SetWidth(56); position(row.value,25+inner-56,y+rowPad)
                row.rule:ClearAllPoints(); row.rule:SetPoint("TOPLEFT",s,"TOPLEFT",25,-(y+2*rowPad+20)); row.rule:SetWidth(inner)
                y=y+2*rowPad+21
            end
            s.bottom=y
        end
    end
    return side
end

P.SettingsControls={scrollBar=scrollBar,sizeThumb=sizeThumb,syncBar=syncBar,position=position,contentTop=contentTop,scrollPage=scrollPage,arrangeScroll=arrangeScroll,
    swatchHitSize=swatchHitSize,swatchGap=swatchGap,interfaceSwatch=interfaceSwatch,label=label,slider=slider,
    toggleRow=toggleRow,arrangeSlider=arrangeSlider,arrangeToggle=arrangeToggle,soundSlider=soundSlider,
    testSoundButton=testSoundButton,report=report,sidePane=sidePane}
