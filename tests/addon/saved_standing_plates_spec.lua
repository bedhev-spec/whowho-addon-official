-- A renamed saved player on a nameplate: the plate path shares the banner's rule. Simulated client; no in-game proof.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/nameplate_support.lua")(root)
local check,fresh,hostile,hostileGuid=T.check,T.fresh,T.hostile,T.hostileGuid

local function same(a,b)
    if type(a)~="table" or type(b)~="table" then return a==b end
    for key,value in pairs(a) do if not same(value,b[key]) then return false end end
    for key in pairs(b) do if a[key]==nil then return false end end
    return true
end
local function counted(s)
    local c={captures=0}
    local capture=s.A.captureBlacklistMetadata
    s.A.captureBlacklistMetadata=function(...) c.captures=c.captures+1; return capture(...) end
    return c
end

-- Control: the saved name on a plate alerts and captures.
do
    local s=fresh()
    local c=counted(s)
    s:add(hostile,hostileGuid)
    s:plate("nameplate1",hostile,hostileGuid,"Horde")
    check(s:live() and s.sounds()==1 and c.captures>0,"the saved name on a plate alerts and captures its metadata")
end

-- A renamed Blacklist player on a plate alerts once, is settled, and nothing is written under the new name.
do
    local s=fresh()
    local c=counted(s)
    s:add(hostile,hostileGuid)
    local before=s.A.store.export()
    s:plate("nameplate1","Brann Renamed",hostileGuid,"Horde")
    check(s:live() and s.sounds()==1 and s.e.WhowhoBlacklistLiveBanner.character:GetText()=="Brann Renamed","the renamed plate alerts once, by the name seen")
    check(c.captures==0 and same(s.A.store.export(),before),"nothing is captured or written under the new name")
    for _=1,60 do s:tick(1) end
    check(c.captures==0 and s.sounds()==1 and same(s.A.store.export(),before),"no retry runs and no second alert follows")
    s:removePlate("nameplate1")
    s:tick(3)
    s:plate("nameplate1","Brann Renamed",hostileGuid,"Horde")
    check(s.sounds()==1 and c.captures==0,"the plate back inside the cooldown does not alert again")
end

-- A renamed Friend on a plate is no alert; a Blacklist name under another GUID is none either.
do
    local s=fresh()
    assert(s.A.store.add({fullName="Frey Oldfriend",region=3,identityState="resolved",membership="friend",guid="Player-701-000000A1"},100))
    s:add(hostile,hostileGuid)
    s.A.refresh()
    s:plate("nameplate1","Frey Newfriend","Player-701-000000A1","Alliance")
    s:plate("nameplate2",hostile,"Player-701-000000A3","Horde")
    for _=1,10 do s:tick(1) end
    check(not s:live() and s.sounds()==0,"neither a renamed Friend nor a Blacklist name under another GUID alerts")
end

-- A renamed Friend named in the Guild list under the new name alerts as a Guild match (banner policy), also from a plate.
do
    local s=fresh({guildRows={["bran guilded"]={rev=0,reasonIds={"griefing"}}}})
    assert(s.A.store.add({fullName="Bart Oldfriend",region=3,identityState="resolved",membership="friend",guid="Player-701-000000A2"},100))
    s.A.refresh()
    s:plate("nameplate1","Bran Guilded","Player-701-000000A2","Alliance")
    check(s:live() and s.sounds()==1 and s.e.WhowhoBlacklistLiveBanner.reasons:GetText():find("Guild Blacklist",1,true),
        "a Friend under a Guild-listed new name alerts as the Guild row")
end

-- A name-saved entry whose GUID the ledger refuses is not tracked: no plate record, so no silent retry either.
do
    local s,n=T.plates()
    local rec=s:add(hostile,nil)
    local ledger=s.A.encounterLedger
    local id=assert(ledger.start({id=rec.id,name=hostile,guid=hostileGuid},3,100))
    ledger.observe(id,false,false,0,"The Barrens",nil,true)
    ledger.stop(id,0)
    local store=s.A.store
    check(n.record(store,3,{region=3,name=hostile,guid=hostileGuid})==rec.id,"setup: the GUID the entry was seen with is tracked")
    check(n.record(store,3,{region=3,name=hostile,guid="Player-701-000000B9"})==nil,"another GUID under the saved name is not tracked")
end

print("RESULT saved-standing-plates simulated "..T.count().." passed")
