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

print(("RESULT name case sources %d checks passed"):format(count))
