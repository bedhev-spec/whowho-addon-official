-- Simulated Forever units, frames and ordinary plate events.
-- Group joins: a hidden GUID defers the first roster baseline; an unlisted member's join is dismissed.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/nameplate_support.lua")(root)
local check,party,ally,hostile,allyGuid,hostileGuid=T.check,T.party,T.ally,T.hostile,T.allyGuid,T.hostileGuid

-- An empty GUID is hidden, not an identity: a roster that holds one is no baseline, so a later read is not a join.
do
    local s=party()
    s.e.GetNumSubgroupMembers=function() return 2 end
    s.units.party1={name=ally,guid=allyGuid,faction="Horde"}
    s.units.party2={name=hostile,guid="",faction="Horde"}
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(1)
    s.units.party2.guid=hostileGuid
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(1)
    check(s.sounds()==0,"a member whose GUID was empty is not a join once it reads")
end

do
    local s=party()
    s:add(ally,allyGuid)
    local record=s:add(hostile,hostileGuid)
    s:members()
    s:unit("target",hostile,hostileGuid,"Horde")
    s:unit("target")
    check(s.sounds()==1,"the first banner shows")
    assert(s.A.store.delete(record.id,3,record.fullName,record.guid))
    s.A.refresh()
    s:members(hostile)
    s:wait(1)
    s:add(hostile,hostileGuid)
    s:wait(2)
    check(s.sounds()==1,"a member who joined while unlisted does not bypass the cooldown once listed")
end

-- Roster reads straight into one party tracker (grace 5): guid lists per read, one of them optionally hidden.
local function tracker()
    local s=party()
    local size=0
    s.e.GetNumSubgroupMembers=function() return size end
    local pt=s.e.WhowhoPreview.BlacklistParty.new({absenceGrace=5})
    return pt,function(clock,guids,hidden,owns)
        size=#guids
        for i=1,4 do s.units["party"..i]=nil end
        for i,guid in ipairs(guids) do s.units["party"..i]={name="Member "..i,guid=guid,restricted=hidden==i} end
        pt.track(clock,owns or function() return true end)
    end
end

-- A member back exactly when the absence grace ends joins again; one back sooner does not.
for _,case in ipairs({{14,false},{15,true}}) do
    local pt,roster=tracker()
    roster(0,{"A","B"})
    roster(10,{"B"})
    roster(case[1],{"A","B"})
    check((pt.joins.A==true)==case[2],"a member back "..(case[1]-10).." seconds after leaving joins: "..tostring(case[2]))
end

-- A departure is forgotten once the grace ends, whether or not the member returns.
do
    local pt,roster=tracker()
    roster(0,{"A","B"})
    roster(10,{"B"})
    roster(14,{"B"})
    check(pt.known.A==10,"a departure is kept inside the grace")
    roster(15,{"B"})
    check(pt.known.A==nil,"a departure is forgotten when the grace ends")
end

-- A shown alert and a cooldown bypass are forgotten after their own intervals (grace 5, bypass 30).
do
    local pt,roster=tracker()
    roster(0,{"A"})
    pt.shown({join=true,sighting={guid="A"}},0,true)
    roster(4,{"A"})
    check(pt.alerted.A==0 and pt.bypassed.A==0,"a recent alert and bypass are kept")
    roster(5,{"A"})
    check(pt.alerted.A==nil and pt.bypassed.A==0,"an alert is forgotten when the grace ends")
    roster(29,{"A"})
    check(pt.bypassed.A==0,"a bypass is kept inside its interval")
    roster(30,{"A"})
    check(pt.bypassed.A==nil,"a bypass is forgotten when its interval ends")
end

-- A read that loses ownership partway through the roster leaves the tracker untouched.
do
    local pt,roster=tracker()
    local calls=0
    roster(0,{"A","B"},nil,function() calls=calls+1; return calls<2 end)
    check(pt.due==true and pt.known==nil,"a roster read that lost ownership keeps its baseline pending")
    roster(0,{"A","B"})
    check(pt.due==false and pt.known and pt.known.A==false,"the next owned read sets the baseline")
end

-- A member whose identity is hidden is no baseline, even when its GUID would read.
do
    local pt,roster=tracker()
    roster(0,{"A","B"},2)
    check(pt.due==false and pt.known==nil,"a hidden identity defers the baseline")
    roster(0,{"A","B"})
    check(pt.known and pt.known.B==false,"the baseline is set once every identity reads")
end

-- A Personal add has no GUID: it drops only the added member's pending join, not another member's.
do
    local s=party()
    s:members()
    s:wait(2)
    assert(s.B.deferNewBlacklist(s:add(ally,allyGuid),s.A.store))
    -- The roster is read, but its event has not run yet.
    local event=s.event
    s.event=function() end
    s:members(ally,hostile)
    s.event=event
    assert(s.B.deferNewBlacklist(s:add(hostile),s.A.store))
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(2)
    local b=s.e.WhowhoBlacklistLiveBanner
    check(s.sounds()==1 and b:IsShown() and b.character:GetText()==ally and b.more:GetText()=="",
        "a GUID-less add keeps another member's join alert and drops its own")
end

-- A stale slot (member left) or a token now held by another player must not drop that member's join.
do
    local s=party()
    local zedGuid,caraGuid="Player-701-00000007","Player-701-00000009"
    local function roster(...)
        local list={...}
        s.e.GetNumSubgroupMembers=function() return #list end
        for i=1,4 do s.units["party"..i]=list[i] and {name=list[i][1],guid=list[i][2],faction="Horde"} or nil end
    end
    local zed,ari={"Zed Mage",zedGuid},{ally,allyGuid}
    roster()
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(2)
    assert(s.B.deferNewBlacklist(s:add(ally,allyGuid),s.A.store))
    roster(zed,ari)
    assert(s.B.deferNewBlacklist(s:add("Nowhere Man"),s.A.store))
    roster(ari)
    assert(s.B.deferNewBlacklist(s:add("Cara Dune"),s.A.store))
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(2)
    check(s.sounds()==1 and s.e.WhowhoBlacklistLiveBanner.character:GetText()==ally,
        "a member who left does not make a GUID-less add drop another member's join")

    -- A token now holding a different readable player (same name, other GUID) is not the pending member.
    local pt=s.e.WhowhoPreview.BlacklistParty.new({absenceGrace=5})
    local function keys(name) return {[s.e.WhowhoPreview.GuildBlacklistName.Key(name)]=true} end
    local function track() pt.track(0,function() return true end) end
    roster(ari)
    track()
    roster(ari,{"Cara Dune",caraGuid})
    track()
    check(pt.joins[caraGuid]==true,"setup: the new member has a pending join")
    roster(ari,{"Cara Dune","Player-701-00000010"})
    pt.forget(keys("Cara Dune"))
    check(pt.joins[caraGuid]==true,"a token held by a different GUID keeps the pending join")
    roster(ari,{"Cara Dune",caraGuid})
    pt.forget(keys("cara dune"))
    check(pt.joins[caraGuid]==nil,"the added name matches regardless of case")

    -- A token whose identity is momentarily hidden may be the added member: the join is dropped.
    local hiddenGuid="Player-701-00000011"
    roster(ari,{"Cara Dune",hiddenGuid})
    track()
    check(pt.joins[hiddenGuid]==true,"setup: the member has a pending join again")
    s.units.party2.restricted=true
    pt.forget(keys("Cara Dune"))
    check(pt.joins[hiddenGuid]==nil,"a hidden identity drops the pending join of an added name")
end

-- An import silences its players in one walk: identity reads do not grow with the players listed.
do
    local function run(players)
        local s=party()
        s:add(hostile,hostileGuid)
        s:members()
        s:wait(2)
        assert(s.B.deferNewBlacklists({},s.A.store))
        local event=s.event
        s.event=function() end
        s:members(ally,hostile)
        s.event=event
        local reader=s.e.WhowhoPreview.manual.unitReader
        local read,reads=reader.playerIdentity,0
        reader.playerIdentity=function(...) reads=reads+1; return read(...) end
        local records={{region=3,fullName=ally,membership="blacklist"}}
        for i=1,players-1 do records[#records+1]={region=3,fullName="Filler Number"..string.char(96+i%26+1)..math.floor(i/26),membership="blacklist"} end
        assert(s.B.deferNewBlacklists(records,s.A.store))
        reader.playerIdentity=read
        s:event("GROUP_ROSTER_UPDATE")
        s:wait(2)
        local b=s.e.WhowhoBlacklistLiveBanner
        check(s.sounds()==1 and b:IsShown() and b.character:GetText()==hostile,players.." players: the listed joiner is silent, the unlisted one alerts")
        return reads
    end
    local few,many=run(10),run(100)
    check(few==many and few>0 and few<=2,"identity reads stay the same for 10 and 100 players: "..few.." and "..many)
end

-- A listed record with a GUID drops that member's join and nobody else's.
do
    local s=party()
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    s:members()
    s:wait(2)
    local event=s.event
    s.event=function() end
    s:members(ally,hostile)
    s.event=event
    assert(s.B.deferNewBlacklists({{region=3,fullName="Other Name",guid=hostileGuid,membership="blacklist"}},s.A.store))
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(2)
    check(s.sounds()==0,"the member listed by GUID has no join alert: "..s.sounds())
end

print(("RESULT simulated Blacklist party joins %d checks passed"):format(T.count()))
