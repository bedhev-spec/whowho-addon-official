-- Simulated manual TOC only; this does not establish native client capability.
-- Friend status: the newest evidence wins between a report and the last online proof.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local checks=0
local function check(value,message) checks=checks+1; assert(value,message) end
local sims={}

local function guid(i) return "Player-1-00000A0"..i end
local function seed(count)
    local p,s=H.fresh(root,nil,nil,{region=3,time=100}); s:event("ADDON_LOADED","WhoWho")
    local ids={}
    for i=1,count do
        ids[i]=assert(p.manual.store.add({fullName="Person"..i.." North",region=3,identityState="resolved",membership="friend",note=""},100)).id
        -- The last Friend carries the saved Guild hint a background refresh needs.
        if i==count then assert(p.manual.store.observe(ids[i],3,"Person"..i.." North",guid(i),"Guild",100,nil,nil,5)) end
    end
    return p.manual.store.export(),ids
end
local function setup(db)
    local config={region=3,time=100,db=db}
    local p,s,e=H.fresh(root,nil,nil,config)
    sims[#sims+1]=s
    local t={rows={},allies={},units={}}
    local frames={}
    e.InCombatLockdown=function() return false end
    e.C_Secrets={ShouldUnitIdentityBeSecret=function() return false end}
    e.issecrettable=function() return false end
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return 0 end
    e.UnitExists=function(unit) return t.units[unit]~=nil end
    e.UnitIsPlayer=function() return true end
    e.UnitIsUnit=function() return false end
    e.GetUnitName=function(unit) if unit=="player" then return "Current Character" end return t.units[unit].name end
    e.UnitGUID=function(unit) if unit=="player" then return "Player-1-00000001" end return t.units[unit].guid end
    e.UnitClass=function() return "Mage","MAGE" end
    e.UnitLevel=function() return 42 end
    e.RAID_CLASS_COLORS={MAGE={}}
    e.GetPlayerInfoByGUID=function() return nil,nil end
    e.C_ChatInfo={InChatMessagingLockdown=function() return false end}
    e.UnitIsConnected=function(unit) return t.units[unit].online end
    e.GetTime=function() return config.time end
    e.UnitFactionGroup=function() return "Alliance" end
    e.C_NamePlate={GetNamePlateForUnit=function(unit)
        if not t.units[unit] then return end
        frames[unit]=frames[unit] or {GetUnit=function() return unit end,IsForbidden=function() return false end,IsVisible=function() return true end}
        return frames[unit]
    end,GetNamePlates=function() return {} end}
    e.C_Timer={NewTimer=function(_,cb) return {run=cb,Cancel=function() end} end}
    e.C_Club={GetGuildClubId=function() return 5 end,AreMembersReady=function() return true end,
        GetClubMembers=function() local ids={}; for i in ipairs(t.rows) do ids[i]=i end; return ids end,
        GetMemberInfo=function(_,id) return t.rows[id] end}
    e.Enum={ClubMemberPresence={Online=1,Away=2,Busy=3,Offline=4}}
    e.C_RecentAllies={IsSystemSupported=function() return true end,IsSystemEnabled=function() return true end,
        IsRecentAllyDataReady=function() return true end,GetRecentAllies=function() return t.allies end,
        GetRecentAllyByFullName=function(name)
            for _,a in ipairs(t.allies) do if a.characterData.fullName==name then return a end end
        end,TryRequestRecentAlliesData=function() end}
    e.C_CreatureInfo={GetClassInfo=function() return {classFile="MAGE"} end}
    e.date=function(f,at) if f=="%d/%m/%Y %H:%M" then return "D"..tostring(at) end return "2026-11-18 12:30" end
    e.Menu={ModifyMenu=function(tag,callback) t[tag]=callback end}
    s:event("ADDON_LOADED","WhoWho")
    p.manual.playerMenu.install()
    p.Toggle()
    return p,s,e,t,config
end
local function member(i,online) return {name="Person"..i.." North",guid=guid(i),presence=online and 1 or 4} end
local function ally(i,online) return {characterData={fullName="Person"..i.." North",guid=guid(i)},stateData={isOnline=online}} end
local function row(p,id)
    p.manual.refresh()
    for _,r in ipairs(p.manual.records) do if r.id==id then return r end end
end
local function chat(s,i) s:event("CHAT_MSG_SAY",s.secret,"Person"..i.." North",nil,nil,nil,nil,nil,nil,nil,nil,nil,guid(i)) end
local function caption(p,r) local _,c=p.RosterModel.Presence(r); return c end

local db,ids=seed(9)
local p,s,e,t,config=setup(db)
local A=p.manual

-- Refresh rosters says Offline, then chat: the newer online proof wins.
t.rows={member(1,false)}
config.time=100
p.Shell.refreshNow:Click()
check(caption(p,row(p,ids[1]))=="Offline","a fresh Offline report shows Offline")
config.time=200
chat(s,1)
local r=row(p,ids[1])

check(caption(p,r)=="Seen online" and r.onlineAt==200,"chat after an Offline roster report shows Seen online")

-- Check status via Recent Allies says Offline, then chat.
t.allies={ally(2,false)}
config.time=1000
A.targetCheck.check(A.store.get(ids[2]))
check(caption(p,row(p,ids[2]))=="Offline","a Recent Allies Offline report shows Offline")
config.time=1100
chat(s,2)
check(caption(p,row(p,ids[2]))=="Seen online","chat after an Offline Recent Allies report shows Seen online")

-- An Offline report newer than the last online proof still shows Offline.
config.time=1200
chat(s,3)
check(caption(p,row(p,ids[3]))=="Seen online","proof alone shows Seen online")
t.allies={ally(3,false)}
config.time=1300
A.targetCheck.check(A.store.get(ids[3]))
check(caption(p,row(p,ids[3]))=="Offline","an Offline report newer than the proof shows Offline")
-- An online report newer than the proof still shows.
t.allies={ally(3,true)}
config.time=1400
A.targetCheck.check(A.store.get(ids[3]))
check(caption(p,row(p,ids[3]))=="Seen online","an online report shows Seen online")

-- Equal times: the proof wins, since it is direct evidence.
t.allies={ally(4,false)}
config.time=1500
A.targetCheck.check(A.store.get(ids[4]))
A.noteOnline(ids[4],3,"Person4 North",guid(4),1500)
check(caption(p,row(p,ids[4]))=="Seen online","equal report and proof times favor the proof")

-- Refresh Offline, connected target, then the sighting expires.
t.rows={member(5,false)}
config.time=300
A.batchRefresh.run()
check(caption(p,row(p,ids[5]))=="Offline","refresh Offline shows Offline")
t.units.target={name="Person5 North",guid=guid(5),online=true}
config.time=400
A.targetCheck.check(A.store.get(ids[5]))
t.units.target=nil
config.time=800
A.refresh(800)
r=row(p,ids[5])
check(not r.presence and caption(p,r)=="Seen online" and r.onlineAt==400,"expired sighting keeps Seen online over an older Offline report")

-- Player menu after an Offline report.
t.allies={ally(6,false)}
config.time=2000
A.targetCheck.check(A.store.get(ids[6]))
check(caption(p,row(p,ids[6]))=="Offline","Offline before the menu opens")
t.units.target={name="Person6 North",guid=guid(6),online=true}
config.time=2100
t.MENU_UNIT_PLAYER(nil,{CreateButton=function() return {CreateButton=function() end} end},{unit="target"})
t.units.target=nil
check(caption(p,row(p,ids[6]))=="Seen online","opening the Player menu after an Offline report shows Seen online")

-- Each report source stamps its time: an Offline report newer than the proof shows Offline.
local function state(r) local st=p.RosterModel.Presence(r); return st end
t.rows={member(7,false)}
config.time=3000
chat(s,7)
config.time=3100
A.targetCheck.check(A.store.get(ids[7]))
r=row(p,ids[7])
check(caption(p,r)=="Offline" and state(r)=="Listed","a Guild check newer than the proof shows Offline")
config.time=3200
chat(s,7)
check(caption(p,row(p,ids[7]))=="Seen online","chat after a Guild check shows Seen online")

t.rows={member(8,false)}
config.time=3300
chat(s,8)
config.time=3400
A.batchRefresh.run()

check(caption(p,row(p,ids[8]))=="Offline","a manual refresh newer than the proof shows Offline")

t.rows={member(9,false)}
config.time=3500
A.relogRefresh.attempt("Guild",function() return true end)
check(caption(p,row(p,ids[9]))=="Offline","a background Offline report shows Offline")
config.time=3550
chat(s,9)
check(caption(p,row(p,ids[9]))=="Seen online","a later proof replaces a background Offline report")
config.time=3600
A.relogRefresh.attempt("Guild",function() return true end)
check(caption(p,row(p,ids[9]))=="Offline","a background refresh newer than the proof shows Offline")

-- An online report keeps its source when tied with its own proof; a newer proof replaces it.
t.allies={ally(2,true)}
config.time=4000
A.targetCheck.check(A.store.get(ids[2]))
check(state(row(p,ids[2]))=="Listed","an online report keeps showing as a report")
config.time=4100
chat(s,2)
check(state(row(p,ids[2]))=="Seen","a newer online proof replaces an older online report")

-- Check status Offline, connected nameplate, then the plate expires.
do
    local db2,ids2=seed(1)
    local p2,s2,_,t2,c2=setup(db2)
    local A2=p2.manual
    t2.allies={ally(1,false)}
    c2.time=100
    A2.targetCheck.check(A2.store.get(ids2[1]))
    check(caption(p2,row(p2,ids2[1]))=="Offline","Check status Offline shows Offline")
    t2.units.nameplate1={name="Person1 North",guid=guid(1),online=true}
    c2.time=200
    s2:event("NAME_PLATE_UNIT_ADDED","nameplate1")
    t2.units.nameplate1=nil
    s2:event("NAME_PLATE_UNIT_REMOVED","nameplate1")
    c2.time=700
    A2.refresh(700)
    local r2=row(p2,ids2[1])
    check(not r2.presence and caption(p2,r2)=="Seen online" and r2.onlineAt==200,"expired plate keeps Seen online over an older Offline report")
end

-- A relog report newer than an attached Check status report replaces it; an older one does not.
do
    local db4,ids4=seed(1)
    local p4,s4,_,t4,c4=setup(db4)
    local A4=p4.manual
    t4.rows={member(1,false)}
    c4.time=100
    A4.targetCheck.check(A4.store.get(ids4[1]))
    check(caption(p4,row(p4,ids4[1]))=="Offline","Guild check Offline shows Offline")
    c4.time=200
    chat(s4,1)
    check(caption(p4,row(p4,ids4[1]))=="Seen online","chat after a Guild check shows Seen online")
    c4.time=300
    A4.relogRefresh.attempt("Guild",function() return true end)
    local r5=row(p4,ids4[1])
    check(caption(p4,r5)=="Offline" and r5.presenceReport and r5.presenceReport.at==300,"a newer relog Offline report replaces the older Guild check")
end
do
    local db5,ids5=seed(1)
    local p5,_,_,t5,c5=setup(db5)
    local A5=p5.manual
    t5.rows={member(1,true)}
    c5.time=100
    A5.targetCheck.check(A5.store.get(ids5[1]))
    t5.rows={member(1,false)}
    c5.time=300
    A5.relogRefresh.attempt("Guild",function() return true end)
    local r6=row(p5,ids5[1])
    check(caption(p5,r6)=="Offline" and r6.presenceReport.at==300,"a newer relog Offline report replaces an older online Guild check")
end
do
    local db6,ids6=seed(1)
    local p6,_,_,t6,c6=setup(db6)
    local A6=p6.manual
    t6.rows={member(1,true)}
    c6.time=100
    A6.relogRefresh.attempt("Guild",function() return true end)
    t6.rows={member(1,false)}
    c6.time=300
    A6.targetCheck.check(A6.store.get(ids6[1]))
    local r7=row(p6,ids6[1])
    check(caption(p6,r7)=="Offline" and r7.presenceReport.at==300,"an older relog Online report does not replace a newer Check Offline report")
end

-- Detail Last seen follows the status: a disconnected sighting shows the online time.
do
    local db3,ids3=seed(2)
    local p3,s3,_,t3,c3=setup(db3)
    local A3,S=p3.manual,p3.Shell
    c3.time=100
    chat(s3,1)
    c3.time=500
    t3.units.target={name="Person1 North",guid=guid(1),online=false}
    A3.targetCheck.check(A3.store.get(ids3[1]))
    local r3=row(p3,ids3[1])
    check(r3.seenConnected==false and caption(p3,r3)=="Seen online","disconnected sighting after proof keeps Seen online")
    S.Refresh(); S.Select(r3)
    check(S.detail.observation:GetText()=="D100","Last seen shows the online time, not the disconnected sighting")
    -- Without any online proof the sighting time is all there is.
    t3.units.target={name="Person2 North",guid=guid(2),online=false}
    A3.targetCheck.check(A3.store.get(ids3[2]))
    local r4=row(p3,ids3[2]); S.Refresh(); S.Select(r4)
    check(r4.onlineAt==nil and S.detail.observation:GetText()~="D100" and S.detail.observation:GetText()~=p3.L("No observation"),"no online time keeps the sighting time")
    -- A connected sighting keeps showing its own time.
    t3.units.target={name="Person2 North",guid=guid(2),online=true}
    c3.time=600
    A3.targetCheck.check(A3.store.get(ids3[2]))
    r4=row(p3,ids3[2]); S.Refresh(); S.Select(r4)
    check(r4.seenConnected==true and r4.onlineAt==600 and S.detail.observation:GetText()=="D600","a connected sighting shows its own time")
    -- The disconnected sighting of Person1 expires: Last seen still shows the online time.
    c3.time=900
    A3.refresh(900)
    r3=row(p3,ids3[1]); S.Refresh(); S.Select(r3)
    check(r3.seenConnected==nil and caption(p3,r3)=="Seen online" and S.detail.observation:GetText()=="D100","Last seen keeps the online time after the sighting expires")
end
-- Relog Online, then a disconnected sighting that expires: Last seen keeps the online time (Listed path).
do
    local db7,ids7=seed(1)
    local p7,_,_,t7,c7=setup(db7)
    local A7,S=p7.manual,p7.Shell
    t7.rows={member(1,true)}
    c7.time=100
    A7.relogRefresh.attempt("Guild",function() return true end)
    c7.time=500
    t7.units.target={name="Person1 North",guid=guid(1),online=false}
    A7.targetCheck.check(A7.store.get(ids7[1]))
    c7.time=900
    A7.refresh(900)
    local r8=row(p7,ids7[1]); S.Refresh(); S.Select(r8)
    check(r8.onlineAt==100 and r8.presenceReport and caption(p7,r8)=="Seen online" and S.detail.observation:GetText()=="D100","Last seen keeps the online time under a Listed report")
end

local forbidden=0
for _,sim in ipairs(sims) do forbidden=forbidden+sim.forbiddenCalls end
check(forbidden==0,"no forbidden native call")
print("RESULT friend-status-newest "..checks.." passed 0 failed; simulated, no client capability established")
