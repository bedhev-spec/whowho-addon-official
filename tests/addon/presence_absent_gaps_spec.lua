-- Simulated manual TOC only; no native capability is established.
-- Absence rules: unreadable data is never absence, newest wins, and each guard keeps Seen online.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/presence_absent_support.lua")(root)
local seed,setup,guild,ally,caption=T.seed,T.setup,T.guild,T.ally,T.caption
local checks=0
local function check(value,message) checks=checks+1; assert(value,message) end

-- One Friend per slot, each proven online at 100; the clock sits at 200 and the rosters list only other people.
local function world(count)
    local db,ids=seed(count)
    local p,s,e,t,config=setup(db,100)
    t.rows={guild("Other North","g9",true)}; t.allies={ally("Other2 North","g8",true)}
    for i,id in ipairs(ids) do p.manual.noteOnline(id,3,"Person"..i.." North",nil,100) end
    config.time=200
    return p,s,e,t,config,ids
end
local function batch(p) p.manual.batchRefresh.run() end
local function check1(p,id) p.manual.targetCheck.check(p.manual.store.get(id)) end

-- Control: the same world with a readable empty group shows Unknown after batch and check.
do
    local p,_,_,_,_,ids=world(2)
    batch(p)
    check(caption(p,ids[1])=="Unknown","batch control")
    check1(p,ids[2])
    check(caption(p,ids[2])=="Unknown","check control")
end

-- An unreadable group roster is unclear, not "no group".
do
    local p,_,e,_,_,ids=world(1)
    e.IsInRaid=function() return nil end
    batch(p)
    check(caption(p,ids[1])=="Seen online","batch: unreadable group keeps Seen online")
    local q,_,qe,_,_,qids=world(1)
    qe.IsInRaid=function() return nil end
    check1(q,qids[1])
    check(caption(q,qids[1])=="Seen online","check: unreadable group keeps Seen online")
end
-- Group members that cannot be read, named or identified block absence; a changed group does too.
local function groupCase(prepare,message)
    local p,_,e,t,_,ids=world(1)
    t.unitCount=1; t.units.party1={name="Who North",guid="gw",online=true}
    prepare(e,t)
    batch(p)
    check(caption(p,ids[1])=="Seen online",message)
end
groupCase(function(e) e.C_Secrets={ShouldUnitIdentityBeSecret=function() return true end} end,"hidden group identity")
groupCase(function(_,t) t.units.party1.name="Solo" end,"group member with a one-part name")
groupCase(function(_,t) t.units.party1.guid=nil end,"group member without a guid")
groupCase(function(e) e.UnitExists=function() return nil end end,"unreadable group member existence")
groupCase(function(e) e.UnitIsUnit=function() return nil end end,"unreadable group member self flag")
do
    local p,_,e,_,_,ids=world(1)
    local calls=0
    e.GetNumSubgroupMembers=function() calls=calls+1; if calls==1 then return 0 end return 1 end
    batch(p)
    check(calls>=2 and caption(p,ids[1])=="Seen online","a group that changed during the read blocks absence")
end
-- A Friend named twice in the group is listed even though no report could be chosen.
do
    local p,_,_,t,_,ids=world(1)
    t.unitCount=2
    t.units.party1={name="Person1 North",guid="ga",online=true}; t.units.party2={name="Person1 North",guid="gb",online=true}
    batch(p)
    check(caption(p,ids[1])=="Seen online","a grouped Friend is not absent")
end
-- A Friend listed twice is listed: an older absence is cleared.
do
    local p,_,_,t,config,ids=world(1)
    batch(p)
    check(caption(p,ids[1])=="Unknown","absence first")
    config.time=300
    t.rows={guild("Person1 North","g1",true),guild("Person1 North","g1b",true)}
    batch(p)
    check(caption(p,ids[1])=="Seen online" and not p.manual.relogRefresh.absent[ids[1]],"a listed Friend clears the absence")
end
-- A later match clears the absence, even if its report can no longer attach.
do
    local p,_,e,t,config,ids=world(1)
    batch(p)
    check(caption(p,ids[1])=="Unknown","absence first")
    config.time=300
    t.rows={guild("Person1 North","g1",false)}
    batch(p)
    check(caption(p,ids[1])=="Offline","a definite row wins")
    e.C_Club.GetGuildClubId=function() return 6 end
    check(caption(p,ids[1])=="Seen online" and not p.manual.relogRefresh.absent[ids[1]],"the cleared absence does not return")
end
-- A roster that changed during its read gives no absence.
do
    local p,_,e,_,_,ids=world(1)
    local nested,members=false,e.C_Club.GetClubMembers
    e.C_Club.GetClubMembers=function(...)
        local rows=members(...)
        if not nested then nested=true; p.manual.relogRefresh.attempt("Guild",function() return true end) end
        return rows
    end
    batch(p)
    check(nested and caption(p,ids[1])=="Seen online","a roster read twice gives no absence")
end
-- Batch repaints when only absences were found.
do
    local p,_,_,_,_,ids=world(1)
    check(caption(p,ids[1])=="Seen online","before")
    batch(p)
    local record
    for _,r in ipairs(p.manual.records) do if r.id==ids[1] then record=r end end
    local _,c=p.RosterModel.Presence(record)
    check(c=="Unknown","the batch itself rebuilt the rows")
end
-- Unreadable rosters mark nothing.
do
    local p,_,e,_,_,ids=world(1)
    e.C_Club.AreMembersReady=function() return false end
    e.C_RecentAllies.IsRecentAllyDataReady=function() return false end
    batch(p)
    check(caption(p,ids[1])=="Seen online","nothing readable, nothing changes")
end

-- Recent Allies alone decides when the guild is not ready; only a clean empty answer is absence.
local function recentCase(lookup,expected,message)
    local p,_,e,_,_,ids=world(1)
    e.C_Club.AreMembersReady=function() return false end
    e.C_RecentAllies.GetRecentAllyByFullName=lookup
    check1(p,ids[1])
    check(caption(p,ids[1])==expected,message)
end
recentCase(function() return nil end,"Unknown","Recent Allies lists nobody: Unknown")
recentCase(nil,"Seen online","a missing lookup function is not absence")
recentCase(function() error("boom") end,"Seen online","a failing lookup is not absence")
do
    local p,s,e,_,_,ids=world(1)
    e.C_Club.AreMembersReady=function() return false end
    e.C_RecentAllies.GetRecentAllyByFullName=function() return s.secret end
    check1(p,ids[1])
    check(caption(p,ids[1])=="Seen online","a hidden answer is not absence")
end
-- A Friend found with partial data is found.
do
    local p,_,_,t,_,ids=world(1)
    t.rows={{name="Person1 North",guid="g1",classID=1,level=30},guild("Other North","g9",true)}
    check1(p,ids[1])
    check(caption(p,ids[1])=="Seen online" and not p.manual.relogRefresh.absent[ids[1]],"a partial match is not absence")
end
-- A Friend the Guild used to list and no longer does is absent from the guild.
do
    local p,_,e,t,config,ids=world(1)
    t.rows={guild("Person1 North","g1",true),guild("Other North","g9",true)}
    config.time=100
    check1(p,ids[1])
    check(caption(p,ids[1])=="Seen online","found in the guild")
    config.time=200
    t.rows={guild("Other North","g9",true)}
    e.C_RecentAllies.IsRecentAllyDataReady=function() return false end
    check1(p,ids[1])
    check(caption(p,ids[1])=="Unknown","a verified guild absence is Unknown")
end

-- refresh.apply guards, with the absence injected.
do
    local p,_,_,_,_,ids=world(1)
    local R=p.manual.relogRefresh
    local raw=p.manual.store.get(ids[1])
    local function mark(extra)
        R.absent[ids[1]]={region=3,name="Person1 North",guid="gx",at=150}
        local item={id=ids[1],region=3,fullName="Person1 North",membership="friend"}
        for k,v in pairs(extra or {}) do item[k]=v end
        R.apply(item,raw,{})
        return item
    end
    check(mark().presenceReport and mark().presenceReport.absent,"plain item shows the absence")
    check(not mark({fullName="Other North"}).presenceReport,"another name")
    check(not mark({guid="gy"}).presenceReport,"another guid")
    check(mark({guid="gx"}).presenceReport,"same guid")
    check(not mark({region=1}).presenceReport,"another region")
    check(not mark({presence="Seen"}).presenceReport,"a live sighting wins")
    check(not mark({localChecksOnly=true}).presenceReport,"cross-faction Friends are never marked")
    check(not mark({presenceReport={kind="listed",online=true,at=150}}).presenceReport.absent,"an equal-time report wins")
    check(mark({presenceReport={kind="listed",online=true,at=100}}).presenceReport.absent,"an older report yields")
    check(not mark({membership="blacklist"}).presenceReport,"only Friends")
    R.forget(ids[1])
    check(R.absent[ids[1]]==nil,"forget clears the absence")
    -- noteAbsent keeps its identity guards.
    R.noteAbsent({id=ids[1],fullName="Wrong North"})
    check(R.absent[ids[1]]==nil,"wrong name")
    local far=assert(p.manual.store.add({fullName="Far North",region=1,identityState="resolved",membership="friend",note=""},100)).id
    R.noteAbsent({id=far,fullName="Far North"})
    check(R.absent[far]==nil,"other region")
    R.noteAbsent({id=ids[1],fullName="Person1 North"})
    check(R.absent[ids[1]] and R.absent[ids[1]].at==200,"matching Friend")
end
print("RESULT presence-absent-gaps "..checks.." passed; simulated, no client capability established")
