-- Synchronous named signals: lets lower layers notify upper layers without referencing them.
local P=WhowhoPreview
local handlers={}

local Signals={}

-- Time source for guard back-off, set by Bootstrap from a readable GetTime. Unset or unreadable: nothing is skipped.
local clock
function Signals.setClock(fn) clock=fn end

-- quiet: no throw for this long ends a fault; twice the longest wait, or a wait's end would undo the escalation.
local waitFirst,waitMax,quiet=.25,30,60

-- Session budget: the client counts every error handed to its handler, all addons together and shown or not, and at 1000 offers to
-- disable addons. Each text leaves WhoWho at most 3 times and 100 in all; past that an error is only counted in Signals.unreported.
-- This holds for errors that go through Signals (report, try, reporter, emit, guards), each spending here once; a catcher that holds a guard's error reports it as spent.
local limits={text=3,total=100}
local spentBy,spentTotal,other={},0,{}
Signals.limits=limits
Signals.unreported=0
local function hidden(err) return type(issecretvalue)=="function" and issecretvalue(err) end
local function spend(err)
    -- Only a readable string is a key; tables, hidden values and nil share one text.
    local key=other
    if type(err)=="string" and not hidden(err) then key=err end
    local n=spentBy[key] or 0
    if n>=limits.text or spentTotal>=limits.total then Signals.unreported=Signals.unreported+1; return false end
    spentBy[key],spentTotal=n+1,spentTotal+1
    return true
end

-- Wraps a repeating callback: errors still raise; from the 2nd failure calls wait .25 s, doubling to 30 s, until a quiet spell.
-- skipped(...) runs in place of a skipped call. The wrapper returns nothing; past the session budget it returns instead of raising.
local function newGuard(fn,skipped,budgeted)
    local failures,resumeAt,lastFail=0,0,0
    return function(...)
        if failures>0 and clock then
            local now=clock()
            -- A clock that went backwards must not hold the callback for longer than the cap.
            if type(now)=="number" and now<resumeAt and resumeAt-now<=waitMax then
                if skipped then
                    -- A throwing skipped hook is a failure of this guard: spent here, so a catcher can report it as spent.
                    local okSkip,errSkip=pcall(skipped,...)
                    if not okSkip then
                        if budgeted and not spend(errSkip) then return end
                        error(errSkip,0)
                    end
                end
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
        local now=clock and clock()
        -- A failure after a quiet spell is a first one again, though no success came between.
        if failures>0 and type(now)=="number" and now-lastFail>=quiet then failures=0 end
        failures=failures+1
        if type(now)=="number" then lastFail=now end
        resumeAt=failures>1 and type(now)=="number" and now+math.min(waitFirst*2^(failures-2),waitMax) or 0
        if budgeted and not spend(err) then return end
        error(err,0)
    end
end
function Signals.guard(fn,skipped) return newGuard(fn,skipped,true) end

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
    list[#list+1]={run=skipped==false and fn or Signals.guard(fn,skipped),guarded=skipped~=false}
end

-- Hands an error to the client error handler (error frame, BugGrabber), fetched now: addons replace it after load.
-- Without one the error is raised, so it is never dropped (while it is within the session budget).
-- spent: true when err is one a budgeted guard raised (already spent there), so it is not spent again.
function Signals.report(err,spent)
    if not spent and not spend(err) then return end
    local handler=type(geterrorhandler)=="function" and geterrorhandler()
    if type(handler)~="function" then error(err,0) end
    pcall(handler,err)
end

-- One guard per error text, shared by Signals.try and every reporter; texts past the 50th, non-strings and hidden values share one.
local maxTexts=50
local texts,textCount={},0
local function raise(err) error(err,0) end
local shared=newGuard(raise)
local function waitOf(err)
    if type(issecretvalue)=="function" and issecretvalue(err) or type(err)~="string" then return shared end
    local wait=texts[err]
    if not wait and textCount<maxTexts then
        wait=newGuard(raise)
        texts[err],textCount=wait,textCount+1
    end
    return wait or shared
end

-- The guard saves its count before it raises, so a handler that fails again inside cannot loop. Raises only without a handler.
local function hand(err)
    local ok,e=pcall(waitOf(err),err)
    if not ok then Signals.report(e) end
end

-- Report function for a site that must swallow its error (same wait as Signals.try). Never hand it a budgeted guard's error: spent twice.
function Signals.reporter()
    return hand
end

local function settle(ok,...)
    if not ok then pcall(hand,(...)) end
    return ok,...
end
-- pcall for WhoWho's own code: returns what pcall returns and reports a failure. Never raises, whatever the handler does.
-- Do not pass it a function made by Signals.guard: that error is already spent and would be spent again (reported less, never more).
function Signals.try(fn,...)
    return settle(pcall(fn,...))
end

-- A handler added during an emit waits for the next one; a nested emit runs fully before the outer continues.
-- A failing handler is reported and does not stop the emitter or the other handlers.
function Signals.emit(name,...)
    local list=handlers[name]
    if not list then return end
    for i=1,#list do
        local ok,err=pcall(list[i].run,...)
        if not ok then Signals.report(err,list[i].guarded) end
    end
end

P.Signals=Signals
