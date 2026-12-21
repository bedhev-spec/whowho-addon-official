-- Plain saved settings: each key's default and validation, and the settings table (P.db).
local P=WhowhoPreview
local SavedSettings={}
P.SavedSettings=SavedSettings

local function finite(value)
    return type(value)=="number" and value==value and value~=math.huge and value~=-math.huge
end
local points={CENTER=true,TOP=true,BOTTOM=true,LEFT=true,RIGHT=true,TOPLEFT=true,TOPRIGHT=true,BOTTOMLEFT=true,BOTTOMRIGHT=true}

-- Seconds a player must stay in a group before the recorder writes them; any other saved value is the default.
SavedSettings.dwellChoices={120,300,600}
SavedSettings.defaultDwell=300
function SavedSettings.groupDwell(value)
    for _,choice in ipairs(SavedSettings.dwellChoices) do
        if value==choice then return value end
    end
    return SavedSettings.defaultDwell
end

-- Trade guard choice: "fraud" (scam entries only), "all" or "off"; any other saved value is the default.
function SavedSettings.tradeChoice(value,default)
    if value=="fraud" or value=="all" or value=="off" then return value end
    return default
end

-- Builds P.db from the old saved table. scale and version come from the caller: they need the client.
-- A scale that is not a finite number becomes 1; boot then bounds it to the slider range, never to the viewport.
-- Keys other modules restore (colour, banner, sounds, refresh cooldown) are not set here.
function SavedSettings.restore(old,scale,version)
    local angle=finite(old.minimapAngle) and old.minimapAngle % 360 or 225
    local position=old.position
    if type(position)~="table" or not points[position.point] or not points[position.relativePoint] or not finite(position.x) or not finite(position.y) then position=nil end
    -- lastVersion: for upgrade detection later; nothing reads it yet.
    local db={scale=finite(scale) and scale or 1,minimapAngle=angle,position=position,lastVersion=version,
        skipDeleteConfirmation=old.skipDeleteConfirmation==true,
        guildBlacklistDefaultWithNote=old.guildBlacklistDefaultWithNote==true,
        -- Retain the R48 key for saves that already have a default mute preference.
        muteBlacklistWhispers=old.muteBlacklistWhispers==true,
        muteBlacklistPartyRaid=old.muteBlacklistPartyRaid==true,
        muteBlacklistCityTrade=old.muteBlacklistCityTrade==true,
        muteBlacklistGuild=old.muteBlacklistGuild==true,
        tooltipMembership=old.tooltipMembership~=false,
        saveReminder=old.saveReminder~=false,
        lfgHighlight=old.lfgHighlight~=false,
        mailFriendSuggestions=old.mailFriendSuggestions~=false,
        guardWarn=old.guardWarn~=false,
        guardDeclineInvites=old.guardDeclineInvites==true,
        guardTradeWarn=SavedSettings.tradeChoice(old.guardTradeWarn,"fraud"),
        guardTradeDecline=SavedSettings.tradeChoice(old.guardTradeDecline,"off"),
        groupDwell=SavedSettings.groupDwell(old.groupDwell)}
    -- On by default: only an explicit false is kept. Nameplates keeps either boolean.
    for _,key in ipairs({"automaticTarget","automaticMouseover","relogRefresh"}) do
        if old[key]==false then db[key]=false end
    end
    if type(old.automaticNameplates)=="boolean" then db.automaticNameplates=old.automaticNameplates end
    if old.newLookNoticeSeen==true then db.newLookNoticeSeen=true end
    -- The newest change log version the update banner has shown.
    if type(old.changelogSeen)=="string" then db.changelogSeen=old.changelogSeen end
    -- Entries an import added or changed, highlighted until hovered: { [id]=true }, absent when empty.
    if type(old.importMarks)=="table" then
        local marks
        for id,mark in pairs(old.importMarks) do
            if mark==true and type(id)=="number" and id>0 and id%1==0 and id<9007199254740991 then marks=marks or {}; marks[id]=true end
        end
        db.importMarks=marks
    end
    P.db=db
    return db
end

-- Whether an import marked the entry.
function SavedSettings.importMarked(id)
    local marks=P.db and P.db.importMarks
    return marks~=nil and marks[id]==true
end

-- Drops one mark; the table goes away with its last mark.
function SavedSettings.clearImportMark(id)
    local marks=P.db and P.db.importMarks
    if not marks or marks[id]==nil then return end
    marks[id]=nil
    if next(marks)==nil then P.db.importMarks=nil end
end

-- Marks the given entry ids, and drops marks of entries that no longer exist (exists(id) is false).
function SavedSettings.markImported(ids,exists)
    local db=P.db
    if not db then return end
    local marks=db.importMarks or {}
    for id in pairs(marks) do
        if not exists(id) then marks[id]=nil end
    end
    for _,id in ipairs(ids) do marks[id]=true end
    db.importMarks=next(marks)~=nil and marks or nil
end
