-- Leaderboard messages between simulated clients: pacing, retries, interruptions and what is refused.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/leaderboard_support.lua")(root)
local check,sent,board,line,receive=T.check,T.sent,T.board,T.line,T.receive

-- A login fills both sides, and both see the same order.
do
    local b=T.bus()
    local a=b:member("Alma First")
    local z=b:member("Zora Second",{class="ROGUE"})
    T.friends(a,2); T.friends(z,3)
    local heard=0
    a.p.Signals.on("leaderboardChanged",function() heard=heard+1 end)
    b:advance(21)
    check(board(a)=="Zora Second:1, Alma First:2" and board(z)==board(a),"same order on both: "..board(a).." / "..board(z))
    check(a.lb.board(1)[1].class=="ROGUE","the sender's class")
    check(heard>0,"leaderboardChanged tells the page")
end

-- A question during the wait is answered when it ends, not earlier; two requests make one message.
do
    local b=T.bus()
    local a=b:member("Early Bird")
    T.friends(a,1)
    b:advance(30)
    local first=sent(b,a)[1]
    local late=b:member("Late Comer")
    b:advance(30)
    check(#sent(b,late)==1,"setup: the newcomer asked")
    a.lb.ask()
    b:advance(first.time+120-b.time-0.01)
    check(#sent(b,a)==1,"nothing before 120 seconds")
    b:advance(0.02)
    local second=sent(b,a)[2]
    check(second and second.time-first.time>=120 and second.time-first.time<120.01,"the answer goes at 120 seconds")
    check(second.ask=="1","the page's question is merged into the answer")
    check(board(late)=="Early Bird:1","the newcomer has the line")
    b:advance(600)
    check(#sent(b,a)==2,"and nothing follows")
end

-- A lone answer carries ask 0, 1 to 15 seconds after the question, both edges.
for _,case in ipairs({{0,1},{T.LONGEST,15}}) do
    local roll,wait=case[1],case[2]
    local b=T.bus()
    local a=b:member("Calm Player")
    b:advance(200)
    a.roll=roll
    local mark,start=#b.lb,b.time
    receive(a,"Some Peer",line("0123456789ab","1,0,0,0","1"))
    b:advance(wait-0.01)
    check(#sent(b,a,mark)==0,"no answer before "..wait.." seconds")
    b:advance(0.02)
    local answer=sent(b,a,mark)[1]
    check(answer and answer.ask=="0" and math.abs(answer.time-start-wait)<0.001,"the answer at "..wait.." seconds")
end

-- The page asks first, then a guildmate does: the one message keeps the question.
do
    local b=T.bus()
    local a=b:member("Asking Player")
    b:advance(30)
    a.lb.ask()
    receive(a,"Some Peer",line("0123456789ab","1,0,0,0","1"))
    b:advance(200)
    local messages=sent(b,a)
    check(#messages==2 and messages[2].ask=="1","one message, still asking: "..#messages)
end

-- Sharing off: a question asked while the first ready scope is locked down goes when the lockdown ends.
do
    local b=T.bus()
    local a=b:member("Locked Asker",{prefs={guildLeaderboard=false}})
    a.locked=true
    a.s:event("ADDON_RESTRICTION_STATE_CHANGED",5,2)
    T.guildEvent(a,202)
    b:advance(30)
    a.lb.ask()
    b:advance(30)
    check(#sent(b,a)==0,"nothing during the lockdown")
    a.locked=false
    a.s:event("ADDON_RESTRICTION_STATE_CHANGED",5,0)
    b:advance(1)
    local messages=sent(b,a)
    check(#messages==1 and messages[1].ask=="1" and messages[1].totals=="" and messages[1].scope=="3:202","the question goes: "..#messages)
end

-- Forty clients logging in and opening the page: one message per 120 s each.
do
    local b=T.bus()
    local all={}
    for index=1,40 do all[index]=b:member("Member "..T.letters(index),{roll=(index-1)/40}); b:advance(3) end
    for step=1,12 do
        for index=step,40,7 do all[index].lb.ask() end
        b:advance(50)
    end
    local total=0
    for _,c in ipairs(all) do
        local last
        for _,message in ipairs(sent(b,c)) do
            total=total+1
            check(not last or message.time-last>=120,"two messages "..(message.time-(last or 0)).." s apart")
            last=message.time
        end
    end
    check(total>80,"fixture: the clients did talk, "..total)
    check(#all[1].lb.board(4)==40,"every line arrived: "..#all[1].lb.board(4))
    check(#b.reports==0,"no report: "..table.concat(b.reports," / "))
end

-- A refused send is tried twice more, 30 s apart, then waits for the next question.
do
    local b=T.bus()
    local a=b:member("Slow Sender")
    a.lbResult=3
    b:advance(300)
    local tries=sent(b,a)
    check(#tries==3,"three tries in all: "..#tries)
    check(tries[2].time-tries[1].time>=30 and tries[2].time-tries[1].time<30.01 and tries[3].time-tries[2].time>=30,"30 s apart")
    check(a.e.WhowhoLeaderboardDB.scopes["3:101"].sharedAt==nil,"a refused message was not shared")
    local mark=#b.lb
    a.lbResult=nil
    a.lb.ask(); b:advance(5)
    check(#sent(b,a,mark)==1,"the next page opening sends")
    check(a.e.WhowhoLeaderboardDB.scopes["3:101"].sharedAt~=nil,"and records it")
end

-- A question cannot pull a retry earlier.
do
    local b=T.bus()
    local a=b:member("Retry Player")
    a.lbResult=8
    b:advance(21)
    a.lb.ask(); b:advance(5)
    check(#sent(b,a)==1,"the retry keeps its 30 s")
end

-- Lockdown and loading screen: the waiting message goes once the scope is ready again.
for _,case in ipairs({
    {"lockdown",function(c) c.locked=true; c.s:event("ADDON_RESTRICTION_STATE_CHANGED",5,2) end,
        function(c) c.locked=false; c.s:event("ADDON_RESTRICTION_STATE_CHANGED",5,0) end},
    {"loading screen",function(c) c.s:event("PLAYER_LEAVING_WORLD") end,function(c) c.s:event("PLAYER_ENTERING_WORLD",false,false) end},
}) do
    local b=T.bus()
    local a=b:member("Busy Player")
    b:advance(2)
    case[2](a)
    b:advance(60)
    check(#sent(b,a)==0,case[1]..": nothing is sent")
    case[3](a)
    b:advance(1)
    check(#sent(b,a)==1,case[1]..": the message goes when ready")
    b:advance(300)
    check(#sent(b,a)==1 and #b.reports==0,case[1]..": once")
end

-- A guild change drops the waiting message; the new guild is announced under its own id.
do
    local b=T.bus()
    local a=b:member("Moving Player")
    b:advance(30)
    a.lb.ask() -- waits for the 120 s
    b:advance(1)
    T.guildEvent(a,202)
    b:advance(400)
    local messages=sent(b,a)
    check(#messages==2 and messages[2].scope=="3:202","only the new guild's announcement: "..#messages)
    check(messages[2].id~=messages[1].id,"another id in another guild")
    T.guildEvent(a,false)
    a.lb.ask(); b:advance(400)
    check(#sent(b,a)==2 and a.lb.status()=="no_guild" and #a.lb.board(1)==0,"no guild: nothing is sent or listed")
    check(#b.reports==0,"no report: "..table.concat(b.reports," / "))
end

-- What is refused drops the whole message.
do
    local b=T.bus()
    local a=b:member("Strict Reader",{seen=false})
    local good="0123456789ab"
    local bad={
        line(good,"1,1,1,1","2"),line(good,"1,1,1,1","0","DEATHKNIGHT"),line(good,"1,1,1,1","0","MAGE","3:999"),
        line("0123456","1,1,1,1"),line("0123456789abcdef0","1,1,1,1"),line("0123456789xy","1,1,1,1"),
        line(good,"1,1,1"),line(good,"1,1,1,100000"),line(good,"1,1,1,1,100000"),line(good,"1,1,,1"),line(good,"1,1,1,-1"),
        line(good,"1,1,1,1").."|",line(good,"1,1,1,1"..string.rep(",1",110)),"Q|3:101|1.2",
    }
    for index,message in ipairs(bad) do
        receive(a,"Some Peer",message)
        check(board(a)=="","bad message "..index.." is refused: "..message)
    end
    local valid=line(good,"1,2,3,4")
    receive(a,"Some Peer",valid,"PARTY")
    receive(a,"Some Peer",valid,"GUILD","OtherPrefix")
    receive(a,"Some",valid)
    receive(a,"Some-Peer",valid) -- the link spelling needs the Forever name API
    receive(a,a.s.secret,valid)
    receive(a,"Some Peer",a.s.secret)
    receive(a,"Strict Reader",valid)
    receive(a,"Some Peer-SomeRealm",valid)
    receive(a,"Some Peer|x",valid)
    check(board(a)=="","wrong channel, prefix, sender or your own name is refused: "..board(a))
    local scopes=a.e.WhowhoLeaderboardDB.scopes
    check(scopes["3:999"]==nil,"another guild's list is never written")
    check(scopes["3:101"]==nil,"a refused line is never saved, not even under your own name")
    receive(a,"Some Peer",line(good,"1,2,3,4,5"))
    check(board(a)=="Some Peer:1" and board(a,4):find("Some Peer:1",1,true),"a fifth number is ignored: "..board(a,4))
    receive(a,"Other Peer",line("0123456789abcdef","1,0,0,0"))
    receive(a,"Small Peer",line("01234567","1,0,0,0"))
    check(#a.lb.board(1)==3,"ids of 8 to 16 digits")
    a.e.RegionalUniqueNamesEnabled=function() return true end
    a.e.C_NameUtil={ReplaceSurnameSeparatorWithLinkSeparator=function(name) return (name:gsub(" ","-")) end}
    receive(a,"Link-Sender",line("abcdefabcdef","9,0,0,0"))
    check(board(a):find("Link Sender:1",1,true),"the link spelling is read: "..board(a))
    receive(a,"Some Peer",line(good,""))
    check(not board(a):find("Some Peer",1,true),"an empty total list removes the line")
    check(#b.reports==0,"no report: "..table.concat(b.reports," / "))
end

-- One line per account and per name; your own id is ignored.
do
    local b=T.bus()
    local a=b:member("Page Reader",{seen=false})
    receive(a,"Main Char",line("aaaaaaaaaaaa","3,0,0,0"))
    receive(a,"Alt Char",line("aaaaaaaaaaaa","3,0,0,0"))
    check(board(a)=="Alt Char:1","a second character replaces the line: "..board(a))
    receive(a,"alt Char",line("bbbbbbbbbbbb","4,0,0,0"))
    check(board(a)=="alt Char:1","a new id replaces the older line of that name: "..board(a))
    receive(a,"Alt Char",line("cccccccccccc",""))
    check(board(a)=="","a removal drops the sender's line under another id")
    a.p.GuildLeaderboard.consent(true)
    b:advance(21)
    local own=sent(b,a)[1].id
    receive(a,"Copy Cat",line(own,"9,9,9,9"))
    check(not board(a):find("Copy Cat",1,true),"your own id is ignored")
end

check(T.H.forbiddenCalls==0,"no forbidden native call")
print(("RESULT leaderboard-messages %d passed"):format(T.count()))
