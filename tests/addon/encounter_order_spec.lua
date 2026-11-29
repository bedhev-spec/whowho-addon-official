-- Encounters order: ongoing rows keep their place; ended rows sort by last seen.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,message)
    assert(value,message)
    count=count+1
end

local config={region=3,time=100}
local p,s,e=H.fresh(root,nil,{484,800},config)
e.WhowhoEncounterDB=nil
e.GetServerTime=function() return config.time end
s:event("ADDON_LOADED","WhoWho")
local L=p.manual.encounterLedger
assert(L.available(),"ledger available")

local function who(n) return {id=n,name="Person"..string.char(64+n).." Name",guid="g"..n} end
local function names(now)
    local out={}
    for i,g in ipairs(L.groups(3,now)) do out[i]=g.row.guid end
    return table.concat(out,",")
end

-- crowd: three active players observed in turn
local a=assert(L.start(who(1),3,100))
local b=assert(L.start(who(2),3,101))
local c=assert(L.start(who(3),3,102))
L.observe(a,true,false,0,"Zone"); L.observe(b,true,false,0,"Zone"); L.observe(c,true,false,0,"Zone")
check(names(103)=="g3,g2,g1","ongoing rows list newest start first")
for t=1,30 do
    for _,id in ipairs({a,c,b}) do L.observe(id,true,false,t+(id%3),"Zone") end
    check(names(110)=="g3,g2,g1","observations keep the ongoing order")
end
local groups=L.groups(3,110)
check(groups[1].count==1 and groups[3].row.lastObservedAt>groups[3].row.startedAt,
    "count stays and Last seen still advances")

-- new encounter goes on top
local d=assert(L.start(who(4),3,150))
L.observe(d,true,false,0,"Zone"); L.observe(a,true,false,60,"Zone")
check(names(151)=="g4,g3,g2,g1","a new encounter appears at the top of ongoing")

-- ended encounter moves behind the ongoing rows
L.stop(c,70)
check(names(152)=="g4,g2,g1,g3","an ended encounter leaves the ongoing group")
-- ended rows keep last-seen order
L.stop(b,80)
check(names(153)=="g4,g1,g2,g3","ended rows follow ongoing, latest last seen first")
local ended=L.groups(3,153)
check(ended[2].row.endedAt==nil and ended[3].row.lastObservedAt>=ended[4].row.lastObservedAt,
    "ended rows sort by last seen, latest first")

-- tie on start breaks by id, newest first
for n=5,12 do L.observe(assert(L.start(who(n),3,200)),true,false,0,"Zone") end
check(names(201):sub(1,23)=="g12,g11,g10,g9,g8,g7,g6","equal starts order by id, newest first")

-- repeat encounter of a counted player: the active row replaces it and stays put
local r=assert(L.start(who(3),3,300))
L.observe(r,true,false,0,"Zone")
local before=names(301)
for t=1,5 do L.observe(r,true,false,t,"Zone") end
check(names(305)==before and before:sub(1,2)=="g3","a repeat encounter stays stable at the top")

-- ended order follows last seen, not endedAt: g13 ends later but was seen earlier
local e13=assert(L.start(who(13),3,400)); L.observe(e13,true,false,10,"Zone"); L.stop(e13,100)
local e14=assert(L.start(who(14),3,405)); L.observe(e14,true,false,45,"Zone"); L.stop(e14,46)
local pos={}
for i,g in ipairs(L.groups(3,520)) do pos[g.row.guid]=i end
check(pos.g13 and pos.g14 and pos.g14<pos.g13,"ended rows sort by last seen even when endedAt disagrees")

print("RESULT encounter-order simulated "..count.." passed; no client capability established")
