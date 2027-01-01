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
-- Settings cells (toggle and choice rows), five pages, two languages: in the skin each has 1 unit more above the caption and
-- below the last line, so it is 2 higher; the WhoWho look keeps its numbers. Simulated, not client-verified.
local function visibleCells(node,out)
    for _,child in ipairs(node.children or {}) do
        if child.box and child:IsVisible() and (child.kind=="CheckButton" or child.kind=="Frame") then out[#out+1]=child end
        visibleCells(child,out)
    end
    return out
end
local function topOf(widget) return -widget.points[#widget.points][#widget.points[#widget.points]] end
-- One cell measured: its top and height, the space above its caption and below its last line.
local function measure(cell)
    local texts={}
    for _,child in ipairs(cell.children) do if child.kind=="FontString" and child:IsShown() then texts[#texts+1]=child end end
    local heading,help=texts[1],texts[2]
    local last=help or heading
    local bottom=topOf(last)+math.ceil(last:GetStringHeight())
    -- A switch stacked under the text (anchored at the left) ends the cell's content.
    local at=cell.box.points[#cell.box.points]
    if at[1]=="TOPLEFT" then bottom=topOf(cell.box)+cell.box:GetHeight() end
    return {y=topOf(cell),height=cell:GetHeight(),above=topOf(heading),below=cell:GetHeight()-bottom,boxTop=topOf(cell.box),boxHeight=cell.box:GetHeight(),stacked=at[1]=="TOPLEFT",gap=topOf(cell.box)-(topOf(last)+math.ceil(last:GetStringHeight())),
        textHeights=math.ceil(heading:GetStringHeight())..","..(help and math.ceil(help:GetStringHeight()) or "-")}
end
local pageCells,grown,stackedSeen=0,0,0
local narrow={}
local heights={}
for _,width in ipairs({1284,1054,724,480}) do
    for _,language in ipairs({"enUS","frFR","deDE"}) do
        local tag=width.." "..language
        local pa,_,_,Sa=K.boot(width,nil,nil,language)
        local pb,_,_,Sb=K.boot(width,{theme="forever"},nil,language)
        eq(pa.LayoutMetrics.cellPad,0,tag..": the WhoWho look has no cell padding"); eq(pb.LayoutMetrics.cellPad,1,tag..": the skin adds 1")
        Sa.SetSection("settings"); Sb.SetSection("settings")
        for _,page in ipairs({"alerts","friends","encounters","general","changelog","transfer"}) do
            Sa.settingsTabs[page]:Click(); Sb.settingsTabs[page]:Click()
            local a,b=visibleCells(Sa.settings,{}),visibleCells(Sb.settings,{})
            local ptag=tag.." "..page
            eq(#a,#b,ptag..": the same cells")
            if page=="changelog" then eq(#a,0,ptag..": no cells") end
            for _,pair in ipairs({{a,"plain"},{b,"skin"}}) do
                local list=pair[1]
                table.sort(list,function(x,y) return x.parent==y.parent and topOf(x)<topOf(y) or tostring(x.parent)<tostring(y.parent) end)
                for i,cell in ipairs(list) do
                    local nextCell=list[i+1]
                    check(not nextCell or nextCell.parent~=cell.parent or topOf(cell)+cell:GetHeight()<=topOf(nextCell),ptag..": "..pair[2].." cell "..i.." does not overlap the next")
                    local box=cell.parent
                    -- A scrolled page's content is as high as its last row; a fixed page has the pane's height.
                    local room=box:GetHeight()>0 and box:GetHeight() or (pair[2]=="plain" and Sa or Sb).settings:GetHeight()
                    check(room>=topOf(cell)+cell:GetHeight(),ptag..": "..pair[2].." cell "..i.." ends inside its page ("..room..")")
                end
            end
            -- Import/Export holds bare tick boxes, not cell rows: no caption, no cell padding to measure.
            for i=1,page=="transfer" and 0 or #a do
                local m,n=measure(a[i]),measure(b[i])
                local ctag=ptag.." cell "..i
                eq(n.textHeights,m.textHeights,ctag..": the same text heights in both themes")
                eq(n.above-m.above,1,ctag..": 1 more above the caption")
                eq(n.below-m.below,1,ctag..": 1 more below the last line")
                eq(n.height-m.height,2,ctag..": 2 higher")
                eq(n.stacked,m.stacked,ctag..": stacked in both looks")
                if m.stacked then eq(m.gap,8,ctag..": 8 between the text and the switch (plain)"); eq(n.gap,8,ctag..": 8 between the text and the switch (skin)") end
                if not n.stacked then
                    eq(n.boxTop-m.boxTop,1,ctag..": the box or switch is 1 lower")
                    check(math.abs(n.boxTop+n.boxHeight/2-n.height/2)<=.5,ctag..": the box is centred in its cell")
                end
                -- The WhoWho look's heights, pinned at 1284 enUS (minimum height, text decides, single line, compact).
                if width==1284 and language=="enUS" then heights[page]=heights[page] or {}; heights[page][i]=m.height end
                if b[i].box.points[#b[i].box.points][1]=="TOPLEFT" then stackedSeen=stackedSeen+1 end
                if width==480 and language=="enUS" and m.stacked then narrow[#narrow+1]=page.." "..i.." "..m.height end
                pageCells=pageCells+1
            end
            -- The pages end below their last cell with the same room, so a page scrolls to its end as before.
            if #a>0 then
                local function endRoom(list) local last=list[#list]; return (last.parent:GetHeight()>0 and last.parent:GetHeight() or Sb.settings:GetHeight())-(topOf(last)+last:GetHeight()) end
                check(endRoom(b)>=0 and endRoom(a)>=0,ptag..": the page holds its last cell")
            end
        end
    end
end
-- The notice that stands in the Guild cell's place keeps the cell's height: the rows under it do not move, in both themes.
local noticeSeen=0
for _,width in ipairs({1284,1054,724,480}) do
    for _,language in ipairs({"enUS","frFR","deDE"}) do
        for _,themed in ipairs({false,true}) do
            local tag=width.." "..language..(themed and " skin" or " plain").." guild notice"
            local p,_,_,S=K.boot(width,themed and {theme="forever"} or nil,nil,language)
            S.SetSection("settings"); S.settingsTabs.general:Click()
            local before=visibleCells(S.settings,{})
            local tops,at={},nil
            for i,cell in ipairs(before) do tops[i]=topOf(cell); if cell==S.guildBlacklistDefault then at=i end end
            check(at,tag..": the Guild cell is on the page")
            p.GuildBlacklist.context=function() return nil,"no_guild" end
            S.settingsTabs.alerts:Click(); S.settingsTabs.general:Click()
            local after=visibleCells(S.settings,{})
            eq(#after,#before-1,tag..": the Guild cell gives way to the notice")
            local moved=0
            for i=at+1,#before do
                eq(topOf(after[i-1]),tops[i],tag..": the cell under it keeps its place"); moved=moved+1
            end
            check(moved>=1,tag..": a cell stands under it")
            noticeSeen=noticeSeen+1
        end
    end
end
check(noticeSeen==24,"the notice was met in every run")
-- minimum height (default 56, general 52), text decides (68, and the Groups choice 102), compact guild cell (44).
for page,want in pairs({alerts={56,56,56,56,56},friends={56,56,56},encounters={56,102},general={52,52,68,44,68,68,52,52,52,52,52}}) do
    eq(#heights[page],#want,"pinned "..page..": the cells")
    for i,h in ipairs(want) do eq(heights[page][i],h,"the WhoWho look at 1284 enUS: "..page.." cell "..i.." height") end
end
check(pageCells>=60,"the cells were met ("..pageCells..")")
-- The Groups choice stacks its switch under the text at 480: text, 8 and the switch decide, in the WhoWho look.
eq(table.concat(narrow,"; "),"encounters 2 145","the stacked cell at 480 enUS keeps its WhoWho height")
check(stackedSeen>=1,"a cell with its switch stacked under the text was met ("..stackedSeen..")")
print(string.format("RESULT skin cells %d passed",count))
