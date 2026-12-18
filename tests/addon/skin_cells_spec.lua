-- Encounter and group cells in the WoW Forever look: the plate reaches 1 px from the row's top and bottom; roster rows and page sizes stay. Simulated.
local root=arg[1] or "."
local E=dofile(root.."/tests/addon/encounter_support.lua")(root)
local W=dofile(root.."/tests/addon/group_pane_support.lua")(root)
local K=dofile(root.."/tests/addon/skin_support.lua")(root,dofile(root.."/tests/addon/harness.lua"))
local T=W.T
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function eq(a,b,msg) check(a==b,msg.." (got "..tostring(a)..", want "..tostring(b)..")") end

-- A plate's rectangle: x and y of its two points, as the row's top-left and bottom-right offsets.
local function plate(row)
    local one,two=row.background.points[1],row.background.points[2]
    check(one[1]=="TOPLEFT" and two[1]=="BOTTOMRIGHT",row.entry and "a cell has both corners" or "a row has both corners")
    -- SetPoint("TOPLEFT",x,y) stores x and y next to the point; with an anchor frame they come after it.
    local function xy(point) if type(point[2])=="number" then return point[2],point[3] end return point[4] or 0,point[5] or 0 end
    local x1,y1=xy(one); local x2,y2=xy(two)
    return {x1,y1,x2,y2}
end
local function same(list,want,msg) for i=1,4 do eq(list[i],want[i],msg.." ["..i.."]") end end

local function pvp(c)
    local id=assert(c.store.pvp.begin(3,{kind="arena",place="Nagrand Arena"},c.now-600))
    for i,name in ipairs({"Quillon Aster","Pell Brightwater"}) do
        assert(c.store.pvp.member(3,id,{guid=W.guid(60+i),name=name,class="MAGE"},c.now-600))
    end
    assert(c.store.pvp["end"](3,id,c.now-600))
end

local names={}
for i=1,40 do names[i]="Cell Person"..string.char(64+(i-1)%26+1)..string.char(97+(i-1)//26) end
-- One run of the pages in a theme and width: plate rectangles, row heights and what a page holds.
local function run(themed,width)
    local prefs=K.prefs(themed and {theme="forever"} or nil)
    local prepare=function(e) K.install(e) end
    local out={}
    local c=E.world(names,{},nil,nil,prefs,prepare)
    check(c.p.ForeverSkin.active()==themed,"the skin runs only when asked")
    c.e.UIParent:SetSize(width,800)
    for i,person in ipairs(c.people) do c.record(person,100+i) end
    c.open()
    c.p.Shell.Layout()
    local rows=c.rows()
    check(#rows>=2,"the Encounters list has rows")
    out.encounters={page=#rows,height=rows[1]:GetHeight(),plates={}}
    for i,row in ipairs(rows) do out.encounters.plates[i]=plate(row) end
    -- The Friends list: its own rows set their plates after the shared chrome.
    c.p.Shell.SetSection("friend")
    local friend=c.p.Shell.rows[1]
    out.roster=plate(friend)
    out.rosterRows=#c.p.Shell.rows
    local g=W.world(nil,prefs,prepare)
    W.seed(g); pvp(g)
    g.e.UIParent:SetSize(width,800)
    g.p.Toggle()
    g.p.Shell.Layout()
    for _,view in ipairs({"group","pvp"}) do
        g.p.Shell.SetSection("encounters")
        g.p.Shell.SetEncountersView(view)
        g.pane=view=="group" and g.p.Shell.groups or g.p.Shell.pvpGroups
        local slots=g.slots()
        check(#slots>=2,view.." has cells")
        out[view]={page=#slots,height=slots[1]:GetHeight(),plates={}}
        for i,slot in ipairs(slots) do out[view].plates[i]=plate(slot) end
    end
    return out
end

for _,width in ipairs({1280,724}) do
    local off,on=run(false,width),run(true,width)
    for _,page in ipairs({"encounters","group","pvp"}) do
        local tag=page.." at "..width
        eq(on[page].page,off[page].page,tag..": the page holds as many cells with the theme")
        eq(on[page].height,off[page].height,tag..": a row keeps its height")
        eq(on[page].height,page=="encounters" and (width==1280 and 50 or 62) or on[page].height,tag..": 50 wide, 62 narrow")
        for i,rect in ipairs(on[page].plates) do
            same(rect,{6,-1,-6,1},tag..": themed cell "..i.." is 1 px from top and bottom, 6 at the sides")
            same(off[page].plates[i],{6,-4,-6,4},tag..": plain cell "..i.." keeps 4 px")
        end
    end
    same(on.roster,{0,0,0,3},"roster rows at "..width..": the skin's own plate")
    same(off.roster,{0,0,0,1},"roster rows at "..width..": today's plate")
    eq(on.rosterRows,off.rosterRows,"roster rows at "..width..": the same page")
end

print(string.format("RESULT skin cells %d passed",count))
