-- Simulated: Signals.guard backs a repeating callback off after it throws; Signals.on guards each handler.
-- The client escalates at 1000 reported errors, so an hour of a persistent throw must stay far below that.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local p,h,e=H.fresh(root)
p.Signals.limits.text,p.Signals.limits.total=math.huge,math.huge -- these cases pin the waits; the session budget has its own spec
local S=p.Signals
check(type(S.guard)=="function" and type(S.setClock)=="function","module exports guard and setClock")

local now=0
local function clockAt() return now end
S.setClock(clockAt)

-- A callback that throws while `broken`; every run and every raised error is counted.
local function rig(args)
    local r={runs=0,errors=0,times={},broken=false}
    function r.call(...)
        local ok=pcall(r.f,...)
        if not ok then r.errors=r.errors+1; r.times[#r.times+1]=now end
        return ok
    end
    r.f=S.guard(function(...)
        r.runs=r.runs+1
        r.last={...}
        if r.broken then error(r.thrown or "boom",0) end
    end,args and args.skipped)
    return r
end

-- Normal path: every call runs, with its arguments, and the clock is never read.
do
    local reads=0
    S.setClock(function() reads=reads+1; return now end)
    local r=rig()
    for i=1,100 do r.call(i,"x") end
    check(r.runs==100 and r.errors==0 and r.last[1]==100 and r.last[2]=="x","a healthy callback runs on every call with its arguments")
    check(reads==0,"a healthy callback never reads the clock")
    check(select("#",r.f(1))==0,"the wrapper returns nothing")
    S.setClock(clockAt)
end

-- Schedule: the first throw costs nothing, then 0.25 s doubling to the cap of 30 s.
do
    now=0
    local r=rig()
    r.broken=true
    local DT=.05
    for _=1,200/DT do r.call(); now=now+DT end
    local expected={0,.25,.5,1,2,4,8,16,30,30,30}
    check(#r.times>#expected,"the persistent throw keeps raising at the capped wait")
    for i,wait in ipairs(expected) do
        local gap=r.times[i+1]-r.times[i]
        check(math.abs(gap-wait)<=DT+.001,"throw "..(i+1).." comes "..wait.." s after the one before (measured "..string.format("%.2f",gap)..")")
    end
end

-- An hour at frame rate: far below the client limit, and the callback works again once the throw stops.
do
    now=0
    local r=rig()
    r.broken=true
    local DT=1/30
    for _=1,3600/DT do r.call(); now=now+DT end
    check(r.errors>=100 and r.errors<=150,"an hour of a persistent per-frame throw raises "..r.errors.." errors")
    check(r.runs==r.errors,"every run of the broken callback is a raised error; the rest are skipped")
    r.broken=false
    local waited=0
    while r.errors==r.runs and waited<31 do
        local before=r.runs
        r.call(); now=now+DT; waited=waited+DT
        if r.runs>before then break end
    end
    check(waited<=30+DT+.001,"the callback runs again within the cap once the throw stops ("..string.format("%.2f",waited).." s)")
    local runs=r.runs
    for _=1,10 do r.call() end
    check(r.runs==runs+10,"and then runs on every call")
end

-- A success resets the back-off: the next throw is a first one again.
do
    now=0
    local r=rig()
    r.broken=true
    for _=1,6 do r.call(); now=now+40 end
    r.broken=false
    now=now+20
    check(r.call(),"the callback recovers")
    r.broken=true
    local runs=r.runs
    r.call(); r.call()
    check(r.runs==runs+2,"after a success the first throw does not wait: the next call runs at once")
    r.call()
    check(r.runs==runs+2,"and the second throw in a row starts again at the first wait")
    now=now+.24; r.call()
    check(r.runs==runs+2,"which is 0.25 s, not the wait the earlier failures had reached")
    now=now+.02; r.call()
    check(r.runs==runs+3,"0.25 s after the throw the callback runs")
end

-- A fault on part of the calls (a success between throws) is still backed off; only a quiet spell ends it.
for _,every in ipairs({2,4}) do
    now=0
    local calls,errors,ran=0,0,0
    local failing=true
    local f=S.guard(function() ran=ran+1; if failing and calls%every==0 then error("part",0) end end)
    for _=1,3600 do
        calls=calls+1
        if not pcall(f) then errors=errors+1 end
        now=now+1
    end
    check(errors>=50 and errors<=150,"one throw in "..every.." calls for an hour raises "..errors.." errors")
    failing=false
    local before=ran
    for _=1,40 do calls=calls+1; f(); now=now+1 end
    check(ran>before,"the callback runs again within the cap once the throw stops")
    -- A quiet spell of 60 s ends the fault: the next throw is a first one again.
    failing=false
    now=now+70
    f()
    failing=true
    calls=0
    pcall(f)
    local again=ran
    pcall(f)
    check(ran==again+1,"after a quiet spell the next throw is a first one again")
end

-- A failure after a quiet spell is a first one again even with no success in between; a fault that keeps failing never restarts.
do
    now=0
    local r=rig()
    r.broken=true
    for _=1,12 do r.call(); now=now+40 end
    local runs=r.runs
    now=now+70
    r.call(); r.call()
    check(r.runs==runs+2,"after a quiet spell without a success two throws in a row run at once")
    r.call()
    check(r.runs==runs+2,"and the third waits again")
    now=0
    local steady=rig()
    steady.broken=true
    local DT=.05
    for _=1,10*60/DT do steady.call(); now=now+DT end
    check(steady.errors>=26 and steady.errors<=28,"ten minutes of a steady fault raise "..steady.errors.." errors, with no restart")
    print("guard steady fault, 600 s in 0.05 s steps: "..steady.errors.." raised errors")
end

-- A throw exactly one quiet spell (60 s) after the last one is a first one again.
do
    now=0
    local r=rig()
    r.broken=true
    r.call(); r.call()
    now=60
    local runs=r.runs
    r.call(); r.call()
    check(r.runs==runs+2,"a throw exactly 60 s after the last starts a new count: the next call runs at once")
end

-- Each guard has its own state.
do
    now=0
    local a,b=rig(),rig()
    a.broken=true
    for _=1,5 do a.call(); b.call() end
    check(a.runs<5 and b.runs==5 and b.errors==0,"one failing callback never holds another")
end

-- The error is raised exactly as thrown.
do
    now=0
    local failure={}
    for _,value in ipairs({"plain message",failure,42}) do
        local r=rig()
        r.broken,r.thrown=true,value
        local ok,err=pcall(r.f)
        check(not ok and rawequal(err,value),"the raised error is the thrown value, unchanged")
        ok,err=pcall(r.f)
        check(not ok and rawequal(err,value),"also on the second throw")
    end
    local plain=rig()
    plain.broken=true
    local _,err=pcall(plain.f)
    check(err=="boom","a string error keeps its message and gains no position")
end

-- A skipped call runs skipped(...) with its arguments; calls that run never do.
do
    now=0
    local log={}
    local r=rig({skipped=function(...) log[#log+1]={...} end})
    r.broken=true
    r.call("a"); r.call("b")
    check(#log==0,"no call is skipped before the second throw")
    r.call("c"); r.call("d")
    check(#log==2 and log[1][1]=="c" and log[2][1]=="d" and r.runs==2,"a skipped call hands its arguments to skipped")
    now=now+1; r.broken=false; r.call("e")
    check(#log==2 and r.runs==3 and r.last[1]=="e","a call that runs does not use skipped")
end

-- Without a readable clock nothing is skipped (today's behaviour).
do
    now=0
    for _,clock in ipairs({false,function() return nil end,function() return "later" end}) do
        S.setClock(clock or nil)
        local r=rig()
        r.broken=true
        for _=1,20 do r.call() end
        check(r.runs==20 and r.errors==20,"an unset or unreadable clock skips nothing")
    end
    S.setClock(clockAt)
    -- A clock that went back by more than the cap cannot hold the callback.
    local r=rig()
    r.broken=true
    now=1000
    for _=1,12 do r.call(); now=now+40 end
    now=now-5000
    local runs=r.runs
    r.call()
    check(r.runs==runs+1,"a clock far behind the last throw does not hold the callback")
end

-- Signals.on: each handler backs off on its own, a skipped emit is silent, and each raised error is reported once.
do
    now=0
    h.errorHandler=function(err) h.reports[#h.reports+1]=err end
    h.reports={}
    local calls={good=0,bad=0}
    local broken=true
    S.on("guarded",function() calls.good=calls.good+1 end)
    S.on("guarded",function() calls.bad=calls.bad+1; if broken then error("handler down",0) end end)
    S.on("guarded",function(...) calls.after=(calls.after or 0)+1; calls.args={...} end)
    local DT=.1
    for _=1,3600/DT do S.emit("guarded","x",7); now=now+DT end
    local emits=3600/DT
    check(calls.good==emits and calls.after==emits and calls.args[2]==7,"the other handlers run on every emit")
    check(#h.reports==calls.bad,"each run of the failing handler is reported exactly once ("..#h.reports.." for "..calls.bad..")")
    check(#h.reports>=100 and #h.reports<=150,"an hour of a persistent handler throw raises "..#h.reports.." reports")
    check(h.reports[1]=="handler down","the report carries the handler's own error")
    broken=false
    local before=#h.reports
    for _=1,400 do S.emit("guarded"); now=now+DT end
    local recovered=calls.bad
    for _=1,10 do S.emit("guarded") end
    check(#h.reports==before and calls.bad==recovered+10,"the handler works again within the cap and reports nothing more")
    h.reports,h.errorHandler={},nil
end

-- Bootstrap reads the session clock: with a manual clock a failing handler waits, and moving the clock releases it.
do
    local config={region=3,time=100}
    local q,s=H.fresh(root,nil,nil,config)
    q.Signals.limits.text,q.Signals.limits.total=math.huge,math.huge -- these cases pin the waits; the session budget has its own spec
    local reports,runs={},0
    s.errorHandler=function(err) reports[#reports+1]=err end
    q.Signals.on("wired",function() runs=runs+1; error("wired down",0) end)
    q.Signals.emit("wired"); q.Signals.emit("wired"); q.Signals.emit("wired")
    check(runs==2 and #reports==2,"the wired clock holds a handler that failed twice in a row")
    config.time=config.time+1
    q.Signals.emit("wired")
    check(runs==3 and #reports==3,"and releases it once the clock has moved past the wait")
    -- No clock to read (GetTime unreadable): nothing is skipped.
    local q2,s2=H.fresh(root)
    q2.Signals.limits.text,q2.Signals.limits.total=math.huge,math.huge -- these cases pin the waits; the session budget has its own spec
    local reports2,runs2={},0
    s2.errorHandler=function(err) reports2[#reports2+1]=err end
    q2.Signals.on("open",function() runs2=runs2+1; error("open down",0) end)
    for _=1,5 do q2.Signals.emit("open") end
    check(runs2==5 and #reports2==5,"with GetTime unreadable every emit still runs the handler")
end

-- guardEach keeps one back-off per event name: the success of another name cannot reset a failing one.
do
    now=0
    local ran={a=0,b=0}
    local broken,errors,seen=true,0,{}
    local each=S.guardEach(function(event,...)
        ran[event]=ran[event]+1
        seen[event]={...}
        if event=="a" and broken then error("a down",0) end
    end)
    for _=1,1800 do
        if not pcall(each,"a",1,2) then errors=errors+1 end
        now=now+1
        each("b","x")
        now=now+1
    end
    check(errors>=100 and errors<=150 and ran.b==1800,"a failing event is backed off while another succeeds in between ("..errors.." errors)")
    check(seen.a[1]==1 and seen.a[2]==2 and seen.b[1]=="x","the key is passed on as the first argument, with the others after it")
    broken=false
    local before=ran.a
    for _=1,40 do each("a"); now=now+1 end
    check(ran.a>before and errors<=150,"the failing event runs again within the cap once the throw stops")
    local log={}
    local kept=S.guardEach(function(event) error("down",0) end,function(event,x) log[#log+1]=event..x end)
    now=1000
    pcall(kept,"e",1); pcall(kept,"e",2); kept("e",3); pcall(kept,"f",4)
    check(table.concat(log," ")=="e3","skipped runs for the skipped event only")
end

print(("RESULT signal guard %d checks passed"):format(count))
