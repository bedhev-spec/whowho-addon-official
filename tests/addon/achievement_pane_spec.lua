-- Achievements page: nav item, title and earned count. Simulated widgets; client checks are pending.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local function boot(viewport,language)
    local p,s,e=H.fresh(root,nil,viewport,{region=3,time=1000})
    e.GetLocale=function() return language or "enUS" end
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    return p,s,e,p.Shell
end
local function visibleTotal(p)
    local n=0
    for _,row in ipairs(p.AchievementCatalog.list) do if not row.pending then n=n+1 end end
    return n
end
local function earnedTotal(p)
    local n=0
    for _,row in ipairs(p.AchievementCatalog.list) do
        if not row.pending and p.Achievements.state(row.id)=="earned" then n=n+1 end
    end
    return n
end

-- The hidden rule waits on step 17: 34 catalog rows, 33 shown.
do
    local p=boot()
    check(#p.AchievementCatalog.list==34 and visibleTotal(p)==33,"one pending row, 33 shown")
end

for _,language in ipairs({"enUS","frFR"}) do
    for _,case in ipairs({{"wide",1284},{"intermediate",1054},{"compact",724}}) do
        local p,s,e,S=boot({case[2],800},language)
        local tag=" "..language.." "..case[1]
        local nav,I=S.navFrame:GetWidth(),p.LayoutMetrics.frameInset
        local button=S.nav.achievements
        local fr=language=="frFR"
        -- Nav item sits between Encounters and Settings with the trophy glyph.
        check(button and button.index==S.nav.encounters.index+1 and S.nav.settings.index==button.index+1,"nav order"..tag)
        check(button.icon.texCoord[3]==(5*32+4)/256 and button.icon.texCoord[1]==4/128,"trophy glyph"..tag)
        check(button.caption=="Achievements" and p.L(button.caption)==(fr and "Succès" or "Achievements"),"nav caption"..tag)
        if nav==p.LayoutMetrics.compactNavWidth then
            e.GameTooltip:Hide(); s:fire(button,"OnEnter")
            check(e.GameTooltip:IsShown() and e.GameTooltip:GetText()==p.L("Achievements"),"compact tooltip"..tag)
            s:fire(button,"OnLeave")
        end
        -- Page: shown alone, full width, title and count.
        local pane=S.achievements
        check(not pane:IsShown(),"hidden until chosen"..tag)
        button:Click()
        check(pane:IsShown() and not S.settings:IsShown() and not S.encounters:IsShown() and not S.list:IsShown(),"page replaces the others"..tag)
        check(pane:GetWidth()==S.window:GetWidth()-nav-2*I and select(2,pane:GetPoint())==I+nav,"full width"..tag)
        check(pane.title:GetText()==(fr and "Succès" or "Achievements"),"title text"..tag)
        local total,earned=visibleTotal(p),earnedTotal(p)
        check(earned==1 and p.Achievements.state("whowho.thanks")=="earned","first run earned Thanks"..tag)
        check(pane.count:GetText()==(fr and ("%d sur %d obtenus") or ("%d of %d earned")):format(earned,total),"count text"..tag..": "..pane.count:GetText())
        S.nav.settings:Click()
        check(not pane:IsShown(),"hidden again"..tag)
    end
end

-- The count follows the engine on Refresh.
do
    local p,_,_,S=boot()
    S.nav.achievements:Click()
    check(S.achievements.count:GetText()=="1 of 33 earned","one earned at first run")
    local record=p.manual.save(nil,"friend","Frab Tester","note")
    check(record~=nil and p.Achievements.state("friend.hello-stranger")=="earned","a friend earns Hello, Stranger!")
    check(S.achievements.count:GetText()=="1 of 33 earned","no repaint before Refresh")
    S.achievements:Refresh()
    check(S.achievements.count:GetText()=="2 of 33 earned","Refresh repaints the count")
    -- Reopening the window on this page repaints it too.
    S.window:Hide()
    p.manual.save(nil,"blacklist","Frcd Tester","note",nil,{"griefing"})
    p.Toggle()
    check(S.achievements.count:GetText()=="3 of 33 earned","opening the window repaints the page, got "..S.achievements.count:GetText())
end

print(("RESULT achievement-pane %d passed"):format(count))
