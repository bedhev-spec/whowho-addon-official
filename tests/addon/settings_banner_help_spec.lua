-- Settings > Alerts banner help: measured with no pinned height after a width change, and the rows below follow it. Simulated.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
s:event("ADDON_LOADED","WhoWho")
p.Toggle()
local S=p.Shell
S.window:Show(); S.nav.settings:Click(); S.layoutMode="compact"
S.settingsTabs.alerts:Click()
local function yOf(w) local _,_,y=w:GetPoint(); return -y end
local help
for _,n in ipairs(s.nodes) do
    if n.GetText and (n:GetText() or ""):find("Drag the test banner",1,true) and n:IsVisible() then help=n end
end
check(help,"banner help found")

-- The harness ignores height when measuring, so a spy records the height at measure time.
local seen
local measure=help.GetStringHeight
help.GetStringHeight=function(self) local h=measure(self); seen={height=self:GetHeight(),measured=h}; return h end
local function arrange(width) seen=nil; S.settings:SetSize(width,700); S.settings:Arrange(width) end

arrange(1400)
local wideHeight=help:GetHeight()
arrange(472)
check(seen and seen.height==0,"help is measured with no pinned height after a width change")
check(help:GetHeight()==seen.measured and seen.measured>wideHeight,"a narrower help wraps taller and is pinned to the new measure: "..wideHeight.." -> "..help:GetHeight())
local helpBottom=yOf(help)+help:GetHeight()
local buttonY=yOf(S.testBannerButton)
check(yOf(S.bannerOpacitySlider)>=math.max(helpBottom,buttonY+S.testBannerButton:GetHeight()),"the opacity row clears the taller help and the button")
arrange(380)
check(seen.height==0 and help:GetHeight()==seen.measured,"the stacked help is measured with no pinned height")
local stackedBottom=yOf(help)+help:GetHeight()
check(yOf(S.testBannerButton)==stackedBottom+8,"the stacked test button sits 8 under the help")
check(yOf(S.bannerOpacitySlider)>=yOf(S.testBannerButton)+S.testBannerButton:GetHeight(),"the opacity row follows the stacked button")
arrange(1400)
check(seen.height==0 and help:GetHeight()==wideHeight and help:GetHeight()==seen.measured,"a wider help is measured unpinned and shrinks back")
S.testBannerButton:Click()
check(S.testBannerButton:IsShown() and S.bannerOpacitySlider:IsShown(),"the banner controls still work after resizing")

print(string.format("RESULT settings-banner-help %d passed; simulated, no client look established",count))
