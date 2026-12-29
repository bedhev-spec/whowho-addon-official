-- Shared helpers for the leaderboard_*_spec family: the guild sync bus, plus the leaderboard's own prefix.
return function(root)
local S=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
local PREFIX="WhowhoGuildLB1"
local DAY=24*3600
local count=0
local function check(condition,message)
    if not condition then print("FAIL "..tostring(message)); os.exit(1) end
    count=count+1
end

local function bus()
    local b=S.bus()
    -- Late enough that a row can be more than 30 days old.
    b.time,b.lb,b.reports=10000000,{},{}
    -- No chance in these specs: a client's waits follow c.roll (0 shortest, near 1 longest), whole numbers count up.
    local drawn=0
    local function deliver(from,message)
        for _,peer in ipairs(b.clients) do
            if peer.online and peer.region==from.region and peer.guild==from.guild then
                peer.s:event("CHAT_MSG_ADDON",PREFIX,message,"GUILD",from.character)
            end
        end
    end
    -- opts: seen=false (window not seen), prefs, guild, board (saved leaderboard), personal (saved address book), class, roll.
    function b:member(character,opts)
        opts=opts or {}
        local prefs={newLookNoticeSeen=true}
        for key,value in pairs(opts.prefs or {}) do prefs[key]=value end
        if opts.seen~=false then prefs.leaderboardNoticeSeen=true end
        local c=self:client(character,{character=character,prefs=prefs,guild=opts.guild,personal=opts.personal,shared=opts.shared,
            setup=function(c,e)
                c.class=opts.class or "MAGE"
                c.roll=opts.roll or 0.5
                e.math=setmetatable({random=function(low,high)
                    if not low then return c.roll end
                    drawn=drawn+1
                    return low+drawn%(high-low+1)
                end},{__index=math})
                c.s.errorHandler=function(err) b.reports[#b.reports+1]=tostring(err) end
                e.WhowhoLeaderboardDB=opts.board
                e.UnitClass=function() return "Class",c.class end
                local guild=e.C_ChatInfo
                e.C_ChatInfo={InChatMessagingLockdown=guild.InChatMessagingLockdown,
                    RegisterAddonMessagePrefix=function(prefix)
                        if prefix==PREFIX then return 0 end
                        return guild.RegisterAddonMessagePrefix(prefix)
                    end,
                    SendAddonMessage=function(prefix,message,channel,target)
                        if prefix~=PREFIX then return guild.SendAddonMessage(prefix,message,channel,target) end
                        assert(channel=="GUILD" and target==nil and #message<=240)
                        b.lb[#b.lb+1]={client=c,message=message,time=b.time,result=c.lbResult or 0}
                        if c.lbResult then return c.lbResult end
                        deliver(c,message)
                        return 0
                    end}
            end})
        c.lb=c.p.GuildLeaderboard
        return c
    end
    return b
end

-- Letters only, one per index: "Aa", "Ab"...
local function letters(index)
    return string.char(65+math.floor((index-1)/26),97+(index-1)%26)
end

local function friends(c,number)
    c.friends=c.friends or 0
    for _=1,number do
        c.friends=c.friends+1
        assert(c.a.save(nil,"friend","Friend "..letters(c.friends),""))
    end
end

local function parse(message)
    local scope,id,ask,class,totals=message:match("^S|([^|]+)|([^|]+)|([01])|(%u+)|([^|]*)$")
    return {scope=scope,id=id,ask=ask,class=class,totals=totals}
end

-- The leaderboard messages of one client after packet number "from".
local function sent(b,c,from)
    local found={}
    for index=(from or 0)+1,#b.lb do
        local packet=b.lb[index]
        if packet.client==c then
            local message=parse(packet.message)
            message.time,message.result=packet.time,packet.result
            found[#found+1]=message
        end
    end
    return found
end

-- "Name:place" of one ranking, in order.
local function board(c,index)
    local list={}
    for _,row in ipairs(c.lb.board(index or 1)) do list[#list+1]=row.name..":"..row.place end
    return table.concat(list,", ")
end

local function row(name,at,totals,class)
    return {name=name,class=class or "MAGE",at=at,totals=totals or {1,1,1,1}}
end

local function line(id,totals,ask,class,scope)
    return table.concat({"S",scope or "3:101",id,ask or "0",class or "MAGE",totals},"|")
end

local function receive(c,sender,message,channel,prefix)
    c.s:event("CHAT_MSG_ADDON",prefix or PREFIX,message,channel or "GUILD",sender)
end

-- The largest roll below 1, as math.random() may give it.
return {H=S.H,LONGEST=1-1e-9,check=check,count=function() return count end,bus=bus,friends=friends,letters=letters,sent=sent,parse=parse,
    board=board,row=row,line=line,receive=receive,guildEvent=S.guildEvent,DAY=DAY,KEEP=30*DAY}
end
