-- A Friend seen again within the hour saves nothing. Simulated, not client-verified.
local root=arg[1] or "."
local unpack=table.unpack or unpack
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local config={region=3,time=10000}
local p,s,e=H.fresh(root,{automaticTarget=true,automaticMouseover=true},nil,config)
local clock,unit,guidReads,onGuidRead=0,nil,0,nil
local timer
e.C_Timer={NewTimer=function(_,fn) timer={fn=fn,Cancel=function() end}; return timer end}
e.GetTime=function() return clock end
e.InCombatLockdown=function() return false end
e.UnitExists=function() return unit~=nil end
e.UnitIsPlayer=function() return true end
e.GetUnitName=function() return unit.name end
e.UnitGUID=function() guidReads=guidReads+1; if onGuidRead then onGuidRead() end return unit.guid end
e.UnitClass=function() return "Class",unit.class end
e.UnitLevel=function() return unit.level end
e.UnitIsConnected=function() return true end
e.date=function() return "2026-11-18 12:30" end
s:event("ADDON_LOADED","WhoWho")
local A,S=p.manual,p.Shell
local targets=A.targetCheck
local function save(name)
    return assert(A.store.add({fullName=name,region=3,identityState="resolved",membership="friend",note="kept"},100))
end
local id=save("Ari North").id
A.refresh()
p.Toggle()

local changed,paints=0,0
p.Signals.on("bookChanged",function() changed=changed+1 end)
local paint=S.Refresh
S.Refresh=function(...) paints=paints+1; return paint(...) end

local function see(name,guid,class,level) unit={name=name,guid=guid,class=class,level=level} end
local function target()
    clock=clock+6
    s:event("PLAYER_TARGET_CHANGED")
end
local function hover()
    clock=clock+6
    s:event("UPDATE_MOUSEOVER_UNIT")
    clock=clock+0.3
    timer.fn()
end
local function item()
    for _,record in ipairs(A.records) do if record.id==id then return record end end
end
local function known() return A.store.get(id).lastKnown end
-- Runs one sighting and tells whether the book was saved.
local function saved(run)
    local db,store=e.WhowhoAddressBookDB,A.store
    changed,paints=0,0
    run()
    local kept=e.WhowhoAddressBookDB==db
    check(kept==(A.store==store),"the saved table and the store are replaced together")
    return not kept
end

see("Ari North","a","MAGE",42)
check(saved(target) and known().class.value=="MAGE" and known().level.at==10000,"a first sighting is saved")

-- Repeats within the hour: target, mouseover, manual check.
for _,case in ipairs({
    {"target",target,10100},
    {"mouseover",hover,10200},
    {"manual check",function() S.Select(item()); paints=0; S.checkStatus:Click() end,10300},
}) do
    local label=case[1]..": "
    config.time=case[3]
    check(not saved(case[2]),label.."a repeated sighting saves nothing")
    check(changed==1,label.."only the check's own rebuild signals, once")
    check(paints>=1,label.."the page repaints")
    check(item().onlineAt==case[3] and not known().onlineAt,label.."the session online time moves, the saved one waits for logout")
    check(item().observed and targets.observations[id].at==case[3],label.."the session sighting is kept")
end

-- The save step itself: today's "unchanged" answer, no signal.
local record=item()
local function yes() return true end
local function observe(guid,source,at,class,level,validate,hint,commit)
    return A.observe(record,guid,source,at,class,level,validate or yes,hint,commit)
end
local commits=0
local function commit() commits=commits+1 end
changed=0
local ok,wrote
check(not saved(function() ok,wrote=observe("a","Target",10400,"MAGE",42,nil,nil,commit) end),"a direct repeat saves nothing")
check(ok==true and wrote==false and commits==1 and changed==0,"it answers unchanged, keeps the session and signals nothing")

-- Ownership is still checked, and nothing of the session is kept when it fails.
local function refused(label,validate,restore)
    commits=0
    ok=observe("a","Target",10400,"MAGE",42,validate,nil,commit)
    restore()
    check(ok==false and commits==0,label)
end
local original=A.store
refused("a failed validation is refused",function() return false end,function() end)
config.region=1
refused("a changed region is refused",yes,function() config.region=3 end)
refused("a store replaced during validation is refused",
    function() A.store={get=original.get}; return true end,function() A.store=original end)
do
    local get=original.get
    refused("a record changed during validation is refused",function()
        original.get=function(key) local current=get(key); current.fullName="Bea North"; return current end
        return true
    end,function() original.get=get end)
end

-- A unit that changes on the last identity read of a repeat.
config.time=10500
guidReads=0
check(not saved(target),"a repeat before the changed unit")
local last,previous=guidReads,targets.observations[id]
config.time=10600
guidReads=0
onGuidRead=function() if guidReads==last then unit.guid="other" end end
check(not saved(target) and targets.observations[id]==previous and item().onlineAt==10500,"a unit changed during validation keeps nothing")
onGuidRead=nil

-- A name and guid conflict is still refused.
see("Ari North","x","MAGE",42)
check(not saved(target) and targets.observations[id]==previous,"a sighting under another guid is refused")
commits=0
check(observe("x","Target",10600,"MAGE",42,nil,nil,commit)==false and commits==0,"the save step refuses another guid")

-- Still saved.
see("Ari North","a","MAGE",43)
config.time=10700
check(saved(target) and known().level.value==43,"a new level is saved")
see("Ari North","a","PRIEST",43)
config.time=10800
check(saved(target) and known().class.value=="PRIEST","a new class is saved")
config.time=10800+3599
check(not saved(target),"just under an hour is still a repeat")
config.time=10800+3600
check(saved(target) and known().class.at==14400 and known().level.at==14400,"the same values are saved after an hour")
config.time=14500
check(saved(function() observe("a","Recent Allies",14500,nil,nil,nil,true) end) and known().sources.recentAlliesAt==14500,"a hint keeps the saving path")
check(saved(function() observe("a","Recent Allies",14600,"PRIEST",43,nil,true) end),"a hint with known values still saves")
do
    A.observeWho(record,"PRIEST",43,14600,yes)
    check(saved(function() A.observeWho(record,"PRIEST",43,14700,yes) end),"a newer Who row is still saved")
end
do
    local other=save("Bea North").id
    A.refresh()
    local row; for _,entry in ipairs(A.records) do if entry.id==other then row=entry end end
    config.time=14700
    assert(A.observe(row,"b","Chat",14700,"MAGE",44,yes))
    see("Bea North","b","MAGE",44)
    config.time=14800
    check(saved(target) and A.store.get(other).lastKnown.class.source=="Target","the same values from a stronger source are saved")
end

-- A Friend in the party, not targeted.
do
    config.time=15000
    local db,shown=e.WhowhoAddressBookDB,unit
    unit={name="Ari North",guid="a",class="PRIEST",level=43}
    local exists,size=e.UnitExists,e.GetNumSubgroupMembers
    e.UnitExists=function(token) return token=="party1" end
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return 1 end
    S.Select(item())
    paints=0
    S.checkStatus:Click()
    check(e.WhowhoAddressBookDB==db,"a repeat through the group saves nothing")
    check(item().onlineAt==15000 and item().presenceReport.source=="Party" and item().presenceReport.at==15000 and paints>=1,
        "the group repeat updates the session online time and the page")
    unit,e.UnitExists,e.GetNumSubgroupMembers=shown,exists,size
end

-- A record with its own guid refuses another one.
do
    local own=assert(A.store.add({fullName="Cia North",guid="own",region=3,identityState="resolved",membership="friend",note="kept"},100)).id
    A.refresh()
    local row; for _,entry in ipairs(A.records) do if entry.id==own then row=entry end end
    assert(A.observe(row,"own","Target",15000,"MAGE",10,yes))
    commits=0
    check(A.observe(row,"seen","Target",15000,"MAGE",10,yes,nil,commit)==false and commits==0,"a guid other than the record's own is refused")
end

-- A repeated Who answer: the Who note is saved as before, the level it already gave is not.
do
    local W=dofile(root.."/tests/addon/who_click_support.lua")(root)
    local other=assert(W.A.store.add({fullName="Dia North",region=3,identityState="resolved",membership="friend",note="kept"},100)).id
    W.A.refresh()
    assert(W.A.observe(W.item("Dia North"),"G-Dia","Target",100,"SHAMAN",nil,yes))
    local function ask()
        W.tick()
        W.S.Select(W.item("Dia North"))
        W.S.checkStatus:Click()
        W.answer("Dia North")
        local kept=W.A.store.get(other)
        return kept.lastKnown.level,kept.whoSeen.at,W.S.detail.attempt:GetText()
    end
    local level,noted,message=ask()
    check(level.source=="Who" and level.value==41 and level.at==noted,"a Who level is saved the first time")
    local again,later,second=ask()
    check(#W.sends==2 and later>noted and again.at==level.at,"a repeat through Who does not save the level again")
    check(message=="Found through Who." and second==message,"the status text is as before")
    assert(W.s.forbiddenCalls==0)
end

-- A source this build does not know is dropped on load, and never raises.
local book=s.namespace.AddressBook
local function friend(key,name,guid,extra)
    local result={id=key,schemaVersion=1,membership="friend",createdAt=1,updatedAt=1,identityState="resolved",region=3,fullName=name,
        lastKnown={id=key,region=3,name=name,guid=guid,
            class={value="MAGE",source="Target",at=1000},level={value=42,source="Chat",at=1500}}}
    for k,v in pairs(extra or {}) do result[k]=v end
    return result
end
local data={schemaVersion=1,nextId=4,drafts={},regions={[3]={
    friend(1,"Ari North","a"),friend(2,"ari north","c"),
    friend(3,"Bad North","d",{membership="blacklist",reasonIds={"other"}})}}}
do
    local odd=book.copy(data)
    odd.regions[3][1].lastKnown.class.source="Future"
    local store=assert(book.open(odd))
    check(not store.repeats(1,3,"Ari North","a","Target",1600,"MAGE") and store.observe(1,3,"Ari North","a","Target",1600,"MAGE"),
        "an unknown saved source is read as not saved")
    store=assert(book.open(data))
    -- Loading drops such a source, so plant it in the live record.
    store.eachActive(3,function(live) if live.id==1 then live.lastKnown.class.source="Future" end end)
    local fine,answer=pcall(store.repeats,1,3,"Ari North","a","Target",1600,"MAGE")
    check(fine and answer==true,"an unknown live source counts like a world sighting")
end

-- repeats answers true only when observe would keep every saved value.
local priority={Target=2,Mouseover=2,Chat=1,Who=0}
local function values(store)
    local out=store.export()
    for _,entry in pairs(out.regions[3]) do
        for _,field in ipairs({"class","level"}) do
            local seen=entry.lastKnown[field]
            seen.at,seen.source=nil,priority[seen.source]
        end
    end
    return out
end
local function same(a,b)
    if type(a)~="table" or type(b)~="table" then return a==b end
    for k,v in pairs(a) do if not same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local cases={
    {"both values",true,1,3,"Ari North","a","Chat",1600,"MAGE",42},
    {"class only",true,1,3,"Ari North","a","Target",1600,"MAGE",nil},
    {"equal source",true,1,3,"Ari North","a","Mouseover",1600,"MAGE",nil},
    {"weaker new source",true,1,3,"Ari North","a","Who",1600,"MAGE",42},
    {"level from the same source",true,1,3,"Ari North","a","Chat",1600,nil,42},
    {"stronger source for the level",false,1,3,"Ari North","a","Target",1600,nil,42},
    {"stronger source for one of two",false,1,3,"Ari North","a","Target",1600,"MAGE",42},
    {"new level",false,1,3,"Ari North","a","Chat",1600,"MAGE",43},
    {"new class",false,1,3,"Ari North","a","Chat",1600,"PRIEST",42},
    {"same time",true,1,3,"Ari North","a","Chat",1500,"MAGE",42},
    {"almost an hour",true,1,3,"Ari North","a","Target",4599,"MAGE",nil},
    {"an hour",false,1,3,"Ari North","a","Target",4600,"MAGE",nil},
    {"one stale field",false,1,3,"Ari North","a","Chat",4600,"MAGE",42},
    {"older time",false,1,3,"Ari North","a","Target",999,"MAGE",nil},
    {"another guid",false,1,3,"Ari North","b","Target",1600,"MAGE",nil},
    {"another name",false,1,3,"Zed North","a","Target",1600,"MAGE",nil},
    {"the case twin's name",false,1,3,"ari north","a","Target",1600,"MAGE",nil},
    {"name and guid of different records",false,2,3,"ARI NORTH","c","Target",1600,"MAGE",nil},
    {"the twin itself",true,2,3,"ari north","c","Target",1600,"MAGE",nil},
    {"another id",false,9,3,"Ari North","a","Target",1600,"MAGE",nil},
    {"another region",false,1,1,"Ari North","a","Target",1600,"MAGE",nil},
    {"a Blacklist entry",false,3,3,"Bad North","d","Target",1600,"MAGE",nil},
    {"neither class nor level",false,1,3,"Ari North","a","Target",1600,nil,nil},
}
for _,case in ipairs(cases) do
    local store=assert(book.open(data))
    local before,copy=store.export(),assert(book.open(data))
    local answer=store.repeats(unpack(case,3,10))
    check(answer==case[2],case[1]..": repeats is "..tostring(case[2]))
    check(same(store.export(),before),case[1]..": repeats writes nothing")
    if answer then
        local result,issue=copy.observe(unpack(case,3,10))
        check((result or issue=="unchanged") and same(values(copy),values(store)),case[1]..": observe keeps every value")
    end
end
do
    local store=assert(book.open(data))
    local good={1,3,"Ari North","a","Target",1600,"MAGE",42}
    local bad={false,true,{},"x",-1,0/0}
    for position=1,8 do
        for n=0,#bad do
            -- A missing class or level alone is a valid call.
            if n>0 or position<7 then
                local args={unpack(good,1,8)}
                args[position]=bad[n]
                local fine,answer=pcall(store.repeats,unpack(args,1,8))
                check(fine and answer==false,"argument "..position.." wrong ("..n..") is false, no error")
            end
        end
    end
end

check(H.forbiddenCalls==0,"no forbidden native call")
print(("RESULT friend-sighting-save %d passed"):format(count))
