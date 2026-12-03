-- Store: open and validate, earn once, announce, key sets, and what an unreadable save keeps.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local p=H.fresh(root,nil,nil,{region=3,time=100})
local Store=p.AchievementStore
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
local function plain(value,seen)
    local kind=type(value)
    if kind=="function" or kind=="userdata" or kind=="thread" then return false end
    if kind~="table" then return true end
    if getmetatable(value) or seen[value] then return false end
    seen[value]=true
    for k,v in pairs(value) do
        if (type(k)~="string" and type(k)~="number") or not plain(v,seen) then return false end
    end
    seen[value]=nil
    return true
end
local function fresh()
    local saved,store=Store.open(nil)
    return saved,store
end

-- Open: no table makes a new one.
local saved,store=Store.open(nil)
check(type(saved)=="table" and saved.version==1 and type(saved.regions)=="table" and next(saved.regions)==nil,"nil gives a new table")
check(store and store.usable(3),"nil gives a usable store")
local good={version=1,regions={}}
local kept,s2=Store.open(good)
check(kept==good and s2~=nil,"a valid table is kept as is")

-- Open: wrong top-level types or another version leave the original untouched, with no store.
local function untouched(input,label)
    local before=deepCopy(input)
    local out,st=Store.open(input)
    check(out==input and st==nil and same(input,before),label.." kept untouched, engine off")
end
untouched({version=2,regions={[3]={earned={["a"]={at=1,announced=false}},keys={}}}},"version 2")
untouched({version=1},"missing regions")
untouched({version=1,regions="x"},"regions a string")
untouched({version="1",regions={}},"version a string")
untouched({regions={}},"missing version")
untouched({version=0,regions={}},"version 0")
untouched({},"empty table")
do
    local out,st=Store.open("junk")
    check(out=="junk" and st==nil,"a non-table is returned as is")
    out,st=Store.open(true)
    check(out==true and st==nil,"true is returned as is")
end

-- Region: only a positive integer is usable, and nothing is created for others.
saved,store=fresh()
for _,region in ipairs({0,-1,1.5,"3",true,math.huge,0/0}) do
    check(not store.usable(region),"region "..tostring(region).." unusable")
    check(store.earn(region,"x",10)==false and not store.isEarned(region,"x"),"no earn for "..tostring(region))
    check(store.addKey(region,"k","z",5)==0 and store.keyCount(region,"k")==0,"no key for "..tostring(region))
    check(not store.markAnnounced(region,"x") and #store.unannounced(region,{"x"})==0,"nothing to announce for "..tostring(region))
end
check(not store.usable(nil) and store.earn(nil,"x",10)==false,"nil region unusable")
check(next(saved.regions)==nil,"unusable regions create no bucket")
check(store.usable(1) and store.usable(3),"positive integers are usable")

-- Read-only calls on an unseen region create no bucket.
check(not store.isEarned(7,"x") and store.keyCount(7,"x")==0 and #store.unannounced(7,{"x"})==0 and not store.markAnnounced(7,"x"),"reads on an unseen region")
check(saved.regions[7]==nil and next(saved.regions)==nil,"reads create no bucket")
do
    local probe={version=1,regions={[3]={}}}
    local _,ps=Store.open(probe)
    check(ps.usable(3) and ps.usable(9),"usable on an empty bucket and an unseen region")
    check(probe.regions[3].earned==nil and probe.regions[3].keys==nil,"usable fills nothing in an existing bucket")
    check(probe.regions[9]==nil and next(probe.regions)==3 and next(probe.regions,3)==nil,"usable creates no bucket")
    ps.isEarned(3,"x"); ps.keyCount(3,"x"); ps.unannounced(3,{"x"}); ps.markAnnounced(3,"x")
    check(probe.regions[3].earned==nil and probe.regions[3].keys==nil,"reads fill nothing in an existing bucket")
end

-- Earn once.
check(store.earn(3,"a.one",1000)==true,"first earn")
check(store.isEarned(3,"a.one") and not store.isEarned(3,"a.two") and not store.isEarned(4,"a.one"),"earned in region 3 only")
check(saved.regions[3].earned["a.one"].at==1000 and saved.regions[3].earned["a.one"].announced==false,"row holds time and announced=false")
check(store.earn(3,"a.one",2000)==false and saved.regions[3].earned["a.one"].at==1000,"second earn changes nothing")
check(store.earn(3,nil,5)==false and store.earn(3,7,5)==false and store.earn(3,"a.bad","now")==false and store.earn(3,"a.nan",0/0)==false,"bad id or time never earns")
for _,at in ipairs({math.huge,-math.huge,-1,1.5}) do
    check(store.earn(3,"a.time",at)==false and not store.isEarned(3,"a.time"),"time "..tostring(at).." never earns")
end
check(store.earn(3,"a.zero",0)==true and saved.regions[3].earned["a.zero"].at==0,"time 0 earns")
check(store.earn(4,"a.one",3000) and saved.regions[4].earned["a.one"].at==3000,"regions are separate")

-- Announce.
check(not store.markAnnounced(3,"a.two"),"unknown id cannot be announced")
check(store.earn(3,"a.two",1001) and store.earn(3,"a.three",1002) and store.earn(3,"a.four",1003),"more earns")
check(table.concat(store.unannounced(3,{"a.four","a.one","a.three","a.nope","a.two"}),",")=="a.four,a.one,a.three,a.two","unannounced keeps the order given")
check(store.markAnnounced(3,"a.three")==true and saved.regions[3].earned["a.three"].announced==true,"markAnnounced persists")
check(table.concat(store.unannounced(3,{"a.four","a.one","a.three","a.two"}),",")=="a.four,a.one,a.two","announced id leaves the list")
check(#store.unannounced(3,"bad")==0 and #store.unannounced(5,{"a.one"})==0,"bad list or empty region gives nothing")

-- Key sets: cap, duplicates, per id and region.
check(store.addKey(3,"z.zones","Elwynn",3)==1,"first key")
check(store.addKey(3,"z.zones","Elwynn",3)==1 and store.keyCount(3,"z.zones")==1,"duplicate key ignored")
check(store.addKey(3,"z.zones","Durotar",3)==2 and store.addKey(3,"z.zones","Tirisfal",3)==3,"keys grow to the cap")
check(store.addKey(3,"z.zones","Barrens",3)==3 and store.keyCount(3,"z.zones")==3,"cap reached: size stays")
check(saved.regions[3].keys["z.zones"].Barrens==nil,"nothing stored beyond the cap")
check(store.addKey(3,"z.zones","Elwynn",3)==3,"a known key at the cap changes nothing")
check(store.keyCount(3,"z.other")==0 and store.keyCount(4,"z.zones")==0,"other id and region have no keys")
check(store.addKey(3,"z.zones","x",0)==0 and store.addKey(3,"z.zones","x",1.5)==0 and store.addKey(3,"z.zones",5,3)==0
    and store.addKey(3,7,"x",3)==0,"bad cap, key or id stores nothing")
check(saved.regions[3].keys["z.zones"].x==nil,"bad arguments store nothing")
check(store.addKey(4,"z.zones","Elwynn",1)==1 and store.addKey(4,"z.zones","Durotar",1)==1 and saved.regions[4].keys["z.zones"].Durotar==nil,"cap 1")

-- earnedAt: the time of a readable row only, and a read creates nothing.
do
    local probe={version=1,regions={[3]={earned={good={at=42,announced=true},flag=true,text="x",timeless={announced=false},
        badtime={at="soon"}},keys={}},[5]="junk"}}
    local _,ps=Store.open(probe)
    check(ps.earnedAt(3,"good")==42,"earnedAt of a readable row")
    check(ps.earnedAt(3,"flag")==nil and ps.earnedAt(3,"text")==nil and ps.earnedAt(3,"timeless")==nil and ps.earnedAt(3,"badtime")==nil,"unreadable rows have no time")
    check(ps.earnedAt(3,"none")==nil and ps.earnedAt(3,nil)==nil,"unknown id has no time")
    check(ps.earnedAt(5,"good")==nil and ps.earnedAt(0,"good")==nil and ps.earnedAt(nil,"good")==nil,"unusable region has no time")
    check(ps.earnedAt(9,"good")==nil and probe.regions[9]==nil,"an unseen region creates nothing")
    check(ps.earn(3,"fresh",7) and ps.earnedAt(3,"fresh")==7,"earnedAt follows earn")
end
-- validTime: finite whole seconds, 0 or more.
check(Store.validTime(0) and Store.validTime(1764400000),"validTime accepts whole seconds")
for _,bad in ipairs({-1,1.5,math.huge,-math.huge,0/0,"1",true}) do check(not Store.validTime(bad),"validTime rejects "..tostring(bad)) end
check(not Store.validTime(nil),"validTime rejects nil")

-- Unknown ids and extra fields survive; unreadable rows are kept, block, and break nothing else.
local weird={version=1,extra="kept",regions={
    [3]={extra=1,earned={
        ["future.id"]={at=5,announced=true,note="newer"},
        ["flag.true"]=true,
        ["text.row"]="x",
        ["half.row"]={at=7},
        ["good.row"]={at=8,announced=false},
        },
        keys={["future.keys"]={a=true},["bad.keys"]="x",["list.keys"]=5}},
    [5]="junk",
    [6]={earned="x",keys={}},
    [7]={earned={},keys=7},
    [8]={earned={["only.keys"]=false}},
    [9]={keys={}},
}}
local before=deepCopy(weird)
local out,ws=Store.open(weird)
check(out==weird and ws,"table with unknown content opens")
check(ws.earn(3,"flag.true",9)==false and weird.regions[3].earned["flag.true"]==true,"true row blocks earn and is kept")
check(ws.earn(3,"text.row",9)==false and weird.regions[3].earned["text.row"]=="x","text row blocks earn and is kept")
check(ws.earn(3,"half.row",9)==false and weird.regions[3].earned["half.row"].at==7 and weird.regions[3].earned["half.row"].announced==nil,"row without announced blocks earn")
check(ws.earn(3,"future.id",9)==false and weird.regions[3].earned["future.id"].note=="newer","newer row survives")
check(ws.isEarned(3,"flag.true") and ws.isEarned(3,"text.row") and ws.isEarned(3,"half.row"),"unreadable rows count as earned")
check(not ws.markAnnounced(3,"flag.true") and not ws.markAnnounced(3,"text.row") and weird.regions[3].earned["flag.true"]==true,"unreadable rows cannot be marked")
check(ws.markAnnounced(3,"half.row") and weird.regions[3].earned["half.row"].announced==true,"a readable row can be marked")
weird.regions[3].earned["half.row"].announced=nil
check(table.concat(ws.unannounced(3,{"flag.true","text.row","half.row","future.id","good.row","none"}),",")=="good.row","only a table with announced=false is emitted")
check(ws.earn(3,"new.id",10)==true and weird.regions[3].earned["new.id"].at==10,"other ids still earn")
check(ws.addKey(3,"bad.keys","x",3)==0 and weird.regions[3].keys["bad.keys"]=="x","non-table keys are never overwritten")
check(ws.addKey(3,"list.keys","x",3)==0 and weird.regions[3].keys["list.keys"]==5,"number keys are never overwritten")
check(ws.keyCount(3,"bad.keys")==0,"non-table keys count as none")
check(ws.addKey(3,"future.keys","b",3)==2 and weird.regions[3].keys["future.keys"].a==true,"existing keys are extended in place")
check(ws.addKey(3,"fresh.keys","b",3)==1,"other ids still get keys")
for _,region in ipairs({5,6,7}) do
    check(not ws.usable(region) and ws.earn(region,"x",1)==false and ws.addKey(region,"x","k",3)==0,"wrong-typed region "..region.." is off")
end
check(weird.regions[5]=="junk" and weird.regions[6].earned=="x" and weird.regions[7].keys==7,"wrong-typed buckets are untouched")
check(ws.usable(8) and ws.earn(8,"x",1)==true and ws.earn(8,"only.keys",1)==false and weird.regions[8].keys~=nil,"bucket with a missing part is filled in")
check(ws.addKey(9,"k","z",2)==1 and weird.regions[9].earned~=nil,"bucket without earned is filled in")
check(weird.extra=="kept" and weird.regions[3].extra==1,"extra fields are kept")
-- Everything not touched above is identical to the input.
local rest=deepCopy(weird)
rest.regions[3].earned["new.id"],rest.regions[3].keys["fresh.keys"],rest.regions[3].keys["future.keys"].b=nil,nil,nil
rest.regions[3].earned["half.row"].announced=nil
rest.regions[8].earned.x,rest.regions[8].keys=nil,nil
rest.regions[9]=before.regions[9]
check(same(rest,before),"unknown ids and unreadable rows survive unchanged")

-- A saved table holds plain values only and loads again in a second session.
saved,store=fresh()
store.earn(3,"r.one",100); store.earn(3,"r.two",101); store.markAnnounced(3,"r.one")
store.addKey(3,"r.zones","Elwynn",5); store.addKey(3,"r.zones","Durotar",5); store.earn(4,"r.one",102)
check(plain(saved,{}),"saved table holds plain values only")
local reloaded=deepCopy(saved)
local again,rs=Store.open(reloaded)
check(again==reloaded and rs.usable(3),"copy reopens")
check(rs.isEarned(3,"r.one") and rs.isEarned(3,"r.two") and rs.isEarned(4,"r.one"),"unlocks survive the reload")
check(table.concat(rs.unannounced(3,{"r.one","r.two"}),",")=="r.two","announced stays announced, the other waits")
check(rs.keyCount(3,"r.zones")==2 and rs.earn(3,"r.one",999)==false,"keys survive and earn stays once")
check(same(reloaded,saved),"reopening changes nothing")

-- Veteran flag: recorded once from the hint or an earned Thanks, never re-guessed.
do
    local fresh,fs=Store.open(nil)
    check(fresh.veteran==nil and fs.veteran()==false,"open alone records nothing")
    fs.recordVeteran(false)
    check(fresh.veteran==false and fs.veteran()==false,"no hint, no Thanks: not a veteran")
    fs.recordVeteran(true)
    check(fresh.veteran==false,"a recorded flag is never re-guessed")
    local vet,vs=Store.open(nil)
    vs.recordVeteran(true)
    check(vet.veteran==true and vs.veteran()==true,"the hint makes a veteran")
    local old,os_=Store.open({version=1,regions={[4]={earned={["whowho.thanks"]={at=5,announced=true}},keys={}}}})
    os_.recordVeteran(false)
    check(old.veteran==true and os_.veteran(),"an earned Thanks in any region makes a veteran")
    local junk,js=Store.open({version=1,regions={[4]="junk",[5]={earned="x"}}})
    js.recordVeteran(nil)
    check(junk.veteran==false,"unreadable buckets do not break the flag")
    local odd,ods=Store.open({version=1,regions={},veteran="yes"})
    ods.recordVeteran(true)
    check(odd.veteran==true,"a non-boolean flag is replaced")
end

print(string.format("RESULT achievement-store %d passed 0 failed",count))
