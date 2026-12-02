-- Window frame art: rim and case slices, body inset, and the glyph atlas texcoords. Simulated.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function slices(t) return table.concat(t,",") end

local p,s,e=H.fresh(root,nil,{1284,800},{region=3,time=100})
s:event("ADDON_LOADED","WhoWho"); p.Toggle()
local S,D=p.Shell,p.LayoutMetrics
local rim,case
for _,node in ipairs(s.nodes) do
    if node.texture==p.media.."LedgerRim.tga" then rim=node end
    if node.texture==p.media.."LedgerCase.tga" and node:GetParent()==S.window then case=node end
end
check(rim and slices(rim.sliceMargins)=="20,20,20,20","window rim is a 20 px nine-slice")
check(case and slices(case.sliceMargins)=="16,72,16,40","window case slices at 16,72,16,40")

local function left(widget) local _,x=widget:GetPoint(); return x end
local I=D.frameInset
check(I==6,"body is flush with the 6 px rim edge")
-- Wide, intermediate and compact: the window is viewport-24 wide (max 1260).
local expectedMode={[1260]="wide",[1030]="intermediate",[700]="compact"}
for _,viewport in ipairs({{1284,800},{1054,800},{724,800}}) do
    local q,t=H.fresh(root,nil,viewport,{region=3,time=100})
    t:event("ADDON_LOADED","WhoWho"); q.Toggle()
    local X=q.Shell
    local w,nav=X.window:GetWidth(),X.navFrame:GetWidth()
    local tag=" at "..w
    check(X.layoutMode==expectedMode[w],"layout mode"..tag)
    check(left(X.navFrame)==I,"nav sits flush inside the frame"..tag)
    check(left(X.list)==I+nav,"list follows the inset nav"..tag)
    local compact=X.layoutMode=="compact"
    check(left(X.details)+X.details:GetWidth()==w-I,"details end flush with the rim before the right edge"..tag)
    check(compact==(left(X.details)==I+nav),"details overlay the list only when compact"..tag)
    if compact then check(left(X.list)+X.list:GetWidth()==w-I,"compact list ends at the inset"..tag) end
    for _,pane in ipairs({X.settings,X.encounters,X.achievements}) do
        check(left(pane)==I+nav and left(pane)+pane:GetWidth()==w-I,"settings, encounters and achievements panes are inset"..tag)
    end
end

-- Breakpoints sit 12 px above the old 940/1120 so panes keep their widths: window width -> mode, nav width, list width.
for _,case in ipairs({{951,"compact",80,859},{952,"intermediate",80,560},{1131,"intermediate",80,739},{1132,"wide",184,558}}) do
    local width,mode,nav,list=case[1],case[2],case[3],case[4]
    local q,t=H.fresh(root,nil,{width+24,800},{region=3,time=100})
    t:event("ADDON_LOADED","WhoWho"); q.Toggle()
    local X=q.Shell
    local tag=" at window "..width
    check(X.window:GetWidth()==width and X.layoutMode==mode,"layout mode "..mode..tag)
    check(X.navFrame:GetWidth()==nav and X.list:GetWidth()==list,"nav "..nav.." and list "..list..tag)
end

-- The scale ceiling follows the minimum window width: (viewport-24)/minimumWidth on a narrow, tall screen.
do
    local q,t=H.fresh(root,nil,{724,1200},{region=3,time=100})
    t:event("ADDON_LOADED","WhoWho")
    local _,high=q.ScaleLimits()
    check(math.abs(high-(724-24)/D.minimumWidth)<1e-9 and D.minimumWidth==472,"scale ceiling uses the minimum window width")
end

local function coord(name)
    return p.Glyph(S.window,name,20,p.colors.muted).texCoord
end
-- name -> cell; v is read from the 256 px atlas, u from the 128 px width.
local cells={blacklist=1,friends=0,chevronUp=9,chevronDown=10,trash=16,guildBlacklist=17,refreshAll=18,checkStatus=19,
    trophy=20,lock=21,chevronLeft=22,chevronRight=23}
for name,cell in pairs(cells) do
    local c=coord(name)
    local col,row=cell%4,math.floor(cell/4)
    check(c[1]==(col*32+4)/128 and c[2]==(col*32+28)/128 and c[3]==(row*32+4)/256 and c[4]==(row*32+28)/256,
        name.." reads cell "..cell)
end
check(S.nav.guildBlacklist.icon.texCoord[3]==132/256,"Guild Blacklist nav item uses its own glyph")

print(("RESULT ledger-frame %d passed"):format(count))
