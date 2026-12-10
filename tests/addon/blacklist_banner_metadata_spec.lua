-- Simulated widgets and native reads. Real game defaults and placement need client validation.
-- Banner and encounters: metadata retries, detail and hover reads.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh,shown,known,knownClass,visibleField,checkTabs,H=T.check,T.fresh,T.shown,T.known,T.knownClass,T.visibleField,T.checkTabs,T.H

do
    local p,s,e,A=fresh()
    local first=s:add("First Person","first")
    local other=s:add("Other Person","other")
    local calls=0
    e.UnitFactionGroup=function(token)
        calls=calls+1
        assert(token=="target" or token=="mouseover","metadata only reads the observed unit")
        return token=="target" and "Horde" or "Alliance"
    end
    e.UnitClass=function() return "Mage","MAGE" end
    e.GetRealZoneText=function() return "Durotar" end
    e.C_ClassColor={GetClassColor=function(class) return class=="MAGE" and {r=.4,g=.8,b=1} end}
    p.Toggle()
    p.Shell.SetSection("blacklist")
    p.Shell.Select(first)
    local store=A.store
    s:set("target",first.fullName,"different-guid",true)
    s:set("mouseover","Different Name",first.guid,true)
    check(calls==0 and A.store==store,"exact saved name and GUID conflicts never read or save faction")
    -- A GUID under another name alerts as the saved player but reads nothing; the stale mouseover is not kept (one GUID, one name).
    s:set("mouseover",nil,nil,true)
    s:set("target",first.fullName,first.guid,true)
    local saved=e.WhowhoAddressBookDB
    local evidence=assert(saved.regions[3][first.id].lastKnown)
    check(evidence.guid==first.guid and evidence.class.value=="MAGE" and evidence.faction.value=="Horde"
        and evidence.faction.source=="Target","the exact target persists its class and unlocalized faction together")
    s:tick(.5)
    s:set("target",nil,nil,true)
    s:set("target",first.fullName,first.guid,true)
    check(calls==2 and e.WhowhoAddressBookDB==saved and known(A,first).faction.at==100,
        "polling and repeated identical metadata perform no new SavedVariables writes")
    check(p.Shell.detail.meta:GetText()=="Mage  ·  Horde" and not p.Shell.detail.affiliation:IsShown(),
        "selected Blacklist entry displays verified faction beside its class")
    s:event("PLAYER_LOGOUT")
    local previous=e.WhowhoEncounterDB
    local restored,_,re,A2=fresh(nil,nil,previous,saved)
    re.UnitFactionGroup=function() error("rendering must not read a native unit") end
    re.C_ClassColor=e.C_ClassColor
    restored.Toggle()
    restored.Shell.SetSection("blacklist")
    for _,record in ipairs(A2.records) do
        if record.id==first.id then restored.Shell.Select(record) end
    end
    local restoredRow
    for _,row in ipairs(restored.Shell.rows) do
        if row.record and row.record.id==first.id then restoredRow=row end
    end
    check(restoredRow and restoredRow.name.textColor[1]==.4
        and restored.Shell.detail.meta:GetText()=="Mage  ·  Horde",
        "Blacklist restores color and faction without retargeting after reload")
    local shell=restored.Shell
    restoredRow.deleteButton:Click()
    check(shell.deleteDialog:IsShown() and shell.deleteHeading:GetText():find("|cff66",1,true),
        "the delete confirmation also restores the exact saved class color")
    shell.deleteCancel:Click()
    shell.SetSection("encounters")
    local pane=shell.encounters
    local row
    for _,child in ipairs(pane.children) do if child.entry and child.entry.row.playerId==first.id then row=child end end
    check(row and row.name.textColor[1]==.4 and row.count:GetText()=="1 encounter"
        and row.time:GetText():match("^.+ · Durotar · Horde$"),
        "compact Encounters shows the same verified class and faction beside the unchanged place and count")
    re.UIParent:SetSize(1280,800)
    shell.Layout()
    check(row.faction:IsShown() and row.faction:GetText()=="Horde" and row.count:GetText()=="1"
        and row.zone:GetText()=="Durotar","wide Encounters shows faction in its own column")
    local historyId=row.entry.row.id
    assert(pane:Refresh(historyId))
    local detail=visibleField(pane,function(text) return text:match("Horde  ·  %d+ encounters?$") end)
    check(detail and detail:GetStringHeight()<=detail:GetHeight(),"selected encounter details include the verified faction")
    assert(A2.delete(assert(A2.store.get(first.id))))
    local replacement=assert(A2.save(nil,"blacklist",first.fullName,"",nil,{"other"}))
    assert(pane:Refresh(historyId))
    check(replacement.id~=first.id and row.faction:GetText()=="Horde" and row.name.textColor[1]==.4
        and not known(A2,replacement).faction and not known(A2,other).faction,
        "deleted and pooled rows keep their own copy and borrow nothing from a new same-name record")
end

do
    local p,s,e,A=fresh()
    local first=s:add("First Person","first")
    local second=s:add("Second Person","second")
    local replaced=false
    e.UnitFactionGroup=function()
        if not replaced then
            replaced=true
            s:set("mouseover",second.fullName,second.guid,true)
            return "Horde"
        end
        return "Alliance"
    end
    s:set("mouseover",first.fullName,first.guid,true)
    check(not known(A,first).faction and not known(A,second).faction,"nested replacement invalidates the entire faction sample")
    s:tick(.25)
    check(known(A,second).faction.value=="Alliance","only the new exact hover's readable faction is persisted")
    e.UnitFactionGroup=function(token)
        s.units[token].restricted=true
        return "Horde"
    end
    s:set("target",first.fullName,first.guid,true)
    check(not known(A,first).faction,"a unit that becomes restricted during the native read does not write faction")
    e.UnitFactionGroup=function() return s.secret end
    s:set("target",first.fullName,first.guid,true)
    check(not known(A,first).faction and known(A,second).faction.value=="Alliance",
        "unreadable faction leaves both records' existing metadata intact")
end

do
    local p,s,e,A=fresh()
    local target=s:add("First Person","first")
    local sounds, reads=0,0
    e.UnitClass=function()
        reads=reads+1
        return "Mage","MAGE"
    end
    e.UnitFactionGroup=function() return "Horde" end
    e.C_Sound={PlaySoundWithOptions=function()
        sounds=sounds+1
        s:event("PLAYER_TARGET_CHANGED")
        return true
    end}
    s:set("target",target.fullName,target.guid,true)
    check(sounds==1 and not known(A,target).faction,"a reentrant live cue interrupts the first metadata save")
    local bookChanged=p.BlacklistBanner.sightingsBookChanged
    local refreshed=false
    p.BlacklistBanner.sightingsBookChanged=function()
        if not refreshed then
            refreshed=true
            s:event("PLAYER_TARGET_CHANGED")
        end
        bookChanged()
    end
    s:tick(.25)
    local saved=e.WhowhoAddressBookDB
    check(refreshed and saved and knownClass(A,target)=="MAGE" and known(A,target).faction.value=="Horde"
        and sounds==1 and reads==2,"the next owned scan saves the same target without replaying the cue")
    s:tick(.5)
    check(e.WhowhoAddressBookDB==saved and sounds==1 and reads==2,
        "successful retry consumes the metadata sample without polling or another write")
end

for _,change in ipairs({"target","store","region"}) do
    local p,s,e,A=fresh()
    local first=s:add("First Person","first")
    local second=change=="region" and s:add(first.fullName,first.guid,nil,nil,4) or s:add("Second Person","second")
    local sounds=0
    e.UnitFactionGroup=function() return sounds==0 and "Horde" or "Alliance" end
    e.C_Sound={PlaySoundWithOptions=function()
        sounds=sounds+1
        if sounds~=1 then return true end
        if change=="target" then
            s:set("target",second.fullName,second.guid,true)
        else
            if change=="region" then
                s.region(4)
                A.region=4
                A.refresh()
            else
                assert(A.save(nil,"blacklist","Other Entry","",nil,{"other"}))
            end
            s:event("PLAYER_TARGET_CHANGED")
        end
        return true
    end}
    s:set("target",first.fullName,first.guid,true)
    check(not known(A,first).faction,"interrupted faction never crosses a "..change.." change")
    s:tick(.25)
    local current=change=="store" and first or second
    check(known(A,current).faction and known(A,current).faction.value=="Alliance"
        and (change=="store" or not known(A,first).faction),
        "the retry independently verifies the current identity after a "..change.." change")
end

for _,requireEvent in ipairs({false,true}) do
    local _,s,e,A=fresh()
    local target=assert(A.save(nil,"blacklist","Quiet Person","",nil,{"other"}))
    local classReads,factionReads,sounds=0,0,0
    local faction
    e.UnitClass=function() classReads=classReads+1; return "Mage","MAGE" end
    e.UnitFactionGroup=function() factionReads=factionReads+1; return faction end
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1; return true end}
    s:set("target",target.fullName,"quiet",true)
    local classOnly=e.WhowhoAddressBookDB
    check(knownClass(A,target)=="MAGE" and not known(A,target).faction and s.observer:GetScript("OnUpdate"),
        "a partially readable exact target saves the class and schedules one retry")
    if not requireEvent then faction="Horde" end
    e.UnitClass=function() classReads=classReads+1; return nil end
    s:tick(.25)
    -- The observer stays on only to wait for the new-entry cooldown to end.
    local readsAfterRetry=factionReads
    s:tick(1)
    check(classReads==1 and readsAfterRetry==2 and factionReads==2,
        "the quiet target retries the missing field once and stops reading")
    if requireEvent then
        s:tick(1)
        check(factionReads==2 and e.WhowhoAddressBookDB==classOnly,
            "an empty retry does not poll indefinitely or republish the class")
        faction="Horde"
        s:event("PLAYER_TARGET_CHANGED")
    end
    local evidence=known(A,target)
    check(classReads==1 and evidence.class.value=="MAGE" and evidence.class.at==100
        and evidence.faction.value=="Horde" and sounds==0,
        "the unchanged quiet target can save a later faction without replaying cues or replacing the class")
end

do
    local _,s,e,A=fresh()
    local first=assert(A.save(nil,"blacklist","First Person","",nil,{"other"}))
    local second=assert(A.save(nil,"blacklist","Second Person","",nil,{"other"}))
    local faction
    e.UnitClass=function() return "Mage","MAGE" end
    e.UnitFactionGroup=function() return faction end
    s:set("target",first.fullName,"first",true)
    s:set("target",second.fullName,"second",true)
    faction="Horde"
    s:tick(.25)
    local knownFirst,knownSecond=known(A,first),known(A,second)
    check(not knownFirst.faction and knownSecond.faction and knownSecond.faction.value=="Horde",
        "a fresh exact target replaces the earlier automatic retry with its own")
end

do
    local _,s,e,A=fresh()
    local target=s:add("First Person","first")
    local reads,faction=0,s.secret
    e.UnitFactionGroup=function() reads=reads+1; return faction end
    s:set("mouseover",target.fullName,target.guid,true)
    s:tick(.5)
    s:tick(.5)
    check(reads==1 and not known(A,target).faction and not e.WhowhoAddressBookDB,
        "an entirely unavailable optional result does not trigger automatic metadata retries")
    faction="Horde"
    s:event("UPDATE_MOUSEOVER_UNIT")
    check(reads==2 and known(A,target).faction.value=="Horde",
        "a new mouseover event can verify a field for the same exact unit after an empty sample")
end

for _,blocked in ipairs({"clock","combat"}) do
    local _,s,e,A=fresh()
    local target=assert(A.save(nil,"blacklist","Quiet Person","",nil,{"other"}))
    local reads=0
    local now=e.GetServerTime
    e.UnitClass=function() reads=reads+1; return "Mage","MAGE" end
    e.UnitFactionGroup=function() return "Horde" end
    if blocked=="clock" then e.GetServerTime=function() return nil end else s.combat(true) end
    s:set("target",target.fullName,"quiet",true)
    check(not known(A,target).faction and reads==(blocked=="clock" and 1 or 0),
        "a missing "..blocked.." prerequisite prevents an unverified save")
    e.GetServerTime=now
    s.combat(false)
    s:tick(.25)
    if blocked=="combat" then
        check(reads==0,"combat-blocked metadata does not start automatic native reads")
        s:event("PLAYER_TARGET_CHANGED")
    end
    check(knownClass(A,target)=="MAGE" and known(A,target).faction.value=="Horde",
        "the unchanged exact target can acquire metadata after "..blocked.." becomes ready")
end

for _,interruptRetry in ipairs({false,true}) do
    local p,s,e,A=fresh()
    local target=assert(A.save(nil,"blacklist","Quiet Person","",nil,{"other"}))
    local checks, reads, sounds=0,0,0
    local saving=false
    local saveObservations=A.saveBlacklistObservations
    A.saveBlacklistObservations=function(...)
        saving=true
        local settled=saveObservations(...)
        saving=false
        return settled
    end
    e.UnitFactionGroup=function() reads=reads+1; return "Horde" end
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1; return true end}
    e.InCombatLockdown=function()
        if saving then
            checks=checks+1
            if checks==1 then
                assert(A.save(nil,"blacklist","Other Entry","",nil,{"other"}))
            elseif checks==2 and interruptRetry then
                assert(A.save(nil,"blacklist","Another Entry","",nil,{"other"}))
            end
        end
        return false
    end
    s:set("target",target.fullName,"quiet",true)
    check(reads==1 and sounds==0 and not known(A,target).faction and s.observer:GetScript("OnUpdate"),
        "store replacement during a quiet target revalidation schedules one retry without a cue")
    s:tick(.25)
    local faction=known(A,target).faction
    check(checks==2 and reads==2 and sounds==0
        and (interruptRetry and not faction or not interruptRetry and faction and faction.value=="Horde"),
        "quiet retry records current evidence once or stops if ownership is interrupted again")
    s:tick(.5)
    check(reads==2 and sounds==0,"repeated store replacement cannot start a metadata polling loop")
end

do
    local p,s,e,A=fresh()
    local person=s:add("Ivory Lakeshire","ivory",{"other"})
    local ledger=A.encounterLedger
    local zones={"Elwynn","Westfall","Ashenvale","Durotar"}
    local latest
    for i,zone in ipairs(zones) do
        latest=ledger.start({id=person.id,name=person.fullName,guid=person.guid},3,i*600)
        ledger.observe(latest,true,false,0,zone)
        ledger.stop(latest,0)
    end
    e.GetServerTime=function() return 2401 end
    p.Toggle()
    p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    local search
    for _,child in ipairs(pane.children) do
        if child.kind=="EditBox" then search=child end
    end
    assert(pane:Refresh(latest))
    local caption=assert(visibleField(pane,function(t) return t=="Last 3 Encounters" end))
    local reason=assert(visibleField(caption:GetParent(),function(t) return t==A.reasonLabel(person.reasonIds[1]) end))
    check(select(3,reason:GetParent():GetPoint())>select(3,caption:GetPoint()),"the linked reason precedes the recent history")
    for i=2,4 do
        local when=visibleField(caption:GetParent(),function(t) return t==e.date("%H:%M",i*600).."\n"..e.date("%d/%m/%Y",i*600) end)
        local paired=false
        for _,field in ipairs(caption:GetParent().children) do
            if when and field.kind=="FontString" and field:IsShown() and field:GetText()==zones[i]
                and select(3,field:GetPoint())==select(3,when:GetPoint()) then paired=true end
        end
        check(paired,"each recent encounter displays its own date and zone on the same row")
    end
    check(not visibleField(caption:GetParent(),function(t) return t:find("Elwynn",1,true) end),
        "the fourth encounter stays outside the detail history")
    local copy
    for _,child in ipairs(caption:GetParent().children) do
        if child.label and child.label:GetText()=="Copy name" then copy=child end
    end
    assert(copy)
    local nameField=assert(visibleField(caption:GetParent(),function(t) return t==person.fullName end))
    local point,x,y=copy:GetPoint()
    check(point=="TOPLEFT" and x==math.ceil(nameField:GetUnboundedStringWidth())+6 and y<=0 and y>=-4
        and copy:GetWidth()==24 and copy:GetHeight()==24 and copy.icon:GetWidth()==20,
        "Encounter copy is a 24 px button with a 20 px icon, right of the name and inside the scroll area")
    s:fire(copy,"OnMouseDown","LeftButton")
    copy:Click()
    check(p.Shell.copyDialog:IsVisible() and p.Shell.copyBox:GetText()==person.fullName,
        "the copy icon beside the identity selects the validated displayed name")
    p.Shell.copyDialog:Hide()
    search:SetText("durot")
    check(visibleField(pane,function(t) return t=="4 encounters" end),"the search matches the latest zone")
    search:SetText("Westfall")
    check(visibleField(pane,function(t) return t=="No matching encounters." end),"older zones do not override the current list place")
    check(pane:Refresh(latest) and search:GetText()=="","explicit navigation restores a filtered-out character")
    e.UIParent:SetSize(1280,800)
    p.Shell.Layout()
    checkTabs(p,pane,{"Last hour","Recent","Earlier"},1)
end

-- An unlisted hover is skipped only while a scan could not change anything.
do
    local function setup()
        local p,s,e,A=fresh({automaticTarget=false,automaticMouseover=false})
        s:add("First Person","first")
        s:add("Second Person","second")
        return p,s,e,A
    end
    local function hover(s,name,guid)
        local before=s.reads()
        s:set("mouseover",name,guid,true)
        return s.reads()-before
    end
    -- An unlisted target makes a full scan cost more reads than the hover check alone.
    local function watching()
        local p,s,e,A=setup()
        s:set("target","Calm Person","calm",true)
        return p,s,e,A
    end

    local _,s,e=watching()
    check(hover(s,"Other Person","other")==4,"an unlisted hover reads only the hovered identity")
    check(hover(s,nil,nil)==4,"an absent mouseover still scans")
    local before=s.reads()
    s.units.mouseover={name="Other Person",guid="other",player=false}
    s:event("UPDATE_MOUSEOVER_UNIT")
    check(s.reads()==before,"a non-player hover is skipped")
    s.units.mouseover={name="Current Person",guid="current",self=true}
    s:event("UPDATE_MOUSEOVER_UNIT")
    check(s.reads()==before,"a self hover is skipped")
    s.units.mouseover={name="Other Person",guid="other",restricted=true}
    s:event("UPDATE_MOUSEOVER_UNIT")
    check(s.reads()==before+4 and s.observer:GetScript("OnUpdate"),"a restricted hover still scans and is retried")
    check(hover(s,"Other Person","other")==4 and not s.observer:GetScript("OnUpdate"),
        "a skipped hover drops the previous hover's retry")
    before=s.reads()
    s.units.mouseover={name="Other",guid="other"}
    s:event("UPDATE_MOUSEOVER_UNIT")
    check(s.reads()-before>4,"an incomplete hovered name still scans")
    hover(s,"Other Person","other")
    hover(s,"First Person","first")
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.character:GetText()=="First Person","a listed hover alerts at once after an unlisted one")
    check(hover(s,"Other Person","other")==8,"leaving a tracked listed mouseover scans")

    -- Observed listed players and unfinished work each keep the full scan.
    _,s,e=watching()
    s:set("target","First Person","first",true)
    check(hover(s,"Other Person","other")>4,"a listed target keeps unlisted hovers scanning")

    _,s,e=watching()
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return 1 end
    s:set("party1","First Person","first")
    s:event("GROUP_ROSTER_UPDATE")
    check(hover(s,"Other Person","other")>4,"a listed group member keeps unlisted hovers scanning")

    local p
    p,s=watching()
    p.BlacklistBanner.toggleTest()
    s:set("target","First Person","first",true)
    s:set("target","Calm Person","calm",true)
    check(hover(s,"Other Person","other")>4,"a queued alert is not skipped")

    -- An expired alert leaves an unqueued episode, which closing the Test banner asks to scan again.
    p,s=watching()
    p.BlacklistBanner.toggleTest()
    s:set("target","First Person","first",true)
    s:tick(10)
    s:set("target","Calm Person","calm",true)
    s:tick(3)
    p.BlacklistBanner.toggleTest()
    check(hover(s,"Other Person","other")>4,"a pending scan is not skipped")

    _,s,e=watching()
    e.IsInInstance=function() return true,"party" end
    check(hover(s,"Other Person","other")==0,"an unlisted hover in an instance reads nobody")

    -- An instance entered during a scan suspends after the sample is recorded.
    p,s,e=watching()
    local show=p.BlacklistBanner.showLive
    p.BlacklistBanner.showLive=function(...)
        local displayed=show(...)
        e.IsInInstance=function() return true,"party" end
        return displayed
    end
    s:set("target","First Person","first",true)
    p.BlacklistBanner.showLive=show
    e.IsInInstance=function() return false,"none" end
    s.units.target={name="Calm Person",guid="calm"}
    check(hover(s,"Other Person","other")>4,"an unlisted hover resumes a mid-scan suspension")

    -- A save for a unit already seen unlisted has no scan of its own.
    for _,source in ipairs({"target","party1"}) do
        local _,sim,env,A=setup()
        env.IsInRaid=function() return false end
        local members=source=="party1" and 1 or 0
        env.GetNumSubgroupMembers=function() return members end
        local event=source=="target" and "PLAYER_TARGET_CHANGED" or "GROUP_ROSTER_UPDATE"
        sim:set(source,"Calm Person","calm")
        sim:event(event)
        assert(A.save(nil,"blacklist","Calm Person","",nil,{"other"}))
        check(#A.encounterLedger.groups(3,100)==0,"saving alone records no "..source.." encounter")
        hover(sim,"Other Person","other")
        members=0
        sim:set(source,nil)
        sim:event(event)
        check(#A.encounterLedger.groups(3,100)==1,"a hover after a save records the listed "..source)
    end

    _,s,e=setup()
    s:set("target","First Person","first",true)
    live=e.WhowhoBlacklistLiveBanner
    for _,kind in ipairs({"party","raid"}) do
        e.IsInInstance=function() return false,"none" end
        s:event("PLAYER_TARGET_CHANGED")
        e.IsInInstance=function() return true,kind end
        hover(s,"Other Person","other")
        check(not shown(live),"an unlisted hover in a "..kind.." instance still scans and suppresses")
    end

    _,s,e=setup()
    e.IsInInstance=function() return true,"party" end
    s:set("target","First Person","first",true)
    e.IsInInstance=function() return false,"none" end
    hover(s,"Other Person","other")
    check(shown(e.WhowhoBlacklistLiveBanner),"an unlisted hover resumes suspended sightings")

    _,s,e=setup()
    s:set("target","First Person","first",true)
    s.region(4)
    hover(s,"Other Person","other")
    check(not shown(e.WhowhoBlacklistLiveBanner),"an unlisted hover after a region change still resets")

    _,s=fresh()
    check(hover(s,"Other Person","other")==0 and hover(s,"Other Person","other")==0,
        "nothing listed adds no identity reads")

    p,s,e=setup()
    p.GuildBlacklist.bannerLookup=function()
        return function(name) if name=="Guild Person" then return "guild:1","" end end
    end
    s:set("target","Calm Person","calm",true)
    hover(s,"Guild Person","guild")
    live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.character:GetText()=="Guild Person","a guild-listed hover is not skipped")

    -- A hover nested in a scan must interrupt it, even when unlisted.
    _,s,e=watching()
    local name,nested=e.GetUnitName,false
    e.GetUnitName=function(token)
        if token=="target" and not nested then
            nested=true
            s:set("mouseover","Other Person","other",true)
        end
        return name(token)
    end
    s:set("target","First Person","first",true)
    check(not shown(e.WhowhoBlacklistLiveBanner),"a hover during a scan is not skipped")
    s:tick(.25)
    check(shown(e.WhowhoBlacklistLiveBanner),"the interrupted scan runs again")

    -- A listed hover arriving while the skip check reads the identity keeps its alert.
    _,s,e=watching()
    name,nested=e.GetUnitName,false
    e.GetUnitName=function(token)
        local value=name(token)
        if token=="mouseover" and not nested then
            nested=true
            s:set("mouseover","First Person","first",true)
        end
        return value
    end
    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1; return true end}
    s:set("mouseover","Other Person","other",true)
    live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.character:GetText()=="First Person" and sounds==1,
        "a reentrant listed hover during the skip check alerts once")
end

print("RESULT blacklist-banner and encounters simulated "..T.count().." passed; no client capability established")
