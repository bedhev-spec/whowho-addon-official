-- Simulated manual TOC only; this does not establish native client capability.
-- Friend status wording, the session online time, its logout flush, and its survival across a reload.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local checks=0
local function check(value,message) checks=checks+1; assert(value,message) end
local sims={}

local function boot(locale,db,time)
    local config={region=3,time=time or 100,db=db}
    local p,s,e=H.fresh(root,{automaticTarget=false},nil,config)
    sims[#sims+1]=s
    local world={target=nil,online=true,connected=true,metadata=true}
    e.GetLocale=function() return locale end
    e.issecrettable=function() return false end
    e.InCombatLockdown=function() return false end
    e.UnitExists=function() return world.target~=nil end
    e.UnitIsPlayer=function() return true end
    e.UnitIsConnected=function() return world.connected end
    e.GetUnitName=function() return world.target.name end
    e.UnitGUID=function() return world.target.guid end
    e.UnitClass=function() if world.metadata then return "Mage","MAGE" end end
    e.UnitLevel=function() if world.metadata then return 42 end end
    e.date=function(format,at)
        if format=="%d/%m/%Y %H:%M" then return "D"..tostring(at) end
        return "2026-11-18 12:30"
    end
    e.C_RecentAllies={IsSystemSupported=function() return true end,IsSystemEnabled=function() return true end,
        IsRecentAllyDataReady=function() return true end,
        GetRecentAllyByFullName=function(name)
            if not world.ally or world.ally.name~=name then return nil end
            return {characterData={fullName=name,guid=world.ally.guid,level=42,classID=8},stateData={isOnline=world.online}}
        end}
    e.C_CreatureInfo={GetClassInfo=function() return {classFile="MAGE"} end}
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    return p,s,e,p.manual,p.Shell,world,config
end
local function savedKnown(e,id) return e.WhowhoAddressBookDB.regions[3][id].lastKnown end
local function addFriend(A,name)
    local item=assert(A.save(nil,"friend",name,"",nil))
    return item.id
end
local function item(A,id) for _,record in ipairs(A.records) do if record.id==id then return record end end end

-- Every online state displays as "Seen online"; Offline and Unknown keep their wording.
for _,locale in ipairs({"enUS","frFR"}) do
    local p,_,_,A,S=boot(locale)
    local id=addFriend(A,"Ari North")
    local seenOnline,offline,unknown=p.L("Seen online"),p.L("Offline"),p.L("Unknown")
    check(seenOnline==(locale=="frFR" and "Aperçu en ligne" or "Seen online"),"Seen online wording in "..locale)
    check(offline~=seenOnline and unknown~=seenOnline and offline==(locale=="frFR" and "Hors ligne" or "Offline"),"other wording stays")
    local cases={
        {{presence="Online",connectionEvidence=true},seenOnline},
        {{presence="Offline",connectionEvidence=true},offline},
        {{presenceReport={kind="listed",online=true,source="Guild"}},seenOnline},
        {{presenceReport={kind="checked",online=true,source="Party"}},seenOnline},
        {{presenceReport={kind="listed",online=false,source="Guild"}},offline},
        {{presence="Seen",source="Target",observed="2026-11-17 12:00"},seenOnline},
        {{presenceReport={kind="checked",source="Who"}},unknown},
        {{},unknown},
    }
    for index,case in ipairs(cases) do
        local record=A.records[1]
        record.presence,record.connectionEvidence,record.presenceReport,record.source,record.observed=nil,nil,nil,nil,nil
        for key,value in pairs(case[1]) do record[key]=value end
        S.Refresh(); S.Select(A.records[1])
        check(S.rows[1].status:GetText()==case[2],locale.." row caption "..index)
        check(S.detail.current:GetText()==case[2],locale.." detail caption "..index)
    end
    check(id==A.records[1].id,"the same Friend carried every case")
end

-- Online proof is kept in memory: nothing is written during play, and only a connected, readable sighting counts.
local p,s,e,A,S,world,config=boot("enUS")
local ari=addFriend(A,"Ari North")
check(not item(A,ari).onlineAt,"nothing before any evidence")
world.target={name="Ari North",guid="guid-a"}
world.connected=false
check(A.targetCheck.check(A.store.get(ari))=="Target observed.","a disconnected target is still observed")
check(item(A,ari).presence=="Seen" and not item(A,ari).onlineAt,"a disconnected target records no online time")
world.connected=true
-- The first sighting saved class and level as before; from here on a sighting changes nothing on disk.
local book=e.WhowhoAddressBookDB
A.targetCheck.check(A.store.get(ari))
check(item(A,ari).onlineAt==100 and e.WhowhoAddressBookDB==book,"a Target sighting records the time without writing")
config.time=130
A.targetCheck.check(A.store.get(ari))
check(item(A,ari).onlineAt==130,"a later sighting advances the time")
config.time=110
A.targetCheck.check(A.store.get(ari))
check(item(A,ari).onlineAt==130,"an older time never replaces a later one")
config.time=170
A.targetCheck.check(A.store.get(ari))
check(item(A,ari).onlineAt==170,"the time keeps advancing in memory")

world.metadata=false
local dee=addFriend(A,"Dee North")
world.target={name="Dee North",guid="guid-d"}
config.time=180
A.targetCheck.check(A.store.get(dee))
check(item(A,dee).onlineAt==180 and not item(A,dee).class,"a Target with no readable class or level still records online")
world.metadata=true
world.target=nil

local bea=addFriend(A,"Bea North")
world.ally={name="Bea North",guid="guid-b"}; world.online=false; config.time=200
A.targetCheck.check(A.store.get(bea))
check(not item(A,bea).onlineAt,"an offline report records no online time")
world.online=true; config.time=210
A.targetCheck.check(A.store.get(bea))
check(item(A,bea).onlineAt==210,"an online report records the online time")
config.time=240; world.online=false
A.targetCheck.check(A.store.get(bea))
check(item(A,bea).onlineAt==210,"a later offline report keeps the time")

local cy=addFriend(A,"Cy North")
check(not item(A,cy).onlineAt,"an unseen Friend has nothing to restore")

-- A deleted Friend leaves no time behind.
local gone=addFriend(A,"Gone North")
world.ally={name="Gone North",guid="guid-g"}; world.online=true; config.time=250
A.targetCheck.check(A.store.get(gone))
check(item(A,gone).onlineAt==250,"the Friend about to be deleted has a time")
check(A.delete(item(A,gone)),"deleted")

-- Logout saves the session times in one publish.
local store=A.store
local beforeLogout=e.WhowhoAddressBookDB
s:event("PLAYER_LOGOUT")
check(A.store~=store and e.WhowhoAddressBookDB~=beforeLogout,"logout publishes once")
check(savedKnown(e,ari).onlineAt==170 and savedKnown(e,dee).onlineAt==180 and savedKnown(e,bea).onlineAt==210,"logout saves the times")
check(not (savedKnown(e,cy) or {}).onlineAt,"an unseen Friend saves nothing")
check(savedKnown(e,ari).class.value=="MAGE","class is untouched by the flush")
local flushed=e.WhowhoAddressBookDB
s:event("PLAYER_LOGOUT")
check(e.WhowhoAddressBookDB==flushed,"a second logout finds nothing new to save")

-- Reload: the same SavedVariables show the saved time, and live evidence still wins over it.
local p2,s2,e2,A2,S2,world2,config2=boot("enUS",flushed,900)
local byName={}
for _,record in ipairs(A2.records) do byName[record.fullName]=record end
check(byName["Ari North"].onlineAt==170 and byName["Cy North"].onlineAt==nil,"the saved time reaches the row")
S2.Refresh()
local function rowFor(S,name) for _,row in ipairs(S.rows) do if row.record and row.record.fullName==name then return row end end end
check(rowFor(S2,"Ari North").status:GetText()=="Seen online","a Friend with a saved time reads Seen online after a reload")
check(rowFor(S2,"Cy North").status:GetText()=="Unknown","a Friend without one reads Unknown")
S2.Select(byName["Ari North"])
check(S2.detail.current:GetText()=="Seen online" and S2.detail.observation:GetText()=="D170","the detail shows the saved date")
check(rowFor(S2,"Ari North").statusIcon:IsShown(),"the clock icon shows")
s2:fire(rowFor(S2,"Ari North").statusHover,"OnEnter")
check(e2.GameTooltip:GetText()=="Seen online D170. It may have changed.","the tooltip shows the date")
s2:fire(rowFor(S2,"Ari North").statusHover,"OnLeave")
local ariId=byName["Ari North"].id
world2.ally={name="Ari North",guid="guid-a"}; world2.online=false; config2.time=910
A2.targetCheck.check(A2.store.get(ariId))
S2.Refresh()
check(rowFor(S2,"Ari North").status:GetText()=="Offline","a fresh offline check wins over the saved time")
check(item(A2,ariId).onlineAt==170,"the offline check leaves the saved time")
world2.online=true; config2.time=950
A2.targetCheck.check(A2.store.get(ariId))
S2.Refresh()
check(rowFor(S2,"Ari North").status:GetText()=="Seen online" and item(A2,ariId).onlineAt==950,"a fresh online check shows the newer time")
config2.time=500
world2.target=nil
check(A2.targetCheck.check(A2.store.get(ariId)) and item(A2,ariId).onlineAt==950,"a session time older than the saved one never replaces it")
A2.noteOnline(ariId,3,"Ari North","guid-a",100)
A2.refresh()
check(item(A2,ariId).onlineAt==950,"a session time older than the saved one is not shown")
-- A time noted without a guid saves through the guid the book already knows; with none known it is dropped.
local beaId,cyId=byName["Bea North"].id,byName["Cy North"].id
A2.noteOnline(beaId,3,"Bea North",nil,990)
A2.noteOnline(cyId,3,"Cy North",nil,990)
s2:event("PLAYER_LOGOUT")
check(savedKnown(e2,beaId).onlineAt==990,"the book's own guid completes a time noted without one")
check(not (savedKnown(e2,cyId) or {}).onlineAt,"a Friend with no known guid saves no time")

-- The French reload shows the French wording and tooltip.
local _,s3,e3,_,S3=boot("frFR",e2.WhowhoAddressBookDB,2000)
S3.Refresh()
local frRow=rowFor(S3,"Ari North")
check(frRow.status:GetText()=="Aperçu en ligne","French row wording after a reload")
s3:fire(frRow.statusHover,"OnEnter")
check(e3.GameTooltip:GetText():find("Aperçu en ligne",1,true) and e3.GameTooltip:GetText():find("D950",1,true),"French tooltip with the date")

-- A date that cannot be read leaves the tooltip without a broken sentence.
local _,s5,e5,A5,S5=boot("enUS",e2.WhowhoAddressBookDB,3000)
e5.date=function() return nil end
S5.Refresh()
local undated=rowFor(S5,"Ari North")
s5:fire(undated.statusHover,"OnEnter")
check(e5.GameTooltip:GetText()=="Last known status. It may have changed.","an unreadable date uses the no-date wording")

-- A moved Friend loses its time, in memory and on disk; it does not come back at logout.
local moved=assert(A2.save(item(A2,ariId),"blacklist","Ari North","",nil,{"spam"},true))
check(moved.membership=="blacklist","moved to the Blacklist")
local back=assert(A2.move(moved))
check(back.membership=="friend" and back.onlineAt==nil and not (savedKnown(e2,back.id) or {}).onlineAt,"a returning Friend has no online time")
s2:event("PLAYER_LOGOUT")
check(not (savedKnown(e2,back.id) or {}).onlineAt,"logout does not bring the old time back")
check(savedKnown(e2,back.id).class.value=="MAGE","the returning Friend keeps its class")

-- An old save without the field loads.
local legacy=e2.WhowhoAddressBookDB
for _,record in pairs(legacy.regions[3]) do if record.lastKnown then record.lastKnown.onlineAt=nil end end
local _,_,_,A4=boot("enUS",legacy,4000)
check(#A4.records==4 and A4.records[1].onlineAt==nil,"an old save without the time loads")

local forbidden=0
for _,sim in ipairs(sims) do forbidden=forbidden+sim.forbiddenCalls end
check(forbidden==0,"no forbidden native call")
print("RESULT friend-status "..checks.." passed 0 failed; simulated, no client capability established")
