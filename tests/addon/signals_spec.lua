-- Simulated: the signal bus runs handlers in order, synchronously, and keeps reentrancy simple.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local p=H.fresh(root)
local S=p.Signals
check(type(S)=="table" and type(S.on)=="function" and type(S.emit)=="function","module exports on and emit")

check(pcall(S.emit,"nobody-listens",1,2),"emit without handlers is a no-op")

local log={}
S.on("order",function(...) log[#log+1]="a:"..table.concat({...},",") end)
S.on("order",function(...) log[#log+1]="b:"..table.concat({...},",") end)
S.on("other",function() log[#log+1]="other" end)
S.emit("order","x","y")
check(table.concat(log," ")=="a:x,y b:x,y","handlers run in subscription order with the arguments")
S.emit("order")
check(log[3]=="a:" and #log==4,"emit without arguments passes none")

log={}
S.on("grow",function() log[#log+1]="first"; S.on("grow",function() log[#log+1]="late" end) end)
S.emit("grow")
check(table.concat(log," ")=="first","handler added during emit is not called by that emit")
log={}
S.emit("grow")
check(log[1]=="first" and log[2]=="late","handler added during emit runs on the next emit")

log={}
S.on("outer",function() log[#log+1]="outer1"; S.emit("inner"); log[#log+1]="outer1-end" end)
S.on("outer",function() log[#log+1]="outer2" end)
S.on("inner",function() log[#log+1]="inner" end)
S.emit("outer")
check(table.concat(log," ")=="outer1 inner outer1-end outer2","nested emit runs fully before the outer one continues")
log={}
S.on("self",function(n) log[#log+1]=n; if n<2 then S.emit("self",n+1) end end)
S.emit("self",0)
check(table.concat(log,",")=="0,1,2","nested emit of the same name completes")

log={}
S.on("boom",function() log[#log+1]="before"; error("handler failed") end)
S.on("boom",function() log[#log+1]="after" end)
local ok,err=pcall(S.emit,"boom")
check(not ok and tostring(err):find("handler failed",1,true),"handler error propagates to the emitter")
check(table.concat(log," ")=="before","later handlers of a failed emit do not run")
log={}
S.emit("order","z")
check(log[1]=="a:z" and log[2]=="b:z","other signals still work after an error")

log={}
local twice=function() log[#log+1]="twice" end
S.on("dup",twice)
S.on("dup",twice)
S.emit("dup")
check(table.concat(log," ")=="twice twice","the same function subscribed twice is called twice")
log={}
S.on("falsy",function() log[#log+1]="one"; return false end)
S.on("falsy",function() log[#log+1]="two" end)
S.emit("falsy")
check(table.concat(log," ")=="one two","a handler returning false does not stop later handlers")

for _,args in ipairs({{},{1,function() end},{"n"},{"n",{}},{"n","x"},{{},function() end}}) do
    check(not pcall(S.on,args[1],args[2]),"on rejects invalid arguments")
end

print(("RESULT signals %d checks passed"):format(count))
