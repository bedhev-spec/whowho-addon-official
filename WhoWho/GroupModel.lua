-- Group list model: the three tab lists of bands and members from saved groups; no frames.
local P=WhowhoPreview
local M=P.EncounterModel
local G={}
local fold=function(value) return P.GuildBlacklistName.Key(value) end
P.GroupModel=G

-- A group you are still in is current: its end is now. Without a clock the saved end stands.
function G.endOf(group,now) return group.open==true and now or group.endAt end

-- Tab tooltips: one per time tab, and the third one while the clock is missing.
G.tabHelp={
    "You are in this group now, or it ended less than 1 hour ago.",
    "The group ended at least 1 hour ago and less than 24 hours ago.",
    "The group ended at least 24 hours ago.",
}
G.endedHelp="The current time is unavailable. This tab shows groups of unknown age."

-- The members that can be shown: a name and a GUID.
function G.membersOf(group)
    local list={}
    for _,m in ipairs(group.members) do
        if type(m)=="table" and type(m.guid)=="string" and type(m.name)=="string" then list[#list+1]=m end
    end
    return list
end

-- The three tab lists of lines: a band per group, then its members unless folded (raids and battlegrounds start folded). A match unfolds its group; a name match marks the member (found).
-- nameOf(member) gives the name the row shows (default: the entry's), so a search agrees with the screen.
-- shortcut: a group wider than one page continues on the next page without its band; no sticky band yet.
function G.build(groups,now,query,folded,nameOf)
    local lists={{},{},{}}
    for _,group in ipairs(groups) do
        local members=type(group.id)=="number" and G.membersOf(group) or {}
        local hit,found=query=="",{}
        if not hit then
            -- A name hit marks that member; a place hit (group place, played-in instance, joined-in) shows the group only.
            local function has(value) local key=type(value)=="string" and fold(value); return key and key:find(query,1,true) end
            hit=has(type(group.place)=="string" and group.place~="" and group.place or P.L("Unknown")) -- the band shows "Unknown" for a missing place
            for _,line in ipairs(type(group.played)=="table" and group.played or {}) do
                if type(line)=="table" and has(line.name) then hit=true end
            end
            for _,m in ipairs(members) do
                if has(nameOf and nameOf(m) or m.name) then found[m.guid]=true; hit=true end
                if has(m.joinedIn) then hit=true end
            end
        end
        if hit and #members>0 then
            local list=lists[M.tabAt(now,G.endOf(group,now))]
            local shut=folded[group.id]
            if shut==nil then shut=group.kind=="raid" or group.kind=="battleground" end
            local open=query~="" or not shut
            list[#list+1]={key="g"..group.id,group=group,count=#members,open=open}
            if open then
                for _,m in ipairs(members) do
                    list[#list+1]={key="m"..group.id..":"..m.guid,group=group,member=m,found=found[m.guid] or nil}
                end
            end
        end
    end
    return lists
end
