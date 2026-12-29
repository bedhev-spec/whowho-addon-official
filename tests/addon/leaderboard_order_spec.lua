-- Leaderboard order and totals: shared places, left-out lines, your live line and what each number counts.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/leaderboard_support.lua")(root)
local check,board,row=T.check,T.board,T.row

local function id(index) return string.format("%012x",index) end
local function saved(rows) return {version=1,scopes={["3:101"]={added=0,rows=rows}}} end

local b=T.bus()
local now=b.time
local c=b:member("Zed Self",{seen=false,board=saved({
    [id(1)]=row("Bea Stone",now,{9,0,5,1}),[id(2)]=row("Abe Stone",now,{9,0,4,1}),
    [id(3)]=row("Cid Stone",now,{7,0,3,1}),[id(4)]=row("Dan Stone",now,{7,0,2,1}),
    [id(5)]=row("Eve Stone",now,{5,0,2,1}),[id(6)]=row("Fay Stone",now,{5,0,1,1}),
    [id(7)]=row("Gus Stone",now,{0,3,0,0}),
})})
check(c.lb.status()=="ready","a settled guild is ready")
check(board(c,1)=="Abe Stone:1, Bea Stone:1, Cid Stone:3, Dan Stone:3, Eve Stone:5, Fay Stone:5","ties share a place and sort by name, zero is left out: "..board(c,1))
check(board(c,2)=="Gus Stone:1","one listed player: "..board(c,2))
check(board(c,3)=="Bea Stone:1, Abe Stone:2, Cid Stone:3, Dan Stone:4, Eve Stone:4, Fay Stone:6","each ranking reads its own total: "..board(c,3))
check(#c.lb.board(0)==0 and #c.lb.board(5)==0 and #c.lb.board(nil)==0,"there are four rankings")
for index=1,4 do
    for _,entry in ipairs(c.lb.board(index)) do
        for key in pairs(entry) do check(key=="name" or key=="class" or key=="place" or key=="own","a line carries no total: "..key) end
    end
end

-- Your own line is live, and only there while you share.
T.friends(c,9)
check(board(c,1):find("Abe Stone:1, Bea Stone:1, Zed Self:1, Cid Stone:4",1,true),"your Friends put you in the tie: "..board(c,1))
local own
for _,entry in ipairs(c.lb.board(1)) do if entry.own then own=entry end end
check(own and own.name=="Zed Self" and own.class=="MAGE","your line is marked and carries your class")
T.friends(c,1)
check(board(c,1):find("Zed Self:1, Abe Stone:2, Bea Stone:2",1,true),"a new Friend moves you at once: "..board(c,1))
c.lb.setSharing(false)
check(not board(c,1):find("Zed Self",1,true),"sharing off removes your line")

-- A saved line under your name or your id is never listed; 30 days is the limit.
local d=T.bus()
local e=d:member("Zed Self",{seen=false,board={version=1,scopes={["3:101"]={added=0,id=id(1),rows={
    [id(1)]=row("Old Name",d.time),[id(2)]=row("Zed Self",d.time,{99,99,99,99}),
    [id(3)]=row("Kept Stone",d.time-T.KEEP+10),
}}}}})
check(board(e,1)=="Kept Stone:1","your id and your name are never read from the save: "..board(e,1))
d:advance(9)
check(board(e,1)=="Kept Stone:1","one second before 30 days it is listed")
d:advance(1)
check(board(e,1)=="","at 30 days it is left out")

-- What is counted: the page header counts, no veteran-only achievement, your own adds.
local f=T.bus()
local g=f:member("Ann Counter")
T.friends(g,3)
assert(g.a.save(nil,"blacklist","Bad Player","note",nil,{"spam"}))
local earned,veteran=0,0
for _,entry in ipairs(g.p.AchievementCatalog.list) do
    if g.p.Achievements.state(entry.id)=="earned" then
        if entry.veteran then veteran=veteran+1 else earned=earned+1 end
    end
end
check(veteran==1 and earned>0,"setup: a veteran save with one veteran-only achievement")
f:advance(21)
local message=T.sent(f,g)[1]
check(message and message.totals=="3,1,0,"..earned,"totals sent: "..tostring(message and message.totals))
check(message.class=="MAGE" and message.ask=="1" and message.scope=="3:101" and #message.id==12 and not message.id:find("[^0-9a-f]"),"the message shape")
check(g.a.counts.friend==3 and g.a.counts.blacklist==1,"the same counts as the page headers")

-- A source that throws or a closed address book sends nothing, never a zero.
local state=g.p.Achievements.state
g.p.Achievements.state=function() error("achievements broke") end
local mark=#f.lb
f:advance(200); g.lb.ask(); f:advance(200)
check(#T.sent(f,g,mark)==0,"a throwing source gives no message")
check(#f.reports==1 and f.reports[1]:find("achievements broke",1,true),"the throw is reported")
check(#g.lb.board(1)==0,"the page leaves your line out too")
g.p.Achievements.state=state
local store=g.a.store
g.a.store=nil
g.lb.ask(); f:advance(5)
check(#T.sent(f,g,mark)==0,"a closed address book gives no message")
g.a.store=store
g.class="NECROMANCER"
g.lb.ask(); f:advance(5)
check(#T.sent(f,g,mark)==0,"an unknown class of yours gives no message")
g.class="MAGE"
g.lb.ask(); f:advance(5)
check(#T.sent(f,g,mark)==1,"fixture: with every source back it sends")

check(#b.reports==0 and #d.reports==0,"no other report: "..table.concat(b.reports," / "))
check(T.H.forbiddenCalls==0,"no forbidden native call")
print(("RESULT leaderboard-order %d passed"):format(T.count()))
