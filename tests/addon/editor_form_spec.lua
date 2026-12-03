-- Offline widget simulation of editor save validation; not a native-client test.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value, label) count=count+1; assert(value,label) end
local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
local saveCalls,saveManual=0,p.manual.save
p.manual.save=function(...) saveCalls=saveCalls+1; return saveManual(...) end
s:event("ADDON_LOADED","WhoWho"); p.Toggle()
local S=p.Shell
local form
local function addFriend(name,note)
    S.addButton:Click(); form=S.editor.controls
    form.formName:SetText(name); form.formNote:SetText(note); form.formSave:Click()
end
local function snapshot()
    local out={#S.records}
    for _,r in ipairs(S.records) do out[#out+1]=r.id.."|"..r.fullName.."|"..tostring(r.note) end
    return table.concat(out,";")
end
S.nav.friend:Click()
addFriend("Élan Amber","kept note")
check(#S.records==1 and not form.form:IsShown() and saveCalls==1,"seed record saved")
local before=snapshot()

S.editButton:Click()
-- The note box trims over-long input as you type; drop the handler to reach the save-time length check.
form.formNote:SetScript("OnTextChanged",nil)
form.formNote:SetText(("x"):rep(257)); form.formSave:Click()
check(form.formError:GetText()=="Note must be valid text of at most 256 characters."
    and form.form:IsShown() and snapshot()==before,"overlong note is rejected and nothing is saved")
form.form:Hide()

S.editButton:Click()
form.formName:SetText("Élan Copper"); form.formSave:Click()
check(form.formError:GetText()=="Name is fixed for this saved character."
    and form.form:IsShown() and snapshot()==before,"saved name cannot change and nothing is saved")
form.form:Hide()

local realSecret=e.issecretvalue
for _,case in ipairs({{"name","hidden-name-sentinel","changed"},{"note","Élan Amber","hidden-note-sentinel"}}) do
    S.editButton:Click()
    form.formNote:SetText(case[3]); form.formName:SetText(case[2])
    local hidden=case[1]=="name" and case[2] or case[3]
    e.issecretvalue=function(v) return v==hidden or realSecret(v) end
    form.formSave:Click(); e.issecretvalue=realSecret
    check(form.formError:GetText()=="Text unavailable; no changes saved."
        and form.form:IsShown() and snapshot()==before,"unreadable "..case[1].." alone is rejected and nothing is saved")
    form.form:Hide()
end

S.addButton:Click(); form=S.editor.controls
form.formName:SetText("Élan Amber"); form.formNote:SetText("other note"); form.formName:ClearFocus(); form.formSave:Click()
check(form.formError:GetText()=="Already in Friends: Élan Amber" and form.formSave.label:GetText()=="Open existing"
    and form.form:IsShown() and snapshot()==before and saveCalls==1,"duplicate offers the existing entry and nothing is saved")
local _,cancelX=form.formCancel:GetPoint()
check(form.formName:HasFocus() and form.formSave:GetWidth()>=112 and cancelX==-(form.formSave:GetWidth()+36),
    "duplicate focuses the name and moves Cancel left of the widened Save button")
-- Name field: digits are stripped as the user types or pastes; prefilled text is left alone.
form.form:Hide(); S.addButton:Click(); form=S.editor.controls
local nf=form.formName
nf:SetText(""); nf:Insert("Foo1 Bar2")
check(nf:GetText()=="Foo Bar" and nf:GetCursorPosition()==7,"typed digits are removed")
nf:SetText("Ab"); nf:SetCursorPosition(1); nf:Insert("12")
check(nf:GetText()=="Ab" and nf:GetCursorPosition()==1,"cursor stays where the digits were typed")
nf:SetText(""); nf:Insert("12")
check(nf:GetText()=="","pasted digits leave the field empty")
nf:SetText(""); nf:Insert("Zoë Brånd")
check(nf:GetText()=="Zoë Brånd","accented letters are untouched")
nf:SetText("a1b"); nf:SetCursorPosition(1); nf:Insert("c")
check(nf:GetText()=="acb" and nf:GetCursorPosition()==2,"digits after the cursor do not move it")
nf:SetText("Zoë"); nf:Insert("1")
check(nf:GetText()=="Zoë" and nf:GetCursorPosition()==4,"cursor counts bytes after an accent and a stripped digit")
nf:SetText(""); form.formSave:Click()
check(form.formError:GetText()~="","invalid name shows an error")
nf:Insert("Q1")
check(nf:GetText()=="Q" and form.formError:GetText()=="","a strip still clears the name error")
nf:SetText("Élan Amber"); form.formSave:Click()
check(form.formSave.label:GetText()~="Save","duplicate offer shown")
nf:Insert("1")
check(nf:GetText()=="Élan Amber" and form.formSave.label:GetText()=="Save" and form.formError:GetText()=="","a strip still resets the duplicate offer")
local paints,setColor=0,nf.SetTextColor
nf.SetTextColor=function(...) paints=paints+1; return setColor(...) end
nf:SetText(""); paints=0; nf:Insert("Q1")
check(paints==1,"one repaint per stripped change")
nf.SetTextColor=setColor
form.form:Hide(); S.records[1].fullName="Zed9 Bar"; S.nav.friend:Click(); S.editButton:Click()
check(S.editor.controls.formName:GetText()=="Zed9 Bar","prefilled name with a digit is left as is")
S.editor.controls.form:Hide()
check(s.forbiddenCalls==0,"zero forbidden actions")
print(("RESULT editor form %d checks passed"):format(count))
