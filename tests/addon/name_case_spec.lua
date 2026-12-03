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

-- Evidence seen under the capitalized name survives a reload, guild absence folds, and a tombstone keeps its history across case.
do
    local friend=assert(store.add({fullName="lore west",region=3,identityState="resolved",membership="friend",note="n"},110))
    assert(store.observe(friend.id,3,"Lore West","lg","Guild",111,"MAGE",40,5))
    check(store.guildAbsent(friend.id,3,"lore west","lg",5,112),"guild absence works on a case-variant record")
    local listed=assert(store.add({fullName="bad west",region=3,identityState="resolved",membership="blacklist",
        reasonIds={"other"},note="n"},110))
    assert(store.observeBlacklist(listed.id,{region=3,name="Bad West",guid="bg",class="MAGE",source="Target",at=111}))
    local online=assert(store.add({fullName="ona west",region=3,identityState="resolved",membership="friend",note="n"},110))
    assert(store.markOnline(online.id,3,"Ona West","og",115))
    local tomb=assert(store.add({fullName="tomb stone",region=3,identityState="resolved",membership="friend",note="n"},110))
    assert(store.delete(tomb.id,3,"tomb stone",nil))
    local again=assert(store.add({fullName="TOMB STONE",region=3,identityState="resolved",membership="friend",note="n"},120))
    check(again.entered and again.entered.friend==2,"a re-add in another case keeps the entered history")
    local r,rs=H.fresh(root,nil,{484,800},{region=3,time=100,db=store.export()})
    rs:event("ADDON_LOADED","WhoWho")
    local f,b=r.manual.store.get(friend.id),r.manual.store.get(listed.id)
    local o=r.manual.store.get(online.id)
    check(o.lastKnown and o.lastKnown.onlineAt==115 and o.lastKnown.name=="ona west","online time survives reload on a case-variant record")
    check(f.lastKnown and f.lastKnown.class and f.lastKnown.class.value=="MAGE" and f.lastKnown.name=="lore west","Friend class survives reload")
    check(b.lastKnown and b.lastKnown.class and b.lastKnown.class.value=="MAGE" and b.fullName=="bad west","Blacklist class survives reload")
end

-- Editor: duplicate message across case.
local S=p.Shell
p.Toggle(); Book.refresh()
S.nav.friend:Click()
S.addButton:Click()
local form=S.editor.controls
form.formName:SetText("VEYRA ASHFALL"); form.formNote:SetText("x"); form.formName:ClearFocus(); form.formSave:Click()
check(form.formError:GetText()=="Already in Friends: veyra ashfall" and form.formSave.label:GetText()=="Open existing",
    "editor reports duplicate across case")
-- Open existing follows the same identity rule as the duplicate detection.
form.formSave:Click()
check(not form.form:IsShown() and S.selected and S.selected.id==typed.id and S.selected.fullName=="veyra ashfall",
    "Open existing opens the case-variant Friend")
local listed=assert(store.add({fullName="bad actor",region=3,identityState="resolved",membership="blacklist",
    reasonIds={"other"},note="n"},130))
Book.refresh()
S.SetSection("blacklist"); S.addButton:Click()
form.formName:SetText("BAD ACTOR"); form.formNote:SetText("x"); form.reasonOptions.other:Click(); form.formName:ClearFocus(); form.formSave:Click()
check(form.formError:GetText()=="Already in Blacklist: bad actor" and form.formSave.label:GetText()=="Open existing",
    "editor reports Blacklist duplicate across case")
form.formSave:Click()
check(not form.form:IsShown() and S.selected and S.selected.id==listed.id,"Open existing opens the case-variant Blacklist entry")
S.SetSection("friend"); S.SetSection("blacklist"); S.addButton:Click()
form.formName:SetText("BAD ACTOR"); form.formNote:SetText("x"); form.reasonOptions.other:Click(); form.formName:ClearFocus(); form.formSave:Click()
form.formName:SetText("Someone Else")
check(form.form:IsShown() and form.formError:GetText()=="" and form.formSave.label:GetText()~="Open existing",
    "typing a different name after the duplicate clears it")
-- The typed text is normalized like the saved name before Open existing compares it.
form.formCancel:Click()
S.SetSection("friend"); S.addButton:Click()
form.formName:SetText("  veyra   ASHFALL\194\160"); form.formNote:SetText("x"); form.formName:ClearFocus(); form.formSave:Click()
check(form.formSave.label:GetText()=="Open existing","spaced, NBSP and mixed-case duplicate is detected")
form.formSave:Click()
check(not form.form:IsShown() and S.selected and S.selected.id==typed.id,"Open existing opens the entry for a spaced, NBSP and mixed-case name")
-- A record whose region changed after detection is stale.
S.SetSection("blacklist"); S.SetSection("friend"); S.addButton:Click()
form.formName:SetText("VEYRA ASHFALL"); form.formNote:SetText("x"); form.formName:ClearFocus(); form.formSave:Click()
check(form.formSave.label:GetText()=="Open existing","duplicate detected before the region changes")
for i,record in ipairs(S.records) do
    if record.id==typed.id then
        local moved={}; for k,v in pairs(record) do moved[k]=v end
        moved.region=4; S.records[i]=moved; break
    end
end
S.selected=nil
form.formSave:Click()
check(form.form:IsShown() and form.formError:GetText()=="Entry changed; search again." and S.selected==nil,
    "a record in another region cannot be opened as the duplicate")
-- Editing one of two saved case-only twins (old saves) is never a duplicate of itself or its twin.
do
    form.formCancel:Click()
    local q2,qs=H.fresh(root,nil,{484,800},{region=3,time=100,db=data})
    qs:event("ADDON_LOADED","WhoWho")
    local T=q2.Shell
    q2.Toggle(); q2.manual.refresh(); T.nav.friend:Click()
    local f2=T.editor.controls
    local function select(name)
        for _,r in ipairs(T.records) do if r.fullName==name then T.selected=r; q2.manual.refresh(); T.selected=r; return r end end
    end
    for _,name in ipairs({"Mira Stone","mira stone"}) do
        local rec=select(name)
        check(rec,"twin "..name.." listed")
        T.editButton:Click()
        f2.formNote:SetText("edited "..name); f2.formSave:Click()
        check(not f2.form:IsShown() and f2.formSave.label:GetText()~="Open existing" and f2.formError:GetText()=="",
            "editing "..name.." does not hit Open existing")
        check(q2.manual.store.get(rec.id).note=="edited "..name and q2.manual.store.get(rec.id).fullName==name,"edit of "..name.." persisted, spelling kept")
    end
    local rec=select("Mira Stone")
    T.moveButton:Click()
    f2.reasonOptions.other:Click(); f2.formNote:SetText("moved"); f2.formSave:Click()
    check(not f2.form:IsShown() and q2.manual.store.get(rec.id).membership=="blacklist" and q2.manual.store.get(rec.id).fullName=="Mira Stone",
        "moving a case-only twin to Blacklist saves")
    -- A draft renamed to a saved name is still a duplicate; Open existing opens it.
    local draft=assert(q2.manual.store.add({fullName="Mirax",identityState="unresolved",membership="friend",note="n"},140))
    q2.manual.refresh(); T.SetSection("blacklist"); T.SetSection("friend")
    for _,r in ipairs(T.records) do if r.id==draft.id then T.selected=r end end
    T.editButton:Click()
    f2.formName:SetText("MIRA STONE"); f2.formNote:SetText("x"); f2.formName:ClearFocus(); f2.formSave:Click()
    check(f2.form:IsShown() and f2.formSave.label:GetText()=="Open existing","draft renamed onto a saved name reports the duplicate")
    f2.formSave:Click()
    check(not f2.form:IsShown() and T.selected and T.selected.id~=draft.id and q2.manual.sameName(T.selected.fullName,"Mira Stone"),
        "Open existing opens the saved entry for the draft rename")
    -- An unresolved draft keeping a name that a resolved entry holds is a duplicate too.
    local saved=assert(q2.manual.store.add({fullName="Dara Quill",region=3,identityState="resolved",membership="friend",note="n"},150))
    local twinDraft,why=q2.manual.store.add({fullName="Dara Quill",identityState="unresolved",membership="friend",note="n"},151)
    check(twinDraft,"unresolved twin of a resolved name can be stored: "..tostring(why))
    q2.manual.refresh(); T.SetSection("blacklist"); T.SetSection("friend")
    for _,r in ipairs(T.records) do if r.id==twinDraft.id then T.selected=r end end
    T.editButton:Click()
    f2.formNote:SetText("x"); f2.formSave:Click()
    check(f2.form:IsShown() and f2.formError:GetText()=="Already in Friends: Dara Quill" and f2.formSave.label:GetText()=="Open existing",
        "unchanged unresolved draft name matching a saved entry reports the duplicate")
    f2.formSave:Click()
    check(not f2.form:IsShown() and T.selected and T.selected.id==saved.id,"Open existing opens the saved entry for the unchanged draft name")
end
check(s.forbiddenCalls==0,"zero forbidden actions")
print(("RESULT name case %d checks passed"):format(count))
