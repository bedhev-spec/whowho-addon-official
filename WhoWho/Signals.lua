-- Synchronous named signals: lets lower layers notify upper layers without referencing them.
local P=WhowhoPreview
local handlers={}

local Signals={}

-- Time source for guard back-off, set by Bootstrap from a readable GetTime. Unset or unreadable: nothing is skipped.
local clock
function Signals.setClock(fn) clock=fn end

-- quiet: no throw for this long ends a fault; twice the longest wait, or a wait's end would undo the escalation.
local waitFirst,waitMax,quiet=.25,30,60

-- Wraps a repeating callback: errors still raise; from the 2nd failure calls wait .25 s, doubling to 30 s, until a quiet spell.
-- skipped(...) runs in place of a skipped call. The wrapper returns nothing.
function Signals.guard(fn,skipped)
    local failures,resumeAt,lastFail=0,0,0
    return function(...)
        if failures>0 and clock then
            local now=clock()
            -- A clock that went backwards must not hold the callback for longer than the cap.
            if type(now)=="number" and now<resumeAt and resumeAt-now<=waitMax then
                if skipped then skipped(...) end
                return
            end
        end
        local ok,err=pcall(fn,...)
        if ok then
            -- A success among throws (a fault on part of the calls) does not end the fault; only a quiet spell does.
            if failures>0 then
                local now=clock and clock()
                if type(now)~="number" or now-lastFail>=quiet or now<lastFail then failures=0 end
            end
            return
        end
        failures=failures+1
        local now=clock and clock()
        if type(now)=="number" then lastFail=now end
        resumeAt=failures>1 and type(now)=="number" and now+math.min(waitFirst*2^(failures-2),waitMax) or 0
        error(err,0)
    end
end

-- One guard per event name, which comes first: the wait of a failing event never holds the others.
function Signals.guardEach(fn,skipped)
    local each={}
    return function(event,...)
        local g=each[event]
        if not g then g=Signals.guard(fn,skipped); each[event]=g end
        g(event,...)
    end
end

-- Each handler is guarded on its own (emit reports its raised error once). skipped(...) keeps what a skipped call would lose;
-- false leaves a rare, user-driven handler unguarded.
function Signals.on(name,fn,skipped)
    if type(name)~="string" or type(fn)~="function" then error("Signals.on needs a string name and a function",2) end
    if skipped~=nil and skipped~=false and type(skipped)~="function" then error("Signals.on skipped must be a function or false",2) end
    local list=handlers[name]
    if not list then list={}; handlers[name]=list end
    list[#list+1]=skipped==false and fn or Signals.guard(fn,skipped)
end

-- Hands an error to the client error handler (error frame, BugGrabber), fetched now: addons replace it after load.
-- Without one the error is raised, so it is never dropped.
function Signals.report(err)
    local handler=type(geterrorhandler)=="function" and geterrorhandler()
    if type(handler)~="function" then error(err,0) end
    pcall(handler,err)
end

-- Report function for a site that must swallow its error: same back-off as a guard, so a persistent fault is not reported per call.
function Signals.reporter()
    local raise=Signals.guard(function(err) error(err,0) end)
    return function(err)
        local ok,e=pcall(raise,err)
        if not ok then Signals.report(e) end
    end
end

-- A handler added during an emit waits for the next one; a nested emit runs fully before the outer continues.
-- A failing handler is reported and does not stop the emitter or the other handlers.
function Signals.emit(name,...)
    local list=handlers[name]
    if not list then return end
    for i=1,#list do
        local ok,err=pcall(list[i],...)
        if not ok then Signals.report(err) end
    end
end

P.Signals=Signals
