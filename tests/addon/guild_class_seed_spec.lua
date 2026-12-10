-- At load the class cache is seeded from the saved guild-range encounter rows (a v1.1.0 save has classes there and no
-- cache): a name without an entry takes its newest row's class; nothing is overwritten, no Who entry is made, the cap
-- holds, no signal. Simulated; this does not establish in-game behavior.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check=T.check
local p,_,_,A=T.fresh()
local ledger=A.encounterLedger
local key=p.GuildBlacklistName.Key
local guildBase=1e9

local fired=0
p.Signals.on("guildClassChanged",function() fired=fired+1 end)

-- A guild-range row seen at time at (started 10 s earlier, ended 10 s later); personal: a Personal-range row.
local nextId=0
local function row(name,guid,class,at,options)
    options=options or {}
    nextId=nextId+1
    return {id=nextId,playerId=options.playerId or options.personal and nextId or guildBase+nextId,region=options.region or 3,name=name,guid=guid,class=class,
        startedAt=at-10,lastObservedAt=at,endedAt=at+10,target=true}
end
local function saved(rows,cache)
    local regions={}
    for _,r in ipairs(rows) do
        regions[r.region]=regions[r.region] or {}
        table.insert(regions[r.region],r)
    end
    return {version=1,nextId=nextId+1,regions=regions,guildClasses=cache}
end
local function entry(name,region) return ledger.guildClass(region or 3,name) end
local function tag(i)
    local s=""
    repeat s=string.char(97+i%26)..s; i=math.floor(i/26) until i==0
    return s
end
local function filled(count,at)
    local full={}
    for i=1,count do full["3:pa"..tag(i).." nb"]={class="DRUID",guid="x"..i,at=at(i)} end
    return full
end
local function kept(data)
    local count=0
    for k in pairs(data.guildClasses) do if k:find("^3:pa") then count=count+1 end end
    return count
end

-- Newest row of a name wins; a name with a cache entry keeps it; an unknown token, a classless row and a Personal-range row seed nothing.
local rows={row("Aaa Old","g1","WARRIOR",100),row("Aaa Old","g2","MAGE",300),row("Aaa Old","g3","PRIEST",200),
    row("Bbb Cached","g4","ROGUE",900),row("Ccc Odd","g5","NEWCLASS",100),row("Ddd Plain","g6",nil,100),row("Eee Single","g7","SHAMAN",50),
    row("Ppp Personal","g8","HUNTER",400,{personal=true})}
local cache={["3:"..key("Bbb Cached")]={class="DRUID",guid="g9",at=10}}
local data=saved(rows,cache)
ledger.init(data)
local class,guid,who,at=entry("Aaa Old")
check(class=="MAGE" and guid=="g2" and who==false,"the newest row of a name seeds it (class, GUID, not a Who entry)")
check(at==300,"its time is the row's last sighting, not its start or end")
class,guid=entry("Bbb Cached")
check(class=="DRUID" and guid=="g9","an existing entry is never overwritten")
check(data.guildClasses["3:"..key("Ccc Odd")]==nil and data.guildClasses["3:"..key("Ddd Plain")]==nil,
    "an unknown class token and a classless row seed nothing")
check(data.guildClasses["3:"..key("Ppp Personal")]==nil,"a Personal-range row seeds nothing: only guild-range rows are cached live")
check(entry("Eee Single")=="SHAMAN","a name with one row is seeded")
check(fired==0,"loading sends no signal")
check(ledger.guildRowClass(3,"Aaa Old",nil)=="MAGE","a Guild row of the name shows the seeded class at once")
check(ledger.guildRowClass(3,"Aaa Old",nil,"g1")==nil,"another GUID of the name does not take it")

-- The first Guild player's id is exactly the range start: it seeds.
do
    ledger.init(saved({row("Rrr First","r1","ROGUE",100,{playerId=guildBase})},nil))
    check(entry("Rrr First")=="ROGUE","a row at the start of the guild range seeds")
end

-- Two rows of a name seen at the same time: the first in the ledger's order (the later id) seeds, as the holder does.
do
    ledger.init(saved({row("Sss Twin","s1","MAGE",100),row("Sss Twin","s2","PRIEST",100)},nil))
    local _,guid=entry("Sss Twin")
    check(guid=="s2","equal last sightings: the row the holder index picks seeds")
    check(ledger.guildRowClass(3,"Sss Twin",nil)=="PRIEST","and the Guild row shows that one")
end

-- A name in two regions keeps one entry per region.
do
    ledger.init(saved({row("Kkk Both","k3","MAGE",100),row("Kkk Both","k4","PRIEST",200,{region=4})},nil))
    check(entry("Kkk Both",3)=="MAGE" and entry("Kkk Both",4)=="PRIEST","each region seeds its own entry")
end

-- A name taken over: the newer row of another GUID rules the seeded entry out, so the shared class shows.
do
    ledger.init(saved({row("Qqq Reused","old1","MAGE",100),row("Qqq Reused","new2",nil,200)},nil))
    check(ledger.guildRowClass(3,"Qqq Reused","WARRIOR")=="WARRIOR","a newer holder of the name rules the seeded class out")
    check(ledger.guildRowClass(3,"Qqq Reused",nil,"old1")=="MAGE","the old holder's own GUID still gets it")
end

-- The cap holds: existing entries stay, the newest rows fill what room is left.
do
    local data=saved({row("Fff New","n1","MAGE",500),row("Ggg Newer","n2","PRIEST",700),row("Hhh Newest","n3","ROGUE",900)},
        filled(1022,function(i) return 1000+i end))
    ledger.init(data)
    check(entry("Hhh Newest")=="ROGUE" and entry("Ggg Newer")=="PRIEST","the newest rows take the room left")
    check(entry("Fff New")==nil,"the oldest row is left out at the cap")
    check(kept(data)==1022,"no existing entry was dropped for a seeded one")
end

-- Rows seen at the same time: the room goes by name order, so the result does not depend on iteration order.
do
    local tied={}
    for _,name in ipairs({"Ttt Hotel","Ttt Delta","Ttt Golf","Ttt Alpha","Ttt Echo","Ttt Bravo","Ttt Foxtrot","Ttt Charlie"}) do
        tied[#tied+1]=row(name,"t"..#tied,"MAGE",800)
    end
    local data=saved(tied,filled(1023,function(i) return 1000+i end))
    ledger.init(data)
    local taken=0
    for _,r in ipairs(tied) do if entry(r.name) then taken=taken+1 end end
    check(taken==1 and entry("Ttt Alpha")=="MAGE","equal times: the name that sorts first takes the one place left")
end

-- A full cache of older entries takes nothing from newer rows.
do
    local data=saved({row("Jjj Newer","j1","MAGE",5000)},filled(1024,function(i) return i end))
    ledger.init(data)
    check(kept(data)==1024 and data.guildClasses["3:"..key("Jjj Newer")]==nil,"a full cache keeps every entry and seeds nothing")
end

-- A save with no cache at all (a v1.1.0 upgrade) seeds from its guild-range rows.
do
    ledger.init(saved({row("Iii Upgrade","u1","HUNTER",400)},nil))
    check(entry("Iii Upgrade")=="HUNTER","a save without a cache is seeded")
end

print("RESULT guild_class_seed "..T.count().." passed")
