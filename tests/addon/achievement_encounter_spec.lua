-- Encounter facts: EncounterLedger reports stored rows (stop and login sweep) to the achievement engine.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function deepCopy(value)
    if type(value)~="table" then return value end
    local copy={}
    for key,item in pairs(value) do copy[key]=deepCopy(item) end
    return copy
end
local function same(a,b)
    if type(a)~="table" or type(b)~="table" then return a==b end
    for key,item in pairs(a) do if not same(item,b[key]) then return false end end
    for key in pairs(b) do if a[key]==nil then return false end end
    return true
end

local EVERYWHERE,MOST_WANTED="blacklist.everywhere","blacklist.most-wanted"
local AGAIN,GUILD_AGAIN="blacklist.not-you-again","blacklist.guild-remembers"

-- One login on region 3. seed: saved ledger. Records the sweep list, every report() fact and every reportAll list.
local function boot(seed,time,book)
    local cfg={region=3,time=time or 1000,db=book}
    local p,s,e=H.fresh(root,nil,nil,cfg)
    e.WhowhoEncounterDB=seed
    local w={p=p,e=e,s=s,facts={},lists={}}
    local A=p.Achievements
    local reportAll,report=A.reportAll,A.report
    A.reportAll=function(list) w.lists[#w.lists+1]=list; return reportAll(list) end
    A.report=function(fact) w.facts[#w.facts+1]=fact; return report(fact) end
    s:event("ADDON_LOADED","WhoWho")
    w.sweep=w.lists[1]
    w.ledger=p.manual.encounterLedger
    return w
end
local function who(n,guild)
    return {id=n,name="Person"..string.char(64+n).." Name",guid="g"..n,guild=guild}
end
-- One stored encounter; kind is the observation flag, nil observes nothing.
local function meet(w,person,start,dur,kind,zone)
    local L=w.ledger
    local id=assert(L.start(person,3,start))
    if kind then L.observe(id,kind=="target",kind=="mouseover",0,zone,nil,kind=="nameplate",kind=="roster") end
    L.stop(id,dur)
    return id
end
local function state(w,id) return (w.p.Achievements.state(id)) end
local function progress(w,id)
    local st,n=w.p.Achievements.state(id)
    return st=="progress" and n or st=="earned" and "earned" or 0
end
local function stored(w) return #(w.e.WhowhoEncounterDB.regions[3] or {}) end

-- Zones: a target, mouseover or nameplate row in a zone is one key; roster-only and no zone give none.
do
    local w=boot()
    check(w.ledger.available(),"ledger is available")
    meet(w,who(1),100,10,"target","Zone1")
    check(progress(w,EVERYWHERE)==1,"a personal target row credits one zone")
    check(#w.facts==1 and w.facts[1].kind=="encounter" and w.facts[1].region==3,"stop reports one encounter fact")
    meet(w,who(2),100,10,"mouseover","Zone2")
    meet(w,who(3),100,10,"nameplate","Zone3")
    check(progress(w,EVERYWHERE)==3,"mouseover and nameplate rows credit their zones")
    meet(w,who(4),100,10,"roster","Zone4")
    check(progress(w,EVERYWHERE)==3,"a roster-only row gives no zone key")
    check(w.facts[#w.facts].near==false,"a roster-only fact is not near")
    meet(w,who(5),100,10,"target",nil)
    check(progress(w,EVERYWHERE)==3,"a row without a zone gives no key")
    check(w.facts[#w.facts].zone==nil and w.facts[#w.facts].near==true,"nil zone stays nil")
    meet(w,who(6),100,10,"target","Zone5")
    check(progress(w,EVERYWHERE)==4,"four zones are not enough")
    check(state(w,EVERYWHERE)=="progress","four zones: still in progress")
    meet(w,who(7),100,10,"target","Zone1")
    check(progress(w,EVERYWHERE)==4,"a repeated zone counts once")
    meet(w,who(8),100,10,"target","Zone6")
    check(state(w,EVERYWHERE)=="earned","five distinct zones earn They're Everywhere!")
    check(state(w,MOST_WANTED)=="locked","personal rows never feed Most Wanted")
end

-- Roster-only rows in five zones earn nothing.
do
    local w=boot()
    for n=1,5 do meet(w,who(n),100,10,"roster","Zone"..n) end
    check(state(w,EVERYWHERE)=="locked","five roster-only zones earn nothing")
    check(stored(w)==5,"the roster-only rows are stored")
end

-- Guild-range rows feed Most Wanted only, and personal rows never feed it.
do
    local w=boot()
    for n=1,4 do meet(w,who(n,true),100,10,"target","Zone"..n) end
    check(progress(w,MOST_WANTED)==4 and state(w,EVERYWHERE)=="locked","four guild zones: Most Wanted progress only")
    check(w.facts[1].guild==true,"a guild-range row reports guild=true")
    meet(w,who(5,true),100,10,"mouseover","Zone5")
    check(state(w,MOST_WANTED)=="earned" and state(w,EVERYWHERE)=="locked","five guild zones earn Most Wanted only")
    local w2=boot()
    for n=1,5 do meet(w2,who(n),100,10,"nameplate","Zone"..n) end
    check(state(w2,EVERYWHERE)=="earned" and state(w2,MOST_WANTED)=="locked","five personal zones earn They're Everywhere! only")
    check(w2.facts[1].guild==false,"a personal row reports guild=false")
end

-- again is an end-to-start gap of at least 2700 s (45 min); the merge window stays 600 s start to start.
local function pair(guild,secondStart,firstDur)
    local w=boot()
    meet(w,who(1,guild),1000,firstDur or 100,"target","ZoneA")
    meet(w,who(1,guild),secondStart,10,"target","ZoneA")
    return w
end
do
    local w=pair(false,3800)
    check(w.facts[1].again==false,"the first encounter is not an again")
    check(w.facts[2].again==true,"2700 s after the previous end is an again")
    check(state(w,AGAIN)=="earned" and state(w,GUILD_AGAIN)=="locked","personal again earns Not You Again! only")
    check(stored(w)==2,"both encounters stored")
    w=pair(true,3800)
    check(state(w,GUILD_AGAIN)=="earned" and state(w,AGAIN)=="locked","guild again earns The Guild Remembers only")
    w=pair(false,3799)
    check(w.facts[2].again==false and state(w,AGAIN)=="locked","2699 s after the previous end is not an again")
    w=pair(true,3799)
    check(state(w,GUILD_AGAIN)=="locked","2699 s gives no guild again")
    w=pair(false,1701)
    check(w.facts[2].again==false and state(w,AGAIN)=="locked","601 s after the previous end is not an again")
    check(stored(w)==2,"a start 701 s after the previous start is still a new row")
    w=pair(false,1700)
    check(stored(w)==2 and w.facts[2].again==false,"a start 700 s after the previous start is a new row, not an again")
    -- The gap runs from the previous end, not its start.
    w=pair(false,2000,900)
    check(w.facts[2].again==false and state(w,AGAIN)=="locked","a second start inside a long previous encounter is not an again")
    -- Another player's earlier encounter is not "previous".
    w=boot()
    meet(w,who(2),1000,100,"target","ZoneA")
    meet(w,who(1),2000,10,"target","ZoneA")
    check(w.facts[2].again==false and state(w,AGAIN)=="locked","the previous encounter must be the same player's")
    -- Three encounters: the gap is against the latest previous end.
    w=boot()
    meet(w,who(1),1000,100,"target","ZoneA")
    meet(w,who(1),4000,100,"target","ZoneA")
    meet(w,who(1),7000,10,"target","ZoneA")
    check(w.facts[2].again==true and w.facts[3].again==true,"each stored row compares with its predecessor")
    w=boot()
    meet(w,who(1),1000,100,"target","ZoneA")
    meet(w,who(1),2000,1500,"target","ZoneA")
    meet(w,who(1),5000,10,"target","ZoneA")
    check(w.facts[3].again==false,"the latest previous end decides, not the oldest")
end

-- A merged stop keeps again=false; its zone and flags still count.
do
    local w=boot()
    meet(w,who(1),1000,10,"target","ZoneA")
    meet(w,who(1),1300,10,"mouseover","ZoneB")
    check(stored(w)==1,"the second encounter merged into the first row")
    local fact=w.facts[2]
    check(fact.again==false and fact.zone=="ZoneB" and fact.near==true,"the merged fact has the last zone and again=false")
    check(progress(w,EVERYWHERE)==2,"the merged row's last zone counts")
    check(state(w,AGAIN)=="locked","a merge is the same encounter")
    -- Merged flags are the union: a nameplate-only merge into a roster-only row turns near on.
    local w2=boot()
    meet(w2,who(1),1000,10,"roster","ZoneA")
    check(w2.facts[1].near==false,"the roster-only row is not near")
    meet(w2,who(1),1200,10,"nameplate","ZoneB")
    check(w2.facts[2].near==true and w2.facts[2].zone=="ZoneB","the merged fact has the union flags")
    -- The merged fact describes the stored row, not the merging stop: the earlier target flag stays.
    local w4=boot()
    meet(w4,who(1),1000,10,"target","ZoneA")
    meet(w4,who(1),1200,10,"roster","ZoneB")
    check(w4.facts[2].near==true and w4.facts[2].zone=="ZoneB","a roster-only merge keeps the stored row's near flag")
    check(progress(w4,EVERYWHERE)==2,"the merged row's last zone counts for a stored near row")
    -- A merge after an older again row still reports again=false.
    local w3=boot()
    meet(w3,who(1),1000,10,"target","ZoneA")
    meet(w3,who(1),4000,10,"target","ZoneA")
    check(w3.facts[2].again==true,"the second row is an again")
    meet(w3,who(1),4300,10,"target","ZoneA")
    check(stored(w3)==2 and w3.facts[3].again==false,"merging into the again row reports again=false")
end

-- Dropped stops report nothing.
do
    local w=boot()
    local id=assert(w.ledger.start(who(1),3,100))
    w.ledger.stop(id,10)
    check(#w.facts==0 and stored(w)==0,"a stop with no observation reports nothing")
    meet(w,who(2),100,10,"target","  ")
    check(#w.facts==0 and stored(w)==0,"a blank zone row is dropped and reports nothing")
    local first=meet(w,who(3),1000,100,"target","ZoneA")
    check(#w.facts==1 and first,"a valid row reports once")
    local late=assert(w.ledger.start(who(3),3,1020))
    w.ledger.observe(late,true,false,0,"ZoneB")
    w.ledger.stop(late,0)
    check(#w.facts==2 and stored(w)==1,"a repeat seen later merges and reports")
    -- Seen earlier than the counted row: dropped.
    local w2=boot()
    local a=assert(w2.ledger.start(who(1),3,1000))
    w2.ledger.observe(a,true,false,50,"ZoneA")
    w2.ledger.stop(a,60)
    local b=assert(w2.ledger.start(who(1),3,1030))
    w2.ledger.observe(b,true,false,0,"ZoneB")
    w2.ledger.stop(b,0)
    check(#w2.facts==1,"a repeat not seen later is dropped and reports nothing")
    check(progress(w2,EVERYWHERE)==1,"the dropped row's zone does not count")
    -- An unknown id reports nothing.
    w2.ledger.stop(9999,10)
    check(#w2.facts==1,"an unknown id reports nothing")
end

-- The engine absent or throwing never costs a stored row.
do
    for _,mode in ipairs({"missing","throws","notFunction"}) do
        local w=boot()
        local A=w.p.Achievements
        local told,standard={},w.s.errorHandler
        w.s.errorHandler=function(err) told[#told+1]=err end
        if mode=="missing" then w.p.Achievements=nil
        elseif mode=="throws" then A.report=function() error("report boom") end
        else A.report=5 end
        local ok=pcall(meet,w,who(1),100,10,"target","ZoneA")
        check(ok,"E.stop does not throw when the engine is "..mode)
        check(stored(w)==1,"the row is stored when the engine is "..mode)
        check((#told>=1)==(mode~="missing"),"the engine failure is reported unless the engine is missing: "..mode)
        local ok2=pcall(meet,w,who(1),300,10,"target","ZoneB")
        check(ok2 and stored(w)==1,"a merged stop still merges when the engine is "..mode)
        check(w.ledger.snapshot(3,400).Now[1]~=nil,"the stored row is listed when the engine is "..mode)
        w.s.errorHandler=standard
    end
end

-- Seeded save for the login sweep. Times stay small so nothing is trimmed.
local seed
local function row(n,o)
    seed.nextId=seed.nextId+1
    local guild=o.guild
    local r={id=seed.nextId-1,playerId=guild and 1e9+n or n,region=o.region or 3,name="Person"..string.char(64+n).." Name",
        guid="g"..n,startedAt=o.start,lastObservedAt=o.start,endedAt=o.start+(o.dur or 10),zone=o.zone,
        target=o.kind=="target" or nil,mouseover=o.kind=="mouseover" or nil,nameplate=o.kind=="nameplate" or nil,
        roster=o.kind=="roster" or nil}
    local list=seed.regions[r.region]
    if not list then list={}; seed.regions[r.region]=list end
    list[#list+1]=r
end
seed={version=1,nextId=1,regions={}}
-- Personal: five zones; player 1 comes again (gap 2700) and player 2 only 600 s after the end (merge-sized, not an again).
row(1,{start=5000,dur=100,kind="target",zone="Z1"})
row(1,{start=7800,kind="target",zone="Z1"})
row(2,{start=6000,dur=100,kind="mouseover",zone="Z2"})
row(2,{start=6700,kind="nameplate",zone="Z3"})
row(3,{start=7000,kind="roster",zone="Z4"})
row(4,{start=8000,kind="target"})
row(5,{start=9000,kind="target",zone="Z5"})
row(16,{start=9500,kind="target",zone="Z6"})
-- Guild: five zones and one again (gap 2700).
row(6,{guild=true,start=10000,dur=100,kind="target",zone="G1"})
row(6,{guild=true,start=12800,kind="target",zone="G2"})
for n=7,9 do row(n,{guild=true,start=11000+n,kind="mouseover",zone="G"..n}) end
row(10,{guild=true,start=12000,kind="nameplate",zone="G10"})
-- Another region: ignored.
for n=11,15 do row(n,{region=4,start=100*n,kind="target",zone="R"..n}) end
local seedCopy=deepCopy(seed)
local ordered={}
for _,r in ipairs(seed.regions[3]) do ordered[#ordered+1]=r end
table.sort(ordered,function(a,b) return a.endedAt<b.endedAt end)

do
    -- Shuffle the save: the sweep still goes oldest first.
    local shuffled=deepCopy(seed)
    local rows=shuffled.regions[3]
    for i=1,#rows//2 do rows[i],rows[#rows-i+1]=rows[#rows-i+1],rows[i] end
    local w=boot(shuffled)
    check(w.sweep and w.sweep[1].kind=="load" and w.sweep[2].kind=="roster","the sweep starts with load and roster")
    local facts={}
    for i=3,#w.sweep do facts[#facts+1]=w.sweep[i] end
    check(#facts==#ordered and #w.sweep==2+#ordered,"one encounter fact per stored row of the region, got "..#facts)
    for i,fact in ipairs(facts) do
        local r=ordered[i]
        check(fact.kind=="encounter" and fact.region==3,"fact "..i.." is a region 3 encounter")
        check(fact.zone==r.zone,"fact "..i.." follows oldest first, got "..tostring(fact.zone))
        check(fact.guild==(r.playerId>=1e9),"fact "..i.." guild flag")
        check(fact.near==(r.target or r.mouseover or r.nameplate or false),"fact "..i.." near flag")
    end
    local again={}
    for _,fact in ipairs(facts) do if fact.again then again[#again+1]=tostring(fact.zone) end end
    check(table.concat(again,",")=="Z1,G2","only the two rows after a long gap are agains, got "..table.concat(again,","))
    check(state(w,EVERYWHERE)=="earned","the sweep earns They're Everywhere!")
    check(state(w,MOST_WANTED)=="earned","the sweep earns Most Wanted")
    check(state(w,AGAIN)=="earned" and state(w,GUILD_AGAIN)=="earned","the sweep earns both again achievements")
    check(#w.e.WhowhoEncounterDB.regions[3]==#ordered,"the sweep does not change the stored rows")
    for _,r in ipairs(w.e.WhowhoEncounterDB.regions[3]) do
        for _,o in ipairs(seedCopy.regions[3]) do
            if o.id==r.id then check(same(r,o),"row "..r.id.." is unchanged by the sweep") end
        end
    end

end

-- A second login over the same achievement save earns nothing new.
do
    local w=boot(deepCopy(seed))
    local ach=deepCopy(w.e.WhowhoAchievementDB)
    local before=deepCopy(ach)
    local cfg={region=3,time=9000}
    local p,s,e=H.fresh(root,nil,nil,cfg)
    e.WhowhoEncounterDB=deepCopy(seed)
    e.WhowhoAchievementDB=ach
    s:event("ADDON_LOADED","WhoWho")
    check(same(e.WhowhoAchievementDB,before),"a second login changes nothing in the achievement save")
    check(e.WhowhoAchievementDB==ach,"the achievement table is the same object")
    check(p.Achievements.state(EVERYWHERE)=="earned" and p.Achievements.state(MOST_WANTED)=="earned","earned stays earned")
end

-- The sweep only counts what meets the rules: four zones, no again, nothing earned.
do
    seed={version=1,nextId=1,regions={}}
    for n=1,4 do row(n,{start=1000*n,kind="target",zone="Z"..n}) end
    row(5,{start=9000,kind="roster",zone="Z5"})
    row(6,{start=9100,kind="target"})
    row(7,{guild=true,start=9200,kind="roster",zone="G1"})
    local w=boot(seed)
    check(progress(w,EVERYWHERE)==4,"four near zones: progress 4 after the sweep")
    check(state(w,MOST_WANTED)=="locked","a roster-only guild row gives no zone")
    check(state(w,AGAIN)=="locked","no gap, no again")
end

-- Sweep gap runs from the previous end: a 1 h first row ends at 4600, so 2699 s later is no again, 2700 s is.
do
    seed={version=1,nextId=1,regions={}}
    row(1,{start=1000,dur=3600,kind="target",zone="Short"})
    row(1,{start=7299,kind="target",zone="Short"})
    row(2,{start=1000,dur=3600,kind="target",zone="Edge"})
    row(2,{start=7300,kind="target",zone="Edge"})
    local w=boot(seed)
    local again={}
    for _,fact in ipairs(w.sweep) do
        if fact.kind=="encounter" then again[#again+1]=fact.zone..tostring(fact.again) end
    end
    table.sort(again)
    check(table.concat(again,",")=="Edgefalse,Edgetrue,Shortfalse,Shortfalse","the sweep gap is end to start: 2699 s no, 2700 s yes, got "..table.concat(again,","))
    check(state(w,AGAIN)=="earned","the 2700 s sweep pair earns Not You Again!")
end

-- Other regions are ignored; without a stored ledger the sweep adds no encounter facts.
do
    seed={version=1,nextId=1,regions={}}
    for n=1,5 do row(n,{region=4,start=1000*n,kind="target",zone="R"..n}) end
    local w=boot(seed)
    check(#w.sweep==2 and state(w,EVERYWHERE)=="locked","rows of another region add no facts")
    -- A valid ledger but a failed address book: the ledger is not available, no encounter facts.
    seed.regions[3]={}
    row(1,{start=1000,kind="target",zone="Z1"})
    local w3=boot(deepCopy(seed),nil,"not a book")
    check(w3.p.manual.store==nil and not w3.ledger.available(),"the address book did not open")
    check(#w3.sweep==1 and w3.sweep[1].kind=="load","no address book: the sweep adds no encounter facts")
    -- Each call reads its own region.
    local other={}
    w3.ledger.eachStored(5,function(fact) other[#other+1]=fact end)
    check(#other==0,"a region with no rows gives no facts")
    local w5=boot(deepCopy(seedCopy))
    w5.ledger.eachStored(4,function(fact) other[#other+1]=fact end)
    check(#other==5 and other[1].region==4 and other[1].zone=="R11","eachStored reads the region it is given")
    local w2=boot("not a ledger")
    check(not w2.ledger.available() or #w2.sweep<=2,"an unreadable ledger adds no encounter facts")
    check(w2.ledger.eachStored(3,function() error("never") end)==nil,"eachStored does nothing without a ledger")
end

-- A row trimmed out by the 500 row limit in its own stop is not credited.
do
    local function full()
        local save={version=1,nextId=1,regions={[3]={}}}
        local function add(n,start,zone)
            local a,b=string.char(65+n%26),string.char(65+math.floor(n/26)%26)
            save.regions[3][#save.regions[3]+1]={id=save.nextId,playerId=n,region=3,name="Player"..a..b.." Name",guid="g"..n,
                startedAt=start,lastObservedAt=start,endedAt=start+10,zone=zone,target=true}
            save.nextId=save.nextId+1
        end
        for n=2,500 do add(n,10000+n,"Newer"..n) end
        add(1,100,"Old")
        return save
    end
    local w=boot(full())
    check(stored(w)==500,"the seeded ledger is full")
    local id=assert(w.ledger.start({id=900,name="Fresh Name",guid="g900"},3,50))
    w.ledger.observe(id,true,false,0,"ZoneFresh")
    w.ledger.stop(id,10)
    check(stored(w)==500 and #w.facts==0,"a new row trimmed out in its own stop reports nothing")
    local id2=assert(w.ledger.start({id=901,name="Fresher Name",guid="g901"},3,20000))
    w.ledger.observe(id2,true,false,0,"ZoneKept")
    w.ledger.stop(id2,10)
    check(#w.facts==1 and w.facts[1].zone=="ZoneKept","a kept row still reports")
    -- The merged row is trimmed away by another stop, then merged back and trimmed again.
    local w2=boot(full())
    local rows=w2.e.WhowhoEncounterDB.regions[3]
    local old=rows[#rows]
    check(old.zone=="Old","the old row is the oldest")
    local again=assert(w2.ledger.start({id=1,name=old.name,guid=old.guid},3,300))
    w2.ledger.observe(again,true,false,0,"ZoneMerged")
    local other=assert(w2.ledger.start({id=901,name="Fresher Name",guid="g901"},3,20000))
    w2.ledger.observe(other,true,false,0,"ZoneKept")
    w2.ledger.stop(other,10)
    check(#w2.facts==1 and stored(w2)==500,"the other stop trimmed the old row away")
    w2.ledger.stop(again,10)
    check(#w2.facts==1 and stored(w2)==500,"a merged row trimmed again reports nothing")
end

-- eachStored is safe before the ledger is initialized.
do
    local cfg={region=3,time=1000}
    local p=H.fresh(root,nil,nil,cfg)
    local L=p.manual.encounterLedger
    local called=false
    check(pcall(L.eachStored,3,function() called=true end) and not called,"eachStored before init is a no-op")
end

print(string.format("RESULT achievement-encounter %d passed 0 failed",count))
