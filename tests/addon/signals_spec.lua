-- Simulated: the signal bus runs handlers in order, synchronously, and keeps reentrancy simple.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local p,h,e=H.fresh(root)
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

-- A failing handler is reported to the client error handler; the emitter and the other handlers carry on.
log={}
local reports={}
h.errorHandler=function(err) reports[#reports+1]=err end
local failure={}
S.on("boom",function() log[#log+1]="before"; error(failure) end)
S.on("boom",function() log[#log+1]="after" end)
local ok,err=pcall(S.emit,"boom")
check(ok and err==nil,"emit returns normally when a handler fails")
check(#reports==1 and reports[1]==failure,"a failing handler is reported once, with its own error")
check(table.concat(log," ")=="before after","later handlers of a failed emit still run, in order")
log={}
S.emit("order","z")
check(log[1]=="a:z" and log[2]=="b:z" and #reports==1,"other signals still work after an error")
S.emit("boom")
check(#reports==2 and table.concat(log," ")=="a:z b:z before after","the same handler is reported again on the next emit")
log,reports={},{}
S.on("text",function() error("plain message",0) end)
S.emit("text")
check(#reports==1 and reports[1]=="plain message","a string error keeps its message")
log={}
S.on("nested-fail",function() log[#log+1]="inner" ; error(failure) end)
S.on("outer-ok",function() log[#log+1]="o1"; S.emit("nested-fail"); log[#log+1]="o1-end" end)
S.on("outer-ok",function() log[#log+1]="o2" end)
reports={}
S.emit("outer-ok")
check(table.concat(log," ")=="o1 inner o1-end o2" and #reports==1 and reports[1]==failure,
    "a failing nested handler is reported once and neither emit stops")

-- The error handler is looked up when the error is reported, never kept from an earlier one.
local first,second={},{}
h.errorHandler=function(err) first[#first+1]=err end
S.emit("boom")
h.errorHandler=function(err) second[#second+1]=err end
S.emit("boom")
check(#first==1 and #second==1,"each report goes to the error handler installed at that moment")
-- A broken error handler cannot stop the other handlers.
log={}
h.errorHandler=function() error("handler of errors failed") end
check(pcall(S.emit,"boom") and table.concat(log," ")=="before after","a failing error handler does not stop the emit")

-- Without an error handler the error reaches the emitter: it is never dropped.
h.errorHandler=function(err) reports[#reports+1]=err end
e.geterrorhandler=nil
log,reports={},{}
ok,err=pcall(S.emit,"boom")
check(not ok and err==failure and #reports==0,"without an error handler the original error reaches the emitter")
e.geterrorhandler=function() return nil end
ok,err=pcall(S.emit,"text")
check(not ok and err=="plain message","an error handler lookup returning nothing is treated as missing")
e.geterrorhandler=function() return h.errorHandler end
reports={}
S.report(failure)
check(#reports==1 and reports[1]==failure,"report passes the error to the handler as it is")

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
