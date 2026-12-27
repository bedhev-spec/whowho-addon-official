-- Settings Change log tab: full-width read-only note box, no side pane, scrolling. Simulated, not client-verified.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local unpack=table.unpack

-- entries: replaces the shipped data before the window is built.
local function boot(viewport,locale,entries)
    local p,s,e=H.fresh(root,nil,viewport,{region=3,time=100})
    e.GetLocale=function() return locale end
    if entries then p.Changelog.entries=entries end
    s:event("ADDON_LOADED","WhoWho")
    p.Toggle()
    local S=p.Shell
    S.SetSection("settings")
    return p,s,S,e
end
local function same(a,b) for i=1,3 do if math.abs(a[i]-b[i])>1e-6 then return false end end return true end
local function walk(frame,visit)
    for _,child in ipairs(frame.children or {}) do visit(child); walk(child,visit) end
end
local function field(frame,text)
    local found
    walk(frame,function(node) if node.kind=="FontString" and node:IsVisible() and node:GetText()==text then found=node end end)
    return found
end
local function rect(w)
    local pt={w:GetPoint(#w.points)}
    return pt[2],-pt[3],w:GetWidth(),w:GetHeight()
end
-- The 1 px rules between versions inside a scroll content, top to bottom.
local function rulesOf(content)
    local found={}
    for _,child in ipairs(content.children) do
        if child.kind=="Texture" and child:GetHeight()==1 then found[#found+1]=child end
    end
    table.sort(found,function(a,b) return select(3,a:GetPoint())>select(3,b:GetPoint()) end)
    return found
end
-- The 1 px rule under the tabs.
local function tabRule(pane)
    for _,child in ipairs(pane.children) do
        if child.kind=="Texture" and child:GetHeight()==1 and child.points[1] and (child.points[1][3]==-110 or child.points[1][3]==-150) then return child end
    end
end
local function many(n)
    local entries={}
    for i=1,n do
        entries[i]={version=(n-i+1)..".0.0",sections={
            {kind="new",en={"English line "..i,"Second line"},fr={"Ligne française "..i,"Deuxième ligne"},de={"Deutsche Zeile "..i,"Zweite Zeile"}},
            {kind="fixed",en={"English fix "..i},fr={"Correction française "..i},de={"Deutsche Korrektur "..i}},
            {kind="misc",en={"English misc "..i},fr={"Divers français "..i},de={"Deutsches Sonstiges "..i}}}}
    end
    return entries
end

local MODES={
    {"wide",{1284,800},378},
    {"intermediate",{1064,800},300},
    {"compact",{724,800},0},
    {"compact",{484,800},0},
}
local CAPTION={enUS="Change log",frFR="Nouveautés",deDE="Neuerungen"}
local HEADING={
    enUS={new="New features",improved="Improvements",fixed="Fixes",misc="Miscellaneous"},
    frFR={new="Nouveautés",improved="Améliorations",fixed="Corrections",misc="Divers"},
    deDE={new="Neu",improved="Verbesserungen",fixed="Korrekturen",misc="Sonstiges"}}
local LINES={enUS={"English line 1","Second line","English fix 1"},frFR={"Ligne française 1","Deuxième ligne","Correction française 1"},
    deDE={"Deutsche Zeile 1","Zweite Zeile","Deutsche Korrektur 1"}}
local FIELD={enUS="en",frFR="fr",deDE="de"} -- the section field each client language reads
-- Expected rows of one entry, top to bottom: the same spacing the page promises (8 under the version, 16 between
-- sections, 6 under a section heading, 8 between bullets, 14 px bullet indent).
local function expectRows(p,content,entry,locale,first,tag)
    local C=p.colors
    local function at(node) local _,x,y=node:GetPoint(); return x,-y end
    local width=first:GetWidth()
    local y=select(2,at(first))+math.ceil(first:GetStringHeight())+8
    for j,section in ipairs(entry.sections) do
        if j>1 then y=y+16 end
        local head
        walk(content,function(node) if node.kind=="FontString" and node:GetText()==HEADING[locale][section.kind] and select(2,at(node))==y then head=node end end)
        check(head,tag.."section "..section.kind.." heading at "..y)
        local hx,hy=at(head)
        check(head:GetParent()==content and same(head.textColor,C.teal) and hx==0 and hy==y,tag.."section "..section.kind.." heading at "..y.." not "..tostring(hy))
        check(head.justifyH=="LEFT" and head:GetWidth()==width,tag.."section heading spans the text width")
        y=y+math.ceil(head:GetStringHeight())+6
        for k,line in ipairs(section[FIELD[locale]]) do
            if k>1 then y=y+8 end
            local body
            walk(content,function(node) if node.kind=="FontString" and node:GetText()==line then local x,ny=at(node); if x==14 and ny==y then body=node end end end)
            check(body and body:GetParent()==content and same(body.textColor,C.body),tag.."bullet text at 14,"..y..": "..line)
            check(body.justifyH=="LEFT" and body.SetWordWrapArgs[1]==true and body:GetWidth()==width-14,tag.."bullet text wraps in the column right of the bullet")
            local mark
            walk(content,function(node) if node.kind=="FontString" and node:GetText()=="-" then local x,ny=at(node); if x==0 and ny==y then mark=node end end end)
            check(mark and mark.SetWordWrapArgs[1]==false and mark:GetWidth()<14,tag.."the bullet sits at the left edge of the same row, narrower than the indent")
            y=y+math.ceil(body:GetStringHeight())
        end
    end
    return y
end

for _,locale in ipairs({"enUS","frFR","deDE"}) do
    for _,mode in ipairs(MODES) do
        local name,viewport,sideWidth=unpack(mode)
        -- A fixed short log: the layout must not depend on the shipped text, which grows every release.
        local p,s,S=boot(viewport,locale,many(1))
        local tag=name.." "..viewport[1].." "..locale..": "
        local C,M=p.colors,p.Changelog
        local pane,tab=S.settings,S.settingsTabs.changelog
        local side=pane.side
        local width,height=pane:GetWidth(),pane:GetHeight()
        check(S.layoutMode==name and S.DetailWidth()==sideWidth,tag.."layout mode")

        -- The tab: last in the strip, localized, inside the pane padding.
        check(tab and tab.label:GetText()==CAPTION[locale],tag.."tab caption")
        local _,tabX=tab:GetPoint()
        local _,transferX,transferY=S.settingsTabs.transfer:GetPoint()
        local _,_,tabY=tab:GetPoint()
        check((tabX>=transferX+S.settingsTabs.transfer:GetWidth() and tabY==transferY or tabX<transferX and tabY<transferY) and tabX+tab:GetWidth()<=width-24,tag.."tab follows Import/Export and fits")
        check(not tab.selected and field(pane,p.L("Version %s",M.entries[1].version))==nil,tag.."Alerts opens first; the change log is hidden")
        check(side:IsShown()==(sideWidth>0),tag.."Alerts keeps the side pane")
        local rule=tabRule(pane)
        check(rule and rule:GetWidth()==width-sideWidth-48,tag.."the tab rule spans the Alerts column")

        tab:Click()
        check(tab.selected and not S.settingsTabs.alerts.selected and tab.underline:IsShown(),tag.."the tab selects")
        check(not side:IsShown(),tag.."no side pane on the change log")
        check(rule:GetWidth()==width-48,tag.."the tab rule spans the whole width")

        -- The box: note fill and border over the whole width, minus the page padding.
        local heading=field(pane,p.L("Version %s",M.entries[1].version))
        check(heading and same(heading.textColor,C.text),tag.."newest version heading")
        local content=heading:GetParent()
        local view=content:GetParent()
        local page=view:GetParent()
        local edge,fill
        for _,child in ipairs(page.children) do
            if child.kind=="Texture" and child.color and same(child.color,C.line) then edge=child end
            if child.kind=="Texture" and child.color and same(child.color,C.noteInset) then fill=child end
        end
        check(edge and fill and fill.points[1][2]==edge and fill.points[2][2]==edge,tag.."note border and fill")
        local x,y,w,h=rect(edge)
        check(x==24 and w==width-48,tag.."the box takes the whole Settings width inside the 24 px padding")
        local drop=-rule.points[1][3]-110 -- 40 when the tab strip takes two lines
        check(y==135+drop and y+h==height-24,tag.."the box runs from under the tabs to the bottom padding")
        local vx,vy,vw,vh=rect(view)
        check(vx==x+13 and vy==y+7 and vh==h-14 and vw==w-14,tag.."the text sits inside the note insets")
        check(view.SetClipsChildrenArgs[1]==true,tag.."the view clips its text")

        -- Content: the entry in the client language, as read-only text: sections in order, bulleted lines.
        check(heading:GetWidth()==w-26,tag.."text width without a bar")
        check(heading.justifyH=="LEFT" and heading.SetWordWrapArgs[1]==true,tag.."the version heading is left-aligned and wraps")
        local _,_,headingY=heading:GetPoint()
        check(headingY==0,tag.."the first version starts at the top")
        local rowsBottom=expectRows(p,content,M.entries[1],locale,heading,tag)
        check(content:GetHeight()==rowsBottom,tag.."the scroll height is the content height")
        check(#rulesOf(content)==0,tag.."a single version has no rule")
        local last
        for _,section in ipairs(M.entries[1].sections) do
            local head=field(content,HEADING[locale][section.kind])
            check(not last or select(3,head:GetPoint())<last,tag.."section headings run in order")
            last=select(3,head:GetPoint())
        end
        local inputs,texts=0,0
        walk(page,function(node)
            if node.kind=="EditBox" then inputs=inputs+1 end
            if node.kind=="FontString" then texts=texts+1 end
        end)
        check(inputs==0 and texts==1+3+4*2,tag.."no edit box: one version heading, three section headings, a bullet and a text per line")
        check(view.scripts.OnMouseDown==nil and view.EnableMouseArgs==nil,tag.."the box takes no click or focus")
        check(not view.scrollbar:IsShown() and view.EnableMouseWheelArgs[1]==false,tag.."a short log has no bar and no wheel")

        -- Back to Alerts: the side pane and the column rule return.
        S.settingsTabs.alerts:Click()
        check(side:IsShown()==(sideWidth>0) and not heading:IsVisible(),tag.."Alerts restores the side pane")
        if sideWidth>0 then check(side.sections.alerts:IsShown() and side:GetWidth()==sideWidth,tag.."the Alerts section shows again") end
        check(rule:GetWidth()==width-sideWidth-48,tag.."the tab rule returns to the column")
        check(S.tooltipMembership:IsVisible(),tag.."the Alerts controls show again")
    end
end

-- A long log: newest first, scroll bar and wheel, text narrowed for the bar.
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local p,s,S,e=boot({1284,800},locale,many(40))
    local tag="long "..locale..": "
    local pane=S.settings
    S.settingsTabs.changelog:Click()
    local first=field(pane,p.L("Version %s","40.0.0"))
    local second=field(pane,p.L("Version %s","39.0.0"))
    local last=field(pane,p.L("Version %s","1.0.0"))
    check(first and second and last,tag.."every entry is listed")
    local _,_,y1=first:GetPoint()
    local _,_,y2=second:GetPoint()
    local _,_,y3=last:GetPoint()
    check(y1==0 and -y2>0 and -y3>-y2,tag.."entries run newest first")
    local content=first:GetParent()
    local entries=p.Changelog.entries
    -- The shipped spacing, entry by entry: 18 px, the 1 px rule, 18 px, then the next version.
    local bottom=expectRows(p,content,entries[1],locale,first,tag)
    check(-y2==bottom+37,tag.."18 px, a rule and 18 px between two entries")
    local rules=rulesOf(content)
    check(#rules==#entries-1,tag.."one rule per gap between versions")
    local ruleW=first:GetWidth()
    for i,rule in ipairs(rules) do
        check(rule:IsShown() and rule:GetParent()==content and same(rule.color,p.colors.line),tag.."rule "..i.." shown in the line colour")
        check(rule:GetWidth()==ruleW and select(2,rule:GetPoint())==0,tag.."rule "..i.." spans the text width from the left edge")
    end
    check(select(3,rules[1]:GetPoint())==-(bottom+18),tag.."the first rule sits 18 px under the last bullet")
    check(-y2==-select(3,rules[1]:GetPoint())+1+18,tag.."the next heading sits 18 px under the rule")
    for i=2,#rules do
        check(select(3,rules[i]:GetPoint())<select(3,rules[i-1]:GetPoint()),tag.."rules run down in order")
    end
    check(field(content,LINES[locale][1]) and field(content,LINES[locale][3]),tag.."lines in the client language")
    -- The rules follow the bar-narrowed text width, also after a resize.
    e.UIParent:SetSize(724,800); S.Layout()
    for i,rule in ipairs(rulesOf(content)) do check(rule:GetWidth()==first:GetWidth(),tag.."rule "..i.." follows the text width after a resize") end
    e.UIParent:SetSize(1284,800); S.Layout()
    local view=content:GetParent()
    local bar=view.scrollbar
    local width=pane:GetWidth()-48
    check(first:GetWidth()==width-40,tag.."the text leaves room for the bar")
    local lastRows=expectRows(p,content,entries[#entries],locale,last,tag)
    check(content:GetHeight()==lastRows,tag.."the scroll height covers the last bullet of the last version")
    check(content:GetHeight()>view:GetHeight() and bar:IsShown() and view.EnableMouseWheelArgs[1]==true,tag.."an overflowing log scrolls")
    local range=view:GetVerticalScrollRange()
    check(bar.range==range,tag.."the bar range is the overflow")
    local travel=bar:GetHeight()-bar.thumb:GetHeight()
    s:fire(view,"OnMouseWheel",-1)
    check(view:GetVerticalScroll()==32 and bar.thumbTop==travel*32/range,tag.."the wheel scrolls the text and moves the thumb")
    for _=1,2000 do s:fire(view,"OnMouseWheel",-1) end
    check(view:GetVerticalScroll()==range and bar.thumbTop==travel,tag.."scrolling stops at the end")
    local cursor=bar.thumbTop+3
    bar.top=500; e.GetCursorPosition=function() return 0,(500-cursor)*bar:GetEffectiveScale() end
    s.leftDown=true; s:fire(bar.thumb,"OnMouseDown","LeftButton")
    bar.thumb.scripts.OnUpdate(bar.thumb,0)
    check(view:GetVerticalScroll()==range,tag.."pressing the thumb without moving leaves the text alone")
    cursor=-5000; bar.thumb.scripts.OnUpdate(bar.thumb,0)
    s.leftDown=false; s:fire(bar.thumb,"OnMouseUp","LeftButton")
    check(view:GetVerticalScroll()==0 and bar.thumbTop==0,tag.."dragging the thumb to the top scrolls the text to the start")

    -- Resizing on the tab: the box follows and the side pane stays away.
    e.UIParent:SetSize(724,800); S.Layout()
    check(not pane.side:IsShown() and first:GetWidth()==pane:GetWidth()-48-40,tag.."compact keeps the full-width box")
    e.UIParent:SetSize(1284,800); S.Layout()
    check(S.DetailWidth()==378 and not pane.side:IsShown() and first:GetWidth()==width-40,tag.."widening on the tab keeps the side pane hidden")
    S.settingsTabs.general:Click()
    check(pane.side:IsShown() and pane.side.sections.general:IsShown(),tag.."General gets its side pane back")
end

-- Sub-items: indented under their parent, no mark, wrapped, in all three languages and every layout mode, with and
-- without the scroll bar; plain lines around them unchanged.
local SUB={enUS={"Filler","Plain before","Parent line","First sub","Second sub","Plain after"},
    frFR={"Remplissage","Simple avant","Ligne parent","Premier sous","Deuxième sous","Simple après"},
    deDE={"Füllzeile","Einfach davor","Elternzeile","Erster Unterpunkt","Zweiter Unterpunkt","Einfach danach"}}
for _,locale in ipairs({"enUS","frFR","deDE"}) do
  for _,mode in ipairs(MODES) do
    for _,filler in ipairs({0,60}) do
    local section={kind="new"}
    for language,words in pairs(SUB) do
        local lines={}
        for i=1,filler do lines[i]=words[1].." "..i end
        lines[#lines+1]=words[2]; lines[#lines+1]={words[3],sub={words[4],words[5]}}; lines[#lines+1]=words[6]
        section[FIELD[language]]=lines
    end
    local words=SUB[locale]
    local entries={{version="2.0.0",sections={section}}}
    local p,s,S=boot(mode[2],locale,entries)
    local tag="sub-items "..locale.." "..mode[1].." "..mode[2][1].." filler "..filler..": "
    S.settingsTabs.changelog:Click()
    local heading=field(S.settings,p.L("Version %s","2.0.0"))
    local content=heading:GetParent()
    local view=content:GetParent()
    check(view.scrollbar:IsShown()==(filler>0),tag.."the scroll bar shows only for the long log")
    local function at(text)
        local node=field(content,text)
        check(node,tag.."shows "..text)
        local _,x,y=node:GetPoint()
        return node,x,-y
    end
    local before,bx,by=at(words[2])
    local parent,px,py=at(words[3])
    local sub1,x1,y1=at(words[4])
    local sub2,x2,y2=at(words[5])
    local after,ax,ay=at(words[6])
    check(bx==14 and px==14 and ax==14,tag.."plain and parent lines keep the bullet indent")
    check(x1==px+14 and x2==px+14,tag.."sub-items sit one indent deeper than their parent")
    check(py>by and y1>py and y2>y1 and ay>y2,tag.."order: plain, parent, subs, plain")
    check(y1==py+math.ceil(parent:GetStringHeight())+5,tag.."the first sub-item sits 5 px under its parent")
    check(y2==y1+math.ceil(sub1:GetStringHeight())+5,tag.."sub-items are 5 px apart")
    check(ay==y2+math.ceil(sub2:GetStringHeight())+8,tag.."the next line sits 8 px under the last sub-item")
    for _,sub in ipairs({sub1,sub2}) do
        check(sub.SetWordWrapArgs[1]==true and sub:GetWidth()==parent:GetWidth()-14 and sub.justifyH=="LEFT",tag.."sub-items wrap in a column one indent narrower than their parent")
    end
    check(same(sub1.textColor,p.colors.body),tag.."sub-items use the body color")
    local marks,markYs=0,{}
    walk(content,function(node) if node.kind=="FontString" and node:GetText()=="-" then marks=marks+1; markYs[select(3,node:GetPoint())]=true end end)
    check(marks==filler+3 and not markYs[-y1] and not markYs[-y2],tag.."one mark per top-level line, none on a sub-item row")
    check(content:GetHeight()==ay+math.ceil(after:GetStringHeight()),tag.."the scroll height covers the last line")
    end
  end
end

-- The shipped log: the tab opens and lists every version.
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local p,s,S=boot({484,800},locale)
    S.settingsTabs.changelog:Click()
    check(#p.Changelog.entries>=1,"shipped "..locale..": the log has entries")
    for _,entry in ipairs(p.Changelog.entries) do
        check(field(S.settings,p.L("Version %s",entry.version)),"shipped "..locale..": version "..entry.version.." is listed")
        local content=field(S.settings,p.L("Version %s",entry.version)):GetParent()
        for _,section in ipairs(entry.sections) do
            check(field(content,HEADING[locale][section.kind]),"shipped "..locale..": "..entry.version.." lists the "..section.kind.." heading")
            for _,line in ipairs(section[FIELD[locale]]) do
                for _,shown in ipairs({type(line)=="table" and line[1] or line,table.unpack(type(line)=="table" and line.sub or {})}) do
                    check(field(content,shown),"shipped "..locale..": "..entry.version.." lists: "..shown)
                end
            end
        end
    end
end

check(H.forbiddenCalls==0,"no forbidden native call")
-- Save reminder row: subtitle in English and French.
for locale,text in pairs({
    enUS="Reminds you to save every 45 minutes if a change was detected. WoW still saves for you when you leave the game.",
    frFR="Vous rappelle de sauvegarder toutes les 45 minutes si un changement a été détecté. WoW sauvegarde quand même quand vous quittez le jeu."}) do
    local _,_,S=boot(nil,locale)
    S.settingsTabs.general:Click()
    check(field(S.settings,text),"save reminder subtitle shown in "..locale)
end

print(("RESULT settings-changelog %d passed"):format(count))
