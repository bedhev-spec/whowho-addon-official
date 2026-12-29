-- Shared Settings widgets and layout helpers; the pane in Settings.lua composes them.
local P=WhowhoPreview
local C=P.colors
local L=P.L

local defaultRow={padding=8,lineGap=3,minHeight=56}

local function position(widget,x,y)
    widget:ClearAllPoints(); widget:SetPoint("TOPLEFT",x,-y)
end

-- Ledger scrollbar for a ScrollFrame: a plain track Frame with a Button thumb, built like Blizzard's ScrollBar
-- (Blizzard_SharedXML/Shared/Scroll/ScrollBar.lua). The view's scroll offset is the only state; the thumb is placed from it.
local pageStep,pageDelay,pageRepeat=.95,.5,.1

-- Brighter while the pointer is over the thumb or it is being dragged.
local function paintThumb(bar)
    if P.Dress("scrollThumb",bar) then return end
    local thumb=bar.thumb
    P.SetPaletteTint(thumb.fill,(thumb.hovered or bar.dragging) and C.text or C.muted)
end

-- Cursor distance below the track top in track units; the effective scale covers UI and window scale.
local function cursorOffset(bar)
    local top=bar:GetTop()
    if not top then return nil end
    local _,y=GetCursorPosition()
    return top-y/bar:GetEffectiveScale()
end

local function placeThumb(bar,offset)
    local travel,range=bar:GetHeight()-bar.thumb:GetHeight(),bar.range
    local top=(range>0 and travel>0) and math.max(0,math.min(travel,travel*offset/range)) or 0
    bar.thumbTop=top
    bar.thumb:ClearAllPoints(); bar.thumb:SetPoint("TOP",bar,"TOP",0,-top)
end

local function scrollTo(bar,offset)
    offset=math.max(0,math.min(bar.range,offset))
    bar.view:SetVerticalScroll(offset); placeThumb(bar,offset)
end

-- Ends a drag or a held track click; also the reset for hide and a lost mouse-up.
local function endPress(bar)
    bar.dragging=false
    bar.thumb:SetScript("OnUpdate",nil); bar:SetScript("OnUpdate",nil)
    paintThumb(bar)
end

-- True once the button is up; the press is then over.
local function letGo(bar)
    if IsMouseButtonDown("LeftButton") then return false end
    endPress(bar); return true
end

-- While the thumb is held it follows the cursor, keeping the offset grabbed at the press (Blizzard OnThumbMouseDown).
local dragThumb=P.Signals.guard(function(thumb)
    local bar=thumb:GetParent()
    if letGo(bar) then return end
    local _,y=GetCursorPosition()
    if y==bar.lastY then return end
    bar.lastY=y
    local offset,travel=cursorOffset(bar),bar:GetHeight()-thumb:GetHeight()
    if not offset or travel<=0 then return end
    local top=math.max(0,math.min(travel,offset-bar.grab))
    -- The raw end: a fractional overflow would round short of it.
    scrollTo(bar,top>=travel and bar.range or math.min(bar.range,math.floor(bar.range*top/travel+.5)))
end,function(thumb) letGo(thumb:GetParent()) end)

-- Track click: which way the cursor lies from the thumb (-1 up, 1 down, nil on the thumb).
local function cursorSide(bar)
    local offset=cursorOffset(bar)
    if not offset then return nil end
    if offset<bar.thumbTop then return -1 end
    if offset>bar.thumbTop+bar.thumb:GetHeight() then return 1 end
end

local function pageView(bar,direction)
    scrollTo(bar,math.floor(bar.view:GetVerticalScroll()+direction*pageStep*bar:GetHeight()+.5))
end

local holdTrack=P.Signals.guard(function(bar,dt)
    if letGo(bar) then return end
    bar.held=bar.held+dt
    if bar.held>bar.delay then
        bar.held,bar.delay=0,pageRepeat
        if cursorSide(bar)==bar.direction then pageView(bar,bar.direction) end
    end
end,letGo)

-- Page toward the cursor, then repeat after a delay while it stays past the thumb (Blizzard OnTrackMouseDown).
local function pressTrack(bar,button)
    if button~="LeftButton" or bar.range<=0 then return end
    local direction=cursorSide(bar)
    if not direction then return end
    pageView(bar,direction)
    bar.direction,bar.held,bar.delay=direction,0,pageDelay
    bar:SetScript("OnUpdate",holdTrack)
end

local function pressThumb(thumb,button)
    if button~="LeftButton" then return end
    local bar=thumb:GetParent()
    local offset=cursorOffset(bar)
    if not offset then return end
    bar.grab,bar.dragging=offset-bar.thumbTop,true
    bar.lastY=select(2,GetCursorPosition())
    paintThumb(bar); thumb:SetScript("OnUpdate",dragThumb)
end

-- Hidden until its owner shows it: a dark rail with a lighter thumb, raised above the view's rows.
local function scrollBar(parent,view)
    local bar=CreateFrame("Frame",nil,parent)
    bar:SetWidth(12); bar:EnableMouse(true); bar:SetHitRectInsets(-4,-4,0,0)
    -- Above the scroll-child rows, below the modal scrim.
    bar:SetFrameLevel(view:GetFrameLevel()+5)
    bar.view,bar.range,bar.thumbTop=view,0,0
    bar.rail=bar:CreateTexture(nil,"BACKGROUND")
    bar.rail:SetPoint("TOPLEFT",2,0); bar.rail:SetPoint("BOTTOMRIGHT",-2,0)
    -- C.line is the same dark grey on every palette; controlTrack is as bright as the thumb on most.
    P.SetPaletteFill(bar.rail,C.line)
    local thumb=CreateFrame("Button",nil,bar)
    thumb:SetSize(6,24); thumb:SetPoint("TOP",bar,"TOP")
    thumb:EnableMouse(true); thumb:SetHitRectInsets(-7,-7,0,0)
    thumb:SetFrameLevel(bar:GetFrameLevel()+1)
    thumb.fill=thumb:CreateTexture(nil,"ARTWORK"); thumb.fill:SetAllPoints()
    thumb.fill:SetTexture("Interface\\Buttons\\WHITE8X8")
    bar.thumb=thumb
    P.Dress("scrollBar",bar)
    paintThumb(bar)
    bar:SetScript("OnMouseDown",pressTrack)
    bar:SetScript("OnMouseUp",function(self,button) if button=="LeftButton" then endPress(self) end end)
    thumb:SetScript("OnMouseDown",pressThumb)
    thumb:SetScript("OnMouseUp",function(self,button) if button=="LeftButton" then endPress(self:GetParent()) end end)
    thumb:SetScript("OnEnter",function(self) self.hovered=true; paintThumb(self:GetParent()) end)
    thumb:SetScript("OnLeave",function(self) self.hovered=false; paintThumb(self:GetParent()) end)
    local function reset(self) self.thumb.hovered=false; endPress(self) end
    bar:SetScript("OnHide",reset)
    thumb:SetScript("OnHide",function(self) reset(self:GetParent()) end)
    bar:Hide(); view.scrollbar=bar
    return bar
end

-- Thumb length follows the visible share but stays 24..75 % of the track: a long thumb leaves no room to drag.
local function sizeThumb(bar,viewHeight,bodyHeight)
    local length=math.min(math.floor(viewHeight*.75),math.max(24,math.floor(viewHeight*viewHeight/bodyHeight)))
    bar.thumb:SetSize(6,math.min(viewHeight,math.max(1,length)))
end

-- Moves the thumb to the view's offset; a range, when given, is the scrollable overflow in pixels.
local function syncBar(view,offset,range)
    local bar=view.scrollbar
    if range then bar.range=range end
    placeThumb(bar,offset)
    -- A new range or thumb size moved the thumb under a held cursor: grab again so the next move does not jump.
    -- A cursor pinned past the track keeps its overshoot, so the thumb stays at the end until it comes back.
    if range and bar.dragging then
        local at=cursorOffset(bar)
        if not at then return endPress(bar) end
        local want=at-bar.grab
        if want>=0 and want<=bar:GetHeight()-bar.thumb:GetHeight() then bar.grab=at-bar.thumbTop end
    end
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
    syncBar(view,view:GetVerticalScroll(),limit)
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
    if engine then P.Signals.try(function() engine.report({kind=kind,region=P.manual.region}) end) end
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
    P.Dress("slider",control,track,enabled)
    return control
end

local function toggleRow(arrange,parent,caption,description,unavailable,get,set,available,onChanged)
    local control=CreateFrame("CheckButton",nil,parent)
    local edge=P.Paint(control,C.line)
    local surface=control:CreateTexture(nil,"BACKGROUND",nil,1)
    surface:SetPoint("TOPLEFT",edge,"TOPLEFT",1,-1)
    surface:SetPoint("BOTTOMRIGHT",edge,"BOTTOMRIGHT",-1,1)
    P.SetPaletteFill(surface,C.raised)
    P.Dress("settingRow",control,edge,surface)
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
    return {control=control,heading=heading,help=help,sync=sync}
end

-- A row like toggleRow with a segmented switch (P.CreateViewSwitch) in place of the box.
-- choices: {key,caption} pairs; set(key) returns true once saved. Arrange it with arrangeToggle.
local function choiceRow(parent,caption,description,choices,get,set)
    local control=CreateFrame("Frame",nil,parent)
    local edge=P.Paint(control,C.line)
    local surface=control:CreateTexture(nil,"BACKGROUND",nil,1)
    surface:SetPoint("TOPLEFT",edge,"TOPLEFT",1,-1)
    surface:SetPoint("BOTTOMRIGHT",edge,"BOTTOMRIGHT",-1,1)
    P.SetPaletteFill(surface,C.raised)
    P.Dress("settingRow",control,edge,surface)
    local row={control=control,heading=label(caption,"body",C.text,control),help=label(description,"small",C.muted,control)}
    local switch
    switch=P.CreateViewSwitch(control,function(key)
        if set(key) then switch:Paint(get()) end
    end,choices)
    switch:Paint(get())
    control.box=switch
    row.switch,row.reserve=switch,switch:GetWidth()
    return row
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
    -- A row with a wide control (reserve) stacks it under the text when the beside-the-text column would be narrower than this.
    local stacked=row.reserve~=nil and textWidth-row.reserve<180
    if row.reserve and not stacked then textWidth=textWidth-row.reserve end
    row.heading:SetWidth(textWidth); row.heading:SetWordWrap(true)
    row.help:SetWidth(textWidth); row.help:SetWordWrap(true)
    local headingHeight=math.ceil(row.heading:GetStringHeight())
    local hasHelp=row.help:IsShown()
    local helpOffset=headingHeight+layout.lineGap
    local textHeight=hasHelp and helpOffset+math.ceil(row.help:GetStringHeight()) or headingHeight
    local minHeight=hasHelp and layout.minHeight or layout.singleLineHeight or layout.minHeight
    local stack=stacked and row.control.box:GetHeight()+8 or 0
    local pad=P.LayoutMetrics.cellPad
    local height=math.max(minHeight+2*pad,textHeight+stack+2*(layout.padding+pad))
    local headingY=(layout.center or not hasHelp) and math.floor((height-textHeight-stack)/2) or layout.padding+pad
    position(row.control,x,y); row.control:SetSize(content,height)
    -- Floor removes the half-unit offset of odd-height rows; the box border is in its .tga, so it cannot vanish.
    row.control.box:ClearAllPoints()
    if stacked then
        row.control.box:SetPoint("TOPLEFT",row.control,"TOPLEFT",14,-(headingY+textHeight+8))
    else
        row.control.box:SetPoint("TOPRIGHT",row.control,"TOPRIGHT",-14,-math.floor((height-row.control.box:GetHeight())/2))
    end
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

-- PvE groups, players and PvP groups kept for this region; a nil slot (shown as a dash) when that list is unreadable.
local function groupCounts()
    local store,region=P.GroupStore and P.GroupStore.active,P.manual.region
    local counts={}
    if not store or not region then return counts end
    if store.usable(region) then counts[1],counts[2]=#store.groups(region),store.playerCount(region) end
    if store.pvp.usable(region) then counts[3]=#store.pvp.groups(region) end
    return counts
end

-- Right-hand pane in the roster detail frame: raised fill, left edge. A section is a title, an optional
-- meta line and label/value rows (small muted label, semibold value, solid rule), laid out by Arrange.
local rowPad=6
local function sidePane(parent)
    local side=CreateFrame("Frame",nil,parent)
    P.Dress("detailPane",side,P.Paint(side,C.raised)); P.PaneEdge(side,"LEFT")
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
        local D=P.LayoutMetrics
        local inner=width-50
        for _,s in pairs(self.sections) do
            s:ClearAllPoints(); s:SetPoint("TOPLEFT"); s:SetSize(width,height)
            -- With a band the title's first line centres in it.
            s.title:SetWidth(inner); local line=P.FirstLine(s.title)
            local titleY=D.headAt(true,line,23)
            position(s.title,25,titleY)
            local titleHeight=math.ceil(s.title:GetStringHeight())
            P.Dress("detailHead",s,titleY,line,titleHeight,true)
            local y=titleY+titleHeight+8+D.headGap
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
    toggleRow=toggleRow,choiceRow=choiceRow,arrangeSlider=arrangeSlider,arrangeToggle=arrangeToggle,soundSlider=soundSlider,
    testSoundButton=testSoundButton,report=report,sidePane=sidePane,groupCounts=groupCounts}
