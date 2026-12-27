-- Battle.net friends reader: availability, filtering, row fields, privacy and the once-per-frame change call. Simulated client data.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local p,s,e=H.fresh(root,{},{484,800},{db=nil,region=3,time=100})
local bn=p.manual.battleNet
local client

local function game(name,guid,id,extra)
    local info={isOnline=true,clientProgram="WoW",wowProjectID=30,isInCurrentRegion=true,characterName=name,
        playerGuid=guid,gameAccountID=id,classFilename="MAGE",characterLevel=20,areaName="Westfall",factionName="Alliance"}
    for key,value in pairs(extra or {}) do info[key]=value end
    return info
end
-- One friend per argument: {tag=, account={extra fields}, game, game, ...}.
local function world(...)
    client={friends={...},enabled=true,connected=true}
    e.WOW_PROJECT_ID=30
    e.RAID_CLASS_COLORS={MAGE={},WARRIOR={}}
    e.BNConnected=function() return client.connected end
    e.BNGetNumFriends=function() return #client.friends,99 end
    e.C_BattleNet={
        IsBattleNetFriendsListEnabled=function() return client.enabled end,
        GetFriendNumGameAccounts=function(i) return #client.friends[i] end,
        GetFriendGameAccountInfo=function(i,n) return client.friends[i][n] end,
        GetFriendAccountInfo=function(i)
            local friend=client.friends[i]
            local info={battleTag=friend.tag}
            for key,value in pairs(friend.account or {}) do info[key]=value end
            return info
        end,
    }
end
local function one(extra,account,tag)
    world({tag=tag or "Vey#1234",account=account,game("Veyra Ashfall","Player-1-AB",7,extra)})
end
local function rows() local out=bn.friends(); check(out~=nil,"the reader is available"); return out end
local function only() local out=rows(); check(#out==1,"one row, got "..#out); return out[1] end
local function names()
    local out={}
    for _,row in ipairs(rows()) do out[#out+1]=row.name end
    table.sort(out)
    return table.concat(out,",")
end

-- A full row.
one()
local row=only()
check(bn.available()==true,"available")
check(row.name=="Veyra Ashfall" and row.guid=="Player-1-AB" and row.class=="MAGE" and row.level==20 and row.zone=="Westfall"
    and row.faction=="Alliance" and row.battleTag=="Vey#1234" and row.status=="online" and row.gameAccountID==7,"every field")

-- Unavailable.
local function unavailable(msg)
    check(bn.available()==false,msg..": available")
    check(bn.friends()==nil,msg..": friends")
end
one(); client.enabled=false; unavailable("feature off")
one(); client.enabled=s.secret; unavailable("hidden feature flag")
one(); client.connected=false; unavailable("disconnected")
one(); client.connected=s.secret; unavailable("hidden connection")
one(); e.C_BattleNet=nil; unavailable("no API table")
one(); e.BNConnected=nil; unavailable("no BNConnected")
one(); e.BNGetNumFriends=nil; unavailable("no BNGetNumFriends")
for _,name in ipairs({"IsBattleNetFriendsListEnabled","GetFriendNumGameAccounts","GetFriendGameAccountInfo","GetFriendAccountInfo"}) do
    one(); e.C_BattleNet[name]=nil; unavailable("no "..name)
end
one(); e.C_BattleNet.IsBattleNetFriendsListEnabled=function() error("boom") end; unavailable("throwing feature flag")
one(); e.BNConnected=function() error("boom") end; unavailable("throwing connection")

-- Throwing reads and odd counts skip what they cannot read.
one(); e.C_BattleNet.GetFriendGameAccountInfo=function() error("boom") end
check(#rows()==0,"throwing game read")
one(); e.C_BattleNet.GetFriendAccountInfo=function() error("boom") end
check(only().battleTag==nil,"throwing account read keeps the row")
world({game("Veyra Ashfall","Player-1-AB",7)},{game("Doran Vale","Player-1-CD",8)})
local getGame=e.C_BattleNet.GetFriendGameAccountInfo
e.C_BattleNet.GetFriendGameAccountInfo=function(i,n) if i==1 then error("boom") end; return getGame(i,n) end
check(names()=="Doran Vale","a bad entry does not end the list")
one(); client.friends[1][1]=s.secret
check(#rows()==0,"hidden game entry")
for _,bad in ipairs({s.secret,math.huge,-1,1.5,0/0,"2",false}) do
    one(); e.BNGetNumFriends=function() return bad end
    check(#rows()==0,"friend count "..tostring(bad))
    one(); e.C_BattleNet.GetFriendNumGameAccounts=function() return bad end
    check(#rows()==0,"account count "..tostring(bad))
end

-- Filters.
for label,extra in pairs({offline={isOnline=false},["other program"]={clientProgram="Hero"},["other project"]={wowProjectID=1},
    ["other region"]={isInCurrentRegion=false},["one-part name"]={characterName="Veyra"},["no account id"]={gameAccountID="7"}}) do
    one(extra); check(#rows()==0,label)
end
for _,key in ipairs({"isOnline","clientProgram","wowProjectID","isInCurrentRegion","characterName","gameAccountID"}) do
    one({[key]=s.secret}); check(#rows()==0,"hidden "..key)
end
for label,project in pairs({missing=false,hidden=s.secret}) do
    one(); e.WOW_PROJECT_ID=project or nil
    client.friends[1][1].wowProjectID=nil
    check(#rows()==0,label.." WOW_PROJECT_ID")
end

-- Optional fields: hidden or malformed reads as absent, the row stays.
for key,field in pairs({playerGuid="guid",classFilename="class",characterLevel="level",areaName="zone",factionName="faction"}) do
    one({[key]=s.secret}); check(only()[field]==nil,"hidden "..key)
end
for _,guid in ipairs({"Creature-1-AB","Player-x",7}) do
    one({playerGuid=guid}); check(only().guid==nil,"malformed guid "..tostring(guid))
end
one(); client.friends[1][1].playerGuid=nil
check(only().guid==nil,"missing guid")
one({classFilename="BARD"}); check(only().class==nil,"unknown class")
for _,level in ipairs({0,1.5,math.huge,"20"}) do one({characterLevel=level}); check(only().level==nil,"level "..tostring(level)) end
one({areaName=""}); check(only().zone==nil,"empty zone")
one({factionName="Neutral"}); check(only().faction==nil,"unknown faction")
one(); client.friends[1].tag=nil; check(only().battleTag==nil,"no battleTag")
one(nil,nil,""); check(only().battleTag==nil,"empty battleTag")
one(nil,nil,s.secret); check(only().battleTag==nil,"hidden battleTag")

-- Status.
for _,case in ipairs({
    {{},{},"online"},{{},{isAFK=true},"away"},{{isGameAFK=true},{},"away"},{{},{isDND=true},"busy"},{{isGameBusy=true},{},"busy"},
    {{isGameBusy=true},{isAFK=true},"away"},{{isGameAFK=true},{isDND=true},"away"},
    {{isGameAFK=s.secret},{},"online"},{{isGameBusy=s.secret},{},"online"},{{},{isAFK=s.secret},"online"},{{},{isDND=s.secret},"online"},
}) do
    one(case[1],case[2]); check(only().status==case[3],"status "..case[3])
end

-- Several characters and duplicates.
world({tag="Vey#1",game("Veyra Ashfall","Player-1-AB",7),game("Doran Vale","Player-1-CD",8)})
check(names()=="Doran Vale,Veyra Ashfall","two characters of one friend")
local tagged={tag="Vey#1",game("Veyra Ashfall","Player-1-AB",7)}
local titled={game("Veyra Ashfall","Player-1-AB",9)}
for _,order in ipairs({{tagged,titled},{titled,tagged}}) do
    world(order[1],order[2])
    local kept=only()
    check(kept.battleTag=="Vey#1" and kept.gameAccountID==7,"the duplicate with a battleTag wins")
end
world({game("Veyra Ashfall",nil,7)},{game("Veyra Ashfall",nil,9)})
check(#rows()==2,"rows without a guid are not merged")

-- Real names and notes are never read.
local touched={}
local function trap(info)
    return setmetatable(info,{__index=function(_,key)
        if key=="accountName" or key=="note" then touched[#touched+1]=key; error("private field") end
    end})
end
one(); client.friends[1][1]=trap(client.friends[1][1])
e.C_BattleNet.GetFriendAccountInfo=function() return trap({battleTag="Vey#1"}) end
e.C_BattleNet.SearchFriends=function() touched[#touched+1]="SearchFriends" end
check(only().battleTag=="Vey#1" and #touched==0,"accountName and note stay unread")

-- Events: one call on the next frame.
local calls,during=0,nil
local registered=#s.nodes
bn.install(function()
    calls=calls+1
    if during then local act=during; during=nil; act() end
end)
check(#s.nodes==registered+1,"one frame")
local frame=s.nodes[#s.nodes]
local function idle() return frame.scripts.OnUpdate==nil end
local function nextFrame() if frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame,.02) end end
check(idle() and calls==0,"nothing without an event")
for _,event in ipairs({"BN_FRIEND_INFO_CHANGED","BN_FRIEND_LIST_SIZE_CHANGED","BN_CONNECTED","BN_DISCONNECTED"}) do
    local before=calls
    s:event(event)
    check(calls==before and not idle(),event.." waits for the next frame")
    nextFrame()
    check(calls==before+1 and idle(),event.." calls once, then idles")
end
calls=0
for _=1,20 do s:event("BN_FRIEND_INFO_CHANGED") end
s:event("BN_CONNECTED")
nextFrame(); nextFrame()
check(calls==1,"a burst gives one call")

calls=0
during=function() s:event("BN_FRIEND_INFO_CHANGED") end
s:event("BN_FRIEND_INFO_CHANGED")
nextFrame()
check(calls==1 and not idle(),"an event during changed schedules another frame")
nextFrame()
check(calls==2 and idle(),"and it calls")

calls=0
during=function() error("boom") end
s:event("BN_FRIEND_INFO_CHANGED")
check(not pcall(nextFrame),"the error still raises")
check(idle(),"nothing stays pending after a throw")
s:event("BN_FRIEND_INFO_CHANGED")
nextFrame()
check(calls==2,"a later event calls again")

local second=0
bn.install(function() second=second+1 end)
check(#s.nodes==registered+1,"second install makes no frame")
calls=0
s:event("BN_FRIEND_INFO_CHANGED")
nextFrame()
check(calls==1 and second==0,"second install is ignored")

-- A repeating error backs off; an event during the wait is delivered once, after it.
-- Long after the throw above, so the guard starts from no failures.
local now=1000
p.Signals.setClock(function() return now end)
during=function() error("boom") end
s:event("BN_FRIEND_INFO_CHANGED"); check(not pcall(nextFrame),"first throw")
during=function() error("boom") end
s:event("BN_FRIEND_INFO_CHANGED"); check(not pcall(nextFrame),"second throw")
calls=0
s:event("BN_FRIEND_INFO_CHANGED")
nextFrame(); nextFrame()
check(calls==0 and not idle(),"no call during the wait, the event stays pending")
now=now+1
nextFrame(); nextFrame()
check(calls==1 and idle(),"one call after the wait, then idle")

check(s.forbiddenCalls==0,"no forbidden native calls")
print(("RESULT battlenet_friends %d checks passed"):format(count))
