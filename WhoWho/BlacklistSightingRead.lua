-- Sighting reads: live identity, saved and guild matches, instance gate.
local P=WhowhoPreview
local A=P.manual
local G=P.GuildBlacklist
local ledger=A.encounterLedger
local S=P.SavedStanding
local read, readable=A.nativeRead.read, A.nativeRead.readable

local function allowsLiveBanner()
    if type(IsInInstance)~="function" then return false end
    local ok, inside, kind=pcall(IsInInstance)
    if not ok or not readable(inside) then return false end
    if inside==false then return true end
    return inside==true and readable(kind) and type(kind)=="string" and kind~=""
        and kind~="party" and kind~="raid"
end

-- The banner shows this many reasons, then "+N"; the full text stays in `reasons` for change checks.
local shownReasons=2

local function hasFraud(ids)
    for _,id in ipairs(ids or {}) do
        if id=="fraud" then return true end
    end
end

local function guildAnswer(standing)
    if S.alert(standing)=="guild" then
        local guild=standing.guild
        return guild.id,guild.reasons,guild.ids,guild.class
    end
end

local function guildMatch(store,region,name,guid,lookup)
    if not lookup then return end
    return guildAnswer(S.of(store,region,name,guid,lookup))
end

-- A saved Blacklist entry alerts as itself (a GUID match under another name too: sighting.renamed, which owns no
-- store write); one that does not fit this GUID still owns its name, so no Guild row. Else a Guild row alerts, a Friend's included.
-- byName: a sighting with no GUID at all (a trade request) matches the entry saved under that name.
local function savedSighting(store,region,name,guid,guildLookup,byName)
    local record,standing=ledger.findBlacklist(store,region,name,guid,nil,guildLookup)
    if byName and not record and standing.kind=="blacklist" then record=standing.record end
    if record then
        local reasons=A.reasonText(record.reasonIds," · ")
        local seen=type(record.lastKnown)=="table" and type(record.lastKnown.class)=="table" and record.lastKnown.class.value
        local class,hint=seen,nil
        -- A stored class (cache, shared, Who; roster item blacklistWhoClass) is only a hint, shown after the live read, which is newer.
        if not class then
            for _,item in ipairs(A.records) do
                if item.id==record.id then class,hint=item.blacklistSavedClass,item.blacklistWhoClass break end
            end
        end
        return {id=record.id,name=name,guid=guid,reasons=reasons,shown=A.reasonText(record.reasonIds," · ",shownReasons),
            renamed=not A.sameName(record.fullName,name) or nil,fraud=hasFraud(record.reasonIds) or standing.guild and hasFraud(standing.guild.ids),class=type(class)=="string" and class or nil,
            hint=type(hint)=="string" and hint or nil},record.lastKnown
    end
    local id,reasons,ids,class=guildAnswer(standing)
    if not id then return false end
    local source,shown=P.L("Guild Blacklist"),P.L("Guild Blacklist")
    if reasons~="" then
        source=source.." · "..reasons
        local capped=A.reasonText(ids," · ",shownReasons)
        shown=capped~="" and shown.." · "..capped or source
    end
    return {id=id,name=name,guid=guid,reasons=source,shown=shown,guild=true,fraud=hasFraud(ids),class=ledger.guildRowClass(region,name,class,guid)}
end

local function same(a,b)
    return a and b and a.id==b.id and a.name==b.name and a.guid==b.guid
end

local function readSighting(token, source, store, region, sampled, metadata, owns, plate)
    local retry=metadata.retried=="incomplete" and sampled and sampled.retry
    if retry then sampled.retry=nil end
    local name,guid,state=A.playerAddIdentity(token,store,region,owns)
    -- A counted group slot that is not yet a player shows nobody now, but is read again.
    if (source=="Party" or source=="Raid") and (state=="absent" or state=="non-player") then
        return false,nil,false,false,true
    end
    if state=="absent" or state=="non-player" or state=="self" then return false,nil,false end
    if not name then return nil end
    if plate and (plate.name~=name or plate.guid~=guid) then return false,nil,false,true end
    local sighting,known=savedSighting(store,region,name,guid,metadata.guildLookup)
    if not sighting then
        local prior=metadata.previous[token]
        if metadata.guildUnavailable and prior and prior.guild and prior.name==name and prior.guid==guid then return end
        return false,nil,false
    end
    local repeated=same(sighting,sampled)
    if repeated and (not sampled.incomplete or not (retry or metadata.requested[token])) then return sighting end
    -- A GUID match under another name is settled as read: the store refuses writes for it, so nothing is captured or retried.
    if sighting.renamed then return sighting,nil,sighting end
    local ownedFields=repeated and known and known.guid==guid and known or nil
    if ownedFields and ownedFields.class and ownedFields.faction then return sighting,nil,sighting end
    local evidence,changed,waitingForClock=A.captureBlacklistMetadata(token,store,region,name,guid,source,owns,ownedFields)
    if not changed then
        -- A guild match has no saved entry to settle it: it is complete once both fields are read.
        -- The live read only fills an empty class. A Guild row starts on the row order (shared class) until the scan caches
        -- a GUID-proven read; a Personal entry has no class here, so the live read comes before its hint.
        if not sighting.class and evidence and evidence.class then sighting.class=evidence.class end
        sighting.incomplete=not (sighting.guild and evidence and evidence.class and evidence.faction) or nil
        sighting.retry=sighting.incomplete and not repeated and metadata.retried~="cancelled" and (evidence~=nil or waitingForClock)
        return sighting,evidence,sighting
    end
end

local function settleSample(store,sighting)
    if sighting and sighting.incomplete then
        local record=store.get(sighting.id)
        local known=record and record.lastKnown
        if known and known.guid==sighting.guid and known.class and known.faction then
            sighting.incomplete,sighting.retry=nil,nil
        end
    end
    return sighting
end

local function readGroupContext(token)
    local raidIndex=read(UnitInRaid,token)
    if type(raidIndex)=="number" and raidIndex>=1 and raidIndex<math.huge and raidIndex%1==0 then
        return "Raid"
    elseif read(UnitInParty,token)==true then
        return "Group"
    end
end

local function hasBlacklist()
    if A.counts then return A.counts.blacklist>0 end
    for _,record in ipairs(A.records) do
        if record.membership=="blacklist" then return true end
    end
    return false
end

-- Unsettled guild membership keeps plates: it can neither alert nor disprove them.
local function platesWanted(region)
    local lookup,_,unavailable=G.bannerLookup(region)
    return hasBlacklist() or lookup~=nil or unavailable==true,lookup
end

P.BlacklistSightingRead={allowsLiveBanner=allowsLiveBanner,guildMatch=guildMatch,savedSighting=savedSighting,same=same,readSighting=readSighting,settleSample=settleSample,readGroupContext=readGroupContext,hasBlacklist=hasBlacklist,platesWanted=platesWanted}
