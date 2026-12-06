-- Reopening the window follows a resolution or UI scale change that happened while it was closed.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; assert(value,label) end

local p,s,e=H.fresh(root,nil,{1920,1080},{region=3,time=100})
s:event("ADDON_LOADED","WhoWho")
p.Toggle()
local S=p.Shell
local layouts=0
local layout=S.Layout
S.Layout=function(...) layouts=layouts+1; return layout(...) end
check(S.layoutMode=="wide","wide at 1920")
local wideWidth=S.window:GetWidth()

p.Toggle(); layouts=0
p.Toggle()
check(layouts==0,"reopen without viewport change does not relayout")
check(S.window:GetWidth()==wideWidth,"width kept")

p.Toggle()
e.UIParent:SetSize(900,700)
p.Toggle()
check(layouts==1,"reopen after viewport change relayouts once")
check(S.window:GetWidth()<wideWidth,"width follows smaller viewport")
check(S.layoutMode~="wide","mode follows smaller viewport")
local low,high=p.ScaleLimits()
check(p.db.scale>=low and p.db.scale<=high,"scale re-clamped")
check(S.window:IsShown(),"window open")

-- A smaller scale inside the new limits is not touched.
p.Toggle(); p.db.scale=0.8; S.window:SetScale(0.8); e.UIParent:SetSize(1920,1080)
p.Toggle()
check(p.db.scale==0.8,"user scale kept when within limits")
print("RESULT shell_reopen_layout "..count.." passed")
