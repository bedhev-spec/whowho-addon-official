-- Nothing is sent before the player was told, and the switch takes the line back.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/leaderboard_support.lua")(root)
local check,sent,board=T.check,T.sent,T.board

local function totalsSent(b,c,from)
    local n=0
    for _,message in ipairs(sent(b,c,from)) do if message.totals~="" then n=n+1 end end
    return n
end

-- Window not seen: no total, no removal, no question. Others' lines are still saved.
do
    local b=T.bus()
    local quiet=b:member("Quiet One",{seen=false})
    local peer=b:member("Loud Peer")
    T.friends(peer,2)
    b:advance(25)
    quiet.lb.ask(); quiet.lb.setSharing(false); b:advance(300); quiet.lb.setSharing(true); b:advance(300)
    check(#sent(b,quiet)==0,"nothing is sent before the window is closed")
    check(board(quiet)=="Loud Peer:1","a guildmate's line is received and saved")
    check(quiet.p.db.leaderboardNoticeSeen==nil,"nothing marks the window as seen")
end

-- OK: the first message 10 to 20 seconds later, both edges.
for _,case in ipairs({{0,10},{T.LONGEST,20}}) do
    local roll,wait=case[1],case[2]
    local b=T.bus()
    local c=b:member("New Player",{seen=false,roll=roll})
    b:advance(100)
    local start=b.time
    c.lb.consent(true)
    check(c.p.db.leaderboardNoticeSeen==true,"the window is marked seen")
    b:advance(wait-0.01)
    check(#sent(b,c)==0,"not before "..wait.." seconds")
    b:advance(0.02)
    local messages=sent(b,c)
    check(#messages==1 and messages[1].ask=="1" and messages[1].totals~="","one message asking at "..wait.." seconds")
    check(math.abs(messages[1].time-start-wait)<0.001,"the wait is "..wait..": "..(messages[1].time-start))
    c.lb.contextChanged(); c.lb.contextChanged(); c.p.Signals.emit("guildChanged"); b:advance(200)
    check(#sent(b,c)==1,"a scope is announced once")
end

-- Settings: nothing this session; the next login sends if the switch is still on.
for _,stillOn in ipairs({true,false}) do
    local b=T.bus()
    local c=b:member("Later Player",{seen=false})
    c.lb.consent(false)
    b:advance(400); c.lb.ask(); b:advance(400)
    check(#sent(b,c)==0 and c.p.db.leaderboardNoticeSeen==true,"nothing in this session")
    if not stillOn then c.lb.setSharing(false) end
    check(#sent(b,c)==0,"switching off sends nothing when nothing was shared")
    c.online=false
    local again=b:member("Later Player",{prefs=c.e.WhowhoPreviewDB,board=c.e.WhowhoLeaderboardDB})
    b:advance(400)
    check(#sent(b,again)==(stillOn and 1 or 0),"the next login follows the switch: "..#sent(b,again))
end

-- Off before the first message went out: the question it carried goes too.
do
    local b=T.bus()
    local c=b:member("Quick Switcher")
    b:advance(2)
    c.lb.setSharing(false)
    b:advance(400)
    check(#sent(b,c)==0,"nothing is sent, not even your class")
end

-- The switch on after the window was seen is consent for this session.
do
    local b=T.bus()
    local c=b:member("Toggle Player",{seen=false})
    c.lb.consent(false)
    c.lb.setSharing(false); check(c.lb.setSharing(true)==true,"setSharing returns true")
    b:advance(1)
    check(#sent(b,c)==1 and totalsSent(b,c)==1,"the line goes out at once")
end

-- Switch off: the removal goes out, is repeated at each login for 30 days, then silence.
do
    local b=T.bus()
    local c=b:member("Leaving Player")
    local peer=b:member("Watching Peer")
    T.friends(c,1)
    b:advance(150)
    b:advance(150)
    check(board(peer)=="Leaving Player:1","setup: the peer lists you")
    local mark,start=#b.lb,b.time
    check(c.p.db.guildLeaderboard==true,"setup: on by default")
    c.lb.setSharing(false)
    check(c.p.db.guildLeaderboard==false and c.lb.sharing()==false,"the setting is saved")
    b:advance(1)
    local removal=sent(b,c,mark)[1]
    check(removal and removal.totals=="" and removal.ask=="0" and removal.time-start<1,"the removal goes out at once")
    check(board(peer)=="","the peer drops the line")
    b:advance(400)
    check(#sent(b,c,mark)==1,"and only once in the session")
    T.receive(c,"Some Peer",T.line("0123456789ab","1,0,0,0","1"))
    b:advance(400)
    check(#sent(b,c,mark)==1,"a question is not answered while off")

    -- A later login repeats it for those who were offline.
    local board1=c.e.WhowhoLeaderboardDB
    local function login()
        c.online=false
        mark=#b.lb
        c=b:member("Leaving Player",{prefs=c.e.WhowhoPreviewDB,board=board1})
        board1=c.e.WhowhoLeaderboardDB
        b:advance(200)
        return sent(b,c,mark)
    end
    b.time=b.time+29*T.DAY
    local messages=login()
    check(#messages==1 and messages[1].totals=="" and messages[1].ask=="1","29 days later the removal is repeated")
    b.time=b.time+T.DAY
    check(#login()==0,"after 30 days nothing is sent")

    -- Off from the start: a page opening still asks, never with a total.
    peer=b:member("Fresh Peer"); T.friends(peer,1); b:advance(200)
    local asked=b.time
    mark=#b.lb
    c.lb.ask(); b:advance(200)
    messages=sent(b,c,mark)
    check(#messages==1 and messages[1].ask=="1" and messages[1].totals=="" and messages[1].time-asked<1,"the question goes out without totals")
    check(board(c):find("Fresh Peer",1,true),"and the answer fills your page")
    check(#sent(b,peer)>=1 and not board(peer,4):find("Leaving Player",1,true),"you are not listed: "..board(peer,4))

    -- On again: the line comes back.
    c.lb.setSharing(true); b:advance(200)
    check(board(peer,4):find("Leaving Player",1,true),"off then on brings the line back: "..board(peer,4))
    check(#b.reports==0,"no report: "..table.concat(b.reports," / "))
end

check(T.H.forbiddenCalls==0,"no forbidden native call")
print(("RESULT leaderboard-consent %d passed"):format(T.count()))
