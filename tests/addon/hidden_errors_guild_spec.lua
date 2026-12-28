-- Simulated: a failing Guild Blacklist timer or event callback is reported within the session budget, never raised into the
-- client, and no event is skipped or delayed for it.
local root=arg[1] or "."
local K=dofile(root.."/tests/addon/hidden_errors_support.lua")()
local check=K.check
local T=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
local HOUR=3600

-- One ready guild member. faults.on makes every "guildChanged" notice throw, the last step of each callback below.
local function world(settings)
    local b,reports=T.bus(),{}
    settings=settings or {}
    settings.shared,settings.reports={version=1,scopes={}},reports
    local c=b:client("Guild Member",settings)
    c.noEcho=true
    local faults={on=false,runs=0,notices=0}
    local emit=c.p.Signals.emit
    c.p.Signals.emit=function(name,...)
        if name=="guildChanged" then
            faults.notices=faults.notices+1
            if faults.on then faults.runs=faults.runs+1; error("guild fault",0) end
        end
        return emit(name,...)
    end
    return b,c,reports,faults
end
local function ready(c) local token,status=c.g.context(); return token~=nil and status=="ready" end
local function restrict(c,value) c.s:event("ADDON_RESTRICTION_STATE_CHANGED",5,value) end
local function advance(b,seconds) return pcall(b.advance,b,seconds) end
-- The callback named by label ran into the fault once and reported it.
local function pinned(ok,faults,reports,label)
    check(ok,label..": nothing is raised into the client")
    check(faults.runs==1,label..": the fault was reached ("..faults.runs..")")
    K.heard(reports,"guild fault",1,label..": reported once")
    faults.on,faults.runs=false,0
end

-- A getter that sees a change first tells listeners one frame later.
do
    local b,c,reports,faults=world()
    b:advance(5)
    check(ready(c) and #reports==0,"setup: ready, a healthy start reports nothing")
    c.locked=true; c.g.context()
    faults.on=true
    pinned(advance(b,.1),faults,reports,"next-frame notice")
    c.locked=false
    local before=faults.notices
    c.g.context(); b:advance(.1)
    check(faults.notices==before+1 and ready(c),"healed: the notice arrives again")
end

-- The wait that confirms membership after a guild event.
do
    local b,c,reports,faults=world()
    b:advance(5)
    T.guildEvent(c,101)
    faults.on=true
    pinned(advance(b,5),faults,reports,"membership wait")
    T.guildEvent(c,101); b:advance(60)
    check(ready(c) and #reports==0,"healed: the next guild event settles")
end

-- The wait that reads a missing club ID again.
do
    local b,c,reports,faults=world({guild=false,inGuild=true})
    c.guild=101
    faults.on=true
    pinned(advance(b,300),faults,reports,"club ID wait")
    c.guild=false
    c.s:event("PLAYER_ENTERING_WORLD",false,true)
    c.guild=101
    local before=faults.notices
    b:advance(300)
    check(faults.notices==before+1 and ready(c) and #reports==0,"healed: a scope wait resolves")
end

-- The send timer.
do
    local b,c,reports=world()
    b:advance(5)
    local D=c.p.GuildBlacklistDetails
    local packet,runs=D.packet,0
    D.packet=function() runs=runs+1; error("packet fault",0) end
    check(T.share(c,T.add(c,"Listed Subject",nil,"note"),c.g.context(),true)=="shared","setup: a row and its note are queued")
    check(advance(b,60),"send timer: nothing is raised into the client")
    check(runs==1,"send timer: the fault was reached ("..runs..")")
    K.heard(reports,"packet fault",1,"send timer: reported once")
    D.packet=packet
    local start=#b.packets
    restrict(c,2); restrict(c,0); b:advance(60)
    check(T.sentBy(b,c,start,"^D|")>=1 and #reports==0,"healed: the queued note is sent")
end

-- The event frame: every event still reaches its work, however often it failed before.
do
    local b,c,reports,faults=world()
    b:advance(5)
    faults.on=true
    local raised=0
    for i=1,100 do if not pcall(restrict,c,i%2==1 and 2 or 0) then raised=raised+1 end end
    check(raised==0,"events: nothing is raised into the client ("..raised..")")
    check(faults.runs==100,"events: none is skipped or delayed ("..faults.runs..")")
    check(#reports<=3,"events: at most 3 reports of 100 failures ("..#reports..")")
    K.heard(reports,"guild fault",nil,"events: reported with its own text")
end

-- One simulated hour with both faults on and steady events, then healed.
do
    local b,c,reports,faults=world()
    b:advance(5)
    local D=c.p.GuildBlacklistDetails
    local packet,packets=D.packet,0
    D.packet=function() packets=packets+1; error("packet fault",0) end
    check(T.share(c,T.add(c,"Listed Subject",nil,"note"),c.g.context(),true)=="shared","setup: queued before the hour")
    b:advance(30)
    faults.on=true
    local raised=0
    local function run(fn,...) if not pcall(fn,...) then raised=raised+1 end end
    for i=1,HOUR do
        c.locked=i%2==0
        run(c.g.context)
        run(b.advance,b,1)
        if i%10==0 then c.locked=false; run(restrict,c,2); run(restrict,c,0) end
    end
    local seen={}
    for _,err in ipairs(reports) do seen[err]=(seen[err] or 0)+1 end
    check(raised==0,"hour: nothing is raised into the client ("..raised..")")
    check(faults.runs>1000 and packets>=1,"hour: the faults stayed hit ("..faults.runs..", "..packets..")")
    check(seen["guild fault"]==3 and seen["packet fault"]>=1 and seen["packet fault"]<=3 and #reports<=6,
        "hour: at most 3 reports of each text ("..#reports..")")
    faults.on,D.packet,c.locked=false,packet,false
    local start=#b.packets
    c.s:event("PLAYER_ENTERING_WORLD",false,true)
    b:advance(120)
    check(ready(c) and T.sentBy(b,c,start,"^D|")>=1,"healed: ready and the queued note is sent")
end

K.finish("hidden-errors-guild")
