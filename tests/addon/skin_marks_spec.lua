-- WoW Forever look: the fill of rows an import changed, its priority, its clearing, its contrast. Simulated widgets, not client-verified.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/skin_support.lua")(root,H)
local count=0
local function check(value,label) count=count+1; if not value then print("FAIL "..label); os.exit(1) end end
local function same(a,b) for i=1,4 do if math.abs(a[i]-b[i])>1e-9 then return false end end return true end
local function lum(c)
    local function lin(v) return v<=.03928 and v/12.92 or ((v+.055)/1.055)^2.4 end
    return .2126*lin(c[1])+.7152*lin(c[2])+.0722*lin(c[3])
end
local function contrast(a,b)
    local x,y=lum(a)+.05,lum(b)+.05
    if x<y then x,y=y,x end
    return x/y
end

local classes={
    WARRIOR={.78,.61,.43}, PALADIN={.96,.55,.73}, HUNTER={.67,.83,.45}, ROGUE={1,.96,.41},
    SHAMAN={0,.44,.87}, MAGE={.25,.78,.92}, WARLOCK={.53,.53,.93}, DRUID={1,.49,.04},
}
for _,width in ipairs({1284,1054,724}) do
    local tag=tostring(width)
    local p,s,e,S=K.boot(width,{theme="forever"})
    check(p.ForeverSkin.active(),tag..": the skin runs")
    e.C_ClassColor={GetClassColor=function(class) local c=classes[class]; return c and {r=c[1],g=c[2],b=c[3]} or nil end}
    local C=p.colors
    -- 20 % of the theme's warning over its panel, as Theme.lua derives it for the other looks.
    for i=1,3 do check(math.abs(C.importMark[i]-(C.panel[i]*.8+C.warning[i]*.2))<=.5/255,tag..": the mark is 20% warning over the panel") end

    local function put(fields)
        local record={membership="blacklist",identityState="resolved",region=3,reasonIds={"spam"}}
        for k,v in pairs(fields) do record[k]=v end
        return assert(p.manual.store.add(record,100))
    end
    local one,two=put({fullName="Ari North"}),put({fullName="Bo North"})
    local friend=put({fullName="Cy North",membership="friend"})
    p.manual.refresh()
    S.SetSection("blacklist"); S.Refresh()
    local function rowOf(name) for _,row in ipairs(S.rows) do if row.record and row.record.fullName==name then return row end end end
    -- The row's own square highlight stays invisible: only the rounded fill shows.
    local function square(row) return row.mark.dressed and row.mark.SetAlphaArgs and row.mark.SetAlphaArgs[1]==0 end
    -- Shows the square again first, so the repaint alone must hide it.
    local function repaint(row) row.mark:SetAlpha(1); p.UpdateButton(row) end
    local function fill(row) local m=row.skinArt and row.skinArt.mark; return m and m:IsShown() and m or nil end

    check(not fill(rowOf("Ari North")),tag..": an unmarked row has no fill")
    p.SavedSettings.markImported({one.id},function() return true end)
    S.Refresh()
    local a,b=rowOf("Ari North"),rowOf("Bo North")
    local mark=fill(a)
    repaint(a)
    check(a.marked and square(a),tag..": a marked row hides the square highlight")
    check(mark and mark.vertexColor and same(mark.vertexColor,C.importMark) and mark.vertexColor[4]==1,tag..": a marked row has an opaque fill in the mark colour")
    check(mark.color==nil and mark.texture==p.media.."LedgerFlatFill.tga",tag..": the fill is the rounded picture, tinted, not a flat colour")
    check(table.concat(mark.sliceMargins or {},",")=="5,5,5,5",tag..": its corners are sliced")
    local from,to=mark.points[1],mark.points[2]
    check(from[1]=="TOPLEFT" and from[2]==a.background and from[3]=="TOPLEFT" and from[4]==4 and from[5]==-4,tag..": the fill's top left lies 4 in from the plate's frame")
    check(to and to[1]=="BOTTOMRIGHT" and to[2]==a.background and to[3]=="BOTTOMRIGHT" and to[4]==-4 and to[5]==4,tag..": the fill's bottom right lies 4 in from the plate's frame")
    check(mark.layer==a.skinArt.plate.layer and mark.sublevel>a.skinArt.plate.sublevel,tag..": the fill draws over the plate")
    check(a.skinArt.plate:IsShown(),tag..": the row keeps its dark plate")
    check(not fill(b),tag..": a neighbour has none")

    -- Selected, then hover, then mark.
    a.selected=true; repaint(a)
    check(not fill(a) and square(a) and a.skinArt.plate.atlas~=nil,tag..": a selected row shows the gold art, no fill")
    a.selected=false; a.hovered=true; repaint(a)
    check(not fill(a) and square(a) and a.skinArt.over and a.skinArt.over:IsShown(),tag..": a hovered row shows the glow, no fill")
    a.hovered=false; repaint(a)
    check(fill(a) and square(a),tag..": the fill returns when the pointer is gone")
    a.hovered,a.pressed=true,true; repaint(a)
    check(square(a),tag..": a pressed row hides the square highlight")
    a.hovered,a.pressed=false,false; p.UpdateButton(a)

    -- The pointer clears it at once, on the row or on one of its buttons, and a repaint keeps it gone.
    a.pointerOver=true; s:fire(a,"OnEnter")
    check(not a.marked and not fill(a) and not p.SavedSettings.importMarked(one.id),tag..": entering the row clears the fill")
    a.pointerOver=false; s:fire(a,"OnLeave")
    check(not fill(a),tag..": leaving shows no fill")
    S.Refresh()
    check(not fill(rowOf("Ari North")),tag..": a repaint shows none")
    for _,name in ipairs({"favoriteButton","copyButton","deleteButton"}) do
        p.SavedSettings.markImported({one.id},function() return true end)
        S.Refresh()
        local row=rowOf("Ari North")
        check(fill(row),tag..": "..name..": marked again")
        row.pointerOver=true; s:fire(row[name],"OnEnter")
        check(not fill(row),tag..": "..name..": entering clears the fill")
        row.pointerOver=false; s:fire(row[name],"OnLeave")
    end

    -- A recycled row, a Friend row, a Guild row and an empty row show none.
    p.SavedSettings.markImported({one.id},function() return true end)
    S.Refresh()
    local row,other=rowOf("Ari North"),rowOf("Bo North")
    check(fill(row) and not fill(other),tag..": only the marked entry fills")
    p.RosterRows.Bind(row,other.record,"blacklist",nil,true,nil,false)
    check(not fill(row),tag..": a row reused for an unmarked record has no fill")
    p.RosterRows.Bind(row,{id=one.id,fullName="Guild Twin",scope="g",reasonIds={"spam"}},"guildBlacklist",nil,true)
    check(not fill(row),tag..": a Guild row has none")
    p.RosterRows.Bind(row,{id=one.id,fullName="Friend Twin",membership="friend",role="TANK"},"friend",nil,true)
    check(not fill(row),tag..": a Friend row has none")
    p.RosterRows.Bind(row,nil,"blacklist")
    check(not fill(row),tag..": an empty row has none")
    check(square(row),tag..": a recycled row keeps the square highlight hidden")

    -- Contrast on the mark: reasons and names; the mark does not lift the names' floor above the theme's own surfaces.
    check(contrast(C.muted,C.importMark)>=4.5 and contrast(C.body,C.importMark)>=4.5,tag..": texts reach 4.5:1 on the mark")
    local with,without={},{}
    for class in pairs(classes) do
        local r,g,bl=p.NameColor(nil,true,class)
        check(contrast({r,g,bl},C.importMark)>=4.5,tag..": "..class.." reaches 4.5:1 on the mark")
        with[class]={r,g,bl}
    end
    local saved=C.importMark
    C.importMark=C.panel
    for class,c in pairs(with) do
        local r,g,bl=p.NameColor(nil,true,class)
        check(r==c[1] and g==c[2] and bl==c[3],tag..": "..class.." keeps its colour with the mark in play")
    end
    C.importMark=saved

    -- A palette change repaints the rows; the square highlight stays hidden.
    local keep=row
    p.ApplyInterfaceColor("umber")
    check(square(keep),tag..": a palette repaint keeps the square highlight hidden")
end

-- A row marked at its first bind: painted once, before and after its mark exists.
do
    local p,s,e,S=K.boot(1284,{theme="forever"})
    local record=assert(p.manual.store.add({membership="blacklist",identityState="resolved",region=3,reasonIds={"spam"},fullName="Dee North"},100))
    p.manual.refresh()
    p.SavedSettings.markImported({record.id},function() return true end)
    S.SetSection("blacklist"); S.Refresh()
    local row
    for _,r in ipairs(S.rows) do if r.record and r.record.fullName=="Dee North" then row=r end end
    check(row and row.marked and row.skinArt.mark:IsShown(),"first bind: the rounded fill shows")
    check(row.mark.dressed and row.mark.SetAlphaArgs[1]==0,"first bind: the square highlight is hidden")
end

print("RESULT skin marks "..count.." passed; simulated, client look not checked")
