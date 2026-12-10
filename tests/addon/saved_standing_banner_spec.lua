-- A renamed saved Blacklist player (same GUID, new name) still alerts, once, and the banner writes nothing under the new name.
-- Simulated client; no in-game proof.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh,shown=T.check,T.fresh,T.shown

local function same(a,b)
    if type(a)~="table" or type(b)~="table" then return a==b end
    for key,value in pairs(a) do if not same(value,b[key]) then return false end end
    for key in pairs(b) do if a[key]==nil then return false end end
    return true
end

local function world()
    local p,s,e,A=fresh()
    local c={p=p,s=s,e=e,A=A,sounds=0,captures=0}
    e.C_Sound={PlaySoundWithOptions=function() c.sounds=c.sounds+1 end}
    local capture=A.captureBlacklistMetadata
    A.captureBlacklistMetadata=function(...) c.captures=c.captures+1; return capture(...) end
    return c
end
local function leave(c) c.s.units.target=nil; c.s:event("PLAYER_TARGET_CHANGED") end

-- Control: the same player under the saved name reads its metadata.
do
    local c=world()
    c.s:add("Old Blackname","rg")
    c.s:set("target","Old Blackname","rg",true)
    for _=1,6 do c.s:tick(1) end
    check(c.sounds==1 and c.captures>0,"the saved name alerts and captures its metadata")
end

-- Renamed: one alert, no capture, no write, no pending retry, no second alert inside the cooldown.
do
    local c=world()
    c.s:add("Old Blackname","rg",{"fraud"})
    local before=c.A.store.export()
    c.s:set("target","New Blackname","rg",true)
    for _=1,6 do c.s:tick(1) end
    local live=c.e.WhowhoBlacklistLiveBanner
    check(c.sounds==1 and shown(live) and live.character:GetText()=="New Blackname","the renamed player alerts once, under the name seen")
    check(c.captures==0,"no metadata is captured under the new name")
    check(same(c.A.store.export(),before),"the saved book is untouched")
    local R=c.p.BlacklistSightingRead
    local sighting,evidence,memo=R.readSighting("target","Target",c.A.store,3,{},{previous={},requested={}},function() return true end)
    check(sighting and sighting.renamed and evidence==nil and memo==sighting and not sighting.incomplete and not sighting.retry,
        "the read is settled: no evidence, nothing incomplete, no retry")
    for _=1,40 do c.s:tick(1) end
    check(c.captures==0 and c.sounds==1,"no retry runs later")
    leave(c)
    for _=1,3 do c.s:tick(1) end
    c.s:set("target","New Blackname","rg",true)
    for _=1,6 do c.s:tick(1) end
    check(c.sounds==1 and c.captures==0,"seen again inside the cooldown: no second alert")
    check(same(c.A.store.export(),before),"and still nothing written")
end

-- Last seen and the history follow the saved record: a renamed sighting counts for it, under one history entry, and the book
-- is still not written under the new name.
do
    local c=world()
    local rec=c.s:add("Old Blackname","rg",{"fraud"})
    local ledger=c.A.encounterLedger
    c.s:set("target","Old Blackname","rg",true)
    for _=1,8 do c.s:tick(1) end
    leave(c)
    for _=1,40 do c.s:tick(20) end -- past the 10 minute merge window: a second counted sighting
    local first=ledger.latestBlacklistObservation(c.A.store.get(rec.id))
    check(first,"setup: the saved name is seen")
    local before,captured=c.A.store.export(),c.captures
    c.s:set("target","New Blackname","rg",true)
    for _=1,8 do c.s:tick(1) end
    leave(c)
    for _=1,120 do c.s:tick(1) end
    local last=ledger.latestBlacklistObservation(c.A.store.get(rec.id))
    check(last and last>first,"Last seen follows the renamed sighting")
    local groups=ledger.groups(3,c.e.GetServerTime())
    check(#groups==1 and groups[1].count==2 and groups[1].row.name=="New Blackname" and groups[1].row.playerId==rec.id,
        "the history shows one player, under the name seen last")
    check(same(c.A.store.export(),before) and c.captures==captured,"the book is not written under the new name")
    -- The history search finds the entry under every name its rows carry.
    local M,fold=c.p.EncounterModel,c.p.GuildBlacklistName.Key
    check(M.matches(groups[1],fold("Old Blackname")) and M.matches(groups[1],fold("New Blackname")) and not M.matches(groups[1],fold("Other Name")),
        "both the old and the new name find the one entry")
end

-- Inside the merge window a renamed repeat is the same counted sighting: one entry, one count.
do
    local c=world()
    local rec=c.s:add("Old Blackname","rg",{"fraud"})
    c.s:set("target","Old Blackname","rg",true)
    for _=1,8 do c.s:tick(1) end
    leave(c)
    for _=1,120 do c.s:tick(1) end
    c.s:set("target","New Blackname","rg",true)
    for _=1,8 do c.s:tick(1) end
    local groups=c.A.encounterLedger.groups(3,c.e.GetServerTime())
    check(#groups==1 and groups[1].count==1 and groups[1].row.playerId==rec.id,"a renamed repeat inside ten minutes counts once, in one entry")
    check(groups[1].row.name=="New Blackname","while active the entry shows the name seen last")
    leave(c)
    for _=1,60 do c.s:tick(1) end
    groups=c.A.encounterLedger.groups(3,c.e.GetServerTime())
    check(#groups==1 and groups[1].count==1 and groups[1].row.name=="New Blackname","and so does the ended entry")
end

-- A renamed sighting updates the open Blacklist detail's Last seen through blacklistLastSeenChanged.
do
    local c=world()
    local rec=c.s:add("Old Blackname","rg",{"fraud"})
    c.p.Toggle()
    local S=c.p.Shell
    S.SetSection("blacklist")
    S.rows[1]:Click()
    check(S.selected and S.selected.id==rec.id and not S.detail.observation:IsShown(),"setup: the saved entry is selected with no Last seen yet")
    local emitted=0
    c.p.Signals.on("blacklistLastSeenChanged",function() emitted=emitted+1 end)
    c.s:set("target","New Blackname","rg",true)
    for _=1,8 do c.s:tick(1) end
    local seen,zone=c.A.encounterLedger.latestBlacklistObservation(c.A.store.get(rec.id))
    check(seen,"setup: the renamed sighting counts for the record")
    check(emitted>=1,"the renamed sighting emits blacklistLastSeenChanged")
    local want=c.p.FormatDate(seen)
    if zone then want=want.." · "..zone:gsub("|","||") end
    check(S.detail.observation:IsShown() and S.detail.observation:GetText()==want,"and the open detail shows its Last seen")
end

-- Name saved as A (record 1), GUID saved as B (record 2): the GUID decides, so B alerts, under the name seen.
do
    local c=world()
    local a=c.s:add("Alpha Saved","ga",{"spam"})
    local b=c.s:add("Beta Saved","gb",{"fraud"})
    local before=c.A.store.export()
    c.s:set("target","Alpha Saved","gb",true)
    for _=1,6 do c.s:tick(1) end
    local live=c.e.WhowhoBlacklistLiveBanner
    check(c.sounds==1 and shown(live) and live.character:GetText()=="Alpha Saved","one alert, under the name seen")
    check(live.reasons:GetText():find("Scam / trade fraud",1,true) and not live.reasons:GetText():find("Spam",1,true),"with record B's reasons")
    local groups=c.A.encounterLedger.groups(3,c.e.GetServerTime())
    check(#groups==1 and groups[1].row.playerId==b.id and groups[1].row.playerId~=a.id,"recorded under record B, not A")
    check(c.captures==0 and same(c.A.store.export(),before),"and nothing is written")
    leave(c)
    for _=1,200 do c.s:tick(1) end
    c.s:set("target","Alpha Saved","ga",true)
    for _=1,6 do c.s:tick(1) end
    check(c.sounds==2 and live.reasons:GetText():find("Spam",1,true),"the same name with its own GUID alerts as record A")
    c.s:set("target","Alpha Saved","gz",true)
    for _=1,6 do c.s:tick(1) end
    check(c.sounds==2,"the same name with an unsaved GUID is a conflict and alerts nobody")
end

-- A renamed Friend alerts nobody; a name that is another player's GUID conflict alerts nobody.
do
    local c=world()
    c.s:add("Old Friendname","fg",nil,"friend")
    c.s:add("Other Blackname","og")
    c.s:set("target","New Friendname","fg",true)
    for _=1,6 do c.s:tick(1) end
    check(c.sounds==0 and not shown(c.e.WhowhoBlacklistLiveBanner),"a renamed Friend is no alert")
    c.s:set("target","Other Blackname","other-guid",true)
    for _=1,6 do c.s:tick(1) end
    check(c.sounds==0 and not shown(c.e.WhowhoBlacklistLiveBanner),"a Blacklist name under another GUID is no alert")
end

print("RESULT saved-standing-banner simulated "..T.count().." passed")
