-- At load the class cache is seeded from the saved encounter rows (a v1.1.0 save has classes there and no cache): a name
-- without an entry takes its newest row's class; nothing is overwritten, no Who entry is made, the cap holds, no signal.
-- Simulated; this does not establish in-game behavior.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check=T.check
local p,_,_,A=T.fresh()
local ledger=A.encounterLedger
local key=p.GuildBlacklistName.Key

local fired=0
p.Signals.on("guildClassChanged",function() fired=fired+1 end)

local nextId=0
local function row(name,guid,class,at)
    nextId=nextId+1
    return {id=nextId,playerId=nextId,region=3,name=name,guid=guid,class=class,startedAt=at,lastObservedAt=at,endedAt=at,target=true}
end
local function saved(rows,cache)
    return {version=1,nextId=nextId+1,regions={[3]={table.unpack(rows)}},guildClasses=cache}
end
local function entry(name) return ledger.guildClass(3,name) end

-- Newest row of a name wins; a name with a cache entry keeps it; an unknown token and a classless row seed nothing.
local rows={row("Aaa Old","g1","WARRIOR",100),row("Aaa Old","g2","MAGE",300),row("Aaa Old","g3","PRIEST",200),
    row("Bbb Cached","g4","ROGUE",900),row("Ccc Odd","g5","NEWCLASS",100),row("Ddd Plain","g6",nil,100),row("Eee Single","g7","SHAMAN",50)}
local cache={["3:"..key("Bbb Cached")]={class="DRUID",guid="g9",at=10}}
local data=saved(rows,cache)
ledger.init(data)
local class,guid,who,at=entry("Aaa Old")
check(class=="MAGE" and guid=="g2" and who==false and at==300,"the newest row of a name seeds it (class, GUID, last sighting, not a Who entry)")
class,guid=entry("Bbb Cached")
check(class=="DRUID" and guid=="g9","an existing entry is never overwritten")
check(data.guildClasses["3:"..key("Ccc Odd")]==nil and data.guildClasses["3:"..key("Ddd Plain")]==nil,
    "an unknown class token and a classless row seed nothing")
check(entry("Eee Single")=="SHAMAN","a name with one row is seeded")
check(fired==0,"loading sends no signal")
check(ledger.guildRowClass(3,"Aaa Old",nil)=="MAGE","a Guild row of the name shows the seeded class at once")
check(ledger.guildRowClass(3,"Aaa Old",nil,"g1")==nil,"another GUID of the name does not take it")

-- The cap holds: existing entries stay, the newest rows fill what room is left.
do
    local full={}
    local function tag(i)
        local s=""
        repeat s=string.char(97+i%26)..s; i=math.floor(i/26) until i==0
        return s
    end
    for i=1,1022 do full["3:pa"..tag(i).." nb"]={class="DRUID",guid="x"..i,at=1000+i} end
    local many={row("Fff New","n1","MAGE",500),row("Ggg Newer","n2","PRIEST",700),row("Hhh Newest","n3","ROGUE",900)}
    local data=saved(many,full)
    ledger.init(data)
    check(entry("Hhh Newest")=="ROGUE" and entry("Ggg Newer")=="PRIEST","the newest rows take the room left")
    check(entry("Fff New")==nil,"the oldest row is left out at the cap")
    local kept=0
    for k in pairs(data.guildClasses) do if k:find("^3:pa") then kept=kept+1 end end
    check(kept==1022,"no existing entry was dropped for a seeded one")
end

-- A full cache of older entries takes nothing from newer rows.
do
    local function tag(i)
        local s=""
        repeat s=string.char(97+i%26)..s; i=math.floor(i/26) until i==0
        return s
    end
    local full={}
    for i=1,1024 do full["3:pa"..tag(i).." nb"]={class="DRUID",guid="x"..i,at=i} end
    local data=saved({row("Jjj Newer","j1","MAGE",5000)},full)
    ledger.init(data)
    local kept=0
    for k in pairs(data.guildClasses) do if k:find("^3:pa") then kept=kept+1 end end
    check(kept==1024 and data.guildClasses["3:"..key("Jjj Newer")]==nil,"a full cache keeps every entry and seeds nothing")
end

-- A save with no cache at all (a v1.1.0 upgrade) seeds from its rows.
do
    ledger.init(saved({row("Iii Upgrade","u1","HUNTER",400)},nil))
    check(entry("Iii Upgrade")=="HUNTER","a save without a cache is seeded")
end

print("RESULT guild_class_seed "..T.count().." passed")
