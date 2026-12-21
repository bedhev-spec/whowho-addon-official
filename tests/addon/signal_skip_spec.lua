-- Simulated: a signal handler that backs off after repeated errors keeps what a skipped call would lose.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,upvalue=T.check,T.upvalue

local function setUpvalue(fn,key,value)
    for i=1,debug.getinfo(fn,"u").nups do
        if debug.getupvalue(fn,i)==key then debug.setupvalue(fn,i,value); return end
    end
    error("missing upvalue: "..key)
end

-- Signals.on: skipped(...) stands in for a skipped call, false never skips, anything else is refused.
do
    local config={region=3,time=100}
    local q,s=H.fresh(root,nil,nil,config)
    q.Signals.limits.text,q.Signals.limits.total=math.huge,math.huge -- these cases pin the waits; the session budget has its own spec
    local reports={}
    s.errorHandler=function(err) reports[#reports+1]=err end
    local ran,kept={},{}
    local broken=true
    q.Signals.on("kept",function(...) ran[#ran+1]={...}; if broken then error("handler down",0) end end,function(...) kept[#kept+1]={...} end)
    q.Signals.emit("kept","a",1); q.Signals.emit("kept","b",2); q.Signals.emit("kept","c",3)
    check(#ran==2 and #reports==2 and #kept==1 and kept[1][1]=="c" and kept[1][2]==3,
        "a skipped call runs skipped with the emitted arguments, and reports nothing")
    config.time=config.time+1
    broken=false
    q.Signals.emit("kept","d",4)
    check(#ran==3 and ran[3][1]=="d" and #kept==1 and #reports==2,"once the wait ends the handler itself runs again")

    local always={}
    q.Signals.on("exempt",function() always[#always+1]=true; error("exempt down",0) end,false)
    reports={}
    for _=1,6 do q.Signals.emit("exempt") end
    check(#always==6 and #reports==6,"a handler registered with false is never skipped")

    for _,bad in ipairs({"x",true,0,{}}) do
        check(not pcall(q.Signals.on,"refused",function() end,bad),"on refuses a skipped value that is not a function or false")
    end
end

-- A world with the real wiring; `armed` flags throw in a local of the scanner reached through its hooks.
local function world()
    local p,s,e,A=T.fresh()
    local w={p=p,s=s,e=e,A=A,reports={},ran={},armed={}}
    s.errorHandler=function(err) w.reports[#w.reports+1]=err end
    function w.wrap(hook,name,flag)
        local real=upvalue(hook,name)
        setUpvalue(hook,name,function(...)
            w.ran[flag]=(w.ran[flag] or 0)+1
            if w.armed[flag] then error(flag.." throw",0) end
            return real(...)
        end)
    end
    return w
end

-- The nameplate setting carries its value, is emitted per toggle and is never skipped: the last toggle wins.
do
    local w=world()
    local B=w.p.BlacklistBanner
    local nameplates=upvalue(B.sightingsNameplatesChanged,"nameplates")
    w.wrap(B.sightingsNameplatesChanged,"seedPlates","seed")
    w.wrap(B.sightingsNameplatesChanged,"clearPlates","clear")
    w.armed.seed,w.armed.clear=true,true
    local start=nameplates.enabled==true
    w.p.Signals.emit("nameplateSettingChanged",not start)
    w.p.Signals.emit("nameplateSettingChanged",start)
    w.p.Signals.emit("nameplateSettingChanged",not start)
    check(#w.reports==3 and (w.ran.seed or 0)+(w.ran.clear or 0)==3,"each toggle of a failing handler runs and is reported")
    check(nameplates.enabled==not start,"the last toggle is applied even though the handler keeps failing")
    w.armed.seed,w.armed.clear=false,false
    w.p.Signals.emit("nameplateSettingChanged",start)
    check(nameplates.enabled==start and #w.reports==3,"and the next toggle works once the failure stops")
end

-- A skipped guildChanged handler keeps the mark that makes the next scan re-read the plates.
do
    local w=world()
    local B=w.p.BlacklistBanner
    local real=w.A.encounterLedger.revision
    w.A.encounterLedger.revision=function(...)
        if w.armed.scan then error("scan throw",0) end
        return real(...)
    end
    -- Two scans that throw in a row hold the scan back, so the skipped handler's own scan cannot spend the mark.
    w.armed.scan=true
    pcall(w.s.set,w.s,"mouseover",w.s:add("Alpha One","a1").fullName,"a1",true)
    pcall(w.s.set,w.s,"mouseover",nil,nil,true)
    w.reports={}
    w.wrap(B.sightingsGuildChanged,"readSkippedPlates","plates")
    w.armed.plates=true
    w.p.Signals.emit("guildChanged"); w.p.Signals.emit("guildChanged")
    check(#w.reports==2,"fixture: the sightings handler failed twice in a row")
    setUpvalue(B.sightingsGuildSkipped,"guildDirty",false)
    w.p.Signals.emit("guildChanged")
    check(#w.reports==2 and upvalue(B.sightingsGuildSkipped,"guildDirty")==true,"a skipped call keeps the mark for the next scan")
    w.armed.plates,w.armed.scan=false,false
    w.s.advance(1)
    local ran=w.ran.plates
    w.p.Signals.emit("guildChanged")
    check(w.ran.plates==ran+1 and #w.reports==2,"once the wait ends the handler itself runs again")
end

-- A skipped bookChanged handler still asks for a scan, so a plate or episode that changed is read again.
do
    local w=world()
    local B=w.p.BlacklistBanner
    w.wrap(B.sightingsBookChanged,"readSkippedPlates","plates")
    local scans=0
    local real=w.A.encounterLedger.revision
    w.A.encounterLedger.revision=function(...) scans=scans+1; return real(...) end
    w.A.refresh()
    w.armed.plates=true
    w.reports={}
    w.p.Signals.emit("bookChanged"); w.p.Signals.emit("bookChanged")
    check(#w.reports==2 and scans==0,"fixture: the handler failed twice in a row, before any scan")
    w.p.Signals.emit("bookChanged")
    check(#w.reports==2 and scans>0,"a skipped call asks for a scan")
    w.armed.plates=false
    w.s.advance(1)
    local ran=w.ran.plates
    w.p.Signals.emit("bookChanged")
    check(w.ran.plates==ran+1 and #w.reports==2,"once the wait ends the handler itself runs again")
end

-- A player blacklisted during a bookChanged wait while their plate is up is alerted, with no later plate event.
do
    local N=dofile(root.."/tests/addon/nameplate_support.lua")(root)
    local s=N.fresh()
    local p,B=s.e.WhowhoPreview,s.B
    local reports={}
    s.errorHandler=function(err) reports[#reports+1]=err end
    s:add(N.hostile,N.hostileGuid)
    s:plate("nameplate1",N.ally,N.allyGuid,"Alliance")
    check(s.sounds()==0 and not s:live(),"fixture: the unlisted player's plate is up, with no alert")
    local real=upvalue(B.sightingsBookChanged,"readSkippedPlates")
    setUpvalue(B.sightingsBookChanged,"readSkippedPlates",function() error("book throw",0) end)
    p.Signals.emit("bookChanged"); p.Signals.emit("bookChanged")
    check(#reports==2,"fixture: the sightings handler failed twice in a row")
    s:add(N.ally,N.allyGuid)
    check(#reports==2,"the bookChanged of the add is skipped, not reported")
    check(s.sounds()==1 and s:live() and s.e.WhowhoBlacklistLiveBanner.character:GetText()==N.ally,
        "the skipped call still alerts for the visible plate")
    setUpvalue(B.sightingsBookChanged,"readSkippedPlates",real)
end

print(("RESULT signal skip %d checks passed"):format(T.count()))
