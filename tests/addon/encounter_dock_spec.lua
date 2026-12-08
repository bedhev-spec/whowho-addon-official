-- Simulated widgets only: the Encounters detail docks like the Friends detail pane; the stacked card is unchanged.
local root=arg[1] or "."
local S=dofile(root.."/tests/addon/encounter_support.lua")(root)
local T,world=S.T,S.world
local check=T.check

local function panel(c) return assert(c.find(function(f) return type(f.Display)=="function" end)) end
-- The 1 px line on a frame's left edge.
local function leftEdge(frame)
    for _,region in ipairs(frame.children or {}) do
        if region.kind=="Texture" and region:GetWidth()==1 and region:GetPoint(1)=="TOPLEFT" and region:GetPoint(2)=="BOTTOMLEFT" then
            return region
        end
    end
end
local function sameColor(a,b)
    for i=1,4 do if a[i]~=b[i] then return false end end
    return true
end
local function open(viewport)
    local c=world({"Aria Stone"},{100})
    c.e.UIParent:SetSize(viewport,800)
    c.open()
    c.p.Shell.Layout()
    return c,c.p.Shell
end

-- Wide and intermediate: same box as the Friends detail pane, with its fill and left separator.
for _,case in ipairs({{"wide",1280,378},{"intermediate",1100,300}}) do
    local tag,viewport,want=case[1],case[2],case[3]
    local c,F=open(viewport)
    assert(c.pane:Refresh(1))
    local card,friends=panel(c),F.details
    check(F.layoutMode==tag and card:IsVisible(),tag.." the selected encounter shows its detail")
    local _,x,y=card:GetPoint()
    local _,paneX,paneY=c.pane:GetPoint()
    local _,friendsX,friendsY=friends:GetPoint()
    check(card:GetWidth()==want and card:GetWidth()==friends:GetWidth(),tag.." the detail is as wide as the Friends pane")
    check(paneX+x==friendsX and paneY+y==friendsY,tag.." the detail starts where the Friends pane starts")
    check(y==0 and card:GetHeight()==c.pane:GetHeight() and card:GetHeight()==friends:GetHeight(),tag.." the detail takes the full pane height")
    check(x+card:GetWidth()==c.pane:GetWidth(),tag.." the detail is flush with the right edge")
    local edge,friendsEdge=leftEdge(card),leftEdge(friends)
    check(edge and friendsEdge and edge:IsShown() and sameColor(edge.color,friendsEdge.color),tag.." the detail has the Friends left separator")
    check(sameColor(card.children[1].color,F.blacklistDetailsBackground.color),tag.." the detail has the Friends pane fill")
    local row=c.rows()[1]
    check(select(2,row:GetPoint())+row:GetWidth()==x-24,tag.." rows end 24 px before the detail")
    local view=assert(c.button("View Blacklist entry"))
    local point,anchor,anchorPoint,right,bottom=view:GetPoint()
    check(view:IsVisible() and point=="BOTTOMRIGHT" and anchor==card and anchorPoint=="BOTTOMRIGHT" and right==-25 and bottom==24,
        tag.." the entry button sits at the bottom, inside the 25 px margin")
    local scroll=assert(S.find(card,function(f) return f.kind=="ScrollFrame" end))
    check(select(2,scroll:GetPoint())==25 and select(3,scroll:GetPoint())==-20 and scroll:GetWidth()==want-50,tag.." the content keeps the Friends 25 px side and 20 px top margins")
    check(-select(3,scroll:GetPoint())+scroll:GetHeight()<=card:GetHeight()-24-view:GetHeight(),tag.." the content ends above the entry button")
end

-- Two shells with the same content width but different detail widths re-arrange the pane.
do
    local c,F=open(1280)
    c.p.db.scale=1
    c.e.UIParent:SetSize(1228,800)
    F.Layout()
    check(F.layoutMode=="wide" and panel(c):GetWidth()==378,"a 1204 px wide shell docks 378 px")
    local available=c.pane:GetWidth()
    c.e.UIParent:SetSize(1124,800)
    F.Layout()
    check(F.layoutMode=="intermediate" and c.pane:GetWidth()==available and panel(c):GetWidth()==300,
        "the same content width in the intermediate shell docks 300 px")
end

-- Compact shells: the detail stacks under the list as a card, without the separator.
for _,viewport in ipairs({724,484}) do
    local tag=viewport.." px"
    local c,F=open(viewport)
    local card=panel(c)
    check(F.layoutMode=="compact" and not card:IsVisible(),tag.." no detail without a selection")
    assert(c.pane:Refresh(1))
    local _,x,y=card:GetPoint()
    check(card:IsVisible() and x==24 and card:GetWidth()==c.pane:GetWidth()-48,tag.." the card spans the list inside the 24 px insets")
    check(card:GetHeight()==222 and -y+222+16==c.pane:GetHeight(),tag.." the card is 222 px high, 16 px above the pane bottom")
    check(not leftEdge(card):IsShown(),tag.." the card has no separator")
    local scroll=assert(S.find(card,function(f) return f.kind=="ScrollFrame" end))
    check(select(2,scroll:GetPoint())==18 and select(3,scroll:GetPoint())==-18 and scroll:GetWidth()==card:GetWidth()-36 and scroll:GetHeight()==222-70,
        tag.." the card content keeps its 18 px margins")
    local view=assert(c.button("View Blacklist entry"))
    local _,_,_,right,bottom=view:GetPoint()
    check(right==-10 and bottom==8,tag.." the entry button keeps its card corner")
end

-- A compact shell still wide enough to split docks the intermediate width.
do
    local c,F=open(940)
    c.p.SetScale(0.97) -- the width this case needs; the boot no longer lowers the scale to the viewport
    assert(c.pane:Refresh(1))
    local card=panel(c)
    check(F.layoutMode=="compact" and c.pane:GetWidth()>=830,"a 940 px viewport is compact with a split Encounters pane")
    check(card:GetWidth()==300 and select(3,card:GetPoint())==0 and card:GetHeight()==c.pane:GetHeight() and leftEdge(card):IsShown(),
        "the split detail docks at the intermediate width")
end

-- No selection: the docked pane stays, empty but for the Friends-style prompt; a selection replaces it.
for _,french in ipairs({false,true}) do
    local tag=french and "FR" or "EN"
    local c=world({"Aria Stone"},{100})
    if french then
        c.e.GetLocale=function() return "frFR" end
        c.p.InitLanguage()
    end
    c.e.UIParent:SetSize(1280,800)
    c.open()
    local F=c.p.Shell
    F.Layout()
    local card=panel(c)
    local scroll=assert(S.find(card,function(f) return f.kind=="ScrollFrame" end))
    local text=french and "Sélectionnez une rencontre pour voir les détails" or "Select an encounter to see details"
    local function prompt() return T.visibleField(card,function(t) return t==text end) end
    local hint=prompt()
    check(card:IsVisible() and card:GetHeight()==c.pane:GetHeight() and leftEdge(card):IsShown(),tag.." the empty detail pane shows at full height")
    check(hint and not scroll:IsShown() and not c.button(c.p.L("View Blacklist entry")):IsVisible(),tag.." the empty pane holds only its prompt")
    local friend=F.detail.prompt
    local point,x,y=hint:GetPoint()
    local friendPoint,friendX,friendY=friend:GetPoint()
    check(point==friendPoint and x==friendX and y==friendY and x==25 and hint:GetWidth()==friend:GetWidth(),
        tag.." the prompt sits where the Friends prompt sits")
    check(hint.fontStyle[2]==friend.fontStyle[2] and sameColor(hint.textColor,c.p.colors.muted) and hint.SetWordWrapArgs[1]==true,
        tag.." the prompt is muted body text that wraps")
    assert(c.pane:Refresh(1))
    check(card:IsVisible() and not prompt() and scroll:IsVisible() and c.field("Aria Stone") and c.button(c.p.L("View Blacklist entry")):IsVisible(),
        tag.." a selection fills the pane")
    c.button(c.p.L("Earlier")):Click()
    local none=c.p.L("No earlier encounters.")
    check(card:IsVisible() and not prompt() and T.visibleField(card,function(t) return t==none end) and not scroll:IsShown()
        and not c.button(c.p.L("View Blacklist entry")):IsVisible(),tag.." an empty tab says there are no encounters in it")
    c.button(c.p.L("Recent")):Click()
    none=c.p.L("No recent encounters.")
    check(T.visibleField(card,function(t) return t==none end),tag.." the empty detail names the tab, here Recent")
    c.button(c.p.L("Last hour")):Click()
    check(card:IsVisible() and prompt() and not T.visibleField(card,function(t) return t==none end) and not scroll:IsShown(),
        tag.." a tab with encounters but no selection returns to the prompt")
    c.e.UIParent:SetSize(724,800)
    F.Layout()
    check(not card:IsVisible() and not prompt(),tag.." a compact shell hides the empty detail")
    c.e.UIParent:SetSize(1280,800)
    F.Layout()
    check(card:IsVisible() and prompt(),tag.." back in the wide shell the empty pane returns")
end

print(string.format("RESULT encounter-dock %d passed",T.count()))
