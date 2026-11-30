-- Shared simulated world for the presence_absent_*_spec family; no native capability is established.
return function(root)
local H=dofile(root.."/tests/addon/harness.lua")
local function seed(count)
    local p,s=H.fresh(root,nil,nil,{region=3,time=100}); s:event("ADDON_LOADED","WhoWho")
    local ids={}
    for i=1,count do
        local name="Person"..i.." North"
        ids[i]=assert(p.manual.store.add({fullName=name,region=3,identityState="resolved",membership="friend",note=""},100)).id
    end
    return p.manual.store.export(),ids
end
local function setup(db,clock,prefs)
    local config={region=3,time=clock or 100,db=db}
    local p,s,e=H.fresh(root,prefs,nil,config)
    local t={group=0,guild=0,members=0,recent=0,order={},rows={},allies={},units={}}
    e.InCombatLockdown=function() return false end
    e.C_Secrets={ShouldUnitIdentityBeSecret=function() return false end}
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() t.group=t.group+1; if t.group==1 then t.order[#t.order+1]="group" end; return t.unitCount or 0 end
    e.UnitExists=function(unit) return t.units[unit]~=nil end
    e.UnitIsUnit=function() return false end
    e.GetUnitName=function(unit) return t.units[unit].name end
    e.UnitGUID=function(unit) return t.units[unit].guid end
    e.UnitClass=function() return "Mage","MAGE" end
    e.UnitLevel=function() return 42 end
    e.UnitIsConnected=function(unit) return t.units[unit].online end
    e.C_Club={GetGuildClubId=function() return 5 end,AreMembersReady=function() return true end,
        GetClubMembers=function() t.guild=t.guild+1; t.order[#t.order+1]="guild"; local ids={}; for i in ipairs(t.rows) do ids[i]=i end; return ids end,
        GetMemberInfo=function(_,id) t.members=t.members+1; return t.rows[id] end}
    e.Enum={ClubMemberPresence={Online=1,Away=2,Busy=3,Offline=4}}
    e.C_RecentAllies={IsSystemSupported=function() return true end,IsSystemEnabled=function() return true end,
        IsRecentAllyDataReady=function() return true end,
        GetRecentAllies=function() t.recent=t.recent+1; t.order[#t.order+1]="recent"; return t.allies end,
        GetRecentAllyByFullName=function(name) return t.byName and t.byName[name] end,
        TryRequestRecentAlliesData=function() error("request forbidden") end}
    e.C_CreatureInfo={GetClassInfo=function() return {classFile="MAGE"} end}
    s:event("ADDON_LOADED","WhoWho")
    return p,s,e,t,config
end
local function guild(name,guid,online) return {name=name,guid=guid,presence=online and 1 or 4} end
local function ally(name,guid,online) return {characterData={fullName=name,guid=guid},stateData={isOnline=online}} end
local function row(p,id)
    p.manual.refresh()
    for _,r in ipairs(p.manual.records) do if r.id==id then return r end end
end
local function caption(p,id) local r=row(p,id); local _,c,d=p.RosterModel.Presence(r); return c,d end
local function unknownFilter(p,id)
    p.manual.refresh()
    for _,r in ipairs(p.RosterModel.Filter(p.manual.records,{section="friend",statusFilter="Unknown"})) do if r.id==id then return true end end
    return false
end
return {H=H,seed=seed,setup=setup,guild=guild,ally=ally,row=row,caption=caption,unknownFilter=unknownFilter}
end
