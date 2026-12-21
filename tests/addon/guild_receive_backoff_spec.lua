-- Simulated: a throw while a Guild Blacklist peer message is handled backs off instead of repeating per message.
-- An hour of failures runs the handler at the back-off pace, and the session budget lets at most 3 errors of one text out.
local root=arg[1] or "."
local G=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
local check=G.check
local HOUR,CAP=3600,30

local function upvalue(fn,key)
    for i=1,debug.getinfo(fn,"u").nups do
        local name,value=debug.getupvalue(fn,i)
        if name==key then return value,i end
    end
    error("missing upvalue: "..key)
end

-- One guild member; the message handler's state read is replaced by a function that throws while armed.
local function world()
    local b=G.bus()
    local c=b:client("Receiver")
    b:advance(5)
    local node
    for _,frame in ipairs(c.s.nodes) do
        if frame.events.CHAT_MSG_ADDON and frame.scripts.OnEvent then node=frame end
    end
    assert(node,"the Guild Blacklist listener frame")
    local w={b=b,c=c,node=node,errors=0,ran=0,thrown=0,armed=false}
    local receive=upvalue(upvalue(node.scripts.OnEvent,"guardedReceive"),"fn")
    local real,index=upvalue(receive,"currentState")
    debug.setupvalue(receive,index,function(...)
        if w.armed then w.thrown=w.thrown+1; error("state throw",0) end
        w.ran=w.ran+1
        return real(...)
    end)
    -- A valid-looking peer message reaches the state read; anything else returns before it.
    function w.message(valid,hold)
        if not hold then b.time=b.time+1 end
        if not pcall(node.scripts.OnEvent,node,"CHAT_MSG_ADDON","WhowhoGuildBL1",valid and "Q|3:101|1.1" or "junk","GUILD","Peer") then
            w.errors=w.errors+1
        end
    end
    return w
end
local function bounded(w,label)
    check(w.thrown>=50 and w.thrown<=150,label..": an hour of throwing messages runs the failing state read "..w.thrown.." times")
    check(w.errors<=3,label..": and raises "..w.errors.." errors to the client, within the session budget")
end

-- Every message throws: an hour, then the handler works again.
do
    local w=world()
    w.message(true)
    check(w.ran>=1 and w.errors==0,"fixture: a valid message reaches the state read")
    w.armed=true
    for _=1,HOUR do w.message(true) end
    bounded(w,"every message")
    w.armed=false
    local ran,errors,waited=w.ran,w.errors,0
    while w.ran==ran and waited<2*CAP do w.message(true); waited=waited+1 end
    check(w.ran>ran and waited<=CAP+1,"messages are handled again within the cap once the throw stops ("..waited.." s)")
    for _=1,20 do w.message(true) end
    check(w.errors==errors,"and nothing more is raised")
end

-- Messages that return early between the throwing ones do not end the fault.
do
    local w=world()
    w.armed=true
    for _=1,HOUR/2 do w.message(true); w.message(false) end
    bounded(w,"alternating with early returns")
end

-- Only the message branch backs off: the world events keep their state during the wait.
do
    local w=world()
    w.armed=true
    w.message(true,true); w.message(true,true)
    check(w.errors==2,"fixture: two throws in a row start the wait")
    w.armed=false
    local ran=w.ran
    w.message(true,true)
    check(w.ran==ran,"a message during the wait is skipped")
    w.c.s:event("PLAYER_ENTERING_WORLD",true,false)
    check(w.ran>ran,"a world event during the wait still runs")
end

print(("RESULT guild receive back-off %d checks passed"):format(G.count()))
