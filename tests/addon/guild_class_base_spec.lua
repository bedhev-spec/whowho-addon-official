-- Simulated widgets and native reads; the guild transport is a local fixture. Real client behaviour needs in-game checks.
-- Characterization of class handling for Guild Blacklist rows with an empty class cache and no saved entry: what the
-- rows, the filter, the encounter ledger and the wire format do then.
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
local OTHER="Lune Pâle"

-- Guild page with a stub backend: the rows the page draws come from state.entries.
local function guildPage()
    local p,s,e=H.fresh(root,nil,{1280,800},{region=3,time=100})
    e.GetLocale=function() return "enUS" end
    e.UnitExists=function() return false end
    e.GetNumGroupMembers=function() return 0 end
    e.C_FriendList={}
    e.C_Timer={}
    e.InCombatLockdown=function() return false end
    e.C_ClassColor={GetClassColor=function(token)
        if token=="MAGE" then return {r=.4,g=.8,b=1} end
        if token=="WARLOCK" then return {r=.8,g=.6,b=1} end
    end}
    s:event("ADDON_LOADED","WhoWho")
    local state={entries={}}
    p.GuildBlacklist={
        canShareNote=assert(p.GuildBlacklist.canShareNote),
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
local function visibleText(parent,caption)
    for _,child in ipairs(parent.children) do
        if child.kind=="FontString" and child:IsVisible() and child:GetText()==caption then return child end
        local nested=visibleText(child,caption)
        if nested then return nested end
    end
end

-- records(): with an empty cache and no saved entry, the row class is exactly the shared row's class.
do
    local p,_,_,_,state=guildPage()
    local G=p.GuildBlacklistActions
    local key=p.GuildBlacklistName.Key
    state.entries={{name=NAME,class="MAGE",reasonIds={"spam"}},{name=OTHER,reasonIds={"other"}}}
    local records,scope=G.records()
    check(scope=="read:g" and #records==2,"records lists both shared rows")
    check(records[1].class=="MAGE" and records[2].class==nil,"records: a shared class is carried, a missing one stays nil")
    check(records[1].searchKey==key(NAME) and records[1].membership=="guildBlacklist"
        and records[1].id=="read:g\0"..key(NAME),"records: identity fields are the folded name in the guild scope")
    check(records[1].blacklistSavedClass==nil and records[1].blacklistWhoClass==nil,"records: no personal class fields on a guild row")
end

-- Guild rows: class colour, no (?) marker, class filter on the model, detail class name.
do
    local p,s,e,S,state=guildPage()
    state.entries={{name=NAME,class="MAGE",reasonIds={"spam"}},{name=OTHER,reasonIds={"other"}}}
    S.RefreshGuildBlacklist()
    local classed,plain=rowFor(S,NAME),rowFor(S,OTHER)
    check(classed and plain,"both guild rows are drawn")
    check(classed.name.textColor[1]==.4 and classed.name.textColor[3]==1,"a shared class colours the guild row name")
    check(plain.name.textColor[1]==p.colors.text[1] and plain.name.textColor[2]==p.colors.text[2],
        "a guild row without a class keeps the plain text colour")
    check(not classed.classMarker:IsShown() and not plain.classMarker:IsShown(),
        "guild rows never show the (?) marker, with or without a class")
    classed:Click()
    check(visibleText(S.details,"Mage"),"the detail pane names the shared class")

    -- A shared class change repaints the row only when the page is refreshed.
    state.entries[2].class="WARLOCK"
    check(plain.name.textColor[1]==p.colors.text[1],"the row keeps its colour until the page repaints")
    S.RefreshGuildBlacklist()
    check(rowFor(S,OTHER).name.textColor[1]==.8,"a refresh draws the newly shared class")

    local roster=p.RosterModel
    local records=p.GuildBlacklistActions.records()
    local function names(filter)
        local out={}
        for _,r in ipairs(roster.Filter(records,{section="guildBlacklist",query="",searchKey=p.GuildBlacklistName.Key,
            classFilter=filter,sortByName=true})) do out[#out+1]=r.fullName end
        return table.concat(out,",")
    end
    state.entries[2].class=nil
    records=p.GuildBlacklistActions.records()
    check(names("MAGE")==NAME,"the class filter keeps a shared-class row")
    check(names("UNASSIGNED")==OTHER,"the Unknown filter keeps the classless row")
    check(names("WARLOCK")=="","a class nobody has matches no row")
    check(names(nil)==NAME..","..OTHER or names(nil)==OTHER..","..NAME,"no filter keeps every row")
end

-- Personal Blacklist rows: saved class, then Who class, else plain; never a marker.
do
    local p,s,e,A=T.fresh()
    e.C_ClassColor={GetClassColor=function(class)
        return class=="MAGE" and {r=.4,g=.8,b=1} or class=="WARLOCK" and {r=.8,g=.6,b=1} or nil
    end}
    local saved=s:add("Saved Class","gs")
    local who=s:add("Who Class","gw")
    local both=s:add("Both Class","gb")
    local none=s:add("No Class","gn")
    assert(A.store.observeBlacklist(saved.id,{region=3,name=saved.fullName,guid="gs",class="MAGE",source="Target",at=100}))
    assert(A.store.observeWho(who.id,3,who.fullName,100,"WARLOCK"))
    assert(A.store.observeBlacklist(both.id,{region=3,name=both.fullName,guid="gb",class="MAGE",source="Target",at=100}))
    assert(A.store.observeWho(both.id,3,both.fullName,100,"WARLOCK"))
    A.refresh()
    local function item(id)
        for _,r in ipairs(A.records) do if r.id==id then return r end end
    end
    check(item(saved.id).blacklistSavedClass=="MAGE" and item(saved.id).blacklistWhoClass==nil,"saved class fills blacklistSavedClass")
    check(item(who.id).blacklistSavedClass==nil and item(who.id).blacklistWhoClass=="WARLOCK","Who class fills blacklistWhoClass")
    check(item(both.id).blacklistSavedClass=="MAGE" and item(both.id).blacklistWhoClass==nil,"a saved class wins over a Who class")
    check(item(none.id).blacklistSavedClass==nil and item(none.id).blacklistWhoClass==nil,"no evidence leaves both empty")
    p.Toggle()
    p.Shell.SetSection("blacklist")
    local function row(record)
        for _,r in ipairs(p.Shell.rows) do if r.record and r.record.id==record.id then return r end end
    end
    check(row(saved).name.textColor[1]==.4 and row(who).name.textColor[1]==.8 and row(both).name.textColor[1]==.4,
        "a Personal row takes its saved class, else its Who class")
    check(row(none).name.textColor[1]==1 and not row(none).classMarker:IsShown() and not row(saved).classMarker:IsShown(),
        "a classless Personal row stays plain and shows no marker")
end

-- Encounter ledger: guild-range rows keep the validated class; conflicting and combat reads give none.
do
    local _,s,e,A,world=T.guildWorld()
    local ledger=A.encounterLedger
    world.meet("Guild Person","gp")
    local rows=e.WhowhoEncounterDB.regions[3]
    check(#rows==1 and rows[1].playerId>=1e9 and rows[1].class=="MAGE" and rows[1].faction=="Horde",
        "a guild-range encounter stores the GUID-checked class")
    check(ledger.knownFor(rows[1]).class.value=="MAGE","knownFor returns the stored guild class")

    -- A control out of combat reads the class; the same flow in combat records the player but reads none.
    local function stored(guid)
        for _,row in ipairs(e.WhowhoEncounterDB.regions[3] or {}) do if row.guid==guid then return row end end
    end
    world.listed["Control Person"]=true
    local before=world.classReads
    world.meet("Control Person","gk")
    check(world.classReads>before and stored("gk") and stored("gk").class=="MAGE","out of combat the class is read and stored")
    world.listed["Combat Person"]=true
    before=world.classReads
    s.combat(true)
    world.meet("Combat Person","gc")
    s.combat(false)
    check(world.classReads==before and stored("gc") and stored("gc").playerId>=1e9 and stored("gc").class==nil,
        "a guild encounter seen in combat is recorded without a class and none is read")
    s:tick(700)
    world.meet("Combat Person","gc")
    check(world.classReads>before and stored("gc").class=="MAGE","meeting the player again out of combat stores the class")

    -- Combat starting during the class read discards that read.
    world.listed["Flip Person"]=true
    local readClass=e.UnitClass
    e.UnitClass=function(token) local a,b=readClass(token); s.combat(true); return a,b end
    before=world.classReads
    world.meet("Flip Person","gf")
    e.UnitClass=readClass
    s.combat(false)
    check(world.classReads>before and stored("gf") and stored("gf").class==nil,
        "combat starting mid-read stores no class")

    -- Target and mouseover disagree on the class: none is stored.
    world.listed["Split Person"]=true
    e.UnitClass=function(token)
        if token=="target" then return "Mage","MAGE" end
        return "Rogue","ROGUE"
    end
    s:set("mouseover","Split Person","gx")
    s:set("target","Split Person","gx",true)
    local active=ledger.snapshot(3,e.GetServerTime()).Now
    local split
    for _,row in ipairs(active) do if row.guid=="gx" then split=row end end
    check(split and split.playerId>=1e9 and split.class==nil,"two units that disagree leave a guild encounter classless")
end

-- A guild class read sends nothing to guildmates and leaves the guild payload as it was.
do
    local b=W.bus()
    local c=b:client("Class Sender")
    b:advance(5)
    local row=W.add(c,"Listed Subject","MAGE")
    local ok=W.share(c,row,(c.g.context()))
    W.check(ok=="shared","setup: the row is shared")
    b:advance(5)
    local rowsBefore=W.rows(c)["Listed Subject"]
    W.check(rowsBefore and rowsBefore.class=="MAGE","the shared row carries the class")
    local packets=#b.packets
    local ledger=c.a.encounterLedger
    local id=assert(ledger.start({id=row.id,name=row.fullName,guid="private-guid"},3,c.e.GetServerTime()))
    ledger.observe(id,true,false,0,"Durotar",nil,false,false,"WARLOCK","Horde")
    ledger.stop(id,0)
    b:advance(60)
    local after=W.rows(c)["Listed Subject"]
    W.check(#b.packets==packets and after.class=="MAGE" and after.rev==rowsBefore.rev,
        "an observed class changes neither the packets nor the shared row")
end

print(("RESULT guild_class_base %d passed"):format(count+W.count()))
