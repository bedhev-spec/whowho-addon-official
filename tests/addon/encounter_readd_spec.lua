-- Simulated widgets and native reads. Real game defaults and placement need client validation.
-- Encounters: a Personal player is its region and GUID, so a deleted then re-added entry keeps one history.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh,guildWorld,deepCopy=T.check,T.fresh,T.guildWorld,T.deepCopy

local function meet(ledger,record,at,gap,guid)
    local id=assert(ledger.start({id=record.id,name=record.fullName,guid=guid or record.guid},3,at))
    ledger.observe(id,true,false,0,"Mulgore")
    ledger.stop(id,gap or 5)
    return id
end
local function groupsOf(ledger,now,guid)
    local found={}
    for _,group in ipairs(ledger.groups(3,now)) do
        if group.row.guid==guid then found[#found+1]=group end
    end
    return found
end
local function sameTable(a,b)
    if type(a)~="table" or type(b)~="table" then return a==b end
    for k,v in pairs(a) do if not sameTable(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function viewButton(pane)
    for _,child in ipairs(pane.children) do
        if child.kind=="Button" and child.label:GetText()=="View Blacklist entry" then return child end
    end
end

-- Delete, re-add with the same GUID, meet again later: one group, both counted, linked to the new entry.
do
    local p,s,e,A=fresh()
    local ledger=A.encounterLedger
    local old=s:add("First Person","first")
    meet(ledger,old,1000)
    assert(A.delete(old))
    local new=s:add("First Person","first")
    check(new.id~=old.id,"re-add has a fresh record id")
    local oldRow=e.WhowhoEncounterDB.regions[3][1]
    check(oldRow.playerId==old.id and ledger.blacklistRecord(oldRow) and ledger.blacklistRecord(oldRow).id==new.id,
        "before a new meeting, the old row already links to the re-added entry that has a GUID")
    meet(ledger,new,2000)
    local groups=groupsOf(ledger,2100,"first")
    check(#groups==1 and groups[1].count==2 and #groups[1].recent==2,
        "a re-added player keeps one Encounters row holding both encounters")
    check(groups[1].row.playerId==new.id and ledger.blacklistRecord(groups[1].row).id==new.id,
        "the merged row links to the new record")
    p.Toggle(); p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    assert(pane:Refresh(groups[1].row.id))
    local view=viewButton(pane)
    s:fire(view,"OnMouseDown","LeftButton"); view:Click()
    check(view:IsEnabled() and p.Shell.section=="blacklist" and p.Shell.selectedId==new.id,
        "View from the merged row opens the re-added entry")
end

-- A repeat within the merge window still ends as one counted encounter owned by the new record.
do
    local _,s,e,A=fresh()
    local ledger=A.encounterLedger
    local old=s:add("First Person","first")
    meet(ledger,old,1000)
    assert(A.delete(old))
    local new=s:add("First Person","first")
    meet(ledger,new,1100)
    local groups=groupsOf(ledger,1200,"first")
    check(#groups==1 and groups[1].count==1 and #e.WhowhoEncounterDB.regions[3]==1,
        "a repeat within ten minutes merges into the older row")
    check(e.WhowhoEncounterDB.regions[3][1].playerId==new.id and ledger.blacklistRecord(groups[1].row).id==new.id,
        "the merged row carries the new record id and links to it")
end

-- Re-adding the only entry while the player is targeted: the list empties, so the sightings reset.
do
    local _,s,e,A=fresh()
    local ledger=A.encounterLedger
    local old=s:add("First Person","first")
    s:set("target","First Person","first",true)
    s:tick(3)
    assert(A.delete(old))
    local new=s:add("First Person","first")
    s:tick(3)
    s:set("target",nil,nil,true)
    s:tick(10)
    local groups=groupsOf(ledger,e.GetServerTime(),"first")
    check(#groups==1,"re-adding the only entry while targeted leaves one group")
    check(groups[1].count==1,"one continuous meeting counts once across a re-add, got "..tostring(groups[1].count))
    check(ledger.blacklistRecord(groups[1].row) and ledger.blacklistRecord(groups[1].row).id==new.id,
        "the group links to the re-added entry")
end

-- With another entry kept, a re-add after the absence grace (5 s) still ends as one counted meeting.
do
    local _,s,e,A=fresh()
    local ledger=A.encounterLedger
    s:add("Other Person","other")
    local old=s:add("First Person","first")
    s:set("target","First Person","first",true)
    s:tick(3)
    assert(A.delete(old))
    s:tick(6)
    local new=s:add("First Person","first")
    s:set("target",nil,nil,true)
    s:set("target","First Person","first",true)
    s:tick(3)
    s:set("target",nil,nil,true)
    s:tick(10)
    local groups=groupsOf(ledger,e.GetServerTime(),"first")
    check(#groups==1 and groups[1].count==1,"a re-add after the grace leaves one group, count "..tostring(groups[1] and groups[1].count))
    check(ledger.blacklistRecord(groups[1].row) and ledger.blacklistRecord(groups[1].row).id==new.id,
        "the group links to the re-added entry")
end

-- Re-add inside the grace: the old episode still runs, yet it is one meeting, counted once.
do
    local _,s,e,A=fresh()
    local ledger=A.encounterLedger
    s:add("Other Person","other")
    local old=s:add("First Person","first")
    s:set("target","First Person","first",true)
    s:tick(3)
    assert(A.delete(old))
    local new=s:add("First Person","first")
    s:tick(3)
    local live=groupsOf(ledger,e.GetServerTime(),"first")
    check(#live==1 and live[1].count==1,"during the grace the re-add shows one group, count 1")
    s:set("target",nil,nil,true)
    s:tick(10)
    local groups=groupsOf(ledger,e.GetServerTime(),"first")
    check(#groups==1 and groups[1].count==1 and #e.WhowhoEncounterDB.regions[3]==1,
        "after the player leaves: one group, count 1, one stored row")
    check(ledger.blacklistRecord(groups[1].row) and ledger.blacklistRecord(groups[1].row).id==new.id,
        "a re-add inside the grace leaves one group linked to the new entry")
end

-- A saved GUID that only lives in lastKnown (typed add, then a live read) still links an older row of another id.
do
    local _,s,e,A=fresh()
    local ledger=A.encounterLedger
    e.UnitClass=function() return "Mage","MAGE" end
    local old=s:add("First Person",nil)
    s:set("target","First Person","first",true)
    s:tick(3)
    s:set("target",nil,nil,true)
    s:tick(10)
    local current=A.store.get(old.id)
    check(current.guid==nil and current.lastKnown and current.lastKnown.guid=="first","the GUID is only in lastKnown")
    assert(A.delete(current))
    local new=s:add("First Person",nil)
    s.advance(700)
    s:set("target","First Person","first",true)
    s:tick(3)
    s:set("target",nil,nil,true)
    s:tick(10)
    local saved=A.store.get(new.id)
    check(saved.guid==nil and saved.lastKnown and saved.lastKnown.guid=="first","the re-added entry also has lastKnown only")
    local rows=e.WhowhoEncounterDB.regions[3]
    check(#rows==2,"two stored rows of two ids")
    local older=rows[2]
    check(older.playerId==old.id and ledger.blacklistRecord(older) and ledger.blacklistRecord(older).id==new.id,
        "the older row links to the entry whose GUID is in lastKnown")
    check(ledger.latestBlacklistObservation(saved)==rows[1].lastObservedAt and #groupsOf(ledger,e.GetServerTime(),"first")==1,
        "its Last seen reads the newest row and the history is one group")
end

-- A save that already split a player in two rows displays as one group, rows untouched.
do
    local _,s,e,A=fresh()
    local ledger=A.encounterLedger
    local old=s:add("First Person","first")
    meet(ledger,old,1000)
    assert(A.delete(old))
    local new=s:add("First Person","first")
    -- Build the split save by hand: a second row of another id, GUID and name unchanged.
    local split=deepCopy(e.WhowhoEncounterDB.regions[3][1])
    split.id=split.id+10; split.playerId=new.id; split.startedAt=5000; split.lastObservedAt=5000; split.endedAt=5005
    e.WhowhoEncounterDB.regions[3][2]=split
    e.WhowhoEncounterDB.nextId=split.id+1
    local saved=deepCopy(e.WhowhoEncounterDB)
    local copy=deepCopy(saved)
    local _,_,_,A2=fresh(nil,nil,saved)
    local groups=groupsOf(A2.encounterLedger,5100,"first")
    check(#groups==1 and groups[1].count==2,"a save with two ids for one GUID loads as one counted group")
    -- Loading sorts the rows newest first; compare them by id, every field.
    local function byId(rows) local m={} for _,r in ipairs(rows) do m[r.id]=r end return m end
    check(#saved.regions[3]==2 and sameTable(byId(saved.regions[3]),byId(copy.regions[3])),
        "the stored rows are unchanged by loading and grouping")
end

-- No GUID on the new entry: no link to the old row; another GUID under the same name is another group.
do
    local _,s,e,A=fresh()
    local ledger=A.encounterLedger
    local old=s:add("First Person","first")
    meet(ledger,old,1000)
    assert(A.delete(old))
    local noGuid=s:add("First Person",nil)
    local row=e.WhowhoEncounterDB.regions[3][1]
    check(ledger.blacklistRecord(row)==nil,"a record with no GUID does not claim an older row of another id by name")
    assert(A.delete(noGuid))
    local other=s:add("First Person","second")
    meet(ledger,other,3000)
    check(#groupsOf(ledger,3100,"first")==1 and #groupsOf(ledger,3100,"second")==1
        and ledger.groups(3,3100)[1]~=nil and #ledger.groups(3,3100)==2,
        "a different GUID under the same name stays a separate group")
end

-- A re-add without a GUID owns the merged row once the player is met again within ten minutes.
do
    local p,s,e,A=fresh()
    local ledger=A.encounterLedger
    local old=s:add("First Person","first")
    meet(ledger,old,1000)
    assert(A.delete(old))
    local noGuid=s:add("First Person",nil)
    check(ledger.blacklistRecord(e.WhowhoEncounterDB.regions[3][1])==nil,"the old row is not linked before the meeting")
    meet(ledger,noGuid,1100,5,"first")
    local row=e.WhowhoEncounterDB.regions[3][1]
    check(#e.WhowhoEncounterDB.regions[3]==1 and row.playerId==noGuid.id
        and ledger.blacklistRecord(row) and ledger.blacklistRecord(row).id==noGuid.id,
        "the merged row belongs to the new record without a saved GUID")
    check(ledger.latestBlacklistObservation(noGuid)==row.lastObservedAt,
        "the new record's Last seen reads the merged row")
    p.Toggle(); p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    assert(pane:Refresh(row.id))
    local view=viewButton(pane)
    s:fire(view,"OnMouseDown","LeftButton"); view:Click()
    check(view:IsEnabled() and p.Shell.section=="blacklist" and p.Shell.selectedId==noGuid.id,
        "View from the merged row opens the re-added entry without a saved GUID")
end

-- A player is its region and GUID: Guild rows under two displayed names, and a Personal entry added later, are one group.
do
    local _,s,e,A,world=guildWorld()
    local ledger=A.encounterLedger
    local function all() return groupsOf(ledger,e.GetServerTime()+5100,"gp") end
    world.listed["Guild Other"]=true
    world.meet("Guild Person","gp")
    world.meet("Guild Other","gp")
    check(#all()==1 and all()[1].count==1 and #e.WhowhoEncounterDB.regions[3]==1,
        "a Guild row of one GUID under another displayed name within ten minutes is the same meeting")
    s:tick(700)
    world.meet("Guild Other","gp")
    s:tick(700)
    world.meet("Guild Person","gp")
    check(#all()==1 and all()[1].count==3 and #e.WhowhoEncounterDB.regions[3]==3,"Guild repeats under two names count in one group")
    check(ledger.blacklistRecord(all()[1].row)==nil,"a Guild row has no Personal entry before one is added")
    local personal=s:add("Guild Person","gp")
    check(ledger.blacklistRecord(all()[1].row) and ledger.blacklistRecord(all()[1].row).id==personal.id,
        "once a Personal entry has the GUID, the group links to it")
    check(ledger.latestBlacklistObservation(personal)~=nil,"a Guild row of the same GUID is an observation of the Personal entry")
    -- Within ten minutes of the Guild rows its meeting joins the last row, now recorded under the Personal entry.
    meet(ledger,personal,e.GetServerTime()+30)
    local g=all()
    check(#g==1 and g[1].count==3 and g[1].row.playerId==personal.id and #e.WhowhoEncounterDB.regions[3]==3,
        "a Personal meeting inside the window joins the same group and row")
    meet(ledger,personal,e.GetServerTime()+5000)
    check(#all()==1 and all()[1].count==4 and #e.WhowhoEncounterDB.regions[3]==4,"a later Personal meeting counts as another encounter")
end

-- eachStored: the again fact is true across a re-add when the gap is at least 45 minutes.
do
    local _,s,e,A=fresh()
    local ledger=A.encounterLedger
    local old=s:add("First Person","first")
    meet(ledger,old,1000)
    assert(A.delete(old))
    local new=s:add("First Person","first")
    meet(ledger,new,1000+3600)
    local facts={}
    ledger.eachStored(3,function(fact) facts[#facts+1]=fact end)
    check(#facts==2 and facts[1].again==false and facts[2].again==true,"again holds across a re-add after 45 minutes")
end

print("RESULT encounter-readd simulated "..T.count().." passed; no client capability established")
