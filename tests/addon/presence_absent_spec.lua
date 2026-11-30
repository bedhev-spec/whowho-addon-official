-- Simulated manual TOC only; no native capability is established.
-- A readable roster check that lists a Friend nowhere shows Unknown, never Offline; session only.
local root=arg[1] or "."; local H=dofile(root.."/tests/addon/harness.lua")
local function seed(count)
    local p,s=H.fresh(root,nil,nil,{region=3,time=100}); s:event("ADDON_LOADED","WhoWho")
    local ids={}
    for i=1,count do
        local name="Person"..i.." North"
        ids[i]=assert(p.manual.store.add({fullName=name,region=3,identityState="resolved",membership="friend",note=""},100)).id
    end
    return p.manual.store.export(),ids
end
local function setup(db,clock,prefs)
    local config={region=3,time=clock or 100,db=db}
    local p,s,e=H.fresh(root,prefs,nil,config)
    local t={group=0,guild=0,members=0,recent=0,order={},rows={},allies={},units={}}
    e.InCombatLockdown=function() return false end
    e.C_Secrets={ShouldUnitIdentityBeSecret=function() return false end}
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() t.group=t.group+1; if t.group==1 then t.order[#t.order+1]="group" end; return t.unitCount or 0 end
    e.UnitExists=function(unit) return t.units[unit]~=nil end
    e.UnitIsUnit=function() return false end
    e.GetUnitName=function(unit) return t.units[unit].name end
    e.UnitGUID=function(unit) return t.units[unit].guid end
    e.UnitClass=function() return "Mage","MAGE" end
    e.UnitLevel=function() return 42 end
    e.UnitIsConnected=function(unit) return t.units[unit].online end
    e.C_Club={GetGuildClubId=function() return 5 end,AreMembersReady=function() return true end,
        GetClubMembers=function() t.guild=t.guild+1; t.order[#t.order+1]="guild"; local ids={}; for i in ipairs(t.rows) do ids[i]=i end; return ids end,
        GetMemberInfo=function(_,id) t.members=t.members+1; return t.rows[id] end}
    e.Enum={ClubMemberPresence={Online=1,Away=2,Busy=3,Offline=4}}
    e.C_RecentAllies={IsSystemSupported=function() return true end,IsSystemEnabled=function() return true end,
        IsRecentAllyDataReady=function() return true end,
        GetRecentAllies=function() t.recent=t.recent+1; t.order[#t.order+1]="recent"; return t.allies end,
        GetRecentAllyByFullName=function(name) return t.byName and t.byName[name] end,
        TryRequestRecentAlliesData=function() error("request forbidden") end}
    e.C_CreatureInfo={GetClassInfo=function() return {classFile="MAGE"} end}
    s:event("ADDON_LOADED","WhoWho")
    return p,s,e,t,config
end
local function guild(name,guid,online) return {name=name,guid=guid,presence=online and 1 or 4} end
local function ally(name,guid,online) return {characterData={fullName=name,guid=guid},stateData={isOnline=online}} end
local function row(p,id)
    p.manual.refresh()
    for _,r in ipairs(p.manual.records) do if r.id==id then return r end end
end
local function status(p) return p.manual.batchRefresh.state() end
local function copy(value)
    if type(value)~="table" then return value end
    local result={}; for k,v in pairs(value) do result[k]=copy(v) end; return result
end
local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function caption(p,id) local r=row(p,id); local _,c,d=p.RosterModel.Presence(r); return c,d end
local function unknownFilter(p,id)
    p.manual.refresh()
    for _,r in ipairs(p.RosterModel.Filter(p.manual.records,{section="friend",statusFilter="Unknown"})) do if r.id==id then return true end end
    return false
end
local db,ids=seed(4)
local p,s,e,t,config=setup(db,100)
t.rows={guild("Person1 North","g1",true),guild("Other North","g9",true)}; t.allies={}
p.manual.batchRefresh.run()
assert(caption(p,ids[1])=="Seen online" and row(p,ids[1]).onlineAt==100,"online proof")
-- Batch: readable roster without the Friend, older proof -> Unknown, never Offline.
config.time=200; t.rows={guild("Other North","g9",true)}
p.manual.batchRefresh.run()
assert(caption(p,ids[1])=="Unknown","batch absence reads Unknown")
assert(unknownFilter(p,ids[1]) and #p.RosterModel.Filter(p.manual.records,{section="friend",statusFilter="Offline"})==0,"filters as Unknown")
assert(row(p,ids[1]).onlineAt==100,"the online time stays")
-- A proof not older than the absence wins again.
p.manual.noteOnline(ids[1],3,"Person1 North",nil,200); p.manual.refresh()
assert(caption(p,ids[1])=="Seen online","a tie keeps the proof")
config.time=300
p.manual.batchRefresh.run()
assert(caption(p,ids[1])=="Unknown","newer absence again")
p.manual.noteOnline(ids[1],3,"Person1 North",nil,350); p.manual.refresh()
assert(caption(p,ids[1])=="Seen online","a later proof shows Seen online")
-- A definite Offline row is newer than the absence.
config.time=400; t.rows={guild("Person1 North","g1",false)}
p.manual.batchRefresh.run()
assert(caption(p,ids[1])=="Offline","definite offline row")
-- No readable roster: nothing changes.
config.time=500
p.manual.noteOnline(ids[2],3,"Person2 North",nil,450)
e.C_Club.AreMembersReady=function() return false end
e.C_RecentAllies.IsRecentAllyDataReady=function() return false end
p.manual.batchRefresh.run()
assert(caption(p,ids[2])=="Seen online" and caption(p,ids[1])=="Offline","unreadable rosters change nothing")
-- Per-friend check: Guild and Recent Allies readable, Friend in neither.
e.C_Club.AreMembersReady=function() return true end
e.C_RecentAllies.IsRecentAllyDataReady=function() return true end
config.time=600; t.rows={guild("Other North","g9",true)}
p.manual.targetCheck.check(p.manual.store.get(ids[2]))
assert(caption(p,ids[2])=="Unknown","per-Friend check absence reads Unknown")
-- An older absence does not hide a newer proof.
p.manual.noteOnline(ids[2],3,"Person2 North",nil,650); p.manual.refresh()
assert(caption(p,ids[2])=="Seen online","a later proof wins over the check absence")
-- Found Recent Ally offline: Offline, no absence.
config.time=700; t.byName={["Person3 North"]=ally("Person3 North","g3",false)}
p.manual.noteOnline(ids[3],3,"Person3 North",nil,100)
p.manual.targetCheck.check(p.manual.store.get(ids[3]))
assert(caption(p,ids[3])=="Offline","a listed offline Friend reads Offline")
-- Reload: only the saved online time returns; the absence was session only.
config.time=800
local dbPrev=e.WhowhoAddressBookDB
s:event("PLAYER_LOGOUT")
local p2,_,_,t2=setup(e.WhowhoAddressBookDB,900)
t2.rows={}; t2.allies={}
p2.manual.refresh()
local r1=row(p2,ids[1])
local _,c1=p2.RosterModel.Presence(r1)
assert(c1=="Seen online" and r1.onlineAt==350 and not r1.presenceReport,"reload keeps the saved online time, no absence")
print("RESULT presence-absent simulated passed; no client capability established")
