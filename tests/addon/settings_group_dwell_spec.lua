-- Settings > General > Groups: the stay choice (2 / 5 / 10 min) saves, shows the saved value and reaches the recorder. Simulated, not client-verified.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local function boot(saved,locale)
    local p,s,e=H.fresh(root,saved,nil,{region=3,time=100})
    if locale then e.GetLocale=function() return locale end end
    s:event("ADDON_LOADED","WhoWho")
    p.Toggle()
    local S=p.Shell
    S.window:Show()
    S.nav.settings:Click()
    S.settingsTabs.general:Click()
    S.settings:SetSize(900,900); S.settings:Arrange(900)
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

-- English: a fresh save shows 5 min, and each click saves and paints.
do
    local p,_,S=boot()
    local all=texts(S.settings)
    check(all["Groups"] and all["Record a player after"],"the Groups band and the label are shown")
    check(all["They must stay this long in the group. This avoids recording a layer change or a group formed for a single monster."],"the help line is shown")
    local switch=S.groupDwell
    local b=buttons(switch)
    check(b["2 min"] and b["5 min"] and b["10 min"] and chosen(p,switch)=="5 min","three choices, 5 min painted on a fresh save")
    check(p.db.groupDwell==300,"fresh save: 300")
    b["10 min"]:Click()
    check(p.db.groupDwell==600 and chosen(p,switch)=="10 min","10 min saves 600 and paints")
    b["2 min"]:Click()
    check(p.db.groupDwell==120 and chosen(p,switch)=="2 min","2 min saves 120 and paints")
    b["5 min"]:Click()
    check(p.db.groupDwell==300 and chosen(p,switch)=="5 min","5 min saves 300 and paints")
end

-- The row sits between Address book and Mute chat.
do
    local p,_,S=boot()
    local all=texts(S.settings)
    -- A caption sits inside its band frame, so the bands themselves are compared.
    local book,groups,mute=all["Address book"],all["Groups"],all["Mute chat"]
    check(book and groups and mute,"the three bands are shown")
    book,groups,mute=book:GetParent(),groups:GetParent(),mute:GetParent()
    local row=S.groupDwell:GetParent()
    check(top(book)<top(groups) and top(groups)<top(row) and top(row)<top(mute),"Groups comes after Address book and before Mute chat, its row under it")
    check(row:IsVisible() and row:GetWidth()==groups:GetWidth(),"the row is as wide as the band")
    check(all["Record a player after"]:GetWidth()+14<=row:GetWidth()-14-S.groupDwell:GetWidth(),"the label stops before the switch")
end

-- A saved choice is shown on the next login; a value that is not a choice shows 5 min.
for _,case in ipairs({{120,"2 min"},{300,"5 min"},{600,"10 min"},{999,"5 min"},{"600","5 min"},{true,"5 min"}}) do
    local p,_,S=boot({groupDwell=case[1]})
    check(chosen(p,S.groupDwell)==case[2],"saved "..tostring(case[1]).." shows "..case[2])
end

-- A click reaches the live recorder: the new choice is read at the next check.
do
    local p,_,S=boot({groupDwell=600})
    local calls=0
    local real=p.manual.groupRecorder.schedule
    p.manual.groupRecorder.schedule=function(...) calls=calls+1; return real(...) end
    buttons(S.groupDwell)["5 min"]:Click()
    check(p.db.groupDwell==300 and calls==1,"a click saves the value and asks the recorder to re-read once")
end

-- A hidden switch ignores clicks.
do
    local p,_,S=boot()
    S.settingsTabs.alerts:Click()
    local b=buttons(S.groupDwell)
    b["10 min"]:Click()
    check(p.db.groupDwell==300,"a click while the General tab is hidden changes nothing")
end

-- French.
do
    local p,_,S=boot({language="frFR"},"frFR")
    local all=texts(S.settings)
    check(all["Groupes"] and all["Enregistrer un joueur après"],"French band and label")
    check(all["Il doit rester ce temps dans le groupe. Évite d’enregistrer un changement de couche ou un groupe formé pour un seul monstre."],"French help line")
    local b=buttons(S.groupDwell)
    check(b["2 min"] and b["5 min"] and b["10 min"] and chosen(p,S.groupDwell)=="5 min","French choices, 5 min painted")
    check(not all["Groups"] and not all["Record a player after"],"no English text left on the row")
    b["10 min"]:Click()
    check(p.db.groupDwell==600 and chosen(p,S.groupDwell)=="10 min","French: a click saves and paints")
end

print(string.format("RESULT settings-group-dwell %d passed 0 failed",count))
