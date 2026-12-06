-- Simulated: the Friends delete flow (quick delete window, confirmation, scrim). Guild, copy and error-state flows live in guild_blacklist_ui, manual, panel_wording and ledger_dialogs specs.
local root=arg[1] or "."; local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
s:event("ADDON_LOADED","WhoWho")
p.Toggle()
local S=p.Shell
local clock
e.GetTime=function() return clock end
local function names()
    local out={}
    for _,record in ipairs(p.manual.records) do out[#out+1]=record.fullName end
    table.sort(out)
    return table.concat(out,",")
end
local function fill()
    for _,record in ipairs({table.unpack(p.manual.records)}) do p.manual.delete(record) end
    for _,name in ipairs({"Alpha Stone","Bravo Stone","Charlie Stone","Delta Stone","Echo Stone"}) do
        assert(p.manual.save(nil,"friend",name,""))
    end
    S.nav.friend:Click(); S.Refresh()
end

-- Quick delete: a press repeated inside half a second is ignored, so a rebound row never loses a second entry.
do
    fill()
    p.db.skipDeleteConfirmation=true
    local button=S.rows[1].deleteButton
    clock=100; button:Click()
    check(names()=="Bravo Stone,Charlie Stone,Delta Stone,Echo Stone" and not S.deleteDialog:IsShown(),"the first quick delete removes Alpha without a dialog: "..names())
    clock=100.2; button:Click()
    check(names()=="Bravo Stone,Charlie Stone,Delta Stone,Echo Stone" and not S.deleteDialog:IsShown(),"a press 0.2 s later deletes nothing and opens no dialog")
    clock=100.4; button:Click()
    check(names()=="Bravo Stone,Charlie Stone,Delta Stone,Echo Stone","an ignored press does not restart the window")
    clock=100.5; button:Click()
    check(names()=="Charlie Stone,Delta Stone,Echo Stone" and not S.deleteDialog:IsShown(),"exactly 0.5 s after the last delete the next entry goes")
    clock=100.99; button:Click()
    check(names()=="Charlie Stone,Delta Stone,Echo Stone","0.49 s after the second delete nothing goes")
    clock=101; button:Click()
    check(names()=="Delta Stone,Echo Stone","1.0 s after the first delete the next entry goes")
    -- A clock that moved back restarts the window instead of deleting.
    clock=50; button:Click()
    check(names()=="Delta Stone,Echo Stone","a clock that moved back deletes nothing")
    clock=50.2; button:Click()
    check(names()=="Delta Stone,Echo Stone","and the window runs from the new time")
    clock=50.5; button:Click()
    check(names()=="Echo Stone" and not S.deleteDialog:IsShown(),"0.5 s after the new time the entry goes")
end

-- An unreadable clock falls back to the confirmation dialog; a clock lost after a delete keeps the window shut until read again.
do
    fill()
    p.db.skipDeleteConfirmation=true
    local button=S.rows[1].deleteButton
    for _,bad in ipairs({"nil","nan"}) do
        clock=bad=="nan" and 0/0 or nil
        button:Click()
        check(S.deleteDialog:IsShown() and S.deleteTarget and S.deleteTarget.fullName=="Alpha Stone" and #p.manual.records==5,
            bad.." clock opens the confirmation for the entry")
        S.deleteCancel:Click()
    end
    local reads=0
    e.GetTime=function() reads=reads+1; return reads==1 and 200 or reads==2 and nil or clock end
    button:Click()
    check(names()=="Bravo Stone,Charlie Stone,Delta Stone,Echo Stone" and reads==2,"the first delete reads the clock twice")
    e.GetTime=function() return clock end
    clock=200.7; button:Click()
    check(names()=="Bravo Stone,Charlie Stone,Delta Stone,Echo Stone","the first readable press after a lost clock only starts the window")
    clock=201.2; button:Click()
    check(names()=="Charlie Stone,Delta Stone,Echo Stone","and the press 0.5 s later deletes")
end

-- The clock read can re-enter the window; a press whose row or pointer state changed meanwhile deletes nothing.
do
    fill()
    p.db.skipDeleteConfirmation=true
    local button=S.rows[1].deleteButton
    e.GetTime=function() S.sortButton:Click(); return 300 end
    button:Click()
    check(#p.manual.records==5 and not S.deleteDialog:IsShown(),"a row rebound during the clock read deletes nothing")
    S.sortButton:Click()
    e.GetTime=function() S.scrim:Show(); return 300 end
    button:Click()
    check(#p.manual.records==5 and not S.deleteDialog:IsShown(),"a scrim raised during the clock read deletes nothing")
    S.scrim:Hide()
    e.GetTime=function() return clock end
end

-- Confirmation: one delete with the row's identity, then the dialog, scrim and selection are gone.
do
    fill()
    p.db.skipDeleteConfirmation=false
    local row=S.rows[2]
    local record=row.record
    check(record.fullName=="Bravo Stone","fixture: row 2 is Bravo")
    S.Select(record)
    local calls,real={},p.manual.delete
    p.manual.delete=function(target) calls[#calls+1]=target; return real(target) end
    row.deleteButton:Click()
    check(S.deleteDialog:IsShown() and S.scrim:IsShown() and #calls==0 and #p.manual.records==5,"the row opens the dialog and deletes nothing")
    local t=S.deleteTarget
    check(t.id==record.id and t.region==record.region and t.fullName==record.fullName and t.guid==record.guid
        and t.membership=="friend" and not t.guild,"the dialog target carries the row's identity")
    S.deleteConfirm:Click()
    S.deleteConfirm:Click()
    p.manual.delete=real
    check(#calls==1 and calls[1]==t,"confirm deletes once with the dialog target")
    check(names()=="Alpha Stone,Charlie Stone,Delta Stone,Echo Stone","Bravo is gone and the others stay")
    check(not S.deleteDialog:IsShown() and not S.scrim:IsShown() and S.deleteTarget==nil,"the dialog and scrim close")
    check(S.selected==nil and S.selectedId==nil,"the deleted entry is no longer selected")
end

-- While the dialog is open the scrim blocks section changes; closing it unblocks them.
do
    fill()
    p.db.skipDeleteConfirmation=false
    S.rows[1].deleteButton:Click()
    check(S.deleteDialog:IsShown(),"fixture: dialog open")
    S.nav.blacklist:Click()
    check(S.section=="friend" and S.deleteDialog:IsShown() and S.deleteTarget,"a section change is refused while the dialog is open")
    S.window:Hide()
    check(not S.deleteDialog:IsShown() and not S.scrim:IsShown() and S.deleteTarget==nil,"hiding the window closes the dialog")
    S.window:Show()
    S.nav.blacklist:Click()
    check(S.section=="blacklist","a section change works again afterwards")
end

-- A confirmation raised while a delete runs cannot start a second delete; the flag clears afterwards.
do
    fill()
    p.db.skipDeleteConfirmation=false
    local first,second=S.rows[1].record,S.rows[2].record
    S.rows[1].deleteButton:Click()
    local calls,real={},p.manual.delete
    p.manual.delete=function(target)
        calls[#calls+1]=target.fullName
        if #calls==1 then
            S.deleteTarget={id=second.id,region=second.region,fullName=second.fullName,guid=second.guid,membership=second.membership}
            p.SetEnabled(S.deleteConfirm,true)
            S.deleteConfirm:Click()
        end
        return real(target)
    end
    S.deleteConfirm:Click()
    p.manual.delete=real
    check(#calls==1 and calls[1]==first.fullName,"a confirm pressed during a delete deletes nothing more: "..table.concat(calls,","))
    check(names()=="Bravo Stone,Charlie Stone,Delta Stone,Echo Stone" and not S.deleteDialog:IsShown(),"only the confirmed entry is gone and the dialog closed")
    S.rows[1].deleteButton:Click()
    check(S.deleteDialog:IsShown() and S.deleteTarget.fullName=="Bravo Stone","afterwards the next row opens its dialog")
    S.deleteConfirm:Click()
    check(names()=="Charlie Stone,Delta Stone,Echo Stone","and its confirm deletes it")
end

-- A press that started on another entry deletes nothing; the same row's own press opens the dialog.
do
    fill()
    p.db.skipDeleteConfirmation=false
    local row,other=S.rows[1],S.rows[2].record
    local function unblocked() return false end
    local D=p.RosterDelete
    D.Row(row,{record=other},unblocked,function() end)
    check(not S.deleteDialog:IsShown() and S.deleteTarget==nil and #p.manual.records==5,"a press that began on another entry opens no dialog")
    D.Row(row,{record=row.record},unblocked,function() end)
    check(S.deleteDialog:IsShown() and S.deleteTarget.id==row.record.id and #p.manual.records==5,"the row's own press opens the dialog for it")
    S.deleteCancel:Click()
end

-- A press while the scrim or the hovered filter menu blocks the pointer opens nothing; unblocked, the row opens its dialog.
do
    fill()
    p.db.skipDeleteConfirmation=false
    local row=S.rows[1]
    S.scrim:Show()
    row.deleteButton:Click()
    check(not S.deleteDialog:IsShown() and S.deleteTarget==nil and #p.manual.records==5,"a press under the scrim opens no dialog")
    S.scrim:Hide()
    S.filterMenu:Show(); S.filterMenu.pointerOver=true
    row.deleteButton:Click()
    check(not S.deleteDialog:IsShown() and S.deleteTarget==nil and #p.manual.records==5,"a press over the hovered filter menu opens no dialog")
    S.filterMenu.pointerOver=false
    row.deleteButton:Click()
    check(S.deleteDialog:IsShown() and S.deleteTarget.fullName=="Alpha Stone" and #p.manual.records==5,"a press with the filter menu open but not hovered opens the dialog")
    S.deleteCancel:Click(); S.filterMenu:Hide()
    row.deleteButton:Click()
    check(S.deleteDialog:IsShown() and S.deleteTarget.fullName=="Alpha Stone" and #p.manual.records==5,"unblocked, the row opens its dialog")
    S.deleteCancel:Click()
end

-- Opening the dialog closes an open filter menu; filtering works again once the dialog is closed.
do
    fill()
    p.db.skipDeleteConfirmation=false
    local role=S.facetLinks.roleFilter
    role:Click()
    check(S.filterMenu:IsShown(),"fixture: filter menu open")
    S.rows[1].deleteButton:Click()
    check(S.deleteDialog:IsShown() and not S.filterMenu:IsShown(),"the dialog hides the open filter menu")
    S.deleteCancel:Click()
    role:Click(); S.filterChoices.roleFilter.TANK:Click()
    check(S.roleFilter=="TANK","a filter pick works after the dialog closes")
    role.clear:Click()
    check(S.roleFilter==nil,"fixture: filter cleared")
end

-- A delete that throws must not block later deletes, and the error still reaches the caller.
do
    local real=p.manual.delete
    local function throwOnce() p.manual.delete=function() p.manual.delete=real; error("delete threw") end end

    fill(); p.db.skipDeleteConfirmation=false
    S.rows[1].deleteButton:Click()
    throwOnce()
    local ok,err=pcall(S.deleteConfirm.Click,S.deleteConfirm)
    check(not ok and tostring(err):find("delete threw",1,true),"a throwing confirm is not swallowed: "..tostring(err))
    check(#p.manual.records==5,"a throwing confirm deletes nothing")
    S.deleteCancel:Click()
    S.rows[1].deleteButton:Click()
    check(S.deleteDialog:IsShown() and S.deleteTarget and S.deleteTarget.fullName=="Alpha Stone","after a failed confirm the row opens its dialog")
    S.deleteConfirm:Click()
    check(names()=="Bravo Stone,Charlie Stone,Delta Stone,Echo Stone" and not S.deleteDialog:IsShown(),"and its confirm deletes the entry")

    fill(); p.db.skipDeleteConfirmation=true
    clock=300
    throwOnce()
    ok,err=pcall(S.rows[1].deleteButton.Click,S.rows[1].deleteButton)
    check(not ok and tostring(err):find("delete threw",1,true) and #p.manual.records==5,"a throwing quick delete deletes nothing and is not swallowed")
    clock=301; S.rows[1].deleteButton:Click()
    check(names()=="Bravo Stone,Charlie Stone,Delta Stone,Echo Stone","after a failed quick delete the next press deletes")

    -- A failing book hook runs behind a signal: it is reported once, as raised, and the delete finishes normally.
    fill(); p.db.skipDeleteConfirmation=false
    local reports,failure={},{}
    s.errorHandler=function(err) reports[#reports+1]=err end
    local B=p.BlacklistBanner; local hook=B.sightingsBookChanged
    B.sightingsBookChanged=function() B.sightingsBookChanged=hook; error(failure) end
    S.rows[1].deleteButton:Click()
    ok,err=pcall(S.deleteConfirm.Click,S.deleteConfirm)
    check(ok,"a failing book hook does not reach the confirm: "..tostring(err))
    check(#reports==1 and reports[1]==failure,"a failing book hook is reported once, with its own error")
    check(names()=="Bravo Stone,Charlie Stone,Delta Stone,Echo Stone" and not S.deleteDialog:IsShown(),"the delete finished and closed the dialog")
    S.rows[1].deleteButton:Click(); S.deleteConfirm:Click()
    check(names()=="Charlie Stone,Delta Stone,Echo Stone" and #reports==1,"a later delete works and reports nothing")

    -- A throw while the row opens its dialog.
    fill()
    local raise=S.deleteDialog.Raise
    S.deleteDialog.Raise=function() S.deleteDialog.Raise=raise; error("raise threw") end
    ok,err=pcall(S.rows[1].deleteButton.Click,S.rows[1].deleteButton)
    check(not ok and tostring(err):find("raise threw",1,true),"a throw while opening the dialog is not swallowed")
    S.deleteCancel:Click()
    S.rows[2].deleteButton:Click()
    check(S.deleteDialog:IsShown() and S.deleteTarget.fullName=="Bravo Stone","after a failed press the next row opens its dialog")
    S.deleteCancel:Click()
end

-- A delete button pressed while a row delete runs (other row, same row) does nothing; the next press works.
do
    local real,raise=p.manual.delete,S.deleteDialog.Raise
    -- Presses both buttons inside a running delete; the scrim is hidden so only the busy flag can refuse them.
    local function pressOthers() S.scrim:Hide(); S.rows[2].deleteButton:Click(); S.rows[1].deleteButton:Click() end

    fill(); p.db.skipDeleteConfirmation=false
    local first,raises,held,after=S.rows[1].record,0
    S.deleteDialog.Raise=function(...)
        S.deleteDialog.Raise=raise; raises=raises+1
        held=S.deleteTarget; pressOthers(); after=S.deleteTarget
        return raise(...)
    end
    S.rows[1].deleteButton:Click()
    check(raises==1 and held and held.fullName==first.fullName and after==held and S.deleteDialog:IsShown(),"presses while the dialog opens change nothing")
    S.deleteCancel:Click()
    S.rows[2].deleteButton:Click()
    check(S.deleteDialog:IsShown() and S.deleteTarget.fullName=="Bravo Stone","afterwards the next row opens its dialog")
    S.deleteCancel:Click()

    fill(); p.db.skipDeleteConfirmation=true; clock=400
    local calls={}
    p.manual.delete=function(target)
        p.manual.delete=real; calls[#calls+1]=target.fullName
        clock=401; pressOthers()
        return real(target)
    end
    S.rows[1].deleteButton:Click()
    p.manual.delete=real
    check(#calls==1 and calls[1]=="Alpha Stone" and names()=="Bravo Stone,Charlie Stone,Delta Stone,Echo Stone" and not S.deleteDialog:IsShown(),
        "presses while a quick delete runs delete nothing more: "..table.concat(calls,","))
    clock=402; S.rows[1].deleteButton:Click()
    check(names()=="Charlie Stone,Delta Stone,Echo Stone","afterwards the next quick delete works")
end

-- The re-raised error is the original value: same message without a position prefix, same table identity.
do
    local real=p.manual.delete
    fill(); p.db.skipDeleteConfirmation=false
    S.rows[1].deleteButton:Click()
    p.manual.delete=function() p.manual.delete=real; error("exact message",0) end
    local ok,err=pcall(S.deleteConfirm.Click,S.deleteConfirm)
    check(not ok and err=="exact message","the message arrives unchanged: "..tostring(err))
    S.deleteCancel:Click()
    local thrown={}
    S.rows[1].deleteButton:Click()
    p.manual.delete=function() p.manual.delete=real; error(thrown,0) end
    ok,err=pcall(S.deleteConfirm.Click,S.deleteConfirm)
    check(not ok and err==thrown,"a thrown table keeps its identity")
    S.deleteCancel:Click()
    S.rows[1].deleteButton:Click(); S.deleteConfirm:Click()
    check(names()=="Bravo Stone,Charlie Stone,Delta Stone,Echo Stone","a later delete works after the table throw")
end

-- Deleting another row keeps the selection and its detail; deleting the selected row clears it.
local function confirmDelete(row) row.deleteButton:Click(); S.deleteConfirm:Click() end
do
    fill()
    p.db.skipDeleteConfirmation=false
    local keep=S.rows[3].record
    S.Select(keep); S.compactDetail=true
    confirmDelete(S.rows[1])
    check(names()=="Bravo Stone,Charlie Stone,Delta Stone,Echo Stone","fixture: Alpha deleted")
    check(S.selectedId==keep.id and S.selected and S.selected.fullName=="Charlie Stone","deleting another row keeps the selection")
    check(S.compactDetail==true,"deleting another row keeps the compact detail")
    for _,row in ipairs(S.rows) do
        if row.record and row.record.id==keep.id then confirmDelete(row); break end
    end
    check(names()=="Bravo Stone,Delta Stone,Echo Stone" and S.selected==nil and S.selectedId==nil,"deleting the selected row clears it")
    check(S.compactDetail==false,"deleting the selected row leaves the compact detail")
end

-- With a revealed record outside the results: another delete keeps the reveal; deleting the revealed one clears the notice.
do
    fill()
    p.db.skipDeleteConfirmation=false
    S.searchBox:SetText("Alpha")
    local rec=assert(p.manual.save(nil,"friend","Zulu Stone",""))
    S.revealReason="Saved outside current results"; S.revealSaved=true; S.savedOutside=false; S.Select(rec)
    check(S.savedOutside and S.savedNotice:IsShown() and S.returnResults:IsShown(),"fixture: reveal active")
    confirmDelete(S.rows[1])
    check(not names():find("Alpha") and S.selectedId==rec.id and S.savedOutside and S.savedNotice:IsShown() and S.returnResults:IsShown(),"deleting another row keeps the reveal and its detail")
    -- No row lists a revealed record, so the dialog target is set directly.
    S.deleteDialog:Show(); p.SetEnabled(S.deleteConfirm,true)
    S.deleteTarget={id=rec.id,region=rec.region,fullName=rec.fullName,guid=rec.guid,membership=rec.membership}
    S.deleteConfirm:Click()
    check(not names():find("Zulu") and S.selected==nil and not S.savedOutside and not S.revealSaved and not S.savedNotice:IsShown() and not S.returnResults:IsShown(),"deleting the revealed row clears the notice and the pane")
    S.searchBox:SetText("")
end

check(s.forbiddenCalls==0,"no forbidden native call")
print(("RESULT roster-delete %d passed; simulated, no client capability established"):format(count))
