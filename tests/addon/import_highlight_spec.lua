-- Rows an import changed: the fill of each theme, contrast, Personal-only, cleared by hover, kept across a reload. Simulated widgets.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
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

local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
s:event("ADDON_LOADED","WhoWho"); p.Toggle()
local S,A=p.Shell,p.manual
local C=p.colors

-- The seven themes: 20 % warning over the panel, apart from the other fills, readable text and class names on it.
e.C_ClassColor={GetClassColor=function() return {r=.25,g=.2,b=.9} end}
local seen=0
for _,preset in ipairs(p.interfaceColors) do
    p.ApplyInterfaceColor(preset.id)
    seen=seen+1
    local m=C.importMark
    for i=1,3 do check(math.abs(m[i]-(C.panel[i]*.8+C.warning[i]*.2))<1e-9,preset.id.." mark is 20% warning over the panel") end
    for _,role in ipairs({"panel","hover","friendSelected","selectedHover","raised"}) do
        local far=0
        for i=1,3 do far=math.max(far,math.abs(m[i]-C[role][i])) end
        check(far>=10/255,preset.id.." mark stands apart from "..role)
    end
    for _,role in ipairs({"hover","pressed","friendSelected","selectedHover"}) do check(C[role][4]==1,preset.id.." "..role.." is opaque, so it covers the mark") end
    check(contrast(C.muted,m)>=4.5,preset.id.." muted text reads on the mark: "..contrast(C.muted,m))
    check(contrast(C.body,m)>=4.5,preset.id.." body text reads on the mark")
    local r,g,b=p.NameColor(nil,true,"MAGE")
    check(contrast({r,g,b},m)>=4.5,preset.id.." a class name reads on the mark")
end
check(seen==7,"seven themes")
p.ApplyInterfaceColor("default")

-- Rows. Entry ids: two Personal entries and a Friend.
local function put(fields)
    local record={membership="blacklist",identityState="resolved",region=3,reasonIds={"spam"}}
    for k,v in pairs(fields) do record[k]=v end
    return assert(A.store.add(record,100))
end
local one,two=put({fullName="Ari North"}),put({fullName="Bo North"})
local friend=put({fullName="Cy North",membership="friend"})
A.refresh()
S.nav.blacklist:Click()
S.Refresh()
local function rowOf(name) for _,row in ipairs(S.rows) do if row.record and row.record.fullName==name then return row end end end
local function filled(row,color) return same(row.background.color,color) end
local function lit(row) return row.mark:IsShown() and same(row.mark.color,C.importMark) end

check(p.SavedSettings.importMarked(one.id)==false and filled(rowOf("Ari North"),C.clear) and not rowOf("Ari North").mark:IsShown(),"an unmarked row paints the normal fill and no mark")
p.SavedSettings.markImported({one.id},function() return true end)
S.Refresh()
local a,b=rowOf("Ari North"),rowOf("Bo North")
check(a.marked and lit(a) and filled(a,C.clear) and not b.marked and not b.mark:IsShown() and filled(b,C.clear),"only the marked entry shows the mark, the row fill stays clear")
-- A palette change repaints the mark.
p.ApplyInterfaceColor("umber")
check(lit(a) and filled(a,C.clear),"the mark follows the theme")
p.ApplyInterfaceColor("default")

-- Selected and pressed draw over the mark.
a.selected=true; p.UpdateButton(a)
check(filled(a,C.friendSelected) and lit(a),"a selected row draws over the mark")
a.selected=false; a.hovered,a.pressed=true,true; p.UpdateButton(a)
check(filled(a,C.pressed) and lit(a),"a pressed row draws over the mark")
a.hovered,a.pressed=false,false; p.UpdateButton(a)
check(filled(a,C.clear) and lit(a),"the mark shows alone once the pointer is gone")

-- The mark is inset like the Encounters rows, one sublevel under the row fill, which stays edge to edge.
do
    local m=a.mark
    local tl,br=m.points[1],m.points[2]
    check(m.layer=="BACKGROUND" and m.sublevel==(a.background.sublevel or 0)-1,"the mark sits one sublevel below the row fill")
    check(tl[1]=="TOPLEFT" and tl[2]==6 and tl[3]==-4 and br[1]=="BOTTOMRIGHT" and br[2]==-6 and br[3]==4 and #m.points==2,"the mark is inset 6 px sideways and 4 px up and down")
    local bt,bb=a.background.points[1],a.background.points[2]
    check(#a.background.points==2 and bt[1]=="TOPLEFT" and bt[2]==nil and bb[1]=="BOTTOMRIGHT" and bb[2]==0 and bb[3]==1,"the row fill keeps its edge-to-edge anchors")
end

-- Behind a dialog nothing clears.
S.scrim:Show(); a.pointerOver=true
s:fire(a,"OnEnter"); s:fire(a.copyButton,"OnEnter")
check(a.marked and lit(a) and p.SavedSettings.importMarked(one.id),"a blocked list keeps the mark")
S.scrim:Hide()

-- Hovering the row clears the mark for good.
a.pointerOver=true; s:fire(a,"OnEnter")
check(not a.marked and not a.mark:IsShown() and not p.SavedSettings.importMarked(one.id) and filled(a,C.hover),"hovering the row clears the mark and shows the hover fill")
a.pointerOver=false; s:fire(a,"OnLeave")
check(filled(a,C.clear),"leaving the row shows the normal fill")
S.Refresh()
check(not rowOf("Ari North").marked and not rowOf("Ari North").mark:IsShown() and p.db.importMarks==nil,"the mark stays gone after a repaint")
-- The cleared mark is gone from the saved table itself: a reload from it shows no highlight.
check(e.WhowhoPreviewDB==p.db and e.WhowhoPreviewDB.importMarks==nil,"the saved table holds no mark after the hover")
do
    local p3,s3=H.fresh(root,nil,nil,{region=3,time=100})
    s3.env.WhowhoPreviewDB=e.WhowhoPreviewDB
    s3:event("ADDON_LOADED","WhoWho")
    check(not p3.SavedSettings.importMarked(one.id),"a reload from that table shows no highlight")
end

-- Each button of the row clears it too; a neighbour keeps its own.
for _,name in ipairs({"favoriteButton","statusHover","copyButton","inviteButton","deleteButton"}) do
    p.SavedSettings.markImported({one.id,two.id},function() return true end)
    S.Refresh()
    local row=rowOf("Ari North")
    row.pointerOver=true; s:fire(row[name],"OnEnter")
    check(not row.marked and not row.mark:IsShown() and not p.SavedSettings.importMarked(one.id),name.." clears the mark")
    check(p.SavedSettings.importMarked(two.id) and rowOf("Bo North").marked,name.." leaves the other entry marked")
    row.pointerOver=false; s:fire(row[name],"OnLeave")
    p.db.importMarks=nil
end

-- A rebind never carries a mark to another entry, and the mark is for Personal rows only.
p.SavedSettings.markImported({one.id},function() return true end)
S.Refresh()
local row=S.rows[1]
local personal=row.record
check(row.marked==(personal.id==one.id),"the first row is marked by its own entry")
local other=rowOf(personal.id==one.id and "Bo North" or "Ari North")
p.RosterRows.Bind(row,other.record,"blacklist",nil,true,nil,false)
check(not row.marked and not row.mark:IsShown(),"a row rebound to another entry is not marked")
p.RosterRows.Bind(row,{id=one.id,fullName="Guild Twin",scope="g",reasonIds={"spam"}},"guildBlacklist",nil,true)
check(not row.marked and not row.mark:IsShown(),"a Guild row never shows the mark, even with the same number as its id")
p.RosterRows.Bind(row,{id=one.id,fullName="Friend Twin",membership="friend",role="TANK"},"friend",nil,true)
check(not row.marked and not row.mark:IsShown(),"a Friend row never shows the mark")
check(p.SavedSettings.importMarked(one.id),"painting writes and clears nothing")
p.RosterRows.Bind(row,{id=one.id,fullName="Ari North",reasonIds={"spam"}},"blacklist",nil,true,nil,false)
check(row.marked and row.mark:IsShown(),"a Personal row bound to a marked entry shows the mark")
p.RosterRows.Bind(row,nil,"blacklist")
check(not row.marked and not row.mark:IsShown(),"an emptied row drops its mark and hides the texture")
-- A row nobody bound yet starts without the mark.
do
    local fresh=p.RosterRows.Create(S.frame or e.UIParent,{select=function() end,blocked=function() return false end})
    check(not fresh[1].marked and not fresh[1].mark:IsShown(),"a row never bound has its mark hidden")
end

-- A reload keeps the marks.
local saved=p.db.importMarks
local p2,s2=H.fresh(root,nil,nil,{region=3,time=100})
s2.env.WhowhoPreviewDB={importMarks={[one.id]=true,[friend.id]=true}}
s2:event("ADDON_LOADED","WhoWho")
check(p2.SavedSettings.importMarked(one.id) and p2.SavedSettings.importMarked(friend.id) and saved[one.id],"marks are read back after a reload")

print("RESULT import-highlight "..count.." passed; simulated, client colours not checked")
