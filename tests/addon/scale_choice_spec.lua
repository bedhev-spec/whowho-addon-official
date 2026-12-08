-- Window scale: saved value sanitizing, slider gestures, open and layout width. Pins behavior the scale fix must keep.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local nan,inf=0/0,math.huge
local function near(a,b) return type(a)=="number" and math.abs(a-b)<1e-9 end

local function boot(saved,width,height)
    local p,s,e=H.fresh(root,saved,{width,height},{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho")
    return p,s,e
end

-- Boot: a valid choice stays; unusable values land on a sane one.
do
    check(boot({scale=0.8},3840,2160).db.scale==0.8,"a valid saved scale boots unchanged")
    for _,junk in ipairs({"big",true,nan,inf,-inf}) do
        check(boot({scale=junk},3840,2160).db.scale==1,"a junk saved scale boots as 1: "..tostring(junk))
    end
    check(boot({},3840,2160).db.scale==1,"a missing saved scale boots as 1")
    check(boot({scale=99},3840,2160).db.scale==1.5,"a huge saved scale boots at the slider maximum")
    check(boot({scale=0.1},3840,2160).db.scale==0.5,"a tiny saved scale boots at the slider minimum")
end

-- Slider: drag previews, release commits, hiding mid-drag cancels.
local function open(saved,width,height)
    local p,s,e=boot(saved,width,height)
    p.Toggle()
    local S=p.Shell
    S.nav.settings:Click()
    return p,s,e,S
end
local function press(S,s,value)
    local slider=S.scaleSlider
    s.leftDown=true
    slider.scripts.OnMouseDown(slider,"LeftButton")
    slider:SetValue(value)
end
do
    local p,s,_,S=open({scale=0.8},3840,2160)
    press(S,s,1.2)
    check(p.db.scale==0.8 and S.scaleLabel:GetText()=="120%","dragging previews without saving")
    S.scaleSlider.scripts.OnMouseUp(S.scaleSlider,"LeftButton"); s.leftDown=false
    S.scaleSlider.scripts.OnUpdate(S.scaleSlider,0)
    check(p.db.scale==1.2 and S.window:GetScale()==1.2 and S.scaleSlider:GetValue()==1.2,"release saves and applies the scale")
end
do
    local p,s,_,S=open({scale=0.8},3840,2160)
    press(S,s,1.2)
    S.settings:Hide()
    check(p.db.scale==0.8 and S.window:GetScale()==0.8 and S.scaleSlider:GetValue()==0.8 and S.scaleLabel:GetText()=="80%","a cancelled drag keeps the scale and resets the slider")
end

-- Open with an unchanged viewport keeps the scale everywhere.
do
    local p,_,_,S=open({scale=0.8},3840,2160)
    p.Toggle(); p.Toggle()
    check(p.db.scale==0.8 and S.window:GetScale()==0.8 and S.scaleSlider:GetValue()==0.8,"reopening in the same viewport changes nothing")
end

-- Layout width follows the scale; a viewport change while open relays out through SetScale.
do
    local p,_,e,S=open({scale=1},1200,2000)
    check(near(S.window:GetWidth(),1200-24),"scale 1 fills the viewport width minus the margin: "..S.window:GetWidth())
    p.SetScale(1.25)
    check(near(S.window:GetWidth(),(1200-24)/1.25),"a larger scale narrows the window in layout units")
    e.UIParent:SetSize(1000,2000)
    p.SetScale(p.db.scale)
    check(p.db.scale==1.25 and near(S.window:GetWidth(),(1000-24)/1.25),"a viewport change relays out and keeps the scale")
end

-- The saved value is the user's choice; the viewport only limits what is shown.
do
    local low,high=boot({},484,800).ScaleLimits()
    check(low==0.5 and near(high,(484-24)/472),"limits at a small viewport")
    local p=boot({},3840,2160)
    check(p.ClampScale(nan,true)==1 and p.ClampScale("x",true)==1 and p.ClampScale(nil,true)==1,"the direct clamp turns junk into 1")
    check(p.ClampScale(0.8,true)==0.8 and p.ClampScale(9,true)==1.5 and p.ClampScale(0.1,true)==0.5,"the direct clamp keeps in-range values and bounds the rest")
end
do
    local p,_,e,S=open({scale=1.4},3840,2160)
    p.Toggle()
    e.UIParent:SetSize(900,700)
    p.Toggle()
    local _,high=p.ScaleLimits()
    check(high<1.4,"fixture: the smaller viewport limits below the choice")
    check(p.db.scale==1.4,"open after the viewport shrinks keeps the saved choice")
    check(S.window:GetScale()==high and near(S.window:GetWidth(),math.max(472,(900-24)/high)),"the window uses the clamped scale")
    check(S.scaleSlider:GetValue()==high and S.scaleLabel:GetText()==string.format("%d%%",math.floor(high*100+.5)),"the slider shows the effective value")
    p.Toggle()
    e.UIParent:SetSize(3840,2160)
    p.Toggle()
    check(p.db.scale==1.4 and S.window:GetScale()==1.4 and S.scaleSlider:GetValue()==1.4,"when the viewport grows back the window returns to the choice")
    e.UIParent:SetSize(900,700)
    p.ApplyScale()
    check(p.db.scale==1.4 and S.window:GetScale()==high and S.scaleSlider:GetValue()==high,"a direct apply syncs the slider and keeps the choice")
end
do
    local p,s,e,S=open({scale=1.4},3840,2160)
    p.Toggle()
    e.UIParent:SetSize(900,700)
    p.Toggle()
    press(S,s,0.7)
    S.scaleSlider.scripts.OnMouseUp(S.scaleSlider,"LeftButton"); s.leftDown=false
    S.scaleSlider.scripts.OnUpdate(S.scaleSlider,0)
    check(p.db.scale==0.7 and S.window:GetScale()==0.7,"writing through the slider stores the choice")
end

-- Small viewport, large choice: the first window and the cancel paths show the effective scale, never the raw choice.
do
    local p,_,_,S=open({scale=1.4},900,700)
    local _,high=p.ScaleLimits()
    check(high<1.4 and p.db.scale==1.4 and S.window:GetScale()==high,"the first window is created at the clamped scale")
end
do
    local p,s,_,S=open({scale=1.4},900,700)
    local _,high=p.ScaleLimits()
    press(S,s,0.7)
    S.settings:CancelScale(); s.leftDown=false
    check(p.db.scale==1.4 and S.scaleSlider:GetValue()==high and S.scaleLabel:GetText()==string.format("%d%%",math.floor(high*100+.5)),"a cancelled drag shows the effective scale and keeps the choice")
end
do
    local p,s,_,S=open({scale=1.4},900,700)
    local _,high=p.ScaleLimits()
    press(S,s,0.7)
    S.settings:Hide(); s.leftDown=false
    S.scaleSlider:SetValue(0.6)
    check(p.db.scale==1.4 and S.scaleSlider:GetValue()==high and S.window:GetScale()==high,"a value change after a hidden cancel shows the effective scale and keeps the choice")
end

-- A click on the thumb without moving it is not a user change: the fitted value must not replace the choice.
do
    local p,s,_,S=open({scale=1.4},900,700)
    local _,high=p.ScaleLimits()
    local slider=S.scaleSlider
    s.leftDown=true
    slider.scripts.OnMouseDown(slider,"LeftButton")
    slider.scripts.OnMouseUp(slider,"LeftButton"); s.leftDown=false
    slider.scripts.OnUpdate(slider,0)
    check(p.db.scale==1.4 and S.window:GetScale()==high and slider:GetValue()==high,"a press and release without movement keeps the choice and the fitted scale")
    press(S,s,0.7)
    slider.scripts.OnMouseUp(slider,"LeftButton"); s.leftDown=false
    slider.scripts.OnUpdate(slider,0)
    check(p.db.scale==0.7 and S.window:GetScale()==0.7,"a real move after that still stores the new choice")
end

-- The client slider snaps to its step, so its synced value can differ from the effective scale.
do
    local p,s,_,S=open({scale=1.4},900,700)
    local slider=S.scaleSlider
    local real=slider.SetValue
    slider.SetValue=function(self,value) return real(self,math.floor(value/0.05)*0.05) end
    S.settings:SyncScale(0.7) -- move off the effective value so the next sync goes through SetValue
    S.settings:SyncScale(p.EffectiveScale())
    local snapped=slider:GetValue()
    check(snapped~=p.EffectiveScale() and snapped~=p.db.scale,"fixture: the stub slider holds a snapped value")
    s.leftDown=true
    slider.scripts.OnMouseDown(slider,"LeftButton")
    slider.scripts.OnMouseUp(slider,"LeftButton"); s.leftDown=false
    slider.scripts.OnUpdate(slider,0)
    check(p.db.scale==1.4 and S.window:GetScale()==p.EffectiveScale(),"a release without movement on a snapped slider keeps the choice")
end
print(("RESULT scale_choice %d passed"):format(count))
