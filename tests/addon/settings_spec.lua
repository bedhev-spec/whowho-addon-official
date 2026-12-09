-- Simulated with the installed TOC. Pointer events and layout are harness fixtures, not client behavior.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local instances={}
local function setup()
    local p,s=H.fresh(root,nil,nil,{region=3,time=100})
    instances[#instances+1]=s
    s:event("ADDON_LOADED","WhoWho")
    p.Toggle()
    local S=p.Shell
    S.window:Show()
    S.nav.settings:Click()
    local spy={calls={}}
    local real=p.SetScale
    p.SetScale=function(value) spy.calls[#spy.calls+1]=value; return real(value) end
    return p,s,S,spy
end

local function percent(value) return string.format("%d%%",math.floor(value*100+.5)) end

local function target(p)
    local low,high=p.ScaleLimits()
    local value=p.db.scale+.2<=high and p.db.scale+.2 or p.db.scale-.2
    assert(value>=low and value~=p.db.scale,"scale fixture has room to drag")
    return value
end

local function press(S,s,value)
    local slider=S.scaleSlider
    s.leftDown=true
    slider.scripts.OnMouseDown(slider,"LeftButton")
    slider:SetValue(value)
end

local function release(S,s)
    local slider=S.scaleSlider
    slider.scripts.OnMouseUp(slider,"LeftButton")
    s.leftDown=false
    slider.scripts.OnUpdate(slider,0)
end

local function restored(p,S,spy,what)
    local saved=p.db.scale
    check(S.scaleSlider:GetValue()==saved,what..": slider returns to the saved scale")
    check(S.scaleLabel:GetText()==percent(saved),what..": label returns to the saved scale")
    check(p.db.scale==saved and #spy.calls==0,what..": no scale was applied")
end

do
    local p,_,S,spy=setup()
    local saved=p.db.scale
    S.settings:SyncScale(saved+.1)
    check(#spy.calls==0 and p.db.scale==saved,"(a) SyncScale does not apply a scale")
    check(S.scaleSlider:GetValue()==saved+.1 and S.scaleLabel:GetText()==percent(saved+.1),"(a) SyncScale updates slider and label")
end

do
    local p,s,S,spy=setup()
    local value=target(p)
    press(S,s,value)
    check(S.scaleLabel:GetText()==percent(value) and #spy.calls==0,"(b) dragging previews without applying")
    check(S.settings:IsShown(),"(b) Settings is open")
    S.settings:Hide()
    restored(p,S,spy,"(b) hiding mid-drag")
end

do
    local p,s,S,spy=setup()
    press(S,s,target(p))
    S.settingsTabs.friends:Click()
    restored(p,S,spy,"(c) switching tab mid-drag")
end

do
    local p,s,S,spy=setup()
    local value=target(p)
    press(S,s,value)
    release(S,s)
    check(#spy.calls==1 and spy.calls[1]==value,"(d) release applies the dragged scale once")
    check(p.db.scale==value and S.scaleSlider:GetValue()==value and S.scaleLabel:GetText()==percent(value),
        "(d) release saves the scale and keeps slider and label")
end

do
    local p,_,S=setup()
    local B=p.BlacklistBanner
    local button=S.testBannerButton.label
    check(button:GetText()=="Test banner","(e) banner starts hidden")
    S.settings:Hide()
    B.toggleTest()
    check(B.testShown(),"(e) banner opens while Settings is hidden")
    check(button:GetText()=="Hide test banner","(e) label follows the banner while hidden")
    S.settings:Show()
    check(button:GetText()=="Hide test banner","(e) label matches the banner after showing")

    S.settings:Hide()
    local notify=B.settingsTestChanged
    B.settingsTestChanged=nil
    B.toggleTest()
    B.settingsTestChanged=notify
    check(not B.testShown() and button:GetText()=="Hide test banner","(e) label is stale when the banner changed unnoticed")
    S.settings:Show()
    check(button:GetText()=="Test banner","(e) showing Settings syncs the label")
end

do
    local _,_,S=setup()
    local pane=S.settings
    local function snapshot(width,mode)
        S.layoutMode=mode
        pane:Arrange(width)
        local rows={S.automaticTarget,S.relogRefresh,S.automaticNameplates,S.skipDeleteConfirmation,S.muteBlacklistWhispers,
            S.muteBlacklistGuild}
        local widths={}
        for i,row in ipairs(rows) do widths[i]=row:GetWidth() end
        return {widths=widths,slider=S.scaleSlider:GetWidth(),tooltip=S.tooltipMembership:GetWidth(),
            banner=S.testBannerButton.points[1],opacity=S.bannerOpacitySlider:GetWidth()}
    end
    -- The Alerts split follows the layout mode (side pane or none), no longer a 780 width threshold.
    local narrow,wide=snapshot(779,"compact"),snapshot(780,"compact")
    for i=1,#narrow.widths do
        check(narrow.widths[i]==640 and wide.widths[i]==640,"(f) Friends and General rows use the full content width at 779 and 780")
    end
    check(narrow.slider==wide.slider,"(f) scale slider width is the same at 779 and 780")
    check(narrow.tooltip==640 and wide.tooltip==640,"(f) compact alerts rows keep the full content width at 779 and 780")
    local bannerWidth=S.testBannerButton:GetWidth()
    check(wide.banner[2]==24+640-bannerWidth and narrow.banner[2]==24+640-bannerWidth,
        "(f) the compact test banner button aligns to the full right edge at 779 and 780")
    check(wide.opacity==narrow.opacity,"(f) the compact opacity slider has the same width at 779 and 780")
    -- Wide: 1064 pane minus the 378 side pane leaves 686, so 638 of content; intermediate: 948-300=648, 600.
    for _,case in ipairs({{"wide",1064,638},{"intermediate",948,600}}) do
        local snap=snapshot(case[2],case[1])
        check(snap.tooltip==case[3],"(f) "..case[1].." alerts rows fill the column left of the side pane")
        for i=1,#snap.widths do check(snap.widths[i]==case[3],"(f) "..case[1].." Friends and General rows fill the same column") end
        check(snap.banner[2]==24+case[3]-bannerWidth,"(f) the "..case[1].." test banner button aligns to the column edge")
    end
    S.layoutMode="wide"
end

do
    local p,s,S,spy=setup()
    local value=target(p)
    S.scaleSlider:SetValue(value)
    check(#spy.calls==1 and spy.calls[1]==value and p.db.scale==value,"(g) a value change without a mouse button applies once and saves")
    check(S.scaleLabel:GetText()==percent(value),"(g) the label shows the applied value")
end

do
    local p,s,S,spy=setup()
    local value=target(p)
    press(S,s,value)
    s.leftDown=false
    S.scaleSlider.scripts.OnUpdate(S.scaleSlider,0)
    check(#spy.calls==1 and spy.calls[1]==value and p.db.scale==value,"(h) a release outside the track finishes through the button poll")
end

do
    local p,s,S,spy=setup()
    local value=target(p)
    local slider=S.scaleSlider
    press(S,s,value)
    slider.scripts.OnMouseUp(slider,"LeftButton")
    slider.scripts.OnUpdate(slider,0)
    check(#spy.calls==1 and spy.calls[1]==value and p.db.scale==value,"(i) a recorded release finishes even while the button reads down")
end

do
    local p,s,S,spy=setup()
    local first,saved=target(p),p.db.scale
    local slider=S.scaleSlider
    press(S,s,first)
    slider.scripts.OnMouseUp(slider,"LeftButton")
    slider.scripts.OnMouseDown(slider,"LeftButton")
    check(#spy.calls==1 and spy.calls[1]==first and p.db.scale==first,"(j) a new press applies the released gesture first")
    slider:SetValue(saved)
    check(#spy.calls==1 and S.scaleLabel:GetText()==percent(saved),"(j) the new gesture only previews")
    release(S,s)
    check(#spy.calls==2 and spy.calls[2]==saved and p.db.scale==saved,"(j) the second gesture applies on release")
end

do
    local p,s,S,spy=setup()
    local value=target(p)
    press(S,s,value)
    S.settings:Hide()
    S.scaleSlider:SetValue(value)
    restored(p,S,spy,"(k) a value change after a cancelled drag while hidden")
    S.settings:Show()
    press(S,s,value)
    check(S.scaleLabel:GetText()==percent(value) and #spy.calls==0,"(k) a new drag after reopening previews")
    release(S,s)
    check(#spy.calls==1 and spy.calls[1]==value and p.db.scale==value,"(k) a new drag after reopening applies")
end

do
    local p,s,S,spy=setup()
    local value=target(p)
    press(S,s,value)
    S.settings:Hide()
    S.settings:Show()
    S.settings:Hide()
    S.scaleSlider:SetValue(value)
    check(#spy.calls==1 and spy.calls[1]==value and p.db.scale==value,"(l) reopening clears the cancel so later changes apply")
end

for _,field in ipairs({"pointerOver","draggingThumb"}) do
    local p,s,S,spy=setup()
    local value=target(p)
    s.leftDown=true
    S.scaleSlider[field]=true
    S.scaleSlider:SetValue(value)
    check(#spy.calls==0 and p.db.scale~=value and S.scaleLabel:GetText()==percent(value),
        "(m) a track click before the press previews without applying ("..field..")")
    s.leftDown=false
    S.scaleSlider.scripts.OnUpdate(S.scaleSlider,0)
    check(#spy.calls==1 and spy.calls[1]==value and p.db.scale==value,"(m) the track click applies on release ("..field..")")
end

do
    local p,s,S,spy=setup()
    local value=target(p)
    local slider=S.scaleSlider
    slider.scripts.OnMouseDown(slider,"RightButton")
    slider:SetValue(value)
    check(#spy.calls==1 and spy.calls[1]==value and p.db.scale==value,"(x1) a right press starts no gesture")
end

do
    local p,s,S,spy=setup()
    local value=target(p)
    local slider=S.scaleSlider
    press(S,s,value)
    slider.scripts.OnMouseUp(slider,"RightButton")
    slider.scripts.OnUpdate(slider,0)
    check(#spy.calls==0 and p.db.scale~=value and S.scaleLabel:GetText()==percent(value),"(x2) a right release does not end the drag")
end

do
    local p,s,S,spy=setup()
    local value=target(p)
    S.scaleSlider.pointerOver=true
    s.leftDown=false
    S.scaleSlider:SetValue(value)
    check(#spy.calls==1 and spy.calls[1]==value and p.db.scale==value,"(x6) hovering without a button applies a value change at once")
end

do
    local p,s,S,spy=setup()
    local value=target(p)
    press(S,s,value)
    S.settingsTabs.friends:Click()
    S.settingsTabs.general:Click()
    s.leftDown=false
    check(S.settings:IsShown() and S.scaleSlider:IsVisible(),"(c2) the scale slider is visible again")
    S.scaleSlider:SetValue(value)
    check(#spy.calls==1 and spy.calls[1]==value and p.db.scale==value,"(c2) a visible slider applies after a cancelled drag")
end

do
    local _,_,S=setup()
    S.settings:SyncScale(1.15)
    check(S.scaleLabel:GetText()=="115%","(x23) the label rounds 1.15 to 115%")
end

do
    -- The group browser row sits in Encounters, on by default, and its click stores the key and refreshes the highlight.
    local p,_,S=setup()
    local row=S.lfgHighlight
    check(not row:IsVisible(),"the group browser row is hidden while Alerts is open")
    S.settingsTabs.encounters:Click()
    check(row:IsVisible() and row:GetChecked() and p.db.lfgHighlight==true,"the group browser row shows in Encounters, on by default")
    local refreshed=0
    p.LfgHighlight.refresh=function() refreshed=refreshed+1 end
    row:Click()
    check(p.db.lfgHighlight==false and not row:GetChecked() and refreshed==1,"clicking the row turns the setting off and refreshes the highlight")
    row:Click()
    check(p.db.lfgHighlight==true and row:GetChecked() and refreshed==2,"clicking it again turns it on and refreshes")
    for _,tab in ipairs({"alerts","friends","general","changelog"}) do
        S.settingsTabs[tab]:Click()
        check(not row:IsVisible(),"the group browser row is not on the "..tab.." tab")
    end
end

do
    -- A missing key reads as on; a throwing refresh is reported once and the key is still stored.
    local p,s,S=setup()
    S.settingsTabs.encounters:Click()
    local row=S.lfgHighlight
    p.db.lfgHighlight=nil
    row:Click()
    check(p.db.lfgHighlight==false and not row:GetChecked(),"a missing key reads as on: the click turns it off")
    local seen={}
    s.errorHandler=function(err) seen[#seen+1]=err end
    p.LfgHighlight.refresh=function() error("boom",0) end
    check(pcall(row.Click,row),"a throwing refresh does not raise into the click")
    check(p.db.lfgHighlight==true and row:GetChecked(),"the key is stored and the row reads on")
    check(#seen==1 and seen[1]=="boom","the refresh error is reported once")
    p.LfgHighlight=nil
    check(pcall(row.Click,row) and p.db.lfgHighlight==false and #seen==1,"a missing module does not raise and reports nothing")
end

for _,s in ipairs(instances) do
    check(s.forbiddenCalls==0,"no forbidden native call in a scenario")
end
check(H.forbiddenCalls==0,"no forbidden native call in the spec")

print(("RESULT settings %d checks passed"):format(count))
