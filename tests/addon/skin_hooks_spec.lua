-- Skin slot and hooks: no skin changes nothing, every hook fires, replace painters replace, dressed textures stay put. Simulated.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function eq(a,b,msg) if a~=b then print("FAIL "..msg.." (got "..tostring(a)..", want "..tostring(b)..")"); os.exit(1) end count=count+1 end
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local parts={"material","paint","paneEdge","rowChrome","font","label","button","choice","choicePaint","chip",
    "field","fieldFont","pageHeader","noteInset","dialog","sectionBand","scrollThumb","scrollBar","slider","settingRow",
    "rosterRow","rosterRowPaint","viewSwitch","viewSwitchPaint","nav","window","tabRule","rosterColumns","detailPane","detailHead","achievementPaint","achievementRow","bandHover",
    "filterChoice","alertBanner","alertSize","alertName","bannerOpacity","toast","toastArrange","toastMedals","rimLight"}

local cur -- the booted namespace, for hooks that need today's state
local function boot(vw,skin,prepare)
    local p,s,e=H.fresh(root,nil,{vw,800},{region=3,time=100})
    cur=p; p.skin=skin
    if prepare then prepare(e,s) end
    s:event("ADDON_LOADED","WhoWho")
    assert(p.manual.save(nil,"friend","Frab Tester","note"))
    assert(p.manual.save(nil,"friend","Frcd Tester","note","TANK"))
    assert(p.manual.save(nil,"blacklist","Shared Stone","n",nil,{"other"}))
    p.Toggle()
    return p,s,e,p.Shell
end

-- Every section, both group views, every Settings tab and the add dialog.
local function tour(S)
    for _,section in ipairs({"friend","blacklist"}) do
        S.SetSection(section)
        if S.rows[1] and S.rows[1]:IsShown() then S.rows[1]:Click() end
        S.addButton:Click(); S.editor.Hide()
    end
    for _,section in ipairs({"guildBlacklist","encounters","achievements"}) do S.SetSection(section) end
    S.SetSection("encounters")
    for _,view in ipairs({"group","pvp","blacklist"}) do S.SetEncountersView(view) end
    S.SetSection("settings")
    for _,tab in ipairs({"alerts","friends","encounters","changelog","general"}) do S.settingsTabs[tab]:Click() end
end

local function ser(v,seen,depth)
    local t=type(v)
    if t=="number" then return string.format("%.6g",v) end
    if t~="table" then return tostring(v) end
    if v.kind and v.id then return "#"..v.id end
    if depth>3 then return "{...}" end
    local keys={}
    for k in pairs(v) do keys[#keys+1]=k end
    table.sort(keys,function(a,b) return tostring(a)<tostring(b) end)
    local out={}
    for _,k in ipairs(keys) do out[#out+1]=tostring(k).."="..ser(v[k],seen,depth+1) end
    return "{"..table.concat(out,",").."}"
end
local fields={"kind","shown","width","height","points","allPoints","texture","color","vertexColor","text","textColor","fontStyle","SetAlphaArgs","layer","sublevel","desaturated","texCoord"}
local function dump(s)
    local out={}
    for i,node in ipairs(s.nodes) do
        local line={}
        for _,f in ipairs(fields) do line[#line+1]=f.."="..ser(node[f],nil,0) end
        out[i]=table.concat(line,";")
    end
    return out
end

-- 1. No skin equals an empty skin.
for _,vw in ipairs({1284,1054,724}) do
    local _,sa,_,Sa=boot(vw,nil); tour(Sa)
    local _,sb,_,Sb=boot(vw,{}); tour(Sb)
    local a,b=dump(sa),dump(sb)
    check(#a==#b and #a>200,vw.." same node count ("..#a..","..#b..")")
    for i=1,#a do check(a[i]==b[i],vw.." node "..i.." differs:\n"..a[i].."\n"..b[i]) end
end

-- 2. Every hook fires, with the right kinds.
local function isTex(x) return type(x)=="table" and x.kind=="Texture" end
local function isFont(x) return type(x)=="table" and x.kind=="FontString" end
local function isFrame(x) return type(x)=="table" and x.kind and x.kind~="Texture" and x.kind~="FontString" end
local function isObj(x) return type(x)=="table" and x.kind~=nil end
local function isStr(x) return type(x)=="string" end
local function isNum(x) return type(x)=="number" end
local function isBool(x) return type(x)=="boolean" end
local function isColor(x) return type(x)=="table" and isNum(x[1]) end
local function opt(f) return function(x) return x==nil or f(x) end end
local function with(f,...) local keys={...}; return function(x) if not f(x) then return false end for _,k in ipairs(keys) do if x[k]==nil then return false end end return true end end
local shape={
    material={isTex,isFrame,isStr}, paint={isTex,isFrame,isColor}, paneEdge={isTex,isFrame,isStr},
    rowChrome={with(isFrame,"background","rule","leadingEdge")}, font={isObj,isNum,opt(isStr)}, label={isFont,isStr,isColor},
    button={isFrame}, choice={with(isFrame,"box","mark"),isBool}, choicePaint={with(isFrame,"label")},
    chip={with(isFrame,"text"),isTex,isTex}, field={with(isFrame,"fieldSkin"),isBool}, fieldFont={isFrame}, pageHeader={isTex,isTex,isFrame},
    noteInset={isTex,isTex,isFrame}, dialog={with(isFrame,"fill","rim")}, sectionBand={with(isFrame,"caption","count","fill")},
    scrollThumb={with(isFrame,"thumb","rail")}, scrollBar={with(isFrame,"thumb","rail")},
    slider={function(x) return x.kind=="Slider" end,isTex,isBool}, settingRow={isFrame,isTex,isTex},
    rosterRow={with(isFrame,"background","rule")}, rosterRowPaint={with(isFrame,"leadingEdge")},
    viewSwitch={with(isFrame,"buttons"),isTex,isTex}, viewSwitchPaint={with(isFrame,"buttons"),function(x) return isStr(x) or isNum(x) end},
    filterChoice={with(isFrame,"label","indicator")},
    nav={with(isFrame,"icon","label"),isBool}, tabRule={isTex,isNum},
    rosterColumns={function(x) return type(x)=="table" and #x==2 and isFont(x[1]) and isFont(x[2]) end},
    detailPane={isFrame,isTex}, detailHead={isFrame,isNum,isNum,isNum,isBool,opt(isFrame)},
    achievementPaint={with(isFrame,"entry","title","status","line","track","fill"),isBool,isBool}, achievementRow={with(isFrame,"textLeft","maxLine","line"),isNum}, bandHover={with(isFrame,"caption","count","hit"),isBool},
    alertBanner={with(isFrame,"content","interior","rim","labels")}, alertName={with(isFrame,"character")},
    alertSize={with(isFrame,"content","character","reasons"),isNum,opt(function(x) return type(x)=="function" end)},
    bannerOpacity={with(isFrame,"interior","labels"),isNum},
    toast={with(isFrame,"interior","rim","medallion","title","rule","labels")}, toastArrange={with(isFrame,"title","rule","hint","labels"),isBool},
    toastMedals={with(isFrame,"medals","discs"),isNum}, rimLight={isTex},
    window={isFrame,with(function(x) return type(x)=="table" end,"case","rim","badge","brand","headerRule","footerBand","footerRule","closeButton")},
}
-- Facts that tell the arguments apart, not only their kind: layer, sublevel, texture name, size, parent, real state.
local function has(tex,name) return type(tex.texture)=="string" and tex.texture:find(name,1,true)~=nil end
local rowKinds,headOwners,bandLit={},{},false
local filterChoices=0
local toastFacts={summary=false,single=false,medals={}}
local facts={
    chip=function(frame,edge,inner) return edge.layer=="BACKGROUND" and edge.allPoints==frame and inner.layer=="BORDER" and inner.parent==frame end,
    viewSwitch=function(switch,base,ring) return has(base,"FlatFill") and has(ring,"FlatEdge") and base.parent==switch and ring.parent==switch end,
    noteInset=function(edge,fill,parent) return edge.sublevel==-2 and fill.sublevel==-1 and edge.parent==parent and fill.parent==parent end,
    settingRow=function(control,edge,surface)
        rowKinds[control.kind]=true
        return edge.allPoints==control and edge.sublevel==nil and surface.sublevel==1 and surface.parent==control
    end,
    pageHeader=function(band,rule,parent) return band.sublevel==-2 and band.height>1 and rule.height==1 and rule.sublevel==nil and band.parent==parent end,
    -- The two column labels of the Friends list that are shown, in the order Role, Status, on one frame.
    rosterColumns=function(labels)
        local want={"Role","Status"}
        for i,text in ipairs(want) do
            if labels[i].text~=cur.L(text) or labels[i].parent~=labels[1].parent or labels[i].layer~="OVERLAY" then return false end
        end
        return labels[1].parent==cur.Shell.list
    end,
    -- The pane's own fill, over the whole pane, in a pane that is not the window.
    detailPane=function(panel,fill) return fill.allPoints==panel and fill.parent==panel and fill.layer=="BACKGROUND" and panel.parent~=nil end,
    -- The first line is inside all of the text, which starts inside the pane; the view is the pane's own and holds the text.
    detailHead=function(owner,top,line,height,_,view)
        headOwners[owner]=true
        return line>0 and height>=line and top>=0 and (view==nil or view.kind=="ScrollFrame" and view.parent==owner)
    end,
    -- A band with a hit button, lit exactly while the pointer is on that button.
    bandHover=function(band,lit) return band.hit~=nil and band.hit:GetParent()==band and band.chevron~=nil and (function() if lit then bandLit=true end return lit==(band.fill.color[1]==cur.colors.hover[1] and band.fill.color[2]==cur.colors.hover[2]) end)() end,
    -- A row of an achievement is painted with its state (never earned and in progress at once), and laid out at its own width.
    -- The medals of a summary are 2 or 3; the arrangement says which frame shape it is for.
    toastMedals=function(f,n) toastFacts.medals[n]=true; return n>=2 and n<=3 and f.medals[n]~=nil end,
    toastArrange=function(f,summary) if summary then toastFacts.summary=true else toastFacts.single=true end return f.title~=nil end,
    rimLight=function(texture) return texture.layer=="BORDER" and texture.parent.glow~=nil end,
    toast=function(f) return f.medallion.layer=="ARTWORK" and f.interior.parent==f end,
    achievementPaint=function(row,earned,progress) return not (earned and progress) and row.entry~=nil and row.medal~=nil end,
    achievementRow=function(row,width) return width==row:GetWidth() and row.line.parent==row end,
    -- A one pixel rule on a pane, with the overhang that lines it up with its tabs: 6 where the pane insets it, else 0.
    tabRule=function(rule,overhang) return rule.height==1 and rule.layer=="BORDER" and (overhang==0 or overhang==6) and rule.parent~=nil and rule.parent.kind=="Frame" end,
    nav=function(button,compact) return compact==(button:GetParent():GetWidth()==cur.LayoutMetrics.compactNavWidth) end,
    -- A row button of the filter menu with its own check mark: not a facet heading (an action button), not the menu's other buttons.
    filterChoice=function(button)
        filterChoices=filterChoices+1
        return button.iconOnly==false and button.indicator.parent==button and button.parent==cur.Shell.filterMenu and button.parent.kind=="Frame"
    end,
    choice=function(button,radio) return radio==has(button.box.edge,"RoundEdge") end,
    slider=function(control,_,enabled) return enabled==control:IsEnabled() end,
    field=function(box,focused) return focused==box:HasFocus() end,
    window=function(_,w)
        return has(w.case,"LedgerCase") and has(w.rim,"LedgerRim") and has(w.badge,"MascotBadge")
            and w.footerBand.layer=="BORDER" and w.footerRule.layer=="ARTWORK" and w.footerRule.height==1
            and w.headerRule.width==1 and w.closeButton.iconOnly==true
    end,
}
local asked,bad={},{}
local recorder=setmetatable({},{__index=function(_,part)
    asked[part]=(asked[part] or 0)+1
    return function(...)
        local spec=shape[part]
        local args={...}
        if not spec then bad[part]="unexpected part"; return end
        -- The size painter hands the height back through the frame; a recorder that draws nothing gives the sample a plain one.
        if part=="alertSize" and type(args[1])=="table" then args[1].skinHeight=88 end
        for i,test in ipairs(spec) do
            if not test(args[i]) then bad[part]=bad[part] or ("argument "..i.." has the wrong kind") end
        end
        if #args>#spec and not bad[part] then bad[part]="extra arguments" end
        if facts[part] and not bad[part] and not facts[part](...) then bad[part]="arguments are not the right objects or state" end
    end
end})
for _,vw in ipairs({1284,1054,724}) do
    -- A login with timers, to show the achievement banner (one, then several) and the save reminder under the recorder.
    local now,timers={},{}
    local clock=0
    local p,s,e,S=boot(vw,recorder,function(e)
        e.InCombatLockdown=function() return false end
        e.C_Timer={NewTimer=function(delay,cb)
            local t={due=clock+delay,cb=cb}
            function t:Cancel() self.cancelled=true end
            timers[#timers+1]=t
            return t
        end}
        e.C_Sound={PlaySoundWithOptions=function() end}
        e.ReloadUI=function() end
        e.WhowhoAchievementDB={version=1,veteran=true,regions={[3]={earned={["whowho.new-chapter"]={at=1,announced=true},["whowho.thanks"]={at=1,announced=true}},keys={}}}}
    end)
    tour(S)
    local function advance(dt)
        local target=clock+dt
        while true do
            local nxt
            for _,t in ipairs(timers) do if not t.cancelled and not t.fired and t.due<=target and (not nxt or t.due<nxt.due) then nxt=t end end
            if not nxt then break end
            clock=nxt.due; nxt.fired=true; nxt.cb()
        end
        clock=target
    end
    p.db.changelogSeen=p.Changelog.entries[1].version
    p.db.newLookNoticeSeen=true
    s:event("PLAYER_ENTERING_WORLD"); s:event("LOADING_SCREEN_DISABLED")
    advance(15)
    local ids={}
    for _,row in ipairs(p.AchievementCatalog.list) do
        if row.id~="whowho.new-chapter" and row.id~="whowho.thanks" and #ids<4 then ids[#ids+1]=row.id end
    end
    p.AchievementBanner.enqueue(ids[1]); advance(1.01); for _=1,6 do advance(40) end
    for i=2,4 do p.AchievementBanner.enqueue(ids[i]) end
    advance(1.01); for _=1,6 do advance(40) end
    check(e.WhowhoAchievementBanner and e.WhowhoAchievementBanner.discs[1],vw..": the achievement banner was built under the recorder")
    assert(p.manual.save(nil,"friend","Frxy Tester","note"))
    p.SaveReminder.mark(); advance(0)
    local clockFrame=e.WhowhoSaveReminderClock
    for _=1,2800 do clockFrame.scripts.OnUpdate(clockFrame,1) end
    advance(0)
    check(e.WhowhoSaveReminder,vw..": the save reminder was built under the recorder")
    -- The Test banner paints a name with no class.
    p.BlacklistBanner.toggleTest(); p.BlacklistBanner.hideTest()
    -- The pointer goes over the folding bands of the achievements page and leaves again.
    S.SetSection("achievements")
    for _,child in ipairs(S.achievements.content.children) do
        if child.hit then child.hit.scripts.OnEnter(child.hit); child.hit.scripts.OnLeave(child.hit) end
    end
    check(headOwners[S.details],vw..": the Friends pane places its head")
    if S.DetailWidth()>0 then
        for key,section in pairs(S.settings.side.sections) do check(headOwners[section],vw..": the Settings section "..key.." places its head") end
    end
end
for _,part in ipairs(parts) do
    check(asked[part] and asked[part]>0,"hook fires: "..part)
    check(not bad[part],"hook arguments: "..part.." "..tostring(bad[part]))
end
check(bandLit,"the pointer lights a folding band")
check(toastFacts.summary and toastFacts.single and (toastFacts.medals[2] or toastFacts.medals[3]),"the toast hooks fire for one and several")
check(rowKinds.CheckButton and rowKinds.Frame,"settingRow fires for both toggleRow and choiceRow")
-- One call per choice of the filter menu (5 Role, 11 Class, 1 + the Presence captions), not for headings or links, in each boot.
eq(asked.filterChoice,3*(5+11+1+#cur.RosterModel.presenceChoices),"filterChoice fires once for each choice of the menu")
eq(filterChoices,asked.filterChoice,"and each of them passed the facts")
-- Friends, Encounters, both group views and the Settings side pane: one card each, in each of the three boots.
eq(asked.detailPane,15,"detailPane fires once for each card pane")
local expected={}
for _,part in ipairs(parts) do expected[part]=true end
for part in pairs(asked) do check(expected[part],"no stray hook: "..part) end
check(shape.window~=nil and next(bad)==nil,"no bad hook arguments")

-- 3. A replace painter replaces today's drawing.
do
    local p,_,e=boot(1284,nil)
    local plainButton=p.Button(e.UIParent,"x",80,30,nil,nil)
    check(plainButton.skin.vertexColor~=nil,"baseline button has its tint")
    local plainField=p.Field(e.UIParent,100,30)
    check(plainField.fieldSkin.vertexColor~=nil,"baseline field has its tint")
    local plainRow=p.Button(e.UIParent,"y",80,30,nil,"row"); p.Choice(plainRow,"check")
    check(plainRow.box.fill.vertexColor~=nil,"baseline choice has its fill")
    local plainLabel=p.Label(e.UIParent,"z","body")
    check(plainLabel.fontStyle~=nil,"baseline label has its font")

    p.skin={button=function(b) b.seen=true end}
    local b=p.Button(e.UIParent,"x",80,30,nil,nil)
    check(b.seen and b.skin.vertexColor==nil,"button painter replaces updateButton")
    -- A painter that returns false declines: today's drawing runs. Returning nothing or true has drawn.
    p.skin={button=function() return false end}
    local declined=p.Button(e.UIParent,"x",80,30,nil,nil)
    check(declined.skin.vertexColor~=nil,"a painter that returns false declines")
    p.skin={button=function() return true end}
    check(p.Button(e.UIParent,"x",80,30,nil,nil).skin.vertexColor==nil,"a painter that returns true has drawn")
    p.skin={field=function(box) box.seen=true end}
    local f=p.Field(e.UIParent,100,30)
    check(f.seen and f.fieldSkin.vertexColor==nil,"field painter replaces setFieldSkin")
    p.skin={choicePaint=function(btn) btn.seen=true end}
    local r=p.Button(e.UIParent,"y",80,30,nil,"row"); p.Choice(r,"check")
    check(r.seen and r.box.fill.vertexColor==nil,"choicePaint painter replaces PaintChoice")
    p.skin={font=function(label) label.seen=true end}
    local l=p.Label(e.UIParent,"z","body")
    check(l.seen and l.fontStyle==nil,"font painter replaces FontSize")
end
do
    -- scrollThumb: Settings builds its scroll bar once; the thumb stays unpainted with a painter.
    local function thumbs(s)
        local list={}
        for _,node in ipairs(s.nodes) do
            if node.kind=="Texture" and node.texture=="Interface\\Buttons\\WHITE8X8" and node.parent and node.parent.parent and node.parent.parent.rail then list[#list+1]=node end
        end
        return list
    end
    local _,sa,_,Sa=boot(1284,nil); Sa.SetSection("settings")
    local _,sb,_,Sb=boot(1284,{scrollThumb=function(bar) bar.seen=true end}); Sb.SetSection("settings")
    local a,b=thumbs(sa),thumbs(sb)
    check(#a>0 and #a==#b,"scroll thumbs found ("..#a..","..#b..")")
    for i=1,#a do check(a[i].vertexColor~=nil and b[i].vertexColor==nil and b[i].parent.parent.seen,"scrollThumb painter replaces paintThumb "..i) end
end

-- 4. A dressed texture belongs to the skin.
do
    local p,_,e=boot(1284,nil)
    local C=p.colors
    local function tex() return e.UIParent:CreateTexture(nil,"BACKGROUND") end
    local mark={9,9,9,1}
    local dressed,plain=tex(),tex()
    dressed.dressed=true
    p.SetPaletteFill(dressed,C.raised); p.SetPaletteTint(dressed,C.copper); p.TintMaterial(dressed,{.5,.5,.5,1}); p.TintCaseMaterial(dressed)
    check(dressed.color==nil and dressed.vertexColor==nil and dressed.desaturated==nil,"dressed texture ignores palette setters")
    p.SetPaletteFill(plain,C.raised)
    check(plain.color~=nil,"undressed texture still takes a fill")
    local m=tex(); p.TintMaterial(m,{.5,.5,.5,1})
    check(m.desaturated==false,"undressed TintMaterial still tints")
    local c=tex(); p.TintCaseMaterial(c)
    check(c.vertexColor~=nil,"undressed TintCaseMaterial still tints")

    -- Bound first, dressed later: a palette change leaves the skin's colour.
    local fill,tint,mat,case,other=tex(),tex(),tex(),tex(),tex()
    p.SetPaletteFill(fill,C.raised); p.SetPaletteTint(tint,C.copper); p.TintMaterial(mat,{.5,.5,.5,1}); p.TintCaseMaterial(case); p.SetPaletteFill(other,C.raised)
    local before=ser(other.color,nil,0)
    for _,t in ipairs({fill,tint,mat,case}) do t.dressed=true; t.color,t.vertexColor,t.desaturated=mark,mark,"skin" end
    p.SetInterfaceColor("beige")
    for i,t in ipairs({fill,tint,mat,case}) do
        check(t.color==mark and t.vertexColor==mark and t.desaturated=="skin","bound then dressed texture "..i.." stays as the skin left it")
    end
    check(ser(other.color,nil,0)~=before,"undressed bound texture still follows the palette")
end

-- A skin that dresses every texture it is handed: after the tour and a palette change, none of them moved.
-- The skin also replaces the painters of buttons, fields, choices and scroll thumbs, as a real one does.
do
    local mark={7,7,7,1}
    local dressed={}
    local function take(tex) tex.dressed=true; tex.color,tex.vertexColor=mark,mark; dressed[#dressed+1]=tex end
    local p,_,_,S=boot(1284,{material=take,paint=take,button=function() end,field=function() end,choicePaint=function() end,scrollThumb=function() end}); tour(S)
    local skipped=0
    p.SetInterfaceColor("beige")
    check(#dressed>0,"end to end: the skin was handed textures")
    for i,tex in ipairs(dressed) do
        -- Left out: the interface colour swatches (SettingsControls interfaceSwatch) and the dim scrim (Shell) set their colours directly.
        local swatch=tex.parent and tex.parent.parent and tex.parent.parent.ring~=nil
        local scrim=tex.parent==S.scrim
        if swatch or scrim then skipped=skipped+1
        else check(tex.color==mark and tex.vertexColor==mark and not tex.desaturated,"end to end: dressed texture "..i.." ("..tostring(tex.texture)..") kept the skin's colour") end
    end
    -- Each swatch hands the skin a fill and a ring; the scrim hands it one dim texture.
    check(skipped==2*#p.interfaceColors+1,"end to end: left out "..skipped.." textures, expected "..(2*#p.interfaceColors+1))
end

print(("RESULT skin hooks %d passed"):format(count))
