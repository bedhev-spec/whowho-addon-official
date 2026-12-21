-- Hidden characters in notes: removed when a note is written, imported and shown. Simulated widgets, no client proof.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; if not value then print("FAIL "..label); os.exit(1) end end

local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
s:event("ADDON_LOADED","WhoWho")
local N,A=p.CharacterName,p.manual
local ZW,BOM,SHY,RLO,LRI,SEL,TAG,NEL,LSEP="\226\128\139","\239\187\191","\194\173","\226\128\174","\226\129\166","\239\184\143","\243\160\128\160","\194\133","\226\128\168"

-- Each group alone and inside a text.
local groups={zeroWidth=ZW.."\226\128\140\226\128\141\226\129\160",bom=BOM,softHyphen=SHY,bidi=RLO.."\226\128\170\226\128\172"..LRI.."\226\129\169\226\128\143\216\156",
    selector=SEL,tag=TAG,separator=LSEP.."\226\128\169",joiner="\205\143\225\160\142"}
for label,chars in pairs(groups) do
    check(N.StripHidden(chars)=="",label..": alone, nothing is left")
    check(N.StripHidden("ab"..chars.."cd")=="abcd",label..": inside a text, the rest is kept")
end
check(N.StripHidden("Élan Ünder")=="Élan Ünder" and N.StripHidden("Привет мир")=="Привет мир" and N.StripHidden("Γειά σου")=="Γειά σου","accented, Russian and Greek text is unchanged")
check(N.StripHidden("a\tb\nc\r\nd")=="a\tb\nc\r\nd","tabs and line breaks are kept")
check(N.StripHidden("a\1b"..NEL)=="a\1b"..NEL and not p.GuildBlacklist.canShareNote("a\1b"),"control characters stay, and such a note is refused")
check(N.StripHidden("")=="" and N.StripHidden("plain")=="plain","empty and plain text are unchanged")
check(N.StripHidden("a\255b"..ZW)=="a\255b"..ZW,"invalid UTF-8 comes back unchanged")
-- Names behave as before.
check(N.NormalizeManual("Ari"..ZW.." North")==nil and N.NormalizeManual("Ari North")=="Ari North"
    and N.NormalizeManual("Ari North"..SHY)==nil and N.NormalizeManual("Ari\tNorth")==nil,"names still refuse hidden characters")

-- The validator is unchanged: a note of hidden characters is still a valid saved note.
local D=p.GuildBlacklistDetails
check(D.validNote(ZW) and D.validNote("a"..RLO.."b"),"a saved or received note with hidden characters still loads")
check(p.GuildBlacklist.canShareNote(ZW)==false and p.GuildBlacklist.canShareNote(RLO..BOM)==false,"a note with nothing visible cannot be shared")
check(p.GuildBlacklist.canShareNote("a"..ZW)==true and p.GuildBlacklist.canShareNote("hello")==true,"a note with visible text can be shared")

-- Import and export clean the note.
local BT=p.BlacklistTransfer
local U=e.C_EncodingUtil
local function make(data) return "WhoWho1:"..U.EncodeBase64(U.CompressString(U.SerializeCBOR(data))) end
do
    local out=BT.decode(make({v=1,region=3,list={
        {n="Ari North",r={"spam"},t="ke"..ZW.."pt"..RLO.."\nline\ttwo"},
        {n="Bo North",r={"spam"},t=ZW..BOM..SHY},
        {n="Cy North",r={"spam"},t=("x"):rep(255)..ZW.."yz"},
    }}),3)
    check(out and out.rows[1].note=="kept\nlinetwo","import: hidden characters leave a note, line breaks stay (tabs go, as before)")
    check(out.rows[2].note==nil,"import: a note of hidden characters is no note")
    check(out.rows[3].note==("x"):rep(255).."y","import: the 256 limit counts the cleaned text")
    local seen={}
    A.store.add({membership="blacklist",identityState="resolved",region=3,fullName="Dee North",reasonIds={"spam"},note="a"..ZW.."b"},100)
    local text=BT.encode(A.store,3,true)
    local back=U.DeserializeCBOR(U.DecompressString(U.DecodeBase64(text:sub(9))))
    check(back.list[1].t=="ab","export: a note saved with hidden characters is written without them")
    -- A legacy note that is all hidden characters is left out, and what leaves imports back clean.
    A.store.add({membership="blacklist",identityState="resolved",region=3,fullName="Eli North",reasonIds={"spam"},note=ZW..RLO..BOM},100)
    local out=U.DeserializeCBOR(U.DecompressString(U.DecodeBase64(BT.encode(A.store,3,true):sub(9))))
    local byName={}
    for _,row in ipairs(out.list) do byName[row.n]=row end
    check(byName["Eli North"] and byName["Eli North"].t==nil,"export: a note of hidden characters is no note")
    local imported={}
    for _,row in ipairs(BT.decode(BT.encode(A.store,3,true),3).rows) do imported[row.name]=row.note end
    check(imported["Dee North"]=="ab" and imported["Eli North"]==nil,"export: the text imports back clean")
    -- A clean note leaves byte for byte as it did.
    local clean="Ça va\nПривет\tx"
    local fake={export=function() return {regions={[3]={[1]={id=1,membership="blacklist",identityState="resolved",region=3,
        fullName="Fay North",reasonIds={"spam"},note=clean}}}} end}
    check(BT.encode(fake,3,true)==make({v=1,region=3,list={{n="Fay North",r={"spam"},t=clean}}}),"export: a clean note is written byte for byte")
end

-- Editor: Save writes the cleaned note, the box and counter show it, and hidden-only is an empty note.
p.Toggle()
local S=p.Shell
S.nav.friend:Click()
local form
local function addFriend(name,note)
    S.addButton:Click(); form=S.editor.controls
    form.formName:SetText(name); form.formNote:SetText(note)
end
addFriend("Ari North","ke"..ZW.."pt "..RLO.."note")
check(form.formCounter:GetText()=="9 / 256","the counter counts the cleaned text while typing: "..form.formCounter:GetText())
form.formSave:Click()
check(not form.form:IsShown(),"the Save closes the form")
local saved
for _,r in ipairs(S.records) do if r.fullName=="Ari North" then saved=r end end
check(saved and saved.note=="kept note","the saved note is cleaned")
addFriend("Bo North",ZW..BOM)
form.formSave:Click()
check(not form.form:IsShown() and form.formError:GetText()=="","a note of hidden characters saves like an empty note, with no error")
for _,r in ipairs(S.records) do if r.fullName=="Bo North" then saved=r end end
check(saved.fullName=="Bo North" and (saved.note==nil or saved.note==""),"the entry is saved without a note")
-- The limit counts the cleaned text: 256 visible characters plus hidden ones fit.
addFriend("Cy North",("x"):rep(256)..ZW..ZW)
check(form.formNote:GetText()==("x"):rep(256)..ZW..ZW and form.formCounter:GetText()=="256 / 256","256 visible characters plus hidden ones are accepted")
form.formSave:Click()
for _,r in ipairs(S.records) do if r.fullName=="Cy North" then saved=r end end
check(saved and saved.note==("x"):rep(256),"the saved note holds the 256 visible characters")
-- Opening an entry whose saved note holds hidden characters shows it clean.
local old=assert(A.save(nil,"friend","Hal North","o"..ZW.."ld"))
S.Refresh()
for _,r in ipairs(S.records) do if r.id==old.id then S.Select(r) end end
S.editButton:Click(); form=S.editor.controls
check(form.formNote:GetText()=="old" and form.formCounter:GetText()=="3 / 256","an old note opens without its hidden characters")
form.formCancel:Click()

-- Display: Friends row sub-line and the detail pane.
local row=assert(A.save(nil,"friend","Eve North","vi"..ZW.."sible"..LSEP.."tail"))
local blank=assert(A.save(nil,"friend","Fay North",ZW..BOM))
S.Refresh()
local function rowOf(name) for _,r in ipairs(S.rows) do if r.record and r.record.fullName==name then return r end end end
check(rowOf("Eve North").note:GetText():find("visible",1,true) and not rowOf("Eve North").note:GetText():find(ZW,1,true),"the Friends row shows the note without hidden characters")
check(not rowOf("Fay North").note:GetText():find(ZW,1,true) and not rowOf("Fay North").note:GetText():find(BOM,1,true),"a note of hidden characters shows no note on its row")
local function select(name) for _,r in ipairs(S.records) do if r.fullName==name then S.Select(r) end end S.ArrangeRecordText() end
select("Eve North")
check(S.detail.note:GetText()=="visibletail" and S.detail.noteCount:GetText()=="11 / 256","the detail shows the cleaned note and counts it: "..tostring(S.detail.note:GetText()))
select("Fay North")
check(S.detail.note:GetText()==p.L("No note") and S.detail.noteCount:GetText()=="","a note of hidden characters reads No note")
check(S.addNote:IsShown() and S.detail.emptyNote:IsShown(),"a note of hidden characters offers Add note, as an empty note does")
select("Eve North")
check(not S.addNote:IsShown() and not S.detail.emptyNote:IsShown(),"a note with visible text offers no Add note")

-- Imported notes on a Blacklist entry.
p.GuildBlacklist={canShareNote=function() return true end,context=function() return "guild-a","ready","read:guild-a" end,
    list=function() return {} end,peerCount=function() end,requestSync=function() end}
S.nav.blacklist:Click()
local entry=assert(A.store.add({membership="blacklist",identityState="resolved",region=3,fullName="Gus North",reasonIds={"spam"},
    importedNotes={"a"..ZW.."b",ZW..RLO}},100))
A.refresh(); S.Refresh()
local shownRecord
for _,r in ipairs(S.records) do if r.fullName=="Gus North" then shownRecord=r end end
check(shownRecord,"the imported entry is listed")
S.revealSaved=true; S.Select(shownRecord)
S.ArrangeRecordText()
local text=S.detail.note:GetText()
check(text:find("ab",1,true) and not text:find(ZW,1,true) and not text:find(RLO,1,true),"an imported note is shown cleaned")
local _,captions=text:gsub("|r\n","")
check(captions==1,"an imported note of hidden characters is left out")

print(string.format("RESULT hidden-note %d passed",count))
