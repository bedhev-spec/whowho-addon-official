-- Membership history: AddressBook entered counters and the It's Complicated / Fool Me Twice rules.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local Book=assert(loadfile(root.."/WhoWho/AddressBook.lua"))()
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
local function counts(record)
    local e=record.entered or {}
    return (e.friend or 0).."/"..(e.blacklist or 0)
end

-- Store level.
local function add(store,name,membership,extra)
    local input={fullName=name,region=3,identityState="resolved",membership=membership,note="n",
        reasonIds=membership=="blacklist" and {"other"} or nil}
    for k,v in pairs(extra or {}) do input[k]=v end
    return assert(store.add(input,100))
end
do
    local store=assert(Book.open())
    local r=add(store,"Ann North","friend",{entered={friend=9,blacklist=9}})
    check(counts(r)=="1/0","add counts one entry and ignores a caller history, got "..counts(r))
    local m=assert(store.move(r.id,"blacklist",200,{"spam"}))
    check(counts(m)=="1/1","move to Blacklist counts, got "..counts(m))
    local same=assert(store.move(r.id,"blacklist",300,{"other"}))
    check(counts(same)=="1/1","a Blacklist to Blacklist move counts nothing, got "..counts(same))
    check(counts(assert(store.move(r.id,"friend",400)))=="2/1","move back counts, got ")
    check(store.delete(r.id,3,"Ann North",nil)==true,"delete")
    local tomb=store.export().archived[r.id]
    check(tomb.entered and tomb.entered.friend==2 and tomb.entered.blacklist==1,"tombstone keeps the counters")
    check(tomb.membership==nil,"tombstone still has no membership")
    local back=add(store,"Ann North","blacklist")
    check(counts(back)=="2/2","re-add continues the tombstone history, got "..counts(back))
    check(store.export().archived[r.id].entered==nil,"the tombstone hands its history over")
    -- Delete and re-add again: the first tombstone is spent, the new one is the only match.
    check(store.delete(back.id,3,"Ann North",nil)==true,"second delete")
    check(counts(add(store,"Ann North","blacklist"))=="2/3","second re-add continues, got ")
    -- A reload keeps it.
    local again=assert(Book.open(store.export()))
    check(counts(assert(again.find(3,"Ann North")))=="2/3","history survives export and open")
end
do
    local store=assert(Book.open())
    -- Same name and GUID mismatch: another player, no history.
    local r=add(store,"Bob North","friend",{guid="g1"})
    store.delete(r.id,3,"Bob North","g1")
    check(counts(add(store,"Bob North","friend",{guid="g2"}))=="1/0","a different GUID inherits nothing")
    -- Two matching tombstones: conflict, no history.
    local x=add(store,"Cid North","friend",{guid="c1"})
    store.delete(x.id,3,"Cid North","c1")
    local data=store.export()
    data.archived[900]={id=900,region=3,fullName="Cid North",entered={friend=5}}
    data.nextId=901
    local s2=assert(Book.open(data))
    check(counts(add(s2,"Cid North","friend"))=="1/0","two matching tombstones give nothing")
    -- Another region never matches.
    local y=add(store,"Dee North","friend")
    store.delete(y.id,3,"Dee North",nil)
    check(counts(add(store,"Dee North","friend",{region=4}))=="1/0","another region inherits nothing")
    -- A draft counts its own entry.
    local draft=assert(store.add({fullName="Eve",identityState="unresolved",membership="friend",note="n"},100))
    check(counts(draft)=="1/0","a draft counts its entry")
    check(counts(assert(store.resolve(draft.id,3,"Eve North","ge",150)))=="1/0","resolving keeps the count")
end

-- Old saves: no history before this version, and loading changes nothing.
do
    local store=assert(Book.open())
    local old=add(store,"Fay North","blacklist")
    local x=add(store,"Gus North","friend")
    store.delete(x.id,3,"Gus North",nil)
    local data=store.export()
    data.regions[3][old.id].entered=nil
    data.archived[x.id].entered=nil
    local loaded=assert(Book.open(deepCopy(data)),"an old save loads")
    check(loaded.get(old.id).entered==nil,"loading adds no history")
    check(counts(add(loaded,"Gus North","friend"))=="1/0","an old tombstone gives no history")
    check(counts(assert(loaded.move(old.id,"friend",200)))=="1/0","an old record counts from its next change on")
end

-- A tombstone of another player is never inherited, and its history stays.
do
    local store=assert(Book.open())
    local a=add(store,"Hal North","friend")
    store.delete(a.id,3,"Hal North",nil)
    check(counts(add(store,"Ivy North","blacklist"))=="0/1","another name inherits nothing")
    local tomb=store.export().archived[a.id]
    check(tomb.entered and tomb.entered.friend==1,"the other tombstone keeps its history")
end
-- A Friend saved without a guid and re-added with one (target or menu pick) continues its history.
do
    local store=assert(Book.open())
    local a=add(store,"Jon North","friend")
    store.delete(a.id,3,"Jon North",nil)
    local readded=counts(add(store,"Jon North","blacklist",{guid="gj"}))
    check(readded=="1/1","a guid-less tombstone matches a guid add, got "..readded)
end
-- Corrupt history values never throw and count from 1.
do
    local store=assert(Book.open())
    local x=add(store,"Kim North","friend")
    local y=add(store,"Lou North","blacklist")
    local z=add(store,"Max North","friend")
    store.delete(z.id,3,"Max North",nil)
    local data=store.export()
    data.regions[3][x.id].entered=5
    data.regions[3][y.id].entered={friend="x",blacklist=true}
    data.archived[z.id].entered=5
    local s=assert(Book.open(data))
    local ok,m=pcall(s.move,x.id,"blacklist",200,{"spam"})
    check(ok and counts(m)=="0/1","a non-table history restarts on move, got "..tostring(m))
    ok,m=pcall(s.move,y.id,"friend",200)
    check(ok and m.entered.friend==1,"a text count restarts on move")
    ok,m=pcall(s.move,y.id,"blacklist",300,{"spam"})
    check(ok and m.entered.blacklist==1,"the boolean count restarts at 1")
    local added
    ok,added=pcall(add,s,"Max North","friend")
    check(ok and counts(added)=="1/0","a corrupt tombstone history is not inherited")
    check(Book.open(s.export())~=nil,"the book still opens")
end

-- Engine level, through the real address book and boot.
local serial=0
local function login(db)
    local p,s,e=H.fresh(root,nil,nil,{region=3,time=1000,db=db})
    s:event("ADDON_LOADED","WhoWho")
    local got={}
    p.Achievements.listen(function(id) got[#got+1]=id end)
    return p,p.manual,e,got
end
local function name()
    serial=serial+1
    return "Hi"..string.char(97+serial).." Tester"
end
local function save(A,section,n)
    local record,issue=A.save(nil,section,n or name(),"note",nil,section=="blacklist" and {"griefing"} or nil)
    assert(record,tostring(issue))
    return record
end
local function item(A,id)
    for _,row in ipairs(A.records) do if row.id==id then return row end end
end
local function has(got,id)
    for _,v in ipairs(got) do if v==id then return true end end
    return false
end
local function clear(got) for i=#got,1,-1 do got[i]=nil end end
local function moveTo(A,id)
    local old=item(A,id)
    if old.membership=="friend" then return assert(A.save(old,"blacklist",old.fullName,"note",nil,{"griefing"},true)) end
    return assert(A.move(old))
end
local COMPLICATED,TWICE="blacklist.complicated","blacklist.fool-me-twice"

do -- Friend moved to the Blacklist: Complicated only.
    local _,A,_,got=login()
    local r=save(A,"friend"); clear(got)
    moveTo(A,r.id)
    check(has(got,COMPLICATED) and not has(got,TWICE),"friend to Blacklist: Complicated, got "..list(got))
end
do -- Friend deleted, same player Blacklisted later: Complicated.
    local _,A,_,got=login()
    local n=name()
    local r=save(A,"friend",n); clear(got)
    assert(A.delete(item(A,r.id)))
    check(not has(got,COMPLICATED),"deleting a friend gives nothing")
    save(A,"blacklist",n)
    check(has(got,COMPLICATED) and not has(got,TWICE),"delete then Blacklist: Complicated, got "..list(got))
end
do -- Blacklist entry deleted and added again: Fool Me Twice, not Complicated.
    local _,A,_,got=login()
    local n=name()
    local r=save(A,"blacklist",n)
    check(not has(got,TWICE),"first entry gives nothing")
    assert(A.delete(item(A,r.id))); clear(got)
    save(A,"blacklist",n)
    check(has(got,TWICE) and not has(got,COMPLICATED),"delete then add again: Fool Me Twice, got "..list(got))
end
do -- Blacklist to Friend and back: Fool Me Twice and Complicated.
    local _,A,_,got=login()
    local r=save(A,"blacklist"); clear(got)
    moveTo(A,r.id)
    check(not has(got,TWICE) and not has(got,COMPLICATED),"Blacklist to Friend gives nothing, got "..list(got))
    moveTo(A,r.id)
    check(has(got,TWICE) and has(got,COMPLICATED),"and back: both, got "..list(got))
end
do -- A plain Blacklist entry and a plain Friend earn neither.
    local _,A,_,got=login()
    save(A,"blacklist"); save(A,"friend")
    check(not has(got,COMPLICATED) and not has(got,TWICE),"plain entries earn neither, got "..list(got))
end
do -- Old save: a Friend moved to the Blacklist is not credited; the past is not guessed.
    local store=assert(Book.open())
    add(store,"Old Friend","friend")
    local data=store.export()
    for _,r in pairs(data.regions[3]) do r.entered=nil end
    local _,A,_,got=login(data)
    clear(got)
    moveTo(A,A.records[1].id)
    check(not has(got,COMPLICATED) and not has(got,TWICE),"old friend moved: no credit, got "..list(got))
    check(A.records[1].membership=="blacklist","it was moved")
end
do -- Old Blacklist entry at boot: no credit either.
    local store=assert(Book.open())
    add(store,"Old Entry","blacklist")
    local data=store.export()
    for _,r in pairs(data.regions[3]) do r.entered=nil end
    local p,_,e=login(data)
    check(p.Achievements.state(COMPLICATED)=="locked" and p.Achievements.state(TWICE)=="locked","old entry: locked")
    check(e.WhowhoAchievementDB.regions[3].earned[COMPLICATED]==nil,"nothing stored")
end
do -- Corrupt counters on a saved Blacklist entry: boot and sweep survive, no credit.
    for _,bad in ipairs({5,{friend="x",blacklist=true},{friend=0.5,blacklist=-2}}) do
        local store=assert(Book.open())
        local r=add(store,"Odd Entry","blacklist")
        local data=store.export()
        data.regions[3][r.id].entered=bad
        local p=login(data)
        check(p.Achievements.state(COMPLICATED)=="locked" and p.Achievements.state(TWICE)=="locked","corrupt counters give no credit")
        check(p.Achievements.state("blacklist.taking-names")=="earned","the roster still counts")
    end
end
do -- The login sweep credits a saved history.
    local store=assert(Book.open())
    local r=add(store,"Back Again","friend")
    assert(store.move(r.id,"blacklist",200,{"spam"}))
    local _,_,e=login(store.export())
    check(e.WhowhoAchievementDB.regions[3].earned[COMPLICATED]~=nil,"sweep earns Complicated from the saved counters")
end

print(string.format("RESULT achievement-history %d passed 0 failed",count))
