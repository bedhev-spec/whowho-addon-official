-- Gelasio labels swap to Noto SemiBold for names outside U+0020..U+017F. Simulated fonts.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local p,_,e=H.fresh(root)
local GEL,NOTO=p.media.."Gelasio-Regular.ttf",p.media.."NotoSans-SemiBold.ttf"
local function new() return p.fontPreload:CreateFontString(nil,"OVERLAY","GameFontNormal") end
local function brand(text)
    local l=new(); p.Type(l,"record"); l:SetText(text); return l
end
local function font(l) local f,size=l:GetFont(); return f,size end

local f,size=font(brand("Thoribas"))
check(f==GEL and size==22,"Latin name keeps Gelasio")
f,size=font(brand("Торибас Секироносец"))
check(f==NOTO and size==22,"Cyrillic name uses Noto SemiBold at the same size")
check(font(brand("Çaşkın Øre"))==GEL,"Latin-1 and Extended-A accents stay Gelasio")
check(font(brand("Ž ſ"))==GEL,"U+017F is the last Gelasio scalar")
local punct="l’entrée – Ça… x"
check(font(brand(punct))==GEL,"typographic quotes, dashes and ellipsis stay Gelasio")
check(font(brand("a\226\128\191"))==GEL,"U+203F is the last covered punctuation scalar")
check(font(brand(punct.."Т"))==NOTO,"the same text plus one Cyrillic letter uses Noto")
check(font(brand("a\226\129\128"))==NOTO,"U+2040 is outside the covered punctuation")
check(font(brand("10 €"))==NOTO,"U+20AC uses Noto")
check(font(brand("a →"))==NOTO,"U+2192 uses Noto")
check(font(brand("Ƒ"))==NOTO,"U+0192 is above the Gelasio range")
check(font(brand("Αλφα"))==NOTO,"Greek uses Noto")
check(font(brand("Bad\255"))==NOTO,"invalid UTF-8 uses Noto")
check(font(brand("Bad\128"))==NOTO,"a stray continuation byte uses Noto")
check(font(brand(""))==GEL,"empty text keeps Gelasio")

local l=brand("Thoribas")
local sets=0
local raw=l.SetText
l.SetText=function(...) sets=sets+1; return raw(...) end
l:SetText("Торибас"); check(font(l)==NOTO,"Latin -> Cyrillic swaps to Noto")
l:SetText("Thoribas"); check(font(l)==GEL,"Cyrillic -> Latin swaps back")
l:SetText("Торибас"); check(font(l)==NOTO,"and to Noto again")
l:SetText("Торибас"); check(font(l)==NOTO,"same text keeps Noto")

-- Redraw and recursion: one swap re-sets the text once, no loop.
local l2=brand("Thoribas")
local calls={}
local inner=l2.SetText
l2.SetText=function(self,t,...) calls[#calls+1]="T:"..t; return inner(self,t,...) end
local innerFont=l2.SetFont
l2.SetFont=function(self,file,...) calls[#calls+1]="F:"..file; return innerFont(self,file,...) end
l2:SetText("Торибас")
check(table.concat(calls,"|")==table.concat({"T:Торибас","F:"..NOTO,"T:","T:Торибас"},"|") and l2:GetText()=="Торибас","a swap sets the font between the new text and one clear and re-set, then stops")
local n=#calls
l2:SetText("Секира")
check(#calls-n==1,"a second Cyrillic text does not swap again")
local fontCalls=0
local rawFont=l2.SetFont
l2.SetFont=function(...) fontCalls=fontCalls+1; return rawFont(...) end
l2:SetText("Секира"); l2:SetText("Thoribas")
check(fontCalls==1,"SetFont runs only when the chosen file changes")

-- A pre-set text picks the font in FontSize itself.
local l3=new(); l3:SetText("Торибас"); p.Type(l3,"record")
check(font(l3)==NOTO,"FontSize reads the current text")

-- Switching a label to another role stops the swap.
local l4=brand("Торибас"); p.Type(l4,"body")
l4:SetText("Thoribas"); check(font(l4)==p.media.."NotoSans-Regular.ttf","a non-brand role is not swapped")
l4:SetText("Торибас"); check(font(l4)==p.media.."NotoSans-Regular.ttf","a non-brand role stays Noto Regular")

-- SetFont failure falls back to the old font and keeps going.
local l5=new(); l5:SetFont("OLD",14,"")
local fail=true
local realFont=l5.SetFont
l5.SetFont=function(self,file,...)
    if fail and file:find("Gelasio",1,true) then return false end
    return realFont(self,file,...)
end
p.FontSize(l5,22,"brand")
check(font(l5)=="OLD","a refused Gelasio falls back to the previous font")
l5:SetText("Торибас"); check(font(l5)==NOTO,"a later Cyrillic text still swaps to Noto")

-- Secret text is not scanned.
local l6=brand("Thoribas")
l6.GetText=function() return nil end
l6:SetText("x"); check(font(l6)==GEL,"unreadable text keeps the current font")

local l8=brand("Thoribas")
l8.GetText=function() return {} end
l8:SetText("x"); check(font(l8)==GEL,"a text the scan cannot read keeps the current font")

-- Cleared text keeps the current font; the next readable text still swaps.
local l9=brand("Торибас")
local setFonts=0
local rawSetFont=l9.SetFont
l9.SetFont=function(...) setFonts=setFonts+1; return rawSetFont(...) end
l9:SetText(""); check(font(l9)==NOTO and setFonts==0,"empty text keeps Noto without a SetFont call")
l9:SetText("Thoribas"); check(font(l9)==GEL and setFonts==1,"a Latin text after the empty one swaps to Gelasio")

-- Text the scan cannot read keeps the current font.
local l10=brand("Торибас")
local setFonts10=0
local rawSetFont10=l10.SetFont
l10.SetFont=function(...) setFonts10=setFonts10+1; return rawSetFont10(...) end
l10.GetText=function() return {} end
l10:SetText("x"); check(font(l10)==NOTO and setFonts10==0,"an unreadable text keeps Noto without a SetFont call")

-- A SetText error during the redraw frees the label, keeps its text and later swaps still work.
local l11=brand("Thoribas")
local failRedraw=true
local innerSet=l11.SetText
l11.SetText=function(self,t,...)
    if failRedraw and self.wwBusy and t~="" then failRedraw=false; error("boom") end
    return innerSet(self,t,...)
end
l11:SetText("Торибас")
check(l11.wwBusy==nil and l11:GetText()=="Торибас" and font(l11)==NOTO,"a failed redraw clears wwBusy and restores the text")
l11:SetText("Thoribas"); check(font(l11)==GEL,"a later text change still swaps fonts after a failed redraw")

-- Non-Latin client locale untouched.
p.clientLocale="koKR"
local l7=new(); l7:SetFont("CLIENT",14,""); p.FontSize(l7,22,"brand"); l7:SetText("Торибас")
check(font(l7)=="CLIENT","non-Latin client locale keeps the client font")
p.clientLocale=nil

-- Real call site: the live blacklist banner.
local bp,_,be=dofile(root.."/tests/addon/banner_support.lua")(root).fresh()
local B=bp.BlacklistBanner
B.showLive("Торибас Секироносец","Griefing")
local banner=be.WhowhoBlacklistLiveBanner
check(font(banner.character)==NOTO and select(2,font(banner.character))==22,"banner shows a Cyrillic name in Noto SemiBold")
B.hideLive()
B.showLive("Chromie","Griefing")
check(font(banner.character)==GEL,"the banner returns to Gelasio for a Latin name")

print(("RESULT typography-name-font %d passed 0 failed"):format(count))
