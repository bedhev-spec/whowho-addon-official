local P=WhowhoPreview
local A=P.manual
local B=P.BlacklistBanner
local G=P.GuildBlacklist
local ledger=A.encounterLedger
local read=A.nativeRead.read
local reader=A.unitReader
local bannerCooldown=30
local newEntryCooldown=90
local rosterSettleTime=1
-- One table: installSightings functions are close to the Lua 5.1 limit of 60 upvalues.
local limits={absenceGrace=5,pollInterval=.25,pendingLifetime=12,pendingLimit=8,blockedLimit=48,failWaitMax=30}

local R=P.BlacklistSightingRead
local allowsLiveBanner,savedSighting,same,readSighting,settleSample,readGroupContext,hasBlacklist,platesWanted=R.allowsLiveBanner,R.savedSighting,R.same,R.readSighting,R.settleSample,R.readGroupContext,R.hasBlacklist,R.platesWanted

function B.installSightings()
    if not A.store then return end
    local observer=CreateFrame("Frame",nil,UIParent)
    local function register(event)
        return read(observer.RegisterEvent,observer,event)==true
    end
    if not register("PLAYER_LEAVING_WORLD") or not register("PLAYER_ENTERING_WORLD") then return end
    register("ZONE_CHANGED_NEW_AREA")
    register("PLAYER_LOGOUT")
    local target=register("PLAYER_TARGET_CHANGED")
    local mouseover=register("UPDATE_MOUSEOVER_UNIT")
    local roster=register("GROUP_ROSTER_UPDATE")
    local episodes, previous={},{}
    local plates={}
    local sampled,requested,metadataRetry={},{},false
    -- Unreadable players are polled; no event is assumed to announce them. One table limits upvalues.
    local retry={plates={},skipped={},units={},pass=0,watching=false,at=nil}
    -- Memoized sightings compare book identity without retaining an obsolete snapshot.
    local sampledOwner=setmetatable({}, {__mode="v"})
    local queue, cooldowns={},{}
    local visible, shownAt
    local clock, nextPoll, failedUntil, failures=0,0,0,0
    local origin
    local function advance(elapsed)
        local now=read(GetTime)
        if type(now)=="number" and now==now and math.abs(now)<math.huge then
            origin=origin or now-clock
            if now<origin then origin=now-clock end
            clock=math.max(clock,now-origin)
            return true
        elseif elapsed then
            clock=clock+elapsed
        end
    end
    local world, scanning, pending, updating, revision=true,false,false,false,0
    local guildDirty=false
    local resumeTest, suspended=false,false
    local suspendedSightings, rosterRetryUntil, resumeUntil
    local party=P.BlacklistParty.new(limits)
    local carriedRegion
    local inUpdate, clockAvailable=false,false
    local update
    -- An early hide (given the support test) frees each counted player still in view for their own banner.
    -- Each release needs a fresh join, so a player is named at most once per count.
    -- retry.painted is the owner token of this module's own banner: another owner's banner is never hidden here.
    local function hide(stillIn)
        local display=visible
        visible=nil
        if retry.painted and retry.painted==B.liveOwner() then B.hideLive() end
        retry.painted=nil
        for id,join in pairs(display and stillIn and display.batched or {}) do
            local episode=episodes[id]
            if episode and episode.handled and stillIn(episode.sighting) then
                local names=cooldowns[display.region]
                -- Only the join's own deadline is undone; a longer one from another cause stays.
                local key=P.GuildBlacklistName.Key(join.name)
                if join.set and names and names[key]==join.set then names[key]=join.prev end
                episode.handled=false
            end
        end
    end
    local function refreshNavigation()
        local display=visible
        local encounter=display and display.encounter
        if not encounter or ledger.isActive(encounter.id) then return end
        local version=ledger.revision()
        if display.ledgerRevision==version then return end
        display.ledgerRevision=version
        if not ledger.matchesGroup(display.region,nil,encounter.id,encounter.key) and visible==display then
            display.encounter=nil
            -- Another owner (the guard) may hold the frame until the next update: its click binding is not ours to clear.
            if retry.painted==B.liveOwner() then B.clearLiveEncounter() end
        end
    end
    local function stopEncounter(episode,at)
        if episode.encounter then
            ledger.stop(episode.encounter.id,(episode.encounterAbsentSince or at)-episode.startedClock)
            episode.encounter,episode.encounterAbsentSince=nil,nil
        end
    end
    local function resetSightings()
        for _,episode in pairs(episodes) do stopEncounter(episode,clock) end
        episodes,previous,queue={},{},{}
        carriedRegion=nil
        sampled,metadataRetry={},false
        rosterRetryUntil=nil
        sampledOwner.store=nil
        resumeTest=false
        hide()
    end
    local function rememberSightings()
        suspendedSightings=suspendedSightings or {}
        for _,sighting in pairs(previous) do
            local episode=episodes[sighting.id]
            if episode and episode.handled and same(sighting,episode.sighting) then
                suspendedSightings[sighting.id]=sighting
            end
        end
    end
    local function carryHandledRoster()
        local seen, handled={},{}
        for token,sighting in pairs(previous) do
            local episode=episodes[sighting.id]
            if episode and episode.handled and same(sighting,episode.sighting)
                and (token:match("^party%d+$") or token:match("^raid%d+$")) then
                seen[token]=sighting
                handled[sighting.id]={sighting=sighting,handled=true,region=episode.region,rearm=episode.rearm}
            end
        end
        return seen,handled
    end
    local function suspend()
        rosterRetryUntil=nil
        if suspended then return end
        suspended,resumeUntil=true,nil
        rememberSightings()
        resetSightings()
    end
    local function pruneCooldowns(armDeferred)
        for scope, names in pairs(cooldowns) do
            for name, deadline in pairs(names) do
                if deadline==true then
                    if armDeferred then names[name]=clock+newEntryCooldown end
                elseif clock>=deadline then
                    names[name]=nil
                end
            end
            if not next(names) then cooldowns[scope]=nil end
        end
    end
    -- New-entry deadlines are also kept in scope "n"..region, so an episode can tell them from banner ones.
    local function onCooldown(region, name, guild, entryOnly)
        local names=cooldowns[entryOnly and "n"..region or region]
        if not names then return false end
        local function cooling(deadline) return deadline==true or (deadline~=nil and clock<deadline) end
        -- Keys are folded: the saved and the world spelling of a name share one cooldown.
        -- A Guild add's key has a "|" prefix (never in a name), so only Guild sightings read it.
        local key=P.GuildBlacklistName.Key(name)
        return cooling(names[key]) or guild==true and cooling(names["|"..key])
    end
    local function startCooldown(region,name,seconds,entry,guild)
        local before,after
        name=(guild and "|" or "")..P.GuildBlacklistName.Key(name)
        for _,scope in ipairs({region,entry and "n"..region or nil}) do
            local names=cooldowns[scope]
            if not names then names={}; cooldowns[scope]=names end
            local previous=names[name]
            names[name]=seconds and math.max(type(previous)=="number" and previous or 0,clock+seconds) or true
            if scope==region then before,after=previous,names[name] end
        end
        return before,after
    end
    function B.deferNewBlacklist(record,store,beforeCommit,keepJoins)
        local stamped=advance()
        -- Whoever is already grouped when listed has not joined, even if no scan has seen them yet.
        if world and roster then party.track(clock,function() return world end) end
        local region=read(GetCurrentRegion)
        if A.store~=store or A.region~=record.region or region~=record.region then return false end
        if beforeCommit and not beforeCommit() then return false end
        if stamped then pruneCooldowns(false) end
        -- A missing timestamp must not let an idle clock jump expire this entry.
        -- A Guild add is the only caller without a saved record's membership.
        startCooldown(record.region,record.fullName,stamped and newEntryCooldown,true,record.membership==nil)
        if record.guid then party.joins[record.guid]=nil elseif not keepJoins then party.forget(record.fullName) end
        return true
    end
    local function trackingPlate()
        for token in pairs(plates) do
            if previous[token] then return true end
        end
    end
    local function refreshUpdates()
        local nextRetry
        if world then
            for token,unit in pairs(retry.units) do
                if unit.at and (not unit.plate or retry.watching and retry.plates[token])
                    and (not nextRetry or unit.at<nextRetry) then nextRetry=unit.at end
            end
        end
        retry.at=nextRetry
        local retrying=nextRetry~=nil
        local needed=not not (world and (pending or rosterRetryUntil or visible or previous.mouseover
            or #queue>0 or trackingPlate() or retrying))
        if world and not needed then
            for _,episode in pairs(episodes) do
                if episode.absentSince or episode.encounterAbsentSince or episode.rearm and not episode.rearmSampled then needed=true; break end
            end
        end
        if updating==needed then return end
        updating=needed
        observer:SetScript("OnUpdate",needed and update or nil)
    end
    -- An unlisted hover skips the costly full scan only while no listed player is observed and the book is as last scanned.
    function retry.idleHover()
        if next(previous) or pending or scanning or #queue>0 or suspended
            or sampledOwner.store~=A.store or not allowsLiveBanner() then return false end
        local name,guid,state=A.playerAddIdentity("mouseover",A.store,A.region)
        return state=="non-player" or state=="self"
            or name~=nil and not savedSighting(A.store,A.region,name,guid,G.bannerLookup(A.region))
    end
    local function expireEpisodes()
        for id,episode in pairs(episodes) do
            if episode.encounterAbsentSince and clock-episode.encounterAbsentSince>=limits.absenceGrace then
                stopEncounter(episode,clock)
            end
            if episode.absentSince and clock-episode.absentSince>=limits.absenceGrace then
                episodes[id]=nil
            end
        end
    end
    local function discard(index,handled)
        local entry=table.remove(queue,index)
        entry.episode.queued=nil
        if handled then entry.episode.handled,entry.episode.join,entry.episode.rearm=true,nil,nil end
        local episode=episodes[entry.sighting.id]
        if episode and same(episode.sighting,entry.sighting) then
            episode.queued=nil
            if handled then episode.handled,episode.join,episode.rearm=true,nil,nil end
        end
    end
    local function deferHidden()
        pending=true
    end
    local nameplates=P.BlacklistPlates.new({plates=plates,retry=retry,world=function() return world end,now=function() return clock end,advance=advance,refresh=refreshUpdates,
        forget=function(token) sampled[token],requested[token]=nil,nil end})
    local plateRecord,forgetPlate,clearPlates,rememberPlate,seedPlates,retryPlates,readSkippedPlates,ownsPlate=nameplates.record,nameplates.forget,nameplates.clear,nameplates.remember,nameplates.seed,nameplates.retryPlates,nameplates.readSkipped,nameplates.owns
    -- Reads target, mouseover, roster and plate tokens into this scan's units.
    local function collectUnits(run)
        local ownsScan,store,region,metadata,guildLookup=run.ownsScan,run.store,run.region,run.metadata,run.guildLookup
        -- Nil means an unavailable identity, and false means a confirmed
        -- non-match. A restriction must not rearm a continuous sighting.
        local units={}
        local currentSample=sampledOwner.store==store and sampled.region==region and sampled
        local function inspect(token, enabled, plate, rosterSource)
            if not ownsScan() then return end
            local sighting,evidence,memo,vacant=false,nil,false,nil
            local function ownsUnit()
                return ownsScan() and (not plate or plates[token]==plate)
            end
            if enabled==nil then
                sighting,memo=nil,nil
            elseif enabled then
                local available=not plate or ownsPlate(token,plate)
                if available and ownsUnit() then
                    local recycled
                    sighting,evidence,memo,recycled,vacant=readSighting(token,rosterSource or reader.worldSource(token),store,region,
                        currentSample and currentSample[token],metadata,ownsUnit,plate)
                    if recycled and ownsUnit() then forgetPlate(token) end
                elseif available==nil then
                    sighting,memo=nil,nil
                end
            end
            if enabled and (sighting==nil or vacant) then
                retry.mark(token,rosterSource and party.slots[token])
            end
            units[#units+1]={vacant=vacant,token=token,sighting=sighting,evidence=evidence,memo=memo,plate=plate,roster=rosterSource}
        end
        if target then inspect("target",true) end
        if mouseover then inspect("mouseover",true) end
        local prefix,count,rosterSource
        if roster then prefix,count,rosterSource=reader.groupRoster() end
        local rosterUnits={}
        for i=1,count or 0 do
            local token=prefix..i
            rosterUnits[token]=i
            inspect(token,true,nil,rosterSource)
        end
        local tokens={}
        for token,plate in pairs(plates) do
            if plate.record or previous[token] then tokens[#tokens+1]=token end
        end
        for token in pairs(previous) do
            if token~="target" and token~="mouseover" and not plates[token] and not rosterUnits[token] then
                tokens[#tokens+1]=token
            end
        end
        table.sort(tokens)
        for _,token in ipairs(tokens) do
            local plate=plates[token]
            if reader.nameplateToken(token) then
                local prior=previous[token]
                local enabled=plate and (plate.record or prior and prior.guild and (guildLookup or metadata.guildUnavailable))
                inspect(token,enabled or false,plate)
            elseif prefix then inspect(token,false,nil,rosterSource)
            else inspect(token,nil,nil,token:sub(1,4)=="raid" and "Raid" or "Party") end
        end
        return units,prefix,rosterUnits
    end
    -- Moves episodes, encounters and the queue to this scan's candidates.
    local function trackEpisodes(run)
        local resume,metadata,region,observedAt,zone,resumed=run.resume,run.metadata,run.region,run.observedAt,run.zone,run.resumed
        local units,present,uncertain,candidates,currentlySupported=run.units,run.present,run.uncertain,run.candidates,run.currentlySupported
        for i=#queue,1,-1 do
            local entry=queue[i]
            local sighting=entry.sighting
            if not currentlySupported(sighting)
                and (entry.needsCurrent or same(sighting,uncertain[sighting.id])) then discard(i) end
        end
        expireEpisodes()
        for _,episode in pairs(episodes) do
            local sighting=episode.sighting
            if episode.encounter then
                if currentlySupported(sighting) then episode.encounterAbsentSince=nil
                else episode.encounterAbsentSince=episode.encounterAbsentSince or clock end
            end
            if same(sighting,present[sighting.id]) then episode.absentSince=nil
            else episode.absentSince=episode.absentSince or clock end
        end
        for _,candidate in ipairs(candidates) do
            local sighting=candidate.sighting
            local episode=episodes[sighting.id]
            if not episode and (not resume or resumed) then
                -- A sighting carried out of an instance or begun during cooldown
                -- stays quiet until all of its sources clear.
                local carried=same(sighting,suspendedSightings and suspendedSightings[sighting.id])
                episode={sighting=sighting,region=region,handled=carried or onCooldown(region,sighting.name,sighting.guild)}
                -- A new-entry cooldown that ends while the player is still here lets one banner through.
                episode.rearm=not carried and episode.handled and onCooldown(region,sighting.name,sighting.guild,true) or nil
                episodes[sighting.id]=episode
            end
            if episode and episode.rearm and same(sighting,episode.sighting)
                and not onCooldown(region,sighting.name,sighting.guild) then
                episode.handled,episode.rearm=false,nil
            end
            if candidate.roster and episode and same(sighting,episode.sighting) then
                party.claim(episode,sighting.guid,clock,onCooldown(region,sighting.name,sighting.guild))
            end
            if episode and same(sighting,episode.sighting) then
                local needsCurrent=not (candidate.target or candidate.mouseover)
                if episode.queued and not needsCurrent then episode.queued.needsCurrent=false end
                if candidate.place then
                    if not episode.encounter then
                        local id=ledger.start(sighting,region,observedAt)
                        if id then episode.encounter={id=id} end
                        episode.startedClock=clock
                    end
                    local encounter=episode.encounter
                    if encounter then
                        encounter.key=ledger.observe(encounter.id,candidate.target,candidate.mouseover,
                            clock-episode.startedClock,zone,candidate.group,candidate.nameplate,candidate.roster,candidate.class or nil,
                            candidate.faction or nil) or encounter.key
                        -- Keep this physical episode's ID through grace expiry.
                        local entry=episode.queued
                        if entry and entry.episode==episode and not entry.encounter then entry.encounter=encounter end
                    end
                end
                if sighting.reasons~="" and not episode.handled and not episode.queued
                    and (episode.blocks or 0)<limits.blockedLimit then
                    local duplicate
                    for _,entry in ipairs(queue) do
                        if entry.sighting.id==sighting.id then duplicate=entry; break end
                    end
                    if not duplicate and #queue<limits.pendingLimit then
                        local entry={sighting=sighting,episode=episode,region=region,at=clock,
                            encounter=episode.encounter,needsCurrent=needsCurrent}
                        queue[#queue+1]=entry
                        episode.queued=entry
                    elseif duplicate then
                        episode.queued=duplicate
                    end
                end
            end
        end
        if not metadata.guildUnavailable then party.dismiss(units) end
    end
    -- Adds queued matches to the open banner's +N count; true ends the scan.
    local function joinOpenBanner(run)
        local ownsScan,store,region,metadata,guildLookup=run.ownsScan,run.store,run.region,run.metadata,run.guildLookup
        local groupToPaint,paintElapsed,supported,currentlySupported,ownsCurrentSighting=run.groupToPaint,run.paintElapsed,run.supported,run.currentlySupported,run.ownsCurrentSighting
        -- Any new match joins within the banner's first hold, even if the shown player is gone.
        local display=visible
        local staged=display and display.stagedGroup
        if display and #queue>0 and (staged and staged==groupToPaint or not staged and B.alphaAt(clock-display.openedAt)==1)
            and not (display.guild and metadata.guildUnavailable) then
            local count, batch=display.count or 0,{}
            local shownRow=supported[display.id]
            local needsPaintCheck=display.guild or shownRow and shownRow.roster
            local function ownsGroup()
                if B.testShown() or not ownsScan() or visible~=display then return false end
                for _,item in ipairs(batch) do
                    if queue[item.index]~=item.entry then return false end
                end
                return true
            end
            for index,entry in ipairs(queue) do
                if count+#batch>=limits.pendingLimit then break end
                local sighting=entry.sighting
                local age=clock-entry.at
                if (not staged or staged[entry]) and entry.region==region and age>=limits.pollInterval and age<=limits.pendingLifetime
                    and sighting.id~=display.id and not display.batched[sighting.id] and episodes[sighting.id]==entry.episode
                    and (entry.episode.join or not onCooldown(region,sighting.name,sighting.guild)) and currentlySupported(sighting) then
                    local saved=savedSighting(store,region,sighting.name,sighting.guid,guildLookup)
                    if same(saved,sighting) and saved.reasons==sighting.reasons and ownsCurrentSighting(saved) then
                        batch[#batch+1]={index=index,entry=entry}
                        needsPaintCheck=needsPaintCheck or sighting.guild or supported[sighting.id].roster
                    end
                    if not ownsScan() then return true end
                end
            end
            if #batch>0 and ownsGroup() then
                if not allowsLiveBanner() then clearPlates(); suspend(); return true end
                if needsPaintCheck and not staged and ownsGroup() then
                    -- Roster membership and guild access can change before the count is painted.
                    local group={}
                    for _,item in ipairs(batch) do group[item.entry]=true end
                    display.stagedGroup=group
                    return true
                end
                if read(GetCurrentRegion)==region and display.appearance() and ownsGroup()
                    and B.addLive(count+#batch,ownsGroup) then
                    if staged then
                        local function ownsPaint()
                            return display.appearance() and ownsGroup()
                        end
                        if not B.advanceLive(paintElapsed,false,ownsPaint) or not ownsPaint() then
                            if visible==display then
                                hide(currentlySupported)
                                if world and #queue>0 then pending=true end
                            end
                            return true
                        end
                    end
                    display.stagedGroup=nil
                    for i=#batch,1,-1 do
                        local item=batch[i]
                        -- A counted player who joins later gets a banner of their own.
                        local before,after=startCooldown(region,item.entry.sighting.name,bannerCooldown)
                        display.batched[item.entry.sighting.id]={name=item.entry.sighting.name,prev=before,
                            set=after~=before and after or nil}
                        local joined=supported[item.entry.sighting.id]
                        party.shown(item.entry.episode,clock,joined and joined.roster)
                        discard(item.index,true)
                    end
                    display.count,shownAt=count+#batch,clock
                    return true
                end
            end
            if not ownsScan() then return true end
        end
        if staged and staged==groupToPaint and visible==display then display.stagedGroup=nil end
    end
    -- Shows the next queued banner with its sound.
    local function showQueued(run)
        local owner,ownsScan,store,region,guildLookup=run.owner,run.ownsScan,run.store,run.region,run.guildLookup
        local supported,ownsCurrentSighting=run.supported,run.ownsCurrentSighting
        while #queue>0 and not visible and (clockAvailable or inUpdate) do
            local entry=queue[1]
            local expired=clock-entry.at>limits.pendingLifetime
            local saved=not expired and entry.region==region
                and savedSighting(store,region,entry.sighting.name,entry.sighting.guid,guildLookup)
            local stillObserved=not entry.needsCurrent or ownsCurrentSighting(entry.sighting,true)
            if not world or owner~=revision then return end
            if store~=A.store or region~=A.region then pending=true; return end
            if not stillObserved or not same(entry.sighting,saved) or entry.sighting.reasons~=saved.reasons then
                discard(1)
                if expired then pending=true end
            elseif not entry.episode.join and onCooldown(region,saved.name,saved.guild) then
                discard(1,true)
            elseif not allowsLiveBanner() then
                clearPlates()
                suspend()
                return
            elseif world and owner==revision and queue[1]==entry then
                if B.testShown() then break end
                local parentVisible=read(UIParent.IsVisible,UIParent)==true
                if not ownsScan() or queue[1]~=entry then
                    if world and queue[1]==entry then pending=true end
                    return
                end
                if not parentVisible then deferHidden(); return end
                local encounter=entry.encounter
                local ledgerRevision=ledger.revision()
                if encounter and not ledger.matchesGroup(region,nil,encounter.id,encounter.key) then encounter=nil end
                local ownsAppearance=B.showLive(saved.name,saved.shown,encounter,saved.class or entry.sighting.class or saved.hint)
                if not ownsAppearance then break end
                retry.painted=B.liveOwner()
                if not allowsLiveBanner() then clearPlates(); suspend(); return end
                advance()
                local displayRegion=read(GetCurrentRegion)
                local testShown=B.testShown()
                local appeared=ownsAppearance()
                if entry.needsCurrent and not ownsCurrentSighting(entry.sighting,true) then
                    if ownsScan() and queue[1]==entry then discard(1) end
                    hide()
                    return
                end
                if not ownsScan() or queue[1]~=entry or testShown or displayRegion~=region then
                    hide()
                    if world and queue[1]==entry then pending=true end
                    return
                end
                if clock-entry.at>limits.pendingLifetime then
                    discard(1,true)
                    hide()
                    if world and #queue>0 then pending=true end
                    return
                end
                if not appeared then
                    entry.episode.blocks=(entry.episode.blocks or 0)+1
                    retry.blocked=entry.episode.blocks<limits.blockedLimit
                    if not retry.blocked then discard(1) end
                    hide()
                    return
                end
                startCooldown(region,saved.name,bannerCooldown)
                local candidate=supported[entry.sighting.id]
                party.shown(entry.episode,clock,candidate and candidate.roster)
                entry.episode.blocks=nil
                discard(1,true)
                saved.encounter,saved.region,saved.ledgerRevision=encounter,region,ledgerRevision
                saved.appearance,saved.openedAt,saved.batched=ownsAppearance,clock,{}
                visible,shownAt=saved,clock
                A.alertSound.playBanner(function()
                    if not ownsScan() or visible~=saved or not allowsLiveBanner() or read(GetCurrentRegion)~=region
                        or B.testShown() or not ownsAppearance()
                        or entry.needsCurrent and not ownsCurrentSighting(entry.sighting,true) then return false end
                    return ownsScan() and visible==saved
                end)
                return
            else
                break
            end
        end
    end
    local function scan(owner, resume, metadata, groupToPaint, paintElapsed)
        local store,region=A.store,A.region
        if not world or owner~=revision then return end
        if carriedRegion and carriedRegion~=region then
            resetSightings()
            if not world or owner~=revision then return end
        end
        local guildLookup=metadata.guildLookup
        if guildDirty then
            guildDirty=false
            for _,plate in pairs(plates) do plate.record=plateRecord(store,region,plate,guildLookup) end
        end
        if party.due and roster and allowsLiveBanner() then
            party.track(clock,function() return world and owner==revision end)
        end
        if not world or owner~=revision then return end
        if not store or not (hasBlacklist() or guildLookup or metadata.guildUnavailable and (next(previous) or visible and visible.guild)) then
            if not metadata.guildUnavailable then party.joins={} end
            resetSightings()
            return
        end
        if not allowsLiveBanner() then clearPlates(); suspend(); return end
        local initialRegion=read(GetCurrentRegion)
        if not world or owner~=revision then return end
        if initialRegion~=region then
            resetSightings()
            return
        end
        local function ownsScan()
            return world and owner==revision and store==A.store and region==A.region
                and (not metadata.ownsGuild or metadata.ownsGuild())
        end
        local run={owner=owner,resume=resume,metadata=metadata,groupToPaint=groupToPaint,paintElapsed=paintElapsed,
            store=store,region=region,guildLookup=guildLookup,ownsScan=ownsScan}
        local units,prefix,rosterUnits=collectUnits(run)
        if not ownsScan() then
            if world and owner==revision then pending=true end
            return
        end
        local ids,guids,conflicts={},{},{}
        for _,unit in ipairs(units) do
            local sighting=unit.sighting
            if sighting then
                local byId,byGuid=ids[sighting.id],guids[sighting.guid]
                if byId and not same(byId,sighting) then conflicts[byId.id]=true; conflicts[sighting.id]=true end
                if byGuid and not same(byGuid,sighting) then conflicts[byGuid.id]=true; conflicts[sighting.id]=true end
                ids[sighting.id],guids[sighting.guid]=sighting,sighting
            end
        end
        local function needsTimestamp(sighting)
            local episode=episodes[sighting.id]
            return not episode or not episode.encounter or (episode.encounterAbsentSince
                and clock-episode.encounterAbsentSince>=limits.absenceGrace)
        end
        local recording=ledger.available()
        local observedAt
        for _,unit in ipairs(units) do
            local sighting=unit.sighting
            if sighting and not conflicts[sighting.id] and recording and needsTimestamp(sighting) then
                observedAt=ledger.now()
                break
            end
        end
        local zone, zoneRead
        for _,unit in ipairs(units) do
            local sighting=unit.sighting
            if sighting and conflicts[sighting.id] then unit.sighting=nil
            elseif sighting and ownsScan() then
                local needsTime=needsTimestamp(sighting)
                unit.place=recording and (needsTime and observedAt~=nil
                    or not needsTime and (clockAvailable or inUpdate))
                if unit.place and not zoneRead then
                    zoneRead=true
                    zone=A.text(read(GetRealZoneText))
                    if zone and not zone:find("%S") then zone=nil end
                end
                if unit.place and not zone and ownsScan() then
                    if unit.roster then unit.group=unit.roster=="Raid" and "Raid" or "Group"
                    else unit.group=readGroupContext(unit.token) end
                end
            end
        end
        local function verifyUnit(unit,sighting)
            if not ownsScan() or unit.plate and not ownsPlate(unit.token,unit.plate) then return false end
            if unit.roster then
                local livePrefix,liveCount=reader.groupRoster()
                if livePrefix~=prefix or liveCount<rosterUnits[unit.token] or not ownsScan() then return false end
            end
            local name,guid=A.playerAddIdentity(unit.token,store,region,ownsScan)
            return name==sighting.name and guid==sighting.guid and ownsScan()
        end
        for _,unit in ipairs(units) do
            if unit.sighting and (unit.place or unit.plate or unit.roster) and not verifyUnit(unit,unit.sighting) then
                unit.sighting=nil
            end
        end
        local currentRegion=read(GetCurrentRegion)
        if not world or owner~=revision then return end
        if store~=A.store or region~=A.region then pending=true; return end
        if currentRegion~=region then
            resetSightings()
            return
        end
        local resumed=suspended
        if resumed then suspended,resumeUntil=false,clock+limits.absenceGrace
        elseif not resumeUntil or clock>=resumeUntil then suspendedSightings,resumeUntil=nil,nil end
        local present, supported, uncertain, candidates={},{},{},{}
        local observations=metadata.observations
        for _,unit in ipairs(units) do
            local token,sighting,plate=unit.token,unit.sighting,unit.plate
            metadata.rosterSamples[token]=unit.roster
            if sighting==nil then
                local prior=previous[token]
                if prior then uncertain[prior.id]=prior end
                if unit.roster then metadata.samples[token]=false end
            else
                previous[token]=sighting or nil
                metadata.samples[token]=unit.memo
                metadata.plateSamples[token]=plate
            end
            local prior=previous[token]
            if prior then present[prior.id]=prior end
            if sighting then
                local candidate=supported[sighting.id]
                if not candidate then
                    candidate={sighting=sighting,units={}}
                    supported[sighting.id]=candidate
                    candidates[#candidates+1]=candidate
                end
                candidate.units[#candidate.units+1]=unit
                if token=="target" then candidate.target=true
                elseif token=="mouseover" then candidate.mouseover=true
                elseif plate then candidate.nameplate=true
                else candidate.roster=true end
                if unit.place then
                    candidate.place=true
                    if not candidate.group or unit.group=="Raid" then candidate.group=unit.group end
                end
                if unit.evidence then
                    -- A guild match's read only feeds its encounter; it is never saved.
                    if not sighting.guild then
                        observations[#observations+1]={id=sighting.id,evidence=unit.evidence,
                            owns=(plate or unit.roster) and function() return verifyUnit(unit,sighting) end or nil}
                    end
                    for _,field in ipairs({"class","faction"}) do
                        local value=unit.evidence[field]
                        if value then
                            if candidate[field]==nil then candidate[field]=value
                            elseif candidate[field]~=value then candidate[field]=false end
                        end
                    end
                end
            end
        end
        for _,observation in ipairs(observations) do
            local candidate=supported[observation.id]
            for _,field in ipairs({"class","faction"}) do
                if candidate[field]==false then observation.evidence[field]=nil end
            end
        end
        if #candidates>0 or #queue>0 then pruneCooldowns(clockAvailable) end
        local function currentlySupported(sighting)
            local candidate=supported[sighting.id]
            return candidate and same(sighting,candidate.sighting)
        end
        local function ownsCurrentSighting(sighting,needsCurrent)
            local candidate=supported[sighting.id]
            if not candidate or not same(candidate.sighting,sighting) then return false end
            for _,unit in ipairs(candidate.units) do
                if (not needsCurrent or unit.plate or unit.roster) and verifyUnit(unit,sighting) then return true end
            end
            return false
        end
        -- Unsettled guild membership cannot disprove a Guild banner that is already shown.
        if visible and not (visible.guild and metadata.guildUnavailable) then
            local display=visible
            local saved=savedSighting(store,region,display.name,display.guid,guildLookup)
            if ownsScan() and visible==display
                and (not same(display,saved) or display.reasons~=saved.reasons
                    or same(display,uncertain[display.id]) and not currentlySupported(display)) then hide(currentlySupported) end
        end
        if not world or owner~=revision then return end
        if store~=A.store or region~=A.region then pending=true; return end
        run.units,run.present,run.uncertain,run.candidates,run.supported=units,present,uncertain,candidates,supported
        run.observedAt,run.zone,run.resumed=observedAt,zone,resumed
        run.currentlySupported,run.ownsCurrentSighting=currentlySupported,ownsCurrentSighting
        trackEpisodes(run)
        if joinOpenBanner(run) then return end
        return showQueued(run)
    end
    -- Emits once per ledger change since the last emit, so a scan that throws after a write still repaints.
    -- Always flushed after flushClassChanges: the Guild page paints on the class signal, and this one then finds it painted.
    local lastSeenEmitted=ledger.revision()
    local function flushLastSeen()
        local version=ledger.revision()
        if version==lastSeenEmitted then return end
        lastSeenEmitted=version
        P.Signals.emit("blacklistLastSeenChanged")
    end
    -- One repaint per scan, however many players got a class. The last revision emitted outlives a scan that
    -- throws, so a change cached before the throw is still announced (by the failure branch or the next scan).
    local classEmitted=ledger.classRevision()
    local function flushClassChanges()
        local current=ledger.classRevision()
        if current~=classEmitted then classEmitted=current; P.Signals.emit("guildClassChanged") end
    end
    -- One scan: sets and clears the scanner flag itself; sample clears it only if this throws.
    local function sampleHeld(resume, rosterChanged, groupToPaint, paintElapsed)
        local retried=metadataRetry
        scanning,pending,metadataRetry=true,false,false
        retry.pass,retry.blocked=retry.pass+1,false
        local owner,store,region=revision,A.store,A.region
        local guildLookup,ownsGuild,guildUnavailable
        if world then guildLookup,ownsGuild,guildUnavailable=G.bannerLookup(region) end
        retry.watching=not not (world and store and (hasBlacklist() or guildLookup or guildUnavailable))
        clockAvailable=(next(episodes) or (store and (hasBlacklist() or guildLookup))) and advance()
        if rosterChanged and owner==revision then rosterRetryUntil=clock+rosterSettleTime end
        local metadata={observations={},samples={},plateSamples={},rosterSamples={},requested=requested,retried=retried,
            guildLookup=guildLookup,ownsGuild=ownsGuild,guildUnavailable=guildUnavailable,previous=previous}
        requested={}
        scan(owner,resume,metadata,groupToPaint,paintElapsed)
        -- A scan that returned before reading units leaves nothing to retry; an interrupted one sets pending and keeps its waits.
        if not pending then retry.sweep() end
        local function owns()
            return world and owner==revision and A.store==store and A.region==region
        end
        local previousSamples=sampled
        local settled
        if owns() and next(metadata.samples) then
            settled=A.saveBlacklistObservations(store,region,metadata.observations,owns)
        end
        -- An interrupted sample remains eligible independently of encounter and banner state.
        -- A completed publish may dispatch an event while rebuilding the view.
        if settled and sampled==previousSamples and world and A.store==settled and A.region==region then
            if sampledOwner.store~=store or sampled.region~=region then sampled={} end
            sampledOwner.store,sampled.region=settled,region
            for token,memo in pairs(metadata.samples) do
                if token=="target" or token=="mouseover" or metadata.rosterSamples[token]
                    or plates[token] and plates[token]==metadata.plateSamples[token] then
                    sampled[token]=settleSample(settled,memo)
                end
            end
            for _,memo in pairs(sampled) do
                if type(memo)=="table" and memo.retry then pending,metadataRetry=true,"incomplete"; break end
            end
        end
        refreshNavigation()
        scanning=false
        if not settled and #metadata.observations>0 and world and not pending and not retried then
            pending,metadataRetry=true,"cancelled"
        end
        if #queue>0 and not visible and not clockAvailable and not B.testShown() then pending=true end
        nextPoll=clock+limits.pollInterval
        refreshUpdates()
        if settled and settled~=store then P.Signals.emit("blacklistMetadataChanged") end
        flushClassChanges()
        flushLastSeen()
    end
    local function sample(resume, rosterChanged, groupToPaint, paintElapsed)
        revision=revision+1
        if rosterChanged then party.due=true end
        -- From the second failure in a row, events wait out the back-off too: each one would raise at once.
        -- An idle scanner has no update frames, so read the clock first.
        if failures>1 then advance() end
        if scanning or failures>1 and clock<failedUntil then
            if rosterChanged then rosterRetryUntil=clock+rosterSettleTime end
            pending=true
            refreshUpdates()
            return
        end
        -- Only a scan that runs spends the Test banner resume: a gated event leaves it for the scan that follows.
        resumeTest=false
        -- A throw must not hold the scanner until reload: release it, then re-raise.
        -- A failed scan skipped nextPoll, so update waits before it scans again; the wait doubles per failure in a row up to failWaitMax,
        -- so a persistent error stays near 120 reports an hour (the client escalates at 1000).
        -- It also lost the one-shot it consumed: request one more scan, once until a scan succeeds.
        local ok,err=pcall(sampleHeld,resume,rosterChanged,groupToPaint,paintElapsed)
        if not ok then
            failures=failures+1
            scanning,failedUntil=false,clock+math.min(limits.pollInterval*2^(failures-1),limits.failWaitMax)
            pcall(flushClassChanges)
            if not retry.failRetried then retry.failRetried,pending=true,true; refreshUpdates() end
            pcall(flushLastSeen)
            error(err,0)
        end
        retry.failRetried,failures=false,0
    end
    local function updateFrame(elapsed)
        -- Another owner took the live frame: drop the shown state without touching the banner, and serve the queue.
        if visible and retry.painted~=B.liveOwner() then
            visible,retry.painted=nil,nil
            if #queue>0 then pending=true end
        end
        for i=#queue,1,-1 do
            local entry=queue[i]
            if clock-entry.at>limits.pendingLifetime then discard(i) end
        end
        local expired=visible and B.alphaAt(clock-shownAt)==0
        if expired then hide() end
        local display=visible
        local count=display and display.count
        local groupToPaint=display and display.stagedGroup
        -- WoW may clear mouseover without delivering a second unit event.
        local rosterDue=rosterRetryUntil and (clock>=nextPoll or clock>=rosterRetryUntil)
        if rosterRetryUntil and clock>=rosterRetryUntil then rosterRetryUntil=nil end
        local retryDue=retry.at and clock>=retry.at
        if retryDue then retry.at=nil end
        -- A plate read early does not spend a wait, and can still join the open banner.
        if retryDue or visible and B.alphaAt(clock-visible.openedAt)==1 and clock>=nextPoll then retryPlates() end
        if rosterDue or retryDue then party.due=true end
        -- A target alone is never polled: rescan once a quiet episode's new-entry cooldown has ended.
        -- Each episode forces one sample when its cooldown ends; an unreadable unit then follows the retry backoff.
        local rearmDue
        if clock>=nextPoll and clock>=(retry.rearmAt or 0) then
            retry.rearmAt=clock+limits.pollInterval
            for _,episode in pairs(episodes) do
                if episode.rearm and not episode.rearmSampled
                    and not onCooldown(episode.region,episode.sighting.name,episode.sighting.guild) then
                    episode.rearmSampled,rearmDue=true,true
                end
            end
        end
        if pending or rearmDue or expired or groupToPaint or rosterDue or retryDue
            or ((retry.blocked or visible or previous.mouseover or trackingPlate()) and clock>=nextPoll) then
            -- The one-shot ticks above (retry, rearm, roster settle, banner expiry) are spent: a gated scan stays pending until the wait ends.
            if clock<failedUntil then pending=true else sample(resumeTest,nil,groupToPaint,elapsed) end
        end
        expireEpisodes()
        refreshNavigation()
        if visible then
            local alpha=B.alphaAt(clock-shownAt)
            if alpha<1 then B.fade(alpha)
            elseif visible==display and (not groupToPaint or visible.count==count) then
                B.advanceLive(elapsed,visible.count~=count)
            end
        end
    end
    -- A throw outside sample() (expiry, navigation, fade) repeats every frame: the guard backs the frame work off.
    local guardedFrame=P.Signals.guard(updateFrame)
    update=function(_,elapsed)
        if not world or not updating then return end
        advance(elapsed)
        inUpdate=true
        local ok,err=pcall(guardedFrame,elapsed)
        inUpdate=false
        -- A throw must not leave inUpdate set until a later frame: release it, then re-raise.
        if not ok then error(err,0) end
        refreshUpdates()
    end
    function B.sightingsTestChanged()
        if B.testShown() then hide()
        elseif world then
            -- Advance the observer clock before starting a live display: the
            -- test frame can finish earlier in the same frame after a hitch.
            local again=#queue>0
            if not again then
                for _,episode in pairs(episodes) do
                    if not episode.handled then again=true; break end
                end
            end
            if again then pending,resumeTest=true,true end
        end
        refreshUpdates()
    end
    function B.sightingsBookChanged()
        if not world then return end
        local changed
        if readSkippedPlates() then changed=true end
        local guildLookup=G.bannerLookup(A.region)
        for _,plate in pairs(plates) do
            local record=plateRecord(A.store,A.region,plate,guildLookup)
            if plate.record~=record then plate.record,changed=record,true end
        end
        if changed or not retry.watching and next(retry.plates) then sample(); return end
        for _,episode in pairs(episodes) do
            local sighting=episode.sighting
            local saved=A.store and savedSighting(A.store,A.region,sighting.name,sighting.guid,guildLookup)
            if not same(sighting,saved) then
                sample()
                return
            end
        end
    end
    function B.sightingsGuildChanged()
        if not world then return end
        guildDirty=true
        readSkippedPlates()
        sample()
    end
    -- Stand-ins while those handlers back off: keep the trigger and ask for a scan, which has its own back-off.
    function B.sightingsBookSkipped()
        if not world then return end
        -- The next scan re-reads every plate's record, as the skipped handler would have.
        guildDirty=true
        sample()
    end
    function B.sightingsGuildSkipped()
        if not world then return end
        guildDirty=true
        sample()
    end
    function B.sightingsNameplatesChanged(enabled)
        enabled=enabled==true
        if nameplates.enabled==enabled then return end
        nameplates.enabled=enabled
        if enabled then
            if seedPlates() or next(retry.plates) then sample() end
        else
            local hadPlates=next(plates)
            clearPlates()
            if world and hadPlates then sample() end
        end
    end
    -- Re-reads every plate after plate events were skipped: removed plates drop, present ones are read again.
    function B.sightingsPlatesResync()
        if not world or not nameplates.enabled then return end
        local hadPlates=next(plates)
        clearPlates()
        if seedPlates() or next(retry.plates) or hadPlates then sample() end
    end
    function B.sightingsNameplateEvent(event,token)
        if not world or not nameplates.enabled or not reader.nameplateToken(token)
            or event~="NAME_PLATE_UNIT_ADDED" and event~="NAME_PLATE_UNIT_REMOVED" then return end
        local prior=previous[token]
        local old=plates[token]
        nameplates.revision=nameplates.revision+1
        forgetPlate(token)
        retry.units[token]=nil
        local matched
        if event=="NAME_PLATE_UNIT_ADDED" then
            local wanted,guildLookup=platesWanted(A.region)
            if wanted then matched=rememberPlate(token,nil,guildLookup)
            else retry.skipped[token]=true end
        end
        if matched or prior or old and old.record or retry.plates[token] and not retry.watching then sample()
        elseif retry.plates[token] then refreshUpdates() end
    end
    -- Target, mouseover, roster and zone events: a throw before the scan repeats per event, so they back off.
    -- A skipped event still gets its scan, which has its own back-off. The world-entry branches stay unguarded.
    local zoneSeed=false
    local guardedWorldEvent=P.Signals.guardEach(function(event)
        -- A zone event skipped during a wait seeds the plates on the next run, inside the guard.
        if zoneSeed or event=="ZONE_CHANGED_NEW_AREA" then seedPlates(); zoneSeed=false end
        -- The event dropped the mouseover retry, so the update state still has to follow.
        if event=="UPDATE_MOUSEOVER_UNIT" and retry.idleHover() then refreshUpdates(); return end
        sample(nil,event=="GROUP_ROSTER_UPDATE")
    end,function(event)
        if event=="ZONE_CHANGED_NEW_AREA" then zoneSeed=true end
        sample(nil,event=="GROUP_ROSTER_UPDATE")
    end)
    -- Cheap resets cannot throw, so they run for every event, skipped or not.
    local function onWorldEvent(event)
        for _,episode in pairs(episodes) do
            if episode.blocks then episode.blocks=math.min(episode.blocks,limits.blockedLimit-1) end
        end
        -- Another unit took the token, so its waits start again.
        if event=="PLAYER_TARGET_CHANGED" then requested.target,retry.units.target=true,nil end
        if event=="UPDATE_MOUSEOVER_UNIT" then requested.mouseover,retry.units.mouseover=true,nil end
        guardedWorldEvent(event)
    end
    observer:SetScript("OnEvent",function(_,event)
        if event=="PLAYER_LEAVING_WORLD" or event=="PLAYER_LOGOUT" then
            local seen,handled={},{}
            carriedRegion=nil
            if event=="PLAYER_LEAVING_WORLD" then
                rememberSightings()
                seen,handled=carryHandledRoster()
                if next(seen) then carriedRegion=A.region end
            end
            world,pending,revision=false,false,revision+1
            local oldEpisodes=episodes
            party.restore(oldEpisodes)
            retry.units={}
            episodes,previous,queue=handled,seen,{}
            clearPlates()
            sampled,requested,metadataRetry={},{},false
            sampledOwner.store=nil
            resumeTest,rosterRetryUntil=false,nil
            -- The new zone starts without the old back-offs (scan and frame work), and its first failure gets the single retry.
            failures,failedUntil,retry.failRetried=0,0,false
            guardedFrame=P.Signals.guard(updateFrame)
            hide()
            if next(oldEpisodes) then advance() end
            for _,episode in pairs(oldEpisodes) do stopEncounter(episode,clock) end
            refreshUpdates()
        elseif event=="PLAYER_ENTERING_WORLD" then
            world=true
            seedPlates()
            sample(nil,roster)
        elseif world then
            onWorldEvent(event)
        end
    end)
end
