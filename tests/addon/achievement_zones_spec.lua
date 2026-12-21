-- Friend zones: friendSeen facts from target and nameplate sightings, the stored rows, and the three rules.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function list(t) return table.concat(t,",") end
local SMALL,AROUND,ODDS="friend.small-world","friend.around-azeroth","friend.what-are-the-odds"
local FRIENDS={Ari="Player-1-0000000A",Bea="Player-1-0000000B",Cia="Player-1-0000000C",Dax="Player-1-0000000D",Eli="Player-1-0000000E"}

local function boot(saved)
    local cfg={region=3,time=1000}
    local p,s,e=H.fresh(root,{automaticTarget=false,automaticMouseover=false,automaticNameplates=false},nil,cfg)
    local w={target=nil,zone="Elwynn",day="2026-11-20",visible=true,combat=false}
    e.WhowhoAchievementDB=saved
    e.issecrettable=function() return false end
    e.InCombatLockdown=function() return w.combat end
    e.UnitExists=function(unit) return unit=="player" or w.target~=nil end
    e.UnitIsPlayer=function() return true end
    e.UnitIsConnected=function() return true end
    e.UnitIsVisible=function() return w.visible end
    e.GetUnitName=function(unit) if unit=="player" then return "Current Character" end return w.target.name end
    e.UnitGUID=function(unit) if unit=="player" then return "Player-1-00000001" end return w.target.guid end
    e.GetRealZoneText=function() return w.zone end
    e.C_ChatInfo={InChatMessagingLockdown=function() return false end}
    e.GetPlayerInfoByGUID=function() return nil,nil end
    e.UnitClass=function() return "Mage","MAGE" end
    e.UnitLevel=function() return 42 end
    e.date=function() return w.day.." 12:30" end
    e.C_CreatureInfo={GetClassInfo=function() return {classFile="MAGE"} end}
    s:event("ADDON_LOADED","WhoWho")
    local A=p.manual
    local got={}
    p.Achievements.listen(function(id) got[#got+1]=id end)
    return p,A,e,cfg,w,got,s
end
local function addFriend(A,first)
    local record=assert(A.save(nil,"friend",first.." North","note",nil))
    return record
end
-- Targets the friend and runs the manual check, as the target path does.
local function meet(A,w,first,zone,day)
    w.target={name=first.." North",guid=FRIENDS[first]}
    if zone then w.zone=zone end
    if day then w.day=day end
    return A.targetCheck.check(A.store.find(3,first.." North"))
end
local function seen(e,first)
    local b=e.WhowhoAchievementDB.regions[3]
    return b and b.seen and b.seen[FRIENDS[first]]
end
local function keys(e,id)
    local b=e.WhowhoAchievementDB.regions[3]
    local n=0
    for _ in pairs(b.keys and b.keys[id] or {}) do n=n+1 end
    return n
end
local function has(got,id) for _,v in ipairs(got) do if v==id then return true end end return false end
local function clear(got) for i=#got,1,-1 do got[i]=nil end end

-- First sighting stores a row and earns nothing; another zone the same day earns Small World.
do
    local p,A,e,_,w,got=boot()
    addFriend(A,"Ari"); clear(got)
    check(meet(A,w,"Ari","Elwynn")=="Target observed.","the check observes the target")
    local row=seen(e,"Ari")
    check(row and row.zone=="Elwynn" and row.day=="2026-11-20" and row.zones.Elwynn==true,"first sighting row")
    check(not has(got,SMALL) and not has(got,ODDS) and keys(e,AROUND)==1,"first sighting earns no zone rule and counts a zone, got "..list(got))
    meet(A,w,"Ari","Elwynn")
    check(not has(got,SMALL),"the same zone again earns nothing")
    meet(A,w,"Ari","Duskwood")
    check(has(got,SMALL) and not has(got,ODDS),"another zone: Small World only, got "..list(got))
    check(keys(e,AROUND)==2,"Around Azeroth counts two zones")
    meet(A,w,"Ari","Westfall")
    check(has(got,ODDS),"three zones in one day: What Are the Odds?, got "..list(got))
    check(p.Achievements.state(AROUND)=="progress","Around Azeroth is in progress")
    check(e.WhowhoAchievementDB.regions[3].earned[SMALL].announced==false,"unlocks are stored unannounced")
    -- Around Azeroth: five distinct zones across friends.
    addFriend(A,"Bea")
    meet(A,w,"Bea","Redridge"); meet(A,w,"Bea","Stranglethorn")
    check(has(got,AROUND),"five distinct zones earn Around Azeroth, got "..list(got))
    check(keys(e,AROUND)==5,"the zone set stops at the target")
end

-- Calendar day boundary: the day string decides, not elapsed time.
do
    local _,A,e,_,w,got=boot()
    addFriend(A,"Ari")
    meet(A,w,"Ari","Elwynn","2026-11-20"); meet(A,w,"Ari","Duskwood","2026-11-20")
    meet(A,w,"Ari","Westfall","2026-11-21")
    check(not has(got,ODDS),"two zones before midnight and one after is not one day, got "..list(got))
    check(seen(e,"Ari").day=="2026-11-21" and seen(e,"Ari").zones.Westfall and not seen(e,"Ari").zones.Elwynn,"a new day restarts the day zones")
    meet(A,w,"Ari","Redridge","2026-11-21")
    check(not has(got,ODDS),"two zones on the new day")
    meet(A,w,"Ari","Barrens","2026-11-21")
    check(has(got,ODDS),"three zones on the new day earn it, got "..list(got))
end

-- Sightings that must not count.
do
    local _,A,e,_,w,got=boot()
    addFriend(A,"Ari")
    w.visible=false
    meet(A,w,"Ari","Elwynn")
    check(seen(e,"Ari")==nil and keys(e,AROUND)==0,"a unit that is not visible gives no zone")
    w.visible=true; w.zone=""
    meet(A,w,"Ari")
    check(seen(e,"Ari")==nil,"a blank zone gives nothing")
    w.zone=nil
    meet(A,w,"Ari")
    check(seen(e,"Ari")==nil,"an unreadable zone gives nothing")
    -- A saved Blacklist entry is not a Friend sighting.
    assert(A.save(nil,"blacklist","Bea North","n",nil,{"griefing"}))
    w.zone="Elwynn"; meet(A,w,"Bea")
    check(seen(e,"Bea")==nil and keys(e,AROUND)==0,"a Blacklist entry gives no Friend zone")
    -- Not a saved player at all.
    w.target={name="Cia North",guid=FRIENDS.Cia}
    A.targetCheck.check(A.store.find(3,"Ari North"))
    check(seen(e,"Cia")==nil,"a stranger gives nothing")
    -- In combat the target identity is not read.
    meet(A,w,"Ari","Elwynn")
    w.combat=true
    meet(A,w,"Ari","Duskwood")
    w.combat=false
    check(seen(e,"Ari").zone=="Elwynn" and not has(got,SMALL),"a sighting in combat gives nothing")
end

-- A visible Friend nameplate counts without the visibility read.
do
    local p,A,e,cfg,w,got=boot()
    addFriend(A,"Ari")
    local units={nameplate1={name="Ari North",guid=FRIENDS.Ari}}
    local frame={GetUnit=function() return "nameplate1" end,IsForbidden=function() return false end,IsVisible=function() return true end}
    e.C_NamePlate={GetNamePlateForUnit=function() return frame end,GetNamePlates=function() return {frame} end}
    e.UnitExists=function(unit) return units[unit]~=nil end
    e.UnitIsVisible=function() error("nameplates need no visibility read") end
    e.GetUnitName=function(unit) return units[unit].name end
    e.UnitGUID=function(unit) return units[unit].guid end
    e.GetTime=function() return 50 end
    clear(got)
    check(A.targetCheck.observeNameplate("nameplate1",frame,function() return true end)==true,"the nameplate is observed")
    check(seen(e,"Ari") and seen(e,"Ari").zone=="Elwynn","a nameplate sighting stores the zone")
    cfg.time=2000; w.zone="Duskwood"
    check(A.targetCheck.observeNameplate("nameplate1",frame,function() return true end)==true,"observed again later")
    check(has(got,SMALL),"a nameplate in another zone earns Small World, got "..list(got))
end

-- The engine reads old saves, keeps unreadable rows and bounds growth.
do
    local _,A,e,_,w=boot({version=1,regions={[3]={earned={},keys={}}}})
    addFriend(A,"Ari")
    meet(A,w,"Ari","Elwynn")
    check(seen(e,"Ari")~=nil,"an old save without seen rows gains them")
end
do
    local p,_,e=boot({version=1,regions={[3]={earned={},keys={},seen=5}}})
    p.Achievements.report({kind="friendSeen",region=3,guid="g",zone="Z",day="2026-11-20"})
    check(e.WhowhoAchievementDB.regions[3].seen==5,"an unreadable seen table is kept as it is")
end
do
    local p,_,e=boot({version=1,regions={[3]={earned={},keys={},seen={g="junk",h={zones=7}}}}})
    p.Achievements.report({kind="friendSeen",region=3,guid="g",zone="Z",day="2026-11-20"})
    p.Achievements.report({kind="friendSeen",region=3,guid="h",zone="Z",day="2026-11-20"})
    local seenRows=e.WhowhoAchievementDB.regions[3].seen
    check(seenRows.g=="junk" and seenRows.h.zones==7,"unreadable rows are kept as they are")
end
do
    local p,_,e,_,_,got=boot()
    local E=p.Achievements
    local function see(guid,zone,day) E.report({kind="friendSeen",region=3,guid=guid,zone=zone,day=day or "2026-11-20"}) end
    for _,bad in ipairs({{nil,"Z"},{"",  "Z"},{"g",nil},{"g",""},{"g",string.rep("x",101)},{"g",7}}) do
        see(bad[1],bad[2])
    end
    E.report({kind="friendSeen",region=3,guid="g",zone="Z",day="yesterday"})
    E.report({kind="friendSeen",region=3,guid="g",zone="Z"})
    E.report({kind="friendSeen",region=4,guid="g",zone="Z",day="2026-11-20"})
    check(e.WhowhoAchievementDB.regions[3].seen==nil or next(e.WhowhoAchievementDB.regions[3].seen)==nil,"malformed or foreign facts store nothing")
    for i=1,12 do see("one","Zone"..i) end
    check(has(got,ODDS) and has(got,SMALL) and has(got,AROUND),"all three zone rules earned from facts, got "..list(got))
    -- Bounds live in the store, whatever the rules still need.
    local saved,st=p.AchievementStore.open(nil)
    for i=1,12 do st.noteSeen(3,"one","Zone"..i,"2026-11-20") end
    local row=saved.regions[3].seen.one
    local n=0
    for _ in pairs(row.zones) do n=n+1 end
    check(n==3 and row.zone=="Zone12","a friend keeps at most three zones per day")
    for i=1,1100 do st.noteSeen(3,"friend"..i,"Zone","2026-11-20") end
    local rows=0
    for _ in pairs(saved.regions[3].seen) do rows=rows+1 end
    check(rows==1000,"rows stop at 1000 friends, got "..rows)
    st.noteSeen(3,"friend1","Elsewhere","2026-11-20")
    check(saved.regions[3].seen.friend1.zone=="Elsewhere","a stored friend still updates at the cap")
end

-- Junk rows earn nothing; a row with a day but no zones is rebuilt; a 100-character zone is the longest accepted.
do
    local p,_,e,_,_,got=boot({version=1,regions={[3]={earned={},keys={},seen={g="junk",h={zones=7},
        i={zone="A",day="2026-11-20"}}}}})
    local E=p.Achievements
    E.report({kind="friendSeen",region=3,guid="g",zone="Z",day="2026-11-20"})
    E.report({kind="friendSeen",region=3,guid="h",zone="Z",day="2026-11-20"})
    check(not has(got,SMALL) and not has(got,ODDS) and not has(got,AROUND) and next(e.WhowhoAchievementDB.regions[3].keys)==nil,"junk rows earn and count nothing, got "..list(got))
    E.report({kind="friendSeen",region=3,guid="i",zone="B",day="2026-11-20"})
    local row=e.WhowhoAchievementDB.regions[3].seen.i
    check(row.zone=="B" and row.zones.B==true and has(got,SMALL),"a row with a day but no zones is rebuilt and moved, got "..list(got))
    local long=string.rep("x",100)
    E.report({kind="friendSeen",region=3,guid="j",zone=long,day="2026-11-20"})
    check(e.WhowhoAchievementDB.regions[3].seen.j and e.WhowhoAchievementDB.regions[3].seen.j.zone==long,"100 characters are accepted")
    E.report({kind="friendSeen",region=3,guid="k",zone=long.."x",day="2026-11-20"})
    check(e.WhowhoAchievementDB.regions[3].seen.k==nil,"101 characters are refused")
end
-- The visibility read gets the sighted unit.
do
    local _,A,e,_,w=boot()
    addFriend(A,"Ari")
    e.UnitIsVisible=function(unit) return unit=="target" end
    meet(A,w,"Ari","Elwynn")
    check(seen(e,"Ari") and seen(e,"Ari").zone=="Elwynn","UnitIsVisible is asked about the target")
    e.UnitIsVisible=function(unit) return unit=="mouseover" end
    meet(A,w,"Ari","Duskwood")
    check(seen(e,"Ari").zone=="Elwynn","a visible mouseover does not vouch for the target")
end
-- Once all three zone rules are earned, no more rows are written.
do
    local p,_,e=boot()
    local E=p.Achievements
    for i,z in ipairs({"A","B","C","D","E"}) do E.report({kind="friendSeen",region=3,guid="g",zone=z,day="2026-11-20"}) end
    check(E.state(SMALL)=="earned" and E.state(AROUND)=="earned" and E.state(ODDS)=="earned","all three earned")
    E.report({kind="friendSeen",region=3,guid="late",zone="F",day="2026-11-20"})
    check(e.WhowhoAchievementDB.regions[3].seen.late==nil,"no row is written once the rules are earned")
end
-- Around Azeroth first: Small World and What Are the Odds? still unlock afterwards.
do
    local p,_,e=boot()
    local E=p.Achievements
    for i,z in ipairs({"A","B","C","D","E"}) do E.report({kind="friendSeen",region=3,guid="g"..i,zone=z,day="2026-11-20"}) end
    check(E.state(AROUND)=="earned" and E.state(SMALL)~="earned","Around Azeroth alone")
    E.report({kind="friendSeen",region=3,guid="g1",zone="F",day="2026-11-20"})
    check(E.state(SMALL)=="earned","Small World unlocks after Around Azeroth")
    E.report({kind="friendSeen",region=3,guid="g1",zone="G",day="2026-11-20"})
    check(E.state(ODDS)=="earned","What Are the Odds? unlocks after the others")
end
-- A missing zone module cannot break the nameplate sighting either.
do
    local _,A,e,_,w,_,s=boot()
    addFriend(A,"Ari")
    local units={nameplate1={name="Ari North",guid=FRIENDS.Ari}}
    local frame={GetUnit=function() return "nameplate1" end,IsForbidden=function() return false end,IsVisible=function() return true end}
    e.C_NamePlate={GetNamePlateForUnit=function() return frame end,GetNamePlates=function() return {frame} end}
    e.UnitExists=function(unit) return units[unit]~=nil end
    e.GetUnitName=function(unit) return units[unit].name end
    e.UnitGUID=function(unit) return units[unit].guid end
    e.GetTime=function() return 50 end
    A.friendZones=nil
    local told,standard={},s.errorHandler
    s.errorHandler=function(err) told[#told+1]=err end
    check(A.targetCheck.observeNameplate("nameplate1",frame,function() return true end)==true,"the nameplate is still observed")
    s.errorHandler=standard
    check(#told==1 and tostring(told[1]):find("friendZones",1,true),"the missing module is reported once")
    check(seen(e,"Ari")==nil,"and no zone is stored")
end
-- A missing zone module cannot break the sighting.
do
    local _,A,e,_,w,_,s=boot()
    addFriend(A,"Ari")
    A.friendZones=nil
    local told,standard={},s.errorHandler
    s.errorHandler=function(err) told[#told+1]=err end
    check(meet(A,w,"Ari","Elwynn")=="Target observed." and seen(e,"Ari")==nil,"a missing module does not throw")
    s.errorHandler=standard
    check(#told==1 and tostring(told[1]):find("friendZones",1,true),"the missing module is reported once")
end

-- Concurrency: zone facts interleave with roster facts without disturbing either.
do
    local p,A,_,_,w,got=boot()
    local E=p.Achievements
    addFriend(A,"Ari"); clear(got)
    E.reportAll({{kind="friendSeen",region=3,guid="g",zone="A",day="2026-11-20"},{kind="roster",region=3,store=A.store},
        {kind="friendSeen",region=3,guid="g",zone="B",day="2026-11-20"}})
    check(list(got)==SMALL,"mixed facts apply in order, got "..list(got))
    check(p.Achievements.state("friend.hello-stranger")=="earned","roster rules still work")
end

print(string.format("RESULT achievement-zones %d passed 0 failed",count))
