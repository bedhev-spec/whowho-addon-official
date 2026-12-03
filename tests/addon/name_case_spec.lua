-- Friends and Personal Blacklist names fold case for lookup and duplicates; saved spelling is untouched.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local p,s,e=H.fresh(root,nil,{484,800},{region=3,time=100})
s:event("ADDON_LOADED","WhoWho")
local Book=p.manual
local store=Book.store

-- Store level: lowercase-typed record is found by the capitalized world name.
local typed=assert(store.add({fullName="veyra ashfall",region=3,identityState="resolved",membership="friend",note="n"},100))
local found=store.find(3,"Veyra Ashfall")
check(found and found.id==typed.id and found.fullName=="veyra ashfall","capitalized name finds lowercase record, spelling kept")
local again,issue=store.add({fullName="Veyra Ashfall",region=3,identityState="resolved",membership="blacklist",
    reasonIds={"other"},note="n"},101)
check(again==nil and issue=="duplicate","case-only add collides")

-- Saved case-only twins both load; exact spelling wins, otherwise the lowest id.
local twin=assert(store.add({fullName="Mira Stone",region=3,identityState="resolved",membership="friend",note="n"},102))
local data=store.export()
local second={}
for k,v in pairs(data.regions[3][twin.id]) do second[k]=v end
second.id=twin.id+1; second.fullName="mira stone"
data.regions[3][second.id]=second; data.nextId=second.id+1
local q,s2=H.fresh(root,nil,{484,800},{region=3,time=100,db=data})
s2:event("ADDON_LOADED","WhoWho")
local pair=q.manual.store
check(pair and pair.find(3,"Mira Stone").id==twin.id and pair.find(3,"mira stone").id==second.id,"exact spelling preferred")
check(pair.find(3,"MIRA STONE").id==twin.id,"otherwise lowest id")
check(pair.export().regions[3][second.id].fullName=="mira stone"
    and pair.export().regions[3][twin.id].fullName=="Mira Stone","saved spellings untouched")
assert(pair.delete(twin.id,3,"Mira Stone",nil))
check(pair.find(3,"MIRA STONE").id==second.id,"deleting the twin falls back to the other")

-- Editor: duplicate message across case.
local S=p.Shell
p.Toggle(); Book.refresh()
S.nav.friend:Click()
S.addButton:Click()
local form=S.editor.controls
form.formName:SetText("VEYRA ASHFALL"); form.formNote:SetText("x"); form.formName:ClearFocus(); form.formSave:Click()
check(form.formError:GetText()=="Already in Friends: veyra ashfall" and form.formSave.label:GetText()=="Open existing",
    "editor reports duplicate across case")
check(s.forbiddenCalls==0,"zero forbidden actions")
print(("RESULT name case %d checks passed"):format(count))
