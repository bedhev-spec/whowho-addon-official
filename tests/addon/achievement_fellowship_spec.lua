-- The Fellowship: a party or raid of exactly 5 whose other members are all Friends.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local ID="friend.fellowship"
local NAMES={"Ari North","Bea North","Cia North","Dax North","Eli North"}

local function boot()
    local p,s,e=H.fresh(root,nil,nil,{region=3,time=1000})
    local w={raid=false,members=0,units={},combat=false,secret={}}
    local timers,clock={},0
    e.issecrettable=function() return false end
    e.InCombatLockdown=function() return w.combat end
    e.IsInRaid=function() return w.raid end
    e.GetNumSubgroupMembers=function() return w.members end
    e.GetNumGroupMembers=function() return w.members end
    e.C_Secrets={ShouldUnitIdentityBeSecret=function(unit) return w.secret[unit]==true end}
    e.UnitExists=function(unit) return w.units[unit]~=nil end
    e.UnitIsPlayer=function() return true end
    e.UnitIsUnit=function(unit,other) return other=="player" and w.units[unit]~=nil and w.units[unit].self==true end
    e.GetUnitName=function(unit) return w.units[unit].name end
    e.UnitGUID=function(unit) return w.units[unit].guid end
    e.C_Timer={NewTimer=function(delay,fn)
        local t={fn=fn,due=clock+delay}
        timers[#timers+1]=t
        return t
    end}
    s:event("ADDON_LOADED","WhoWho")
    local got={}
    p.Achievements.listen(function(id) got[#got+1]=id end)
    local function fire() s:event("GROUP_ROSTER_UPDATE") end
    local function pending()
        local n=0
        for _,t in ipairs(timers) do if not t.done then n=n+1 end end
        return n
    end
    -- Runs the timers armed so far, oldest first; one armed by them waits for the next call.
    local function run()
        for i=1,#timers do
            local t=timers[i]
            if not t.done then t.done=true; t.fn() end
        end
    end
    return p,p.manual,e,w,got,fire,pending,run,s,timers
end
local function earned(p) return p.Achievements.state(ID)=="earned" end
local function friend(A,name)
    assert(A.save(nil,"friend",name,"note",nil))
end
local function party(w,names)
    w.raid,w.members,w.units=false,#names,{}
    for i,n in ipairs(names) do w.units["party"..i]={name=n,guid="Player-1-0000000"..i} end
end
local function raid(w,names)
    w.raid,w.members,w.units=true,#names+1,{}
    w.units.raid1={name="Current Character",guid="Player-1-00000001",self=true}
    for i,n in ipairs(names) do w.units["raid"..(i+1)]={name=n,guid="Player-1-0000000"..(i+1)} end
end
local function four() return {NAMES[1],NAMES[2],NAMES[3],NAMES[4]} end

-- Party of 4 Friends: earned, unannounced, nothing stored but the unlock.
do
    local p,A,e,w,got,fire=boot()
    for i=1,4 do friend(A,NAMES[i]) end
    party(w,four()); fire()
    check(earned(p),"four friends in a party earn it")
    check(e.WhowhoAchievementDB.regions[3].earned[ID].announced==false,"stored unannounced")
    local keysBefore=e.WhowhoAchievementDB.regions[3].keys
    check(keysBefore[ID]==nil,"no group is stored")
    local before=#got
    fire()
    check(#got==before,"a later event earns nothing twice")
end
-- Wrong size, a non-Friend, a Blacklist entry, a draft.
do
    local p,A,_,w,_,fire=boot()
    for i=1,4 do friend(A,NAMES[i]) end
    party(w,{NAMES[1],NAMES[2],NAMES[3]}); fire()
    check(not earned(p),"3 members is a 4-player group")
    party(w,{NAMES[1],NAMES[2],NAMES[3],"Zed North"}); fire()
    check(not earned(p),"a stranger breaks it")
    assert(A.save(nil,"blacklist","Fay North","n",nil,{"griefing"}))
    party(w,{NAMES[1],NAMES[2],NAMES[3],"Fay North"}); fire()
    check(not earned(p),"a Blacklist entry breaks it")
    assert(A.save(nil,"friend","Ruth","n",nil))
    party(w,{NAMES[1],NAMES[2],NAMES[3],"Ruth"}); fire()
    check(not earned(p),"a one-part draft never matches")
    party(w,four()); fire()
    check(earned(p),"the full group then earns it")
end
-- Friend added after the group formed: the save re-reads the group at once.
do
    local p,A,_,w,_,fire,pending=boot()
    for i=1,3 do friend(A,NAMES[i]) end
    party(w,four()); fire()
    check(not earned(p),"one is not a Friend yet")
    friend(A,NAMES[4])
    check(earned(p) and pending()==0,"credit when the last Friend is added, no event needed")
end
-- The re-read keeps the other guards: ungrouped, in combat and already earned do no work.
do
    local p,A,_,w,_,fire,pending,_,s=boot()
    for i=1,3 do friend(A,NAMES[i]) end
    local reads,reporterReads,inReporter=0,0,0
    local identity=A.unitReader.playerIdentity
    A.unitReader.playerIdentity=function(token,...)
        if token:match("^party") then
            reads=reads+1
            if inReporter>0 then reporterReads=reporterReads+1 end
        end
        return identity(token,...)
    end
    -- A save also looks for the typed player nearby (PlayerEvidence), which reads party units on its own:
    -- the reporter's own reads are the ones counted once the achievement is earned.
    local recheck=A.friendGroup.recheck
    A.friendGroup.recheck=function(...)
        inReporter=inReporter+1
        local ok,err=pcall(recheck,...)
        inReporter=inReporter-1
        if not ok then error(err,0) end
    end
    friend(A,NAMES[4])
    check(reads==0 and not earned(p),"not grouped: a save reads no member")
    party(w,four()); w.combat=true
    A.save(nil,"friend","Spare North","n",nil)
    check(reads==0 and not earned(p),"in combat: a save reads no member")
    w.combat=false; s:event("PLAYER_REGEN_ENABLED")
    check(earned(p),"combat end credits it once")
    reads,reporterReads=0,0
    A.save(nil,"friend","Other North","n",nil)
    check(reporterReads==0,"already earned: the reporter reads no member on a save")
end
-- A save while a name is unloaded retires the older retry, so the unlock happens once.
do
    local p,A,_,w,got,fire,pending,run=boot()
    for i=1,3 do friend(A,NAMES[i]) end
    party(w,four()); w.units.party4.name="Unknown"
    fire()
    check(pending()==1,"a retry is armed")
    w.units.party4.name=NAMES[4]
    friend(A,NAMES[4])
    check(earned(p),"the save credits it")
    local n=#got
    run()
    check(#got==n and pending()==0,"the older retry is inert")
end
-- A raid of exactly 5 counts, with the player among the tokens; 4 or 6 do not.
do
    local p,A,_,w,_,fire=boot()
    for i=1,5 do friend(A,NAMES[i]) end
    raid(w,{NAMES[1],NAMES[2],NAMES[3]}); fire()
    check(not earned(p),"a raid of 4 gives nothing")
    raid(w,{NAMES[1],NAMES[2],NAMES[3],NAMES[4],NAMES[5]}); fire()
    check(not earned(p),"a raid of 6 gives nothing")
    raid(w,{NAMES[1],NAMES[2],NAMES[3],"Zed North"}); fire()
    check(not earned(p),"a raid of 5 with a stranger gives nothing")
    raid(w,four()); fire()
    check(earned(p),"a raid of exactly 5 Friends earns it")
end
-- Combat skips the read; leaving combat reads again.
do
    local p,A,_,w,_,fire,pending,_,s=boot()
    for i=1,4 do friend(A,NAMES[i]) end
    party(w,four()); w.combat=true; fire()
    check(not earned(p) and pending()==0,"combat: no credit and no timers")
    w.combat=false; s:event("PLAYER_REGEN_ENABLED")
    check(earned(p),"leaving combat reads the group")
end
-- Late names: retried twice, then dropped; a newer event retires the older retries.
do
    local p,A,_,w,_,fire,pending,run=boot()
    for i=1,4 do friend(A,NAMES[i]) end
    party(w,four())
    w.units.party4.name="Unknown"
    fire()
    check(not earned(p) and pending()==1,"an unloaded name waits for a retry")
    run()
    check(not earned(p) and pending()==1,"still unloaded: second retry")
    run()
    check(not earned(p) and pending()==0,"two retries only")
    w.units.party4.name=NAMES[4]
    fire()
    check(earned(p),"a later event reads the loaded name")
end
do
    local p,A,_,w,_,fire,pending,run=boot()
    for i=1,4 do friend(A,NAMES[i]) end
    party(w,four()); w.units.party4.name="Unknown"
    fire()
    w.units.party4.name=NAMES[4]
    run()
    check(earned(p),"a retry that finds the name credits it")
    check(pending()==0,"and schedules nothing more")
end
do
    local p,A,_,w,_,fire,pending,_,_,timers=boot()
    for i=1,4 do friend(A,NAMES[i]) end
    party(w,four()); w.units.party4.name="Unknown"
    fire(); fire()
    -- Two events leave two armed timers; only the newer owns the retry chain.
    check(pending()==2,"each event arms its own timer")
    timers[1].done=true; timers[1].fn()
    check(not earned(p) and pending()==1,"the stale timer is inert and arms nothing")
    w.units.party4.name=NAMES[4]
    timers[2].done=true; timers[2].fn()
    check(earned(p),"the live timer credits it")
end
do
    local p,A,_,w,_,fire,pending,run=boot()
    for i=1,4 do friend(A,NAMES[i]) end
    party(w,four()); w.units.party4.name="Unknown"
    fire()
    party(w,{NAMES[1],NAMES[2],NAMES[3]}); w.units.party4=nil
    run()
    check(not earned(p) and pending()==0,"a group that shrank earns nothing and stops retrying")
end
-- A late name load fires UNIT_NAME_UPDATE: it re-reads only while a read is waiting on names.
do
    local p,A,_,w,_,fire,pending,run,s=boot()
    for i=1,4 do friend(A,NAMES[i]) end
    party(w,four())
    s:event("UNIT_NAME_UPDATE","target")
    check(not earned(p),"no group read waits: a name event does nothing")
    w.units.party4.name="Unknown"
    fire(); run(); run()
    check(not earned(p) and pending()==0,"retries spent")
    s:event("UNIT_NAME_UPDATE","party4")
    check(not earned(p) and pending()==0,"still unloaded: no credit and no new timer")
    w.units.party4.name=NAMES[4]
    s:event("UNIT_NAME_UPDATE","party4")
    check(earned(p),"the late name credits it without a roster event")
end
do
    local p,A,_,w,_,fire,pending,_,s=boot()
    for i=1,4 do friend(A,NAMES[i]) end
    party(w,{NAMES[1],NAMES[2],NAMES[3],"Zed North"})
    fire()
    w.units.party4.name=NAMES[4]
    s:event("UNIT_NAME_UPDATE","party4")
    check(not earned(p),"a settled read (not Friends) is not re-read on a name event")
end
-- An unrelated unit's name event keeps the armed retry; a group member's re-reads once.
do
    local p,A,_,w,_,fire,pending,run,s=boot()
    for i=1,4 do friend(A,NAMES[i]) end
    party(w,four()); w.units.party4.name="Unknown"
    fire()
    local reads=0
    local identity=A.unitReader.playerIdentity
    A.unitReader.playerIdentity=function(...) reads=reads+1; return identity(...) end
    for _,unit in ipairs({"target","mouseover","nameplate3","player"}) do s:event("UNIT_NAME_UPDATE",unit) end
    check(reads==0,"unrelated name events read no group member")
    A.unitReader.playerIdentity=identity
    check(pending()==1,"unrelated name events keep the armed retry")
    w.units.party4.name=NAMES[4]
    run()
    check(earned(p),"the retry still credits it")
end
do
    local p,A,_,w,_,fire,pending,_,s=boot()
    for i=1,4 do friend(A,NAMES[i]) end
    party(w,four()); w.units.party4.name="Unknown"
    fire()
    w.units.party4.name=NAMES[4]
    s:event("UNIT_NAME_UPDATE","party4")
    check(earned(p),"a party member's name event re-reads")
end
do
    local p,A,_,w,_,fire,pending,run,s=boot()
    for i=1,4 do friend(A,NAMES[i]) end
    party(w,four()); w.units.party4.name="Unknown"
    fire()
    s:event("UNIT_NAME_UPDATE","party4")
    check(pending()==1,"a member's name event still unloaded leaves the armed retry alive")
    w.units.party4.name=NAMES[4]
    run()
    check(earned(p),"and the retry credits it")
end
-- A raid member's late name credits it; a nil unit and a pet token read nothing.
do
    local p,A,_,w,_,fire,pending,_,s=boot()
    for i=1,4 do friend(A,NAMES[i]) end
    raid(w,four()); w.units.raid3.name="Unknown"
    fire()
    local reads=0
    local identity=A.unitReader.playerIdentity
    A.unitReader.playerIdentity=function(...) reads=reads+1; return identity(...) end
    s:event("UNIT_NAME_UPDATE",nil)
    s:event("UNIT_NAME_UPDATE","partypet1")
    s:event("UNIT_NAME_UPDATE","raidpet3")
    A.unitReader.playerIdentity=identity
    check(reads==0 and not earned(p),"nil unit and pet tokens read nothing")
    w.units.raid3.name=NAMES[2]
    s:event("UNIT_NAME_UPDATE","raid3")
    check(earned(p),"a late name on raid3 credits it")
end
-- Metadata-only saves (online notes) never re-read the group; a roster change does.
do
    local p,A=boot()
    friend(A,NAMES[1])
    local rechecks=0
    local recheck=A.friendGroup.recheck
    A.friendGroup.recheck=function() rechecks=rechecks+1; return recheck() end
    local record
    for _,item in ipairs(A.records) do if item.fullName==NAMES[1] then record=item end end
    A.noteOnline(record.id,3,NAMES[1],"Player-1-00000001",2000)
    check(A.flushOnline(),"online note saved")
    check(rechecks==0,"a metadata-only publish does no group read")
    friend(A,NAMES[2])
    check(rechecks==1,"a roster change does")
end
-- Unreadable identity retries; a restricted unit is never read for credit.
do
    local p,A,_,w,_,fire,pending,run=boot()
    for i=1,4 do friend(A,NAMES[i]) end
    party(w,four()); w.secret.party2=true
    fire()
    check(not earned(p) and pending()==1,"a restricted member is retried")
    w.secret.party2=nil
    run()
    check(earned(p),"readable after the retry")
end
-- Region changed: no credit for another region's book.
do
    local p,A,_,w,_,fire=boot()
    for i=1,4 do friend(A,NAMES[i]) end
    party(w,four())
    local saved=A.region
    A.region=nil
    fire()
    check(not earned(p),"no region, no credit")
    A.region=saved
end

-- No address book: a 5-player group gives no error, no credit and no timer.
do
    local p,A,_,w,_,fire,pending=boot()
    for i=1,4 do friend(A,NAMES[i]) end
    party(w,four())
    local store=A.store
    A.store=nil
    fire()
    check(not earned(p) and pending()==0,"no store: no credit, no timer")
    A.store=store
    fire()
    check(earned(p),"the store back: credited")
end
-- GUIDs: a known Friend GUID must match; a reused name or a renamed player gives nothing.
do
    local p,A,_,w,_,fire=boot()
    for i=1,3 do friend(A,NAMES[i]) end
    assert(A.store.add({fullName=NAMES[4],region=3,identityState="resolved",membership="friend",guid="Player-1-0000000F"},100))
    party(w,four()); fire()
    check(not earned(p),"same name, different GUID gives nothing")
    w.units.party4.guid="Player-1-0000000F"; fire()
    check(earned(p),"the saved GUID matches")
end
do
    local p,A,_,w,_,fire=boot()
    for i=1,3 do friend(A,NAMES[i]) end
    assert(A.store.add({fullName=NAMES[4],region=3,identityState="resolved",membership="friend",guid="Player-1-0000000F"},100))
    party(w,four()); w.units.party4.name="Dax Renamed"; w.units.party4.guid="Player-1-0000000F"; fire()
    check(not earned(p),"a renamed player (same GUID, new name) gives nothing")
end
-- Unreadable reads give no credit and start no retry.
do
    local p,A,e,w,_,fire,pending=boot()
    for i=1,4 do friend(A,NAMES[i]) end
    party(w,four())
    e.InCombatLockdown=function() return nil end
    fire()
    check(not earned(p) and pending()==0,"unreadable combat state: no credit, no retry")
    e.InCombatLockdown=function() return false end
    e.IsInRaid=function() return nil end
    fire()
    check(not earned(p) and pending()==0,"unreadable roster: no credit, no retry")
end
-- Once earned, events read nothing more; installing twice keeps one handler.
do
    local p,A,e,w,_,fire=boot()
    for i=1,4 do friend(A,NAMES[i]) end
    party(w,four())
    local reads=0
    local identity=A.unitReader.playerIdentity
    A.unitReader.playerIdentity=function(token,...)
        if token:match("^party") then reads=reads+1 end
        return identity(token,...)
    end
    party(w,{NAMES[1],NAMES[2],NAMES[3],"Zed North"})
    fire()
    local once=reads
    check(once==4 and not earned(p),"the handler reads the four members once, got "..once)
    A.friendGroup.install()
    reads=0
    fire()
    check(reads==once,"a second install adds no handler, got "..reads)
    party(w,four())
    fire()
    check(earned(p),"credited")
    reads=0
    fire()
    check(reads==0,"after the unlock events read nothing")
end
-- Entering the world inside a formed group credits it.
do
    local p,A,_,w,_,_,_,_,s=boot()
    for i=1,4 do friend(A,NAMES[i]) end
    party(w,four())
    s:event("PLAYER_ENTERING_WORLD",true,false)
    check(earned(p),"a login or reload inside a group is evaluated")
end

print(string.format("RESULT achievement-fellowship %d passed 0 failed",count))
