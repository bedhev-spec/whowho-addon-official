-- Shared rig for the group recorder specs: one login with a scripted party or raid, a virtual C_Timer.After and a clock.
-- r.run fires every armed timer at once; r.advance fires each only when the clock reaches it.
-- Simulated reads only; no client proof.
return function(root)
local H=dofile(root.."/tests/addon/harness.lua")
local R={H=H}
-- The stay the older specs run with: the shortest choice, longer than the 120 s raid rule.
R.STAY=300
local NAMES={"Ari North","Bea North","Cia North","Dax North","Eli North","Fay North"}

R.SELF="Player-1-00000FFF"
function R.guid(n) return "Player-1-0000000"..n end
-- A group member: n picks name and GUID; extra overrides role, visible, class, level, faction, self, secretName, secretIdentity.
function R.member(n,extra)
    local m={name=NAMES[n],guid=R.guid(n),class="MAGE",level=60,faction="Alliance",role="NONE",visible=true}
    for k,v in pairs(extra or {}) do m[k]=v end
    return m
end
function R.copy(v)
    if type(v)~="table" then return v end
    local out={}
    for k,x in pairs(v) do out[k]=R.copy(x) end
    return out
end

-- opts.group: a saved WhowhoGroupDB (a reload keeps the old one).
-- opts.dwell: the stay setting; R.STAY by default. false keeps the saved-settings default (600).
function R.boot(opts)
    opts=opts or {}
    -- One stay early: a first settle lands on 1000 with its members just recorded.
    local config={region=3,time=1000-R.STAY}
    local p,s,e=H.answered(root,nil,nil,config)
    local w={raid=false,members=0,units={},combat=false,home=true,instGroup=false,
        itype="none",iname="Eastern Kingdoms",iid=0,zone="Westfall",day="2026-12-05"}
    local timers={}
    e.issecrettable=function() return false end
    e.InCombatLockdown=function() return w.combat end
    e.IsInRaid=function() return w.raid end
    e.GetNumSubgroupMembers=function() return w.members end
    e.GetNumGroupMembers=function() return w.members end
    e.C_Secrets={ShouldUnitIdentityBeSecret=function(unit) return w.units[unit]~=nil and w.units[unit].secretIdentity==true end}
    e.UnitExists=function(unit) return w.units[unit]~=nil end
    e.UnitIsPlayer=function() return true end
    e.UnitIsUnit=function(unit,other) return other=="player" and w.units[unit]~=nil and w.units[unit].self==true end
    e.GetUnitName=function(unit) local u=w.units[unit]; if u and u.secretName then return s.secret end return u and u.name end
    e.UnitGUID=function(unit) local u=w.units[unit]; return u and u.guid end
    e.UnitClass=function(unit) local u=w.units[unit]; return u and "Localized",u and u.class end
    e.UnitLevel=function(unit) local u=w.units[unit]; return u and u.level end
    e.UnitFactionGroup=function(unit) local u=w.units[unit]; return u and u.faction end
    e.UnitGroupRolesAssigned=function(unit)
        local u=w.units[unit]
        if u and u.role=="SECRET" then return s.secret end
        return u and u.role or "NONE"
    end
    e.UnitIsVisible=function(unit) local u=w.units[unit]; return u~=nil and u.visible==true end
    e.IsInGroup=function(category)
        if category==e.LE_PARTY_CATEGORY_HOME then return w.home end
        if category==e.LE_PARTY_CATEGORY_INSTANCE then return w.instGroup end
    end
    e.GetInstanceInfo=function() return w.iname,w.itype,0,"",5,0,false,w.iid end
    e.GetRealZoneText=function() return w.zone end
    e.date=function() return w.day end
    e.C_Timer={After=function(delay,fn) timers[#timers+1]={fn=fn,delay=delay,due=config.time+delay} end}
    if opts.group then e.WhowhoGroupDB=opts.group end
    s:event("ADDON_LOADED","WhoWho")
    if opts.dwell~=false then p.db.groupDwell=opts.dwell or R.STAY end

    local r={p=p,s=s,e=e,w=w,config=config,timers=timers}
    function r.fire() s:event("GROUP_ROSTER_UPDATE") end
    function r.pending()
        local n=0
        for _,t in ipairs(timers) do if not t.done then n=n+1 end end
        return n
    end
    -- Runs the timers armed so far, oldest first; one armed by them waits for the next call.
    function r.run()
        for i=1,#timers do
            local t=timers[i]
            if not t.done then t.done=true; t.fn() end
        end
    end
    -- Moves the clock to `to`; each timer due by then runs at its due time, earliest first, timers it arms included.
    function r.advance(to)
        while true do
            local due
            for _,t in ipairs(timers) do
                if not t.done and t.due<=to and (not due or t.due<due.due) then due=t end
            end
            if not due then break end
            due.done=true
            if due.due>config.time then config.time=due.due end
            due.fn()
        end
        config.time=to
    end
    -- A roster event, then the clock moves to each dwell timer that read armed and it runs: new members have stayed long enough.
    function r.settle()
        r.fire(); r.run()
        for _=1,3 do
            local wait
            for _,t in ipairs(timers) do if not t.done and t.delay~=2 then wait=math.max(wait or 0,t.delay) end end
            if not wait then break end
            r.config.time=r.config.time+wait
            r.run()
        end
    end
    -- The roster: other members as party1..n.
    function r.party(list)
        w.raid,w.members,w.units=false,#list,{}
        for i,m in ipairs(list) do w.units["party"..i]=m end
    end
    -- A raid lists the player as raid1.
    function r.raid(list)
        w.raid,w.members,w.units=true,#list+1,{raid1={name="Current Character",guid=R.SELF,self=true}}
        for i,m in ipairs(list) do w.units["raid"..(i+1)]=m end
    end
    function r.dungeon(name,id) w.itype,w.iname,w.iid="party",name,id end
    function r.world() w.itype,w.iname,w.iid="none","Eastern Kingdoms",0 end
    function r.store() return p.GroupStore.active end
    function r.row(guid) return r.store().player(3,guid) end
    function r.groups() return r.store().groups(3) end
    function r.pvp() return r.store().pvp.groups(3) end
    -- Counts every call to the member read.
    function r.countReads()
        local n={reads=0}
        local identity=p.manual.unitReader.playerIdentity
        p.manual.unitReader.playerIdentity=function(...) n.reads=n.reads+1; return identity(...) end
        return n
    end
    -- Counts emits of groupsChanged.
    function r.countSignal()
        local n={emits=0}
        p.Signals.on("groupsChanged",function() n.emits=n.emits+1 end)
        return n
    end
    return r
end
return R
end
