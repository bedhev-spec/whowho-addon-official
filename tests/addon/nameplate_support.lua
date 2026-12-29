-- Shared helpers for the blacklist_nameplate_*_spec family; each spec builds its own instance and check count.
-- Helper bodies are unindented on purpose so they match their original text.
return function(root)
local H=dofile(root.."/tests/addon/harness.lua")
local unpack=table.unpack or unpack
local count=0
local function check(value,message)
    assert(value,message)
    count=count+1
end

local ally,hostile="Ari Creek","Bram Valley"
local allyGuid,hostileGuid="Player-701-00000001","Player-701-00000002"
local addEvent,removeEvent="NAME_PLATE_UNIT_ADDED","NAME_PLATE_UNIT_REMOVED"

local function fresh(options)
    options=options or {}
    local config={region=3,time=100,db=options.db}
    local p,s,e=H.answered(root,options.preferences,{484,800},config)
    if options.errors then s.errorHandler=options.errors end
    local A,B=p.manual,p.BlacklistBanner
    local units,frames={},{}
    local sounds,reads,secretChecks=0,0,0
    local restrictedTable,instance
    local guild=101
    if options.guildRows then
        local scopes=options.guildScopes or {}
        scopes["3:101"]=options.guildRows
        e.WhowhoGuildBlacklistDB={version=1,scopes=scopes}
        e.IsInGuild=function() return guild~=false end
        e.C_Club={GetGuildClubId=function() return guild end}
        e.C_ChatInfo={}
        e.C_Timer={}
        if options.guildLive then
            e.C_ChatInfo={InChatMessagingLockdown=function() return false end,RegisterAddonMessagePrefix=function() return 0 end,SendAddonMessage=function() return 0 end}
            e.C_Timer={After=function() end}
            e.UnitNameUnmodified=function() return "Self","Person" end
            e.IsLoggedIn=function() return true end
        end
    end
    e.WhowhoEncounterDB=options.history
    e.GetTime=function() return config.time end
    e.GetServerTime=function() return math.floor(config.time) end
    e.GetRealZoneText=function() return "The Barrens" end
    e.IsInInstance=function() return instance~=nil,instance end
    e.UnitExists=function(unit) return units[unit]~=nil end
    e.UnitIsPlayer=function(unit) return units[unit]~=nil and units[unit].player~=false end
    e.UnitIsUnit=function(unit) return unit=="player" end
    e.GetUnitName=function(unit) reads=reads+1; return units[unit].name end
    e.UnitGUID=function(unit) reads=reads+1; return units[unit].guid end
    e.UnitClass=function() return nil,"MAGE" end
    e.UnitFactionGroup=function(unit) return units[unit] and units[unit].faction end
    e.InCombatLockdown=function() return false end
    e.C_Secrets.ShouldUnitIdentityBeSecret=function(unit) secretChecks=secretChecks+1; return units[unit] and units[unit].restricted==true or false end
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1; return true end}
    e.C_NamePlate={
        GetNamePlateForUnit=function(unit,includeForbidden)
            assert(includeForbidden==false)
            return frames[unit]
        end,
        GetNamePlates=function() return frames end,
    }
    function s:plate(token,name,guid,faction,flags)
        flags=flags or {}
        units[token]={name=name,guid=guid,faction=faction,player=flags.player,restricted=flags.restricted}
        local frame={
            IsVisible=function() return not flags.hidden end,
            IsForbidden=function() return flags.forbidden==true end,
            GetUnit=function() return token end,
        }
        if flags.secretFrame then
            frame=setmetatable({}, {__index=function() error("restricted nameplate indexed") end})
            restrictedTable=frame
        end
        frames[token]=frame
        if not flags.noEvent then self:event(addEvent,token) end
        return frame
    end
    function s:removePlate(token)
        units[token],frames[token]=nil,nil
        self:event(removeEvent,token)
    end
    function s:unit(token,name,guid,faction)
        units[token]=name and {name=name,guid=guid,faction=faction} or nil
        self:event(token=="target" and "PLAYER_TARGET_CHANGED" or "UPDATE_MOUSEOVER_UNIT")
    end
    function s:add(name,guid)
        local record=assert(A.store.add({fullName=name,guid=guid,region=3,identityState="resolved",
            membership="blacklist",reasonIds={"other"}},100))
        A.refresh()
        return record
    end
    function s:tick(seconds)
        config.time=config.time+seconds
        local onUpdate=self.observer:GetScript("OnUpdate")
        if onUpdate then onUpdate(self.observer,seconds) end
    end
    function s:groups()
        return A.encounterLedger.groups(3,config.time)
    end
    function s:live()
        return e.WhowhoBlacklistLiveBanner and e.WhowhoBlacklistLiveBanner:IsShown()
    end
    local secretTable=e.issecrettable
    e.issecrettable=function(value) return rawequal(value,restrictedTable) or secretTable(value) end
    if options.unsupportedEvent then
        for _,frame in ipairs(s.nodes) do
            if frame.events.ADDON_LOADED then
                local register=frame.RegisterEvent
                frame.RegisterEvent=function(self,event)
                    if event==options.unsupportedEvent then return false end
                    return register(self,event)
                end
            end
        end
    end
    for _,plate in ipairs(options.plates or {}) do s:plate(unpack(plate)) end
    s:event("ADDON_LOADED","WhoWho")
    if options.guildRows then s:event("PLAYER_ENTERING_WORLD") end
    for _,frame in ipairs(s.nodes) do
        if frame.events.PLAYER_LEAVING_WORLD and frame.parent==e.UIParent then s.observer=frame end
    end
    s.B,s.A,s.e=B,A,e
    s.sounds=function() return sounds end
    s.reads=function() return reads end
    s.secretChecks=function() return secretChecks end
    s.region=function(region) config.region=region end
    s.instance=function(kind) instance=kind end
    s.guild=function(club)
        guild=club
        s:event("PLAYER_GUILD_UPDATE","player")
    end
    s.units=units
    return s
end


local function polling(s) return s.observer:GetScript("OnUpdate")~=nil end

local function grouped(s)
    s.e.IsInRaid=function() return false end
    s.e.GetNumSubgroupMembers=function() return 1 end
end

-- Group joins are tracked by GUID, independently of the Blacklist.
local function party(options)
    local s=fresh(options)
    local size=0
    s.e.IsInRaid=function() return false end
    s.e.GetNumSubgroupMembers=function() return size end
    function s:members(...)
        size=select("#",...)
        for i=1,4 do self.units["party"..i]=nil end
        for i=1,size do
            local name=select(i,...)
            self.units["party"..i]={name=name,guid=name==hostile and hostileGuid or allyGuid,faction="Horde"}
        end
        self:event("GROUP_ROSTER_UPDATE")
    end
    function s:wait(seconds) for _=1,seconds do self:tick(1) end end
    return s
end

local function guilded()
    local s=fresh({guildRows={["ari creek"]={rev=0,reasonIds={"griefing"}}}})
    local timers={}
    s.e.C_Timer.After=function(_,fn) timers[#timers+1]=fn end
    function s:settle() local due=timers; timers={}; for _,fn in ipairs(due) do fn() end end
    return s
end

-- A BlacklistPlates object over the live fake client; ctx holds the Sightings state it is handed.
local function plates(options)
    local s=fresh(options)
    local state={world=true,clock=0,forgotten={},refreshed=0}
    local ctx={plates={},retry={plates={},skipped={},units={},pass=0},
        world=function() return state.world end,now=function() return state.clock end,
        advance=function() end,refresh=function() state.refreshed=state.refreshed+1 end,
        forget=function(token) state.forgotten[#state.forgotten+1]=token end}
    local n=s.e.WhowhoPreview.BlacklistPlates.new(ctx)
    n.enabled=true
    return s,n,ctx,state
end

return {check=check,count=function() return count end,fresh=fresh,polling=polling,grouped=grouped,party=party,guilded=guilded,plates=plates,
    ally=ally,hostile=hostile,allyGuid=allyGuid,hostileGuid=hostileGuid,addEvent=addEvent,removeEvent=removeEvent,unpack=unpack}
end
