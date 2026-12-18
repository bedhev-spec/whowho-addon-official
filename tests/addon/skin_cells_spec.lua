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
-- The tops of a row's two lines (under the row's top) and their heights, with the row's height.
local function lines(row,first,second)
    local function top(label) return label and -label.points[1][3] end
    return {height=row:GetHeight(),first=top(first),firstHeight=first:GetHeight(),second=second and top(second),secondHeight=second and second:GetHeight()}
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
    out.encounters={page=#rows,height=rows[1]:GetHeight(),plates={},texts={}}
    for i,row in ipairs(rows) do out.encounters.plates[i]=plate(row); out.encounters.texts[i]=lines(row,row.name,row.time) end
    -- Friends and both Blacklists: their own rows set their plates after the shared chrome, and their lines are placed by Layout.
    out.lists={}
    for _,section in ipairs({"friend","blacklist","guildBlacklist"}) do
        c.p.Shell.SetSection(section)
        local first=c.p.Shell.rows[1]
        out.lists[section]={plate=plate(first),texts=lines(first,first.name,first.note),page=#c.p.Shell.rows,compact=c.p.Shell.compactRows==true,height=first:GetHeight()}
    end
    out.roster=out.lists.friend.plate
    out.rosterRows=out.lists.friend.page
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
        out[view]={page=#slots,height=slots[1]:GetHeight(),plates={},texts={}}
        for i,slot in ipairs(slots) do
            out[view].plates[i]=plate(slot)
            -- A member's name and, when it has one, the "joined in" line; a band has neither.
            if slot.entry.member then
                local t=lines(slot,slot.name,slot.late:IsShown() and slot.late or nil)
                t.plate=out[view].plates[i]
                out[view].texts[#out[view].texts+1]=t
            end
        end
    end
    return out
end

local joinedSeen,plainSeen=0,0
for _,width in ipairs({1280,724,480}) do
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
    -- The centre of the block of a row's lines (the middle of each line's box), and of its plate.
    local function middle(t) return (t.first+t.firstHeight/2+(t.second or t.first)+(t.secondHeight or t.firstHeight)/2)/2 end
    local function centre(rect,height) return (-rect[2]+height-rect[4])/2 end
    for _,section in ipairs({"friend","blacklist","guildBlacklist"}) do
        local tag=section.." rows at "..width
        local a,b=on.lists[section],off.lists[section]
        same(a.plate,{0,0,0,0},tag..": the skin's plate covers the whole row")
        same(b.plate,{0,0,0,1},tag..": today's plate")
        eq(a.page,b.page,tag..": the same page size"); eq(a.height,56,tag..": the row keeps its height"); eq(b.height,56,tag..": in both themes")
        eq(a.compact,b.compact,tag..": the same columns in both themes")
        -- Wide: Role and Status are columns; narrow Friends fold the Status into the second line.
        eq(a.compact,section=="friend" and width==480,tag..": the Status is in the second line only in narrow Friends")
        eq(a.texts.first,8,tag..": the name's top"); eq(a.texts.second,29,tag..": the second line's top")
        eq(b.texts.first,9,tag..": today's name top"); eq(b.texts.second,32,tag..": today's second line top")
        check(math.abs(middle(a.texts)-centre(a.plate,56))<=1,tag..": the lines are centred in the plate ("..middle(a.texts).." in "..centre(a.plate,56)..")")
        check(math.abs(middle(b.texts)-centre(b.plate,56))>1,tag..": today's lines are not: this is what the skin changes")
    end
    -- Group rows: with a "joined in" line both lines stand higher; a one-line row and the narrow Encounters rows are centred already.
    local withLine,without=0,0 -- per width; a narrow page may not reach the joined row, the totals below must
    for _,view in ipairs({"group","pvp"}) do
        eq(#on[view].texts,#off[view].texts,view..": the same members at "..width)
        for i,t in ipairs(on[view].texts) do
            local plain=off[view].texts[i]
            local tag=view.." member "..i.." at "..width
            check((t.second~=nil)==(plain.second~=nil),tag..": the same line in both themes")
            check(math.abs(middle(t)-centre(t.plate,t.height))<=1,tag..": centred in its plate ("..middle(t).." in "..centre(t.plate,t.height)..")")
            if t.second then
                withLine=withLine+1
                eq(t.first,5,tag..": name top"); eq(t.second,27,tag..": joined line top")
                eq(plain.first,7,tag..": today's name top"); eq(plain.second,29,tag..": today's joined line top")
                check(math.abs(middle(plain)-centre(plain.plate,plain.height))>1,tag..": today's lines are not centred: this is what the skin changes")
            else
                without=without+1
                eq(t.first,14,tag..": a one-line name's top"); eq(plain.first,14,tag..": and today's")
            end
        end
    end
    joinedSeen=joinedSeen+withLine; plainSeen=plainSeen+without
    if width<1280 then
        for i,t in ipairs(on.encounters.texts) do
            eq(t.first,9,"narrow Encounters row "..i..": name top"); eq(t.second,32,"narrow Encounters row "..i..": second line top")
            check(math.abs(middle(t)-centre(on.encounters.plates[i],t.height))<=1,"narrow Encounters row "..i..": centred already")
        end
    end
end

check(joinedSeen>=1 and plainSeen>=3,"group rows with and without a joined line were met ("..joinedSeen..", "..plainSeen..")")
print(string.format("RESULT skin cells %d passed",count))
