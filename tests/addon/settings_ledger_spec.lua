-- Settings Ledger controls: bronze checkboxes, flat Alerts buttons, page scrollbar. Simulated, not client-verified.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local function setup(saved)
    local p,s,e=H.fresh(root,saved,nil,{region=3,time=100})
    if saved and saved.language then e.GetLocale=function() return saved.language end end
    s:event("ADDON_LOADED","WhoWho")
    p.Toggle()
    local S=p.Shell
    S.window:Show(); S.nav.settings:Click()
    -- Control geometry is checked on the single column; the side pane has its own spec (settings_pane_spec).
    S.layoutMode="compact"
    return p,s,S,e
end
local TOGGLES={"tooltipMembership","liveSoundToggle","achievementSoundToggle","automaticTarget","automaticMouseover",
    "relogRefresh","automaticNameplates","guildBlacklistDefault","muteBlacklistWhispers","muteBlacklistPartyRaid",
    "muteBlacklistCityTrade","muteBlacklistGuild","skipDeleteConfirmation"}

do
    local p,_,S=setup()
    for _,key in ipairs(TOGGLES) do
        local row=S[key]
        check(row and row.box and row.box:GetWidth()==17 and not row.state,key.." is a P.Choice check with no On/Off label")
        check(row.box.fill and row.box.edge and row.mark and row.mark:GetParent()==row.box,key.." uses the shared bronze box")
    end
    local row=S.skipDeleteConfirmation
    S.settingsTabs.general:Click()
    check(not row.selected and not row.mark:IsShown(),"an off setting shows an empty box")
    local same=function(a,b) for i=1,3 do if math.abs(a[i]-b[i])>1e-6 then return false end end return true end
    check(same(row.box.fill.vertexColor,p.colors.noteInset),"off box is not bronze")
    row:Click()
    check(row.selected and row.mark:IsShown() and same(row.box.fill.vertexColor,p.colors.copper) and same(row.box.edge.vertexColor,p.colors.copperEdge),
        "clicking the row fills the box bronze")
    check(p.db.skipDeleteConfirmation==true and row:GetChecked(),"clicking the row saves the value")
    -- The box has no click target of its own; a click on it reaches the row.
    row.box:EnableMouse(false)
    row:Click()
    check(not row.selected and p.db.skipDeleteConfirmation==false and not row.mark:IsShown(),"clicking again clears it and saves")
end

do
    local _,_,S=setup()
    S.settingsTabs.general:Click()
    local parities={}
    local function sweep(tag)
        for _,width in ipairs({560,700,900,1400}) do
            S.settings:SetSize(width,700); S.settings:Arrange(width)
            for _,key in ipairs(TOGGLES) do
                local row=S[key]
                local h=row:GetHeight()
                local point={row.box:GetPoint(#row.box.points)}
                local y=point[5]
                check(point[1]=="TOPRIGHT" and y==math.floor(y) and y==-math.floor((h-17)/2),key.." box y is a whole pixel at width "..width..tag)
                parities[h%2]=true
            end
        end
    end
    sweep("")
    -- Tall wrapped captions give rows of odd height.
    for _,key in ipairs(TOGGLES) do S[key].label.GetStringHeight=function() return 61 end end
    sweep(" (tall captions)")
    check(parities[0] and parities[1],"rows of odd and even height were both checked")
end

do
    -- An unavailable setting stays disabled, shows its help and hides the box.
    local _,_,S=setup()
    S.settingsTabs.general:Click()
    local row=S.muteBlacklistGuild
    check(row:IsEnabled()==row.box:IsShown() and not row.selected,"box shows exactly when the row is available")
end

do
    local p,_,S=setup()
    S.settingsTabs.alerts:Click()
    for _,button in ipairs({S.testBannerButton,S.testSoundButton,S.achievementTestSoundButton}) do
        check(button.rounded=="quiet" and button.flatFill and button.flatEdge and not button.skin:IsShown(),"Alerts button uses the flat secondary skin")
        check(button:GetHeight()==32 and button:GetWidth()>=button.label:GetUnboundedStringWidth()+32,"Alerts button is sized to its label")
    end
    check(S.testSoundButton:GetWidth()==math.ceil(S.testSoundButton.label:GetUnboundedStringWidth())+32,"Test sound has no fixed minimum width")
end

do
    local _,s,S=setup()
    for _,tab in ipairs({"alerts","general"}) do
        S.settingsTabs[tab]:Click()
        local view
        for _,node in ipairs(s.nodes) do
            if node.kind=="ScrollFrame" and node.scrollbar and node:IsVisible() then view=node end
        end
        check(view,tab.." page has a scroll view with a scrollbar")
        local bar=view.scrollbar
        S.settings:SetSize(900,3000); S.settings:Arrange(900)
        check(not bar:IsShown(),tab.." scrollbar is hidden when the page fits")
        S.settings:SetSize(900,300); S.settings:Arrange(900)
        local limit=view:GetVerticalScrollRange()
        check(limit>0 and bar:IsShown(),tab.." scrollbar shows on overflow")
        check(view:GetHeight()==S.settings:GetHeight()-123-6,tab.." the scroll view ends 6px above the pane bottom")
        local thumb=bar:GetThumbTexture()
        check(bar:GetHeight()==view:GetHeight() and bar.SetMinMaxValuesArgs[1]==0 and bar.SetMinMaxValuesArgs[2]==limit
            and bar.SetValueStepArgs[1]==1 and bar.SetObeyStepOnDragArgs[1]==true and thumb:GetHeight()==math.floor(thumb:GetHeight()),
            tab.." scrollbar spans the view, ranges over the overflow and steps by 1")
        check(bar:GetWidth()==12 and thumb:GetWidth()==6 and thumb:GetHeight()>=12 and thumb:GetHeight()<view:GetHeight() and bar:GetValue()==0,
            tab.." scrollbar is a thin thumb sized to the visible share")
        view.scripts.OnMouseWheel(view,-1)
        check(view:GetVerticalScroll()==32 and bar:GetValue()==32,tab.." wheel moves the bar with the page")
        bar:SetValue(10)
        check(view:GetVerticalScroll()==10,tab.." dragging the bar scrolls the page")
        -- Fractional range: the bar's whole-number range must still reach the end.
        S.settings:SetSize(900,300.5); S.settings:Arrange(900)
        local frac=view:GetVerticalScrollRange()
        check(frac~=math.floor(frac) and bar.SetMinMaxValuesArgs[2]==math.ceil(frac),tab.." the bar range is the rounded-up overflow, got "..frac.." "..tostring(bar.SetMinMaxValuesArgs[2]))
        S.settings:SetSize(900,3000); S.settings:Arrange(900)
        check(not bar:IsShown() and view:GetVerticalScroll()==0,tab.." scrollbar hides again and the page returns to the top")
    end
end

do
    -- Client-like slider: SetMinMaxValues clamps the value and fires OnValueChanged on a change.
    local _,s,S=setup()
    S.settingsTabs.general:Click()
    local view,bar
    for _,node in ipairs(s.nodes) do
        if node.kind=="ScrollFrame" and node.scrollbar and node:IsVisible() then view=node end
    end
    bar=view.scrollbar
    local raw=bar.SetMinMaxValues
    bar.SetMinMaxValues=function(self,lo,hi)
        raw(self,lo,hi)
        local v=math.max(lo,math.min(hi,self:GetValue()))
        if v~=self:GetValue() then self:SetValue(v) end
    end
    S.settings:SetSize(900,300); S.settings:Arrange(900)
    local big=view:GetVerticalScrollRange()
    for _=1,30 do view.scripts.OnMouseWheel(view,-1) end
    check(view:GetVerticalScroll()==big and bar:GetValue()==big,"a long page scrolls to its end "..view:GetVerticalScroll().." "..bar:GetValue().." "..big)
    S.settings:SetSize(900,3000); S.settings:Arrange(900)
    check(view:GetVerticalScroll()==0 and bar:GetValue()==0,"a page that fits returns the view and the bar to the top")
    S.settings:SetSize(900,300+math.floor(big/2)); S.settings:Arrange(900)
    local small=view:GetVerticalScrollRange()
    check(small>0 and small<big and view:GetVerticalScroll()==0 and bar:GetValue()==0,
        "overflowing again with a smaller limit stays at the top, got view "..view:GetVerticalScroll().." bar "..bar:GetValue())
    -- A stale bar value clamped by the new range must not scroll the view.
    S.settings:SetSize(900,3000); S.settings:Arrange(900)
    bar.value=big
    S.settings:SetSize(900,300+math.floor(big/2)); S.settings:Arrange(900)
    check(view:GetVerticalScroll()==0 and bar:GetValue()==0,"a clamped stale bar value does not scroll the view, got "..view:GetVerticalScroll())
end

do
    -- Hover paints the box edge and leaving restores it.
    local p,_,S=setup()
    S.settingsTabs.general:Click()
    local row=S.skipDeleteConfirmation
    local same=function(a,b) for i=1,3 do if math.abs(a[i]-b[i])>1e-6 then return false end end return true end
    check(same(row.box.edge.vertexColor,p.colors.controlBorder),"idle box edge is the control border")
    row.scripts.OnEnter(row)
    check(same(row.box.edge.vertexColor,p.colors.body),"hover paints the box edge")
    row.scripts.OnLeave(row)
    check(same(row.box.edge.vertexColor,p.colors.controlBorder),"leaving restores the box edge")
    -- Box sits 14 from the right, clear of the heading.
    local point={row.box:GetPoint(#row.box.points)}
    check(point[1]=="TOPRIGHT" and point[4]==-14,"box is 14 from the row's right edge")
    local heading=row.label
    local hx=({heading:GetPoint(#heading.points)})[2]
    check(hx+heading:GetWidth()<=row:GetWidth()-14-row.box:GetWidth()-8,"heading ends at least 8 before the box")
end

do
    -- An unavailable row keeps a true stored value but hides the box.
    local p,_,S=setup({muteBlacklistGuild=true})
    S.settingsTabs.general:Click()
    local row=S.muteBlacklistGuild
    check(not row:IsEnabled() and not row.box:IsShown() and not row.selected and not row.mark:IsShown(),"unavailable row shows no box or mark")
    check(p.db.muteBlacklistGuild==true,"unavailable row keeps its stored value")
end

do
    local p,_,S=setup({skipDeleteConfirmation=true,tooltipMembership=false})
    S.settingsTabs.general:Click()
    check(S.skipDeleteConfirmation.selected and S.skipDeleteConfirmation:GetChecked() and not S.tooltipMembership.selected,"existing saves load into the checkboxes")
    check(p.db.skipDeleteConfirmation==true,"saved value is kept")
end
local function same(a,b) for i=1,3 do if math.abs(a[i]-b[i])>1e-6 then return false end end return true end
local function yOf(widget) local pt={widget:GetPoint(#widget.points)}; return -pt[3] end
-- Visible caption FontString sharing a slider's row (slider sits 4 below its caption).
local function captionOf(s,slider,text)
    for _,n in ipairs(s.nodes) do
        if n.kind=="FontString" and n:IsVisible() and n:GetText()==text and yOf(n)==yOf(slider)-4 then return n end
    end
end

do
    -- Every group heading is a section band: lighter fill, 1px edges, muted caption, palette colours.
    local p,s,S=setup()
    local expected={alerts=4,friends=1,general=4}
    local rowOf={alerts="tooltipMembership",friends="automaticTarget",general="skipDeleteConfirmation"}
    local function bands()
        local found={}
        for _,node in ipairs(s.nodes) do
            if node.topEdge and node.caption and node:IsVisible() then found[#found+1]=node end
        end
        return found
    end
    for _,preset in ipairs(p.interfaceColors) do
        p.SetInterfaceColor(preset.id)
        for tab,count in pairs(expected) do
            S.settingsTabs[tab]:Click()
            S.settings:SetSize(900,900); S.settings:Arrange(900)
            local found=bands()
            check(#found==count,tab.." has "..count.." bands with "..preset.id..", got "..#found)
            for _,band in ipairs(found) do
                check(band:GetHeight()==22 and p.SectionBandHeight==22 and band.topEdge:GetHeight()==1 and band.bottomEdge:GetHeight()==1,
                    tab.." band is 22 high with 1px edges")
                check(same(band.fill.color,p.colors.noteInset) and same(band.topEdge.color,p.colors.rowRule)
                    and same(band.bottomEdge.color,p.colors.rowRule),tab.." band fill and edges follow the "..preset.id.." palette")
                check(same(band.caption.textColor,p.colors.muted) and band.caption:GetText()~="","band caption is muted and set")
                check(not band.count:IsShown(),"a Settings band has no count")
            end
            local rowWidth=S[rowOf[tab]]:GetWidth()
            for _,band in ipairs(found) do
                check(band:GetWidth()==rowWidth,tab.." every band is as wide as its rows")
            end
        end
    end
    local band=p.SectionBand(S.settings)
    band:SetCaption("Favorites"); band:SetCount(3)
    check(band.caption:GetText()=="Favorites" and band.count:GetText()=="3" and band.count:IsShown(),"caption and count are set")
    local cap=band.caption.points[#band.caption.points]
    check(cap[1]=="RIGHT" and cap[2]==band.count and cap[3]=="LEFT","a shown count bounds the caption on the right")
    check(band.caption.SetWordWrapArgs[1]==false,"a bounded caption clips instead of wrapping")
    band:SetCount(nil)
    check(not band.count:IsShown(),"a nil count hides it")
    local lastCap=band.caption.points[#band.caption.points]
    check(#band.caption.points==1 and lastCap[1]=="LEFT","a hidden count leaves the caption unbounded")
    check(band.caption.SetWordWrapArgs[1]==true,"an unbounded caption wraps again")
end

do
    -- Tabs: active = fill, 2px bronze underline, text colour; inactive = muted, no fill.
    local p,_,S=setup()
    S.settingsTabs.friends:Click()
    for id,tab in pairs(S.settingsTabs) do
        local active=id=="friends"
        check(tab.underline:IsShown()==active and tab.underline:GetHeight()==2 and same(tab.underline.color,p.colors.copper),id.." underline")
        check(same(tab.label.textColor,active and p.colors.text or p.colors.muted),id.." label colour")
        check(same(tab.background.color,active and p.colors.selected or p.colors.clear),id.." fill")
    end
end

do
    -- Slider: bronze handle, bronze fill up to the handle; disabled stays grey and unfilled.
    local p,_,S=setup()
    S.settingsTabs.alerts:Click()
    local on=S.bannerOpacitySlider
    local thumb=on:GetThumbTexture()
    check(same(thumb.vertexColor,p.colors.copper) and on.fill:IsShown() and same(on.fill.color,p.colors.copper),"enabled slider handle and fill are bronze")
    local right=on.fill.points[#on.fill.points]
    check(right[1]=="RIGHT" and right[2]==thumb and right[3]=="CENTER","the fill ends at the handle")
    p.SetInterfaceColor(p.interfaceColors[2].id)
    check(same(thumb.vertexColor,p.colors.copper) and same(on.fill.color,p.colors.copper),"slider bronze follows the palette")
    local off=p.SettingsControls.slider(S.settings,false)
    check(same(off:GetThumbTexture().vertexColor,p.colors.disabled) and not off.fill:IsShown() and not off:IsEnabled(),"disabled slider is grey and unfilled")
end

do
    -- A toggle whose help text changes height re-arranges the page.
    local _,_,S=setup()
    S.settingsTabs.friends:Click()
    S.settings:SetSize(900,700); S.settings:Arrange(900)
    local first=S.automaticTarget
    first.help.GetStringHeight=function() return first.selected and 60 or 15 end
    S.settings:Arrange(900)
    local next0,h0=yOf(S.automaticMouseover),first:GetHeight()
    first:Click()
    check(first:GetHeight()~=h0 and yOf(S.automaticMouseover)==next0+first:GetHeight()-h0,"the next row moves with the clicked row's new height")
end

do
    -- Every scrollPage bar (Settings, change log, achievements) is grabbable above row controls and never loops with the wheel.
    local _,s,S,e=setup()
    S.settingsTabs.general:Click()
    local view
    for _,node in ipairs(s.nodes) do
        if node.kind=="ScrollFrame" and node.scrollbar and node:IsVisible() then view=node end
    end
    local bar=view.scrollbar
    S.settings:SetSize(900,300); S.settings:Arrange(900)
    local row=view.scrollChild
    for _=1,3 do row=e.CreateFrame("Frame",nil,row) end -- control nested as deep as a row's children
    row:EnableMouse(true)
    check(s:routePointer({row,bar},"OnMouseDown")==bar,"the bar wins the pointer over a row control beneath it")
    check(bar.EnableMouseArgs and bar.EnableMouseArgs[1]==true and bar.SetHitRectInsetsArgs[1]<0 and bar.SetHitRectInsetsArgs[2]<0,"the bar has a grab area wider than its thumb")
    local sets=0; local rawSet=view.SetVerticalScroll
    view.SetVerticalScroll=function(self,v) sets=sets+1; return rawSet(self,v) end
    view.scripts.OnMouseWheel(view,-1)
    check(sets==1 and bar:GetValue()==32,"a wheel step scrolls once and moves the bar without a loop")
    sets=0; bar:SetValue(20)
    check(sets==1 and view:GetVerticalScroll()==20,"a drag step scrolls the view once")
    view.SetVerticalScroll=nil
    S.settings:SetSize(900,3000); S.settings:Arrange(900)
    check(not bar:IsShown() and view:GetVerticalScroll()==0,"no overflow: bar hidden, view at the top")
end
do
    -- A visible rail, a brighter thumb that never fills the track, hover/press highlight and click-to-position.
    local p,s,S,e=setup()
    S.settingsTabs.general:Click()
    local view
    for _,node in ipairs(s.nodes) do
        if node.kind=="ScrollFrame" and node.scrollbar and node:IsVisible() then view=node end
    end
    local bar=view.scrollbar
    local same=function(a,b) for i=1,3 do if math.abs(a[i]-b[i])>1e-6 then return false end end return true end
    S.settings:SetSize(900,3000); S.settings:Arrange(900)
    check(bar.rail and not bar.rail:IsVisible(),"no overflow: the rail is hidden with the bar")
    S.settings:SetSize(900,300); S.settings:Arrange(900)
    local thumb,height=bar:GetThumbTexture(),view:GetHeight()
    check(bar.rail:IsVisible() and same(bar.rail.color,p.colors.line),"the rail shows with the bar in the dark line colour")
    check(same(thumb.vertexColor,p.colors.muted),"the idle thumb uses the brighter muted role")
    p.SettingsControls.arrangeScroll(view,view.scrollChild,900,300,310)
    check(thumb:GetHeight()<=math.floor(300*.75),"a small overflow leaves a thumb of at most 75 % of the track, got "..thumb:GetHeight())
    p.SettingsControls.arrangeScroll(view,view.scrollChild,900,300,30000)
    check(thumb:GetHeight()==24,"a huge overflow keeps a 24 px thumb, got "..thumb:GetHeight())
    S.settings:Arrange(900)
    -- Hover and press brighten the thumb; leaving, releasing or hiding restores it.
    s:fire(bar,"OnEnter")
    check(same(thumb.vertexColor,p.colors.text),"hovering the bar brightens the thumb")
    s:fire(bar,"OnLeave")
    check(same(thumb.vertexColor,p.colors.muted),"leaving the bar restores the thumb")
    s.leftDown=true
    s:fire(bar,"OnMouseDown","LeftButton"); s:fire(bar,"OnLeave")
    check(same(thumb.vertexColor,p.colors.text),"a held press keeps the thumb bright outside the bar")
    s:fire(bar,"OnMouseUp","LeftButton")
    check(same(thumb.vertexColor,p.colors.muted),"releasing restores the thumb")
    -- A release outside the bar that never reaches OnMouseUp: the next leave ends the press.
    s:fire(bar,"OnMouseDown","LeftButton"); s.leftDown=false; s:fire(bar,"OnLeave")
    check(not bar.pressed and same(thumb.vertexColor,p.colors.muted),"a leave with the button up ends a stuck press")
    -- Other buttons neither highlight nor move the view.
    for _,button in ipairs({"RightButton","MiddleButton"}) do
        s:fire(bar,"OnMouseDown",button)
        check(not bar.pressed and same(thumb.vertexColor,p.colors.muted),button.." does not press or highlight the bar")
    end
    s:fire(bar,"OnEnter"); s:fire(bar,"OnMouseDown","LeftButton"); bar:Hide()
    check(same(thumb.vertexColor,p.colors.muted) and not bar.hovered and not bar.pressed,"hiding the bar clears hover and press")
    bar:Show()
    -- Click on the rail: the thumb centre goes under the cursor; a click on the thumb leaves the value alone.
    local range=select(2,bar:GetMinMaxValues())
    local T=thumb:GetHeight()
    bar.top=600
    local sets=0; local rawSet=view.SetVerticalScroll
    view.SetVerticalScroll=function(self,v) sets=sets+1; return rawSet(self,v) end
    local scale=1
    local function click(offset,button) e.GetCursorPosition=function() return 0,(600-offset)*scale end; bar:SetValue(0); sets=0; s:fire(bar,"OnMouseDown",button or "LeftButton"); s:fire(bar,"OnMouseUp",button or "LeftButton") end
    click(height/2)
    local mid=math.floor(range*(height/2-T/2)/(height-T)+.5)
    check(range>0 and bar:GetValue()==mid and view:GetVerticalScroll()==mid and mid>0 and mid<range and sets==1,"a click mid-rail moves the view once to "..mid.." got "..bar:GetValue())
    -- Cursor pixels divide by the effective scale: the same spot under a 2x bar lands on the same value.
    bar:SetScale(2); scale=2; click(height/2)
    check(bar:GetValue()==mid,"a click under a scaled bar maps the cursor by the effective scale, got "..bar:GetValue())
    bar:SetScale(1); scale=1
    click(height/2,"RightButton")
    check(bar:GetValue()==0 and sets==0,"a right click on the rail does not move the view")
    click(height-2)
    check(bar:GetValue()==range and view:GetVerticalScroll()==range,"a click at the rail's end scrolls to the end")
    click(T/2)
    check(bar:GetValue()==0 and sets==0,"a click on the thumb leaves the view alone")
    view.SetVerticalScroll=nil
end
do
    -- On every shipped palette the idle thumb reads against the rail (3:1) and the hover step is brighter and clearer (4.5:1).
    local p,s,S=setup()
    S.settingsTabs.general:Click()
    local function lum(c)
        local function lin(v) return v<=.03928 and v/12.92 or ((v+.055)/1.055)^2.4 end
        return .2126*lin(c[1])+.7152*lin(c[2])+.0722*lin(c[3])
    end
    local function ratio(a,b) local x,y=lum(a),lum(b); if x<y then x,y=y,x end return (x+.05)/(y+.05) end
    local view
    for _,node in ipairs(s.nodes) do
        if node.kind=="ScrollFrame" and node.scrollbar and node:IsVisible() then view=node end
    end
    local ids={}
    for _,preset in ipairs(p.interfaceColors) do ids[#ids+1]=preset.id end
    check(#ids>=7,"the shipped palettes are listed")
    S.settings:SetSize(900,300); S.settings:Arrange(900)
    for _,id in ipairs(ids) do
        p.SetInterfaceColor(id)
        local rail=view.scrollbar.rail.color
        check(ratio(p.colors.muted,rail)>=3,id.." idle thumb against the rail is at least 3:1")
        check(ratio(p.colors.text,rail)>=4.5 and lum(p.colors.text)>lum(p.colors.muted),id.." the hover thumb is brighter and at least 4.5:1")
    end
    p.SetInterfaceColor(p.defaultInterfaceColor)
end
do
    -- The view scroll keeps the raw overflow; only the bar range is rounded up.
    local _,s,S=setup()
    S.settingsTabs.general:Click()
    local view
    for _,node in ipairs(s.nodes) do
        if node.kind=="ScrollFrame" and node.scrollbar and node:IsVisible() then view=node end
    end
    S.settings:SetSize(900,300.5); S.settings:Arrange(900)
    local limit=view:GetVerticalScrollRange()
    view.scrollbar:SetValue(math.ceil(limit))
    S.settings:Arrange(900)
    check(limit~=math.floor(limit) and view:GetVerticalScroll()==limit,"a bar dragged past the overflow is clamped to the raw limit, not rounded up")
end
do
    -- No visible sibling overlaps a section band, at compact, medium and wide widths, in both languages.
    local function rect(w)
        local pt={w:GetPoint(#w.points)}
        if pt[1]~="TOPLEFT" or type(pt[2])~="number" then return nil end
        return pt[2],-pt[3],w:GetWidth(),w:GetHeight()
    end
    for _,language in ipairs({"enUS","frFR"}) do
        local _,s,S=setup({language=language})
        for _,tab in ipairs({"alerts","friends","general"}) do
            S.settingsTabs[tab]:Click()
            for _,size in ipairs({{472,700},{497,700},{640,300},{700,700},{900,300},{1400,700}}) do
                S.settings:SetSize(size[1],size[2]); S.settings:Arrange(size[1])
                local bands={}
                for _,node in ipairs(s.nodes) do
                    if node.topEdge and node.caption and node:IsVisible() then bands[#bands+1]=node end
                end
                check(#bands>0,tab.." has bands")
                for _,band in ipairs(bands) do
                    local bx,by,bw,bh=rect(band)
                    for _,node in ipairs(s.nodes) do
                        if node~=band and node:IsVisible() and node:GetParent()==band:GetParent() then
                            local x,y,w,h=rect(node)
                            if x and w>0 and h>0 then
                                check(x>=bx+bw or x+w<=bx or y>=by+bh or y+h<=by,
                                    tab.." widget at y "..y.." overlaps band at y "..by.." ("..size[1].."x"..size[2].." "..language..")")
                            end
                        end
                    end
                end
            end
        end
    end
end

do
    -- Banner help starts 10 below its band, the slider fill is 3 high, a General band is 4 above its first row.
    local p,s,S=setup()
    local function find(pred) for _,n in ipairs(s.nodes) do if pred(n) and n:IsVisible() then return n end end end
    S.settingsTabs.alerts:Click()
    check(S.bannerOpacitySlider.fill:GetHeight()==3,"slider fill is 3 high")
    for _,size in ipairs({{472,700},{900,300},{1400,700}}) do
        S.settings:SetSize(size[1],size[2]); S.settings:Arrange(size[1])
        local band=find(function(n) return n.topEdge and n.caption and n.caption:GetText()=="Blacklist banner" end)
        local help=find(function(n) return n.GetText and (n:GetText() or ""):find("Drag the test banner",1,true) end)
        check(band and help,"banner band and help found")
        check(yOf(help)==yOf(band)+22+10,"banner help starts 10 below its band at "..size[1])
    end
    -- Short (client-height) help: the +6 clamp is the binding term, so the button never touches the band.
    S.settings:SetSize(700,700); S.settings:Arrange(700)
    local band=find(function(n) return n.topEdge and n.caption and n.caption:GetText()=="Blacklist banner" end)
    local help=find(function(n) return n.GetText and (n:GetText() or ""):find("Drag the test banner",1,true) end)
    check(help:GetHeight()<=20,"banner help is one line at 700x700")
    check(yOf(S.testBannerButton)-yOf(band)>=p.SectionBandHeight+6,"banner button clears its band by 6 (harness lines)")
    help.GetStringHeight=function() return 12 end
    S.settings:Arrange(700)
    check(yOf(S.testBannerButton)-yOf(band)>=p.SectionBandHeight+6,"banner button clears its band by 6 (12 px help)")
    S.settingsTabs.general:Click()
    for _,size in ipairs({{472,700},{497,700},{900,700}}) do
        S.settings:SetSize(size[1],size[2]); S.settings:Arrange(size[1])
        local band=find(function(n) return n.topEdge and n.caption and n.caption:GetText()=="Address book" end)
        check(band and yOf(S.skipDeleteConfirmation)-yOf(band)==26,"first row is 26 below its band (4 clear) at "..size[1])
    end
end
do
    -- General order: colors, scale, World sightings, Address book, Mute chat, version; mute options are plain rows.
    for _,language in ipairs({"enUS","frFR"}) do
        local p,s,S=setup({language=language})
        check((language=="frFR")==(p.L("Colors")=="Couleurs"),"setup applies the "..language.." locale")
        S.settingsTabs.general:Click()
        local function find(pred) for _,n in ipairs(s.nodes) do if pred(n) and n:IsVisible() then return n end end end
        local function band(text) return find(function(n) return n.topEdge and n.caption and n.caption:GetText()==p.L(text) end) end
        local version=find(function(n) return n.kind=="FontString" and n:GetText()==p.L("Version %s",p.version) end)
        local colors=find(function(n) return n.kind=="FontString" and n:GetText()==p.L("Colors") end)
        for _,size in ipairs({{472,700},{900,700},{1400,700}}) do
            S.settings:SetSize(size[1],size[2]); S.settings:Arrange(size[1])
            -- Colors row: caption left, every swatch to its right on the same line.
            local first=S.interfaceColorChoices[p.interfaceColors[1].id]
            check(colors and yOf(colors)<=yOf(first) and yOf(first)<yOf(colors)+32,"swatches share the Colors caption line at "..size[1])
            local prev=colors
            for _,preset in ipairs(p.interfaceColors) do
                local sw=S.interfaceColorChoices[preset.id]
                local px=({sw:GetPoint(1)})[2]
                local edge=prev==colors and ({colors:GetPoint(1)})[2]+colors:GetUnboundedStringWidth() or ({prev:GetPoint(1)})[2]+prev:GetWidth()
                check((prev==colors and px>edge or px-edge==8) and yOf(sw)==yOf(first),"swatch "..preset.id.." sits right of the previous item at "..size[1].." "..language)
                prev=sw
            end
            check(({prev:GetPoint(1)})[2]+prev:GetWidth()<=24+math.min(size[1]-48,640),"swatches stay inside the content at "..size[1].." "..language)
            local order={band("Window"),colors,
                S.scaleSlider,band("World sightings"),S.automaticNameplates,band("Address book"),S.skipDeleteConfirmation,
                band("Mute chat"),S.muteBlacklistWhispers,S.muteBlacklistGuild,version}
            for i=1,#order do check(order[i],"General order item "..i.." exists ("..language..")") end
            for i=2,#order do
                check(yOf(order[i])>yOf(order[i-1]),"General order item "..i.." sits below item "..i-1 .." at "..size[1].." "..language)
            end
            local x0,w0=({S.muteBlacklistWhispers:GetPoint(1)})[2],S.muteBlacklistWhispers:GetWidth()
            for _,key in ipairs({"muteBlacklistPartyRaid","muteBlacklistCityTrade","muteBlacklistGuild"}) do
                check(({S[key]:GetPoint(1)})[2]==x0 and S[key]:GetWidth()==w0,key.." is a plain row, no indent, at "..size[1])
            end
        end
    end
end

do
    -- The Alerts preview is laid out at the real banner's width; captions size to their text (French too).
    for _,language in ipairs({"enUS","frFR"}) do
        local p,s,S,e=setup({language=language})
        check((language=="frFR")==(p.L("Colors")=="Couleurs"),"setup applies the "..language.." locale")
        S.settingsTabs.alerts:Click()
        local B=p.BlacklistBanner
        B.toggleTest()
        local real=e.WhowhoBlacklistTestBanner:GetWidth()
        B.toggleTest()
        local sizes=function() return {{472,900},{700,900},{1400,900}} end
        local seen
        for _,size in ipairs(sizes()) do
            seen=nil
            S.settings:SetSize(size[1],size[2]); S.settings:Arrange(size[1])
            for _,node in ipairs(s.nodes) do
                if node.SizeForWidth and node:IsVisible() and not seen then seen=node end
            end
            local want=math.min(B.maxWidth,seen:GetParent():GetWidth()-24)
            check(seen:GetWidth()==want,"preview banner is "..want.." wide at "..size[1].." got "..seen:GetWidth())
        end
        check(real==341 and seen:GetWidth()==real,"preview reaches the real banner width when it fits")
        local pairsOf={{S.bannerOpacitySlider,S.bannerOpacityLabel,"Banner opacity"},{S.volumeSlider,S.volumeLabel,"Volume"},
            {S.achievementVolumeSlider,S.achievementVolumeLabel,"Volume"}}
        for _,size in ipairs({{472,900},{1400,900}}) do
            S.settings:SetSize(size[1],size[2]); S.settings:Arrange(size[1])
            for i,pair in ipairs(pairsOf) do
                local slider,percent=pair[1],pair[2]
                check(slider:GetWidth()>=60,"slider "..i.." keeps a usable width at "..size[1].." "..language.." got "..slider:GetWidth())
                local sx=({slider:GetPoint(1)})[2]
                local caption=captionOf(s,slider,p.L(pair[3]))
                check(caption,"slider "..i.." caption found")
                check(sx==24+math.ceil(caption:GetUnboundedStringWidth())+8,"slider "..i.." starts one gap after its caption at "..size[1].." "..language)
                check(({percent:GetPoint(1)})[2]+percent:GetWidth()<=24+math.min(size[1]-48,640),"percent "..i.." stays inside the content at "..size[1])
            end
        end
    end
    local p,s,S=setup({language="frFR"})
    check(p.L("Colors")=="Couleurs","setup applies the French locale")
    S.settingsTabs.general:Click()
    for _,size in ipairs({{472,700},{1400,700}}) do
        S.settings:SetSize(size[1],size[2]); S.settings:Arrange(size[1])
        local caption
        for _,n in ipairs(s.nodes) do
            if n.kind=="FontString" and n:IsVisible() and n:GetText()==p.L("Window scale") then caption=n end
        end
        check(caption,"scale caption found")
        check(S.scaleSlider:GetWidth()>=60,"scale slider keeps a usable width in French at "..size[1])
        check(({S.scaleSlider:GetPoint(1)})[2]==24+math.ceil(caption:GetUnboundedStringWidth())+8,
            "scale slider starts after the French caption at "..size[1])
        -- A long caption pushes the slider right; no fixed caption width.
        caption.GetUnboundedStringWidth=function() return 200 end
        S.settings:Arrange(size[1])
        check(({S.scaleSlider:GetPoint(1)})[2]==24+200+8 and S.scaleSlider:GetWidth()>=60,"a 200 px caption sets the slider start at "..size[1])
        -- A caption wider than the row squeezes the slider to the raw remainder (floor 1, not a fixed minimum).
        local pct=S.scaleLabel
        local limit=({S.scaleSlider:GetPoint(1)})[2]+S.scaleSlider:GetWidth()+8+pct:GetWidth()
        local wide=limit-24-8-48-30
        caption.GetUnboundedStringWidth=function() return wide end
        S.settings:Arrange(size[1])
        local sx=({S.scaleSlider:GetPoint(1)})[2]
        check(sx==24+wide+8 and S.scaleSlider:GetWidth()==math.max(1,limit-sx-48) and S.scaleSlider:GetWidth()==30,
            "a very wide caption leaves the raw slider width at "..size[1].." got "..S.scaleSlider:GetWidth())
        check(({pct:GetPoint(1)})[2]+pct:GetWidth()<=limit,"percent label stays inside the content with a very wide caption at "..size[1])
        caption.GetUnboundedStringWidth=nil
        S.settings:Arrange(size[1])
        caption.GetUnboundedStringWidth=nil
    end
end
check(H.forbiddenCalls==0,"no forbidden native call")
-- P.Pager: page text, enable rules and click targets, in both languages.
for _,language in ipairs({"enUS","frFR"}) do
    local p,_,S=setup({language=language})
    local got,blocked={},false
    local pager=p.Pager(S.settings,function(page) got[#got+1]=page end,function() return blocked end)
    local of=language=="frFR" and "2 sur 3" or "2 of 3"
    pager:SetPage(2,3)
    check(pager.label:GetText()==of and pager.prev.enabled and pager.next.enabled,language.." middle page: text "..of..", both enabled")
    pager.prev:Click(); pager.next:Click()
    check(got[1]==1 and got[2]==3,language.." prev asks page 1, next asks page 3")
    pager:SetPage(1,3)
    check(not pager.prev.enabled and pager.next.enabled,language.." page 1 disables prev only")
    pager:SetPage(3,3)
    check(pager.prev.enabled and not pager.next.enabled,language.." last page disables next only")
    pager.next:Click()
    check(#got==2,language.." a disabled button asks nothing")
    pager:SetPage(99,99)
    check(pager.label:GetWidth()>=math.ceil(pager.label:GetStringWidth()),language.." the label fits 99 of 99: "..pager.label:GetText())
    pager:SetPage(1,1)
    check(pager.label:GetText()=="" and not pager.prev:IsShown() and not pager.next:IsShown(),language.." one page hides buttons and text")
    pager:Place(24,16)
    check(pager.prev.points[1][2]==24 and pager.next.points[1][2]==24+24+72 and pager.label.points[1][2]==pager.prev,
        language.." Place anchors prev, label, next in a row")
    local at=pager.label.points[1]
    check(at[1]=="LEFT" and at[3]=="RIGHT" and at[4]==0 and at[5]==0,language.." the label touches Previous with no offset")
    check((pager.label.SetWordWrapArgs or {})[1]==false,language.." the page text never wraps")
end

print(("RESULT settings-ledger %d passed"):format(count))
