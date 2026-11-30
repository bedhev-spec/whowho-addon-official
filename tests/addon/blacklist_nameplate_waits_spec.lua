-- Simulated Forever units, frames and ordinary plate events.
-- BlacklistPlates retry waits: each unit keeps its own waits while its GUID is unchanged.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/nameplate_support.lua")(root)
local check,plates,allyGuid,hostileGuid=T.check,T.plates,T.allyGuid,T.hostileGuid

local function slot()
    local _,_,ctx,state=plates()
    return ctx.retry,state
end

do
    local retry,state=slot()
    retry.mark("party1")
    state.clock=2
    retry.mark("party1",allyGuid)
    local unit=retry.units.party1
    check(unit.tries==1 and unit.at==3 and unit.guid==allyGuid,"a first GUID for a waiting slot keeps its waits")
    state.clock=3
    retry.mark("party1",allyGuid)
    check(unit.tries==2 and unit.at==9,"the same GUID goes on to the next wait")
end

do
    local retry,state=slot()
    retry.mark("party1",allyGuid)
    state.clock=1
    retry.mark("party1")
    check(retry.units.party1.guid==allyGuid,"a read without a GUID keeps the stored one")
    state.clock=2
    retry.mark("party1",hostileGuid)
    local unit=retry.units.party1
    check(unit.tries==1 and unit.at==5 and unit.guid==hostileGuid,"another player in the slot starts the waits again")
end

print(("RESULT simulated Blacklist plate retry waits %d checks passed"):format(T.count()))
