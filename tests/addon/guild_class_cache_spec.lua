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
    -- Same class under a new GUID changes the guid but not what is shown: no signal.
    s:tick(700)
    world.meet("GUILD PERSON","gp3")
    check(entries(e)[key].guid=="gp3" and seen.n==3,"a new GUID with the same class sends no signal")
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
    local seen=listen(p)
    encounter(ledger,"Solo",  "g1","MAGE",now)
    check(next(entries(e))==nil and ledger.guildClass(3,"Solo")==nil and seen.n==0,"a one-part name never writes")
    ledger.init({version=1,nextId=1,regions={},guildClasses={["3:solo"]={class="MAGE",guid="g",at=5}}})
    check(ledger.guildClass(3,"Solo")==nil,"a one-part name never resolves, even with a stored key")
    ledger.init(nil)
    encounter(ledger,"Valid Name","g2","BOGUS",now)
    encounter(ledger,"Valid Name","g2",nil,now)
    check(next(entries(e))==nil,"an unknown or missing class writes nothing")
    now=nil
    encounter(ledger,"Valid Name","g2","MAGE",1000)
    check(next(entries(e))==nil,"an unreadable server time writes nothing")
    now=1000

    -- Cap: 1024 players, the oldest dropped first, and the new one is kept.
    local full={}
    for i=1,1024 do full["3:player"..i.." name"]={class="MAGE",guid="g"..i,at=i} end
    ledger.init({version=1,nextId=1,regions={},guildClasses=full})
    check(size(entries(e))==1024,"setup: a full cache loads whole")
    now=5000
    local before=seen.n
    encounter(ledger,"New Player","gn","DRUID",now)
    check(size(entries(e))==1024 and entries(e)["3:player1 name"]==nil and entries(e)["3:player2 name"]
        and entries(e)["3:"..p.GuildBlacklistName.Key("New Player")].class=="DRUID","the cap drops the oldest entry")
    check(seen.n==before+1,"one signal covers the write and the eviction")
    -- A tie on the oldest time never drops the entry just written.
    local tie={}
    for i=1,1024 do tie["3:zz"..i.." name"]={class="MAGE",guid="g"..i,at=5000} end
    ledger.init({version=1,nextId=1,regions={},guildClasses=tie})
    now=5000
    encounter(ledger,"Aaa Newest","gt","DRUID",now)
    check(ledger.guildClass(3,"Aaa Newest")=="DRUID" and size(entries(e))==1024,"the new entry survives an eviction tie")
    ledger.init({version=1,nextId=1,regions={},guildClasses=full})
    now=5000
    encounter(ledger,"New Player","gn","DRUID",now)
    -- An entry refreshed by a new sighting is no longer the oldest.
    now=6000
    encounter(ledger,"Player2 Name","g2x","MAGE",now)
    now=7000
    encounter(ledger,"Another Newcomer","gz","MAGE",now)
    check(entries(e)["3:player2 name"] and entries(e)["3:player3 name"]==nil and size(entries(e))==1024,
        "a refreshed entry outlives older ones")
    -- On load an oversized cache is cut to the newest 1024.
    local big={}
    for i=1,1030 do big["3:big"..i.." name"]={class="MAGE",guid="g"..i,at=i} end
    ledger.init({version=1,nextId=1,regions={},guildClasses=big})
    check(size(entries(e))==1024 and entries(e)["3:big6 name"]==nil and entries(e)["3:big7 name"],"an oversized save loads trimmed to the newest")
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
        ["3:good name"]={class="MAGE",guid="g",at=10},
        ["3:lowercase"]={class="mage",guid="g",at=10},
        ["3:no guid"]={class="MAGE",at=10},
        ["3:empty guid"]={class="MAGE",guid="",at=10},
        ["3:bad time"]={class="MAGE",guid="g",at=-1},
        ["3:fraction"]={class="MAGE",guid="g",at=1.5},
        ["3:not table"]="MAGE",
        ["x"]={class="MAGE",guid="g",at=10},
        [5]={class="MAGE",guid="g",at=10},
        ["3:newer class"]={class="DEMONHUNTERS",guid="g",at=10},
    }
    local saved={version=1,nextId=2,regions={[3]=rows},guildClasses=mixed}
    ledger.init(saved)
    local kept={}
    for key in pairs(saved.guildClasses) do kept[#kept+1]=key end
    table.sort(kept)
    check(table.concat(kept,"|")=="3:good name|3:newer class","only malformed entries are dropped, one by one: "..table.concat(kept,"|"))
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
    cache(NAME,"MAGE")
    check(class({name=NAME,class="WARLOCK"})=="MAGE","the local cache wins over the shared class")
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

    local who=personal("Only Who","wg",nil,"MAGE")
    check(class({name="Only Who"})=="MAGE" and class({name="Only Who",class="WARLOCK"})=="WARLOCK",
        "a personal Who class fills only when nothing else has a class")
    local odd=personal("Odd Who","og",nil,"MAGE")
    A.store.observeWho(odd.id,3,"Odd Who",101,"DEMONHUNTER")
    A.refresh()
    check(class({name="Odd Who"})==nil,"a Who class this build does not know is never shown")
    cache("Only Who","DRUID","wg")
    check(class({name="Only Who",class="WARLOCK"})=="DRUID","the cache wins over a Who class")

    -- Rows: colour, detail, filter, repaint on the signal.
    state.entries={{name="Fresh Face",reasonIds={"spam"}},{name="Plain Face",reasonIds={"spam"}}}
    S.RefreshGuildBlacklist()
    local plain=rowFor(S,"Fresh Face")
    check(plain.name.textColor[1]==p.colors.text[1],"a classless guild row is plain")
    local repaints=0
    local refresh=S.RefreshGuildBlacklist
    S.RefreshGuildBlacklist=function(...) repaints=repaints+1; return refresh(...) end
    encounter(ledger,"Fresh Face","fg","WARLOCK",5000)
    check(repaints==1 and rowFor(S,"Fresh Face").name.textColor[1]==.8 and rowFor(S,"Plain Face").name.textColor[1]==p.colors.text[1],
        "the signal repaints the Guild page and colours the sighted player only")
    encounter(ledger,"Fresh Face","fg","WARLOCK",5001)
    check(repaints==1,"the same class again does not repaint")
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
    local seen=listen(c.p)
    encounter(ledger,"Listed Subject","private-guid","ROGUE",c.e.GetServerTime())
    b:advance(60)
    local after=W.rows(c)["Listed Subject"]
    W.check(seen.n==1 and #b.packets==packets and after.class==nil and after.rev==before.rev,
        "a cached class sends no packet and leaves the shared row and its rev alone")
    local token,_,scope=c.g.context()
    W.check(c.p.GuildBlacklistActions.records()[1].class=="ROGUE","the row shows the cached class")
    W.guildEvent(c,303)
    b:advance(60)
    W.check(ledger.guildClass(3,"Listed Subject")=="ROGUE" and next(c.e.WhowhoEncounterDB.guildClasses),
        "leaving the guild keeps the cached class")
end

print(("RESULT guild_class_cache %d passed"):format(count+W.count()))
