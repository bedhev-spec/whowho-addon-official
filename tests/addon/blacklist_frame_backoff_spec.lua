-- Simulated: a throw in the scanner's frame work or in its hot events backs off instead of repeating every frame or event.
-- The client counts every reported error and escalates at 1000, so an hour of failures must stay far below that.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh,shown,upvalue=T.check,T.fresh,T.shown,T.upvalue
local N=dofile(root.."/tests/addon/nameplate_support.lua")(root)
local DT,HOUR,CAP=.05,3600,30

local function setUpvalue(fn,key,value)
    for i=1,debug.getinfo(fn,"u").nups do
        if debug.getupvalue(fn,i)==key then debug.setupvalue(fn,i,value); return end
    end
    error("missing upvalue: "..key)
end

-- One world; every raised error is counted. The throws are armed by flags, so the scanner code itself is the real one.
local function world()
    local p,s,e,A=fresh()
    p.Signals.limits.text,p.Signals.limits.total=math.huge,math.huge -- these cases pin the waits; the session budget has its own spec
    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    local w={p=p,s=s,e=e,A=A,errors=0,now=0,armed={}}
    w.alpha,w.beta,w.gamma=s:add("Alpha One","a1"),s:add("Beta Two","b2"),s:add("Gamma Three","g3")
    w.sounds=function() return sounds end
    function w.try(f,...)
        if not pcall(f,...) then w.errors=w.errors+1; return false end
        return true
    end
    function w.tick() w.now=w.now+DT; w.try(s.tick,s,DT) end
    function w.run(seconds,each)
        for i=1,seconds/DT do
            w.tick()
            if each and i%(1/DT)==0 then each(i*DT) end
        end
    end
    -- The observer's hot event branch reads this field of the retry table.
    function w.wrapHover(flag)
        local retry=upvalue(s.observer:GetScript("OnEvent"),"retry")
        local real=retry.idleHover
        retry.idleHover=function(...)
            w.hovers=(w.hovers or 0)+1
            if w.armed[flag] then error(flag.." throw",0) end
            return real(...)
        end
    end
    return w
end

-- The frame work of a scanner that stays busy because a plate is tracked. Throws are armed by a flag on a local it calls.
local function plateWorld()
    local s=N.fresh()
    s.e.WhowhoPreview.Signals.limits.text,s.e.WhowhoPreview.Signals.limits.total=math.huge,math.huge -- these cases pin the waits; the session budget has its own spec
    s:add(N.ally,N.allyGuid); s:add(N.hostile,N.hostileGuid)
    s:plate("nameplate1",N.ally,N.allyGuid,"Alliance")
    local w={s=s,errors=0,clean=0,armed=false}
    function w.run(seconds)
        for _=1,seconds/DT do
            if not pcall(s.tick,s,DT) then w.errors=w.errors+1 end
        end
    end
    local update=assert(s.observer:GetScript("OnUpdate"),"a tracked plate keeps the scanner updating")
    local frame=upvalue(upvalue(update,"guardedFrame"),"fn")
    local real=upvalue(frame,"expireEpisodes")
    setUpvalue(frame,"expireEpisodes",function(...)
        if w.armed then error("expiry throw",0) end
        w.clean=w.clean+1
        return real(...)
    end)
    return w
end

-- A throw outside sample() in the frame work: an hour of it, then the frame work and its alerts come back.
do
    local w=plateWorld()
    w.run(10)
    check(w.clean>0 and w.errors==0,"fixture: the frame work runs cleanly while nothing throws")
    w.armed=true
    w.run(HOUR)
    check(w.errors>=100 and w.errors<=150,"an hour of a throw in the frame work raises "..w.errors.." errors, far below the client limit of 1000")
    w.armed=false
    local errors,clean=w.errors,w.clean
    local waited=0
    while w.clean==clean and waited<2*CAP do w.run(DT); waited=waited+DT end
    check(w.clean>clean and waited<=CAP+.25+2*DT,"the frame work runs again once the wait ends ("..string.format("%.2f",waited).." s)")
    local before=w.s.sounds()
    w.s:plate("nameplate2",N.hostile,N.hostileGuid,"Horde")
    check(w.s.sounds()==before+1 and w.s:live(),"and a new plate alerts")
    w.run(20)
    check(w.errors==errors,"and raises nothing more")
end

-- The first throw in the frame work costs no frame: a transient is retried on the next one.
do
    local w=plateWorld()
    w.armed=true
    w.run(DT)
    w.armed=false
    local clean=w.clean
    w.run(DT)
    check(w.errors==1 and w.clean==clean+1,"after one throw the next frame runs the frame work")
end

-- A throw before the scan in the hot event branch: an hour of mouseover events once a second, then it works again.
do
    local w=world()
    w.wrapHover("hover")
    w.armed.hover=true
    local on
    w.run(HOUR,function()
        on=not on
        w.try(w.s.set,w.s,"mouseover",on and w.alpha.fullName or nil,on and w.alpha.guid or nil,true)
    end)
    check(w.errors>=100 and w.errors<=150,"an hour of events with a throwing branch raises "..w.errors.." errors, far below the client limit of 1000")
    w.s.units.mouseover=nil
    w.armed.hover=false
    local errors,hovers=w.errors,w.hovers
    for _=1,2*CAP do
        w.try(w.s.set,w.s,"mouseover",nil,nil,true)
        w.run(1)
    end
    check(w.errors==errors and w.hovers>hovers,"the branch runs again after the throw stops, without a new error")
end

-- A throw only in mouseover events is backed off while the zone events between them are never held.
do
    local w=world()
    w.wrapHover("hover")
    w.armed.hover=true
    local seeds=0
    local onEvent=w.s.observer:GetScript("OnEvent")
    local real=upvalue(upvalue(upvalue(upvalue(onEvent,"onWorldEvent"),"guardedWorldEvent"),"fn"),"seedPlates")
    setUpvalue(onEvent,"seedPlates",function(...) seeds=seeds+1; return real(...) end)
    for _=1,HOUR/2 do
        w.run(1)
        w.try(w.s.set,w.s,"mouseover",w.alpha.fullName,w.alpha.guid,true)
        w.run(1)
        w.try(w.s.event,w.s,"ZONE_CHANGED_NEW_AREA")
    end
    check(w.errors>=100 and w.errors<=150,"mouseover throws between zone events raise "..w.errors.." errors in an hour")
    check(seeds==HOUR/2,"the wait of the mouseover events never holds the zone events")
end

-- An event skipped by the back-off still gets its scan, so the alert does not wait for the end of the wait.
do
    local w=world()
    w.wrapHover("hover")
    w.armed.hover=true
    w.try(w.s.set,w.s,"mouseover",w.alpha.fullName,w.alpha.guid,true)
    w.try(w.s.set,w.s,"mouseover",nil,nil,true)
    check(w.errors==2,"fixture: two throws in a row start the wait")
    local before=w.sounds()
    check(w.try(w.s.set,w.s,"mouseover",w.gamma.fullName,w.gamma.guid,true),"an event during the wait raises nothing")
    check(w.sounds()==before+1 and shown(w.e.WhowhoBlacklistLiveBanner),"and still alerts at once")
end

-- The world branches are never held: leaving the world during the wait still clears the banner.
do
    local w=world()
    w.s:set("target",w.alpha.fullName,w.alpha.guid,true)
    local live=w.e.WhowhoBlacklistLiveBanner
    check(shown(live),"fixture: the banner shows")
    w.wrapHover("hover")
    w.armed.hover=true
    w.try(w.s.set,w.s,"mouseover",w.beta.fullName,w.beta.guid,true)
    w.try(w.s.set,w.s,"mouseover",nil,nil,true)
    w.try(w.s.event,w.s,"PLAYER_LEAVING_WORLD")
    check(w.errors==2 and not shown(live),"leaving the world during the wait is not skipped")
    w.armed.hover=false
    w.s:event("PLAYER_ENTERING_WORLD")
    w.s:set("target",w.gamma.fullName,w.gamma.guid,true)
    check(shown(live) and live.character:GetText()=="Gamma Three","and entering the world is not skipped either")
end

-- A Test banner resume survives an event the scan back-off gates, and is spent by the scan that follows.
do
    local w=world()
    local real=w.A.encounterLedger.revision
    w.A.encounterLedger.revision=function(...)
        if w.armed.scan then error("scan throw",0) end
        return real(...)
    end
    w.s:set("target",w.alpha.fullName,w.alpha.guid,true)
    w.s:set("mouseover",w.beta.fullName,w.beta.guid,true)
    w.armed.scan=true
    -- The failed scan's own flush throws the same error: it is reported, the scan's error is the one raised.
    local told,standard={},w.s.errorHandler
    w.s.errorHandler=function(err) told[#told+1]=err end
    w.try(w.s.set,w.s,"mouseover",w.gamma.fullName,w.gamma.guid,true)
    w.try(w.s.set,w.s,"mouseover",w.beta.fullName,w.beta.guid,true)
    check(w.errors==2,"fixture: two scan throws in a row start the wait")
    -- The Test banner closes during the wait: the next scan resumes, and an event meanwhile must not spend that.
    local sightingsTestChanged=w.p.BlacklistBanner.sightingsTestChanged
    sightingsTestChanged()
    check(upvalue(sightingsTestChanged,"resumeTest")==true,"fixture: the closed Test banner asks the next scan to resume")
    check(w.try(w.s.set,w.s,"mouseover",w.gamma.fullName,w.gamma.guid,true),"an event during the wait raises nothing")
    check(upvalue(sightingsTestChanged,"resumeTest")==true,"a gated event keeps the resume for the scan that follows")
    w.armed.scan=false
    w.s.errorHandler=standard
    check(#told>=1 and told[1]=="scan throw","the flush after each failed scan reports its own failure")
    w.run(2*CAP)
    check(upvalue(sightingsTestChanged,"resumeTest")==false,"the scan after the wait spends it")
end

-- The Test banner's motion throws on every frame: it backs off, and the banner still ends on time.
do
    local p,s,e=fresh()
    p.Signals.limits.text,p.Signals.limits.total=math.huge,math.huge -- these cases pin the waits; the session budget has its own spec
    p.BlacklistBanner.toggleTest()
    local test=e.WhowhoBlacklistTestBanner
    check(shown(test),"fixture: the Test banner shows")
    local armed,errors,calls=true,0,0
    test.more.SetText=function() calls=calls+1; if armed then error("motion throw",0) end end
    local update=test:GetScript("OnUpdate")
    for _=1,9*30 do
        s.advance(1/30)
        if not pcall(update,test,1/30) then errors=errors+1 end
    end
    check(errors>=3 and errors<=10,"the Test banner motion raises "..errors.." errors while it throws, not one per frame")
    check(not shown(test),"the banner still ends at its hold time while the motion throws")
end

print("RESULT blacklist frame back-off simulated "..T.count().." passed; no client capability established")
