-- A class named by an imported Blacklist text: shown last, never saved as the player's own, never shared, no Friend class.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/nameplate_support.lua")(root)
local check=T.check

do
    local s=T.fresh({})
    local P,A=s.e.WhowhoPreview,s.A
    local ledger=A.encounterLedger
    local same=true
    for k in pairs(P.GuildBlacklist.classes) do same=same and P.BlacklistTransfer.classes[k]==true end
    for k in pairs(P.BlacklistTransfer.classes) do same=same and P.GuildBlacklist.classes[k]==true end
    check(same,"the transfer's nine classes are the guild's nine")
    local function put(fields)
        local record={membership="blacklist",identityState="resolved",region=3,reasonIds={"spam"}}
        for k,v in pairs(fields) do record[k]=v end
        return assert(A.store.add(record,100))
    end
    local function item(id) for _,i in ipairs(A.records) do if i.id==id then return i end end end
    local only=put({fullName="Imp Only",importedClass="MAGE"})
    local shared=put({fullName="Imp Shared",importedClass="MAGE"})
    local who=put({fullName="Imp Who",importedClass="MAGE"}); assert(A.store.observeWho(who.id,3,"Imp Who",100,"PRIEST"))
    local cached=put({fullName="Imp Cached",importedClass="MAGE"})
    local known=put({fullName="Imp Known",importedClass="MAGE",membership="friend",guid="Player-1-known"})
    assert(A.store.observe(known.id,3,"Imp Known","Player-1-known","Target",100,"ROGUE")); assert(A.store.move(known.id,"blacklist",101,{"spam"}))
    ledger.cacheGuildClass(3,"Imp Cached","DRUID",nil,100)
    check(ledger.guildClass(3,"Imp Cached")=="DRUID","a cached class is set up")
    A.refresh()
    check(ledger.guildRowClass(3,"Imp Only")=="MAGE" and ledger.guildRowClass(3,"Imp Only",nil,nil,nil,"")=="MAGE","imported class shows in both orders")
    check(item(only.id).blacklistWhoClass=="MAGE" and item(only.id).blacklistSavedClass==nil,"the Personal row shows it, as a shown class and not a saved one")
    check(ledger.guildRowClass(3,"Imp Shared","HUNTER")=="HUNTER" and ledger.guildRowClass(3,"Imp Shared","HUNTER",nil,nil,"")=="HUNTER","the guild's shared class wins")
    check(ledger.guildRowClass(3,"Imp Who")=="PRIEST" and ledger.guildRowClass(3,"Imp Who",nil,nil,nil,"")=="PRIEST","the player's own Who answer wins")
    check(ledger.guildRowClass(3,"Imp Cached")=="DRUID","a class cache entry wins")
    check(item(known.id).blacklistSavedClass=="ROGUE" and ledger.guildRowClass(3,"Imp Known")=="ROGUE","a unit read wins")
    -- Never saved.
    check(A.store.find(3,"Imp Only").lastKnown==nil and A.store.find(3,"Imp Only").whoSeen==nil and ledger.guildClass(3,"Imp Only")==nil,"not written as an own class or into the class cache")
    -- A move to Friends: no Friend class from it.
    assert(A.store.move(only.id,"friend",200))
    A.refresh()
    check(item(only.id).class==nil and ledger.guildRowClass(3,"Imp Only")==nil and A.store.find(3,"Imp Only").lastKnown==nil,"a Friend gets no class from an imported one")
    -- A bad saved token never shows.
    local bad=put({fullName="Imp Bad"})
    local data=A.store.export(); data.regions[3][bad.id].importedClass="DEATHKNIGHT"
    A.store=s.namespace.AddressBook.open(data)
    check(ledger.guildRowClass(3,"Imp Bad")==nil,"a token outside the nine classes shows nothing")
end

-- Exporting the displayed class and importing it again colours only what had no colour.
do
    local s=T.fresh({})
    local P,A=s.e.WhowhoPreview,s.A
    local function put(fields)
        local record={membership="blacklist",identityState="resolved",region=3,reasonIds={"spam"}}
        for k,v in pairs(fields) do record[k]=v end
        return assert(A.store.add(record,100))
    end
    local coloured=put({fullName="Out Coloured",importedClass="MAGE"}); put({fullName="Out Plain"})
    A.refresh()
    local classes={}
    for _,i in ipairs(A.records) do classes[i.id]=P.RosterModel.DisplayClass(i,true) end
    local text=assert(P.BlacklistTransfer.encode(A.store,3,false,classes))
    local list=P.BlacklistTransfer.decode(text,3)
    local result=A.importBlacklist(list,false)
    check(result.updated==0 and result.unchanged==2,"an own export again changes nothing here: "..result.updated)
    check(A.store.find(3,"Out Plain").importedClass==nil and A.store.find(3,"Out Coloured").importedClass=="MAGE","the plain one stays plain")
end

-- Guild: neither an Add nor a share of such an entry sends a class.
do
    local G=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
    local b=G.bus()
    local a=b:client("Author")
    local peer=b:client("Receiver")
    b:advance(5)
    local scope=a.g.context()
    local record=assert(a.a.store.add({membership="blacklist",identityState="resolved",region=3,fullName="Imp Player",guid="Player-1-imp",
        reasonIds={"spam"},importedClass="MAGE"},100))
    local first=a.g.add("Imp Player",{"spam"},nil,scope)
    local second=G.share(a,a.a.store.get(record.id),scope,false)
    check((first=="shared" or first=="unchanged") and (second=="shared" or second=="unchanged"),"add and share both went through: "..tostring(first).."/"..tostring(second))
    b:advance(5)
    local sent=false
    for _,packet in ipairs(b.packets) do if packet.message:find("MAGE",1,true) then sent=true end end
    check(not sent and G.rows(a)["Imp Player"] and not G.rows(a)["Imp Player"].class and not G.rows(peer)["Imp Player"].class,"no class on the wire or in either guild row")
end

print(("RESULT blacklist-imported-class %d passed 0 failed"):format(T.count()))
