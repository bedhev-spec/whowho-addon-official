-- A name saved or typed in one letter case matches the client's spelling of it; the saved spelling is untouched.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

-- Unit, Recent Allies, native Friends and Guild evidence for a typed name in another case.
do
    local P,sim,e=H.fresh(root,{automaticNameplates=false},nil,{region=3,time=100})
    local native,typed,guid="Élodie Pâlemont","élodie pâlemont","Player-12-ABCDEF"
    local units={}
    e.InCombatLockdown=function() return false end
    e.UnitExists=function(token) return units[token]~=nil end
    e.UnitIsPlayer=e.UnitExists
    e.UnitGUID=function(token) return units[token] and units[token].guid end
    e.GetUnitName=function(token) return units[token] and units[token].name end
    e.UnitClass=function(token) return nil,units[token] and units[token].class end
    e.UnitLevel=function(token) return units[token] and units[token].level end
    e.UnitIsConnected=function() return true end
    e.UnitFactionGroup=function() return "Horde" end
    e.C_Secrets.ShouldUnitIdentityBeSecret=function() return false end
    e.C_ChatInfo={InChatMessagingLockdown=function() return false end}
    e.RAID_CLASS_COLORS={MAGE={},WARRIOR={}}
    e.LOCALIZED_CLASS_NAMES_MALE={MAGE="Mage",WARRIOR="Guerrier"}
    e.LOCALIZED_CLASS_NAMES_FEMALE={MAGE="Mage",WARRIOR="Guerrière"}
    e.C_CreatureInfo={GetClassInfo=function(id) return {classFile=id==1 and "WARRIOR" or "MAGE"} end}
    local recentOn,friendOn,guildOn=false,false,false
    local ally={fullName=native,guid=guid,classID=2,level=36}
    e.C_RecentAllies={IsSystemSupported=function() return recentOn end,IsSystemEnabled=function() return true end,
        IsRecentAllyDataReady=function() return true end,
        GetRecentAllyByFullName=function() return {characterData=ally,stateData={isOnline=true}} end}
    e.C_FriendList={IsLegacyFriendSystemEnabled=function() return friendOn end,
        GetFriendInfo=function() return {name=native,guid=guid,className="Guerrier",level=31,connected=true} end}
    local entry={name=native,guid=guid,classID=1,level=51,presence=1}
    e.Enum={ClubMemberPresence={Online=1,Offline=3}}
    e.C_Club={GetGuildClubId=function() return guildOn and 7 or nil end,AreMembersReady=function() return true end,
        GetClubMembers=function() return {1} end,GetMemberInfo=function() return entry end}
    sim:event("ADDON_LOADED","WhoWho")
    local A=P.manual
    local function resolve() return A.playerEvidence.resolve(typed,A.store,3) end

    units.target={name=native,guid=guid,class="MAGE",level=23}
    local seen=resolve()
    check(seen and seen.source=="Target" and seen.name==native and seen.guid==guid and seen.class=="MAGE" and seen.validate(),
        "a lowercase typed name finds the capitalized target")
    units.target=nil
    check(not resolve(),"nothing is found once the unit is gone")
    recentOn=true
    seen=resolve()
    check(seen and seen.source=="Recent Allies" and seen.class=="MAGE" and seen.level==36 and seen.validate(),"Recent Allies row in another case")
    recentOn=false
    friendOn=true
    seen=resolve()
    check(seen and seen.source=="Native Friends" and seen.class=="WARRIOR" and seen.level==31 and seen.validate(),"native Friends row in another case")
    friendOn=false
    guildOn=true
    seen=resolve()
    check(seen and seen.source=="Guild" and seen.class=="WARRIOR" and seen.level==51 and seen.guid==guid and seen.validate(),
        "Guild roster row in another case")
    entry.guid="Player-12-OTHER"
    check(not seen.validate(),"a changed guild row stops validating")
    entry.guid=guid
    entry.name="Someone Else"
    check(not resolve(),"another name is still no match")

    -- Follow-up: a Quick Add typed in lowercase over a live target stores the unit's class and GUID, under the typed spelling.
    entry.name=native; guildOn=false
    units.target={name=native,guid=guid,class="MAGE",level=23}
    A.checkFriend=function() end
    A.targetCheck.check=function() end
    local saved=assert(A.save(nil,"friend",typed,"n",nil,nil,false,
        {quickAdd=true,name=native,guid=guid,region=3,store=A.store,source="Player menu"}))
    local record=A.store.find(3,native,guid)
    check(record and record.id==saved.id and record.fullName==typed,"saved spelling kept")
    check(record.lastKnown and record.lastKnown.guid==guid and record.lastKnown.class and record.lastKnown.class.value=="MAGE",
        "Quick Add in another case attaches the unit's metadata")
    check(sim.forbiddenCalls==0,"no forbidden calls (evidence)")
end

-- Guild roster absence is not recorded while the roster lists the name in another case.
do
    local P,sim,e=H.fresh(root,nil,nil,{region=3,time=100})
    local rows={a={name="Bryan Stone",guid="Player-1-A2"},b={name="Mira West",guid="Player-1-B"}}
    e.InCombatLockdown=function() return false end
    e.C_Club={GetGuildClubId=function() return 7 end,AreMembersReady=function() return true end,
        GetClubMembers=function() return {"a","b"} end,GetMemberInfo=function(_,id) return rows[id] end}
    sim:event("ADDON_LOADED","WhoWho")
    local read=P.manual.guildRosterRead
    check(read.captureAbsence(e.C_Club,7,"bryan stone","Player-1-A")==nil,"a roster row in another case blocks the absence snapshot")
    check(read.captureAbsence(e.C_Club,7,"Bryan Stone","Player-1-A")==nil,"same case still blocks it")
    check(type(read.captureAbsence(e.C_Club,7,"Other Person","Player-1-A"))=="function","a name that is not listed still captures")
    check(sim.forbiddenCalls==0,"no forbidden calls (absence)")
end

-- An online time noted under two spellings of one Friend keeps the newest time and the known GUID.
do
    local P,sim=H.fresh(root,nil,nil,{region=3,time=100})
    sim:event("ADDON_LOADED","WhoWho")
    local A=P.manual
    local friend=assert(A.store.add({fullName="bryan stone",region=3,identityState="resolved",membership="friend",note="n"},90))
    A.noteOnline(friend.id,3,"Bryan Stone","Player-1-A",200)
    A.noteOnline(friend.id,3,"bryan stone",nil,150)
    check(A.flushOnline(),"the session online time is saved")
    local known=A.store.get(friend.id).lastKnown
    check(known and known.onlineAt==200 and known.guid=="Player-1-A" and A.store.get(friend.id).fullName=="bryan stone",
        "an older note in another case neither replaces the time nor drops the GUID")
    check(sim.forbiddenCalls==0,"no forbidden calls (online)")
end

-- Quick Add keeps the picked player's evidence when only the letter case of the name field changes (the form capitalizes it).
do
    local clock={region=3,time=100}
    local P,sim,e=H.fresh(root,nil,nil,clock)
    local native,guid="Bryan Stone","Player-1-ABC"
    e.InCombatLockdown=function() return false end
    e.UnitExists=function(token) return token=="player" end
    e.UnitIsPlayer=e.UnitExists
    e.UnitGUID=function(token) return token=="player" and "Player-1-123" end
    e.GetUnitName=function() return "Current Character" end
    e.C_ChatInfo={InChatMessagingLockdown=function() return false end}
    e.GetPlayerInfoByGUID=function() return "Mage","MAGE" end
    e.RAID_CLASS_COLORS={MAGE={}}
    sim:event("ADDON_LOADED","WhoWho")
    local A=P.manual
    A.checkFriend=function() end
    sim:event("CHAT_MSG_SAY","unused",native,nil,nil,nil,nil,nil,nil,nil,nil,nil,guid)
    P.Shell.Open()
    local observation=assert(A.playerEvidence.resolve(native,A.store,3))
    P.Shell.OpenPlayerAdd("friend",native,{quickAdd=true,name=native,guid=guid,region=3,store=A.store,
        source="Chat menu",observation=observation})
    local f=P.Shell.editor.controls
    f.formName:SetText("bryan stone"); f.formNote:SetText("x"); f.formName:ClearFocus(); f.formSave:Click()
    check(not f.form:IsShown(),"the lowercase Quick Add saves")
    local saved=A.store.find(3,native)
    check(saved and saved.fullName==native,"the field is saved with capital first letters")
    check(saved.lastKnown and saved.lastKnown.guid==guid and saved.lastKnown.class and saved.lastKnown.class.value=="MAGE",
        "the picked player's class and GUID still attach")
    check(sim.forbiddenCalls==0,"no forbidden calls (quick add)")
end

-- A folded name match with another GUID is still refused, from every roster source.
do
    local P,sim,e=H.fresh(root,nil,nil,{region=3,time=100})
    local row={name="Bryan Stone",guid="Player-1-00000B",classID=1,level=40,presence=1}
    local on={recent=false,friend=false,guild=false}
    e.InCombatLockdown=function() return false end
    e.C_ChatInfo={InChatMessagingLockdown=function() return false end}
    e.RAID_CLASS_COLORS={WARRIOR={}}
    e.LOCALIZED_CLASS_NAMES_MALE={WARRIOR="Guerrier"}; e.LOCALIZED_CLASS_NAMES_FEMALE={WARRIOR="Guerrière"}
    e.C_CreatureInfo={GetClassInfo=function() return {classFile="WARRIOR"} end}
    e.C_RecentAllies={IsSystemSupported=function() return on.recent end,IsSystemEnabled=function() return true end,
        IsRecentAllyDataReady=function() return true end,
        GetRecentAllyByFullName=function() return {characterData={fullName=row.name,guid=row.guid,classID=1,level=40},stateData={isOnline=true}} end}
    e.C_FriendList={IsLegacyFriendSystemEnabled=function() return on.friend end,
        GetFriendInfo=function() return {name=row.name,guid=row.guid,className="Guerrier",level=40,connected=true} end}
    e.Enum={ClubMemberPresence={Online=1,Offline=3}}
    e.C_Club={GetGuildClubId=function() return on.guild and 7 or nil end,AreMembersReady=function() return true end,
        GetClubMembers=function() return {1} end,GetMemberInfo=function() return row end}
    sim:event("ADDON_LOADED","WhoWho")
    local A=P.manual
    -- Only the record's own GUID can refuse the row (no saved evidence to disagree with it).
    assert(A.store.add({fullName="bryan stone",guid="Player-1-00000A",region=3,identityState="resolved",membership="friend",note="n"},90))
    for _,source in ipairs({"guild","recent","friend"}) do
        for key in pairs(on) do on[key]=key==source end
        row.guid="Player-1-00000B"
        local got=A.playerEvidence.resolve("bryan stone",A.store,3)
        check(got==nil,source.." row of another GUID is refused across case")
        row.guid="Player-1-00000A"
        local seen=A.playerEvidence.resolve("bryan stone",A.store,3)
        check(seen and seen.guid=="Player-1-00000A" and seen.class=="WARRIOR","the same GUID is accepted across case ("..source..")")
    end
    check(sim.forbiddenCalls==0,"no forbidden calls (conflict)")
end

-- Case-only twins from old saves: roster evidence goes to the twin the client's spelling resolves to
-- (exact spelling, else lowest id), whichever twin is checked first.
do
    local function world(source,nativeName)
        local base,bsim=H.fresh(root,nil,nil,{region=3,time=100})
        bsim:event("ADDON_LOADED","WhoWho")
        local one=assert(base.manual.store.add({fullName="mira stone",region=3,identityState="resolved",membership="friend",note="n"},90))
        local data=base.manual.store.export()
        local copy={}
        for k,v in pairs(data.regions[3][one.id]) do copy[k]=v end
        copy.id=one.id+1; copy.fullName="Mira Stone" -- the exact spelling is not the lowest id
        data.regions[3][copy.id]=copy; data.nextId=copy.id+1
        local P,sim,e=H.fresh(root,nil,nil,{region=3,time=100,db=data})
        local row={name=nativeName,guid="Player-1-00000C"}
        local profile={}
        e.InCombatLockdown=function() return false end
        e.C_ChatInfo={InChatMessagingLockdown=function() return false end}
        e.issecrettable=function() return false end
        e.C_Secrets={ShouldUnitIdentityBeSecret=function() return false end}
        e.RAID_CLASS_COLORS={WARRIOR={}}
        e.LOCALIZED_CLASS_NAMES_MALE={WARRIOR="Guerrier"}; e.LOCALIZED_CLASS_NAMES_FEMALE={WARRIOR="Guerrière"}
        e.C_CreatureInfo={GetClassInfo=function() return {classFile="WARRIOR"} end}
        if source=="guild" then
            row.classID,row.level,row.presence=1,40,1
            e.Enum={ClubMemberPresence={Online=1,Offline=3}}
            e.C_Club={GetGuildClubId=function() return 7 end,AreMembersReady=function() return true end,
                GetClubMembers=function() return {1} end,GetMemberInfo=function() return row end}
        elseif source=="recent" then
            e.C_RecentAllies={IsSystemSupported=function() return true end,IsSystemEnabled=function() return true end,
                IsRecentAllyDataReady=function() return true end,
                GetRecentAllyByFullName=function() return {characterData={fullName=row.name,guid=row.guid,classID=1,level=40},stateData={isOnline=true}} end}
        elseif source=="friend" then
            e.C_FriendList={IsLegacyFriendSystemEnabled=function() return true end,
                GetFriendInfo=function() return {name=row.name,guid=row.guid,className="Guerrier",level=40,connected=true} end}
        elseif source=="chat" then
            e.UnitExists=function(unit) return unit=="player" end
            e.UnitIsPlayer=e.UnitExists
            e.UnitGUID=function(unit) return unit=="player" and "Player-1-000001" or nil end
            e.GetUnitName=function() return "Current Character" end
            e.GetPlayerInfoByGUID=function() return "Warrior",profile.class end
        else
            e.IsInRaid=function() return false end; e.GetNumSubgroupMembers=function() return 1 end
            e.UnitExists=function(unit) return unit=="party1" end
            e.UnitIsUnit=function() return false end
            e.GetUnitName=function() return row.name end; e.UnitGUID=function() return row.guid end
            e.UnitClass=function() return "Warrior","WARRIOR" end; e.UnitLevel=function() return 40 end
            e.UnitIsConnected=function() return true end
        end
        sim:event("ADDON_LOADED","WhoWho")
        if source=="chat" then
            -- The profile is unreadable at the event, so nothing is published and the class is retried at resolve time.
            sim:event("CHAT_MSG_SAY","unused",row.name,nil,nil,nil,nil,nil,nil,nil,nil,nil,row.guid)
            profile.class="WARRIOR"
        end
        return P,sim,one.id
    end
    for _,source in ipairs({"guild","recent","friend","chat","group"}) do
        for _,nativeName in ipairs({"Mira Stone","MIRA STONE"}) do
            for _,flip in ipairs({false,true}) do
                local P,sim,low=world(source,nativeName)
                local A=P.manual
                local ownerId=nativeName=="Mira Stone" and low+1 or low
                local order=flip and {low+1,low} or {low,low+1}
                local tag=source.." '"..nativeName.."' (checked "..order[1].." first)"
                for _,id in ipairs(order) do
                    local current=A.store.get(id)
                    if source~="group" then
                        local seen=A.playerEvidence.resolve(current.fullName,A.store,3)
                        check((seen~=nil)==(id==ownerId),"evidence reaches only the owning twin: "..tag)
                    end
                    if source=="guild" or source=="group" then
                        local message=A.checkFriend(current)
                        local label=source=="guild" and "Guild" or "Party"
                        check(message==label..(id==ownerId and " report found." or " identity conflicts with the saved Friend."),
                            "the check message tells the owner from the other twin, got '"..tostring(message).."': "..tag)
                    end
                end
                if source=="guild" or source=="group" then
                    local owner,other=A.store.get(ownerId),A.store.get(order[1]==ownerId and order[2] or order[1])
                    check(owner.lastKnown and owner.lastKnown.guid=="Player-1-00000C","the owning twin gets the GUID: "..tag)
                    check(not other.lastKnown,"the other twin gets nothing: "..tag)
                end
                check(sim.forbiddenCalls==0,"no forbidden calls: "..tag)
            end
        end
    end
end

print(("RESULT name case sources %d checks passed"):format(count))
