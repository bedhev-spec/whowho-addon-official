-- Group join tracking by GUID, kept apart from the Blacklist.
local P=WhowhoPreview
local A=P.manual
local reader=A.unitReader
local joinBypassInterval=30

local function new(limits)
    local party={due=true,known=nil,slots={},joins={},bypassed={},alerted={}}
    function party.track(clock,owns)
        local prefix,count=reader.groupRoster()
        if not prefix then return end
        local seen,held,complete={},{},true
        for i=1,count do
            local token=prefix..i
            local guid=reader.identitySafe(token) and reader.guid(token)
            if not owns() then return end
            if type(guid)=="string" and guid~="" then seen[guid],party.slots[token]=true,guid
            -- shortcut: a hidden GUID keeps only the member last read in its slot; slots shift on leave.
            elseif party.slots[token] then held[party.slots[token]]=true
            else complete=false end
        end
        party.due=false
        local known=party.known
        if not known then
            -- Without one complete roster nothing can be called a join.
            if complete then
                for guid in pairs(seen) do seen[guid]=false end
                party.known=seen
            end
            return
        end
        for guid in pairs(seen) do
            local left=known[guid]
            if left==nil or left and clock-left>=limits.absenceGrace then party.joins[guid]=true end
            known[guid]=false
        end
        for guid,left in pairs(known) do
            if not seen[guid] and not held[guid] and not left then known[guid],party.joins[guid]=clock,nil
            -- An expired departure reads the same as an unknown member.
            elseif left and clock-left>=limits.absenceGrace then known[guid]=nil end
        end
        for guid,at in pairs(party.alerted) do
            if clock-at>=limits.absenceGrace then party.alerted[guid]=nil end
        end
        for guid,at in pairs(party.bypassed) do
            if clock-at>=joinBypassInterval then party.bypassed[guid]=nil end
        end
    end
    function party.claim(episode,guid,clock,cooling)
        if not party.joins[guid] then return end
        party.joins[guid]=nil
        -- The roster can be read before its event: that alert already announced this join.
        local alerted=party.alerted[guid]
        if alerted and clock-alerted<limits.absenceGrace then return end
        if cooling then
            local last=party.bypassed[guid]
            if last and clock-last<joinBypassInterval then return end
            episode.join=true
        end
        episode.handled=false
    end
    function party.shown(episode,clock,inRoster)
        local guid=episode.sighting.guid
        if episode.join then party.bypassed[guid]=clock end
        if inRoster then party.alerted[guid]=clock end
    end
    -- A definitively unlisted member must not count as joining when listed later.
    function party.dismiss(units)
        for _,unit in ipairs(units) do
            if unit.roster and unit.sighting==false and not unit.vacant then
                local guid=party.slots[unit.token]
                if guid then party.joins[guid]=nil end
            end
        end
    end
    -- GUID-less adds (a set of folded names): one walk, one identity read per pending slot. A listed player or an
    -- unreadable slot loses its join; an absent token or another player keeps it.
    function party.forget(keys)
        for token,guid in pairs(party.slots) do
            if party.joins[guid] then
                local current,currentGuid,state=reader.playerIdentity(token)
                if current==nil then
                    if state~="absent" then party.joins[guid]=nil end
                elseif currentGuid==guid and keys[P.GuildBlacklistName.Key(current)] then party.joins[guid]=nil end
            end
        end
    end
    -- An unshown join alert is claimed again after a loading screen.
    function party.restore(episodes)
        for _,episode in pairs(episodes) do
            if episode.join then
                party.joins[episode.sighting.guid]=true
            end
        end
    end
    return party
end

P.BlacklistParty={new=new}
