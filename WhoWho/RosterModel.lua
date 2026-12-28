-- Presence wording and the roster row model; pure logic, no client calls.
local M = {}
WhowhoPreview.RosterModel = M

-- Internal state "Online" displays as "Seen online": the addon only knows when a Friend was last seen.
local seenOnline="Seen online"
M.presenceChoices={seenOnline,"Offline","Unknown"}
-- A Battle.net status is live, so its captions differ on purpose from "Seen online".
local liveCaptions={online="Online",away="Away",busy="Busy"}

function M.SameIdentity(a,b)
    return a.id==b.id and a.region==b.region and a.fullName==b.fullName
        and a.guid==b.guid and a.membership==b.membership
end

-- Without live evidence, the saved time of the last proven online moment still shows after a reload.
local function lastOnline(record)
    if type(record.onlineAt)=="number" then return "Seen",seenOnline,record.onlineAt end
    return "Unknown","Unknown"
end

-- Return the evidence kind, the roster caption key, and the date for Seen (ISO text, or a saved server time).
-- friend: the row's Battle.net friend, whose status outranks everything saved.
local function evidence(record, friend)
    if friend then return "Live",liveCaptions[friend.status] end
    if record.identityState=="unresolved" then return "Unknown","Unknown" end
    if (record.presence=="Online" or record.presence=="Offline") and record.connectionEvidence then
        return record.presence,record.presence=="Online" and seenOnline or "Offline"
    end
    local report=record.presenceReport
    if report and (report.kind=="listed" or report.kind=="checked") then
        -- Newest wins: a timed report counts only if newer than the last online proof. A tie favors the proof,
        -- except an online report, which its own proof time always ties and which agrees with it. An untimed report cannot be ordered and shows.
        local at,proof=report.at,record.onlineAt
        if type(proof)=="number" and type(at)=="number" and not (at>proof or at==proof and report.online==true) then
            return lastOnline(record)
        end
        if report.absent then return "Unknown","Unknown" end
        if report.online==true or report.online==false then
            return report.kind=="listed" and "Listed" or "Checked",report.online and seenOnline or "Offline"
        end
        return lastOnline(record)
    end
    if record.presence=="Seen" and record.seenConnected~=false and record.source and type(record.observed)=="string" then
        local date,month=record.observed:match("^(%d%d%d%d%-(%d%d)%-%d%d)")
        if date and tonumber(month)>=1 and tonumber(month)<=12 then return "Seen",seenOnline,date end
    end
    return lastOnline(record)
end

-- While a Who runs, "Unknown" or the unchanged saved online time is no news: the pre-check row answers (no chain).
function M.Presence(record, friend)
    local state,caption,date=evidence(record,friend)
    if record.beforeWho and (state=="Unknown" or date and date==record.beforeWho.onlineAt) then return evidence(record.beforeWho) end
    return state,caption,date
end

local function matchesPresence(record, filter)
    local _,caption=M.Presence(record)
    return caption==filter
end

-- friend: the row's Battle.net friend, whose class fills in for a saved record without one.
function M.DisplayClass(record, personalBlacklist, friend)
    if personalBlacklist then return record.blacklistSavedClass or record.blacklistWhoClass end
    return record.class or friend and friend.class
end

local function matchesClass(record, filter, personalBlacklist, friend)
    local class=M.DisplayClass(record,personalBlacklist,friend)
    return class==filter or (filter=="UNASSIGNED" and not class)
end

-- Rows of the "battlenet" or "all" view, and live: row id -> Battle.net friend. holder(name,guid) is the saved
-- record id (store.holderId for the region). Saved records and friends are never written.
function M.FriendRows(view, records, friends, region, holder)
    local rows,live,saved={},{},{}
    for _,record in ipairs(records) do
        if record.membership=="friend" then
            saved[record.id]=true
            if view=="all" then rows[#rows+1]=record end
        end
    end
    local key=WhowhoPreview.GuildBlacklistName.Key
    for _,friend in ipairs(friends or {}) do
        local id=holder(friend.name,friend.guid)
        local isFriend=saved[id] -- also true for a second character, which gets its own id below
        -- A saved Friend's Battle.net row keeps the saved id, so a selection follows the person across views.
        local known=saved[id] and not (view=="battlenet" and live[id])
        if not known then id="bn:"..(friend.guid or key(friend.name)) end
        if not known or view=="battlenet" then
            rows[#rows+1]={membership="battlenet",id=id,region=region,fullName=friend.name,
                guid=friend.guid,class=friend.class,level=friend.level,saved=isFriend}
        end
        live[id]=friend
    end
    return rows,live
end

function M.Filter(records, criteria)
    local filtered = {}
    local favorites = criteria.favoritesFirst and {}
    -- Unicode case fold (loads after this file, so resolved per call): "élise" finds "Élise".
    local key=criteria.searchKey or WhowhoPreview.GuildBlacklistName.Key
    local query=key(criteria.query or "")
    local roleFilter=not criteria.personalBlacklist and criteria.roleFilter
    local statusFilter=not criteria.personalBlacklist and criteria.statusFilter
    -- From FriendRows: its "battlenet" rows count as Friends, and the search also reads the live name and BattleTag.
    local live=criteria.live
    if query and (criteria.section=="friend" or criteria.section=="blacklist" or criteria.section=="guildBlacklist") then
        for _, record in ipairs(records) do
            local friend=live and live[record.id]
            if (record.membership == criteria.section
                    or live and criteria.section=="friend" and record.membership=="battlenet")
                and (string.find(record.searchKey or key(record.fullName),query,1,true)
                    or friend and string.find(key(friend.name),query,1,true)
                    or friend and friend.battleTag and string.find(key(friend.battleTag),query,1,true))
                and (not roleFilter or (roleFilter=="UNASSIGNED" and not record.role) or record.role==roleFilter)
                and (not criteria.classFilter or matchesClass(record,criteria.classFilter,criteria.personalBlacklist,friend))
                and (not statusFilter or matchesPresence(record,statusFilter)) then
                local group = favorites and record.favorite==true and favorites or filtered
                group[#group+1] = record
            end
        end
        if criteria.sortByName then
            local function byName(a,b)
                -- Equal names order by id (number or string), so a repaint never swaps them.
                if a.fullName==b.fullName then return a.id..""<b.id.."" end
                if criteria.descending then return a.fullName>b.fullName end
                return a.fullName<b.fullName
            end
            table.sort(filtered,byName)
            if favorites then table.sort(favorites,byName) end
        end
    end
    if favorites and #favorites>0 then
        local count = #favorites
        for _,record in ipairs(filtered) do favorites[#favorites+1] = record end
        return favorites,count
    end
    return filtered,0
end

-- Return the next selection and viewport without mutating records or caller state.
-- A just-saved excluded record remains readable until its reveal is dismissed.
function M.Reconcile(filtered, state)
    local result = {
        selected=state.selected, selectedId=state.selectedId,
        revealSaved=state.revealSaved, savedOutside=state.savedOutside,
        compactDetail=state.compactDetail, offset=state.offset or 0,
    }
    local visibleRows=state.visibleRows
    if result.selected then
        local found=false
        for index,record in ipairs(filtered) do
            if record.id==result.selectedId then
                result.selected=record
                if result.revealSaved then
                    if index<=result.offset then result.offset=index-1
                    elseif index>result.offset+visibleRows then result.offset=index-visibleRows end
                    result.revealSaved=false; result.savedOutside=false
                end
                found=true; break
            end
        end
        if not found and result.revealSaved then result.savedOutside=true; result.compactDetail=true
        elseif not found then
            result.selected=nil; result.selectedId=nil; result.compactDetail=false
        end
    end
    result.offset=math.min(math.max(0,result.offset),math.max(0,#filtered-visibleRows))
    return result
end
