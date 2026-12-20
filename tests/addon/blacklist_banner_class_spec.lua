-- Simulated widgets and native reads. Real game defaults and placement need client validation.
-- Banner and encounters: class sampling, memo upvalues and new-entry deadlines.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh,shown,known,knownClass,upvalue=T.check,T.fresh,T.shown,T.known,T.knownClass,T.upvalue

do
    local p,s,e,A=fresh({automaticTarget=false,automaticMouseover=false})
    local first=s:add("First Person","first")
    local second=s:add("Second Person","second")
    local former=s:add("Former Friend","former",nil,"friend")
    assert(A.store.observe(former.id,3,former.fullName,former.guid,"Target",100,"WARLOCK",nil))
    assert(A.store.move(former.id,"blacklist",100,{"other"}))
    A.refresh()
    e.C_ClassColor={GetClassColor=function(class)
        return class=="MAGE" and {r=.4,g=.8,b=1} or class=="WARLOCK" and {r=.8,g=.6,b=1} or nil
    end}
    p.Toggle()
    p.Shell.SetSection("blacklist")
    local function row(id)
        for _,candidate in ipairs(p.Shell.rows) do
            if candidate.record and candidate.record.id==id then return candidate end
        end
    end
    check(row(former.id).name.textColor[1]==.8,"Blacklist colors a former Friend from existing saved class evidence")
    local firstRow=row(first.id)
    check(firstRow.name.textColor[1]==1 and not firstRow.classMarker:IsShown(),
        "an unread Blacklist class leaves the name plain without a marker")

    local calls=0
    e.UnitClass=function(token)
        calls=calls+1
        check(token=="mouseover" and s.units[token].guid=="first","optional class read stays on the validated hover")
        return "Mage","MAGE"
    end
    s:set("mouseover","First Person","first",true)
    check(firstRow.name.textColor[1]==.4 and firstRow.name.textColor[3]==1,
        "an exact readable sighting repaints the Blacklist name in its class color")
    s:tick(.5)
    check(calls==1,"polling a known class does not repeat the optional read")
    s:set("mouseover",nil,nil,true)
    p.Shell.Refresh()
    check(firstRow.name.textColor[1]==.4 and e.WhowhoAddressBookDB.regions[3][first.id].lastKnown.class.value=="MAGE",
        "the verified class is persisted after the unit clears")
    p.Toggle()
    e.UnitClass=function() return "Warlock","WARLOCK" end
    s:set("target","Second Person","second",true)
    check(row(second.id).name.textColor[1]==1,"hidden Blacklist leaves the rendered row alone")
    p.Toggle()
    check(row(second.id).name.textColor[1]==.8,
        "reopening Blacklist paints a verified class learned while the window was hidden")
end

do
    local p,s,e=fresh({automaticTarget=false,automaticMouseover=false})
    local first=s:add("First Person","first")
    local second=s:add("Second Person","second")
    local changed=false
    e.UnitClass=function()
        if not changed then
            changed=true
            s:set("mouseover","Second Person","second",true)
            return "Mage","MAGE"
        end
        return "Warlock","WARLOCK"
    end
    s:set("mouseover","First Person","first",true)
    check(not knownClass(p.manual,first),"a hover replaced during class sampling cannot color the departed player")
    s:tick(.25)
    check(knownClass(p.manual,second)=="WARLOCK","the new exact hover owns its readable class")
    e.UnitClass=function() return "Mage",s.secret end
    s:set("mouseover","First Person","first",true)
    check(not knownClass(p.manual,first),"an unreadable class never colors the name")
end

do
    local p,s,e,A=fresh({automaticTarget=false,automaticMouseover=false})

    local first=s:add("First Person","first")
    local second=s:add("Second Person","second")
    e.UnitClass=function(token)
        if token=="target" then return "Mage","MAGE" end
        return "Warlock","WARLOCK"
    end
    s:set("target",first.fullName,first.guid,true)
    s:set("mouseover",second.fullName,second.guid,true)
    check(knownClass(A,first)=="MAGE" and knownClass(A,second)=="WARLOCK",
        "both saved IDs have independent class evidence")
    s:set("target",nil,nil,true)

    local stale={id=first.id,region=first.region,fullName=first.fullName,guid="stale",membership="blacklist"}
    check(not A.delete(stale) and knownClass(A,first)=="MAGE",
        "a rejected deletion keeps class evidence for the live record")
    local friend=assert(A.move(first))
    check(friend.id==first.id and friend.class=="MAGE",
        "moving a Blacklist entry to Friends preserves its verified class")

    check(A.delete(friend) and not e.WhowhoAddressBookDB.archived[first.id].lastKnown and knownClass(A,second)=="WARLOCK",
        "successful deletion excludes metadata from the archived ID and keeps other evidence")
    local replacement=assert(A.save(nil,"blacklist",first.fullName,"",nil,{"other"}))
    check(replacement.id~=first.id and not knownClass(A,replacement),
        "adding the same name again starts with no class evidence")
    local deletedDuringRead
    e.UnitClass=function()
        deletedDuringRead=A.delete(replacement)
        return "Mage","MAGE"
    end
    s:set("target",replacement.fullName,"replacement",true)
    check(deletedDuringRead and not A.store.get(replacement.id) and not knownClass(A,replacement),
        "an in-flight class read cannot restore metadata after deletion")
end

do
    local p,s,e,A=fresh({automaticTarget=false,automaticMouseover=false})
    local saved=assert(A.save(nil,"blacklist","Saved Person","",nil,{"other"}))
    s:set("target","Other Person","other",true)
    local sample=upvalue(upvalue(s.observer:GetScript("OnEvent"),"sample"),"sampleHeld")
    local owner=upvalue(sample,"sampledOwner")
    local original=A.store
    check(owner.store==original and upvalue(sample,"sampled").target==false
        and not s.observer:GetScript("OnUpdate"),
        "the idle observer memoizes a confirmed non-match for the current book")
    assert(A.delete(saved))
    check(A.store~=original and #A.records==0 and not s.observer:GetScript("OnUpdate")
        and not upvalue(sample,"sampled").store and getmetatable(owner).__mode=="v",
        "deleting the last entry leaves the idle observer with only weak book ownership")
end

do
    local p,s,e,A=fresh({automaticTarget=false,automaticMouseover=false})
    -- Inspect the cache directly because a sighting would prune it before checking eligibility.
    local cooldowns=upvalue(upvalue(upvalue(p.BlacklistBanner.deferNewBlacklist,"silence"),"startCooldown"),"cooldowns")
    for i=1,40 do
        local name="Churn "..string.char(65+math.floor(i/26),65+i%26)
        local saved=assert(A.save(nil,"blacklist",name,"",nil,{"other"}))
        assert(A.delete(saved))
        local names=cooldowns[3]
        local first=next(names)
        check(first==p.GuildBlacklistName.Key(name) and next(names,first)==nil,
            "manual save and delete churn keeps only the unexpired deadline")
        s.advance(90)
    end
    check(#A.records==0 and not s.observer:GetScript("OnUpdate"),
        "manual cooldown pruning needs no sightings or idle observer updates")

    local saved=assert(A.save(nil,"blacklist","Repeat Person","",nil,{"other"}))
    assert(A.delete(saved))
    s.advance(1)
    assert(A.save(nil,"blacklist","Other Person","",nil,{"other"}))
    s:add(saved.fullName,"repeat")
    s:set("target",saved.fullName,"repeat",true)
    check(not shown(e.WhowhoBlacklistLiveBanner),
        "a readable save preserves an unexpired deadline across delete and re-add by exact name")
end

-- A new-entry deadline is armed only for the current book and region.
do
    local p,s,_,A=fresh({automaticTarget=false,automaticMouseover=false})
    local cooldowns=upvalue(upvalue(upvalue(p.BlacklistBanner.deferNewBlacklist,"silence"),"startCooldown"),"cooldowns")
    local defer=p.BlacklistBanner.deferNewBlacklist
    local record=s:add("Fresh Person","fresh")
    local function armed() return next(cooldowns[3] or {})~=nil or next(cooldowns[4] or {})~=nil end
    check(not defer(record,{}) and not armed(),"another book arms no deadline")
    local bookRegion=A.region
    A.region=4
    check(not defer(record,A.store) and not armed(),"a book region that differs from the record arms no deadline")
    A.region=bookRegion
    s.region(4)
    check(not defer(record,A.store) and not armed(),"a client region that differs from the record arms no deadline")
    s.region(3)
    check(defer(record,A.store) and armed(),"the current book and region arm the deadline")
end

do
    local p,s,e,A=fresh({automaticTarget=false,automaticMouseover=false})
    s:add("Other Person","other")
    s:set("target","New Person","new",true)
    local apply=A.targetCheck.apply
    local reportedDuringSave=false
    A.targetCheck.apply=function(record,...)
        if record.fullName=="New Person" and not reportedDuringSave then
            reportedDuringSave=true
            s:event("PLAYER_TARGET_CHANGED")
        end
        return apply(record,...)
    end
    local saved=assert(A.save(nil,"blacklist","New Person","",nil,{"other"}))
    check(reportedDuringSave and not shown(e.WhowhoBlacklistLiveBanner),
        "the new-entry cooldown is armed before a publication callback can display a banner")
    s:set("target","Other Person","other",true)
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.character:GetText()=="Other Person","new-entry cooldown is per character")
    s:set("target",nil,nil,true)
    s:tick(50)
    saved=assert(A.save(saved,"blacklist",saved.fullName,"edited note",nil,{"other"}))
    s:tick(39.75)
    s:set("target","New Person","new",true)
    check(not shown(live),"the new entry stays quiet just before 90 seconds")
    s:tick(.25)
    check(shown(live) and live.character:GetText()=="New Person",
        "the new-entry cooldown ending alerts for a player still in view")
    s:set("target",nil,nil,true)
    s:tick(40)
    s:set("target","New Person","new",true)
    check(shown(live) and live.character:GetText()=="New Person","editing does not restart the new-entry cooldown")
end

do
    local p,s,e,A=fresh({automaticTarget=false,automaticMouseover=false})
    local friend=s:add("Former Friend","former",nil,"friend")
    assert(A.save(friend,"blacklist",friend.fullName,"",nil,{"other"},true))
    s.advance(90)
    s:set("target",friend.fullName,friend.guid,true)
    check(shown(e.WhowhoBlacklistLiveBanner),"a fresh encounter is eligible at the exact new-entry deadline")
end

do
    local p,s,e,A=fresh({automaticTarget=false,automaticMouseover=false})
    local friend=s:add("Former Friend","former",nil,"friend")
    s:set("mouseover",friend.fullName,friend.guid,true)
    assert(A.save(friend,"blacklist",friend.fullName,"",nil,{"other"},true))
    s:event("UPDATE_MOUSEOVER_UNIT")
    check(not shown(e.WhowhoBlacklistLiveBanner),"moving a Friend into Blacklist starts the same five-minute cooldown")
end

do
    local p,s,e,A=fresh({automaticTarget=false,automaticMouseover=false})
    local store=A.store
    e.GetTime=function()
        A.store={}
        return 100
    end
    local saved,issue=A.save(nil,"blacklist","Changed Person","",nil,{"other"})
    check(not saved and issue and A.store~=store and not e.WhowhoAddressBookDB,
        "a store replacement during cooldown arming cannot publish a stale candidate")
    A.store=store
    e.GetTime=function() return 100 end
    s:add("Changed Person","changed")
    s:set("target","Changed Person","changed",true)
    check(shown(e.WhowhoBlacklistLiveBanner),"a rejected save leaves no cooldown behind")
end

do
    local p,s,e,A=fresh({automaticTarget=false,automaticMouseover=false})
    s:add("Other Person","other")
    s:set("target","Other Person","other",true)
    s:set("target",nil,nil,true)
    s:tick(8.5)
    s.advance(600)
    local getTime=e.GetTime
    e.GetTime=function() return nil end
    assert(A.save(nil,"blacklist","New Person","",nil,{"other"}))
    e.GetTime=getTime
    local other=assert(A.save(nil,"blacklist","Quiet Person","",nil,{"other"}))
    assert(A.delete(other))
    s.advance(301)
    s:set("target","New Person","new",true)
    local live=e.WhowhoBlacklistLiveBanner
    check(not shown(live),"a readable save before a sighting leaves the earlier untimed deadline deferred")
    s:set("target",nil,nil,true)
    s:tick(80)
    s:set("target","New Person","new",true)
    check(not shown(live),"the deferred deadline lasts the full new-entry window once the native clock is readable")
    s:set("target",nil,nil,true)
    s:tick(15)
    s:set("target","New Person","new",true)
    check(shown(live),"the deferred deadline starts when the native clock becomes readable")
end

do
    local p,s,e=fresh()
    local faction, reads="Alliance",0
    e.UnitFactionGroup=function(token)
        check(token=="player","the Test sample checks only the current player's faction")
        reads=reads+1
        return faction
    end
    for _,example in ipairs({{"Alliance","Warchief Thrall"},{"Horde","Anduin Wrynn"},
        {s.secret,"Chromie"}}) do
        faction=example[1]
        p.BlacklistBanner.toggleTest()
        local test=e.WhowhoBlacklistTestBanner
        check(test.character:GetText()==example[2] and test.reasons:GetText()=="Griefing · Ninja looting",
            "Test sample uses the faction variant or the fallback without changing the reasons")
        p.BlacklistBanner.toggleTest()
    end
    check(reads==3,"closing Test does not resample faction")
end

-- A lowercase add is silent for the new-entry cooldown while the capitalized player is in view, as an exact-case add is.
do
    local _,s,e,A=fresh({automaticTarget=false,automaticMouseover=false})
    s:add("Other Person","other")
    s:set("target","Veyra Ashfall","veyra",true)
    assert(A.save(nil,"blacklist","veyra ashfall","",nil,{"other"}))
    local live=e.WhowhoBlacklistLiveBanner
    check(not shown(e.WhowhoBlacklistLiveBanner),"a lowercase add stays silent while the capitalized player is in view")
    s:set("target",nil,nil,true)
    s:tick(89.75)
    s:set("target","Veyra Ashfall","veyra",true)
    check(not shown(e.WhowhoBlacklistLiveBanner),"a lowercase add stays quiet just before 90 seconds")
    s:set("target",nil,nil,true)
    s:tick(.25)
    s:set("target","Veyra Ashfall","veyra",true)
    live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.character:GetText()=="Veyra Ashfall","a lowercase add alerts once the cooldown ends")
end

-- A sighting of a Personal entry that has only an imported class: the alert shows, the class stays a display hint and is saved nowhere;
-- a readable class then replaces it.
do
    local p,s,e,A=fresh({automaticTarget=false,automaticMouseover=false})
    local entry=s:add("Imp Person","imp")
    assert(A.store.edit(entry.id,{importedClass="MAGE"},200))
    A.refresh()
    e.UnitClass=function() return nil end
    s:set("mouseover","Imp Person","imp",true)
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.character:GetText()=="Imp Person","the alert shows with the unit's class unreadable")
    local function holds(value,node,seen)
        if node==value then return true end
        if type(node)~="table" or seen[node] then return false end
        seen[node]=true
        for _,item in pairs(node) do if holds(value,item,seen) then return true end end
        return false
    end
    local saved=A.store.get(entry.id)
    check(saved.lastKnown==nil and saved.whoSeen==nil and saved.importedClass=="MAGE","the record keeps the class only as imported")
    check(A.encounterLedger.guildClass(3,"Imp Person")==nil,"the class cache holds nothing")
    check(type(e.WhowhoEncounterDB)=="table" and not holds("MAGE",e.WhowhoEncounterDB,{}),"no encounter row carries the class")
    local now=A.encounterLedger.snapshot(3,100).Now
    check(#now==1 and now[1].class==nil,"the active encounter row exists and has no class")
    e.UnitClass=function() return "Warlock","WARLOCK" end
    s:set("mouseover",nil,nil,true)
    s:set("mouseover","Imp Person","imp",true)
    check(knownClass(A,entry)=="WARLOCK" and A.encounterLedger.guildRowClass(3,"Imp Person",nil,"imp",A.store.get(entry.id))=="WARLOCK","a readable class replaces the shown one")
end

print("RESULT blacklist-banner and encounters simulated "..T.count().." passed; no client capability established")
