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

-- A handler added during an emit waits for the next one; a nested emit runs fully before the outer continues.
function Signals.emit(name,...)
    local list=handlers[name]
    if not list then return end
    for i=1,#list do list[i](...) end
end

P.Signals=Signals
