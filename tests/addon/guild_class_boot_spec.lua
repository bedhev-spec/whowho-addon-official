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

print("RESULT guild_class_boot "..T.count().." passed")
