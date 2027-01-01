-- Shared helpers for the guild_blacklist_sync_*_spec family; each spec builds its own instance and check count.
-- Helper bodies are unindented on purpose so they match their original text.
return function(root)
local H=dofile(root.."/tests/addon/harness.lua")
local PREFIX="WhowhoGuildBL1"
local count=0
local function check(condition, message)
    assert(condition,message)
    count=count+1
end


local function bus()
    local b={time=100, clients={}, pending={}, packets={}}
    function b:advance(elapsed)
        local deadline = self.time+elapsed
        while true do
            local index, time
            for i, pending in ipairs(self.pending) do
                if pending.time<=deadline and (not time or pending.time<time) then index,time=i,pending.time end
            end
            if not index then break end
            self.time=time
            table.remove(self.pending,index).fn()
        end
        self.time=deadline
    end
    function b:client(name, settings)
        settings=settings or {}
        local c={name=name, region=3, guild=101, online=true,legacy=settings.legacy,
            character=settings.character or "Current Character", inGuild=settings.inGuild}
        if settings.guild ~= nil then c.guild=settings.guild end
        local config={region=3,time=100,db=settings.personal}
        -- Without prefs of its own a client has answered the one-time window.
        local p,s,e=(settings.prefs and H.fresh or H.answered)(root,settings.prefs,nil,config)
        c.p,c.s,c.e,c.g,c.a=p,s,e,p.GuildBlacklist,p.manual
        if settings.reports then s.errorHandler=function(err) settings.reports[#settings.reports+1]=err end end
        e.WhowhoGuildBlacklistDB=settings.shared
        e.GetCurrentRegion=function() return c.region end
        e.GetServerTime=function() return math.floor(self.time)+(settings.clockOffset or 0) end
        e.GetTime=function() return self.time end
        e.IsInGuild=function()
            if c.inGuild ~= nil then return c.inGuild end
            return c.guild ~= false
        end
        e.UnitNameUnmodified=function() return c.character:match("^(%S+) (.+)$") end
        e.C_Club={GetGuildClubId=function() return c.guild end}
        e.C_Timer={After=function(elapsed, fn)
            if c.timerThrows then error("virtual timer failure") end
            self.pending[#self.pending+1]={time=self.time+elapsed, fn=function() if c.online then fn() end end}
        end}
        e.C_ChatInfo={
            InChatMessagingLockdown=function() return c.locked == true end,
            RegisterAddonMessagePrefix=function(prefix)
                assert(prefix==PREFIX)
                return settings.registerResult or 0
            end,
            SendAddonMessage=function(prefix, message, channel, target)
                assert(prefix==PREFIX and channel=="GUILD" and target==nil and #message<=240)
                self.packets[#self.packets+1]={client=c, message=message,time=self.time}
                if c.sendResult then
                    local result=c.sendResult
                    if type(result)=="function" then result=result(message) end
                    if result~=0 then return result end
                end
                for _, peer in ipairs(self.clients) do
                    if peer.online and (peer==c and not c.noEcho or peer~=c and not self.partitioned)
                        and peer.region==c.region and peer.guild==c.guild
                        and (not peer.legacy or message:match("^[HQE]|")) then
                        -- Older peers use marked Q as ordinary catch-up and neither send nor receive A.
                        local seen=peer.legacy and message:gsub("^(Q|[^|]+|)0(%d+%.)","%1%2") or message
                        peer.s:event("CHAT_MSG_ADDON",prefix,seen,channel,name,"",0,0,"",0)
                    end
                end
                return 0
            end,
        }
        if settings.setup then settings.setup(c,e) end
        self.clients[#self.clients+1]=c
        s:event("ADDON_LOADED","WhoWho")
        s:event("PLAYER_ENTERING_WORLD",true,false)
        return c
    end
    return b
end

local function add(c, name, class, note, reasons)
    local a=c.a
    local evidence=class and {store=a.store, region=c.region, name=name, guid="private-guid", class=class,
        faction="Alliance", source="Target", at=math.floor(c.e.GetServerTime())}
    local saved=assert(a.save(nil,"blacklist",name,note or "private note",nil,reasons or {"spam"},false,evidence))
    return assert(a.store.get(saved.id))
end

local function rows(c)
    local result={}
    for _, row in ipairs(c.g.list()) do result[row.name]=row end
    return result
end

local function share(c, record, scope, shareNote)
    return c.g.share(record,scope,{reasonIds=record.reasonIds,note=shareNote == true and record.note or nil})
end

local function event(c, payload, prefix, channel, sender)
    c.s:event("CHAT_MSG_ADDON",prefix or PREFIX,payload,channel or "GUILD",sender or "Fake Peer")
end

local function detailPackets(key, token, body)
    local encoded=body:gsub(".",function(byte) return string.format("%02x",byte:byte()) end)
    local packets, count={},math.ceil(#encoded/160)
    for index=1,count do
        packets[index]=string.format("D|%s|%s|%d|%d|%s",key,token,index,count,
            encoded:sub((index-1)*160+1,index*160))
    end
    return packets
end

local function seededCache(count)
    local seeded={version=1,scopes={["3:101"]={}}}
    for index=1,count do seeded.scopes["3:101"]["Seed"..index.." Subject"]={rev=0} end
    return seeded
end

local function rotateScope(client)
    local before=client.g.context()
    client.s:event("ADDON_RESTRICTION_STATE_CHANGED",5,2)
    client.s:event("ADDON_RESTRICTION_STATE_CHANGED",5,0)
    local after=client.g.context()
    check(after and before~=after,"same-guild restriction events rotate the ready scope token")
end

local function removed(c, name)
    local db=c.e.WhowhoGuildBlacklistDB
    local records=db and db.removed and db.removed["3:101"]
    return records and records[name]
end

local function sentBy(b, c, start, pattern)
    local found=0
    for index=start+1,#b.packets do
        local packet=b.packets[index]
        if packet.client==c and packet.message:match(pattern) then found=found+1 end
    end
    return found
end

local ME="3:Current Character"

local function guildCache(members)
    return {version=1,scopes={["3:101"]={["Listed Subject"]={rev=0}},["3:303"]={["Other Guild"]={rev=0}}},
        removed={["3:101"]={["Gone Subject"]={rev=12799,gone=true}}},members=members}
end

local function kept(db) return db.scopes["3:101"] ~= nil and db.removed["3:101"] ~= nil end

local function erased(db)
    return db.scopes["3:101"]==nil and db.removed["3:101"]==nil and db.scopes["3:303"] ~= nil and db.version==1
end

local function member(db, key) return db.members and db.members[key or ME] end

local function recorded()
    local b=bus()
    local db=guildCache()
    local a=b:client("Guild Member",{shared=db})
    b:advance(5)
    assert(member(db)=="3:101","setup: membership recorded")
    return b,a,db
end

local function guildEvent(c, guild)
    c.guild=guild
    c.s:event("PLAYER_GUILD_UPDATE","player")
end

local function relog(b, old, db, settings)
    old.online=false
    settings=settings or {}
    settings.shared=db
    return b:client("Guild Member",settings)
end

local function longTimers(c)
    local found={}
    local after=c.e.C_Timer.After
    c.e.C_Timer.After=function(delay,fn)
        if delay>=30 then found[#found+1]=delay end
        return after(delay,fn)
    end
    return found
end

local function fullCache(members)
    local db={version=1,scopes={},removed={["3:117"]={["Gone Subject"]={rev=12799,gone=true}}},members=members}
    for club=101,164 do db.scopes["3:"..club]={["Listed Subject"]={rev=0},["Other Subject"]={rev=0}} end
    db.scopes["3:117"]={["Listed Subject"]={rev=0}}
    db.scopes["3:101"]={}
    return db
end

local function scopes(db)
    local count=0
    for _ in pairs(db.scopes) do count=count+1 end
    return count
end

return {H=H,check=check,count=function() return count end,
    bus=bus,add=add,rows=rows,share=share,event=event,detailPackets=detailPackets,seededCache=seededCache,rotateScope=rotateScope,removed=removed,sentBy=sentBy,ME=ME,guildCache=guildCache,kept=kept,erased=erased,member=member,recorded=recorded,guildEvent=guildEvent,relog=relog,longTimers=longTimers,fullCache=fullCache,scopes=scopes}
end
