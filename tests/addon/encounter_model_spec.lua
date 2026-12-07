-- Simulated widgets only: Encounters tabs, search, dates, paging and labels.
local root=arg[1] or "."
local S=dofile(root.."/tests/addon/encounter_support.lua")(root)
local T,world=S.T,S.world
local check=T.check
local day=86400

local function many(count,age)
    local names={}
    for i=1,count do names[i]=string.char(64+i).." Person" end
    local c=world(names)
    c.ids={}
    for i=1,count do c.ids[i]=c.record(c.people[i],age+i*100) end
    return c
end

-- Page and clamp: retention drops the pages' tail while the viewer is on the last page.
do
    local c=many(7,2*day)
    c.open()
    local pageLabel=assert(c.field("1 of 4"),"seven groups make four pages of two rows")
    check(c.button("Earlier").selected,"old groups open on Earlier")
    c.button("Next"):Click(); c.button("Next"):Click(); c.button("Next"):Click()
    check(pageLabel:GetText()=="4 of 4" and #c.rows()==1,"the last page shows the oldest group")
    c.now=c.now+28*day-500
    c.pane:Refresh()
    check(pageLabel:GetText()=="2 of 2" and #c.rows()==2 and c.rows()[1].entry.row.name=="C Person",
        "retention keeps the viewer on the last page that remains")
end

-- The search lowercases its query; names and places match whatever their case.
do
    local c=world({"First Person","Second Person"})
    c.record(c.people[1],100,"Durotar")
    c.record(c.people[2],200,"Orgrimmar")
    c.open()
    local search=assert(c.find(function(f) return f.kind=="EditBox" end))
    check(#c.rows()==2,"both groups list before searching")
    search:SetText("FIRST")
    check(#c.rows()==1 and c.rows()[1].entry.row.name=="First Person","a name matches whatever its case")
    search:SetText("orgrim")
    check(#c.rows()==1 and c.rows()[1].entry.row.name=="Second Person","a place matches whatever its case")
    search:SetText("")
    check(#c.rows()==2,"an empty search lists every group again")
end

-- Names and places fold Unicode case, not only ASCII: "élise" finds "Élise".
do
    local c=world({"Élise Durand","Mira Stone"})
    c.record(c.people[1],100,"Orgrimmar")
    c.record(c.people[2],200,"Ébène")
    c.open()
    local search=assert(c.find(function(f) return f.kind=="EditBox" end))
    for _,query in ipairs({"élise","ÉLISE","Élise","dur"}) do
        search:SetText(query)
        check(#c.rows()==1 and c.rows()[1].entry.row.name=="Élise Durand","accented name found by "..query)
    end
    search:SetText("ébène")
    check(#c.rows()==1 and c.rows()[1].entry.row.name=="Mira Stone","accented place found by lowercase query")
    search:SetText("elise")
    check(#c.rows()==0,"accents stay distinct")
    search:SetText("")
    check(#c.rows()==2,"clearing the search lists both again")
end

-- An empty tab says what it is, not what the first tab says.
do
    local c=world({"First Person"},{100})
    c.open()
    local empty={Recent="No recent encounters.",Earlier="No earlier encounters."}
    for _,tab in ipairs({"Recent","Earlier"}) do
        c.button(tab):Click()
        check(c.field(empty[tab]) and not c.field("No encounters in the last hour."),tab.." names its own empty text")
    end
    local old=world({"First Person"},{2*day})
    old.open()
    old.button("Last hour"):Click()
    check(old.field("No encounters in the last hour."),"Last hour names its own empty text")
end

-- A time the client cannot format still shows text.
do
    local c=world({"First Person"})
    c.record(c.people[1],100,"Durotar")
    c.e.date=function() return nil end
    c.e.GetServerTime=function() return nil end
    c.open()
    check(c.rows()[1].time:GetText():match("^Time unavailable · Durotar · Unknown$"),
        "an unreadable date shows a fallback in the row")
end

-- A place cannot inject markup into the row.
do
    local c=world({"First Person"})
    c.record(c.people[1],100,"Dun|cffff0000Morogh")
    c.open()
    check(c.rows()[1].time:GetText():match(" · Dun||cffff0000Morogh · "),"a place's pipe is escaped in the row")
end

-- Wide layout shows column headers only above rows.
do
    local c=world({"First Person"},{100})
    c.e.UIParent:SetSize(1280,800)
    c.open()
    c.p.Shell.Layout()
    local header=assert(c.find(function(f) return f.kind=="FontString" and f:GetText()=="Count" end)):GetParent()
    check(header:IsShown() and #c.rows()==1,"the headers show above a row")
    c.button("Recent"):Click()
    check(#c.rows()==0 and not header:IsShown(),"an empty tab shows no headers")
end

-- relativeTime boundaries, English and French.
for _,french in ipairs({false,true}) do
    local c=world({"First Person"})
    if french then c.e.GetLocale=function() return "frFR" end; c.p.InitLanguage() end
    local relative=c.p.EncounterModel.relativeTime
    local now=1000000
    local table_={
        {0,"Just now","À l’instant"},{59,"Just now","À l’instant"},{60,"1 min ago","il y a 1 min"},
        {119,"1 min ago","il y a 1 min"},{3599,"59 min ago","il y a 59 min"},{3600,"1 h ago","il y a 1 h"},
        {7199,"1 h ago","il y a 1 h"},{86399,"23 h ago","il y a 23 h"},{86400,"1 d ago","il y a 1 j"},
        {172799,"1 d ago","il y a 1 j"},{172800,"2 d ago","il y a 2 j"},{-5,"Just now","À l’instant"},
    }
    for _,case in ipairs(table_) do
        local want=case[french and 3 or 2]
        check(relative(now-case[1],now)==want,"relativeTime "..case[1].." s gives "..want)
    end
    check(relative(nil,now)==c.p.L("Time unavailable") and relative("x",now)==c.p.L("Time unavailable"),
        "a missing or non-number time reads as unavailable")
    check(relative(700,nil)==c.p.EncounterModel.dateText(700),"a missing clock falls back to the full date")
end

-- The Zone cell never shows a group type; unknown zones read Unknown and search follows what is shown.
do
    local c=world({"First Person"},{100})
    local M=c.p.EncounterModel
    check(M.zoneName({zone="Dun|cffMorogh"})=="Dun||cffMorogh" and M.zoneName({groupContext="Raid"})=="Unknown"
        and M.zoneName({})=="Unknown","zoneName escapes pipes and never returns a group type")
    check(not M.matches({row={name="Aria Stone",groupContext="Raid"}},"raid")
        and M.matches({row={name="Aria Stone",groupContext="Raid"}},"unknown"),"search matches the shown zone")
end

-- The tab of something that ended at a time: under an hour, under a day, older; no clock, the Ended tab.
do
    local M=world({}).p.EncounterModel
    check(M.tabAt(10000,10000)==1 and M.tabAt(10000,10000-3599)==1,"under an hour is the first tab")
    check(M.tabAt(10000,10000-3600)==2 and M.tabAt(100000,100000-86399)==2,"an hour to a day is the second tab")
    check(M.tabAt(100000,100000-86400)==3 and M.tabAt(200000,0)==3,"a day or more is the third tab")
    check(M.tabAt(nil,5)==3,"without a clock it is the third tab")
end

print(string.format("RESULT encounter-model %d passed",T.count()))
