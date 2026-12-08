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
print(("RESULT scale_choice %d passed"):format(count))
