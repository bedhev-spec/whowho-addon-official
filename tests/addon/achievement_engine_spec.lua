-- Engine: report, emit queue, listener, storage binding and state, driven by fake facts.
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
local function list(t) return table.concat(t,",") end
local unpack=table.unpack or unpack

-- A session: engine, address book store, clock and region controls, ids the listener received.
local function boot(savedTable,region,veteran)
    local p,s=H.fresh(root,nil,nil,{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho")
    local ctl={region=3,time=1000}
    local E=p.Achievements
    local out=E.init{saved=savedTable,veteran=veteran~=false,region=region==nil and 3 or region,
        regionNow=function() return ctl.region end,now=function() return ctl.time end}
    return p,E,out,ctl,p.manual.store,{},s
end
-- Collects what the engine hands to the error handler of session s; stop() restores the standard handler and returns the list.
local function hear(s)
    local heard,standard={},s.errorHandler
    s.errorHandler=function(err) heard[#heard+1]=err end
    return heard,function() s.errorHandler=standard; return heard end
end
-- True when heard holds exactly the errors whose texts end with the given suffixes, in that order.
local function exactly(heard,suffixes)
    if #heard~=#suffixes then return false end
    for i,err in ipairs(heard) do
        local text,suffix=tostring(err),suffixes[i]
        if text:sub(-#suffix)~=suffix then return false end
    end
    return true
end
local function listen(E,got) E.listen(function(id) got[#got+1]=id end) end
local function fact(kind,extra)
    local f={kind=kind,region=3}
    for k,v in pairs(extra or {}) do f[k]=v end
    return f
end
local serial=0
local function friend(store,opts)
    opts=opts or {}
    serial=serial+1
    local who,guid="Fname"..string.char(96+serial%26+1).." Test"..math.floor(serial/26),"Player-"..serial
    local rec=assert(store.add({region=3,fullName=who,membership="friend",identityState="resolved",guid=guid,
        note="No note",role=opts.role},100))
    if opts.class then assert(store.observe(rec.id,3,who,guid,"Target",100,opts.class)) end
    return rec
end
local function blocked(store)
    serial=serial+1
    return assert(store.add({region=3,fullName="Bname"..string.char(96+serial%26+1).." Test"..math.floor(serial/26),
        membership="blacklist",identityState="resolved",guid="Player-b"..serial,note="No note",reasonIds={"griefing"}},100))
end

-- Before init the engine is inert and never throws.
do
    local p=H.fresh(root,nil,nil,{region=3,time=100})
    local E=p.Achievements
    E.report(fact("load")); E.reportAll({fact("load")}); E.listen(function() error("never") end)
    check(E.markAnnounced("whowho.thanks")==false,"markAnnounced before init")
    check(E.state("whowho.thanks")=="locked","state before init")
    E.report(nil); E.reportAll(nil); E.reportAll("x")
end

-- Once rules, end to end: the matching kind earns its row only, once.
local KIND={["whowho.test-banner"]="testBanner",["whowho.test-sound"]="testSound",
    ["whowho.true-colors"]="palette",["blacklist.forgive"]="blacklistRemoved"}
do
    local _,E,saved,ctl,_,got=boot()
    listen(E,got)
    for id,kind in pairs(KIND) do
        local before,t=#got,ctl.time
        E.report(fact(kind))
        check(#got==before+1 and got[#got]==id,kind.." earns "..id)
        check(saved.regions[3].earned[id].at==t and saved.regions[3].earned[id].announced==false,id.." row")
        ctl.time=ctl.time+1; E.report(fact(kind))
        check(#got==before+1 and saved.regions[3].earned[id].at==t,"duplicate "..kind.." changes nothing")
        check(E.state(id)=="earned","state of "..id)
    end
    -- load is shared by two rows: A New Chapter for everyone, Thanks for a veteran.
    local before=#got
    E.report(fact("load"))
    check(#got==before+2 and got[before+1]=="whowho.new-chapter" and got[before+2]=="whowho.thanks","load earns both rows")
    check(E.state("whowho.new-chapter")=="earned" and E.state("whowho.thanks")=="earned","state of both load rows")
    check(#got==6,"six once rows, six emits")
    check(next(saved.regions[3].keys)==nil,"target 1 saves no key set")
end

-- Roster rules through report, with the real address book store.
do
    local _,E,saved,_,store,got,s=boot()
    listen(E,got)
    E.report(fact("roster",{store=store}))
    check(#got==0,"empty book earns nothing")
    friend(store,{role="TANK",class="MAGE"})
    E.report(fact("roster",{store=store}))
    check(list(got)=="class.mage,friend.hello-stranger,friend.tank","one friend: class, count and role in catalog order, got "..list(got))
    check(E.state("friend.booked-solid")=="progress","friends progress")
    local _,n,target=E.state("friend.booked-solid")
    check(n==1 and target==25,"progress 1 of 25")
    blocked(store)
    E.report(fact("roster",{store=store}))
    check(got[#got]=="blacklist.taking-names" and #got==4,"first Blacklist entry")
    E.report(fact("roster",{store=store}))
    check(#got==4,"duplicate roster fact: one unlock, one emit")
    friend(store,{role="HEALER",class="PRIEST"}); friend(store,{role="DAMAGER",class="ROGUE"})
    E.report(fact("roster",{store=store}))
    check(list({unpack(got,5)})=="class.rogue,class.priest,friend.healer,friend.dps,friend.trinity","next unlocks in catalog order, got "..list({unpack(got,5)}))
    check(not saved.regions[3].earned["friend.booked-solid"] and not saved.regions[3].earned["class.reunion"],"booked solid and reunion wait")
    local _,reunion,rt=E.state("class.reunion")
    check(reunion==3 and rt==9,"class reunion progress 3 of 9")
    for _,class in ipairs({"PALADIN","SHAMAN","WARRIOR","DRUID","WARLOCK"}) do friend(store,{class=class}) end
    E.report(fact("roster",{store=store}))
    check(not saved.regions[3].earned["class.reunion"],"8 classes are not a reunion")
    friend(store,{class="HUNTER"})
    E.report(fact("roster",{store=store}))
    check(saved.regions[3].earned["class.reunion"] and got[#got]=="class.reunion","9 classes: reunion")
    for _=1,16 do friend(store) end
    E.report(fact("roster",{store=store}))
    check(saved.regions[3].earned["friend.booked-solid"],"25 friends: booked solid")
    for i=1,9 do blocked(store) end
    E.report(fact("roster",{store=store}))
    check(saved.regions[3].earned["blacklist.little-black-book"],"10 entries: little black book")
    -- Facts of another kind and unreadable stores change nothing.
    local n=#got
    E.report(fact("roster")); E.report(fact("roster",{store={}})); E.report(fact("roster",{store=store,region=4}))
    local heard,stop=hear(s)
    E.report(fact("roster",{store={eachActive=function() error("boom") end}}))
    stop()
    check(#heard==1 and tostring(heard[1]):find("boom",1,true),"a throwing store read is reported once")
    check(#got==n,"unreadable roster facts change nothing")
    local p2,E2=boot()
    local R=p2.AchievementRules
    local summarize,calls=R.summarize,0
    R.summarize=function(...) calls=calls+1 return summarize(...) end
    E2.report(fact("roster",{store={}}))
    R.summarize=summarize
    check(calls==1,"an unreadable roster is summarized once per fact, not per rule")
end

-- A measure can go down; an unlock never does.
do
    local _,E,saved,_,_,got=boot()
    listen(E,got)
    local records={}
    for i=1,3 do records[i]={region=3,membership="friend",identityState="resolved",fullName="Fake"..i.." Name"} end
    local fake={eachActive=function(_,fn) for _,r in ipairs(records) do fn(r) end return true end}
    E.report(fact("roster",{store=fake}))
    local s,n,t=E.state("friend.booked-solid")
    check(s=="progress" and n==3 and t==25 and E.state("friend.hello-stranger")=="earned","three fake friends")
    records={}
    E.report(fact("roster",{store=fake}))
    check(E.state("friend.booked-solid")=="locked" and E.state("friend.hello-stranger")=="earned","progress falls, the unlock stays")
    check(saved.regions[3].earned["friend.hello-stranger"]~=nil and #got==1,"unlock kept, one emit")
end

-- Encounter rules: again and zones, personal and guild apart.
do
    local _,E,saved,_,_,got=boot()
    listen(E,got)
    E.report(fact("encounter",{again=false,zone="Elwynn Forest",near=true}))
    check(#got==0,"first meeting, one zone: nothing earned yet")
    E.report(fact("encounter",{again=true,guild=true}))
    check(list(got)=="blacklist.guild-remembers","guild again credits only the guild entry")
    E.report(fact("encounter",{again=true}))
    check(list(got)=="blacklist.guild-remembers,blacklist.not-you-again","personal again credits only the personal entry")
    E.report(fact("encounter",{again=true})); E.report(fact("encounter",{again=true,guild=true}))
    check(#got==2,"repeat meetings emit nothing")
    for i,zone in ipairs({"Durotar","Tirisfal","Barrens","Durotar","Ashenvale","Elwynn Forest"}) do
        E.report(fact("encounter",{zone=zone,near=true}))
        check(#got==2 or i>=5,"personal zones not enough at report "..i)
    end
    check(E.state("blacklist.everywhere")=="earned" and got[#got]=="blacklist.everywhere","five distinct personal zones earn They're Everywhere")
    check(saved.regions[3].keys["blacklist.everywhere"].Ashenvale==true,"the zones are saved as a key set")
    check(E.state("blacklist.most-wanted")=="locked","guild zones are separate: none yet")
    for _,zone in ipairs({"A","B","C","D"}) do E.report(fact("encounter",{zone=zone,near=true,guild=true})) end
    local gs,gn,gt=E.state("blacklist.most-wanted")
    check(gs=="progress" and gn==4 and gt==5,"guild progress 4 of 5, read from the saved key set")
    E.report(fact("encounter",{zone="E",guild=true}))
    E.report(fact("encounter",{zone="",near=true,guild=true}))
    E.report(fact("encounter",{near=true,guild=true}))
    check(E.state("blacklist.most-wanted")=="progress","roster-only, empty and missing zones give no key")
    E.report(fact("encounter",{zone="E",near=true,guild=true}))
    check(E.state("blacklist.most-wanted")=="earned" and got[#got]=="blacklist.most-wanted","fifth guild zone earns Most Wanted")
    local count=0
    for _ in pairs(saved.regions[3].keys["blacklist.most-wanted"]) do count=count+1 end
    E.report(fact("encounter",{zone="F",near=true,guild=true}))
    local after=0
    for _ in pairs(saved.regions[3].keys["blacklist.most-wanted"]) do after=after+1 end
    check(count==5 and after==5,"the key set never grows past the target")
end

-- Pending rows are never evaluated, whatever the facts.
do
    local _,E,saved,_,store,got=boot()
    listen(E,got)
    friend(store,{role="TANK"}); blocked(store)
    for kind,extra in pairs({load={},roster={store=store},encounter={again=true,zone="Z",near=true},palette={},
        testBanner={},testSound={},blacklistRemoved={}}) do E.report(fact(kind,extra)) end
    for _,id in ipairs({"friend.small-world","friend.fellowship","friend.around-azeroth","friend.what-are-the-odds",
        "blacklist.nothing-personal","blacklist.complicated","blacklist.fool-me-twice"}) do
        check(saved.regions[3].earned[id]==nil and E.state(id)=="locked","pending "..id.." stays locked")
    end
    check(E.state("no.such.id")=="locked" and E.state(nil)=="locked","unknown ids are locked")
end

-- Order: catalog order within a fact, report order across facts.
do
    local _,E,_,_,store,got=boot()
    listen(E,got)
    friend(store,{role="TANK",class="MAGE"}); blocked(store)
    E.reportAll({fact("testSound"),fact("roster",{store=store}),fact("load")})
    check(list(got)=="whowho.test-sound,class.mage,friend.hello-stranger,friend.tank,blacklist.taking-names,whowho.new-chapter,whowho.thanks",
        "report order across facts, catalog order within one, got "..list(got))
end

-- Reentrancy: a report made by the listener is applied at once and emitted after the current ids, in order.
do
    local _,E,saved,_,_,got=boot()
    local depth,deepest=0,0
    E.listen(function(id)
        depth=depth+1; deepest=math.max(deepest,depth)
        got[#got+1]=id
        if id=="whowho.new-chapter" then
            E.report(fact("testBanner"))
            check(saved.regions[3].earned["whowho.test-banner"]~=nil,"the nested report applied at once")
            check(#got==1,"the nested report did not emit inside the listener")
        end
        depth=depth-1
    end)
    E.reportAll({fact("load"),fact("testSound")})
    check(list(got)=="whowho.new-chapter,whowho.thanks,whowho.test-sound,whowho.test-banner","nested ids follow the current ones, got "..list(got))
    check(deepest==1,"the listener is never nested")
    E.report(fact("palette"))
    check(#got==5,"the engine keeps working")
end

-- listen and init are refused while the emit loop runs; the loop goes on with the same listener.
do
    local _,E,saved,_,_,got=boot()
    local refused,passed={},{version=1,regions={}}
    local other=function() error("replacement listener must not run") end
    E.listen(function(id)
        got[#got+1]=id
        refused[#refused+1]=E.listen(other)
        refused[#refused+1]=E.init{saved=passed,region=3,regionNow=function() return 3 end,now=function() return 1 end}
    end)
    E.reportAll({fact("load"),fact("testSound")})
    check(list(got)=="whowho.new-chapter,whowho.thanks,whowho.test-sound","the running loop delivers every id to its own listener")
    check(#refused==6 and refused[1]==false and refused[3]==false,"listen is refused from the listener")
    check(refused[2]==passed and refused[4]==passed,"init from the listener gives back the table it was passed, never false")
    check(next(passed.regions)==nil and passed.version==1,"the table passed to a refused init is untouched")
    E.report(fact("palette"))
    check(got[#got]=="whowho.true-colors" and saved.regions[3].earned["whowho.true-colors"],"the engine still works on the same save")
    check(E.listen(function() end)==true,"listen works again outside the loop")
end

-- A refused init with no table to keep gives back nil and does not throw.
do
    local _,E,_,_,_,got=boot()
    local bare={}
    E.listen(function(id)
        got[#got+1]=id
        bare[#bare+1]={pcall(E.init,nil)}
        bare[#bare+1]={pcall(E.init,5)}
    end)
    E.report(fact("load"))
    check(#bare==4 and bare[1][1]==true and bare[1][2]==nil and bare[2][1]==true and bare[2][2]==nil and bare[3][1]==true and bare[4][2]==nil,
        "a refused init without options returns nil and does not throw")
end

-- init rebinds everything: a later init with an unusable save leaves the engine off.
do
    local _,E,saved,_,store,got=boot()
    listen(E,got)
    friend(store)
    E.report(fact("roster",{store=store}))
    check(E.state("friend.booked-solid")=="progress","progress before the second init")
    local bad={version=2,regions={}}
    local out=E.init{saved=bad,region=3,regionNow=function() return 3 end,now=function() return 1 end}
    check(out==bad,"second init returns the unusable table")
    E.report(fact("testSound"))
    check(saved.regions[3].earned["whowho.test-sound"]==nil,"no writes through the first store")
    check(E.state("whowho.thanks")=="locked" and not E.markAnnounced("whowho.thanks"),"state and markAnnounced are off")
    local later={}
    E.listen(function(id) later[#later+1]=id end)
    check(#later==0 and #got==1,"listen replays nothing")
    -- A good second init forgets the previous progress.
    local fresh={version=1,regions={}}
    check(E.init{saved=fresh,region=3,regionNow=function() return 3 end,now=function() return 1 end}==fresh,"good init returns its table")
    check(E.state("friend.booked-solid")=="locked","init resets in-memory progress")
end

-- listen refuses a non-function and keeps the listener it has.
do
    local _,E,_,_,_,got=boot()
    listen(E,got)
    check(E.listen("x")==false and E.listen(nil)==false and E.listen({})==false,"listen refuses a non-function")
    E.report(fact("load"))
    check(list(got)=="whowho.new-chapter,whowho.thanks","the earlier listener still gets the next id")
end

-- An init without a usable clock or region read leaves the engine off, whatever the save holds.
do
    for _,missing in ipairs({"regionNow","now"}) do
        local _,E=boot()
        local saved={version=1,regions={[3]={earned={["whowho.thanks"]={at=5,announced=false}},keys={}}}}
        local options={saved=saved,region=3,regionNow=function() return 3 end,now=function() return 1 end}
        options[missing]="not a function"
        check(E.init(options)==saved,"init without "..missing.." returns the table")
        local got={}
        E.listen(function(id) got[#got+1]=id end)
        check(#got==0 and not E.markAnnounced("whowho.thanks") and E.state("whowho.thanks")=="locked","init with a bad "..missing.." is off")
    end
end

-- The clock and the region are read once per report, however many facts it holds.
do
    local _,E,saved=boot()
    local regionReads,clockReads=0,0
    E.init{saved=saved,region=3,regionNow=function() regionReads=regionReads+1 return 3 end,
        now=function() clockReads=clockReads+1 return 2000+clockReads end}
    E.reportAll({fact("load"),fact("testSound"),fact("palette")})
    check(regionReads==1 and clockReads==1,"one region read and one clock read per report")
    local e=saved.regions[3].earned
    check(e["whowho.thanks"].at==2001 and e["whowho.test-sound"].at==2001 and e["whowho.true-colors"].at==2001,"every fact of a report shares one time")
end

-- Errors never reach the caller and never stop later reports.
do
    local p,E,saved,ctl,store,got,s=boot()
    listen(E,got)
    -- Every failure below is deliberate and reported; the handler is the standard one again after the block.
    local heard,stop=hear(s)
    local function quiet(f,...) check(pcall(f,...),"report threw") end
    ctl.time=nil; quiet(E.report,fact("load"))
    ctl.time=0/0; quiet(E.report,fact("load"))
    ctl.time=-5; quiet(E.report,fact("load"))
    ctl.time=1.5; quiet(E.report,fact("load"))
    ctl.time="now"; quiet(E.report,fact("load"))
    quiet(E.report,fact("encounter",{zone="Elwynn Forest",near=true}))
    check(#got==0 and next(saved.regions)==nil,"unreadable time drops the facts, key sets included")
    ctl.time=1000
    local realRegion=ctl.region
    ctl.region=nil; quiet(E.report,fact("load"))
    check(#got==0,"unreadable region drops the facts")
    ctl.region=realRegion
    quiet(E.report,nil); quiet(E.report,"x"); quiet(E.report,{}); quiet(E.report,{kind=7}); quiet(E.reportAll,{1,"x",false})
    check(#got==0,"malformed facts earn nothing")
    quiet(E.reportAll,{"x",fact("load")})
    check(list(got)=="whowho.new-chapter,whowho.thanks","one bad fact does not drop the rest")
    -- A fact that throws inside apply (a rule removed under the index) skips only that fact.
    local R0=p.AchievementRules
    local once=R0.rules.once
    R0.rules.once=nil
    quiet(E.reportAll,{fact("testBanner"),fact("encounter",{again=true,guild=true})})
    R0.rules.once=once
    check(saved.regions[3].earned["blacklist.guild-remembers"] and not saved.regions[3].earned["whowho.test-banner"],"a throwing fact does not drop the next fact")
    -- Earned rows are not evaluated again.
    local calls,onceKey=0,once.key
    once.key=function(...) calls=calls+1 return onceKey(...) end
    quiet(E.report,fact("testSound")); quiet(E.report,fact("testSound"))
    once.key=onceKey
    check(calls==1,"an earned row is not matched again")
    -- A throwing clock or region read.
    local p2,Ex,saved2,_,_,got2,s2=boot()
    local heard2,stop2=hear(s2)
    local fail=true
    Ex.init{saved=saved2,region=3,regionNow=function() if fail then error("region") end return 3 end,now=function() return 5 end}
    listen(Ex,got2)
    quiet(Ex.report,fact("load")); check(#got2==0,"throwing regionNow drops the fact")
    fail=false; quiet(Ex.report,fact("load")); check(list(got2)=="whowho.new-chapter,whowho.thanks","engine works after a throwing regionNow")
    local failNow=true
    Ex.init{saved=saved2,region=3,regionNow=function() return 3 end,now=function() if failNow then error("now") end return 6 end}
    listen(Ex,got2)
    quiet(Ex.report,fact("palette")); check(not saved2.regions[3].earned["whowho.true-colors"],"throwing now drops the fact")
    failNow=false; quiet(Ex.report,fact("palette")); check(saved2.regions[3].earned["whowho.true-colors"].at==6,"engine works after a throwing now")
    stop2()
    check(exactly(heard2,{": region",": now"}),"the throwing clock and region reads are each reported once")
    -- A throwing matcher skips its row only.
    local R=p.AchievementRules
    local onceKey=R.rules.once.key
    R.rules.once.key=function(f,entry) if entry.id=="whowho.test-banner" then error("matcher") end return "once" end
    quiet(E.reportAll,{fact("testBanner"),fact("testSound")})
    check(not saved.regions[3].earned["whowho.test-banner"] and saved.regions[3].earned["whowho.test-sound"],"a throwing key rule skips that row only")
    R.rules.once.key=onceKey
    -- One throwing key rule does not stop the other rules of the same fact.
    local againKey=R.rules.metAgain.key
    R.rules.metAgain.key=function() error("matcher") end
    for _,zone in ipairs({"Z1","Z2","Z3","Z4","Z5"}) do quiet(E.report,fact("encounter",{again=true,zone=zone,near=true})) end
    R.rules.metAgain.key=againKey
    check(saved.regions[3].earned["blacklist.everywhere"] and not saved.regions[3].earned["blacklist.not-you-again"],"a throwing again rule does not stop the zone rule")
    local measure=R.rules.friendCount.measure
    R.rules.friendCount.measure=function() error("measure") end
    friend(store,{role="TANK"})
    quiet(E.report,fact("roster",{store=store}))
    check(not saved.regions[3].earned["friend.hello-stranger"] and saved.regions[3].earned["friend.tank"],"a throwing measure skips that row, others earn")
    R.rules.friendCount.measure=measure
    quiet(E.report,fact("roster",{store=store}))
    check(saved.regions[3].earned["friend.hello-stranger"],"the rule works again")
    -- A throwing listener loses only its own call.
    local seen,live={},false
    E.listen(function(id) if live then seen[#seen+1]=id end error("listener "..id) end)
    live=true
    quiet(E.reportAll,{fact("testBanner"),fact("blacklistRemoved")})
    check(list(seen)=="whowho.test-banner,blacklist.forgive","each id still reaches a throwing listener")
    quiet(E.report,fact("palette"))
    check(list(seen)=="whowho.test-banner,blacklist.forgive,whowho.true-colors","the emit loop survives a throwing listener")
    stop()
    local ids={"whowho.new-chapter","whowho.thanks","whowho.test-sound","friend.hello-stranger","friend.tank","blacklist.guild-remembers",
        "blacklist.everywhere","whowho.test-banner","blacklist.forgive","whowho.true-colors"}
    local expected={"attempt to index a number value (local 'fact')","attempt to index a boolean value (local 'fact')","attempt to index a nil value (local 'rule')",
        ": matcher",": matcher",": matcher",": measure",": measure"}
    for _,id in ipairs(ids) do expected[#expected+1]=": listener "..id end
    check(exactly(heard,expected),"the block reported exactly its 18 deliberate failures, in order ("..#heard..")")
    local replayed=0
    E.listen(function() replayed=replayed+1 end)
    check(replayed>=3,"a new listener works after a throwing one")
end

-- Region: a change or a nil region drops facts; init with no usable region leaves the engine off.
do
    local _,E,saved,ctl,_,got=boot()
    listen(E,got)
    ctl.region=4; E.report(fact("load")); E.report(fact("load",{region=4}))
    check(#got==0 and next(saved.regions)==nil,"region changed: dropped")
    ctl.region=3; E.report(fact("load",{region=4})); E.report({kind="load"})
    check(#got==0,"fact of another region dropped")
    E.report(fact("load"))
    check(list(got)=="whowho.new-chapter,whowho.thanks","back in region 3 the engine works")
    for _,bad in ipairs({0,-1,1.5,"3",true,0/0,math.huge}) do
        local _,Eo,so,_,_,go=boot(nil,bad)
        listen(Eo,go)
        Eo.report(fact("load",{region=bad}))
        Eo.report(fact("load"))
        check(#go==0 and next(so.regions)==nil and Eo.state("whowho.thanks")=="locked" and not Eo.markAnnounced("whowho.thanks"),
            "region "..tostring(bad).." leaves the engine off")
    end
    -- An engine that is off never reads the region or the clock.
    for label,input in pairs({region0={version=1,regions={}},bucket={version=1,regions={[3]="junk"}}}) do
        local reads=0
        local p0,E0=boot(nil)
        E0.init{saved=input,region=label=="region0" and 0 or 3,regionNow=function() reads=reads+1 return 3 end,now=function() reads=reads+1 return 5 end}
        E0.report({kind="load",region=3}); E0.report({kind="load",region=0})
        check(reads==0,"an engine that is off reads neither region nor clock ("..label..")")
    end
    local _,En,sn=boot(nil,nil)
    local o=En.init{saved=nil,region=nil,regionNow=function() return 3 end,now=function() return 1 end}
    check(type(o)=="table" and o.version==1,"nil region still returns a table to keep")
    En.report(fact("load")); check(next(o.regions)==nil,"nil region: engine off")
    local keep={version=1,regions={}}
    check(En.init{saved=keep,region=0,regionNow=function() return 0 end,now=function() return 1 end}==keep,"off engine returns the table it was given")
    check(En.init()==nil and En.init("x")==nil,"init without options returns nothing")
    En.report(fact("load"))
    check(next(keep.regions)==nil,"no options: engine off")
    check(En.init{saved=keep,region=3,now=function() return 1 end}==keep,"missing regionNow still returns the table")
    En.report(fact("load")); check(next(keep.regions)==nil,"missing regionNow: engine off")
    check(En.init{saved=keep,region=3,regionNow=function() return 3 end}==keep,"missing now still returns the table")
    En.report(fact("load")); check(next(keep.regions)==nil,"missing now: engine off")
end

-- Unusable saves: the original is returned untouched and the engine stays off.
do
    for label,input in pairs({v2={version=2,regions={[3]={earned={},keys={}}}},types={version=1,regions="x"},
        bucket={version=1,regions={[3]="junk"}},earned={version=1,regions={[3]={earned="x",keys={}}}},
        keys={version=1,regions={[3]={earned={},keys=7}}}}) do
        local before=deepCopy(input)
        local _,E,out,_,_,got=boot(input)
        listen(E,got)
        E.report(fact("load")); E.report(fact("palette"))
        check(out==input and #got==0 and E.state("whowho.thanks")=="locked","unusable save "..label.." kept, engine off")
        local function same(a,b)
            if type(a)~="table" or type(b)~="table" then return a==b end
            for k,v in pairs(a) do if not same(v,b[k]) then return false end end
            for k in pairs(b) do if a[k]==nil then return false end end
            return true
        end
        -- A readable save with a bad bucket may gain the one veteran flag; the others stay as they were.
        if label~="v2" and label~="types" then
            check(input.veteran==true,"unusable save "..label.." still records the veteran flag")
            input.veteran=nil
        end
        check(same(input,before),"unusable save "..label.." untouched")
    end
    -- Another region of a valid save is unaffected by a bad bucket elsewhere.
    local mixed={version=1,regions={[5]="junk"}}
    local _,E,out,_,_,got=boot(mixed)
    listen(E,got); E.report(fact("load"))
    check(list(got)=="whowho.new-chapter,whowho.thanks" and mixed.regions[5]=="junk" and mixed.regions[3]~=nil,"a bad bucket elsewhere does not matter")
end

-- Persist before announce, markAnnounced, reload.
do
    local _,E,saved,_,_,got=boot()
    local atCall={}
    E.listen(function(id)
        local row=saved.regions[3].earned[id]
        atCall[#atCall+1]=type(row)=="table" and row.announced==false and row.at==1000
        got[#got+1]=id
    end)
    E.reportAll({fact("load"),fact("palette"),fact("testBanner")})
    check(#atCall==4 and atCall[1] and atCall[2] and atCall[3] and atCall[4],"the listener sees the unlock saved with announced=false")
    check(E.markAnnounced("whowho.thanks")==true and saved.regions[3].earned["whowho.thanks"].announced==true,"markAnnounced persists")
    check(E.markAnnounced("friend.tank")==false and E.markAnnounced("nope")==false,"markAnnounced on an unearned id")
    local plain=function(v,seen)
        local function walk(x)
            if type(x)=="function" or type(x)=="userdata" then return false end
            if type(x)~="table" then return true end
            if getmetatable(x) then return false end
            for k,y in pairs(x) do if not walk(y) then return false end end
            return true
        end
        return walk(v)
    end
    check(plain(saved),"the saved table holds plain values only")
    -- Reload.
    local copy,spare=deepCopy(saved),deepCopy(saved)
    local _,E2,out,_,_,got2=boot(copy)
    check(out==copy,"the reloaded table is kept")
    listen(E2,got2)
    check(list(got2)=="whowho.new-chapter,whowho.test-banner,whowho.true-colors","unannounced ids are emitted again in catalog order, the announced one not, got "..list(got2))
    check(E2.state("whowho.thanks")=="earned" and select(2,E2.state("whowho.thanks"))==1000,"state keeps the unlock time")
    E2.reportAll({fact("load"),fact("palette"),fact("testBanner")})
    check(#got2==3,"the same facts after a reload emit nothing new")
    E2.markAnnounced("whowho.new-chapter"); E2.markAnnounced("whowho.test-banner"); E2.markAnnounced("whowho.true-colors")
    local _,E3,_,_,_,got3=boot(spare)
    listen(E3,got3)
    check(#got3==3,"a copy taken before the marks still replays them")
    local _,E4,_,_,_,got4=boot(deepCopy(copy))
    listen(E4,got4)
    check(#got4==0,"after the marks nothing is emitted on reload")
end

-- A listener registered late gets each waiting id once, in catalog order.
do
    local _,E,saved,_,_,got=boot()
    E.reportAll({fact("palette"),fact("load"),fact("testBanner")})
    check(#got==0,"no listener: nothing delivered")
    listen(E,got)
    check(list(got)=="whowho.new-chapter,whowho.thanks,whowho.test-banner,whowho.true-colors","late listener: each id once, catalog order, got "..list(got))
    E.report(fact("load")); E.report(fact("palette"))
    check(#got==4,"nothing arrives twice")
    local again={}
    listen(E,again)
    check(#again==4,"a second listener replays the unannounced ids in its turn")
    E.markAnnounced("whowho.thanks"); E.markAnnounced("whowho.new-chapter")
    local third={}
    listen(E,third)
    check(list(third)=="whowho.test-banner,whowho.true-colors","announced ids are not replayed")
    E.init{saved=saved,region=3,regionNow=function() return 3 end,now=function() return 1 end}
    E.report(fact("testSound"))
    check(saved.regions[3].earned["whowho.test-sound"]~=nil and #third==2,"init drops the old listener")
end

-- A non-table earned[id] blocks that id only.
do
    local saved={version=1,regions={[3]={earned={["whowho.thanks"]=true,["friend.hello-stranger"]="x"},keys={}}}}
    local _,E,_,_,store,got=boot(saved)
    listen(E,got)
    friend(store,{role="TANK",class="MAGE"})
    E.reportAll({fact("load"),fact("roster",{store=store})})
    check(list(got)=="whowho.new-chapter,class.mage,friend.tank","the blocked ids are skipped and the others earn, got "..list(got))
    check(saved.regions[3].earned["whowho.thanks"]==true and saved.regions[3].earned["friend.hello-stranger"]=="x","the unreadable rows are kept")
    local s,at=E.state("whowho.thanks")
    check(s=="earned" and at==nil and not E.markAnnounced("whowho.thanks"),"an unreadable row is earned, without a time, and cannot be marked")
end

-- State: locked, progress, earned.
do
    local _,E,_,ctl,store=boot()
    check(E.state("class.reunion")=="locked","fresh state locked")
    friend(store,{class="MAGE"})
    E.report(fact("roster",{store=store}))
    local s,n,t=E.state("class.reunion")
    check(s=="progress" and n==1 and t==9,"progress 1 of 9")
    ctl.time=2222
    E.report(fact("testBanner"))
    local es,at=E.state("whowho.test-banner")
    check(es=="earned" and at==2222,"earned with its time")
    check(select("#",E.state("class.mage"))==2,"earned state has two values")
end

-- Thanks is for veterans: a hidden row is never evaluated, emitted or counted.
do
    local P0,E,saved,_,_,got=boot(nil,nil,false)
    listen(E,got)
    E.report(fact("load"))
    check(list(got)=="whowho.new-chapter" and saved.regions[3].earned["whowho.thanks"]==nil,"a non-veteran earns A New Chapter, not Thanks")
    check(saved.veteran==false and E.hidden("whowho.thanks")==true and E.state("whowho.thanks")=="locked","flag false, row hidden, locked")
    check(E.hidden("whowho.test-banner")==false and E.hidden("no.such.id")==false,"other rows and unknown ids are not hidden")
    local visible=0
    for _,row in ipairs(P0.AchievementCatalog.list) do if not E.hidden(row.id) then visible=visible+1 end end
    check(visible==#P0.AchievementCatalog.list-1,"one row less to count for a non-veteran")
    local _,Ev,sv,_,_,gv=boot(nil,nil,true)
    listen(Ev,gv)
    Ev.report(fact("load"))
    check(list(gv)=="whowho.new-chapter,whowho.thanks" and sv.veteran==true and Ev.hidden("whowho.thanks")==false,"a veteran earns Thanks")
    -- The first guess stands: a later boot that would guess otherwise changes nothing.
    local _,E2,_,_,_,g2=boot(saved,nil,true)
    listen(E2,g2)
    E2.report(fact("load"))
    check(list(g2)=="whowho.new-chapter" and saved.regions[3].earned["whowho.thanks"]==nil and saved.veteran==false and E2.hidden("whowho.thanks"),"a recorded false flag is not re-guessed")
    local _,E3,s3=boot(sv,nil,false)
    E3.report(fact("load"))
    check(s3.veteran==true and not E3.hidden("whowho.thanks") and E3.state("whowho.thanks")=="earned","a recorded true flag stays")
    -- An rc tester's save without the flag but with Thanks earned is a veteran.
    local rc={version=1,regions={[3]={earned={["whowho.thanks"]={at=5,announced=true}},keys={}}}}
    local _,E4,s4=boot(rc,nil,false)
    check(s4.veteran==true and E4.state("whowho.thanks")=="earned" and not E4.hidden("whowho.thanks"),"earned Thanks keeps the veteran")
    -- A save with a flag of the wrong type is judged again.
    local _,E5,s5=boot({version=1,regions={},veteran="x"},nil,true)
    check(s5.veteran==true and not E5.hidden("whowho.thanks"),"a non-boolean flag is replaced")
end

-- Swallowed failures leave lastError with their site and report the error itself; the other facts still apply.
do
    local p,E,_,ctl,store,got,s=boot()
    listen(E,got)
    -- The errors heard since the last call all contain text (n of them when n is given); the list is emptied.
    local heard,stop=hear(s)
    local function told(text,n,msg)
        local all=#heard>=1 and (n==nil or #heard==n)
        for _,err in ipairs(heard) do all=all and tostring(err):find(text,1,true)~=nil end
        check(all,msg or ("the failure is reported: "..text.." ("..#heard..")"))
        for i=#heard,1,-1 do heard[i]=nil end
    end
    check(E.lastError==nil,"no error, no lastError")
    E.report(fact("testBanner"))
    check(E.lastError==nil and #got==1,"a clean report leaves lastError nil")
    local rules=p.AchievementRules
    rules.rules.metAgain.key=function() error("key boom") end
    E.reportAll({fact("encounter",{again=true}),fact("testSound")})
    check(E.lastError and E.lastError:find("^key: ") and E.lastError:find("key boom"),"key site, got "..tostring(E.lastError))
    told("key boom")
    check(#got==2 and got[2]=="whowho.test-sound","a throwing rule skips only its row")
    rules.rules.friendCount.measure=function() error("measure boom") end
    E.reportAll({fact("roster",{store=store}),fact("palette")})
    check(E.lastError:find("^measure: ") and E.lastError:find("measure boom"),"measure site, got "..tostring(E.lastError))
    told("measure boom")
    check(#got==3 and got[3]=="whowho.true-colors","a throwing measure skips only its row")
    local summarize=rules.summarize
    rules.summarize=function() error("apply boom") end
    E.reportAll({fact("roster",{store=store}),fact("blacklistRemoved")})
    check(E.lastError:find("^apply: ") and E.lastError:find("apply boom"),"apply site, got "..tostring(E.lastError))
    told("apply boom")
    check(#got==4 and got[4]=="blacklist.forgive","a throwing apply skips only its fact")
    rules.summarize=summarize
    E.listen(function(id) got[#got+1]=id; error("listener boom") end)
    local before=#got
    E.reportAll({fact("load")})
    check(E.lastError:find("^listener: ") and E.lastError:find("listener boom"),"listener site, got "..tostring(E.lastError))
    told("listener boom")
    check(#got>=before+2,"a throwing listener does not stop the queue")
    local validTime=p.AchievementStore.validTime
    p.AchievementStore.validTime=function() error("report boom") end
    E.reportAll({fact("load")})
    check(E.lastError:find("^report: ") and E.lastError:find("report boom"),"report site, got "..tostring(E.lastError))
    told("report boom",1)
    p.AchievementStore.validTime=validTime
    ctl.time=ctl.time+1
    E.report(fact("friendGroup"))
    check(got[#got]=="friend.fellowship","engine keeps working after a report failure")
    E.fail("x",string.rep("a",500))
    check(#E.lastError==#"x: "+200,"lastError is capped to the site plus 200 characters")
    check(#heard==1 and heard[1]==string.rep("a",500),"the error handler gets the error itself, not the shortened text")
    stop()
end

-- A failing listener whose error cannot be turned into plain text (tostring throws, tostring answers a table, a hidden value): the engine
-- does not raise, lastError says so, the handler gets the value as it is and once, and the next fact is delivered.
for _,case in ipairs({"tostring throws","tostring answers a table","hidden value"}) do
    local p,E,_,_,_,got,s=boot()
    local seen={}
    s.errorHandler=function(err) seen[#seen+1]=err end
    local value
    if case=="tostring throws" then value=setmetatable({},{__tostring=function() error("no text",0) end})
    elseif case=="tostring answers a table" then
        -- Lua 5.1's tostring hands back whatever __tostring returns; Fengari's raises, so the client's behavior is stood in for.
        value={}
        local realToString=s.env.tostring
        s.env.tostring=function(v) if rawequal(v,value) then return {} end return realToString(v) end
    else value=s.secret end
    local armed=true
    E.listen(function(id) got[#got+1]=id; if armed then error(value,0) end end)
    check(pcall(E.report,fact("testSound")),case..": a listener error with no text is not raised out of the engine")
    check(#seen==1 and rawequal(seen[1],value),case..": the handler gets the value unchanged, once")
    check(E.lastError=="listener: (unreadable error)",case..": lastError says so")
    armed=false
    E.report(fact("palette"))
    check(got[#got]=="whowho.true-colors",case..": the next fact is delivered: the engine is not left emitting")
    s.env.tostring=nil
end

print(string.format("RESULT achievement-engine %d passed 0 failed",count))
