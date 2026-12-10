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
    -- Display only: the Add evidence still carries the recorded class, which is none.
    local evidence
    local open=c.p.Shell.OpenPlayerAdd
    c.p.Shell.OpenPlayerAdd=function(_,_,ev) evidence=ev end
    c.press(c.slot("Gwen Classless").addFriend)
    c.p.Shell.OpenPlayerAdd=open
    check(evidence and evidence.guid==m.guid and evidence.class==nil,"the resolved class is never offered to Add as evidence")
end

print(("RESULT guild_class_surfaces %d passed"):format(T.count()))
