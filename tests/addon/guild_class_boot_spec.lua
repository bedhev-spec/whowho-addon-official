-- After a reload, a classless Personal Blacklist entry takes the class the Guild row would show from the saved class
-- cache at the first roster build, with no later trigger. Simulated boot; this does not establish in-game behavior.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check=T.check

local function item(A,name)
    for _,row in ipairs(A.records) do if row.fullName==name then return row end end
end

-- Session 1: a classless Personal entry and a cached class for the same name.
local _,_,e,A=T.fresh()
assert(A.store.add({fullName="Zed Persist",region=3,identityState="resolved",membership="blacklist",reasonIds={"other"},note=""},100))
A.refresh()
assert(A.encounterLedger.cacheGuildClass(3,"Zed Persist","MAGE","zg1",100))
A.refresh()
check(item(A,"Zed Persist").blacklistWhoClass=="MAGE","setup: the entry shows the cached class")

-- Session 2: the same saved tables, booted. Nothing rebuilds the roster after the first build.
local _,_,_,reloaded=T.fresh(nil,nil,e.WhowhoEncounterDB,A.store.export())
local row=item(reloaded,"Zed Persist")
check(row~=nil,"the saved entry is loaded")
check(row.blacklistWhoClass=="MAGE" and not row.blacklistSavedClass,"the cached class shows right after boot")
check(not reloaded.whoLookup.canCheckBlacklist(row),"and Check class is not offered for it")
check(reloaded.encounterLedger.available(),"the ledger is loaded")

-- A ledger the load refuses (unknown version) leaves the first roster as built: the entry loads, classless, no error.
local _,_,_,refused=T.fresh(nil,nil,{version=2,nextId=1,regions={}},A.store.export())
local bare=item(refused,"Zed Persist")
check(bare~=nil and bare.blacklistWhoClass==nil and refused.whoLookup.canCheckBlacklist(bare),"a refused ledger gives a classless entry that offers Check class")

-- The rebuild after the ledger loads sends no signal, and a boot without an address book (no region) still completes.
do
    local H=T.H
    local q,sim=H.fresh(root,nil,nil,{region=3,time=100})
    local signals,atLedger=0,nil
    q.Signals.on("bookChanged",function() signals=signals+1 end)
    local init=q.manual.encounterLedger.init
    q.manual.encounterLedger.init=function(...) local result=init(...); atLedger=signals; return result end
    local install,between=q.BlacklistBanner.installSightings,nil
    q.BlacklistBanner.installSightings=function(...) between=signals-atLedger; return install(...) end
    check(pcall(sim.event,sim,"ADDON_LOADED","WhoWho") and q.initialized,"setup: the boot completes")
    check(between==0,"the roster rebuild after the ledger loads sends no bookChanged")
    local bare,bareSim=H.fresh(root,nil,nil,{region=nil,time=100})
    check(pcall(bareSim.event,bareSim,"ADDON_LOADED","WhoWho") and bare.initialized and bare.manual.store==nil,"a boot without an address book completes")
end

print("RESULT guild_class_boot "..T.count().." passed")
