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

-- Frames of the list: bands (caption and count), rows (one per achievement), in layout order.
local function parts(pane)
    local bands,rows={}, {}
    for _,child in ipairs(pane.content.children) do
        if child.entry then rows[#rows+1]=child
        elseif child.caption then bands[#bands+1]=child end
    end
    return bands,rows
end
local function rowOf(rows,id)
    for _,row in ipairs(rows) do if row.entry.id==id then return row end end
end
local function same(a,b)
    for i=1,4 do if math.abs((a[i] or 1)-(b[i] or 1))>1e-6 then return false end end
    return true
end

-- Bands, counts and hidden rows.
for _,language in ipairs({"enUS","frFR"}) do
    local p,_,_,S=boot(nil,language)
    local fr=language=="frFR"
    local pane=S.achievements
    S.nav.achievements:Click()
    local bands,rows=parts(pane)
    local names=fr and {"WhoWho","Classes","Amis","Liste noire"} or {"WhoWho","Classes","Friends","Blacklist"}
    local sizes={4,10,10,9}
    check(#bands==4 and #rows==33,"four bands and 33 rows "..language)
    for i,band in ipairs(bands) do
        check(band.caption:GetText()==names[i],"band caption "..i.." "..language)
        local earned=i==1 and 1 or 0
        local text=fr and ("%d sur %d obtenus") or ("%d of %d earned")
        check(band.count:GetText()==text:format(earned,sizes[i]) and band.count:IsShown(),"band count "..i.." "..language..": "..tostring(band.count:GetText()))
    end
    check(rowOf(rows,"blacklist.nothing-personal")==nil,"the pending row is not built "..language)
    check(rowOf(rows,"blacklist.fool-me-twice")~=nil,"a ruled row is built "..language)
    local thanks=rowOf(rows,"whowho.thanks")
    check(thanks.title:GetText()==p.L("Thanks for Sticking Around") and thanks.line:GetText()==p.L("Use WhoWho after the Ledger update."),"row text "..language)
    check(thanks.title:GetText()==(fr and "Merci d’être resté" or "Thanks for Sticking Around"),"row title language "..language)
end

-- Art: every row shows its own medallion file, named from the catalog art.
do
    local p,_,_,S=boot()
    S.nav.achievements:Click()
    local _,rows=parts(S.achievements)
    for _,row in ipairs(rows) do
        check(row.medal.art.texture==p.media.."Achievement-"..(row.entry.art:gsub("/","-"))..".tga","art path of "..row.entry.id)
    end
    check(rowOf(rows,"class.hunter").medal.art.texture==p.media.."Achievement-classe-hunt.tga","folder name kept")
end

-- States: earned, in progress, locked.
for _,language in ipairs({"enUS","frFR"}) do
    local p,_,e,S=boot(nil,language)
    local fr=language=="frFR"
    local C=p.colors
    -- The earned time is the saved server time; the status shows the day without the hour.
    e.date=function(format,at) check(format=="%d/%m/%Y %H:%M" and at==1000,"date asked for the saved time"); return "02/12/2026 14:30" end
    p.manual.save(nil,"friend","Frab Tester","note")
    S.nav.achievements:Click()
    local _,rows=parts(S.achievements)
    local day="02/12/2026"
    local earned=rowOf(rows,"whowho.thanks")
    check(earned.medal.art.desaturated==false and same(earned.medal.art.vertexColor,{1,1,1,1}),"earned medallion is full colour "..language)
    check(not earned.medal.badge:IsShown() and not earned.track:IsShown(),"earned has no badge and no bar "..language)
    check(earned.status:GetText()==(fr and "Obtenu · " or "Earned · ")..day,"earned status "..language..": "..earned.status:GetText())
    check(same(earned.title.textColor,C.text) and same(earned.status.textColor,C.favorite),"earned colours "..language)
    local progress=rowOf(rows,"friend.booked-solid")
    check(progress.medal.art.desaturated==true and same(progress.medal.art.vertexColor,{1,1,1,1}),"progress medallion is desaturated only "..language)
    check(not progress.medal.badge:IsShown() and progress.track:IsShown() and progress.fill:IsShown(),"progress shows a bar, no badge "..language)
    check(progress.status:GetText()==(fr and "En cours · 1/25" or "In progress · 1/25"),"progress status "..language)
    check(progress.fill:GetWidth()==math.floor(progress.track:GetWidth()/25) and progress.track:GetWidth()==progress.statusWidth,"bar is 1/25 of the status column "..language)
    check(same(progress.fill.color,C.copper) and same(progress.title.textColor,C.body),"copper bar "..language)
    local locked=rowOf(rows,"class.rogue")
    check(locked.medal.art.desaturated==true and same(locked.medal.art.vertexColor,{.62,.62,.62,1}),"locked medallion is desaturated and dimmed "..language)
    check(locked.medal.badge:IsShown() and not locked.track:IsShown() and not locked.fill:IsShown(),"locked shows the badge only "..language)
    check(locked.status:GetText()==(fr and "Verrouillé" or "Locked"),"locked status "..language)
    check(same(locked.status.textColor,C.muted),"locked status colour "..language)
    local glyph
    for _,child in ipairs(locked.medal.badge.children) do if child.texCoord and child.texture==p.media.."LedgerGlyphs.tga" then glyph=child end end
    check(glyph and glyph.texCoord[1]==(1*32+4)/128 and glyph.texCoord[3]==(5*32+4)/256,"lock glyph on the badge "..language)
end

-- A state change repaints on Refresh: a locked row becomes earned and the counts follow.
do
    local p,_,_,S=boot()
    S.nav.achievements:Click()
    local pane=S.achievements
    local bands,rows=parts(pane)
    local row=rowOf(rows,"friend.hello-stranger")
    check(row.status:GetText()=="Locked","Hello, Stranger! starts locked")
    p.manual.save(nil,"friend","Frab Tester","note")
    check(row.status:GetText()=="Locked","no repaint before Refresh")
    pane:Refresh()
    check(row.status:GetText()=="Earned","earned after Refresh, no date when the clock text is unavailable")
    check(bands[3].count:GetText()=="1 of 10 earned" and pane.count:GetText()=="2 of 33 earned","counts follow the engine")
    check(rowOf(rows,"friend.booked-solid").status:GetText()=="In progress · 1/25","progress shows after the first friend")
end

-- Scrolling list: rows follow their band in 80 px steps, the page scrolls and keeps its scrollbar.
for _,case in ipairs({{"wide",1284},{"intermediate",1054},{"compact",724}}) do
    local p,_,_,S=boot({case[2],800})
    S.nav.achievements:Click()
    local pane=S.achievements
    local bands,rows=parts(pane)
    local tag=" "..case[1]
    local contentWidth=pane:GetWidth()-48
    local y,rowIndex,sizes=8,0,{4,10,10,9}
    for i,band in ipairs(bands) do
        check(select(3,band:GetPoint())==-y and band:GetWidth()==contentWidth and band:GetHeight()==p.SectionBandHeight,"band "..i.." placed"..tag)
        y=y+p.SectionBandHeight
        for _=1,sizes[i] do
            rowIndex=rowIndex+1
            local row=rows[rowIndex]
            check(select(3,row:GetPoint())==-y and row:GetWidth()==contentWidth and row:GetHeight()==80,"row "..row.entry.id.." placed"..tag)
            y=y+80
        end
        y=y+14
    end
    check(pane.content:GetHeight()==y and pane.view:GetHeight()==pane:GetHeight()-72-6,"scroll body"..tag)
    check(pane.view.scrollbar:IsShown() and pane.view.EnableMouseWheelArgs[1]==true,"visible scrollbar and wheel"..tag)
    check(select(3,pane.view:GetPoint())==-72,"list starts under the header"..tag)
    for _,row in ipairs(rows) do
        check(84+row.textWidth+12<=contentWidth-12-row.statusWidth,"text clears status "..row.entry.id..tag)
        check(row.statusWidth>=112 and row.status:GetWidth()==row.statusWidth and row.status:GetUnboundedStringWidth()<=row.statusWidth,"status keeps its width "..row.entry.id..tag)
    end
end

print(("RESULT achievement-pane %d passed"):format(count))
