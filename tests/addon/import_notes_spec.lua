-- Imported notes on screen: detail pane, edit form (delete on Save only), and never shared. Simulated widgets.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; if not value then print("FAIL "..label); os.exit(1) end end

local function start(french)
    local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
    if french then e.GetLocale=function() return "frFR" end end
    s:event("ADDON_LOADED","WhoWho")
    local ready=true
    p.GuildBlacklist={
        canShareNote=function() return true end,
        context=function() return "guild-a",ready and "ready" or "paused","read:guild-a" end,
        list=function() return {} end, peerCount=function() end, requestSync=function() end,
        add=function() return "shared" end, share=function() return "shared" end,
    }
    p.Toggle()
    return p,s,e,p.Shell,p.manual,function(v) ready=v end
end
local function put(A,fields)
    local record={membership="blacklist",identityState="resolved",region=3,reasonIds={"spam"}}
    for k,v in pairs(fields) do record[k]=v end
    return assert(A.store.add(record,100))
end
local function item(S,id) for _,r in ipairs(S.records) do if r.id==id then return r end end end
local function show(S,A,id)
    A.refresh(); S.Refresh()
    local record=assert(item(S,id)); S.revealSaved=true; S.Select(record)
    S.ArrangeRecordText()
    return record
end
local function caption(p,text) return (text:match("^|cff%x%x%x%x%x%x(.-)|r\n")) end

for _,french in ipairs({false,true}) do
    local tag=french and "FR " or "EN "
    local p,s,e,S,A,setReady=start(french)
    local d=S.detail
    local L=p.L
    local from=L("From import")
    check(french==(from=="Importé"),tag.."the caption is localized: "..from)
    check(L("Delete imported notes")==(french and "Supprimer les notes importées" or "Delete imported notes"),tag.."the checkbox is localized")

    -- Own note only: as before.
    local own=put(A,{fullName="Ari North",note="my note"})
    S.nav.blacklist:Click(); show(S,A,own.id)
    check(d.note:GetText()=="my note",tag.."own note only: shown as today")
    -- Neither: the placeholder stays.
    local none=put(A,{fullName="Bo North"}); show(S,A,none.id)
    check(d.note:GetText()==L("No note"),tag.."no note at all: the placeholder")
    -- Imported only: no "No note" line, a muted caption.
    local only=put(A,{fullName="Cy North",importedNotes={"first","second"}}); show(S,A,only.id)
    local text=d.note:GetText()
    check(not text:find(L("No note"),1,true),tag.."imported only: no placeholder line")
    check(caption(p,text)==from,tag.."the text starts with the caption")
    check(text:find("\n"..from.."\nsecond",1,true) or text:find("|r\nsecond",1,true),tag.."each note has its caption")
    local _,captions=text:gsub("|r\n","")
    check(captions==2,tag.."one caption per imported note")
    local m=p.colors.muted
    check(text:sub(1,10)==string.format("|cff%02x%02x%02x",math.floor(m[1]*255+.5),math.floor(m[2]*255+.5),math.floor(m[3]*255+.5)),tag.."the caption takes the muted colour")
    check(d.noteView:IsShown() and not d.emptyNote:IsShown() and not S.addNote:IsShown(),tag.."the note box is shown, not the empty box")
    -- Both: own first, then the imported ones.
    local both=put(A,{fullName="Di North",note="mine",importedNotes={"theirs"}}); show(S,A,both.id)
    text=d.note:GetText()
    check(text:sub(1,6)=="mine\n\n" and text:find("theirs",1,true),tag.."own note first, then the imported ones")
    check(d.note:GetText()==text and d.noteView:IsShown(),tag.."both share one note box")
    -- Hostile text is shown as text.
    local evil=put(A,{fullName="Ed North",importedNotes={"|cffff0000red|r |Hitem:1|h[x]|h |TInterface\\Icons\\a:16|t"}}); show(S,A,evil.id)
    text=d.note:GetText()
    check(text:find("||cffff0000red||r ||Hitem:1||h[x]||h ||TInterface",1,true),tag.."escape codes are doubled so they draw as text")
    -- The caption colour is an escape: a theme change that moves the muted colour rebuilds it.
    local before=text
    p.colors.muted[1]=0; p.ApplyInterfaceColor("slateBlue")
    check(d.note:GetText()~=before and d.note:GetText():sub(1,10)=="|cff00"..string.format("%02x%02x",math.floor(p.colors.muted[2]*255+.5),math.floor(p.colors.muted[3]*255+.5)),tag.."the caption follows a theme change")
    p.colors.muted[1]=.69; p.ApplyInterfaceColor("default")

    -- A Friend that came from the Blacklist keeps the notes: no empty box, count of the own note only.
    local fr=put(A,{fullName="Fay North",membership="friend",importedNotes={"kept"}})
    S.nav.friend:Click(); show(S,A,fr.id)
    check(d.note:GetText():find("kept",1,true) and d.noteView:IsShown() and not d.emptyNote:IsShown(),tag.."a Friend with imported notes shows them, not the empty box")
    check(d.noteCount:GetText()=="","the count is empty with no own note")
    local fr2=put(A,{fullName="Gus North",membership="friend",note="abc",importedNotes={"kept kept kept"}}); show(S,A,fr2.id)
    check(d.noteCount:GetText()=="3 / 256","the count covers the own note only: "..tostring(d.noteCount:GetText()))
    local fr3=put(A,{fullName="Hal North",membership="friend"}); show(S,A,fr3.id)
    check(d.emptyNote:IsShown(),tag.."a Friend with no note keeps the empty box")

    -- Edit form: the field holds the own note, a checkbox offers the delete, unticked on every open.
    S.nav.blacklist:Click(); show(S,A,both.id)
    local form=S.editor.controls
    S.editButton:Click()
    check(form.formNote:GetText()=="mine","the field holds the own note only")
    check(form.importChoice:IsShown() and not form.guildShare:IsShown() and form.importChoice.label:GetText()==L("Delete imported notes"),tag.."the checkbox takes the guild checkbox's place")
    check(not form.importChoice.selected,tag.."unticked on open")
    form.importChoice:Click(); check(form.importChoice.selected,tag.."a click ticks it")
    form.formCancel:Click()
    check(#A.store.get(both.id).importedNotes==1 and A.store.get(both.id).note=="mine","Cancel changes nothing")
    S.editButton:Click()
    check(not form.importChoice.selected,tag.."unticked again on the next open")
    form.formNote:SetText("mine v2"); form.formSave:Click()
    local saved=A.store.get(both.id)
    check(saved.note=="mine v2" and saved.importedNotes and saved.importedNotes[1]=="theirs","Save without the tick keeps the imported notes")
    S.editButton:Click(); form.importChoice:Click(); form.formSave:Click()
    saved=A.store.get(both.id)
    check(saved.importedNotes==nil and saved.note=="mine v2" and not form.form:IsShown(),tag.."Save with the tick deletes them with the other changes")
    check(item(S,both.id).importedNotes==nil,tag.."the list item follows")
    S.editButton:Click()
    check(not form.importChoice:IsShown(),tag.."no checkbox without imported notes")
    form.formCancel:Click()

    -- Moving a Friend that holds imported notes: kept; the checkbox only where the guild one is not shown.
    show(S,A,fr.id); S.nav.friend:Click(); show(S,A,fr.id)
    setReady(false); S.moveButton:Click()
    check(form.form:IsShown() and form.importChoice:IsShown() and not form.guildShare:IsShown(),tag.."a move without guild sharing offers the delete")
    form.formCancel:Click()
    setReady(true); S.moveButton:Click()
    check(form.guildShare:IsShown() and not form.importChoice:IsShown(),tag.."a move with the guild checkbox never shows both")
    -- Never shared: the guild approval holds the own note only.
    local approvals={}
    p.GuildBlacklistActions.share=function(record,scope,approval) approvals[#approvals+1]=approval; return "shared" end
    form.formNote:SetText("my reason"); form.guildShare:Click()
    form.reasonOptions.spam:Click(); form.formSave:Click()
    local moved=A.store.find(3,"Fay North")
    check(moved and moved.membership=="blacklist" and moved.importedNotes and moved.importedNotes[1]=="kept",tag.."the move keeps the imported notes")
    check(#approvals==1 and approvals[1].note=="my reason","the guild approval carries the own note")
    for k,v in pairs(approvals[1]) do
        local blob=type(v)=="table" and table.concat(v,",") or tostring(v)
        check(not blob:find("kept",1,true),tag.."no imported text in the guild approval field "..k)
    end
    -- A move back to Friends keeps them and deletes nothing.
    S.nav.blacklist:Click(); show(S,A,moved.id)
    S.moveButton:Click()
    check(A.store.get(moved.id) and A.store.get(moved.id).membership=="friend" and A.store.get(moved.id).importedNotes[1]=="kept",tag.."a move to Friends keeps the imported notes")
    -- An export holds the own note only.
    if p.BlacklistTransfer.available() then
        local textOut=p.BlacklistTransfer.encode(A.store,3,true)
        local decoded=p.BlacklistTransfer.decode(textOut,3)
        local blob=""
        for _,r in ipairs(decoded and decoded.rows or {}) do blob=blob..tostring(r.note)..tostring(r.name) end
        check(decoded and #decoded.rows>0 and not blob:find("theirs",1,true) and not blob:find("first",1,true) and not blob:find("kept",1,true),tag.."an export never holds imported text")
    end

    -- A tick on a box that then hides is dropped: guild ready during a move, then back and forth.
    local lost=put(A,{fullName="Ivo North",membership="friend",importedNotes={"kept"}})
    S.nav.friend:Click(); show(S,A,lost.id)
    setReady(false); S.moveButton:Click()
    form.importChoice:Click(); check(form.importChoice.selected,tag.."ticked while the box shows")
    setReady(true); S.editor.RefreshGuildShare()
    check(form.guildShare:IsShown() and not form.importChoice:IsShown() and not form.importChoice.selected,tag.."the guild box took over: the tick is dropped")
    local context=p.GuildBlacklist.context
    p.GuildBlacklist.context=function() return nil,"none",nil end
    S.editor.RefreshGuildShare()
    check(form.importChoice:IsShown() and not form.importChoice.selected,tag.."the box comes back unticked")
    p.GuildBlacklist.context=context
    S.editor.RefreshGuildShare()
    form.reasonOptions.spam:Click(); form.formSave:Click()
    local kept=A.store.find(3,"Ivo North")
    check(kept and kept.membership=="blacklist" and kept.importedNotes and kept.importedNotes[1]=="kept",tag.."a tick hidden by the guild box deletes nothing")

    -- Tick and save on a move without the guild box: the notes go, the rest stays.
    local gone=put(A,{fullName="Jon North",membership="friend",note="friend note",importedNotes={"bye"}})
    S.nav.friend:Click(); show(S,A,gone.id)
    setReady(false); S.moveButton:Click()
    form.importChoice:Click(); form.reasonOptions.fraud:Click(); form.formSave:Click()
    local after=A.store.find(3,"Jon North")
    check(after and after.membership=="blacklist" and after.importedNotes==nil and after.note=="friend note" and after.reasonIds[1]=="fraud",tag.."a ticked move deletes the notes and keeps the rest")

    -- A refresh while the box shows and is ticked keeps the tick, and Save then deletes the notes.
    local ticked=put(A,{fullName="Lou North",membership="friend",importedNotes={"bye"}})
    S.nav.friend:Click(); show(S,A,ticked.id)
    setReady(false); S.moveButton:Click()
    form.importChoice:Click(); S.editor.RefreshGuildShare()
    check(form.importChoice:IsShown() and form.importChoice.selected,tag.."a refresh keeps the tick while the box shows")
    form.reasonOptions.spam:Click(); form.formSave:Click()
    check(A.store.find(3,"Lou North").importedNotes==nil,tag.."Save after the refresh deletes the notes")

    -- Form height: the box adds one row.
    S.nav.blacklist:Click(); show(S,A,own.id)
    S.editButton:Click(); local plainHeight=form.form:GetHeight(); form.formCancel:Click()
    show(S,A,only.id); S.editButton:Click()
    check(form.form:GetHeight()==plainHeight+34 and form.formError.points[1][3]==-(453+16)-34,tag.."the form and its error line make room for the box")
    form.formCancel:Click()

    -- A.save deletes only for exactly true: edit and move.
    for _,value in ipairs({false,"yes",1}) do
        local rec=item(S,only.id)
        assert(A.save(rec,"blacklist",rec.fullName,"",nil,{"spam"},nil,nil,nil,value))
        check(A.store.get(only.id).importedNotes[1]=="first",tag.."edit keeps the notes for "..tostring(value))
        local f=put(A,{fullName="Kai "..tostring(value=="yes" and "North" or value==1 and "South" or "East"),membership="friend",importedNotes={"x"}})
        A.refresh(); S.Refresh()
        assert(A.save(item(S,f.id),"blacklist",f.fullName,"",nil,{"spam"},true,nil,nil,value))
        check(A.store.get(f.id).importedNotes[1]=="x",tag.."move keeps the notes for "..tostring(value))
    end
    assert(A.save(item(S,only.id),"blacklist","Cy North","",nil,{"spam"},nil,nil,nil,true))
    check(A.store.get(only.id).importedNotes==nil,tag.."true deletes on edit")

    -- A Guild row never shows an importedNotes field.
    S.nav.guildBlacklist:Click()
    S.RenderRecord({fullName="Guild One",note="shared",importedNotes={"leak"},reasonIds={"spam"},scope="read:guild-a",id="g1"},false)
    check(d.note:GetText()=="shared" and not d.note:GetText():find("leak",1,true),tag.."a Guild row ignores imported notes")
end

print("RESULT import-notes "..count.." passed; simulated, client look not checked")
