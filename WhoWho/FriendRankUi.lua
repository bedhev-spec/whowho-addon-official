-- Friendship rank in the UI: a Friend's points and rank from the group store, the badge and hover text,
-- and the rank-up banner (one per rise seen while the player is a Friend).
local P=WhowhoPreview
local V={}
P.FriendRankUi=V

local function whole(value,low) return type(value)=="number" and value>=low and value<math.huge and value%1==0 end
local function count(value) return whole(value,0) and value or 0 end

-- The record's GUID, else the one of its last observation. List items carry no lastKnown: it is read from the address book.
local function guidOf(record)
    if record.guid then return record.guid end
    local known=record.lastKnown
    local book=P.manual.store
    if not known and book then
        local saved=book.get(record.id)
        known=saved and saved.lastKnown
    end
    return type(known)=="table" and known.guid or nil
end

-- Nil unless the record is a Friend (any record with anyone) and the group store is on. A record with no GUID or no row has 0 points (rank 1).
function V.info(record,anyone)
    local store,region=P.GroupStore.active,P.manual.region
    if not store or not region or type(record)~="table" or not anyone and record.membership~="friend" then return end
    local guid=guidOf(record)
    local row=store.player(region,guid)
    local points=count(row and row.days)+count(row and row.runs)
    local rank,_,next=P.FriendRank.rank(points)
    return {guid=guid,points=points,rank=rank,next=next,announced=row and whole(row.announced,1) and row.announced or nil}
end

-- The client's PvP rank badge with the same number; rank 1 has none.
function V.badge(rank)
    if rank>=2 then return string.format("Interface\\PvPRankBadges\\PvPRank%02d",rank) end
end

function V.tip(info)
    local name=P.FriendRank.name(info.rank)
    if info.next then return P.L("Friendship: %s · %d / %d",name,info.points,info.next) end
    return P.L("Friendship: %s · %d",name,info.points)
end

-- "12 / 15", or the points alone at the top rank.
function V.progress(info)
    return info.next and (info.points.." / "..info.next) or tostring(info.points)
end

-- Keeps each saved player's announced rank at their current rank. Only a rise of a Friend's rank queues a banner:
-- the first sighting and a rank reached on the Blacklist are only recorded. At boot a saved announced rank below
-- the current one still queues one banner (the first check has no earlier Friend set, so nobody is "new").
-- Marked at queueing: a reload before the banner shows loses it, and never repeats it.
-- A Friend new since the last check (re-added, or moved from the Blacklist) is only recorded: its points were earned while not a Friend.
-- One record failing does not stop the others; the first error is raised after the loop, so the signal guard reports and backs off.
-- The Friend set is kept only after the loop.
local friends
function V.check()
    local store,region=P.GroupStore.active,P.manual.region
    if not store or not region then return end
    local seen,before,firstErr={},friends
    for _,record in ipairs(P.manual.records) do
        local ok,err=pcall(function()
            local info=V.info(record,true)
            local fresh=false
            if info and info.guid and record.membership=="friend" then
                fresh=before~=nil and not before[info.guid]
                seen[info.guid]=true
            end
            if info and info.guid and info.announced~=info.rank and store.setAnnounced(region,info.guid,info.rank)
                and not fresh and record.membership=="friend" and info.announced and info.rank>info.announced then
                local name=P.FriendRank.name(info.rank)
                P.AchievementBanner.notice({caption=P.L("Friendship"),title=name,line=P.L("%s is now %s",record.fullName,name),texture=V.badge(info.rank)})
            end
        end)
        if not ok and firstErr==nil then firstErr=err end
    end
    friends=seen
    if firstErr~=nil then error(firstErr,0) end
end
