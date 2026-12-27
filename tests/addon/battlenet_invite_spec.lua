-- Inviting a Battle.net friend: refusals and their order, the fresh read at the click, the shared busy guard. Simulated client.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function eq(a,b,msg) check(a==b,msg.." (got "..tostring(a)..", want "..tostring(b)..")") end

local p,s,e,A,invite,friend,record
local client

local function game(extra)
    local info={isOnline=true,clientProgram="WoW",wowProjectID=30,isInCurrentRegion=true,characterName="Veyra Ashfall",
        playerGuid="Player-1-AB",gameAccountID=7,factionName="Alliance"}
    for key,value in pairs(extra or {}) do info[key]=value end
    return info
end

local function start()
    p,s,e=H.fresh(root,{},{484,800},{db=nil,region=3,time=100})
    A=p.manual; invite=A.invite
    client={game=game(),connected=true,canInvite=true,combat=false,faction="Alliance",target=nil,sent={},named={}}
    e.WOW_PROJECT_ID=30; e.RAID_CLASS_COLORS={}
    e.BNConnected=function() return client.connected end
    e.BNGetNumFriends=function() return 1 end
    e.C_BattleNet={
        IsBattleNetFriendsListEnabled=function() return true end,
        GetFriendNumGameAccounts=function() return client.game and 1 or 0 end,
        GetFriendGameAccountInfo=function() return client.game end,
        GetFriendAccountInfo=function() return {battleTag="Vey#1234"} end,
        InviteFriend=function(id)
            client.sent[#client.sent+1]=id
            if client.during then client.during() end
        end,
    }
    e.InCombatLockdown=function() return client.combat end
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return client.grouped and 1 or 0 end
    local function who(unit)
        if unit=="player" then return {name="Current Character",guid="Player-1-ME"} end
        if unit=="target" then return client.target end
        if unit=="party1" then return client.grouped end
    end
    e.UnitExists=function(unit) return who(unit)~=nil end
    e.UnitIsPlayer=function(unit) return who(unit)~=nil end
    e.GetUnitName=function(unit) return who(unit) and who(unit).name end
    e.UnitGUID=function(unit) return who(unit) and who(unit).guid end
    e.UnitFactionGroup=function() return client.faction end
    e.UnitInParty=function() return false end
    e.UnitInRaid=function() return nil end
    e.C_PartyInfo={CanInvite=function() return client.canInvite end,InviteUnit=function(name)
        client.named[#client.named+1]=name
        if client.during then client.during() end
    end}
    s:event("ADDON_LOADED","WhoWho"); s:event("PLAYER_LOGIN")
    record=assert(A.save(nil,"friend","Ari North",""))
    friend=assert(A.battleNet.friends()[1])
end

local function dump(value)
    if type(value)~="table" then return type(value)..":"..tostring(value) end
    local keys={}
    for key in pairs(value) do keys[#keys+1]=key end
    table.sort(keys,function(a,b) return tostring(a)<tostring(b) end)
    local out={}
    for _,key in ipairs(keys) do out[#out+1]=tostring(key).."="..dump(value[key]) end
    return "{"..table.concat(out,",").."}"
end
local function saved()
    return dump({e.WhowhoPreviewDB,e.WhowhoAddressBookDB,e.WhowhoEncounterDB,e.WhowhoGuildBlacklistDB,e.WhowhoAchievementDB,e.WhowhoGroupDB})
end

local function issue() return invite.friendIssue(friend,invite.context()) end
local function refused(text,msg)
    local sent,message=invite.requestFriend(friend)
    check(sent==nil,msg..": refused")
    eq(message,text,msg)
    eq(#client.sent,0,msg..": nothing sent")
end
local function allowed(msg,id)
    eq(issue(),nil,msg..": no issue")
    local sent,message=invite.requestFriend(friend)
    check(sent==true,msg..": sent ("..tostring(message)..")")
    eq(message,p.L("Invitation requested for %s.","Veyra Ashfall"),msg..": message")
    eq(#client.sent,1,msg..": one call")
    eq(client.sent[1],id or 7,msg..": account id")
end

start()
local before=saved()
allowed("a friend")
eq(#client.named,0,"InviteUnit is not used")
eq(saved(),before,"nothing saved")

local CHANGED="Invitation context changed. Try again."
local UNAVAILABLE="Group invitations are unavailable."
local function grouped(guid,name) client.grouped={name=name or "Veyra Ashfall",guid=guid or "Player-1-AB"} end

-- Each refusal, alone.
local cases={
    {"combat",function() client.combat=true end,"Invitations require a readable region outside combat."},
    {"cannot invite",function() client.canInvite=false end,"You cannot invite anyone right now."},
    {"own character",function() client.game=game({characterName="current character"}); friend=A.battleNet.friends()[1] end,
        "You cannot invite your own character."},
    {"in the group",function() grouped() end,"This player is already in your group."},
    {"in the group, friend without GUID",function() grouped(); friend.guid=nil end,"This player is already in your group."},
    {"other faction",function() client.game.factionName="Horde"; friend.faction="Horde" end,"This player is in the other faction."},
    {"no InviteFriend",function() e.C_BattleNet.InviteFriend=nil end,UNAVAILABLE},
    {"no reader",function() A.battleNet=nil end,UNAVAILABLE},
}
for _,case in ipairs(cases) do
    start(); case[2]()
    local untouched=saved()
    eq(issue(),case[3],case[1]..": issue")
    refused(case[3],case[1])
    eq(#client.named,0,case[1]..": no InviteUnit")
    eq(saved(),untouched,case[1]..": nothing saved")
end

-- Not the group member, so invitable.
start(); grouped("Player-1-ZZ"); allowed("same name, other GUID")
start(); grouped("Player-1-AB","Doran Vale"); allowed("another player grouped")
start(); client.target={name="Veyra Ashfall",guid="Player-1-AB"}; allowed("targeted, not grouped")

-- An unreadable faction on either side does not block.
start(); client.faction=s.secret; client.game.factionName="Horde"; friend.faction="Horde"; allowed("own faction unreadable")
start(); client.game.factionName=s.secret; friend=A.battleNet.friends()[1]; allowed("friend faction unreadable")
start(); client.faction="Horde"; client.game.factionName="Horde"; friend.faction="Horde"; allowed("both Horde")

-- A context that no longer matches.
for label,change in pairs({revision=function() invite.invalidate() end,region=function() A.region=1 end,store=function() A.store={} end}) do
    start()
    local context=invite.context()
    change()
    eq(invite.friendIssue(friend,context),CHANGED,"changed "..label)
end

-- Order: each reason wins over every later one.
start()
client.game=game({characterName="Current Character",factionName="Horde"}); friend=A.battleNet.friends()[1]
grouped("Player-1-AB","Current Character")
local context=invite.context()
invite.invalidate()
context.issue="X"
eq(invite.friendIssue(friend,context),"X","context issue first")
context.issue=nil
eq(invite.friendIssue(friend,context),CHANGED,"then changed context")
context=invite.context()
context.units["Current Character"]={guid="Player-1-AB",grouped=true}
eq(invite.friendIssue(friend,context),"You cannot invite your own character.","then self")
context.self="Other Person"
eq(invite.friendIssue(friend,context),"This player is already in your group.","then group")
context.units={}
eq(invite.friendIssue(friend,context),"This player is in the other faction.","then faction")

-- Between paint and click.
start(); client.game.gameAccountID=9; refused(CHANGED,"the account id changed")
start(); client.game.characterName="Doran Vale"; refused(CHANGED,"changed character")
start(); client.game.playerGuid="Player-1-CD"; refused(CHANGED,"same name, other GUID now")
start(); client.game.isOnline=false; refused(CHANGED,"went offline")
start(); client.game=nil; refused(CHANGED,"gone")
start(); client.connected=false; refused(CHANGED,"Battle.net lost")
start(); client.game.factionName="Horde"; refused("This player is in the other faction.","faction read at the click")
start(); friend.gameAccountID=9; client.game.gameAccountID=9; allowed("the fresh id",9)
start(); client.game.playerGuid=nil; allowed("GUID now unreadable")
start(); friend.guid=nil; allowed("GUID only now readable")
start(); friend.guid=nil; grouped(); refused("This player is already in your group.","fresh GUID, grouped")

-- The context moves during the fresh read.
for label,change in pairs({revision=function() invite.invalidate() end,combat=function() client.combat=true end}) do
    start()
    local read=e.C_BattleNet.GetFriendGameAccountInfo
    e.C_BattleNet.GetFriendGameAccountInfo=function(i,n) change(); return read(i,n) end
    refused(CHANGED,label.." during the read")
end

-- The client's own comparison at the click.
start(); e.strcmputf8i=function() return 0 end; refused("You cannot invite your own character.","client says self")
start(); e.strcmputf8i=function() return s.secret end; refused("Your character's name is unavailable.","hidden comparison")

-- A throwing call reports to the click and releases the guard.
start()
client.during=function() error("boom") end
local sent,message=invite.requestFriend(friend)
check(sent==nil,"throwing InviteFriend")
eq(message,"The client could not request the invitation.","throwing InviteFriend message")
client.during=nil; client.sent={}
allowed("after a throwing call")

-- A throw outside the client call is reported, and releases the guard too.
start()
local reports=0
s.errorHandler=function() reports=reports+1 end
local friends=A.battleNet.friends
A.battleNet.friends=function() error("boom") end
refused("The client could not request the invitation.","throwing reader")
eq(reports,1,"reported once")
A.battleNet.friends=friends
allowed("after a reported throw")

-- No request inside a request, in all directions.
local BUSY="An invitation request is in progress."
local calls={saved=function() return invite.request(record) end,battleNet=function() return invite.requestFriend(friend) end}
for outer,first in pairs(calls) do
    for inner,second in pairs(calls) do
        start()
        local nested
        client.during=function() client.during=nil; nested={second()} end
        check(first()==true,outer.." sends")
        check(nested and nested[1]==nil,inner.." inside "..outer..": refused")
        eq(nested[2],BUSY,inner.." inside "..outer)
        eq(#client.sent+#client.named,1,inner.." inside "..outer..": one call")
        check(second()==true,inner.." after "..outer)
    end
end

check(s.forbiddenCalls==0,"no forbidden native calls")
print(("RESULT battlenet_invite %d checks passed"):format(count))
