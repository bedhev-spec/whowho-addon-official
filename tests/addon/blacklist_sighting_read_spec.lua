-- Simulated widgets and native reads. Real game defaults and placement need client validation.
-- Sighting reads: sample identity, guild suppression, raid slots and group context.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh,shown,guildWorld=T.check,T.fresh,T.shown,T.guildWorld

-- The class a Personal entry learns from a player read first as a Guild match proves it was read as a new sighting.
do
    local _,s,_,A=guildWorld()
    s:set("target","Guild Person","gp",true)
    local personal=s:add("Guild Person","gp")
    local known=A.store.get(personal.id).lastKnown
    check(known and known.class and known.class.value=="MAGE" and known.faction.value=="Horde",
        "a Personal entry added for a Guild-listed player is read again under its own id")
end

-- A guild match is the same sighting only with the same GUID; a player is its region and GUID, so another displayed name is the same group.
for _,case in ipairs({{"another displayed name","GUILD PERSON","gp",1,0},{"another GUID","Guild Person","gp2",1,1}}) do
    local _,s,_,_,world=guildWorld()
    s:set("target","Guild Person","gp",true)
    s:set("target",case[2],case[3],true)
    for _=1,12 do s:tick(1) end
    check(#world.groups("gp")==case[4] and #world.groups("gp2")==case[5],
        case[1].." under the same key starts its own encounter")
end

-- A Personal entry that cannot match this GUID still owns its name: a Guild listing of it adds no match.
do
    local _,s,e,_,world=guildWorld()
    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    e.UnitClass=function() return nil end
    e.UnitFactionGroup=function() return nil end
    s:add("Guild Person",nil)
    world.meet("Guild Person","gp")
    check(sounds==1,"the Personal entry alerts first")
    s:tick(60)
    world.meet("Guild Person","gp2")
    s:tick(10)
    check(sounds==1 and not shown(e.WhowhoBlacklistLiveBanner),"another GUID with a Personal entry's name is not a Guild match")
end

-- A counted raid slot that is not a player yet is read again without any event.
do
    local _,s,e=fresh()
    e.IsInRaid=function() return true end
    e.GetNumGroupMembers=function() return 1 end
    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    s:add("Raid Person","raid")
    s:event("GROUP_ROSTER_UPDATE")
    for _=1,2 do s:tick(1) end
    s:set("raid1","Raid Person","raid")
    for _=1,6 do s:tick(1) end
    check(sounds==1,"a raid slot filled later is alerted without another event")
end

-- Without a readable place, the group context is exact: only true party membership counts.
for _,case in ipairs({{false,nil},{true,"Group"}}) do
    local _,s,e,A=fresh()
    e.GetRealZoneText=function() return nil end
    e.UnitInRaid=function() return nil end
    e.UnitInParty=function() return case[1] end
    s:add("Border Person","border")
    s:set("target","Border Person","border",true)
    local row=A.encounterLedger.snapshot(3,e.GetServerTime()).Now[1]
    check(row and row.groupContext==case[2] and not row.zone,"UnitInParty "..tostring(case[1]).." gives group context "..tostring(case[2]))
end

-- The instance gate reads two values; a hidden flag or kind never allows the banner.
do
    local p,_,e=fresh()
    local R,hidden=p.BlacklistSightingRead,nil
    e.issecretvalue=function(value) return value~=nil and value==hidden end
    e.IsInInstance=function() return true,"pvp" end
    check(R.allowsLiveBanner(),"a battleground allows the live banner")
    hidden=true
    check(not R.allowsLiveBanner(),"a hidden instance flag does not allow it")
    hidden="pvp"
    check(not R.allowsLiveBanner(),"a hidden instance kind does not allow it")
end

-- A name saved under another GUID, or as a Blacklist entry, is no Guild match.
do
    local p,s,_,A=fresh()
    local R=p.BlacklistSightingRead
    local lookup=function() return "guild:1","Griefing" end
    s:add("Friend Person","g1",nil,"friend")
    check(R.guildMatch(A.store,3,"Friend Person","g1",lookup)=="guild:1","a Friend of the same GUID leaves the Guild match")
    check(R.guildMatch(A.store,3,"Friend Person","g2",lookup)==nil,"another GUID under a saved name is a conflict, not a Guild match")
    s:add("Listed Person","g3")
    check(R.guildMatch(A.store,3,"Listed Person","g3",lookup)==nil,"a Blacklist entry owns its name")
end

-- readSighting on one unit: self, a plate that is another player, a Guild match gone while unsettled, a spent retry.
local function reader()
    local p,s,e,A=fresh()
    local R=p.BlacklistSightingRead
    local c={s=s,e=e,A=A,R=R}
    function c.read(sampled,metadata,plate)
        metadata=metadata or {}
        metadata.previous=metadata.previous or {}
        metadata.requested=metadata.requested or {}
        return R.readSighting("target","Target",A.store,3,sampled,metadata,function() return true end,plate)
    end
    return c
end
do
    local c=reader()
    c.s.units.target={name="Self Person",guid="gs",self=true}
    check(c.read({})==false,"the player's own unit shows nobody")
end
do
    local c=reader()
    c.s:add("Plate Person","g1")
    c.s.units.target={name="Plate Person",guid="g1"}
    local _,_,_,changed=c.read({},nil,{name="Plate Person",guid="g2"})
    check(changed==true,"a plate of another GUID is reported as changed")
    local sighting=c.read({},nil,{name="Plate Person",guid="g1"})
    check(type(sighting)=="table" and sighting.guid=="g1","the plate of the same name and GUID reads the match")
end
for _,case in ipairs({
    {"a Guild match seen before","Gone Person","g1",true,nil},
    {"a Personal match seen before","Gone Person","g1",false,false},
    {"a Guild match of another GUID seen before","Gone Person","g2",true,false},
}) do
    local c=reader()
    c.s.units.target={name="Gone Person",guid="g1"}
    local metadata={guildUnavailable=true,previous={target={id="guild:1",name=case[2],guid=case[3],guild=case[4] or nil}}}
    check(c.read({},metadata)==case[5],"an unsettled Guild list keeps "..case[1].." unknown or drops it")
end
do
    local c=reader()
    c.s.units.target={name="Self Person",guid="gs",self=true}
    local sampled={retry=true}
    c.read(sampled,{retried="incomplete"})
    check(sampled.retry==nil,"a retry is spent by the read that takes it")
end

-- Fields saved for another GUID are not this player's: the capture runs again.
for _,case in ipairs({{"old",1},{"g1",0}}) do
    local c=reader()
    local record=c.s:add("Owned Person","g1")
    c.s.units.target={name="Owned Person",guid="g1"}
    local ledger,captures=c.A.encounterLedger,0
    local find=ledger.findBlacklist
    ledger.findBlacklist=function(...)
        local saved,standing=find(...)
        if saved then saved.lastKnown={guid=case[1],class={value="MAGE"},faction={value="Horde"}} end
        return saved,standing
    end
    local capture=c.A.captureBlacklistMetadata
    c.A.captureBlacklistMetadata=function(...) captures=captures+1; return capture(...) end
    c.read({id=record.id,name=record.fullName,guid="g1",incomplete=true},{requested={target=true}})
    check(captures==case[2],"fields known for GUID "..case[1].." capture "..case[2].." times for g1")
end

-- A read that waits for the clock is retried, unless that retry was cancelled or already made.
for _,case in ipairs({{nil,true},{"cancelled",false}}) do
    local c=reader()
    c.s:add("Clock Person","g1")
    c.s.units.target={name="Clock Person",guid="g1"}
    c.e.UnitClass=function() return "Mage","MAGE" end
    c.e.GetServerTime=function() return nil end
    local sighting=c.read({},{retried=case[1]})
    check(sighting and sighting.incomplete and (sighting.retry==true)==case[2],"a read waiting for the clock retries: "..tostring(case[2]))
end

-- A fixed set of fields settles only the sample of the same GUID.
for _,case in ipairs({{"g1",nil},{"g2",true}}) do
    local p=fresh()
    local store={get=function() return {lastKnown={guid="g1",class="MAGE",faction="Horde"}} end}
    local sighting=p.BlacklistSightingRead.settleSample(store,{id=1,guid=case[1],incomplete=true,retry=true})
    check(sighting.incomplete==case[2] and sighting.retry==case[2],"saved fields of g1 settle a sample of "..case[1].." only if equal")
end

-- Group context: a raid slot is a positive whole number, a party member exactly true.
do
    local p,_,e=fresh()
    local R=p.BlacklistSightingRead
    local inParty
    e.UnitInParty=function() return inParty end
    for _,case in ipairs({{1,"Raid"},{40,"Raid"},{0,nil},{-1,nil},{1.5,nil},{math.huge,nil},{"1",nil},{false,nil}}) do
        e.UnitInRaid=function() return case[1] end
        check(R.readGroupContext("target")==case[2],"UnitInRaid "..tostring(case[1]).." gives "..tostring(case[2]))
    end
    e.UnitInRaid=function() return nil end
    for _,case in ipairs({{true,"Group"},{1,nil},{false,nil}}) do
        inParty=case[1]
        check(R.readGroupContext("target")==case[2],"UnitInParty "..tostring(case[1]).." gives "..tostring(case[2]))
    end
end

-- The maintained Blacklist count answers first; without it the records are scanned.
do
    local p,s,_,A=fresh()
    local R=p.BlacklistSightingRead
    s:add("Listed Person","g1")
    check(R.hasBlacklist(),"a listed entry is counted")
    local counts=A.counts
    A.counts={blacklist=0}
    check(not R.hasBlacklist(),"the maintained count answers without scanning the records")
    A.counts=nil
    check(R.hasBlacklist(),"without a count the records are scanned")
    A.counts=counts
end

-- Banner class source: saved lastKnown, then the roster's saved class; a name-only class (Who, shared, cache) is only a hint.
do
    local p,s,e,A=fresh()
    local R=p.BlacklistSightingRead
    local rec=s:add("Source Person","src")
    local function item()
        for _,x in ipairs(A.records) do if x.id==rec.id then return x end end
    end
    local function class(lookup) return (R.savedSighting(A.store,A.region,rec.fullName,"src",lookup) or {}).class end
    item().blacklistWhoClass,item().blacklistSavedClass="ROGUE","PRIEST"
    check(class()=="PRIEST","the roster's saved class outranks a class found by Who")
    item().blacklistSavedClass=nil
    check(class()==nil and (R.savedSighting(A.store,A.region,rec.fullName,"src") or {}).hint=="ROGUE",
        "a Who class is only a hint while nothing is saved")
    assert(A.store.observeBlacklist(rec.id,{region=3,name=rec.fullName,guid="src",class="MAGE",source="Target",at=100}))
    item().blacklistSavedClass="PRIEST"
    check(class()=="MAGE","the saved lastKnown class outranks the roster's classes")
    local real=A.store
    local function withKnown(known)
        local function wrap(fn) return function(...)
            local r,issue=fn(...)
            if r then r.lastKnown=known end
            return r,issue
        end end
        return setmetatable({get=wrap(real.get),find=wrap(real.find),findByGuid=wrap(real.findByGuid)},{__index=real})
    end
    check(R.savedSighting(withKnown({class={value=7}}),A.region,rec.fullName,"src").class==nil,
        "a non-string saved lastKnown class is never passed to the banner")
    for _,bad in ipairs({5,"MAGE"}) do
        check(R.savedSighting(withKnown({class=bad}),A.region,rec.fullName,"src").class=="PRIEST",
            "a non-table saved lastKnown class falls through to the roster class without error")
    end
    item().blacklistSavedClass,item().blacklistWhoClass={},{}
    check(R.savedSighting(withKnown(nil),A.region,rec.fullName,"src").class==nil,
        "a non-string roster class is never passed to the banner")
    check(R.savedSighting(withKnown(nil),A.region,rec.fullName,"src").hint==nil,
        "a non-string roster hint is never passed to the banner")
    check(R.savedSighting(A.store,A.region,"Guild Only","gg",function() return "gid","Reason",{},{} end).class==nil,
        "a non-string guild class is never passed to the banner")
    check(R.savedSighting(A.store,A.region,"Guild Only","gg",function() return "gid","Reason",{},"DRUID" end).class=="DRUID",
        "a string guild class reaches the banner")
end

-- A Personal entry typed in lowercase still matches the world's capitalized name; its saved spelling stays.
do
    local p,s,e,A=fresh()
    local R=p.BlacklistSightingRead
    local rec=s:add("veyra ashfall","vg")
    local sighting=R.savedSighting(A.store,A.region,"Veyra Ashfall","vg")
    check(sighting and sighting.id==rec.id and sighting.name=="Veyra Ashfall","a differently cased world name reads the saved sighting")
    check(A.encounterLedger.findBlacklist(A.store,A.region,"Veyra Ashfall","vg"),"the ledger finds the entry across case")
    s:set("target","Veyra Ashfall","vg",true)
    for _=1,3 do s:tick(1) end
    check(shown(e.WhowhoBlacklistLiveBanner),"the live banner appears for the capitalized world name")
    check(A.encounterLedger.latestBlacklistObservation(A.store.get(rec.id)),"the encounter ledger sees the capitalized name as the saved player")
    check(A.store.get(rec.id).fullName=="veyra ashfall","the saved spelling is untouched")
end

-- A Personal entry with no saved class: the live read comes before a stored class (guild shared or cached); unread, that one shows.
for _,case in ipairs({{"read","MAGE","shared"},{"unreadable","WARRIOR","shared"},{"read","MAGE","cached"},{"unreadable","WARRIOR","cached"}}) do
    local p,s,e,A=fresh()
    e.UnitClass=function() if case[1]=="read" then return "Mage","MAGE" end end
    e.UnitFactionGroup=function() return "Horde" end
    e.GetRealZoneText=function() return "Durotar" end
    local key=p.GuildBlacklistName.Key
    p.GuildBlacklist.bannerLookup=function()
        return function(name)
            if key(name)==key("Dual Person") then return "guild:1:dual","Griefing",{"other"},case[3]=="shared" and "WARRIOR" or nil end
        end
    end
    local classes,show={},p.BlacklistBanner.showLive
    p.BlacklistBanner.showLive=function(name,reasons,encounter,class)
        classes[#classes+1]=class
        return show(name,reasons,encounter,class)
    end
    local rec=s:add("Dual Person","gd")
    if case[3]=="cached" then assert(A.encounterLedger.cacheGuildClass(3,"Dual Person","WARRIOR","gd",A.encounterLedger.now())) end
    A.refresh()
    s:set("target","Dual Person","gd",true)
    s:tick(1)
    check(#classes==1 and classes[1]==case[2],"the first Personal banner shows "..case[2].." when the live class is "..case[1].." (hint "..case[3]..")")
    local known=A.store.get(rec.id).lastKnown
    check((known and known.class and known.class.value)==(case[1]=="read" and "MAGE" or nil),
        "only a live read is saved as the entry's class, never the hint")
end

print("RESULT blacklist-sighting reads simulated "..T.count().." passed")
