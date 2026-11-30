-- Simulated Forever units, frames and ordinary plate events.
-- The plate seed reads at most 256 frames.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/nameplate_support.lua")(root)
local check,fresh,hostile,hostileGuid=T.check,T.fresh,T.hostile,T.hostileGuid

for _,listed in ipairs({false,true}) do
    local s=fresh()
    if listed then s:add(hostile,hostileGuid) end
    local list={}
    for i=1,300 do
        local token="nameplate"..i
        s:plate(token,"Plate "..i,"Player-701-"..i,"Horde",{noEvent=true})
        list[i]={IsVisible=function() return true end,IsForbidden=function() return false end,GetUnit=function() return token end}
    end
    local asked=0
    for _,frame in ipairs(list) do
        local unit=frame.GetUnit
        frame.GetUnit=function() asked=asked+1; return unit() end
    end
    s.e.C_NamePlate.GetNamePlates=function() return list end
    s:event("ZONE_CHANGED_NEW_AREA")
    check(asked==256,(listed and "a listed book" or "an empty book").." seeds 256 of 300 frames, not "..asked)
end

print(("RESULT simulated Blacklist nameplate seed %d checks passed"):format(T.count()))
