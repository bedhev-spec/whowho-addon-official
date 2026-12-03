-- A typed name is saved and shown with a capital first letter on each part; other letters and old saves are untouched.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local p,s=H.fresh(root,nil,{484,800},{region=3,time=100})
s:event("ADDON_LOADED","WhoWho")
local A,S=p.manual,p.Shell
local N=p.CharacterName


-- The normalizer: first letter of each space-separated part only, accented and unknown letters handled.
for _,case in ipairs({
    {"bryan lebo","Bryan Lebo"},{"margôt durand","Margôt Durand"},{"élise d'arcy","Élise D'arcy"},
    {"bRYAN lebo","BRYAN Lebo"},{"  zoë   ñandú ","Zoë Ñandú"},{"ÿvain ølaf","Ÿvain Ølaf"},{"σοφία δημητρίου","Σοφία Δημητρίου"},
    {"Élodie Pâlemont","Élodie Pâlemont"},{"ăbel ćorić","Ăbel Ćorić"},{"Ăbel Ćorić","Ăbel Ćorić"},{"1abc -x","1abc -x"},{"ßeta ǆa","ßeta ǆa"},
    -- Greek accented vowels (fold exceptions), 3-byte and 4-byte first letters (Vietnamese, Deseret, Adlam).
    {"άλεξ όλγα","Άλεξ Όλγα"},{"ύλη ώρα","Ύλη Ώρα"},{"ạnh ếm","Ạnh Ếm"},{"𐐨ab 𐐩cd","𐐀ab 𐐁cd"},{"𞤢ab 𞤣cd","𞤀ab 𞤁cd"},
    -- Cherokee and Georgian letters stay as typed: their fold ranges point the other way or have no capital.
    {"Ꭰab Ᏸcd","Ꭰab Ᏸcd"},{"ꭰab ᏸcd","ꭰab ᏸcd"},{"აab ჽcd","აab ჽcd"},{"Აab Ⴀcd","Აab Ⴀcd"},
}) do
    check(N.NormalizeTyped(case[1])==case[2],"typed '"..case[1].."' becomes '"..case[2].."', got '"..tostring(N.NormalizeTyped(case[1])).."'")
end
check(N.NormalizeTyped("bRYAN",true)=="BRYAN" and N.NormalizeTyped("élise",true)=="Élise","a one-part draft is capitalized too")
check(N.NormalizeTyped("bryan")==nil and N.NormalizeTyped("a b c")==nil,"invalid input stays invalid")
check(N.IsComplete("bryan lebo") and N.IsFriendDraft("bryan") and not N.IsComplete("bryan"),"old lowercase names stay valid")

p.Toggle(); A.refresh()
S.nav.friend:Click()
local form=S.editor.controls
local function add(name,note)
    S.addButton:Click()
    form.formName:SetText(name); form.formNote:SetText(note or "x"); form.formName:ClearFocus(); form.formSave:Click()
end
local function select(record)
    for _,r in ipairs(S.records) do if r.id==record.id then S.selected=r; A.refresh(); S.selected=r; return r end end
end

-- Add: saved, listed and detailed with capitals.
add("margôt durand")
check(not form.form:IsShown(),"the lowercase Add saves: "..tostring(form.formError:GetText()))
local margot=A.store.find(3,"Margôt Durand")
check(margot and margot.fullName=="Margôt Durand","accented first letter saved capitalized")
local listed
for _,row in ipairs(S.rows) do if row.record and row.record.id==margot.id then listed=row end end
check(listed and listed.record.fullName=="Margôt Durand","the list shows the capitalized name")
select(margot)
check(S.detail.name:GetText():find("Margôt Durand",1,true) and not S.detail.name:GetText():find("margôt",1,true),
    "the details show the capitalized name")
add("élise d'arcy")
check(A.store.find(3,"Élise D'arcy").fullName=="Élise D'arcy","only the first letter of each part changes")
add("bRYAN")
local draft
for _,r in ipairs(A.records) do if r.fullName=="BRYAN" then draft=r end end
check(draft and draft.fullName=="BRYAN" and draft.identityState=="unresolved","a one-part Friend draft is capitalized")

-- An old lowercase entry keeps its spelling and still edits and saves.
local old=assert(A.store.add({fullName="bryan lebo",region=3,identityState="resolved",membership="friend",note="n"},110))
local oldDraft=assert(A.store.add({fullName="tomas",identityState="unresolved",membership="friend",note="n"},111))
A.refresh(); S.SetSection("blacklist"); S.SetSection("friend")
select(old)
S.editButton:Click()
check(form.formName:GetText()=="bryan lebo","the form shows the saved spelling")
form.formNote:SetText("edited"); form.formSave:Click()
check(not form.form:IsShown() and form.formError:GetText()=="" and A.store.get(old.id).note=="edited" and A.store.get(old.id).fullName=="bryan lebo",
    "editing an old lowercase entry saves without a rename error, spelling kept")
select(oldDraft)
S.editButton:Click()
form.formNote:SetText("edited draft"); form.formSave:Click()
check(not form.form:IsShown() and A.store.get(oldDraft.id).note=="edited draft" and A.store.get(oldDraft.id).fullName=="tomas",
    "an untouched old lowercase draft keeps its spelling")
select(A.store.get(oldDraft.id))
S.editButton:Click()
form.formName:SetText("tomas keller"); form.formNote:SetText("full"); form.formName:ClearFocus(); form.formSave:Click()
check(not form.form:IsShown() and A.store.get(oldDraft.id).fullName=="Tomas Keller" and A.store.get(oldDraft.id).identityState=="resolved",
    "completing a draft capitalizes the typed name")

-- A search with no result prefills the Add form with the capitalized name.
S.SetSection("blacklist"); S.SetSection("friend")
S.searchBox:SetText("zed alpha"); S.Refresh()
S.addButton:Click()
check(form.formName:GetText()=="Zed Alpha","the prefilled name from a search is capitalized, got '"..form.formName:GetText().."'")
form.formCancel:Click(); S.searchBox:SetText(""); S.Refresh()

-- The duplicate of a capitalized name typed in lowercase still opens the existing entry; so does an old lowercase one.
for _,target in ipairs({margot,old}) do
    S.SetSection("blacklist"); S.SetSection("friend"); S.selected=nil
    S.addButton:Click()
    form.formName:SetText(target.fullName:lower()); form.formNote:SetText("x"); form.formName:ClearFocus(); form.formSave:Click()
    check(form.formSave.label:GetText()=="Open existing" and form.formError:GetText():find(target.fullName,1,true),
        "lowercase duplicate of "..target.fullName.." is reported")
    form.formSave:Click()
    check(not form.form:IsShown() and S.selected and S.selected.id==target.id and S.selected.fullName==target.fullName,
        "Open existing opens "..target.fullName)
end
check(s.forbiddenCalls==0,"zero forbidden actions")
print(("RESULT name capital %d checks passed"):format(count))
