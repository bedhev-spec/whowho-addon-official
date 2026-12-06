-- Simulated widgets only: Encounters list tabs, search, columns, stacked layout and icon pager.
local root=arg[1] or "."
local S=dofile(root.."/tests/addon/encounter_support.lua")(root)
local T,world=S.T,S.world
local check=T.check
local day=86400
-- The Blacklist / Group switch row pushes the search, tabs and list down by this much.
local switchRow=32
local CR=string.char(10)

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
    c.s:fire(earlier,"OnEnter")
    check(earlier.label.textColor[1]==c.p.colors.text[1] and earlier.label.textColor[3]==c.p.colors.text[3],"a hovered tab label is the text colour")
    c.s:fire(earlier,"OnMouseDown","LeftButton")
    local hoverInk,pressedInk=c.p.colors.copperHover,earlier.label.textColor
    check(pressedInk[1]==hoverInk[1] and pressedInk[2]==hoverInk[2] and pressedInk[3]==hoverInk[3],"a pressed tab label is copperHover")
    c.s:fire(earlier,"OnMouseUp","LeftButton"); c.s:fire(earlier,"OnLeave")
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

-- The search field is the Friends one: same helper, geometry, magnifier and placeholder; header rhythm and empty text match Friends.
for _,french in ipairs({false,true}) do
    local c=world({},{})
    if french then
        c.e.GetLocale=function() return "frFR" end
        c.p.InitLanguage()
    end
    c.e.UIParent:SetSize(1280,800)
    c.open()
    c.p.Shell.Layout()
    local F=c.p.Shell
    local search=assert(c.find(function(f) return f.kind=="EditBox" end))
    local tag=french and "FR" or "EN"
    check(search.icon and F.searchBox.icon and search.hint and F.searchBox.hint,tag.." both searches come from the shared helper")
    check(search:GetHeight()==F.searchBox:GetHeight() and search:GetHeight()==36,tag.." search height equals Friends (36)")
    check(select(2,search:GetPoint())==select(2,F.searchBox:GetPoint()) and select(3,search:GetPoint())==select(3,F.searchBox:GetPoint())-switchRow,
        tag.." search x equals the Friends search, y one switch row lower")
    local pane=c.pane
    local rowsWidth=pane:GetWidth()-48-F.DetailWidth()
    check(search:GetWidth()==rowsWidth and F.searchBox:GetWidth()==F.list:GetWidth()-48 and rowsWidth==F.searchBox:GetWidth(),tag.." each search spans its list width inside the 24 px insets")
    check(search.icon:GetWidth()==20 and search.icon:GetHeight()==20 and search.icon:GetPoint()=="LEFT"
        and select(2,search.icon:GetPoint())==10 and select(2,F.searchIcon:GetPoint())==10,tag.." the magnifier is 20 px, 10 px in")
    local a,b=search.SetTextInsetsArgs,F.searchBox.SetTextInsetsArgs
    check(a[1]==36 and a[1]==b[1] and a[3]==b[3] and a[4]==b[4],tag.." text insets leave room for the magnifier like Friends")
    local text="Search encounters"
    check(french==(search.hint:GetText()=="Chercher une rencontre") and search.hint:GetText()==(french and "Chercher une rencontre" or text) and search.hint:IsShown()
        and select(2,search.hint:GetPoint())==select(2,F.searchLabel:GetPoint()) and select(3,search.hint:GetPoint())==select(3,F.searchLabel:GetPoint()),
        tag.." the placeholder reads "..search.hint:GetText().." at the Friends offset")
    c.s:fire(search,"OnEditFocusGained")
    check(not search.hint:IsShown(),tag.." the placeholder hides on focus")
    c.s:fire(search,"OnEditFocusLost")
    check(search.hint:IsShown(),tag.." the placeholder returns when empty and unfocused")
    local empty=assert(c.find(function(f) return f.kind=="FontString" and f:GetText()==c.p.L("No encounters in the last hour.") end))
    local friendEmpty=F.emptyLabel
    -- Friends puts it 25 px under its list top (178); Encounters rows start at 178 too, one switch row lower.
    check(select(2,empty:GetPoint())==select(2,friendEmpty:GetPoint()) and select(3,empty:GetPoint())==-(178+switchRow+25),
        tag.." the empty text sits 40 px in and 25 px under the list top, as in Friends")
    check(empty.fontStyle and friendEmpty.fontStyle and empty.fontStyle[2]==friendEmpty.fontStyle[2],tag.." the empty text has the Friends body size")
    check(empty:GetWidth()==rowsWidth-32,tag.." the empty text wraps 40 px in from the list edges")
end

-- Typing and focus drive the placeholder; Encounters also filters, Escape clears it.
for _,french in ipairs({false,true}) do
    local c=world({"Aria Stone","Bram Stone"},{30,100})
    if french then
        c.e.GetLocale=function() return "frFR" end
        c.p.InitLanguage()
    end
    c.e.UIParent:SetSize(1280,800)
    c.open()
    c.p.Shell.Layout()
    local F=c.p.Shell
    local tag=french and "FR" or "EN"
    local function shown(name)
        return c.find(function(f) return f.kind=="FontString" and f:GetText()==name and f:IsVisible() end)~=nil
    end
    local search=assert(c.find(function(f) return f.kind=="EditBox" end))
    check(shown("Aria Stone") and shown("Bram Stone"),tag.." both encounters list before filtering")
    search:SetFocus()
    check(not search.hint:IsShown(),tag.." Encounters: focus hides the placeholder")
    search:SetText("bram")
    check(not search.hint:IsShown() and shown("Bram Stone") and not shown("Aria Stone"),tag.." Encounters: typing hides the placeholder and filters")
    search:SetText("")
    check(search:HasFocus() and not search.hint:IsShown() and shown("Aria Stone"),tag.." Encounters: clearing text while focused keeps the placeholder hidden")
    search:ClearFocus()
    check(search.hint:IsShown(),tag.." Encounters: losing focus with empty text shows the placeholder")
    search:ClearFocus(); search:SetText("x")
    check(not search.hint:IsShown(),tag.." Encounters: typing while unfocused hides the placeholder")
    search:SetFocus()
    c.s:fire(search,"OnEscapePressed")
    check(search:GetText()=="" and not search:HasFocus() and search.hint:IsShown(),tag.." Encounters: Escape clears the text and shows the placeholder")

    local box=F.searchBox
    box:SetFocus()
    check(not box.hint:IsShown(),tag.." Friends: focus hides the placeholder")
    box:SetText("x")
    check(not box.hint:IsShown() and F.lastQuery=="x",tag.." Friends: typing hides the placeholder and applies the query")
    box:SetText("")
    check(box:HasFocus() and not box.hint:IsShown() and F.lastQuery=="",tag.." Friends: clearing text while focused keeps the placeholder hidden")
    box:ClearFocus()
    check(box.hint:IsShown(),tag.." Friends: losing focus with empty text shows the placeholder")
    box:SetText("x"); box:SetFocus(); box:SetText("")
    c.s:fire(box,"OnEscapePressed")
    check(not box:HasFocus() and box.hint:IsShown(),tag.." Friends: Escape unfocuses and shows the placeholder")
    for _,pair in ipairs({{"Encounters",search},{"Friends",box}}) do
        local name,field=pair[1],pair[2]
        field:SetText(""); field.hint:Hide(); field.focused=true
        c.s:fire(field,"OnEditFocusLost")
        check(field.hint:IsShown(),tag.." "..name..": focus-lost shows the placeholder from empty text alone")
        field:SetText("x"); field.hint:Show(); field.focused=true
        c.s:fire(field,"OnEditFocusLost")
        check(not field.hint:IsShown(),tag.." "..name..": focus-lost hides the placeholder when text remains")
        field:SetText("")
    end
    box:SetText("ann"); box:SetFocus()
    c.s:fire(box,"OnEscapePressed")
    check(box:GetText()=="ann" and not box:HasFocus() and not box.hint:IsShown(),tag.." Friends: Escape keeps existing text, unfocuses, hint stays hidden")
    box:SetText("")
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
    check(select(3,header:GetPoint())==-(150+switchRow),"the wide Encounters header sits 4 px under the tab row (tabs at 118 plus the switch row)")
    check(select(3,c.button(L("Previous")):GetPoint())==16,"the wide pager sits 16 px above the bottom")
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
    for _,px in ipairs({830,880,1064}) do
        resize(c,px)
        row=c.rows()[1]
        local nameWidth=row.name:GetWidth()
        check(nameWidth>=87 and nameWidth<=157,"the name column stays within 87 to 157 px at "..px.." px")
        if px==830 then check(nameWidth==105,"the narrowest split list gets a 105 px name column") end
        if px==880 then check(nameWidth==135,"the name column grows 0.6 px per list px between 87 and 157, got "..nameWidth) end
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
    check(select(3,row:GetPoint())==-(148+switchRow),"the first stacked row sits 2 px under the tab row (tabs one switch row lower)")
    resize(c,830)
    check(row.zone:IsShown() and row.faction:IsShown() and row.count:GetText()=="1","830 px is the first wide layout")
end

-- Pager: 24 px icon buttons around "1 of 4", disabled at the ends; the wheel pages as before.
do
    local names={}
    for i=1,7 do names[i]=string.char(64+i).." Person" end
    local c=world(names)
    for i=1,7 do c.record(c.people[i],2*day+i*100) end
    c.open()
    local prev,nextPage,label=c.button("Previous"),c.button("Next"),assert(c.field("1 of 4"))
    check(prev:GetWidth()==24 and prev:GetHeight()==24 and nextPage:GetWidth()==24 and nextPage:GetHeight()==24
        and not prev.label:IsShown() and not nextPage.label:IsShown(),"the pager buttons are 24 px squares without a caption")
    check(prev.icon.texCoord[1]==(2*32+4)/128 and prev.icon.texCoord[3]==(5*32+4)/256,"Previous draws the left chevron")
    check(nextPage.icon.texCoord[1]==(3*32+4)/128 and nextPage.icon.texCoord[3]==(5*32+4)/256,"Next draws the right chevron")
    check(not prev:IsEnabled() and nextPage:IsEnabled(),"Previous is disabled on the first page")
    nextPage:Click()
    check(label:GetText()=="2 of 4" and prev:IsEnabled() and nextPage:IsEnabled(),"the page text follows the buttons")
    nextPage:Click()
    nextPage:Click()
    check(label:GetText()=="4 of 4" and not nextPage:IsEnabled(),"Next is disabled on the last page")
    c.s:routePointer({c.pane},"OnMouseWheel",1)
    check(label:GetText()=="3 of 4","the wheel still pages backwards")
    c.s:routePointer({c.pane},"OnMouseWheel",-1)
    check(label:GetText()=="4 of 4","the wheel still pages forwards")
end

-- A minute roll-over dismisses a tooltip only when it quotes the old age (the Last seen text was clipped).
for _,case in ipairs({{"wide name only",1064,false},{"wide clipped age",1064,true},
    {"stacked name only",380,false},{"stacked clipped age",380,true}}) do
    local c=world({"Élodiemarguerite Pâlemontdurand"},{100},"Durotar")
    c.open()
    resize(c,case[2])
    local row=c.rows()[1]
    if case[3] then row.time.IsTruncated=function() return true end end
    c.e.GameTooltip:Hide()
    c.s:fire(row,"OnEnter")
    check(c.e.GameTooltip:IsShown(),case[1]..": the clipped name shows a tooltip")
    local before=row.time:GetText()
    c.now=c.now+120
    c.pane:Refresh()
    check(row.time:GetText()~=before,case[1]..": the age text rolls over")
    check(c.e.GameTooltip:IsShown()==not case[3],case[1]..(case[3] and ": the stale tooltip is dismissed" or ": the tooltip stays"))
end

-- Only the OLD age text reads as clipped: the stale tooltip still goes, so the check runs before SetText.
do
    local c=world({"Élodiemarguerite Pâlemontdurand"},{70},"Durotar")
    c.open()
    resize(c,1064)
    local row=c.rows()[1]
    row.time.IsTruncated=function(field) return field:GetText()=="1 min ago" end
    c.e.GameTooltip:Hide()
    c.s:fire(row,"OnEnter")
    check(row.time:GetText()=="1 min ago" and c.e.GameTooltip:IsShown(),"the old age is clipped and quoted in the tooltip")
    c.now=c.now+60
    c.pane:Refresh()
    check(row.time:GetText()=="2 min ago" and not c.e.GameTooltip:IsShown(),
        "the tooltip that quoted the old age is dismissed although the new age fits")
end

-- Several clipped fields share one tooltip, one per line; a zone with a pipe is escaped like the cell.
do
    local c=world({"Élodiemarguerite Pâlemontdurand"},{100},"Dun|cffMorogh Wide Zone Name")
    c.open()
    resize(c,1064)
    local row=c.rows()[1]
    row.time.IsTruncated=function() return true end
    row.zone.IsTruncated=function() return true end
    c.e.GameTooltip:Hide()
    c.s:fire(row,"OnEnter")
    check(c.e.GameTooltip:GetText()==row.name:GetText()..CR..row.time:GetText()..CR.."Dun||cffMorogh Wide Zone Name",
        "name, age and zone join with new lines and the zone pipe is doubled")
end

-- A long fallback in the 96 px Last seen cell ellipsizes and shows its full text on hover.
do
    local c=world({"Aria Stone"},{100})
    c.e.GetServerTime=function() return nil end
    c.open()
    resize(c,1064)
    local row=c.rows()[1]
    check(row.time:GetText():match("^%d%d/%d%d/%d%d%d%d") and row.time:GetUnboundedStringWidth()>row.time:GetWidth(),
        "the date fallback does not fit the Last seen cell")
    c.e.GameTooltip:Hide()
    c.s:fire(row,"OnEnter")
    check(c.e.GameTooltip:IsShown() and c.e.GameTooltip:GetText():find(row.time:GetText(),1,true),"hover shows the full fallback")
end

-- A group type is not a zone.
do
    local c=world({"Aria Stone"})
    local person=c.people[1]
    local id=assert(c.ledger.start({id=person.id,name=person.fullName,guid=person.guid},3,c.now-100))
    c.ledger.observe(id,true,false,0,nil,"Raid")
    c.ledger.stop(id,0)
    c.open()
    resize(c,1064)
    check(c.rows()[1].zone:GetText()=="Unknown","a raid context is shown as an unknown zone")
end

-- Layout constants.
do
    local c=world({"Aria Stone"},{100},"Durotar")
    c.open()
    resize(c,1064)
    local row=c.rows()[1]
    check(row:GetHeight()==50 and row:GetWidth()==1064-48-300,"wide rows are 50 px high")
    check(x(row.faction)+row.faction:GetWidth()==row:GetWidth()-12,"the last wide column ends 12 px inside the row")
    check(row.time:GetWidth()==96 and row.count:GetWidth()==44 and row.faction:GetWidth()==72,
        "Last seen is 96 px, Count 44 px and Faction 72 px")
    check(select(3,row:GetPoint())==-(178+switchRow),"wide rows start 32 px under the tab rule, as Friends rows do (plus the switch row)")
    local search=assert(c.find(function(f) return f.kind=="EditBox" end))
    check(search:GetWidth()==row:GetWidth(),"the search field spans the list width")
    local function card() return assert(c.find(function(f) return type(f.Display)=="function" end)) end
    local function geometry(tag,wide)
        local _,_,cardY=card():GetPoint()
        local cardBottom=-cardY+card():GetHeight()
        check(select(3,search:GetPoint())==-(80+switchRow) and select(3,c.button("Last hour"):GetPoint())==-(118+switchRow),
            tag.." search top 80 and tabs top 118, each plus the switch row")
        if wide then check(cardY==0 and card():GetHeight()==c.pane:GetHeight(),tag.." the docked detail takes the full pane height")
        else check(cardBottom+16==c.pane:GetHeight() and card():GetHeight()==222,tag.." the stacked card is 222 px high, 16 px above the pane bottom") end
    end
    -- The tab rule and the row rule under the column header share their left and right edges.
    local function rules(tag)
        local r=c.rows()[1]
        local tabRule=assert(c.find(function(f) return f.kind=="Texture" and f:GetHeight()==1 and select(3,f:GetPoint())==-(146+switchRow) end))
        local rowX=select(2,r:GetPoint())
        local left,right=select(2,tabRule:GetPoint()),select(2,tabRule:GetPoint())+tabRule:GetWidth()
        check(left==rowX+select(2,r.rule:GetPoint(1)) and right==rowX+r:GetWidth()+select(2,r.rule:GetPoint(2)),
            tag.." the tab rule and the row rule share left and right edges")
    end
    geometry("wide",true)
    rules("wide")
    resize(c,829)
    row=c.rows()[1]
    geometry("stacked",false)
    rules("stacked")
    check(row:GetHeight()==62 and row.count:GetWidth()==122,"stacked rows are 62 px high with a 122 px count")
    check(select(3,row.time:GetPoint())==-32 and select(3,row.name:GetPoint())==-9,"the stacked detail line sits 32 px down, the name 9")
    -- Hover reads the detail line, not the hidden zone label.
    row.time.IsTruncated=function() return true end
    row.zone.IsTruncated=function() return false end
    c.e.GameTooltip:Hide()
    c.s:fire(row,"OnEnter")
    check(c.e.GameTooltip:IsShown() and c.e.GameTooltip:GetText()==row.time:GetText(),"a clipped stacked line shows itself")
    c.s:fire(row,"OnLeave")
    row.time.IsTruncated=function() return false end
    row.zone.IsTruncated=function() return true end
    c.e.GameTooltip:Hide()
    c.s:fire(row,"OnEnter")
    check(not c.e.GameTooltip:IsShown(),"the hidden zone label never drives a stacked tooltip")
end

-- Pager tooltips: shown on hover, hidden on leave and hide, never while a dialog blocks the pointer.
do
    local names={}
    for i=1,7 do names[i]=string.char(64+i).." Person" end
    local c=world(names)
    for i=1,7 do c.record(c.people[i],2*day+i*100) end
    c.open()
    local next=c.button("Next")
    c.s:fire(next,"OnEnter")
    check(c.e.GameTooltip:IsShown() and c.e.GameTooltip:GetOwner()==next and c.e.GameTooltip:GetText()=="Next","hover names the button")
    c.s:fire(next,"OnLeave")
    check(not c.e.GameTooltip:IsShown(),"leaving hides the pager tooltip")
    c.s:fire(next,"OnEnter")
    c.s:fire(next,"OnHide")
    check(not c.e.GameTooltip:IsShown(),"hiding hides the pager tooltip")
    c.p.Shell.scrim:Show()
    c.s:fire(next,"OnEnter")
    check(not c.e.GameTooltip:IsShown(),"a blocking dialog suppresses the pager tooltip")
    c.p.Shell.scrim:Hide()
end

-- Accented capitals: query and stored name or zone fold alike; accents are kept.
do
    local c=world({"Élise Stone"},{100},"Monastère Écarlate")
    c.open()
    local search=assert(c.find(function(f) return f.kind=="EditBox" end))
    local function listed() return #c.rows() end
    for _,q in ipairs({"monAstèR","Mona","MONASTÈRE","élise","ÉLISE"}) do
        search:SetText(q)
        check(listed()>0,"the query "..q.." finds the encounter")
    end
    search:SetText("monastere")
    check(listed()==0,"an unaccented e does not match è")
end

-- A new search moves to the first tab with hits; a tab with hits stays; clearing keeps the tab.
do
    local c=world({"Aria Stone","Bram Stone"},{100,2*day})
    c.open()
    local search=assert(c.find(function(f) return f.kind=="EditBox" end))
    check(c.button("Last hour").selected,"opens on the Last hour tab")
    search:SetText("bram")
    check(c.button("Earlier").selected and not c.button("Last hour").selected,"a hit in another tab switches to it")
    search:SetText("")
    check(c.button("Earlier").selected,"clearing the search keeps the tab")
    search:SetText("stone")
    check(c.button("Earlier").selected,"a tab with hits stays")
    search:SetText("durotar")
    check(c.button("Earlier").selected,"a zone hit in the current tab stays")
    search:SetText("zzz")
    check(c.button("Earlier").selected,"no hit anywhere keeps the tab")
    search:SetText("aria")
    check(c.button("Last hour").selected,"a hit in another tab switches back")
    c.button("Recent"):Click()
    search:SetText("")
    check(c.button("Recent").selected,"clearing from an empty tab keeps it")
end

print(string.format("RESULT encounter-list %d passed",T.count()))
