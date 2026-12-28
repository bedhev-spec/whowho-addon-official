-- Achievements page: nav item, title and earned count. Simulated widgets; client checks are pending.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
-- German expectations come from the table; the French and English literals prove wording.
local function said(p,language,en,fr)
    if language=="deDE" then return p.L(en) end
    return language=="frFR" and fr or en
end
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

-- Saved settings make the player a veteran, so the Thanks row shows.
local function boot(viewport,language)
    local p,s,e=H.fresh(root,{automaticTarget=true},viewport,{region=3,time=1000})
    e.GetLocale=function() return language or "enUS" end
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    return p,s,e,p.Shell
end
-- Catalog sizes come from the catalog, so adding an achievement never edits this spec.
local function shown(p,row)
    local hidden=p.Achievements.hidden
    return not row.pending and not (hidden~=nil and hidden(row.id)==true)
end
local function visibleTotal(p,section)
    local n=0
    for _,row in ipairs(p.AchievementCatalog.list) do
        if shown(p,row) and (section==nil or row.section==section) then n=n+1 end
    end
    return n
end
local function pendingTotal(p)
    local n=0
    for _,row in ipairs(p.AchievementCatalog.list) do if row.pending then n=n+1 end end
    return n
end
local function sectionSizes(p)
    return {visibleTotal(p,"whowho"),visibleTotal(p,"classes"),visibleTotal(p,"friends"),visibleTotal(p,"blacklist")}
end
local function earnedTotal(p)
    local n=0
    for _,row in ipairs(p.AchievementCatalog.list) do
        if shown(p,row) and p.Achievements.state(row.id)=="earned" then n=n+1 end
    end
    return n
end
-- Rows a fresh save earns at load (Thanks, A New Chapter, ...), read from the catalog.
local function firstRun(p,section)
    local n=0
    for _,row in ipairs(p.AchievementCatalog.list) do
        if shown(p,row) and row.arg=="load" and (section==nil or row.section==section) then n=n+1 end
    end
    return n
end
-- Count text for the first-run earned rows plus extra newly earned ones.
local function earnedText(p,extra,section,language)
    return (said(p,language,"%d of %d earned","%d sur %d obtenus")):format(firstRun(p,section)+extra,visibleTotal(p,section))
end

-- One pending row; every other catalog row shows unless the hidden rule skips it.
do
    local p=boot()
    local hiddenRows=0
    for _,row in ipairs(p.AchievementCatalog.list) do
        if not row.pending and not shown(p,row) then hiddenRows=hiddenRows+1 end
    end
    check(pendingTotal(p)==1 and visibleTotal(p)==#p.AchievementCatalog.list-1-hiddenRows,"one pending row, the rest shown")
end

for _,language in ipairs({"enUS","frFR","deDE"}) do
    for _,case in ipairs({{"wide",1284},{"intermediate",1054},{"compact",724}}) do
        local p,s,e,S=boot({case[2],800},language)
        local tag=" "..language.." "..case[1]
        local nav,I=S.navFrame:GetWidth(),p.LayoutMetrics.frameInset
        local button=S.nav.achievements
        local fr=language=="frFR"
        -- Nav item sits between Encounters and Settings with the trophy glyph.
        check(button and button.index==S.nav.encounters.index+1 and S.nav.settings.index==button.index+1,"nav order"..tag)
        check(button.icon.texCoord[3]==(5*32+4)/256 and button.icon.texCoord[1]==4/128,"trophy glyph"..tag)
        check(button.caption=="Achievements" and p.L(button.caption)==said(p,language,"Achievements","Succès"),"nav caption"..tag)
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
        check(pane.title:GetText()==said(p,language,"Achievements","Succès"),"title text"..tag)
        local total,earned=visibleTotal(p),earnedTotal(p)
        check(earned==firstRun(p) and p.Achievements.state("whowho.thanks")=="earned","first run earned Thanks"..tag)
        check(pane.count:GetText()==said(p,language,"%d of %d earned","%d sur %d obtenus"):format(earned,total),"count text"..tag..": "..pane.count:GetText())
        S.nav.settings:Click()
        check(not pane:IsShown(),"hidden again"..tag)
    end
end

-- The count follows the engine on Refresh.
do
    local p,_,_,S=boot()
    S.nav.achievements:Click()
    check(S.achievements.count:GetText()==earnedText(p,0),"one earned at first run")
    local record=p.manual.save(nil,"friend","Frab Tester","note")
    check(record~=nil and p.Achievements.state("friend.hello-stranger")=="earned","a friend earns Hello, Stranger!")
    check(S.achievements.count:GetText()==earnedText(p,0),"no repaint before Refresh")
    S.achievements:Refresh()
    check(S.achievements.count:GetText()==earnedText(p,1),"Refresh repaints the count")
    -- Reopening the window on this page repaints it too.
    S.window:Hide()
    p.manual.save(nil,"friend","Frcd Tester","note","TANK")
    p.Toggle()
    check(S.achievements.count:GetText()==earnedText(p,2),"opening the window repaints the page, got "..S.achievements.count:GetText())
end

-- Frames of the list in layout order: section bands, achievement rows, the placeholder after each
-- section, then the Coming soon band and its row.
local function parts(pane)
    local bands,rows,notes={}, {}, {}
    for _,child in ipairs(pane.content.children) do
        if child.entry then rows[#rows+1]=child
        elseif child.circle then notes[#notes+1]=child
        elseif child.caption then bands[#bands+1]=child end
    end
    local soon=table.remove(bands)
    local soonRow=table.remove(notes)
    return bands,rows,notes,soon,soonRow
end
local function rowOf(rows,id)
    for _,row in ipairs(rows) do if row.entry.id==id then return row end end
end
local function same(a,b)
    for i=1,4 do if math.abs((a[i] or 1)-(b[i] or 1))>1e-6 then return false end end
    return true
end

-- Bands, counts and hidden rows.
for _,language in ipairs({"enUS","frFR","deDE"}) do
    local p,_,_,S=boot(nil,language)
    local fr=language=="frFR"
    local pane=S.achievements
    S.nav.achievements:Click()
    local bands,rows=parts(pane)
    local names={"WhoWho",said(p,language,"Classes","Classes"),said(p,language,"Friends","Amis"),said(p,language,"Blacklist","Liste noire")}
    local sizes=sectionSizes(p)
    check(#bands==4 and #rows==visibleTotal(p),"four bands and one row per shown achievement "..language)
    for i,band in ipairs(bands) do
        check(band.caption:GetText()==names[i],"band caption "..i.." "..language)
        local earned=i==1 and firstRun(p,"whowho") or 0
        local text=said(p,language,"%d of %d earned","%d sur %d obtenus")
        check(band.count:GetText()==text:format(earned,sizes[i]) and band.count:IsShown(),"band count "..i.." "..language..": "..tostring(band.count:GetText()))
    end
    check(rowOf(rows,"blacklist.nothing-personal")==nil,"the pending row is not built "..language)
    check(rowOf(rows,"blacklist.fool-me-twice")~=nil,"a ruled row is built "..language)
    local thanks=rowOf(rows,"whowho.thanks")
    check(thanks.title:GetText()==p.L("Thanks for Sticking Around") and thanks.line:GetText()==p.L(p.AchievementCatalog.byId["whowho.thanks"].line),"row text "..language)
    check(thanks.title:GetText()==said(p,language,"Thanks for Sticking Around","Merci d’être resté"),"row title language "..language)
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

-- True when any descendant texture of the frame uses the glyph sheet.
local function glyphUnder(frame,sheet)
    for _,child in ipairs(frame.children) do
        if child.texture==sheet or glyphUnder(child,sheet) then return true end
    end
    return false
end
-- States: earned, in progress, locked.
for _,language in ipairs({"enUS","frFR","deDE"}) do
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
    check(earned.medal.badge==nil and not earned.track:IsShown(),"earned has no badge and no bar "..language)
    check(earned.status:GetText()==said(p,language,"Earned","Obtenu").." · "..day,"earned status "..language..": "..earned.status:GetText())
    check(same(earned.title.textColor,C.text) and same(earned.status.textColor,C.favorite),"earned colours "..language)
    local progress=rowOf(rows,"friend.booked-solid")
    check(progress.medal.art.desaturated==true and same(progress.medal.art.vertexColor,{1,1,1,1}),"progress medallion is desaturated only "..language)
    check(progress.medal.badge==nil and progress.track:IsShown() and progress.fill:IsShown(),"progress shows a bar, no badge "..language)
    check(progress.status:GetText()==said(p,language,"In progress · %d/%d","En cours · %d/%d"):format(1,25),"progress status "..language)
    check(progress.fill:GetWidth()==math.floor(progress.track:GetWidth()/25) and progress.track:GetWidth()==progress.statusWidth,"bar is 1/25 of the status column "..language)
    check(same(progress.fill.color,C.copper) and same(progress.title.textColor,C.body),"copper bar "..language)
    local locked=rowOf(rows,"class.rogue")
    check(locked.medal.art.desaturated==true and same(locked.medal.art.vertexColor,{.62,.62,.62,1}),"locked medallion is desaturated and dimmed "..language)
    check(locked.medal.badge==nil and not locked.track:IsShown() and not locked.fill:IsShown(),"unearned has no lock badge and no bar "..language)
    for _,row in ipairs({earned,progress,locked}) do check(not glyphUnder(row,p.media.."LedgerGlyphs.tga"),"no glyph anywhere in the row "..row.entry.id.." "..language) end
    check(locked.status:GetText()==said(p,language,"Not earned yet","Pas encore obtenu"),"unearned status "..language)
    check(same(locked.status.textColor,C.muted),"unearned status colour "..language)
end

-- A state change repaints on Refresh: a locked row becomes earned and the counts follow.
do
    local p,_,_,S=boot()
    S.nav.achievements:Click()
    local pane=S.achievements
    local bands,rows=parts(pane)
    local row=rowOf(rows,"friend.hello-stranger")
    check(row.status:GetText()=="Not earned yet","Hello, Stranger! starts unearned")
    p.manual.save(nil,"friend","Frab Tester","note")
    check(row.status:GetText()=="Not earned yet","no repaint before Refresh")
    pane:Refresh()
    check(row.status:GetText()=="Earned","earned after Refresh, no date when the clock text is unavailable")
    check(bands[3].count:GetText()==earnedText(p,1,"friends") and pane.count:GetText()==earnedText(p,1),"counts follow the engine")
    check(rowOf(rows,"friend.booked-solid").status:GetText()=="In progress · 1/25","progress shows after the first friend")
end

-- Scrolling list: rows follow their band in 80 px steps, the page scrolls and keeps its scrollbar.
for _,case in ipairs({{"wide",1284},{"intermediate",1054},{"compact",724}}) do
    local p,s,e,S=boot({case[2],800})
    S.nav.achievements:Click()
    local pane=S.achievements
    local bands,rows,notes,soon,soonRow=parts(pane)
    local tag=" "..case[1]
    local contentWidth=pane:GetWidth()-48
    local y,rowIndex,sizes=8,0,sectionSizes(p)
    for i,band in ipairs(bands) do
        check(select(3,band:GetPoint())==-y and band:GetWidth()==contentWidth and band:GetHeight()==p.SectionBandHeight,"band "..i.." placed"..tag)
        y=y+p.SectionBandHeight
        for _=1,sizes[i] do
            rowIndex=rowIndex+1
            local row=rows[rowIndex]
            check(select(3,row:GetPoint())==-y and row:GetWidth()==contentWidth and row:GetHeight()==80,"row "..row.entry.id.." placed"..tag)
            y=y+80
        end
        check(select(3,notes[i]:GetPoint())==-y and notes[i]:GetHeight()==80,"placeholder "..i.." follows its section"..tag)
        y=y+80+14
    end
    check(select(3,soon:GetPoint())==-y and select(3,soonRow:GetPoint())==-(y+p.SectionBandHeight),"Coming soon band and row close the list"..tag)
    y=y+p.SectionBandHeight+80+14
    check(pane.content:GetHeight()==y and pane.view:GetHeight()==pane:GetHeight()-72-6,"scroll body"..tag)
    check(pane.view.scrollbar:IsShown() and pane.view.EnableMouseWheelArgs[1]==true,"visible scrollbar and wheel"..tag)
    check(select(3,pane.view:GetPoint())==-72,"list starts under the header"..tag)
    check(pane.view.scrollbar.rail and pane.view.scrollbar.rail:IsVisible(),"the list scrollbar shows its rail"..tag)
    do
        -- The list thumb: a press alone leaves the list where it is; a drag moves it by range / travel.
        local view,bar=pane.view,pane.view.scrollbar
        local travel=bar:GetHeight()-bar.thumb:GetHeight()
        check(bar.range==pane.content:GetHeight()-view:GetHeight() and travel>0,"the list bar ranges over the overflow"..tag)
        local cursor=3
        bar.top=600; e.GetCursorPosition=function() return 0,(600-cursor)*bar:GetEffectiveScale() end
        s.leftDown=true; s:fire(bar.thumb,"OnMouseDown","LeftButton")
        bar.thumb.scripts.OnUpdate(bar.thumb,0)
        check(view:GetVerticalScroll()==0 and bar.thumbTop==0,"pressing the list thumb does not scroll the list"..tag)
        cursor=33; bar.thumb.scripts.OnUpdate(bar.thumb,0)
        check(view:GetVerticalScroll()==math.floor(30*bar.range/travel+.5),"dragging the list thumb 30 px scrolls it by 30 * range / travel"..tag)
        s.leftDown=false; s:fire(bar.thumb,"OnMouseUp","LeftButton")
        check(not bar.dragging,"releasing the list thumb ends the drag"..tag)
    end
    for _,row in ipairs(rows) do
        check(84+row.textWidth+12<=contentWidth-12-row.statusWidth,"text clears status "..row.entry.id..tag)
        check(row.statusWidth>=112 and row.status:GetWidth()==row.statusWidth and row.status:GetUnboundedStringWidth()<=row.statusWidth,"status keeps its width "..row.entry.id..tag)
    end
end

-- Folding: a band click hides its rows and placeholder, keeps the count, moves the bands below up;
-- the fold lives in the session only.
do
    local p,_,e,S=boot()
    S.nav.achievements:Click()
    local pane=S.achievements
    local bands,rows,notes,soon=parts(pane)
    local function topOf(frame) return -select(3,frame:GetPoint()) end
    local before={}
    for i,band in ipairs(bands) do before[i]=topOf(band) end
    local function snapshot()
        local function copy(v)
            if type(v)~="table" then return v end
            local out={}
            for k,x in pairs(v) do out[k]=copy(x) end
            return out
        end
        return {copy(p.db),copy(e.WhowhoAchievementDB),copy(p.manual.store.export())}
    end
    local function equal(a,b)
        if type(a)~="table" or type(b)~="table" then return a==b end
        for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
        for k in pairs(b) do if a[k]==nil then return false end end
        return true
    end
    local savedBefore=snapshot()
    local bodyBefore=pane.content:GetHeight()
    local classRows={}
    for _,row in ipairs(rows) do if row.entry.section=="classes" then classRows[#classRows+1]=row end end
    local classCount=visibleTotal(p,"classes")
    check(#classRows==classCount and bands[2].chevron.texCoord[1]==(2*32+4)/128 and bands[2].chevron.texCoord[3]==(2*32+4)/256,"open band shows the down chevron")
    bands[2].hit:Click()
    local hidden=true
    for _,row in ipairs(classRows) do hidden=hidden and not row:IsShown() end
    check(hidden and not notes[2]:IsShown(),"folding hides the rows and the placeholder")
    check(rows[1]:IsShown() and notes[1]:IsShown() and notes[3]:IsShown(),"other sections stay open")
    check(bands[2].count:IsShown() and bands[2].count:GetText()==earnedText(p,0,"classes"),"the earned count stays visible while folded")
    check(bands[2].chevron.texCoord[1]==(3*32+4)/128 and bands[2].chevron.texCoord[3]==(5*32+4)/256,"folded band shows the right chevron")
    check(topOf(bands[2])==before[2] and topOf(bands[3])==before[3]-classCount*80-80,"bands below move up by the folded rows and placeholder")
    check(pane.content:GetHeight()==bodyBefore-(classCount*80+80),"the page gets shorter")
    check(pane.count:GetText()==earnedText(p,0),"the page total is unchanged")
    pane:Refresh()
    check(not classRows[1]:IsShown() and topOf(bands[3])==before[3]-(classCount*80+80),"Refresh keeps the fold")
    S.Layout()
    check(not classRows[1]:IsShown() and not notes[2]:IsShown(),"a resize keeps the fold")
    bands[1].hit:Click()
    check(not rows[1]:IsShown() and not classRows[1]:IsShown() and topOf(bands[2])==before[2]-visibleTotal(p,"whowho")*80-80,"sections fold independently")
    bands[2].hit:Click()
    check(classRows[1]:IsShown() and notes[2]:IsShown() and bands[2].chevron.texCoord[3]==(2*32+4)/256,"a second click unfolds")
    bands[1].hit:Click()
    for i,band in ipairs(bands) do check(topOf(band)==before[i],"everything unfolded, band "..i.." back in place") end
    check(pane.content:GetHeight()==bodyBefore,"the page is back to its height")
    check(soon.hit==nil,"the Coming soon band does not fold")
    -- Session only: nothing is saved, and a new session starts open.
    bands[3].hit:Click()
    check(equal(snapshot(),savedBefore) and equal(savedBefore,snapshot()),"folding changes nothing in the saved data")
    check(not equal({a={b=1}},{a={b=2}}) and not equal({a=1},{a=1,b=2}),"the saved-data comparison sees nested and added keys")
    local _,_,_,S2=boot()
    S2.nav.achievements:Click()
    local _,rows2,notes2=parts(S2.achievements)
    check(rows2[#rows2]:IsShown() and notes2[3]:IsShown(),"a new session starts with every section open")
end

local function ringOf(note)
    local dots,mark,ring=0,nil,nil
    for _,child in ipairs(note.circle.children) do
        if child.kind=="Texture" then
            dots=dots+1; ring=child
            check(child.texture and child.texture:find("LedgerRing.tga",1,true),"ring uses the ring texture")
        elseif child.kind=="FontString" then mark=child end
    end
    return dots,mark,ring
end

-- The ring is tinted, the glyph has its own size, and it is redrawn each time the circle is shown (first paint can beat the font).
local function checkRing(p,note,glyph,size,tag)
    local _,mark,ring=ringOf(note)
    local border=p.colors.controlBorder
    check(ring.vertexColor and ring.vertexColor[1]==border[1] and ring.vertexColor[2]==border[2] and ring.vertexColor[3]==border[3],"ring is tinted with the control border colour "..tag)
    check(select(2,mark:GetFont())==size,"glyph "..glyph.." is "..size.." px "..tag)
    local onShow=note.circle:GetScript("OnShow")
    check(type(onShow)=="function","the circle redraws its glyph on show "..tag)
    mark:SetText("x")
    local calls,set={},mark.SetText
    mark.SetText=function(self,text) calls[#calls+1]=text; return set(self,text) end
    onShow(note.circle)
    mark.SetText=set
    check(mark:GetText()==glyph and calls[1]=="" and calls[2]==glyph and #calls==2,"showing the circle clears then redraws the glyph "..tag)
end

-- Placeholders: one dashed circle row per section and one Coming soon row; none of them counts.
for _,language in ipairs({"enUS","frFR","deDE"}) do
    local p,_,_,S=boot(nil,language)
    local fr=language=="frFR"
    S.nav.achievements:Click()
    local pane=S.achievements
    local bands,rows,notes,soon,soonRow=parts(pane)
    local names={"WhoWho",said(p,language,"Classes","Classes"),said(p,language,"Friends","Amis"),said(p,language,"Blacklist","Liste noire")}
    check(#notes==4 and #rows==visibleTotal(p),"four placeholders beside the shown rows "..language)
    for i,note in ipairs(notes) do
        check(note.line:GetText()==said(p,language,"More %s achievements to come","D’autres succès « %s » à venir"):format(names[i]),"placeholder text "..i.." "..language..": "..note.line:GetText())
        check(note.title==nil and note.entry==nil,"placeholder "..i.." is not an achievement "..language)
        local dots,mark=ringOf(note)
        check(dots==1 and mark and mark:GetText()=="+","placeholder "..i.." draws a dashed ring and a plus "..language)
        check(note.circle:GetWidth()==64 and note.circle:GetHeight()==64,"placeholder circle is medallion sized "..language)
        checkRing(p,note,"+",22,"placeholder "..i.." "..language)
    end
    local dots,mark=ringOf(soonRow)
    check(dots==1 and mark and mark:GetText()=="?","Coming soon draws a dashed ring and a question mark "..language)
    checkRing(p,soonRow,"?",16,"Coming soon "..language)
    check(soon.caption:GetText()==said(p,language,"Coming soon","Bientôt") and not soon.count:IsShown(),"Coming soon band, no count "..language)
    check(soonRow.title:GetText()==said(p,language,"New sections","Nouvelles sections"),"Coming soon title "..language)
    check(soonRow.line:GetText()==said(p,language,"New sections and achievements arrive with future updates.","De nouvelles sections et de nouveaux succès arriveront avec les prochaines mises à jour."),"Coming soon line "..language)
    -- None of it counts.
    check(pane.count:GetText()==earnedText(p,0,nil,language),"placeholders never count "..language)
    local total=0
    for i,band in ipairs(bands) do total=total+tonumber(band.count:GetText():match("of (%d+)") or band.count:GetText():match("sur (%d+)") or band.count:GetText():match("von (%d+)")) end
    check(total==visibleTotal(p),"band counts add up to the rows only "..language)
end

-- Row boxes: medallion, title, rule line and status never overlap or leave the 80 px row, and the
-- status keeps its full width at every window size, in both languages.
local function checkRowBoxes(row,width,tag)
    local statusX=width-12-row.statusWidth
    local top=-select(3,row.title:GetPoint())
    local lineTop=-select(3,row.line:GetPoint())
    check(top>=0 and top+row.title:GetHeight()<=lineTop,"title above the rule line "..row.entry.id..tag)
    check(lineTop+row.line:GetHeight()<=79 and row.line:GetHeight()<=32,"rule line inside the row, two lines at most "..row.entry.id..tag)
    check(84+row.textWidth<=statusX-12 and row.textWidth>=1,"text clears the status column "..row.entry.id..tag)
    check(row.title:GetWidth()==row.textWidth and row.line:GetWidth()==row.textWidth,"text boxes share the text width "..row.entry.id..tag)
    check(row.title.SetWordWrapArgs[1]==false and row.line.SetWordWrapArgs[1]==true and row.status.SetWordWrapArgs[1]==false,"the title shortens, the rule line wraps, the status stays on one line "..row.entry.id..tag)
    check(row.status:GetWidth()==row.statusWidth and row.statusWidth>=row.status:GetUnboundedStringWidth(),"status keeps its full width "..row.entry.id..tag)
    local statusTop=-select(3,row.status:GetPoint())
    check(statusTop+row.status:GetHeight()<=80 and statusX>=72,"status inside the row, clear of the medallion "..row.entry.id..tag)
    if row.fraction then
        check(-select(3,row.track:GetPoint())+6<=statusTop and row.track:GetWidth()==row.statusWidth and row.fill:GetWidth()<=row.track:GetWidth(),"bar above the status text "..row.entry.id..tag)
    end
end

for _,language in ipairs({"enUS","frFR","deDE"}) do
    for _,case in ipairs({{"default",{1284,800}},{"intermediate",{1054,800}},{"compact",{724,800}},{"narrowest",{496,800}}}) do
        local p,_,e,S=boot(case[2],language)
        local tag=" "..language.." "..case[1]
        -- A friend and a role give every state a row: earned, in progress, locked.
        p.manual.save(nil,"friend","Frab Tester","note",nil)
        S.nav.achievements:Click()
        local pane=S.achievements
        local _,rows,notes,_,soonRow=parts(pane)
        local width=pane:GetWidth()-48
        check(not (case[1]=="narrowest") or S.window:GetWidth()==472,"narrowest window is 472 wide"..tag)
        for _,row in ipairs(rows) do
            checkRowBoxes(row,width,tag)
            if case[1]=="default" or case[1]=="intermediate" then
                -- The default width shows every title in full and every rule on one line.
                check(row.title:GetUnboundedStringWidth()<=row.textWidth and row.line:GetHeight()<=16,"title and rule fit "..row.entry.id..tag)
            end
        end
        for _,note in ipairs(notes) do
            check(84+note.textWidth<=width-12 and note.line:GetHeight()<=34 and -select(3,note.line:GetPoint())+note.line:GetHeight()<=79,"placeholder text inside its row"..tag)
        end
        check(-select(3,soonRow.title:GetPoint())+22<=-select(3,soonRow.line:GetPoint()) and -select(3,soonRow.line:GetPoint())+soonRow.line:GetHeight()<=79,"Coming soon text inside its row"..tag)
    end
end

-- A resize repaints the page and re-sizes its rows, without an explicit Refresh.
do
    local p,_,e,S=boot({1284,800})
    S.nav.achievements:Click()
    local pane=S.achievements
    local _,rows=parts(pane)
    local row=rowOf(rows,"friend.hello-stranger")
    local wide=row:GetWidth()
    p.manual.save(nil,"friend","Frab Tester","note")
    check(row.status:GetText()=="Not earned yet","still stale before the resize")
    e.UIParent:SetSize(724,800)
    S.Layout()
    check(row:GetWidth()<wide and row:GetWidth()==pane:GetWidth()-48,"rows follow the new width")
    check(row.status:GetText():find("^Earned") and pane.count:GetText()==earnedText(p,1),"a resize repaints the page")
end

-- The harness ignores height when measuring, so a spy records each rule line's height at measure time.
-- A rule line pinned to one line must be measured unconstrained when a narrower window wraps it.
do
    local p,_,e,S=boot({1284,800})
    S.nav.achievements:Click()
    local _,rows,notes=parts(S.achievements)
    local row=rowOf(rows,"friend.hello-stranger")
    local lines={row.line,notes[1].line}
    local oneLine=row.line:GetHeight()
    local seen={}
    for _,line in ipairs(lines) do
        local measure=line.GetStringHeight
        line.GetStringHeight=function(self)
            local value=measure(self)
            seen[self]={height=self:GetHeight(),measured=value}
            return value
        end
    end
    e.UIParent:SetSize(496,800)
    S.Layout()
    for _,line in ipairs(lines) do
        check(seen[line] and seen[line].height==0,"a relaid-out rule line is measured with no pinned height")
    end
    check(row.line:GetHeight()==32 and notes[1].line:GetHeight()==17,"the rule lines are pinned to their new measures")
    check(row.line:GetHeight()>oneLine,"the narrower window wraps the rule line past its first height")
    -- The harness never measures past a row's cap, so a stub forces a taller measure: the pin stops at maxLine.
    local function stub(line,value)
        line.GetStringHeight=function(self) seen[self]={height=self:GetHeight(),measured=value}; return value end
    end
    stub(row.line,80); stub(notes[1].line,90)
    e.UIParent:SetSize(724,800)
    S.Layout()
    check(seen[row.line].height==0 and seen[notes[1].line].height==0,"a taller line is still measured with no pinned height")
    check(row.line:GetHeight()==32 and notes[1].line:GetHeight()==34,"a line taller than its row is capped at 32 (rule) and 34 (note)")
    stub(row.line,20.4)
    e.UIParent:SetSize(496,800)
    S.Layout()
    check(row.line:GetHeight()==21,"a measure under the cap rounds up")
end

-- Hovering a row names the whole title and rule, for rows a narrow window cuts.
do
    local p,s,e,S=boot()
    S.nav.achievements:Click()
    local _,rows=parts(S.achievements)
    local row=rowOf(rows,"class.rogue")
    e.GameTooltip:Hide(); s:fire(row,"OnEnter")
    check(e.GameTooltip:IsShown() and e.GameTooltip:GetText()=="Now You See Me...\nHave a Rogue friend.","row tooltip has title and rule")
    check(e.GameTooltip.owner==row and e.GameTooltip.ownerAnchor=="ANCHOR_CURSOR","row tooltip follows the cursor")
    s:fire(row,"OnLeave")
    check(not e.GameTooltip:IsShown(),"row tooltip hides on leave")
    s:fire(row,"OnEnter"); row:Hide()
    check(not e.GameTooltip:IsShown(),"row tooltip hides when the row hides")
end

-- P.Shell.RefreshAchievements repaints the page only while it is on screen.
do
    local p,_,_,S=boot()
    S.nav.achievements:Click()
    local row=rowOf(select(2,parts(S.achievements)),"friend.hello-stranger")
    p.manual.save(nil,"friend","Frab Tester","note")
    check(row.status:GetText()=="Not earned yet","stale until the hook runs")
    S.RefreshAchievements()
    check(row.status:GetText():find("^Earned")~=nil and S.achievements.count:GetText()==earnedText(p,1),"the hook repaints the shown page")
    S.nav.settings:Click()
    p.manual.save(nil,"friend","Frcd Tester","note","TANK")
    S.RefreshAchievements()
    check(row.status:GetText():find("^Earned")~=nil and S.achievements.count:GetText()==earnedText(p,1),"the hook does nothing while another page shows")
    S.window:Hide()
    local before=S.achievements.count:GetText()
    p.manual.save(nil,"friend","Frde Tester","note","HEALER")
    S.RefreshAchievements()
    check(S.achievements.count:GetText()==before,"the hook does nothing while the window is closed")
end

-- The closed window case: the page is still the selected one, so only the window's own visibility
-- can stop the repaint.
do
    local p,_,_,S=boot()
    S.nav.achievements:Click()
    local row=rowOf(select(2,parts(S.achievements)),"friend.hello-stranger")
    S.window:Hide()
    p.manual.save(nil,"friend","Frab Tester","note")
    check(S.achievements:IsShown() and not S.achievements:IsVisible(),"the page is selected but not visible")
    S.RefreshAchievements()
    check(row.status:GetText()=="Not earned yet" and S.achievements.count:GetText()==earnedText(p,0),"the hook does nothing while the selected page is in a closed window")
    p.Toggle()
    check(row.status:GetText():find("^Earned")~=nil,"opening the window shows the new state")
end

-- Refresh and Layout repaint and reposition only: they never build widgets.
do
    local p,s,_,S=boot()
    S.nav.achievements:Click()
    local pane=S.achievements
    local children,nodes=#pane.content.children,#s.nodes
    for i=1,5 do
        p.manual.save(nil,"friend","Frab Tester","note")
        pane:Refresh(); S.Layout(); S.RefreshAchievements()
    end
    check(#pane.content.children==children and #s.nodes==nodes,"repeated Refresh and Layout build nothing")
end

-- The band hover fill does not stay lit when the band hides under the pointer.
do
    local p,s,_,S=boot()
    S.nav.achievements:Click()
    local band=parts(S.achievements)
    local first=band[1]
    s:fire(first.hit,"OnEnter")
    check(same(first.fill.color,p.colors.hover),"hover lights the band")
    first.hit:Hide()
    check(same(first.fill.color,p.colors.noteInset),"hiding clears the hover fill")
    first.hit:Show(); s:fire(first.hit,"OnEnter"); s:fire(first.hit,"OnLeave")
    check(same(first.fill.color,p.colors.noteInset),"leaving clears the hover fill")
end

-- An earned row whose time is unreadable (saved as true, a bare table, or a table with a text time)
-- reads plain "Earned" and the page still counts it.
do
    local p,_,e,S=boot()
    local earned=e.WhowhoAchievementDB.regions[3].earned
    earned["friend.tank"]=true
    earned["friend.healer"]={announced=true}
    earned["friend.dps"]={at="soon",announced=true}
    S.nav.achievements:Click()
    S.achievements:Refresh()
    local _,rows=parts(S.achievements)
    for _,id in ipairs({"friend.tank","friend.healer","friend.dps"}) do
        local row=rowOf(rows,id)
        check(row.status:GetText()=="Earned" and row.medal.badge==nil,"unreadable time reads plain Earned: "..id)
    end
    check(S.achievements.count:GetText()==earnedText(p,3),"unreadable rows still count as earned, got "..S.achievements.count:GetText())
end

-- A hidden row is skipped like a pending one: not shown, not counted, its earned state ignored.
-- The function is read on every Refresh; without it nothing changes.
do
    local p,_,_,S=boot()
    S.nav.achievements:Click()
    local pane=S.achievements
    local bands,rows=parts(pane)
    local thanks=rowOf(rows,"whowho.thanks")
    p.Achievements.hidden=nil
    pane:Refresh()
    local whowhoSize,total=visibleTotal(p,"whowho"),visibleTotal(p)
    local firstWhowho,firstAll=firstRun(p,"whowho"),firstRun(p)
    check(thanks:IsShown() and bands[1].count:GetText()==earnedText(p,0,"whowho") and pane.count:GetText()==earnedText(p,0),"no hidden function: unchanged")
    p.Achievements.hidden=function(id) return id=="whowho.thanks" end
    pane:Refresh()
    check(p.Achievements.state("whowho.thanks")=="earned","the hidden id is still earned")
    check(not thanks:IsShown(),"the hidden row is not shown")
    check(bands[1].count:GetText()==("%d of %d earned"):format(firstWhowho-1,whowhoSize-1),"the section count drops the hidden row, got "..bands[1].count:GetText())
    check(pane.count:GetText()==("%d of %d earned"):format(firstAll-1,total-1),"the title total drops the hidden row, got "..pane.count:GetText())
    check(rowOf(rows,"friend.tank"):IsShown(),"other rows stay shown")
    p.Achievements.hidden=function() return false end
    pane:Refresh()
    check(thanks:IsShown() and pane.count:GetText()==earnedText(p,0),"the row returns when no longer hidden")
end

-- Layout: a hidden row leaves no gap, in an open, a fully hidden and a folded section.
do
    local p,_,_,S=boot()
    S.nav.achievements:Click()
    local pane=S.achievements
    local bands,rows,notes=parts(pane)
    local function topOf(frame) return -select(3,frame:GetPoint()) end
    local friends={}
    for _,row in ipairs(rows) do if row.entry.section=="friends" then friends[#friends+1]=row end end
    local nFriends=#friends
    local baseHeight=pane.content:GetHeight()
    local y2,y3,band4,note3=topOf(friends[2]),topOf(friends[3]),topOf(bands[4]),topOf(notes[3])
    local hide={[friends[2].entry.id]=true}
    p.Achievements.hidden=function(id) return hide[id]==true end
    pane:Refresh()
    check(not friends[2]:IsShown() and friends[3]:IsShown(),"middle row hidden, next shown")
    check(topOf(friends[3])==y3-80 and topOf(friends[3])==y2,"next row takes the hidden row's slot")
    check(topOf(notes[3])==note3-80 and topOf(bands[4])==band4-80,"placeholder and next band move up by a row")
    check(pane.content:GetHeight()==baseHeight-80,"content height drops by a row")
    for _,row in ipairs(friends) do hide[row.entry.id]=true end
    pane:Refresh()
    check(bands[3].count:GetText()=="0 of 0 earned","fully hidden section reads 0 of 0, got "..bands[3].count:GetText())
    check(notes[3]:IsShown() and topOf(notes[3])==topOf(bands[3])+p.SectionBandHeight,"placeholder sits right under the empty band")
    check(topOf(bands[4])==band4-nFriends*80 and pane.content:GetHeight()==baseHeight-nFriends*80,"every hidden row frees its slot")
    bands[3].hit:Click()
    check(not notes[3]:IsShown() and topOf(bands[4])==band4-nFriends*80-80,"hidden and folded: the placeholder goes too")
    for _,row in ipairs(friends) do check(not row:IsShown(),"hidden and folded row stays hidden") end
    check(pane.content:GetHeight()==baseHeight-nFriends*80-80,"hidden and folded height")
end

print(("RESULT achievement-pane %d passed"):format(count))
