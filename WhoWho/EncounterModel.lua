-- Encounters list model: text, tab sorting and paging; no frames.
local P=WhowhoPreview
local L=P.L
local M={}
P.EncounterModel=M

M.tabsBySection={Now=1,Recent=2,Earlier=3,Ended=3}
M.tabLabels={"Last hour","Recent","Earlier"}
M.tabHelp={
    "The player is currently targeted or under your cursor, or the encounter ended less than 1 hour ago.",
    "The encounter ended at least 1 hour ago and less than 24 hours ago.",
    "The encounter ended at least 24 hours ago.",
}
M.tabEmpty={"No encounters in the last hour.","No recent encounters.","No earlier encounters."}
M.endedHelp="The current time is unavailable. This tab shows completed encounters of unknown age."

local function dateText(at)
    return P.FormatDate(at) or L("Time unavailable")
end

local function placeName(row)
    local place=row.zone or L(row.groupContext or "Unknown")
    return (place:gsub("|","||"))
end

-- The list's Zone cell: the zone only; a group type is not a zone.
local function zoneName(row)
    return ((row.zone or L("Unknown")):gsub("|","||"))
end

-- "5 min ago" against the server clock; the full date when the clock is missing.
local function relativeTime(at,now)
    if type(at)~="number" then return L("Time unavailable") end
    if type(now)~="number" then return dateText(at) end
    local age=now-at
    if age<60 then return L("Just now") end
    if age<3600 then return L("%d min ago",math.floor(age/60)) end
    if age<86400 then return L("%d h ago",math.floor(age/3600)) end
    return L("%d d ago",math.floor(age/86400))
end
M.relativeTime=relativeTime

local classNames={WARRIOR="Warrior",PALADIN="Paladin",HUNTER="Hunter",ROGUE="Rogue",PRIEST="Priest",
    SHAMAN="Shaman",MAGE="Mage",WARLOCK="Warlock",DRUID="Druid"}
-- Localized class name for a saved class token; nil when unknown.
function M.className(token)
    local name=classNames[token]
    return name and L(name)
end

local function factionName(known)
    return L(known and known.faction and known.faction.value or "Unknown")
end
M.dateText,M.placeName,M.zoneName,M.factionName=dateText,placeName,zoneName,factionName

function M.classOf(known)
    return known and known.class and known.class.value
end

-- A group passes when the lowercase query is empty or inside its name or place.
function M.matches(group,query)
    if query=="" then return true end
    local row=group.row
    return row.name:lower():find(query,1,true) or (row.zone or L("Unknown")):lower():find(query,1,true)
end

-- Matching groups split into the three tab lists, in group order.
function M.bucket(groups,query)
    local lists={{},{},{}}
    for _,entry in ipairs(groups) do
        if M.matches(entry,query) then
            local list=lists[M.tabsBySection[entry.section]]
            list[#list+1]=entry
        end
    end
    return lists
end

-- Index of the first non-empty list, else 1.
function M.firstFilled(lists)
    for index,list in ipairs(lists) do
        if #list>0 then return index end
    end
    return 1
end

-- The refreshed group for the selection, or nil when its episode no longer matches.
function M.reselect(byKey,selected,episode)
    local group=byKey[selected.key]
    if episode and (not group or group.episodeKeys[episode.id]~=episode.key) then return nil end
    return group
end

function M.pageCount(count,size)
    return size>0 and math.max(1,math.ceil(count/size)) or 1
end

-- Page holding the entry with this key, or nil.
function M.pageOf(entries,key,size)
    if not key or size==0 then return end
    for index,entry in ipairs(entries) do
        if entry.key==key then return math.ceil(index/size) end
    end
end

function M.firstOnPage(entries,page,size)
    return size>0 and entries[(page-1)*size+1] or nil
end
