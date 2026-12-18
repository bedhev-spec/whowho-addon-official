-- Chat mute follows the GUID's saved record: a renamed player stays muted, nobody else is.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local GENERAL,TRADE,TRADE_SLOT=59,61,7
local selfGuid="Player-1234-000000AA"
local oldName,newName="Orel West","Orel East"
local guidA,guidB,guidFriend,guidOff="Player-1234-000000B1","Player-1234-000000B2","Player-1234-000000B3","Player-1234-000000B4"
local prefs={muteBlacklistWhispers=true,muteBlacklistPartyRaid=true,muteBlacklistCityTrade=true,muteBlacklistGuild=true}

local function build(preferences)
    local p,s,e=H.fresh(root,preferences,{484,800},{region=3,time=110})
    local filter
    e.GetLocale=function() return "enUS" end
    e.UnitGUID=function() return selfGuid end
    e.Enum={PermanentChatChannelType={Zone=1,Custom=3}}
    e.C_ChatInfo={
        GetGeneralChannelID=function() return GENERAL end,
        GetChannelInfoFromIdentifier=function()
            return {name="Trade",zoneChannelID=TRADE,localID=TRADE_SLOT,channelType=1}
        end,
    }
    e.ChatFrameUtil.AddMessageEventFilter=function(_,callback) filter=callback end
    s:event("ADDON_LOADED","WhoWho")
    p.Init(); p.manual.chatMute.install()
    assert(p.manual.chatMute.available() and filter)
    return p,s,e,filter
end
local function say(filter,event,name,guid,zone,slot)
    return filter({},event,"",name,"","","","",zone,slot,"","","",guid)
end
local function entry(A,name,guid,membership,extra)
    local record={region=3,fullName=name,identityState="resolved",membership=membership or "blacklist",guid=guid}
    if record.membership=="blacklist" then record.reasonIds={"other"} end
    for k,v in pairs(extra or {}) do record[k]=v end
    local saved=assert(A.store.add(record,100))
    A.refresh()
    return saved
end
local events={
    {"CHAT_MSG_WHISPER"},{"CHAT_MSG_SAY"},{"CHAT_MSG_YELL"},
    {"CHAT_MSG_PARTY","muteBlacklistPartyRaid"},{"CHAT_MSG_PARTY_LEADER","muteBlacklistPartyRaid"},
    {"CHAT_MSG_RAID","muteBlacklistPartyRaid"},{"CHAT_MSG_RAID_LEADER","muteBlacklistPartyRaid"},
    {"CHAT_MSG_GUILD","muteBlacklistGuild"},
    {"CHAT_MSG_CHANNEL","muteBlacklistCityTrade",GENERAL,3},{"CHAT_MSG_CHANNEL","muteBlacklistCityTrade",TRADE,TRADE_SLOT},
}

local p,sim,_,filter=build(prefs)
local A=p.manual
entry(A,oldName,guidA)
entry(A,"Friend West",guidFriend,"friend")
local quiet=entry(A,"Quiet West",guidOff)
assert(A.store.setChatMuted(quiet.id,false,101))
entry(A,"Noguid West",nil)

-- Renamed player (same GUID, unsaved name) is muted in every enabled channel.
for _,c in ipairs(events) do
    assert(say(filter,c[1],newName,guidA,c[3],c[4]),"renamed player visible on "..c[1])
    assert(say(filter,c[1],oldName,guidA,c[3],c[4]))
end
-- Preference off: shown again, on every scope with a preference.
for _,key in ipairs({"muteBlacklistPartyRaid","muteBlacklistGuild","muteBlacklistCityTrade"}) do
    p.db[key]=false
    for _,c in ipairs(events) do
        if c[2]==key then assert(not say(filter,c[1],newName,guidA,c[3],c[4]),key.." off still mutes "..c[1]) end
    end
    p.db[key]=true
end
-- Another GUID under the saved old name or the new name stays visible.
for _,c in ipairs(events) do
    assert(not say(filter,c[1],oldName,guidB,c[3],c[4]) and not say(filter,c[1],newName,guidB,c[3],c[4]))
end
-- A Friend renamed, a per-entry whisperMuted=false entry renamed, never muted.
assert(not say(filter,"CHAT_MSG_WHISPER","Friend East",guidFriend) and not say(filter,"CHAT_MSG_SAY","Friend West",guidFriend))
assert(not say(filter,"CHAT_MSG_WHISPER","Quiet East",guidOff) and not say(filter,"CHAT_MSG_WHISPER","Quiet West",guidOff))
-- An entry saved without a GUID: name match mutes as before, another name does not.
assert(say(filter,"CHAT_MSG_WHISPER","Noguid West",guidB))
assert(not say(filter,"CHAT_MSG_WHISPER","Noguid East",guidB))
-- A GUID known only through lastKnown.guid (record.guid nil) mutes under a new name, not another GUID under the old one.
local lkGuid,lkOther="Player-1234-000000B5","Player-1234-000000B6"
local lk=entry(A,"Seen West",nil)
assert(A.store.observeBlacklist(lk.id,{region=3,name="Seen West",guid=lkGuid,source="Target",at=105,class="MAGE"}))
local lkRec=A.store.get(lk.id)
assert(lkRec.guid==nil and lkRec.lastKnown.guid==lkGuid)
assert(say(filter,"CHAT_MSG_WHISPER","Seen East",lkGuid))
assert(not say(filter,"CHAT_MSG_WHISPER","Seen West",lkOther))
-- Secret or malformed author or GUID stays visible.
for _,bad in ipairs({{sim.secret,guidA},{newName,sim.secret},{"",guidA},{newName,""},{newName,"Creature-0-0-0-0-1-1"},{12,guidA},{newName,12}}) do
    assert(not say(filter,"CHAT_MSG_WHISPER",bad[1],bad[2]))
end
print("RESULT blacklist chat mute rename 1 passed")
