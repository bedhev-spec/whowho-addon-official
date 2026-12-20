-- Encounter ledger: persists sightings by region; its lookups match rows to saved players by name, guid and id.
local P=WhowhoPreview
local A=P.manual
local E={}
A.encounterLedger=E

local active, aliases, db={},{},nil
-- Session only: open encounter id -> its meeting, shared by every open encounter of one player; counted is the stored row.
local meetings={}
local hour, day, limit=3600,86400,500
local countInterval=600
local againGap=45*60
local revision=0
local read=A.nativeRead.read

local function stamp(value)
    return type(value)=="number" and value>=0 and value<math.huge and value%1==0
end

function E.now()
    local now=read(GetServerTime)
    if stamp(now) then return now end
end

local function newer(a,b)
    local at,bt=a.endedAt or a.startedAt,b.endedAt or b.startedAt
    return at>bt or (at==bt and a.id>b.id)
end

local function seenLater(a,b)
    return a.lastObservedAt>b.lastObservedAt or (a.lastObservedAt==b.lastObservedAt and a.id>b.id)
end

-- Guild players get local ids from this base up, clear of the Personal ids.
local guildBase=1e9

-- A player is its region and GUID, whichever list recorded the row or under which name: a deleted then re-added entry
-- (new id), a rename and a Guild then Personal listing keep one history. playerId only says which list recorded a row.
local function samePlayer(a,b)
    return a.region==b.region and a.guid==b.guid
end

local function sameList(a,b)
    return (a.playerId>=guildBase)==(b.playerId>=guildBase)
end

local function groupKey(row)
    return ("%.0f:%d:%s"):format(row.region,#row.guid,row.guid)
end

local function episodeKey(row)
    local place=row.zone and ("zone:"..row.zone) or ("context:"..(row.groupContext or ""))
    return groupKey(row)..place
end

local function hasObservation(row)
    return row.target==true or row.mouseover==true or row.nameplate==true or row.roster==true
end

local classes=P.GuildBlacklist.classes
local factions={Alliance=true,Horde=true}
-- Class seen for a guild-listed player: "region:folded name" -> {class,guid,at}. Local only, never sent to guildmates.
local classCap=1024
local classCount=0
-- Bumped when the class a guild player shows changes; a scan compares it before and after (see BlacklistSightings).
local classRevision=0
-- Bumped by every cache edit that can change a name's derived GUID (nameGuid: the entry's GUID or time; added; an eviction always follows an add).
local classEdits=0
-- Cache key per row (false: the name gives none), so a name is folded once, not on every observe or index rebuild.
-- Whoever renames a row must clear its entry (see E.stop).
local classKeys=setmetatable({},{__mode="k"})

local function validClass(value) return type(value)=="string" and classes[value]==true end
local function validFaction(value) return type(value)=="string" and factions[value]==true end
-- A stored token this build does not know is kept for newer builds but ignored on read.
local function classOf(row) return validClass(row.class) and row.class or nil end
local function factionOf(row) return validFaction(row.faction) and row.faction or nil end

-- Only a key a read can build: canonical region, then a name that is already folded and two-part.
local function readableKey(key)
    if type(key)~="string" then return false end
    local region,folded=key:match("^(%d+):(.+)$")
    return folded~=nil and ("%.0f"):format(tonumber(region))==region and P.CharacterName.IsComplete(folded)
        and P.GuildBlacklistName.Key(folded)==folded
end

-- A saved token this build does not know stays for newer builds; readers ignore it (validClass).
-- A valid entry is kept as saved, so fields a newer build adds survive this build's save.
local function sanitizeClasses(saved)
    local clean,count={},0
    if type(saved.guildClasses)=="table" then
        for key,entry in pairs(saved.guildClasses) do
            if readableKey(key) and type(entry)=="table"
                and type(entry.class)=="string" and entry.class:find("^%u+$")
                and (type(entry.guid)=="string" and entry.guid~="" or entry.who==true and entry.guid==nil)
                and stamp(entry.at) then
                clean[key]=entry
                count=count+1
            end
        end
    end
    saved.guildClasses=clean
    return count
end

-- Drops the oldest entry, never the one just written.
local function evictOldest(map,keep)
    local oldKey,old
    for key,entry in pairs(map) do
        if key~=keep and (not old or entry.at<old.at or (entry.at==old.at and key<oldKey)) then oldKey,old=key,entry end
    end
    if oldKey then map[oldKey]=nil; classCount=classCount-1 end
end

local function valid(row,region)
    return type(row)=="table" and stamp(row.id) and row.id>0 and stamp(row.playerId) and row.playerId>0
        and row.region==region and type(row.guid)=="string" and row.guid~=""
        and P.CharacterName.IsComplete(row.name)
        and (row.zone==nil or (type(row.zone)=="string" and row.zone:find("%S")~=nil))
        and (row.groupContext==nil or row.groupContext=="Raid" or row.groupContext=="Group")
        and stamp(row.startedAt) and stamp(row.lastObservedAt) and stamp(row.endedAt)
        and row.startedAt<=row.lastObservedAt and row.lastObservedAt<=row.endedAt
        and hasObservation(row)
end

local function retained(row,now)
    return not now or not row.endedAt or now-row.endedAt<30*day
end

local function trim(rows,now)
    for i=#rows,1,-1 do
        if i>limit or not retained(rows[i],now) then rows[i]=nil
        else break end
    end
end

local seedClasses -- set below classKey: fills the cache from the saved rows at load
function E.init(saved)
    if saved==nil then saved={version=1,nextId=1,regions={}} end
    if type(saved)~="table" or saved.version~=1 or not stamp(saved.nextId) or saved.nextId<1
        or type(saved.regions)~="table" then return end
    local now=E.now()
    local regions, ids={},{}
    for region,rows in pairs(saved.regions) do
        if not stamp(region) or region==0 or type(rows)~="table" then return end
        local clean={}
        for _,row in pairs(rows) do
            if not valid(row,region) or row.id>=saved.nextId or ids[row.id] then return end
            ids[row.id]=true
            clean[#clean+1]=row
        end
        table.sort(clean,newer)
        trim(clean,now)
        regions[region]=clean
    end
    -- Only a malformed value is dropped, after every row passed.
    local used,nextGuild={},stamp(saved.nextGuildId) and saved.nextGuildId>=guildBase and saved.nextGuildId or guildBase
    for _,rows in pairs(regions) do
        for _,row in ipairs(rows) do
            if type(row.class)~="string" or not row.class:find("^%u+$") then row.class=nil end
            if type(row.faction)~="string" or not row.faction:find("^%a+$") then row.faction=nil end
            used[row.playerId]=true
            if row.playerId>=nextGuild then nextGuild=row.playerId+1 end
        end
    end
    if type(saved.guildIds)~="table" then saved.guildIds={} end
    -- Ids no retained row uses are forgotten; the counter never goes back.
    for key,id in pairs(saved.guildIds) do
        if not used[id] or id<guildBase then saved.guildIds[key]=nil end
    end
    saved.nextGuildId=nextGuild
    saved.regions=regions
    classCount=sanitizeClasses(saved)
    seedClasses(saved.guildClasses,regions)
    while classCount>classCap do evictOldest(saved.guildClasses) end
    db=saved
    WhowhoEncounterDB=saved
end

function E.available()
    return db~=nil and A.store~=nil
end

function E.revision()
    return revision
end

local function savedGuid(record)
    return record.guid or (record.lastKnown and record.lastKnown.guid)
end

-- The saved player behind a row, rechecked against the current store and region.
-- Second result: true when the store and region are still the row's own.
local function savedForRow(row,anyList)
    local store,region=A.store,A.region
    if not store or not row or row.region~=region then return end
    local saved=E.findBlacklist(store,region,row.name,row.guid,anyList)
    if read(GetCurrentRegion)~=region or A.store~=store or A.region~=region then return end
    -- A Personal row belongs to the entry with its GUID (a re-add has a new id), else to its own id.
    if saved and (saved.id==row.playerId or savedGuid(saved)==row.guid) then return saved,true end
    return nil,true
end

-- Keeps the player's class and faction on the row so they outlive the saved entry.
-- A known value is never erased; keepOld stops a saved value from replacing a live read.
local function remember(row,class,faction,keepOld)
    local changed
    if validClass(class) and row.class~=class and not (keepOld and classOf(row)) then row.class=class; changed=true end
    if validFaction(faction) and row.faction~=faction and not (keepOld and factionOf(row)) then
        row.faction=faction; changed=true
    end
    if changed then revision=revision+1 end
end

-- Fills what the saved entry knows and the row still lacks.
local function fill(row)
    if row.class and row.faction then return end
    local saved=savedForRow(row,true)
    local known=saved and saved.lastKnown
    remember(row,known and known.class and known.class.value,known and known.faction and known.faction.value,true)
end

-- A stable local id per guild-listed player: region, folded name and GUID, from the guild range.
local function guildKey(region,name,guid)
    local folded=P.GuildBlacklistName.Key(name)
    if folded then return ("%.0f:%d:%s%d:%s"):format(region,#folded,folded,#guid,guid) end
end

local function guildPlayerId(region,name,guid)
    local key=guildKey(region,name,guid)
    if not key then return end
    local id=db.guildIds[key]
    if id then return id end
    id=db.nextGuildId
    if id+1<=id then return end
    db.guildIds[key],db.nextGuildId=id,id+1
    return id
end

local function classKey(region,name)
    if not stamp(region) or not P.CharacterName.IsComplete(name) then return end
    local folded=P.GuildBlacklistName.Key(name)
    if folded then return ("%.0f:%s"):format(region,folded) end
end

-- Whether the cache entry's GUID is another player's than the one the name stands for (see nameGuid); set below.
-- guildRowClass ignores such an entry, so a Who answer may replace it.
local cacheRuledOut
local function ruledOut(cachedGuid,guid) return guid~=nil and cachedGuid~=nil and guid~=cachedGuid end

-- Load only: a name with no cache entry takes the class of its newest saved guild-range row (a GUID-proven read, as the
-- live writer caches only guild-range rows; v1.1.0 saves have them and no cache). Never overwrites, never a Who entry;
-- stops at the cap so older entries stay. No signal, no per-refresh work.
seedClasses=function(map,regions)
    local newest={}
    for _,rows in pairs(regions) do
        for _,row in ipairs(rows) do
            local key=row.playerId>=guildBase and validClass(row.class) and classKey(row.region,row.name)
            local old=key and map[key]==nil and newest[key]
            if key and map[key]==nil and (not old or row.lastObservedAt>old.lastObservedAt) then newest[key]=row end
        end
    end
    local list={}
    for key,row in pairs(newest) do list[#list+1]={key=key,row=row} end
    table.sort(list,function(a,b)
        if a.row.lastObservedAt~=b.row.lastObservedAt then return a.row.lastObservedAt>b.row.lastObservedAt end
        return a.key<b.key
    end)
    for _,item in ipairs(list) do
        if classCount>=classCap then break end
        map[item.key]={class=item.row.class,guid=item.row.guid,at=item.row.lastObservedAt}
        classCount=classCount+1
    end
end

-- Writes one entry; true when what the Guild page shows may change: a class, or the GUID that picks the saved record.
-- guid nil is a Who row (name only, who=true): it never replaces an entry a unit read proved (unless foreign: the resolver
-- rules that entry out), and any unit read replaces it. A replace by a Who row is lossy: the old GUID's class is gone
-- (the name-only class stands in for it) until a unit read of that GUID caches it again.
local function putClass(map,key,class,guid,at,foreign)
    local entry=map[key]
    if entry then
        if not guid and entry.guid and not foreign then return false end
        -- A Who entry has no GUID, so a unit read over it differs here too; a stray who mark on a GUID entry is healed.
        local who=guid==nil and true or nil
        local changed=entry.class~=class or entry.guid~=guid or entry.who~=who
        if changed then entry.class,entry.guid,entry.who=class,guid,who end
        local later=at>entry.at
        if later then entry.at=at end
        if changed or later then classEdits=classEdits+1 end
        return changed
    end
    map[key]={class=class,guid=guid,who=guid==nil and true or nil,at=at}
    classCount=classCount+1
    classEdits=classEdits+1
    if classCount>classCap then evictOldest(map,key) end
    return true
end

-- The class a live read gave a guild-range row; true when what the Guild page shows changed.
-- The newest GUID-checked read wins: another GUID under the same name replaces the entry.
-- at is the encounter's start: it orders eviction and needs no clock read per observe.
local function cacheClass(row,class)
    local map=db.guildClasses
    if not validClass(class) or type(map)~="table" then return end
    local key=classKeys[row]
    if not key then
        key=classKey(row.region,row.name)
        if not key then return end
        classKeys[row]=key
    end
    return putClass(map,key,class,row.guid,row.startedAt)
end

-- A class read by the Guild page's Check class: a unit read (guid), or a Who row (no guid) that replaces only an entry
-- the resolver rules out (cacheRuledOut); otherwise the rules of a sighting.
function E.cacheGuildClass(region,name,class,guid,at)
    local map=db and db.guildClasses
    local key=validClass(class) and type(map)=="table" and stamp(at)
        and (guid==nil or type(guid)=="string" and guid~="") and classKey(region,name)
    if key then
        local entry=map[key]
        return putClass(map,key,class,guid,at,guid==nil and entry~=nil and cacheRuledOut(key,entry.guid))
    end
end

function E.classRevision() return classRevision end


-- Cached class, the GUID that proved it (nil for a Who row), whether it came from Who and when it was read, for a two-part name.
local function classByKey(key)
    local entry=key and db and type(db.guildClasses)=="table" and db.guildClasses[key]
    if entry and validClass(entry.class) then return entry.class,entry.guid,entry.who==true,entry.at end
end
function E.guildClass(region,name)
    return classByKey(classKey(region,name))
end

-- GUID seen last under each folded name, from stored and active rows, by last sighting (a merged row keeps its old start; endedAt can run past it, and stop is not a scan).
-- Rebuilt only after the ledger or the class cache changed, so a Guild page paint scans the rows once, not once per row.
local holders
local holderChanges=0
-- The GUID a name stands for when none is given: the newer (by last sighting) of the cache's and the newest encounter's.
local function nameGuid(key,seen)
    local _,cachedGuid,_,cachedAt=classByKey(key)
    if seen and (not cachedGuid or seen.at>cachedAt) then return seen.guid end
    return cachedGuid
end
local function holderIndex()
    if holders and holders.db==db and holders.revision==revision and holders.edits==classEdits then return holders.map end
    local map={}
    local function note(row)
        local key=classKeys[row]
        if key==nil then
            key=classKey(row.region,row.name) or false
            classKeys[row]=key
        end
        local old=key and map[key]
        local at=row.lastObservedAt
        if key and (not old or at>old.at) then map[key]={guid=row.guid,at=at,region=row.region,name=row.name} end
    end
    for _,rows in pairs(db.regions) do
        for _,row in ipairs(rows) do note(row) end
    end
    for _,row in pairs(active) do note(row) end
    -- The GUIDs the names stand for: a count that moves only when one changes lets a scan tick skip the Guild repaint.
    local derived,before,changed={},holders and holders.db==db and holders.derived,false
    for key,seen in pairs(map) do
        derived[key]=nameGuid(key,seen)
        if not before or before[key]~=derived[key] then changed=true end
    end
    if before then for key in pairs(before) do if not map[key] then changed=true end end end
    if changed or not before then holderChanges=holderChanges+1 end
    holders={db=db,revision=revision,edits=classEdits,map=map,derived=derived}
    return map
end
cacheRuledOut=function(key,cachedGuid)
    return ruledOut(cachedGuid,nameGuid(key,db and holderIndex()[key]))
end
function E.holderChanges()
    if db then holderIndex() end
    return holderChanges
end

-- One class for a guild player: the personal entry's lastKnown, else the class a unit read cached, else the one the
-- guild shared (shared), else a Who class (the cache's, then the personal note); shared and Who are name-only and
-- stay whatever the GUID. The personal entry is the saved player found by GUID first (a renamed Friend or Blacklist
-- entry counts), else by name; a cache entry, or a personal entry under that name, of another GUID is another player.
-- guid is the one read now (banner) or saved (Personal, Encounters). Without one the name's best known GUID stands in:
-- the newer (by last sighting) of the cache's and the newest encounter's, so a Guild row decides as the banner would
-- for that player. Encounters older than 30 days are pruned and then stop counting; with no GUID known, by name.
-- Last of all, a Personal Blacklist entry's importedClass (a class an imported text named): shown, never saved or shared.
-- own: a Personal entry's own live record (read only); a record found under another id is another player's and is ignored.
-- ownWho: given by a Personal Blacklist row (a class string, or "" for none): the player's own Who answers (this one, the
-- Who cache, the saved note) then rank above the guild's shared class. Guild rows leave it nil: shared above Who.
function E.guildRowClass(region,name,shared,guid,own,ownWho)
    shared=validClass(shared) and shared or nil
    local key=classKey(region,name)
    if not key then return shared end
    local cached,cachedGuid,viaWho=classByKey(key)
    guid=guid or nameGuid(key,db and holderIndex()[key])
    if ruledOut(cachedGuid,guid) then cached=nil end
    local whoCached
    if viaWho then cached,whoCached=nil,cached end
    local store=A.store
    local found
    if own then found=store and store.holderId(region,name,guid)==own.id and own or nil
    else found=P.SavedStanding.of(store,region,name,guid).record end
    local known=found and found.lastKnown and found.lastKnown.class
    local who=found and found.whoSeen
    local savedWho=who and validClass(who.class) and who.class or nil
    local first=known and validClass(known.value) and known.value or cached
    -- A class an imported Blacklist text named: last, shown only, never saved or shared.
    local imported=found and found.membership=="blacklist" and validClass(found.importedClass) and found.importedClass or nil
    if ownWho~=nil then return first or validClass(ownWho) and ownWho or whoCached or savedWho or shared or imported end
    return first or shared or whoCached or savedWho or imported
end

function E.start(sighting,region,now)
    if not db or region~=A.region or not stamp(now) then return end
    local id=db.nextId
    if id+1<=id or not stamp(id+1) then return end
    local playerId=sighting.id
    if sighting.guild then
        playerId=guildPlayerId(region,sighting.name,sighting.guid)
        if not playerId then return end
    end
    db.nextId=id+1
    local row={id=id,playerId=playerId,region=region,name=sighting.name,guid=sighting.guid,
        startedAt=now,lastObservedAt=now}
    active[id]=row
    local latest
    for _,saved in ipairs(db.regions[region] or {}) do
        if samePlayer(row,saved) and (not latest or saved.startedAt>latest.startedAt
            or (saved.startedAt==latest.startedAt and saved.id>latest.id)) then latest=saved end
    end
    -- An open encounter of the same player is the same meeting, however long it has run.
    for otherId,other in pairs(active) do
        if otherId~=id and other.region==region and samePlayer(row,other) then meetings[id]=meetings[otherId]; break end
    end
    meetings[id]=meetings[id] or {counted=latest and now-latest.startedAt<countInterval and latest or nil}
    if latest then remember(row,latest.class,latest.faction) end
    fill(row)
    revision=revision+1
    return id
end

function E.observe(id,target,mouseover,elapsed,zone,group,nameplate,roster,class,faction)
    local row=active[id]
    if not row then return end
    remember(row,class,faction)
    if row.playerId>=guildBase and cacheClass(row,class) then classRevision=classRevision+1 end
    local at=row.startedAt+math.max(0,math.floor(elapsed))
    if at<row.lastObservedAt then return end
    if at~=row.lastObservedAt or (target and not row.target) or (mouseover and not row.mouseover)
        or (nameplate and not row.nameplate) or (roster and not row.roster)
        or zone~=row.zone or group~=row.groupContext then
        row.lastObservedAt=at
        row.target=row.target or target==true
        row.mouseover=row.mouseover or mouseover==true
        if nameplate then row.nameplate=true end
        if roster then row.roster=true end
        row.zone,row.groupContext=zone,group
        revision=revision+1
    end
    return episodeKey(row)
end

-- Achievement fact of a stored row; prevEnd is the end of the same player's previous stored row.
-- again is an end-to-start gap of at least againGap; the merge window (countInterval) runs start to start.
local function factOf(row,prevEnd)
    return {kind="encounter",region=row.region,zone=row.zone,
        near=(row.target or row.mouseover or row.nameplate)==true,
        guild=row.playerId>=guildBase,
        again=prevEnd~=nil and row.startedAt-prevEnd>=againGap}
end

-- End of the same player's previous stored row (rows are newest first), and whether row is still stored.
local function previousEnd(rows,row)
    local found
    for _,saved in ipairs(rows) do
        if found then
            if samePlayer(saved,row) and sameList(saved,row) then return saved.endedAt,true end
        elseif saved==row then found=true end
    end
    return nil,found
end

-- Reports to the engine when present; a failure is reported and never throws into the ledger.
local function report(fact)
    local engine=P.Achievements
    if engine then P.Signals.try(engine.report,fact) end
end

function E.stop(id,elapsed)
    local row=active[id]
    if not row then return end
    local meeting=meetings[id]
    local counted=meeting.counted
    active[id],meetings[id]=nil,nil
    revision=revision+1
    row.endedAt=math.max(row.lastObservedAt,row.startedAt+math.max(0,math.floor(elapsed)))
    local ok=valid(row,row.region)
    -- An overlapping encounter that began first moves the stored start back, even when it adds nothing else.
    if ok and counted then counted.startedAt=math.min(counted.startedAt,row.startedAt) end
    if not ok or (counted and not seenLater(row,counted)) then
        -- Its id keeps answering for the stored row while the place matches.
        if ok and counted then aliases[id%limit]={id=id,countedId=counted.id,key=episodeKey(row)} end
        return
    end
    fill(row)
    local rows=db.regions[row.region] or {}
    db.regions[row.region]=rows
    if counted then
        counted.lastObservedAt=row.lastObservedAt
        counted.zone,counted.groupContext=row.zone,row.groupContext
        -- The entry shows the name seen last (a rename, whichever list recorded the row).
        counted.name=row.name
        counted.playerId=row.playerId
        classKeys[counted]=nil
        counted.endedAt=math.max(counted.endedAt,row.endedAt)
        counted.target=counted.target or row.target
        counted.mouseover=counted.mouseover or row.mouseover
        if row.nameplate then counted.nameplate=true end
        if row.roster then counted.roster=true end
        remember(counted,row.class,row.faction)
        aliases[id%limit]={id=id,countedId=counted.id,key=episodeKey(row)}
        local retained=false
        for _,saved in ipairs(rows) do
            if saved==counted then retained=true; break end
        end
        if not retained then rows[#rows+1]=counted end
    else
        rows[#rows+1]=row
    end
    table.sort(rows,newer)
    trim(rows,row.endedAt)
    -- Trim can drop the row just stored; only a kept row is credited.
    local kept=counted or row
    local prev,found=previousEnd(rows,kept)
    meeting.counted=found and kept or nil
    if found then report(factOf(kept,not counted and prev or nil)) end
end

-- Calls fn with the achievement fact of each stored row, oldest first. Read-only.
function E.eachStored(region,fn)
    local rows=db and db.regions[region]
    if not rows then return end
    local ends={}
    for i=#rows,1,-1 do
        local row=rows[i]
        local key=groupKey(row)..(row.playerId>=guildBase and "G" or "P")
        fn(factOf(row,ends[key]))
        ends[key]=row.endedAt
    end
end

function E.snapshot(region,now)
    local buckets={Now={},Recent={},Earlier={},Ended={}}
    local nextBoundary
    local function add(row,section,boundary)
        local bucket=buckets[section]
        bucket[#bucket+1]=row
        if boundary and (not nextBoundary or boundary<nextBoundary) then nextBoundary=boundary end
    end
    local rows=db and db.regions[region]
    if rows then
        trim(rows,now)
        for _,row in ipairs(rows) do
            if not now then
                add(row,"Ended")
            elseif now-row.endedAt<hour then
                add(row,"Now",row.endedAt+hour)
            elseif now-row.endedAt<day then
                add(row,"Recent",row.endedAt+day)
            else
                add(row,"Earlier",row.endedAt+30*day)
            end
        end
    end
    for _,row in pairs(active) do
        if row.region==region then add(row,"Now") end
    end
    table.sort(buckets.Now,function(a,b)
        if (a.endedAt==nil)~=(b.endedAt==nil) then return a.endedAt==nil end
        return newer(a,b)
    end)
    return buckets,nextBoundary
end

-- One display row per verified character. An active repeat replaces
-- its counted row in the projection, while the physical episode keeps its ID.
function E.groups(region,now)
    local buckets,boundary=E.snapshot(region,now)
    local replacements, entries, groups, byId={},{},{},{}
    -- One row per meeting: its latest seen open encounter stands for every open one and the stored row.
    local lead,members,byCounted={},{},{}
    for id,row in pairs(active) do
        local meeting=meetings[id]
        if row.region==region then
            members[meeting]=members[meeting] or {}
            table.insert(members[meeting],id)
            if meeting.counted then byCounted[meeting.counted]=meeting end
            if hasObservation(row) and (not meeting.counted or seenLater(row,meeting.counted))
                and (not lead[meeting] or seenLater(row,lead[meeting])) then lead[meeting]=row end
        end
    end
    for meeting,row in pairs(lead) do
        if meeting.counted then replacements[meeting.counted.id]=row end
    end
    for _,section in ipairs({"Now","Recent","Earlier","Ended"}) do
        for _,row in ipairs(buckets[section]) do
            local open=meetings[row.id]
            local meeting=open or byCounted[row]
            local duplicate=(open and lead[open]~=row) or replacements[row.id]
            if not duplicate and hasObservation(row) then
                local key=groupKey(row)
                local group=groups[key]
                if not group then
                    group={key=key,row=row,section=section,count=0,recent={},episodeKeys={},names={}}
                    groups[key]=group
                    entries[#entries+1]=group
                elseif seenLater(row,group.row) then
                    group.row,group.section=row,section
                end
                for i=1,3 do
                    if not group.recent[i] or seenLater(row,group.recent[i]) then
                        table.insert(group.recent,i,row)
                        group.recent[4]=nil
                        break
                    end
                end
                group.count=group.count+1
                group.names[row.name]=true
                byId[row.id]=group
                group.episodeKeys[row.id]=episodeKey(row)
                if meeting then
                    -- Behind the stored row, an open member is reachable only from its own place.
                    for _,id in ipairs(members[meeting]) do
                        if open or episodeKey(active[id])==episodeKey(row) then
                            byId[id]=group
                            group.episodeKeys[id]=episodeKey(active[id])
                        end
                    end
                    local counted=meeting.counted
                    if open and counted then
                        byId[counted.id]=group
                        group.episodeKeys[counted.id]=group.episodeKeys[row.id]
                    end
                end
            end
        end
    end
    for _,alias in pairs(aliases) do
        local group=byId[alias.countedId]
        if group and group.episodeKeys[alias.countedId]==alias.key then
            byId[alias.id]=group
            group.episodeKeys[alias.id]=alias.key
        end
    end
    -- Ongoing rows first by start, so Last seen updates never reorder them; ended rows by last seen.
    table.sort(entries,function(a,b)
        local x,y=a.row,b.row
        if (x.endedAt==nil)~=(y.endedAt==nil) then return x.endedAt==nil end
        if x.endedAt==nil then return x.startedAt>y.startedAt or (x.startedAt==y.startedAt and x.id>y.id) end
        return seenLater(x,y)
    end)
    return entries,boundary,byId,groups
end

-- Name lookup for identity checks of writes (a GUID match under another name is never this record's name).
local function resolvedSaved(store,region,name,guid)
    local saved=store.find(region,name,guid)
    if saved and saved.membership=="blacklist" and saved.identityState=="resolved" then return saved end
end

-- A row of this saved player: its id with the same name, or a Personal row of the saved GUID (a renamed or older-id row).
local function observedPlayer(row,record)
    return row.region==record.region and hasObservation(row)
        and (row.playerId==record.id and A.sameName(row.name,record.fullName)
            or savedGuid(record)==row.guid)
end

local function observedGuid(rows,record,guid,now)
    if rows then
        for _,row in pairs(rows) do
            if observedPlayer(row,record) and retained(row,now) then
                if guid and guid~=row.guid then return nil,true end
                guid=row.guid
            end
        end
    end
    return guid
end

local function observedBlacklistGuid(record,now)
    local guid,conflict=observedGuid(active,record)
    if conflict then return nil,true end
    return observedGuid(db and db.regions[record.region],record,guid,now)
end

function E.matchesBlacklistGuid(record,guid,now)
    local known=savedGuid(record)
    if known then return known==guid end
    local observed,conflict=observedBlacklistGuid(record,now)
    return not conflict and (not observed or observed==guid)
end

local function observedOtherPlayer(rows,store,record,guid,now)
    for _,row in pairs(rows or {}) do
        if row.region==record.region and row.guid==guid and row.playerId~=record.id and retained(row,now) then
            local owner=resolvedSaved(store,record.region,row.name,guid)
            if owner and observedPlayer(row,owner) then return true end
        end
    end
    return false
end

function E.matchesChatGuid(store,record,guid,now)
    if not E.matchesBlacklistGuid(record,guid,now) then return false end
    -- The store has already checked exclusive ownership when a saved GUID exists.
    if savedGuid(record) then return true end
    return not observedOtherPlayer(active,store,record,guid,now)
        and not observedOtherPlayer(db and db.regions[record.region],store,record,guid,now)
end

-- The saved player by SavedStanding: the GUID's record under any saved name, else the name's; a Blacklist entry (a Friend too
-- with anyList) whose GUID fits this player. Second result: the standing, with the guild answer when a lookup is given.
function E.findBlacklist(store,region,name,guid,anyList,guildLookup)
    local standing=P.SavedStanding.of(store,region,name,guid,guildLookup)
    local saved=standing.record
    if not saved or not (anyList or saved.membership=="blacklist") then return nil,standing end
    local rows=db and db.regions[region]
    local now=not savedGuid(saved) and rows and #rows>0 and E.now() or nil
    if E.matchesBlacklistGuid(saved,guid,now) then return saved,standing end
    return nil,standing
end

function E.latestBlacklistObservation(record)
    local store,region=A.store,A.region
    if not db or not store or not record or record.region~=region
        or record.membership~="blacklist" or record.identityState~="resolved" then return end
    local now=E.now()
    if read(GetCurrentRegion)~=region or A.store~=store or A.region~=region then return end
    local saved=resolvedSaved(store,region,record.fullName,record.guid)
    if not saved or saved.id~=record.id or saved.guid~=record.guid then return end
    local guid=savedGuid(saved) or observedBlacklistGuid(saved,now)
    if not guid then return end
    if guid~=saved.guid then
        local matched=resolvedSaved(store,region,saved.fullName,guid)
        if not matched or matched.id~=saved.id then return end
    end
    local latest
    local function consider(row)
        if row.guid==guid and observedPlayer(row,saved) and retained(row,now)
            and (not latest or seenLater(row,latest)) then latest=row end
    end
    for _,row in pairs(active) do consider(row) end
    for _,row in ipairs(db.regions[region] or {}) do consider(row) end
    if latest then return latest.lastObservedAt,latest.zone end
end

function E.blacklistRecord(row)
    local saved=savedForRow(row)
    if not saved then return end
    local region=A.region
    for _,record in ipairs(A.records) do
        if record.id==saved.id and record.region==region and record.fullName==saved.fullName
            and record.guid==saved.guid and record.membership=="blacklist" then return record end
    end
end

-- Reason ids of the live Guild Blacklist row behind an encounter, else nil. A Guild-range row must carry the id minted for
-- this region, folded name and GUID (the store has no GUID of its own); a Personal-range one uses the entry of its name.
function E.guildReasonIds(row)
    local G=P.GuildBlacklist
    if not db or not row or type(row.playerId)~="number" or row.region~=A.region
        or type(G)~="table" or type(G.bannerLookup)~="function" or type(row.name)~="string"
        or type(row.guid)~="string" or not P.CharacterName.IsComplete(row.name) then return end
    local key=guildKey(row.region,row.name,row.guid)
    if not key or row.playerId>=guildBase and db.guildIds[key]~=row.playerId then return end
    local lookup=G.bannerLookup(row.region)
    if not lookup or read(GetCurrentRegion)~=row.region then return end
    local id,_,ids=lookup(row.name)
    if id then return ids or {} end
end

-- name -> the class the guild shared for that player, nil when none or the Guild list is not readable. Build it once per
-- pass: each call reads the guild state.
function E.sharedClassFinder(region)
    local G=P.GuildBlacklist
    local lookup=region and type(G)=="table" and type(G.bannerLookup)=="function" and G.bannerLookup(region)
    return function(name)
        if lookup and type(name)=="string" and P.CharacterName.IsComplete(name) then return (select(4,lookup(name,true))) end
    end
end

-- Class and faction of a row: the saved player's lastKnown first, else the row's own copy. A saved-linked or guild-range row
-- with neither takes guildRowClass's order (cache of its GUID, shared class, Who; a saved Personal Blacklist player's own
-- Who answers above the shared class, as on the Personal page); a class the row read itself is never replaced by a name-only one. shared: a finder from
-- sharedClassFinder, built here when omitted.
function E.knownFor(row,shared)
    local saved,ok=savedForRow(row,true)
    if not ok then return end
    local known=saved and saved.lastKnown
    -- Read time only: the name-only Who class is never copied into a persisted row (see fill).
    local who=saved and saved.whoSeen and saved.whoSeen.class
    local class=known and known.class or classOf(row) and {value=row.class} or who and {value=who}
    local linked=saved or type(row.playerId)=="number" and row.playerId>=guildBase
    if linked and not (known and known.class) and not classOf(row) then
        -- A saved player's row asks by the saved name: the name it was seen under may be held by someone else now.
        local name=saved and saved.fullName or row.name
        local found=E.guildRowClass(row.region,name,(shared or E.sharedClassFinder(row.region))(name),row.guid,nil,
            saved and saved.membership=="blacklist" and "" or nil)
        if found then class={value=found} end
    end
    local faction=known and known.faction or factionOf(row) and {value=row.faction}
    if class or faction then return {class=class,faction=faction} end
end
