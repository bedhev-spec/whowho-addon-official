-- Guild leaderboard: your totals, guildmates' saved lines and their order, on a message prefix of its own.
-- No frames but the event frame; the page reads status() and board().
local P=WhowhoPreview
local A=P.manual
local read,readable,safeTable,member=A.nativeRead.read,A.nativeRead.readable,A.nativeRead.safeTable,A.nativeRead.member
local G,N=P.GuildBlacklist,P.GuildBlacklistName
local LB={}
P.GuildLeaderboard=LB

local PREFIX,CHANNEL="WhowhoGuildLB1","GUILD"
local SUCCESS,DUPLICATE_PREFIX=0,1
local MAX_PACKET,MAX_ROWS,MAX_SCOPES,MAX_TOTAL,MAX_TIME=240,512,64,99999,4294967295
local KEEP=30*24*3600
local FIRST_MIN,FIRST_MAX,ANSWER_MIN,ANSWER_MAX=10,20,1,15
local SPACING,RETRY_WAIT,MAX_RETRIES=120,30,2
local RANKINGS={true,true,true,true}

-- db: the saved scopes, nil while the leaderboard is off. allowed: something may be sent in this session.
local installed,registered,db,allowed,shown
-- One waiting send {scope,ask,due,tries} and the ticket of its timer.
local pending,timer,lastSent
local announced={}
local arm

local function plain(value)
    return safeTable(value) and getmetatable(value)==nil
end

local function whole(value,max)
    return type(value)=="number" and value>=0 and value<=max and value%1==0
end

-- Names are letters only: a "-" left after chatName is a spelling this cannot read.
local function validName(name)
    return type(name)=="string" and #name<=P.CharacterName.MAX_BYTES and not name:find("[|%-]")
        and P.CharacterName.IsComplete(name)
end

local function validId(id)
    return type(id)=="string" and #id>=8 and #id<=16 and not id:find("%X")
end

local function clock()
    local at=read(GetTime)
    if type(at)=="number" and at>=0 and at<math.huge then return at end
end

local function serverTime()
    local at=read(GetServerTime)
    if whole(at,MAX_TIME) then return at end
end

local function changed() P.Signals.emit("leaderboardChanged") end

local function trimRows(rows)
    while true do
        local size,oldest=0
        for id,row in pairs(rows) do
            size=size+1
            if not oldest or row.at<rows[oldest].at or row.at==rows[oldest].at and id<oldest then oldest=id end
        end
        if size<=MAX_ROWS then return end
        rows[oldest]=nil
    end
end

-- Guilds without your own data go first, then the one used longest ago.
local function trimScopes(scopes,max)
    while true do
        local size,worst,worstOwn,worstUsed=0
        for key,data in pairs(scopes) do
            size=size+1
            local own,used=data.sharedAt~=nil or data.added>0,data.sharedAt or 0
            for _,row in pairs(data.rows) do used=math.max(used,row.at) end
            if not worst or worstOwn and not own
                or own==worstOwn and (used<worstUsed or used==worstUsed and key<worst) then
                worst,worstOwn,worstUsed=key,own,used
            end
        end
        if size<=max then return end
        scopes[worst]=nil
    end
end

local function scopeData(key)
    if not db[key] then
        trimScopes(db,MAX_SCOPES-1)
        db[key]={added=0,rows={}}
    end
    return db[key]
end

local function loadRow(row,now)
    if not plain(row) or not validName(row.name) or not G.classes[row.class] or not whole(row.at,MAX_TIME)
        or not plain(row.totals) or now and (row.at>now or now-row.at>=KEEP) then return end
    local totals={}
    for index=1,4 do
        if not whole(row.totals[index],MAX_TOTAL) then return end
        totals[index]=row.totals[index]
    end
    return {name=row.name,class=row.class,at=row.at,totals=totals}
end

-- Returns the table to keep and its scopes; an unknown save is kept as it is, without scopes.
local function open(saved)
    if saved==nil then saved={version=1,scopes={}}
    elseif not plain(saved) or saved.version~=1 or not plain(saved.scopes) then return saved end
    local scopes,now={},serverTime()
    for key,data in pairs(saved.scopes) do
        if type(key)=="string" and key:match("^%d+:%d+$") and plain(data) then
            local clean={added=whole(data.added,MAX_TOTAL) and data.added or 0,rows={}}
            if validId(data.id) then clean.id=data.id end
            if whole(data.sharedAt,MAX_TIME) then clean.sharedAt=data.sharedAt end
            for id,row in pairs(plain(data.rows) and data.rows or {}) do
                if validId(id) then clean.rows[id]=loadRow(row,now) end
            end
            trimRows(clean.rows)
            scopes[key]=clean
        end
    end
    trimScopes(scopes,MAX_SCOPES)
    return {version=1,scopes=scopes},scopes
end

-- You shared in this guild lately, so guildmates may still hold your line.
local function removalDue(data)
    local now=serverTime()
    return data~=nil and data.sharedAt~=nil and now~=nil and now-data.sharedAt<KEEP
end

-- Your four totals, or nothing while the address book is not open.
local function ownTotals(data)
    if not A.store or A.recordsStore~=A.store then return end
    local earned=0
    for _,row in ipairs(P.AchievementCatalog.list) do
        if not row.veteran and P.Achievements.state(row.id)=="earned" then earned=earned+1 end
    end
    return {math.min(A.counts.friend,MAX_TOTAL),math.min(A.counts.blacklist,MAX_TOTAL),
        data and data.added or 0,math.min(earned,MAX_TOTAL)}
end

local function flush()
    local job=pending
    if not job then return end
    local key,canSend,status=G.scope(true)
    if status=="no_guild" or key and key~=job.scope then pending=nil; return end
    -- Stays queued: contextChanged arms it again once the scope is ready.
    if not canSend then return end
    local at=clock()
    if not at then return end
    if at<job.due then arm(); return end
    -- Dropped unless a failed send puts it back: a throwing source sends nothing.
    pending=nil
    local sharing,data=LB.sharing(),db[job.scope]
    if not sharing and not job.ask and not removalDue(data) then return end
    local class=A.unitReader.class("player")
    if not G.classes[class] then return end
    local totals=""
    if sharing then
        local own=ownTotals(data)
        if not own then return end
        totals=table.concat(own,",")
    end
    data=scopeData(job.scope)
    data.id=data.id or string.format("%06x%06x",math.random(0,16777215),math.random(0,16777215))
    local message=table.concat({"S",job.scope,data.id,job.ask and "1" or "0",class,totals},"|")
    if read(member(C_ChatInfo,"SendAddonMessage"),PREFIX,message,CHANNEL)==SUCCESS then
        lastSent=at
        if sharing then data.sharedAt=serverTime() or data.sharedAt end
    elseif job.tries<MAX_RETRIES then
        job.tries,job.due=job.tries+1,at+RETRY_WAIT
        pending=job
        arm()
    end
end

function arm()
    if not pending or timer and timer.due<=pending.due then return end
    local after,at=member(C_Timer,"After"),clock()
    if type(after)~="function" or not at then return end
    local ticket={due=pending.due}
    timer=ticket
    local ok=pcall(after,math.max(0,ticket.due-at),function()
        if timer~=ticket then return end
        timer=nil
        P.Signals.try(flush)
    end)
    if not ok then timer=nil end
end

-- One send waits at a time: a later request merges its question into it, never closer than SPACING to the last one.
local function queue(key,ask,delay)
    local at=clock()
    if not allowed or not registered or not at then return end
    local due=at+delay
    if lastSent then due=math.max(due,lastSent+SPACING) end
    if not pending or pending.scope~=key then
        pending={scope=key,ask=ask,due=due,tries=0}
    else
        pending.ask=pending.ask or ask
        -- A retry keeps its wait.
        if pending.tries==0 then pending.due=math.min(pending.due,due) end
    end
    arm()
end

local function between(low,high) return low+math.random()*(high-low) end

function LB.sharing()
    return P.db.guildLeaderboard~=false
end

-- guildChanged is frequent: this acts only for a scope not announced yet, or a send that can go on.
function LB.contextChanged()
    if not db then return end
    local key,canSend,status=G.scope()
    if pending and (status=="no_guild" or key and key~=pending.scope) then pending,timer=nil,nil end
    if shown~=(key or status) then
        shown=key or status
        changed()
    end
    if not canSend then return end
    if allowed and not announced[key] then
        announced[key]=true
        if LB.sharing() or removalDue(db[key]) then queue(key,true,between(FIRST_MIN,FIRST_MAX)) end
    end
    -- Also with nothing new to queue: a question may wait for this scope.
    arm()
end

-- A new Guild Blacklist name of yours.
function LB.added(scope)
    if not db then return end
    local data=scopeData(scope)
    data.added=math.min(data.added+1,MAX_TOTAL)
    changed()
end

function LB.status()
    if not db then return "unavailable" end
    local key,_,status=G.scope()
    if key then return "ready" end
    return status=="no_guild" and "no_guild" or "unavailable"
end

-- The current guild's lines for one ranking: {name,class,place,own}. Totals stay here.
function LB.board(index)
    local list={}
    local key=db and RANKINGS[index] and G.scope()
    if not key then return list end
    local data,now,own=db[key],serverTime(),A.currentCharacterName()
    local ownKey=own and N.Key(own)
    if data and now then
        for id,row in pairs(data.rows) do
            if now-row.at<KEEP and id~=data.id and N.Key(row.name)~=ownKey and row.totals[index]>0 then
                list[#list+1]={name=row.name,class=row.class,total=row.totals[index]}
            end
        end
    end
    if own and LB.sharing() then
        local class=A.unitReader.class("player")
        local ok,totals=P.Signals.try(ownTotals,data)
        if ok and totals and G.classes[class] and totals[index]>0 then
            list[#list+1]={name=own,class=class,own=true,total=totals[index]}
        end
    end
    table.sort(list,function(a,b)
        if a.total~=b.total then return a.total>b.total end
        local left,right=N.Key(a.name),N.Key(b.name)
        if left~=right then return left<right end
        return a.name<b.name
    end)
    local place,previous
    for i,row in ipairs(list) do
        if row.total~=previous then place,previous=i,row.total end
        row.place,row.total=place,nil
    end
    return list
end

function LB.setSharing(on)
    on=on==true
    P.db.guildLeaderboard=on
    if on and P.db.leaderboardNoticeSeen then allowed=true end
    local key=db and G.scope()
    if key then
        if on then
            if allowed then announced[key]=true; queue(key,true,0) end
        elseif removalDue(db[key]) then
            queue(key,false,0)
        else
            pending=nil
        end
    end
    changed()
    return true
end

-- The one-time window was answered; share false turns sharing off first, so no total ever leaves.
function LB.consent(share)
    if share~=true then LB.setSharing(false) end
    P.db.leaderboardNoticeSeen=true
    allowed=true
    LB.contextChanged()
end

-- The page opened.
function LB.ask()
    local key=db and G.scope()
    if key then queue(key,true,0) end
end

-- At least four numbers in range; a later version may send more.
local function readTotals(list)
    local totals,size={},0
    for item in (list..","):gmatch("([^,]*),") do
        local value=item:match("^%d+$") and tonumber(item)
        if not value or value>MAX_TOTAL then return end
        size=size+1
        if size<=4 then totals[size]=value end
    end
    if size>=4 then return totals end
end

local function receive(prefix,message,channel,sender)
    if not readable(prefix) or prefix~=PREFIX or not readable(channel) or channel~=CHANNEL or not readable(message)
        or type(message)~="string" or #message>MAX_PACKET or not readable(sender) then return end
    local key,id,ask,class,list=message:match("^S|([^|]+)|([^|]+)|([01])|(%u+)|([^|]*)$")
    if not key or not validId(id) or not G.classes[class] then return end
    local totals
    if list~="" then
        totals=readTotals(list)
        if not totals then return end
    end
    if key~=G.scope() then return end
    local name=A.playerEvidence.chatName(sender)
    if not validName(name) then return end
    local data,own,folded=db[key],A.currentCharacterName(),N.Key(name)
    if data and id==data.id or own and N.Key(own)==folded then return end
    local now=serverTime()
    if not now then return end
    local updated=totals~=nil
    for other,row in pairs(data and data.rows or {}) do
        if other==id or N.Key(row.name)==folded then
            data.rows[other]=nil
            updated=true
        end
    end
    if totals then
        data=scopeData(key)
        data.rows[id]={name=name,class=class,at=now,totals=totals}
        trimRows(data.rows)
    end
    if ask=="1" and LB.sharing() then queue(key,false,between(ANSWER_MIN,ANSWER_MAX)) end
    if updated then changed() end
end

function LB.install()
    if installed then return end
    installed=true
    -- Without a started Guild Blacklist there is never a guild scope.
    if not G.started() then return end
    WhowhoLeaderboardDB,db=open(WhowhoLeaderboardDB)
    if not db then return end
    allowed=P.db.leaderboardNoticeSeen==true
    local result=read(member(C_ChatInfo,"RegisterAddonMessagePrefix"),PREFIX)
    local frame=(result==SUCCESS or result==DUPLICATE_PREFIX) and read(CreateFrame,"Frame")
    if frame and read(frame.RegisterEvent,frame,"CHAT_MSG_ADDON")==true then
        registered=true
        -- A peer's bad message repeats, so the receive backs off.
        local guarded=P.Signals.guard(receive)
        frame:SetScript("OnEvent",function(_,_,...) guarded(...) end)
    end
    LB.contextChanged()
end
