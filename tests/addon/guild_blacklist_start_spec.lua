-- Simulated Forever transport only: a Guild Blacklist that stops early at start answers "not listed", not "unknown".
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local N=dofile(root.."/tests/addon/nameplate_support.lua")(root)
local G=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
local check=N.check

-- A client booted with one start fault; a guild or none. Returns the Guild Blacklist, the reports and the saved table.
local function boot(fault,inGuild,notInWorld,save)
    local reports={}
    local p,s,e=H.answered(root,nil,nil,{region=3,time=100})
    s.errorHandler=function(err) reports[#reports+1]=err end
    local saved=save or fault=="rejected" and {version=2,scopes={}} or nil
    e.WhowhoGuildBlacklistDB=saved
    e.IsInGuild=function() return inGuild end
    e.C_Club=fault~="api" and {GetGuildClubId=function() return inGuild and 101 or nil end} or nil
    e.C_ChatInfo={RegisterAddonMessagePrefix=function() return 0 end,InChatMessagingLockdown=function() return false end,
        SendAddonMessage=function() return 0 end}
    e.C_Timer={After=function() end}
    if fault=="event" then
        local create=e.CreateFrame
        e.CreateFrame=function(kind,name,parent,template)
            local frame=create(kind,name,parent,template)
            if kind=="Frame" and not name and not parent then
                local register=frame.RegisterEvent
                frame.RegisterEvent=function(self,event)
                    if event=="PLAYER_GUILD_UPDATE" then return false end
                    return register(self,event)
                end
            end
            return frame
        end
    end
    s:event("ADDON_LOADED","WhoWho")
    if not notInWorld then s:event("PLAYER_ENTERING_WORLD",true,false) end
    return p.GuildBlacklist,reports,e,saved,s
end

-- Each early exit, with and without a guild: "not listed" (no values), one report that names the reason.
for _,fault in ipairs({"api","rejected","event"}) do
    for _,inGuild in ipairs({false,true}) do
        local g,reports,e,saved=boot(fault,inGuild)
        local label=fault.." / "..(inGuild and "guild" or "no guild")
        check(select("#",g.bannerLookup(3))==0,label..": a failed start answers not listed")
        local reason={api="guild API missing",rejected="saved list rejected",event="event PLAYER_GUILD_UPDATE not registered"}
        check(#reports==1 and reports[1]=="Guild Blacklist did not start: "..reason[fault],label..": one report with its reason")
        check(g.context()==nil,label..": the transport stays unavailable")
        if fault=="rejected" then check(e.WhowhoGuildBlacklistDB==saved and saved.version==2 and next(saved.scopes)==nil,
            "a rejected save is kept untouched") end
    end
end

-- With no error handler a failed start raises nothing and the later boot steps still run.
for _,fault in ipairs({"api","rejected","event"}) do
    local ran=0
    local p,s,e=H.answered(root,nil,nil,{region=3,time=100})
    e.geterrorhandler=nil
    e.WhowhoGuildBlacklistDB=fault=="rejected" and {version=2,scopes={}} or nil
    e.IsInGuild=function() return true end
    e.C_Club=fault~="api" and {GetGuildClubId=function() return 101 end} or nil
    e.C_ChatInfo={RegisterAddonMessagePrefix=function() return 0 end}
    if fault=="event" then
        local create=e.CreateFrame
        e.CreateFrame=function(kind,name,parent,template)
            local frame=create(kind,name,parent,template)
            if kind=="Frame" and not name and not parent then frame.RegisterEvent=function() return false end end
            return frame
        end
    end
    local install=p.manual.whoLookup.install
    p.manual.whoLookup.install=function(...) ran=ran+1; return install(...) end
    local ok=pcall(s.event,s,"ADDON_LOADED","WhoWho")
    check(ok and ran==1,fault..": no error handler, the boot goes on past the failed start")
end

-- A client without IsInGuild answers not listed and has nothing to report.
do
    local reports={}
    local p,s,e=H.answered(root,nil,nil,{region=3,time=100})
    s.errorHandler=function(err) reports[#reports+1]=err end
    e.IsInGuild=nil
    s:event("ADDON_LOADED","WhoWho")
    check(select("#",p.GuildBlacklist.bannerLookup(3))==0 and #reports==0,"no IsInGuild: not listed, no report")
end

-- Scanning stays off with both lists empty; nothing pending stays kept for a member on no list.
for _,inGuild in ipairs({false,true}) do
    local reports={}
    local s=N.party({guildRows={},guildScopes={["3:303"]="bad"},errors=function(err) reports[#reports+1]=err end})
    s.e.IsInGuild=function() return inGuild end
    s:add(N.ally,N.allyGuid)
    s:members()
    s:members(N.hostile)
    check(#reports==1,"the party client reports its failed start once")
    s:wait(2)
    assert(s.B.deferNewBlacklist(s:add(N.hostile,N.hostileGuid),s.A.store))
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(2)
    check(s.sounds()==0,"a member on no list keeps no pending alert after a failed start")
end

-- A stranger's nameplate after a failed start is not read, and no retry brings it back later.
-- retry.plates is private: no read is the proxy.
do
    local s=N.fresh({guildRows={},guildScopes={["3:303"]="bad"},errors=function() end})
    local stranger="Player-701-00000009"
    s:plate("nameplate1","Cora Stranger",stranger,"Horde")
    check(s.reads()==0,"a stranger's nameplate is not read after a failed start")
    for _=1,12 do s:tick(5) end
    check(s.reads()==0 and s.sounds()==0,"no retry reads the plate later")
end

-- The scanner has nothing to wait for when both lists are empty.
do
    local s=N.fresh({guildRows={},guildScopes={["3:303"]="bad"},errors=function() end})
    check(not s.e.WhowhoPreview.BlacklistSightingRead.platesWanted(3),"scanning stops: both lists are empty after a failed start")
end

-- Personal Blacklist alerts still work.
do
    local s=N.party({guildRows={},guildScopes={["3:303"]="bad"},errors=function() end})
    s:members()
    assert(s.B.deferNewBlacklist(s:add(N.hostile,N.hostileGuid),s.A.store))
    s:members(N.hostile)
    s:wait(2)
    check(s.sounds()==1,"a Personal Blacklist join still alerts after a failed Guild Blacklist start")
end

-- A rejected save is kept as it was, rows, a bad row and removal records included, through everything that touches the list.
-- A rejected save registers no frame: the events here reach no handler, so this pins the save and the public calls, not a later handler.
do
    -- Frames that listen for the Guild Blacklist's guild and addon events (no other module registers them).
    local function listening(client)
        local n=0
        for _,frame in ipairs(client.nodes) do
            if frame.events.PLAYER_GUILD_UPDATE or frame.events.CHAT_MSG_ADDON then n=n+1 end
        end
        return n
    end
    local _,_,_,_,healthy=boot(nil,true)
    check(listening(healthy)>0,"fixture: a healthy start listens for guild and addon events")
    local function copy(value)
        if type(value)~="table" then return value end
        local result={}
        for k,v in pairs(value) do result[k]=copy(v) end
        return result
    end
    local function equal(a,b)
        if type(a)~=type(b) then return false end
        if type(a)~="table" then return a==b end
        for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
        for k in pairs(b) do if a[k]==nil then return false end end
        return true
    end
    local kept={version=1,scopes={["3:101"]={["Good Subject"]={rev=0},["Other Subject"]={class="MAGE",rev=12799},["Bad Subject"]={rev=5}}},
        removed={["3:101"]={["Gone Subject"]={rev=12799,gone=true},["Back Subject"]={rev=12800,gone=false}}}}
    local before=copy(kept)
    local g,reports,e,saved,client=boot("rejected",true,false,kept)
    check(#reports==1 and reports[1]=="Guild Blacklist did not start: saved list rejected","fixture: the save with a bad row is rejected")
    check(saved==kept and e.WhowhoGuildBlacklistDB==kept and equal(kept,before),"fixture: the save is kept as it was after the start")
    check(listening(client)==0,"a rejected save goes no further: no frame listens for guild or addon events")
    local function same(step)
        check(e.WhowhoGuildBlacklistDB==kept and equal(kept,before),"the kept save is unchanged after "..step)
    end
    client:event("PLAYER_ENTERING_WORLD",false,false); same("PLAYER_ENTERING_WORLD")
    client:event("PLAYER_GUILD_UPDATE","player"); same("PLAYER_GUILD_UPDATE")
    client:event("CHAT_MSG_ADDON","WhowhoGuildBL1","H|junk","GUILD","Fake Peer","",0,0,"",0); same("an addon message")
    check(pcall(g.add,"Fresh Subject",{"spam"},nil,"3:101"),"add does not raise")
    same("add")
    check(pcall(g.list) and #g.list()==0,"list does not raise and lists nothing")
    same("list")
    check(pcall(g.requestSync) and g.requestSync()==false,"requestSync does not raise and does nothing")
    same("requestSync")
    client:event("PLAYER_LOGOUT"); same("PLAYER_LOGOUT")
    check(#reports==1,"nothing more is reported")
end

-- A healthy start still waits: login, a loading screen and a guild change answer unknown until settled.
do
    local early,reports=boot(nil,true,true)
    local _,_,unknown=early.bannerLookup(3)
    check(unknown==true and #reports==0,"login answers unknown until the world is entered, with no report")
    local b=G.bus()
    local a=b:client("Guild Member",{shared=G.guildCache()})
    b:advance(5)
    check(type(a.g.bannerLookup(3))=="function","a settled client answers a lookup")
    a.s:event("PLAYER_LEAVING_WORLD")
    _,_,unknown=a.g.bannerLookup(3)
    check(unknown==true,"a loading screen answers unknown")
    a.s:event("PLAYER_ENTERING_WORLD",false,false)
    b:advance(5)
    G.guildEvent(a,202)
    _,_,unknown=a.g.bannerLookup(3)
    check(unknown==true,"a guild change answers unknown")
    b:advance(5)
    _,_,unknown=a.g.bannerLookup(3)
    check(unknown~=true,"the guild change settles")
end

print(string.format("RESULT guild-blacklist-start %d passed",N.count()))
