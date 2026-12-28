-- Friends detail rows: solid row rules, Check status beside the name, note caption, count and empty-note box. Simulated.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; if not value then print("FAIL "..label); os.exit(1) end end
local function top(widget) local _,_,y=widget:GetPoint(); return -y end
local function left(widget) local _,x=widget:GetPoint(); return x end
local function textBottom(label) return top(label)+math.ceil(label:GetStringHeight()) end
-- Shown 20 px chips (frames with a caption) directly under the detail pane.
local function chipsShown(S)
    local n={}
    for _,f in ipairs(S.details.children) do if type(f.text)=="table" and f:IsShown() and f:GetHeight()==20 then n[#n+1]=f end end
    return n
end
local NOW=os.time{year=2026,month=11,day=30,hour=14,min=0}

-- Shown dots whose top lies in [from,to), as sorted left edges and the last right edge.
local function dotsIn(set,from,to)
    local first,last,n=math.huge,-math.huge,0
    for _,t in ipairs(set.pool) do
        if t:IsShown() then
            local y=top(t)
            if y>=from and y<to then n=n+1; first=math.min(first,left(t)); last=math.max(last,left(t)+t:GetWidth()) end
        end
    end
    return n,first,last
end

for _,locale in ipairs({"enUS","frFR","deDE"}) do
    for _,viewport in ipairs({{1280,800},{1000,800},{700,800}}) do
        local config={region=3,time=NOW}
        local p,s,e=H.fresh(root,nil,viewport,config)
        e.GetLocale=function() return locale end
        e.date=function(format,at) return os.date(format,at) end
        s:event("ADDON_LOADED","WhoWho"); p.Toggle()
        local S,A,d=p.Shell,p.manual,p.Shell.detail
        local function friend(name,note)
            assert(A.save(nil,"friend",name,note,nil))
            for _,record in ipairs(A.records) do if record.fullName==name then return record end end
        end
        local function pick(record) A.refresh(); S.Refresh(); for _,item in ipairs(A.records) do if item.id==record.id then S.Select(item) end end end
        local never=friend("Ari North","")
        local online=friend("Bea North","Remember me")
        local checked=friend("Cal North",string.rep("A long note. ",19))
        A.noteOnline(online.id,3,"Bea North",online.guid,os.time{year=2026,month=11,day=30,hour=13,min=28})
        A.targetCheck.attempts[checked.id]={id=checked.id,region=3,name="Cal North",guid=checked.guid,message="Target observed.",observed=true,
            at=os.time{year=2026,month=11,day=30,hour=9,min=5}}
        local accent=friend("Dee North","Été à Sombrenuit, très sympa")
        local fr=locale=="frFR"
        local width=S.details:GetWidth()-50
        local pane=S.details:GetHeight()
        local cases={
            {never,"Never","Not checked",false},
            {online,"Today 13:28",nil,true},
            {checked,"Never",nil,true},
            {accent,"Never",nil,true},
        }
        for i,case in ipairs(cases) do
            local record,seenText,checkText,hasNote=case[1],case[2],case[3],case[4]
            pick(record)
            local tag=locale.." "..viewport[1].." "..record.fullName
            -- Rows in order, with the pre-redesign labels and values.
            check(d.heading:GetText()==p.L("Status") and d.observationLabel:GetText()==p.L("Last seen") and d.attemptLabel:GetText()==p.L("Checked"),tag.." labels")
            check(top(d.heading)<top(d.observationLabel) and top(d.observationLabel)<top(d.attemptLabel) and top(d.attemptLabel)<top(d.noteLabel),tag.." row order")
            check(textBottom(d.heading)<=top(d.observationLabel) and textBottom(d.observationLabel)<=top(d.attemptLabel) and textBottom(d.attemptLabel)<=top(d.noteLabel),tag.." rows do not overlap")
            local expected=fr and seenText:gsub("^Today","Aujourd’hui"):gsub("^Never","Jamais") or seenText
            if locale=="deDE" then local at=seenText:match("^Today (.*)"); expected=at and p.L("Today %s",at) or p.L(seenText) end
            check(d.observation:GetText()==expected,tag.." last seen value "..d.observation:GetText())
            if checkText then check(d.attempt:GetText()==(fr and "Non vérifié" or p.L(checkText)),tag.." checked value "..d.attempt:GetText()) end
            -- Each row: muted 13 Regular label left; value right-aligned in 14 SemiBold text ink (status colours aside); one solid rule under the whole row.
            local rules={}
            local textInk={p.colors.text,p.colors.online,p.colors.warning,p.colors.listedOffline}
            for _,row in ipairs({{d.heading,d.current},{d.observationLabel,d.observation},{d.attemptLabel,d.attempt}}) do
                local label,value=row[1],row[2]
                check(left(label)==25 and label.textColor[1]==p.colors.muted[1],tag.." label is muted at the left edge "..label:GetText())
                check(label.fontStyle[1]==p.media.."NotoSans-Regular.ttf" and label.fontStyle[2]==13,tag.." label stays 13 Regular "..label:GetText())
                check(value.fontStyle[1]==p.media.."NotoSans-SemiBold.ttf" and value.fontStyle[2]==14,tag.." value is 14 SemiBold "..label:GetText())
                local ink=false
                for _,color in ipairs(textInk) do if value.textColor[1]==color[1] and value.textColor[2]==color[2] and value.textColor[3]==color[3] then ink=true end end
                check(ink and value.textColor[1]~=label.textColor[1],tag.." value ink differs from its label "..label:GetText())
                check(value.justifyH=="RIGHT" and left(value)+value:GetWidth()==25+width,tag.." value ends at the right edge "..label:GetText())
                -- Every value box is built alike, so the Status value sits level with its label like the other rows.
                check(value.justifyV~="MIDDLE" and value:GetHeight()==d.observation:GetHeight() and top(value)-top(label)==top(d.observation)-top(d.observationLabel),tag.." value aligned with its label "..label:GetText())
                local below=math.max(textBottom(label),textBottom(value))
                local solid,ruleY={},nil
                for _,t in ipairs(d.leaders.pool) do if t:IsShown() and top(t)>=below and top(t)<below+10 then solid[#solid+1]=t; ruleY=top(t) end end
                check(#solid==1 and ruleY>=below+4 and ruleY<=below+8,tag.." one rule 6 px-ish under the row "..label:GetText())
                check(left(solid[1])==25 and solid[1]:GetWidth()==width and solid[1]:GetHeight()==1,tag.." solid rule is one texture across the full width "..label:GetText())
                rules[#rules+1]=ruleY
            end
            check(rules[1]<rules[2] and rules[2]<rules[3] and top(d.noteLabel)>rules[3],tag.." rules fall in row order above the note")
            -- One line: a separator ends the meta before the role. Second line: no separator, the role sits under the meta.
            local oneLine=d.role.points[1][3]=="RIGHT"
            check(d.role:GetText()==p.L("No role") and d.role.points[1][3]==(oneLine and "RIGHT" or "BOTTOMLEFT") and (d.meta:GetText():find("  ·$")~=nil)==oneLine,tag.." separator only when the role shares the meta line")

            -- Check status: 24 px refresh glyph at the right edge of the name's first line; the name wraps before it.
            local button=S.checkStatus
            check(button:IsShown() and button:IsEnabled() and button:GetWidth()==24 and button:GetHeight()==24,tag.." check button is 24 px")
            check(#button.edges==1 and button.edges[1].vertexColor[1]==p.colors.line[1] and button.edges[1].texture==p.media.."LedgerFlatEdge.tga" and button.fill.texture==p.media.."LedgerFlatFill.tga",tag.." check button has the rounded line-coloured edge")
            local nameW=d.name:GetWidth(); d.name:SetWidth(0); local lineHeight=math.ceil(d.name:GetStringHeight()); d.name:SetWidth(nameW)
            check(left(button)==25+width-24 and top(button)==top(d.nameView)+math.floor((lineHeight-24)/2),tag.." check button at the right edge of the name's first line")
            check(d.name:GetWidth()==width-32 and d.nameView:GetWidth()==width-32 and left(d.nameView)+d.nameView:GetWidth()+8==left(button),tag.." the name stops 8 px before the button")
            check(button.icon:GetWidth()==16 and button.icon.texture==p.media.."LedgerGlyphs.tga" and math.abs(button.icon.texCoord[1]-(2*32+4)/128)<1e-9
                and math.abs(button.icon.texCoord[3]-(4*32+4)/256)<1e-9,tag.." glyph refreshAll at 16 px")
            s:fire(button,"OnEnter"); check(e.GameTooltip:GetText()==p.L("Checks local sources, then tries Who for this saved Friend."),tag.." tooltip"); s:fire(button,"OnLeave")
            check(top(button)<top(S.editButton) and left(button)+24<=25+width,tag.." check button sits on the name line, inside the pane")
            -- Note: caption, count only with a note, box to the footer.
            check(d.noteLabel:GetText()==p.L("Note"),tag.." note caption")
            check(d.noteLabel.fontStyle[1]==p.media.."NotoSans-SemiBold.ttf" and d.noteLabel.fontStyle[2]==12 and d.noteLabel.textColor[1]==p.colors.muted[1],tag.." note caption is 12 SemiBold muted")
            local boxTop=top(d.noteLabel)+math.ceil(d.noteLabel:GetStringHeight())
            if hasNote then
                check(d.noteCount:IsShown() and d.noteCount:GetText()==p.CharacterName.CountScalars(record.note).." / 256",tag.." note count "..tostring(d.noteCount:GetText()))
                if record==accent then check(#record.note>28 and d.noteCount:GetText()=="28 / 256",tag.." accented note counts characters, not bytes") end
                local cp=d.noteCount.points[1]
                check(cp[1]=="TOPRIGHT" and cp[2]==S.details and cp[3]=="TOPLEFT" and cp[4]==25+width,tag.." count at the right edge")
                check(d.noteView:IsShown() and not S.addNote:IsShown() and not d.emptyNote:IsShown(),tag.." note view, no prompt")
                check(d.noteEdge:IsShown() and top(d.noteEdge)>=boxTop and top(d.noteEdge)+d.noteEdge:GetHeight()==pane-12-8,tag.." box fills to the footer")
                check(top(d.noteView)+d.noteView:GetHeight()<=top(d.noteEdge)+d.noteEdge:GetHeight(),tag.." view inside the box")
                check(select(2,dotsIn(d.boxDashes,0,pane))==math.huge,tag.." no dashed box")
            else
                check(not d.noteCount:IsShown(),tag.." no count without a note")
                check(not d.noteView:IsShown() and not d.noteEdge:IsShown() and d.emptyNote:IsShown() and S.addNote:IsShown(),tag.." empty note prompt")
                check(d.emptyNote:GetText()==p.L("No note yet") and S.addNote.label:GetText()==p.L("Add note"),tag.." prompt texts")
                check(S.addNote.icon.texture==p.media.."LedgerActions.tga" and S.addNote.icon.texCoord[1]==6/128 and S.addNote.icon:GetWidth()==16,tag.." Add note has the plus glyph")
                local ip=S.addNote.icon.points[1]
                check(ip[1]=="RIGHT" and ip[2]==S.addNote.label and ip[3]=="LEFT",tag.." plus sits before the label")
                check(S.addNote:GetWidth()>=math.ceil(S.addNote.label:GetUnboundedStringWidth())+S.addNote.icon:GetWidth()+7+32,tag.." Add note is wide enough for icon and label")
                local n,first,last=dotsIn(d.boxDashes,0,pane)
                check(n>0 and first==25 and last==25+width,tag.." dashed box spans the pane width")
                local function column(x) local c=0; for _,t in ipairs(d.boxDashes.pool) do if t:IsShown() and left(t)==x and t:GetHeight()>1 then c=c+1 end end; return c end
                check(column(25)>2 and column(25+width-1)>2,tag.." dashed box has both side edges")
                check(top(S.addNote)>=top(d.emptyNote)+math.ceil(d.emptyNote:GetStringHeight()) and top(S.addNote)+S.addNote:GetHeight()<=pane-12-8,tag.." prompt fits inside the box")
                check(left(S.addNote)>=25 and left(S.addNote)+S.addNote:GetWidth()<=25+width,tag.." Add note inside the box width")
                S.addNote:Click()
                check(S.editor.IsShown() and S.editor.controls.formName:GetText()==record.fullName,tag.." Add note opens the editor")
                S.editor.controls.formCancel:Click()
            end
            if S.layoutMode=="compact" then check(top(d.nameView)>=top(S.backButton)+S.backButton:GetHeight(),tag.." Back stays above the name") end
        end
        -- Dash pools are reused: repeated passes create no textures after the first.
        pick(never); S.ArrangeRecordText()
        local made,create=0,S.details.CreateTexture
        S.details.CreateTexture=function(...) made=made+1; return create(...) end
        for _=1,5 do S.Refresh(); S.Layout(); S.ArrangeRecordText() end
        S.details.CreateTexture=nil
        check(made==0,locale.." dash pools are reused, "..made.." textures created")
        -- Dots use the theme line colour, and keep it across a preset switch (no preset recolours the line role).
        local function same(t,c) return t.color[1]==c[1] and t.color[2]==c[2] and t.color[3]==c[3] end
        local function lineDots() return same(d.leaders.pool[1],p.colors.rowRule) and same(d.boxDashes.pool[1],p.colors.line) end
        check(lineDots(),locale.." row rules use rowRule, the empty-note box uses line")
        p.SetInterfaceColor(p.interfaceColors[2].id); S.Refresh()
        check(lineDots(),locale.." dots keep their colours after a preset switch")
        p.SetInterfaceColor(p.defaultInterfaceColor)
        -- A long note scrolls inside its box.
        pick(checked)
        d.note:SetText(string.rep("Long line\n",40)); S.ArrangeRecordText()
        local bar=d.noteView.scrollbar
        check(bar:IsShown() and d.noteView:GetVerticalScrollRange()>0,locale.." long note overflows")
        for _=1,60 do s:fire(d.noteView,"OnMouseWheel",-1) end
        check(d.noteView:GetVerticalScroll()==d.noteView:GetVerticalScrollRange(),locale.." long note scrolls to its end")
        check(top(d.noteView)+d.noteView:GetHeight()<=top(d.noteEdge)+d.noteEdge:GetHeight() and left(bar)+12<=25+width+1,locale.." scrollbar and view inside the box")
        -- Note bar: a plain track with a draggable button thumb (mouse, wide grab, above the view), no wheel feedback loop.
        local thumb=bar.thumb
        local grab=bar.SetHitRectInsetsArgs
        check(bar.kind=="Frame" and thumb.kind=="Button" and bar.EnableMouseArgs and bar.EnableMouseArgs[1]==true and grab and grab[1]<0 and grab[2]<0,locale.." note track takes the mouse with a wide grab")
        check(thumb.EnableMouseArgs[1]==true and thumb.SetHitRectInsetsArgs[1]<0 and thumb:GetFrameLevel()==bar:GetFrameLevel()+1,locale.." note thumb takes the mouse above its track")
        check(bar:GetFrameLevel()>d.noteView.scrollChild:GetFrameLevel()+1,locale.." note bar sits above the view content")
        check(thumb:GetFrameLevel()<S.scrim:GetFrameLevel() and bar:GetFrameLevel()<S.scrim:GetFrameLevel(),locale.." note bar stays under the modal scrim")
        check(thumb:GetFrameLevel()<S.filterShield:GetFrameLevel() and bar:GetFrameLevel()<S.filterShield:GetFrameLevel(),locale.." note bar stays under the filter shield")
        do
            -- A shorter note after a reset: the new range replaces the stale one and the view stays at the top.
            d.noteView:SetVerticalScroll(0); bar.range=500; bar.thumbTop=bar:GetHeight()
            S.ArrangeRecordText()
            local overflow=math.ceil(d.note:GetStringHeight())-d.noteView:GetHeight()
            check(d.noteView:GetVerticalScroll()==0 and bar.thumbTop==0,locale.." a new range does not scroll the reset note")
            check(bar.range==overflow,locale.." the note bar range is the note overflow")
        end
        local T=thumb:GetHeight()
        local travel=bar:GetHeight()-T
        local range=bar.range
        -- Drag with the thumb: keeps the grab offset, scrolls by range / travel, a bare press does nothing.
        bar.top=500
        local cursor=0
        e.GetCursorPosition=function() return 0,(500-cursor)*bar:GetEffectiveScale() end
        local sets=0; local rawSet=d.noteView.SetVerticalScroll
        d.noteView.SetVerticalScroll=function(self,v) sets=sets+1; return rawSet(self,v) end
        d.noteView:SetVerticalScroll(15); p.SettingsControls.syncBar(d.noteView,15); sets=0
        local at=bar.thumbTop
        cursor=at+T/2; s.leftDown=true; s:fire(thumb,"OnMouseDown","LeftButton")
        thumb.scripts.OnUpdate(thumb,0)
        check(sets==0 and d.noteView:GetVerticalScroll()==15 and bar.thumbTop==at,locale.." pressing the note thumb without moving does not scroll the note")
        cursor=at+T/2+10; thumb.scripts.OnUpdate(thumb,0)
        check(math.abs(d.noteView:GetVerticalScroll()-(15+10*range/travel))<=1 and sets==1,locale.." dragging the note thumb 10 px scrolls the note by 10 * range / travel once")
        cursor=at+T/2+5000; thumb.scripts.OnUpdate(thumb,0)
        check(d.noteView:GetVerticalScroll()==range and bar.thumbTop==travel,locale.." dragging the note thumb past the end clamps at the end")
        s.leftDown=false; thumb.scripts.OnUpdate(thumb,0)
        check(not bar.dragging and thumb.scripts.OnUpdate==nil,locale.." a release outside ends the note drag")
        d.noteView:SetVerticalScroll(0); p.SettingsControls.syncBar(d.noteView,0)
        sets=0
        s:fire(d.noteView,"OnMouseWheel",1)
        d.noteView.SetVerticalScroll=nil
        check(sets==1 and bar.thumbTop==0,locale.." a wheel step scrolls once and keeps the thumb in step")
        s:fire(d.noteView,"OnMouseWheel",-1)
        check(d.noteView:GetVerticalScroll()==32 and bar.thumbTop==travel*32/range,locale.." a wheel step down moves the thumb with the note")
        -- Note bar look: a rail with the bar, a thumb of 24 px to 75 % of the track, a brighter thumb on hover, a click on the rail pages the note.
        do
            local fill=thumb.fill
            local same=function(a,b) for i=1,3 do if math.abs(a[i]-b[i])>1e-6 then return false end end return true end
            check(bar:IsShown() and bar.rail and bar.rail.parent==bar and bar.rail:IsShown() and same(bar.rail.color or {},p.colors.line),locale.." the note bar shows a rail")
            check(thumb:GetHeight()>=24 and thumb:GetHeight()<=math.floor(bar:GetHeight()*.75),locale.." the note thumb stays between 24 px and 75 % of the track")
            s:fire(thumb,"OnEnter")
            check(same(fill.vertexColor,p.colors.text),locale.." hovering the note thumb brightens it")
            s:fire(thumb,"OnLeave")
            check(same(fill.vertexColor,p.colors.muted),locale.." leaving the note thumb restores it")
            d.noteView:SetVerticalScroll(0); p.SettingsControls.syncBar(d.noteView,0)
            cursor=bar:GetHeight()-1
            s.leftDown=true; s:fire(bar,"OnMouseDown","LeftButton"); s:fire(bar,"OnMouseUp","LeftButton"); s.leftDown=false
            check(range>0 and d.noteView:GetVerticalScroll()==math.min(range,math.floor(.95*bar:GetHeight()+.5)),locale.." a click below the note thumb pages the note down")
            d.noteView:SetVerticalScroll(0); p.SettingsControls.syncBar(d.noteView,0)
        end
        -- Blacklist keeps its own layout; Friend-only pieces stay hidden.
        assert(A.save(nil,"blacklist","Villain Kin","",nil,{"other"}))
        S.Refresh(); S.nav.blacklist:Click(); S.Select(S.filtered[1])
        -- The slot offers Check class on a classless entry (not Check status); the count and the toolbar rule stay hidden.
        check(S.checkStatus:IsShown() and not d.noteCount:IsShown() and not d.rule1:IsShown(),locale.." Blacklist offers Check class and hides the count and the toolbar rule")
        -- Like the prototype, a Blacklist entry without a note shows the dashed box with Add note.
        check(S.addNote:IsShown() and d.emptyNote:IsShown() and not d.noteView:IsShown() and select(2,dotsIn(d.boxDashes,0,pane))<math.huge,locale.." Blacklist without a note shows the dashed Add note box")
        check(select(2,dotsIn(d.leaders,0,pane))==math.huge,locale.." Blacklist draws no row rule without a sighting")
        for _,record in ipairs(A.records) do if record.fullName=="Villain Kin" then record.note="A short note" end end
        S.Select(S.selected)
        check(d.noteLabel.fontStyle[1]==p.media.."NotoSans-SemiBold.ttf" and d.noteLabel.fontStyle[2]==12 and d.noteLabel.textColor[1]==p.colors.muted[1],locale.." Blacklist note caption is 12 SemiBold muted")
        check(not S.addNote:IsShown() and not d.emptyNote:IsShown() and d.noteLabel:GetText()==p.L("Personal note") and d.noteView:IsShown() and top(d.noteEdge)+d.noteEdge:GetHeight()<=pane-12 and not d.noteCount:IsShown(),locale.." Blacklist note has a caption above a box that stays inside the pane")
        -- Personal reasons are chips like the Encounters detail: 20 px, body text on a hover fill with a control border, wrapping, one per reason, text view hidden.
        local ids={"griefing","sabotage","ninja_looting","camping","harassment","fraud","spam","other"}
        assert(A.save(nil,"blacklist","Chip Kin","",nil,ids))
        S.Refresh(); for _,item in ipairs(S.filtered) do if item.fullName=="Chip Kin" then S.Select(item) end end
        local shown=chipsShown(S)
        table.sort(shown,function(a,b) if top(a)~=top(b) then return top(a)<top(b) end return left(a)<left(b) end)
        check(#shown==8 and not d.reasonView:IsShown(),locale.." one chip per reason, no text view")
        local rowsSeen,lastTop={},nil
        for i,chip in ipairs(shown) do
            check(chip.text:GetText()==A.reasonLabel(ids[i]) and chip.text.textColor[1]==p.colors.body[1] and chip:GetHeight()==20 and chip.text.fontStyle[2]==12 and chip.text.fontStyle[1]==p.media.."NotoSans-Regular.ttf",locale.." chip "..i.." keeps order, 12 Regular body text, 20 px")
            check(chip:GetWidth()==math.min(width,math.ceil(chip.text:GetUnboundedStringWidth())+16) and left(chip)>=25 and left(chip)+chip:GetWidth()<=25+width,locale.." chip "..i.." has 8 px padding and fits the pane")
            if top(chip)~=lastTop then rowsSeen[#rowsSeen+1]=top(chip); lastTop=top(chip) end
            if i>1 and top(shown[i-1])==top(chip) then check(left(chip)==left(shown[i-1])+shown[i-1]:GetWidth()+6,locale.." chips are 6 px apart") end
        end
        check(#rowsSeen>=2 and rowsSeen[2]-rowsSeen[1]==26,locale.." chips wrap onto 26 px rows")
        check(top(shown[1])>=textBottom(d.reasonLabel) and top(d.noteLabel)>=top(shown[#shown])+20 and top(d.noteEdge)+d.noteEdge:GetHeight()<=pane-12,locale.." chips sit between the caption and the note, inside the pane")
        local fills={}
        for _,t in ipairs(shown[1].children) do if t.kind=="Texture" and t.color then fills[#fills+1]=t end end
        check(#fills>=2 and fills[1].color[1]==p.colors.controlBorder[1] and fills[2].color[1]==p.colors.hover[1],locale.." chip border and fill colours")
        -- A one-reason entry shows exactly one chip.
        for _,item in ipairs(S.filtered) do if item.fullName=="Villain Kin" then S.Select(item) end end
        check(#chipsShown(S)==1,locale.." a one-reason entry shows one chip")
        -- Invalid or missing reasons after a chip entry: no stale chips, plain text view with the hint.
        for _,case in ipairs({{"Bad Kin",{"nope"},"Edit to choose a valid reason."},{"Nil Kin",nil,"No reason recorded. Edit to choose one."}}) do
            assert(A.save(nil,"blacklist",case[1],"",nil,{"other"}))
            for _,record in ipairs(A.records) do if record.fullName==case[1] then record.reasonIds=case[2] end end
            S.Refresh()
            for _,item in ipairs(S.filtered) do if item.fullName=="Chip Kin" then S.Select(item) end end
            check(#chipsShown(S)==8,locale.." "..case[1].." setup shows chips first")
            for _,item in ipairs(S.filtered) do if item.fullName==case[1] then S.Select(item) end end
            check(#chipsShown(S)==0 and d.reasonView:IsShown() and d.reasons:GetText()==p.L(case[3]),locale.." "..case[1].." shows the hint, no stale chips")
        end
        S.nav.friend:Click()
        check(#chipsShown(S)==0,locale.." Friends show no reason chips")
    end
end

do -- rules: draft and missing store disable Check status; hidden without a selection
    local p,s=H.fresh(root,nil,nil,{region=3,time=NOW})
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    local S,A=p.Shell,p.manual
    S.nav.friend:Click()
    S.addButton:Click(); S.editor.controls.formName:SetText("Ari"); S.editor.controls.formSave:Click()
    check(S.selected.identityState=="unresolved" and S.checkStatus:IsShown() and not S.checkStatus:IsEnabled(),"a draft disables Check status")
    assert(A.save(nil,"friend","Fenris Kozo","",nil)); S.Refresh()
    for _,item in ipairs(S.filtered) do if item.fullName=="Fenris Kozo" then S.Select(item) end end
    local real=A.store; A.store=nil; S.Select(S.selected)
    check(not S.checkStatus:IsEnabled(),"no store disables Check status")
    check(not S.addNote:IsEnabled() and S.checkStatus.icon.vertexColor[1]==p.colors.disabled[1],"no store disables Add note and dims the Check status icon")
    A.store=real; S.Select(S.selected)
    check(S.addNote:IsEnabled() and S.checkStatus.icon.vertexColor[1]==p.colors.body[1],"a store enables Add note and tints the icon body")
    -- Add note shares Edit's guards: a scrim and a guild page block it.
    S.scrim:Show(); S.addNote:Click()
    check(not S.editor.IsShown(),"a scrim blocks Add note"); S.scrim:Hide()
    S.section="guildBlacklist"; S.addNote:Click()
    check(not S.editor.IsShown(),"a guild page blocks Add note"); S.section="friend"
    S.addNote:Click()
    check(S.editor.IsShown(),"Add note opens once nothing blocks it"); S.editor.controls.formCancel:Click()
    S.Select(nil)
    check(not S.checkStatus:IsShown() and not S.detail.leaders.pool[1]:IsShown() and not S.addNote:IsShown(),"nothing selected hides the rows and the prompt")
end

print("RESULT detail-rows "..count.." passed; simulated, no client look established")
