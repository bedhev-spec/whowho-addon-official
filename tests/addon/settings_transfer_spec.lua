-- Settings Import/Export tab: export, import with its confirmation, the dialog's closing paths, the six-tab strip. Simulated widgets, not client-verified.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; if not value then print("FAIL "..label); os.exit(1) end end

local function boot(viewport,locale)
    local p,s,e=H.fresh(root,nil,viewport,{region=3,time=100})
    if locale then e.GetLocale=function() return locale end end
    s:event("ADDON_LOADED","WhoWho")
    p.Toggle()
    local S=p.Shell
    S.SetSection("settings")
    S.settingsTabs.transfer:Click()
    return p,s,e,S,p.manual,S.transfer
end
local function put(A,fields)
    local record={membership="blacklist",identityState="resolved",region=3,reasonIds={"spam"}}
    for k,v in pairs(fields) do record[k]=v end
    return assert(A.store.add(record,100))
end
-- A text made by a sender: rows {name,reasons,note}.
local function text(p,rows,region)
    local records={}
    for i,row in ipairs(rows) do
        records["r"..string.format("%03d",i)]={membership="blacklist",identityState="resolved",fullName=row[1],reasonIds=row[2] or {"spam"},note=row[3]}
    end
    local out=assert(p.BlacklistTransfer.encode({export=function() return {regions={[region or 3]=records}} end},region or 3,true))
    return out
end
local function shown(frame,wanted)
    for _,child in ipairs(frame.children or {}) do
        if child.kind=="FontString" and child:IsVisible() and child:GetText()==wanted then return child end
        local found=shown(child,wanted)
        if found then return found end
    end
end
local function names(A) local out={}; for _,r in ipairs(A.records) do out[#out+1]=r.fullName end; table.sort(out); return table.concat(out,",") end

-- Captions, texts and the five states of the page, both languages.
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local tag=locale..": "
    local p,s,e,S,A,ui=boot({1284,800},locale)
    local L=p.L
    check(S.settingsTabs.transfer.label:GetText()=="Import/Export","tab caption")
    check(shown(S.settings,L("Export")) and shown(S.settings,L("Import")),tag.."both bands show")
    check(shown(S.settings,L("Copies your Personal Blacklist. Anyone who has the text can read it.")),tag.."the warning shows")
    check(ui.exportButton.label:GetText()==L("Generate") and ui.importButton.label:GetText()==L("Import"),tag.."button captions")
    check(ui.exportNotes.label:GetText()==L("Include my notes") and ui.importNotes.label:GetText()==L("Import notes"),tag.."checkbox captions")
    check(ui.exportNotes.selected and not ui.importNotes.selected,tag.."Include my notes is ticked, Import notes is not")
    check(ui.importHint:GetText()==L("Paste a WhoWho text here") and ui.importHint:IsShown(),tag.."the placeholder shows while the field is empty")
    check(ui.exportField.SetMaxLettersArgs[1]==0 and ui.importField.SetMaxLettersArgs[1]==0,tag.."both fields take any length")
    check(ui.exportField:GetText()=="" and not ui.exportInfo:IsShown(),tag.."nothing is exported before the click")
    check(ui.exportButton.label:GetText()==(locale=="frFR" and "Générer" or p.L("Generate")),tag.."the button reads Generate")
    check(not ui.exportField:IsEnabled() and ui.exportButton:IsEnabled(),tag.."the export field is off while empty")
    check(ui.result.fontStyle[2]==14 and ui.friends.fontStyle[2]==13,tag.."the result is body size, the Friends line small")
    check(ui.result.textColor[1]==p.colors.text[1] and ui.result.textColor[1]~=p.colors.muted[1] and ui.friends.textColor[1]==p.colors.muted[1],tag.."result in text colour, Friends muted")
    check(not S.settings.side:IsShown(),tag.."the tab has no side pane")
    ui.importField:SetFocus()
    check(not ui.importHint:IsShown(),tag.."the placeholder hides on focus")
    ui.importField:ClearFocus()
    -- The tooltip holds the warning.
    ui.importNotes.scripts.OnEnter(ui.importNotes)
    check(e.GameTooltip.text==L("Be careful: you don't know what people wrote. WhoWho does not check these notes, is not responsible for them and does not endorse them."),tag.."the Import notes tooltip")
    ui.importNotes.scripts.OnLeave(ui.importNotes)
end

-- Export: only on the click; notes choice; empty list; too long.
do
    local p,s,e,S,A,ui=boot({1284,800})
    local L=p.L
    put(A,{fullName="Aldor Test",note="mine"}); put(A,{fullName="Bolvar Test",reasonIds={"fraud","spam"}})
    put(A,{fullName="Cairne Friend",membership="friend"})
    A.refresh()
    ui.exportButton:Click()
    local with=assert(p.BlacklistTransfer.encode(A.store,3,true))
    check(ui.exportField:GetText()==with and ui.exportField:HasFocus() and ui.exportField.highlight and ui.exportField.highlight[1]==0 and ui.exportField.cursor==0,"the click fills the field, focuses and selects all")
    check(ui.exportInfo:GetText()=="2 players. Press Ctrl+C to copy.","the count line: "..tostring(ui.exportInfo:GetText()))
    check(ui.exportField:IsEnabled(),"a generated text enables the field")
    ui.refresh()
    check(ui.exportField:IsEnabled(),"refresh keeps a filled field on")
    check(p.BlacklistTransfer.decode(with,3).rows[1].note=="mine","notes are in by default")
    ui.exportNotes:Click()
    check(ui.exportField:GetText()=="" and not ui.exportInfo:IsShown() and not ui.exportNotes.selected,"changing the box empties the field and the line")
    check(not ui.exportField:IsEnabled() and not ui.exportField:HasFocus(),"an emptied field is off and unfocused")
    ui.refresh()
    check(not ui.exportField:IsEnabled(),"refresh does not enable an empty field")
    ui.exportButton:Click()
    check(ui.exportField:GetText()==assert(p.BlacklistTransfer.encode(A.store,3,false)) and ui.exportField:GetText()~=with,"unticked: the text holds no notes")
    check(not p.BlacklistTransfer.decode(ui.exportField:GetText(),3).rows[1].note,"no note decodes")
    ui.exportField:SetText("typed over")
    ui.exportButton:Click()
    check(ui.exportField:GetText():find("^WhoWho1:")~=nil,"a later edit of the field is harmless: the next click fills it again")
    check(A.store.find(3,"Aldor Test").note=="mine" and not A.store.find(3,"Aldor Test").importedNotes,"the typed text was never saved")
    -- Too long: with the notes, then at all.
    local encode=p.BlacklistTransfer.encode
    p.BlacklistTransfer.encode=function(store,region,notes) if notes then return nil,"too_big" end return encode(store,region,notes) end
    ui.exportNotes:Click() -- ticked again
    ui.exportButton:Click()
    check(ui.exportField:GetText()=="" and ui.exportInfo:GetText()=="This list is too long to export with your notes. Untick them and try again.","too long with notes, fits without: "..tostring(ui.exportInfo:GetText()).." / "..tostring(ui.exportNotes.selected))
    check(not ui.exportField:IsEnabled(),"a failed export leaves the field off")
    p.BlacklistTransfer.encode=function() return nil,"too_big" end
    ui.exportButton:Click()
    check(ui.exportInfo:GetText()=="This list is too long to export.","too long for good")
    p.BlacklistTransfer.encode=function() return nil,"invalid_data" end
    ui.exportButton:Click()
    check(ui.exportInfo:GetText()=="Address book unavailable.","an unreadable book says so")
    p.BlacklistTransfer.encode=encode
    -- The class the row shows travels with the text.
    local coloured=put(A,{fullName="Colour Test",importedClass="MAGE"}); A.refresh()
    ui.exportButton:Click()
    local rowsOut=p.BlacklistTransfer.decode(ui.exportField:GetText(),3).rows
    local gotClass
    for _,r in ipairs(rowsOut) do if r.name=="Colour Test" then gotClass=r.class end end
    check(gotClass=="MAGE","a generated text carries the class the list shows")
    assert(A.delete(A.store.get(coloured.id)))
    -- A success then a failure without touching the box: the field goes off with the line.
    ui.exportButton:Click()
    check(ui.exportField:IsEnabled(),"generated again")
    local doomedAll={}
    for _,r in ipairs(A.records) do if r.membership=="blacklist" then doomedAll[#doomedAll+1]=r end end
    for _,r in ipairs(doomedAll) do assert(A.delete(r)) end
    ui.exportButton:Click()
    check(ui.exportInfo:GetText()=="No players to export." and ui.exportField:GetText()=="" and not ui.exportField:IsEnabled(),"success then no player: line shown, field off")
    -- A failed encode after a success.
    put(A,{fullName="Aldor Test"}); A.refresh()
    ui.exportButton:Click()
    p.BlacklistTransfer.encode=function() return nil,"invalid_data" end
    ui.exportButton:Click()
    p.BlacklistTransfer.encode=encode
    check(ui.exportField:GetText()=="" and not ui.exportField:IsEnabled(),"success then a failed export: field off")
    -- Window close and tab change with a text held.
    ui.exportButton:Click()
    S.window:Hide(); S.window:Show()
    check(ui.exportField:GetText()=="" and not ui.exportField:IsEnabled(),"closing the window turns the field off")
    ui.exportButton:Click()
    S.settingsTabs.general:Click(); S.settingsTabs.transfer:Click()
    check(ui.exportField:GetText()=="" and not ui.exportField:IsEnabled(),"leaving the tab turns the field off")
    -- A hand-emptied field: off, line gone; a later late event on a filled field changes nothing.
    ui.exportButton:Click()
    ui.exportField:SetText(""); ui.exportField.scripts.OnTextChanged(ui.exportField,true)
    check(not ui.exportField:IsEnabled() and not ui.exportInfo:IsShown(),"emptying the field by hand turns it off and drops the line")
    ui.exportButton:Click()
    ui.exportField.scripts.OnTextChanged(ui.exportField,true)
    check(ui.exportField:IsEnabled() and ui.exportField:HasFocus() and ui.exportInfo:IsShown(),"a user event on a filled field keeps focus and the line")
    ui.exportField.scripts.OnTextChanged(ui.exportField,false)
    -- An empty list.
    local doomed={}
    for _,r in ipairs(A.records) do if r.membership=="blacklist" then doomed[#doomed+1]=r end end
    for _,r in ipairs(doomed) do assert(A.delete(r)) end
    ui.exportButton:Click()
    check(ui.exportField:GetText()=="" and ui.exportInfo:GetText()=="No players to export.","an empty list leaves the field empty and says so")
    check(not ui.exportField:IsEnabled(),"no player: field off")
    ui.exportField.scripts.OnTextChanged(ui.exportField,false)
    check(ui.exportInfo:IsShown() and ui.exportInfo:GetText()=="No players to export.","an addon-side text event on the empty field keeps the line")
    check(ui.exportButton:IsEnabled(),"the button stays enabled")
end

-- Import: confirmation, cancel, save, refusals.
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local tag=locale..": "
    local p,s,e,S,A,ui=boot({1284,800},locale)
    local L=p.L
    put(A,{fullName="Old One",note="mine"}); put(A,{fullName="Jaina Proudmoore",membership="friend"})
    A.refresh()
    local signals=0
    p.Signals.on("bookChanged",function() signals=signals+1 end)
    local incoming=text(p,{{"New Player",{"fraud"},"hello"},{"Other Person",{"spam"}},{"Old One",{"griefing"},"theirs"},{"Jaina Proudmoore"},{"Current Character"}})
    ui.importField:SetText(incoming)
    ui.importButton:Click()
    check(ui.dialog and ui.dialog:IsShown() and S.scrim:IsShown(),tag.."the confirmation opens over the scrim")
    check(ui.dialog.message:GetText()==L("Add %s and update %d?",L("%d players",2),1),tag.."it shows the counts: "..tostring(ui.dialog.message:GetText()))
    check(names(A)=="Jaina Proudmoore,Old One" and signals==0,tag.."nothing is saved before the click")
    check(not ui.importButton:IsEnabled() and not ui.exportButton:IsEnabled() and not ui.importField:IsEnabled() and not ui.importNotes:IsEnabled(),tag.."the page is frozen behind the dialog")
    -- Cancel.
    ui.dialog.cancel:Click()
    check(not ui.dialog:IsShown() and not S.scrim:IsShown() and names(A)=="Jaina Proudmoore,Old One" and ui.importField:GetText()==incoming,tag.."Cancel saves nothing, keeps the text and drops the scrim")
    check(ui.importButton:IsEnabled() and ui.importField:IsEnabled() and ui.importNotes:IsEnabled() and ui.dialog.target==nil,tag.."the page is live again, the decoded list dropped")
    -- Confirm, notes off: the tick taken at the click.
    ui.importButton:Click()
    ui.dialog.confirm:Click()
    check(names(A)=="Jaina Proudmoore,New Player,Old One,Other Person" and signals==1,tag.."Import saves the plan once")
    check(not A.store.find(3,"Old One").importedNotes and not A.store.find(3,"New Player").importedNotes,tag.."notes were not imported")
    check(ui.result:GetText()==L("%d added, %d updated, %d unchanged, %d skipped.",2,1,0,2),tag.."the result line: "..tostring(ui.result:GetText()))
    check(ui.friends:GetText()==L("In your Friends, not changed: %s","Jaina Proudmoore"),tag.."the Friends line")
    check(ui.importField:GetText()=="" and not ui.dialog:IsShown() and not S.scrim:IsShown(),tag.."a save empties the paste field")
    -- Nothing to add or update: result line only, text kept.
    ui.importField:SetText(incoming)
    ui.importButton:Click()
    check(not (ui.dialog:IsShown()) and ui.result:GetText()==L("Nothing new to import.").." "..L("%d added, %d updated, %d unchanged, %d skipped.",0,0,3,2) and signals==1 and ui.importField:GetText()==incoming,tag.."no confirmation when nothing changes")
    -- Notes on: a tick counted at the open is what saves.
    ui.importNotes:Click()
    ui.importButton:Click()
    check(ui.dialog:IsShown() and ui.dialog.message:GetText()==L("Add %s and update %d?",L(p.Plural(0,"%d player","%d players"),0),2),tag.."with notes the same text updates two players")
    ui.dialog.confirm:Click()
    check(A.store.find(3,"Old One").importedNotes[1]=="theirs" and A.store.find(3,"New Player").importedNotes[1]=="hello",tag.."notes imported on the tick")
    -- Refusals keep the text and show their line.
    local refusals={
        {"garbage","This text is incomplete or damaged. Copy it again."},
        {"","Paste a WhoWho text first."},
        {" \n  ","Paste a WhoWho text first."},
        {"WhoWho2:AAAA","This text was made by a newer WhoWho. Update to import it."},
    }
    for _,case in ipairs(refusals) do
        ui.importField:SetText(case[1]); ui.importButton:Click()
        check(ui.result:GetText()==L(case[2]) and not ui.dialog:IsShown() and ui.importField:GetText()==case[1],tag.."refused: "..case[1])
    end
    local foreign=text(p,{{"Zed Foreign"}},4)
    ui.importField:SetText(foreign); ui.importButton:Click()
    check(ui.result:GetText()==L("This list comes from another region.") and ui.importField:GetText()==foreign and not ui.dialog:IsShown(),tag.."another region is refused and the text kept")
    -- Lines and spaces added by a chat app.
    ui.importField:SetText("  "..incoming:sub(1,20).."\n "..incoming:sub(21)); ui.importNotes:Click()
    ui.importButton:Click()
    check(ui.result:GetText()==L("Nothing new to import.").." "..L("%d added, %d updated, %d unchanged, %d skipped.",0,0,3,2),tag.."a text with spaces and line breaks reads")
end

-- Three imports in a row: each answers visibly and the button stays live; typing drops the old answer, an addon SetText does not.
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    for _,notes in ipairs({false,true}) do
        local tag=locale.." notes="..tostring(notes)..": "
        local p,s,e,S,A,ui=boot({1284,800},locale)
        local L=p.L
        put(A,{fullName="Jaina Proudmoore",membership="friend"}); A.refresh()
        local incoming=text(p,{{"New Player",{"fraud"},"hello"},{"Jaina Proudmoore"}})
        if notes then ui.importNotes:Click() end
        local same=L("Nothing new to import.").." "..L("%d added, %d updated, %d unchanged, %d skipped.",0,0,1,1)
        -- With notes on, a repeated text still adds its notes (up to five), so it asks again: confirm it.
        local function click()
            ui.importButton:Click()
            if ui.dialog and ui.dialog:IsShown() then ui.dialog.confirm:Click() end
        end
        for round=1,3 do
            ui.importField:SetText(incoming); click()
            check(not ui.dialog:IsShown() and ui.result:IsShown() and ui.result:GetText()~="",tag.."round "..round..": visible answer "..tostring(ui.result:GetText()))
            if round==1 then check(ui.result:GetText()==L("%d added, %d updated, %d unchanged, %d skipped.",1,0,0,1),tag.."first: counts shown")
            elseif not notes then check(ui.result:GetText()==same,tag.."round "..round..": nothing-new line") end
            check(ui.friends:IsShown() and ui.importButton:IsEnabled() and ui.importField:IsEnabled(),tag.."round "..round..": Friends line, page live")
            -- The user edits the paste: the stale answer goes, then the click answers anew.
            ui.importField:SetFocus(); ui.importField:Insert("x")
            check(not ui.result:IsShown() and not ui.friends:IsShown(),tag.."round "..round..": typing drops the old answer")
            ui.importField:SetText(incoming); click()
            check(ui.result:IsShown(),tag.."round "..round..": a fresh answer")
        end
        -- An addon SetText keeps the answer.
        ui.importField:SetText(incoming); click()
        ui.importField:SetText("another")
        check(ui.result:IsShown() and ui.friends:IsShown(),tag.."SetText keeps the answer")
    end
end

-- A reason stays when the user types.
do
    local p,s,e,S,A,ui=boot({1284,800})
    e.C_EncodingUtil=nil
    S.settingsTabs.general:Click(); S.settingsTabs.transfer:Click()
    ui.importField:Insert("x")
    check(ui.result:IsShown() and ui.result:GetText()=="Export and import are unavailable.","the unavailable reason survives typing")
end

-- A missed OnHide cannot freeze the page: showing it again frees it.
do
    local p,s,e,S,A,ui=boot({1284,800})
    ui.importField:SetText(text(p,{{"New Player"}})); ui.importButton:Click()
    ui.dialog:Hide()
    ui.dialog.target={}
    ui.refresh()
    check(not ui.importButton:IsEnabled(),"a stale target freezes the page")
    S.settingsTabs.general:Click(); S.settingsTabs.transfer:Click()
    check(ui.importButton:IsEnabled() and ui.importField:IsEnabled() and ui.dialog.target==nil,"showing the page frees it")
end

-- OnHide must not depend on IsShown: a client that still says shown inside OnHide leaves the page live.
do
    local p,s,e,S,A,ui=boot({1284,800})
    local incoming=text(p,{{"New Player"}})
    ui.importField:SetText(incoming); ui.importButton:Click()
    ui.dialog.IsShown=function() return true end
    ui.dialog.cancel:Click()
    check(ui.importButton:IsEnabled() and ui.importField:IsEnabled() and ui.importNotes:IsEnabled(),"the page is live though IsShown lies")
    ui.importButton:Click()
    ui.dialog.confirm:Click()
    check(names(A)=="New Player" and ui.result:IsShown(),"and an import then works")
    ui.importField:SetText(incoming); ui.importButton:Click()
    check(ui.result:GetText():find("^"..p.L("Nothing new to import."))~=nil,"and the next one answers")
end

-- An import whose only change is a class: confirmation 0 added and 1 updated, the row marked, the same text again says nothing new.
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local p,s,e,S,A,ui=boot({1284,800},locale)
    local L=p.L
    local entry=put(A,{fullName="Colour Only"}); A.refresh()
    local fake={export=function() return {regions={[3]={r1={membership="blacklist",identityState="resolved",fullName="Colour Only",reasonIds={"spam"}}}}} end}
    local incoming=assert(p.BlacklistTransfer.encode(fake,3,false,{r1="MAGE"}))
    ui.importField:SetText(incoming); ui.importButton:Click()
    check(ui.dialog:IsShown() and ui.dialog.message:GetText()==L("Add %s and update %d?",L(p.Plural(0,"%d player","%d players"),0),1),locale..": a class-only text asks about 1 update")
    local cancel,confirm=ui.dialog.cancel,ui.dialog.confirm
    local left,right=cancel.points[1],confirm.points[1]
    check(#cancel.points==1 and #confirm.points==1 and left[3]==24 and right[3]==24,locale..": both buttons 24 px above the bottom")
    check(right[2]-confirm:GetWidth()/2-(left[2]+cancel:GetWidth()/2)==12,locale..": 12 px between Cancel and Import")
    check(left[2]-cancel:GetWidth()/2==-(right[2]+confirm:GetWidth()/2),locale..": the pair is centred")
    check(locale~="enUS" or left[2]==-56 and right[2]==56,locale..": English stays at -56/+56")
    ui.dialog.confirm:Click()
    check(A.store.find(3,"Colour Only").importedClass=="MAGE" and p.db.importMarks and p.db.importMarks[entry.id]==true,locale..": the class is saved and the row marked")
    check(ui.result:GetText()==L("%d added, %d updated, %d unchanged, %d skipped.",0,1,0,0),locale..": the result line")
    ui.importField:SetText(incoming); ui.importButton:Click()
    check(not ui.dialog:IsShown() and ui.result:GetText():find("^"..L("Nothing new to import."))~=nil,locale..": the same text again says nothing new")
end

-- The Friends line is cut with "+N" and escaped.
do
    local p,s,e,S,A,ui=boot({1284,800})
    local rows={}
    for i=1,8 do
        local name="Friend"..string.char(96+i).." Test"
        rows[#rows+1]={name}
        put(A,{fullName=name,membership="friend"})
    end
    A.refresh()
    ui.importField:SetText(text(p,rows)); ui.importButton:Click()
    check(ui.friends:GetText()=="In your Friends, not changed: Frienda Test, Friendb Test, Friendc Test, Friendd Test, Friende Test, +3","eight Friends show five names and +3: "..tostring(ui.friends:GetText()))
    check(select(2,ui.friends:GetText():gsub("Test",""))==5,"five names are listed")
end

-- Closing paths: Escape, the scrim, the window, the tab; a second dialog cannot strand the scrim.
do
    local p,s,e,S,A,ui=boot({1284,800})
    local incoming=text(p,{{"New Player"}})
    local function open()
        ui.importField:SetText(incoming); ui.importButton:Click()
        check(ui.dialog:IsShown() and S.scrim:IsShown(),"the dialog is open")
    end
    open()
    local special=false
    for _,name in ipairs(e.UISpecialFrames) do if name=="WhowhoImportDialog" then special=true end end
    check(special,"Escape closes it")
    ui.dialog:Hide()
    check(not S.scrim:IsShown() and names(A)=="","closed by Escape: nothing saved")
    open(); S.scrim.scripts.OnMouseDown(S.scrim)
    check(not ui.dialog:IsShown() and not S.scrim:IsShown() and names(A)=="","a click outside closes it")
    open(); S.window:Hide()
    check(not ui.dialog:IsShown() and ui.dialog.target==nil,"hiding the window closes it")
    S.window:Show(); S.SetSection("settings")
    open(); S.settingsTabs.general:Click()
    check(not ui.dialog:IsShown() and not S.scrim:IsShown() and ui.dialog.target==nil and names(A)=="","leaving the tab closes it and drops the list")
    S.settingsTabs.transfer:Click()
    open(); S.settings:Hide()
    check(not ui.dialog:IsShown() and not S.scrim:IsShown(),"leaving Settings closes it")
    S.settings:Show(); S.settingsTabs.transfer:Click()
    -- A second dialog opened meanwhile keeps the scrim when this one closes.
    open(); S.copyDialog:Show()
    ui.dialog:Hide()
    check(S.scrim:IsShown(),"the scrim stays for the other dialog")
    S.copyDialog:Hide()
    check(not S.scrim:IsShown(),"and goes with the last one")
end

-- A confirmation holds its list: typing, ticking or a new book cannot change what it saves.
do
    local p,s,e,S,A,ui=boot({1284,800})
    put(A,{fullName="Old One",note="mine"}); A.refresh()
    local incoming=text(p,{{"New Player",{"fraud"},"hello"},{"Old One",{"griefing"},"theirs"}})
    ui.importField:SetText(incoming); ui.importButton:Click()
    ui.importField:SetText(text(p,{{"Other Person"},{"Third Person"},{"Fourth Person"}}))
    ui.importNotes:Click()
    check(not ui.importNotes.selected,"a tick behind the dialog does nothing")
    ui.dialog.confirm:Click()
    check(names(A)=="New Player,Old One" and not A.store.find(3,"Old One").importedNotes,"the confirmed import is the one that was counted, notes off")
    -- A changed book: refused, nothing saved, text kept.
    ui.importField:SetText(incoming); ui.importNotes:Click(); ui.importButton:Click()
    A.region=4
    ui.dialog.confirm:Click()
    A.region=3
    check(ui.result:GetText()=="Region or address book changed; no changes saved." and not A.store.find(3,"Old One").importedNotes and ui.importField:GetText()==incoming,"a region change before the click saves nothing and keeps the text")
    ui.importButton:Click()
    e.GetCurrentRegion=function() return 5 end
    ui.dialog.confirm:Click()
    e.GetCurrentRegion=function() return 3 end
    check(not A.store.find(3,"Old One").importedNotes and ui.importField:GetText()==incoming and ui.result:IsShown(),"a client region change saves nothing and shows the refusal")
    -- The own name unreadable: the refusal the Add form uses.
    e.UnitNameUnmodified=function() return nil end
    ui.importButton:Click()
    check(not ui.dialog:IsShown() and ui.result:GetText()=="Your character's name is unavailable. Try again shortly." and ui.importField:GetText()==incoming,"an unreadable own name refuses before any dialog")
end

-- Without the address book or the encoder: both buttons off, the reason under them.
do
    local p,s,e,S,A,ui=boot({1284,800})
    local encoder=e.C_EncodingUtil
    e.C_EncodingUtil=nil
    S.settingsTabs.general:Click(); S.settingsTabs.transfer:Click()
    check(not ui.exportButton:IsEnabled() and not ui.importButton:IsEnabled() and ui.result:GetText()=="Export and import are unavailable." and ui.exportInfo:GetText()=="Export and import are unavailable.","no encoder: both buttons disabled with the reason")
    e.C_EncodingUtil=encoder
    S.settingsTabs.general:Click(); S.settingsTabs.transfer:Click()
    check(ui.exportButton:IsEnabled() and ui.importButton:IsEnabled() and not ui.result:IsShown() and not ui.exportInfo:IsShown(),"the encoder is back: buttons live, reason gone")
    local store=A.store
    A.store=nil
    S.settingsTabs.general:Click(); S.settingsTabs.transfer:Click()
    check(not ui.exportButton:IsEnabled() and not ui.importButton:IsEnabled() and ui.exportInfo:GetText()=="Address book unavailable.","no address book: both buttons disabled with the reason")
    ui.exportButton:Click(); ui.importButton:Click()
    check(ui.exportField:GetText()=="" and not (ui.dialog and ui.dialog:IsShown()),"a disabled button does nothing")
    A.store=store
end

-- Singular and plural, 0 / 1 / 2, both languages; the cursor starts at the left; an old export goes when the page is shown again.
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local tag=locale..": "
    local p,s,e,S,A,ui=boot({1284,800},locale)
    local L=p.L
    local function players(n) return L(p.Plural(n,"%d player","%d players"),n) end
    for _,n in ipairs({1,2}) do
        local doomed={}
        for _,r in ipairs(A.records) do doomed[#doomed+1]=r end
        for _,r in ipairs(doomed) do assert(A.delete(r)) end
        for i=1,n do put(A,{fullName="Exp"..string.char(96+i).." Test"}) end
        A.refresh()
        ui.exportButton:Click()
        check(ui.exportInfo:GetText()==L("%s. Press Ctrl+C to copy.",players(n)) and ui.exportInfo:GetText():find(n==1 and ({enUS="^1 player%.",frFR="^1 joueur%.",deDE="^1 Spieler%."})[locale] or "^2 ")~=nil,tag..n.." exported: "..tostring(ui.exportInfo:GetText()))
        check(ui.exportField.cursor==0 and ui.exportField.highlight[1]==0 and ui.exportField.highlight[2]==-1 and ui.exportField:HasFocus(),tag.."the cursor starts at the left and everything is selected")
    end
    -- The dialog's first count: 0, 1 and 2 added.
    for _,n in ipairs({0,1,2}) do
        local rows={{"Zz Seed"}}
        for i=1,n do rows[#rows+1]={"Imp"..string.char(96+i).." Qux"} end
        if n==0 then put(A,{fullName="Zz Seed"}); A.refresh() end
        ui.importField:SetText(text(p,rows)); ui.importButton:Click()
        if n==0 then
            check(not ui.dialog or not ui.dialog:IsShown(),tag.."0 to add and 0 to update: no dialog")
            ui.importField:SetText(text(p,{{"Zz Seed",{"fraud"}}})); ui.importButton:Click()
            check(ui.dialog:IsShown() and ui.dialog.message:GetText()==L("Add %s and update %d?",players(0),1),tag.."0 added, 1 updated: "..ui.dialog.message:GetText())
        else
            check(ui.dialog:IsShown() and ui.dialog.message:GetText()==L("Add %s and update %d?",players(n),0),tag..n.." added: "..ui.dialog.message:GetText())
        end
        ui.dialog:Hide()
    end
end
do
    local p,s,e,S,A,ui=boot({1284,800},"frFR")
    put(A,{fullName="Cc Dd"}); A.refresh()
    ui.exportButton:Click()
    check(ui.exportInfo:GetText()=="1 joueur. Appuyez sur Ctrl+C pour copier.","French singular reads in full")
    ui.importField:SetText("kept"); ui.importButton:Click()
    check(ui.result:GetText()=="Ce texte est incomplet ou abîmé. Copiez-le à nouveau.","French damaged line")
    local own=p.manual
    local res=p.L("%d added, %d updated, %d unchanged, %d skipped.",1,2,3,4)
    check(res=="Ajoutés : 1, mis à jour : 2, inchangés : 3, ignorés : 4.","the French result line is neutral")
    -- Shown again: the old export and its line are gone, the paste stays.
    S.settingsTabs.general:Click(); S.settingsTabs.transfer:Click()
    check(ui.exportField:GetText()=="" and not ui.exportInfo:IsShown() and ui.importField:GetText()=="kept","a tab change clears the export, not the paste")
    ui.exportButton:Click()
    check(ui.exportField:GetText()~="","exported again")
    S.window:Hide(); S.window:Show()
    check(ui.exportField:GetText()=="" and not ui.exportInfo:IsShown() and ui.importField:GetText()=="kept","closing the window clears the export, not the paste")
end

-- Guards that a real path reaches: the scrim under another dialog, focus, tooltip, direct calls while the dialog is open.
do
    local p,s,e,S,A,ui=boot({1284,800})
    put(A,{fullName="Old One"}); A.refresh()
    ui.importField:SetText(text(p,{{"New Player"}}))
    ui.importField:SetFocus()
    ui.importButton:Click()
    check(not ui.importField:HasFocus(),"the paste field loses focus when the dialog opens")
    local target=ui.dialog.target
    ui.export(); ui.start()
    check(ui.exportField:GetText()=="" and ui.dialog.target==target,"export and import do nothing while the dialog is open")
    -- Another dialog open: the scrim stays when this one closes.
    ui.importButton:Click()
    S.deleteDialog:Show()
    ui.dialog:Hide()
    check(S.scrim:IsShown(),"the scrim stays under the delete dialog")
    S.deleteDialog:Hide()
    check(not S.scrim:IsShown(),"and goes with it")
    -- The tooltip goes when the box hides.
    ui.importNotes.scripts.OnEnter(ui.importNotes)
    check(e.GameTooltip:IsShown(),"the tooltip shows")
    ui.importNotes:Hide()
    check(not e.GameTooltip:IsShown(),"hiding the box hides the tooltip")
    ui.importNotes:Show()
end

-- A save behind the open dialog makes a new book; the import still goes, on the current book.
do
    local function open(rows)
        local p,s,e,S,A,ui=boot({1284,800})
        put(A,{fullName="Old One",reasonIds={"spam"}}); A.refresh()
        ui.importField:SetText(text(p,rows)); ui.importButton:Click()
        return A,ui,A.store
    end
    local function yes() return true end
    local rows={{"New Player",{"fraud"}},{"Old One",{"griefing"}}}
    local A,ui,store=open(rows)
    assert(A.observeWho(A.store.find(3,"Old One"),"MAGE",60,150,yes))
    assert(A.save(nil,"blacklist","Saved Behind","",nil,{"spam"}))
    check(A.store~=store,"the saves made a new book")
    ui.dialog.confirm:Click()
    check(A.store.find(3,"New Player") and A.store.find(3,"Saved Behind") and (A.store.find(3,"Old One").whoSeen or {}).class=="MAGE","the import went and kept both saves")
    check(ui.result:GetText()=="1 added, 1 updated, 0 unchanged, 0 skipped.","the line gives the new plan: "..tostring(ui.result:GetText()))
    A,ui=open({{"New Player",{"fraud"}}})
    assert(A.save(nil,"blacklist","New Player","",nil,{"fraud"}))
    ui.dialog.confirm:Click()
    check(ui.result:GetText():find("^Nothing new to import%. 0 added, 0 updated, 1 unchanged")~=nil,"a save that made it pointless: "..tostring(ui.result:GetText()))
    A,ui=open(rows)
    A.region=4
    ui.dialog.confirm:Click()
    A.region=3
    check(A.store.find(3,"New Player")==nil and ui.result:GetText()=="Region or address book changed; no changes saved.","a region change saves nothing and says so")
    A,ui,store=open(rows)
    A.store=nil
    ui.dialog.confirm:Click()
    A.store=store
    check(A.store.find(3,"New Player")==nil and ui.result:GetText()=="Address book unavailable.","no address book saves nothing and says so: "..tostring(ui.result:GetText()))
end

-- A 500,000 character paste fits and is refused as damaged, not cut.
do
    local p,s,e,S,A,ui=boot({1284,800})
    local big=("A"):rep(500000)
    ui.importField:SetText(big)
    check(#ui.importField:GetText()==500000,"the field holds 500,000 characters")
    ui.importButton:Click()
    check(ui.result:GetText()=="This text is incomplete or damaged. Copy it again." and #ui.importField:GetText()==500000,"a text without the prefix is refused and kept")
end

-- The tab strip: six captions in both languages, no overlap, two lines when the trimmed strip does not fit, pages 40 px lower then.
local widths={}
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    for _,viewport in ipairs({484,640,724,1064,1284}) do
        local p,s,e,S,A,ui=boot({viewport,800},locale)
        local tag=locale.." "..viewport..": "
        local pane=S.settings
        local keys={"alerts","friends","encounters","general","transfer","changelog"}
        local rows,line,lastRight,lastY={}, {},0,nil
        local caption={}
        for _,key in ipairs(keys) do
            local tab=S.settingsTabs[key]
            local _,x,y=tab:GetPoint()
            check(tab:GetWidth()>=math.ceil(tab.label:GetUnboundedStringWidth()) and x>=24 and x+tab:GetWidth()<=pane:GetWidth()-24,tag..key.." fits its caption and the pane")
            if lastY and y~=lastY then check(y<lastY and x<lastRight,tag..key.." starts the second line at the left") ; lastRight=0 end
            check(x>=lastRight or lastRight==0,tag..key.." does not overlap the previous tab")
            lastRight,lastY=x+tab:GetWidth()+6,y
            rows[y]=true
            caption[#caption+1]=tab:GetWidth()
        end
        local lines=0; for _ in pairs(rows) do lines=lines+1 end
        local drop=lines==2 and 40 or 0
        check(lines==(viewport==484 and 2 or 1),tag.."the strip takes "..lines.." line(s)")
        widths[#widths+1]=tag..lines.." line(s), tab widths "..table.concat(caption,"/")
        local view=ui.view
        check(view:GetHeight()==pane:GetHeight()-123-drop-6,tag.."the view is "..drop.." px shorter on two lines: "..view:GetHeight())
        if lines==2 then
            local ys={}
            for _,key in ipairs(keys) do ys[select(3,S.settingsTabs[key]:GetPoint())]=true end
            check(ys[-71] and ys[-111],tag.."the two rows are 40 px apart")
        end
        check(select(3,view:GetPoint())==-(123+drop),tag.."the Import/Export page starts "..drop.." px lower")
        local rule
        for _,child in ipairs(pane.children) do
            if child.kind=="Texture" and child:GetHeight()==1 and child.points[1] and child.points[1][3]==-(110+drop) then rule=child end
        end
        check(rule,tag.."the rule sits under the last line")
        S.settingsTabs.changelog:Click()
        local heading=shown(pane,p.L("Version %s",p.Changelog.entries[1].version))
        check(heading and select(3,heading:GetParent():GetParent():GetPoint())==-(135+drop+7),tag.."the change log box starts "..drop.." px lower")
        S.settingsTabs.transfer:Click()
        -- Contents stay inside the page.
        for _,frame in ipairs({ui.exportBand,ui.exportField,ui.importField,ui.exportButton,ui.importButton,ui.importBand}) do
            local _,x=frame:GetPoint()
            check(x>=24 and x+frame:GetWidth()<=pane:GetWidth()-24+0.01,tag.."a control stays inside the page")
        end
    end
end
-- One width on each side of the flip: the most a tab gives up is 12 px.
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local p,s,e,S=boot({1284,800},locale)
    local strip=-6
    for _,tab in pairs(S.settingsTabs) do strip=strip+tab.fullWidth+6 end
    local flip=164+strip-72 -- (pane = viewport - 116, room = pane - 48) viewport where the room is the strip less 12 px on each of six tabs
    local function tabs(viewport)
        e.UIParent:SetSize(viewport,800); S.Layout()
        local rows,trimmed={},0
        for _,key in ipairs({"alerts","friends","encounters","general","transfer","changelog"}) do
            rows[select(3,S.settingsTabs[key]:GetPoint())]=true
            trimmed=math.max(trimmed,S.settingsTabs[key].fullWidth-S.settingsTabs[key]:GetWidth())
        end
        local n=0; for _ in pairs(rows) do n=n+1 end
        return n,trimmed
    end
    local n,trimmed=tabs(flip)
    check(n==1 and trimmed==12,locale..": at the flip width the strip is one line, trimmed 12 px: "..n.."/"..trimmed)
    n,trimmed=tabs(flip-1)
    check(n==2 and trimmed==0,locale..": one px narrower it takes two lines, untrimmed: "..n.."/"..trimmed)
end
for _,line in ipairs(widths) do print("TABS "..line) end

print(("RESULT settings-transfer %d passed; simulated, client look not checked"):format(count))
