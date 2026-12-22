-- Simulated Forever units and frames; a scan that keeps throwing backs off instead of repeating at the poll rate.
-- An hour of failures runs the scan at the back-off pace, and the session budget lets at most 3 errors of one text out.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh,shown=T.check,T.fresh,T.shown
local DT,HOUR,CAP=.05,3600,30

-- One world whose scan throws while armed; every failing scan run is counted with the simulated time it ran at (runTimes), and every
-- error that reaches the caller is counted too (errors, at most 3 per text under the session budget).
local function world()
    local p,s,e,A=fresh()
    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    local w={s=s,e=e,A=A,errors=0,thrown=0,times={},runTimes={},now=0,armed=false}
    w.alpha,w.beta,w.gamma=s:add("Alpha One","a1"),s:add("Beta Two","b2"),s:add("Gamma Three","g3")
    w.sounds=function() return sounds end
    -- The fault lands at the start of the scan, like a throw in its reads (the last-seen check reads the ledger at its end now).
    local real=p.GuildBlacklist.bannerLookup
    p.GuildBlacklist.bannerLookup=function(...)
        if w.armed then w.thrown=w.thrown+1; w.runTimes[w.thrown]=w.now; error("scan throw",0) end
        return real(...)
    end
    function w.try(f,...)
        if not pcall(f,...) then w.errors,w.times[#w.times+1]=w.errors+1,w.now end
    end
    function w.tick() w.now=w.now+DT; w.try(s.tick,s,DT) end
    function w.run(seconds,each)
        for i=1,seconds/DT do
            w.tick()
            if each and i%(1/DT)==0 then each(i*DT) end
        end
    end
    -- The throw stops and a new target appears: it must alert once the current wait ends, within one poll of it.
    function w.recovers(label)
        local e=w.e
        w.armed=false
        local before=w.sounds()
        w.try(s.set,s,"target",w.gamma.fullName,w.gamma.guid,true)
        local waited=0
        while w.sounds()==before and waited<2*CAP do w.tick(); waited=waited+DT end
        local live=e.WhowhoBlacklistLiveBanner
        check(w.sounds()==before+1 and shown(live) and live.character:GetText()=="Gamma Three" and waited<=CAP+.25+2*DT,
            label.." alerts the next target once the wait ends ("..string.format("%.2f",waited).." s)")
        w.run(5)
        check(w.sounds()==before+1,label.." alerts once")
    end
    return w
end

-- An hour of a persistent throw, three ways to keep the scanner working while it fails.
local cases={
    {"mouseover left without an event",function(w)
        w.s:set("mouseover",w.alpha.fullName,w.alpha.guid,true)
        w.run(10)
        w.armed=true
        w.s.units.mouseover=nil
    end,function(w) w.run(HOUR) end,100},
    {"a shown banner",function(w)
        w.s:set("target",w.alpha.fullName,w.alpha.guid,true)
        check(shown(w.e.WhowhoBlacklistLiveBanner),"the banner shows before the throw starts")
        w.s:set("mouseover",w.beta.fullName,w.beta.guid,true)
        w.run(1)
        w.armed=true
        w.s.units.mouseover=nil
    end,function(w) w.run(HOUR) end,100},
    {"a mouseover event every second",function(w)
        w.armed=true
    end,function(w)
        local on
        w.run(HOUR,function()
            on=not on
            w.try(w.s.set,w.s,"mouseover",on and w.alpha.fullName or nil,on and w.alpha.guid or nil,true)
        end)
        w.s.units.mouseover=nil
    end,100},
}
for _,case in ipairs(cases) do
    local w=world()
    case[2](w)
    case[3](w)
    -- The scan runs (and fails) at the back-off pace; the session budget lets at most 3 of those errors out.
    check(w.thrown<=150,case[1]..": an hour of a persistent throw runs the failing scan "..w.thrown.." times")
    check(w.thrown>=case[4],case[1]..": the scanner keeps retrying at the capped wait: "..w.thrown)
    check(w.errors<=3,case[1]..": and raises "..w.errors.." errors to the client, within the session budget")
    w.recovers(case[1])
end

-- The wait doubles per failure in a row from one poll up to the cap.
do
    local w=world()
    w.s:set("mouseover",w.alpha.fullName,w.alpha.guid,true)
    w.run(10)
    w.armed=true
    w.s.units.mouseover=nil
    w.run(200)
    local expected={.25,.5,1,2,4,8,16,CAP,CAP,CAP}
    check(#w.runTimes>#expected,"the persistent throw keeps failing the scan at the capped wait")
    for i,wait in ipairs(expected) do
        local gap=w.runTimes[i+1]-w.runTimes[i]
        check(math.abs(gap-wait)<=2*DT+.001,"failure "..(i+1).." comes "..wait.." s after the one before (measured "..string.format("%.2f",gap)..")")
    end
end

-- A scan that succeeds resets the back-off: a later single failure is a transient again, and the next event scans at once.
do
    local w=world()
    local people={}
    for i,name in ipairs({"Delta","Epsilon","Zeta"}) do
        people[i]={w.s:add(name.." One","p"..i.."a"),w.s:add(name.." Two","p"..i.."b")}
    end
    for round,pair in ipairs(people) do
        w.armed=true
        w.try(w.s.set,w.s,"target",pair[1].fullName,pair[1].guid,true)
        check(w.errors==round,"round "..round..": the first scan fails once")
        w.armed=false
        local before=w.sounds()
        w.s:set("target",pair[2].fullName,pair[2].guid,true)
        check(w.sounds()==before+1,"round "..round..": an event right after one failure alerts at once")
        w.run(40)
    end
end

-- Leaving the world ends the back-off: the new zone does not wait out the old zone's failures.
local function backedOff()
    local w=world()
    w.s:set("mouseover",w.alpha.fullName,w.alpha.guid,true)
    w.run(10)
    w.armed=true
    w.s.units.mouseover=nil
    w.run(45)
    check(w.thrown>=8,"fixture: "..w.thrown.." failures in a row leave a long wait")
    return w
end
local function alertWait(w,before)
    local waited=0
    while w.sounds()==before and waited<2*CAP do w.tick(); waited=waited+DT end
    return waited
end
do
    local w=backedOff()
    w.armed=false
    w.s:event("PLAYER_LEAVING_WORLD"); w.s:event("PLAYER_ENTERING_WORLD")
    -- A hidden target is read again by the frame's first retry, 3 s later; the old wait would hold it.
    local before=w.sounds()
    w.s.units.target={name=w.beta.fullName,guid=w.beta.guid,restricted=true}
    w.s:event("PLAYER_TARGET_CHANGED")
    check(w.sounds()==before,"fixture: the hidden target is not alerted yet")
    w.s.units.target.restricted=nil
    local waited=alertWait(w,before)
    check(w.sounds()==before+1 and waited<=3+2*DT+.001,
        "the frame's retry in the new zone runs on time ("..string.format("%.2f",waited).." s)")
end
do
    local w=backedOff()
    local thrown=w.thrown
    w.s:event("PLAYER_LEAVING_WORLD")
    w.try(w.s.event,w.s,"PLAYER_ENTERING_WORLD")
    check(w.thrown==thrown+1,"the first scan in the new zone runs at once, and fails")
    w.run(5)
    local gap=w.runTimes[thrown+2] and w.runTimes[thrown+2]-w.runTimes[thrown+1]
    check(gap and math.abs(gap-.25)<=2*DT+.001,
        "a first failure in the new zone gets its single retry one poll later (measured "..tostring(gap)..")")
end

print("RESULT blacklist scan back-off simulated "..T.count().." passed; no client capability established")
