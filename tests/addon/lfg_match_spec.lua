-- Group browser listings: LfgRead names and LfgMatch Blacklist and Friend matches, against the real lookups. Simulated client data.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
local L=dofile(root.."/tests/addon/lfg_support.lua")()
local check=T.check

local saved={version=1,scopes={["3:101"]={
    ["Guild Person"]={rev=0,reasonIds={"spam","fraud"}},
    ["Ünal Çelik"]={rev=0,reasonIds={"other"}},
}}}
local b=T.bus()
local c=b:client("Spec User",{shared=saved})
b:advance(5)
local p,s,e=c.p,c.s,c.e
local read,match=p.LfgRead,p.LfgMatch
T.add(c,"Veyra Ashfall",nil,"note",{"fraud"})
T.add(c,"Doran Vale",nil,"note",{"spam","other"})
T.add(c,"Élodie Brûlé",nil,"note",{"other"})
T.add(c,"Guild Person",nil,"note",{"fraud"})
assert(c.a.store.add({region=3,fullName="Mira Stone",identityState="resolved",membership="friend",note=""},100))
c.a.refresh()
local lookups=L.lookups(p,3)
check(lookups.guild~=nil,"setup: the Guild Blacklist is ready")

local function ids(list) return table.concat(list,",") end
local function namesOf(result)
    local out={}
    for _,entry in ipairs(result.names) do out[#out+1]=entry.name end
    return table.concat(out,",")
end
local function found(list)
    local out={}
    for _,m in ipairs(list) do out[#out+1]=m.name.."/"..(m.kind=="friend" and "friend" or m.source) end
    return table.concat(out,",")
end
local function matches(id)
    local result=read.listing(id)
    return match.find(result and result.names,lookups)
end

-- Read: leader first, no duplicate when the leader is also listed as a member.
L.listing(s,1,"Veyra Ashfall",{"Doran Vale","Veyra Ashfall","Mira Stone"})
check(namesOf(read.listing(1))=="Veyra Ashfall,Doran Vale,Mira Stone","the leader comes first and once, members follow")
-- No leader name: the members alone.
L.listing(s,2,nil,{"Doran Vale",{name="Veyra Ashfall",isLeader=true}})
check(namesOf(read.listing(2))=="Doran Vale,Veyra Ashfall","a listing without a leader name reads its members")
check(read.listing(2).names[2].leader==nil,"a name carries no leader flag")

-- Read: unusable names are skipped, the rest of the listing is kept.
L.listing(s,3,"Veyra",{"Veyra","Doran Vale","Solo","|cffff0000Bad Name|r","Two  Spaces",42,"Mira Stone"})
check(namesOf(read.listing(3))=="Doran Vale,Mira Stone","one-part, colour-coded, badly spaced and non-text names are skipped")
L.listing(s,4,s.secret,{},{numMembers=3})
s.listings[4].players={{name=s.secret},nil,{name="Doran Vale",isLeader=s.secret}}
check(namesOf(read.listing(4))=="Doran Vale","a secret name, a missing entry and a secret flag are skipped or read as false")
s.listings[4].info.numMembers=s.secret
check(namesOf(read.listing(4))=="","a secret member count reads no members")
s.listings[5]={info=s.secret}
check(read.listing(5)==nil and read.listing(99)==nil,"a secret or missing listing reads nothing")
local fakes=e.C_LFGList
e.C_LFGList=nil
check(read.listing(1)==nil,"no C_LFGList reads nothing")
e.C_LFGList={GetSearchResultInfo=function() error("client failure") end}
check(read.listing(1)==nil,"a failing client call reads nothing")
e.C_LFGList=fakes

-- Read: own and delisted listings are reported, still readable.
L.listing(s,6,"Veyra Ashfall",{"Veyra Ashfall"},{isDelisted=true})
L.listing(s,7,"Veyra Ashfall",{"Veyra Ashfall"},{hasSelf=true})
L.listing(s,8,"Veyra Ashfall",{"Veyra Ashfall"})
local delisted,own,plain=read.listing(6),read.listing(7),read.listing(8)
check(delisted.delisted and not delisted.own,"a delisted listing is reported as delisted")
check(own.own and not own.delisted,"the player's own listing is reported as own")
check(not plain.delisted and not plain.own,"a normal listing is neither")
s.listings[8].info.isDelisted=s.secret
s.listings[8].info.hasSelf=s.secret
check(not read.listing(8).delisted and not read.listing(8).own,"secret flags read as false")

-- Read: 40 members at most.
do
    local list={}
    for i=1,60 do list[i]={name=string.char(65+i%26,65+math.floor(i/26)%26).."xx Member"} end
    L.listing(s,9,list[1].name,list)
    s.lfgPlayerReads=0
    local result=read.listing(9)
    check(s.lfgPlayerReads==40,"at most 40 members are read")
    check(#result.names==40 and result.names[40].name==list[40].name,"the 40 first members are kept")
    s.listings[9].info.numMembers=math.huge
    s.lfgPlayerReads=0
    read.listing(9)
    check(s.lfgPlayerReads==40,"an absurd member count is still capped")
    s.listings[9].info.numMembers=-3
    check(namesOf(read.listing(9))==list[1].name,"a negative member count reads the leader only")
end

-- Match: leader, member, both, none; no difference between leader and member.
L.listing(s,10,"Veyra Ashfall",{"Veyra Ashfall","Clean One","Clean Two"})
check(found(matches(10))=="Veyra Ashfall/personal","a Personal Blacklist leader matches")
L.listing(s,11,"Clean One",{"Clean One","Doran Vale","Clean Two"})
check(found(matches(11))=="Doran Vale/personal","a Personal Blacklist member matches the same way")
L.listing(s,12,"Veyra Ashfall",{"Doran Vale","Veyra Ashfall"})
check(found(matches(12))=="Veyra Ashfall/personal,Doran Vale/personal","leader and member both match, in listing order")
L.listing(s,13,"Clean One",{"Clean One","Clean Two","Mira Stone"})
check(found(match.find({{name="Doran Vale"},{name="Veyra Ashfall",leader=true},{name="Guild Person"}},lookups))
    =="Doran Vale/personal,Veyra Ashfall/personal,Guild Person/personal","matches keep the input order, a leader flag changes nothing")
check(found(matches(13))=="Mira Stone/friend","a Friend in a listing is a friend match")
check(matches(13)[1].kind=="friend" and matches(13)[1].reasonIds==nil and matches(13)[1].source==nil,"a friend match has no source and no reasons")
L.listing(s,15,"Clean One",{"Clean One","Clean Two"})
check(#matches(15)==0,"a clean listing has no match")
-- Blacklist matches come first, Friends after, each in listing order; both kinds in one listing.
L.listing(s,16,"Mira Stone",{"Mira Stone","Doran Vale","Clean One","Veyra Ashfall"})
check(found(matches(16))=="Doran Vale/personal,Veyra Ashfall/personal,Mira Stone/friend","Blacklist matches first, then the Friend, whatever the listing order")
check(matches(16)[1].kind=="blacklist" and matches(16)[3].kind=="friend","each match names its kind")
check(#match.find(nil,lookups)==0 and #match.find({},lookups)==0,"no names, no match")
check(#match.find({{name="Veyra Ashfall"}},nil)==0,"no lookups, no match")

-- Match: one-part and colour-coded names never reach a lookup, even from a caller that skips LfgRead.
do
    local asked=0
    local probe={personal=function() asked=asked+1; return "blacklist",{"other"} end,guild=function() asked=asked+1; return {"other"} end}
    local list=match.find({{name="Veyra"},{name="|cffff0000Veyra Ashfall|r"},{name=false},{name="Veyra Ashfall"}},probe)
    check(asked==1 and found(list)=="Veyra Ashfall/personal","only the complete two-part name is looked up")
    asked=0
    probe.personal=function() asked=asked+1; return "friend" end
    check(#match.find({{name="Mira"},{name="Mira  Stone"}},probe)==0 and asked==0,"a one-part or badly spaced name is never looked up for a Friend either")
end

-- Match: Personal vs Guild source and reason ids.
L.listing(s,14,"Guild Person",{"Guild Person","Ünal Çelik","Doran Vale"})
local list=matches(14)
check(found(list)=="Guild Person/personal,Ünal Çelik/guild,Doran Vale/personal","each match names its source")
check(ids(list[1].reasonIds)==ids(c.a.store.find(3,"Guild Person").reasonIds) and ids(list[1].reasonIds)=="fraud",
    "a name on both lists is a Personal match with the Personal reasons")
check(ids(list[2].reasonIds)=="other","a Guild match carries the Guild reason ids")
check(ids(list[3].reasonIds)==ids(c.a.store.find(3,"Doran Vale").reasonIds) and #list[3].reasonIds==2,
    "a Personal match carries the Personal reason ids")
list[3].reasonIds[1]="changed"
check(c.a.store.find(3,"Doran Vale").reasonIds[1]~="changed" and matches(14)[3].reasonIds[1]~="changed",
    "a match holds a copy of the reason ids")
do
    local guildOnly=match.find({{name="Guild Person"}},{guild=lookups.guild})
    local want=select(3,p.GuildBlacklist.bannerLookup(3)("Guild Person"))
    check(#want==2 and ids(guildOnly[1].reasonIds)==ids(want),"the Guild reasons are those of the banner lookup")
end
-- A Friend named on the Guild Blacklist is a Friend only: no Blacklist match, and the Guild lookup is not asked.
assert(c.a.store.add({region=3,fullName="Ünal Çelik",identityState="resolved",membership="friend",note=""},100))
c.a.refresh()
check(found(matches(14))=="Guild Person/personal,Doran Vale/personal,Ünal Çelik/friend","a Friend on the Guild Blacklist is a friend match, listed after the Blacklist matches")
do
    local guildAsked=0
    local counted={personal=lookups.personal,guild=function(name) guildAsked=guildAsked+1; return lookups.guild(name) end}
    match.find({{name="Ünal Çelik"}},counted)
    check(guildAsked==0,"the Guild lookup is not asked for a Friend")
end
-- No Guild lookup (not in a guild or unsettled) leaves the Personal matches.
check(found(match.find(read.listing(14).names,{personal=lookups.personal}))=="Guild Person/personal,Doran Vale/personal,Ünal Çelik/friend","without a Guild lookup only Personal names match")

-- Agreement with every existing lookup of the same field: the same names, in the same spelling variants.
local variants={"Élodie Brûlé","ÉLODIE BRÛLÉ","élodie brûlé","Elodie Brule","Élodie  Brûlé","Élodie","Veyra Ashfall","VEYRA ASHFALL","veyra ashfall","Veyra Ashfal"}
local guildVariants={"Ünal Çelik","ÜNAL ÇELIK","ünal çelik","ÜNAL ÇELİK","Unal Celik","Guild Person","GUILD PERSON","guild person","Guild Persons","Ünal"}
local function personalHit(name)
    local m=match.find({{name=name}},{personal=lookups.personal})[1]
    return m~=nil and m.source=="personal"
end
local function guildHit(name)
    local m=match.find({{name=name}},{guild=lookups.guild})[1]
    return m~=nil and m.source=="guild"
end

-- AddressBook name index (store.find): the same record or none.
do
    local expected={["Élodie Brûlé"]=true,["ÉLODIE BRÛLÉ"]=true,["élodie brûlé"]=true,["Veyra Ashfall"]=true,["VEYRA ASHFALL"]=true,["veyra ashfall"]=true}
    for _,name in ipairs(variants) do
        local record=c.a.store.find(3,name)
        check(personalHit(name)==(match.usable(name) and record~=nil and record.membership=="blacklist"),"index agreement for "..name)
        check(personalHit(name)==(expected[name]==true),"index folding result for "..name)
    end
end
-- The Friend side of the same index: a variant is a friend match exactly when the store finds a Friend record.
do
    local friendVariants={"Mira Stone","MIRA STONE","mira stone","Mira  Stone","Mira","Mirá Stone"}
    for _,name in ipairs(friendVariants) do
        local record=c.a.store.find(3,name)
        local m=match.find({{name=name}},{personal=lookups.personal})[1]
        check((m~=nil and m.kind=="friend")==(match.usable(name) and record~=nil and record.membership=="friend"),"friend index agreement for "..name)
    end
    check(match.find({{name="MIRA STONE"}},{personal=lookups.personal})[1].name=="MIRA STONE","a folded Friend match keeps the listing's spelling")
end
-- GuildBlacklistName: the Guild match holds exactly when the folded keys are equal.
do
    local key=p.GuildBlacklistName.Key
    local expected={["Ünal Çelik"]=true,["ÜNAL ÇELIK"]=true,["ünal çelik"]=true,["ÜNAL ÇELİK"]=false,["Unal Celik"]=false,
        ["Guild Person"]=true,["GUILD PERSON"]=true,["guild person"]=true,["Guild Persons"]=false}
    for _,name in ipairs(guildVariants) do
        local same=key(name)==key("Ünal Çelik") or key(name)==key("Guild Person")
        check(guildHit(name)==(match.usable(name) and same),"name key agreement for "..name)
        if expected[name]~=nil then check(guildHit(name)==expected[name],"name key folding result for "..name) end
    end
end
-- Tooltip and banner lookups: the Guild path is G.bannerLookup itself, the Personal path is store.find / findBlacklist.
do
    local bannerGuild=p.GuildBlacklist.bannerLookup(3)
    for _,name in ipairs(guildVariants) do
        local id,_,reasons=bannerGuild(name)
        local m=match.find({{name=name}},{guild=lookups.guild})[1]
        check((m~=nil)==(match.usable(name) and id~=nil),"guild banner and tooltip lookup agreement for "..name)
        if m then check(ids(m.reasonIds)==ids(reasons),"same reasons as the banner lookup for "..name) end
    end
    for _,name in ipairs(variants) do
        local record=c.a.encounterLedger.findBlacklist(c.a.store,3,name,nil)
        check(personalHit(name)==(match.usable(name) and record~=nil),"sighting banner lookup agreement (GUID-less records) for "..name)
    end
end
-- A Personal record that carries a GUID still matches by name: a listing has no GUID, findBlacklist would refuse it.
do
    local name="Marek Thorne"
    assert(c.a.store.add({region=3,fullName=name,guid="Player-3-0000ABCD",identityState="resolved",membership="blacklist",reasonIds={"fraud"},note=""},100))
    c.a.refresh()
    check(c.a.store.find(3,name).guid~=nil,"setup: the record carries a GUID")
    check(c.a.encounterLedger.findBlacklist(c.a.store,3,name,nil)==nil,"a GUID-bound record is not found by findBlacklist without a GUID")
    local hit=match.find({{name=name}},L.lookups(p,3))[1]
    check(hit and hit.source=="personal" and ids(hit.reasonIds)=="fraud","a GUID-bound Personal record matches by name")
end
-- A lookup returning a shared table is copied: editing a match does not touch the lookup's table.
do
    local shared={"spam"}
    local list=match.find({{name="Doran Vale"}},{personal=function() return "blacklist",shared end})
    list[1].reasonIds[1]="changed"
    check(shared[1]=="spam" and #list[1].reasonIds==1,"a match holds a copy of the lookup's reason ids")
end
-- A table the client flags as secret is skipped: the info table, and a player table.
do
    local secretTable
    e.issecrettable=function(value) return value~=nil and value==secretTable end
    L.listing(s,20,"Veyra Ashfall",{"Doran Vale"})
    secretTable=s.listings[20].info
    check(read.listing(20)==nil,"a secret info table reads nothing")
    L.listing(s,21,"Veyra Ashfall",{"Doran Vale","Mira Stone"})
    secretTable=s.listings[21].players[1]
    check(namesOf(read.listing(21))=="Veyra Ashfall,Mira Stone","a secret player table is skipped, the others are kept")
    secretTable=nil
    check(namesOf(read.listing(21))=="Veyra Ashfall,Doran Vale,Mira Stone","the same listing reads whole once nothing is secret")
    e.issecrettable=function() return false end
end

-- A lookup that reads the store mid-way does not disturb the result.
do
    local calls=0
    local result=match.find({{name="Veyra Ashfall",leader=true},{name="Doran Vale"}},{personal=function(name)
        calls=calls+1
        if calls==1 then c.a.store.find(3,"Doran Vale") end
        return lookups.personal(name)
    end})
    check(found(result)=="Veyra Ashfall/personal,Doran Vale/personal","a lookup that reads the store mid-way is fine")
end

print("RESULT lfg-match simulated "..T.count().." passed")
