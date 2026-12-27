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
local function french(c,locale)
    c.e.GetLocale=function() return locale or "frFR" end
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
for _,locale in ipairs({"enUS","frFR","deDE"}) do local fr=locale=="frFR"
    local c=world({"First Person"})
    if locale~="enUS" then french(c,locale) end
    local L=c.p.L
    c.record(c.people[1],100+86400,"Orgrimmar","MAGE","Horde")
    c.record(c.people[1],100,"Durotar","MAGE","Horde")
    c.open()
    assert(c.pane:Refresh(c.rows()[1].entry.row.id))
    local two=L("%d encounters",2)
    local meta=detailField(c,function(t) return t==L("Mage").."  ·  "..L("Horde").."  ·  "..two end)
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
    check(detailField(c,function(t) return t=="Mage  ·  Horde  ·  1 encounter" end),"the meta line shows the learned class and faction")
end

-- A class learned after the faction repaints the meta line (the repaint key carries the class).
do
    local c=world({"First Person"},{100})
    c.open()
    assert(c.pane:Refresh(1))
    local person=c.people[1]
    local function observe(class)
        assert(c.A.store.observeBlacklist(person.id,{region=3,name=person.fullName,guid=person.guid,class=class,faction="Horde",
            source="Target",at=c.now}))
        c.A.refresh()
        c.pane:Refresh()
    end
    observe(nil)
    check(detailField(c,function(t) return t=="Horde  ·  1 encounter" end),"the meta line shows the faction alone first")
    observe("MAGE")
    check(detailField(c,function(t) return t=="Mage  ·  Horde  ·  1 encounter" end),"a later class repaints the meta line, faction unchanged")
end

-- Reasons are small chips, once, between the meta line and the history.
for _,locale in ipairs({"enUS","frFR","deDE"}) do local fr=locale=="frFR"
    local c=world({})
    if locale~="enUS" then french(c,locale) end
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
        check(chip:GetHeight()==20 and chip.text.textColor[1]==c.p.colors.body[1] and chip.text.fontStyle[2]==12 and chip.text.fontStyle[1]==c.p.media.."NotoSans-Regular.ttf","chip "..i.." is 20 px with 12 Regular body text")
        local fills=frames(chip,function(f) return f.kind=="Texture" and f.color end)
        local border,inner=fills[1],fills[2]
        local want=c.p.colors.controlBorder
        check(border and inner and border.color[1]==want[1] and border.color[2]==want[2] and border.color[3]==want[3]
            and inner.color[1]==c.p.colors.hover[1],"chip "..i.." has a control border around a hover fill")
        local _,innerLeft=inner:GetPoint()
        check(innerLeft==1,"chip "..i.." border is 1 px")
    end
    check(labels[1]==L("Griefing") and labels[5]==L("Harassment / toxicity"),"chips keep the saved order"..(fr and " in French" or ""))
    local meta=assert(detailField(c,function(t) return t:match("1 encounter$") or t:match("1 rencontre$") or t:match("1 Treffen$") end))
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
for _,locale in ipairs({"enUS","frFR","deDE"}) do local fr=locale=="frFR"
    local c=world({"First Person"})
    if locale~="enUS" then french(c,locale) end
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

-- Client-measured at 22 px: baseline 17 px under the name top, icon art ends 4 px above the button bottom,
-- so the button sits 3 px above the name top (name moves down 3). EN and FR. 08800a6 had it level (3 px low).
for _,locale in ipairs({"enUS","frFR","deDE"}) do local fr=locale=="frFR"
    for _,case in ipairs({{"single","Aria Stone"},{"wrapped","Élodiemarguerite Pâlemontdurandmarguerite"}}) do
        local c=world({case[2]},{100})
        if locale~="enUS" then french(c,locale) end
        c.open()
        assert(c.pane:Refresh(1))
        local copy=assert(c.button(c.p.L("Copy name")))
        local name=assert(detailField(c,function(t) return t==case[2] end))
        local _,size=name:GetFont()
        local _,_,nameTop=name:GetPoint()
        local _,_,copyTop=copy:GetPoint()
        local artBottom=-copyTop+copy:GetHeight()-4
        local baseline=-nameTop+17
        check(size==22 and -copyTop-(-nameTop)==-3 and artBottom==baseline,
            case[1]..(" "..locale)..": icon art bottom "..artBottom.." vs baseline "..baseline)
        check(-copyTop>=0,case[1]..(" "..locale)..": the button stays inside the content")
        local meta=assert(detailField(c,function(t) return t:match("1 encounter$") or t:match("1 rencontre$") or t:match("1 Treffen$") end))
        local _,_,metaTop=meta:GetPoint()
        check(-metaTop>=-nameTop+name:GetHeight() and -metaTop>=-copyTop+copy:GetHeight(),
            case[1]..(" "..locale)..": the name and button stay clear of the meta line")
        if case[1]=="single" then
            check(-metaTop==38,case[1]..(" "..locale)..": the meta line top is 38, got "..-metaTop)
            local _,metaSize=meta:GetFont()
            local want=c.p.colors.body
            local got=meta.textColor or {}
            check(metaSize==14 and got[1]==want[1] and got[2]==want[2] and got[3]==want[3] and got[4]==want[4],
                case[1]..(" "..locale)..": the meta line is body size in the body colour")
            local _,captionSize=assert(c.field(c.p.L("Last 3 Encounters"))):GetFont()
            check(captionSize==12,case[1]..(" "..locale)..": the history caption is the 12 px column role")
            local _,left=copy:GetPoint()
            check(left==math.ceil(name:GetUnboundedStringWidth())+6,case[1]..(" "..locale)..": Copy sits 6 px after the name")
        end
    end
end

-- Copy x for a long wrapped name: at the box's right edge, inside the view.
do
    local c=world({"Élodiemarguerite Pâlemontdurandmarguerite"},{100})
    c.open()
    assert(c.pane:Refresh(1))
    local copy=assert(c.button("Copy name"))
    local width=copy:GetParent():GetWidth()
    local nameWidth=width-24-6
    local _,left=copy:GetPoint()
    check(left==nameWidth+6 and left+24<=width,"a long name puts Copy at the box's right edge, inside the view")
end

-- Chip geometry: padding, gaps, rule and caption spacing, and stale chips after a smaller group.
do
    local c=world({})
    local big=c.s:add("Aria Stone","gx",{"griefing","spam","fraud","camping","harassment"})
    local small=c.s:add("Bram Stone","gy",{"other"})
    local bigId=c.record(big,100)
    local smallId=c.record(small,200)
    c.open()
    assert(c.pane:Refresh(bigId))
    local content=c.field("Last 3 Encounters"):GetParent()
    local chips=frames(content,function(f) return type(f.text)=="table" and f:IsShown() end)
    table.sort(chips,function(a,b)
        local _,ax,ay=a:GetPoint(); local _,bx,by=b:GetPoint()
        if ay~=by then return ay>by end
        return ax<bx
    end)
    local lastY
    for i,chip in ipairs(chips) do
        check(chip:GetWidth()==math.ceil(chip.text:GetUnboundedStringWidth())+16,"chip "..i.." has 8 px of padding each side")
        local _,x,y=chip:GetPoint()
        local _,px,py
        if i>1 then _,px,py=chips[i-1]:GetPoint() end
        if i>1 and py==y then
            check(x==px+chips[i-1]:GetWidth()+6,"chips on one row are 6 px apart")
        elseif i>1 then
            check(py-y==26 and x==0,"a new chip row starts 26 px lower at the left edge")
        end
        lastY=y
    end
    local rule=frames(content,function(f) return f.kind=="Texture" and f:GetHeight()==1 and select(2,f:GetPoint())==0 end)[1]
    local caption=c.field("Last 3 Encounters")
    check(rule and select(3,rule:GetPoint())==lastY-20-12,"the rule sits 12 px under the last chip row")
    check(select(3,caption:GetPoint())==select(3,rule:GetPoint())-14-12,"the history caption sits 26 px under the rule")
    check(#chips==5,"five chips for the big group")
    assert(c.pane:Refresh(smallId))
    chips=frames(c.field("Last 3 Encounters"):GetParent(),function(f) return type(f.text)=="table" and f:IsShown() end)
    check(#chips==1 and chips[1].text:GetText()=="Other","stale chips are hidden after switching to a one-reason group")
end

-- An encounter that ends after midnight shows its end date; the end column is right-aligned at the edge.
do
    local c=world({"First Person"})
    -- Find a clock whose local date changes inside the 20 minutes.
    c.now=40*86400
    while c.e.date("%d",c.now-1200)==c.e.date("%d",c.now) do c.now=c.now+600 end
    local person=c.people[1]
    local id=assert(c.ledger.start({id=person.id,name=person.fullName,guid=person.guid},3,c.now-1200))
    c.ledger.observe(id,true,false,0,"Durotar")
    c.ledger.stop(id,1200)
    c.open()
    assert(c.pane:Refresh(id))
    local content=c.field("Last 3 Encounters"):GetParent()
    local endText=c.e.date("%H:%M",c.now)..NL..c.e.date("%d/%m/%Y",c.now)
    local ended=T.visibleField(content,function(t) return t==endText end)
    check(ended,"an end on another day shows its date under the time")
    local width=content:GetWidth()
    local endWidth=math.min(70,math.floor(width*.25))
    local _,x=ended:GetPoint()
    check(ended.justifyH=="RIGHT" and ended:GetWidth()==endWidth and x==width-12-endWidth,
        "the end column is right-aligned 12 px inside the edge")
end

-- Pinned constants: chip border and fill colors, the caption style and the roster Copy icon size.
do
    local c=world({"First Person"},{100})
    c.open()
    local border,fill=c.p.colors.controlBorder,c.p.colors.hover
    check(border[1]==0x68/255 and border[2]==0x77/255 and border[3]==0x7C/255 and border[4]==1,"the chip border is the 68777C control border")
    check(fill[1]==0x2A/255 and fill[2]==0x34/255 and fill[3]==0x39/255 and fill[4]==1 and c.p.colors.chipBorder==nil,"the chip fill is the 2A3439 hover step; the old chip border token is gone")
    assert(c.pane:Refresh(1))
    local caption=assert(c.field("Last 3 Encounters"))
    check(caption.fontStyle[1]==c.p.media.."NotoSans-SemiBold.ttf" and caption.fontStyle[2]==12 and caption.textColor[1]==c.p.colors.muted[1],"the history caption is 12 SemiBold muted")
    local roster=c.p.Shell.rows[1].copyButton
    check(roster:GetWidth()==34 and roster.icon:GetWidth()==22,"the roster Copy button keeps its 34 px button and 22 px icon")
end

-- All nine Forever class names, English and French; other tokens read nothing.
for _,locale in ipairs({"enUS","frFR","deDE"}) do local fr=locale=="frFR"
    local c=world({"First Person"})
    if locale~="enUS" then french(c,locale) end
    local names=fr and {WARRIOR="Guerrier",PALADIN="Paladin",HUNTER="Chasseur",ROGUE="Voleur",PRIEST="Prêtre",
        SHAMAN="Chaman",MAGE="Mage",WARLOCK="Démoniste",DRUID="Druide"}
        or {WARRIOR="Warrior",PALADIN="Paladin",HUNTER="Hunter",ROGUE="Rogue",PRIEST="Priest",SHAMAN="Shaman",
        MAGE="Mage",WARLOCK="Warlock",DRUID="Druid"}
    if locale=="deDE" then for token,english in pairs(names) do names[token]=c.p.L(english) end end
    for token,want in pairs(names) do
        check(c.p.EncounterModel.className(token)==want,token.." reads "..want)
    end
    check(c.p.EncounterModel.className("DEATHKNIGHT")==nil and c.p.EncounterModel.className(nil)==nil,"unknown classes read nothing")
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

-- The harness ignores height when measuring, so a spy records each reused field's height at measure time.
-- A field pinned to a short record's height must be measured unconstrained for the next, longer record.
do
    local longName=("Long"):rep(10).." "..("Name"):rep(10)
    local longPlace=("Far away place "):rep(8)
    local c=world({"Short Person",longName},{100})
    c.record(c.people[2],100,longPlace)
    c.open()
    local ids={}
    for i,row in ipairs(c.rows()) do ids[row.entry.row.name]=row.entry.row.id end
    assert(c.pane:Refresh(ids["Short Person"]))
    local seen={}
    local function spy(frame)
        for _,child in ipairs(frame.children or {}) do
            if child.kind=="FontString" then
                local measure=child.GetStringHeight
                child.GetStringHeight=function(self)
                    local value=measure(self)
                    seen[self]={height=self:GetHeight(),measured=value}
                    return value
                end
            end
            spy(child)
        end
    end
    local caption=assert(c.field(c.p.L("Last 3 Encounters")))
    spy(caption:GetParent())
    local shortName=assert(detailField(c,function(t) return t=="Short Person" end))
    local shortHeight=shortName:GetHeight()
    assert(c.pane:Refresh(ids[longName]))
    local fields={
        name=detailField(c,function(t) return t==longName end),
        meta=detailField(c,function(t) return t:match("encounter$")~=nil end),
        caption=caption,
        where=detailField(c,function(t) return t==longPlace end),
    }
    for key,field in pairs(fields) do
        local s=seen[field]
        check(s and s.height==0,"the reused "..key.." field is measured with no pinned height")
        check(s and field:GetHeight()==math.max(1,math.ceil(s.measured)),"the "..key.." field is pinned to its new measure")
    end
    check(fields.name==shortName and fields.name:GetHeight()>shortHeight,
        "the wrapped name grows past the short record's height")
    local stamped=detailField(c,function(t) return t:find("\n",1,true)~=nil end)
    local ended=detailField(c,function(t) return t==c.p.L("In progress") or t:match("^%d%d:%d%d")~=nil end)
    check(seen[stamped] and seen[stamped].height==0 and seen[ended] and seen[ended].height==0,
        "the reused time and end fields are measured with no pinned height")
end

print(string.format("RESULT encounter-detail %d passed",T.count()))
