-- Guild Blacklist use cases for the window: roster records, share after a personal save, save to the guild list. No frames; the window passes its own checks in.
local P = WhowhoPreview
local G = {}
P.GuildBlacklistActions = G
function G.context()
    local backend=P.GuildBlacklist
    if backend then return backend.context() end
end
local guildContext=G.context
local classes=P.GuildBlacklist.classes
-- Class of the personal entry with this name. A GUID that differs from the cached one is another player: no class.
local function personalClass(region,name,guid)
    local store=P.manual.store
    local found=store and store.find(region,name,guid)
    local known=found and found.lastKnown and found.lastKnown.class
    local who=found and found.whoSeen
    local first=known and classes[known.value] and known.value or nil
    return first,who and classes[who.class] and who.class or nil
end
-- Order: personal lastKnown, local cache, shared row, personal Who note.
local function rowClass(region,entry)
    if not P.CharacterName.IsComplete(entry.name) then return entry.class end
    local ledger=P.manual.encounterLedger
    local cached,guid=ledger.guildClass(region,entry.name)
    local seen,who=personalClass(region,entry.name,guid)
    return seen or cached or entry.class or who
end
function G.records()
    local token,status,scope=guildContext()
    if not scope then return {},nil,status end

    local backend=P.GuildBlacklist
    local entries=backend.list()
    local peers=token and backend.peerCount and backend.peerCount(token)
    local records,region={},P.manual.region
    for i,entry in ipairs(entries) do
        local key=P.GuildBlacklistName.Key(entry.name)
        records[i]={id=scope.."\0"..key,scope=scope,searchKey=key,fullName=entry.name,membership="guildBlacklist",
            class=rowClass(region,entry),reasonIds=entry.reasonIds,note=entry.note and backend.canShareNote(entry.note) and entry.note or nil}
    end
    local checked,checkedStatus,checkedScope=guildContext()
    if checkedScope~=scope then return {},nil,checkedStatus end
    return records,scope,checkedStatus,checked==token and peers or nil,checked
end
function G.share(saved,scope,approval)
    local backend=P.GuildBlacklist
    if not approval or not backend or not P.manual.store then return "unavailable" end
    local record=P.manual.store.get(saved.id)
    if not record or record.region~=saved.region or record.fullName~=saved.fullName
        or record.guid~=saved.guid or record.membership~="blacklist" then return "unavailable" end
    -- scope is the guild's read scope; a paused transport resumes with a new write token.
    local token,status,readScope=backend.context()
    if status~="ready" or not token or readScope~=scope then return "unavailable" end
    local ok,result=pcall(backend.share,record,token,approval)
    return ok and result or "unavailable"
end
local guildAddErrors={
    limit="Guild Blacklist is full.",
    invalid_name="Enter two name parts separated by a space.",
    invalid_reasons="Select at least one reason before saving.",
    invalid_note="This note cannot be shared with your guild.",
    self="You can't add your current character.",
}
-- add never returns "deleted"; only share does.
function G.personalSaveMessage(result)
    return result=="limit" and "Saved to your Blacklist. Guild list full."
        or result=="deleted" and "Saved to your Blacklist. Deleted from guild list."
        or "Saved to your Blacklist. Guild sharing unavailable."
end
local personalSaveMessage=G.personalSaveMessage
-- ownsView() is the window's own check (page, editor and list still shown); the caller refreshes the list after a true return.
function G.save(name,reasons,sharedNote,scope,alsoPersonal,note,ownsSave,ownsView)
    local backend=P.GuildBlacklist
    local A=P.manual
    local region=A.region
    local unavailable="Guild Blacklist is unavailable."
    if not backend or not backend.add then return nil,unavailable end
    local personal
    local function ownsPersonal()
        if not personal then return true end
        local current=A.store and A.store.get(personal.id)
        return current and current.region==personal.region and current.fullName==personal.fullName
            and current.guid==personal.guid and current.membership=="blacklist"
    end
    local function ownsGuild()
        if ownsSave and not ownsSave() then return false end
        local current,status,readScope=backend.context()
        local nativeRegion=A.nativeRead.read(GetCurrentRegion)
        return nativeRegion==region and A.region==region and (not ownsSave or ownsSave())
            and current and readScope==scope and status=="ready" and ownsView()
            and ownsPersonal()
    end
    if not ownsGuild() then return nil,unavailable end
    local personalSaved=false
    if alsoPersonal then
        local existing=A.store and A.store.find(A.region,name)
        if existing and existing.membership~="blacklist" then return nil,"Uncheck personal Blacklist or remove the Friends entry first." end
        personal=existing
        if not ownsGuild() then return nil,unavailable end
        if not existing then
            local saved,issue=A.save(nil,"blacklist",name,note,nil,reasons,nil,nil,ownsGuild)
            if not saved then return nil,issue end
            personal=saved
        end
        personalSaved=true
    end
    local ok,result
    -- A paused transport resumes with a new write token; scope still identifies the same guild.
    if ownsGuild() then ok,result=pcall(backend.add,name,reasons,sharedNote,(backend.context()),ownsGuild) end
    -- The third value hands the personal entry to the caller's class lookup, which needs this click.
    if ok and (result=="shared" or result=="unchanged") then return true,nil,personal end
    if personalSaved and ownsPersonal() then
        return nil,personalSaveMessage(result),personal
    end
    return nil,guildAddErrors[result] or unavailable
end
