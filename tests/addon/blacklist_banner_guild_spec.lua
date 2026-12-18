-- Simulated widgets and native reads. Real game defaults and placement need client validation.
-- Banner and encounters: class copy into encounters, guild encounters and legacy load.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh,shown,known,visibleField,guildWorld,deepCopy,legacyLoad=T.check,T.fresh,T.shown,T.known,T.visibleField,T.guildWorld,T.deepCopy,T.legacyLoad

-- An encounter keeps its own class and faction copy after the entry is deleted, moved or guild-only.
do
    local p,s,e,A=fresh()
    local now=100000
    e.GetServerTime=function() return now end
    e.C_ClassColor={GetClassColor=function() return {r=.4,g=.8,b=1} end}
    local ledger=A.encounterLedger
    local function encounter(player,at,class,faction)
        local id=assert(ledger.start(player,3,at))
        ledger.observe(id,true,false,0,"Durotar",nil,false,false,class,faction)
        ledger.stop(id,0)
        return id
    end
    local function rowOf(id)
        for _,row in ipairs(e.WhowhoEncounterDB.regions[3]) do if row.id==id then return row end end
    end
    local function paneSlot(id)
        p.Toggle()
        p.Shell.SetSection("encounters")
        local pane=p.Shell.encounters
        pane:Refresh(id)
        for _,child in ipairs(pane.children) do
            if child.entry and child:IsVisible() and child.entry.row.id==id then return child end
        end
    end

    local deleted=s:add("Delete Me","gd")
    assert(A.store.observeBlacklist(deleted.id,{region=3,name=deleted.fullName,guid="gd",class="SHAMAN",
        faction="Alliance",source="Target",at=100}))
    A.refresh()
    local id=encounter({id=deleted.id,name=deleted.fullName,guid="gd"},now-10)
    check(rowOf(id).class=="SHAMAN" and rowOf(id).faction=="Alliance","the encounter copies the saved class and faction")
    assert(A.store.delete(deleted.id,3,deleted.fullName,"gd"))
    A.refresh()
    local slot=paneSlot(id)
    check(slot.name.textColor[1]==.4 and slot.faction:GetText()=="Alliance",
        "a deleted entry's encounter keeps its class color and faction")

    local moved=s:add("Move Me","gm")
    assert(A.store.observeBlacklist(moved.id,{region=3,name=moved.fullName,guid="gm",class="MAGE",
        faction="Horde",source="Target",at=100}))
    A.refresh()
    local mid=encounter({id=moved.id,name=moved.fullName,guid="gm"},now-20)
    assert(A.store.move(moved.id,"friend",now))
    A.refresh()
    check(ledger.knownFor(rowOf(mid)).class.value=="MAGE" and ledger.knownFor(rowOf(mid)).faction.value=="Horde",
        "a moved entry's encounter keeps its class and faction")

    -- The Guild Blacklist's name-based class is never copied onto a Personal encounter.
    p.GuildBlacklist.list=function() error("the guild list is not read for encounters") end
    local folded=encounter({id=77,name="Folded Naive",guid="gg"},now-30)
    check(rowOf(folded).class==nil and ledger.knownFor(rowOf(folded))==nil,
        "an encounter takes no class from a Guild Blacklist row of the same name")

    local live=encounter({id=78,name="Live Read",guid="gl"},now-40,"DRUID","Horde")
    check(rowOf(live).class=="DRUID" and rowOf(live).faction=="Horde","a live unit read is copied")
    local again=assert(ledger.start({id=78,name="Live Read",guid="gl"},3,now-35))
    ledger.observe(again,true,false,0,"Durotar",nil,false,false,nil,nil)
    ledger.observe(again,true,false,1,"Durotar",nil,false,false,"BOGUS","Neutral")
    ledger.stop(again,1)
    local merged,matching=rowOf(live),0
    for _,row in ipairs(e.WhowhoEncounterDB.regions[3]) do if row.guid=="gl" then matching=matching+1 end end
    check(merged.class=="DRUID" and merged.faction=="Horde" and matching==1 and rowOf(again)==nil
        and merged.endedAt==now-34,
        "a repeat folds into the counted row, which keeps the copy; an unknown or invalid read erases nothing")

    local fresh2=assert(ledger.start({id=79,name="Merge Me",guid="gx"},3,now-300))
    ledger.observe(fresh2,true,false,0,"Durotar")
    ledger.stop(fresh2,0)
    local second=assert(ledger.start({id=79,name="Merge Me",guid="gx"},3,now-250))
    ledger.observe(second,true,false,0,"Durotar",nil,false,false,"ROGUE","Alliance")
    ledger.stop(second,0)
    check(rowOf(fresh2).class=="ROGUE" and rowOf(fresh2).faction=="Alliance",
        "a repeat encounter's better read reaches the merged row")

    -- The copy is taken at the start, so an entry deleted while the encounter is active still counts.
    local early=s:add("Early Gone","ge")
    assert(A.store.observeBlacklist(early.id,{region=3,name=early.fullName,guid="ge",class="HUNTER",
        faction="Horde",source="Target",at=100}))
    A.refresh()
    local eid=assert(ledger.start({id=early.id,name=early.fullName,guid="ge"},3,now-500))
    assert(A.store.delete(early.id,3,early.fullName,"ge"))
    A.refresh()
    ledger.observe(eid,true,false,0,"Durotar")
    ledger.stop(eid,0)
    check(rowOf(eid).class=="HUNTER" and rowOf(eid).faction=="Horde","an entry deleted mid-encounter is already copied")

    -- A repeat starts from the counted row's copy; the saved entry is gone.
    local repeatId=assert(ledger.start({id=early.id,name=early.fullName,guid="ge"},3,now-450))
    ledger.observe(repeatId,true,false,0,"Durotar")
    local live
    for _,group in ipairs(ledger.groups(3,now-440)) do
        if group.row.id==repeatId then live=group.row end
    end
    check(live and live.class=="HUNTER" and live.faction=="Horde" and ledger.knownFor(live).class.value=="HUNTER",
        "an active repeat starts with the counted row's copy")
    ledger.stop(repeatId,0)

    -- A live read is not replaced by a saved value.
    local mixed=s:add("Mixed Read","gx2")
    assert(A.store.observeBlacklist(mixed.id,{region=3,name=mixed.fullName,guid="gx2",class="ROGUE",
        source="Target",at=100}))
    A.refresh()
    local xid=assert(ledger.start({id=mixed.id,name=mixed.fullName,guid="gx2"},3,now-420))
    ledger.observe(xid,true,false,0,"Durotar",nil,false,false,"MAGE",nil)
    assert(A.store.observeBlacklist(mixed.id,{region=3,name=mixed.fullName,guid="gx2",faction="Alliance",
        source="Target",at=101}))
    A.refresh()
    ledger.stop(xid,0)
    check(rowOf(xid).class=="MAGE" and rowOf(xid).faction=="Alliance",
        "a saved value fills gaps but never replaces a live read")

    -- A saved value fills a gap but never replaces a live faction either.
    local keep=s:add("Keep Faction","gkf")
    local kid=assert(ledger.start({id=keep.id,name=keep.fullName,guid="gkf"},3,now-700))
    ledger.observe(kid,true,false,0,"Durotar",nil,false,false,nil,"Horde")
    assert(A.store.observeBlacklist(keep.id,{region=3,name=keep.fullName,guid="gkf",class="ROGUE",faction="Alliance",
        source="Target",at=100}))
    A.refresh()
    ledger.stop(kid,0)
    check(rowOf(kid).faction=="Horde" and rowOf(kid).class=="ROGUE","a saved faction never replaces a live read")

    -- Learning a class or faction changes the revision once, and repeating it changes nothing.
    local rid=assert(ledger.start({id=91,name="Revision Check",guid="grv"},3,now-800))
    ledger.observe(rid,true,false,0,"Durotar")
    local before=ledger.revision()
    ledger.observe(rid,true,false,0,"Durotar",nil,false,false,"MAGE","Horde")
    local learned=ledger.revision()
    ledger.observe(rid,true,false,0,"Durotar",nil,false,false,"MAGE","Horde")
    check(learned>before and ledger.revision()==learned,"a newly learned class or faction refreshes views once")
    ledger.stop(rid,0)

    -- Only the nine Forever classes are accepted.
    local odd=assert(ledger.start({id=92,name="Odd Class",guid="goc"},3,now-900))
    ledger.observe(odd,true,false,0,"Durotar",nil,false,false,"DEATHKNIGHT","Horde")
    ledger.stop(odd,0)
    check(rowOf(odd).class==nil and rowOf(odd).faction=="Horde","a class Forever lacks is not stored")

    local snapshot=rowOf(id)
    local function saveRow(n,extra)
        local row={id=n,playerId=n,region=3,name="Row "..string.char(64+n),guid="g"..n,startedAt=5,lastObservedAt=5,
            endedAt=5,target=true}
        for key,value in pairs(extra) do row[key]=value end
        return row
    end
    -- A rejected save is not edited, even by rows that came before the bad one.
    local rejected=saveRow(1,{class={},faction="Horde"})
    local broken=saveRow(2,{})
    broken.target=nil
    ledger.init({version=1,nextId=3,regions={[3]={rejected,broken}}})
    check(type(rejected.class)=="table" and rejected.faction=="Horde","a save that fails to load keeps its rows as stored")
    -- A loaded save drops only a malformed value and keeps a newer build's class token.
    local rows={saveRow(1,{class="MAGE",faction="Horde"}),saveRow(2,{class="NEWCLASS",faction="Alliance"}),
        saveRow(3,{class={},faction="Horde"}),saveRow(4,{class="WARLOCK",faction={}}),
        saveRow(5,{class="DEATHKNIGHT"}),saveRow(6,{}),saveRow(7,{class="MAGE",faction="Neutral"})}
    ledger.init({version=1,nextId=8,regions={[3]={rows[1],rows[2],rows[3],rows[4],rows[5],rows[6],rows[7]}}})
    local byName={}
    for _,group in ipairs(ledger.groups(3,nil)) do byName[group.row.name]=group.row end
    local function knownOf(letter,field)
        local known=ledger.knownFor(byName["Row "..letter])
        return known and known[field] and known[field].value
    end
    check(knownOf("A","class")=="MAGE" and knownOf("A","faction")=="Horde","a valid class and faction load unchanged")
    check(rows[2].class=="NEWCLASS" and knownOf("B","class")==nil and knownOf("B","faction")=="Alliance",
        "an unknown class token stays saved for newer builds but is ignored here")
    check(rows[7].faction=="Neutral" and knownOf("G","faction")==nil and knownOf("G","class")=="MAGE",
        "an unknown faction token stays saved but is ignored on read")
    check(rows[3].class==nil and knownOf("C","faction")=="Horde","a malformed class leaves a valid faction")
    check(rows[4].faction==nil and knownOf("D","class")=="WARLOCK","a malformed faction leaves a valid class")
    check(rows[5].class=="DEATHKNIGHT" and knownOf("E","class")==nil,"a class Forever lacks is ignored on read")
    check(rows[6].class==nil and rows[6].faction==nil and knownOf("F","class")==nil,"an old row without them loads as before")
    check(snapshot.class=="SHAMAN","the earlier copy is unaffected")
end

-- Guild-only matches get encounters like Personal ones.
do
    local p,s,e,A,world=guildWorld()
    local ledger=A.encounterLedger
    local book=e.WhowhoAddressBookDB
    local save,offered=A.saveBlacklistObservations,0
    A.saveBlacklistObservations=function(store,region,list,...)
        offered=offered+#list
        return save(store,region,list,...)
    end
    s:set("target","Guild Person","gp",true)
    local live=e.WhowhoBlacklistLiveBanner
    local active=ledger.snapshot(3,e.GetServerTime()).Now[1]
    check(shown(live) and active and active.name=="Guild Person" and active.guid=="gp" and active.target
        and not active.endedAt and active.playerId>=1e9,
        "a guild-only match starts an encounter with a local id from the guild range")
    check(active.class=="MAGE" and active.faction=="Horde","the live unit read gives the encounter its class and faction")
    check(not e.WhowhoEncounterDB.regions[3],"the active guild encounter stays outside SavedVariables")
    local reads=world.classReads
    s:tick(1)
    check(reads>0 and world.classReads==reads and offered==0,
        "a complete read is not repeated and nothing from a guild match is offered for saving")
    local key=p.GuildBlacklistName.Key
    p.GuildBlacklistActions.records=function()
        return {{id="g\0"..key("Guild Person"),scope="g",searchKey=key("Guild Person"),fullName="Guild Person",
            membership="guildBlacklist",reasonIds={}}},"g","ready"
    end
    s:routePointer({live},"OnMouseDown","LeftButton")
    s:routePointer({live},"OnMouseUp","LeftButton")
    check(p.Shell.window:IsShown() and p.Shell.section=="guildBlacklist" and p.Shell.selected
        and p.Shell.selected.fullName=="Guild Person","a click on a guild banner opens its Guild Blacklist entry")
    check(ledger.snapshot(3,e.GetServerTime()).Now[1]==active and not active.endedAt,"the click leaves the encounter as recorded")
    s:set("target",nil,nil,true)
    s:tick(6)
    local rows=e.WhowhoEncounterDB.regions[3]
    check(#rows==1 and rows[1]==active and active.endedAt==active.lastObservedAt,"the guild encounter is saved when it ends")
    world.listed={}
    local known=ledger.knownFor(rows[1])
    check(known and known.class.value=="MAGE" and known.faction.value=="Horde",
        "the encounter keeps its class and faction after the guild row is removed")
    check(e.WhowhoAddressBookDB==book and #A.records==0,"the guild match's read is never saved")

    world.listed={["Guild Person"]=true}
    s:tick(700)
    world.meet("Guild Person","gp")
    local groups=world.groups("gp")
    check(#groups==1 and groups[1].count==2 and #e.WhowhoEncounterDB.regions[3]==2,
        "a return after the count window counts as a second encounter")
    world.meet("Guild Person","gp2")
    groups=world.groups("gp2")
    check(#groups==1 and groups[1].row.playerId~=active.playerId and groups[1].count==1,
        "a different GUID is another group with another id")
    s:tick(700)
    world.meet("GUILD PERSON","gp")
    groups=world.groups("gp")
    -- A player is its region and GUID, so a differently folded name is the same group.
    check(#groups==1 and groups[1].count==3 and groups[1].row.playerId==active.playerId,
        "a name folded differently keeps the same id and the same group")

    s:tick(700)
    s:event("PLAYER_LOGOUT")
    local gid=active.playerId
    local p2,s2,e2,A2,world2=guildWorld(e.WhowhoEncounterDB)
    world2.meet("Guild Person","gp")
    local again=world2.groups("gp")
    check(again[1] and again[1].row.playerId==gid,"a later session gives the same player the same id")

    -- An older build still loads the history, keeps the guild rows, and ignores the new keys.
    local legacy=legacyLoad(p2,deepCopy(e2.WhowhoEncounterDB))
    local guildRows=0
    for _,row in ipairs(legacy and legacy.regions[3] or {}) do
        if row.playerId>=1e9 then guildRows=guildRows+1 end
    end
    check(legacy and guildRows>=3 and legacy.guildIds and legacy.nextGuildId,
        "an older build loads the history with its guild rows and keeps the extra keys")

    -- A Personal entry added later joins the same group; the newest encounter is recorded under it.
    local before=world2.groups("gp")[1].count
    local personal=s2:add("Guild Person","gp")
    s2:tick(2000)
    world2.meet("Guild Person","gp")
    local both=world2.groups("gp")
    check(#both==1 and both[1].count==before+1 and both[1].row.playerId==personal.id,
        "a player later added to the Personal list stays in the same group, recorded under the Personal entry")
end

do
    local _,s,e,A,world=guildWorld()
    world.unsettled=true
    s:set("target","Guild Person","gp",true)
    s:tick(1)
    check(#A.encounterLedger.snapshot(3,e.GetServerTime()).Now==0 and not shown(e.WhowhoBlacklistLiveBanner),
        "no encounter or alert while guild membership is unsettled")
    world.unsettled=false
    world.listed={}
    s:set("target","Guild Person","gp",true)
    check(#A.encounterLedger.snapshot(3,e.GetServerTime()).Now==0,"no encounter for an unlisted player")
end

-- A class-only guild read is retried once, not on every scan, and still reaches the encounter.
do
    local _,s,e,A,world=guildWorld()
    e.UnitFactionGroup=function() return nil end
    s:set("target","Guild Person","gp",true)
    local first=world.classReads
    for _=1,4 do s:tick(1) end
    local settled=world.classReads
    for _=1,4 do s:tick(1) end
    local row=A.encounterLedger.snapshot(3,e.GetServerTime()).Now[1]
    check(first>=1 and settled==first+1 and world.classReads==settled,
        "a partial guild read is retried once and then left alone")
    check(row and row.class=="MAGE" and row.faction==nil,"the class of a partial guild read still reaches the encounter")
end

-- Guild ids: forgotten when no row uses them, never reused, and clear of the rows already saved.
do
    local _,_,e,A=fresh()
    local ledger=A.encounterLedger
    local saved={version=1,nextId=3,guildIds={stale=1e9+1,kept=1e9+5,odd=3},regions={[3]={
        {id=1,playerId=1e9+5,region=3,name="Row A",guid="g1",startedAt=5,lastObservedAt=5,endedAt=5,target=true},
        {id=2,playerId=3,region=3,name="Row B",guid="g2",startedAt=5,lastObservedAt=5,endedAt=5,target=true}}}}
    ledger.init(saved)
    check(saved.guildIds.stale==nil and saved.guildIds.odd==nil and saved.guildIds.kept==1e9+5
        and saved.nextGuildId==1e9+6,"unused guild ids are forgotten and the counter passes every saved row")
    local function guildRow(guid,region)
        region=region or 3
        local id=assert(ledger.start({id="guild:1:new guild",name="New Guild",guid=guid,guild=true},region,100))
        for _,row in ipairs(ledger.snapshot(region,100).Now) do
            if row.id==id then return row end
        end
    end
    local first,second=guildRow("ng"),guildRow("ng")
    local other=guildRow("ng2")
    check(first.playerId==1e9+6 and second.playerId==first.playerId and other.playerId==1e9+7
        and saved.nextGuildId==1e9+8,"a player gets one id and a new GUID the next one")
    A.region=4
    check(guildRow("ng",4).playerId==1e9+8 and guildRow("ng",4).playerId~=first.playerId,
        "the same player in another region gets another id")
    A.region=3
    local kept={version=1,nextId=2,nextGuildId=1e9+50,guildIds={},regions={[3]={
        {id=1,playerId=1e9+5,region=3,name="Row A",guid="g1",startedAt=5,lastObservedAt=5,endedAt=5,target=true}}}}
    ledger.init(kept)
    check(kept.nextGuildId==1e9+50 and guildRow("ng3").playerId==1e9+50,"a saved counter above every row is kept")
    ledger.init({version=1,nextId=2,regions={}})
    check(guildRow("ng").playerId==1e9,"a save from an older build starts the guild range")
end

-- The scan hands the live class and faction to the ledger.
do
    local _,s,e,A=fresh()
    e.UnitClass=function() return "Mage","MAGE" end
    e.UnitFactionGroup=function() return "Horde" end
    e.GetRealZoneText=function() return "Durotar" end
    local first=s:add("First Person","first")
    s:set("target",first.fullName,first.guid,true)
    local row=A.encounterLedger.snapshot(3,e.GetServerTime()).Now[1]
    check(row and row.class=="MAGE" and row.faction=="Horde","a Personal match's live class and faction reach its encounter")
    s:set("target",nil,nil,true)
    s:tick(6)

    local second=s:add("Second Person","second")
    e.UnitClass=function(token)
        if token=="target" then return "Mage","MAGE" end
        return "Rogue","ROGUE"
    end
    s:set("mouseover",second.fullName,second.guid)
    s:set("target",second.fullName,second.guid,true)
    row=A.encounterLedger.snapshot(3,e.GetServerTime()).Now[1]
    check(row and row.playerId==second.id and row.class==nil and row.faction=="Horde",
        "two units that disagree on the class leave it unset and keep the agreed faction")
end

-- A guild-range encounter shows its live Guild row's reasons, and View opens that row on the Guild page.
do
    local p,s,e,A,world=guildWorld()
    local ledger=A.encounterLedger
    local state={status="ready",ids={"griefing","spam"},guid="gp"}
    local key=p.GuildBlacklistName.Key
    local entries={{name="Another Person",class="MAGE",reasonIds=state.ids},{name="Guild Person",class="MAGE",reasonIds=state.ids}}
    p.GuildBlacklist.context=function()
        if state.status~="ready" then return nil,state.status end
        return "write","ready","read:guild-a"
    end
    p.GuildBlacklist.list=function() return entries end
    p.GuildBlacklist.peerCount=function() end
    p.GuildBlacklist.requestSync=function() end
    p.GuildBlacklist.bannerLookup=function()
        if state.status~="ready" then return nil,nil,true end
        return function(name)
            if state.hidden then return end
            for _,entry in ipairs(entries) do
                if key(entry.name)==key(name) then return "guild:1","x",entry.reasonIds end
            end
        end
    end
    world.meet("Guild Person","gp")
    world.meet("Guild Person","gp2")
    local row,row2
    for _,saved in ipairs(e.WhowhoEncounterDB.regions[3]) do
        if saved.guid=="gp" then row=saved elseif saved.guid=="gp2" then row2=saved end
    end
    assert(row and row2)
    check(row.playerId>=1e9,"the encounter is from the guild range")
    p.Toggle()
    p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    local function button(text)
        for _,child in ipairs(pane.children) do
            if child.kind=="Button" and child.label:GetText()==text then return child end
        end
    end
    local view=button("View Blacklist entry")
    local function reasonShown(text) return visibleField(pane,function(t) return t==text end)~=nil end
    local function select() assert(pane:Refresh(row.id)) end

    select()
    check(view:IsEnabled() and reasonShown("Griefing") and reasonShown("Spam / advertising"),
        "a live Guild row gives the detail its reasons and enables View")
    s:fire(view,"OnMouseDown","LeftButton"); view:Click()
    check(p.Shell.section=="guildBlacklist" and p.Shell.selected and p.Shell.selected.membership=="guildBlacklist"
        and p.Shell.selected.searchKey==key("Guild Person"),"View opens the Guild Blacklist page on that row "..tostring(p.Shell.section).."/"..tostring(p.Shell.selected and p.Shell.selected.membership))

    -- A Personal entry with the row's GUID takes the row over (Personal first); View opens its page.
    p.Shell.SetSection("encounters")
    local personal=s:add("Guild Person","gp")
    select()
    check(ledger.blacklistRecord(row) and ledger.blacklistRecord(row).id==personal.id and view:IsEnabled()
        and reasonShown(A.reasonLabel("other")) and not reasonShown("Griefing"),
        "a Personal entry of the same GUID takes over the guild encounter's reasons")
    s:fire(view,"OnMouseDown","LeftButton"); view:Click()
    check(p.Shell.section=="blacklist" and p.Shell.selectedId==personal.id,"View opens the Personal page then")
    -- Deleting it hands the row back to the Guild entry, and View opens that page again.
    assert(A.delete(personal))
    p.Shell.SetSection("encounters")
    select()
    check(ledger.blacklistRecord(row)==nil and view:IsEnabled() and reasonShown("Griefing") and reasonShown("Spam / advertising"),
        "after the Personal entry is deleted the Guild reasons return")
    s:fire(view,"OnMouseDown","LeftButton"); view:Click()
    check(p.Shell.section=="guildBlacklist" and p.Shell.selected and p.Shell.selected.searchKey==key("Guild Person"),
        "and View opens the Guild page again")
    p.Shell.SetSection("encounters")
    select()

    -- A different GUID is another encounter player: its id is not the one minted for the row.
    local other=ledger.guildReasonIds({playerId=row.playerId,region=3,name=row.name,guid="other"})
    check(other==nil,"a row id minted for another GUID does not match")
    -- A Personal-range row may use the live Guild entry of its name; a one-part name never matches.
    local ranged=ledger.guildReasonIds({playerId=1,region=3,name=row.name,guid="gp"})
    check(ranged and ranged[1]==state.ids[1]
        and ledger.guildReasonIds({playerId=row.playerId,region=3,name="Person",guid="gp"})==nil
        and ledger.guildReasonIds({playerId=1,region=3,name="Person",guid="gp"})==nil,
        "a Personal-range row uses the Guild entry of its name; a one-part name never matches")

    -- Unsettled membership: Unknown and disabled.
    state.status="unavailable"
    pane:Refresh(row.id)
    check(not view:IsEnabled() and reasonShown("Unknown"),"unsettled guild membership shows Unknown and disables View")
    state.status="ready"
    pane:Refresh(row.id)
    check(view:IsEnabled(),"settled membership restores the entry")

    -- Removed row: Unknown, disabled, and a stale press does nothing.
    p.Shell.SetSection("encounters")
    select()
    s:fire(view,"OnMouseDown","LeftButton")
    entries[2]=nil
    view:Click()
    check(p.Shell.section=="encounters","a press after the Guild row is removed opens nothing")
    pane:Refresh(row.id)
    check(not view:IsEnabled() and reasonShown("Unknown"),"a removed Guild row shows Unknown and disables View")

    -- A live row without reasons (an older peer shares name and class only) still opens.
    entries[2]={name="Guild Person",class="MAGE"}
    pane:Refresh(row.id)
    check(view:IsEnabled() and reasonShown("Unknown"),"a Guild row without reasons keeps View enabled and shows Unknown")
    entries[2]={name="Guild Person",class="MAGE",reasonIds=state.ids}
    local bare=p.GuildBlacklist.bannerLookup
    p.GuildBlacklist.bannerLookup=function()
        return function() return "guild:1","x",nil end
    end
    pane:Refresh(row.id)
    check(view:IsEnabled() and reasonShown("Unknown"),"a lookup that returns no reason ids still counts as a live row")
    p.GuildBlacklist.bannerLookup=bare

    local region=e.GetCurrentRegion
    e.GetCurrentRegion=function() return 4 end
    check(ledger.guildReasonIds(row)==nil,"a changed native region hides the Guild row")
    e.GetCurrentRegion=region

    -- Something changes while SetSection opens the Guild page: nothing may be selected on a wrong page, row or modal.
    local function guildSelected() return p.Shell.selected and p.Shell.selected.membership=="guildBlacklist" end
    local function press(hook)
        p.Shell.SetSection("guildBlacklist")
        p.Shell.Select(nil)
        p.Shell.SetSection("encounters")
        pane:Refresh(row.id)
        s:fire(view,"OnMouseDown","LeftButton")
        p.GuildBlacklist.requestSync=function()
            p.GuildBlacklist.requestSync=function() end
            hook()
        end
        view:Click()
        p.GuildBlacklist.requestSync=function() end
    end
    press(function() p.Shell.SetSection("friend") end)
    check(p.Shell.section=="friend" and not guildSelected(),"a page switch during the open selects nothing")
    press(function() p.Shell.scrim:Show() end)
    check(not guildSelected(),"a modal raised during the open selects nothing")
    p.Shell.scrim:Hide()
    press(function() assert(pane:Refresh(row2.id)) end)
    check(not guildSelected(),"another encounter selected during the open selects nothing")
    press(function() e.GetCurrentRegion=function() return 4 end end)
    e.GetCurrentRegion=region
    check(not guildSelected(),"a native region change during the open selects nothing")
    press(function() state.hidden=true end)
    state.hidden=false
    check(not guildSelected(),"a Guild row that stops matching while the page opens is not selected")

    -- The reveal: compact detail, and a filtered-out row stays outside the results with the query kept.
    p.Shell.SetSection("guildBlacklist")
    p.Shell.searchBox:SetText("zed")
    p.Shell.Select(nil)
    p.Shell.SetSection("encounters")
    pane:Refresh(row.id)
    s:fire(view,"OnMouseDown","LeftButton"); view:Click()
    check(p.Shell.section=="guildBlacklist" and guildSelected() and p.Shell.searchBox:GetText()=="zed"
        and p.Shell.savedOutside==true and p.Shell.compactDetail==true and p.Shell.revealSaved==true
        and p.Shell.savedNotice:IsShown() and p.Shell.savedNotice:GetText()=="Entry outside current results"
        and p.Shell.details:IsShown() and not p.Shell.list:IsShown(),
        "a filtered-out Guild row is revealed outside the results with its query kept")
    p.Shell.searchBox:SetText("")
    p.Shell.SetSection("encounters")
    pane:Refresh(row.id)
    s:fire(view,"OnMouseDown","LeftButton"); view:Click()
    check(guildSelected() and p.Shell.compactDetail==true and p.Shell.details:IsShown() and not p.Shell.list:IsShown(),
        "the Guild entry opens as a compact detail at the narrow width")
end

print("RESULT blacklist-banner and encounters simulated "..T.count().." passed; no client capability established")
