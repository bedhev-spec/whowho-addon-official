-- Settings > Encounters > Groups: the stay choice (5 / 10 / 15 min) saves, shows the saved value and reaches the recorder. Simulated, not client-verified.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

-- size: the Settings pane size to arrange at; nil keeps the window's own (viewport) size.
local function boot(saved,locale,viewport,size)
    local p,s,e=H.fresh(root,saved,viewport,{region=3,time=100})
    if locale then e.GetLocale=function() return locale end end
    s:event("ADDON_LOADED","WhoWho")
    p.Toggle()
    local S=p.Shell
    S.window:Show()
    S.nav.settings:Click()
    S.settingsTabs.encounters:Click()
    if size or not viewport then S.settings:SetSize(size or 900,900); S.settings:Arrange(size or 900) end
    return p,s,S,e
end
local function texts(frame,out)
    out=out or {}
    for _,child in ipairs(frame.children or {}) do
        if child.kind=="FontString" and child:IsVisible() and child:GetText() then out[child:GetText()]=child end
        texts(child,out)
    end
    return out
end
-- The switch buttons by caption.
local function buttons(switch)
    local map={}
    for _,child in ipairs(switch.children) do
        if child.label then map[child.label:GetText()]=child end
    end
    return map
end
local function same(a,b) for i=1,3 do if math.abs(a[i]-b[i])>1e-6 then return false end end return true end
-- The caption of the one painted button, or nil.
local function chosen(p,switch)
    local found
    for caption,button in pairs(buttons(switch)) do
        if same(button.baseColor,p.colors.copper) then
            if found then return nil end
            found=caption
        end
    end
    return found
end
-- Distance from the top of the page (harness: GetPoint gives point, x, y).
local function top(widget) local pt={widget:GetPoint(#widget.points)}; return -pt[3] end

-- English: a fresh save shows 10 min, and each click saves and paints.
do
    local p,_,S=boot()
    local all=texts(S.settings)
    check(all["Groups"] and all["Record a player after"],"the Groups band and the label are shown")
    check(all["They must stay this long in the group. This avoids recording a layer change or a group formed for a single monster. The same stay applies to your team in battlegrounds and arenas."],"the help line is shown")
    local switch=S.groupDwell
    local b=buttons(switch)
    check(b["5 min"] and b["10 min"] and b["15 min"] and not b["2 min"] and chosen(p,switch)=="10 min","three choices, 10 min painted on a fresh save")
    check(p.db.groupDwell==600,"fresh save: 600")
    b["15 min"]:Click()
    check(p.db.groupDwell==900 and chosen(p,switch)=="15 min","15 min saves 900 and paints")
    b["5 min"]:Click()
    check(p.db.groupDwell==300 and chosen(p,switch)=="5 min","5 min saves 300 and paints")
    b["10 min"]:Click()
    check(p.db.groupDwell==600 and chosen(p,switch)=="10 min","10 min saves 600 and paints")
end

-- The row sits under the Groups band, which follows Group browser; General no longer has them.
do
    local p,_,S=boot()
    local all=texts(S.settings)
    local browser,groups=all["Group browser"],all["Groups"]
    check(browser and groups,"the two bands are shown")
    browser,groups=browser:GetParent(),groups:GetParent()
    local row=S.groupDwell:GetParent()
    check(top(browser)<top(groups) and top(groups)<top(row),"Groups comes after Group browser, its row under it")
    check(row:IsVisible() and row:GetWidth()==groups:GetWidth(),"the row is as wide as the band")
    check(all["Record a player after"]:GetWidth()+14<=row:GetWidth()-14-S.groupDwell:GetWidth(),"the label stops before the switch")
    for _,tab in ipairs({"alerts","friends","general","changelog"}) do
        S.settingsTabs[tab]:Click()
        check(not row:IsVisible() and not texts(S.settings)["Groups"],"no Groups band or stay row on the "..tab.." tab")
    end
end

-- The narrowest window: the switch goes under the text, which keeps a readable column and a sane row height.
for _,case in ipairs({{"English",nil,"Record a player after"},{"French","frFR","Enregistrer un joueur après"},{"German","deDE","Spieler erfassen nach"}}) do
    local p,_,S=boot(case[2] and {language=case[2]} or nil,case[2],{496,800})
    local row,switch=S.groupDwell:GetParent(),S.groupDwell
    local all=texts(S.settings)
    local heading=all[case[3]]
    local help=all[case[2]=="deDE" and p.L("They must stay this long in the group. This avoids recording a layer change or a group formed for a single monster. The same stay applies to your team in battlegrounds and arenas.")
        or case[2] and "Il doit rester ce temps dans le groupe. Évite d’enregistrer un changement de couche ou un groupe formé pour un seul monstre. Même durée pour votre équipe en champ de bataille et en arène."
        or "They must stay this long in the group. This avoids recording a layer change or a group formed for a single monster. The same stay applies to your team in battlegrounds and arenas."]
    check(heading and help and row:IsVisible(),case[1]..": the row is shown at 496")
    check(row:GetWidth()<400,case[1]..": fixture, a compact Settings pane")
    check(heading:GetWidth()>=180 and help:GetWidth()>=180,case[1]..": the text column is at least 180 wide, got "..heading:GetWidth())
    check(row:GetHeight()<=150,case[1]..": the row is at most 150 high, got "..row:GetHeight())
    -- GetPoint gives point,x,y; with an anchor frame, point,frame,relativePoint,x,y.
    local function at(w)
        local pt={w:GetPoint(#w.points)}
        if type(pt[2])=="number" then return pt[2],-pt[3] end
        return pt[4],-pt[5]
    end
    local _,helpTop=at(help)
    local switchX,switchTop=at(switch)
    check(switchTop>=helpTop+help:GetHeight(),case[1]..": the switch starts under the help text")
    check(switchX>=0 and switchX+switch:GetWidth()<=row:GetWidth() and switchTop+switch:GetHeight()<=row:GetHeight(),case[1]..": the switch stays inside the row")
    check(heading:GetWidth()+14<=row:GetWidth()-14,case[1]..": the heading fits the row")
    check(top(row)+row:GetHeight()<=S.settings:GetHeight(),case[1]..": the row ends inside the page")
    buttons(switch)["15 min"]:Click()
    check(p.db.groupDwell==900 and chosen(p,switch)=="15 min",case[1]..": the stacked switch still saves and paints")
end

-- A saved choice is shown on the next login; a value that is not a choice shows 10 min.
for _,case in ipairs({{120,"10 min"},{300,"5 min"},{600,"10 min"},{900,"15 min"},{999,"10 min"},{"300","10 min"},{true,"10 min"}}) do
    local p,_,S=boot({groupDwell=case[1]})
    check(chosen(p,S.groupDwell)==case[2],"saved "..tostring(case[1]).." shows "..case[2])
end

-- A save with the old 2 min shows 10 min; 5 or 15 then saves and survives another boot.
for _,case in ipairs({{"5 min",300},{"15 min",900}}) do
    local p,_,S=boot({groupDwell=120})
    check(p.db.groupDwell==600 and chosen(p,S.groupDwell)=="10 min","an old 2 min save paints 10 min")
    buttons(S.groupDwell)[case[1]]:Click()
    check(p.db.groupDwell==case[2],"after an old save, "..case[1].." saves")
    local q,_,T=boot(p.db)
    check(q.db.groupDwell==case[2] and chosen(q,T.groupDwell)==case[1],case[1].." survives another boot")
end

-- A click reaches the live recorder: the new choice is read at the next check.
do
    local p,_,S=boot({groupDwell=900})
    local calls=0
    local real=p.manual.groupRecorder.schedule
    p.manual.groupRecorder.schedule=function(...) calls=calls+1; return real(...) end
    buttons(S.groupDwell)["5 min"]:Click()
    check(p.db.groupDwell==300 and calls==1,"a click saves the value and asks the recorder to re-read once")
end

-- A click that cannot save keeps the saved value, painted and in the db: no recorder, or a save that fails.
do
    local p,_,S=boot()
    p.manual.groupRecorder=nil
    buttons(S.groupDwell)["15 min"]:Click()
    check(p.db.groupDwell==600 and chosen(p,S.groupDwell)=="10 min","no recorder: the click saves nothing and 10 min stays painted")
end
do
    local p,_,S=boot()
    local calls=0
    p.manual.groupRecorder.setDwell=function() calls=calls+1; return false end
    buttons(S.groupDwell)["15 min"]:Click()
    check(calls==1 and p.db.groupDwell==600 and chosen(p,S.groupDwell)=="10 min","a refused save keeps 10 min saved and painted")
end

-- A hidden switch ignores clicks.
do
    local p,_,S=boot()
    S.settingsTabs.alerts:Click()
    local b=buttons(S.groupDwell)
    b["15 min"]:Click()
    check(p.db.groupDwell==600,"a click while the Encounters tab is hidden changes nothing")
end

-- French.
do
    local p,_,S=boot({language="frFR"},"frFR")
    local all=texts(S.settings)
    check(all["Groupes"] and all["Enregistrer un joueur après"],"French band and label")
    check(all["Il doit rester ce temps dans le groupe. Évite d’enregistrer un changement de couche ou un groupe formé pour un seul monstre. Même durée pour votre équipe en champ de bataille et en arène."],"French help line")
    local b=buttons(S.groupDwell)
    check(b["5 min"] and b["10 min"] and b["15 min"] and chosen(p,S.groupDwell)=="10 min","French choices, 10 min painted")
    check(not all["Groups"] and not all["Record a player after"],"no English text left on the row")
    b["15 min"]:Click()
    check(p.db.groupDwell==900 and chosen(p,S.groupDwell)=="15 min","French: a click saves and paints")
end

print(string.format("RESULT settings-group-dwell %d passed 0 failed",count))
