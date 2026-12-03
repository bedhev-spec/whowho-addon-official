-- Simulated widgets and native reads. Real game defaults and placement need client validation.
-- Banner and encounters: roster and raid joins, re-arm after loading.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh,shown=T.check,T.fresh,T.shown

do
    local _,s,e=fresh({achievementSoundEnabled=false})
    local count=1
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return count end
    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    s:add("Continuing Member","continuing")
    s:set("party1","Continuing Member","continuing")
    s:event("GROUP_ROSTER_UPDATE")
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and sounds==1,"the first roster sighting alerts")
    for _=1,3 do
        s:tick(31)
        s:event("PLAYER_LEAVING_WORLD")
        count=nil
        s:event("PLAYER_ENTERING_WORLD")
        s:tick(.25)
        count=1
        s:event("GROUP_ROSTER_UPDATE")
        check(not shown(live) and sounds==1,"loading and a late roster snapshot do not rearm the same member")
    end
    count=0
    s:set("party1",nil)
    s:event("GROUP_ROSTER_UPDATE")
    s:tick(6)
    count=1
    s:set("party1","Continuing Member","continuing")
    s:event("GROUP_ROSTER_UPDATE")
    check(shown(live) and sounds==2,"a confirmed departure past the grace period allows a real rejoin alert")
end

do
    local p,s,e,A=fresh({automaticNameplates=false})
    local rosterSize=1
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return rosterSize end
    s:add("Party Member","party")
    s:set("party1","Other Person","other")
    s:event("GROUP_ROSTER_UPDATE")
    check(not shown(e.WhowhoBlacklistLiveBanner),"an unlisted party member does not raise an alert")

    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    rosterSize=2
    s:set("party2","Party Member","party")
    s:event("GROUP_ROSTER_UPDATE")
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.character:GetText()=="Party Member" and sounds==1,
        "a blacklisted player joining an existing party raises an alert without a target or nameplate")
    s:set("target","Party Member","party",true)
    s:event("GROUP_ROSTER_UPDATE")
    check(sounds==1 and not shown(live.more),"targeting a roster sighting does not alert twice")

    rosterSize=1
    s:set("party2",nil)
    s:set("target",nil,nil,true)
    s:event("GROUP_ROSTER_UPDATE")
    s:tick(6)
    local history=e.WhowhoEncounterDB
    A.encounterLedger.init(history)
    local encounters=A.encounterLedger.groups(3,106)
    check(#encounters==1 and encounters[1].row.roster and encounters[1].row.target,
        "a combined roster and target encounter persists once")
end

do
    local p,s,e,A=fresh()
    local raidSize=0
    local instance
    e.IsInRaid=function() return raidSize>0 end
    e.GetNumSubgroupMembers=function() return 0 end
    e.GetNumGroupMembers=function() return raidSize end
    e.IsInInstance=function() return instance~=nil,instance end
    s:add("Raid Member","raid")
    s:add("Late Member","late")
    raidSize=2
    s:set("raid1","Own Player","own")
    s.units.raid1.self=true
    s:set("raid2","Raid Member","raid")
    s:event("GROUP_ROSTER_UPDATE")
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.character:GetText()=="Raid Member",
        "joining an outdoor raid with a blacklisted member raises an alert")
    s:tick(4)
    raidSize=3
    s:set("raid3","Late Member","late")
    s:event("GROUP_ROSTER_UPDATE")
    raidSize=2
    s:set("raid3",nil)
    s:event("GROUP_ROSTER_UPDATE")
    s:tick(6)
    check(not shown(live),"a roster-only queued alert is discarded when the member leaves")
    A.encounterLedger.init(e.WhowhoEncounterDB)
    local encounters=A.encounterLedger.groups(3,110)
    local found
    for _,encounter in ipairs(encounters) do
        local row=encounter.row
        if row.name=="Late Member" then found=row.roster and not row.target and not row.mouseover and not row.nameplate end
    end
    check(found,"a roster-only encounter survives reload as a roster sighting")
    for _,kind in ipairs({"party","raid"}) do
        instance=kind
        raidSize=3
        s:set("raid3","Late Member","late")
        local reads=s.reads()
        s:event("GROUP_ROSTER_UPDATE")
        check(not shown(live) and reads==s.reads(),kind.." instances suppress roster sighting reads and alerts")
    end
end

do
    local p,s,e=fresh()
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return 1 end
    s:add("Old Member","old")
    s:add("New Member","new")
    s:set("party1","Old Member","old")
    local name=e.GetUnitName
    e.GetUnitName=function(token)
        local previous=name(token)
        if token=="party1" then
            e.GetUnitName=name
            s:set("party1","New Member","new")
            s:event("GROUP_ROSTER_UPDATE")
        end
        return previous
    end
    s:event("GROUP_ROSTER_UPDATE")
    check(not shown(e.WhowhoBlacklistLiveBanner),"a roster update invalidates a stale in-flight sample")
    s:tick(.25)
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.character:GetText()=="New Member",
        "the next scan alerts only for the replacement member")
end

do
    local _,s,e=fresh()
    local rosterSize=1
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return rosterSize end
    s:add("Primary Member","main")
    s:add("Departing Member","departing")
    s:add("Staying Member","staying")
    s:set("party1","Primary Member","main")
    s:event("GROUP_ROSTER_UPDATE")
    local live=e.WhowhoBlacklistLiveBanner
    rosterSize=3
    s:set("party2","Staying Member","staying")
    s:set("party3","Departing Member","departing")
    s:event("GROUP_ROSTER_UPDATE")
    s:tick(.25)
    check(not live.more:IsShown(),"a roster overlap waits until the following frame to paint its count")
    rosterSize=2
    s:set("party3",nil)
    s:event("GROUP_ROSTER_UPDATE")
    s:tick(.18)
    check(live.more:IsShown() and live.more:GetText()=="+1 other nearby",
        "a member leaving before grouped paint is dropped while the remaining member counts")
end

for _,interruption in ipairs({"roster","visibility"}) do
    local _,s,e=fresh()
    local rosterSize=1
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return rosterSize end
    s:add("Primary Member","main")
    s:add("Departing Member","departing")
    s:set("party1","Primary Member","main")
    s:event("GROUP_ROSTER_UPDATE")
    local live=e.WhowhoBlacklistLiveBanner
    rosterSize=2
    s:set("party2","Departing Member","departing")
    s:event("GROUP_ROSTER_UPDATE")
    s:tick(.25)
    local setText=live.more.SetText
    live.more.SetText=function(self,text)
        setText(self,text)
        self.SetText=setText
        if interruption=="visibility" then
            e.UIParent:Hide()
        else
            rosterSize=1
            s:set("party2",nil)
            s:event("GROUP_ROSTER_UPDATE")
        end
    end
    if interruption=="visibility" then s.advance(1) end
    s:tick(.18)
    check(not shown(live),interruption.." changes during paint cancel the old count")
    if interruption=="visibility" then
        e.UIParent:Show()
        s:tick(.25)
    else
        rosterSize=2
        s:set("party2","Departing Member","departing")
        s:event("GROUP_ROSTER_UPDATE")
    end
    check(shown(live) and live.character:GetText()=="Departing Member",
        "a canceled grouped count does not consume the member's cooldown after "..interruption.." changes")
end

for _,unreadable in ipairs({false,true}) do
    local _,s,e=fresh()
    local rosterSize=1
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return rosterSize end
    s:add("Retry Member","retry")
    s:set("party1","Retry Member","retry")
    e.UnitClass=function() return "Mage","MAGE" end
    e.GetServerTime=function() return nil end
    s:event("GROUP_ROSTER_UPDATE")
    check(shown(e.WhowhoBlacklistLiveBanner),"a pending metadata retry still allows the alert")
    rosterSize=0
    if unreadable then rosterSize=nil end
    s:set("party1",nil)
    s:event("GROUP_ROSTER_UPDATE")
    for _=1,60 do s:tick(.25) end
    check(not s.observer:GetScript("OnUpdate"),"a departed or unreadable roster slot cannot retain a metadata retry")
end

do
    local _,s,e=fresh()
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return 1 end
    s:add("Late Member","late")
    s:event("GROUP_ROSTER_UPDATE")
    s:tick(.25)
    s:set("party1","Late Member","late")
    s:tick(.25)
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.character:GetText()=="Late Member",
        "the roster scan finds a late unit token without another group event")
end

do
    local _,s,e=fresh()
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return 1 end
    s:add("Late Member","late")
    s:event("GROUP_ROSTER_UPDATE")
    for _=1,6 do s:tick(.25) end
    local reads=s.reads()
    s:set("party1","Late Member","late")
    s:tick(3)
    check(shown(e.WhowhoBlacklistLiveBanner) and s.reads()>reads,
        "an empty slot inside the group count stays under the retry")
    e.GetNumSubgroupMembers=function() return 0 end
    s:set("party1",nil)
    s:event("GROUP_ROSTER_UPDATE")
    for _=1,40 do s:tick(.25) end
    check(not s.observer:GetScript("OnUpdate"),"polling stops once the group has no unresolved slot")
end

for _,loading in ipairs({false,true}) do
    local _,s,e=fresh()
    local rosterSize=1
    local kind
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return rosterSize end
    e.IsInInstance=function() return kind~=nil,kind end
    s:add("Continuing Member","continuing")
    s:add("Outdoor Member","outdoor")
    s:set("party1","Continuing Member","continuing")
    s:event("GROUP_ROSTER_UPDATE")
    kind="party"
    if loading then
        s:event("PLAYER_LEAVING_WORLD")
        s:event("PLAYER_ENTERING_WORLD")
    else
        s:event("ZONE_CHANGED_NEW_AREA")
    end
    s.advance(40)
    if loading then s:event("PLAYER_LEAVING_WORLD") end
    kind=nil
    rosterSize=2
    s:set("party2","Outdoor Member","outdoor")
    s:event("GROUP_ROSTER_UPDATE")
    s:event("PLAYER_ENTERING_WORLD")
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.character:GetText()=="Outdoor Member",
        "the first outdoor roster event alerts for the new member and keeps the continuing member quiet")
end

do
    local p,s,e=fresh()
    s:add("First Person","first")
    s:add("Second Person","second")
    s:set("target","First Person","first",true)
    s:set("mouseover","Second Person","second",true)
    local live=e.WhowhoBlacklistLiveBanner
    local hooks=0
    local setText=live.more.SetText
    live.more.SetText=function(self,text)
        setText(self,text)
        hooks=hooks+1
        self.SetText=setText
        s:event("PLAYER_LEAVING_WORLD")
    end
    s:tick(.25)
    check(hooks==0 and live.transition and live:IsShown(),
        "staging a count never calls widget hooks while it owns the eligible queue")
    s:tick(.18)
    check(hooks==1 and not live:IsShown() and not live.more:IsShown()
        and not live.transition and live.content:GetScale()==1.1,
        "leaving the world from a count text hook stops the old paint immediately")
end

print("RESULT blacklist-banner and encounters simulated "..T.count().." passed; no client capability established")
