-- Simulated manual TOC only; this does not establish native client capability.
-- Friend status wording, the saved last-online time, and its survival across a reload.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local checks=0
local function check(value,message) checks=checks+1; assert(value,message) end

local function boot(locale,db,time)
    local config={region=3,time=time or 100,db=db}
    local p,s,e=H.fresh(root,{automaticTarget=false},nil,config)
    local world={target=nil,online=true}
    e.GetLocale=function() return locale end
    e.issecrettable=function() return false end
    e.InCombatLockdown=function() return false end
    e.UnitExists=function() return world.target~=nil end
    e.UnitIsPlayer=function() return true end
    e.GetUnitName=function() return world.target.name end
    e.UnitGUID=function() return world.target.guid end
    e.UnitClass=function() return "Mage","MAGE" end
    e.UnitLevel=function() return 42 end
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
        local item=A.records[1]
        item.presence,item.connectionEvidence,item.presenceReport,item.source,item.observed=nil,nil,nil,nil,nil
        for key,value in pairs(case[1]) do item[key]=value end
        S.Refresh(); S.Select(A.records[1])
        check(S.rows[1].status:GetText()==case[2],locale.." row caption "..index)
        check(S.detail.current:GetText()==case[2],locale.." detail caption "..index)
    end
    check(id==A.records[1].id,"the same Friend carried every case")
end

-- A Target sighting and an online report save the time; an offline report, a repeat inside a step and an older time do not.
local p,s,e,A,S,world,config=boot("enUS")
local ari=addFriend(A,"Ari North")
check(not savedKnown(e,ari),"nothing saved before any evidence")
world.target={name="Ari North",guid="guid-a"}
check(A.targetCheck.check(A.store.get(ari))=="Target observed.","target check ran")
check(savedKnown(e,ari).onlineAt==100,"a Target sighting saves the online time")
config.time=130
A.targetCheck.check(A.store.get(ari))
check(savedKnown(e,ari).onlineAt==100,"a sighting inside one step keeps the saved time")
config.time=170
A.targetCheck.check(A.store.get(ari))
check(savedKnown(e,ari).onlineAt==170,"a later sighting moves the time forward")
config.time=150
A.targetCheck.check(A.store.get(ari))
check(savedKnown(e,ari).onlineAt==170,"the saved time never moves backwards")
world.target=nil

local bea=addFriend(A,"Bea North")
world.ally={name="Bea North",guid="guid-b"}; world.online=false; config.time=200
A.targetCheck.check(A.store.get(bea))
check(not (savedKnown(e,bea) or {}).onlineAt,"an offline report saves no online time")
world.online=true; config.time=210
A.targetCheck.check(A.store.get(bea))
check(savedKnown(e,bea).onlineAt==210,"an online report saves the online time")
config.time=240; world.online=false
A.targetCheck.check(A.store.get(bea))
check(savedKnown(e,bea).onlineAt==210,"a later offline report keeps the saved time")

-- A Friend never seen online has nothing to restore.
local cy=addFriend(A,"Cy North")
check(not (savedKnown(e,cy) or {}).onlineAt,"an unseen Friend saves nothing")

-- Reload: the same SavedVariables show the saved time, and live evidence still wins over it.
local saved=e.WhowhoAddressBookDB
local p2,s2,e2,A2,S2,world2,config2=boot("enUS",saved,900)
local byName={}
for _,item in ipairs(A2.records) do byName[item.fullName]=item end
check(byName["Ari North"].onlineAt==170 and byName["Cy North"].onlineAt==nil,"the saved time reaches the row")
S2.Refresh()
local function rowFor(name) for _,row in ipairs(S2.rows) do if row.record and row.record.fullName==name then return row end end end
check(rowFor("Ari North").status:GetText()=="Seen online","a Friend with a saved time reads Seen online after a reload")
check(rowFor("Cy North").status:GetText()=="Unknown","a Friend without one reads Unknown")
S2.Select(byName["Ari North"])
check(S2.detail.current:GetText()=="Seen online" and S2.detail.observation:GetText()=="D170","the detail shows the saved date")
check(rowFor("Ari North").statusIcon:IsShown(),"the clock icon shows")
s2:fire(rowFor("Ari North").statusHover,"OnEnter")
check(e2.GameTooltip:GetText()=="Seen online D170. It may have changed.","the tooltip shows the date")
s2:fire(rowFor("Ari North").statusHover,"OnLeave")
world2.ally={name="Ari North",guid="guid-a"}; world2.online=false; config2.time=910
A2.targetCheck.check(A2.store.get(byName["Ari North"].id))
S2.Refresh()
check(rowFor("Ari North").status:GetText()=="Offline","a fresh offline check wins over the saved time")
check(savedKnown(e2,byName["Ari North"].id).onlineAt==170,"the offline check leaves the saved time")
world2.online=true; config2.time=950
A2.targetCheck.check(A2.store.get(byName["Ari North"].id))
S2.Refresh()
check(rowFor("Ari North").status:GetText()=="Seen online" and savedKnown(e2,byName["Ari North"].id).onlineAt==950,"a fresh online check shows and saves")

-- The French reload shows the French wording and tooltip.
local _,s3,e3,A3,S3=boot("frFR",e2.WhowhoAddressBookDB,2000)
S3.Refresh()
local frRow
for _,row in ipairs(S3.rows) do if row.record and row.record.fullName=="Ari North" then frRow=row end end
check(frRow.status:GetText()=="Aperçu en ligne","French row wording after a reload")
s3:fire(frRow.statusHover,"OnEnter")
check(e3.GameTooltip:GetText():find("Aperçu en ligne",1,true) and e3.GameTooltip:GetText():find("D950",1,true),"French tooltip with the date")

-- A returning Friend shows no time from before it left.
local old=A2.records[1]
for _,item in ipairs(A2.records) do if item.fullName=="Ari North" then old=item end end
local moved=assert(A2.save(old,"blacklist","Ari North","",nil,{"spam"},true))
check(moved.membership=="blacklist","moved to the Blacklist")
local back=assert(A2.move(moved))
check(back.membership=="friend" and back.onlineAt==nil and not (savedKnown(e2,back.id) or {}).onlineAt,"a returning Friend has no saved online time")
check(savedKnown(e2,back.id).class.value=="MAGE","the returning Friend keeps its class")

-- An old save without the field loads.
local legacy=e2.WhowhoAddressBookDB
for _,record in pairs(legacy.regions[3]) do if record.lastKnown then record.lastKnown.onlineAt=nil end end
local _,_,_,A4=boot("enUS",legacy,3000)
check(#A4.records==3 and A4.records[1].onlineAt==nil,"an old save without the time loads")

print("RESULT friend-status "..checks.." passed 0 failed; simulated, no client capability established")
