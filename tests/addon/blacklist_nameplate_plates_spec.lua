-- Simulated Forever units, frames and ordinary plate events.
-- BlacklistPlates contract: guards that Sightings keeps in step with it (world, enabled setting) and plate ownership.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/nameplate_support.lua")(root)
local check,plates,hostile,hostileGuid=T.check,T.plates,T.hostile,T.hostileGuid

local function listed()
    local s,n,ctx,state=plates()
    s:add(hostile,hostileGuid)
    return s,n,ctx,state
end

-- Wraps a client call so its first use also runs fire.
local function onFirst(owner,key,fire)
    local call,fired=owner[key],false
    owner[key]=function(...)
        if not fired then fired=true; fire() end
        return call(...)
    end
end

-- The world and the setting are checked on their own, apart from the revision that Sightings bumps with them.
local changes={
    world=function(_,_,state) state.world=false end,
    enabled=function(_,n) n.enabled=false end,
}
local hooks={
    frame=function(s,fire)
        local reader,read,calls=s.A.unitReader,s.A.unitReader.playerPlate,0
        reader.playerPlate=function(...)
            local frame=read(...)
            calls=calls+1
            if calls==1 then fire() end
            return frame
        end
    end,
    recheck=function(s,fire)
        local reader,read,calls=s.A.unitReader,s.A.unitReader.playerPlate,0
        reader.playerPlate=function(...)
            calls=calls+1
            if calls==2 then fire() end
            return read(...)
        end
    end,
}
for _,hook in ipairs({"frame","recheck"}) do
    for _,change in ipairs({"world","enabled"}) do
        for _,hidden in ipairs({false,true}) do
            if not hidden or hook=="frame" then
                local s,n,ctx,state=listed()
                s:plate("nameplate1",hostile,hostileGuid,"Horde",{noEvent=true,hidden=hidden})
                hooks[hook](s,function() changes[change](s,n,state) end)
                local label=(hidden and "an unreadable " or "a ").."plate overtaken by "..change.." after its "..hook.." read"
                check(not n.remember("nameplate1") and not ctx.plates.nameplate1 and n.count==0,label.." is not remembered")
                check(not next(ctx.retry.plates) and not next(ctx.retry.units),label.." is not retried")
            end
        end
    end
end

do
    local s,n,ctx=listed()
    s:plate("nameplate1",hostile,hostileGuid,"Horde",{noEvent=true,hidden=true})
    check(not n.remember("nameplate1") and ctx.retry.plates.nameplate1 and ctx.retry.units.nameplate1.plate,
        "an unreadable plate nobody overtook is retried")
end

-- A disabled setting reads nothing and keeps what waits.
for _,retry in ipairs({"plates","skipped"}) do
    local s,n,ctx=listed()
    s:plate("nameplate1",hostile,hostileGuid,"Horde",{noEvent=true})
    n.enabled=false
    ctx.retry[retry].nameplate1=true
    local reads,asked=s.reads(),0
    local getFrame=s.e.C_NamePlate.GetNamePlateForUnit
    s.e.C_NamePlate.GetNamePlateForUnit=function(...) asked=asked+1; return getFrame(...) end
    if retry=="plates" then n.retryPlates() else n.readSkipped() end
    check(s.reads()==reads and n.count==0 and asked==0 and ctx.retry[retry].nameplate1,
        "a disabled setting reads no "..(retry=="plates" and "pending" or "skipped").." plate and keeps it waiting")
end

-- A plate is its own while its frame, unit and visibility stay as read.
do
    local s,n,ctx=listed()
    local frame=s:plate("nameplate1",hostile,hostileGuid,"Horde",{noEvent=true})
    n.remember("nameplate1")
    local plate=ctx.plates.nameplate1
    check(n.owns("nameplate1",plate)==true,"a remembered plate owns its frame")
    check(n.owns("nameplate1",{frame=frame})==false,"another plate record for the token does not")
    local frames=s.e.C_NamePlate.GetNamePlates()
    frames.nameplate1={IsVisible=frame.IsVisible,IsForbidden=frame.IsForbidden,GetUnit=frame.GetUnit}
    check(n.owns("nameplate1",plate)==false,"a different frame for the token does not")
    frames.nameplate1=frame
    local asked=0
    local getFrame=s.e.C_NamePlate.GetNamePlateForUnit
    s.e.C_NamePlate.GetNamePlateForUnit=function(...) asked=asked+1; return getFrame(...) end
    check(n.owns("nameplate1",{frame=frame})==false and asked==0,"a stale plate record asks for no frame")
    onFirst(s.e.C_NamePlate,"GetNamePlateForUnit",function() n.forget("nameplate1") end)
    check(n.owns("nameplate1",plate)==false,"a plate forgotten while its frame is read is not owned")
    s.e.C_NamePlate.GetNamePlateForUnit=getFrame
    n.remember("nameplate1")
    plate=ctx.plates.nameplate1
    s.e.C_NamePlate.GetNamePlateForUnit=function() error("restricted") end
    check(n.owns("nameplate1",plate)==nil,"a plate whose frame cannot be read is neither owned nor lost")
end

print(("RESULT simulated Blacklist plates %d checks passed"):format(T.count()))
