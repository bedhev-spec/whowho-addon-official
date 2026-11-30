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

-- Selecting, reselecting and switching tabs must never re-font a drawn tab label.
local other=p.TextTab(p.fontPreload,"Other",24,function() end)
local fonts=0
methods.SetFont=function(f,...) if f==tab.label or f==other.label then fonts=fonts+1 end return rf(f,...) end
local function pick(a,b)
    for _=1,2 do a.selected=true; b.selected=false; p.UpdateButton(a); p.UpdateButton(b) end
end
pick(tab,other); pick(other,tab); pick(tab,other)
methods.SetFont=rf
check(fonts==0,"tab selection never calls SetFont on a tab label")
check(tab.label:GetText()=="Recent" and other.label:GetText()=="Other","tab text intact after selection changes")
for _,t in ipairs({tab,other}) do
    check(t.label:GetFont()==p.media.."NotoSans-Regular.ttf" and select(2,t.label:GetFont())==13,"tab label keeps Regular 13")
end

-- The alternate caption sets the hit-box width; the tab keeps its own text.
local wide=p.TextTab(p.fontPreload,"Hi",24,function() end,"A much longer alternate caption")
wide.label:SetText("A much longer alternate caption")
local altWidth=wide.label:GetUnboundedStringWidth()
wide.label:SetText("Hi")
check(altWidth>wide.label:GetUnboundedStringWidth(),"alternate caption is wider than the caption")
check(wide:GetWidth()>=math.ceil(altWidth)+16,"TextTab width fits the alternate caption")
check(wide.label:GetText()=="Hi","TextTab keeps its own caption after measuring")

print(("RESULT tab-font %d passed 0 failed"):format(count))
