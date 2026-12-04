-- Synchronous named signals: lets lower layers notify upper layers without referencing them.
local P=WhowhoPreview
local handlers={}

local Signals={}

-- Time source for guard back-off, set by Bootstrap from a readable GetTime. Unset or unreadable: nothing is skipped.
local clock
function Signals.setClock(fn) clock=fn end

local waitFirst,waitMax=.25,30

-- Wraps a repeating callback (per-frame script, hot event, signal handler). A throw is raised as before. The first
-- one costs nothing (a transient loses no call); from the second in a row calls are skipped for 0.25 s, doubling up
-- to 30 s, so a persistent error stays near 127 an hour (the client escalates at 1000). The first success resets it.
-- The wrapper returns nothing.
-- A skipped call runs skipped(...) when given, for work that must not wait (an event that still needs its scan).
function Signals.guard(fn,skipped)
    local failures,resumeAt=0,0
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
        if ok then failures=0; return end
        failures=failures+1
        local now=clock and clock()
        resumeAt=failures>1 and type(now)=="number" and now+math.min(waitFirst*2^(failures-2),waitMax) or 0
        error(err,0)
    end
end

-- Each handler is guarded on its own: emit reports its raised error once, and a failing one never silences the rest.
function Signals.on(name,fn)
    if type(name)~="string" or type(fn)~="function" then error("Signals.on needs a string name and a function",2) end
    local list=handlers[name]
    if not list then list={}; handlers[name]=list end
    list[#list+1]=Signals.guard(fn)
end

-- Hands an error to the client error handler (error frame, BugGrabber), fetched now: addons replace it after load.
-- Without one the error is raised, so it is never dropped.
function Signals.report(err)
    local handler=type(geterrorhandler)=="function" and geterrorhandler()
    if type(handler)~="function" then error(err,0) end
    pcall(handler,err)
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
