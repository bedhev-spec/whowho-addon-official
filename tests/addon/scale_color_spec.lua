-- Window scale (clamp, apply, relayout) and the interface colour setter, driven through the real addon.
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
    local p,s,e=H.fresh(root,saved,nil,{region=3,time=100})
    e.UIParent:SetSize(width,height)
    s:event("ADDON_LOADED","WhoWho")
    return p,s,e
end

-- The slider range is [min(0.5,high), high]; high follows the viewport and never drops under 0.1.
do
    local p=boot({},1360,832)
    local low,high=p.ScaleLimits()
    check(low==0.5 and near(high,(832-24)/720),"limits follow the height on a wide viewport: "..tostring(high))
    local q,_,e=boot({},484,800)
    low,high=q.ScaleLimits()
    check(low==0.5 and near(high,(484-24)/472),"limits follow the width on a narrow viewport: "..tostring(high))
    e.UIParent:SetSize(50,50)
    low,high=q.ScaleLimits()
    check(low==0.1 and high==0.1,"a tiny viewport pins both limits to 0.1")
    e.UIParent:SetSize(inf,800)
    low,high=q.ScaleLimits()
    check(low==0.5 and high==1.5,"a non-finite viewport falls back to 1.5")
    e.UIParent:SetSize(1360,nan)
    low,high=q.ScaleLimits()
    check(low==0.5 and high==1.5,"a NaN viewport falls back to 1.5")
    e.UIParent:SetSize(0,0)
    low,high=q.ScaleLimits()
    check(low==0.5 and high==1.5,"an unsized viewport falls back to 1.5")
    e.UIParent:SetSize(3840,2160)
    low,high=q.ScaleLimits()
    check(low==0.5 and high==1.5,"a large viewport caps at 1.5")
end

-- Clamp: bounds, non-finite and non-number input, and the saved scale read at boot.
do
    local p=boot({},1360,832)
    local _,high=p.ScaleLimits()
    local function setTo(value) p.SetScale(value); return p.db.scale end
    check(setTo(3)==1.5 and near(p.EffectiveScale(),high),"a scale above the slider range is stored at its maximum; the window shows the viewport limit")
    check(setTo(0.2)==0.5,"a scale below the limit is clamped to it")
    check(setTo(-1)==0.5,"a negative scale is clamped to the low limit")
    check(setTo(0.75)==0.75,"a scale in range is stored as is")
    check(setTo(0.75)==0.75 and setTo(nan)==1,"NaN becomes 1")
    check(setTo(0.75)==0.75 and setTo(inf)==1,"+inf becomes 1")
    check(setTo(0.75)==0.75 and setTo(-inf)==1,"-inf becomes 1")
end
do
    local p=boot({},1360,832)
    local _,high=p.ScaleLimits()
    for _,case in ipairs({{nil,1},{nan,1},{inf,1},{-inf,1},{"2",1},{true,1},{{},1},{3,high},{0.1,0.5},{0.8,0.8}}) do
        check(p.ClampScale(case[1])==case[2],"ClampScale("..tostring(case[1])..") is "..tostring(case[2]))
    end
    check(boot({scale=3},1360,832).db.scale==1.5,"a saved scale above the slider range boots at its maximum")
    check(boot({scale=0.8},1360,832).db.scale==0.8,"a saved scale in range boots unchanged")
    check(boot({scale="big"},1360,832).db.scale==1,"a saved non-number scale boots as 1")
    do
        local q=boot({scale=2},484,800)
        check(q.db.scale==1.5 and near(q.EffectiveScale(),(484-24)/472),"a saved scale keeps its choice; the viewport clamps only what is shown")
    end
end

-- Apply: without a window only the saved value changes; with one the window follows and re-lays out when needed.
do
    local p,_,e=boot({},1360,832)
    local S=p.Shell
    local layouts=0
    local realLayout=S.Layout
    S.Layout=function() layouts=layouts+1 end
    check(S.window==nil,"the window is not built before the first toggle")
    p.SetScale(0.7)
    check(p.db.scale==0.7 and layouts==0,"without a window SetScale only stores the scale")

    S.Layout=realLayout
    p.Toggle()
    S.Layout=function() layouts=layouts+1; return realLayout() end
    local sets,syncs={},{}
    local window=S.window
    window.SetScale=function(self,value) sets[#sets+1]=value; self.scale=value end
    S.settings.SyncScale=function(_,value) syncs[#syncs+1]=value end
    layouts=0
    S.layoutViewportWidth,S.layoutViewportHeight=e.UIParent:GetWidth(),e.UIParent:GetHeight()

    p.SetScale(0.9)
    check(p.db.scale==0.9 and #sets==1 and sets[1]==0.9 and window.scale==0.9,"a changed scale is applied to the window")
    check(layouts==1 and #syncs==1 and syncs[1]==0.9,"a changed scale lays out once and syncs the slider")

    layouts=0; sets={}; syncs={}
    p.SetScale(0.9)
    check(#sets==0 and layouts==0,"the same scale in the same viewport neither rescales nor lays out")
    check(#syncs==1 and syncs[1]==0.9,"the slider is synced even when nothing changed")

    layouts=0; sets={}
    e.UIParent:SetSize(1400,832)
    p.SetScale(0.9)
    check(layouts==1 and #sets==0,"a viewport width change lays out without rescaling")
    layouts=0
    p.SetScale(0.9)
    check(layouts==0,"the next call with that viewport lays out nothing")
    e.UIParent:SetSize(1400,860)
    p.SetScale(0.9)
    check(layouts==1,"a viewport height change lays out")

    layouts=0; syncs={}
    p.SetScale(10)
    local _,high=p.ScaleLimits()
    check(p.db.scale==1.5 and syncs[1]==high and window.scale==high,"the choice is stored; the viewport-clamped value is what the window and slider receive")
    layouts=0
    p.SetScale(10)
    check(layouts==0,"a repeated out-of-range request settles on the clamped value")
end

-- Colour setter: stores what the theme returns, so an unknown or retired id lands on a real preset.
do
    local p=boot({},1360,832)
    local forest
    for _,preset in ipairs(p.interfaceColors) do if preset.id~=p.defaultInterfaceColor then forest=forest or preset.id end end
    p.SetInterfaceColor(forest)
    check(p.db.interfaceColor==forest,"a valid id is stored")
    p.SetInterfaceColor("no such colour")
    check(p.db.interfaceColor==p.defaultInterfaceColor,"an unknown id stores the default")
    p.SetInterfaceColor(forest)
    p.SetInterfaceColor(nil)
    check(p.db.interfaceColor==p.defaultInterfaceColor,"nil stores the default")
    local seen
    p.ApplyInterfaceColor=function(value) seen=value; return "from theme" end
    p.SetInterfaceColor("anything")
    check(seen=="anything" and p.db.interfaceColor=="from theme","the stored value is the one the theme returns")
end

print(("RESULT scale color %d checks passed"):format(count))
