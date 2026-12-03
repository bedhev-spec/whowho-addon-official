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
-- The 1 px rule under the tabs.
local function tabRule(pane)
    for _,child in ipairs(pane.children) do
        if child.kind=="Texture" and child:GetHeight()==1 and child.points[1] and child.points[1][3]==-110 then return child end
    end
end
local function many(n)
    local entries={}
    for i=1,n do
        entries[i]={version=(n-i+1)..".0.0",en={"English line "..i,"Second line"},fr={"Ligne française "..i,"Deuxième ligne"}}
    end
    return entries
end

local MODES={
    {"wide",{1284,800},378},
    {"intermediate",{1064,800},300},
    {"compact",{724,800},0},
    {"compact",{484,800},0},
}
local CAPTION={enUS="Change log",frFR="Nouveautés"}

for _,locale in ipairs({"enUS","frFR"}) do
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
        local _,generalX=S.settingsTabs.general:GetPoint()
        check(tabX>=generalX+S.settingsTabs.general:GetWidth() and tabX+tab:GetWidth()<=width-24,tag.."tab follows General and fits")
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
        check(y==135 and y+h==height-24,tag.."the box runs from under the tabs to the bottom padding")
        local vx,vy,vw,vh=rect(view)
        check(vx==x+13 and vy==y+7 and vh==h-14 and vw==w-14,tag.."the text sits inside the note insets")
        check(view.SetClipsChildrenArgs[1]==true,tag.."the view clips its text")

        -- Content: the entry in the client language, as read-only text.
        local body=field(pane,"- "..table.concat(locale=="frFR" and M.entries[1].fr or M.entries[1].en,"\n- "))
        check(body and body:GetParent()==content and same(body.textColor,C.body),tag.."the lines use the note text colour")
        check(heading:GetWidth()==w-26 and body:GetWidth()==w-26,tag.."text width without a bar")
        local _,_,headingY=heading:GetPoint()
        local _,_,bodyY=body:GetPoint()
        check(headingY==0 and -bodyY==math.ceil(heading:GetStringHeight())+6,tag.."the lines sit 6 px under their heading")
        for _,text in ipairs({heading,body}) do
            check(text.justifyH=="LEFT" and text.SetWordWrapArgs[1]==true,tag.."the text is left-aligned and wraps")
        end
        local inputs,texts=0,0
        walk(page,function(node)
            if node.kind=="EditBox" then inputs=inputs+1 end
            if node.kind=="FontString" then texts=texts+1 end
        end)
        check(inputs==0 and texts==2*#M.entries,tag.."no edit box: a heading and one text per entry")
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
for _,locale in ipairs({"enUS","frFR"}) do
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
    local firstBody=field(pane,locale=="frFR" and "- Ligne française 1\n- Deuxième ligne" or "- English line 1\n- Second line")
    local _,_,bodyY=firstBody:GetPoint()
    check(-bodyY==math.ceil(first:GetStringHeight())+6,tag.."6 px between a heading and its lines")
    check(-y2==-bodyY+math.ceil(firstBody:GetStringHeight())+16,tag.."16 px between two entries")
    check(field(pane,locale=="frFR" and "- Ligne française 1\n- Deuxième ligne" or "- English line 1\n- Second line"),tag.."lines in the client language")
    local content=first:GetParent()
    local view=content:GetParent()
    local bar=view.scrollbar
    local width=pane:GetWidth()-48
    check(first:GetWidth()==width-40,tag.."the text leaves room for the bar")
    check(content:GetHeight()>view:GetHeight() and bar:IsShown() and view.EnableMouseWheelArgs[1]==true,tag.."an overflowing log scrolls")
    local range=view:GetVerticalScrollRange()
    check(bar.range==range,tag.."the bar range is the overflow")
    local travel=bar:GetHeight()-bar.thumb:GetHeight()
    s:fire(view,"OnMouseWheel",-1)
    check(view:GetVerticalScroll()==32 and bar.thumbTop==travel*32/range,tag.."the wheel scrolls the text and moves the thumb")
    for _=1,200 do s:fire(view,"OnMouseWheel",-1) end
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

-- The shipped log: the tab opens and lists every version.
for _,locale in ipairs({"enUS","frFR"}) do
    local p,s,S=boot({484,800},locale)
    S.settingsTabs.changelog:Click()
    check(#p.Changelog.entries>=1,"shipped "..locale..": the log has entries")
    for _,entry in ipairs(p.Changelog.entries) do
        check(field(S.settings,p.L("Version %s",entry.version)),"shipped "..locale..": version "..entry.version.." is listed")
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
