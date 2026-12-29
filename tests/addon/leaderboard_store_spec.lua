-- The added counter and the saved leaderboard: loading, limits and what is left untouched.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/leaderboard_support.lua")(root)
local check,sent,board,row,line,receive=T.check,T.sent,T.board,T.row,T.line,T.receive

local function id(index) return string.format("%012x",index) end
local function added(c,scope)
    local data=c.e.WhowhoLeaderboardDB.scopes[scope or "3:101"]
    return data and data.added or 0
end
local function size(map) local n=0; for _ in pairs(map) do n=n+1 end return n end

-- Counter: a new name you add or share; never an edit, a received row, a restore or a refused add.
do
    local b=T.bus()
    local a=b:member("Guild Watcher")
    local peer=b:member("Other Watcher")
    b:advance(2)
    local function add(name,reasons) return a.g.add(name,reasons or {"spam"},nil,(a.g.context())) end
    local key,canSend=a.g.scope()
    check(key=="3:101" and canSend==true,"the getter gives the settled scope")
    check(add("Bad One")=="shared" and added(a)==1,"a direct add counts")
    check(board(a,3)=="Guild Watcher:1","and shows on your line")
    b:advance(10)
    check(added(peer)==0,"a received row does not count")
    local record=assert(a.a.save(nil,"blacklist","Bad Two","note",nil,{"spam"}))
    check(a.g.share(a.a.store.get(record.id),a.g.context(),{})=="shared" and added(a)==2,"a share counts")
    check(add("Bad One",{"ninja_looting"})=="shared" and added(a)==2,"an edit does not count")
    check(add("Guild Watcher")=="self" and add("x")=="invalid_name" and added(a)==2,"a refused add does not count")
    b:advance(10)
    check(a.g.remove("Bad One",(a.g.context()))=="removed" and added(a)==2,"a removal keeps the count")
    b:advance(10)
    check(add("Bad One")=="shared" and added(a)==2,"adding a deleted name back does not count")

    T.guildEvent(a,202)
    b:advance(10)
    check(add("Bad Three")=="shared" and added(a,"3:202")==1 and added(a)==2,"two guilds count apart")
    check(a.lb.status()=="ready" and board(a,3)=="Guild Watcher:1","the page shows the current guild")

    a.online=false
    local again=b:member("Guild Watcher",{prefs=a.e.WhowhoPreviewDB,board=a.e.WhowhoLeaderboardDB,shared=a.e.WhowhoGuildBlacklistDB})
    b:advance(30)
    check(added(again)==2 and added(again,"3:202")==1,"the count is kept after a reload")
    local message=sent(b,again)[1]
    check(message and message.totals:match("^%d+,%d+,2,%d+$"),"and sent: "..tostring(message and message.totals))
    check(#b.reports==0,"no report: "..table.concat(b.reports," / "))
end

-- A save from before the leaderboard.
do
    local b=T.bus()
    local a=b:member("Old Save")
    local db=a.e.WhowhoLeaderboardDB
    check(db.version==1 and next(db.scopes)==nil and a.lb.status()=="ready","a missing variable starts empty")
end

-- An unknown save is kept as it is and the leaderboard is off.
for _,junk in ipairs({"junk",{version=2,scopes={}},{version=1,scopes="junk"},{scopes={}}}) do
    local b=T.bus()
    local a=b:member("Odd Save",{board=junk})
    b:advance(30); a.lb.ask(); a.lb.added("3:101"); a.lb.setSharing(false); a.lb.setSharing(true)
    receive(a,"Some Peer",line(id(1),"1,1,1,1","1"))
    b:advance(30)
    check(a.e.WhowhoLeaderboardDB==junk and (type(junk)~="table" or size(junk)<=2),"the save is untouched")
    check(a.lb.status()=="unavailable" and #a.lb.board(1)==0 and #sent(b,a)==0,"off: no page, nothing sent")
    check(#b.reports==0,"no report: "..table.concat(b.reports," / "))
end

-- Without a started Guild Blacklist the leaderboard does not start either.
do
    local b=T.bus()
    local saved={version=1,scopes={}}
    local a=b:member("Rejected Guild",{shared={version=99},board=saved})
    check(a.e.WhowhoLeaderboardDB==saved and a.lb.status()=="unavailable","the save is not opened")
    check(#b.reports==1 and b.reports[1]:find("Guild Blacklist did not start",1,true),"only the Guild Blacklist reports")
end

-- A bad scope or row is skipped; future and expired rows go at load.
do
    local b=T.bus()
    local now=b.time
    local noTotals=row("Broken Totals",now); noTotals.totals={1,1,1}
    local a=b:member("Careful Loader",{seen=false,board={version=1,scopes={
        junk={added=0,rows={}},["3:202"]="junk",
        ["3:101"]={added="junk",id="short",sharedAt=-1,rows={
            [id(1)]=row("Good Row",now),[id(2)]=row("Future Row",now+1),[id(3)]=row("Month Old",now-T.KEEP),
            [id(4)]=row("Almost Old",now-T.KEEP+1),[id(5)]="junk",[id(6)]=row("Onepart",now),
            [id(7)]=row("Bad Class",now,nil,"BARD"),[id(8)]=noTotals,[id(9)]=row("Big Total",now,{100000,0,0,0}),
            short=row("Short Id",now),
        }},
    }}})
    local scopes=a.e.WhowhoLeaderboardDB.scopes
    check(size(scopes)==1 and scopes["3:101"].added==0 and scopes["3:101"].id==nil and scopes["3:101"].sharedAt==nil,"bad scopes and fields go")
    local rows=scopes["3:101"].rows
    check(size(rows)==2 and rows[id(1)] and rows[id(4)],"good rows stay: "..size(rows))
    check(#b.reports==0,"no report: "..table.concat(b.reports," / "))
end

-- 512 rows per guild: the one heard longest ago goes first.
do
    local b=T.bus()
    local now=b.time
    local function full(number)
        local rows={}
        for index=1,number do rows[id(index)]=row("Member "..T.letters(index),now-1000+index) end
        return {version=1,scopes={["3:101"]={added=0,rows=rows}}}
    end
    local a=b:member("Full Guild",{seen=false,board=full(513)})
    local rows=a.e.WhowhoLeaderboardDB.scopes["3:101"].rows
    check(size(rows)==512 and not rows[id(1)] and rows[id(2)],"the 513th saved row drops the oldest")
    a.online=false
    a=b:member("Full Guild",{seen=false,board=full(511)})
    rows=a.e.WhowhoLeaderboardDB.scopes["3:101"].rows
    receive(a,"Newest One",line(id(1000),"1,1,1,1"))
    check(size(rows)==512 and rows[id(1)],"the 512th row fits")
    receive(a,"Newer Still",line(id(1001),"1,1,1,1"))
    check(size(rows)==512 and not rows[id(1)] and rows[id(1000)] and rows[id(1001)],"the 513th drops the oldest")
end

-- 64 guilds: without your own data first, then the one used longest ago.
do
    local b=T.bus()
    local now=b.time
    local scopes={}
    for club=1,64 do scopes["3:"..(500+club)]={added=1,rows={[id(club)]=row("Some Body",now-1000+club)}} end
    scopes["3:564"].added=0
    local a=b:member("Guild Hopper",{seen=false,board={version=1,scopes=scopes}})
    local kept=a.e.WhowhoLeaderboardDB.scopes
    receive(a,"Some Peer",line(id(1000),"1,1,1,1"))
    check(size(kept)==64 and kept["3:101"] and not kept["3:564"] and kept["3:501"],"the guild without your data goes first")
    a.lb.added("3:999")
    check(size(kept)==64 and kept["3:999"] and not kept["3:101"],"then again the one without your data")

    for club=1,64 do scopes["3:"..(500+club)]={added=1,rows={[id(club)]=row("Some Body",now-1000+club)}} end
    a.online=false
    a=b:member("Guild Hopper",{seen=false,board={version=1,scopes=scopes}})
    kept=a.e.WhowhoLeaderboardDB.scopes
    a.lb.added("3:999")
    check(size(kept)==64 and kept["3:999"] and not kept["3:501"] and kept["3:502"],"all with your data: the one used longest ago")
end

-- Status follows the guild.
do
    local b=T.bus()
    local a=b:member("Status Reader",{seen=false,guild=false})
    check(a.lb.status()=="no_guild","no guild")
    a.s:event("PLAYER_LEAVING_WORLD")
    check(a.lb.status()=="unavailable" and #a.lb.board(1)==0,"unsettled")
    local c=b:member("Locked Reader",{seen=false})
    c.locked=true
    c.s:event("ADDON_RESTRICTION_STATE_CHANGED",5,2)
    check(c.lb.status()=="ready","lockdown with a known scope stays readable")
end

check(T.H.forbiddenCalls==0,"no forbidden native call")
print(("RESULT leaderboard-store %d passed"):format(T.count()))
