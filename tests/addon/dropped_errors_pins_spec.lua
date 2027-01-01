-- Simulated: pins the paths around caught-and-dropped errors (relog scan, banner click, last-seen repaint,
-- player menu buttons, role icons). Each case passes before and after the R6 fix; the defects live in dropped_errors_spec.lua.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local Bn=dofile(root.."/tests/addon/banner_support.lua")(root)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

-- Relog cycle on recording ports and a scripted attempt (same rig as relog_cycle_spec).
local function relog()
    local p,s,e=H.fresh(root,{relogRefresh=false},nil,{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho")
    -- Reports are asserted in dropped_errors_spec.lua; here they are only let through.
    s.errorHandler=function() end
    local t={p=p,e=e,log={},on={},attempts={},order={},inGuild=true,club=5}
    e.IsInGuild=function() return t.inGuild end
    e.C_Club={GetGuildClubId=function() return t.club end}
    p.RelogCycle.install({
        register=function(event) t.log[#t.log+1]="+"..event; t.on[event]=true; return true end,
        unregister=function(event) t.log[#t.log+1]="-"..event; t.on[event]=nil end,
        whoEnteringWorld=function() return true end,
    })
    t.script=function() return false,false end
    p.manual.relogRefresh.attempt=function(source,own)
        t.attempts[#t.attempts+1]=source
        return t.script(#t.attempts,source,own)
    end
    p.manual.refresh=function() t.order[#t.order+1]="refresh" end
    p.Shell.RefreshFriends=function() t.order[#t.order+1]="friends" end
    function t.login() p.RelogCycle.onEvent("PLAYER_ENTERING_WORLD",true,false) end
    function t.count(source)
        local n=0
        for _,name in ipairs(t.attempts) do if name==source then n=n+1 end end
        return n
    end
    p.RelogCycle.start(true)
    return t
end

-- A source whose attempt throws does not stop the other one: it still scans and repaints once.
do
    local t=relog()
    t.script=function(_,source)
        if source=="Guild" then error("guild down",0) end
        return false,true
    end
    check(pcall(t.login),"a throwing attempt is not raised out of the login event")
    check(table.concat(t.attempts,",")=="Guild,Recent Allies","the other source is still attempted after the throw")
    check(table.concat(t.order,",")=="refresh,friends","the other source's applied result repaints once, roster first")
    -- The scan flag was released: a later event scans again.
    check(pcall(t.p.RelogCycle.onEvent,"PLAYER_REGEN_ENABLED"),"a later event is not raised")
    check(t.count("Recent Allies")==2,"a later event scans the pending source again (the scan flag was released)")
end

-- The guildless check: a throwing club read neither raises nor finishes Guild; Recent Allies is unaffected.
do
    local t=relog()
    t.login()
    check(t.on.CLUB_MEMBERS_UPDATED and t.on.INITIAL_CLUBS_LOADED,"fixture: Guild events are registered while pending")
    t.inGuild=false
    t.e.C_Club.GetGuildClubId=function() error("club down",0) end
    check(pcall(t.p.RelogCycle.onEvent,"INITIAL_CLUBS_LOADED"),"a throwing club read is not raised")
    check(t.on.CLUB_MEMBERS_UPDATED and t.on.INITIAL_CLUBS_LOADED,"an unreadable club does not finish Guild")
    t.e.C_Club.GetGuildClubId=function() return nil end
    t.p.RelogCycle.onEvent("INITIAL_CLUBS_LOADED")
    check(not t.on.CLUB_MEMBERS_UPDATED and not t.on.INITIAL_CLUBS_LOADED and t.on.RECENT_ALLIES_DATA_READY,
        "a readable empty club finishes Guild only")
end

-- Achievement and update banners on one virtual clock (same rig as update_banner_spec).
local HOLD,GRACE=8,15
local function copy(value)
    if type(value)~="table" then return value end
    local out={}
    for k,v in pairs(value) do out[k]=copy(v) end
    return out
end
local SETTLED={version=1,veteran=true,regions={[3]={earned={["whowho.new-chapter"]={at=1,announced=true}},keys={}}}}
local function login(prefs)
    local p,s,e=H.fresh(root,prefs,{484,800},{region=3,time=1000})
    local rig={now=0,timers={},errors={},p=p,s=s,e=e}
    e.geterrorhandler=function() return function(err) rig.errors[#rig.errors+1]=err end end
    e.InCombatLockdown=function() return false end
    e.C_Timer={NewTimer=function(delay,cb)
        local t={due=rig.now+delay,cb=cb}
        function t:Cancel() self.cancelled=true end
        rig.timers[#rig.timers+1]=t
        return t
    end}
    e.C_Sound={PlaySoundWithOptions=function() end}
    e.WhowhoAchievementDB=copy(SETTLED)
    s:event("ADDON_LOADED","WhoWho")
    function rig.advance(dt)
        local target=rig.now+dt
        while true do
            local nextTimer
            for _,t in ipairs(rig.timers) do
                if not t.cancelled and not t.fired and t.due<=target and (not nextTimer or t.due<nextTimer.due) then nextTimer=t end
            end
            if not nextTimer then break end
            rig.now=nextTimer.due; nextTimer.fired=true; nextTimer.cb()
        end
        rig.now=target
    end
    function rig.title()
        local f=e.WhowhoAchievementBanner
        return f and f:IsShown() and f.title:GetText() or nil
    end
    function rig.enter() s:event("PLAYER_ENTERING_WORLD"); s:event("LOADING_SCREEN_DISABLED"); rig.advance(GRACE) end
    function rig.click()
        local f=e.WhowhoAchievementBanner
        f.pointerOver=true
        f.scripts.OnMouseUp(f,"LeftButton")
    end
    return rig
end
local OLD={leaderboardNoticeSeen=true}

-- Update banner: a throwing window open, section switch or tab select is not raised and the banner still ends.
for _,case in ipairs({"Open","SetSection","SelectTab"}) do
    local r=login(copy(OLD))
    r.enter()
    check(r.title()~=nil,"fixture: the update banner shows ("..case..")")
    local S=r.p.Shell
    if case=="SelectTab" then S.Open(); S.settings.SelectTab=function() error("tab down",0) end
    else S[case]=function() error(case.." down",0) end end
    check(pcall(r.click),"a throwing "..case.." is not raised out of the click")
    check(r.title()==nil,"the click still ends the banner after a throwing "..case)
end

-- Achievements banner: the click opens the Achievements page; a throwing switch is not raised and the banner still ends.
do
    local current=login().p.Changelog.entries[1].version
    local function banner()
        local r=login({leaderboardNoticeSeen=true,changelogSeen=current})
        r.p.Achievements.report({kind="testBanner",region=3})
        r.enter()
        check(r.title()=="2 achievements earned","fixture: the achievements banner shows")
        return r
    end
    local r=banner()
    r.click()
    check(r.title()==nil and r.p.Shell.window:IsShown() and r.p.Shell.section=="achievements","the click opens the Achievements page")
    local q=banner()
    q.p.Shell.SetSection=function() error("section down",0) end
    check(pcall(q.click) and q.title()==nil,"a throwing section switch is not raised and the banner still ends")
    local o=banner()
    o.p.Shell.Open=function() error("open down",0) end
    check(pcall(o.click) and o.title()==nil,"a throwing window open is not raised and the banner still ends")
end

-- Last-seen repaint: one emit per change, none for a scan that changes nothing.
do
    local p,s,e,A=Bn.fresh()
    local first=s:add("First Person","first")
    e.UnitFactionGroup=function() return "Horde" end
    e.UnitClass=function() return "Mage","MAGE" end
    e.GetRealZoneText=function() return "Durotar" end
    local emits=0
    p.Signals.on("blacklistLastSeenChanged",function() emits=emits+1 end)
    local mark=A.encounterLedger.revision()
    s:set("target",first.fullName,first.guid,true)
    check(A.encounterLedger.revision()>mark and emits==1,"a scan that moved the ledger emits once")
    -- A later scan emits exactly when it moved the ledger.
    for _=1,6 do
        local revision,before=A.encounterLedger.revision(),emits
        s:tick(.5)
        check(emits-before==(A.encounterLedger.revision()~=revision and 1 or 0),"a scan emits once if it moved the ledger and never otherwise")
    end
end

-- Player menu: a failing first button leaves the second one built.
do
    local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
    e.InCombatLockdown=function() return false end
    e.UnitClass=function() return nil end
    e.UnitLevel=function() return nil end
    e.UnitExists=function() return true end
    e.UnitIsPlayer=function() return true end
    e.GetUnitName=function() return "Élodie Pâlemont" end
    e.UnitGUID=function() return "g1" end
    e.C_Secrets={ShouldUnitIdentityBeSecret=function() return false end}
    s.errorHandler=function() end
    local tags={}
    e.Menu={ModifyMenu=function(tag,callback) tags[tag]=callback end}
    s:event("ADDON_LOADED","WhoWho")
    p.manual.playerMenu.install()
    local titles={}
    local ok=pcall(tags.MENU_UNIT_PLAYER,nil,{CreateButton=function(_,title)
        if #titles==0 then titles[1]=false; error("button down",0) end
        titles[#titles+1]=title
        return {}
    end},{unit="target"})
    check(ok and titles[2]=="WhoWho: Add to Blacklist","a failing Friends button is not raised and the Blacklist button is still built")
    local built={}
    ok=pcall(tags.MENU_UNIT_PLAYER,nil,{CreateButton=function(_,title)
        built[#built+1]=title
        if title=="WhoWho: Add to Blacklist" then error("button down",0) end
        return {}
    end},{unit="target"})
    check(ok and #built==2 and built[1]=="WhoWho: Add to Friends","a failing Blacklist button is not raised and the Friends button stays built")
end

-- Role icons: an atlas the client refuses falls through to the next one; none works leaves the icon hidden.
do
    local function icon(good)
        local i={shown=false}
        function i:Hide() self.shown=false end
        function i:Show() self.shown=true end
        function i:SetAtlas(name) if name:find(good,1,true) then self.atlas=name else error("bad atlas",0) end end
        function i:GetAtlas() return self.atlas end
        return i
    end
    local p=H.fresh(root,nil,nil,{region=3,time=100})
    local a=icon("large")
    p.ShowRoleIcon(a,"TANK")
    check(a.shown and a.atlas=="groupfinder-icon-role-large-tank","a refused first atlas falls through to the second")
    local b=icon("nothing-matches")
    check(pcall(p.ShowRoleIcon,b,"HEALER") and not b.shown,"no usable atlas leaves the icon hidden without raising")
end

print(string.format("RESULT dropped-errors-pins %d passed 0 failed",count))
