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
local TOGGLES={"tooltipMembership","lfgHighlight","liveSoundToggle","achievementSoundToggle","automaticTarget","automaticMouseover",
    "relogRefresh","automaticNameplates","guildBlacklistDefault","muteBlacklistWhispers","muteBlacklistPartyRaid",
    "muteBlacklistCityTrade","muteBlacklistGuild","skipDeleteConfirmation","minimapButton"}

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
        local thumb=bar.thumb
        check(bar.kind=="Frame" and thumb.kind=="Button" and bar:GetHeight()==view:GetHeight() and bar.range==limit
            and thumb:GetHeight()==math.floor(thumb:GetHeight()),tab.." scrollbar is a plain track with a button thumb, spans the view and ranges over the overflow")
        check(bar:GetWidth()==12 and thumb:GetWidth()==6 and thumb:GetHeight()>=12 and thumb:GetHeight()<view:GetHeight() and bar.thumbTop==0,
            tab.." scrollbar is a thin thumb sized to the visible share")
        view.scripts.OnMouseWheel(view,-1)
        local travel=bar:GetHeight()-thumb:GetHeight()
        check(view:GetVerticalScroll()==32 and bar.thumbTop==travel*32/limit and select(5,thumb:GetPoint(#thumb.points))==-bar.thumbTop,
            tab.." wheel moves the thumb with the page")
        -- Fractional range: the bar's whole-number range must still reach the end.
        S.settings:SetSize(900,300.5); S.settings:Arrange(900)
        local frac=view:GetVerticalScrollRange()
        check(frac~=math.floor(frac) and bar.range==frac,tab.." the bar range is the raw overflow, got "..frac.." "..tostring(bar.range))
        S.settings:SetSize(900,3000); S.settings:Arrange(900)
        check(not bar:IsShown() and view:GetVerticalScroll()==0,tab.." scrollbar hides again and the page returns to the top")
    end
end

do
    -- The wheel and a changing overflow keep the view and the thumb together.
    local _,s,S=setup()
    S.settingsTabs.general:Click()
    local view
    for _,node in ipairs(s.nodes) do
        if node.kind=="ScrollFrame" and node.scrollbar and node:IsVisible() then view=node end
    end
    local bar=view.scrollbar
    local function atEnd() return bar:GetHeight()-bar.thumb:GetHeight() end
    S.settings:SetSize(900,300); S.settings:Arrange(900)
    local big=view:GetVerticalScrollRange()
    for _=1,30 do view.scripts.OnMouseWheel(view,-1) end
    check(view:GetVerticalScroll()==big and bar.thumbTop==atEnd(),"a long page scrolls to its end with the thumb at the track end")
    S.settings:SetSize(900,3000); S.settings:Arrange(900)
    check(view:GetVerticalScroll()==0 and bar.thumbTop==0,"a page that fits returns the view and the thumb to the top")
    S.settings:SetSize(900,300+math.floor(big/2)); S.settings:Arrange(900)
    local small=view:GetVerticalScrollRange()
    check(small>0 and small<big and view:GetVerticalScroll()==0 and bar.thumbTop==0,
        "overflowing again with a smaller limit stays at the top, got view "..view:GetVerticalScroll().." thumb "..bar.thumbTop)
    -- A smaller overflow while scrolled clamps the view and keeps the thumb inside the track.
    for _=1,30 do view.scripts.OnMouseWheel(view,-1) end
    S.settings:SetSize(900,300+math.floor(big*3/4)); S.settings:Arrange(900)
    local last=view:GetVerticalScrollRange()
    check(last<small and view:GetVerticalScroll()==last and bar.range==last and bar.thumbTop==atEnd(),
        "a smaller overflow clamps the view to the new end and the thumb follows, got "..view:GetVerticalScroll().." "..last)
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
    local expected={alerts=5,friends=1,encounters=2,general=4}
    local rowOf={alerts="tooltipMembership",friends="automaticTarget",encounters="lfgHighlight",general="skipDeleteConfirmation"}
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
    check(bar.EnableMouseArgs and bar.EnableMouseArgs[1]==true and bar.SetHitRectInsetsArgs[1]<0 and bar.SetHitRectInsetsArgs[2]<0,"the track has a grab area wider than its rail")
    local thumb=bar.thumb
    check(thumb.EnableMouseArgs[1]==true and thumb.SetHitRectInsetsArgs[1]<0 and thumb.SetHitRectInsetsArgs[2]<0,"the thumb takes the mouse with a grab area wider than itself")
    check(s:routePointer({row,bar,thumb},"OnMouseDown")==thumb,"the thumb wins the pointer over its track and a row control")
    check(thumb:GetFrameLevel()==bar:GetFrameLevel()+1 and bar:GetFrameLevel()==view:GetFrameLevel()+5,"the track sits 5 above the view and the thumb one above the track")
    check(thumb:GetFrameLevel()<S.scrim:GetFrameLevel() and thumb:GetFrameLevel()<S.filterShield:GetFrameLevel(),"the thumb stays under the modal scrim and the filter shield")
    local sets=0; local rawSet=view.SetVerticalScroll
    view.SetVerticalScroll=function(self,v) sets=sets+1; return rawSet(self,v) end
    view.scripts.OnMouseWheel(view,-1)
    check(sets==1 and bar.thumbTop==(bar:GetHeight()-thumb:GetHeight())*32/bar.range,"a wheel step scrolls once and moves the thumb without a loop")
    sets=0; bar.top=600
    e.GetCursorPosition=function() return 0,(600-bar.thumbTop-3)*bar:GetEffectiveScale() end
    s.leftDown=true; s:fire(thumb,"OnMouseDown","LeftButton")
    e.GetCursorPosition=function() return 0,(600-bar.thumbTop-3-20)*bar:GetEffectiveScale() end
    thumb.scripts.OnUpdate(thumb,0)
    s.leftDown=false; s:fire(thumb,"OnMouseUp","LeftButton")
    check(sets==1,"a drag step scrolls the view once")
    view.SetVerticalScroll=nil
    S.settings:SetSize(900,3000); S.settings:Arrange(900)
    check(not bar:IsShown() and view:GetVerticalScroll()==0,"no overflow: bar hidden, view at the top")
end
do
    -- A visible rail, a brighter thumb that never fills the track, hover/drag highlight.
    local p,s,S,e=setup()
    S.settingsTabs.general:Click()
    local view
    for _,node in ipairs(s.nodes) do
        if node.kind=="ScrollFrame" and node.scrollbar and node:IsVisible() then view=node end
    end
    local bar=view.scrollbar
    local same=function(a,b) for i=1,3 do if math.abs(a[i]-b[i])>1e-6 then return false end end return true end
    S.settings:SetSize(900,3000); S.settings:Arrange(900)
    check(bar.rail and not bar.rail:IsVisible() and not bar.thumb:IsVisible(),"no overflow: the rail and the thumb are hidden with the bar")
    S.settings:SetSize(900,300); S.settings:Arrange(900)
    local thumb,height=bar.thumb,view:GetHeight()
    local fill=thumb.fill
    check(bar.rail:IsVisible() and same(bar.rail.color,p.colors.line),"the rail shows with the bar in the dark line colour")
    check(same(fill.vertexColor,p.colors.muted),"the idle thumb uses the brighter muted role")
    p.SettingsControls.arrangeScroll(view,view.scrollChild,900,300,310)
    check(thumb:GetHeight()<=math.floor(300*.75),"a small overflow leaves a thumb of at most 75 % of the track, got "..thumb:GetHeight())
    p.SettingsControls.arrangeScroll(view,view.scrollChild,900,300,30000)
    check(thumb:GetHeight()==24,"a huge overflow keeps a 24 px thumb, got "..thumb:GetHeight())
    S.settings:Arrange(900)
    -- Hover on the thumb brightens it; leaving restores it. The track alone does not.
    s:fire(thumb,"OnEnter")
    check(same(fill.vertexColor,p.colors.text),"hovering the thumb brightens it")
    s:fire(thumb,"OnLeave")
    check(same(fill.vertexColor,p.colors.muted),"leaving the thumb restores it")
    -- Pointer helpers: the bar's top is at screen y 600 and the cursor is a distance below it.
    bar.top=600
    local cursor=0
    e.GetCursorPosition=function() return 0,(600-cursor)*bar:GetEffectiveScale() end
    local range=bar.range
    local T=thumb:GetHeight()
    local travel=bar:GetHeight()-T
    check(range>0 and travel>0,"the drag fixture has room to scroll")
    local sets=0; local rawSet=view.SetVerticalScroll
    view.SetVerticalScroll=function(self,v) sets=sets+1; return rawSet(self,v) end
    local function put(offset) view:SetVerticalScroll(offset); p.SettingsControls.syncBar(view,offset); sets=0 end
    local function grab(y) cursor=y; s.leftDown=true; s:fire(thumb,"OnMouseDown","LeftButton") end
    local function drag(y) cursor=y; thumb.scripts.OnUpdate(thumb,0) end
    local function release() s.leftDown=false; s:fire(thumb,"OnMouseUp","LeftButton") end
    local function idle() return not bar.dragging and thumb.scripts.OnUpdate==nil and same(fill.vertexColor,p.colors.muted) end
    local function round(x) return math.min(range,math.floor(x+.5)) end

    -- The reported bug: pressing the thumb without moving must not scroll, wherever on the thumb it lands.
    put(40)
    local start=bar.thumbTop
    for _,spot in ipairs({0,T/2,T}) do
        grab(start+spot)
        check(bar.dragging and same(fill.vertexColor,p.colors.text) and thumb.scripts.OnUpdate,"pressing the thumb at "..spot.." starts a drag and brightens it")
        drag(start+spot); drag(start+spot)
        check(sets==0 and view:GetVerticalScroll()==40 and bar.thumbTop==start,"holding the thumb at "..spot.." without moving leaves the view at "..view:GetVerticalScroll())
        release()
        check(idle() and sets==0 and view:GetVerticalScroll()==40,"releasing the thumb at "..spot.." ends the drag without scrolling")
    end
    -- A track-level press on the thumb's own pixels never pages either.
    cursor=start+T/2; s.leftDown=true; s:fire(bar,"OnMouseDown","LeftButton"); s.leftDown=false
    check(sets==0 and bar.scripts.OnUpdate==nil and view:GetVerticalScroll()==40,"a track press under the thumb does nothing")

    -- Dragging by N px moves the content by N * range / travel, whatever part of the thumb was grabbed.
    put(0)
    grab(T/2)
    for _,n in ipairs({10,25,travel/2,4}) do
        drag(T/2+n)
        local want=round(range*n/travel)
        check(view:GetVerticalScroll()==want and math.abs(bar.thumbTop-n)<=travel/range/2+1e-9,
            "dragging "..n.." px scrolls "..want.." got "..view:GetVerticalScroll())
    end
    release()
    put(40)
    start=bar.thumbTop
    grab(start+3); drag(start+3+20)
    check(math.abs(view:GetVerticalScroll()-(40+20*range/travel))<=1,"dragging 20 px from a scrolled view moves it by 20 * range / travel")
    drag(start+3)
    check(math.abs(view:GetVerticalScroll()-40)<=1,"dragging back returns the view")
    release()
    -- Dragging past either end clamps the view and the thumb.
    put(0); grab(T/2)
    drag(T/2+5000)
    check(view:GetVerticalScroll()==range and bar.thumbTop==travel,"dragging past the bottom clamps at the end")
    drag(T/2+travel+3)
    check(view:GetVerticalScroll()==range and bar.thumbTop==travel,"the cursor wandering back near the end stays clamped")
    drag(-5000)
    check(view:GetVerticalScroll()==0 and bar.thumbTop==0,"dragging past the top clamps at the start")
    release()
    -- Cursor pixels divide by the effective scale: the same drag under a 2x bar lands on the same offset.
    bar:SetScale(2)
    put(0); grab(T/2); drag(T/2+25)
    check(view:GetVerticalScroll()==round(range*25/travel),"a drag under a scaled bar maps the cursor by the effective scale, got "..view:GetVerticalScroll())
    release(); bar:SetScale(1)
    -- A release outside the bar that never reaches OnMouseUp: the next update ends the drag without scrolling.
    put(40); grab(bar.thumbTop+3)
    s.leftDown=false; drag(bar.thumbTop+300)
    check(idle() and sets==0 and view:GetVerticalScroll()==40,"a lost mouse-up ends the drag on the next update")
    -- Only the left button drags.
    for _,button in ipairs({"RightButton","MiddleButton"}) do
        cursor=bar.thumbTop+3; s.leftDown=true; s:fire(thumb,"OnMouseDown",button); s.leftDown=false
        check(idle() and sets==0,button.." does not press or highlight the thumb")
        s:fire(thumb,"OnMouseUp",button)
        cursor=height-2; s:fire(bar,"OnMouseDown",button)
        check(idle() and sets==0 and bar.scripts.OnUpdate==nil and view:GetVerticalScroll()==40,button.." on the track does not page")
    end
    -- Hiding mid-drag resets the press and the hover.
    s:fire(thumb,"OnEnter"); grab(bar.thumbTop+3); bar:Hide()
    check(idle() and not thumb.hovered,"hiding the bar mid-drag clears the drag and the hover")
    bar:Show()
    grab(bar.thumbTop+3); thumb:Hide()
    check(idle(),"hiding the thumb mid-drag clears the drag")
    thumb:Show(); s.leftDown=false

    -- Track click pages toward the cursor by 95 % of the view, never on the thumb, and repeats while held.
    local step=math.floor(.95*bar:GetHeight()+.5)
    put(range/2)
    cursor=1; s.leftDown=true; s:fire(bar,"OnMouseDown","LeftButton")
    check(view:GetVerticalScroll()==math.max(0,round(range/2-.95*bar:GetHeight())) and sets==1 and not bar.dragging and bar.scripts.OnUpdate,
        "a click above the thumb pages up by 95 % of the view, got "..view:GetVerticalScroll())
    put(0)
    cursor=bar:GetHeight()-1; s:fire(bar,"OnMouseDown","LeftButton")
    check(view:GetVerticalScroll()==math.min(range,step) and sets==1,"a click below the thumb pages down, got "..view:GetVerticalScroll())
    s:fire(bar,"OnMouseUp","LeftButton"); s.leftDown=false
    check(idle() and bar.scripts.OnUpdate==nil,"releasing the track ends the repeat")
    put(0); sets=0
    cursor=bar:GetHeight()-1; s.leftDown=true; s:fire(bar,"OnMouseDown","LeftButton")
    local first=view:GetVerticalScroll()
    bar.scripts.OnUpdate(bar,.3)
    check(view:GetVerticalScroll()==first and sets==1,"a held click waits half a second before repeating")
    bar.scripts.OnUpdate(bar,.3)
    local second=view:GetVerticalScroll()
    check(second>first and sets==2,"a held click repeats after the delay")
    bar.scripts.OnUpdate(bar,.05)
    check(sets==2,"the repeat waits a tenth of a second between pages")
    bar.scripts.OnUpdate(bar,.06)
    check(sets==3 or view:GetVerticalScroll()==range,"the repeat pages every tenth of a second")
    for _=1,40 do bar.scripts.OnUpdate(bar,.2) end
    check(view:GetVerticalScroll()==range,"a held click pages to the end")
    -- It stops once the thumb reaches the cursor, and when the button is up.
    s:fire(bar,"OnMouseUp","LeftButton")
    put(range); sets=0
    cursor=1; s:fire(bar,"OnMouseDown","LeftButton")
    for _=1,40 do bar.scripts.OnUpdate(bar,.2) end
    check(view:GetVerticalScroll()==0 and bar.thumbTop==0,"a held click above the thumb pages until the thumb is under the cursor, got "..view:GetVerticalScroll())
    local before=sets
    for _=1,5 do bar.scripts.OnUpdate(bar,.2) end
    check(sets==before,"the repeat stops paging once the thumb is under the cursor")
    put(range/2); sets=0
    cursor=bar:GetHeight()-1; s.leftDown=false
    bar.scripts.OnUpdate(bar,.6)
    check(sets==0 and bar.scripts.OnUpdate==nil and view:GetVerticalScroll()==range/2,"a repeat with the button up ends without paging")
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
    local _,s,S,e=setup()
    S.settingsTabs.general:Click()
    local view
    for _,node in ipairs(s.nodes) do
        if node.kind=="ScrollFrame" and node.scrollbar and node:IsVisible() then view=node end
    end
    S.settings:SetSize(900,300.5); S.settings:Arrange(900)
    local limit=view:GetVerticalScrollRange()
    local bar=view.scrollbar
    local cursor=3
    bar.top=600; e.GetCursorPosition=function() return 0,(600-cursor)*bar:GetEffectiveScale() end
    s.leftDown=true; s:fire(bar.thumb,"OnMouseDown","LeftButton")
    cursor=5000; bar.thumb.scripts.OnUpdate(bar.thumb,0)
    s.leftDown=false; s:fire(bar.thumb,"OnMouseUp","LeftButton")
    check(limit~=math.floor(limit) and view:GetVerticalScroll()==limit and bar.thumbTop==bar:GetHeight()-bar.thumb:GetHeight(),
        "a thumb dragged past the overflow stops at the raw limit, not a rounded-up one")
end
do
    -- A fractional overflow still lets a drag reach the real end; a range change mid-drag does not make the thumb jump.
    local p,s,S,e=setup()
    S.settingsTabs.general:Click()
    local view
    for _,node in ipairs(s.nodes) do
        if node.kind=="ScrollFrame" and node.scrollbar and node:IsVisible() then view=node end
    end
    local bar=view.scrollbar
    local thumb=bar.thumb
    local cursor=0
    bar.top=600; e.GetCursorPosition=function() return 0,(600-cursor)*bar:GetEffectiveScale() end
    S.settings:SetSize(900,300); S.settings:Arrange(900)
    p.SettingsControls.arrangeScroll(view,view.scrollChild,900,300,300+300.25)
    local frac=bar.range
    check(frac~=math.floor(frac) and frac-math.floor(frac)<.5,"the overflow has a fraction below one half, got "..frac)
    cursor=bar.thumbTop+3; s.leftDown=true; s:fire(thumb,"OnMouseDown","LeftButton")
    cursor=5000; thumb.scripts.OnUpdate(thumb,0)
    check(view:GetVerticalScroll()==frac,"dragging to the bottom reaches a fractional end, got "..view:GetVerticalScroll())
    s:fire(thumb,"OnMouseUp","LeftButton"); s.leftDown=false

    -- The overflow grows while the thumb is held: the next one-pixel move scrolls by about one pixel's worth.
    p.SettingsControls.arrangeScroll(view,view.scrollChild,900,300,300+80)
    view:SetVerticalScroll(0); p.SettingsControls.syncBar(view,0)
    cursor=bar.thumbTop+3; s.leftDown=true; s:fire(thumb,"OnMouseDown","LeftButton")
    cursor=cursor+40; thumb.scripts.OnUpdate(thumb,0)
    p.SettingsControls.arrangeScroll(view,view.scrollChild,900,300,300+900)
    local held=view:GetVerticalScroll()
    cursor=cursor+1; thumb.scripts.OnUpdate(thumb,0)
    local travel=bar:GetHeight()-thumb:GetHeight()
    check(math.abs(view:GetVerticalScroll()-held)<=bar.range/travel+1,
        "a range change mid-drag keeps the thumb under the cursor, moved "..held.." to "..view:GetVerticalScroll())
    s:fire(thumb,"OnMouseUp","LeftButton"); s.leftDown=false

    -- A cursor pinned far past the end keeps its overshoot through a range change: one pixel back stays at the end.
    p.SettingsControls.arrangeScroll(view,view.scrollChild,900,300,300+900)
    view:SetVerticalScroll(0); p.SettingsControls.syncBar(view,0)
    cursor=bar.thumbTop+3; s.leftDown=true; s:fire(thumb,"OnMouseDown","LeftButton")
    cursor=5000; thumb.scripts.OnUpdate(thumb,0)
    local last=bar.range
    check(view:GetVerticalScroll()==last,"the pinned drag sits at the end")
    p.SettingsControls.arrangeScroll(view,view.scrollChild,900,300,300+600)
    last=bar.range
    check(view:GetVerticalScroll()==last,"a smaller range clamps the pinned view to the new end")
    cursor=4999; thumb.scripts.OnUpdate(thumb,0)
    check(view:GetVerticalScroll()==last and bar.thumbTop==bar:GetHeight()-thumb:GetHeight(),
        "a pinned drag keeps its overshoot through a range change, got "..view:GetVerticalScroll().." of "..last)
    s:fire(thumb,"OnMouseUp","LeftButton"); s.leftDown=false

    -- The same at the top: a cursor far above the track keeps its overshoot, one pixel down stays at the start.
    p.SettingsControls.arrangeScroll(view,view.scrollChild,900,300,300+900)
    view:SetVerticalScroll(300); p.SettingsControls.syncBar(view,300)
    cursor=bar.thumbTop+3; s.leftDown=true; s:fire(thumb,"OnMouseDown","LeftButton")
    cursor=-5000; thumb.scripts.OnUpdate(thumb,0)
    check(view:GetVerticalScroll()==0 and bar.thumbTop==0,"the pinned drag sits at the start")
    p.SettingsControls.arrangeScroll(view,view.scrollChild,900,300,300+600)
    cursor=-4999; thumb.scripts.OnUpdate(thumb,0)
    check(view:GetVerticalScroll()==0 and bar.thumbTop==0,
        "a drag pinned above the track keeps its overshoot through a range change, got "..view:GetVerticalScroll())
    s:fire(thumb,"OnMouseUp","LeftButton"); s.leftDown=false

    -- An unreadable track position mid-drag ends the press.
    cursor=bar.thumbTop+3; s.leftDown=true; s:fire(thumb,"OnMouseDown","LeftButton")
    bar.top=nil
    p.SettingsControls.arrangeScroll(view,view.scrollChild,900,300,300+80)
    check(bar.dragging==false and thumb.scripts.OnUpdate==nil,"an unreadable track ends the drag on a range change")
    s.leftDown=false
end
do
    -- No visible sibling overlaps a section band, at compact, medium and wide widths, in both languages.
    local function rect(w)
        local pt={w:GetPoint(#w.points)}
        if pt[1]~="TOPLEFT" or type(pt[2])~="number" then return nil end
        return pt[2],-pt[3],w:GetWidth(),w:GetHeight()
    end
    for _,language in ipairs({"enUS","frFR","deDE"}) do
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
    for _,language in ipairs({"enUS","frFR","deDE"}) do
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
                S.scaleSlider,S.minimapButton,band("World sightings"),S.automaticNameplates,band("Address book"),S.skipDeleteConfirmation,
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
    for _,language in ipairs({"enUS","frFR","deDE"}) do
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
    for language,colors in pairs({frFR="Couleurs",deDE="Farben"}) do
    local p,s,S=setup({language=language})
    check(p.L("Colors")==colors,"setup applies the "..language.." locale")
    S.settingsTabs.general:Click()
    for _,size in ipairs({{472,700},{1400,700}}) do
        S.settings:SetSize(size[1],size[2]); S.settings:Arrange(size[1])
        local caption
        for _,n in ipairs(s.nodes) do
            if n.kind=="FontString" and n:IsVisible() and n:GetText()==p.L("Window scale") then caption=n end
        end
        check(caption,"scale caption found")
        check(S.scaleSlider:GetWidth()>=60,"scale slider keeps a usable width in "..language.." at "..size[1])
        check(({S.scaleSlider:GetPoint(1)})[2]==24+math.ceil(caption:GetUnboundedStringWidth())+8,
            "scale slider starts after the "..language.." caption at "..size[1])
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
end
check(H.forbiddenCalls==0,"no forbidden native call")
-- P.Pager: page text, enable rules and click targets, in both languages.
for _,language in ipairs({"enUS","frFR","deDE"}) do
    local p,_,S=setup({language=language})
    local got,blocked={},false
    local pager=p.Pager(S.settings,function(page) got[#got+1]=page end,function() return blocked end)
    local of=({frFR="2 sur 3",deDE="2 von 3"})[language] or "2 of 3"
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
