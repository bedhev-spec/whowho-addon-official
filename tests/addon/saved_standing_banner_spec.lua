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
