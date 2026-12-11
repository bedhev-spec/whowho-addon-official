-- Simulated widgets and a local guild fixture; real client behaviour needs in-game checks.
-- One class resolver (EncounterLedger.guildRowClass) on the Encounters list and the Group pane: a guild-range or
-- classless row takes the cached unit read, then the shared class, and recolours when either changes.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local W=dofile(root.."/tests/addon/group_pane_support.lua")(root)
local check=T.check

-- Encounters list: a guild-range encounter recorded with no class.
do
    local p,s,e,A,world=T.guildWorld()
    local ledger=A.encounterLedger
    local key=p.GuildBlacklistName.Key
    local shared
    p.GuildBlacklist.bannerLookup=function()
        return function(name)
            if key(name)==key("Guild Person") then return "guild:1:"..key(name),"Griefing",{},shared end
        end
    end
    local id=assert(ledger.start({id=1,guild=true,name="Guild Person",guid="gq"},3,90))
    ledger.observe(id,true,false,0,"Durotar",nil,false,false,nil,nil)
    ledger.stop(id,0)
    p.Toggle()
    p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    local function slot()
        for _,child in ipairs(pane.children) do
            if child.entry and child:IsVisible() then return child end
        end
    end
    local neutral=p.colors.text[1]
    local row=assert(ledger.groups(3,e.GetServerTime())[1],"setup: the encounter is listed").row
    check(slot() and slot().name.textColor[1]==neutral and ledger.knownFor(row)==nil,"setup: no class from any source")
    shared="WARLOCK"
    p.Signals.emit("guildChanged")
    check(ledger.knownFor(row).class.value=="WARLOCK" and slot().name.textColor[1]~=neutral,
        "a class only the guild shared colours the row")
    assert(ledger.cacheGuildClass(3,"Guild Person","MAGE","gq",ledger.now()))
    p.Signals.emit("guildClassChanged")
    check(ledger.knownFor(row).class.value=="MAGE","the cached unit read outranks the shared class")
    check(ledger.knownFor(row,function() return "WARLOCK" end).class.value=="MAGE","also with a finder passed in")
    -- The cache of another GUID is another player: the shared class stands.
    assert(ledger.cacheGuildClass(3,"Guild Person","MAGE","other",ledger.now()+1))
    check(ledger.knownFor(row).class.value=="WARLOCK","a cache entry of another GUID gives nothing")
    check(row.class==nil,"the row itself is never written")
    -- The shared lookup is built once per pass, not per row.
    local builds=0
    local lookup=p.GuildBlacklist.bannerLookup
    p.GuildBlacklist.bannerLookup=function(...) builds=builds+1; return lookup(...) end
    pane:Refresh()
    check(builds==1,"one shared-class lookup per colour pass, not per row: "..builds)
end

-- A class cached with nothing shared recolours the shown Encounters row on guildClassChanged alone.
do
    local p,s,e,A=T.guildWorld()
    local ledger=A.encounterLedger
    p.GuildBlacklist.bannerLookup=function() return function() end end
    local id=assert(ledger.start({id=1,guild=true,name="Cache Person",guid="gc"},3,90))
    ledger.observe(id,true,false,0,"Durotar",nil,false,false,nil,nil)
    ledger.stop(id,0)
    p.Toggle()
    p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    local slot
    for _,child in ipairs(pane.children) do
        if child.entry and child:IsVisible() then slot=child end
    end
    local neutral=p.colors.text[1]
    check(slot and slot.name.textColor[1]==neutral,"setup: a neutral row with nothing shared")
    assert(ledger.cacheGuildClass(3,"Cache Person","MAGE","gc",ledger.now()))
    p.Signals.emit("guildClassChanged")
    check(slot.name.textColor[1]~=neutral,"the cached class recolours the shown row")
end

-- A class the row read itself (GUID-proven) is never replaced by a name-only shared class, even when the cache holds another GUID.
do
    local p,s,e,A,world=T.guildWorld()
    local ledger=A.encounterLedger
    local key=p.GuildBlacklistName.Key
    p.GuildBlacklist.bannerLookup=function()
        return function(name)
            if key(name)==key("Kept Person") then return "guild:1:"..key(name),"Griefing",{},"MAGE" end
        end
    end
    local id=assert(ledger.start({id=1,guild=true,name="Kept Person",guid="gq"},3,90))
    ledger.observe(id,true,false,0,"Durotar",nil,false,false,"WARRIOR",nil)
    ledger.stop(id,0)
    local row=assert(ledger.groups(3,e.GetServerTime())[1]).row
    assert(ledger.cacheGuildClass(3,"Kept Person","MAGE","other",ledger.now()+1))
    check(ledger.knownFor(row).class.value=="WARRIOR","the row's own class beats a shared class and another GUID's cache")
end

-- A Personal-linked row with no class of its own takes the same fallback (cache of its GUID, then the shared class).
do
    local E=dofile(root.."/tests/addon/encounter_support.lua")(root)
    local c=E.world({"Pat Linked"},{})
    local key=c.p.GuildBlacklistName.Key
    local shared
    c.p.GuildBlacklist.bannerLookup=function()
        return function(name)
            if key(name)==key("Pat Linked") then return "guild:1:"..key(name),"Griefing",{},shared end
        end
    end
    c.record(c.people[1],100,"Durotar")
    local row=assert(c.ledger.groups(3,c.now)[1]).row
    check(row.playerId<1e9 and c.ledger.knownFor(row)==nil,"setup: a Personal-linked row with no class")
    shared="MAGE"
    check(c.ledger.knownFor(row).class.value=="MAGE","the shared class")
    assert(c.ledger.cacheGuildClass(3,"Pat Linked","PRIEST","other",c.ledger.now()))
    check(c.ledger.knownFor(row).class.value=="MAGE","a cache entry of another GUID gives nothing")
    assert(c.ledger.cacheGuildClass(3,"Pat Linked","PRIEST",c.people[1].guid,c.ledger.now()+1))
    check(c.ledger.knownFor(row).class.value=="PRIEST","the cache of its own GUID outranks the shared class")
end

-- A Personal-linked row seen under a name the saved player no longer has: the name-only classes of whoever holds that name now
-- are not the player's; the saved name's are.
do
    local E=dofile(root.."/tests/addon/encounter_support.lua")(root)
    local c=E.world({"Pat Linked"},{})
    local key=c.p.GuildBlacklistName.Key
    local shared={}
    c.p.GuildBlacklist.bannerLookup=function()
        return function(name)
            if shared[key(name)] then return "guild:1:"..key(name),"Griefing",{},shared[key(name)] end
        end
    end
    local person=c.people[1]
    local id=assert(c.ledger.start({id=person.id,name="Old Alias",guid=person.guid},3,c.now-100))
    c.ledger.observe(id,true,false,0,"Durotar",nil,false,false,nil,nil)
    c.ledger.stop(id,0)
    local row=assert(c.ledger.groups(3,c.now)[1]).row
    check(row.name=="Old Alias" and row.playerId<1e9 and c.ledger.knownFor(row)==nil,"setup: a linked row under an old name, no class")
    shared[key("Old Alias")]="WARLOCK"
    check(c.ledger.knownFor(row)==nil,"the shared class of whoever holds the old name is not the player's")
    shared[key("Pat Linked")]="MAGE"
    check(c.ledger.knownFor(row).class.value=="MAGE","the shared class of the saved name is")
end

-- Group pane: a member with no recorded class.
do
    local c=W.world()
    local key=c.p.GuildBlacklistName.Key
    local shared
    c.e.C_ClassColor={GetClassColor=function(class) if class then return {r=.4,g=.8,b=1} end end}
    c.p.GuildBlacklist.bannerLookup=function()
        return function(name)
            if key(name)==key("Gwen Classless") then return "guild:1:"..key(name),"Griefing",{},shared end
        end
    end
    local m=W.member("Gwen Classless",1,nil)
    c.group{kind="party",place="Westfall",ago=600,members={m}}
    c.show(1280)
    local neutral=c.p.colors.text[1]
    check(c.slot("Gwen Classless").name.textColor[1]==neutral,"setup: a classless member is plain")
    shared="WARLOCK"
    c.p.Signals.emit("guildChanged")
    check(c.slot("Gwen Classless").name.textColor[1]~=neutral,"the guild's shared class colours the member")
    shared=nil
    c.p.Signals.emit("guildChanged")
    check(c.slot("Gwen Classless").name.textColor[1]==neutral,"and gone with it")
    assert(c.A.encounterLedger.cacheGuildClass(3,"Gwen Classless","MAGE",m.guid,c.A.encounterLedger.now()))
    c.p.Signals.emit("guildClassChanged")
    check(c.slot("Gwen Classless").name.textColor[1]~=neutral,"a cached class colours it and repaints on guildClassChanged")
    -- One shared-class lookup per pane refresh for all classless members, besides each member's own chip lookup.
    c.group{kind="party",place="Duskwood",ago=200,members={W.member("Ima Classless",5,nil),W.member("Jon Classless",6,nil),
        W.member("Kit Classless",7,nil)}}
    local builds,lookup=0,c.p.GuildBlacklist.bannerLookup
    c.p.GuildBlacklist.bannerLookup=function(...) builds=builds+1; return lookup(...) end
    c.pane:Refresh()
    c.p.GuildBlacklist.bannerLookup=lookup
    local members=0
    for _,slot in ipairs(c.slots()) do if slot.entry.member then members=members+1 end end
    check(members==4 and builds==members+1,"one finder per pane refresh, plus each member's chip lookup: "..builds)
    c.press(c.slot("Gwen Classless"))
    check(c.facts()[2]=="Mage  ·  Level 60  ·  Alliance","the detail pane names the class too: "..tostring(c.facts()[2]))
    -- A cache entry of another GUID is another player.
    local other=W.member("Hugo Otherguid",2,nil)
    c.group{kind="party",place="Westfall",ago=300,members={other}}
    c.p.GuildBlacklist.bannerLookup=function() return function() end end
    assert(c.A.encounterLedger.cacheGuildClass(3,"Hugo Otherguid","MAGE","Player-1-99999999",c.A.encounterLedger.now()))
    c.p.Signals.emit("guildClassChanged")
    check(c.slot("Hugo Otherguid").name.textColor[1]==neutral,"another GUID's cache never colours a member")
    assert(c.A.encounterLedger.cacheGuildClass(3,"Hugo Otherguid","MAGE",other.guid,c.A.encounterLedger.now()+1))
    c.p.Signals.emit("guildClassChanged")
    check(c.slot("Hugo Otherguid").name.textColor[1]~=neutral,"and its own GUID's does")
    -- Display only: the Add evidence still carries the recorded class, which is none.
    local evidence
    local open=c.p.Shell.OpenPlayerAdd
    c.p.Shell.OpenPlayerAdd=function(_,_,ev) evidence=ev end
    c.press(c.slot("Gwen Classless").addFriend)
    c.p.Shell.OpenPlayerAdd=open
    check(evidence and evidence.guid==m.guid and evidence.class==nil,"the resolved class is never offered to Add as evidence")
end

-- Group pane: a member saved as a Personal Blacklist entry follows the Personal order (own Who answer above shared); a saved
-- Friend keeps the Guild order (shared above Who).
do
    local c=W.world()
    local key=c.p.GuildBlacklistName.Key
    c.e.C_ClassColor={GetClassColor=function(class)
        return class=="WARRIOR" and {r=.78,g=.61,b=.43} or class=="MAGE" and {r=.4,g=.8,b=1} or nil
    end}
    c.p.GuildBlacklist.bannerLookup=function()
        return function(name)
            if key(name)==key("Bea Blacklisted") or key(name)==key("Fran Friended") then return "guild:1:"..key(name),"Griefing",{},"MAGE" end
        end
    end
    local bea=W.member("Bea Blacklisted",1,nil)
    local fran=W.member("Fran Friended",2,nil)
    c.group{kind="party",place="Westfall",ago=600,members={bea,fran}}
    local blacklisted=assert(c.A.save(nil,"blacklist","Bea Blacklisted","",nil,{"other"}))
    local friend=assert(c.A.save(nil,"friend","Fran Friended",""))
    assert(c.A.store.observeWho(blacklisted.id,3,"Bea Blacklisted",100,"WARRIOR"))
    assert(c.A.store.observeWho(friend.id,3,"Fran Friended",100,"WARRIOR"))
    c.A.refresh()
    c.show(1280)
    check(c.slot("Bea Blacklisted").name.textColor[1]==.78,"a member saved on the Personal Blacklist shows the player's own Who class over the shared one")
    check(c.slot("Fran Friended").name.textColor[1]==.4,"a saved Friend keeps the Guild order: the shared class above Who")
    c.press(c.slot("Bea Blacklisted"))
    check(c.facts()[2]:find("Warrior",1,true)~=nil,"and so does the detail pane: "..tostring(c.facts()[2]))
end

print(("RESULT guild_class_surfaces %d passed"):format(T.count()))
