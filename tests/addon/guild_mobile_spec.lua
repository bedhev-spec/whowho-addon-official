-- Simulated Guild reads only; no client capability is established. A guildmate on the mobile app is not in the game: Offline.
local root=arg[1] or "."; local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; assert(value,label) end
local ENUM={Unknown=0,Online=1,Away=2,Busy=3,Offline=4,OnlineMobile=5}

local function fresh(enum,config)
    local p,s,e=H.answered(root,nil,nil,config or {region=3,time=100})
    e.Enum={ClubMemberPresence=enum}
    e.InCombatLockdown=function() return false end
    return p,s,e
end

-- The six values, an enum without the mobile value, and an unlisted one.
do
    local p,s=fresh(ENUM); s:event("ADDON_LOADED","WhoWho")
    local online=p.manual.guildRosterRead.online
    check(online({presence=ENUM.Online})==true and online({presence=ENUM.Away})==true and online({presence=ENUM.Busy})==true,"online, away and busy are online")
    check(online({presence=ENUM.Offline})==false,"offline is offline")
    check(online({presence=ENUM.OnlineMobile})==false,"a guildmate on the mobile app is offline")
    check(online({presence=ENUM.Unknown})==nil,"unknown stays unknown")
    check(online({presence=99})==nil and online({})==nil and online({presence="x"})==nil,"an unlisted or missing value stays unknown")
    local old={Online=1,Away=2,Busy=3,Offline=4}
    local q,t=fresh(old); t:event("ADDON_LOADED","WhoWho")
    local read=q.manual.guildRosterRead.online
    check(read({presence=5})==nil and read({presence=1})==true and read({presence=4})==false,"an enum without the mobile value behaves as before")
    local r,u,w=fresh({Online=1,Offline=4,OnlineMobile=nil}); u:event("ADDON_LOADED","WhoWho")
    check(r.manual.guildRosterRead.online({presence=nil})==nil,"no presence at all stays unknown")
end

-- Check status: a mobile guildmate shows Offline, and no last-online time is saved.
do
    local p,s,e=fresh(ENUM)
    e.issecrettable=function() return false end
    e.C_Secrets={ShouldUnitIdentityBeSecret=function() return false end}
    e.IsInRaid=function() return false end; e.GetNumSubgroupMembers=function() return 0 end
    e.UnitExists=function() return false end
    e.C_CreatureInfo={GetClassInfo=function() return {classFile="MAGE"} end}
    e.C_Club={GetGuildClubId=function() return 5 end,AreMembersReady=function() return true end,
        GetClubMembers=function() return {1} end,
        GetMemberInfo=function() return {name="Ari North",guid="g1",presence=ENUM.OnlineMobile,classID=8,level=60} end}
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    local S=p.Shell
    S.addButton:Click(); local f=S.editor.controls; f.formName:SetText("Ari North"); f.formSave:Click()
    S.checkStatus:Click()
    check(S.selected.presenceReport and S.selected.presenceReport.online==false and S.selected.presenceReport.source=="Guild","Check status: a mobile guildmate reads Offline from the guild list")
    check(S.selected.onlineAt==nil,"Check status: no last-online time is saved")
    check(S.detail.attempt:GetText()=="Found in your guild.","Check status: the guild still found the Friend")
    s:event("PLAYER_LOGOUT")
    local record=e.WhowhoAddressBookDB.regions[3][S.selected.id]
    check(record.lastKnown and record.lastKnown.onlineAt==nil,"Check status: no online time reaches the save at logout")
end

-- The Refresh button and the login refresh.
local function seeded()
    local seed,ss=H.answered(root,nil,nil,{region=3,time=100}); ss:event("ADDON_LOADED","WhoWho")
    local store=seed.manual.store
    local r=assert(store.add({fullName="Ari North",region=3,identityState="resolved",membership="friend",note=""},100))
    assert(store.observe(r.id,3,"Ari North","g1","Guild",100,nil,nil,5))
    return store.export(),r.id
end
local function rosterClient(db)
    local p,s,e=H.answered(root,nil,nil,{region=3,time=101,db=db})
    local t={ready=false,rows={{name="Ari North",guid="g1",presence=ENUM.OnlineMobile,classID=8,level=50}}}
    e.InCombatLockdown=function() return false end
    e.Enum={ClubMemberPresence=ENUM}
    e.C_Secrets={ShouldUnitIdentityBeSecret=function() return false end}
    e.IsInRaid=function() return false end; e.GetNumSubgroupMembers=function() return 0 end
    e.UnitExists=function() return false end
    e.C_Club={GetGuildClubId=function() return 5 end,AreMembersReady=function() return t.ready end,
        GetClubMembers=function() return {1} end,GetMemberInfo=function(_,id) return t.rows[id] end}
    e.C_RecentAllies={IsSystemSupported=function() return false end,IsSystemEnabled=function() return false end,
        IsRecentAllyDataReady=function() return false end,GetRecentAllies=function() return {} end}
    e.C_CreatureInfo={GetClassInfo=function() return {classFile="MAGE"} end}
    s:event("ADDON_LOADED","WhoWho")
    return p,s,e,t
end
local function rowOf(p,id) p.manual.refresh(); for _,r in ipairs(p.manual.records) do if r.id==id then return r end end end
do
    local db,id=seeded()
    -- Login refresh.
    local p,s,e,t=rosterClient(db)
    t.ready=true
    s:event("PLAYER_ENTERING_WORLD",false,true); s:event("INITIAL_CLUBS_LOADED")
    local r=rowOf(p,id)
    check(r.presenceReport and r.presenceReport.online==false and r.presenceReport.source=="Guild","login refresh: a mobile guildmate reads Offline")
    check(r.onlineAt==nil,"login refresh: no last-online time is kept")
    -- Refresh button.
    local q,u,w,v=rosterClient(db)
    v.ready=true
    q.Toggle()
    q.Shell.refreshNow:Click()
    local r2=rowOf(q,id)
    check(r2.presenceReport and r2.presenceReport.online==false and r2.presenceReport.source=="Guild","Refresh button: a mobile guildmate reads Offline")
    check(r2.onlineAt==nil,"Refresh button: no last-online time is kept")
    -- The same guildmate in the game still counts as online and keeps a time.
    local a,b,c,d=rosterClient(db)
    d.ready=true; d.rows[1].presence=ENUM.Online
    a.Toggle(); a.Shell.refreshNow:Click()
    local r3=rowOf(a,id)
    check(r3.presenceReport and r3.presenceReport.online==true and r3.onlineAt~=nil,"an online guildmate is unchanged: online, with a time")
end

-- Player evidence: a mobile guildmate is captured as offline and the capture stays valid.
do
    for _,case in ipairs({{ENUM.OnlineMobile,false},{ENUM.Online,true},{ENUM.Offline,false}}) do
        local p,s,e=fresh(ENUM)
        e.C_Club={GetGuildClubId=function() return 5 end,AreMembersReady=function() return true end,
            GetClubMembers=function() return {1} end,
            GetMemberInfo=function() return {name="Ari North",guid="Player-12-ABCDEF",presence=case[1],classID=8,level=60} end}
        e.C_ChatInfo.InChatMessagingLockdown=function() return false end
        e.C_CreatureInfo={GetClassInfo=function() return {classFile="MAGE"} end}
        s:event("ADDON_LOADED","WhoWho")
        local capture=p.manual.guildRosterRead.capturePlayer("Ari North",function() return true end)
        check(capture and capture.online==case[2] and capture.guid=="Player-12-ABCDEF","capture: presence "..case[1].." reads online="..tostring(case[2]))
        check(capture.validate()==true and capture.current()==true,"capture: presence "..case[1].." stays valid")
    end
end

-- Guild says mobile while Recent Allies says online: Guild wins, the Friend reads Offline and no online time is written.
do
    local db,id=seeded()
    local p,s,e,t=rosterClient(db)
    t.ready=true
    e.C_RecentAllies={IsSystemSupported=function() return true end,IsSystemEnabled=function() return true end,
        IsRecentAllyDataReady=function() return true end,
        GetRecentAllies=function() return {{characterData={fullName="Ari North",guid="g1",classID=8,level=50},stateData={isOnline=true}}} end}
    s:event("PLAYER_ENTERING_WORLD",false,true); s:event("INITIAL_CLUBS_LOADED")
    p.Toggle(); p.Shell.refreshNow:Click()
    local r=rowOf(p,id)
    check(r.presenceReport and r.presenceReport.source=="Guild" and r.presenceReport.online==false,"refresh: Guild mobile beats Recent Allies online")
    check(r.onlineAt==nil,"refresh: no last-online time is written")
    s:event("PLAYER_LOGOUT")
    local saved=e.WhowhoAddressBookDB.regions[3][id]
    check(saved.lastKnown and saved.lastKnown.onlineAt==nil,"refresh: no online time reaches the save at logout")
end

print(string.format("RESULT guild-mobile %d passed",count))
