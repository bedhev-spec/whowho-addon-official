-- Simulated manual TOC only; no native capability is established.
-- A readable roster check that lists a Friend nowhere shows Unknown, never Offline; session only.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/presence_absent_support.lua")(root)
local seed,setup,guild,ally,row,caption,unknownFilter=T.seed,T.setup,T.guild,T.ally,T.row,T.caption,T.unknownFilter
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
