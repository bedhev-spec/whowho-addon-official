-- Friends detail rows: dotted leaders, Check status beside Status, note caption, count and empty-note box. Simulated.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; if not value then print("FAIL "..label); os.exit(1) end end
local function top(widget) local _,_,y=widget:GetPoint(); return -y end
local function left(widget) local _,x=widget:GetPoint(); return x end
local function textBottom(label) return top(label)+math.ceil(label:GetStringHeight()) end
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

for _,locale in ipairs({"enUS","frFR"}) do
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
        local fr=locale=="frFR"
        local width=S.details:GetWidth()-50
        local pane=S.details:GetHeight()
        local cases={
            {never,"Never","Not checked",false},
            {online,"Today 13:28",nil,true},
            {checked,"Never",nil,true},
        }
        for i,case in ipairs(cases) do
            local record,seenText,checkText,hasNote=case[1],case[2],case[3],case[4]
            pick(record)
            local tag=locale.." "..viewport[1].." "..record.fullName
            -- Rows in order, with the pre-redesign labels and values.
            check(d.heading:GetText()==p.L("Status") and d.observationLabel:GetText()==p.L("Last seen") and d.attemptLabel:GetText()==p.L("Checked"),tag.." labels")
            check(top(d.heading)<top(d.observationLabel) and top(d.observationLabel)<top(d.attemptLabel) and top(d.attemptLabel)<top(d.noteLabel),tag.." row order")
            check(textBottom(d.heading)<=top(d.observationLabel) and textBottom(d.observationLabel)<=top(d.attemptLabel) and textBottom(d.attemptLabel)<=top(d.noteLabel),tag.." rows do not overlap")
            local expected=fr and seenText:gsub("^Today","Aujourd'hui"):gsub("^Never","Jamais") or seenText
            check(d.observation:GetText()==expected,tag.." last seen value "..d.observation:GetText())
            if checkText then check(d.attempt:GetText()==(fr and "Non vérifié" or checkText),tag.." checked value "..d.attempt:GetText()) end
            -- Leader: dots run from just after each label to just before its value, nothing past either end.
            for _,row in ipairs({{d.heading,d.current,26},{d.observationLabel,d.observation,0},{d.attemptLabel,d.attempt,0}}) do
                local label,value=row[1],row[2]
                local n,first,last=dotsIn(d.leaders,top(label)-3,top(label)+20)
                local gapFrom=25+math.ceil(label:GetUnboundedStringWidth())+6
                local gapTo=left(value)-6
                check(n>0 and first>=gapFrom and last<=gapTo,tag.." leader stays in the gap "..label:GetText().." "..first..","..last.." vs "..gapFrom..","..gapTo)
                check(gapFrom<=first and first-gapFrom<4 and gapTo-last<4,tag.." leader spans the gap "..label:GetText())
                check(left(value)+value:GetWidth()==25+width-row[3],tag.." value ends at the right edge "..label:GetText())
            end
            -- Check status: 20 px, 6 px after the Status value, clockwise-arrow glyph, same rules.
            local button=S.checkStatus
            check(button:IsShown() and button:IsEnabled() and button:GetWidth()==20 and button:GetHeight()==20,tag.." check button is 20 px")
            check(left(d.current)+d.current:GetWidth()+6==left(button),tag.." check button right after the Status value")
            check(math.abs((top(button)+10)-(top(d.heading)+math.ceil(d.heading:GetStringHeight())/2))<=6,tag.." check button centred on the Status line")
            check(button.icon.texture==p.media.."LedgerGlyphs.tga" and math.abs(button.icon.texCoord[1]-(3*32+4)/128)<1e-9
                and math.abs(button.icon.texCoord[3]-(4*32+4)/256)<1e-9,tag.." glyph checkStatus")
            s:fire(button,"OnEnter"); check(e.GameTooltip:GetText()==p.L("Checks local sources, then tries Who for this saved Friend."),tag.." tooltip"); s:fire(button,"OnLeave")
            check(top(button)>=top(S.editButton)+24 and left(button)+20<=25+width,tag.." check button inside the pane below the toolbar")
            -- Note: caption, count only with a note, box to the footer.
            check(d.noteLabel:GetText()==p.L("Note"),tag.." note caption")
            local boxTop=top(d.noteLabel)+math.ceil(d.noteLabel:GetStringHeight())
            if hasNote then
                check(d.noteCount:IsShown() and d.noteCount:GetText()==#record.note.." / 256",tag.." note count "..tostring(d.noteCount:GetText()))
                check(left(d.noteCount)==25+width-d.noteCount:GetWidth() or d.noteCount.points[1][1]=="TOPRIGHT",tag.." count at the right edge")
                check(d.noteView:IsShown() and not S.addNote:IsShown() and not d.emptyNote:IsShown(),tag.." note view, no prompt")
                check(d.noteEdge:IsShown() and top(d.noteEdge)>=boxTop and top(d.noteEdge)+d.noteEdge:GetHeight()==pane-12-8,tag.." box fills to the footer")
                check(top(d.noteView)+d.noteView:GetHeight()<=top(d.noteEdge)+d.noteEdge:GetHeight(),tag.." view inside the box")
                check(select(2,dotsIn(d.boxDashes,0,pane))==math.huge,tag.." no dashed box")
            else
                check(not d.noteCount:IsShown(),tag.." no count without a note")
                check(not d.noteView:IsShown() and not d.noteEdge:IsShown() and d.emptyNote:IsShown() and S.addNote:IsShown(),tag.." empty note prompt")
                check(d.emptyNote:GetText()==p.L("No note yet") and S.addNote.label:GetText()==p.L("Add note"),tag.." prompt texts")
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
        -- A long note scrolls inside its box.
        pick(checked)
        d.note:SetText(string.rep("Long line\n",40)); S.ArrangeRecordText()
        local bar=d.noteView.scrollbar
        check(bar:IsShown() and d.noteView:GetVerticalScrollRange()>0,locale.." long note overflows")
        for _=1,60 do s:fire(d.noteView,"OnMouseWheel",-1) end
        check(d.noteView:GetVerticalScroll()==d.noteView:GetVerticalScrollRange(),locale.." long note scrolls to its end")
        check(top(d.noteView)+d.noteView:GetHeight()<=top(d.noteEdge)+d.noteEdge:GetHeight() and left(bar)+12<=25+width+1,locale.." scrollbar and view inside the box")
        -- Blacklist keeps its own layout; Friend-only pieces stay hidden.
        assert(A.save(nil,"blacklist","Villain Kin","",nil,{"other"}))
        S.Refresh(); S.nav.blacklist:Click(); S.Select(S.filtered[1])
        check(not S.checkStatus:IsShown() and not S.addNote:IsShown() and not d.emptyNote:IsShown() and not d.noteCount:IsShown(),locale.." Blacklist hides the Friend pieces")
        check(select(2,dotsIn(d.leaders,0,pane))==math.huge and select(2,dotsIn(d.boxDashes,0,pane))==math.huge,locale.." Blacklist draws no leaders or dashes")
        check(d.noteLabel:GetText()==p.L("Personal note") and d.noteView:IsShown() and top(d.noteEdge)+d.noteEdge:GetHeight()<=pane-12,locale.." Blacklist note unchanged")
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
    check(not S.checkStatus:IsEnabled(),"no store disables Check status"); A.store=real
    S.Select(nil)
    check(not S.checkStatus:IsShown() and not S.detail.leaders.pool[1]:IsShown() and not S.addNote:IsShown(),"nothing selected hides the rows and the prompt")
end

print("RESULT detail-rows "..count.." passed; simulated, no client look established")
