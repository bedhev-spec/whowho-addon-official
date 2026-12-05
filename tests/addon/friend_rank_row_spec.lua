-- Friendship rank in the Friends list and detail: badge per rank, hover text, width fit, progress. Simulated widgets only.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; if not value then print("FAIL "..label); os.exit(1) end end
local function left(widget) local _,x=widget:GetPoint(); return x end
local function badge(n) return string.format("Interface\\PvPRankBadges\\PvPRank%02d",n) end

local function start(viewport,french)
    local p,s,e=H.fresh(root,nil,viewport,{region=3,time=100})
    if french then e.GetLocale=function() return "frFR" end end
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    return p,s,e,p.Shell,p.manual
end
-- Group points: one day point per distinct day, so points == days.
local function give(p,guid,name,points)
    for i=1,points do assert(p.GroupStore.active.noteMember(3,{guid=guid,name=name},100,string.format("%04d-01-01",2000+i))~=nil) end
end
-- A Friend whose GUID sits in lastKnown (a Target observation), or in the record itself when direct.
local function friend(A,name,guid)
    local saved=assert(A.save(nil,"friend",name,"",nil))
    assert(A.store.observe(saved.id,3,name,guid,"Target",100,"MAGE",60))
    A.refresh()
    return saved
end
local function rowOf(S,name)
    for _,row in ipairs(S.rows) do if row.record and row.record.fullName==name then return row end end
end

local NAMES={"Ari North","Bea North","Cia North","Dax North","Eli North"}
local POINTS={0,5,15,40,100}
for _,french in ipairs({false,true}) do
    local tag=french and "FR " or "EN "
    local p,s,e,S,A=start({1280,800},french)
    local ids={}
    for i,name in ipairs(NAMES) do
        ids[i]=friend(A,name,"Player-3-0000000"..i).id
        give(p,"Player-3-0000000"..i,name,POINTS[i])
    end
    friend(A,"Fay North","Player-3-00000006"); give(p,"Player-3-00000006","Fay North",70)
    S.Refresh()
    -- Icon per rank: none at rank 1, the client badge with the rank's number from 2 to 5.
    for i,name in ipairs(NAMES) do
        local row=rowOf(S,name)
        check(row~=nil,tag..name.." is listed")
        if i==1 then
            check(not row.rankIcon:IsShown() and not row.rankHover:IsShown(),tag.."rank 1 shows no icon")
        else
            check(row.rankIcon:IsShown() and row.rankIcon.texture==badge(i),tag.."rank "..i.." shows "..badge(i))
            check(row.rankIcon:GetWidth()==16 and row.rankIcon:GetHeight()==16,tag.."the icon is 16 px")
        end
    end
    -- Hover text: mid rank "name · points / next"; the top rank shows the points alone.
    local mid=rowOf(S,"Dax North")
    s:fire(mid.rankHover,"OnEnter")
    check(e.GameTooltip:IsShown() and e.GameTooltip:GetText()==p.L("Friendship: %s · %d / %d",p.L("Comrade"),40,100),tag.."mid rank tooltip: "..e.GameTooltip:GetText())
    check(e.GameTooltip:GetText()==(french and "Amitié : Camarade · 40 / 100" or "Friendship: Comrade · 40 / 100"),tag.."mid rank tooltip text")
    s:fire(mid.rankHover,"OnLeave")
    check(not e.GameTooltip:IsShown(),tag.."leaving hides the tooltip")
    local top=rowOf(S,"Eli North")
    s:fire(top.rankHover,"OnEnter")
    check(e.GameTooltip:GetText()==(french and "Amitié : Allié juré · 100" or "Friendship: Sworn Ally · 100"),tag.."top rank tooltip: "..e.GameTooltip:GetText())
    s:fire(top.rankHover,"OnLeave")
    -- The icon is part of the row: a click on it selects the row.
    s:fire(mid.rankHover,"OnMouseDown","LeftButton"); mid.rankHover:Click()
    check(S.selectedId==ids[4],tag.."a click on the icon selects the row")

    -- Name fit: the icon and its gap leave the name column; a short name hugs the icon.
    local plain=rowOf(S,"Ari North")
    check(plain.name:GetWidth()==plain.subWidth,tag.."no icon keeps the full name column")
    check(mid.name:GetWidth()==math.ceil(mid.name:GetUnboundedStringWidth()) and mid.name:GetWidth()+4+16<=mid.subWidth,tag.."a short name shrinks to its text")
    check(mid.rankIcon.points[1][2]==mid.name and mid.rankIcon.points[1][3]=="RIGHT" and mid.rankIcon.points[1][1]=="LEFT" and mid.rankIcon.points[1][4]==4,
        tag.."the icon follows the name")
    local longName=mid.record.fullName
    mid.name:SetText(string.rep("W",60)); p.RosterRows.FitName(mid,mid.subWidth,true)
    check(mid.name:GetWidth()==mid.subWidth-4-16,tag.."a long name gives up the icon width")
    mid.name:SetText(longName); p.RosterRows.FitName(mid,mid.subWidth,true)
    -- Unknown class: order is name, rank icon, "(?)" marker, and all three fit the column.
    mid.record.class=nil
    p.RosterRows.FitName(mid,mid.subWidth,true)
    check(mid.classMarker:IsShown() and mid.classMarker.points[1][2]==mid.rankIcon,tag.."the marker follows the icon")
    check(mid.name:GetWidth()+4+16+6+mid.classMarker:GetWidth()<=mid.subWidth,tag.."name, icon and marker fit")
    mid.name:SetText(string.rep("W",60)); p.RosterRows.FitName(mid,mid.subWidth,true)
    check(mid.name:GetWidth()+4+16+6+mid.classMarker:GetWidth()==mid.subWidth,tag.."a long name leaves room for both")
    mid.name:SetText(longName)

    -- Detail: icon left of the name, rank name, bar and "points / next".
    local d=S.detail
    S.Select(mid.record)
    check(d.rankIcon:IsShown() and d.rankIcon.texture==badge(4) and left(d.rankIcon)==25,tag.."the detail icon sits at the left edge")
    check(left(d.nameView)==25+20+6,tag.."the name starts after the icon")
    check(d.name:GetWidth()==S.details:GetWidth()-50-32-26,tag.."the icon width leaves the name")
    check(d.rankLabel:IsShown() and d.rankLabel:GetText()==p.L("Friendship") and d.rankName:GetText()==p.L("Comrade"),tag.."the block names the rank")
    check(d.rankProgress:GetText()=="40 / 100" and d.rankProgress:IsShown() and d.rankTrack:IsShown() and not d.rankFill:IsShown(),tag.."progress text, empty bar at the threshold")
    S.Select(rowOf(S,"Fay North").record)
    check(d.rankProgress:GetText()=="70 / 100" and d.rankFill:IsShown() and d.rankFill:GetWidth()==math.floor(d.rankTrack:GetWidth()*(70-40)/(100-40)),tag.."the bar fills the share of the step")
    check(d.rankFill:GetHeight()==d.rankTrack:GetHeight() and left(d.rankFill)==left(d.rankTrack),tag.."fill sits on the track")
    -- The top rank: full bar and the points alone.
    S.Select(top.record)
    check(d.rankIcon.texture==badge(5) and d.rankName:GetText()==p.L("Sworn Ally") and d.rankProgress:GetText()=="100"
        and d.rankFill:GetWidth()==d.rankTrack:GetWidth(),tag.."rank 5: full bar, points only")
    -- Rank 1: block without an icon.
    S.Select(plain.record)
    check(not d.rankIcon:IsShown() and left(d.nameView)==25 and d.name:GetWidth()==S.details:GetWidth()-50-32,tag.."rank 1: no icon, the name keeps its place")
    check(d.rankName:GetText()==p.L("Acquaintance") and d.rankProgress:GetText()=="0 / 5" and not d.rankFill:IsShown(),tag.."rank 1 reads 0 / 5 with an empty bar")
    -- The block stays inside the pane, above the note.
    local function y(widget) local _,_,py=widget:GetPoint(); return -py end
    check(d.rankProgress:GetStringHeight()>0 and y(d.rankProgress)+d.rankProgress:GetStringHeight()<=y(d.noteLabel) and y(d.rankName)>y(d.attempt),tag.."the block sits between the rows and the note")
    check(left(d.rankTrack)+d.rankTrack:GetWidth()<=left(d.rankProgress) and d.rankTrack:GetWidth()>1,tag.."the bar ends before the progress text")

    -- Not a Friend: Blacklist records show no icon, no block.
    local zed=friend(A,"Zed North","Player-3-00000009")
    give(p,"Player-3-00000009","Zed North",15)
    local moved
    for _,item in ipairs(A.records) do if item.id==zed.id then moved=item end end
    assert(A.save(moved,"blacklist",moved.fullName,"",nil,{"other"},true))
    A.refresh()
    for _,item in ipairs(A.records) do if item.id==zed.id then check(p.FriendRankUi.info(item,true).rank==3,tag.."the Blacklist record does hold rank 3 points") end end
    S.SetSection("blacklist")
    check(#S.rows>0,tag.."the Blacklist lists the record")
    for _,row in ipairs(S.rows) do check(not row.rankIcon:IsShown() and not row.rankHover:IsShown() and row.rankTip==nil,tag.."Blacklist rows show no rank icon") end
    S.Select(S.rows[1].record)
    check(not d.rankIcon:IsShown() and not d.rankLabel:IsShown() and not d.rankProgress:IsShown() and not d.rankFill:IsShown(),tag.."Blacklist detail shows no rank block")
    S.SetSection("friend")
end

-- The rank tooltip hides when the row is cleared and when the row's tip changes.
do
    local p,s,e,S,A=start({1280,800})
    friend(A,"Dax North","Player-3-00000004"); give(p,"Player-3-00000004","Dax North",40)
    S.Refresh()
    local row=rowOf(S,"Dax North")
    s:fire(row.rankHover,"OnEnter")
    check(e.GameTooltip:IsShown(),"hover shows the rank tooltip")
    p.RosterRows.ClearHover(row)
    check(not e.GameTooltip:IsShown(),"ClearHover hides the rank tooltip")
    s:fire(row.rankHover,"OnEnter")
    local before=row.rankTip
    give(p,"Player-3-00000004","Dax North",41)
    -- The same record object, so only the tip changes (a new record clears the hover on its own).
    p.RosterRows.Bind(row,row.record,"friend",nil,true,nil,false)
    check(row.rankTip~=before and not e.GameTooltip:IsShown(),"a changed tip hides the shown tooltip")
    s:fire(row.rankHover,"OnEnter")
    p.RosterRows.Bind(row,row.record,"friend",nil,true,nil,false)
    check(e.GameTooltip:IsShown(),"the same tip keeps the shown tooltip")
end

-- GUID from the record itself, from lastKnown, or none.
do
    local p,_,_,S,A=start({1280,800})
    local V=p.FriendRankUi
    friend(A,"Ari North","Player-3-00000001")
    give(p,"Player-3-00000001","Ari North",6)
    assert(A.save(nil,"friend","Bea North","",nil))
    A.refresh()
    local byName={}
    for _,item in ipairs(A.records) do byName[item.fullName]=item end
    check(V.info(byName["Ari North"]).rank==2 and V.info(byName["Ari North"]).points==6,"GUID read from lastKnown")
    local direct={membership="friend",guid="Player-3-00000001"}
    check(V.info(direct).rank==2,"GUID read from the record")
    check(V.info(byName["Bea North"]).rank==1 and V.info(byName["Bea North"]).points==0,"no GUID is rank 1")
    check(V.info({membership="friend",guid="Player-3-00000099"}).points==0,"no row is rank 1")
    check(V.info({membership="blacklist",guid="Player-3-00000001"})==nil and V.info(nil)==nil,"only Friends have a rank")
    -- Days and runs both count; bad counters read as 0.
    p.GroupStore.active.noteInstance(3,"Player-3-00000001",{id=34,name="The Stockade"},100,"2006-01-01")
    check(V.info(direct).points==7,"a run adds a point")
    p.GroupStore.active=nil
    check(V.info(direct)==nil,"no group store, no rank")
end

-- Layout at the 480 px minimum and in French: the icon never pushes the name past its column.
for _,french in ipairs({false,true}) do
    local tag=(french and "FR " or "EN ").."480 "
    local p,_,_,S,A=start({480,800},french)
    friend(A,"Elowen Fairwind","Player-3-00000005"); give(p,"Player-3-00000005","Elowen Fairwind",100)
    friend(A,"Ari North","Player-3-00000001")
    S.Refresh()
    local row=rowOf(S,"Elowen Fairwind")
    check(row.rankIcon:IsShown() and row.subWidth>0,tag.."the icon shows in the compact list")
    check(row.name:GetWidth()+4+16<=row.subWidth,tag.."name and icon fit the column")
    row.record.class=nil
    p.RosterRows.FitName(row,row.subWidth,true)
    check(row.name:GetWidth()+4+16+6+row.classMarker:GetWidth()<=row.subWidth,tag.."name, icon and marker fit the column")
    S.Select(row.record)
    local d=S.detail
    check(d.name:GetWidth()>0 and d.rankProgress:GetText()=="100" and d.rankName:GetUnboundedStringWidth()+d.rankLabel:GetUnboundedStringWidth()<S.details:GetWidth()-50,tag.."the detail block fits")
end

print(string.format("RESULT friend-rank-row %d passed",count))
