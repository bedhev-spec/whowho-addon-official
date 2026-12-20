-- Group store: open and validate, members, instances, groups, PvP groups, trim, clear, and the boot open.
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
    for k,v in pairs(a) do if not same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function size(set) local n=0; for _ in pairs(set) do n=n+1 end; return n end

local DAY=86400
local p,sim=H.fresh(root,nil,nil,{region=3,time=100})
local Store=p.GroupStore
check(Store~=nil,"the module loads")

local function member(guid,extra)
    local info={guid=guid or "Player-1",name="Alice Test"}
    for k,v in pairs(extra or {}) do info[k]=v end
    return info
end
local function fresh(options)
    local saved,store=Store.open(nil,options)
    return saved,store
end

-- Open: no table makes a new one and the store becomes the active one.
do
    local saved,store=Store.open(nil)
    check(saved.version==1 and next(saved.regions)==nil and store and Store.active==store,"nil gives a new table and an active store")
    local old={version=1,regions={[3]={players={},groups={}}}}
    local kept,s2=Store.open(old)
    check(kept==old and s2 and Store.active==s2 and s2.usable(3) and s2.usable(4),"a valid table is kept as is")
    check(not s2.usable(0) and not s2.usable("3") and not s2.usable(nil),"a region must be a positive integer")
end

-- Open: an unreadable table turns the feature off and is left as it is.
do
    local function untouched(input,label)
        Store.open(nil)
        local before=deepCopy(input)
        local out,store=Store.open(input)
        check(out==input and store==nil and same(input,before) and Store.active==nil,label.." kept untouched, feature off")
    end
    untouched({version=2,regions={[3]={players={},groups={}}}},"version 2")
    untouched({version=1},"missing regions")
    untouched({version=1,regions="x"},"regions a string")
    untouched({version="1",regions={}},"version a string")
    untouched({regions={}},"missing version")
    untouched({},"empty table")
    untouched("junk","a string")
    untouched(7,"a number")
    local saved,store=Store.open({version=1,regions={[3]="junk",[4]={players="x"},[5]={groups=7}}})
    check(store and not store.usable(3) and not store.usable(4) and not store.usable(5) and store.usable(6),"unreadable buckets are unusable, others are fine")
    check(store.noteMember(3,member(),100,"2026-12-01")==nil and store.noteMember(4,member(),100,"2026-12-01")==nil
        and store.beginGroup(5,{kind="party",place="Westfall"},100)==nil,"nothing is written into an unreadable bucket")
    check(saved.regions[3]=="junk" and saved.regions[4].players=="x" and saved.regions[5].groups==7,"unreadable buckets stay as they are")
end

-- playerCount: unknown or invalid regions count 0; junk rows are skipped.
do
    local saved,store=fresh()
    check(store.playerCount(9)==0,"an unknown region counts 0 players")
    for _,bad in ipairs({0,-1,1.5,"3",true}) do check(store.playerCount(bad)==0,"an invalid region counts 0: "..tostring(bad)) end
    check(store.playerCount(nil)==0,"no region counts 0")
    store.noteMember(3,member("Player-A"),100,"2026-12-01")
    store.noteMember(3,member("Player-B"),100,"2026-12-01")
    check(store.playerCount(3)==2,"normal rows are counted")
    saved.regions[3].players["Player-Junk"]="junk"
    saved.regions[3].players["Player-Bad"]={days="x"}
    check(store.playerCount(3)==2,"a non-table or unreadable row is skipped")
end

-- Members: a complete two-part name and a GUID, nothing else.
do
    local saved,store=fresh()
    local function rejected(info,label,now,day)
        check(store.noteMember(3,info,now or 100,day or "2026-12-01")==nil,label.." is rejected")
    end
    rejected(member("Player-1",{name="Alice"}),"a one-part name")
    rejected(member("Player-1",{name="alice  test"}),"a name with a double space")
    rejected(member("Player-1",{name=false}),"no name")
    rejected({name="Alice Test"},"no GUID")
    rejected(member(""),"an empty GUID")
    rejected(member(12),"a numeric GUID")
    rejected("Player-1","a string for the info")
    rejected(member(),"a bad day","100","2026-1-1")
    rejected(member(),"a text clock","100")
    rejected(member(),"a negative clock",-1)
    rejected(member(),"a fractional clock",1.5)
    check(store.noteMember(0,member(),100,"2026-12-01")==nil and next(saved.regions)==nil,"a bad region writes nothing")
    check(next(saved.regions)==nil,"no rejected call created a bucket row")
    check(store.player(3,"Player-1")==nil,"no row for a rejected member")
    check(store.noteMember(3,member(),100,"2026-12-01")==true and store.player(3,"Player-1")~=nil,"a complete member is recorded")
end

-- A non-ISO saved day cannot block day points.
do
    local saved,store=fresh()
    store.noteMember(3,member(),100,"2026-12-02")
    saved.regions[3].players["Player-1"].day="zzzz"
    check(store.noteMember(3,member(),110,"2026-12-01")==true and store.player(3,"Player-1").day=="2026-12-01" and store.player(3,"Player-1").days==2,"a corrupt day is overwritten and earns a point")
end

-- Day guard: one point a calendar day, however often the member is read.
do
    local saved,store=fresh()
    check(store.noteMember(3,member(),100,"2026-12-01")==true,"first note of the day gives the point")
    check(store.noteMember(3,member(),200,"2026-12-01")==false,"second note the same day gives none")
    local row=store.player(3,"Player-1")
    check(row.days==1 and row.lastAt==200 and row.day=="2026-12-01" and row.name=="Alice Test","the row refreshes, the counter stays")
    check(store.noteMember(3,member(),300,"2026-12-02")==true and store.player(3,"Player-1").days==2,"the next day gives a point")
    check(store.noteMember(3,member(),310,"2026-12-02")==false and store.player(3,"Player-1").days==2,"and only one")
    check(store.noteMember(3,member(),320,"2026-12-01")==false and store.player(3,"Player-1").days==2 and store.player(3,"Player-1").day=="2026-12-02","an earlier day earns no point")
    check(store.noteMember(3,member("Player-2"),310,"2026-12-02")==true,"another player has a guard of its own")
    check(store.noteMember(4,member(),310,"2026-12-02")==true and store.player(4,"Player-1").days==1 and store.player(3,"Player-1").days==2,"regions are separate")
    store.player(3,"Player-1").days=99
    check(store.player(3,"Player-1").days==2 and saved.regions[3].players["Player-1"].days==2,"player returns a copy")
end

-- Optional facts and role rules.
do
    local _,store=fresh()
    store.noteMember(3,member("Player-1",{class="MAGE",level=60,faction="Alliance",kind="raid",place="Westfall"}),100,"2026-12-01")
    local row=store.player(3,"Player-1")
    check(row.class=="MAGE" and row.level==60 and row.faction=="Alliance" and row.kind=="raid","optional facts are stored")
    check(row.groupedIn.place=="Westfall" and row.groupedIn.at==100,"the place the group formed is stored")
    store.noteMember(3,member("Player-1",{class=7,level="x",faction={},kind="solo",place=""}),200,"2026-12-01")
    row=store.player(3,"Player-1")
    check(row.class=="MAGE" and row.level==60 and row.faction=="Alliance" and row.kind=="raid" and row.groupedIn.at==100,"bad optional facts change nothing")
    store.noteMember(3,member("Player-1",{level=61,kind="party",place="Duskwood"}),300,"2026-12-01")
    row=store.player(3,"Player-1")
    check(row.level==61 and row.kind=="party" and row.groupedIn.place=="Duskwood" and row.groupedIn.at==300,"valid facts replace the old ones")

    check(store.player(3,"Player-1").role==nil,"no role yet")
    store.noteMember(3,member("Player-1",{role="DAMAGER"}),100,"2026-12-01")
    check(store.player(3,"Player-1").role=="DAMAGER","a valid role is stored")
    for _,bad in ipairs({"NONE","LEADER","tank","",false,7,{}}) do
        store.noteMember(3,member("Player-1",{role=bad}),100,"2026-12-01")
        check(store.player(3,"Player-1").role=="DAMAGER","role "..tostring(bad).." never erases a known role")
    end
    store.noteMember(3,member("Player-1"),100,"2026-12-01")
    check(store.player(3,"Player-1").role=="DAMAGER","no role never erases a known role")
    store.noteMember(3,member("Player-1",{role="TANK"}),100,"2026-12-01")
    check(store.player(3,"Player-1").role=="TANK","a different valid role replaces the old one")
    store.noteMember(3,member("Player-1",{role="HEALER"}),100,"2026-12-01")
    check(store.player(3,"Player-1").role=="HEALER","HEALER is valid")
    store.noteMember(3,member("Player-9",{role="NONE"}),100,"2026-12-01")
    check(store.player(3,"Player-9")~=nil and store.player(3,"Player-9").role==nil,"an invalid role on a new row stores nothing")
end

-- An unreadable player row is kept as it is.
do
    local saved,store=fresh()
    saved.regions[3]={players={["Player-1"]="junk",["Player-2"]={days="x"},["Player-3"]={playedIn=7},["Player-4"]={dayRuns="x"}},groups={}}
    local before=deepCopy(saved.regions[3].players)
    for guid in pairs(before) do
        check(store.noteMember(3,member(guid),100,"2026-12-01")==nil,guid.." is not written over")
        check(store.noteInstance(3,guid,{id=1,name="Deadmines"},100,"2026-12-01")==nil,guid.." takes no instance")
    end
    check(same(saved.regions[3].players,before) and store.player(3,"Player-1")==nil,"unreadable rows stay as they are")
end

-- Instances: needs a row, one line per instance id, newest first, five at most, three run points a day.
do
    local _,store=fresh()
    local function run(guid,id,at,day) return store.noteInstance(3,guid or "Player-1",{id=id,name="Place "..id},at,day or "2026-12-01") end
    check(run("Player-1",1,100)==nil,"a player never noted has no instance")
    store.noteMember(3,member(),100,"2026-12-01")
    check(store.noteInstance(3,"Player-1",{id=0,name="X"},100,"2026-12-01")==nil and store.noteInstance(3,"Player-1",{id="1",name="X"},100,"2026-12-01")==nil
        and store.noteInstance(3,"Player-1",{id=1,name=""},100,"2026-12-01")==nil and store.noteInstance(3,"Player-1",{id=1},100,"2026-12-01")==nil
        and store.noteInstance(3,"Player-1","x",100,"2026-12-01")==nil and store.noteInstance(3,"Player-1",{id=1,name="X"},100,"bad")==nil
        and store.noteInstance(3,"Player-1",{id=1,name="X"},"100","2026-12-01")==nil and store.noteInstance(3,nil,{id=1,name="X"},100,"2026-12-01")==nil,
        "a bad instance, clock or day is rejected")
    check(#(store.player(3,"Player-1").playedIn or {})==0 and store.player(3,"Player-1").runs==nil,"nothing was written by the rejected calls")

    check(run("Player-1",11,110)==true,"the first instance gives a run point")
    local row=store.player(3,"Player-1")
    check(row.runs==1 and #row.playedIn==1 and row.playedIn[1].id==11 and row.playedIn[1].name=="Place 11" and row.playedIn[1].at==110,"one line, with name and time")
    check(row.lastAt==110 and row.days==1,"the instance refreshes the row and not the day point")
    check(run("Player-1",11,120)==false and store.player(3,"Player-1").runs==1,"the same instance again gives no point")
    row=store.player(3,"Player-1")
    check(#row.playedIn==1 and row.playedIn[1].at==120,"a repeat refreshes the one line")
    check(run("Player-1",12,130)==true and run("Player-1",13,140)==true,"distinct ids give a point each")
    check(run("Player-1",14,150)==false,"the fourth distinct id of the day gives none")
    row=store.player(3,"Player-1")
    check(row.runs==3 and size(row.dayRuns)==3,"three run points a day at most")
    check(#row.playedIn==4 and row.playedIn[1].id==14 and row.playedIn[2].id==13 and row.playedIn[4].id==11,"the capped instance is still listed, newest first")
    check(run("Player-1",11,160)==false,"an id already counted today gives none")
    row=store.player(3,"Player-1")
    check(row.playedIn[1].id==11 and row.playedIn[1].at==160 and row.playedIn[2].id==14 and #row.playedIn==4,"a repeat moves to the top")
    check(run("Player-1",14,170,"2026-12-02")==true,"the next day starts a new count")
    row=store.player(3,"Player-1")
    check(row.runs==4 and row.days==2 and row.day=="2026-12-02" and size(row.dayRuns)==1,"the day rolls: the day point comes with the first sighting")
    check(store.noteMember(3,member(),180,"2026-12-02")==false,"and the same day gives no second day point")
    check(run("Player-1",21,200,"2026-12-02")==true and run("Player-1",22,210,"2026-12-02")==true and run("Player-1",23,220,"2026-12-02")==false,"three a day again")
    row=store.player(3,"Player-1")
    check(#row.playedIn==5,"playedIn keeps five lines")
    local ids={}
    for i,line in ipairs(row.playedIn) do ids[i]=line.id end
    check(table.concat(ids,",")=="23,22,21,14,11","the five newest, newest first, got "..table.concat(ids,","))
    check(run("Player-1",99,230,"2026-12-02")==false and #store.player(3,"Player-1").playedIn==5 and store.player(3,"Player-1").playedIn[5].id==14,"the oldest line falls off")
    store.noteMember(3,member("Player-2"),100,"2026-12-01")
    check(run("Player-2",11,300)==true and store.player(3,"Player-2").runs==1,"another player has a guard of its own")
    local runPoint,dayPoint=run("Player-2",12,310,"2026-12-02")
    check(runPoint==true and dayPoint==true and store.player(3,"Player-2").days==2,"the first call of a new day also reports the day point")
    runPoint,dayPoint=run("Player-2",13,320,"2026-12-02")
    check(runPoint==true and dayPoint==false and store.player(3,"Player-2").days==2,"a later call the same day reports run point only")
    runPoint,dayPoint=run("Player-2",13,330,"2026-12-02")
    check(runPoint==false and dayPoint==false,"a repeat reports neither")
    local trimmed,ts=Store.open({version=1,regions={[3]={players={Old={name="Olly Test",lastAt=1,days=1},
        ["Player-1"]={name="Alice Test",lastAt=40*DAY-1,days=1}},groups={}}}})
    check(ts.player(3,"Old")~=nil and ts.noteInstance(3,"Player-1",{id=1,name="Deadmines"},40*DAY,"2026-12-01")==true and ts.player(3,"Old")==nil,
        "an instance call trims what is older than 30 days")
end

-- Groups: begin, add members and instances, end; every write needs an open group.
do
    local saved,store=fresh()
    check(store.beginGroup(3,{kind="solo",place="Westfall"},100)==nil and store.beginGroup(3,{kind="party",place=""},100)==nil
        and store.beginGroup(3,{kind="party"},100)==nil and store.beginGroup(3,{kind="party",place="Westfall"},"100")==nil
        and store.beginGroup(3,nil,100)==nil and store.beginGroup(0,{kind="party",place="Westfall"},100)==nil,"a bad group is not started")
    check(#store.groups(3)==0 and store.openGroupId(3)==nil,"no group yet")
    local id=store.beginGroup(3,{kind="party",place="Westfall"},100)
    check(id==1 and store.openGroupId(3)==1,"the first group is open")
    check(store.groupMember(3,id,{guid="Player-1",name="Alice Test",class="MAGE"},110)==true,"a member joins")
    check(store.groupMember(3,id,{guid="Player-1",name="Alice Test"},120)==true,"the same member again")
    check(store.groupMember(3,id,{guid="Player-2",name="Bob Test",class="ROGUE",joinedIn="Westfall"},130)==true,"a member from the same place")
    check(store.groupMember(3,id,{guid="Player-3",name="Cara Test",joinedIn="Deadmines"},140)==true,"a late joiner")
    check(store.groupMember(3,id,{guid="Player-4",name="Dan"},150)==false and store.groupMember(3,id,{guid="",name="Dan Test"},150)==false
        and store.groupMember(3,id,{name="Dan Test"},150)==false and store.groupMember(3,id,{guid="Player-4",name="Dan Test"},"150")==false
        and store.groupMember(3,id+1,{guid="Player-4",name="Dan Test"},150)==false,"a one-part name, no GUID, a bad clock or another group is refused")
    check(store.groupPlayed(3,id,{id=36,name="Deadmines"},160)==true and store.groupPlayed(3,id,{id=36,name="Deadmines"},170)==true
        and store.groupPlayed(3,id,{id=43,name="Wailing Caverns"},180)==true,"instances are added once each")
    check(store.groupPlayed(3,id,{id=0,name="X"},180)==false and store.groupPlayed(3,id,{id=5},180)==false,"a bad instance is refused")
    local g=store.groups(3)[1]
    check(g.id==1 and g.open==true and g.kind=="party" and g.place=="Westfall" and g.startAt==100 and g.endAt==180,"the group keeps its start and the last time it was seen")
    check(#g.members==3 and g.members[1].guid=="Player-1" and g.members[1].class=="MAGE" and g.members[1].name=="Alice Test","members keep guid, name, class")
    check(g.members[2].joinedIn==nil and g.members[2].class=="ROGUE","a member from where the group formed has no joinedIn")
    check(g.members[3].joinedIn=="Deadmines" and g.members[3].class==nil,"a late joiner keeps joinedIn")
    check(#g.played==2 and g.played[1].id==36 and g.played[2].name=="Wailing Caverns","one line per instance id")
    g.members[1].name="Changed"
    check(saved.regions[3].groups[1].members[1].name=="Alice Test","groups returns copies")

    check(store.endGroup(3,id,200)==true and store.openGroupId(3)==nil and store.groups(3)[1].endAt==200 and store.groups(3)[1].open==nil,"a group ends")
    check(store.groupMember(3,id,{guid="Player-5",name="Eve Test"},210)==false and store.groupPlayed(3,id,{id=1,name="X"},210)==false
        and store.endGroup(3,id,210)==false,"a closed group takes no write")
    local id2=store.beginGroup(3,{kind="raid",place="Duskwood"},300)
    check(id2==2 and store.openGroupId(3)==2 and store.groupMember(3,id2,{guid="Player-5",name="Eve Test"},310)==true,"a new group opens and takes writes")
    local id3=store.beginGroup(3,{kind="party",place="Duskwood"},400)
    local list=store.groups(3)
    check(id3==3 and #list==3 and list[1].id==3 and list[2].id==2 and list[3].id==1,"newest first")
    check(list[2].open==nil and list[1].open==true and store.openGroupId(3)==3,"a group left open is closed when another begins")
    check(store.groupMember(3,2,{guid="Player-6",name="Fay Test"},410)==false,"and takes no write")
    check(#store.groups(4)==0 and store.openGroupId(4)==nil and store.endGroup(4,1,100)==false,"another region has no groups")
    saved.regions[3].groups[#saved.regions[3].groups+1]="junk"
    check(#store.groups(3)==3,"an unreadable group is not listed")
end

-- Groups: the end time never moves back, and a repeat write still refreshes it.
do
    local _,store=fresh()
    local id=store.beginGroup(3,{kind="party",place="Westfall"},100)
    store.groupMember(3,id,{guid="Player-1",name="Alice Test"},110)
    store.groupPlayed(3,id,{id=36,name="Deadmines"},120)
    check(store.groups(3)[1].endAt==120,"the end time follows the writes")
    check(store.groupMember(3,id,{guid="Player-1",name="Alice Test"},50)==true and store.groups(3)[1].endAt==120,"a back-dated known member does not shrink it")
    check(store.groupPlayed(3,id,{id=36,name="Deadmines"},50)==true and store.groups(3)[1].endAt==120,"a back-dated known instance does not shrink it")
    check(store.groupMember(3,id,{guid="Player-2",name="Bob Test"},50)==true and store.groupPlayed(3,id,{id=43,name="Wailing Caverns"},50)==true
        and store.groups(3)[1].endAt==120,"nor does a back-dated new member or instance")
    check(store.groupMember(3,id,{guid="Player-1",name="Alice Test"},300)==true and store.groups(3)[1].endAt==300,"a known member seen later extends it")
    check(store.groupPlayed(3,id,{id=36,name="Deadmines"},400)==true and store.groups(3)[1].endAt==400,"a known instance seen later extends it")
    check(store.endGroup(3,id,50)==true and store.groups(3)[1].endAt==400 and store.groups(3)[1].open==nil,"a back-dated end closes the group without shrinking it")
end

-- touchGroup: moves the end time of the open group forward only.
do
    local _,store=fresh()
    local id=store.beginGroup(3,{kind="party",place="Westfall"},100)
    check(store.touchGroup(3,id,500)==true and store.groups(3)[1].endAt==500 and store.groups(3)[1].open==true,"the end time moves forward and the group stays open")
    check(store.touchGroup(3,id,200)==true and store.groups(3)[1].endAt==500,"never back")
    check(store.touchGroup(3,id,"600")==false and store.touchGroup(3,id,-1)==false and store.touchGroup(3,id,1.5)==false
        and store.touchGroup(3,id+1,600)==false and store.touchGroup(4,id,600)==false and store.touchGroup(0,id,600)==false
        and store.groups(3)[1].endAt==500,"a bad clock, another group or another region is refused")
    store.endGroup(3,id,500)
    check(store.touchGroup(3,id,900)==false and store.groups(3)[1].endAt==500,"a closed group is not touched")
end

-- markRaid: a party group that stayed a raid becomes a raid; only an open group with a good id changes.
do
    local saved,store=fresh()
    local id=store.beginGroup(3,{kind="party",place="Westfall"},100)
    store.groupMember(3,id,{guid="Player-1",name="Alice Test"},110)
    local before=deepCopy(store.groups(3)[1])
    check(store.markRaid(3,id+1)==false and store.markRaid(3,nil)==false and store.markRaid(3,"1")==false and store.markRaid(3,0)==false
        and store.markRaid(3,1.5)==false and store.markRaid(4,id)==false and store.markRaid(0,id)==false and store.markRaid(nil,id)==false
        and store.groups(3)[1].kind=="party","a bad id or region changes nothing")
    check(store.markRaid(3,id)==true,"the open group is marked")
    local g=store.groups(3)[1]
    before.kind="raid"
    check(same(g,before) and g.open==true,"only the kind changes")
    check(store.markRaid(3,id)==false and store.groups(3)[1].kind=="raid","marking again changes nothing")
    local id2=store.beginGroup(3,{kind="raid",place="Duskwood"},300)
    check(store.markRaid(3,id2)==false and store.markRaid(3,id)==false,"a group begun as a raid, or a closed one, is not changed")
    local id3=store.beginGroup(3,{kind="party",place="Duskwood"},400)
    store.endGroup(3,id3,450)
    check(store.markRaid(3,id3)==false and store.groups(3)[1].kind=="party","a closed party is not marked")
    saved.regions[3].groups[#saved.regions[3].groups+1]="junk"
    local id4=store.beginGroup(3,{kind="party",place="Duskwood"},500)
    check(store.markRaid(3,id4)==true,"an unreadable row elsewhere does not block it")
end

-- Trim: players older than 30 days, then the oldest beyond 300.
do
    local function players(n,lastAt) local out={}; for i=1,n do out["P-"..i]={name="Alice Test",lastAt=lastAt(i),days=1} end; return out end
    local now=100*DAY
    local saved,store=Store.open({version=1,regions={[3]={players={
        old={name="Old Test",lastAt=now-30*DAY-1},edge={name="Edge Test",lastAt=now-30*DAY},fresh={name="Fresh Test",lastAt=now-DAY},
        junk="junk",noStamp={name="No Test"}},groups={}}}},{now=function() return now end})
    local rows=saved.regions[3].players
    check(rows.old==nil and rows.edge~=nil and rows.fresh~=nil,"open drops a player older than 30 days only")
    check(rows.junk=="junk" and rows.noStamp~=nil,"rows without a readable time are kept")

    saved,store=Store.open({version=1,regions={[3]={players=players(305,function(i) return now-i end),groups={}}}},{now=function() return now end})
    rows=saved.regions[3].players
    check(size(rows)==300 and rows["P-300"]~=nil and rows["P-301"]==nil and rows["P-1"]~=nil,"open keeps the 300 newest")
    store.noteMember(3,member("New"),now,"2026-12-01")
    rows=saved.regions[3].players
    check(size(rows)==300 and rows["New"]~=nil and rows["P-300"]==nil and rows["P-299"]~=nil,"a write trims too: the newest stay, the oldest goes")

    saved,store=Store.open({version=1,regions={[3]={players={a={name="A Test",lastAt=1}},groups={}}}})
    check(saved.regions[3].players.a~=nil,"without a clock open trims nothing")
    store.noteMember(3,member("Player-1"),40*DAY,"2026-12-01")
    check(saved.regions[3].players.a==nil and saved.regions[3].players["Player-1"]~=nil,"a write drops what is older than 30 days")
    saved.regions[3].players.b={name="B Test",lastAt=40*DAY-30*DAY-1}
    store.trim(40*DAY)
    check(saved.regions[3].players.b==nil,"trim runs on every region")
    store.trim("x")
    check(saved.regions[3].players["Player-1"]~=nil,"a bad clock trims nothing")
end

-- Members: a group holds 80; the earliest added goes first, a re-seen member counts once, an old save is cut to 80.
do
    local now=100*DAY
    local saved,store=fresh()
    local id=store.beginGroup(3,{kind="raid",place="Westfall"},now)
    store.noteMember(3,member("P-1"),now,"2026-12-01")
    for i=1,80 do check(store.groupMember(3,id,{guid="P-"..i,name="Alice Test"},now+i)==true,"member "..i.." joins") end
    check(#store.groups(3)[1].members==80,"80 members fit")
    check(store.groupMember(3,id,{guid="P-5",name="Alice Test"},now+90)==true and #store.groups(3)[1].members==80
        and store.groups(3)[1].members[1].guid=="P-1","a re-seen member is not counted twice")
    check(store.groupMember(3,id,{guid="P-81",name="Alice Test"},now+100)==true,"the 81st member is recorded")
    local g=store.groups(3)[1]
    check(#g.members==80 and g.members[1].guid=="P-2" and g.members[80].guid=="P-81" and g.endAt==now+100,"the earliest added member is dropped")
    check(store.player(3,"P-1")~=nil,"the dropped member keeps its player row")
    check(store.groupMember(3,id,{guid="P-1",name="Alice Test"},now+110)==true and store.groups(3)[1].members[80].guid=="P-1"
        and #store.groups(3)[1].members==80,"a dropped member seen again is added as new")

    local list={}
    for i=1,100 do list[i]={guid="O-"..i,name="Alice Test"} end
    local function old(id2,at) return {id=id2,startAt=at,endAt=at,kind="raid",place="Westfall",played={},members=deepCopy(list)} end
    saved=Store.open({version=1,regions={[3]={players={},groups={old(1,now-1),old(2,now-2)}}}},{now=function() return now end})
    local members=saved.regions[3].groups[1].members
    check(#members==80 and members[1].guid=="O-21" and members[80].guid=="O-100" and #saved.regions[3].groups[2].members==80,"open caps an old save's groups at 80, keeping the latest added")
    saved,store=Store.open({version=1,regions={[3]={players={},groups={old(1,now-1)}}}})
    check(#saved.regions[3].groups[1].members==100,"without a clock open leaves the old save as it is")
    store.beginGroup(3,{kind="party",place="Westfall"},now)
    check(#saved.regions[3].groups[2].members==80 and store.groups(3)[2].members[1].guid=="O-21","the first write cuts it when open had no clock")
    check(#store.groups(3)[2].members==80,"an old group still loads and reads")

    -- The 60-group and 300-player caps still hold with full groups.
    local groups,players={},{}
    for i=1,65 do groups[i]=old(i,now-i) end
    for i=1,305 do players["P-"..i]={name="Alice Test",lastAt=now-i} end
    saved=Store.open({version=1,regions={[3]={players=players,groups=groups}}},{now=function() return now end})
    check(#saved.regions[3].groups==60 and size(saved.regions[3].players)==300 and #saved.regions[3].groups[60].members==80,"group and player caps hold with full groups")
end

-- Trim: groups older than 30 days, then the oldest beyond 60.
do
    local now=100*DAY
    local function group(id,endAt) return {id=id,startAt=endAt-10,endAt=endAt,kind="party",place="Westfall",played={},members={}} end
    local list={group(1,now-DAY),group(2,now-30*DAY),group(3,now-30*DAY-1),"junk"}
    local saved=Store.open({version=1,regions={[3]={players={},groups=list}}},{now=function() return now end})
    local ids={}
    for _,g in ipairs(saved.regions[3].groups) do ids[#ids+1]=type(g)=="table" and g.id or g end
    check(table.concat(ids,",")=="1,2,junk","open drops groups older than 30 days and keeps what it cannot read, got "..table.concat(ids,","))

    list={}
    for i=1,65 do list[i]=group(i,now-i) end
    saved=Store.open({version=1,regions={[3]={players={},groups=list}}},{now=function() return now end})
    check(#saved.regions[3].groups==60 and saved.regions[3].groups[60].id==60,"open keeps the 60 newest groups")

    local _,store
    saved,store=Store.open({version=1,regions={[3]={players={},groups={}}}})
    for i=1,61 do
        local id=store.beginGroup(3,{kind="party",place="Westfall"},now+i)
        check(id==i,"ids grow, got "..tostring(id))
        store.endGroup(3,id,now+i)
    end
    check(#saved.regions[3].groups==60 and saved.regions[3].groups[1].id==61 and saved.regions[3].groups[60].id==2,"a write keeps the 60 newest groups")
    saved,store=Store.open({version=1,regions={[3]={players={},groups={group(1,1)}}}})
    store.beginGroup(3,{kind="raid",place="Westfall"},40*DAY)
    check(#saved.regions[3].groups==1 and saved.regions[3].groups[1].id==2,"a write drops a group older than 30 days, and its id is not reused")
    -- The group just begun is never trimmed, even when 70 entries before it cannot be read.
    local junk={}
    for i=1,70 do junk[i]="junk" end
    saved,store=Store.open({version=1,regions={[3]={players={},groups=junk}}})
    local newId=store.beginGroup(3,{kind="party",place="Westfall"},now)
    check(newId~=nil and store.openGroupId(3)==newId and saved.regions[3].groups[1].id==newId,"the new group survives 70 unreadable entries")
    check(store.groupMember(3,newId,{guid="Player-1",name="Alice Test"},now),"the surviving new group takes a member")

    -- A numeric key tied on lastAt does not break the player sort.
    local tied={}
    for i=1,300 do tied["P-"..i]={name="Alice Test",lastAt=now} end
    tied[1]={name="Bob Test",lastAt=now}
    local okOpen,kept=pcall(Store.open,{version=1,regions={[3]={players=tied,groups={}}}},{now=function() return now end})
    check(okOpen and kept and size(kept.regions[3].players)==300,"a numeric key tied on lastAt trims without error")
end

-- Friend rows survive trim and clear.
do
    local now=100*DAY
    local calls={}
    local function isFriend(region,guid,name) calls[#calls+1]=region..":"..guid..":"..tostring(name); return guid:sub(1,3)=="Fri" end
    local players={FriOld={name="Fran Test",lastAt=1,days=9},Old={name="Olly Test",lastAt=1,days=9}}
    for i=1,300 do players["P-"..i]={name="Alice Test",lastAt=now-i} end
    players.FriLast={name="Finn Test",lastAt=now-500}
    players.Last={name="Lena Test",lastAt=now-501}
    local saved,store=Store.open({version=1,regions={[3]={players=players,groups={}}}},{isFriend=isFriend,now=function() return now end})
    local rows=saved.regions[3].players
    check(rows.FriOld~=nil and rows.Old==nil,"a Friend older than 30 days stays, a stranger goes")
    check(rows.FriLast~=nil and rows.Last==nil and rows["P-300"]~=nil,"a Friend beyond the count stays, the oldest stranger goes")
    check(rows.FriOld.days==9,"the Friend row is untouched")
    check(calls[1]~=nil and select(2,calls[1]:gsub(":",":"))==2 and calls[1]:match("^3:")~=nil,"the predicate gets region, guid and name")
    store.noteMember(3,member("New"),now,"2026-12-01")
    check(saved.regions[3].players.FriLast~=nil and saved.regions[3].players.FriOld~=nil,"a write keeps Friend rows too")
    store.beginGroup(3,{kind="party",place="Westfall"},now)
    check(store.clear(3)==true,"clear works")
    rows=saved.regions[3].players
    check(size(rows)==2 and rows.FriOld~=nil and rows.FriLast~=nil,"clear drops every stranger and keeps the Friends")
    check(#saved.regions[3].groups==0 and store.openGroupId(3)==nil,"clear drops the groups")
    check(store.beginGroup(3,{kind="party",place="Westfall"},now)>1,"a group id is not reused after clear")
    check(store.clear(9)==false,"clear on an unknown region does nothing")

    local told,standard={},sim.errorHandler
    sim.errorHandler=function(err) told[#told+1]=err end
    local boom,bs=Store.open({version=1,regions={[3]={players={a={name="A Test",lastAt=1}},groups={}}}},{isFriend=function() error("boom") end,now=function() return now end})
    check(boom.regions[3].players.a~=nil,"a throwing predicate keeps the row on open")
    bs.noteMember(3,member("b"),now,"2026-12-01")
    bs.clear(3)
    check(boom.regions[3].players.a~=nil and boom.regions[3].players.b~=nil,"and on clear")
    check(#told>=1 and #told<=2 and tostring(told[1]):find("boom",1,true),"the throwing predicate is reported, within its wait")
    local plain,ps=Store.open({version=1,regions={[3]={players={a={name="A Test",lastAt=1}},groups={}}}},{now=function() return now end})
    check(plain.regions[3].players.a==nil,"without a predicate nothing is a Friend")
    local _,ns=Store.open({version=1,regions={[3]={players={a={name="A Test",lastAt=1}},groups={}}}},{now=function() error("no clock") end})
    check(ns~=nil,"a throwing clock does not stop the open")
    check(#told>=2 and tostring(told[#told]):find("no clock",1,true),"the throwing clock is reported")
    sim.errorHandler=standard
end

-- PvP groups: a separate list per region bucket, next to the PvE one. Old saves have no such list and stay as they are.
do
    local now=100*DAY
    local BG={kind="battleground",place="Warsong Gulch"}
    local AR={kind="arena",place="Nagrand Arena"}
    local PARTY={kind="party",place="Westfall"}
    local function guest(i) return {guid="G-"..i,name="Alice Test"} end
    local function group(id,endAt,members) return {id=id,startAt=endAt-10,endAt=endAt,kind="party",place="Westfall",played={},members=members or {}} end
    local function pvpGroup(id,endAt,members) local g=group(id,endAt,members); g.kind="battleground"; g.place="Warsong Gulch"; return g end
    local function crowd(n) local out={}; for i=1,n do out[i]={guid="O-"..i,name="Alice Test"} end; return out end

    -- An old save: no list is added by a load, a PvE write or a PvP read; the first PvP begin creates it.
    local old={version=1,regions={[3]={players={Old={name="Olly Test",lastAt=now-5,days=2}},groups={group(1,now-5)},nextGroupId=2}}}
    local before=deepCopy(old)
    local saved,store=Store.open(old,{now=function() return now end})
    check(saved==old and same(old,before) and old.regions[3].pvpGroups==nil,"an old save loads and is not changed")
    store.noteMember(3,member("P-1"),now,"2026-12-01")
    local id=store.beginGroup(3,PARTY,now)
    store.groupMember(3,id,guest(1),now)
    store.endGroup(3,id,now)
    check(old.regions[3].pvpGroups==nil and store.pvp.usable(3) and store.pvp.usable(4),"PvE writes add no PvP list")
    check(#store.pvp.groups(3)==0 and store.pvp.open(3)==nil and store.pvp.clear(3)==true and store.pvp.touch(3,1,now)==false
        and store.pvp["end"](3,1,now)==false and store.pvp.member(3,1,guest(1),now)==false and old.regions[3].pvpGroups==nil,"PvP reads and a clear on an old save add no list")
    local pid=store.pvp.begin(3,BG,now)
    check(pid==id+1 and type(old.regions[3].pvpGroups)=="table" and #old.regions[3].pvpGroups==1,"the first PvP begin creates the list")
    check(store.pvp.begin(5,AR,now)~=nil and type(saved.regions[5].players)=="table" and type(saved.regions[5].groups)=="table"
        and #saved.regions[5].pvpGroups==1 and #saved.regions[5].groups==0,"a PvP begin in a new region creates the whole bucket")
    check(store.pvp.begin(0,BG,now)==nil and store.pvp.begin(3,PARTY,now)==nil and store.pvp.begin(3,{kind="raid",place="X"},now)==nil
        and store.pvp.begin(3,{kind="battleground",place=""},now)==nil and store.pvp.begin(3,BG,"1")==nil and store.pvp.begin(3,nil,now)==nil,
        "a bad PvP group is not started")
    check(store.beginGroup(3,BG,now)==nil and store.beginGroup(3,AR,now)==nil,"a PvE group takes no PvP kind")
    local g=store.pvp.groups(3)[1]
    check(g.kind=="battleground" and g.place=="Warsong Gulch" and g.open==true and #g.members==0 and next(g.played)==nil,"the PvP group has its kind and place")

    -- A bad-typed pvpGroups turns PvP off and nothing else; the reverse holds too.
    for _,bad in ipairs({"junk",7,true}) do
        local s2,st=Store.open({version=1,regions={[3]={players={},groups={},pvpGroups=bad}}},{now=function() return now end})
        check(st.usable(3) and not st.pvp.usable(3) and st.pvp.usable(4),"a "..type(bad).." pvpGroups disables PvP only")
        check(st.pvp.begin(3,BG,now)==nil and #st.pvp.groups(3)==0 and st.pvp.open(3)==nil and st.pvp.clear(3)==false
            and st.pvp.member(3,1,guest(1),now)==false and s2.regions[3].pvpGroups==bad,"PvP does nothing and keeps the bad value")
        local gid=st.beginGroup(3,PARTY,now)
        check(gid==1 and st.groupMember(3,gid,guest(1),now)==true and st.noteMember(3,member("P-1"),now,"2026-12-01")==true
            and st.endGroup(3,gid,now)==true and #st.groups(3)==1 and st.clear(3)==true and s2.regions[3].pvpGroups==bad,"PvE keeps working and keeps the bad value")
    end
    for _,fields in ipairs({{groups=7},{players="x"}}) do
        fields.pvpGroups={}
        local _,st=Store.open({version=1,regions={[3]=fields}})
        local pid2=st.pvp.begin(3,BG,now)
        check(not st.usable(3) and st.pvp.usable(3) and pid2==1 and st.pvp.member(3,pid2,guest(1),now)==true and st.beginGroup(3,PARTY,now)==nil,
            "a bad PvE list disables PvE only")
    end
    local partial,st=Store.open({version=1,regions={[3]="junk",[4]={}}})
    check(not st.pvp.usable(3) and st.pvp.begin(3,BG,now)==nil and st.pvp.usable(4) and st.pvp.begin(4,BG,now)==1 and not st.pvp.usable("3"),
        "a bucket that is not a table is unusable for PvP")
    check(#partial.regions[4].pvpGroups==1 and partial.regions[4].players==nil and partial.regions[4].groups==nil,"a PvP begin in a partial bucket adds only pvpGroups")

    -- Caps: 30 groups and 80 members (a 40v40 battleground with turnover); the open group stays.
    _,store=fresh()
    local ids={}
    for i=1,31 do ids[i]=store.pvp.begin(3,BG,now+i); store.pvp["end"](3,ids[i],now+i) end
    local list=store.pvp.groups(3)
    check(#list==30 and list[1].id==ids[31] and list[30].id==ids[2],"the 31st PvP group pushes the oldest out")
    local last=store.pvp.begin(3,AR,now+40)
    check(#store.pvp.groups(3)==30 and store.pvp.open(3)==last and store.pvp.groups(3)[1].id==last,"the group just begun is never trimmed")
    for i=1,80 do check(store.pvp.member(3,last,{guid="M-"..i,name="Alice Test"},now+50+i)==true,"PvP member "..i.." joins") end
    check(#store.pvp.groups(3)[1].members==80,"80 members fit")
    check(store.pvp.member(3,last,{guid="M-5",name="Alice Test"},now+200)==true and #store.pvp.groups(3)[1].members==80,"a re-seen member counts once")
    check(store.pvp.member(3,last,{guid="M-81",name="Alice Test"},now+210)==true,"the 81st member is recorded")
    local members=store.pvp.groups(3)[1].members
    check(#members==80 and members[1].guid=="M-2" and members[80].guid=="M-81" and store.pvp.groups(3)[1].endAt==now+210,"the earliest added member goes")
    check(store.pvp.member(3,last,{guid="M-82",name="Alice"},now+220)==false and store.pvp.member(3,last,{name="Alice Test"},now+220)==false
        and store.pvp.member(3,last,{guid="M-82",name="Alice Test"},"1")==false,"a one-part name, no GUID or a bad clock is refused")
    check(store.pvp.touch(3,last,now+300)==true and store.pvp.groups(3)[1].endAt==now+300 and store.pvp.touch(3,last,now+5)==true
        and store.pvp.groups(3)[1].endAt==now+300,"touch moves the end time forward only")
    check(store.pvp["end"](3,last,now+250)==true and store.pvp.groups(3)[1].endAt==now+300 and store.pvp.groups(3)[1].open==nil
        and store.pvp.open(3)==nil and store.pvp.member(3,last,guest(1),now+400)==false,"a back-dated end closes without shrinking, and a closed group takes no write")

    -- PvP never evicts PvE and the reverse; the PvE caps stay 60 and 80.
    local saved3
    saved3,store=fresh()
    for i=1,60 do local g2=store.beginGroup(3,PARTY,now+i); store.endGroup(3,g2,now+i) end
    for i=1,31 do local g2=store.pvp.begin(3,BG,now+100+i); store.pvp["end"](3,g2,now+100+i) end
    check(#store.groups(3)==60 and #store.pvp.groups(3)==30,"31 PvP groups leave 60 PvE groups")
    local oldest=store.groups(3)[60].id
    local g3=store.beginGroup(3,PARTY,now+200)
    check(#store.groups(3)==60 and store.groups(3)[1].id==g3 and store.groups(3)[60].id~=oldest and #store.pvp.groups(3)==30,"a 61st PvE group leaves the 30 PvP groups")
    for i=1,80 do store.groupMember(3,g3,{guid="E-"..i,name="Alice Test"},now+300+i) end
    store.groupMember(3,g3,{guid="E-81",name="Alice Test"},now+400)
    check(#store.groups(3)[1].members==80 and #saved3.regions[3].pvpGroups==30,"the PvE member cap is still 80")

    -- Open slots are independent; each id is valid for its own list only.
    _,store=fresh()
    local a=store.beginGroup(3,PARTY,now)
    local b=store.pvp.begin(3,BG,now+1)
    check(store.openGroupId(3)==a and store.pvp.open(3)==b and a~=b,"a PvP group does not close the PvE one")
    local c=store.beginGroup(3,{kind="raid",place="Duskwood"},now+2)
    check(store.openGroupId(3)==c and store.pvp.open(3)==b and store.groups(3)[2].open==nil and store.pvp.groups(3)[1].open==true,"a PvE begin closes PvE groups only")
    local d=store.pvp.begin(3,AR,now+3)
    check(store.pvp.open(3)==d and store.openGroupId(3)==c and store.pvp.groups(3)[2].open==nil,"a PvP begin closes PvP groups only")
    check(store.groupMember(3,d,guest(1),now+4)==false and store.pvp.member(3,c,guest(1),now+4)==false and store.touchGroup(3,d,now+5)==false
        and store.pvp.touch(3,c,now+5)==false and store.endGroup(3,d,now+6)==false and store.pvp["end"](3,c,now+6)==false
        and store.openGroupId(3)==c and store.pvp.open(3)==d,"an id works on its own list only")
    check(store.groupPlayed(3,d,{id=36,name="Deadmines"},now+7)==false and store.markRaid(3,d)==false and store.groupPlayed(3,c,{id=36,name="Deadmines"},now+7)==true,
        "played and markRaid are PvE calls")
    check(store.pvp["end"](3,d,now+8)==true and store.openGroupId(3)==c and store.endGroup(3,c,now+9)==true and store.pvp.open(3)==nil,"ending one leaves the other")

    -- Ids come from one counter: unique across the lists, never reused.
    local s4
    s4,store=fresh()
    local seq={store.beginGroup(3,PARTY,now),store.pvp.begin(3,BG,now),store.beginGroup(3,PARTY,now),store.pvp.begin(3,AR,now),store.pvp.begin(3,BG,now)}
    check(table.concat(seq,",")=="1,2,3,4,5" and s4.regions[3].nextGroupId==6,"ids are unique across lists")
    store.clear(3); store.pvp.clear(3)
    check(store.beginGroup(3,PARTY,now)==6 and store.pvp.begin(3,BG,now)==7,"ids are not reused after a clear")
    local s5
    s5,store=Store.open({version=1,regions={[3]={players={},groups={group(2,now-1)},pvpGroups={pvpGroup(9,now-1)},nextGroupId=3}}})
    check(store.beginGroup(3,PARTY,now)==10,"a PvE id skips a higher PvP id in an old counter")
    s5,store=Store.open({version=1,regions={[3]={players={},groups={group(9,now-1)},pvpGroups={pvpGroup(2,now-1),"junk"},nextGroupId=3}}})
    check(store.pvp.begin(3,BG,now)==10,"and the reverse")

    -- Clear: each view clears its own list.
    local isFriend=function(_,guid) return guid=="Fri" end
    local s6
    s6,store=Store.open(nil,{isFriend=isFriend})
    store.noteMember(3,member("Fri"),now,"2026-12-01")
    store.noteMember(3,member("Str"),now,"2026-12-01")
    store.beginGroup(3,PARTY,now)
    store.pvp.begin(3,BG,now)
    check(store.pvp.clear(3)==true and #store.pvp.groups(3)==0 and #store.groups(3)==1 and store.player(3,"Fri")~=nil and store.player(3,"Str")~=nil
        and store.openGroupId(3)~=nil,"a PvP clear drops PvP groups only")
    store.pvp.begin(3,AR,now)
    check(store.clear(3)==true and #store.groups(3)==0 and #store.pvp.groups(3)==1 and store.player(3,"Fri")~=nil and store.player(3,"Str")==nil
        and store.pvp.open(3)~=nil,"a PvE clear keeps PvP groups")
    check(store.pvp.clear(9)==false and store.pvp.clear(0)==false and store.pvp.clear(nil)==false,"a PvP clear on an unknown region does nothing")

    -- Trim by age on both lists, on open, on a write and on trim.
    local dated={version=1,regions={[3]={players={},groups={group(1,now-DAY),group(2,now-30*DAY-1)},pvpGroups={pvpGroup(3,now-DAY),pvpGroup(4,now-30*DAY),pvpGroup(5,now-30*DAY-1),"junk"}}}}
    local s7=Store.open(dated,{now=function() return now end})
    local function idsOf(list) local out={}; for _,g2 in ipairs(list) do out[#out+1]=type(g2)=="table" and g2.id or g2 end; return table.concat(out,",") end
    check(idsOf(s7.regions[3].groups)=="1" and idsOf(s7.regions[3].pvpGroups)=="3,4,junk","open drops groups older than 30 days from both lists")
    local s8
    s8,store=Store.open({version=1,regions={[3]={players={},groups={group(1,1)},pvpGroups={pvpGroup(2,1)},nextGroupId=3}}})
    check(#s8.regions[3].groups==1 and #s8.regions[3].pvpGroups==1,"without a clock open trims nothing")
    store.beginGroup(3,PARTY,40*DAY)
    check(idsOf(s8.regions[3].groups)=="3" and #s8.regions[3].pvpGroups==0,"a PvE write trims the PvP list too")
    s8.regions[3].pvpGroups[1]=pvpGroup(7,1)
    store.pvp.begin(3,BG,41*DAY)
    check(idsOf(s8.regions[3].pvpGroups)=="8","a PvP write trims old PvP groups")
    s8.regions[3].pvpGroups[#s8.regions[3].pvpGroups+1]=pvpGroup(9,1)
    store.trim(41*DAY)
    check(idsOf(s8.regions[3].pvpGroups)=="8","trim runs on the PvP list")
    local s9
    s9,store=Store.open({version=1,regions={[3]={players={Gone={name="Gina Test",lastAt=1}},groups={},pvpGroups="junk"}}},{now=function() return now end})
    check(s9.regions[3].players.Gone==nil and s9.regions[3].pvpGroups=="junk","a bad PvP list does not stop the PvE trim")
    s9,store=Store.open({version=1,regions={[3]={players={Gone={name="Gina Test",lastAt=1}},groups="junk",pvpGroups={pvpGroup(1,1)}}}},{now=function() return now end})
    check(#s9.regions[3].pvpGroups==0 and s9.regions[3].groups=="junk" and s9.regions[3].players.Gone~=nil,"a bad PvE list does not stop the PvP trim, and PvE rows are left")

    -- Open with a clock cuts oversized lists: 30 PvP groups of 80 members, 60 PvE groups of 80.
    local pl,pe={},{}
    for i=1,35 do pl[i]=pvpGroup(i,now-i,crowd(100)) end
    for i=1,65 do pe[i]=group(100+i,now-i,crowd(100)) end
    local s10=Store.open({version=1,regions={[3]={players={},groups=pe,pvpGroups=pl}}},{now=function() return now end})
    local cut=s10.regions[3]
    check(#cut.pvpGroups==30 and cut.pvpGroups[1].id==1 and cut.pvpGroups[30].id==30 and #cut.pvpGroups[1].members==80 and cut.pvpGroups[1].members[1].guid=="O-21"
        and #cut.pvpGroups[30].members==80,"open caps a PvP list at 30 groups of 80 members")
    check(#cut.groups==60 and #cut.groups[1].members==80 and cut.groups[1].members[1].guid=="O-21","and a PvE list at 60 groups of 80")
    local s11
    s11,store=Store.open({version=1,regions={[3]={players={},groups={},pvpGroups={pvpGroup(1,now-1,crowd(100)),pvpGroup(2,now-2,crowd(100))}}}})
    check(#s11.regions[3].pvpGroups[1].members==100 and #store.pvp.groups(3)[2].members==100,"without a clock open leaves them as they are")
    store.pvp.begin(3,BG,now)
    check(#s11.regions[3].pvpGroups[2].members==80,"the first write cuts them")

    -- A PvP write never touches player rows; Friend rows stay as they are.
    local rows={Fri={name="Fran Test",lastAt=1,days=9,runs=3},Old={name="Olly Test",lastAt=now-5,days=2}}
    local s12
    s12,store=Store.open({version=1,regions={[3]={players=rows,groups={}}}},{isFriend=isFriend})
    local rowsBefore=deepCopy(rows)
    local mid=store.pvp.begin(3,BG,now)
    check(store.pvp.noteMember(3,member("P-1"),now,"2026-12-01")==false and store.pvp.noteMember(3,{guid="Fri",name="Fran Test",class="MAGE"},now,"2026-12-02")==false
        and store.pvp.noteMember()==false and same(rows,{Fri=rowsBefore.Fri,Old=rowsBefore.Old}),"the PvP noteMember stub records nothing")
    check(store.pvp.member(3,mid,{guid="Fri",name="Fran Test",class="MAGE"},now+1)==true and store.pvp.member(3,mid,{guid="P-1",name="Alice Test"},now+1)==true
        and store.pvp["end"](3,mid,now+2)==true and store.pvp.clear(3)==true,"PvP writes and a clear go through")
    check(same(rows,rowsBefore) and store.player(3,"P-1")==nil and store.player(3,"Fri").days==9,"player rows are untouched, the Friend's included")
    store.trim(now+40*DAY)
    check(rows.Fri~=nil and rows.Old==nil and rows.Fri.days==9,"a trim still drops the stranger and keeps the Friend")
end

-- Boot: P.Init opens the store beside the achievement store.
do
    local function login(o)
        local cfg={region=3,time=o.time or 100*DAY,db=o.db}
        local q,s,e=H.fresh(root,nil,nil,cfg)
        e.WhowhoGroupDB=o.group
        if o.hook then o.hook(q,e,s) end
        s:event("ADDON_LOADED","WhoWho")
        return q,s,e
    end
    local function book()
        local q=login{time=100}
        assert(q.manual.store.add({region=3,fullName="Fran Test",membership="friend",identityState="resolved",guid="FriOld",note="No note"},100))
        assert(q.manual.store.add({region=3,fullName="Olly Test",membership="blacklist",identityState="resolved",guid="Old",note="No note",reasonIds={"griefing"}},100))
        return deepCopy(q.manual.store.export())
    end
    local saved=book()
    local q,_,e=login{db=deepCopy(saved)}
    check(q.initialized and type(e.WhowhoGroupDB)=="table" and e.WhowhoGroupDB.version==1 and q.GroupStore.active~=nil,"an old save without the table loads and opens it")
    check(e.WhowhoAchievementDB~=nil and q.Launcher.button~=nil,"the rest of boot ran")

    local group={version=1,regions={[3]={players={FriOld={name="Fran Test",lastAt=1,days=9},Old={name="Olly Test",lastAt=1,days=9},
        Gone={name="Gina Test",lastAt=1,days=9},Nameless={lastAt=1,days=9},Fresh={name="Finn Test",lastAt=100*DAY-5}},groups={}}}}
    q,_,e=login{db=deepCopy(saved),group=group}
    local rows=e.WhowhoGroupDB.regions[3].players
    check(e.WhowhoGroupDB==group and rows.FriOld~=nil and rows.Old==nil and rows.Gone==nil and rows.Fresh~=nil,"open trims with the address book: the Friend stays, the Blacklist entry and the stranger go")
    check(rows.Nameless~=nil and rows.Nameless.days==9,"an old row without a name is kept")

    group={version=1,regions={[3]={players={Gone={name="Gina Test",lastAt=1}},groups={}}}}
    login{db="not a book",group=group}
    check(group.regions[3].players.Gone~=nil,"without a readable address book nothing is trimmed")

    -- A renamed Friend: the row carries the newest name, the address book the old one under the same guid.
    local q2=login{time=100}
    assert(q2.manual.store.add({region=3,fullName="Old Name",membership="friend",identityState="resolved",guid="Ren",note="No note"},100))
    local renamed=deepCopy(q2.manual.store.export())
    group={version=1,regions={[3]={players={Ren={name="New Name",lastAt=1,days=7,announced=2},Gone={name="Gina Test",lastAt=1,days=9}},groups={}}}}
    q,_,e=login{db=deepCopy(renamed),group=group}
    rows=e.WhowhoGroupDB.regions[3].players
    check(rows.Ren~=nil and rows.Ren.days==7 and rows.Ren.announced==2 and rows.Gone==nil,"open keeps a renamed Friend's row and still drops a stranger")
    q.GroupStore.active.noteMember(3,{guid="Str",name="Sam Test"},100*DAY,"2026-12-01")
    check(q.GroupStore.active.clear(3)==true and rows.Ren~=nil and rows.Ren.days==7 and rows.Str==nil,"clear keeps a renamed Friend's row and drops a stranger")

    -- By guid: a renamed Blacklist player and a stranger with a Friend's name are not Friends.
    local q3=login{time=100}
    assert(q3.manual.store.add({region=3,fullName="Fran Test",membership="friend",identityState="resolved",guid="FriOld",note="No note"},100))
    assert(q3.manual.store.add({region=3,fullName="Old Bad",membership="blacklist",identityState="resolved",guid="Bl",note="No note",reasonIds={"griefing"}},100))
    local mixed=deepCopy(q3.manual.store.export())
    group={version=1,regions={[3]={players={Bl={name="New Bad",lastAt=1,days=4},Oth={name="Fran Test",lastAt=1,days=5},FriOld={name="Fran Test",lastAt=1,days=6}},groups={}}}}
    q,_,e=login{db=deepCopy(mixed),group=group}
    rows=e.WhowhoGroupDB.regions[3].players
    check(rows.Bl==nil and rows.Oth==nil and rows.FriOld~=nil,"open drops a renamed Blacklist player and a stranger with a Friend's name, keeps the Friend")
    q.GroupStore.active.noteMember(3,{guid="Bl",name="Newer Bad"},100*DAY,"2026-12-01")
    q.GroupStore.active.noteMember(3,{guid="Oth",name="Fran Test"},100*DAY,"2026-12-01")
    check(q.GroupStore.active.clear(3)==true and rows.Bl==nil and rows.Oth==nil and rows.FriOld~=nil,"clear drops them too and keeps the Friend")

    -- A Friend whose guid is known only through lastKnown (observed, never saved on the record).
    local q4=login{time=100}
    local seen=assert(q4.manual.store.add({region=3,fullName="Lena Seen",membership="friend",identityState="resolved",note="No note"},100))
    assert(q4.manual.store.observe(seen.id,3,"Lena Seen","Seen","Target",101,"MAGE"))
    local observed=deepCopy(q4.manual.store.export())
    assert(q4.manual.store.get(seen.id).guid==nil)
    group={version=1,regions={[3]={players={Seen={name="Lena Seen",lastAt=1,days=3},Gone={name="Gina Test",lastAt=1,days=9}},groups={}}}}
    q,_,e=login{db=deepCopy(observed),group=group}
    rows=e.WhowhoGroupDB.regions[3].players
    check(rows.Seen~=nil and rows.Seen.days==3 and rows.Gone==nil,"open keeps a Friend known only by lastKnown guid")
    q.GroupStore.active.noteMember(3,{guid="Str",name="Sam Test"},100*DAY,"2026-12-01")
    check(q.GroupStore.active.clear(3)==true and rows.Seen~=nil and rows.Seen.days==3 and rows.Str==nil,"clear keeps it too")

    -- A typed Friend with no guid at all: the name finds it while no record owns the row's guid.
    local q5=login{time=100}
    assert(q5.manual.store.add({region=3,fullName="Tina Typed",membership="friend",identityState="resolved",note="No note"},100))
    local typed=deepCopy(q5.manual.store.export())
    group={version=1,regions={[3]={players={Typ={name="Tina Typed",lastAt=1,days=8},Gone={name="Gina Test",lastAt=1,days=9}},groups={}}}}
    q,_,e=login{db=deepCopy(typed),group=group}
    rows=e.WhowhoGroupDB.regions[3].players
    check(rows.Typ~=nil and rows.Typ.days==8 and rows.Gone==nil,"open keeps a typed Friend with no guid")
    q.GroupStore.active.noteMember(3,{guid="Str",name="Sam Test"},100*DAY,"2026-12-01")
    check(q.GroupStore.active.clear(3)==true and rows.Typ~=nil and rows.Typ.days==8 and rows.Str==nil,"clear keeps it too")

    -- Accepted: a stranger carrying a guid-less Friend's name is kept (the Friend may be that player).
    group={version=1,regions={[3]={players={Oth={name="Tina Typed",lastAt=1,days=5}},groups={}}}}
    q,_,e=login{db=deepCopy(typed),group=group}
    rows=e.WhowhoGroupDB.regions[3].players
    check(rows.Oth~=nil and rows.Oth.days==5,"open keeps a stranger row named like a guid-less Friend")
    q.GroupStore.active.noteMember(3,{guid="Oth2",name="Tina Typed"},100*DAY,"2026-12-01")
    check(q.GroupStore.active.clear(3)==true and rows.Oth~=nil and rows.Oth2~=nil,"clear keeps it too")

    -- A Friend whose lastKnown guid differs from the row's: same name, another character.
    group={version=1,regions={[3]={players={Seen={name="Lena Seen",lastAt=1,days=3},Other={name="Lena Seen",lastAt=1,days=4}},groups={}}}}
    q,_,e=login{db=deepCopy(observed),group=group}
    rows=e.WhowhoGroupDB.regions[3].players
    check(rows.Seen~=nil and rows.Other==nil,"open drops a same-name row whose guid differs from the Friend's lastKnown guid")
    q.GroupStore.active.noteMember(3,{guid="Other",name="Lena Seen"},100*DAY,"2026-12-01")
    check(q.GroupStore.active.clear(3)==true and rows.Seen~=nil and rows.Other==nil,"clear drops it too")

    local bad={version=2,regions={[3]={players={Gone={name="Gina Test",lastAt=1}}}}}
    local before=deepCopy(bad)
    q,_,e=login{db=deepCopy(saved),group=bad}
    check(e.WhowhoGroupDB==bad and same(bad,before) and q.GroupStore.active==nil and q.initialized,"an unreadable table is kept as it is and boot goes on")

    local reports={}
    q,_,e=login{db=deepCopy(saved),hook=function(p,env,s)
        s.errorHandler=function(err) reports[#reports+1]=err end
        p.GroupStore.open=function() error("boom group") end
    end}
    check(#reports==1 and tostring(reports[1]):find("boom group",1,true),"a throwing open is reported once")
    check(e.WhowhoGroupDB==nil and q.initialized and e.WhowhoAchievementDB~=nil and q.Launcher.button~=nil,"the global is untouched and the later steps ran")
end

-- Batching: writes do not trim while store.batching is set; the caller trims once, and plain writes trim again afterwards.
do
    local _,store=fresh()
    store.noteMember(3,member("Player-Old"),100*DAY,"2026-12-01")
    store.noteMember(3,member("Player-Old"),1,"2026-12-01")
    store.batching=true
    store.noteMember(3,member("Player-New"),100*DAY,"2026-12-02")
    check(store.player(3,"Player-Old")~=nil and store.beginGroup(3,{kind="party",place="Westfall"},100*DAY)~=nil
        and store.noteInstance(3,"Player-New",{id=36,name="Deadmines"},100*DAY,"2026-12-02")~=nil and store.player(3,"Player-Old")~=nil,
        "writes held back by batching do not trim")
    store.batching=false
    store.trim(100*DAY)
    check(store.player(3,"Player-Old")==nil and store.player(3,"Player-New")~=nil,"one trim afterwards drops the old row")
    store.noteMember(3,member("Player-Old2"),1,"2026-12-01")
    check(store.player(3,"Player-Old2")~=nil,"fixture: a row older than the cutoff survives while the clock is old")
    store.noteMember(3,member("Player-Third"),100*DAY,"2026-12-02")
    check(store.player(3,"Player-Old2")==nil,"with batching off a write trims again")
end

print(string.format("RESULT group-store %d passed 0 failed",count))
