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

check(p.SavedSettings.importMarked(one.id)==false and filled(rowOf("Ari North"),C.clear),"an unmarked row paints the normal fill")
p.SavedSettings.markImported({one.id},function() return true end)
S.Refresh()
local a,b=rowOf("Ari North"),rowOf("Bo North")
check(a.marked and filled(a,C.importMark) and not b.marked and filled(b,C.clear),"only the marked entry paints the mark")
-- A palette change repaints the mark.
p.ApplyInterfaceColor("umber")
check(filled(a,C.importMark),"the mark follows the theme")
p.ApplyInterfaceColor("default")

-- Selected and pressed draw over the mark.
a.selected=true; p.UpdateButton(a)
check(filled(a,C.friendSelected),"a selected row draws over the mark")
a.selected=false; a.hovered,a.pressed=true,true; p.UpdateButton(a)
check(filled(a,C.pressed),"a pressed row draws over the mark")
a.hovered,a.pressed=false,false; p.UpdateButton(a)
check(filled(a,C.importMark),"the mark returns once the pointer is gone")

-- Behind a dialog nothing clears.
S.scrim:Show(); a.pointerOver=true
s:fire(a,"OnEnter"); s:fire(a.copyButton,"OnEnter")
check(a.marked and p.SavedSettings.importMarked(one.id),"a blocked list keeps the mark")
S.scrim:Hide()

-- Hovering the row clears the mark for good.
a.pointerOver=true; s:fire(a,"OnEnter")
check(not a.marked and not p.SavedSettings.importMarked(one.id) and filled(a,C.hover),"hovering the row clears the mark and shows the hover fill")
a.pointerOver=false; s:fire(a,"OnLeave")
check(filled(a,C.clear),"leaving the row shows the normal fill")
S.Refresh()
check(not rowOf("Ari North").marked and p.db.importMarks==nil,"the mark stays gone after a repaint")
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
    check(not row.marked and not p.SavedSettings.importMarked(one.id),name.." clears the mark")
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
check(not row.marked,"a row rebound to another entry is not marked")
p.RosterRows.Bind(row,{id=one.id,fullName="Guild Twin",scope="g",reasonIds={"spam"}},"guildBlacklist",nil,true)
check(not row.marked,"a Guild row never shows the mark, even with the same number as its id")
p.RosterRows.Bind(row,{id=one.id,fullName="Friend Twin",membership="friend",role="TANK"},"friend",nil,true)
check(not row.marked,"a Friend row never shows the mark")
check(p.SavedSettings.importMarked(one.id),"painting writes and clears nothing")
p.RosterRows.Bind(row,nil,"blacklist")
check(not row.marked,"an emptied row is not marked")

-- A reload keeps the marks.
local saved=p.db.importMarks
local p2,s2=H.fresh(root,nil,nil,{region=3,time=100})
s2.env.WhowhoPreviewDB={importMarks={[one.id]=true,[friend.id]=true}}
s2:event("ADDON_LOADED","WhoWho")
check(p2.SavedSettings.importMarked(one.id) and p2.SavedSettings.importMarked(friend.id) and saved[one.id],"marks are read back after a reload")

print("RESULT import-highlight "..count.." passed; simulated, client colours not checked")
