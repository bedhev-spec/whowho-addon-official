-- Address book facts: publish reports the roster, delete and move report a removed Blacklist entry.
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

-- A login with the real address book. Returns app, address book, env, controls, ids the listener received.
local function login(db,hook)
    local cfg={region=3,time=1000,db=db}
    local p,s,e=H.fresh(root,nil,nil,cfg)
    if hook then hook(p,s) end
    s:event("ADDON_LOADED","WhoWho")
    local got={}
    if p.Achievements then
        p.Achievements.listen(function(id) got[#got+1]=id end)
        for i=#got,1,-1 do got[i]=nil end
    end
    return p,p.manual,e,cfg,got
end
local serial=0
local function name()
    serial=serial+1
    return "Fr"..string.char(97+math.floor(serial/26),97+serial%26).." Tester"
end
local function save(A,section,fields)
    fields=fields or {}
    local record,issue=A.save(nil,section,fields.name or name(),"note",fields.role,fields.reasons or (section=="blacklist" and {"griefing"} or nil))
    assert(record,tostring(issue))
    return record
end
local function clear(got) for i=#got,1,-1 do got[i]=nil end end
local function earned(e)
    return e.WhowhoAchievementDB.regions[3].earned
end
local function item(A,id)
    for _,row in ipairs(A.records) do if row.id==id then return row end end
end

-- First friend: Hello, Stranger! right after the publish, once.
do
    local p,A,e,_,got=login()
    save(A,"friend")
    check(list(got)=="friend.hello-stranger","first friend, got "..list(got))
    check(earned(e)["friend.hello-stranger"].announced==false,"unlock is saved unannounced")
    save(A,"friend")
    check(list(got)=="friend.hello-stranger","a second friend earns nothing new")
    check(p.Achievements.state("friend.booked-solid")=="progress","progress follows the store")
end

-- A failed save gives no credit and no publish.
do
    local _,A,e,cfg,got=login()
    local before=e.WhowhoAddressBookDB
    check(A.save(nil,"friend","Solo Name Extra","note")==nil,"a three-part name is refused")
    check(#got==0 and e.WhowhoAddressBookDB==before,"refused name: no publish, no credit")
    cfg.region=4
    local record,issue=A.save(nil,"friend",name(),"note")
    check(record==nil and issue~=nil,"changed region refuses the save")
    check(#got==0 and e.WhowhoAddressBookDB==before,"changed region: no publish, no credit")
    cfg.region=3
    save(A,"friend")
    local same=A.save(nil,"friend","Fr"..string.char(97+math.floor(serial/26),97+serial%26).." Tester","note")
    check(same==nil,"a duplicate name is refused")
    check(list(got)=="friend.hello-stranger","only the real save earned, got "..list(got))
end

-- A friend with a role earns the role achievement.
do
    local _,A,_,_,got=login()
    save(A,"friend",{role="TANK"})
    check(list(got)=="friend.hello-stranger,friend.tank","friend with a role, got "..list(got))
end

-- A metadata-only publish with new class evidence earns the class achievement.
do
    local _,A,e,_,got=login()
    local record=save(A,"friend")
    clear(got)
    local before=e.WhowhoAddressBookDB
    local ok=A.publishPlayerEvidence({source="chat",name=record.fullName,guid=record.guid or "Player-77",region=3,class="MAGE",at=100})
    check(ok==true and e.WhowhoAddressBookDB~=before,"class evidence was published")
    check(list(got)=="class.mage" and earned(e)["class.mage"]~=nil,"class achievement from a metadata publish, got "..list(got))
end

-- Blacklist: adding earns Taking Names; deleting a resolved entry earns Forgive and Forget.
do
    local p,A,e,_,got=login()
    local record=save(A,"blacklist")
    check(list(got)=="blacklist.taking-names","first Blacklist entry, got "..list(got))
    check(A.delete(item(A,record.id))==true,"delete worked")
    check(list(got)=="blacklist.taking-names,blacklist.forgive","Forgive and Forget after the delete, got "..list(got))
    check(earned(e)["blacklist.taking-names"]~=nil and p.Achievements.state("blacklist.forgive")=="earned","earlier unlock kept")
end

-- Blacklist to Friends earns Forgive and Forget; Friend to Blacklist earns Taking Names and It's Complicated.
do
    local _,A,_,_,got=login()
    local record=save(A,"blacklist")
    clear(got)
    local moved=A.move(item(A,record.id))
    check(moved and moved.membership=="friend","moved to Friends")
    check(list(got)=="friend.hello-stranger,blacklist.forgive","Blacklist to Friends earns Forgive and Forget, got "..list(got))
end
do
    local _,A,_,_,got=login()
    local record=save(A,"friend")
    clear(got)
    local old=item(A,record.id)
    local moved=A.save(old,"blacklist",old.fullName,"note",nil,{"griefing"},true)
    check(moved and moved.membership=="blacklist","moved to Blacklist")
    check(list(got)=="blacklist.taking-names,blacklist.complicated","Friend to Blacklist earns Taking Names and It's Complicated, got "..list(got))
end

-- A Friend delete and a draft delete give no Forgive and Forget; the unlock of the friend stays.
do
    local p,A,e,_,got=login()
    local record=save(A,"friend")
    check(A.delete(item(A,record.id))==true,"friend deleted")
    check(list(got)=="friend.hello-stranger" and earned(e)["blacklist.forgive"]==nil,"Friend delete: no Forgive and Forget")
    check(p.Achievements.state("friend.hello-stranger")=="earned" and #A.records==0,"the unlock outlives the friend")
    local draft=A.save(nil,"friend","Draftonly","note")
    check(draft and draft.identityState=="unresolved","friend draft saved")
    check(A.delete(item(A,draft.id))==true,"draft deleted")
    check(earned(e)["blacklist.forgive"]==nil,"draft delete: no Forgive and Forget")
end

-- Editing a Friend (favorite, note) is not a move: no Forgive and Forget, nothing new.
do
    local _,A,e,_,got=login()
    local record=save(A,"friend",{role="TANK"})
    clear(got)
    local fav=A.setFavorite(item(A,record.id),true)
    check(fav and fav.favorite==true,"favorited")
    check(earned(e)["blacklist.forgive"]==nil and #got==0,"favorite: no Forgive and Forget, got "..list(got))
    local old=item(A,record.id)
    local edited=A.save(old,"friend",old.fullName,"other note","TANK")
    check(edited and edited.note=="other note","friend edited")
    check(earned(e)["blacklist.forgive"]==nil and #got==0,"friend edit: no Forgive and Forget, got "..list(got))
end

-- The engine is read at report time, not cached when the file loads.
do
    local p,A=login()
    local kinds={}
    p.Achievements={state=function() end,report=function(fact) kinds[#kinds+1]=fact.kind end}
    save(A,"friend")
    check(list(kinds)=="roster","a replaced engine receives the roster fact, got "..list(kinds))
end

-- An unresolved Blacklist entry (a draft) is not a resolved personal entry.
do
    local seed=login()
    local store=seed.manual.store
    local draft=assert(store.add({fullName="Draftbl",membership="blacklist",identityState="unresolved",note="No note",reasonIds={"griefing"}},100))
    local p,A,e,_,got=login(deepCopy(store.export()))
    local row=assert(p.manual.store.get(draft.id))
    local ok=A.delete(row)
    check(ok==true,"unresolved Blacklist entry deleted")
    check(earned(e)["blacklist.forgive"]==nil and #got==0,"draft delete: no Forgive and Forget")
end

-- Twenty-five friends: Booked Solid at the 25th, not before.
do
    local _,A,e,_,got=login()
    for _=1,24 do save(A,"friend") end
    check(earned(e)["friend.booked-solid"]==nil,"24 friends are not enough")
    save(A,"friend")
    check(earned(e)["friend.booked-solid"]~=nil and got[#got]=="friend.booked-solid","25 friends: Booked Solid")
end

-- A publish nested in the refresh of another counts once; the roster fact precedes the refresh.
do
    local p,A,e,_,got=login()
    local nested,seen=false,nil
    local hasSightings=A.targetCheck.hasSightings
    A.targetCheck.hasSightings=function(...)
        if not nested then
            nested=true
            seen=earned(e)["friend.hello-stranger"]~=nil
            save(A,"friend")
        end
        return hasSightings(...)
    end
    save(A,"friend")
    A.targetCheck.hasSightings=hasSightings
    check(nested and seen==true,"the outer fact was applied before its refresh ran")
    check(list(got)=="friend.hello-stranger","a nested publish earns once, got "..list(got))
    check(#A.records==2,"both friends are saved")
    local _,n=p.Achievements.state("friend.booked-solid")
    check(n==2,"the engine saw the nested store, progress "..tostring(n))
end

-- Facts come after the commit they describe: the store and the SavedVariable are already swapped.
do
    local p,A,e=login()
    local seen={}
    local report=p.Achievements.report
    p.Achievements.report=function(fact)
        local db=e.WhowhoAddressBookDB
        seen[#seen+1]={kind=fact.kind,region=fact.region,live=fact.store==A.store,saved=db and db.regions[3] and #db.regions[3]}
        return report(fact)
    end
    save(A,"friend")
    check(#seen==1 and seen[1].kind=="roster" and seen[1].region==3,"one roster fact per publish")
    check(seen[1].live and seen[1].saved==1,"the store and the SavedVariable are swapped when the fact arrives")
end
do
    local p,A,e=login()
    local blacklisted=save(A,"blacklist")
    local watch,at=blacklisted.id,{}
    local report=p.Achievements.report
    p.Achievements.report=function(fact)
        if fact.kind=="blacklistRemoved" then at[#at+1]={A.store.get(watch)} end
        return report(fact)
    end
    A.delete(item(A,blacklisted.id))
    check(#at==1 and at[1][1]==nil,"delete: the fact comes after the publish")
    local second=save(A,"blacklist")
    watch=second.id
    A.move(item(A,second.id))
    check(#at==2 and at[2][1]~=nil and at[2][1].membership=="friend","move: the fact comes after the publish")
end

-- No engine, or one that throws: saves still work.
do
    local told,std,sess={}
    local _,A=login(nil,function(p,s) p.Achievements=nil; sess,std=s,s.errorHandler; s.errorHandler=function(err) told[#told+1]=err end end)
    check(save(A,"friend") and #A.records==1,"no engine: the save works")
    check(#told>=1 and tostring(told[1]):find("Achievements",1,true),"no engine: the Fellowship re-read reports it")
    sess.errorHandler=std
    local toldB,stdB,sessB={}
    local _,B=login(nil,function(p,s) p.Achievements.report=function() error("boom") end; sessB,stdB=s,s.errorHandler; s.errorHandler=function(err) toldB[#toldB+1]=err end end)
    check(save(B,"friend") and #B.records==1,"a throwing engine does not break the save")
    check(#toldB>=1 and tostring(toldB[1]):find("boom",1,true),"the throwing engine is reported")
    sessB.errorHandler=stdB
end

print(string.format("RESULT achievement-roster %d passed 0 failed",count))
