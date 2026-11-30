-- Simulated widgets only: Encounters list tabs, search, columns, stacked layout and icon pager.
local root=arg[1] or "."
local S=dofile(root.."/tests/addon/encounter_support.lua")(root)
local T,world=S.T,S.world
local check=T.check
local day=86400

local function resize(c,available)
    c.pane:SetSize(available,608)
    c.pane:Arrange(available)
end
local function x(frame) return select(2,frame:GetPoint()) end

-- Tabs: the active one has a fill and a 2 px bronze underline; the others have neither.
do
    local c=world({"Aria Stone","Bram Stone"},{100,2*day})
    c.open()
    local hour,recent,earlier=c.button("Last hour"),c.button("Recent"),c.button("Earlier")
    local copper,fill=c.p.colors.copper,c.p.colors.selected
    check(hour.selected and not earlier.selected,"the newest filled tab is active")
    check(hour.underline:IsShown() and hour.underline:GetHeight()==2 and hour.underline.color[1]==copper[1]
        and hour.underline.color[2]==copper[2] and hour.underline.color[3]==copper[3],
        "the active tab has a 2 px bronze underline")
    check(not earlier.underline:IsShown() and not recent.underline:IsShown(),"inactive tabs have no underline")
    check(hour.background.color[1]==fill[1] and earlier.background.color[4]==0,"only the active tab has a fill")
    recent:Click()
    check(recent.selected and recent.underline:IsShown() and not hour.underline:IsShown() and hour.background.color[4]==0,
        "selecting another tab moves fill and underline")
end

-- Search sits under the title band and above the tabs.
do
    local c=world({"Aria Stone"},{100})
    c.open()
    local search=assert(c.find(function(f) return f.kind=="EditBox" end))
    local tab=c.button("Last hour")
    local point,_,searchY=search:GetPoint()
    local _,_,tabY=tab:GetPoint()
    check(point=="TOPLEFT" and -searchY>=55 and -searchY+search:GetHeight()<=-tabY,
        "search is a row under the title band, above the tabs")
end

-- Column order, relative last seen, zone, right-aligned count; English and French.
for _,french in ipairs({false,true}) do
    local c=world({"Aria Stone","Bram Stone","Cora Stone","Dara Stone"},{30,100,3*3600+10,2*day},"Durotar")
    if french then
        c.e.GetLocale=function() return "frFR" end
        c.p.InitLanguage()
    end
    c.e.UIParent:SetSize(1280,800)
    c.open()
    c.p.Shell.Layout()
    local L=c.p.L
    local header=assert(c.find(function(f) return f.kind=="FontString" and f:GetText()==L("Count") end)):GetParent()
    local order={header.name,header.time,header.zone,header.count,header.faction}
    local captions={"Character","Last seen","Zone","Count","Faction"}
    for i,field in ipairs(order) do
        check(field:GetText()==L(captions[i]),"header column "..i.." reads "..captions[i])
        if i>1 then check(x(field)>x(order[i-1]),"header column "..i.." sits right of column "..(i-1)) end
    end
    check(french==(L("Character")=="Personnage"),"the language switch took effect")
    check(header.count.justifyH=="RIGHT","the Count header is right-aligned")
    local expected={"Just now","1 min ago","3 h ago","2 d ago"}
    if french then expected={"À l’instant","il y a 1 min","il y a 3 h","il y a 2 j"} end
    for i,tab in ipairs({"Last hour","Last hour","Recent","Earlier"}) do
        c.button(L(tab)):Click()
        local row=assert(c.rowFor(i))
        check(row.time:GetText()==expected[i],"Last seen is relative: "..expected[i])
        check(row.zone:GetText()=="Durotar" and row.zone:IsShown(),"the zone has its own column")
        check(row.count.justifyH=="RIGHT" and row.count:GetText()=="1","the count is right-aligned")
        check(x(row.time)==x(header.time) and x(row.zone)==x(header.zone) and x(row.count)==x(header.count)
            and x(row.faction)==x(header.faction),"row cells line up with the headers")
    end
end

-- The name column grows from 87 to 157 px and ellipsizes with the full name in the tooltip.
do
    local c=world({"Élodiemarguerite Pâlemontdurand"},{100})
    c.open()
    local row
    for _,px in ipairs({830,950,1064}) do
        resize(c,px)
        row=c.rows()[1]
        local nameWidth=row.name:GetWidth()
        check(nameWidth>=87 and nameWidth<=157,"the name column stays within 87 to 157 px at "..px.." px")
        if px==830 then check(nameWidth==87,"the narrowest list gets the 87 px name column") end
        if px==1064 then check(nameWidth==157,"the widest list gets the 157 px name column") end
    end
    check(row.name:GetUnboundedStringWidth()>row.name:GetWidth(),"the long name does not fit its column")
    c.e.GameTooltip:Hide()
    c.s:fire(row,"OnEnter")
    check(c.e.GameTooltip:IsShown() and c.e.GameTooltip:GetText():find("Élodiemarguerite Pâlemontdurand",1,true),
        "hover shows the full name when it is clipped")
    c.s:fire(row,"OnLeave")
    local short=world({"Aria Stone"},{100})
    short.open()
    resize(short,1064)
    short.e.GameTooltip:Hide()
    short.s:fire(short.rows()[1],"OnEnter")
    check(not short.e.GameTooltip:IsShown(),"a name that fits needs no tooltip")
end

-- Below 830 px the list stacks: name and count over one detail line; no header, zone or faction column.
do
    local c=world({"Aria Stone"},{100},"Durotar")
    c.open()
    resize(c,829)
    local row=c.rows()[1]
    check(not row.zone:IsShown() and not row.faction:IsShown(),"stacked rows hide the zone and faction columns")
    check(row.time:GetText():match("^1 min ago · Durotar · Unknown$"),"the detail line holds age, zone and faction")
    check(row.count:GetText()=="1 encounter" and row.count.justifyH=="RIGHT","the stacked count is right-aligned text")
    check(x(row.time)==22 and select(3,row.time:GetPoint())<select(3,row.name:GetPoint()),
        "the detail line sits under the name")
    resize(c,830)
    check(row.zone:IsShown() and row.faction:IsShown() and row.count:GetText()=="1","830 px is the first wide layout")
end

-- Pager: 32 px icon buttons around "1 of 3", disabled at the ends; the wheel pages as before.
do
    local names={}
    for i=1,7 do names[i]=string.char(64+i).." Person" end
    local c=world(names)
    for i=1,7 do c.record(c.people[i],2*day+i*100) end
    c.open()
    local prev,nextPage,label=c.button("Previous"),c.button("Next"),assert(c.field("1 of 3"))
    check(prev:GetWidth()==32 and prev:GetHeight()==32 and nextPage:GetWidth()==32 and nextPage:GetHeight()==32
        and not prev.label:IsShown() and not nextPage.label:IsShown(),"the pager buttons are 32 px squares without a caption")
    check(prev.icon.texCoord[1]==(2*32+4)/128 and prev.icon.texCoord[3]==(5*32+4)/256,"Previous draws the left chevron")
    check(nextPage.icon.texCoord[1]==(3*32+4)/128 and nextPage.icon.texCoord[3]==(5*32+4)/256,"Next draws the right chevron")
    check(not prev:IsEnabled() and nextPage:IsEnabled(),"Previous is disabled on the first page")
    nextPage:Click()
    check(label:GetText()=="2 of 3" and prev:IsEnabled() and nextPage:IsEnabled(),"the page text follows the buttons")
    nextPage:Click()
    check(label:GetText()=="3 of 3" and not nextPage:IsEnabled(),"Next is disabled on the last page")
    c.s:routePointer({c.pane},"OnMouseWheel",1)
    check(label:GetText()=="2 of 3","the wheel still pages backwards")
    c.s:routePointer({c.pane},"OnMouseWheel",-1)
    check(label:GetText()=="3 of 3","the wheel still pages forwards")
end

print(string.format("RESULT encounter-list %d passed",T.count()))
