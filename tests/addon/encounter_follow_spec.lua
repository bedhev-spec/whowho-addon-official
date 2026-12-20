-- Encounters: an open encounter of the same player is the same meeting, in either closing order.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh=T.check,T.fresh

local function begin(ledger,id,guid,at,zone)
    local eid=assert(ledger.start({id=id,name="First Person",guid=guid or "first"},3,at))
    ledger.observe(eid,true,false,0,zone or "Mulgore")
    return eid
end
local function groups(ledger,now,guid)
    local found={}
    for _,g in ipairs(ledger.groups(3,now)) do if g.row.guid==(guid or "first") then found[#found+1]=g end end
    return found
end
-- Whether the id, also a stale or second one, still finds its group with that key.
local function matchesGroup(ledger,now,id,key)
    local _,_,byId=ledger.groups(3,now)
    local group=byId[id]
    return group and group.episodeKeys[id]==key
end
local function rowsOf(e) return e.WhowhoEncounterDB.regions[3] or {} end
local function one(ledger,now,count,msg,guid)
    local g=groups(ledger,now,guid)
    check(#g==1 and g[1].count==count,msg.." (groups "..#g..", count "..tostring(g[1] and g[1].count)..")")
    return g[1]
end
local function setup()
    local _,s,e,A=fresh()
    return A.encounterLedger,e,s:add("First Person","first"),A
end

-- Later one closes last; both ids stay reachable through the hand-over; one stored row.
do
    local ledger,e,rec=setup()
    local a=begin(ledger,rec.id,nil,1000)
    local b=begin(ledger,rec.id,nil,1020)
    local g=one(ledger,1030,1,"both open: one group, count 1")
    local ka,kb=g.episodeKeys[a],g.episodeKeys[b]
    check(matchesGroup(ledger,1030,a,ka) and matchesGroup(ledger,1030,b,kb),"both open: matchesGroup holds for both ids")
    ledger.stop(a,40)
    one(ledger,1045,1,"first closed: still count 1")
    check(#rowsOf(e)==1 and matchesGroup(ledger,1045,b,kb),"first closed: one row, second id still found")
    ledger.stop(b,50)
    one(ledger,1100,1,"both closed: count 1")
    check(#rowsOf(e)==1 and rowsOf(e)[1].startedAt==1000,"one stored row, earliest start kept")
end

-- Earlier one closes last.
do
    local ledger,e,rec=setup()
    local a=begin(ledger,rec.id,nil,1000)
    local b=begin(ledger,rec.id,nil,1020)
    ledger.stop(b,30)
    one(ledger,1060,1,"second closed first: count 1")
    ledger.observe(a,true,false,55,"Mulgore")
    ledger.stop(a,60)
    one(ledger,1100,1,"then first: count 1")
    check(#rowsOf(e)==1 and rowsOf(e)[1].startedAt==1000 and rowsOf(e)[1].endedAt==1060,
        "one row with the earliest start and the latest end")
end

-- A stay over ten minutes before the second encounter starts is still one meeting.
do
    local ledger,e,rec=setup()
    local a=begin(ledger,rec.id,nil,1000)
    local b=begin(ledger,rec.id,nil,1000+900)
    one(ledger,1900,1,"overlap after 15 min: count 1")
    ledger.stop(a,901)
    ledger.stop(b,40)
    one(ledger,2000,1,"overlap after 15 min closed: count 1")
    check(#rowsOf(e)==1,"one stored row after a long stay")
end

-- Chain of three, every closing order.
do
    local orders={{1,2,3},{3,2,1},{2,1,3},{2,3,1},{1,3,2},{3,1,2}}
    for _,order in ipairs(orders) do
        local ledger,e,rec=setup()
        local ids={begin(ledger,rec.id,nil,1000),begin(ledger,rec.id,nil,1010),begin(ledger,rec.id,nil,1020)}
        local g=one(ledger,1030,1,"chain open")
        for _,id in ipairs(ids) do check(matchesGroup(ledger,1030,id,g.episodeKeys[id]),"chain: matchesGroup for each id") end
        for n,i in ipairs(order) do
            ledger.stop(ids[i],70-n)
            check(#groups(ledger,1100)==1,"chain "..table.concat(order).." step "..n.." keeps one group")
        end
        one(ledger,1100,1,"chain "..table.concat(order).." closed: count 1")
        check(#rowsOf(e)==1 and rowsOf(e)[1].startedAt==1000,"chain "..table.concat(order)..": one row")
    end
end

-- The first encounter was never observed: it is dropped, the second stands alone.
do
    local ledger,e,rec=setup()
    local a=assert(ledger.start({id=rec.id,name="First Person",guid="first"},3,1000))
    local b=begin(ledger,rec.id,nil,1020)
    one(ledger,1030,1,"unobserved lead: second shows once")
    ledger.stop(a,40)
    check(#rowsOf(e)==0,"the unobserved encounter stores nothing")
    one(ledger,1035,1,"second still shown after the lead was dropped")
    ledger.stop(b,30)
    one(ledger,1100,1,"second stored once")
    check(#rowsOf(e)==1,"one row")
end

-- Two GUIDs overlapping stay two; a real second meeting later counts 2.
do
    local ledger,e,rec=setup()
    local a=begin(ledger,rec.id,"first",1000)
    local b=begin(ledger,rec.id+1,"second",1010)
    check(#groups(ledger,1020,"first")==1 and #groups(ledger,1020,"second")==1,"two GUIDs: two groups")
    ledger.stop(a,30); ledger.stop(b,30)
    check(#rowsOf(e)==2,"two GUIDs: two rows")
    local c=begin(ledger,rec.id,"first",1000+700)
    ledger.stop(c,10)
    one(ledger,2000,2,"a second meeting over ten minutes later counts 2")
    check(#rowsOf(e)==3,"the later meeting is its own stored row")
end

-- An open encounter seen no later than the stored row stays reachable, open and after it stops.
do
    local ledger,e,rec=setup()
    local a=assert(ledger.start({id=rec.id,name="First Person",guid="first"},3,1000))
    local ka=ledger.observe(a,true,false,0,"Mulgore")
    local b=begin(ledger,rec.id,nil,1026)
    ledger.stop(b,4)
    local g=one(ledger,1031,1,"stale open member: one group")
    check(g.row.id==b and matchesGroup(ledger,1031,a,ka),"the stale open member still opens the group")
    ledger.stop(a,40)
    one(ledger,1060,1,"stale member stopped: count 1")
    check(#rowsOf(e)==1 and matchesGroup(ledger,1060,a,ka),"the stopped stale member keeps its alias")
end

-- The displayed row is the latest seen open encounter, whichever started or came first.
do
    for _,firstSeenLater in ipairs({true,false}) do
        local ledger,_,rec=setup()
        local a=begin(ledger,rec.id,nil,1000)
        local b=begin(ledger,rec.id,nil,1010)
        ledger.observe(firstSeenLater and a or b,true,false,30,"Mulgore")
        local g=one(ledger,1045,1,"latest seen shows")
        check(g.row.id==(firstSeenLater and a or b),"the row shown is the latest seen open encounter")
    end
end

-- A later never-observed encounter does not hide the observed one; an unobserved stop leaves the stored start.
do
    local ledger,e,rec=setup()
    local a=begin(ledger,rec.id,nil,1000)
    local b=assert(ledger.start({id=rec.id,name="First Person",guid="first"},3,1020))
    local g=one(ledger,1030,1,"unobserved later encounter: player still shown")
    check(g.row.id==a,"the observed encounter represents the meeting")
    ledger.stop(a,40)
    ledger.stop(b,30)
    check(#rowsOf(e)==1 and rowsOf(e)[1].startedAt==1000,"stored once")
    local c=assert(ledger.start({id=rec.id,name="First Person",guid="first"},3,3000))
    local d=begin(ledger,rec.id,nil,3020)
    ledger.stop(d,30)
    ledger.stop(c,60)
    check(#rowsOf(e)==2 and rowsOf(e)[1].startedAt==3020,"an unobserved stop does not move the stored start")
end

-- Another region never joins the meeting.
do
    local ledger,e,rec,A=setup()
    A.region=4
    local a=assert(ledger.start({id=rec.id,name="First Person",guid="first"},4,1000))
    ledger.observe(a,true,false,0,"Mulgore")
    A.region=3
    local b=begin(ledger,rec.id,nil,1010)
    local g=one(ledger,1020,1,"other region: own group")
    local _,_,byId=ledger.groups(3,1020)
    check(not byId[a] and g.row.id==b,"groups ignore the open encounter of another region")
    ledger.stop(b,20)
    check(#(e.WhowhoEncounterDB.regions[3] or {})==1,"region 3 stored its own row")
    ledger.stop(a,20)
    check(#(e.WhowhoEncounterDB.regions[4] or {})==1,"region 4 stored its own row")
end

-- Members in different zones each keep their own key.
do
    local ledger,_,rec=setup()
    local a=assert(ledger.start({id=rec.id,name="First Person",guid="first"},3,1000))
    local ka=ledger.observe(a,true,false,0,"Mulgore")
    local b=assert(ledger.start({id=rec.id,name="First Person",guid="first"},3,1010))
    local kb=ledger.observe(b,true,false,0,"Durotar")
    check(ka~=kb and matchesGroup(ledger,1020,a,ka) and matchesGroup(ledger,1020,b,kb)
        and not matchesGroup(ledger,1020,a,kb) and not matchesGroup(ledger,1020,b,ka),
        "each member answers to its own place only")
end

-- A never-observed encounter that stops leaves no alias behind.
do
    local ledger,e,rec=setup()
    local u=assert(ledger.start({id=rec.id,name="First Person",guid="first"},3,1000))
    local a=assert(ledger.start({id=rec.id,name="First Person",guid="first"},3,1010))
    local ka=ledger.observe(a,true,false,0,nil)
    ledger.stop(a,20)
    ledger.stop(u,40)
    check(#rowsOf(e)==1 and not matchesGroup(ledger,1060,u,ka),"an unobserved encounter keeps no alias after it stops")
end

-- Achievement facts: one fact for the new row, and the merge adds no again.
do
    local p,s,e,A=fresh()
    local ledger=A.encounterLedger
    local rec=s:add("First Person","first")
    local facts={}
    local engine=p.Achievements
    local report=engine.report
    engine.report=function(fact) facts[#facts+1]=fact; return report(fact) end
    local a=begin(ledger,rec.id,nil,1000)
    local b=begin(ledger,rec.id,nil,1020)
    ledger.stop(b,30)
    ledger.observe(a,true,false,45,"Mulgore")
    ledger.stop(a,50)
    engine.report=report
    local fresh_,again=0,0
    for _,fact in ipairs(facts) do
        if fact.kind=="encounter" then fresh_=fresh_+1; if fact.again then again=again+1 end end
    end
    check(#rowsOf(e)==1 and again==0 and fresh_==2,"facts: no again from the merge ("..fresh_.." encounter facts, "..again.." again)")
end

print("RESULT encounter-follow simulated "..T.count().." passed; no client capability established")
