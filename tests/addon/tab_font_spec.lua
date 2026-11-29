-- Font preload and text re-apply after a font change. Simulated: no real font loading.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function font(label) return (label:GetFont()) end

local p,s=H.fresh(root)
local pre=p.fontPreload
check(pre and not pre:IsShown(),"preload frame exists and is hidden")
check(font(pre.semi)==p.media.."NotoSans-SemiBold.ttf","preload loads semibold")
check(font(pre.regular)==p.media.."NotoSans-Regular.ttf","preload loads regular")
check(font(pre.brand)==p.media.."Gelasio-Regular.ttf","preload loads Gelasio")
check(pre.semi:GetText()~="","preload label has text")

local label=pre:CreateFontString(nil,"OVERLAY","GameFontNormal")
local sets={}
local realSet=label.SetText
label.SetText=function(self,text,...) sets[#sets+1]=text; return realSet(self,text,...) end
realSet(label,"Recent")
p.FontSize(label,13,"semi")
check(#sets==1 and sets[1]=="Recent","FontSize re-sets the current text after a font change")

local bare={GetFont=function() return "x" end,SetFont=function() return true end,
    GetText=function() return nil end,SetText=function() error("no text set") end,
    SetShadowColor=function() end,SetShadowOffset=function() end}
p.FontSize(bare,13,"semi")
check(true,"FontSize skips SetText without text")

-- Creation order: the last font change must be followed by a SetText of the caption.
local log={}
local methods=getmetatable(label).__index
local rf,rt=methods.SetFont,methods.SetText
methods.SetFont=function(f,...) log[#log+1]="font"; return rf(f,...) end
methods.SetText=function(f,t,...) log[#log+1]="text:"..tostring(t); return rt(f,t,...) end
local tab=p.TextTab(p.fontPreload,"Recent",24,function() end,"Last hour")
methods.SetFont,methods.SetText=rf,rt
local last
for i=#log,1,-1 do if log[i]=="font" then last=i break end end
check(last and log[last+1]=="text:Recent","TextTab caption re-set after its final font change")
check(tab.label:GetText()=="Recent","TextTab keeps its caption")

print(("RESULT tab-font %d passed 0 failed"):format(count))
