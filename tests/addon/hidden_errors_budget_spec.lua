-- Simulated: the session budget of Signals. One error text leaves WhoWho at most 3 times and 100 errors in all, however long a fault
-- lasts; past that an error is only counted in Signals.unreported. The client counts every error of the session, all addons together.
local root=arg[1] or "."
local K=dofile(root.."/tests/addon/hidden_errors_support.lua")()
local check=K.check
local H=dofile(root.."/tests/addon/harness.lua")
local HOUR=3600

-- A fresh module with a collecting error handler and a clock the spec moves. Returns the module, the list heard, and a function setting the time.
local function session(unreadableClock)
    local p,s,e=H.fresh(root)
    local heard,now={},0
    s.errorHandler=function(err) heard[#heard+1]=err end
    if unreadableClock then p.Signals.setClock(nil) else p.Signals.setClock(function() return now end) end
    return p.Signals,heard,function(value) now=value end,s,e,p
end

-- One fault that never ends, one simulated hour at 10 calls per second (3 are spent in the first second; the rest of the hour cannot add),
-- through each way out.
local PATHS={
    try=function(S) return function() S.try(function() error("fault",0) end) end end,
    reporter=function(S) local r=S.reporter(); return function() r("fault") end end,
    emit=function(S) S.on("flood",function() error("fault",0) end); return function() S.emit("flood") end end,
}
for _,name in ipairs({"try","reporter","emit"}) do
    local S,heard,at=session()
    local call=PATHS[name](S)
    for i=0,HOUR*10-1 do at(i/10); call() end
    check(#heard>=1 and #heard<=3,name..": an hour of one fault reaches the handler at most 3 times ("..#heard..")")
    check(S.unreported>0,name..": the rest is counted")
    print(name.." 1 h at 10 per second: "..#heard.." reports, "..S.unreported.." counted")
end
do
    -- A guard raises to its caller: those raises are the client-bound errors.
    local S,_,at=session()
    local g=S.guard(function() error("fault",0) end)
    local raised=0
    for i=0,HOUR*10-1 do at(i/10); if not pcall(g) then raised=raised+1 end end
    check(raised>=1 and raised<=3,"guard: an hour of one fault raises at most 3 times ("..raised..")")
    print("guard 1 h at 10 per second: "..raised.." raised, "..S.unreported.." counted")
end

-- 200 different texts: exactly 100 leave, the rest is counted (61 s apart, so no wait holds a text back).
do
    local S,heard,at=session()
    for i=1,200 do at(i*61); S.try(function() error("text "..i,0) end) end
    check(#heard==100 and S.unreported==100,"200 different texts: 100 leave and 100 are counted ("..#heard.." and "..S.unreported..")")
    for i,err in ipairs(heard) do if err~="text "..i then check(false,"the first 100 texts are the ones that leave") end end
end

-- Without a readable clock the budget still holds: no wait, still 3 per text and 100 in all.
do
    local S,heard=session(true)
    for _=1,1000 do S.try(function() error("clockless",0) end) end
    check(#heard==3 and S.unreported==997,"an unreadable clock: 3 of 1000 reports leave, the rest is counted ("..#heard..")")
    for i=1,300 do S.try(function() error("clockless "..i,0) end) end
    check(#heard==100,"and 100 in all ("..#heard..")")
end

-- Texts that are not readable strings are one text: tables, hidden strings, nil.
do
    local S,heard,at,_,e=session()
    for i=1,10 do at(i*61); local value={}; S.try(function() error(value,0) end) end
    check(#heard==3,"ten different table errors are one text: 3 leave ("..#heard..")")
    local S2,heard2,at2,_,e2=session()
    e2.issecretvalue=function(v) return type(v)=="string" and v:find("^hidden")~=nil end
    for i=1,5 do at2(i*61); S2.try(function() error("hidden "..i,0) end) end
    check(#heard2==3,"five different hidden strings are one text: 3 leave ("..#heard2..")")
    local S3,_,at3,s3=session()
    local nils=0
    s3.errorHandler=function() nils=nils+1 end
    for i=1,5 do at3(i*61); S3.report(nil) end
    check(nils==3,"nil is one text: 3 leave ("..nils..")")
    local S4,heard4,at4=session()
    for i=1,5 do at4(i*61); S4.try(function() error("plain",0) end); S4.try(function() error({},0) end) end
    check(#heard4==6,"a readable text and the table text each have their own 3 ("..#heard4..")")
end

-- Past the budget: nothing is raised, nothing leaves, and without a client handler too; under it, no handler still raises.
do
    local S,heard,at,s=session()
    S.limits.total=1
    s.errorHandler=nil
    check(not pcall(S.report,"first"),"under the budget a report without a client handler still raises")
    check(pcall(S.report,"second") and S.unreported==1,"past it nothing is raised and the error is counted")
    s.errorHandler=function(err) heard[#heard+1]=err end
    S.report("third")
    check(#heard==0 and S.unreported==2,"and nothing reaches the handler")
end

-- A guard past its budget returns instead of raising: its caller goes on, and the guarded function keeps running.
do
    local S,heard,at=session()
    S.limits.total=1
    local runs=0
    local g=S.guard(function() runs=runs+1; error("guarded "..runs,0) end)
    check(not pcall(g),"the first failure raises")
    at(100)
    local ok=pcall(g); at(200)
    check(ok and runs==2,"past the budget the guard returns, its function ran")
    check(pcall(g) and S.unreported==2 and #heard==0,"and goes on without raising ("..S.unreported..")")
    -- Signals.on handlers are guards too: emit goes on to the next handler.
    local S2,heard2,at2=session()
    S2.limits.total=0
    local after=0
    S2.on("budget",function() error("handler",0) end)
    S2.on("budget",function() after=after+1 end)
    check(pcall(S2.emit,"budget") and after==1 and #heard2==0,"past the budget emit runs every handler and reports nothing")
end

-- No double count: an error a budgeted guard raised is spent there; the catcher reports it as spent (Signals.report(err,true)).
do
    -- An emit handler Signals.on wrapped in a guard: one spend per emit, however the error is caught.
    local S,heard,at=session()
    S.limits.text=3
    S.on("twice",function() error("emitted",0) end)
    for i=0,2 do at(i*61); S.emit("twice") end
    check(#heard==3 and S.unreported==0,"an emit handler's error spends once per emit: 3 emits of a 3-budget all leave ("..#heard..")")
    at(200); S.emit("twice")
    check(#heard==3 and S.unreported==1,"and the fourth is the one refused")
    -- A direct report of the same text, without the flag, spends on its own.
    local S2,heard2=session()
    S2.limits.text=1
    local g=S2.guard(function() error("caught",0) end)
    local ok,err=pcall(g)
    S2.report(err)
    check(not ok and #heard2==0 and S2.unreported==1,"a guard error reported without the flag spends again (safe direction)")
    local S3,heard3=session()
    S3.limits.text=1
    local g3=S3.guard(function() error("caught",0) end)
    local _,err3=pcall(g3)
    S3.report(err3,true)
    check(#heard3==1 and S3.unreported==0,"reported as spent, it does not")
    -- A handler registered with skipped==false is not a guard: its error was not spent, so the report spends it.
    local S4,heard4,at4=session()
    S4.limits.text=2
    S4.on("raw",function() error("unguarded",0) end,false)
    S4.emit("raw"); at4(61); S4.emit("raw")
    check(#heard4==2 and S4.unreported==0,"an unguarded handler's error spends in the report: two emits of a 2-budget leave")
    at4(122); S4.emit("raw")
    check(#heard4==2 and S4.unreported==1,"and the third is refused")
    -- A throwing skipped hook is spent by its guard, so the catcher's flag stays exact: 1000 emits in one instant leave at most 3 of its text.
    local S7,heard7=session()
    S7.on("skipper",function() error("work down",0) end,function() error("skip down",0) end)
    for _=1,1000 do S7.emit("skipper") end
    local skips=0
    for _,err in ipairs(heard7) do if err=="skip down" then skips=skips+1 end end
    check(skips>=1 and skips<=3 and #heard7<=5,"a throwing skipped hook leaves at most 3 times ("..skips.." of "..#heard7..")")
    -- A different error is spent on its own.
    local S5,heard5=session()
    S5.limits.text=1
    local g5=S5.guard(function() error("first",0) end)
    pcall(g5)
    S5.report("other"); S5.report("other")
    check(#heard5==1 and S5.unreported==1,"a different error is spent on its own")
    -- No clock needed: the flag does not depend on it.
    local S6,heard6=session(true)
    S6.limits.text=2
    S6.on("noclock",function() error("noclock",0) end)
    S6.emit("noclock"); S6.emit("noclock")
    check(#heard6==2 and S6.unreported==0,"an unreadable clock: an emit handler's error still spends once per emit")
end

-- The group browser vectors of the flood review, one simulated hour each (the budget does not depend on the rate): at most 100 leave WhoWho.
do
    local T=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
    local L=dofile(root.."/tests/addon/lfg_support.lua")()
    local TIP="LFGBrowseSearchEntryTooltip_UpdateAndShow"
    local function browser()
        local b=T.bus()
        local c=b:client("Spec User",{shared={version=1,scopes={}}})
        b:advance(5)
        local p,s,e=c.p,c.s,c.e
        local w={rows={}}
        e.hooksecurefunc=function(name,fn)
            if name~="LFGBrowseSearchEntry_Update" and name~=TIP then return end
            local original=assert(e[name],"hooksecurefunc: no such function "..name)
            e[name]=function(...) original(...); fn(...) end
        end
        e.LFGBrowseSearchEntry_Update=function() end
        e[TIP]=function(self) self:SetWidth(210); self:SetHeight(137); self:Show() end
        e.LFGBrowseFrame={shown=true,IsShown=function(self) return self.shown end,ScrollBox={ForEachFrame=function(_,fn) for _,row in ipairs(w.rows) do fn(row) end end}}
        function w.row(id) local row=e.CreateFrame("Button"); row.resultID=id; w.rows[#w.rows+1]=row; return row end
        local panel=e.CreateFrame("Frame")
        panel:SetSize(210,137); panel:Hide()
        s:event("ADDON_LOADED","Blizzard_GroupFinder_VanillaStyle")
        local heard,now={},0
        s.errorHandler=function(err) heard[#heard+1]=err end
        p.Signals.setClock(function() return now end)
        T.add(c,"Veyra Ashfall",nil,"note",{"fraud"})
        return p,s,e,w,panel,heard,function(v) now=v end
    end
    -- The hover work fails once per hover and the guard spends it once: with a budget of 2, two hovers leave.
    do
        local p,s,e,w,panel,heard,at=browser()
        L.listing(s,1,"Veyra Ashfall",{"Veyra Ashfall"})
        p.Signals.limits.text=2
        p.LfgRead.listing=function() error("hover work down",0) end
        for i=0,2 do at(i*61); e[TIP](panel,1) end
        check(#heard==2 and p.Signals.unreported==1,"a failing hover spends once: 2 of 3 hovers leave ("..#heard..")")
    end
    -- Hover work and undo both fail, 10 hovers per second.
    do
        local p,s,e,w,panel,heard,at=browser()
        L.listing(s,1,"Veyra Ashfall",{"Veyra Ashfall"})
        p.LfgRead.listing=function() error("hover work down",0) end
        p.LfgPanel.hide=function() error("hover undo down",0) end
        for i=0,HOUR-1 do at(i); e[TIP](panel,1) end
        check(#heard<=100 and #heard>=1,"hover with a failing undo: at most 100 leave in an hour at 1 per second ("..#heard..")")
        print("lfg hover, work and undo failing, 1 h at 1 per second: "..#heard.." reports")
    end
    -- A data change with a tooltip open and a failing refresh, 10 per second.
    do
        local p,s,e,w,panel,heard,at=browser()
        L.listing(s,1,"Veyra Ashfall",{"Veyra Ashfall"})
        e[TIP](panel,1)
        p.LfgRead.listing=function() error("refresh down",0) end
        p.LfgPanel.show=function() error("reset down",0) end
        for i=0,HOUR-1 do at(i); p.Signals.emit("bookChanged") end
        check(#heard<=100 and #heard>=1,"data change with a failing refresh: at most 100 leave in an hour ("..#heard..")")
        print("lfg refresh, 1 h at 1 per second: "..#heard.." reports")
    end
    -- Past the budget a failing paint is swallowed by the row's guard: the row still ends unpainted (rows are recycled), and the next healthy paint works.
    do
        local p,s,e,w,panel,heard,at=browser()
        L.listing(s,1,"Veyra Ashfall",{"Veyra Ashfall"})
        local row=w.row(1)
        local function painted() for _,child in ipairs(row.children) do if child.kind=="Texture" and child.shown then return true end end return false end
        e.LFGBrowseSearchEntry_Update(row)
        check(painted(),"fixture: the healthy hover paints the row")
        p.Signals.limits.total=0
        local read=p.LfgRead.listing
        p.LfgRead.listing=function() error("paint down",0) end
        check(pcall(e.LFGBrowseSearchEntry_Update,row),"a failing hover past the budget raises nothing")
        check(not painted() and #heard==0 and p.Signals.unreported>=1,"the row is unpainted and the error is only counted")
        p.LfgRead.listing=read
        at(100)
        e.LFGBrowseSearchEntry_Update(row)
        check(painted(),"the next healthy hover paints it again")
    end
    -- Twenty rows whose paint fails, each updated once a second.
    do
        local p,s,e,w,panel,heard,at=browser()
        for id=1,20 do L.listing(s,id,"Veyra Ashfall",{"Veyra Ashfall"}); w.row(id) end
        p.LfgRead.listing=function() error("row down",0) end
        for i=0,HOUR-1 do
            at(i)
            for _,row in ipairs(w.rows) do e.LFGBrowseSearchEntry_Update(row) end
        end
        check(#heard<=100 and #heard>=1,"20 failing rows: at most 100 leave in an hour ("..#heard..")")
        print("lfg 20 failing rows, 1 h: "..#heard.." reports")
    end
end

K.finish("hidden-errors-budget")
