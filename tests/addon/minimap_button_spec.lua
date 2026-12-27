-- The setting that hides the minimap button: login, the Settings toggle, the other ways in and the row's place. Simulated widgets.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/skin_support.lua")(root,H)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local function boot(prefs)
    local p,s,e=H.fresh(root,prefs,{1280,800},{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho")
    return p,s,e
end
local function general(p)
    p.Toggle()
    local S=p.Shell
    S.nav.settings:Click(); S.settingsTabs.general:Click()
    return S
end
local function anchor(b) local a={b:GetPoint(1)}; return #b.points,a[1],a[2],a[3],a[4],a[5] end
local function same(a,b) for i=1,6 do if a[i]~=b[i] then return false end end return true end

-- Login: only a saved false hides it.
for _,case in ipairs({{nil,true,"absent"},{true,true,"true"},{false,false,"false"},{0,true,"wrong type"}}) do
    local p=boot({minimapButton=case[1],minimapAngle=40})
    check(p.Launcher.button:IsShown()==case[2] and p.db.minimapButton==case[2],"login, "..case[3])
    check(p.db.minimapAngle==40,"angle kept, "..case[3])
end

-- The Settings toggle, then a login with what it saved.
do
    local p,s,e=boot({minimapAngle=40})
    local S=general(p)
    local b,box=p.Launcher.button,S.minimapButton
    local before={anchor(b)}
    check(box:IsVisible() and box:GetChecked() and b:IsShown(),"on by default")
    box:Click()
    check(not b:IsShown() and p.db.minimapButton==false and not box:GetChecked(),"off hides at once")
    check(p.db.minimapAngle==40 and same(before,{anchor(b)}),"off keeps angle and anchor")
    s:fire(e.Minimap,"OnSizeChanged")
    check(not b:IsShown(),"a minimap size change does not show it")
    before={anchor(b)}
    box:Click()
    check(b:IsShown() and p.db.minimapButton==true and box:GetChecked(),"on shows at once")
    check(p.db.minimapAngle==40 and same(before,{anchor(b)}),"on keeps angle and anchor")
    box:Click()
    local later,_,le=boot({minimapButton=p.db.minimapButton,minimapAngle=p.db.minimapAngle})
    check(not later.Launcher.button:IsShown() and later.db.minimapButton==false,"the next login stays hidden")
    general(later).minimapButton:Click()
    local at={anchor(later.Launcher.button)}
    check(at[3]==le.Minimap,"anchored to the minimap")
    at[3]=e.Minimap -- each boot has its own Minimap
    check(later.Launcher.button:IsShown() and same(before,at),"turned on after a hidden login, it shows at its saved place")
end

-- Hidden: the slash command and the Options > AddOns button still open the window.
do
    local p,_,e=boot({minimapButton=false})
    e.SlashCmdList.WHOWHOPREVIEW()
    check(p.Shell.window:IsShown(),"/wwpreview opens the window")
    p.Shell.window:Hide()
    p.GameOptions.click()
    check(p.Shell.window:IsShown() and p.Shell.section=="settings","the AddOns button opens Settings")
end

-- No button (its boot step failed): the toggle still saves and raises nothing.
do
    local p,s=boot({})
    local reports={}
    s.errorHandler=function(err) reports[#reports+1]=tostring(err) end
    local S=general(p)
    p.Launcher.button=nil
    check(pcall(S.minimapButton.Click,S.minimapButton) and p.db.minimapButton==false,"off without a button")
    check(pcall(S.minimapButton.Click,S.minimapButton) and p.db.minimapButton==true,"on without a button")
    check(#reports==0,"nothing reported")
end

-- The row sits under the scale slider and above World sightings, in both themes, languages and row densities.
local function y(f) return -f.points[#f.points][3] end
-- Literal texts: a missing French key would pass through P.L.
local TEXTS={
    enUS={"Show minimap button","Without it, open WhoWho with /wwpreview or from the game's Options > AddOns."},
    frFR={"Afficher le bouton de la minicarte","Sans lui, ouvrez WhoWho avec /wwpreview ou depuis Options > AddOns du jeu."},
    deDE={"Minimap-Button anzeigen","Ohne ihn: WhoWho mit /wwpreview oder im Spiel über Optionen > AddOns öffnen."},
}
for _,theme in ipairs({"whowho","forever"}) do
    for _,language in ipairs({"enUS","frFR","deDE"}) do
        local p,s,_,S=K.boot(1284,theme=="forever" and {theme="forever"} or {},nil,language)
        S.SetSection("settings"); S.settingsTabs.general:Click(); S.layoutMode="compact"
        check((theme=="forever")==(p.ForeverSkin.active()==true),theme.." is running")
        local world
        for _,node in ipairs(s.nodes) do
            if node.topEdge and node.caption and node.caption:GetText()==p.L("World sightings") then world=node end
        end
        -- {window width, gap after the slider, gap before the next band}
        for _,case in ipairs({{472,34,10},{900,42,16}}) do
            S.settings:SetSize(case[1],700); S.settings:Arrange(case[1])
            local row,slider=S.minimapButton,S.scaleSlider
            local tag=theme.." "..language.." "..case[1]
            local sliderTop=y(slider)-4
            check(y(row)==sliderTop+case[2] and y(row)>=sliderTop+32,"row under the slider, "..tag)
            check(y(world)==y(row)+row:GetHeight()+case[3],"World sightings follows the row, "..tag)
            check(row.label:GetText()==TEXTS[language][1],"row title, "..tag)
            check(row.help:IsShown() and row.help:GetText()==TEXTS[language][2],"row description, "..tag)
        end
    end
end

print("RESULT minimap_button "..count.." passed")
