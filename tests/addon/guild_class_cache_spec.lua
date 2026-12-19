-- Simulated widgets and native reads; the guild transport is a local fixture. Real client behaviour needs in-game checks.
-- Local class cache for Guild Blacklist players: writes from validated sightings, load rules, row class precedence,
-- Guild page repaint, and no change to what guildmates receive.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local W=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local NAME="Élodie Brisevent"
local FOLDED
local function size(map) local n=0 for _ in pairs(map) do n=n+1 end return n end
-- Letters-only names: a folded key must be a readable name.
local function tag(i)
    local s=""
    repeat s=string.char(97+i%26)..s; i=math.floor(i/26) until i==0
    return s
end
local function nm(i) return "Pa"..tag(i).." Nb" end
local function fk(i) return "3:pa"..tag(i).." nb" end
local function listen(p)
    local seen={n=0}
    p.Signals.on("guildClassChanged",function() seen.n=seen.n+1 end)
    return seen
end
-- A guild-range encounter for name/guid with a live class, through the ledger's own entry points.
local function encounter(ledger,name,guid,class,at)
    local id=assert(ledger.start({id=1,guild=true,name=name,guid=guid},3,at))
    ledger.observe(id,true,false,0,"Durotar",nil,false,false,class,nil)
    ledger.stop(id,0)
    return id
end
local function entries(e) return e.WhowhoEncounterDB.guildClasses end

-- Writes from sightings: flow through the scan, one signal per change.
do
    local p,s,e,A,world=T.guildWorld()
    local ledger=A.encounterLedger
    local seen=listen(p)
    FOLDED=p.GuildBlacklistName.Key("Guild Person")
    local key="3:"..FOLDED
    check(next(entries(e))==nil,"a fresh save has an empty cache")
    world.meet("Guild Person","gp")
    local entry=entries(e)[key]
    check(entry and entry.class=="MAGE" and entry.guid=="gp" and type(entry.at)=="number","a guild sighting writes the cache")
    check(ledger.guildClass(3,"GUILD PERSON")=="MAGE" and select(2,ledger.guildClass(3,"Guild Person"))=="gp",
        "the cache reads back by folded name with its GUID")
    check(ledger.guildClass(4,"Guild Person")==nil,"another region reads nothing")
    check(seen.n==1,"one signal for the first write")
    local at=entry.at
    s:tick(700)
    world.meet("Guild Person","gp")
    check(seen.n==1 and size(entries(e))==1 and entries(e)[key].at>=at,"the same class again changes nothing and sends no signal")

    -- A new class for the same GUID updates the entry and signals.
    e.UnitClass=function() return "Rogue","ROGUE" end
    s:tick(700)
    world.meet("Guild Person","gp")
    check(entries(e)[key].class=="ROGUE" and entries(e)[key].guid=="gp" and seen.n==2,"a changed class updates the entry and signals")

    -- Another GUID under the same name replaces the entry.
    e.UnitClass=function() return "Mage","MAGE" end
    s:tick(700)
    world.meet("Guild Person","gp2")
    check(size(entries(e))==1 and entries(e)[key].guid=="gp2" and entries(e)[key].class=="MAGE" and seen.n==3,
        "a different GUID replaces the entry")
    -- Same class under a new GUID still counts: the cached GUID decides which saved record the row matches.
    s:tick(700)
    local revision=A.encounterLedger.classRevision()
    world.meet("GUILD PERSON","gp3")
    check(entries(e)[key].guid=="gp3" and seen.n==4 and A.encounterLedger.classRevision()==revision+1,
        "a new GUID with the same class bumps the revision and signals")
    s:tick(700)
    world.meet("GUILD PERSON","gp3")
    check(seen.n==4 and A.encounterLedger.classRevision()==revision+1,"the same GUID and class again changes nothing")
end

-- Reads that prove nothing write nothing.
do
    local p,s,e,A,world=T.guildWorld()
    local seen=listen(p)
    world.listed["Combat Person"]=true
    s.combat(true)
    world.meet("Combat Person","gc")
    s.combat(false)
    world.listed["Flip Person"]=true
    local read=e.UnitClass
    e.UnitClass=function(token) local a,b=read(token); s.combat(true); return a,b end
    world.meet("Flip Person","gf")
    e.UnitClass=read
    s.combat(false)
    world.listed["Split Person"]=true
    e.UnitClass=function(token)
        if token=="target" then return "Mage","MAGE" end
        return "Rogue","ROGUE"
    end
    s:set("mouseover","Split Person","gx")
    s:set("target","Split Person","gx",true)
    s:tick(1)
    check(next(entries(e))==nil and seen.n==0,"combat, mid-read combat and conflicting units write no class and no signal")
    check(#A.encounterLedger.snapshot(3,e.GetServerTime()).Now>=1,"the split encounter exists, so the path was live")
    -- A personal match is not a guild row: its class never enters the guild cache.
    e.UnitClass=function() return "Mage","MAGE" end
    local personal=s:add("Plain Person","pp")
    s:set("target","Plain Person","pp",true)
    s:tick(1)
    check(next(entries(e))==nil and seen.n==0,"a Personal encounter writes no guild class")
end

-- Ledger entry points: names, validity, cap.
do
    local p,s,e,A=T.fresh()
    local ledger=A.encounterLedger
    local now=1000
    e.GetServerTime=function() return now end
    local revision=ledger.classRevision()
    encounter(ledger,"Solo",  "g1","MAGE",now)
    check(next(entries(e))==nil and ledger.guildClass(3,"Solo")==nil and ledger.classRevision()==revision,"a one-part name never writes")
    ledger.init({version=1,nextId=1,regions={},guildClasses={["3:solo"]={class="MAGE",guid="g",at=5}}})
    check(ledger.guildClass(3,"Solo")==nil and next(entries(e))==nil,"a one-part key is never kept or resolved")
    ledger.init(nil)
    encounter(ledger,"Valid Name","g2","BOGUS",now)
    encounter(ledger,"Valid Name","g2",nil,now)
    check(next(entries(e))==nil,"an unknown or missing class writes nothing")
    -- An unchanged observe reads no clock and folds no name; at is the encounter's start.
    local reads,folds=0,0
    e.GetServerTime=function() reads=reads+1; return now end
    local key=p.GuildBlacklistName.Key
    p.GuildBlacklistName.Key=function(...) folds=folds+1; return key(...) end
    local id=assert(ledger.start({id=1,guild=true,name="Valid Name",guid="g2"},3,900))
    folds=0
    for _=1,5 do ledger.observe(id,true,false,0,"Durotar",nil,false,false,"MAGE",nil) end
    ledger.stop(id,0)
    check(reads==0 and folds==1,"observes read no clock and fold the name once: "..reads.." "..folds)
    check(entries(e)["3:valid name"].at==900,"the entry is stamped with the encounter start")
    local later=assert(ledger.start({id=1,guild=true,name="Valid Name",guid="g2"},3,950))
    ledger.observe(later,true,false,0,"Durotar",nil,false,false,"MAGE",nil)
    ledger.stop(later,0)
    check(entries(e)["3:valid name"].at==950 and ledger.classRevision()==revision+1,"a later sighting refreshes at without a change")
    p.GuildBlacklistName.Key=key
    e.GetServerTime=function() return now end

    -- Cap: 1024 players, the oldest dropped first, and the new one is kept.
    local full={}
    for i=1,1024 do full[fk(i)]={class="MAGE",guid="g"..i,at=i} end
    ledger.init({version=1,nextId=1,regions={},guildClasses=full})
    check(size(entries(e))==1024,"setup: a full cache loads whole")
    now=5000
    local before=ledger.classRevision()
    encounter(ledger,"New Player","gn","DRUID",now)
    check(size(entries(e))==1024 and entries(e)[fk(1)]==nil and entries(e)[fk(2)]
        and entries(e)["3:"..p.GuildBlacklistName.Key("New Player")].class=="DRUID","the cap drops the oldest entry")
    check(ledger.classRevision()==before+1,"one change covers the write and the eviction")
    -- A tie on the oldest time never drops the entry just written.
    local tie={}
    for i=1,1024 do tie["3:zz"..tag(i).." nb"]={class="MAGE",guid="g"..i,at=5000} end
    ledger.init({version=1,nextId=1,regions={},guildClasses=tie})
    now=5000
    encounter(ledger,"Aaa Newest","gt","DRUID",now)
    check(ledger.guildClass(3,"Aaa Newest")=="DRUID" and size(entries(e))==1024,"the new entry survives an eviction tie")
    ledger.init({version=1,nextId=1,regions={},guildClasses=full})
    now=5000
    encounter(ledger,"New Player","gn","DRUID",now)
    -- An entry refreshed by a new sighting is no longer the oldest.
    now=6000
    encounter(ledger,nm(2),"g2x","MAGE",now)
    now=7000
    encounter(ledger,"Another Newcomer","gz","MAGE",now)
    check(entries(e)[fk(2)] and entries(e)[fk(3)]==nil and size(entries(e))==1024,
        "a refreshed entry outlives older ones")
    -- On load an oversized cache is cut to the newest 1024.
    local big={}
    for i=1,1030 do big[fk(i)]={class="MAGE",guid="g"..i,at=i} end
    ledger.init({version=1,nextId=1,regions={},guildClasses=big})
    check(size(entries(e))==1024 and entries(e)[fk(6)]==nil and entries(e)[fk(7)],"an oversized save loads trimmed to the newest")
    -- Equal times: the smaller keys go first, so the result does not depend on table order.
    local equal={}
    for i=1,1030 do equal[fk(i)]={class="MAGE",guid="g"..i,at=77} end
    ledger.init({version=1,nextId=1,regions={},guildClasses=equal})
    local ordered={}
    for i=1,1030 do ordered[#ordered+1]=fk(i) end
    table.sort(ordered)
    local gone=true
    for i=1,6 do gone=gone and entries(e)[ordered[i]]==nil end
    check(size(entries(e))==1024 and gone and entries(e)[ordered[7]] and entries(e)[ordered[1030]],
        "an oversized save with equal times drops the smallest keys")
end

-- Load: old saves, malformed entries, older builds.
do
    local p,s,e,A=T.fresh()
    local ledger=A.encounterLedger
    local rows={{id=1,playerId=7,region=3,name="Row Name",guid="g1",startedAt=5,lastObservedAt=5,endedAt=5,target=true}}
    local old={version=1,nextId=2,regions={[3]=rows}}
    ledger.init(old)
    check(old.guildClasses and next(old.guildClasses)==nil and e.WhowhoEncounterDB==old and #e.WhowhoEncounterDB.regions[3]==1,
        "a save from 1.0 to 1.2 (no key) loads with an empty cache and its rows")
    local mixed={
        ["3:good name"]={class="MAGE",guid="g",at=10,future="kept"},
        ["3:lowercase cls"]={class="mage",guid="g",at=10},
        ["3:no guid"]={class="MAGE",at=10},
        ["3:empty guid"]={class="MAGE",guid="",at=10},
        ["3:bad time"]={class="MAGE",guid="g",at=-1},
        ["3:fraction"]={class="MAGE",guid="g",at=1.5},
        ["3:not table"]="MAGE",
        ["x"]={class="MAGE",guid="g",at=10},
        [5]={class="MAGE",guid="g",at=10},
        ["3:newer class"]={class="DEMONHUNTERS",guid="g",at=10},
        ["3:Unfolded Name"]={class="MAGE",guid="g",at=10},
        ["03:zero padded"]={class="MAGE",guid="g",at=10},
        ["3:one"]={class="MAGE",guid="g",at=10},
        ["3:three part name"]={class="MAGE",guid="g",at=10},
    }
    local saved={version=1,nextId=2,regions={[3]=rows},guildClasses=mixed}
    ledger.init(saved)
    local kept={}
    for key in pairs(saved.guildClasses) do kept[#kept+1]=key end
    table.sort(kept)
    check(table.concat(kept,"|")=="3:good name|3:newer class","only malformed entries are dropped, one by one: "..table.concat(kept,"|"))
    check(saved.guildClasses["3:good name"]==mixed["3:good name"] and saved.guildClasses["3:good name"].future=="kept",
        "a kept entry keeps the fields a newer build added")
    check(#e.WhowhoEncounterDB.regions[3]==1 and ledger.guildClass(3,"Good Name")=="MAGE","the rows and the good entry still load")
    check(ledger.guildClass(3,"Newer Class")==nil,"a class this build does not know is kept but never read")
    ledger.init({version=1,nextId=2,regions={[3]=rows},guildClasses="oops"})
    check(type(e.WhowhoEncounterDB.guildClasses)=="table" and next(e.WhowhoEncounterDB.guildClasses)==nil
        and #e.WhowhoEncounterDB.regions[3]==1,"a cache that is not a table is replaced and the rows load")

    -- An older build keeps the extra key; this build then reads it back.
    local p2,_,e2,_,world=T.guildWorld()
    world.meet("Guild Person","gp")
    local copy=T.deepCopy(e2.WhowhoEncounterDB)
    check(copy.guildClasses and next(copy.guildClasses),"setup: a saved cache to hand to an older build")
    local legacy=T.legacyLoad(p2,copy)
    check(legacy and legacy.guildClasses and legacy.guildClasses["3:"..p2.GuildBlacklistName.Key("Guild Person")].class=="MAGE",
        "an older loader accepts the save and keeps the cache")
    ledger.init(legacy)
    check(ledger.guildClass(3,"Guild Person")=="MAGE","a save written back by an older build still holds the cache")
end

-- Guild page: records precedence and repaint.
local function guildPage()
    local p,s,e=H.fresh(root,nil,{1280,800},{region=3,time=100})
    e.GetLocale=function() return "enUS" end
    e.UnitExists=function() return false end
    e.GetNumGroupMembers=function() return 0 end
    e.C_FriendList={}
    e.C_Timer={}
    e.InCombatLockdown=function() return false end
    e.GetServerTime=function() return 5000 end
    e.C_ClassColor={GetClassColor=function(token)
        if token=="MAGE" then return {r=.4,g=.8,b=1} end
        if token=="WARLOCK" then return {r=.8,g=.6,b=1} end
        if token=="DRUID" then return {r=1,g=.5,b=.1} end
    end}
    s:event("ADDON_LOADED","WhoWho")
    local state={entries={}}
    p.GuildBlacklist={
        canShareNote=assert(p.GuildBlacklist.canShareNote),
        classes=p.GuildBlacklist.classes,
        context=function() return "tok","ready","read:g" end,
        list=function() return state.entries end,
        peerCount=function() return 2 end,
        requestSync=function() end,
    }
    p.Toggle()
    p.Shell.nav.guildBlacklist:Click()
    return p,s,e,p.Shell,state
end
local function rowFor(S,name)
    for _,row in ipairs(S.rows) do
        if row.record and row.record.fullName==name and row:IsVisible() then return row end
    end
end

do
    local p,s,e,S,state=guildPage()
    local A,G=p.manual,p.GuildBlacklistActions
    local ledger=A.encounterLedger
    local key=p.GuildBlacklistName.Key
    local function class(entry)
        state.entries={entry}
        return G.records()[1].class
    end
    local function cache(name,value,guid,region)
        entries(e)[(region or 3)..":"..key(name)]={class=value,guid=guid or "cg",at=100}
    end
    local function personal(name,guid,known,who)
        local saved=assert(A.store.add({fullName=name,region=3,identityState="resolved",membership="blacklist",
            reasonIds={"other"},note=""},100))
        if known then assert(A.store.observeBlacklist(saved.id,{region=3,name=name,guid=guid,class=known,source="Target",at=100})) end
        if who then assert(A.store.observeWho(saved.id,3,name,100,who)) end
        A.refresh()
        return saved
    end
    e.WhowhoEncounterDB.guildClasses=entries(e) or {}

    check(class({name=NAME,class="WARLOCK"})=="WARLOCK" and class({name=NAME})==nil,"setup: the shared class alone, and none")
    check(ledger.guildRowClass(3,NAME,"BOGUS")==nil,"a shared class this build does not know is never shown")
    cache(NAME,"MAGE")
    check(class({name=NAME,class="WARLOCK"})=="MAGE","the local cache wins over the shared class")
    check(ledger.guildRowClass(3,NAME,"WARLOCK","cg")=="MAGE" and ledger.guildRowClass(3,NAME,"WARLOCK")=="MAGE",
        "a read GUID equal to the cached one, or none, keeps the cache")
    check(ledger.guildRowClass(3,NAME,"WARLOCK","other")=="WARLOCK" and ledger.guildRowClass(3,NAME,nil,"other")==nil,
        "a read GUID that differs from the cached one skips the cache")
    check(class({name=NAME})=="MAGE","the local cache colours a row the guild shared no class for")
    check(class({name="ÉLODIE BRISEVENT",class="WARLOCK"})=="MAGE","the cache matches a folded name")
    check(class({name="Brisevent"})==nil and class({name="Brisevent",class="WARLOCK"})=="WARLOCK",
        "a one-part name never resolves from the cache or a personal entry")
    local solo=assert(A.store.add({fullName="Solo",region=3,identityState="resolved",membership="blacklist",reasonIds={"other"},note=""},100))
    assert(A.store.observeBlacklist(solo.id,{region=3,name="Solo",guid="sg",class="DRUID",source="Target",at=100}))
    A.refresh()
    check(class({name="Solo"})==nil and class({name="Solo",class="WARLOCK"})=="WARLOCK","a one-part name ignores a personal entry of that name")
    entries(e)["4:"..key(NAME)]={class="DRUID",guid="x",at=1}
    entries(e)["3:"..key(NAME)]=nil
    check(class({name=NAME,class="WARLOCK"})=="WARLOCK","a cache entry of another region is ignored")
    cache(NAME,"MAGE")

    personal(NAME,"pg","DRUID",nil)
    check(class({name=NAME,class="WARLOCK"})=="MAGE","a personal entry of another GUID than the cached one gives no fallback")
    cache(NAME,"MAGE","pg")
    check(class({name=NAME,class="WARLOCK"})=="DRUID","a personal lastKnown class wins over the cache and the shared class")
    entries(e)["3:"..key(NAME)]=nil
    check(class({name=NAME,class="WARLOCK"})=="DRUID","a personal lastKnown class wins over the shared class")
    check(ledger.guildRowClass(3,NAME,"WARLOCK","pg")=="DRUID" and ledger.guildRowClass(3,NAME,"WARLOCK","zz")=="WARLOCK",
        "a personal entry of another GUID than the one read now is another player")

    -- A Friend saved under an old name is the same player by GUID: its class colours the Guild row of the new name.
    local friend=assert(A.store.add({fullName="Old Name",region=3,identityState="resolved",membership="friend",note=""},100))
    assert(A.store.observe(friend.id,3,"Old Name","fgx","Target",100,"PALADIN"))
    A.refresh()
    cache("New Name","MAGE","fgx")
    check(ledger.guildRowClass(3,"New Name","WARLOCK","fgx")=="PALADIN" and ledger.guildRowClass(3,"New Name","WARLOCK")=="PALADIN",
        "a renamed Friend's known class wins on the Guild row (GUID read now or cached)")
    check(ledger.guildRowClass(3,"New Name","WARLOCK","zz")=="WARLOCK" and ledger.guildRowClass(3,"Old Name","WARLOCK","zz")=="WARLOCK",
        "another GUID, under the new or the old name, is not the Friend")
    check(ledger.guildRowClass(3,"Nobody Here","WARLOCK","nx")=="WARLOCK","no saved record: the shared class as before")
    entries(e)["3:"..key("New Name")]=nil
    friend=A.store.get(friend.id)
    assert(A.store.delete(friend.id,3,friend.fullName,friend.guid))
    A.refresh()

    local who=personal("Only Who","wg",nil,"MAGE")
    check(class({name="Only Who"})=="MAGE" and class({name="Only Who",class="WARLOCK"})=="WARLOCK",
        "a personal Who class fills only when nothing else has a class")
    local odd=personal("Odd Who","og",nil,"MAGE")
    A.store.observeWho(odd.id,3,"Odd Who",101,"DEMONHUNTER")
    A.refresh()
    check(class({name="Odd Who"})==nil,"a Who class this build does not know is never shown")
    cache("Only Who","DRUID","wg")
    check(class({name="Only Who",class="WARLOCK"})=="DRUID","the cache wins over a Who class")

    -- Rows: colour, detail, filter. A cached class recolours the row once the page repaints.
    state.entries={{name="Fresh Face",reasonIds={"spam"}},{name="Plain Face",reasonIds={"spam"}}}
    S.RefreshGuildBlacklist()
    check(rowFor(S,"Fresh Face").name.textColor[1]==p.colors.text[1],"a classless guild row is plain")
    encounter(ledger,"Fresh Face","fg","WARLOCK",5000)
    S.RefreshGuildBlacklist()
    check(rowFor(S,"Fresh Face").name.textColor[1]==.8 and rowFor(S,"Plain Face").name.textColor[1]==p.colors.text[1],
        "the sighted player's row is coloured and its neighbour stays plain")
    check(not rowFor(S,"Fresh Face").classMarker:IsShown(),"no (?) marker on a Guild row")
    rowFor(S,"Fresh Face"):Click()
    local function detail(parent,text)
        for _,child in ipairs(parent.children) do
            if child.kind=="FontString" and child:IsVisible() and child:GetText()==text then return true end
            if detail(child,text) then return true end
        end
    end
    check(detail(S.details,"Warlock"),"the detail pane names the cached class")
    local records=G.records()
    local function names(filter)
        local out={}
        for _,r in ipairs(p.RosterModel.Filter(records,{section="guildBlacklist",query="",searchKey=key,classFilter=filter,sortByName=true})) do
            out[#out+1]=r.fullName
        end
        return table.concat(out,",")
    end
    check(names("WARLOCK")=="Fresh Face" and names("UNASSIGNED")=="Plain Face","the class filter follows the cached class")
end

-- R4: a Guild row finds the GUID it can for its name (the cache's, or the newest encounter's) and decides as the banner does.
do
    local p,s,e,S,state=guildPage()
    local A,G=p.manual,p.GuildBlacklistActions
    local ledger,R=A.encounterLedger,p.BlacklistSightingRead
    local key=p.GuildBlacklistName.Key
    local function rowClass(name,shared)
        state.entries={{name=name,class=shared,reasonIds={"spam"}}}
        return G.records()[1].class
    end
    -- What the alert banner shows for a player read now with this GUID.
    local function banner(name,guid,shared)
        local sighting=R.savedSighting(A.store,3,name,guid,function(n)
            if key(n)==key(name) then return "guild:1","Griefing",{},shared end
        end)
        return sighting and sighting.class or nil
    end
    local function cache(name,class,guid,at) entries(e)["3:"..key(name)]={class=class,guid=guid,at=at or 100} end
    local function friend(name,guid,class)
        local saved=assert(A.store.add({fullName=name,region=3,identityState="resolved",membership="friend",note=""},100))
        assert(A.store.observe(saved.id,3,name,guid,"Target",100,class))
        A.refresh()
        return saved
    end
    local function personal(name,guid,class)
        local saved=assert(A.store.add({fullName=name,region=3,identityState="resolved",membership="blacklist",
            reasonIds={"other"},note=""},100))
        assert(A.store.observeBlacklist(saved.id,{region=3,name=name,guid=guid,class=class,faction="Alliance",source="Target",at=100}))
        A.refresh()
        return saved
    end

    -- Item 4, first case: the cache holds another character; the name's newest encounter is the Friend's.
    friend("Bob Friend","Y","MAGE")
    cache("Bob Friend","WARRIOR","X")
    check(rowClass("Bob Friend")=="WARRIOR" and ledger.guildRowClass(3,"Bob Friend",nil,"X")=="WARRIOR",
        "no GUID known beyond the cache's: the row decides as the banner for that GUID")
    encounter(ledger,"Bob Friend","Y",nil,5000)
    check(banner("Bob Friend","Y")=="MAGE","setup: the banner for the Friend shows its class")
    check(rowClass("Bob Friend")=="MAGE" and rowClass("Bob Friend","ROGUE")=="MAGE",
        "a newer encounter of the Friend: the row shows what the banner shows for that GUID")
    cache("Bob Friend","WARRIOR","X",9000)
    check(rowClass("Bob Friend")=="WARRIOR","a cache read newer than the encounter keeps its GUID")

    -- The holder count moves only when a name's derived GUID does: a sighting that stays older than the cache does not.
    cache("Hol Der","WARRIOR","X",9000)
    encounter(ledger,"Hol Der","Y",nil,5000)
    local holders=ledger.holderChanges()
    encounter(ledger,"Hol Der","Y",nil,6000)
    check(ledger.holderChanges()==holders,"an older sighting of the same GUID moves nothing")
    encounter(ledger,"Hol Der","Y",nil,9500)
    check(ledger.holderChanges()==holders+1,"a sighting newer than the cache takes the name over")
    encounter(ledger,"Hol Der","Y",nil,9600)
    check(ledger.holderChanges()==holders+1,"and a later one of the same GUID moves nothing")

    -- Item 4, second case: a Personal entry of one character, the name now held by another.
    personal("Cora Personal","G1","WARRIOR")
    check(rowClass("Cora Personal")=="WARRIOR","no GUID known for the name: by name, the Personal entry's class")
    encounter(ledger,"Cora Personal","G2",nil,5000)
    check(rowClass("Cora Personal")==nil and banner("Cora Personal","G2")==nil,
        "the name's newest encounter is another GUID: neither the row nor the banner takes the entry's class")
    check(rowClass("Cora Personal","MAGE")=="MAGE","and the shared class stands")
    encounter(ledger,"Cora Personal","G1",nil,6000)
    check(rowClass("Cora Personal")=="WARRIOR","the entry's own GUID met last: its class again")

    -- N1: a Friend saved under its old name, met under the new one, with no cached class: the row finds it, as the banner does.
    friend("Old Name","fg1","PALADIN")
    check(rowClass("New Name")==nil,"setup: nothing is known of the new name")
    encounter(ledger,"New Name","fg1",nil,5000)
    check(banner("New Name","fg1")=="PALADIN","setup: the banner shows the Friend's class")
    check(rowClass("New Name")=="PALADIN","the row of the new name shows it too")
    local lookup=A.whoLookup
    check(not lookup.canCheckGuild(G.records()[1]) and lookup.canCheckGuild({membership="guildBlacklist",scope=G.records()[1].scope,
        fullName="Nobody Here"}),"Check class is hidden on that row and offered on a classless one")
    -- A GUID-less Personal entry never takes another saved record's class: the name's derived GUID is the Friend's.
    friend("Baz Qux","pg1","MAGE")
    local foo=assert(A.store.add({fullName="Foo Bar",region=3,identityState="resolved",membership="blacklist",
        reasonIds={"other"},note=""},100))
    encounter(ledger,"Foo Bar","pg1",nil,5000)
    A.refresh()
    local function shown(id) for _,item in ipairs(A.records) do if item.id==id then return item.blacklistWhoClass end end end
    check(rowClass("Foo Bar")=="MAGE","setup: the Guild row of that name still takes the Friend's class")
    check(shown(foo.id)==nil,"the Personal entry does not show the Friend's class")
    assert(A.store.observeWho(foo.id,3,"Foo Bar",100,"ROGUE"))
    A.refresh()
    check(shown(foo.id)=="ROGUE","its own Who class still shows")
    -- A sighting still running counts before it is stored.
    friend("Prior Name","lg","DRUID")
    local live=assert(ledger.start({id=1,guild=true,name="Live Name",guid="lg"},3,5000))
    check(rowClass("Live Name")=="DRUID","an encounter still running gives its GUID too")
    ledger.stop(live,0)
    -- The newest encounter decides when another GUID takes the new name.
    encounter(ledger,"New Name","other",nil,7000)
    check(rowClass("New Name")==nil and banner("New Name","other")==nil,"another GUID met under the name since: the Friend's class goes")

    -- A sighting that merges into an older stored row keeps that row's start: the order is by last sighting, as the banner reads it.
    friend("Mia Merge","mg1","PALADIN")
    encounter(ledger,"Mia Merge","mg1","PALADIN",1000)
    encounter(ledger,"Mia Merge","mg2",nil,1200)
    encounter(ledger,"Mia Merge","mg1",nil,1400)
    local stored=e.WhowhoEncounterDB.regions[3]
    local mg1,mg2
    for _,r in ipairs(stored) do
        if r.name=="Mia Merge" and r.guid=="mg1" then mg1=r elseif r.name=="Mia Merge" and r.guid=="mg2" then mg2=r end
    end
    check(mg1 and mg2 and mg1.startedAt==1000 and mg1.endedAt==1400 and mg2.startedAt==1200 and mg2.endedAt==1200,
        "setup: the 1400 sighting merged into the 1000 row")
    check(banner("Mia Merge","mg1")=="PALADIN" and rowClass("Mia Merge")=="PALADIN",
        "the GUID met last is the one that merged into the older row: the row shows what the banner shows")

    -- Rows of another region never speak for this region's name.
    friend("Rho Region","r1","MAGE")
    encounter(ledger,"Rho Region","r1",nil,5000)
    e.WhowhoEncounterDB.regions[4]={{id=900,playerId=1e9+900,region=4,name="Rho Region",guid="r2",startedAt=9000,
        lastObservedAt=9000,endedAt=9000}}
    encounter(ledger,"Unrelated Zed","uz",nil,9500)
    check(rowClass("Rho Region")=="MAGE","a newer GUID under the same name in region 4 leaves the region 3 row alone")
    e.WhowhoEncounterDB.regions[4]=nil

    -- The order is by the last sighting, not by the stored end: stop can end a row well after it was last seen.
    friend("Ena Ender","e1","MAGE")
    local long=assert(ledger.start({id=1,guild=true,name="Ena Ender",guid="e1"},3,1000))
    ledger.observe(long,true,false,0,"Durotar",nil,false,false,nil,nil)
    ledger.stop(long,500)
    encounter(ledger,"Ena Ender","e2",nil,1200)
    check(rowClass("Ena Ender")==nil,"a row that ended later but was seen earlier does not outrank the GUID seen last")

    -- A tie between the cache's time and the encounter's goes to the cache: its GUID is the one that proved a class.
    friend("Tia Tie","t1","MAGE")
    cache("Tia Tie","WARRIOR","t2",3000)
    encounter(ledger,"Tia Tie","t1",nil,3000)
    check(rowClass("Tia Tie")=="WARRIOR","an encounter as new as the cache read does not replace the cached GUID")
    encounter(ledger,"Tia Tie","t1",nil,3001)
    check(rowClass("Tia Tie")=="MAGE","an encounter newer than the cache read does")

    -- Edge B (decided): shared and Who classes are name-only; a known GUID mismatch drops the cache, never the shared class.
    personal("Dina Mismatch","G9",nil)
    cache("Dina Mismatch","WARRIOR","X")
    check(rowClass("Dina Mismatch","MAGE")=="WARRIOR" and ledger.guildRowClass(3,"Dina Mismatch","MAGE","G9")=="MAGE",
        "a Personal GUID that differs from the cached one skips the cache only: the shared class of a same-name Guild row stands")

    -- The encounter rows are scanned once per ledger change, not once per Guild row.
    local real=e.WhowhoEncounterDB.regions[3]
    local reads=0
    e.WhowhoEncounterDB.regions[3]=setmetatable({},{__index=function(_,i) reads=reads+1; return real[i] end,__len=function() return #real end})
    state.entries={}
    for i=1,12 do state.entries[i]={name=nm(i),reasonIds={"spam"}} end
    G.records()
    local first=reads
    reads=0
    G.records()
    e.WhowhoEncounterDB.regions[3]=real
    check(first<=#real+2 and reads==0,"the rows are read once for twelve Guild rows, and not again while the ledger is unchanged: "..first.."/"..reads)
end

-- A scan with the Guild page open: one repaint however many players got a class; banner and row agree.
do
    local p,s,e,A,world=T.guildWorld()
    e.C_ClassColor={GetClassColor=function(token)
        if token=="MAGE" then return {r=.4,g=.8,b=1} end
        if token=="WARLOCK" then return {r=.8,g=.6,b=1} end
        if token=="ROGUE" then return {r=1,g=.9,b=.1} end
        if token=="PALADIN" then return {r=.9,g=.9,b=.95} end
    end}
    local shared={}
    local lookup=p.GuildBlacklist.bannerLookup
    p.GuildBlacklist.bannerLookup=function(region)
        local find,owns=lookup(region)
        if not find then return end
        return function(name)
            local id,reasons,ids=find(name)
            if id then return id,reasons,ids,shared[p.GuildBlacklistName.Key(name)] end
        end,owns
    end
    world.listed["Warm Person"]=true
    world.meet("Warm Person","gw")
    local state={entries={}}
    for name in pairs(world.listed) do state.entries[#state.entries+1]={name=name,reasonIds={"spam"}} end
    world.listed["Second Person"]=true
    world.listed["Third Person"]=true
    for _,name in ipairs({"Second Person","Third Person"}) do state.entries[#state.entries+1]={name=name,reasonIds={"spam"}} end
    p.GuildBlacklist.context=function() return "tok","ready","read:g" end
    p.GuildBlacklist.list=function() return state.entries end
    p.GuildBlacklist.peerCount=function() return 2 end
    p.GuildBlacklist.requestSync=function() end
    p.Toggle()
    p.Shell.nav.guildBlacklist:Click()
    local S=p.Shell
    local repaints=0
    local refresh=S.RefreshGuildBlacklist
    S.RefreshGuildBlacklist=function(...) repaints=repaints+1; return refresh(...) end
    -- Two players get a class in one scan (target and mouseover): one repaint.
    local paints=0
    local plain=S.Refresh
    S.Refresh=function(...) paints=paints+1; return plain(...) end
    s:tick(40)
    s:set("mouseover","Second Person","g2")
    s:set("target","Third Person","g3",true)
    check(entries(e)["3:"..p.GuildBlacklistName.Key("Second Person")] and entries(e)["3:"..p.GuildBlacklistName.Key("Third Person")],
        "setup: one scan cached both players")
    check(repaints==1,"two players cached in one scan repaint the Guild page once: "..repaints)
    check(paints==1,"and paint it once, whichever signal comes first: "..paints)
    S.Refresh=plain
    check(rowFor(S,"Third Person").name.textColor[1]==.4 and rowFor(S,"Second Person").name.textColor[1]==.4,"both rows are coloured")
    s:set("target",nil,nil,true)
    s:tick(60)
    s:set("target","Third Person","g3",true)
    check(repaints==1,"the same class again repaints nothing")
    s:set("target",nil,nil,true)
    s:tick(6)

    -- A sighting tick that moves the ledger without moving any name's GUID does not read the Guild rows.
    local G=p.GuildBlacklistActions
    local records,reads=G.records,0
    G.records=function(...) reads=reads+1; return records(...) end
    local revision=A.encounterLedger.revision()
    s:tick(60)
    s:set("target","Third Person","g3",true)
    s:tick(1)
    check(A.encounterLedger.revision()~=revision,"setup: the sighting moved the ledger")
    check(reads==0,"and the Guild rows are not read for it: "..reads)
    s:set("target",nil,nil,true)
    s:tick(6)
    -- A new GUID under a name does read them, and the row follows.
    local ledgerHolders=A.encounterLedger.holderChanges()
    s:tick(60)
    s:set("target","Third Person","g3b",true)
    s:tick(1)
    check(A.encounterLedger.holderChanges()~=ledgerHolders and reads>0,"another GUID under the name reads the Guild rows: "..reads)
    G.records=records
    s:set("target",nil,nil,true)
    s:tick(6)

    -- A Personal entry sighted in the same scan as a classed Guild player: the metadata signal paints the changed
    -- class, and the class signal finds it painted.
    local pers=assert(A.store.add({fullName="Pers One",region=3,identityState="resolved",membership="blacklist",
        reasonIds={"other"},note=""},100))
    A.refresh()
    world.listed["Fifth Person"]=true
    state.entries[#state.entries+1]={name="Fifth Person",reasonIds={"spam"}}
    S.RefreshGuildBlacklist()
    s:tick(60)
    paints=0
    S.Refresh=function(...) paints=paints+1; return plain(...) end
    s:set("mouseover","Pers One","gp1")
    s:set("target","Fifth Person","g5",true)
    S.Refresh=plain
    check(entries(e)["3:"..p.GuildBlacklistName.Key("Fifth Person")] and A.store.get(pers.id).lastKnown,
        "setup: one scan sighted the Personal entry and cached the Guild player")
    check(paints==1,"a Personal sighting and a Guild class in one scan paint the Guild page once: "..paints)
    check(rowFor(S,"Fifth Person").name.textColor[1]==.4,"and the Guild row is coloured")
    s:set("mouseover",nil,nil)
    s:set("target",nil,nil,true)
    s:tick(60)

    -- The shared class is stale: the banner shows the class the row shows (your own read).
    s:tick(60)
    shared[p.GuildBlacklistName.Key("Guild Person")]="WARLOCK"
    s:set("target","Guild Person","gp",true)
    s:tick(1)
    local banner=e.WhowhoBlacklistLiveBanner
    check(banner and banner:IsShown() and banner.character:GetText()=="Guild Person","setup: the banner shows the listed player")
    check(rowFor(S,"Guild Person").name.textColor[1]==.4 and banner.character.textColor[1]==.4,
        "a stale shared class colours neither the row nor the banner: your read wins")
    s:set("target",nil,nil,true)
    s:tick(6)

    -- In combat there is no live read: the cached class still colours the banner, as it does the row.
    world.listed["Combat Person"]=true
    state.entries[#state.entries+1]={name="Combat Person",reasonIds={"spam"}}
    shared[p.GuildBlacklistName.Key("Combat Person")]="WARLOCK"
    entries(e)["3:"..p.GuildBlacklistName.Key("Combat Person")]={class="ROGUE",guid="gcp",at=1}
    s:tick(60)
    s.combat(true)
    s:set("target","Combat Person","gcp",true)
    s:tick(1)
    check(banner:IsShown() and banner.character:GetText()=="Combat Person"
        and banner.character.textColor[1]==1 and banner.character.textColor[2]==.9,
        "in combat the banner shows the cached class, not the shared one")
    s.combat(false)
    S.RefreshGuildBlacklist()
    check(rowFor(S,"Combat Person").name.textColor[1]==1,"and the row shows the same class")

    -- Another GUID under the cached name: the cache is not this player; the shared class shows.
    s:set("target",nil,nil,true)
    s:tick(60)
    world.listed["Swap Person"]=true
    state.entries[#state.entries+1]={name="Swap Person",reasonIds={"spam"}}
    shared[p.GuildBlacklistName.Key("Swap Person")]="WARLOCK"
    entries(e)["3:"..p.GuildBlacklistName.Key("Swap Person")]={class="ROGUE",guid="old",at=1}
    s.combat(true)
    s:set("target","Swap Person","new",true)
    s:tick(1)
    check(banner:IsShown() and banner.character:GetText()=="Swap Person" and banner.character.textColor[1]==.8,
        "a cache entry of another GUID is skipped: the banner shows the shared class")
    s.combat(false)
    s:set("target",nil,nil,true)
    s:tick(60)

    -- A scan that throws after a cache write still announces it.
    world.listed["Fourth Person"]=true
    state.entries[#state.entries+1]={name="Fourth Person",reasonIds={"spam"}}
    local showLive=p.BlacklistBanner.showLive
    p.BlacklistBanner.showLive=function() error("showLive failed",0) end
    local before=repaints
    local thrown=0
    local plain=S.Refresh
    S.Refresh=function(...) thrown=thrown+1; return plain(...) end
    local ok=pcall(s.set,s,"target","Fourth Person","g4",true)
    S.Refresh=plain
    p.BlacklistBanner.showLive=showLive
    check(not ok and entries(e)["3:"..p.GuildBlacklistName.Key("Fourth Person")],"setup: the scan threw after the cache write")
    check(repaints==before+1 and rowFor(S,"Fourth Person").name.textColor[1]==.4,"the repaint is not lost to the throw")
    check(thrown==1,"and it is one paint, not two: "..thrown)
    s:tick(60)
    check(repaints==before+1,"and it is not repeated by the next scan")

    -- A sighting with no readable class still names the GUID: the Friend renamed to the listed name colours the row at
    -- once, with no re-pick.
    e.UnitClass=function() end
    local friend=assert(A.store.add({fullName="Old Nm",region=3,identityState="resolved",membership="friend",note=""},100))
    assert(A.store.observe(friend.id,3,"Old Nm","gfn","Target",100,"PALADIN"))
    A.refresh()
    world.listed["New Nm"]=true
    state.entries[#state.entries+1]={name="New Nm",reasonIds={"spam"}}
    S.RefreshGuildBlacklist()
    check(rowFor(S,"New Nm").name.textColor[1]==p.colors.text[1],"setup: nothing links the new name to the Friend yet")
    local revision=A.encounterLedger.classRevision()
    s:set("target","New Nm","gfn",true)
    s:tick(1)
    check(A.encounterLedger.classRevision()==revision and not entries(e)["3:"..p.GuildBlacklistName.Key("New Nm")],
        "setup: the sighting cached no class")
    check(rowFor(S,"New Nm").name.textColor[1]==.9,"the row shows the Friend's class as soon as the scan ends")
    s:set("target",nil,nil,true)
    s:tick(60)
end

-- The holder count also moves when a name's only row goes away, and when the ledger loads another save.
do
    local p,s,e,A=T.guildWorld()
    local ledger=A.encounterLedger
    local id=assert(ledger.start({id=1,guild=true,name="Gone Soon",guid="gs"},3,5000))
    local before=ledger.holderChanges()
    ledger.stop(id,0)
    check(not e.WhowhoEncounterDB.regions[3] or #e.WhowhoEncounterDB.regions[3]==0,"setup: the row had no sighting flag and was not kept")
    check(ledger.holderChanges()==before+1,"the only row of a name removed moves the count")
    ledger.init({version=1,nextId=1,regions={}})
    local first=ledger.holderChanges()
    ledger.init({version=1,nextId=1,regions={}})
    check(ledger.holderChanges()==first+1,"loading another save moves it, whatever it holds")
end

-- Nothing reaches guildmates; leaving the guild keeps the cache.
do
    local b=W.bus()
    local c=b:client("Class Cache")
    b:advance(5)
    local row=W.add(c,"Listed Subject",nil)
    W.check(W.share(c,row,(c.g.context()))=="shared","setup: a classless row is shared")
    b:advance(5)
    local before=W.rows(c)["Listed Subject"]
    local packets=#b.packets
    local ledger=c.a.encounterLedger
    local revision=ledger.classRevision()
    encounter(ledger,"Listed Subject","private-guid","ROGUE",c.e.GetServerTime())
    b:advance(60)
    local after=W.rows(c)["Listed Subject"]
    W.check(ledger.classRevision()==revision+1 and #b.packets==packets and after.class==nil and after.rev==before.rev,
        "a cached class sends no packet and leaves the shared row and its rev alone")
    local token,_,scope=c.g.context()
    W.check(c.p.GuildBlacklistActions.records()[1].class=="ROGUE","the row shows the cached class")
    W.guildEvent(c,303)
    b:advance(60)
    W.check(ledger.guildClass(3,"Listed Subject")=="ROGUE" and next(c.e.WhowhoEncounterDB.guildClasses),
        "leaving the guild keeps the cached class")
end

print(("RESULT guild_class_cache %d passed"):format(count+W.count()))
