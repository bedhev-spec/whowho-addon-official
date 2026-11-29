-- Simulated widgets and native reads. Real game defaults and placement need client validation.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,message)
    assert(value,message)
    count=count+1
end
local function visibleField(parent,match)
    for _,child in ipairs(parent.children or {}) do
        if child.kind=="FontString" and child:IsVisible() and match(child:GetText()) then return child end
        local result=visibleField(child,match)
        if result then return result end
    end
end

local function checkTabs(p,pane,captions,selected)
    local right=0
    for i,caption in ipairs(captions) do
        local field=assert(visibleField(pane,function(text) return text==caption end))
        local button=field:GetParent()
        local point,anchor,relative=field:GetPoint()
        local _,left=button:GetPoint()
        local weight=i==selected and "SemiBold" or "Regular"
        check(point=="CENTER" and anchor==button and relative=="CENTER" and not field:GetPoint(2)
            and field:GetWidth()==0 and field:GetHeight()==0 and field.SetWordWrapArgs[1]==false,
            caption.." uses a natural single-line label without a box that can clip its glyphs")
        check(button:GetWidth()>=math.ceil(field:GetUnboundedStringWidth())+16 and left>=right
            and left+button:GetWidth()<=pane:GetWidth()-24
            and field:GetFont()==p.media.."NotoSans-"..weight..".ttf"
            and button.underline:IsShown()==(i==selected),caption.." fits and reflects tab selection")
        right=left+button:GetWidth()
    end
end

local function upvalue(fn,key)
    for i=1,debug.getinfo(fn,"u").nups do
        local name,value=debug.getupvalue(fn,i)
        if name==key then return value end
    end
    error("missing upvalue: "..key)
end

local function fresh(preferences, unsupportedEvent, history, addressBook)
    local config={region=3,time=100,db=addressBook}
    local p,s,e=H.fresh(root,preferences,{484,800},config)
    e.WhowhoEncounterDB=history
    e.date=os.date
    local units, reads, combat={},0,false
    s.units=units
    s.region=function(value) config.region=value end
    s.combat=function(value) combat=value end
    s.reads=function() return reads end
    s.advance=function(elapsed) config.time=config.time+elapsed end
    e.GetTime=function() return config.time end
    e.GetServerTime=function() return math.floor(config.time) end
    e.InCombatLockdown=function() return combat end
    e.C_Timer={NewTimer=function() return {Cancel=function() end} end}
    e.UnitExists=function(unit) return units[unit]~=nil end
    e.UnitIsPlayer=function(unit) return units[unit] and units[unit].player~=false end
    e.UnitIsUnit=function(unit) return unit=="player" or units[unit] and units[unit].self==true or false end
    e.C_Secrets.ShouldUnitIdentityBeSecret=function(unit) return units[unit] and units[unit].restricted==true or false end
    e.GetUnitName=function(unit) reads=reads+1; return units[unit].name end
    e.UnitGUID=function(unit) reads=reads+1; return units[unit].guid end
    e.UnitClass=function() return nil end
    if unsupportedEvent then
        local create=e.CreateFrame
        e.CreateFrame=function(kind,name,parent,template)
            local frame=create(kind,name,parent,template)
            if kind=="Frame" and (not name and parent==e.UIParent or name=="WhowhoBlacklistLiveBanner") then
                local register=frame.RegisterEvent
                frame.RegisterEvent=function(self,event)
                    if event==unsupportedEvent then return false end
                    return register(self,event)
                end
            end
            return frame
        end
    end
    s:event("ADDON_LOADED","WhoWho")
    local A=p.manual
    s.observer=nil
    for _,frame in ipairs(s.nodes) do
        if frame.events.PLAYER_LEAVING_WORLD and frame.parent==e.UIParent then s.observer=frame end
    end
    function s:tick(elapsed)
        config.time=config.time+elapsed
        local fn=self.observer and self.observer:IsVisible() and self.observer:GetScript("OnUpdate")
        if fn then fn(self.observer,elapsed) end
    end
    function s:set(token,name,guid,event)
        units[token]=name and {name=name,guid=guid} or nil
        if event then self:event(token=="target" and "PLAYER_TARGET_CHANGED" or "UPDATE_MOUSEOVER_UNIT") end
    end
    function s:add(name,guid,reasons,section,region)
        local record=assert(A.store.add({
            region=region or 3,fullName=name,guid=guid,identityState="resolved",
            membership=section or "blacklist",reasonIds=reasons or {"other"},note="Private example"
        },100))
        A.refresh()
        return record
    end
    return p,s,e,A
end

local function shown(frame) return frame and frame:IsShown() end
do
    local _,s,e=fresh()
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

local function known(A, record)
    local current=A.store.get(record.id)
    return current and current.lastKnown or {}
end
local function knownClass(A, record)
    local class=known(A,record).class
    return class and class.value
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
    check(live.more:IsShown() and live.more:GetText()=="+1 more",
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
        and not live.transition and live.content:GetScale()==1,
        "leaving the world from a count text hook stops the old paint immediately")
end

do
    local p,s,e=fresh({bannerOpacity=100,bannerPosition={x=50,y=-100}})
    local B=p.BlacklistBanner
    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    B.toggleTest()
    local frame=e.WhowhoBlacklistTestBanner
    local _,_,_,x,y=frame:GetPoint()
    local update=frame:GetScript("OnUpdate")
    update(frame,1.99)
    check(frame.character:GetText()=="Veyra Ashfall" and not frame.more:IsShown() and frame.content:GetScale()==1,
        "the test starts with the original single-player sample")
    update(frame,.19)
    local _,_,_,groupX,groupY=frame:GetPoint()
    check(frame.more:IsShown() and frame.more:GetText()=="+1 more" and frame.more.SetAlphaArgs[1]>.45
        and frame.more.SetAlphaArgs[1]<.55 and math.abs(frame.content:GetScale()-1.10)<.0001
        and frame:GetScale()==1 and x==50 and y==-100 and x==groupX and y==groupY,
        "the count fades in as the banner reaches a 10% pulse centered on its saved anchor")
    check(frame.character:GetText()=="Veyra Ashfall" and frame.reasons:GetText()=="Griefing · Ninja looting"
        and not frame.content.SetAlphaArgs and frame.SetAlphaArgs[1]==1,
        "the primary name and reasons remain fully readable while the count appears")
    update(frame,.19)
    check(frame.content:GetScale()==1 and frame.more.SetAlphaArgs[1]==1 and sounds==1,
        "the test group settles at full opacity without a second cue")
    B.hideTest()
    update(frame,1)
    check(not frame:IsShown() and not frame.transition and frame.content:GetScale()==1,
        "a stale test timer cannot animate after dismissal")
    B.toggleTest()
    local reopen=frame:GetScript("OnUpdate")
    reopen(frame,2.06)
    B.hideTest()
    reopen(frame,.18)
    check(not frame.more:IsVisible() and frame.content:GetScale()==1 and not frame.transition,
        "dismissing mid-transition cancels the pulse and count reveal")
    B.toggleTest()
    check(frame:IsShown() and not frame.more:IsShown() and sounds==3,
        "each new test starts with the same single-player sample and cue")
end

do
    local p,s,e=fresh()
    local B=p.BlacklistBanner
    B.toggleTest()
    local frame=e.WhowhoBlacklistTestBanner
    local update=frame:GetScript("OnUpdate")
    update(frame,2.18)
    local change=frame.transition
    local age=change.age
    e.UIParent:SetSize(312,800)
    B.resize()
    local _,_,_,resizedX=frame:GetPoint()
    check(resizedX==0 and frame:GetWidth()==296 and math.abs(frame.content:GetWidth()*frame.content:GetScale()-312)<.0001
        and frame.transition==change,"resizing clamps the active pulse against the new viewport immediately")
    e.UIParent:SetSize(484,800)
    B.resize()
    frame.GetCenter=function() return 440,540 end
    e.UIParent.GetCenter=function() return 242,400 end
    s:fire(frame,"OnDragStart")
    update(frame,1)
    check(frame.moving and frame.content:GetScale()==1 and frame.transition==change and change.age==age,
        "dragging restores full-size bounds and pauses the active pulse")
    s:fire(frame,"OnDragStop")
    update(frame,0)
    local _,_,_,x,y=frame:GetPoint()
    local scale=frame.content:GetScale()
    check(p.db.bannerPosition.x==198 and p.db.bannerPosition.y==140 and x==79 and y==140
        and frame:GetWidth()==310 and scale>1 and scale<1.10
        and math.abs(x+frame.content:GetWidth()*scale/2-e.UIParent:GetWidth()/2)<.0001,
        "a near-edge drag keeps the saved position and caps the resumed pulse at the viewport")
    update(frame,.09)
    check(frame.content:GetScale()>1 and frame.content:GetScale()<scale,
        "the constrained pulse eases away from its reduced peak")
    update(frame,.10)
    check(frame.content:GetScale()==1 and not frame.transition,"the constrained pulse settles at the original scale")
    B.hideTest()
    B.toggleTest()
    update=frame:GetScript("OnUpdate")
    update(frame,2.18)
    local setHeight=frame.content.SetHeight
    frame.content.SetHeight=function(self,height)
        setHeight(self,height)
        self.SetHeight=setHeight
        B.hideTest()
    end
    B.resize()
    update(frame,.1)
    check(not frame:IsShown() and not frame.transition and frame.content:GetScale()==1,
        "a banner hidden during resize cannot reapply its old pulse")
end

do
    local p,s,e,A=fresh()
    local first=s:add("First Person","first",{"griefing"})
    local second=s:add("Second Person","second",{"ninja_looting"})
    local third=s:add("Third Person","third")
    local fourth=s:add("Fourth Person","fourth")
    local fifth=s:add("Fifth Person","fifth")
    local sounds,control=0,true
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    e.IsControlKeyDown=function() return control end
    s:set("target",first.fullName,first.guid,true)
    local live=e.WhowhoBlacklistLiveBanner
    s:set("mouseover",first.fullName,first.guid,true)
    s:tick(.25)
    check(not live.transition and not live.more:IsShown() and sounds==1,
        "a duplicate live identity across two sources never enters a transition")

    s:set("mouseover",second.fullName,second.guid,true)
    s:tick(.25)
    check(live.transition and not live.more:IsShown() and sounds==1,
        "a verified overlap stages one silent live transition")
    s:routePointer({live},"OnMouseDown","LeftButton")
    s:tick(.18)
    check(live.character:GetText()==first.fullName and live.reasons:GetText()=="Griefing" and live.more:GetText()=="+1 more"
        and live.more.SetAlphaArgs[1]>.45 and live.more.SetAlphaArgs[1]<.55 and not live.content.SetAlphaArgs
        and math.abs(live.content:GetScale()-1.10)<.0001 and live:GetScale()==1,
        "the live 10% pulse and count fade keep primary text fully readable")
    s:tick(.19)
    check(live.content:GetScale()==1 and live.more.SetAlphaArgs[1]==1 and not live.transition,
        "live motion settles without repeating")

    local episodes=A.encounterLedger.snapshot(3,101).Now
    local displayed={}
    for _,episode in ipairs(episodes) do displayed[episode.playerId]=episode end
    local selected={}
    p.Shell.OpenEncounter=function(encounter,owns)
        assert(owns())
        selected[#selected+1]=encounter.id
    end
    s:routePointer({live},"OnMouseUp","LeftButton")
    check(#selected==1 and selected[1]==displayed[first.id].id and displayed[second.id],
        "the existing Ctrl-click still opens the primary while the additional player has an independent encounter")
    control=false
    s:event("MODIFIER_STATE_CHANGED","LCTRL",0)
    s:routePointer({live},"OnMouseDown","LeftButton")
    s:routePointer({live},"OnMouseUp","LeftButton")
    check(#selected==1 and live.EnableMouseArgs[1]==true,
        "a grouped banner click without Ctrl opens nothing")

    s:set("mouseover",third.fullName,third.guid,true)
    s:tick(.25)
    s:tick(.36)
    check(live.more:GetText()=="+2 more" and live.character:GetText()==first.fullName
        and live.reasons:GetText()=="Griefing" and sounds==1 and not live.transition,
        "another qualifying distinct sighting increments the count without showing its name or reason")
    s:set("mouseover",third.fullName,third.guid,true)
    s:tick(2)
    check(live.more:GetText()=="+2 more" and sounds==1 and not live.transition,
        "repeated detection cannot increment the live count or replay motion")
    s:set("mouseover",fourth.fullName,fourth.guid,true)
    s:tick(.25)
    s:tick(.36)
    check(live.more:GetText()=="+3 more" and sounds==1,
        "a match spotted past three seconds still joins while the banner is fully visible")
    s:tick(8.5)
    s:set("mouseover",fifth.fullName,fifth.guid,true)
    s:tick(.25)
    check(live:IsShown() and not live.more:IsShown() and live.character:GetText()==fifth.fullName and sounds==2,
        "a later sighting uses the normal queued alert after the banner has faded")
end

do
    local _,s,e=fresh()
    s:add("First Person","first")
    s:add("Second Person","second")
    s:add("Third Person","third")
    s:set("target","First Person","first",true)
    s:set("mouseover","Second Person","second",true)
    s:tick(.25)
    s:tick(.06)
    local live=e.WhowhoBlacklistLiveBanner
    local pulse=live.transition
    local firstAlpha=live.more.SetAlphaArgs[1]
    check(live.more:GetText()=="+1 more" and pulse and firstAlpha>0 and firstAlpha<.2,
        "the original count has begun one pulse")
    s:set("mouseover","Third Person","third",true)
    s:tick(.25)
    check(live.more:GetText()=="+2 more" and live.transition==pulse and live.more.SetAlphaArgs[1]>.9,
        "a new arrival retargets the visible count and continues the same easing")
    s:tick(.06)
    check(live.more:GetText()=="+2 more" and not live.transition and live.content:GetScale()==1,
        "the existing pulse settles with the newest count")
end

for _,interruption in ipairs({"new-target","test","instance","render-reentry","alpha-reentry"}) do
    local p,s,e=fresh()
    local B=p.BlacklistBanner
    s:add("First Person","first")
    s:add("Second Person","second")
    s:set("target","First Person","first",true)
    s:set("mouseover","Second Person","second",true)
    local live=e.WhowhoBlacklistLiveBanner
    local addLive=B.addLive
    if interruption=="new-target" then
        B.addLive=function(...)
            B.addLive=addLive
            s:set("target",nil,nil,true)
            s:set("mouseover",nil,nil,true)
            return addLive(...)
        end
        s:tick(.25)
        s:tick(.4)
        check(live:IsShown() and not live.more:IsShown() and not live.transition,
            "a reentrant target replacement cannot commit a stale group")
        s:tick(8)
        check(live:IsShown() and live.character:GetText()=="Second Person",
            "the second sighting remains queued after a rejected group")
    else
        s:tick(.25)
        s:tick(.06)
        assert(live.transition)
        if interruption=="test" then B.toggleTest()
        elseif interruption=="alpha-reentry" then
            local setAlpha=live.more.SetAlpha
            live.more.SetAlpha=function(self,alpha)
                setAlpha(self,alpha)
                self.SetAlpha=setAlpha
                B.toggleTest()
            end
        elseif interruption=="render-reentry" then
            local getWidth=e.UIParent.GetWidth
            e.UIParent.GetWidth=function(self)
                self.GetWidth=getWidth
                B.toggleTest()
                return getWidth(self)
            end
        else
            e.IsInInstance=function() return true,"party" end
            s:event("ZONE_CHANGED_NEW_AREA")
        end
        s:tick(.1)
        check(not live:IsShown() and not live.more:IsVisible() and not live.transition and live.content:GetScale()==1,
            "a live motion cancelled by "..interruption.." cannot swap or pulse later")
    end
end

do
    local p,s,e=fresh({scale=.9,skipDeleteConfirmation=true,alertSoundEnabled=false})
    local calls={}
    e.C_Sound={PlaySoundWithOptions=function(options)
        local test=e.WhowhoBlacklistTestBanner
        calls[#calls+1]={options=options,visible=test and test:IsVisible()}
        if #calls==1 then return false end
    end}
    check(type(p.version)=="string"
        and os.getenv("WHOWHO_PREVIEW_TOC"):match("## Version:%s*(%S+)")==p.version,
        "runtime and installed TOC identify the same version")
    p.Toggle()
    local S=p.Shell
    S.nav.settings:Click()
    check(S.testSoundButton.label:GetText()=="Test sound" and not S.liveSoundToggle.checked
        and S.volumeLabel:GetText()=="100%","upgrading preserves a saved sound-off preference")
    check(#calls==0,"opening Settings is silent")
    S.testBannerButton:Click(); S.testBannerButton:Click()
    check(#calls==0,"the test banner respects the saved sound-off preference")
    S.testSoundButton:Click()
    local options=calls[1] and calls[1].options
    check(#calls==1 and options.soundKitID==416 and options.forceNoDuplicates==true
        and options.uiSoundSubType==nil and options.volumeOverride==1.2,
        "explicit preview works with live sound off and sends the 120% cap once without retry")
    S.volumeSlider:SetValue(25)
    check(#calls==1 and S.volumeLabel:GetText()=="25%","volume changes update the percentage silently")
    S.testSoundButton:Click()
    check(#calls==2 and calls[2].options.volumeOverride==.30,"25% auditions at 30% of native volume")
    S.volumeSlider:SetValue(75)
    S.liveSoundToggle:Click()
    check(S.liveSoundToggle.checked and #calls==2,"enabling live sound is silent")
    local reloaded=fresh(p.db)
    check(reloaded.db.alertSoundEnabled and reloaded.db.alertSoundVolume==75 and reloaded.db.skipDeleteConfirmation,
        "volume and enabled state survive reload with existing preferences")
    S.testBannerButton:Click()
    check(#calls==3 and calls[3].visible and calls[3].options.volumeOverride==.90,
        "showing the test banner plays once at the current volume after it becomes visible")
    local banner=e.WhowhoBlacklistTestBanner
    p.BlacklistBanner.resize()
    s:fire(banner,"OnDragStart"); s:fire(banner,"OnDragStop")
    s:fire(banner,"OnUpdate",8.25)
    S.testBannerButton:Click()
    check(#calls==3 and not shown(banner),"resizing, dragging, fading and hiding the test banner are silent")
    S.volumeSlider:SetValue(50); S.testBannerButton:Click()
    check(#calls==4 and calls[4].options.volumeOverride==.60,"reopening the test banner uses the new volume")
    s:fire(banner,"OnUpdate",8.5)
    S.volumeSlider:SetValue(0); S.testSoundButton:Click(); S.testBannerButton:Click()
    check(#calls==4 and shown(banner),"0% silences both auditions and visible test banners")
    S.testBannerButton:Click()
    S.volumeSlider:SetValue(75)
    S.liveSoundToggle:Click()
    reloaded=fresh(p.db)
    check(not S.liveSoundToggle.checked and not reloaded.db.alertSoundEnabled and reloaded.db.alertSoundVolume==75
        and #calls==4 and s.forbiddenCalls==0,"muting is silent and retains volume through reload")
    local new=fresh()
    local unset=fresh({scale=.9})
    local low=fresh({alertSoundVolume=-20,alertSoundEnabled="yes"})
    local high=fresh({alertSoundVolume=140})
    local malformed=fresh({alertSoundVolume="75"})
    local nonfinite=fresh({alertSoundVolume=math.huge})
    check(new.db.alertSoundEnabled and new.db.alertSoundVolume==100
        and unset.db.alertSoundEnabled and unset.db.alertSoundVolume==100,
        "new and unset preferences enable banner sound at 100%")
    check(low.db.alertSoundVolume==0 and not low.db.alertSoundEnabled and high.db.alertSoundVolume==100,
        "finite saved volumes clamp and malformed enabled settings fail closed")
    check(malformed.db.alertSoundVolume==0 and nonfinite.db.alertSoundVolume==0,
        "malformed explicit volumes fail closed")
end

do
    local p,s,e=fresh({alertSoundVolume=40})
    local calls={}
    e.C_Sound={PlaySoundWithOptions=function(options)
        local live=e.WhowhoBlacklistLiveBanner
        calls[#calls+1]={name=live.character:GetText(),visible=shown(live),volume=options.volumeOverride}
        s:event("PLAYER_TARGET_CHANGED")
    end}
    s:add("First Person","one")
    s:add("Second Person","two")
    s:set("target","First Person","one",true)
    check(#calls==1 and calls[1].name=="First Person" and calls[1].visible and calls[1].volume==.48,
        "default-on live sound follows a committed visible banner once when playback reenters the observer")
    s:set("mouseover","Second Person","two",true)
    check(#calls==1,"a queued banner is silent")
    s:tick(8.5)
    check(#calls==2 and calls[2].name=="Second Person","the queued banner plays only when its own display commits")
    s:set("target",nil,nil,true)
    s:set("mouseover",nil,nil,true)
    s:tick(8.5)
    s:set("target","First Person","one",true)
    check(#calls==2 and not shown(e.WhowhoBlacklistLiveBanner),"a new episode during cooldown remains silent")
    s:set("target",nil,nil,true)
    s:tick(31)
    p.manual.alertSound.setEnabled(false)
    s:set("target","First Person","one",true)
    check(#calls==2 and shown(e.WhowhoBlacklistLiveBanner),"muting leaves eligible banners visible")
    check(s.forbiddenCalls==0,"manual alert sound leaves global settings and alternate sound routes untouched")
end

for _,case in ipairs({"hidden-parent","hidden-during-show","expired"}) do
    local p,s,e=fresh()
    local calls=0
    e.C_Sound={PlaySoundWithOptions=function(options)
        local live=e.WhowhoBlacklistLiveBanner
        assert(live:IsVisible() and live.character:GetText()=="First Person" and options.volumeOverride==1.2)
        calls=calls+1
    end}
    local B=p.BlacklistBanner
    if case=="hidden-during-show" then
        local show=B.showLive
        B.showLive=function(...)
            local ownsAppearance=show(...)
            B.showLive=show
            e.UIParent:Hide()
            return ownsAppearance
        end
    else
        e.UIParent:Hide()
    end
    s:add("First Person","first")
    s:set("target","First Person","first",true)
    check(calls==0 and not shown(e.WhowhoBlacklistLiveBanner),
        "a live alert never commits a child hidden by its ancestor: "..case)
    local reads=s.reads()
    s:tick(case=="expired" and 13 or 2)
    check(s.reads()==reads,"a hidden observer does not poll: "..case)
    e.UIParent:Show()
    check(calls==0 and not shown(e.WhowhoBlacklistLiveBanner),"restoring the UI does not uncover a stale paint: "..case)
    s:tick(.25)
    local live=e.WhowhoBlacklistLiveBanner
    check(calls==1 and live:IsVisible(),"a current sighting plays once when it visibly appears: "..case)
    s:tick(.25)
    check(calls==1,"subsequent visible updates do not repeat the cue: "..case)
end

for _,case in ipairs({"world","region","store","visible","hidden-parent","replaced","fade","test","instance","muted","zero","restricted","error","missing"}) do
    local p,s,e,A=fresh({alertSoundEnabled=true})
    local calls,lookups=0,0
    local function play()
        calls=calls+1
        if case=="error" then error("simulated sound failure") end
    end
    e.C_Sound=setmetatable({}, {__index=function()
        lookups=lookups+1
        if case=="world" then s:event("PLAYER_LEAVING_WORLD")
        elseif case=="region" then s.region(4)
        elseif case=="store" then A.store={}
        elseif case=="visible" then p.BlacklistBanner.hideLive()
        elseif case=="hidden-parent" then e.UIParent:Hide()
        elseif case=="replaced" then p.BlacklistBanner.showLive("Replacement Name","Other")
        elseif case=="fade" then p.BlacklistBanner.fade(.5)
        elseif case=="test" then p.BlacklistBanner.toggleTest()
        elseif case=="instance" then e.IsInInstance=function() return true,"raid" end
        elseif case=="muted" then A.alertSound.setEnabled(false)
        elseif case=="zero" then A.alertSound.setVolume(0)
        elseif case=="restricted" then return s.secret
        elseif case=="missing" then return nil end
        return play
    end})
    s:add("First Person","one")
    s:set("target","First Person","one",true)
    check(lookups==1 and calls==(case=="error" and 1 or 0),"sound lookup fails closed or makes one safe attempt: "..case)
end

for _,case in ipairs({"hidden","hidden-parent","replaced","fade","muted","zero","protected-table","restricted","owner-error","error","missing"}) do
    local p,s,e,A=fresh()
    local calls, lookups=0,0
    local B=p.BlacklistBanner
    local api=setmetatable({}, {__index=function()
        lookups=lookups+1
        local banner=e.WhowhoBlacklistTestBanner
        if case=="hidden" then B.hideTest()
        elseif case=="hidden-parent" then e.UIParent:Hide()
        elseif case=="replaced" then B.hideTest(); B.toggleTest()
        elseif case=="fade" then s:fire(banner,"OnUpdate",8.25)
        elseif case=="muted" then A.alertSound.setEnabled(false)
        elseif case=="zero" then A.alertSound.setVolume(0)
        elseif case=="restricted" then return s.secret
        elseif case=="missing" then return nil
        elseif case=="owner-error" and lookups==1 then
            local getScript=banner.GetScript
            banner.GetScript=function(self)
                self.GetScript=getScript
                error("simulated appearance check failure")
            end
        end
        return function()
            calls=calls+1
            if case=="error" then error("simulated sound failure") end
        end
    end})
    e.C_Sound=api
    local protectedChecks=0
    e.issecrettable=function(value)
        if case=="protected-table" and value==api then protectedChecks=protectedChecks+1; return true end
        return false
    end
    B.toggleTest()
    check(calls==(case=="error" and 1 or 0)
        and (case~="protected-table" or protectedChecks==1 and lookups==0),
        "test banner sound fails closed or attempts playback once: "..case)
    if case=="error" or case=="owner-error" then
        B.hideTest(); B.toggleTest()
        check(calls==(case=="error" and 2 or 1),"a failed sound attempt leaves the next appearance able to play: "..case)
    end
end

do
    local p,s,e,A=fresh()
    local player=s:add("Original Name",nil)
    local ledger=A.encounterLedger
    local function record(id,region,name,guid)
        A.region=region
        local observation=assert(ledger.start({id=id,name=name,guid=guid},region,99))
        ledger.observe(observation,true,false,0,"Elsewhere")
        ledger.stop(observation,0)
        A.region=3
    end
    record(player.id,4,player.fullName,"other-region")
    record(player.id,3,"Another Name","other-name")
    record(player.id+10,3,player.fullName,"other-record")
    e.GetRealZoneText=function() return "Durotar" end
    e.UnitClass=function(token)
        return s.units[token].guid=="first" and "Mage" or "Priest",
            s.units[token].guid=="first" and "MAGE" or "PRIEST"
    end
    s:set("target",player.fullName,"first",true)
    local live=e.WhowhoBlacklistLiveBanner
    local original=ledger.snapshot(3,100).Now[1]
    check(shown(live) and original.guid=="first" and knownClass(p.manual,player)=="MAGE",
        "encounters with another record ID, region or exact name leave the name fallback available")
    s:set("mouseover",player.fullName,"replacement",true)
    check(shown(live) and ledger.snapshot(3,100).Now[1]==original and not original.mouseover,
        "a conflicting mouseover cannot displace an exact active target")
    s:set("target",nil,nil,true)
    s:set("mouseover",nil,nil,true)
    s:tick(31)
    s:set("target",player.fullName,"replacement",true)
    local current=ledger.snapshot(3,131).Now
    local _,zone=ledger.latestBlacklistObservation(player)
    check(not shown(live) and #current==3 and current[1]==original and zone=="Durotar"
        and knownClass(p.manual,player)=="MAGE",
        "a different GUID cannot inherit the alert, observation or class after the original episode ends")

    local _,rs,re,RA=fresh(nil,nil,e.WhowhoEncounterDB,A.store.export())
    local rledger=RA.encounterLedger
    rs:set("target",player.fullName,"replacement",true)
    check(not shown(re.WhowhoBlacklistLiveBanner) and rledger.blacklistRecord(original).id==player.id,
        "retained exact GUID ownership survives reload")
    assert(RA.delete(RA.records[1]))
    local replacement=rs:add(player.fullName,nil)
    check(replacement.id~=player.id and not rledger.blacklistRecord(original)
        and not rledger.latestBlacklistObservation(replacement),"re-adding creates an independent record with no inherited history")
    rs:set("target",nil,nil,true)
    rs:set("target",replacement.fullName,"replacement",true)
    check(shown(re.WhowhoBlacklistLiveBanner),"the new record can match its own verified character")
end

do
    local _,s,e,A=fresh()
    local player=s:add("Legacy Name",nil)
    local ledger=A.encounterLedger
    local legacy={}
    for i,guid in ipairs({"first","replacement"}) do
        local id=assert(ledger.start({id=player.id,name=player.fullName,guid=guid},3,97+i))
        ledger.observe(id,true,false,0,"Durotar")
        ledger.stop(id,0)
        legacy[i]=e.WhowhoEncounterDB.regions[3][1]
    end
    for _,row in ipairs(legacy) do
        s:set("target",player.fullName,row.guid,true)
        check(not shown(e.WhowhoBlacklistLiveBanner) and not ledger.blacklistRecord(row),
            "conflicting legacy GUIDs leave both historical rows without automatic membership links")
    end
    check(#ledger.groups(3,100)==2 and not ledger.latestBlacklistObservation(player),
        "legacy conflicts preserve the history and suppress ambiguous Blacklist Last seen")
end

do
    local _,s,e,A=fresh()
    local player=s:add("Retained Name",nil)
    local ledger=A.encounterLedger
    local id=assert(ledger.start({id=player.id,name=player.fullName,guid="old"},3,100))
    ledger.observe(id,true,false,0,"Durotar")
    ledger.stop(id,0)
    s.advance(30*86400-1)
    s:set("target",player.fullName,"new",true)
    check(not shown(e.WhowhoBlacklistLiveBanner),"known GUID evidence still applies before the age cutoff")
    local serverTime=e.GetServerTime
    e.GetServerTime=function() return nil end
    s.advance(1)
    s:event("PLAYER_TARGET_CHANGED")
    check(not shown(e.WhowhoBlacklistLiveBanner),"unreadable time keeps the retained GUID evidence in force")
    e.GetServerTime=serverTime
    check(not ledger.latestBlacklistObservation(player) and #e.WhowhoEncounterDB.regions[3]==1,
        "expired observation evidence is ignored before physically trimming its row")
    s:event("PLAYER_TARGET_CHANGED")
    check(shown(e.WhowhoBlacklistLiveBanner) and #e.WhowhoEncounterDB.regions[3]==1,
        "matching uses the retention cutoff without depending on the ledger pane")
end

do
    local p,s,e=fresh()
    s:add("First Person","first")
    p.BlacklistBanner.toggleTest()
    s:set("target","First Person","first",true)
    s:tick(13)
    p.BlacklistBanner.toggleTest()
    s:tick(.25)
    check(shown(e.WhowhoBlacklistLiveBanner) and e.WhowhoBlacklistLiveBanner.character:GetText()=="First Person",
        "test closure retries an expired pending sighting when its observed target remains readable")
end

do
    local p,s,e=fresh()
    s:add("First Person","first")
    p.BlacklistBanner.toggleTest()
    s:set("target","First Person","first",true)
    s:set("target",nil,nil,true)
    s:tick(13)
    p.BlacklistBanner.toggleTest()
    s:tick(.25)
    check(not shown(e.WhowhoBlacklistLiveBanner),"test closure does not replay an expired cleared target")
end

do
    local p,s,e,A=fresh()
    s:add("First Person","first")
    s:add("Second Person","second")
    s:set("target","First Person","first",true)
    s:set("mouseover","Second Person","second",true)
    s.units.mouseover.restricted=true
    s:event("UPDATE_MOUSEOVER_UNIT")
    s:tick(8.5)
    check(not shown(e.WhowhoBlacklistLiveBanner),"restricted queued identity is discarded")
    s.units.mouseover.restricted=false
    s:event("UPDATE_MOUSEOVER_UNIT")
    check(shown(e.WhowhoBlacklistLiveBanner) and e.WhowhoBlacklistLiveBanner.character:GetText()=="Second Person",
        "fresh readable evidence can enqueue a previously discarded episode")
end

do
    local p,s,e,A=fresh()
    s:add("First Person","first")
    s:add("Second Person","second")
    s:set("target","First Person","first",true)
    s:set("mouseover","Second Person","second",true)
    s:set("mouseover",nil,nil,true)
    local replacement={}
    for key,value in pairs(A.store) do replacement[key]=value end
    A.store=replacement
    s:tick(8.5)
    check(shown(e.WhowhoBlacklistLiveBanner) and e.WhowhoBlacklistLiveBanner.character:GetText()=="Second Person",
        "replacing the store preserves an unchanged exact queued sighting")
end

do
    local p,s,e=fresh()
    s:add("First Person","first")
    e.GetTime=function() return nil end
    p.BlacklistBanner.toggleTest()
    s:set("target","First Person","first",true)
    s:set("target",nil,nil,true)
    check(s.observer:GetScript("OnUpdate")~=nil,"pending sighting keeps its expiry clock running during the test")
    s:tick(13)
    p.BlacklistBanner.toggleTest()
    s:tick(.25)
    check(not shown(e.WhowhoBlacklistLiveBanner),"expired sighting does not appear after the test with an unavailable clock")
end

do
    local p,s,e,A=fresh()
    s:add("First Person","first")
    local second=s:add("Second Person","second")
    s:set("target","First Person","first",true)
    s:tick(.25)
    s:set("mouseover","Second Person","second",true)
    s:set("mouseover",nil,nil,true)
    s:tick(8.25)
    local live=e.WhowhoBlacklistLiveBanner
    check(live.backing.texture==p.media.."LedgerBanner.tga" and table.concat(live.backing.sliceMargins,",")=="16,10,8,8"
        and live.backing:GetParent()==live.character:GetParent(),"live banner uses one sliced texture for the rim and backing")
    check(shown(live) and live.character:GetText()=="Second Person","transient distinct sighting displays after the first banner")
    s:tick(8.5)
    check(not shown(live),"transient sighting is displayed only once")
    s:set("target",nil,nil,true)
    s:tick(5)
    s.advance(17)
    s:set("target","First Person","first",true)
    s:set("mouseover","Second Person","second",true)
    s:set("mouseover",nil,nil,true)
    assert(A.store.delete(second.id,second.region,second.fullName,second.guid))
    A.refresh()
    s:tick(8.5)
    check(not shown(live),"removed pending member is discarded")
    second=s:add("Second Person","second")
    s:set("target",nil,nil,true)
    s:tick(5)
    s.advance(17)
    s:set("target","First Person","first",true)
    s:set("mouseover","Second Person","second",true)
    s:set("mouseover",nil,nil,true)
    s:event("PLAYER_LEAVING_WORLD")
    s:set("target",nil,nil)
    s:event("PLAYER_ENTERING_WORLD")
    s:tick(9)
    check(not shown(live),"world change discards pending sightings")
end

do
    local p,s,e=fresh()
    s:add("First Person","first")
    s:set("mouseover","First Person","first",true)
    s:set("mouseover",nil,nil,true)
    s:tick(8.5)
    s:tick(5)
    -- The unit event and observer callback occur in the same delayed frame.
    s.advance(17)
    s:set("target","First Person","first",true)
    local live=e.WhowhoBlacklistLiveBanner
    local update=s.observer:GetScript("OnUpdate")
    update(s.observer,2)
    s:tick(8)
    check(shown(live) and live.SetAlphaArgs[1]==1,"event-before-observer hitch preserves the full live hold")
end

do
    local p,s,e,A=fresh()
    s:add("Veyra Ashfall","first",{"griefing","ninja_looting"})
    s:add("Álora Winter","second",{"other"})
    s:set("target","Veyra Ashfall","first",true)
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.character:GetText()=="Veyra Ashfall","real default binding shows an exact target match")
    check(live.reasons:GetText()=="Griefing · Ninja looting","only catalog reason labels are rendered")
    check(live.character.justifyH=="CENTER" and live.reasons.justifyH=="CENTER","both lines are centered")
    check(live.parent==e.UIParent and live.EnableMouseArgs[1]==true and live.RegisterForDragArgs[1]=="LeftButton",
        "the live frame takes the mouse and drags with the left button")
    s:tick(8)
    check(live.SetAlphaArgs[1]==1,"live banner stays fully opaque for eight seconds")
    s:tick(.25)
    check(live.SetAlphaArgs[1]==.5,"live banner fades after its eight-second hold")
    s:set("mouseover","Álora Winter","second",true)
    s:tick(.25)
    check(shown(live) and live.character:GetText()=="Álora Winter" and live.SetAlphaArgs[1]==1,"second distinct current match uses its own full display interval")
    s:tick(8.5)
    check(not shown(live),"continuous matches never re-alert when the display expires")
    s:set("mouseover","Veyra Ashfall","first",true)
    check(not shown(live),"overlapping sources coalesce the same identity")
    s:set("target",nil,nil,true)
    s:tick(6)
    check(not shown(live),"mouseover keeps the encounter active after target clears")
    s:set("mouseover",nil,nil)
    s:tick(.25)
    s:tick(4.75)
    s:set("target","Veyra Ashfall","first",true)
    check(not shown(live),"silent hover clearance starts a five-second observed absence grace")
    s:set("target",nil,nil,true)
    s:tick(5)
    s:set("target","Veyra Ashfall","first",true)
    check(shown(live) and live.character:GetText()=="Veyra Ashfall","a new encounter alerts after both the absence grace and cooldown")
    s:tick(8.5)
    check(not s.observer:GetScript("OnUpdate"),"a stationary target does not keep polling after its alert")
    check(not next(A.targetCheck.observations) and not e.WhowhoAddressBookDB and s.forbiddenCalls==0,
        "passive warnings neither publish Friends status nor persist or send anything")
end

do
    local p,s,e=fresh({automaticTarget=false,automaticMouseover=false,bannerPosition={x=math.huge,y=5}})
    s:add("Veyra Ashfall","first",{"griefing"})
    p.Toggle()
    p.Shell.nav.settings:Click()
    local S=p.Shell
    local button=S.testBannerButton
    local _,x,y=button:GetPoint()
    check(button:IsVisible() and x+button:GetWidth()<S.settings:GetWidth()
        and -y+button:GetHeight()<S.settings:GetHeight(),"Settings exposes the test button within compact layout bounds")
    local function verifyScaleRow(minTrackWidth)
        S.settingsTabs.general:Click()
        checkTabs(p,S.settings,{"Alerts","Friends","General"},3)
        local _,sliderX,sliderY=S.scaleSlider:GetPoint()
        local _,percentX,percentY=S.scaleLabel:GetPoint()
        check(S.scaleSlider:IsVisible() and not button:IsVisible()
            and percentY-S.scaleLabel:GetHeight()/2==sliderY-S.scaleSlider:GetHeight()/2
            and S.scaleSlider:GetWidth()>=minTrackWidth,"slider and percentage stay on one usable row")
        check(sliderX+S.scaleSlider:GetWidth()<percentX and percentX+S.scaleLabel:GetWidth()<S.settings:GetWidth(),
            "scale controls have a gap and keep the percentage in bounds")
        S.settingsTabs.alerts:Click()
    end
    verifyScaleRow(48)
    e.UIParent:SetSize(1360,832); p.SetScale(1)
    verifyScaleRow(200)
    e.UIParent:SetSize(484,800); p.SetScale(1)
    check(p.db.bannerPosition==nil,"invalid saved coordinates use the default anchor")
    s:set("target","Veyra Ashfall","first")
    local before=s.reads()
    button:Click()
    local test=e.WhowhoBlacklistTestBanner
    check(shown(test) and button.label:GetText()=="Hide test banner" and test.EnableMouseArgs[1]
        and test:GetFrameStrata()=="FULLSCREEN_DIALOG" and p.Shell.window:GetFrameStrata()=="DIALOG",
        "Settings opens a draggable full-size test above the addon window")
    check(test.character:GetText()=="Veyra Ashfall" and test.reasons:GetText()=="Griefing · Ninja looting","test uses its fixed sample")
    check(test.backing.texture==p.media.."LedgerBanner.tga" and table.concat(test.backing.sliceMargins,",")=="16,10,8,8"
        and test.backing:GetParent()==test.character:GetParent(),"test banner uses one sliced texture for the rim and backing")
    local dismissedUpdate=test:GetScript("OnUpdate")
    button:Click()
    check(not test:GetScript("OnUpdate"),"manual dismissal relinquishes the test timer")
    dismissedUpdate(test,20)
    check(not shown(test) and button.label:GetText()=="Test banner" and s.reads()==before
        and not shown(e.WhowhoBlacklistLiveBanner),"toggling the test alone never samples units or creates a live alert")
    button:Click()
    local function tickTest(elapsed)
        local update=test:GetScript("OnUpdate")
        if update then update(test,elapsed) end
    end
    tickTest(8)
    check(shown(test) and test.SetAlphaArgs[1]==1,"reopened test stays fully opaque for eight seconds")
    tickTest(.25)
    check(test.SetAlphaArgs[1]==.5,"test fades over half a second after its hold")
    tickTest(.25)
    check(not shown(test) and not test:GetScript("OnUpdate") and button.label:GetText()=="Test banner",
        "test expiry clears its timer and refreshes the Settings label")
    button:Click()
    tickTest(7)
    test.GetCenter=function() return 440,260 end
    e.UIParent.GetCenter=function() return 242,400 end
    s.combat(true)
    s:fire(test,"OnDragStart")
    check(not test.moving,"combat prevents test drag from starting")
    s.combat(false)
    s:fire(test,"OnDragStart")
    tickTest(20)
    check(shown(test) and test.SetAlphaArgs[1]==1,"active drag pauses the test timer")
    s:fire(test,"OnDragStop")
    tickTest(1)
    check(shown(test) and test.SetAlphaArgs[1]==1,"test timer resumes after drag release")
    local position=p.db.bannerPosition
    check(position.x==198 and position.y==-140 and not test.moving,"drag release saves a center-relative position")
    local _,_,_,clampedX,clampedY=test:GetPoint()
    check(clampedX==79 and clampedY==-140,"saved position is clamped to the viewport")
    s:fire(test,"OnDragStart")
    button:Click()
    check(not test.moving and p.db.bannerPosition==position,"hiding the test cancels an unfinished drag")
    button:Click()
    s:event("PLAYER_TARGET_CHANGED")
    check(not shown(e.WhowhoBlacklistLiveBanner),"a real sighting leaves the test undisturbed")
    tickTest(8.5)
    check(not shown(e.WhowhoBlacklistLiveBanner),"closing the test defers the live alert to the observer tick")
    s:tick(2)
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.reasons:GetText()=="Griefing","an already observed live sighting can display when the test closes")
    s:tick(8)
    check(shown(live) and live.SetAlphaArgs[1]==1,"test-first frame hitch does not shorten the live hold")
    local _,_,_,liveX,liveY=live:GetPoint()
    check(liveX==clampedX and liveY==clampedY and test:GetWidth()==live:GetWidth(),"live and test use the same saved anchor and full size")
    local reloaded,sim,env=fresh(p.db)
    reloaded.Toggle()
    reloaded.Shell.nav.settings:Click()
    reloaded.Shell.testBannerButton:Click()
    local _,_,_,restoredX,restoredY=env.WhowhoBlacklistTestBanner:GetPoint()
    check(restoredX==liveX and restoredY==liveY and sim.forbiddenCalls==0,"drag position survives reload")
end

do
    local p,s,e,A=fresh({automaticTarget=false,automaticMouseover=false})
    s:add("Veyra Ashfall","saved",{"griefing"})
    s:add("Another Person","other")
    s:add("Remote Person","remote",nil,nil,4)
    s:add("Friendly Person","friendly",{},"friend")
    for _,unit in ipairs({
        {name="Veyra"}, {name="veyra Ashfall"}, {name="Veyra Ashfall",guid="other"},
        {name="Veyra Ashfall",guid="saved",self=true}, {name="Veyra Ashfall",guid="saved",player=false},
        {name="Remote Person",guid="remote"}, {name="Friendly Person",guid="friendly"},
        {name="Veyra Ashfall",guid="saved",restricted=true}, {name="Veyra Ashfall",guid=s.secret}
    }) do
        s.units.target=unit
        s:event("PLAYER_TARGET_CHANGED")
        check(not shown(e.WhowhoBlacklistLiveBanner),"partial, unrelated, conflicting or restricted identities do not alert")
    end
    local reads=s.reads()
    s.units.target={name="Veyra Ashfall",guid="saved",restricted=true}
    s:event("PLAYER_TARGET_CHANGED")
    check(s.reads()==reads,"a restricted identity is skipped before name or GUID access")
    local lookup=A.store.find
    A.store.find=function(...)
        local record=lookup(...)
        if record then record.reasonIds={} end
        return record
    end
    s:set("target","Veyra Ashfall","saved",true)
    check(not shown(e.WhowhoBlacklistLiveBanner),"a match requires explicit catalog reasons")
    A.store.find=lookup
    s.region(4)
    s:event("PLAYER_TARGET_CHANGED")
    check(not shown(e.WhowhoBlacklistLiveBanner),"changing native region prevents stale matches")
    s.region(3)
    local nativeName=e.GetUnitName
    local nested=false
    e.GetUnitName=function(token)
        if not nested then
            nested=true
            s:set("target","Another Person","other",true)
        end
        return nativeName(token)
    end
    s:event("PLAYER_TARGET_CHANGED")
    check(not shown(e.WhowhoBlacklistLiveBanner),"a nested signal invalidates the prior sample")
    s:tick(.25)
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.character:GetText()=="Another Person","only the current nested identity can alert")
    local oldUpdate=s.observer:GetScript("OnUpdate")
    s:event("PLAYER_LEAVING_WORLD")
    s:set("target","Veyra Ashfall","saved",true)
    oldUpdate(s.observer,10)
    check(not shown(live),"leaving the world cancels active display and suppresses late signals")
    s:event("PLAYER_ENTERING_WORLD",false,false)
    check(shown(live) and live.character:GetText()=="Veyra Ashfall","new world samples its own context")
    s.units.target.restricted=true
    s:tick(.25)
    check(not shown(live),"loss of identity readability cancels the display")
    s:tick(6)
    s.units.target.restricted=false
    s:event("PLAYER_TARGET_CHANGED")
    check(not shown(live),"unreadable gaps never rearm a continuous target")
end

do
    local p,s,e,A=fresh()
    local original=s:add("First Person","first")
    s:set("mouseover","First Person","first",true)
    local live=e.WhowhoBlacklistLiveBanner
    s:set("mouseover",nil,nil,true)
    s:tick(8.5)
    assert(A.store.delete(original.id,original.region,original.fullName,original.guid))
    check(s:add("First Person","first").id~=original.id,"re-adding assigns a new record ID")
    s.advance(21.25)
    s:set("target","First Person","first",true)
    check(not shown(live),"delete and re-add plus switching sources still respects the name cooldown")
    s:tick(.5)
    p.BlacklistBanner.toggleTest()
    p.BlacklistBanner.toggleTest()
    s:tick(.25)
    check(not shown(live),"expiry or Test banner closure does not revive a suppressed encounter")
    s:set("target",nil,nil,true)
    s:tick(5)
    s:set("mouseover","First Person","first",true)
    check(shown(live),"a fresh hover after both deadlines shows again")
end

do
    local p,s,e=fresh()
    s:add("First Person","first")
    p.BlacklistBanner.toggleTest()
    s:set("target","First Person","first",true)
    s:tick(10)
    p.BlacklistBanner.toggleTest()
    s:tick(.25)
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live),"a live alert displays after the Test banner")
    s:set("target",nil,nil,true)
    s:tick(8.5)
    s.advance(11.25)
    s:set("target","First Person","first",true)
    check(not shown(live),"queue time does not start the thirty-second cooldown")
    s:set("target",nil,nil,true)
    s:tick(5)
    s.advance(5.25)
    s:set("target","First Person","first",true)
    check(shown(live),"a fresh encounter is eligible at exactly thirty seconds after display")
end

do
    local p,s,e=fresh()
    s:add("First Person","first")
    s:set("target","First Person","first",true)
    local live=e.WhowhoBlacklistLiveBanner
    s:set("target",nil,nil,true)
    s:tick(8.5)
    check(not s.observer:GetScript("OnUpdate"),"cooldowns alone do not keep the observer ticking")
    local time=e.GetTime
    e.GetTime=function() return nil end
    s.advance(25)
    s:set("target","First Person","first",true)
    check(not shown(live),"an unreadable clock after idle does not expire cooldown early")
    e.GetTime=time
    s:event("PLAYER_TARGET_CHANGED")
    check(not shown(live),"clock recovery does not revive the encounter skipped during cooldown")
    s:set("target",nil,nil,true)
    s:tick(5)
    s:set("target","First Person","first",true)
    check(shown(live),"a fresh encounter can alert after the clock recovers")
end

do
    local p,s,e,A=fresh()
    s:add("First Person","first")
    s:add("First Person","elsewhere",nil,nil,4)
    s:set("target","First Person","first",true)
    local live=e.WhowhoBlacklistLiveBanner
    s:event("PLAYER_LEAVING_WORLD")
    A.region=4; s.region(4)
    s:set("target","First Person","elsewhere")
    s:event("PLAYER_ENTERING_WORLD")
    check(shown(live),"the same name in a different validated region has its own cooldown")
    s:event("PLAYER_LEAVING_WORLD")
    A.region=3; s.region(3)
    s:set("target","First Person","first")
    s:event("PLAYER_ENTERING_WORLD")
    check(not shown(live),"the original region cooldown survives a world transition")
end

do
    local p,s,e=fresh({automaticTarget=false,automaticMouseover=false})
    s:add("First Person","first")
    s:add("Second Person","second")
    local inside,kind=false,"none"
    e.IsInInstance=function() return inside,kind end
    s:set("target","First Person","first",true)
    local live=e.WhowhoBlacklistLiveBanner
    s:set("mouseover","Second Person","second",true)
    inside,kind=true,"party"
    local before=s.reads()
    s:event("ZONE_CHANGED_NEW_AREA")
    check(not shown(live) and s.reads()==before,"dungeon entry hides the live banner before reading players")
    p.BlacklistBanner.toggleTest()
    check(p.BlacklistBanner.testShown(),"Test banner is available in a dungeon")
    kind="raid"
    s:event("PLAYER_LEAVING_WORLD")
    s:event("PLAYER_ENTERING_WORLD")
    check(p.BlacklistBanner.testShown() and not shown(live),"raid transition keeps the Test banner and suppresses live banners")
    p.BlacklistBanner.toggleTest()
    s:set("target",nil,nil,true)
    s:set("target","First Person","first",true)
    s:tick(9)
    check(not shown(live),"target and hover events in a raid never display")
    inside,kind=false,"none"
    s.region(4)
    s:event("ZONE_CHANGED_NEW_AREA")
    s.region(3)
    s:event("ZONE_CHANGED_NEW_AREA")
    check(shown(live) and live.character:GetText()=="Second Person",
        "leaving an instance shows a never-shown alert and does not replay a shown one")
    s:tick(9)
    s:set("target",nil,nil,true)
    s:set("mouseover",nil,nil,true)
    s:tick(5)
    s:set("target","First Person","first",true)
    check(not shown(live),"leaving an instance preserves a cooldown started outside")
    s:tick(20)
    s:set("mouseover","Second Person","second",true)
    check(shown(live) and live.character:GetText()=="Second Person","a new sighting outside can alert normally")
end

do
    local p,s,e=fresh({automaticTarget=false,automaticMouseover=false})
    s:add("First Person","first")
    e.IsInInstance=function() return true,s.secret end
    local before=s.reads()
    s:set("target","First Person","first",true)
    check(not shown(e.WhowhoBlacklistLiveBanner) and s.reads()==before,
        "an unreadable instance type prevents live alerts without reading identity")
    e.IsInInstance=function() return true,"pvp" end
    s:set("target",nil,nil,true)
    s:set("target","First Person","first",true)
    check(shown(e.WhowhoBlacklistLiveBanner),"readable non-dungeon and non-raid contexts can show a new alert")
end

do
    local p,s,e=fresh()
    s:add("First Person","first")
    s:add("Second Person","second")
    local show=p.BlacklistBanner.showLive
    p.BlacklistBanner.showLive=function(name,reasons)
        local displayed=show(name,reasons)
        s:event("PLAYER_LEAVING_WORLD")
        s:set("target","Second Person","second")
        s:event("PLAYER_ENTERING_WORLD")
        p.BlacklistBanner.showLive=show
        return displayed
    end
    s:set("target","First Person","first",true)
    local live=e.WhowhoBlacklistLiveBanner
    check(not shown(live),"a synchronous world transition during Show abandons the old display")
    s:tick(.25)
    check(shown(live) and live.character:GetText()=="Second Person","the next scan owns the new world's alert")
end

do
    local p,s,e=fresh()
    p.Toggle()
    p.Shell.SetSection("settings")
    local pane=p.Shell.settings
    for _,bounds in ipairs({{1360,832},{484,600}}) do
        e.UIParent:SetSize(bounds[1],bounds[2])
        p.Shell.Layout()
        local title=assert(visibleField(pane,function(t) return t=="Alert preview" end))
        local sample=assert(visibleField(title:GetParent(),function(t) return t=="Veyra Ashfall" end)):GetParent()
        local _,_,_,_,sampleY=sample:GetPoint()
        local _,_,titleY=title:GetPoint()
        local _,relative,anchor,_,gap=sample.reasons:GetPoint()
        check(-sampleY>=-titleY+title:GetStringHeight()+4
            and -sampleY+sample:GetHeight()<=title:GetParent():GetHeight()-4
            and relative==sample.character and anchor=="BOTTOM" and gap<=-4,
            "the framed Settings sample clears its own heading and separates the two text blocks")
        local body=sample:GetParent():GetParent()
        local view=body:GetParent()
        local slider,percent=p.Shell.bannerOpacitySlider,p.Shell.bannerOpacityLabel
        local caption=assert(visibleField(body,function(t) return t=="Banner opacity" end))
        local _,captionX,captionY=caption:GetPoint()
        local _,sliderX,sliderY=slider:GetPoint()
        local _,percentX,percentY=percent:GetPoint()
        check(slider:IsVisible() and captionY==percentY and sliderY==captionY-4
            and sliderX>=captionX+caption:GetUnboundedStringWidth()+8 and slider:GetWidth()>=48
            and sliderX+slider:GetWidth()<percentX and percentX+percent:GetWidth()<body:GetWidth(),
            "the opacity caption, track and percentage fit in wide and compact Alerts")
        check(view:GetHeight()+view:GetVerticalScrollRange()>=body:GetHeight(),
            "the entire Alerts preview remains reachable at each width")
        if bounds[1]==484 then
            check(view:GetVerticalScrollRange()>0,"short compact Alerts can scroll to the preview")
            s:fire(view,"OnMouseWheel",-100)
            check(view:GetVerticalScroll()==view:GetVerticalScrollRange(),"scroll reaches the complete banner frame")
        end
    end
end

do
    local p,s,e=fresh({alertSoundEnabled=false})
    p.Toggle()
    local S,B=p.Shell,p.BlacklistBanner
    S.SetSection("settings")
    local slider,percent=S.bannerOpacitySlider,S.bannerOpacityLabel
    local sample=assert(visibleField(S.settings,function(t) return t=="Veyra Ashfall" end)):GetParent()
    B.showLive("Example Person","Griefing")
    local live=e.WhowhoBlacklistLiveBanner
    local first,last=table.unpack(slider.SetMinMaxValuesArgs)
    check(first==50 and last==100 and slider.SetValueStepArgs[1]==1
        and p.db.bannerOpacity==72 and slider:GetValue()==72 and percent:GetText()=="72%",
        "the 50–100 percent slider defaults old saves to 72%")
    local function shadow(frame,opacity,x,y)
        for _,label in ipairs({frame.character,frame.reasons}) do
            if label.shadowColor[4]~=opacity or label.shadowOffset[1]~=x or label.shadowOffset[2]~=y then
                return false
            end
        end
        return true
    end
    check(sample.backing:IsShown() and live.backing:IsShown() and not sample.interior and not live.interior
        and sample.backing.texture==p.media.."LedgerBanner.tga" and shadow(sample,0,0,0),
        "the default uses the original artwork and lettering")
    local function adjusted(frame,alpha)
        return not frame.backing:IsShown() and frame.interior:IsShown() and frame.rim:IsShown()
            and frame.interior.texture==p.media.."LedgerBannerInterior.tga"
            and frame.rim.texture==p.media.."LedgerBannerRim.tga"
            and frame.interior.SetAlphaArgs[1]==alpha and not frame.rim.SetAlphaArgs
            and not frame.character.SetAlphaArgs and not frame.reasons.SetAlphaArgs
            and table.concat(frame.interior.sliceMargins,",")=="16,10,8,8"
            and table.concat(frame.rim.sliceMargins,",")=="16,10,8,8"
    end
    slider:SetValue(50)
    check(adjusted(sample,.5) and adjusted(live,.5) and live.SetAlphaArgs[1]==1
        and shadow(sample,.8,1,-1) and shadow(live,.8,1,-1)
        and e.WhowhoPreviewDB.bannerOpacity==50 and percent:GetText()=="50%",
        "50% updates preview and live interiors and adds a dark shadow without dimming text")
    B.fade(.5)
    slider:SetValue(100)
    check(adjusted(sample,1) and adjusted(live,1) and live.SetAlphaArgs[1]==.5 and shadow(live,0,0,0)
        and percent:GetText()=="100%",
        "100% makes the background fully opaque before fade and preserves a live fade in progress")
    S.testBannerButton:Click()
    local test=e.WhowhoBlacklistTestBanner
    check(adjusted(test,1) and test:IsShown() and test.SetAlphaArgs[1]==1,
        "the movable test opens with the current setting and starts its own hold")
    p.SetInterfaceColor("forestGreen")
    for _,frame in ipairs({sample,live,test}) do
        check(adjusted(frame,1) and frame.interior.desaturated and frame.rim.desaturated
            and frame.interior.vertexColor[2]==p.colors.teal[2] and frame.rim.vertexColor[2]==p.colors.teal[2],
            "changing interface color repaints both visible materials without affecting opacity")
    end
    s:fire(test,"OnUpdate",8.25)
    slider:SetValue(50)
    check(adjusted(test,.5) and test.SetAlphaArgs[1]==.5 and shadow(test,.8,1,-1),
        "drag-preview opacity updates without restarting the test fade")
    s:fire(test,"OnUpdate",.25)
    check(not test:IsShown(),"the test expires on schedule after an opacity change")
    slider:SetValue(72)
    check(sample.backing:IsShown() and not sample.interior:IsShown() and not sample.rim:IsShown()
        and sample.backing.desaturated and shadow(sample,0,0,0),
        "returning to the default restores original artwork with the selected tint and clears the shadow")
    slider:SetValue(85)
    local reloaded=fresh(e.WhowhoPreviewDB)
    reloaded.Toggle()
    local restored=reloaded.Shell
    restored.SetSection("settings")
    local restoredSample=assert(visibleField(restored.settings,function(t) return t=="Veyra Ashfall" end)):GetParent()
    check(reloaded.db.bannerOpacity==85 and reloaded.db.interfaceColor=="forestGreen"
        and restored.bannerOpacitySlider:GetValue()==85 and restored.bannerOpacityLabel:GetText()=="85%"
        and adjusted(restoredSample,.85) and restoredSample.rim.desaturated,
        "reload applies both saved preferences to the control and sample")
    check(fresh({bannerOpacity=math.huge}).db.bannerOpacity==72,"invalid saved opacity falls back to the legacy default")
    check(fresh({bannerOpacity=5}).db.bannerOpacity==50,"saved opacity below the range clamps to 50%")
    check(fresh({bannerOpacity=101}).db.bannerOpacity==100,"saved opacity above the range clamps to 100%")
end

do
    local p,s,e=H.fresh(root,nil,{484,800},{region=3,time=100})
    e.GetLocale=function() return "frFR" end
    s:event("ADDON_LOADED","WhoWho")
    p.Toggle()
    local S=p.Shell
    S.SetSection("settings")
    local caption=assert(visibleField(S.settings,function(t) return t=="Opacité de la bannière" end))
    local _,captionX=caption:GetPoint()
    local _,sliderX=S.bannerOpacitySlider:GetPoint()
    check(sliderX>=captionX+caption:GetUnboundedStringWidth()+8 and S.bannerOpacitySlider:GetWidth()>=48
        and S.bannerOpacityLabel:GetText()=="72%","compact French Alerts keeps a usable localized opacity row")
    local settingsTabs={"Alertes","Amis","Général"}
    checkTabs(p,S.settings,settingsTabs,1)
    S.settingsTabs.general:Click()
    checkTabs(p,S.settings,settingsTabs,3)
    S.SetSection("encounters")
    local encounterTabs={"Dernière heure","Récentes","Antérieures"}
    local final=visibleField(S.encounters,function(text) return text==encounterTabs[3] end):GetParent()
    final:Click()
    checkTabs(p,S.encounters,encounterTabs,3)
    local finalWidth=final:GetWidth()
    e.GetServerTime=function() return nil end
    S.encounters:Refresh()
    encounterTabs[3]="Terminées"
    checkTabs(p,S.encounters,encounterTabs,3)
    check(final:GetWidth()==finalWidth,"changing Antérieures to Terminées keeps the tab strip stable")
    e.UIParent:SetSize(1280,800)
    S.Layout()
    checkTabs(p,S.encounters,encounterTabs,3)
    S.SetSection("settings")
    checkTabs(p,S.settings,settingsTabs,3)
end

do
    local p,s,e,A=fresh({automaticTarget=false,automaticMouseover=false},"PLAYER_TARGET_CHANGED")
    local name=string.rep("Winter",20).." "..string.rep("Silver",20)
    local record=s:add(name,"match",{"griefing","sabotage","ninja_looting","camping","harassment","fraud","spam","other"})
    s:set("target",name,"match",true)
    check(not shown(e.WhowhoBlacklistLiveBanner),"unsupported target binding does not infer a target")
    s:set("mouseover",name,"match",true)
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.character:GetText()==name,"supported hover binding works independently")
    e.UIParent:SetSize(220,450)
    s:fire(e.UIParent,"OnSizeChanged")
    check(live:GetWidth()==204 and live:GetHeight()<=434 and live.character:GetStringHeight()>30
        and live.reasons:GetStringHeight()>20,"long names and reasons wrap within a narrow viewport")
    local edge,relative,anchor,_,offset=live.reasons:GetPoint()
    check(edge=="TOP" and relative==live.character and anchor=="BOTTOM" and offset<=-4
        and live.character:GetHeight()>=live.character:GetStringHeight()
        and live.reasons:GetHeight()>=live.reasons:GetStringHeight(),
        "live reasons begin below the full wrapped name at a narrow width")
    assert(A.store.delete(record.id,record.region,record.fullName,record.guid))
    A.refresh()
    s:tick(.25)
    check(not shown(live),"removing an active Blacklist member cancels the live alert")
end

do
    local p,s,e,A=fresh({automaticTarget=false,automaticMouseover=false})
    local first=s:add("First Person","first")
    local second=s:add("Second Person","second")
    local former=s:add("Former Friend","former",nil,"friend")
    assert(A.store.observe(former.id,3,former.fullName,former.guid,"Target",100,"WARLOCK",nil))
    assert(A.store.move(former.id,"blacklist",100,{"other"}))
    A.refresh()
    e.C_ClassColor={GetClassColor=function(class)
        return class=="MAGE" and {r=.2,g=.6,b=.9} or class=="WARLOCK" and {r=.6,g=.4,b=.8} or nil
    end}
    p.Toggle()
    p.Shell.SetSection("blacklist")
    local function row(id)
        for _,candidate in ipairs(p.Shell.rows) do
            if candidate.record and candidate.record.id==id then return candidate end
        end
    end
    check(row(former.id).name.textColor[1]==.6,"Blacklist colors a former Friend from existing saved class evidence")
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
    check(firstRow.name.textColor[1]==.2 and firstRow.name.textColor[3]==.9,
        "an exact readable sighting repaints the Blacklist name in its class color")
    s:tick(.5)
    check(calls==1,"polling a known class does not repeat the optional read")
    s:set("mouseover",nil,nil,true)
    p.Shell.Refresh()
    check(firstRow.name.textColor[1]==.2 and e.WhowhoAddressBookDB.regions[3][first.id].lastKnown.class.value=="MAGE",
        "the verified class is persisted after the unit clears")
    p.Toggle()
    e.UnitClass=function() return "Warlock","WARLOCK" end
    s:set("target","Second Person","second",true)
    check(row(second.id).name.textColor[1]==1,"hidden Blacklist leaves the rendered row alone")
    p.Toggle()
    check(row(second.id).name.textColor[1]==.6,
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
    local sample=upvalue(s.observer:GetScript("OnEvent"),"sample")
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
    local cooldowns=upvalue(upvalue(p.BlacklistBanner.deferNewBlacklist,"startCooldown"),"cooldowns")
    for i=1,40 do
        local name="Churn "..string.char(65+math.floor(i/26),65+i%26)
        local saved=assert(A.save(nil,"blacklist",name,"",nil,{"other"}))
        assert(A.delete(saved))
        local names=cooldowns[3]
        local first=next(names)
        check(first==name and next(names,first)==nil,
            "manual save and delete churn keeps only the unexpired deadline")
        s.advance(180)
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
    s:tick(100)
    saved=assert(A.save(saved,"blacklist",saved.fullName,"edited note",nil,{"other"}))
    s:tick(79.75)
    s:set("target","New Person","new",true)
    check(not shown(live),"the new entry stays quiet just before three minutes")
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
    s.advance(180)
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
    s:tick(170)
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
        {s.secret,"Veyra Ashfall"}}) do
        faction=example[1]
        p.BlacklistBanner.toggleTest()
        local test=e.WhowhoBlacklistTestBanner
        check(test.character:GetText()==example[2] and test.reasons:GetText()=="Griefing · Ninja looting",
            "Test sample uses the faction variant or the fallback without changing the reasons")
        p.BlacklistBanner.toggleTest()
    end
    check(reads==3,"closing Test does not resample faction")
end

do
    local p,s,e,A=fresh()
    local first=s:add("First Person","first")
    local zone,zoneReads=s.secret,0
    e.GetRealZoneText=function() zoneReads=zoneReads+1; return zone end
    s:set("target","First Person","wrong",true)
    local ledger=A.encounterLedger
    check(#ledger.snapshot(3,100).Now==0 and zoneReads==0,"an incompatible GUID cannot create or sample an encounter")
    s:set("target","First Person","first",true)
    local a=ledger.snapshot(3,100).Now[1]
    check(a and a.playerId==first.id and a.startedAt==100 and a.target and not a.endedAt and not a.zone,
        "the exact observed player owns one active encounter")
    check(not e.WhowhoEncounterDB.regions[3],"active encounter data stays outside SavedVariables")
    s:tick(2)
    zone="Cité Écarlate"
    s:set("mouseover","First Person","first",true)
    check(a.lastObservedAt==102 and a.zone=="Cité Écarlate","a readable localized zone belongs to the qualified sighting")
    zone="Orgrimmar"
    s:set("target",nil,nil,true)
    s:tick(6.5)
    check(not shown(e.WhowhoBlacklistLiveBanner) and not a.endedAt and a.target and a.mouseover,
        "one row merges both sources and stays active after its banner fades")
    s:set("mouseover",nil,nil,true)
    s:tick(4)
    s:set("target","First Person","first",true)
    check(#ledger.snapshot(3,112).Now==1 and not a.endedAt,"a verified return within the grace keeps the original ID")
    s:tick(2.5)
    s:set("target",nil,nil,true)
    s:tick(4.75)
    check(not a.endedAt,"absence grace is still active before five seconds")
    s:tick(.25)
    check(a.lastObservedAt==112 and a.endedAt==115 and e.WhowhoEncounterDB.regions[3][1]==a,
        "history uses the actual clear timestamp, excluding the grace")
    check(a.zone=="Orgrimmar","history keeps the zone from the latest verified observation")
    check(#ledger.snapshot(3,3714).Now==1 and #ledger.snapshot(3,3715).Recent==1
        and #ledger.snapshot(3,86514).Recent==1 and #ledger.snapshot(3,86515).Earlier==1,
        "rolling hour and day boundaries use encounter ends")
    check(#ledger.snapshot(4,120).Now==0,"history is scoped to the validated region")

    s:set("target","First Person","first",true)
    local b=ledger.snapshot(3,120).Now[1]
    check(b.id>a.id and not b.endedAt and not shown(e.WhowhoBlacklistLiveBanner),
        "an encounter starting during cooldown has a distinct ID and no alert")
    s:tick(2)
    s:event("PLAYER_LOGOUT")
    check(b.endedAt==122 and #e.WhowhoEncounterDB.regions[3]==1,
        "logout persists a short repeat into its existing counted encounter")
    s:event("PLAYER_LEAVING_WORLD")
    check(#e.WhowhoEncounterDB.regions[3]==1,"world exit after logout cannot duplicate history")
    local _,_,restored,restoredA=fresh(nil,nil,e.WhowhoEncounterDB)
    local history=restoredA.encounterLedger.snapshot(3,122).Now
    check(#history==1 and history[1].id==a.id and history[1].startedAt==100 and history[1].endedAt==122
        and history[1].lastObservedAt==b.lastObservedAt and history[1].zone=="Orgrimmar"
        and restored.WhowhoEncounterDB.nextId>b.id,"reload restores the counted start and latest verified place")
end

do
    local _,_,e,A=fresh()
    local player={id=1,name="First Person",guid="first"}
    local function record(ledger,at,place,lastObserved,elapsed)
        local id=assert(ledger.start(player,3,at))
        ledger.observe(id,true,false,lastObserved or 0,place)
        ledger.stop(id,elapsed or 0)
        return id
    end
    local first=record(A.encounterLedger,100,"Durotar")
    record(A.encounterLedger,300,"Durotar",10,20)
    local _,_,restored,restoredA=fresh(nil,nil,e.WhowhoEncounterDB)
    local ledger=restoredA.encounterLedger
    local shorter=record(ledger,699,"Orgrimmar")
    local groups,_,byId=ledger.groups(3,699)
    local rows=restored.WhowhoEncounterDB.regions[3]
    check(#rows==1 and rows[1].startedAt==100 and rows[1].lastObservedAt==699 and rows[1].zone=="Orgrimmar",
        "a repeat after reload inherits the last counted start and advances its verified Last seen time and place")
    check(#groups==1 and groups[1].count==1 and byId[shorter]==byId[first],
        "the short-repeat ID and canonical ID resolve to exactly the same display row")
    local boundary=record(ledger,700,"Orgrimmar")
    groups,_,byId=ledger.groups(3,700)
    check(#rows==2 and #groups==1 and groups[1].count==2 and byId[first]==byId[boundary],
        "an episode exactly ten minutes from the counted start is counted and grouped in the same zone")
    local otherZone=record(ledger,1300,"Durotar")
    local other=assert(ledger.start({id=2,name=player.name,guid="other"},3,1301))
    ledger.observe(other,true,false,0,"Orgrimmar")
    local renamed=assert(ledger.start({id=1,name="Different Person",guid=player.guid},3,1302))
    ledger.observe(renamed,true,false,0,"Orgrimmar")
    groups,_,byId=ledger.groups(3,1302)
    check(#groups==3 and byId[other]~=byId[first] and byId[renamed]~=byId[first] and byId[otherZone]==byId[first],
        "only matching verified identities group across zones")
    check(#ledger.groups(4,1302)==0,"grouped rows and aliases are confined to the active region")
    groups,_,byId=ledger.groups(3,4300)
    check(byId[first].section=="Now" and byId[first].row.lastObservedAt==1300 and byId[first].count==3
        and byId[first].recent[1].zone=="Durotar" and byId[first].recent[2].zone=="Orgrimmar",
        "the latest counted encounter supplies tab and zone while earlier encounters retain their places")
end

do
    local saved={id=1,playerId=1,region=3,name="First Person",guid="first",zone="Durotar",
        startedAt=100,lastObservedAt=120,endedAt=125,target=true}
    local p,_,e,A=fresh(nil,nil,{version=1,nextId=2,regions={[3]={saved}}})
    local player={id=1,name=saved.name,guid=saved.guid}
    local ledger=A.encounterLedger
    e.GetServerTime=function() return 110 end
    p.Toggle()
    p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    local stale=assert(ledger.start(player,3,110))
    ledger.observe(stale,false,true,0,"Orgrimmar")
    local groups,_,byId=ledger.groups(3,110)
    check(#groups==1 and groups[1].row==saved and not byId[stale] and not pane:Refresh(stale),
        "a stale active episode cannot select the retained row from another place")
    ledger.stop(stale,20)
    groups,_,byId=ledger.groups(3,110)
    check(#groups==1 and groups[1].count==1 and not byId[stale] and not pane:Refresh(stale)
        and saved.zone=="Durotar" and saved.lastObservedAt==120 and saved.endedAt==125 and not saved.mouseover,
        "stale observation data stays out of storage and never aliases to the retained row")

    local catchesUp=assert(ledger.start(player,3,110))
    ledger.observe(catchesUp,true,false,10,"Orgrimmar")
    groups,_,byId=ledger.groups(3,120)
    check(#groups==1 and groups[1].count==1 and byId[catchesUp].row.zone=="Orgrimmar" and pane:Refresh(catchesUp),
        "equally recent verified evidence can select its actual place")
    ledger.stop(catchesUp,10)
    check(pane:Refresh(catchesUp) and saved.zone=="Orgrimmar","an accepted repeat resolves after stopping")
    local moved=assert(ledger.start(player,3,126))
    ledger.observe(moved,true,false,0,"Silvermoon City")
    ledger.stop(moved,0)
    groups,_,byId=ledger.groups(3,126)
    check(#groups==1 and groups[1].count==1 and byId[moved].row.zone=="Silvermoon City"
        and not byId[catchesUp] and not pane:Refresh(catchesUp),
        "a later place change cannot redirect the earlier episode's alias")
end

do
    local function historic(id,region,name,guid,zone,at)
        return {id=id,playerId=1,region=region,name=name,guid=guid,zone=zone,
            startedAt=at,lastObservedAt=at,endedAt=at,target=true}
    end
    local a=historic(1,3,"First Person","first","Durotar",100)
    local b=historic(2,3,"First Person","first","Durotar",120)
    local c=historic(3,3,"First Person","first",nil,140)
    local d=historic(4,4,"First Person","first","Durotar",115)
    local p,_,e,A=fresh(nil,nil,{version=1,nextId=5,regions={[3]={a,b,c},[4]={d}}})
    local ledger=A.encounterLedger
    local entries,_,byId=ledger.groups(3,140)
    check(#e.WhowhoEncounterDB.regions[3]==3 and #entries==1 and byId[1]==byId[2] and byId[1].count==3
        and byId[1].row==c and byId[3]==byId[1],"legacy records project into one character row without a migration")
    check(#ledger.groups(4,140)==1,"legacy history with the same identity and place in another region stays independent")
    p.Toggle()
    p.Shell.SetSection("encounters")
    check(p.Shell.encounters:Refresh(1),"an older historical ID can select its newer grouped representative")
    local selected
    for _,child in ipairs(p.Shell.encounters.children) do if child.entry and child.selected then selected=child end end
    check(selected and selected.count:GetText()=="3 encounters","a repeated group shows its count in the selected row")
end

do
    local p,s,e,A=fresh()
    local now=100000
    e.GetServerTime=function() return now end
    local ledger=A.encounterLedger
    local player=s:add("First Person","first")
    local function record(id,at,active)
        local episode=assert(ledger.start({id=id,name=player.fullName,guid=id==player.id and player.guid or "test"..id},3,at))
        ledger.observe(episode,true,false,0,"Durotar")
        if not active then ledger.stop(episode,0) end
        return episode
    end
    local hourId=record(player.id,now-3599)
    local recentId=record(2,now-86399)
    local earlyId=record(3,now-86400)
    record(4,now-3600)
    local activeId=record(5,now-86401,true)
    p.Toggle()
    p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    local function button(text)
        for _,child in ipairs(pane.children) do
            if child.kind=="Button" and child.label:GetText()==text then return child end
        end
    end
    local function rows()
        local visible={}
        for _,child in ipairs(pane.children) do
            if child.entry and child:IsVisible() then visible[#visible+1]=child end
        end
        return visible
    end
    local function visibleId(id)
        for _,row in ipairs(rows()) do if row.entry.row.id==id then return row end end
    end
    local hour,recent,earlier=button("Last hour"),button("Recent"),button("Earlier")
    local action,prev,nextPage=button("View Blacklist entry"),button("Previous"),button("Next")
    local function checkFits(expectedRows,footer)
        local visible=rows()
        local last=visible[#visible]
        local _,_,y=last:GetPoint()
        local _,_,footerInset=footer:GetPoint()
        check(#visible==expectedRows and pane:GetHeight()-footerInset-footer:GetHeight()+y-last:GetHeight()>=8,
            "the requested number of full rows fits above the reserved footer")
    end
    check(hour.selected and visibleId(activeId) and visibleId(hourId) and #rows()==2,
        "the initial newest tab shows active and under-one-hour groups")
    checkTabs(p,pane,{"Last hour","Recent","Earlier"},1)
    recent:Click()
    check(recent.selected and #rows()==2 and visibleId(recentId),"exactly one hour is Recent")
    earlier:Click()
    check(earlier.selected and #rows()==1 and visibleId(earlyId),"exactly twenty-four hours is Earlier")
    for _,example in ipairs({
        {hour,"The player is currently targeted or under your cursor, or the encounter ended less than 1 hour ago."},
        {recent,"The encounter ended at least 1 hour ago and less than 24 hours ago."},
        {earlier,"The encounter ended at least 24 hours ago."},
    }) do
        local tab=example[1]
        check(s:routePointer({tab},"OnEnter")==tab and e.GameTooltip:GetOwner()==tab
            and e.GameTooltip:GetText()==example[2],"hover explains the English tab range")
        s:fire(tab,"OnLeave")
        check(not e.GameTooltip:IsShown(),"leaving a tab clears its tooltip")
    end

    assert(pane:Refresh(hourId))
    local selected=assert(visibleId(hourId))
    check(selected.selected and action:IsVisible() and action:IsEnabled(),"an exact saved group enables its detail action")
    s:fire(action,"OnMouseDown","LeftButton")
    now=now+1
    pane:Refresh()
    check(recent.selected and visibleId(hourId).selected and not visibleId(recentId),"a visible exact selection follows the hour boundary")
    action:Click()
    check(p.Shell.section=="encounters","an action pressed in the previous time tab expires when the selection moves")
    assert(pane:Refresh(recentId))
    check(earlier.selected and visibleId(recentId).selected,"the previous Recent group crosses into Earlier at 24 hours")

    s:routePointer({earlier},"OnEnter")
    e.GetServerTime=function() return nil end
    pane:Refresh()
    check(earlier.selected and earlier.label:GetText()=="Ended" and visibleId(recentId).selected
        and not e.GameTooltip:IsShown(),"the third tab retains the selected completed group and clears old help when the clock is lost")
    checkTabs(p,pane,{"Last hour","Recent","Ended"},3)
    s:routePointer({earlier},"OnEnter")
    check(e.GameTooltip:GetText()=="The current time is unavailable. This tab shows completed encounters of unknown age.",
        "the Ended tab explains unavailable ages")
    recent:Click()
    check(recent.selected and #rows()==0 and not action:IsVisible(),"manual selection keeps an empty tab and clears previous details")
    pane:Refresh()
    check(recent.selected,"an unchanged refresh preserves an empty manual tab")
    hour:Click()
    check(#rows()==1 and visibleId(activeId),"active groups stay accessible without a clock")
    e.GetServerTime=function() return now end
    pane:Refresh()
    check(hour.selected and earlier.label:GetText()=="Earlier","clock recovery restores Earlier and keeps the manual tab")

    local oldest=record(60,now-8000)
    for i=61,70 do record(i,now-3600-i) end
    local _,_,byId=ledger.groups(3,now)
    p.Shell.SetSection("friend")
    p.Shell.OpenEncounter({id=oldest,key=byId[hourId].episodeKeys[hourId]},function() return true end)
    check(p.Shell.section=="friend","a mismatched place/identity cannot route a hidden pane")
    p.Shell.OpenEncounter({id=oldest,key=byId[oldest].episodeKeys[oldest]},function() return false end)
    check(p.Shell.section=="friend","a lost banner owner cannot route a hidden pane")
    p.Shell.OpenEncounter({id=oldest,key=byId[oldest].episodeKeys[oldest]},function() return true end)
    check(recent.selected and visibleId(oldest).selected and prev:IsEnabled(),
        "exact navigation opens a hidden pane on the requested tab and later page")
    s:routePointer({recent,pane},"OnMouseWheel",1)
    check(recent.selected and not visibleId(oldest) and not action:IsVisible(),
        "wheel paging stays in the same tab and clears the off-page selection")
    while prev:IsEnabled() do prev:Click() end
    check(recent.selected and not prev:IsEnabled(),"Previous stops at the tab's first page")
    checkFits(3,nextPage)

    local first=rows()[1]
    first.time.IsTruncated=function() return true end
    s:fire(first,"OnEnter")
    s:fire(first,"OnMouseDown","LeftButton")
    assert(e.GameTooltip:GetOwner()==first)
    nextPage:Click()
    first:Click()
    check(not first.selected and not e.GameTooltip:IsShown() and rows()[1]==first,
        "paging reuses a row and cancels its old press and owned tooltip")
    local anchor=rows()[1].entry.row.id
    record(71,now-3600)
    pane:Refresh()
    check(visibleId(anchor),"passive insertion keeps the previous first visible group in view")
    hour:Click()
    recent:Click()
    check(visibleId(anchor) and rows()[1].entry.key~=nil,"switching tabs retains the page cursor for each tab")

    first=rows()[1]
    anchor=first.entry.row.id
    s:fire(first,"OnMouseDown","LeftButton")
    p.ShowTooltip(e.UIParent,"Other tooltip")
    pane:SetSize(380,500)
    pane:Arrange(380)
    first:Click()
    check(not first.selected and e.GameTooltip:GetOwner()==e.UIParent and e.GameTooltip:IsShown()
        and visibleId(anchor),"resizing cancels an old press, preserves another tooltip and keeps the leading group visible")
    -- The compact and wide layouts both reserve footer space even when no row is selected.
    prev:Click()
    prev:Click()
    checkFits(2,nextPage)
    pane:SetSize(380,730)
    pane:Arrange(380)
    checkFits(5,nextPage)
    pane:SetSize(1040,608)
    pane:Arrange(1040)
    checkFits(8,nextPage)
    first=rows()[1]
    s:fire(first,"OnEnter")
    s:fire(first,"OnMouseDown","LeftButton")
    pane:Hide()
    pane:Show()
    first:Click()
    check(not first.selected and not e.GameTooltip:IsShown(),"hiding Encounters clears pending row input")

    s.region(4); A.region=4
    pane:Refresh()
    check(hour.selected and #rows()==0 and not prev:IsVisible() and not action:IsVisible(),
        "an empty new region starts in Last hour with cleared paging and selection")
    s.region(3); A.region=3
    pane:Refresh()
    check(hour.selected and visibleId(activeId),"returning to a region chooses its newest populated tab")
end

do
    local p,s,e,A=fresh()
    local now=100000
    e.GetServerTime=function() return now end
    local saved=s:add("First Person","first")
    local former=s:add("Former Friend","former",nil,"friend")
    assert(A.store.observe(former.id,3,former.fullName,former.guid,"Target",now,"WARLOCK",nil))
    assert(A.store.move(former.id,"blacklist",now,{"other"}))
    A.refresh()
    assert(A.store.observeBlacklist(saved.id,{region=3,name=saved.fullName,guid=saved.guid,class="MAGE",faction="Horde",
        source="Target",at=100}))
    A.refresh()
    local ledger=A.encounterLedger
    local function record(player,guid,at)
        local id=assert(ledger.start({id=player.id,name=player.fullName,guid=guid},3,at))
        ledger.observe(id,true,false,0,"Durotar")
        ledger.stop(id,0)
        return id
    end
    local unknown=record(saved,"wrong-guid",now-86400)
    local oldClass=record(former,former.guid,now-10)
    local exact=record(saved,saved.guid,now-5)
    e.UnitClass=function() error("rendering encounters must not scan units") end
    local colors={MAGE={r=.2,g=.6,b=.9},WARLOCK={r=.6,g=.4,b=.8}}
    e.C_ClassColor={GetClassColor=function(class) return colors[class] end}
    p.Toggle()
    p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    local function row(id)
        for _,child in ipairs(pane.children) do
            if child.entry and child:IsVisible() and child.entry.row.id==id then return child end
        end
    end
    local hour,earlier
    for _,child in ipairs(pane.children) do
        if child.kind=="Button" and child.label:GetText()=="Last hour" then hour=child end
        if child.kind=="Button" and child.label:GetText()=="Earlier" then earlier=child end
    end
    local neutral=p.colors.text[1]
    local slot=row(exact)
    local function selectedName()
        local caption=assert(visibleField(pane,function(text) return text=="Last 3 Encounters" end))
        return assert(visibleField(caption:GetParent(),function(text) return text==saved.fullName end))
    end
    check(slot.name.textColor[1]==.2 and row(oldClass).name.textColor[1]==.6,
        "Encounters uses exact durable class evidence from Blacklist sightings and former Friends")
    local colorReads=0
    e.C_ClassColor.GetClassColor=function(class) colorReads=colorReads+1; return colors[class] end
    assert(pane:Refresh(exact))
    check(selectedName().textColor[1]==.2 and colorReads==2,
        "the selected Encounter title uses its row's validated color without another native color read")
    earlier:Click()
    check(row(unknown)==slot and slot.name.textColor[1]==neutral and slot.time:GetText():match("^Unknown · "),
        "a reused row with the same name but a conflicting GUID cannot inherit class or faction")
    hour:Click()
    assert(pane:Refresh(exact))
    colors.MAGE=setmetatable(s.secret,{__index=function() error("protected color accessed") end})
    pane:Refresh()
    check(slot.name.textColor[1]==neutral and selectedName().textColor[1]==neutral,
        "restricted native class colors restore readable name ink in the row and selected title")
    colors.MAGE={r=.2,g=.6,b=.9}
    pane:Refresh()
    check(slot.name.textColor[1]==.2 and selectedName().textColor[1]==.2,
        "readable verified color can return on refresh without changing selection")
    assert(A.store.observeBlacklist(saved.id,{region=3,name=saved.fullName,guid=saved.guid,class="WARLOCK",
        source="Target",at=101}))
    A.refresh()
    pane:Refresh()
    check(slot.name.textColor[1]==.6 and selectedName().textColor[1]==.6,
        "replacing saved class evidence repaints the selected title without changing its layout")
    assert(A.store.observeBlacklist(saved.id,{region=3,name=saved.fullName,guid=saved.guid,class="MAGE",
        source="Target",at=102}))
    A.refresh()
    e.C_ClassColor.GetClassColor=function(class)
        if class=="MAGE" then earlier:Click(); assert(pane:Refresh(unknown)) end
        return colors[class]
    end
    pane:Refresh()
    check(earlier.selected and row(unknown)==slot and slot.name.textColor[1]==neutral
        and selectedName().textColor[1]==neutral and slot.time:GetText():match("^Unknown · "),
        "a native color returned after tab navigation cannot repaint a rebound row or title")
    e.C_ClassColor.GetClassColor=function(class) return colors[class] end
    hour:Click()
    assert(pane:Refresh(exact))
    local removed
    e.C_ClassColor.GetClassColor=function(class)
        if class=="MAGE" then removed=A.store.delete(saved.id,3,saved.fullName,saved.guid) end
        return colors[class]
    end
    pane:Refresh()
    check(removed and row(exact)==slot and slot.name.textColor[1]==.2 and selectedName().textColor[1]==.2,
        "losing the saved record during a native color read keeps the encounter's own class color in row and title")
    e.C_ClassColor.GetClassColor=function(class) return colors[class] end
    local replacement=s:add(saved.fullName,"replacement")
    assert(A.store.observeBlacklist(replacement.id,{region=3,name=replacement.fullName,guid=replacement.guid,class="WARLOCK",
        source="Target",at=100}))
    A.refresh()
    pane:Refresh()
    check(row(exact)==slot and slot.name.textColor[1]==.2 and selectedName().textColor[1]==.2,
        "a newly saved matching name with a different ID and GUID cannot recolor retained history")
end

do
    local recent={id=1,playerId=1,region=3,name="First Person",guid="first",zone="Durotar",
        startedAt=100,lastObservedAt=100,endedAt=100,target=true}
    local p,s,e=fresh(nil,nil,{version=1,nextId=2,regions={[3]={recent}}})
    e.GetServerTime=function() return 3700 end
    p.Toggle()
    p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    local chosen
    for _,child in ipairs(pane.children) do
        if child.kind=="Button" and child.selected and child.label:IsShown() then chosen=child.label:GetText() end
    end
    check(chosen=="Recent","the initial tab skips a newer window with no rows")
end

for _,unavailable in ipairs({false,function() error("input setter unavailable") end}) do
    local p,s,e=fresh()
    local create=e.CreateFrame
    e.CreateFrame=function(kind,...)
        local frame=create(kind,...)
        if kind=="Button" then frame.SetMouseMotionEnabled=unavailable end
        return frame
    end
    p.Toggle()
    p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    local hour,recent
    for _,child in ipairs(pane.children) do
        if child.kind=="Button" and child.label:GetText()=="Last hour" then hour=child end
        if child.kind=="Button" and child.label:GetText()=="Recent" then recent=child end
    end
    check(hour and recent and hour:IsVisible() and hour.selected,"tabs and defaults work without mouse-motion help")
    s:routePointer({recent},"OnEnter")
    recent:Click()
    check(recent.selected and not e.GameTooltip:IsShown(),"a missing or denied motion setter keeps tab clicks available")
end

for _,initialClockAvailable in ipairs({true,false}) do
    local p,s,e,A=fresh()
    local first=s:add("First Person","first")
    local second=s:add("Second Person","second")
    e.GetRealZoneText=function() return "Durotar" end
    e.IsControlKeyDown=function() return true end
    s:set("target",first.fullName,first.guid,true)
    s.advance(1)
    local wallClock=e.GetServerTime
    if not initialClockAvailable then e.GetServerTime=function() return nil end end
    s:set("target",second.fullName,second.guid,true)
    e.GetServerTime=wallClock
    if not initialClockAvailable then s:event("PLAYER_TARGET_CHANGED") end
    local active=A.encounterLedger.snapshot(3,101).Now
    local episode=assert(active[1])
    assert(episode.playerId==second.id and not episode.endedAt)
    s:set("target",nil,nil,true)
    s:tick(5)
    check(episode.endedAt==101,"the queued target is persisted before the first banner fades")
    s:tick(2.5)
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.character:GetText()==second.fullName,"the ended sighting still displays within the queue lifetime")
    local function clickBanner()
        s:routePointer({live},"OnMouseDown","LeftButton")
        s:routePointer({live},"OnMouseUp","LeftButton")
    end
    s.region(e.secret)
    clickBanner()
    check(not p.Shell.window,"an unavailable region blocks encounter navigation")
    s.region(3)
    e.GetServerTime=function() return nil end
    clickBanner()
    local selected
    for _,row in ipairs(p.Shell.encounters.children) do
        if row.entry and row.selected and row:IsShown() then selected=row.entry end
    end
    check(selected and selected.row==episode and selected.section=="Ended",
        "a queued alert opens its exact ended row even with the current wall clock unavailable")
end

do
    local p,s,e=fresh()
    local first=s:add("First Person","first")
    local second=s:add("Second Person","second")
    e.IsControlKeyDown=function() return true end
    s:set("target",first.fullName,first.guid,true)
    local wallClock=e.GetServerTime
    e.GetServerTime=function() return nil end
    s.advance(1)
    s:set("target",second.fullName,second.guid,true)
    s:set("target",nil,nil,true)
    s:tick(5)
    e.GetServerTime=wallClock
    s:set("target",second.fullName,second.guid,true)
    s:tick(2.5)
    local live=e.WhowhoBlacklistLiveBanner
    s:routePointer({live},"OnMouseDown","LeftButton")
    s:routePointer({live},"OnMouseUp","LeftButton")
    check(shown(live) and live.character:GetText()==second.fullName and not p.Shell.window,
        "an unrecorded queued warning still displays without borrowing a later episode's navigation")
end

for _,isRepeat in ipairs({false,true}) do
    local p,s,e,A=fresh()
    local player=s:add("First Person","first")
    local zone="Durotar"
    e.GetRealZoneText=function() return zone end
    e.IsControlKeyDown=function() return true end
    s:set("target",player.fullName,player.guid,true)
    if isRepeat then
        s:set("target",nil,nil,true)
        s:tick(33)
        zone="Orgrimmar"
        s:set("target",player.fullName,player.guid,true)
    end
    local live=e.WhowhoBlacklistLiveBanner
    local episode=assert(A.encounterLedger.snapshot(3,100).Now[1])
    s:set("target",nil,nil,true)
    s:tick(5.5)
    check(shown(live) and s:routePointer({live},"OnMouseDown","LeftButton")==live,
        "a displayed warning remains clickable after its exact episode ends in the same place")
    zone="The Barrens"
    s:event("ZONE_CHANGED_NEW_AREA")
    s:set("target",player.fullName,player.guid,true)
    local _,_,byId=A.encounterLedger.groups(3,e.GetServerTime())
    check((isRepeat and not byId[episode.id]) or (not isRepeat and byId[episode.id].row.zone==zone),
        "the short repeat either loses the old alias or remaps the counted ID to the new place")
    s:fire(live,"OnMouseUp","LeftButton")
    s:routePointer({live},"OnMouseDown","LeftButton")
    s:routePointer({live},"OnMouseUp","LeftButton")
    check(shown(live) and not p.Shell.window,
        "the old warning remains visible while its invalidated click opens nothing")
    s:set("target",nil,nil,true)
    s:tick(5)
    s:set("target",player.fullName,player.guid,true)
    check(not shown(live),"the warning fades normally and losing navigation does not reset cooldown")
end

for _,oldGroupSurvives in ipairs({false,true}) do
    local p,s,e=fresh()
    local player=s:add("First Person","first")
    local zone="Durotar"
    e.GetRealZoneText=function() return zone end
    e.IsControlKeyDown=function() return true end
    if oldGroupSurvives then
        s:set("target",player.fullName,player.guid,true)
        s:set("target",nil,nil,true)
        s:tick(601)
    end
    zone="The Barrens"
    s:set("target",player.fullName,player.guid,true)
    local live=e.WhowhoBlacklistLiveBanner
    s:routePointer({live},"OnMouseDown","LeftButton")
    s:routePointer({live},"OnMouseUp","LeftButton")
    local pane=p.Shell.encounters
    local function selected()
        for _,row in ipairs(pane.children) do
            if row.entry and row.selected and row:IsShown() then return row.entry end
        end
    end
    assert(selected().row.zone==zone)
    zone="Durotar"
    s:event("ZONE_CHANGED_NEW_AREA")
    pane:Refresh()
    check(selected().row.zone==zone,"the open selection follows the same physical episode's verified place")
    s:set("target",nil,nil,true)
    s:tick(5.5)
    zone="Orgrimmar"
    s:event("ZONE_CHANGED_NEW_AREA")
    s:set("target",player.fullName,player.guid,true)
    pane:Refresh()
    local group=selected()
    check(not group,"an invalidated warning releases its selection even when older encounters exist")
end

for _,worldExit in ipairs({false,true}) do
    local p,s,e=fresh()
    local player=s:add("First Person","first")
    local zone="Durotar"
    e.GetRealZoneText=function() return zone end
    e.IsControlKeyDown=function() return true end
    s:set("target",player.fullName,player.guid,true)
    local live=e.WhowhoBlacklistLiveBanner
    s:routePointer({live},"OnMouseDown","LeftButton")
    s:routePointer({live},"OnMouseUp","LeftButton")
    local pane=p.Shell.encounters
    local function selected()
        for _,row in ipairs(pane.children) do
            if row.entry and row.selected and row:IsShown() then return row.entry.row end
        end
    end
    local original=assert(selected())
    assert(original.zone==zone and not original.endedAt)
    if not worldExit then p.Toggle() end
    zone="Orgrimmar"
    s.advance(1)
    s:event("ZONE_CHANGED_NEW_AREA")
    if worldExit then
        s:event("PLAYER_LEAVING_WORLD")
        pane:Refresh()
    else
        s:set("target",nil,nil,true)
        s:tick(5.5)
        p.Toggle()
    end
    local row=selected()
    check(row and row.id==original.id and row.zone==zone and row.endedAt==101,
        "selection keeps the same episode when its place changes and it ends before repaint")
end

do
    local p,s,e,A=fresh()
    local player=s:add("First Person","first")
    local zone="Durotar"
    e.GetRealZoneText=function() return zone end
    e.IsControlKeyDown=function() return true end
    s:set("target",player.fullName,player.guid,true)
    s:set("target",nil,nil,true)
    s:tick(33)
    zone="Orgrimmar"
    s:set("target",player.fullName,player.guid,true)
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live),"the history throttle does not suppress an otherwise eligible fresh banner")
    local function clickBanner()
        s:routePointer({live},"OnMouseDown","LeftButton")
        s:routePointer({live},"OnMouseUp","LeftButton")
    end
    local function selectedRow()
        for _,child in ipairs(p.Shell.encounters.children) do if child.entry and child.selected then return child end end
    end
    clickBanner()
    local row=selectedRow()
    check(row and row.entry.row.playerId==player.id and row.entry.row.zone==zone
        and not row.entry.row.endedAt and row.count:GetText()=="1 encounter",
        "Ctrl-click opens the moved group of the exact active, uncounted episode")
    s:set("target",nil,nil,true)
    s:tick(5)
    check(shown(live),"the qualifying banner can outlive the physical episode's absence grace")
    clickBanner()
    row=selectedRow()
    check(row and row.entry.row.playerId==player.id and row.entry.row.zone==zone and row.entry.row.endedAt==133
        and #e.WhowhoEncounterDB.regions[3]==1,"Ctrl-click still resolves the exact episode after it is coalesced into storage")
    local groups=A.encounterLedger.groups(3,138)
    check(#groups==1 and groups[1].count==1,"the coalesced zone change leaves no stale-place display row")
end

do
    local p,s,e,A=fresh()
    p.Toggle()
    p.Shell.SetSection("encounters")
    local ledger,pane=A.encounterLedger,p.Shell.encounters
    local player={id=1,name="Élodie Pâlemont",guid="one"}
    local zone="The Royal Exchange of the Silvermoon City Guard"
    local first=ledger.start(player,3,100)
    ledger.observe(first,true,false,0,zone)
    ledger.stop(first,0)
    local later=ledger.start(player,3,700)
    ledger.observe(later,true,false,0,zone)
    assert(pane:Refresh(later))
    local function verifyCells(expectHeader)
        local selected,header
        for _,child in ipairs(pane.children) do
            if child.entry and child.selected then selected=child end
            if not child.entry and child.count and child.count:GetText()=="Count" then header=child end
        end
        local name,time,count=selected.name,selected.time,selected.count
        check(header and header:IsShown()==expectHeader and name:GetStringHeight()<=name:GetHeight()
            and count:GetStringWidth()<=count:GetWidth()
            and count:GetText()==(expectHeader and "2" or "2 encounters")
            and time:GetText()==(expectHeader and "" or "Unknown · ")..e.date("%d/%m/%Y %H:%M",700).." · "..zone
            and selected:GetWidth()==(expectHeader and header:GetWidth() or pane:GetWidth()-48),
            "the grouped row fits its list and preserves full names, places and counts")
        local rulePoint,ruleLeft=selected.rule:GetPoint()
        local ruleEnd,ruleRight=selected.rule:GetPoint(2)
        local fillPoint,fillLeft,fillTop=selected.background:GetPoint()
        local fillEnd,fillRight,fillBottom=selected.background:GetPoint(2)
        local edgePoint,edgeFill,edgeTop=selected.leadingEdge:GetPoint()
        local edgeEnd,edgeEndFill,edgeBottom=selected.leadingEdge:GetPoint(2)
        check(selected.rule:GetParent()==selected and rulePoint=="TOPLEFT" and ruleLeft==6
            and ruleEnd=="TOPRIGHT" and ruleRight==-6
            and fillPoint=="TOPLEFT" and fillLeft==6 and fillTop==-4
            and fillEnd=="BOTTOMRIGHT" and fillRight==-6 and fillBottom==4,
            "row divider and fill use the roster insets")
        check(selected.leadingEdge:IsShown() and selected.leadingEdge:GetWidth()==3
            and edgePoint=="TOPLEFT" and edgeFill==selected.background and edgeTop=="TOPLEFT"
            and edgeEnd=="BOTTOMLEFT" and edgeEndFill==edgeFill and edgeBottom=="BOTTOMLEFT",
            "the selection mark shares the fill's left edge and height")
        local namePoint,nameX,nameY=name:GetPoint()
        local timePoint,timeX,timeY=time:GetPoint()
        local countPoint,countX,countY=count:GetPoint()
        if expectHeader then
            check(namePoint=="LEFT" and timePoint=="LEFT" and countPoint=="LEFT" and nameX==22
                and nameY==0 and timeY==0 and countY==0
                and timeX==nameX+name:GetWidth()+12 and countX==timeX+time:GetWidth()+12
                and header.name:GetWidth()==name:GetWidth() and header.time:GetWidth()==time:GetWidth()
                and header.count:GetWidth()==count:GetWidth() and header.count.justifyH=="CENTER" and count.justifyH=="CENTER"
                and select(2,header.name:GetPoint())==nameX and select(2,header.time:GetPoint())==timeX
                and header.faction:GetText()=="Faction" and selected.faction:GetText()=="Unknown"
                and selected.faction:GetWidth()==header.faction:GetWidth()
                and select(2,selected.faction:GetPoint())==countX+count:GetWidth()+12
                and select(2,selected.faction:GetPoint())+selected.faction:GetWidth()<=selected:GetWidth(),
                "wide headers align four bounded columns and center the count")
        else
            check(namePoint=="TOPLEFT" and timePoint=="TOPLEFT" and countPoint=="TOPRIGHT" and nameX==22 and nameX==timeX and countX==-12
                and countY==nameY and -timeY>=name:GetHeight() and -timeY+time:GetHeight()<=selected:GetHeight()
                and name:GetWidth()+count:GetWidth()<selected:GetWidth() and count.justifyH=="RIGHT",
                "compact Last seen wraps beneath the name and right-aligned count")
        end
        e.GameTooltip:Hide()
        s:fire(selected,"OnEnter")
        check(e.GameTooltip:IsShown()==(time:GetStringHeight()>time:GetHeight()),
            "only overflowing date and place text needs a hover tooltip")
        s:fire(selected,"OnLeave")
        name.IsTruncated=function() return true end
        s:fire(selected,"OnEnter")
        check(e.GameTooltip:IsShown() and e.GameTooltip:GetText():find(player.name,1,true),
            "hover recovers the exact text when the native widget reports clipping")
        s:fire(selected,"OnLeave")
        name.IsTruncated=nil
    end
    verifyCells(false)
    e.UIParent:SetSize(1280,800)
    p.Shell.Layout()
    verifyCells(true)
end

do
    local p,s,e,A=fresh()
    local zone,raid,group="Durotar"
    e.GetRealZoneText=function() return zone end
    e.UnitInRaid=function() return raid end
    e.UnitInParty=function() return group end
    s:add("Border Person","border")
    s:set("target","Border Person","border",true)
    local ledger=A.encounterLedger
    local row=ledger.snapshot(3,100).Now[1]
    check(row.lastObservedAt==100 and row.zone=="Durotar","the initial time and zone describe one observation")
    s:tick(70)
    zone,raid="Orgrimmar",1
    s:event("ZONE_CHANGED_NEW_AREA")
    check(ledger.snapshot(3,170).Now[1]==row and row.lastObservedAt==170 and row.zone=="Orgrimmar"
        and not row.groupContext,"a continuous target gets the new zone on the zone event, even within the same second")

    zone=s.secret
    s.advance(1)
    local getTime=e.GetTime
    e.GetTime=function() return nil end
    s:event("ZONE_CHANGED_NEW_AREA")
    check(row.lastObservedAt==170 and row.zone=="Orgrimmar","an unstamped event keeps the previous observation pair")
    e.GetTime=getTime
    s:event("ZONE_CHANGED_NEW_AREA")
    check(row.lastObservedAt==171 and not row.zone and row.groupContext=="Raid",
        "an unavailable zone falls back to exact raid membership at the same timestamp")
    zone,raid,group="  ",nil,true
    s.advance(1)
    s:event("ZONE_CHANGED_NEW_AREA")
    check(row.lastObservedAt==172 and not row.zone and row.groupContext=="Group",
        "the next observation replaces raid context with exact group membership")
    zone,group=nil,s.secret
    s.advance(1)
    s:event("ZONE_CHANGED_NEW_AREA")
    check(row.lastObservedAt==173 and not row.zone and not row.groupContext,
        "an observation without a readable place clears the previous fallback")
    ledger.observe(row.id,true,false,72,"Durotar")
    check(row.lastObservedAt==173 and not row.zone,"older evidence cannot overwrite the paired observation")

    zone="Caverns of Time"
    s.advance(1)
    s:event("ZONE_CHANGED_NEW_AREA")
    s.advance(66)
    s:set("target",nil,nil,true)
    s:tick(5)
    p.Toggle()
    p.Shell.SetSection("encounters")
    check(p.Shell.encounters:Refresh(row.id) and row.endedAt==240,
        "the inactive row still opens by ID and records its actual end")
    local pane=p.Shell.encounters
    local caption=assert(visibleField(pane,function(text) return text=="Last 3 Encounters" end))
    local function fact(text)
        return visibleField(caption:GetParent(),function(value) return value==text end)
    end
    check(not fact("Sources") and not fact("Mouseover") and not fact("Target"),"detection methods stay out of encounter details")
    local displayed=fact(e.date("%d/%m/%Y %H:%M",100).." · Physical encounter")
    check(displayed and fact(e.date("%H:%M",174)) and fact("Caverns of Time")
        and fact("Ended "..e.date("%d/%m/%Y %H:%M",240).." · Faction: Unknown"),
        "the detail grid and footer distinguish observed time, place, and end time")
    check(p.Shell.encounters:GetWidth()==380 and displayed:GetStringHeight()<=displayed:GetHeight(),
        "the selected detail fits all timestamps at the minimum pane width")
end

do
    local p,s,e=fresh()
    local player=s:add("First Person","first")
    e.GetRealZoneText=function() return "Durotar" end
    s:set("target",player.fullName,player.guid,true)
    p.Toggle()
    p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    local row
    for _,child in ipairs(pane.children) do
        if child.entry then row=child; break end
    end
    assert(row)
    row.time.IsTruncated=function() return true end
    s:fire(row,"OnEnter")
    local old=row.time:GetText()
    assert(e.GameTooltip:IsShown() and e.GameTooltip:GetOwner()==row and e.GameTooltip:GetText()==old)
    s:fire(row,"OnMouseDown","LeftButton")
    s.advance(65)
    s:event("ZONE_CHANGED_NEW_AREA")
    pane:Refresh()
    check(row.time:GetText()~=old and not e.GameTooltip:IsShown(),
        "a same-place repaint dismisses the owned tooltip when its clipped Last seen changes")
    row:Click()
    check(row.selected,"the same-place repaint preserves a pending row click")
    s:fire(row,"OnEnter")
    check(e.GameTooltip:GetText()==row.time:GetText(),"hovering again shows the current Last seen")
    p.ShowTooltip(e.UIParent,"Other tooltip")
    s.advance(65)
    s:event("ZONE_CHANGED_NEW_AREA")
    pane:Refresh()
    check(e.GameTooltip:IsShown() and e.GameTooltip:GetOwner()==e.UIParent,
        "a same-place repaint preserves another tooltip owner's content")
end

do
    local zone="The Caverns of Time | South Entrance"
    local function observation(id,at,place)
        return {id=id,region=3,playerId=1,name="First Person",guid="first",target=true,
            startedAt=at,lastObservedAt=at,endedAt=at,zone=place}
    end
    local older=observation(1,30,"Orgrimmar")
    older.endedAt=96
    local exact=observation(2,60,zone)
    local badGuid=observation(3,70,"Durotar")
    badGuid.guid="wrong"
    local badName=observation(4,71,"Mulgore")
    badName.name="First Other"
    local badId=observation(5,72,"Feralas")
    badId.playerId=42
    local badRegion=observation(6,73,"Tanaris")
    badRegion.region=4
    local history={version=1,nextId=7,regions={[3]={older,exact,badGuid,badName,badId},[4]={badRegion}}}
    local p,s,e,A=fresh(nil,nil,history)
    local saved=s:add("First Person","first")
    local function dateText(at) return e.date("%d/%m/%Y %H:%M",at) end
    p.Toggle()
    local S=p.Shell
    S.SetSection("blacklist")
    local before=s.reads()
    S.rows[1]:Click()
    local field=S.detail.observation
    check(S.layoutMode=="compact" and S.selectedId==saved.id and S.details:IsVisible()
        and not S.checkStatus:IsShown() and not S.checkStatus:IsEnabled(),
        "compact Blacklist detail hides the Friend status action")
    check(S.detail.observationLabel:GetText()=="Last seen" and field:IsVisible()
        and field:GetText()==dateText(60).." · The Caverns of Time || South Entrance" and s.reads()==before,
        "selecting a saved entry uses its latest retained observation time and zone without a unit search")
    local _,_,fieldY=field:GetPoint()
    local _,_,notesY=S.detail.noteEdge:GetPoint()
    local _,_,factionY=S.detail.factionLabel:GetPoint()
    check(field.SetWordWrapArgs[1] and fieldY<notesY-S.detail.noteEdge:GetHeight()
        and factionY<fieldY-field:GetStringHeight(),
        "compact Blacklist positions Last seen between the note and faction without overlap")

    e.GetRealZoneText=function() return "Ashenvale" end
    s.advance(22)
    s:set("target","First Person","first",true)
    check(field:GetText()==dateText(122).." · Ashenvale",
        "the visible detail updates on a newer physical observation")
    p.Toggle()
    e.GetRealZoneText=function() return nil end
    e.UnitInParty=function() return true end
    s.advance(60)
    s:event("ZONE_CHANGED_NEW_AREA")
    before=s.reads()
    p.Toggle()
    check(field:GetText()==dateText(182) and s.reads()==before,
        "reopening shows the latest time alone when its observation lacks a zone")
    s:event("PLAYER_LOGOUT")
    local restored,rs,re=fresh(nil,nil,e.WhowhoEncounterDB)
    rs:add("First Person","first")
    re.UIParent:SetSize(1280,800)
    restored.Toggle()
    local R=restored.Shell
    R.SetSection("blacklist"); R.rows[1]:Click()
    check(R.layoutMode~="compact" and R.detail.observation:IsVisible()
        and R.detail.observation:GetText()==re.date("%d/%m/%Y %H:%M",182)
        and not R.checkStatus:IsVisible(),
        "wide Blacklist keeps the date of a persisted zone-less observation")

    assert(A.delete(saved))
    local replacement=s:add("First Person","first")
    check(replacement.id~=saved.id,"re-add has a fresh record ID")
    S.backButton:Click()
    S.rows[1]:Click()
    check(S.selectedId==replacement.id and not field:IsShown() and field:GetText()=="",
        "a re-added exact name and GUID cannot inherit the deleted entry's observation")
end

do
    local p,s,e,A=fresh()
    s:add("First Person","first")
    s:set("target","First Person","first",true)
    local ledger=A.encounterLedger
    local first=ledger.snapshot(3,100).Now[1]
    s.units.target.restricted=true
    s:event("PLAYER_TARGET_CHANGED")
    s:tick(5)
    check(first.endedAt==100,"an unavailable sole source cannot assert an ongoing encounter indefinitely")
    s.units.target.restricted=false
    s:event("PLAYER_TARGET_CHANGED")
    check(not ledger.snapshot(3,105).Now[1].endedAt and not shown(e.WhowhoBlacklistLiveBanner),
        "fresh exact evidence can start history without rearming a continuous alert")
    s:tick(1)
    e.IsInInstance=function() return true,"party" end
    s:event("ZONE_CHANGED_NEW_AREA")
    check(ledger.snapshot(3,106).Now[1].endedAt==106,"instance suspension closes active evidence")
    s:tick(20)
    s:event("PLAYER_TARGET_CHANGED")
    check(#e.WhowhoEncounterDB.regions[3]==1,"short repeats and suspended events add no count")
end

do
    local p,s,e,A=fresh()
    local first=s:add("First Person","first")
    local second=s:add("Second Person","second")
    local ctrl=false
    e.IsControlKeyDown=function() return ctrl end
    e.GetRealZoneText=function() return "Orgrimmar" end
    s:set("target","First Person","first",true)
    local live=e.WhowhoBlacklistLiveBanner
    local function modifier(value)
        ctrl=value
        s:event("MODIFIER_STATE_CHANGED","LCTRL",value and 1 or 0)
    end
    local function press(widgetEvent,button)
        return s:routePointer({live},widgetEvent,button or "LeftButton")
    end
    check(press("OnMouseDown")==live,"a visible alert takes the mouse without Ctrl")
    press("OnMouseUp")
    check(not p.Shell.window,"a left click without Ctrl opens nothing")
    modifier(true)
    check(press("OnMouseDown")==live,"holding Ctrl keeps the live alert hit target")
    modifier(false)
    modifier(true)
    press("OnMouseUp")
    check(not p.Shell.window,"releasing Ctrl cancels a pending alert click")

    press("OnMouseDown")
    s:set("mouseover","Second Person","second",true)
    s:tick(8.5)
    press("OnMouseUp")
    check(not p.Shell.window and live.character:GetText()=="Second Person",
        "mouse-up cannot activate a replacement banner")
    press("OnMouseDown","RightButton")
    press("OnMouseUp","RightButton")
    check(not p.Shell.window,"a right click does not navigate")
    press("OnMouseDown")
    press("OnMouseUp")
    check(p.Shell.section=="encounters" and p.Shell.window:IsShown(),
        "Ctrl plus a complete left click opens the Encounters pane")
    local action,selected
    for _,child in ipairs(p.Shell.encounters.children) do
        if child.label and child.label:GetText()=="View Blacklist entry" then action=child end
        if child.entry and child.selected then selected=child end
    end
    check(action and action:IsEnabled() and selected.name:GetText()=="Second Person"
        and selected.time:GetText()=="Unknown · "..e.date("%d/%m/%Y %H:%M",108).." · Orgrimmar"
        and not selected.source and not selected.zone,
        "the pane selection binds to the exact clicked encounter")
    s:fire(action,"OnMouseDown","LeftButton"); action:Click()
    check(p.Shell.section=="blacklist" and p.Shell.selected.id==second.id and #p.Shell.filtered==2,
        "View Blacklist entry reveals the exact current entry in the ordinary list")

    p.Shell.SetSection("encounters")
    assert(A.store.delete(second.id,3,second.fullName,second.guid))
    s:add("Second Person","replacement")
    s:fire(action,"OnMouseDown","LeftButton"); action:Click()
    check(p.Shell.section=="encounters","an old encounter cannot open a newly added same-name entry")
    p.Shell.encounters:Refresh()
    check(not action:IsEnabled() and A.store.get(first.id)~=nil,"the stale action visibly disables without altering other entries")
    s:event("PLAYER_LEAVING_WORLD")
    p.Shell.encounters:Refresh()
    check(selected.time:GetText()=="Unknown · "..e.date("%d/%m/%Y %H:%M",108).." · Orgrimmar",
        "the completed observation shows its date and zone in the same field")
end

do
    local p,s,e,A=fresh()
    local cases={{"Zone Person","zone","Orgrimmar"},{"Raid Person","raid","Raid"},
        {"Group Person","group","Group"},{"Unknown Person","unknown","Unknown"}}
    local reads=0
    e.GetRealZoneText=function()
        return s.units.target.guid=="zone" and "Orgrimmar" or s.secret
    end
    e.UnitInRaid=function(unit)
        check(unit=="target","raid context is checked only for the observed unit")
        reads=reads+1
        local guid=s.units[unit].guid
        return (guid=="zone" or guid=="raid") and 1 or nil
    end
    e.UnitInParty=function(unit)
        check(unit=="target","party context is checked only for the observed unit")
        local guid=s.units[unit].guid
        return guid=="group" and true or s.secret
    end
    for _,example in ipairs(cases) do s:add(example[1],example[2]) end
    for i,example in ipairs(cases) do
        s:set("target",example[1],example[2],true)
        if i==1 then check(reads==0,"a known zone takes precedence over group checks") end
    end
    p.Toggle()
    p.Shell.SetSection("encounters")
    local displayed={}
    local pane=p.Shell.encounters
    local more
    repeat
        for _,child in ipairs(pane.children) do
            if child.kind=="Button" and child.entry and child:IsShown() then
                displayed[child.entry.row.name]=child.time:GetText():gsub("^Unknown · ","")
            elseif child.label and child.label:GetText()=="Next" then
                more=child
            end
        end
        if not more or not more:IsEnabled() then break end
        more:Click()
    until false
    for _,example in ipairs(cases) do
        check(displayed[example[1]]==e.date("%d/%m/%Y %H:%M",100).." · "..example[3],
            "Last seen displays the exact fallback for "..example[1])
    end
    s:event("PLAYER_LEAVING_WORLD")
    local _,_,_,restoredA=fresh(nil,nil,e.WhowhoEncounterDB)
    local history=restoredA.encounterLedger.snapshot(3,100).Now
    check(#history==4 and history[1].groupContext==nil and history[2].groupContext=="Group"
        and history[3].groupContext=="Raid" and history[4].zone=="Orgrimmar",
        "all verified Last seen locations survive reload without guessing missing evidence")
end

do
    local _,s,e,A=fresh()
    s:add("Original Person","original")
    s:add("Replacement Person","replacement")
    e.UnitInRaid=function()
        if s.units.target.guid=="original" then
            s:set("target","Replacement Person","replacement",true)
            return 1
        end
    end
    s:set("target","Original Person","original",true)
    s:tick(.25)
    local rows=A.encounterLedger.snapshot(3,100).Now
    check(#rows==1 and rows[1].name=="Replacement Person" and not rows[1].groupContext,
        "nested target replacement cannot attach a stale raid result to either encounter")
end

do
    local _,s,e,A=fresh()
    s:add("Original Person","original")
    s:add("Replacement Person","replacement")
    e.GetRealZoneText=function() return "Durotar" end
    s:set("target","Original Person","original",true)
    local original=A.encounterLedger.snapshot(3,100).Now[1]
    e.GetRealZoneText=function()
        if s.units.target.guid=="original" then s:set("target","Replacement Person","replacement",true) end
        return "Orgrimmar"
    end
    s.advance(3)
    s:event("ZONE_CHANGED_NEW_AREA")
    s:tick(.25)
    local rows=A.encounterLedger.snapshot(3,103).Now
    check(#rows==2 and rows[1].name=="Replacement Person" and rows[1].zone=="Orgrimmar"
        and original.lastObservedAt==100 and original.zone=="Durotar",
        "a nested target change during the zone read leaves the prior observation intact")
end

do
    local p,s,e,A=fresh()
    p.Toggle()
    p.Shell.SetSection("encounters")
    local ledger,pane=A.encounterLedger,p.Shell.encounters
    for i,name in ipairs({"One","Two","Three","Four","Five","Six","Seven"}) do
        local id=ledger.start({id=i,name=name.." Person",guid="g"..i},3,90+i)
        ledger.observe(id,true,false,0,"Durotar")
        ledger.stop(id,0)
    end
    check(pane:Refresh(7),"the selected row opens on the first page")
    local nextPage,pageLabel
    for _,child in ipairs(pane.children) do
        if child.label and child.label:GetText()=="Next" then nextPage=child end
        if child.kind=="FontString" and child:GetText()=="1 of 3" then pageLabel=child end
    end
    assert(nextPage and pageLabel)
    nextPage:Click()
    check(pageLabel:GetText()=="2 of 3","paging can move away from a selected row")

    local newest=ledger.start({id=8,name="Eight Person",guid="g8"},3,100)
    ledger.observe(newest,true,false,0,"Orgrimmar")
    s:fire(pane,"OnUpdate",1)
    check(pageLabel:GetText()=="2 of 3","a background encounter update preserves the current page")
    local _,_,byId=ledger.groups(3,100)
    p.Shell.OpenEncounter({id=newest,key=byId[newest].episodeKeys[newest]},function() return true end)
    local function visibleSelection(id)
        for _,child in ipairs(pane.children) do
            if child.selected and child.entry and child.entry.row.id==id and child:IsShown() then return true end
        end
    end
    check(pageLabel:GetText()=="1 of 3" and visibleSelection(newest),
        "explicit encounter navigation reveals the exact requested row")
    check(pane:Refresh(1) and pageLabel:GetText()=="3 of 3" and visibleSelection(1),
        "an explicit refresh with an ID can reveal a row on another page")
    e.GetServerTime=function() return 30*86400+96 end
    s:fire(pane,"OnUpdate",1)
    check(pageLabel:GetText()=="" and not nextPage:IsShown() and pane:Refresh(newest),
        "background retention clamps the page when the page count shrinks")
end

do
    local p,s,e,A=fresh()
    local ledger=A.encounterLedger
    for i=1,502 do
        local id=ledger.start({id=i,name="First Person",guid="test"..i},3,i)
        ledger.observe(id,true,false,0)
        ledger.stop(id,0)
    end
    local rows=e.WhowhoEncounterDB.regions[3]
    check(#rows==500 and rows[1].id==502 and rows[500].id==3,"count retention keeps the 500 newest rows")
    ledger.snapshot(3,30*86400+3)
    check(#rows==499 and rows[499].id==4,"age retention drops the entry at exactly 30 days")
    local row=rows[1]
    check(ledger.snapshot(3,nil).Ended[1]==row and not row.zone,
        "older rows without a zone remain available without guessing the current time")
    local damaged={version=1,nextId=503,regions={[3]={row,row}}}
    local _,_,restored,A2=fresh(nil,nil,damaged)
    check(not A2.encounterLedger.available() and restored.WhowhoEncounterDB==damaged,
        "duplicate persisted IDs fail closed while preserving their original saved data")

    local noncanonical={}
    for key,value in pairs(row) do noncanonical[key]=value end
    local nameWithNbsp="First\194\160Person"
    noncanonical.name=nameWithNbsp
    local history={version=1,nextId=503,regions={[3]={noncanonical}}}
    local _,_,saved,restoredA=fresh(nil,nil,history)
    check(not restoredA.encounterLedger.available() and saved.WhowhoEncounterDB==history
        and noncanonical.name==nameWithNbsp,"persisted encounter names require the exact separator")
end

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
    e.C_ClassColor={GetClassColor=function(class) return class=="MAGE" and {r=.2,g=.6,b=.9} end}
    p.Toggle()
    p.Shell.SetSection("blacklist")
    p.Shell.Select(first)
    local store=A.store
    s:set("target",first.fullName,"different-guid",true)
    s:set("mouseover","Different Name",first.guid,true)
    check(calls==0 and A.store==store,"exact saved name and GUID conflicts never read or save faction")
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
    check(p.Shell.detail.factionLabel:IsShown() and p.Shell.detail.affiliation:GetText()=="Horde",
        "selected Blacklist entry displays verified faction under its own label")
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
    check(restoredRow and restoredRow.name.textColor[1]==.2
        and restored.Shell.detail.factionLabel:IsShown() and restored.Shell.detail.affiliation:GetText()=="Horde",
        "Blacklist restores color and faction without retargeting after reload")
    local shell=restored.Shell
    restoredRow.deleteButton:Click()
    check(shell.deleteDialog:IsShown() and shell.deleteMessage.textColor[1]==.2,
        "the delete confirmation also restores the exact saved class color")
    shell.deleteCancel:Click()
    shell.SetSection("encounters")
    local pane=shell.encounters
    local row
    for _,child in ipairs(pane.children) do if child.entry and child.entry.row.playerId==first.id then row=child end end
    check(row and row.name.textColor[1]==.2 and row.count:GetText()=="1 encounter"
        and row.time:GetText():match("^Horde · .+Durotar$"),
        "compact Encounters shows the same verified class and faction beside the unchanged place and count")
    re.UIParent:SetSize(1280,800)
    shell.Layout()
    check(row.faction:IsShown() and row.faction:GetText()=="Horde" and row.count:GetText()=="1"
        and row.time:GetText():match("Durotar$"),"wide Encounters shows faction in its own column")
    local historyId=row.entry.row.id
    assert(pane:Refresh(historyId))
    local detail=visibleField(pane,function(text) return text:match("Faction: Horde$") end)
    check(detail and detail:GetStringHeight()<=detail:GetHeight(),"selected encounter details include the verified faction")
    assert(A2.delete(assert(A2.store.get(first.id))))
    local replacement=assert(A2.save(nil,"blacklist",first.fullName,"",nil,{"other"}))
    assert(pane:Refresh(historyId))
    check(replacement.id~=first.id and row.faction:GetText()=="Horde" and row.name.textColor[1]==.2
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
    local reason=assert(visibleField(caption:GetParent(),function(t) return t==A.reasonText(person.reasonIds) end))
    check(select(3,reason:GetPoint())>select(3,caption:GetPoint()),"the linked reason precedes the recent history")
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
    local point,anchor,edge,gap,lift=copy:GetPoint()
    local rosterCopy=p.Shell.rows[1].copyButton
    check(point=="LEFT" and anchor:GetText()==person.fullName and edge=="RIGHT" and gap==1 and lift==4
        and copy:GetWidth()==rosterCopy:GetWidth() and copy.icon:GetWidth()==rosterCopy.icon:GetWidth(),
        "Encounter copy aligns to the name and matches the roster control")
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

-- A match spotted while the banner is fully visible joins it, even if the shown player is gone.
local function gathering(names)
    local _,s,e,A=fresh()
    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    local list={}
    for i,name in ipairs(names) do list[i]=s:add(name,"g"..i) end
    s:set("target",list[1].fullName,list[1].guid,true)
    return s,e,A,list,e.WhowhoBlacklistLiveBanner,function() return sounds end
end
local function spot(s,record) s:set("mouseover",record.fullName,record.guid,true) end

do
    local s,e,A,list,live,sounds=gathering({"First Person","Second Person"})
    check(shown(live) and sounds()==1,"the first match alerts")
    s:tick(2)
    s:set("target",nil,nil,true)
    spot(s,list[2])
    s:tick(.25)
    s:tick(.4)
    check(live.more:GetText()=="+1 more" and live.character:GetText()=="First Person" and sounds()==1,
        "a match spotted after the shown player is gone joins the banner")
    s:tick(9)
    check(not shown(live) and sounds()==1,"the joined player never gets a banner of its own")
    s:set("mouseover",nil,nil,true)
    s:tick(8)
    spot(s,list[2])
    s:tick(1)
    check(not shown(live) and sounds()==1,"a joined player starts its banner cooldown")
    s:set("mouseover",nil,nil,true)
    s:tick(20)
    spot(s,list[2])
    s:tick(1)
    check(shown(live) and live.character:GetText()=="Second Person" and sounds()==2,
        "a joined player alerts again once the banner cooldown ends")
end

do
    local s,e,A,list,live,sounds=gathering({"First Person","Second Person","Third Person"})
    s:tick(7.25)
    spot(s,list[2])
    s:tick(.25)
    s:tick(.4)
    check(live.more:GetText()=="+1 more" and sounds()==1,"a match spotted while still fully visible joins")
    -- The join restarts the hold; fade starts 8 s after it.
    s:tick(7.75)
    spot(s,list[3])
    s:tick(.25)
    check(live.more:GetText()=="+1 more" and shown(live) and sounds()==1,"a match spotted once fading starts waits")
    s:tick(1)
    check(shown(live) and live.character:GetText()=="Third Person" and not live.more:IsShown() and sounds()==2,
        "a match that missed the visible window gets its own banner")
end

do
    local names={}
    for i=1,10 do names[i]="Person "..string.char(64+i) end
    local s,e,A,list,live,sounds=gathering(names)
    for i=2,10 do
        s:tick(.25)
        spot(s,list[i])
    end
    s:tick(.25)
    s:tick(.4)
    check(live.more:GetText()=="+8 more" and sounds()==1,"joins stop at the pending limit")
    s:tick(9)
    check(shown(live) and live.character:GetText()==list[10].fullName and not live.more:IsShown() and sounds()==2,
        "a match past the limit gets its own banner afterwards")
end

do
    local _,s,e=fresh()
    local size=1
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return size end
    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    s:add("First Person","first")
    s:add("Party Person","party")
    s:set("target","First Person","first",true)
    local live=e.WhowhoBlacklistLiveBanner
    s:tick(2)
    s:set("target",nil,nil,true)
    size=2
    s:set("party1","Party Person","party")
    s:event("GROUP_ROSTER_UPDATE")
    s:tick(.25)
    check(not live.more:IsShown(),"a roster join waits for the staged paint check")
    s:tick(.18)
    check(live.more:GetText()=="+1 more" and sounds==1,"a roster join counts after the staged paint check")
    size=1
    s:set("party1",nil)
    s:event("GROUP_ROSTER_UPDATE")
    s:tick(6)
    size=2
    s:set("party1","Party Person","party")
    s:event("GROUP_ROSTER_UPDATE")
    s:tick(.25)
    s:tick(.4)
    check(live.more:GetText()=="+1 more" and sounds==1,"a counted player who rejoins is not counted twice")
    s:tick(10)
    check(shown(live) and live.character:GetText()=="Party Person" and not live.more:IsShown() and sounds==2,
        "a counted player who rejoins later gets a banner of their own")
end

for _,change in ipairs({"deleted","reasons","swapped"}) do
    local s,e,A,list,live,sounds=gathering({"First Person","Second Person"})
    s:tick(2)
    s:set("target",nil,nil,true)
    spot(s,list[2])
    if change=="deleted" then assert(A.delete(A.store.get(list[2].id)))
    elseif change=="swapped" then s.units.mouseover={name="Other Person",guid="other"}
    else assert(A.store.edit(list[2].id,{reasonIds={"ninja_looting"}},101)); A.refresh() end
    s:tick(.25)
    s:tick(.4)
    check(not live.more:IsShown() and sounds()==1,"a match whose entry was "..change.." before joining is not counted")
end

-- F1: a displayed entry deleted or edited before a join hides the banner; the joiner gets its own.
for _,change in ipairs({"deleted","reasons"}) do
    local s,e,A,list,live,sounds=gathering({"First Person","Second Person"})
    s:tick(2)
    s:set("target",nil,nil,true)
    if change=="deleted" then assert(A.delete(A.store.get(list[1].id)))
    else assert(A.store.edit(list[1].id,{reasonIds={"ninja_looting"}},101)); A.refresh() end
    spot(s,list[2])
    s:tick(.25)
    s:tick(.4)
    check(shown(live) and live.character:GetText()=="Second Person" and not live.more:IsShown() and sounds()==2,
        "a join never lands on a banner whose entry was "..change)
end

-- F2: a joiner whose unit changes silently during the scan is neither counted nor put on cooldown.
do
    local s,e,A,list,live,sounds=gathering({"First Person","Second Person"})
    s:tick(2)
    s:set("target",nil,nil,true)
    assert(A.store.edit(list[2].id,{reasonIds={"ninja_looting"}},101)); A.refresh()
    spot(s,list[2])
    local reasonText,calls,fired=A.reasonText,0,false
    A.reasonText=function(ids,...)
        -- only the joiner has these reasons: its scan read is call 1, its saved-entry lookup call 2
        if ids and ids[1]=="ninja_looting" then
            calls=calls+1
            if calls==2 then fired=true; s.units.mouseover={name="Other Person",guid="other"} end
        end
        return reasonText(ids,...)
    end
    s:tick(.25)
    A.reasonText=reasonText
    check(fired,"the unit swap landed on the joiner's saved-entry lookup")
    s:tick(.4)
    check(not live.more:IsShown() and sounds()==1,"a joiner whose unit changed during the scan is not counted")
    s:set("mouseover",nil,nil,true)
    s:tick(9)
    s:tick(6)
    spot(s,list[2])
    s:tick(.5)
    check(shown(live) and live.character:GetText()=="Second Person" and sounds()==2,
        "an uncounted joiner spends no cooldown and alerts on its own")
end

-- F3: the join window is the first hold; a match spotted as the fade starts waits.
do
    local s,e,A,list,live,sounds=gathering({"First Person","Second Person"})
    s:tick(7.9)
    spot(s,list[2])
    s:tick(.25)
    check(not live.more:IsShown() and sounds()==1,"a match spotted as the fade starts does not join")
    s:tick(.5)
    check(shown(live) and live.character:GetText()=="Second Person" and sounds()==2,
        "a match that missed the hold gets its own banner")
end

-- F4: no join onto a Guild banner while guild membership is unsettled.
do
    local p,s,e=fresh()
    local unavailable=false
    p.GuildBlacklist.bannerLookup=function()
        if unavailable then return nil,nil,true end
        return function(name) if name=="Guild Person" then return "guild:1","" end end
    end
    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    local second=s:add("Second Person","second")
    s:set("target","Guild Person","guild",true)
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.character:GetText()=="Guild Person" and sounds==1,"the guild match alerts")
    s:tick(2)
    s:set("target",nil,nil,true)
    unavailable=true
    spot(s,second)
    s:tick(.25)
    s:tick(.4)
    check(not live.more:IsShown() and sounds==1,"a match does not join a Guild banner while membership is unsettled")
    s:tick(9)
    check(shown(live) and live.character:GetText()=="Second Person" and sounds==2,
        "the match alerts on its own after the Guild banner")
end

-- R3: F4 only blocks Guild banners; a personal banner still takes a join while guild membership is unsettled.
do
    local p,s,e=fresh()
    p.GuildBlacklist.bannerLookup=function() return nil,nil,true end
    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    local first=s:add("First Person","first")
    local second=s:add("Second Person","second")
    s:set("target","First Person","first",true)
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.character:GetText()=="First Person" and sounds==1,"the personal match alerts")
    s:tick(2)
    s:set("target",nil,nil,true)
    spot(s,second)
    s:tick(.25)
    s:tick(.4)
    check(live.more:GetText()=="+1 more" and sounds==1,
        "a match joins a personal banner while guild membership is unsettled")
end

-- F5: joins count from the first opening; each join restarts the hold, so the banner stays bounded.
do
    local s,e,A,list,live,sounds=gathering({"First Person","Second Person","Third Person","Fourth Person"})
    s:tick(3)
    spot(s,list[2])
    s:tick(.25)
    s:tick(.4)
    s:tick(3.6)
    spot(s,list[3])
    s:tick(.25)
    s:tick(.4)
    check(live.more:GetText()=="+2 more" and sounds()==1,"matches at +3 s and +7.5 s join")
    s:tick(.85)
    spot(s,list[4])
    s:tick(.25)
    check(live.more:GetText()=="+2 more" and sounds()==1,"a match after the first eight seconds does not join")
    s:tick(6)
    check(live.character:GetText()=="First Person" and live.more:GetText()=="+2 more",
        "the last join keeps the banner for a full hold")
    s:tick(1.25)
    check(shown(live) and live.character:GetText()=="Fourth Person" and not live.more:IsShown() and sounds()==2,
        "the late match gets its own banner once the joined banner ends, about 16 seconds in")
end

-- Live banner: always draggable, Ctrl + click without a drag still opens the encounter.
do
    local function setup()
        local p,s,e,A=fresh()
        s:add("First Person","first")
        s:add("Second Person","second")
        local ctrl=false
        e.IsControlKeyDown=function() return ctrl end
        s:set("target","First Person","first",true)
        local live=e.WhowhoBlacklistLiveBanner
        live.GetCenter=function() return 440,260 end
        e.UIParent.GetCenter=function() return 242,400 end
        return p,s,e,live,function(value) ctrl=value end
    end
    local function click(s,live) s:routePointer({live},"OnMouseDown","LeftButton"); s:routePointer({live},"OnMouseUp","LeftButton") end

    local p,s,e,live,control=setup()
    check(shown(live) and live.EnableMouseArgs[1]==true and live.SetMovableArgs[1]==true
        and live.RegisterForDragArgs[1]=="LeftButton","a visible live banner takes the mouse and drags with the left button")
    s:fire(live,"OnDragStart")
    check(live.moving,"a live banner drag starts without Ctrl")
    s:fire(live,"OnDragStop")
    local position=p.db.bannerPosition
    check(not live.moving and position and position.x==198 and position.y==-140,
        "releasing a live drag saves the same center-relative position as the test banner")
    local _,_,_,liveX,liveY=live:GetPoint()
    check(liveX==79 and liveY==-140,"the dragged live banner settles at the clamped position")
    s:tick(9)
    check(not shown(live) and live.EnableMouseArgs[1]==false,"a hidden live banner releases the mouse")
    p.BlacklistBanner.toggleTest()
    local test=e.WhowhoBlacklistTestBanner
    local _,_,_,testX,testY=test:GetPoint()
    check(shown(test) and testX==79 and testY==-140,"the test banner opens where the live banner was dropped")
    p.BlacklistBanner.hideTest()
    s:set("target",nil,nil,true)
    s:set("target","Second Person","second",true)
    local _,_,_,againX,againY=live:GetPoint()
    check(shown(live) and againX==79 and againY==-140,"a new live banner keeps the saved position")

    p,s,e,live,control=setup()
    control(true)
    click(s,live)
    check(p.Shell.window and p.Shell.window:IsShown() and p.Shell.section=="encounters",
        "Ctrl + left click without a drag opens the encounter")

    p,s,e,live,control=setup()
    control(true)
    s:routePointer({live},"OnMouseDown","LeftButton")
    s:fire(live,"OnDragStart")
    s:fire(live,"OnDragStop")
    s:routePointer({live},"OnMouseUp","LeftButton")
    check(not p.Shell.window and p.db.bannerPosition,"a drag with Ctrl held moves the banner and never opens the encounter")

    p,s,e,live,control=setup()
    click(s,live)
    check(not p.Shell.window and not p.db.bannerPosition,"a plain click does nothing")

    p,s,e,live,control=setup()
    s.combat(true)
    s:fire(live,"OnDragStart")
    s:fire(live,"OnDragStop")
    check(not live.moving and not p.db.bannerPosition,"combat refuses a live drag")
    s.combat(false)

    p,s,e,live,control=setup()
    s:fire(live,"OnDragStart")
    s.combat(true)
    s:fire(live,"OnDragStop")
    check(not live.moving and p.db.bannerPosition.x==198,"a drag already started finishes and saves when combat begins")
    s.combat(false)

    p,s,e,live,control=setup()
    s:tick(2)
    s:fire(live,"OnDragStart")
    live:ClearAllPoints()
    live:SetPoint("CENTER",e.UIParent,"CENTER",30,-20)
    local before={live:GetPoint()}
    s:set("target",nil,nil,true)
    s:set("mouseover","Second Person","second",true)
    s:tick(.25)
    s:tick(.4)
    local after={live:GetPoint()}
    check(live.moving and live.more:GetText()=="+1 more" and after[4]==30 and after[5]==-20,
        "a +N more repaint does not move the banner under the pointer")
    s:fire(live,"OnDragStop")
    check(not live.moving and p.db.bannerPosition.x==198,"the drag still saves after a repaint")

    p,s,e,live,control=setup()
    s:fire(live,"OnDragStart")
    s:tick(9)
    check(not shown(live) and not live.moving and not p.db.bannerPosition,
        "a banner that fades mid-drag stops the drag without saving")
    s:fire(live,"OnDragStop")
    s:set("target",nil,nil,true)
    s:set("target","First Person","first",true)
    s:tick(40)
    s:set("target","Second Person","second",true)
    check(shown(live),"a later live banner shows")
    s:fire(live,"OnDragStart")
    check(live.moving,"a later live banner can be dragged after an interrupted drag")
    s:fire(live,"OnDragStop")
end

-- Live banner mouse: refused modifier event, Ctrl timing, pending-press lifetime, stale drags.
do
    local function setup(unsupported)
        local p,s,e,A=fresh(nil,unsupported)
        s:add("First Person","first")
        local ctrl=false
        e.IsControlKeyDown=function() return ctrl end
        s:set("target","First Person","first",true)
        local live=e.WhowhoBlacklistLiveBanner
        live.GetCenter=function() return 440,260 end
        e.UIParent.GetCenter=function() return 242,400 end
        return p,s,e,live,function(value) ctrl=value end
    end
    local function down(s,live) s:routePointer({live},"OnMouseDown","LeftButton") end
    local function up(s,live) s:routePointer({live},"OnMouseUp","LeftButton") end

    local p,s,e,live,control=setup("MODIFIER_STATE_CHANGED")
    control(true)
    down(s,live)
    up(s,live)
    s:fire(live,"OnDragStart")
    check(not p.Shell.window and not live.scripts.OnMouseDown and live.moving,
        "a refused modifier event keeps the drag and drops Ctrl + click")
    s:fire(live,"OnDragStop")
    check(p.db.bannerPosition.x==198,"a refused modifier event still saves a drag")

    p,s,e,live,control=setup()
    down(s,live)
    control(true)
    s:event("MODIFIER_STATE_CHANGED","LCTRL",1)
    up(s,live)
    check(not p.Shell.window,"Ctrl pressed after the mouse went down does not arm the click")

    p,s,e,live,control=setup()
    control(true)
    down(s,live)
    control(false)
    up(s,live)
    check(not p.Shell.window,"Ctrl must still be held at release even without a modifier event")

    p,s,e,live,control=setup()
    control(true)
    down(s,live)
    s:fire(live,"OnLeave")
    up(s,live)
    check(not p.Shell.window,"leaving the banner cancels a pending click")

    p,s,e,live,control=setup()
    control(true)
    s:fire(live,"OnMouseDown","LeftButton")
    s:fire(live,"OnMouseUp","LeftButton")
    up(s,live)
    check(not p.Shell.window,"a release consumes the pending press")

    p,s,e,live,control=setup()
    control(true)
    live:Hide()
    s:fire(live,"OnMouseDown","LeftButton")
    live:Show()
    up(s,live)
    check(not p.Shell.window,"a press on a hidden banner never arms a click")

    p,s,e,live,control=setup()
    control(true)
    down(s,live)
    live:Hide()
    live:Show()
    up(s,live)
    check(not p.Shell.window,"hiding the banner clears a pending press")

    p,s,e,live,control=setup()
    control(true)
    down(s,live)
    up(s,live)
    check(p.Shell.window and p.Shell.window:IsShown(),"the same Ctrl click does open the encounter")

    p,s,e,live,control=setup()
    check(live.SetClampedToScreenArgs and live.SetClampedToScreenArgs[1]==true,"the live banner is clamped to the screen")
    s:fire(live,"OnDragStart")
    s:fire(live,"OnDragStop")
    live.GetCenter=function() return 100,100 end
    s:fire(live,"OnDragStop")
    check(p.db.bannerPosition.x==198,"a stop with no drag in progress saves nothing")

    p,s,e,live,control=setup()
    s:fire(live,"OnDragStart")
    live.scripts.OnHide=nil
    live:Hide()
    check(live.moving,"setup: the hidden live frame keeps a stale drag")
    p.BlacklistBanner.toggleTest()
    local test=e.WhowhoBlacklistTestBanner
    check(test.SetClampedToScreenArgs and test.SetClampedToScreenArgs[1]==true,"the test banner is clamped to the screen")
    s:fire(test,"OnDragStart")
    check(test.moving and not live.moving,"a drag left on a hidden frame does not block a new drag")
end

-- A player counted as "+N more" gets a banner of their own when the live banner hides early.
do
    local function counted(guildFirst)
        local p,s,e,A=fresh({automaticTarget=false,automaticMouseover=false})
        local count=0
        e.C_Sound={PlaySoundWithOptions=function() count=count+1 end}
        local rows={}
        if guildFirst then
            rows["Guild Person"]=true
            p.GuildBlacklist.bannerLookup=function()
                return function(name) if rows[name] then return "guild:1","" end end
            end
        end
        local first=not guildFirst and s:add("First Person","first")
        local second=s:add("Second Person","second")
        s:set("target",guildFirst and "Guild Person" or "First Person",guildFirst and "guild" or "first",true)
        s:tick(.25)
        s:set("mouseover","Second Person","second",true)
        for _=1,6 do s:tick(.25) end
        local live=e.WhowhoBlacklistLiveBanner
        check(live.more:GetText()=="+1 more" and count==1,"setup: the second player is counted on the first banner")
        s:tick(1)
        return {p=p,s=s,e=e,A=A,live=live,first=first,second=second,rows=rows,
            sounds=function() return count end}
    end
    local function named(c,name,sounds)
        return shown(c.live) and c.live.character:GetText()==name and not c.live.more:IsShown() and c.sounds()==sounds
    end
    local function settle(c) for _=1,240 do c.s:tick(.25) end end

    local c=counted()
    assert(c.A.delete(c.A.store.get(c.first.id)))
    c.s:tick(.25)
    check(named(c,"Second Person",2),"a counted player is named at once when the first entry is deleted")
    settle(c)
    check(c.sounds()==2,"the freed player alerts once")

    c=counted()
    assert(c.A.save(c.first,"blacklist",c.first.fullName,"",nil,{"griefing"}))
    c.s:tick(.25)
    check(c.sounds()==2 and shown(c.live) and c.live.character:GetText()=="Second Person",
        "a counted player is named when the first entry's reasons change")

    c=counted(true)
    c.rows["Guild Person"]=nil
    c.p.BlacklistBanner.sightingsGuildChanged()
    c.s:tick(.25)
    check(named(c,"Second Person",2),"a counted player is named when a guild sync removes the first row")

    c=counted()
    settle(c)
    check(not shown(c.live) and c.sounds()==1,"a normal fade names nobody")

    c=counted()
    c.s:set("mouseover",nil,nil,true)
    assert(c.A.delete(c.A.store.get(c.first.id)))
    settle(c)
    check(c.sounds()==1 and not shown(c.live),"a counted player who left view gets no banner")

    c=counted()
    c.s:set("mouseover",nil,nil,true)
    assert(c.A.delete(c.A.store.get(c.first.id)))
    c.s:tick(.25)
    c.s:set("mouseover","Second Person","second",true)
    settle(c)
    check(c.sounds()==1 and not shown(c.live),"and none when they return inside the grace period")

    c=counted()
    assert(c.A.delete(c.A.store.get(c.second.id)))
    assert(c.A.delete(c.A.store.get(c.first.id)))
    settle(c)
    check(c.sounds()==1 and not shown(c.live),"a counted player whose entry was deleted gets no banner")

    c=counted()
    c.p.BlacklistBanner.deferNewBlacklist(c.second,c.A.store)
    assert(c.A.delete(c.A.store.get(c.first.id)))
    settle(c)
    check(c.sounds()==1 and not shown(c.live),"a longer cooldown from another cause is not shortened")

    -- A grouped player who joins the banner through the join bypass keeps the cooldown of their earlier banner.
    do
        local p,s,e,A=fresh({automaticTarget=false,automaticMouseover=false})
        local members,sounds=0,0
        e.IsInRaid=function() return false end
        e.GetNumSubgroupMembers=function() return members end
        e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
        local first=s:add("First Person","first")
        s:add("Second Person","second")
        s:event("GROUP_ROSTER_UPDATE")
        s:set("target","Second Person","second",true)
        s:tick(.25)
        s:set("target",nil,nil,true)
        for _=1,36 do s:tick(.25) end
        s:set("target","First Person","first",true)
        s:tick(.25)
        s:set("party1","Second Person","second")
        members=1
        s:event("GROUP_ROSTER_UPDATE")
        for _=1,4 do s:tick(.25) end
        local live=e.WhowhoBlacklistLiveBanner
        check(sounds==2 and live.more:GetText()=="+1 more","setup: a grouped player joins through the bypass")
        assert(A.delete(A.store.get(first.id)))
        s:tick(.25)
        check(sounds==2 and not shown(live),"the earlier banner's cooldown still holds the freed player back")
    end

    c=counted()
    assert(c.A.delete(c.A.store.get(c.first.id)))
    c.s:tick(.25)
    check(named(c,"Second Person",2),"setup: the freed player has a banner")
    assert(c.A.delete(c.A.store.get(c.second.id)))
    c.s:tick(.25)
    settle(c)
    check(c.sounds()==2 and not shown(c.live),"hiding the freed player's own banner early alerts nobody again")

    -- A staged roster count whose paint fails hides the banner early too.
    for _,inView in ipairs({true,false}) do
        c=counted()
        local members=0
        c.e.IsInRaid=function() return false end
        c.e.GetNumSubgroupMembers=function() return members end
        c.s:add("Third Person","third")
        if not inView then c.s:set("mouseover",nil,nil,true) end
        members=1
        c.s:set("party1","Third Person","third")
        local more=c.live.more
        local setText=more.SetText
        more.SetText=function(self,text)
            setText(self,text)
            self.SetText=setText
            members=0
            c.s:set("party1",nil)
            c.s:event("GROUP_ROSTER_UPDATE")
        end
        c.s:event("GROUP_ROSTER_UPDATE")
        c.s:tick(.25)
        c.s:tick(.25)
        c.s:tick(.25)
        settle(c)
        if inView then
            check(c.sounds()==2,"a counted player still in view is named when the staged paint fails")
        else
            check(c.sounds()==1 and not shown(c.live),"a counted player who left view gets no banner when the staged paint fails")
        end
    end
end

do
    local p,s,e,A=fresh()
    local now=100000
    e.GetServerTime=function() return now end
    local saved=s:add("Tagada Freess","g1")
    assert(A.store.observeBlacklist(saved.id,{region=3,name=saved.fullName,guid="g1",class="SHAMAN",faction="Alliance",
        source="Target",at=100}))
    A.refresh()
    local ledger=A.encounterLedger
    local function record(guid,name,at)
        local id=assert(ledger.start({id=saved.id,name=name or saved.fullName,guid=guid},3,at))
        ledger.observe(id,true,false,0,"Durotar")
        ledger.stop(id,0)
        return id
    end
    local good=record("g1",nil,now-10)
    local wrong=record("other-guid",nil,now-5000)
    e.C_ClassColor={GetClassColor=function() return {r=.2,g=.6,b=.9} end}
    p.Toggle()
    p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    local function button(text)
        for _,child in ipairs(pane.children) do
            if child.kind=="Button" and child.label and child.label:GetText()==text then return child end
        end
    end
    local function row(id)
        for _,child in ipairs(pane.children) do
            if child.entry and child:IsVisible() and child.entry.row.id==id then return child end
        end
    end
    local view=button("View Blacklist entry")
    assert(pane:Refresh(good))
    local slot=row(good)
    check(slot.name.textColor[1]==.2 and slot.faction:GetText()=="Alliance" and view:IsEnabled()
        and visibleField(pane,function(t) return t=="Other" end),
        "a Blacklist entry still shows class color, faction, reasons and View entry")
    local goodRow=slot.entry.row
    local realRegion=e.GetCurrentRegion
    for _,lookup in ipairs({ledger.knownFor,ledger.blacklistRecord}) do
        local reads=0
        e.GetCurrentRegion=function() reads=reads+1 return reads==1 and 4 or realRegion() end
        check(lookup(goodRow)==nil and reads>=1,"a region change during the lookup returns nothing")
        e.GetCurrentRegion=realRegion
    end
    assert(A.store.move(saved.id,"friend",now))
    A.refresh()
    pane:Refresh()
    slot=row(good)
    check(not ledger.findBlacklist(A.store,3,saved.fullName,"g1"),"findBlacklist stays Blacklist-only after the move")
    check(slot.name.textColor[1]==.2 and slot.faction:GetText()=="Alliance"
        and ledger.knownFor(slot.entry.row).class.value=="SHAMAN"
        and visibleField(pane,function(t) return t:find("Faction: Alliance",1,true) end),
        "a Friend keeps the class color and faction saved before the move")
    check(not ledger.blacklistRecord(slot.entry.row) and not view:IsEnabled()
        and not visibleField(pane,function(t) return t=="Other" end),
        "a Friend shows no reasons and cannot open a Blacklist entry")
    button("Recent"):Click()
    check(row(wrong) and row(wrong).name.textColor[1]==p.colors.text[1] and row(wrong).faction:GetText()=="Unknown"
        and not ledger.knownFor(row(wrong).entry.row),
        "a conflicting GUID gets no class or faction")
    check(not ledger.knownFor({region=3,name="Tagada",guid="g1",playerId=saved.id})
        and not ledger.knownFor({region=3,name=saved.fullName,guid="g1",playerId=saved.id+1})
        and ledger.knownFor({region=3,name=saved.fullName,guid="g1",playerId=saved.id}),
        "a one-part name or another record ID gets no class or faction")
end

-- An encounter keeps its own class and faction copy after the entry is deleted, moved or guild-only.
do
    local p,s,e,A=fresh()
    local now=100000
    e.GetServerTime=function() return now end
    e.C_ClassColor={GetClassColor=function() return {r=.2,g=.6,b=.9} end}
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
    check(slot.name.textColor[1]==.2 and slot.faction:GetText()=="Alliance",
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
local function guildWorld(history)
    local p,s,e,A=fresh(nil,nil,history)
    local world={unsettled=false,listed={["Guild Person"]=true},classReads=0}
    e.UnitClass=function() world.classReads=world.classReads+1; return "Mage","MAGE" end
    e.UnitFactionGroup=function() return "Horde" end
    e.GetRealZoneText=function() return "Durotar" end
    e.IsControlKeyDown=function() return true end
    e.C_ClassColor={GetClassColor=function() return {r=.2,g=.6,b=.9} end}
    local key=p.GuildBlacklistName.Key
    p.GuildBlacklist.bannerLookup=function()
        if world.unsettled then return nil,nil,true end
        return function(name)
            for listed in pairs(world.listed) do
                if key(listed)==key(name) then return "guild:1","Griefing" end
            end
        end
    end
    -- Target a player, then clear after a second and wait out the absence grace.
    function world.meet(name,guid)
        s:set("target",name,guid,true)
        s:tick(1)
        s:set("target",nil,nil,true)
        s:tick(6)
    end
    function world.groups(guid)
        local found={}
        for _,group in ipairs(A.encounterLedger.groups(3,e.GetServerTime())) do
            if group.row.guid==guid then found[#found+1]=group end
        end
        table.sort(found,function(a,b) return a.row.playerId<b.row.playerId end)
        return found
    end
    return p,s,e,A,world
end

local function deepCopy(value)
    if type(value)~="table" then return value end
    local copy={}
    for key,item in pairs(value) do copy[key]=deepCopy(item) end
    return copy
end

-- The load and validity rules of origin/dev's encounter ledger, from before guild rows existed.
local function legacyLoad(p,saved)
    local function stamp(value) return type(value)=="number" and value>=0 and value<math.huge and value%1==0 end
    local function valid(row,region)
        return type(row)=="table" and stamp(row.id) and row.id>0 and stamp(row.playerId) and row.playerId>0
            and row.region==region and type(row.guid)=="string" and row.guid~=""
            and p.CharacterName.IsComplete(row.name)
            and (row.zone==nil or (type(row.zone)=="string" and row.zone:find("%S")~=nil))
            and (row.groupContext==nil or row.groupContext=="Raid" or row.groupContext=="Group")
            and stamp(row.startedAt) and stamp(row.lastObservedAt) and stamp(row.endedAt)
            and row.startedAt<=row.lastObservedAt and row.lastObservedAt<=row.endedAt
            and (row.target==true or row.mouseover==true or row.nameplate==true or row.roster==true)
    end
    if type(saved)~="table" or saved.version~=1 or not stamp(saved.nextId) or saved.nextId<1
        or type(saved.regions)~="table" then return end
    local ids={}
    for region,rows in pairs(saved.regions) do
        if not stamp(region) or region==0 or type(rows)~="table" then return end
        for _,row in pairs(rows) do
            if not valid(row,region) or row.id>=saved.nextId or ids[row.id] then return end
            ids[row.id]=true
        end
    end
    return saved
end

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
    s:routePointer({live},"OnMouseDown","LeftButton")
    s:routePointer({live},"OnMouseUp","LeftButton")
    local selected
    for _,row in ipairs(p.Shell.encounters.children) do
        if row.entry and row.selected and row:IsShown() then selected=row.entry end
    end
    check(selected and selected.row==active,"Ctrl-click on a guild banner opens its encounter")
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
    check(#groups==2 and groups[1].row.playerId==groups[2].row.playerId,"a name folded differently keeps the same id")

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

    -- A Personal entry added later takes new encounters away from the guild group.
    local personal=s2:add("Guild Person","gp")
    s2:tick(700)
    world2.meet("Guild Person","gp")
    local both=world2.groups("gp")
    check(#both==3 and both[1].row.playerId==personal.id and both[1].count==1 and both[2].row.playerId==gid,
        "a player later added to the Personal list starts a separate group")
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
    check(view:IsEnabled() and reasonShown("Griefing, Spam / advertising"),
        "a live Guild row gives the detail its reasons and enables View")
    s:fire(view,"OnMouseDown","LeftButton"); view:Click()
    check(p.Shell.section=="guildBlacklist" and p.Shell.selected and p.Shell.selected.membership=="guildBlacklist"
        and p.Shell.selected.searchKey==key("Guild Person"),"View opens the Guild Blacklist page on that row "..tostring(p.Shell.section).."/"..tostring(p.Shell.selected and p.Shell.selected.membership))

    -- A Personal entry with the same name does not take over the guild encounter.
    p.Shell.SetSection("encounters")
    local personal=s:add("Guild Person","gp")
    select()
    check(personal and view:IsEnabled() and ledger.blacklistRecord(row)==nil and reasonShown("Griefing, Spam / advertising"),
        "a Personal entry of the same name does not hijack a guild encounter")

    -- A different GUID is another encounter player: its id is not the one minted for the row.
    local other=ledger.guildReasonIds({playerId=row.playerId,region=3,name=row.name,guid="other"})
    check(other==nil,"a row id minted for another GUID does not match")
    check(ledger.guildReasonIds({playerId=1,region=3,name=row.name,guid="gp"})==nil
        and ledger.guildReasonIds({playerId=row.playerId,region=3,name="Person",guid="gp"})==nil,
        "a Personal-range id or a one-part name never matches")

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

print("RESULT blacklist-banner and encounters simulated "..count.." passed; no client capability established")
