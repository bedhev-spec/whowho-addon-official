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
check(pre and pre:IsShown(),"preload frame exists, shown so glyphs really render")
check(font(pre.record)==p.media.."Gelasio-Regular.ttf" and pre.record:GetText():find("+",1,true),"preload covers the record size with + and ?")
check(font(pre.name)==p.media.."NotoSans-SemiBold.ttf","preload loads semibold")
check(font(pre.presence)==p.media.."NotoSans-Regular.ttf","preload loads regular")
check(font(pre.brand)==p.media.."Gelasio-Regular.ttf","preload loads Gelasio")
check(pre.name:GetText()~="","preload label has text")
check(pre.SetAlphaArgs and pre.SetAlphaArgs[1]==0.01,"preload is near-invisible while it is shown")
local tick=pre:GetScript("OnUpdate")
check(type(tick)=="function","preload waits for drawn frames")
tick(pre,0.016); tick(pre,0.016)
check(pre:IsShown() and pre:GetScript("OnUpdate")==tick,"preload stays through two drawn frames")
tick(pre,0.016)
check(not pre:IsShown() and pre:GetScript("OnUpdate")==nil,"preload hides for good on the third update")

local label=pre:CreateFontString(nil,"OVERLAY","GameFontNormal")
local sets={}
local realSet=label.SetText
label.SetText=function(self,text,...) sets[#sets+1]=text; return realSet(self,text,...) end
realSet(label,"Recent")
p.FontSize(label,13,"semi")
check(#sets==2 and sets[1]=="" and sets[2]=="Recent","FontSize clears then re-sets the current text after a font change")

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
check(last and log[last+1]=="text:" and log[last+2]=="text:Recent","TextTab caption cleared then re-set after its final font change")
check(tab.label:GetText()=="Recent","TextTab keeps its caption")

-- Every font change on a tab label is followed by a clear and a re-set, so selection redraws it.
local other=p.TextTab(p.fontPreload,"Other",24,function() end)
local tlog={}
methods.SetFont=function(f,...) if f==tab.label or f==other.label then tlog[#tlog+1]={f,"font"} end return rf(f,...) end
methods.SetText=function(f,t,...) if f==tab.label or f==other.label then tlog[#tlog+1]={f,"text",t} end return rt(f,t,...) end
local function pick(a,b)
    for _=1,2 do a.selected=true; b.selected=false; p.UpdateButton(a); p.UpdateButton(b) end
end
pick(tab,other); pick(other,tab); pick(tab,other)
methods.SetFont,methods.SetText=rf,rt
local fonts,paired=0,true
for i,e in ipairs(tlog) do
    if e[2]=="font" then
        fonts=fonts+1
        local c,r=tlog[i+1],tlog[i+2]
        local text=e[1]==tab.label and "Recent" or "Other"
        if not(c and c[1]==e[1] and c[2]=="text" and c[3]=="" and r and r[1]==e[1] and r[3]==text) then paired=false end
    end
end
check(fonts>0 and paired,"each tab font change is followed by a clear then a re-set")
check(tab.label:GetText()=="Recent" and other.label:GetText()=="Other","tab text intact after selection changes")

-- The alternate caption sets the hit-box width; the tab keeps its own text.
local wide=p.TextTab(p.fontPreload,"Hi",24,function() end,"A much longer alternate caption")
wide.label:SetText("A much longer alternate caption")
local altWidth=wide.label:GetUnboundedStringWidth()
wide.label:SetText("Hi")
check(altWidth>wide.label:GetUnboundedStringWidth(),"alternate caption is wider than the caption")
check(wide:GetWidth()>=math.ceil(altWidth)+16,"TextTab width fits the alternate caption")
check(wide.label:GetText()=="Hi","TextTab keeps its own caption after measuring")

-- Weight-dependent width: the hit box must fit the SemiBold caption too (harness width ignores weight).
local rw=methods.GetUnboundedStringWidth
methods.GetUnboundedStringWidth=function(f,...)
    local w=rw(f,...)
    if (f:GetFont() or ""):find("SemiBold",1,true) then w=w*1.2 end
    return w
end
local heavy=p.TextTab(p.fontPreload,"Recent",24,function() end)
heavy.label:SetFont(p.media.."NotoSans-SemiBold.ttf",13,"")
local semiWidth=heavy.label:GetUnboundedStringWidth()
methods.GetUnboundedStringWidth=rw
heavy.label:SetFont(p.media.."NotoSans-Regular.ttf",13,"")
check(semiWidth>heavy.label:GetUnboundedStringWidth(),"SemiBold caption measures wider")
check(heavy:GetWidth()>=math.ceil(semiWidth)+16,"TextTab width fits the SemiBold caption")

print(("RESULT tab-font %d passed 0 failed"):format(count))
