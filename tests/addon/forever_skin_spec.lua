-- Forever skin: the choice at load, the fallback, the palette, the painters and the same layout in both themes. Simulated: no client proof.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/skin_support.lua")(root,H)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function eq(a,b,msg) check(a==b,msg.." (got "..tostring(a)..", want "..tostring(b)..")") end
local function near(a,b) return math.abs(a-b)<1e-6 end
local function colorIs(color,hex)
    if not color then return false end
    for i=1,3 do if not near(color[i],tonumber(hex:sub(i*2-1,i*2),16)/255) then return false end end
    return true
end
local function copy(value)
    if type(value)~="table" then return value end
    local out={}
    for key,item in pairs(value) do out[key]=copy(item) end
    return out
end
local function hidden(texture) return texture.dressed==true and texture.SetAlphaArgs and texture.SetAlphaArgs[1]==0 end

local listed,inList -- listed: the atlases the skin asks for, read from the first boot
-- Every atlas a texture of ours shows is one the trial asked for.
local function atlasesListed(s,tag)
    inList=inList or {}
    for _,name in ipairs(listed) do inList[name]=true end
    local seen=0
    for _,node in ipairs(s.nodes) do
        if node.skinOwn and node.kind=="Texture" and node.atlas then
            seen=seen+1
            check(inList[node.atlas],tag..": atlas "..node.atlas.." is in the checked list")
        end
    end
    check(seen>10,tag..": the skin showed atlases ("..seen..")")
end

-- 1. Load: only the saved value "forever", with the art, starts the skin.
for _,case in ipairs({{"absent",nil},{"classic","classic"},{"number",42},{"true",true},{"empty text",""},{"capital","Forever"}}) do
    local p=K.boot(1284,{theme=case[2]})
    listed=p.ForeverSkin.atlases
    check(p.ForeverSkin.active()==false and p.skin==nil,case[1].." theme does not start the skin")
    check(p.db.theme==nil,case[1].." theme loads as absent")
end
do
    local p=K.boot(1284,{theme="forever"})
    check(p.ForeverSkin.active() and p.skin~=nil and p.db.theme=="forever","forever starts the skin and stays saved")
    local old=K.boot(1284,nil)
    check(old.db.theme==nil and old.ForeverSkin.available()==true,"an old save without the key loads as before")
end

-- The window's numbers in the WhoWho look: 720 high, header 72, menu 32, footer and refresh status at -689.
local function topLeft(frame)
    local at=frame.points[#frame.points]
    return at[#at-1],-at[#at]
end
local function whoLook(p,S,tag)
    local D=p.LayoutMetrics
    check(D.windowHeight==720 and D.headerHeight==72 and D.navTop==32 and D.paneHeight==608,tag..": the WhoWho metrics")
    eq(S.window:GetHeight(),720,tag..": window height")
    eq(select(2,topLeft(S.footer)),689,tag..": footer")
    eq(select(2,topLeft(S.refreshStatus)),689,tag..": refresh status")
    eq(select(2,topLeft(S.list)),72,tag..": pane top")
    eq(select(2,topLeft(S.nav.friend)),32,tag..": menu offset")
end
do
    local p,_,_,S=K.boot(1284,nil)
    whoLook(p,S,"WhoWho look")
    for _,label in ipairs({S.columnRole,S.columnPresence,S.columnCopy,S.columnInvite}) do
        check(label.height==0 and label.justifyV==nil,"the column labels are untouched in the WhoWho look")
    end
end

-- 2. Fallback: each failure gives exactly today's look, keeps the saved choice and leaves the skin off.
local modes={"noTexture","noNine","noLayout","layoutString","infoThrows","applyThrows","oddString","noWidth","noHeight","noClear","clearThrows","noTemplate","noBackdrop"}
for _,name in ipairs(listed) do modes[#modes+1]="missing:"..name end
local function sameRows(a,b,msg,allowed)
    eq(#a,#b,msg.." node count")
    for i=1,#a do
        for field,text in pairs(a[i].line) do
            if text~=b[i].line[field] then
                check(allowed and allowed(a[i].node,field,b[i].node),msg.." node "..i.." ("..a[i].node.kind.." "..tostring(a[i].node.text or a[i].node.texture or a[i].node.name)..", parent "..tostring(a[i].node.parent and (a[i].node.parent.name or a[i].node.parent.kind))..") "..field.." differs: "..text.." / "..b[i].line[field])
            end
        end
    end
end
-- Without the saved theme every missing atlas gives the same page (the skin is never asked): one baseline for them all.
local baselines={}
for _,mode in ipairs(modes) do
    local p,sb2,_,S=K.boot(1284,{theme="forever"},mode); K.tour(S)
    check(not p.ForeverSkin.active() and p.skin==nil and p.ForeverSkin.available()==false,mode..": the skin stays off")
    eq(p.db.theme,"forever",mode..": the saved choice stays")
    local key=mode:match("^missing:") and "missing" or mode
    if not baselines[key] then
        local pa,sa,_,Sa=K.boot(1284,nil,mode); K.tour(Sa)
        baselines[key]={rows=K.dump(sa),copper=pa.colors.copper[1]}
    end
    sameRows(baselines[key].rows,K.dump(sb2),mode..": same widgets as without the saved theme")
    check(p.colors.copper[1]==baselines[key].copper,mode..": the palette is today's")
    whoLook(p,S,mode)
end

-- 3. Colours.
do
    -- The palette is written in place: a reference taken before the addon loads still holds the skin's colour after.
    local ref,roleRef
    local q=K.boot(1284,{theme="forever"},nil,nil,function(np) ref=np.colors; roleRef=np.colors.copper end)
    check(ref==q.colors and roleRef==q.colors.copper and colorIs(roleRef,"FFD100"),"the palette is written in place")
end
do
    local p,_,e=K.boot(1284,{theme="forever",interfaceColor="beige"})
    eq(p.db.interfaceColor,"beige","the saved colour is kept under the skin")
    check(colorIs(p.colors.background,"1C1A17") and colorIs(p.colors.copper,"FFD100"),"the skin palette is on, not the saved colour")
    p.SetInterfaceColor("graphite")
    eq(p.db.interfaceColor,"graphite","a click on a colour under the skin stores it")
    check(colorIs(p.colors.background,"1C1A17") and colorIs(p.colors.selectedRule,"FFD100"),"and changes no palette role")
    p.SetInterfaceColor("noSuchPreset")
    eq(p.db.interfaceColor,"default","an unknown colour is stored as the default")
    p.SetInterfaceColor("umber")
    -- Back to the WhoWho theme: the same save, with the theme removed.
    local saved=copy(e.WhowhoPreviewDB); saved.theme=nil
    local q=K.boot(1284,saved)
    eq(q.db.interfaceColor,"umber","the colour survives a round trip")
    check(colorIs(q.colors.background,"1A1714") and not q.ForeverSkin.active(),"and is applied again without the skin")
end
-- A saved colour changes nothing under the skin, not even roles only the presets set (the skin starts before the colour is read).
do
    local plain,_,plainEnv=K.boot(1284,{theme="forever"})
    local tinted,_,tintedEnv=K.boot(1284,{theme="forever",interfaceColor="beige"})
    local roles=0
    for role,color in pairs(plain.colors) do
        roles=roles+1
        for i=1,4 do check(near(color[i],tinted.colors[role][i]),"role "..role.." is the same with a saved colour") end
    end
    check(roles>40,"every role was compared ("..roles..")")
    for _,world in ipairs({{plain,plainEnv},{tinted,tintedEnv}}) do
        local texture=world[2].UIParent:CreateTexture(nil,"BACKGROUND")
        world[1].TintMaterial(texture,{.5,.5,.5,1})
        eq(texture.desaturated,false,"a preset-dependent texture gets the default variant")
    end
end
do
    local _,_,e=K.boot(1284,{theme="forever"})
    local earned=e.WhowhoAchievementDB and e.WhowhoAchievementDB.regions[3].earned or {}
    check(earned["whowho.true-colors"],"the running theme alone awards True Colors")
end
-- Player tooltips look the same in both themes: the skin's online and delete colours stay out of them.
local function tooltipColors(saved)
    local prefs={leaderboardNoticeSeen=true}
    for key,value in pairs(saved or {}) do prefs[key]=value end
    local p,s,e=H.fresh(root,prefs,nil,{region=3,time=100})
    K.install(e)
    local guid,name="g1","Elodie Palemont"
    local callback,primary
    local lines={}
    e.Enum={TooltipDataType={Unit=2}}
    e.TooltipDataProcessor={AddTooltipPostCall=function(_,handler) callback=handler end}
    e.UnitExists=function(token) return token=="mouseover" end
    e.UnitIsPlayer=function() return true end
    e.InCombatLockdown=function() return false end
    e.C_Secrets={ShouldUnitIdentityBeSecret=function() return false end}
    e.GetUnitName=function() return name end
    e.UnitGUID=function() return guid end
    local tooltip=e.GameTooltip
    tooltip.IsForbidden=function() return false end
    tooltip.GetPrimaryTooltipData=function() return primary end
    tooltip.GetPrimaryTooltipInfo=function() end
    tooltip.IsAnchoringRestricted=function() return false end
    tooltip.IsAnchoringSecret=function() return false end
    local rim
    local slice={GetFrameLayoutType=function() return "TooltipDefaultLayout" end,GetFrameLevel=function() return 3 end,
        IsAnchoringRestricted=tooltip.IsAnchoringRestricted,IsAnchoringSecret=tooltip.IsAnchoringSecret}
    tooltip.NineSlice=slice
    tooltip.GetPrimaryTooltipInfo=function() return {getterName="GetWorldCursor",tooltipData=primary} end
    tooltip.HookScript=function() return true end
    tooltip.ClearHandlerInfo=function() end
    tooltip.AddLine=function(self,label,r,g,b) lines[#lines+1]={label,r,g,b}; callback(self,primary) end
    e.hooksecurefunc=function() end
    s:event("ADDON_LOADED","WhoWho")
    e.NineSliceUtil={ApplyLayoutByName=function(frame)
        rim=frame; frame.Center=frame:CreateTexture()
        for _,piece in ipairs({"TopLeftCorner","TopRightCorner","BottomLeftCorner","BottomRightCorner","TopEdge","BottomEdge","LeftEdge","RightEdge"}) do
            frame[piece]=frame:CreateTexture(); frame[piece]:SetAtlas("Tooltip-"..piece)
        end
    end}
    p.manual.playerTooltip.install()
    local store=p.manual.store
    assert(store.add({fullName=name,membership="friend",identityState="resolved",region=3,guid="g1"},100))
    assert(store.add({fullName="Alden Vale",membership="blacklist",identityState="resolved",region=3,guid="g2",reasonIds={"griefing"}},100))
    local function line(who)
        guid=who; lines={}; primary={guid=who}
        callback(tooltip,primary)
        local c=assert(rim and rim:IsShown() and rim.TopEdge.vertexColor,"the tooltip border shows")
        lines[1][5],lines[1][6],lines[1][7]=c[1],c[2],c[3]
        return lines[1]
    end
    local friend,blacklist=line("g1"),line("g2")
    assert(friend and blacklist and friend[1]=="Friend")
    return p,{table.unpack(friend,2,7)},{table.unpack(blacklist,2,7)}
end
do
    local _,friendA,blackA=tooltipColors(nil)
    local p,friendB,blackB=tooltipColors({theme="forever"})
    check(p.ForeverSkin.active(),"the tooltip run has the skin")
    for i=1,6 do
        check(near(friendA[i],friendB[i]) and near(blackA[i],blackB[i]),"tooltip line and border colours are the same in both themes")
    end
    check(colorIs(friendB,"B7D58D") and colorIs(blackB,"C98279"),"and are the ones the tooltip always had")
    check(colorIs(p.colors.online,"5FE04A") and colorIs(p.colors.deleteGlyph,"E06A52"),"while the skin's own online and delete colours differ")
end

-- The footer warning after Who, and a note of hidden characters, under the skin.
do
    local p,_,_,S=K.boot(1284,{theme="forever"})
    local function pick(section,name)
        S.SetSection(section)
        for _,record in ipairs(S.records) do if record.fullName==name then S.revealSaved=true; S.Select(record) end end
        assert(S.selected and S.selected.fullName==name,name)
    end
    assert(p.manual.save(nil,"friend","Fay North","\226\128\139"))
    pick("friend","Fay North")
    check(S.detail.emptyNote:IsShown() and S.addNote:IsShown() and not S.detail.noteView:IsShown() and S.detail.noteCount:GetText()=="",
        "a note of hidden characters shows the empty note box")
    check(colorIs(S.detail.emptyNote.textColor,"BCAA90") and S.addNote.skinArt~=nil,"in the skin's look")
    assert(p.manual.save(nil,"blacklist","Vera Stone","",nil,{"other"}))
    local notify,record
    p.manual.whoLookup.requestBlacklist=function(r,n) record,notify=r,n; return "Checking Who\226\128\166" end
    pick("blacklist","Vera Stone"); S.checkStatus:Click()
    notify(record,"Class found, but not saved.")
    check(S.footer:GetText()=="Class found, but not saved." and colorIs(S.footer.textColor,"FF8A4C"),"the footer warns in the skin's warning colour ("..tostring(S.footer:GetText())..")")
end

-- 4. Same layout: both themes, every page, three widths, two languages. The written exceptions are the only differences.
local used={}
for _,width in ipairs({1284,1054,724}) do
    for _,language in ipairs({"enUS","frFR","deDE"}) do
        local tag=width.." "..language
        local pa,sa,_,Sa=K.boot(width,nil,nil,language)
        pa.Achievements.report({kind="palette",region=3}) -- the theme earns True Colors at load: both pages show it
        K.tour(Sa)
        local pb,sb,_,Sb=K.boot(width,{theme="forever"},nil,language); K.tour(Sb)
        check(not pa.ForeverSkin.active() and pb.ForeverSkin.active(),tag..": one run per theme")
        local function window(node) return node.parent and node.parent.name=="WhowhoPreviewWindow" end
        -- Under the skin the Colors row takes no room: the rows below it sit 34 px higher, and the scroll content is 34 px shorter.
        local colors={[Sa.colorsTitle]=true}
        for _,swatch in pairs(Sa.interfaceColorChoices) do colors[swatch]=true end
        local function inColors(node)
            while node do
                if colors[node] then return true end
                node=node.parent
            end
        end
        local function movedBy(list,other,delta)
            if type(list)~="table" or type(other)~="table" or #list~=#other then return false end
            for i,point in ipairs(list) do
                if #point~=#other[i] then return false end
                for j,value in ipairs(point) do
                    local twin=other[i][j]
                    if value~=twin and not (j==#point and type(value)=="number" and type(twin)=="number" and twin-value==delta) then return false end
                end
            end
            return true
        end
        -- A card pane (Friends, Encounters, groups, Settings side) puts its name in a band: what stands under it moves down by
        -- up to 20 px (only a point's y differs; it is negative), a view starts up to 14 px higher, and boxes get as much shorter.
        local function inCard(twin)
            while twin do
                if twin.skinCard then return true end
                twin=twin.parent
            end
        end
        local function yMoved(list,other,low,high)
            if type(list)~="table" or type(other)~="table" or #list~=#other then return false end
            for i,point in ipairs(list) do
                if #point~=#other[i] then return false end
                for j,value in ipairs(point) do
                    local twin=other[i][j]
                    if j==#point and type(value)=="number" and type(twin)=="number" then
                        if twin-value<low or twin-value>high then return false end
                    -- The same kind of widget stands for the anchor: the twins are objects of two worlds.
                    elseif value~=twin and not (type(value)=="table" and type(twin)=="table" and value.kind==twin.kind) then return false end
                end
            end
            return true
        end
        -- The achievement page puts 2 px under each card (rows and placeholders): what lies below one moves down by 2 per card above it.
        local function cardsAbove(y)
            local n=0
            for _,child in ipairs(Sa.achievements.content.children) do
                if child:IsShown() and not child.hit then
                    local point=child.points[#child.points]
                    if child.entry or child.line then if -point[3]<y then n=n+1 end end
                end
            end
            return n
        end
        local function inAlert(twin)
            while twin do
                if twin.skinBody then return true end
                twin=twin.parent
            end
        end
        local holds={}
        local function holdsAlert(twin)
            if holds[twin]==nil then
                holds[twin]=twin.skinBody~=nil
                for _,child in ipairs(twin.children or {}) do if holdsAlert(child) then holds[twin]=true end end
            end
            return holds[twin]
        end
        local function isChoice(button)
            for _,options in pairs(Sa.filterChoices) do for _,choice in pairs(options) do if choice==button then return true end end end
        end
        -- Settings cells (toggle and choice rows): 1 unit more above and below the text, so 2 higher; the rows under a cell sit 2 lower
        -- (34 less where Colors is hidden), the text and the box 1 lower in their cell (skin_cells_spec measures every page).
        local cells,containers,cellList={},{},{}
        for _,node in ipairs(sa.nodes) do
            local up=node.parent
            while up and up~=Sa.settings do up=up.parent end
            -- Only the Settings pane: the editor's checkbox has a box too.
            if up and node.box and node.parent and (node.kind=="CheckButton" or node.kind=="Frame") and not node.skinOwn then
                cells[node]=true; containers[node.parent]=true; cellList[#cellList+1]=node
            end
        end
        local colorsBox=Sa.colorsTitle.parent
        local function cellsAbove(box,y)
            local n=0
            for _,cell in ipairs(cellList) do if cell.parent==box and -cell.points[#cell.points][#cell.points[#cell.points]]<y then n=n+1 end end
            return n
        end
        local function cellCount(box)
            local n=0
            for _,cell in ipairs(cellList) do if cell.parent==box then n=n+1 end end
            return n
        end
        local function cellShift(node,twin,field)
            if field=="height" and cells[node] then return twin.height-node.height==2 end
            if field=="height" and containers[node] then return twin.height-node.height==2*cellCount(node)-(node==colorsBox and 34 or 0) end
            if field~="points" or type(node.points)~="table" or #node.points~=1 or #twin.points~=1 then return false end
            local box=node.parent
            if cells[box] then return (node.kind=="FontString" or box.box==node) and yMoved(node.points,twin.points,-1,-1) end
            if not containers[box] then return false end
            local y=-node.points[1][#node.points[1]]
            local n=cellsAbove(box,y)
            local d=(box==colorsBox and y>-Sa.colorsTitle.points[1][#Sa.colorsTitle.points[1]] and 34 or 0)-2*n
            return n>0 and yMoved(node.points,twin.points,d,d)
        end
        local function allowed(node,field,twin)
            local function note(reason) used[reason]=true; return true end
            if cellShift(node,twin,field) then return note("settings cells: 1 unit more above and below the text") end
            local achievements=Sa.achievements
            if node==achievements.content and field=="height" then
                local last=0
                for _,child in ipairs(achievements.content.children) do
                    if child:IsShown() and not child.hit and (child.entry or child.line) then last=last+1 end
                end
                if twin.height-node.height==2*last then return note("achievements: 2 px under each card") end
            end
            if node.parent==achievements.content and field=="points" and #node.points==1 and #twin.points==1 then
                local y=-node.points[1][3]
                if node.points[1][2]==twin.points[1][2] and node.points[1][3]-twin.points[1][3]==2*cardsAbove(y) and cardsAbove(y)>0 then
                    return note("achievements: 2 px under each card")
                end
            end
            -- An achievement row: the title and status stand in the band, the rule line beside the bar; nothing else of the row moves.
            if twin.kind=="FontString" and twin.parent and twin.parent.skinRow and twin.parent.entry and (field=="points" or field=="width" or field=="height") then
                return note("achievement row: text in the band and beside the bar")
            end
            if inCard(twin) then
                if field=="points" and yMoved(node.points,twin.points,-20,14) then return note("card pane: text under the band") end
                if field=="height" and math.abs(node.height-twin.height)<=20 then return note("card pane: views and boxes under the band") end
            end
            if inColors(node) then return note("Colors row: hidden under the skin") end
            -- The Blacklist alert has a new height, caption and text places (milestone 5); its samples in Settings follow.
            if inAlert(twin) and (field=="points" or field=="width" or field=="height" or field=="justifyH") then return note("alert sample: new size and text places") end
            -- What holds a sample grows or shrinks with it: the preview box and the scroll content of the Alerts page.
            if field=="height" and node.kind=="Frame" and math.abs(twin.height-node.height)<=30 and holdsAlert(twin) then return note("alert sample: its box and page follow its height") end
            -- The game's diamond is 20x19; the WhoWho handle is 10x16.
            if node.kind=="Texture" and node.parent and node.parent.kind=="Slider" and node.parent.thumb==node and (field=="width" or field=="height") then
                return note("slider thumb: the game's 20x19 diamond")
            end
            if node.parent and node.parent.thumb==node and (field=="height" or field=="points") then return note("scroll thumb: follows the shorter content") end
            if field=="height" and node.height-twin.height==34 then return note("rows below Colors: 34 px higher") end
            if field=="points" and movedBy(node.points,twin.points,34) then return note("rows below Colors: 34 px higher") end
            -- The title bar is the only title: the panes start 50 px higher, the footer too, the window is 50 px shorter, the menu 12 px lower.
            if node==Sa.window and field=="height" and node.height-twin.height==50 then return note("window: 50 px shorter") end
            if node.parent==Sa.window and field=="points" and movedBy(node.points,twin.points,50) then return note("pane tops and footer: 50 px higher") end
            if node.parent==Sa.navFrame and field=="points" and movedBy(node.points,twin.points,-12) then return note("menu: 12 px lower") end
            if field=="height" and twin.height==20 and node.height==0 and (node==Sa.columnRole or node==Sa.columnPresence) then return note("column labels: 20 px, centred") end
            if node.kind=="FontString" and window(node) and node.text=="WhoWho" and field=="shown" then return note("brand: hidden, the title bar says it") end
            if node==Sa.closeButton and (field=="width" or field=="height" or field=="points") then return note("close button: 24 px in the corner") end
            if node.kind=="Texture" and field=="points" and tostring(node.texture):find("LedgerCase",1,true) and window(node) then return note("Case: tiled inside the frame") end
            if field=="points" and node.kind=="FontString" and node.parent and node.parent.underline and node.parent.label==node then return note("tab label: at the bottom of the tab") end
            -- A choice of the filter menu: the text stands after the radio, from 24 to 2 before the edge (skin_controls_spec measures it).
            if field=="points" and node.kind=="FontString" and node.parent and isChoice(node.parent) then return note("filter choice: text after the radio") end
            -- Today's drawing hides the press edge with SetShown; the skin never draws it and leaves it at alpha 0.
            if field=="shown" and node.kind=="Texture" and node.parent and node.parent.pressEdge==node then return note("press edge: alpha 0 instead of hidden") end
            if field=="points" then
                for _,row in ipairs(Sa.rows) do
                    if row.background==node then return note("row background: reaches the row's bottom") end
                    -- 9 and 32 under the top become 8 and 29: centred in the full plate (skin_cells_spec measures it).
                    if row.name==node and movedBy(node.points,twin.points,1) then return note("roster row: name 1 px higher") end
                    if (row.note==node or row.suffix==node) and movedBy(node.points,twin.points,3) then return note("roster row: second line 3 px higher") end
                end
            end
            return false
        end
        sameRows(K.dump(sa,function(node) return node.kind=="Texture" and window(node) and tostring(node.texture):find("MascotBadge",1,true) end),K.dump(sb),tag..": same layout",allowed)
        atlasesListed(sb,tag)
        -- Geometry: the menu clears the mascot's ring, the badge sits between menu and ring art, the footer lies under the panes.
        do
            local w=Sb.window
            local D=pb.LayoutMetrics
            local navX,navY=topLeft(Sb.navFrame)
            for key,button in pairs(Sb.nav) do
                local bx,by=topLeft(button)
                local x0,y0=navX+bx,navY+by
                local x1,y1=x0+button:GetWidth(),y0+button:GetHeight()
                local dx,dy=math.max(x0-25,0,25-x1),math.max(y0-23,0,23-y1)
                check(math.sqrt(dx*dx+dy*dy)>=31,tag..": the "..key.." menu button stays clear of the ring")
            end
            local front,badge
            for _,child in ipairs(w.children) do if child.skinOwn and child.nineSlice then front=child end end
            for _,child in ipairs(front.children) do if tostring(child.texture):find("MascotBadge",1,true) then badge=child end end
            check(badge and badge.layer=="ARTWORK" and front.TopLeftCorner.layer=="OVERLAY","the badge is below the ring art on the same frame")
            for _,button in pairs(Sb.nav) do check(front.level>button:GetFrameLevel(),tag..": the badge frame is above the menu") end
            for _,label in ipairs({Sb.footer,Sb.refreshStatus}) do
                local _,y=topLeft(label)
                check(y>=D.headerHeight+D.paneHeight and y<D.windowHeight,tag..": footer line inside the window, under the panes ("..y..")")
            end
            -- "WhoWho" shows once in the frame: the title.
            local bar
            for _,child in ipairs(front.children) do if child.skinOwn and child.kind=="Frame" then bar=child end end
            local seen=0
            for _,frame in ipairs({w,front,bar}) do
                for _,child in ipairs(frame.children) do if child.kind=="FontString" and child.text=="WhoWho" and child:IsVisible() then seen=seen+1 end end
            end
            eq(seen,1,tag..": WhoWho shows once in the window frame")
            -- Friends list: the four column labels are centred on the sort button.
            Sb.SetSection("friend")
            local _,sortTop=topLeft(Sb.sortButton)
            for _,label in ipairs({Sb.columnRole,Sb.columnPresence}) do
                local _,top=topLeft(label)
                check(label.height==20 and label.justifyV=="MIDDLE" and top+10==sortTop+Sb.sortButton:GetHeight()/2,tag..": a column label is centred on the sort button ("..top.."/"..sortTop..")")
            end
        end
        -- The title strip is one plain piece over the client's 128 px tile, under the title and the close button.
        do
            local w,front,bar=Sb.window
            for _,child in ipairs(w.children) do if child.skinOwn and child.nineSlice then front=child end end
            for _,child in ipairs(front.children) do if child.skinOwn and child.kind=="Frame" then bar=child end end
            local strips={}
            for _,child in ipairs(bar.children) do if child.kind=="Texture" then strips[#strips+1]=child end end
            eq(#strips,1,tag..": one strip")
            local strip=strips[1]
            local one,two=strip.points[1],strip.points[2]
            check(#strip.points==2 and one[1]=="TOPLEFT" and one[2]==w and one[3]=="TOPLEFT" and one[4]==56 and one[5]==-3
                and two[1]=="BOTTOMRIGHT" and two[2]==w and two[3]=="TOPRIGHT" and two[4]==-5 and two[5]==-18,tag..": the strip's anchors")
            check(colorIs(strip.color,"21130B") and strip.color[4]==1 and strip.layer=="BACKGROUND",tag..": the strip is a plain dark fill")
            check(bar.level==front.level+1 and Sb.closeButton.level>bar.level,tag..": above the frame art, below the close button")
            check(bar.EnableMouseArgs[1]==false and front.EnableMouseArgs[1]==false,tag..": the bar takes no mouse")
            local title
            for _,child in ipairs(bar.children) do if child.kind=="FontString" and child.text=="WhoWho" then title=child end end
            check(title and title.layer=="OVERLAY" and title.skinOwn,tag..": the title sits on the strip")
        end
        -- Every switch of the tour has a track whose margins fit its height.
        local switches=0
        for _,node in ipairs(sb.nodes) do
            if node.kind=="Frame" and node.buttons then
                for _,child in ipairs(node.children) do
                    if child.skinOwn and child.atlas=="common-dropdown-bg" then
                        switches=switches+1
                        check(child.sliceMargins[2]+child.sliceMargins[4]<=node:GetHeight(),tag..": track margins fit a "..node:GetHeight().." px switch")
                    end
                end
            end
        end
        check(switches>=2,tag..": the tour met the Encounters and Settings switches ("..switches..")")
        -- 5. No text of ours: the client font on every label that has one, but the preload labels.
        for _,node in ipairs(sb.nodes) do
            if node.kind=="FontString" and node.fontStyle and node.parent~=pb.fontPreload then
                check(not tostring(node.fontStyle[1]):find("NotoSans",1,true) and not tostring(node.fontStyle[1]):find("Gelasio",1,true),
                    tag..": no label of ours uses our fonts ("..tostring(node.text)..")")
            end
        end
    end
end
for _,reason in ipairs({"window: 50 px shorter","pane tops and footer: 50 px higher","menu: 12 px lower","column labels: 20 px, centred","brand: hidden, the title bar says it","close button: 24 px in the corner",
    "Case: tiled inside the frame","row background: reaches the row's bottom","roster row: name 1 px higher","roster row: second line 3 px higher","press edge: alpha 0 instead of hidden","tab label: at the bottom of the tab","filter choice: text after the radio","Colors row: hidden under the skin","rows below Colors: 34 px higher","scroll thumb: follows the shorter content","slider thumb: the game's 20x19 diamond",
    "card pane: text under the band","card pane: views and boxes under the band","achievement row: text in the band and beside the bar",
    "achievements: 2 px under each card","settings cells: 1 unit more above and below the text"}) do
    check(used[reason],"exception still needed: "..reason)
end

-- 6. Buttons and the other painters, in one skinned window.
local p,s,e,S=K.boot(1284,{theme="forever"})
local U=e.UIParent
local C=p.colors
local function piece(b,key) return b.skinArt and b.skinArt[key] end
local function refresh(b,hovered,pressed) b.hovered,b.pressed=hovered,pressed; p.UpdateButton(b) end
local function blend(t) return t.SetBlendModeArgs and t.SetBlendModeArgs[1] end
local function originalsHidden(b)
    for _,key in ipairs({"skin","pressEdge","flatFill","fill","background"}) do
        if b[key] then check(hidden(b[key]),"original "..key.." is hidden") end
    end
    for _,list in ipairs({b.flatEdge or {},b.edges or {}}) do for _,t in ipairs(list) do check(hidden(t),"original edge is hidden") end end
end
-- Red: the main button, three slices (Delete and Clear list: skin_danger_spec).
do
    local b=p.Button(U,"Save",120,32); p.RoundButton(b,true)
    local left,center,right=piece(b,"redLeft"),piece(b,"redCenter"),piece(b,"redRight")
    eq(left.atlas,"128-RedButton-Left","red left"); eq(center.atlas,"_128-RedButton-Center","red center"); eq(right.atlas,"128-RedButton-Right","red right")
    check(piece(b,"redLight")==nil or not piece(b,"redLight").shown,"no highlight at rest")
    check(colorIs(b.label.textColor,"FFD100"),"red label is the heading colour")
    originalsHidden(b)
    refresh(b,true,false)
    local light=piece(b,"redLight")
    check(light.shown and light.atlas=="128-RedButton-Highlight" and blend(light)=="ADD","hover adds the highlight")
    refresh(b,true,true)
    eq(left.atlas,"128-RedButton-Left-Pressed","red pressed left"); eq(right.atlas,"128-RedButton-Right-Pressed","red pressed right")
    p.SetEnabled(b,false)
    eq(center.atlas,"_128-RedButton-Center-Disabled","red disabled center")
    check(colorIs(b.label.textColor,"7F7262"),"disabled ink")
    check(not piece(b,"redLight").shown,"no highlight when disabled")
end
do
    local wide=p.Button(U,"Save",200,32); p.RoundButton(wide,true)
    local left,right=piece(wide,"redLeft"),piece(wide,"redRight")
    check(near(left:GetWidth(),28.5) and near(right:GetWidth(),73),"ends scale with the height (32/128)")
    check(left.texCoord[2]==1 and right.texCoord[1]==0,"nothing is cropped on a wide button")
    local narrow=p.Button(U,"x",40,32); p.RoundButton(narrow,true)
    local nl,nr=piece(narrow,"redLeft"),piece(narrow,"redRight")
    check(nl:GetWidth()+nr:GetWidth()<=narrow:GetWidth()+1e-6,"ends never exceed a narrow button ("..nl:GetWidth().."+"..nr:GetWidth().." in "..narrow:GetWidth()..")")
    check(nl.texCoord[2]<1 or nr.texCoord[1]>0,"a narrow button crops an end")
    narrow:SetWidth(60); narrow.scripts.OnSizeChanged(narrow,60,32)
    check(near(nl:GetWidth(),28.5) and near(nr:GetWidth(),31.5),"after a width change the crop follows (right takes it all)")
    check(near(nr.texCoord[1],1-31.5/73) and nr.texCoord[2]==1 and nl.texCoord[2]==1,"with the matching texture coordinates")
    narrow:SetWidth(30); narrow.scripts.OnSizeChanged(narrow,30,32)
    check(nl:GetWidth()+nr:GetWidth()<=30+1e-6 and nl:GetWidth()>=0 and nr:GetWidth()>=0,"a very narrow button still fits")
    narrow:SetWidth(300); narrow.scripts.OnSizeChanged(narrow,300,32)
    check(nl.texCoord[2]==1 and nr.texCoord[1]==0,"and a width that grows uncrops")
end
-- Tertiary plate: quiet rounded and the default style.
for _,kind in ipairs({"quiet","default"}) do
    local b=p.Button(U,"Cancel",100,32)
    if kind=="quiet" then p.RoundButton(b) end
    local plate=piece(b,"plate")
    eq(plate.atlas,"common-button-tertiary-normal",kind.." plate")
    check(plate.sliceMargins==nil and plate.shown,kind..": the atlas slices itself")
    originalsHidden(b)
    check(colorIs(b.label.textColor,"FFD100"),kind.." ink")
    refresh(b,true,false); eq(plate.atlas,"common-button-tertiary-hover",kind.." hover")
    refresh(b,true,true); eq(plate.atlas,"common-button-tertiary-pressed",kind.." pressed")
    p.SetEnabled(b,false); eq(plate.atlas,"common-button-tertiary-disabled",kind.." disabled")
    check(colorIs(b.label.textColor,"7F7262"),kind.." disabled ink")
end
-- Square plate: pager buttons and bordered icon buttons, with margins since the atlas has no slice data.
do
    local pager=p.Pager(U,function() end,function() return false end)
    pager:SetPage(2,3)
    for _,b in ipairs({pager.prev,p.BorderedIconButton(U,"Copy",30,"copy",16)}) do
        local plate=piece(b,"plate")
        eq(plate.atlas,"common-button-square-gray-up","square plate")
        local function placed(texture)
            local one,two=texture.points[1],texture.points[2]
            return #texture.points==2 and one[1]=="TOPLEFT" and one[2]==b and one[3]=="TOPLEFT" and one[4]==-5 and one[5]==5
                and two[1]=="BOTTOMRIGHT" and two[2]==b and two[3]=="BOTTOMRIGHT" and two[4]==5 and two[5]==-5
        end
        local width,height=b:GetWidth(),b:GetHeight()
        check(plate.sliceMargins==nil and placed(plate),"square: unsliced, 5 px past the button on each side")
        originalsHidden(b)
        refresh(b,true,true); eq(plate.atlas,"common-button-square-gray-down","square pressed")
        check(plate.sliceMargins==nil and placed(plate) and b:GetWidth()==width and b:GetHeight()==height,"square pressed: same place, button size unchanged")
        refresh(b,false,false); check(plate.SetAlphaArgs[1]==1,"square at full strength")
        p.SetEnabled(b,false); check(plate.SetAlphaArgs[1]==.5,"square disabled at half")
        check(plate.sliceMargins==nil and placed(plate) and b:GetWidth()==width and b:GetHeight()==height,"square disabled: same place, button size unchanged")
        check(colorIs(b.icon.vertexColor,"7F7262"),"square disabled icon ink")
    end
end
-- A second paint shows every piece again; a disabled button draws neither hover nor pressed.
do
    local red=p.Button(U,"Save",120,32); p.RoundButton(red,true)
    refresh(red,false,false); refresh(red,false,false)
    for _,key in ipairs({"redLeft","redCenter","redRight"}) do check(piece(red,key).shown,key.." is shown after a second paint") end
    red:Disable(); red.hovered,red.pressed=true,true; p.UpdateButton(red)
    eq(piece(red,"redLeft").atlas,"128-RedButton-Left-Disabled","a disabled red button ignores pressed")
    check(not (piece(red,"redLight") and piece(red,"redLight").shown),"and draws no highlight")
    local quiet=p.Button(U,"Cancel",100,32); p.RoundButton(quiet)
    quiet:Disable(); quiet.hovered,quiet.pressed=true,true; p.UpdateButton(quiet)
    eq(piece(quiet,"plate").atlas,"common-button-tertiary-disabled","a disabled quiet button shows the disabled art")
    local square=p.BorderedIconButton(U,"Copy",30,"copy",16)
    square:Disable(); square.hovered,square.pressed=true,true; p.UpdateButton(square)
    eq(piece(square,"plate").atlas,"common-button-square-gray-up","a disabled square button is not pressed")
    local wash=p.Button(U,"x",30,30,nil,"action")
    refresh(wash,false,false); refresh(wash,false,false)
    check(piece(wash,"wash").shown,"the wash is shown after a second paint")
    wash:Disable(); wash.hovered=true; p.UpdateButton(wash)
    eq(piece(wash,"wash").color[4],0,"a disabled icon button has no wash")
    local close=S.closeButton
    refresh(close,false,false); refresh(close,false,false)
    check(piece(close,"face").shown,"the close face is shown after a second paint")
    close:Disable(); close.hovered,close.pressed=true,true; p.UpdateButton(close)
    eq(piece(close,"face").atlas,"RedButton-Exit","a disabled close button is not pressed")
    check(not (piece(close,"light") and piece(close,"light").shown),"and has no highlight")
    close:Enable(); refresh(close,false,false)
end
-- The editor's role and reason rows show no plate and no glow behind the text, at rest, on hover and after leaving or hiding.
do
    S.SetSection("blacklist"); S.addButton:Click()
    local form=S.editor.controls
    local role
    for _,button in pairs(form.roleOptions) do role=button; break end
    local function bare(row,tag)
        for _,key in ipairs({"plate","over"}) do check(not (piece(row,key) and piece(row,key).shown),tag..": no "..key) end
    end
    for name,row in pairs({role=role,reason=form.reasonOptions.other,guild=form.guildShare}) do
        for _,chosenRow in ipairs({false,true}) do
            for _,leave in ipairs({"OnLeave","OnHide"}) do
                local tag=name..(chosenRow and " chosen" or "").." "..leave
                p.SetChoice(row,chosenRow)
                bare(row,tag.." at rest")
                row.scripts.OnEnter(row)
                bare(row,tag.." on hover")
                row.scripts[leave](row)
                bare(row,tag.." after leaving")
            end
        end
        check(row.skinChoice and row.skinPieces and hidden(row.box.fill) and hidden(row.box.edge) and hidden(row.mark),name..": the box draws the game's art")
    end
    check(S.automaticNameplates.kind=="CheckButton" and S.automaticNameplates.skinPieces~=nil and S.automaticNameplates.skinRowGlow~=nil,"a Settings row has its plate and its box art")
    S.editor.Hide(); S.SetSection("friend")
end
-- Slice margins: a plate that became a square icon button keeps none, a sliced one keeps its own through repaints.
do
    local b=p.Button(U,"Row",120,34,nil,"row")
    local plate=piece(b,"plate")
    check(plate.sliceMargins and plate.sliceMargins[1]==14,"a row plate is sliced by margins")
    for _=1,4 do refresh(b,true,false); refresh(b,false,false) end
    check(plate.sliceMargins and plate.sliceMargins[1]==14 and plate.sliceMargins[2]==10 and plate.sliceMargins[3]==14 and plate.sliceMargins[4]==10,"and keeps them after several repaints")
    b.edges={}
    refresh(b,false,false)
    eq(plate.atlas,"common-button-square-gray-up","the same button turned into a square icon button")
    check(plate.sliceMargins==nil,"has no margins left from the first paint")
end
-- A switch: the chosen side has the selected plate, the track is one atlas.
do
    local sw=p.CreateViewSwitch(U,function() end,{{"a","A"},{"b","B"}})
    local a,b=sw.buttons.a,sw.buttons.b
    check(piece(a,"plate").shown and piece(a,"plate").atlas=="Legacy-Challenge-Left-Sub-Tab-selected","the first side is chosen")
    check(not piece(b,"plate") or not piece(b,"plate").shown,"the other side has no plate")
    check(colorIs(a.label.textColor,"FFFFFF") and colorIs(b.label.textColor,"FFD100"),"chosen text is white, the other heading")
    sw:Paint("b")
    check(piece(b,"plate").shown and not piece(a,"plate").shown,"choosing moves the plate")
    check(colorIs(b.label.textColor,"FFFFFF") and colorIs(a.label.textColor,"FFD100"),"and the text colours")
    local track
    for _,child in ipairs(sw.children) do if child.skinOwn and child.atlas=="common-dropdown-bg" then track=child end end
    check(track and track.sliceMargins and track.sliceMargins[1]==12 and track.sliceMargins[4]==12,"the track has margins 12")
    local one,two=track.points[1],track.points[2]
    check(#track.points==2 and one[1]=="TOPLEFT" and one[2]==sw and one[3]=="TOPLEFT" and one[4]==-7 and one[5]==4
        and two[1]=="BOTTOMRIGHT" and two[2]==sw and two[3]=="BOTTOMRIGHT" and two[4]==7 and two[5]==-7,"the track reaches 7 px past the sides, 4 past the top and 7 below (skin_segments_spec has the rest)")
    check(track.sliceMargins[2]+track.sliceMargins[4]<=sw:GetHeight()+14,"and its margins fit its larger height")
    originalsHidden({background=nil})
    for _,child in ipairs(sw.children) do
        if child.kind=="Texture" and tostring(child.texture):find("Ledger",1,true) then check(hidden(child) or child.skinOwn,"switch base and ring are hidden") end
    end
end
-- Icon-only action buttons: no plate, a hover wash.
do
    local b=p.Button(U,"x",30,30,nil,"action")
    check(piece(b,"plate")==nil,"no plate on an icon-only button")
    check(piece(b,"wash").color[4]==0,"no wash at rest")
    refresh(b,true,false)
    check(near(piece(b,"wash").color[4],.12) and colorIs(piece(b,"wash").color,"FFD100")==false and piece(b,"wash").color[1]==1,"a gold wash on hover")
    originalsHidden(b)
end
-- List rows and menu buttons: a plate over the background, a glow on hover.
for _,style in ipairs({"row","nav"}) do
    local b=p.Button(U,"Row",200,34,nil,style)
    local plate=piece(b,"plate")
    check(plate.atlas=="Legacy-Challenge-Left-Sub-Tab" and plate.allPoints==b.background,style.." plain plate over the background")
    check(plate.sliceMargins and plate.sliceMargins[1]==14 and plate.sliceMargins[2]==10,style.." margins 14,10,14,10")
    originalsHidden(b)
    refresh(b,true,false)
    local glow=piece(b,"over")
    check(glow.shown and glow.atlas=="Legacy-Challenge-Left-Sub-Tab-selected" and blend(glow)=="ADD" and glow.SetAlphaArgs[1]==.35,style.." hover glow")
    b.selected=true; refresh(b,true,false)
    eq(plate.atlas,"Legacy-Challenge-Left-Sub-Tab-selected",style.." selected plate")
    check(not glow.shown,style.." no glow on the selected one")
    b.selected=false; p.SetEnabled(b,false)
    check(plate.atlas=="Legacy-Challenge-Left-Sub-Tab" and not glow.shown,style.." disabled keeps the plain plate")
end
-- Tabs: the game's small outline pieces at the bottom of the unchanged button; no fill of ours.
do
    local b=p.TextTab(U,"Tab",40,function() end)
    local width,height=b:GetWidth(),b:GetHeight()
    local left,middle,right=piece(b,"tabLeft"),piece(b,"tabMiddle"),piece(b,"tabRight")
    check(left.atlas=="Options_Tab_Left" and middle.atlas=="Options_Tab_Middle" and right.atlas=="Options_Tab_Right","an idle tab uses the plain outline")
    check(left.useAtlasSize==true and middle.useAtlasSize==true and right.useAtlasSize==true and left.width==0 and right.width==0,"sized by the atlases, never by us")
    check(left.points[1][1]=="BOTTOMLEFT" and left.points[1][2]==b and right.points[1][1]=="BOTTOMRIGHT" and right.points[1][2]==b,"ends at the bottom corners")
    check(middle.points[1][2]==left and middle.points[1][3]=="TOPRIGHT" and middle.points[2][2]==right and middle.points[2][3]=="TOPLEFT","the middle stretches between them")
    check(left.shown and middle.shown and right.shown and not (piece(b,"plate") and piece(b,"plate").shown),"drawn, with no plate")
    check(hidden(b.background) and hidden(b.underline) and b.underline.shown==false and b.tabSelected==false,"our background and underline stay out")
    local at=b.label.points[#b.label.points]
    check(at[1]=="BOTTOM" and at[2]==b and at[3]=="BOTTOM" and at[4]==0 and at[5]==5,"label 5 above the bottom when idle")
    check(b.label.fontStyle[2]==12 and b.label.fontStyle[3]=="","at size 12, one weight")
    check(colorIs(b.label.textColor,"FFD100"),"heading when idle")
    refresh(b,true,false)
    check(left.atlas=="Options_Tab_Left" and colorIs(b.label.textColor,"FFFFFF"),"hover: same outline, white text")
    b.selected=true; refresh(b,false,false)
    check(left.atlas=="Options_Tab_Active_Left" and middle.atlas=="Options_Tab_Active_Middle" and right.atlas=="Options_Tab_Active_Right","a chosen tab uses the active outline")
    check(b.underline.shown==true and b.tabSelected==true and colorIs(b.label.textColor,"FFFFFF"),"the underline flag and the white text")
    at=b.label.points[#b.label.points]
    check(at[5]==6 and #b.label.points==1,"label 6 above the bottom when chosen, one anchor")
    check(b:GetWidth()==width and b:GetHeight()==height,"the click area is unchanged")
    b.selected=false; refresh(b,false,false)
    check(left.atlas=="Options_Tab_Left" and b.underline.shown==false,"and back")
end
-- The line under a tab strip, with the overhang each caller gives it.
do
    for _,overhang in ipairs({0,6}) do
        local frame=e.CreateFrame("Frame",nil,U)
        local rule=p.Rule(frame,6,100,6)
        p.Dress("tabRule",rule,overhang)
        check(hidden(rule),"the original rule is hidden")
        local line
        for _,child in ipairs(frame.children) do if child.skinOwn then line=child end end
        check(line and line.height==2 and colorIs(line.color,"634C2F") and line.dressed,"a 2 px bronze line (overhang "..overhang..")")
        check(line.points[1][1]=="TOPLEFT" and line.points[1][2]==rule and line.points[1][4]==-overhang and line.points[1][5]==0,"starts "..overhang.." before the rule")
        check(line.points[2][1]=="TOPRIGHT" and line.points[2][2]==rule and line.points[2][4]==overhang,"ends "..overhang.." after it")
    end
    -- Every page's tabs go through it: Settings, Encounters and both group pages.
    local seen={}
    for _,section in ipairs({"settings","encounters"}) do
        S.SetSection(section)
        for _,child in ipairs(S.window.children) do end
    end
    for _,node in ipairs(s.nodes) do
        if node.kind=="Texture" and node.skinOwn and node.height==2 and node.color and colorIs(node.color,"634C2F") then seen[#seen+1]=node end
    end
    check(#seen>=3+2,"Settings, Encounters and the group pages each have their line ("..#seen..")")
    -- Fit of the longest captions at size 12 with both caps (synthetic text metrics: the client has the last word).
    local tight=nil
    for _,node in ipairs(s.nodes) do
        if node.kind=="Button" and node.underline and node.label and node.label.text~="" then
            local text=node.label:GetUnboundedStringWidth()
            local caps=10+12
            local room=node:GetWidth()-caps-text
            if not tight or room<tight.room then tight={room=room,text=node.label.text} end
        end
    end
    print(("NOTE tab fit: least room %.1f px for '%s' (synthetic metrics)"):format(tight.room,tight.text))
end
-- The window's close button.
do
    local close=S.closeButton
    check(close:GetWidth()==24 and close:GetHeight()==24 and close.level==S.window:GetFrameLevel()+8,"close button is 24 px, above the frame")
    local point=close.points[#close.points]
    check(point[1]=="TOPRIGHT" and point[2]==S.window and point[3]=="TOPRIGHT" and point[4]==1 and point[5]==0,"in the corner")
    check(hidden(close.icon),"its icon is hidden")
    eq(piece(close,"face").atlas,"RedButton-Exit","close face")
    check(not piece(close,"light") or not piece(close,"light").shown,"no highlight at rest")
    refresh(close,true,false)
    check(piece(close,"light").shown and piece(close,"light").atlas=="RedButton-Highlight" and blend(piece(close,"light"))=="ADD","close highlight on hover")
    refresh(close,true,true); eq(piece(close,"face").atlas,"RedButton-exit-pressed","close pressed")
    refresh(close,false,false)
end
-- Nav labels.
do
    S.SetSection("friend")
    check(colorIs(S.nav.friend.label.textColor,"FFFFFF") and colorIs(S.nav.blacklist.label.textColor,"FFD100"),"the chosen nav label is white, the others heading")
end
-- Labels and fonts.
do
    local frame=e.CreateFrame("Frame",nil,U)
    local page=p.Label(frame,"Title","page")
    check(colorIs(page.textColor,"FFD100"),"page titles are heading")
    check(colorIs(p.Label(frame,"x","section").textColor,"FFD100") and colorIs(p.Label(frame,"x","record").textColor,"FFD100") and colorIs(p.Label(frame,"x","brand").textColor,"FFD100"),"section, record and brand too")
    check(colorIs(p.Label(frame,"x","section",C.teal).textColor,"B08850"),"another colour stays")
    check(colorIs(p.Label(frame,"x","column",C.muted).textColor,"E8CFA5"),"muted column titles are caption")
    check(colorIs(p.Label(frame,"x","column",C.text).textColor,"FFFFFF") and colorIs(p.Label(frame,"x","body").textColor,"FFFFFF"),"other roles keep their colour")
    check(page.fontStyle[1]=="SIMULATED_NATIVE_FONT" and page.fontStyle[2]==26 and page.fontStyle[3]=="","the client's font at the role's size, no flags")
    local pair=page.wwFonts
    check(pair and pair.yes=="SIMULATED_NATIVE_FONT" and pair.no==p.media.."NotoSans-Regular.ttf" and pair.size==26,"the page title follows the client's font and Noto Regular, never Gelasio")
    page:SetText("Тралл"); check(page.fontStyle[1]==p.media.."NotoSans-Regular.ttf" and page.fontStyle[2]==26,"Cyrillic text takes Noto Regular at the same size")
    page:SetText("Title"); check(page.fontStyle[1]=="SIMULATED_NATIVE_FONT" and page.fontStyle[2]==26 and page.wwFonts==pair,"Latin text again: the client's font, the same pair")
    check(page.shadowColor[4]==1 and page.shadowOffset[1]==1 and page.shadowOffset[2]==-1,"with the client's black shadow")
    local label=p.Label(frame,"Same text","body")
    local calls={}
    local set=getmetatable(label).__index.SetText
    label.SetText=function(self,...) calls[#calls+1]=(...); return set(self,...) end
    p.FontSize(label,20)
    check(#calls==2 and calls[1]=="" and calls[2]=="Same text" and label.text=="Same text","a font change redraws the text")
end
-- Surfaces.
do
    local w=S.window
    local function find(parent,test) for _,child in ipairs(parent.children) do if test(child) then return child end end end
    local rock=find(w,function(c) return c.texture=="Interface\\FrameGeneral\\UI-Background-Rock" end)
    check(rock and rock.dressed and rock.horizTile==true and rock.vertTile==true and rock.sliceMargins==nil,"Case is the tiled rock without slices")
    check(rock.points[1][1]=="TOPLEFT" and rock.points[1][4]==2 and rock.points[1][5]==-21 and rock.points[2][1]=="BOTTOMRIGHT" and rock.points[2][4]==-2 and rock.points[2][5]==2,"anchored inside the frame")
    local shade=find(w,function(c) return c.skinOwn and c.kind=="Texture" and c.color and c.color[4]==.45 end)
    check(shade and shade.layer=="BACKGROUND" and shade.color[1]==0 and shade.sublevel>0,"with a shade above it")
    local dim=find(S.scrim,function(c) return c.kind=="Texture" end)
    check(tostring(dim.texture):find("LedgerCase",1,true) and not dim.dressed,"the scrim keeps its own Case")
    local rim=find(w.children[1]==nil and w or w,function(c) return c.kind=="Frame" and c.children[1] and tostring(c.children[1].texture):find("LedgerRim",1,true) end)
    check(rim and hidden(rim.children[1]),"Rim is hidden")
    local rail=find(S.navFrame,function(c) return c.kind=="Texture" and tostring(c.texture):find("LedgerRail",1,true) end)
    check(rail and rail.dressed and colorIs(rail.color,"0E0A08") and rail.color[4]==.8,"Rail is a plain dark fill")
    check(S.detailsPaper.dressed and colorIs(S.detailsPaper.color,"1C140F") and S.detailsPaper.color[4]==.92,"Paper is a plain dark fill")
    local frame=e.CreateFrame("Frame",nil,U)
    local panel=p.Paint(frame,C.panel)
    check(panel.dressed and colorIs(panel.color,"120D0A") and panel.color[4]==.55,"a panel is a plain fill at .55")
    local raised=p.Paint(frame,C.raised)
    check(not raised.dressed and colorIs(raised.color,"201711") and raised.color[4]==1,"other fills stay as they are")
    local line=p.PaneEdge(frame,"RIGHT")
    check(hidden(line),"the pane edge line is hidden")
    local host=find(frame,function(c) return c.skinOwn and c.kind=="Frame" end)
    check(host and host.allPoints==frame and host.level==frame:GetFrameLevel()+2,"an own frame over the pane")
    local divider=host.children[1]
    check(divider.atlas=="Legacy-Tree-Frame-divider-Vertical" and divider.width==12 and divider.points[1][1]=="TOP" and divider.points[1][3]=="TOPRIGHT" and divider.points[2][1]=="BOTTOM" and divider.points[2][3]=="BOTTOMRIGHT","the divider is centred on the border")
    local band=p.SectionBand(frame)
    check(hidden(band.fill) and hidden(band.topEdge) and hidden(band.bottomEdge),"a section band hides its fill and edges")
    local plate=find(band,function(c) return c.skinOwn end)
    check(plate.atlas=="common-button-list-collapseExpand" and plate.allPoints==band and plate.sliceMargins[1]==12 and plate.sliceMargins[2]==10,"and has a plate")
    check(colorIs(band.caption.textColor,"FFD100") and colorIs(band.count.textColor,"E8CFA5"),"heading caption, caption count")
    local row=S.rows[1]
    check(hidden(row.rule) and hidden(row.leadingEdge),"a roster row hides its rule and leading edge")
    local last=row.background.points[#row.background.points]
    check(last[1]=="BOTTOMRIGHT" and (last[2] or 0)==0 and (last[3] or 0)==0,"its background reaches the row's bottom")
end
-- The window's own pieces.
do
    local w=S.window
    local front
    for _,child in ipairs(w.children) do if child.skinOwn and child.nineSlice then front=child end end
    check(front and front.nineSlice=="PortraitFrameTemplate" and front.allPoints==w and front.level==w:GetFrameLevel()+6 and front.EnableMouseArgs[1]==false,"the metal frame is an own frame over the window, without the mouse")
    local badge
    for _,child in ipairs(front.children) do if tostring(child.texture):find("MascotBadge",1,true) then badge=child end end
    local at=badge.points[#badge.points]
    check(badge.width==60 and badge.height==60 and at[1]=="CENTER" and at[3]=="TOPLEFT" and at[4]==25 and at[5]==-23,"the mascot sits in the ring")
    local title
    for _,bar in ipairs(front.children) do
        for _,child in ipairs(bar.children) do if child.kind=="FontString" and child.text=="WhoWho" then title=child end end
    end
    check(title and title.skinOwn and colorIs(title.textColor,"FFD100") and title.points[1][1]=="CENTER" and title.points[1][3]=="TOP" and title.points[1][5]==-12,"WhoWho in the title strip")
    local brand
    for _,child in ipairs(w.children) do if child.kind=="FontString" and child.text=="WhoWho" then brand=child end end
    check(brand and brand.shown==false,"the brand label under the title bar is hidden")
    local band
    for _,child in ipairs(w.children) do if child.atlas=="_UI-Frame-TopTileStreaks" then band=child end end
    check(band==nil,"and there is no band under it")
    check(colorIs(S.footerRule.color,"5E4D37"),"the footer rule is bronze")
    local headerRule
    for _,child in ipairs(w.children) do if child.width==1 and child.height==30 then headerRule=child end end
    check(headerRule and hidden(headerRule),"the header rule is hidden")
end

atlasesListed(s,"state checks")

-- The window in the Forever look: 670 high, header 22, menu 44, the panes keep their size.
do
    local D=p.LayoutMetrics
    check(D.windowHeight==670 and D.headerHeight==22 and D.navTop==44 and D.paneHeight==608,"the Forever metrics")
    p.ForeverSkin.start()
    check(D.windowHeight==670 and D.headerHeight==22 and D.navTop==44,"starting again does not shrink it again")
    local fresh,_,_,T=K.boot(1284,{theme="forever"})
    eq(T.window:GetHeight(),670,"window height")
    eq(T.list:GetHeight(),608,"the list keeps its size"); eq(T.navFrame:GetHeight(),608,"and the menu pane")
    eq(select(2,topLeft(T.list)),22,"panes start under the title bar")
    eq(select(2,topLeft(T.footer)),639,"footer"); eq(select(2,topLeft(T.refreshStatus)),639,"refresh status")
    eq(select(2,topLeft(T.nav.friend)),44,"the menu clears the ring")
    -- The scale limit follows the window height; the dialogs fit it.
    local _,top=fresh.ScaleLimits()
    check(near(top,(800-24)/670),"the scale limit follows the shorter window ("..top..")")
    local who=K.boot(1284,nil)
    check(near(select(2,who.ScaleLimits()),(800-24)/720),"while the WhoWho look keeps its own limit")
    for _,section in ipairs({"friend","blacklist","guildBlacklist"}) do
        T.SetSection(section); T.addButton:Click()
        local height=T.editor.controls.form:GetHeight()
        check(height<=T.window:GetHeight(),"the editor fits the shorter window in "..section.." ("..height..")")
        T.editor.Hide()
    end
    check(T.deleteDialog:GetHeight()<=T.window:GetHeight(),"the delete dialog fits")
    check(e.WhowhoGroupClearDialog==nil or e.WhowhoGroupClearDialog:GetHeight()<=T.window:GetHeight(),"the clear dialog fits")
end

-- Group page: a header row has no plate of its own, also after it was a member row and the other way round.
do
    local W=dofile(root.."/tests/addon/group_pane_support.lua")(root)
    local fresh=W.T.fresh
    W.T.fresh=function(_,unsupported,history,book,prepare)
        return fresh(K.prefs({theme="forever"}),unsupported,history,book,function(env) K.install(env); if prepare then prepare(env) end end)
    end
    local c=W.world()
    W.T.fresh=fresh
    W.seed(c)
    c.show(1280)
    check(c.p.ForeverSkin.active(),"the group world runs the skin")
    local bands,members=0,0
    local function verify(tag)
        for _,slot in ipairs(c.slots()) do
            local plate,glow=slot.skinArt and slot.skinArt.plate,slot.skinArt and slot.skinArt.over
            if slot.band:IsShown() then
                bands=bands+1
                slot.hovered=true; c.p.UpdateButton(slot)
                check(not (plate and plate.shown) and not (glow and glow.shown),tag..": a header row has no plate and no glow")
                slot.hovered=false; c.p.UpdateButton(slot)
            else
                members=members+1
                check(plate and plate.shown,tag..": a member row has its plate")
            end
        end
    end
    verify("last hour")
    for _,tab in ipairs({"Recent","Earlier","Last hour","Recent"}) do c.tab(tab):Click(); verify(tab) end
    c.band(1):Click()
    verify("after a fold")
    check(bands>=4 and members>=4,"both kinds of row were met ("..bands.." and "..members..")")
    atlasesListed(c.s,"group page")
end

-- Surfaces that look the same in both themes: the group browser's lines and the minimap tooltip.
do
    local function lfgLabel(saved)
        local p,_,e=K.boot(1284,saved)
        local panel=e.CreateFrame("Frame"); panel:SetSize(210,137)
        p.LfgPanel.show(panel,{{kind="friend",name="Ari North"}},false)
        local label
        for _,node in ipairs(panel.children) do for _,child in ipairs(node.children or {}) do if child.kind=="FontString" then label=child end end end
        return p,label
    end
    local pa,a=lfgLabel(nil)
    local pb,b=lfgLabel({theme="forever"})
    check(pb.ForeverSkin.active() and not pa.ForeverSkin.active(),"one group browser label per theme")
    for _,field in ipairs({"fontStyle","shadowColor","shadowOffset","textColor"}) do
        check(a[field] and b[field] and #a[field]==#b[field],field.." is set in both themes")
        for i=1,#a[field] do check(a[field][i]==b[field][i],"the group browser line has the same "..field.." in both themes ("..tostring(a[field][i]).."/"..tostring(b[field][i])..")") end
    end
    check(colorIs(b.textColor,"F2EEE5") and b.shadowOffset[1]==0,"and it is today's")
    check(pb.skin~=nil,"the skin is back after the label was made")
    check(a.text==b.text and a.text:find("Ari North",1,true)~=nil,"the group browser names have the same colour in both themes")
    for _,role in ipairs({"lfgFriend","lfgBlacklist","lfgBlacklistText"}) do
        for i=1,#pa.colors[role] do check(pa.colors[role][i]==pb.colors[role][i],role.." (names and row marks) is the same in both themes") end
    end
    do -- a label that cannot be made, through the hover hook: the skin is back, the error is reported, the guard backs off
        local p,s,e=K.boot(1284,{theme="forever"})
        local TIP="LFGBrowseSearchEntryTooltip_UpdateAndShow"
        e.LFGBrowseSearchEntry_Update=function() end
        e[TIP]=function() end
        e.hooksecurefunc=function(name,fn) local original=e[name]; e[name]=function(...) original(...); fn(...) end end
        s:event("ADDON_LOADED","Blizzard_GroupFinder_VanillaStyle")
        assert(p.manual.save(nil,"friend","Ari North","",nil))
        dofile(root.."/tests/addon/lfg_support.lua")().listing(s,1,"Ari North",{})
        local errors={}
        s.errorHandler=function(err) errors[#errors+1]=tostring(err) end
        p.Signals.setClock(function() return 1000 end)
        local skin=p.skin
        p.Label=function() error("boom label") end
        local tip=e.CreateFrame("Frame"); tip:SetSize(210,137)
        e[TIP](tip,1)
        check(#errors==1 and errors[1]:find("boom label",1,true)~=nil,"the failed label reaches the error handler")
        check(p.skin==skin,"the skin is back after a failed label")
        e[TIP](tip,1)
        local built,reported=#tip.children,#errors
        for _=1,10 do e[TIP](tip,1) end
        check(#tip.children==built and #errors==reported,"hovers within the back-off time build and report nothing ("..#tip.children.."/"..built..")")
    end
    local function minimap(saved)
        local p,s,e=K.boot(1284,saved)
        s:fire(p.Launcher.button,"OnEnter")
        return e.GameTooltip.addedLines
    end
    local lines=minimap({theme="forever"})
    check(#lines==2 and colorIs({lines[1][2],lines[1][3],lines[1][4]},"B0BCBC") and colorIs({lines[2][2],lines[2][3],lines[2][4]},"B0BCBC"),"the minimap tooltip hints keep the grey of the WhoWho theme")
end

-- 7. Contrast: class names keep 4.5:1 on every row surface of the skin's palette (the classes and colours of name_contrast_spec).
do
    local classes={
        WARRIOR={.78,.61,.43}, PALADIN={.96,.55,.73}, HUNTER={.67,.83,.45}, ROGUE={1,.96,.41},
        SHAMAN={0,.44,.87}, MAGE={.25,.78,.92}, WARLOCK={.53,.53,.93}, DRUID={1,.49,.04},
    }
    local function lum(r,g,b)
        local function lin(v) return v<=.03928 and v/12.92 or ((v+.055)/1.055)^2.4 end
        return .2126*lin(r)+.7152*lin(g)+.0722*lin(b)
    end
    e.C_ClassColor={GetClassColor=function(class)
        local c=classes[class]
        return c and {r=c[1],g=c[2],b=c[3]} or nil
    end}
    -- 473606: the colour measured on the client's Legacy-Challenge-Left-Sub-Tab-selected art, 18 December, at 75% of its
    -- height (the lowest place a name reaches).
    local floor=lum(.2784313725,.2117647059,.0235294118)
    for _,role in ipairs({"panel","raised","hover","friendSelected","selectedHover"}) do
        local c=C[role]; floor=math.max(floor,lum(c[1],c[2],c[3]))
    end
    for class in pairs(classes) do
        local r,g,b=p.NameColor(nil,true,class)
        check((lum(r,g,b)+.05)/(floor+.05)>=4.5,class.." keeps 4.5:1 under the skin ("..((lum(r,g,b)+.05)/(floor+.05))..")")
    end
end

print(("RESULT forever skin %d passed"):format(count))
