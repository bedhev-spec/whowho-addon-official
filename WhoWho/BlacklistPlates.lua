-- Nameplate tracking for Blacklist sightings: remembered player plates and their retry state.
local P=WhowhoPreview
local A=P.manual
local G=P.GuildBlacklist
local reader=A.unitReader
local R=P.BlacklistSightingRead
local allowsLiveBanner,platesWanted=R.allowsLiveBanner,R.platesWanted
local S=P.SavedStanding
local plateLimit=256
local retryWaits={3,6,12,24,48,84}

-- ctx: plates, retry, world(), now(), forget(token), advance, refresh. State lives on the returned object.
local function new(ctx)
    local plates,retry,world,now,forget,advance,refreshUpdates=ctx.plates,ctx.retry,ctx.world,ctx.now,ctx.forget,ctx.advance,ctx.refresh
    local self={count=0,enabled=false,revision=0}
    local function plateRecord(store,region,plate,guildLookup)
        if not store or region~=plate.region then return end
        -- The banner's alert policy: a saved Blacklist entry the ledger accepts for this GUID (a GUID match under another
        -- name too), else a Guild row. An entry it refuses is not tracked: the read would never alert for it.
        local record,standing=A.encounterLedger.findBlacklist(store,region,plate.name,plate.guid,nil,guildLookup)
        if record then return record.id end
        if S.alert(standing)=="guild" then return standing.guild.id end
    end
    local function forgetPlate(token)
        retry.plates[token],retry.skipped[token]=nil,nil
        if not plates[token] then return end
        plates[token]=nil
        forget(token)
        self.count=self.count-1
    end
    local function clearPlates()
        for token in pairs(plates) do forgetPlate(token) end
        for token in pairs(retry.plates) do retry.units[token]=nil end
        retry.plates,retry.skipped={},{}
        self.revision=self.revision+1
    end
    local function rememberPlate(token,expectedFrame,guildLookup)
        retry.plates[token],retry.skipped[token]=nil,nil
        if self.count>=plateLimit then return end
        local owned,store,region=self.revision,A.store,A.region
        if not region or not allowsLiveBanner() or not world() or owned~=self.revision then return end
        local function owns()
            return world() and self.enabled and owned==self.revision and store==A.store and region==A.region
        end
        local frame=reader.playerPlate(token,expectedFrame)
        if not owns() then return end
        local function unreadable()
            retry.plates[token]=true
            -- Plate events arrive outside a scan, when the clock may be stale.
            advance()
            retry.mark(token)
            retry.units[token].plate=true
        end
        if not frame then unreadable(); return end
        local name,guid,state=A.playerAddIdentity(token,store,region,owns)
        if not name then
            if state~="absent" and state~="non-player" and state~="self" and owns() then unreadable() end
            return
        end
        if not reader.playerGuid(guid) or not reader.playerPlate(token,frame) or not owns() then return end
        local plate={frame=frame,name=name,guid=guid,region=region}
        plate.record=plateRecord(store,region,plate,guildLookup)
        plates[token],self.count=plate,self.count+1
        retry.units[token]=nil
        return plate.record~=nil
    end
    local function seedPlates()
        if not world() or not self.enabled or not allowsLiveBanner() then return end
        local owned=self.revision
        local frames=reader.nameplateFrames()
        if not frames then return end
        local wanted,guildLookup=platesWanted(A.region)
        local matched,count=false,0
        for _,frame in next,frames do
            if count>=plateLimit or owned~=self.revision then break end
            count=count+1
            local token=reader.nameplateUnit(frame)
            if owned~=self.revision then break end
            if token and not plates[token] then
                if not wanted then retry.skipped[token]=true
                elseif rememberPlate(token,frame,guildLookup) then matched=true end
            end
        end
        return matched
    end
    local function retryPlates()
        if not next(retry.plates) then return end
        local tokens={}
        for token in pairs(retry.plates) do tokens[#tokens+1]=token end
        local guildLookup=G.bannerLookup(A.region)
        for _,token in ipairs(tokens) do
            if self.enabled and retry.plates[token] then rememberPlate(token,nil,guildLookup) end
        end
    end
    -- Plates seen while nothing was listed are read once a Blacklist or guild list needs them.
    local function readSkippedPlates()
        if not next(retry.skipped) then return end
        local wanted,guildLookup=platesWanted(A.region)
        if not wanted then return end
        local tokens={}
        for token in pairs(retry.skipped) do tokens[#tokens+1]=token end
        local matched=false
        for _,token in ipairs(tokens) do
            if self.enabled and retry.skipped[token] and rememberPlate(token,nil,guildLookup) then matched=true end
        end
        -- An unreadable one needs its retry timer even when nothing else changed.
        refreshUpdates()
        return matched
    end
    local function ownsPlate(token,plate)
        if plates[token]~=plate then return false end
        local frame,visible=reader.nameplateFrame(token)
        if plates[token]~=plate then return false end
        if visible==nil then return nil end
        return visible and rawequal(frame,plate.frame)
    end
    -- Each unreadable unit has its own six waits; a read before its wait has passed does not use one.
    function retry.mark(token,guid)
        local unit=retry.units[token]
        if not unit or guid and unit.guid and unit.guid~=guid then
            unit={tries=1,at=now()+retryWaits[1]}
            retry.units[token]=unit
        elseif unit.at and now()>=unit.at then
            unit.tries=unit.tries+1
            local wait=retryWaits[unit.tries]
            unit.at=wait and now()+wait
        end
        unit.guid,unit.pass=guid or unit.guid,retry.pass
    end
    -- A unit that was read, or left, gets fresh waits the next time it cannot be read.
    function retry.sweep()
        for token,unit in pairs(retry.units) do
            if not unit.plate and unit.pass~=retry.pass then retry.units[token]=nil end
        end
    end
    self.record,self.forget,self.clear,self.remember,self.seed,self.retryPlates,self.readSkipped,self.owns=plateRecord,forgetPlate,clearPlates,rememberPlate,seedPlates,retryPlates,readSkippedPlates,ownsPlate
    return self
end

P.BlacklistPlates={new=new}
