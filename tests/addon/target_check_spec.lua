-- Simulated manual TOC only; this does not establish native client capability.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local config={region=3,time=100}; local p,s,e=H.fresh(root,{automaticTarget=false},nil,config)
e.issecrettable=function() return false end
local target,reads=nil,0
e.InCombatLockdown=function() return false end
e.UnitExists=function() reads=reads+1; return target~=nil end
e.UnitIsPlayer=function() return true end
e.C_Secrets={ShouldUnitIdentityBeSecret=function() return false end}
e.GetUnitName=function() return target.name end
e.UnitGUID=function() return target.guid end
e.UnitClass=function() return "Mage",target.class end
e.UnitLevel=function() return target.level end
e.UnitIsConnected=function() return true end
e.date=function() return "2026-11-18 12:30" end
s:event("ADDON_LOADED","WhoWho"); p.Toggle(); local S,A=p.Shell,p.manual
s:event("PLAYER_TARGET_CHANGED"); assert(reads==0)
local function add(name)
    S.addButton:Click(); local f=S.editor.controls; f.formName:SetText(name); f.formSave:Click()
end
target={name="Ari North",guid="A",class="MAGE",level=42}
add("Ari North"); local one=S.selected; assert(reads>0 and one.fullName=="Ari North" and one.class=="MAGE" and one.level==42)
assert(S.detail.current:GetText()=="Seen online" and (S.detail.observation:GetText()==((S.selected.onlineAt or S.selected.observed) and p.FormatDate(S.selected.onlineAt or S.selected.observed) or p.L("Never"))))
local db=e.WhowhoAddressBookDB; assert(db.regions[3][one.id].guid==nil and db.regions[3][one.id].class==nil)
local initialReads=reads; target={name="Ari North",guid="A",class="MAGE",level=43}; add("Ari South")
local two=S.selected; assert(reads>initialReads and two.fullName=="Ari South" and not two.presence)
assert(A.targetCheck.observations[one.id].level==42)
initialReads=reads; target=nil; add("Empty North"); assert(reads>initialReads and not S.selected.presence)
local before=reads; S.addButton:Click(); local form=S.editor.controls
form.formName:SetText("Ari North"); form.formSave:Click(); assert(reads==before); form.formCancel:Click()
S.addButton:Click(); form.formName:SetText("Incomplete"); form.formSave:Click(); assert(reads==before); form.formCancel:Click()
S.Select(one); S.editButton:Click(); form.formNote:SetText("changed"); form.formSave:Click(); assert(reads==before)
S.nav.blacklist:Click(); S.addButton:Click(); assert(reads==before+1 and form.formName:GetText()=="")
local friendObservation=A.targetCheck.observations[one.id]
local checkedUnits, unitExists={}, e.UnitExists
e.UnitExists=function(token) checkedUnits[#checkedUnits+1]=token; return unitExists(token) end
before=reads; form.formName:SetText("Bad North"); form.reasonOptions.other:Click(); form.formSave:Click()
e.UnitExists=unitExists
assert(reads==before+2 and checkedUnits[1]=="target" and checkedUnits[2]=="mouseover")
assert(S.selected.fullName=="Bad North" and not S.selected.blacklistSavedClass and not S.selected.blacklistWhoClass)
assert(A.targetCheck.observations[one.id]==friendObservation)
S.nav.friend:Click(); S.Select(A.records[1]); local record
for _,item in ipairs(A.records) do if item.id==one.id then record=item end end
assert(record.presence=="Seen" and record.class=="MAGE" and record.level==42)
S.Select(record); target={name="Ari North",guid="A",class="MAGE",level=44}
local dbBefore=e.WhowhoAddressBookDB; S.checkStatus:Click(); assert(reads>before and S.selected.level==44 and e.WhowhoAddressBookDB~=dbBefore)
target.level=nil; target.class=nil; S.checkStatus:Click(); assert(S.selected.level==44 and S.selected.class=="MAGE")
-- A fresh sighting would answer "Seen nearby" instead of the check message.
config.time=1000
target={name="Ari South",guid="B"}; S.checkStatus:Click(); assert(S.selected.level==44 and S.footer:GetText()==p.L("Could not confirm this Friend in your group, guild or Recent Allies. Target this friend, then check again."))
target={name="Ari North",guid="X"}; S.checkStatus:Click(); assert(S.selected.level==44)
e.C_Secrets.ShouldUnitIdentityBeSecret=function() return s.secret end
local protectedReads=0
e.GetUnitName=function() protectedReads=protectedReads+1; error("protected identity read") end
S.checkStatus:Click(); assert(S.selected.level==44 and protectedReads==0)
e.C_Secrets.ShouldUnitIdentityBeSecret=function() return false end
e.GetUnitName=function() return target.name end
target={name="Ari North",guid="A",class="MAGE",level=45}
e.UnitLevel=function() target.guid="X"; return 45 end
S.checkStatus:Click(); assert(S.selected.level==44)
e.UnitLevel=function() return target.level end
e.InCombatLockdown=function() return true end; before=reads; S.checkStatus:Click()
assert(reads==before and S.selected.level==44 and S.detail.attempt:GetText()=="Not checked")
e.InCombatLockdown=function() return s.secret end; S.checkStatus:Click()
assert(reads==before and S.detail.attempt:GetText()=="Not checked")
e.InCombatLockdown=function() return false end
local stored=assert(A.store.add({fullName="Known North",region=3,identityState="resolved",membership="friend",guid="known",note=""},100))
A.refresh(); for _,item in ipairs(A.records) do if item.id==stored.id then S.Select(item) end end
target={name="Known North",guid="other",class="MAGE",level=30}; S.checkStatus:Click(); assert(not S.selected.presence)
target={name="Known North",guid="A",class="MAGE",level=30}; S.checkStatus:Click(); assert(not S.selected.presence)
target={name="Race North",guid="race-a",class="MAGE",level=20}
e.GetUnitName=function()
    local name=target.name
    target={name="Other North",guid="race-b",class="PRIEST",level=60}
    return name
end
add("Race North"); assert(S.selected.fullName=="Race North" and not S.selected.presence and not S.selected.class and not S.selected.level)
assert(e.WhowhoAddressBookDB.regions[3][S.selected.id].fullName=="Race North")
e.GetUnitName=function() return target.name end
target={name="Ari North",guid="A",class="MAGE",level=60}
for _,item in ipairs(A.records) do if item.id==one.id then S.Select(item) end end
local oldDB=e.WhowhoAddressBookDB; local oldObservation=A.targetCheck.observations[one.id]; local guidReads=0
e.UnitGUID=function() guidReads=guidReads+1; if guidReads==3 then return "changed" end; return target.guid end
S.checkStatus:Click()
assert(e.WhowhoAddressBookDB==oldDB and A.targetCheck.observations[one.id]==oldObservation)
local npcIdentityReads=0
e.UnitIsPlayer=function() return false end
e.UnitGUID=function() npcIdentityReads=npcIdentityReads+1; return "npc-guid" end
e.GetUnitName=function() npcIdentityReads=npcIdentityReads+1; return "Training Dummy" end
S.checkStatus:Click()
assert(S.detail.attempt:GetText()=="Not checked" and S.selected.level==44)
assert(npcIdentityReads==0 and e.WhowhoAddressBookDB==oldDB and A.targetCheck.observations[one.id]==oldObservation)

-- The shared guard rejects unsafe namespaces before looking up the predicate.
local unit=A.unitReader
local tableReads, predicateReads=0,0
local function predicate() predicateReads=predicateReads+1; error("unreadable predicate called") end
local secrets=setmetatable({}, {__index=function()
    tableReads=tableReads+1
    return predicate
end})
local valueChecker, tableChecker=e.issecretvalue,e.issecrettable
e.C_Secrets=secrets
e.issecretvalue=nil
assert(not unit.identitySafe("target"))
e.issecretvalue=function() error("value checker unavailable") end
assert(not unit.identitySafe("target"))
e.issecretvalue=valueChecker
e.issecrettable=nil
assert(not unit.identitySafe("target"))
e.issecrettable=function() error("table checker unavailable") end
assert(not unit.identitySafe("target"))
e.issecrettable=function(value) return value==secrets end
assert(not unit.identitySafe("target") and tableReads==0 and predicateReads==0)
e.issecrettable=tableChecker
e.issecretvalue=function(value) return value==predicate or valueChecker(value) end
assert(not unit.identitySafe("target") and tableReads==1 and predicateReads==0)
e.issecretvalue=valueChecker
e.C_Secrets={ShouldUnitIdentityBeSecret=function(token) assert(token=="target"); return nil end}
assert(not unit.identitySafe("target"))
e.C_Secrets.ShouldUnitIdentityBeSecret=function(token) assert(token=="target"); return false end
assert(unit.identitySafe("target")==true)

target={class=nil,level=42}
local class, level=unit.metadata("target")
assert(class==nil and level==42)
target.class="MAGE"
class, level=unit.metadata("target")
assert(class=="MAGE" and level==42 and s.forbiddenCalls==0)
-- A Friend typed in lowercase is checked against the capitalized world name; its saved spelling stays.
do
    e.GetUnitName=function() return target.name end; e.UnitGUID=function() return target.guid end
    e.UnitLevel=function() return target.level end; e.UnitIsPlayer=function() return true end
    e.C_Secrets={ShouldUnitIdentityBeSecret=function() return false end}
    local lower=assert(A.store.add({fullName="case north",region=3,identityState="resolved",membership="friend",guid="cg",note=""},100))
    A.refresh(); for _,item in ipairs(A.records) do if item.id==lower.id then S.Select(item) end end
    target={name="Case North",guid="cg",class="MAGE",level=33}; S.checkStatus:Click()
    assert(S.selected.level==33 and S.selected.fullName=="case north","target check matches across case and keeps the saved spelling")
    assert(S.selected.onlineAt,"the online time recorded under the world name shows on the lowercase record")
    -- The class colour is trusted for the lowercase record, in the list and in the editor.
    target={name="Case North",guid="cg",class="PRIEST",level=34}; S.checkStatus:Click()
    assert(p.NameColor(S.selected)==p.colors.priest[1],"a case-variant evidence name is trusted for the class colour")
    S.editButton:Click()
    local nc=p.colors.priest
    for i=1,3 do assert(S.editor.controls.formName.textColor[i]==nc[i],"the editor paints the class colour across case") end
    S.editor.controls.form:Hide()
    -- Adding a lowercase Blacklist entry while targeting the capitalized name captures the class like an exact-case add.
    S.nav.blacklist:Click(); S.addButton:Click(); local bf=S.editor.controls
    target={name="Bad West",guid="bw",class="MAGE",level=20}
    bf.formName:SetText("bad west"); bf.reasonOptions.other:Click(); bf.formSave:Click()
    local saved=assert(e.WhowhoAddressBookDB.regions[3][S.selected.id])
    assert(saved.fullName=="Bad West" and saved.lastKnown and saved.lastKnown.class and saved.lastKnown.class.value=="MAGE",
        "a lowercase Blacklist add is saved capitalized and reads the target")
end
-- A Friend saved under an older name and seen under a new one with the same GUID is still that Friend; the saved name stays.
do
    local function item(record) for _,i in ipairs(A.records) do if i.id==record.id then return i end end end
    local function names() local n={} for _,r in pairs(A.store.export().regions[3]) do n[#n+1]=r.fullName end table.sort(n); return table.concat(n,",") end
    config.time=2000
    local renamed=assert(A.store.add({fullName="Rena Oldname",region=3,identityState="resolved",membership="friend",guid="rg",note=""},100))
    local other=assert(A.store.add({fullName="Hal Other",region=3,identityState="resolved",membership="friend",guid="hg",note=""},100))
    S.nav.friend:Click(); A.refresh(); S.Select(item(renamed)); local saved=names()
    -- Action: the manual check observes the target and notes the Friend online under the saved name.
    target={name="Rena Newname",guid="rg",class="PRIEST",level=50}; S.checkStatus:Click()
    local seenNow=item(renamed); local obs=A.targetCheck.observations[renamed.id]
    assert(A.targetCheck.attempts[renamed.id].message=="Target observed." and A.targetCheck.attempts[renamed.id].observed)
    assert(obs and obs.name=="Rena Newname" and obs.saved=="Rena Oldname")
    assert(seenNow.presence=="Seen" and seenNow.level==50 and seenNow.class=="PRIEST" and seenNow.evidenceName=="Rena Oldname")
    assert(seenNow.onlineAt==2000 and seenNow.fullName=="Rena Oldname","the Friend is online under its saved name")
    assert(p.NameColor(seenNow)==p.colors.priest[1],"a renamed sighting's class colour is trusted")
    assert(names()==saved and not A.store.find(3,"Rena Newname"),"the saved name is never rewritten")
    assert(A.store.get(renamed.id).lastKnown.guid=="rg" and A.store.get(renamed.id).lastKnown.level.value==50)
    -- Guard: another GUID under the new name is not the Friend, and nothing is observed or written.
    A.targetCheck.forget(renamed.id); config.time=3000; local db=e.WhowhoAddressBookDB
    target={name="Rena Newname",guid="other-guid",class="MAGE",level=10}
    assert(A.targetCheck.check(A.store.get(renamed.id))~="Target observed." and not A.targetCheck.observations[renamed.id])
    assert(e.WhowhoAddressBookDB==db)
    -- Guard: the saved name under another GUID stays a conflict.
    target={name="Rena Oldname",guid="other-guid",class="MAGE",level=10}
    assert(A.targetCheck.check(A.store.get(renamed.id))=="Target identity conflicts with the saved Friend.")
    assert(not A.targetCheck.observations[renamed.id] and e.WhowhoAddressBookDB==db)
    -- Guard: another saved Friend is not matched by this Friend's GUID under a new name.
    target={name="Rena Newname",guid="rg",class="MAGE",level=10}
    assert(A.targetCheck.check(A.store.get(other.id))~="Target observed." and not A.targetCheck.observations[other.id])
    assert(e.WhowhoAddressBookDB==db and names()==saved)
    -- Guard: a new name another saved Friend holds is no rename of this one; neither Friend is observed.
    target={name="Hal Other",guid="rg",class="MAGE",level=10}
    assert(A.targetCheck.check(A.store.get(renamed.id))=="Target identity conflicts with a saved Friend.")
    assert(A.targetCheck.check(A.store.get(other.id))=="Target identity conflicts with the saved Friend.")
    assert(not A.targetCheck.observations[renamed.id] and not A.targetCheck.observations[other.id] and e.WhowhoAddressBookDB==db)
    -- A sighting under a new name stops counting once the record is renamed away from its saved name.
    target={name="Rena Newname",guid="rg",class="PRIEST",level=50}
    assert(A.targetCheck.check(A.store.get(renamed.id))=="Target observed.")
    local row=A.store.get(renamed.id); row.fullName="Rena Edited"
    assert(not A.targetCheck.apply(row,3000) and row.presence==nil,"a record renamed since no longer shows the sighting")
    -- A nameplate sighting follows the same rule.
    A.targetCheck.forget(renamed.id); config.time=4000
    local plate=assert(A.store.add({fullName="Plate Oldname",region=3,identityState="resolved",membership="friend",guid="Player-1-0000000F",note=""},100))
    A.refresh(); local plateSaved=names()
    local units={nameplate1={name="Plate Newname",guid="Player-1-0000000F"}}
    local frame={GetUnit=function() return "nameplate1" end,IsForbidden=function() return false end,IsVisible=function() return true end}
    e.C_NamePlate={GetNamePlateForUnit=function() return frame end,GetNamePlates=function() return {frame} end}
    e.UnitExists=function(u) return units[u]~=nil end
    e.GetUnitName=function(u) return units[u].name end; e.UnitGUID=function(u) return units[u].guid end
    e.UnitClass=function() return "Mage","MAGE" end; e.UnitLevel=function() return 51 end
    assert(A.targetCheck.observeNameplate("nameplate1",frame,function() return true end)==true,"a renamed Friend's nameplate is observed")
    A.refresh(); local plated=item(plate)
    assert(plated.presence=="Seen" and plated.level==51 and plated.onlineAt==4000 and plated.fullName=="Plate Oldname")
    assert(names()==plateSaved and not A.store.find(3,"Plate Newname"))
    A.targetCheck.forget(plate.id); units.nameplate1.guid="Player-1-000000AA"
    assert(A.targetCheck.observeNameplate("nameplate1",frame,function() return true end)==false,"another GUID under the new name is no Friend")
    A.refresh(); assert(item(plate).presence==nil and item(plate).level==nil)
end
print("RESULT target-check simulated passed; no client capability established")
