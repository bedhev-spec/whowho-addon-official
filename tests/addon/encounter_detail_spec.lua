-- Simulated widgets only: Encounters detail panel text, layout and repaint.
local root=arg[1] or "."
local S=dofile(root.."/tests/addon/encounter_support.lua")(root)
local T,world=S.T,S.world
local check=T.check
local NL=string.char(10)

local function detailField(c,match)
    local caption=assert(c.field(c.p.L("Last 3 Encounters")))
    return T.visibleField(caption:GetParent(),match)
end
local function frames(parent,match,out)
    out=out or {}
    for _,child in ipairs(parent.children or {}) do
        if match(child) then out[#out+1]=child end
        frames(child,match,out)
    end
    return out
end
local function french(c)
    c.e.GetLocale=function() return "frFR" end
    c.p.InitLanguage()
end

-- A record name shows its pipes escaped, with the meta line clear of it.
do
    local c=world({"Pipe|cffff0000Red Stone"},{100})
    c.open()
    assert(c.pane:Refresh(1))
    local name=detailField(c,function(t) return t=="Pipe||cffff0000Red Stone" end)
    check(name,"the detail name escapes its pipe")
    local meta=assert(detailField(c,function(t) return t:match("encounter$") end))
    local _,_,top=meta:GetPoint()
    check(-top-math.max(name:GetHeight(),24)>=4,"the meta line sits clear of the name")
end

-- Meta line: Class · Faction · N encounters, repainted when the faction is learned; French too.
for _,fr in ipairs({false,true}) do
    local c=world({"First Person"})
    if fr then french(c) end
    local L=c.p.L
    c.record(c.people[1],100+86400,"Orgrimmar","MAGE","Horde")
    c.record(c.people[1],100,"Durotar","MAGE","Horde")
    c.open()
    assert(c.pane:Refresh(c.rows()[1].entry.row.id))
    local two=L("%d encounters",2)
    local meta=detailField(c,function(t) return t==L("Mage").." · "..L("Horde").." · "..two end)
    check(meta,"the meta line reads class, faction and count"..(fr and " in French" or ""))
    check(not detailField(c,function(t) return t:find("Faction",1,true) and t:find("Ended",1,true) end),
        "the old footer is gone")
    local unknown=world({"Second Person"},{100})
    unknown.open()
    assert(unknown.pane:Refresh(1))
    check(detailField(unknown,function(t) return t=="1 encounter" end),"an unknown class and faction are left out")
end
do
    local c=world({"First Person"},{100})
    c.open()
    assert(c.pane:Refresh(1))
    local person=c.people[1]
    assert(c.A.store.observeBlacklist(person.id,{region=3,name=person.fullName,guid=person.guid,class="MAGE",faction="Horde",
        source="Target",at=c.now}))
    c.A.refresh()
    c.pane:Refresh()
    check(detailField(c,function(t) return t=="Mage · Horde · 1 encounter" end),"the meta line shows the learned class and faction")
end

-- Reasons are small chips, once, between the meta line and the history.
for _,fr in ipairs({false,true}) do
    local c=world({})
    if fr then french(c) end
    local L=c.p.L
    local person=c.s:add("Aria Stone","gx",{"griefing","spam","fraud","camping","harassment"})
    c.record(person,100)
    c.open()
    assert(c.pane:Refresh(1))
    local chips=frames(c.field(c.p.L("Last 3 Encounters")):GetParent(),function(f) return type(f.text)=="table" and f:IsShown() end)
    check(#chips==5,"one chip per reason, got "..#chips)
    local labels={}
    for i,chip in ipairs(chips) do
        labels[i]=chip.text:GetText()
        check(chip:GetHeight()==18 and chip.text.textColor[1]==c.p.colors.muted[1],"chip "..i.." is 18 px with muted text")
        local fills=frames(chip,function(f) return f.kind=="Texture" and f.color end)
        local border,inner=fills[1],fills[2]
        local want=c.p.colors.chipBorder
        check(border and inner and border.color[1]==want[1] and border.color[2]==want[2] and border.color[3]==want[3]
            and inner.color[1]==c.p.colors.raised[1],"chip "..i.." has a 4A5559 border around the pane fill")
        local _,innerLeft=inner:GetPoint()
        check(innerLeft==1,"chip "..i.." border is 1 px")
    end
    check(labels[1]==L("Griefing") and labels[5]==L("Harassment / toxicity"),"chips keep the saved order"..(fr and " in French" or ""))
    local meta=assert(detailField(c,function(t) return t:match("1 encounter$") or t:match("1 rencontre$") end))
    local caption=assert(c.field(c.p.L("Last 3 Encounters")))
    local _,_,metaY=meta:GetPoint()
    local _,_,captionY=caption:GetPoint()
    local rows={}
    for _,chip in ipairs(chips) do
        local _,x,y=chip:GetPoint()
        rows[y]=true
        check(y<metaY and y>captionY and x+chip:GetWidth()<=c.pane:GetWidth(),"a chip sits between the meta line and the history")
    end
    local n=0
    for _ in pairs(rows) do n=n+1 end
    check(n>=2,"chips wrap to a second row in a narrow detail")
    local count=0
    for _,label in ipairs(labels) do
        count=count+#frames(c.field(c.p.L("Last 3 Encounters")):GetParent(),function(f) return f.kind=="FontString" and f:IsVisible() and f:GetText()==label end)
    end
    check(count==5,"each reason appears once")
end
do
    local c=world({"Aria Stone"},{100})
    c.open()
    assert(c.pane:Refresh(1))
    check(#frames(c.field(c.p.L("Last 3 Encounters")):GetParent(),function(f) return type(f.text)=="table" and f:IsShown() end)==1,"a single reason is a single chip")
end

-- Last 3 encounters: exact time, zone and end only; the zone follows the list's rule; French too.
for _,fr in ipairs({false,true}) do
    local c=world({"First Person"})
    if fr then french(c) end
    local L=c.p.L
    local person=c.people[1]
    local ids={}
    for i,age in ipairs({9000,6000,3000,1000}) do
        ids[i]=assert(c.ledger.start({id=person.id,name=person.fullName,guid=person.guid},3,c.now-age))
        local raid=i==3
        c.ledger.observe(ids[i],true,false,0,not raid and ("Zone "..i) or nil,raid and "Raid" or nil)
        if i<4 then c.ledger.stop(ids[i],0) end
    end
    c.open()
    assert(c.pane:Refresh(ids[4]))
    local caption=assert(c.field(c.p.L("Last 3 Encounters")))
    local parent=caption:GetParent()
    local function shown(text) return T.visibleField(parent,function(t) return t==text end) end
    check(shown("Zone 4") and shown("Zone 2") and not shown("Zone 1"),"only the last three encounters are listed")
    check(shown(L("Unknown")) and not shown("Raid"),"a group type is shown as an unknown zone")
    check(shown(L("In progress")),"the running encounter has no end yet")
    local at=c.now-3000
    check(shown(c.e.date("%H:%M",at)..NL..c.e.date("%d/%m/%Y",at)),"the time is exact: hour over date")
    check(not shown("1 min ago") and not T.visibleField(parent,function(t) return t:find(" ago",1,true) end),
        "the detail shows no relative age")
    check(fr==(L("In progress")=="En cours"),"the language switch took effect")
end

-- The Copy button: hover fill and icon share the button's rect, centered, inside the scroll area.
-- The old 34 px button sat 4 px above a 22 px name line and was clipped by the scroll frame's top edge.
for _,case in ipairs({{"short","Aria Stone"},{"long","Élodiemarguerite Pâlemontdurandmarguerite"}}) do
    local c=world({case[2]},{100})
    c.open()
    assert(c.pane:Refresh(1))
    local copy=assert(c.button("Copy name"))
    check(copy:GetWidth()==24 and copy:GetHeight()==24 and copy.icon:GetWidth()==20 and copy.icon:GetHeight()==20,
        case[1]..": a 24 px button with a 20 px icon")
    check(copy.background.allPoints==copy,case[1]..": the hover fill covers exactly the button")
    local point,rel,relPoint,x,y=copy.icon:GetPoint()
    check(point=="CENTER" and rel==copy and relPoint=="CENTER" and x==0 and y==0,case[1]..": the icon is centered in the button")
    local _,left,top=copy:GetPoint()
    check(top<=0 and top>=-4 and left>=0,case[1]..": the button starts inside the content, never above its top edge")
    c.s:fire(copy,"OnEnter")
    check(copy.background.color[4]>0,case[1]..": hovering paints the fill")
    c.s:fire(copy,"OnLeave")
end

-- View Blacklist entry: a flat button, enabled with a saved entry.
do
    local c=world({"Aria Stone"},{100})
    c.open()
    assert(c.pane:Refresh(1))
    local view=assert(c.button("View Blacklist entry"))
    check(view.rounded=="quiet" and view:IsEnabled() and view:GetHeight()==32,"View Blacklist entry is a flat 32 px button, enabled")
end

-- Labels that are never laid out as paragraphs stay on one line.
do
    local c=world({"First Person"},{100})
    c.open()
    for _,text in ipairs({"Encounters","Search encounters","Last seen","Count"}) do
        local field=assert(c.find(function(f) return f.kind=="FontString" and f:GetText()==text end),text)
        check(field.SetWordWrapArgs[1]==false,text.." does not wrap")
    end
end

print(string.format("RESULT encounter-detail %d passed",T.count()))
