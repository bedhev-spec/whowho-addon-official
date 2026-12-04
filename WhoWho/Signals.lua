-- Synchronous named signals: lets lower layers notify upper layers without referencing them.
local P=WhowhoPreview
local handlers={}

local Signals={}

function Signals.on(name,fn)
    if type(name)~="string" or type(fn)~="function" then error("Signals.on needs a string name and a function",2) end
    local list=handlers[name]
    if not list then list={}; handlers[name]=list end
    list[#list+1]=fn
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
