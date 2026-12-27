-- Battle.net friends in Forever now: a read-only reader, nothing saved. Never reads a friend's real name or note.
local P=WhowhoPreview
local A=P.manual
local read,member=A.nativeRead.read,A.nativeRead.member
local B={}
A.battleNet=B

local needed={"GetFriendNumGameAccounts","GetFriendGameAccountInfo","GetFriendAccountInfo"}

function B.available()
    for _,name in ipairs(needed) do
        if type(member(C_BattleNet,name))~="function" then return false end
    end
    return type(BNGetNumFriends)=="function" and read(member(C_BattleNet,"IsBattleNetFriendsListEnabled"))==true
        and read(BNConnected)==true
end

-- A hidden, infinite or malformed count is no entries, so no loop can run away on it.
local function count(value)
    if type(value)=="number" and value>=0 and value<math.huge and value%1==0 then return value end
    return 0
end

local function text(value)
    if type(value)=="string" and value~="" then return value end
end

-- One game account as a row, or nil when it is not a readable character in Forever now.
local function character(info,account,project)
    local name,id=member(info,"characterName"),member(info,"gameAccountID")
    if member(info,"isOnline")~=true or member(info,"clientProgram")~="WoW" or member(info,"wowProjectID")~=project
        or member(info,"isInCurrentRegion")~=true or not P.CharacterName.IsComplete(name) or type(id)~="number" then return end
    local guid,class,level,faction=member(info,"playerGuid"),member(info,"classFilename"),member(info,"characterLevel"),member(info,"factionName")
    if not A.unitReader.playerGuid(guid) then guid=nil end
    if type(class)~="string" or not member(RAID_CLASS_COLORS,class) then class=nil end
    if type(level)~="number" or level<1 or level==math.huge or level%1~=0 then level=nil end
    if faction~="Alliance" and faction~="Horde" then faction=nil end
    -- Blizzard's order: away wins over busy.
    local status="online"
    if member(account,"isAFK")==true or member(info,"isGameAFK")==true then status="away"
    elseif member(account,"isDND")==true or member(info,"isGameBusy")==true then status="busy" end
    return {name=name, guid=guid, class=class, level=level, zone=text(member(info,"areaName")), faction=faction,
        battleTag=text(member(account,"battleTag")), status=status, gameAccountID=id}
end

-- One row per character, in no promised order; nil when Battle.net friends are not available.
function B.friends()
    if not B.available() then return end
    local rows,byGuid={},{}
    local project=WOW_PROJECT_ID
    -- Without a readable project id, nil would match an account that has none.
    if not A.nativeRead.readable(project) or type(project)~="number" then return rows end
    for i=1,count(read(BNGetNumFriends)) do
        local account=read(member(C_BattleNet,"GetFriendAccountInfo"),i)
        for n=1,count(read(member(C_BattleNet,"GetFriendNumGameAccounts"),i)) do
            local row=character(read(member(C_BattleNet,"GetFriendGameAccountInfo"),i,n),account,project)
            if row then
                -- A friend added by BattleTag and by character name shows the same character twice.
                local at=row.guid and byGuid[row.guid]
                if not at then
                    rows[#rows+1]=row
                    if row.guid then byGuid[row.guid]=#rows end
                elseif not rows[at].battleTag then rows[at]=row end
            end
        end
    end
    return rows
end

local frame
-- Calls changed on the frame after Battle.net events, once however many came.
function B.install(changed)
    if frame then return end
    frame=CreateFrame("Frame")
    local work,tick
    function tick()
        -- Cleared first: an event during changed, or a throw, leaves the next call free to be scheduled.
        frame:SetScript("OnUpdate",nil)
        work()
    end
    -- A call skipped by the back-off stays scheduled, or the last event of a burst would be lost.
    work=P.Signals.guard(changed,function() frame:SetScript("OnUpdate",tick) end)
    frame:SetScript("OnEvent",function() frame:SetScript("OnUpdate",tick) end)
    for _,event in ipairs({"BN_FRIEND_INFO_CHANGED","BN_FRIEND_LIST_SIZE_CHANGED","BN_CONNECTED","BN_DISCONNECTED"}) do
        read(frame.RegisterEvent,frame,event)
    end
end
