-- Simulated: the signal bus runs handlers in order, synchronously, and keeps reentrancy simple.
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

-- Signals.try: the results of pcall, a report on failure, and never a raise.
local now=0
S.setClock(function() return now end)
local function heard()
    local list={}
    h.errorHandler=function(err) list[#list+1]=err end
    return list
end
do
    local list=heard()
    check(select("#",S.try(function() end))==1,"try of a function returning nothing gives only true")
    local packed=table.pack(S.try(function(...) return ...,nil,"c",nil end,"a",nil))
    check(packed.n==5 and packed[1]==true and packed[2]=="a" and packed[3]==nil and packed[4]=="c" and packed[5]==nil,"try returns what pcall returns, nil in the middle and at the end included")
    check(select("#",S.try(function() return nil end))==2,"a single nil result stays one value")
    local boom={}
    local ok,err=S.try(function() error(boom) end)
    check(ok==false and rawequal(err,boom) and #list==1 and rawequal(list[1],boom),"a failure returns false and the error, and the handler hears the same value")
    ok,err=S.try(function() error("plain",0) end)
    check(ok==false and err=="plain" and list[2]=="plain","a string error is reported as thrown")
    check(select("#",S.try(error,"x",0))==2,"a failure returns exactly false and the error")
    check(S.try(function(a,b) return a+b end,2,3) and select(2,S.try(function(a,b) return a+b end,2,3))==5,"try passes its arguments on")
    h.errorHandler=nil
end

-- Without an error handler, and with one that raises, try raises nothing and the caller keeps its result.
do
    now=1000
    h.errorHandler=nil
    local ok,err=S.try(function() error("no handler",0) end)
    check(ok==false and err=="no handler","without an error handler try returns the failure")
    now=2000
    h.errorHandler=function() error("handler down",0) end
    ok,err=S.try(function() error("handler throws",0) end)
    check(ok==false and err=="handler throws","with a raising handler try returns the failure")
    -- A handler that fails again inside, on the same error and on another one: the wait is already updated, so it ends.
    now=3000
    local calls=0
    h.errorHandler=function(e1)
        calls=calls+1
        S.try(function() error(e1,0) end)
        S.try(function() error("another",0) end)
    end
    ok=S.try(function() error("again",0) end)
    check(ok==false and calls>=2 and calls<=6,"a handler that fails again inside ends ("..calls.." calls)")
    h.errorHandler=nil
end

-- The wait is per error text: A does not hide B, and the reporter shares it with try.
do
    now=10000
    local list=heard()
    local report=S.reporter()
    for _=1,1000 do report("per-text A") end
    check(#list==2,"1000 reports of one text at one instant reach the handler twice ("..#list..")")
    report("per-text B")
    check(#list==3 and list[3]=="per-text B","another text is reported at once")
    S.try(function() error("per-text A",0) end)
    check(#list==3,"try shares the wait of the reporter for the same text")
    S.try(function() error("per-text C",0) end)
    check(#list==4,"and reports a new text")
    h.errorHandler=nil
end

-- The reproduction: ten reports of A 31 s apart, an hour of quiet, A, then B 1 s later and B again 10 s later.
for _,mode in ipairs({"reporter","try"}) do
    now=20000
    local list=heard()
    local function fire(text)
        if mode=="reporter" then S.reporter()(text) else S.try(function() error(text,0) end) end
    end
    local A,B="repro A "..mode,"repro B "..mode
    for _=1,10 do fire(A); now=now+31 end
    check(#list==10,mode..": ten reports of A, each after its wait, all heard")
    now=now+3600
    fire(A)
    check(#list==11 and list[11]==A,mode..": after an hour of quiet A is reported at once")
    now=now+1; fire(B)
    check(#list==12 and list[12]==B,mode..": B is reported at once")
    now=now+10; fire(B)
    check(#list==13 and list[13]==B,mode..": B again 10 s later is reported (its second report)")
    h.errorHandler=nil
end

-- A fault that keeps failing stays limited for 10 minutes, and never restarts its count (the quiet minute is never reached).
for _,mode in ipairs({"reporter","try"}) do
    now=50000
    local list=heard()
    local text="steady "..mode
    local function fire()
        if mode=="reporter" then S.reporter()(text) else S.try(function() error(text,0) end) end
    end
    local seconds=0
    local DT=.05
    while seconds<600 do fire(); now=now+DT; seconds=seconds+DT end
    check(#list>=26 and #list<=28,mode..": ten minutes of one failing text reached the handler "..#list.." times")
    print(mode.." steady fault, 600 s in "..DT.." s steps: "..#list.." reports")
    -- The first two at once, then .25 s doubling to 30 s: no burst of two at once after the first.
    local last=#list
    now=now+61
    fire(); fire()
    check(#list==last+2,mode..": after a quiet minute the text is reported at once again, twice")
    h.errorHandler=nil
end

-- More than 50 texts: each of the first 50 has its wait; the rest share one. A table or hidden error shares it too.
do
    -- A fresh module: the texts of the cases above would use up the 50.
    local q,qh=H.fresh(root)
    q.Signals.limits.text,q.Signals.limits.total=math.huge,math.huge -- these cases pin the waits; the session budget has its own spec
    local list={}
    qh.errorHandler=function(err) list[#list+1]=err end
    local base=0
    local clock=0
    q.Signals.setClock(function() return clock end)
    local T=q.Signals
    for i=1,60 do T.try(function() error("many "..i,0) end) end
    check(#list==52,"60 distinct texts at one instant reach the handler 52 times: 50 own waits and 2 on the shared one ("..#list..")")
    base=#list
    for _=1,5 do T.try(function() error("many 1",0) end) end
    check(#list==base+1,"a remembered text keeps its own wait: its second report only")
end

-- Hidden and table errors: the handler hears the value unchanged; it is never compared, concatenated, converted or used as a key.
do
    now=95000
    local list=heard()
    local trap=function() error("a hidden value was used",0) end
    local secret=setmetatable(h.secret,{__tostring=trap,__concat=trap,__eq=trap,__lt=trap,__le=trap,__len=trap,__call=trap,__index=trap,__newindex=trap})
    local calls=0
    for _=1,5 do
        local ok,err=S.try(function() error(secret,0) end)
        calls=calls+1
        check(ok==false and rawequal(err,secret),"try returns the hidden error unchanged")
    end
    check(#list==2 and rawequal(list[1],secret) and rawequal(list[2],secret),"the hidden error reaches the handler unchanged, within the shared wait")
    local report=S.reporter()
    report(secret)
    local plain={}
    now=now+1
    S.try(function() error(plain,0) end)
    check(rawequal(list[#list],plain),"a table error is reported unchanged")
    check(calls==5,"fixture: five hidden failures ran")
    h.errorHandler=nil
end

-- An unreadable clock keeps today's behavior: nothing waits.
do
    for _,clock in ipairs({false,function() return nil end,function() return "later" end}) do
        S.setClock(clock or nil)
        local list=heard()
        for _=1,20 do S.try(function() error("clockless "..tostring(clock),0) end) end
        check(#list==20,"without a readable clock every failure is reported")
        h.errorHandler=nil
    end
    S.setClock(function() return now end)
end

-- Errors that share one wait: flagged strings (hidden values) and tables take none of the 50 places of their own.
for _,kind in ipairs({"hidden","table"}) do
    local q,qh,qe=H.fresh(root)
    q.Signals.limits.text,q.Signals.limits.total=math.huge,math.huge -- these cases pin the waits; the session budget has its own spec
    local list={}
    qh.errorHandler=function(err) list[#list+1]=err end
    q.Signals.setClock(function() return 0 end)
    if kind=="hidden" then qe.issecretvalue=function(v) return type(v)=="string" and v:find("^hidden")~=nil end end
    local sent={}
    for i=1,5 do
        sent[i]=kind=="hidden" and "hidden "..i or {}
        q.Signals.try(function() error(sent[i],0) end)
    end
    check(#list==2 and rawequal(list[1],sent[1]) and rawequal(list[2],sent[2]),kind..": five different errors at one instant reach the handler twice, unchanged")
    for i=1,50 do q.Signals.try(function() error("plain "..i,0) end) end
    check(#list==52,kind..": afterwards 50 normal texts each still have their own wait ("..#list..")")
end

print(("RESULT signals %d checks passed"):format(count))
