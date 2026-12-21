-- Simulated widgets and native reads. Real game defaults and placement need client validation.
-- Banner and encounters: transitions, Test banner, sound, appearance, pending queue and visuals.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh,shown,known,knownClass=T.check,T.fresh,T.shown,T.known,T.knownClass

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
    check(frame.character:GetText()=="Chromie" and not frame.more:IsShown() and frame.content:GetScale()==1.1,
        "the test starts with the original single-player sample")
    update(frame,.19)
    local _,_,_,groupX,groupY=frame:GetPoint()
    check(frame.more:IsShown() and frame.more:GetText()=="+1 other nearby" and frame.more.SetAlphaArgs[1]>.45
        and frame.more.SetAlphaArgs[1]<.55 and math.abs(frame.content:GetScale()-1.1*(484-100)/341)<.0001
        and frame:GetScale()==1 and x==50 and y==-100 and x==groupX and y==groupY,
        "the count fades in as the banner reaches a 10% pulse centered on its saved anchor")
    check(frame.character:GetText()=="Chromie" and frame.reasons:GetText()=="Griefing · Ninja looting"
        and not frame.content.SetAlphaArgs and frame.SetAlphaArgs[1]==1,
        "the primary name and reasons remain fully readable while the count appears")
    update(frame,.19)
    check(frame.content:GetScale()==1.1 and frame.more.SetAlphaArgs[1]==1 and sounds==1,
        "the test group settles at full opacity without a second cue")
    B.hideTest()
    update(frame,1)
    check(not frame:IsShown() and not frame.transition and frame.content:GetScale()==1.1,
        "a stale test timer cannot animate after dismissal")
    B.toggleTest()
    local reopen=frame:GetScript("OnUpdate")
    reopen(frame,2.06)
    B.hideTest()
    reopen(frame,.18)
    check(not frame.more:IsVisible() and frame.content:GetScale()==1.1 and not frame.transition,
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
    check(frame.moving and frame.content:GetScale()==1.1 and frame.transition==change and change.age==age,
        "dragging restores full-size bounds and pauses the active pulse")
    s:fire(frame,"OnDragStop")
    update(frame,0)
    local _,_,_,x,y=frame:GetPoint()
    local scale=frame.content:GetScale()
    check(p.db.bannerPosition.x==198 and p.db.bannerPosition.y==140 and x==63.5 and y==140
        and frame:GetWidth()==341 and scale>1.1 and scale<1.265
        and math.abs(x+frame.content:GetWidth()*scale/2-e.UIParent:GetWidth()/2)<.0001,
        "a near-edge drag keeps the saved position and caps the resumed pulse at the viewport")
    update(frame,.09)
    check(frame.content:GetScale()>1.1 and frame.content:GetScale()<scale,
        "the constrained pulse eases away from its reduced peak")
    update(frame,.10)
    check(frame.content:GetScale()==1.1 and not frame.transition,"the constrained pulse settles at the original scale")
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
    check(not frame:IsShown() and not frame.transition and frame.content:GetScale()==1.1,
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
    s.advance(.05)
    s:routePointer({live},"OnMouseDown","LeftButton")
    s:tick(.18)
    check(live.character:GetText()==first.fullName and live.reasons:GetText()=="Griefing" and live.more:GetText()=="+1 other nearby"
        and live.more.SetAlphaArgs[1]>.45 and live.more.SetAlphaArgs[1]<.55 and not live.content.SetAlphaArgs
        and math.abs(live.content:GetScale()-1.265)<.0001 and live:GetScale()==1,
        "the live 10% pulse and count fade keep primary text fully readable")
    s:tick(.19)
    check(live.content:GetScale()==1.1 and live.more.SetAlphaArgs[1]==1 and not live.transition,
        "live motion settles without repeating")

    local episodes=A.encounterLedger.snapshot(3,101).Now
    local displayed={}
    for _,episode in ipairs(episodes) do displayed[episode.playerId]=episode end
    local selected={}
    p.Shell.OpenBlacklistEntry=function() error("a banner that counts others opens Encounters, not the entry") end
    p.Shell.OpenEncounters=function(entry,owns)
        assert(owns())
        selected[#selected+1]=entry.id
    end
    s:routePointer({live},"OnMouseUp","LeftButton")
    check(#selected==1 and selected[1]==first.id and displayed[first.id] and displayed[second.id],
        "a click, a moment after a join, opens Encounters for the primary while the additional player has an independent encounter")
    control=false
    s:event("MODIFIER_STATE_CHANGED","LCTRL",0)
    s:routePointer({live},"OnMouseDown","LeftButton")
    s:routePointer({live},"OnMouseUp","LeftButton")
    check(#selected==2 and selected[2]==first.id and live.EnableMouseArgs[1]==true,
        "a grouped banner click opens Encounters for the primary without Ctrl too")

    s:set("mouseover",third.fullName,third.guid,true)
    s:tick(.25)
    s:tick(.36)
    check(live.more:GetText()=="+2 others nearby" and live.character:GetText()==first.fullName
        and live.reasons:GetText()=="Griefing" and sounds==1 and not live.transition,
        "another qualifying distinct sighting increments the count without showing its name or reason")
    s:set("mouseover",third.fullName,third.guid,true)
    s:tick(2)
    check(live.more:GetText()=="+2 others nearby" and sounds==1 and not live.transition,
        "repeated detection cannot increment the live count or replay motion")
    s:set("mouseover",fourth.fullName,fourth.guid,true)
    s:tick(.25)
    s:tick(.36)
    check(live.more:GetText()=="+3 others nearby" and sounds==1,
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
    check(live.more:GetText()=="+1 other nearby" and pulse and firstAlpha>0 and firstAlpha<.2,
        "the original count has begun one pulse")
    s:set("mouseover","Third Person","third",true)
    s:tick(.25)
    check(live.more:GetText()=="+2 others nearby" and live.transition==pulse and live.more.SetAlphaArgs[1]>.9,
        "a new arrival retargets the visible count and continues the same easing")
    s:tick(.06)
    check(live.more:GetText()=="+2 others nearby" and not live.transition and live.content:GetScale()==1.1,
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
        check(not live:IsShown() and not live.more:IsVisible() and not live.transition and live.content:GetScale()==1.1,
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
    local told,standard={},s.errorHandler
    if case=="owner-error" then s.errorHandler=function(err) told[#told+1]=err end end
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
    check(case~="owner-error" or #told==1 and tostring(told[1]):find("simulated appearance check failure",1,true),
        "a failing ownership check is reported once: "..case)
    s.errorHandler=standard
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
    -- With an unavailable clock only an update frame may show a queued sighting, and only while inUpdate is set.
    local p,s,e=fresh()
    s:add("First Person","first")
    e.GetTime=function() return nil end
    p.BlacklistBanner.toggleTest()
    s:set("target","First Person","first",true)
    s:set("target",nil,nil,true)
    s:tick(1)
    p.BlacklistBanner.toggleTest()
    s:tick(.25)
    check(shown(e.WhowhoBlacklistLiveBanner) and e.WhowhoBlacklistLiveBanner.character:GetText()=="First Person",
        "a fresh queued sighting appears from an update frame with an unavailable clock")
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
    check(live.rim.texture==p.media.."LedgerRimThin.tga" and table.concat(live.rim.sliceMargins,",")=="20,20,20,20"
        and live.rim:GetParent()==live.character:GetParent(),"live banner wears the thin rim material")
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
    -- A throwing shown-hook must not break the banner.
    local p,s,e=fresh()
    local B=p.BlacklistBanner
    local calls=0
    local told={}
    s.errorHandler=function(err) told[#told+1]=err end
    B.onStage(function() error("stage hook") end)
    B.onStage(function() calls=calls+1 end)
    local owns=B.showLive("Hook Person","Griefing")
    check(B.liveShown() and type(owns)=="function" and owns()==true and calls==1,
        "a throwing stage hook leaves the banner shown, its ownership closure returned and the next hook called")
    B.hideLive()
    B.toggleTest()
    check(B.testShown() and calls==2,"a throwing stage hook leaves the Test banner shown and the next hook called")
    check(#told==2 and tostring(told[1]):find("stage hook",1,true) and tostring(told[2]):find("stage hook",1,true),"each failing hook run is reported")
end

do
    -- A throw while opening the Test banner reaches the caller and releases the guard: the next toggle opens it.
    local p,_,e=fresh()
    local B=p.BlacklistBanner
    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    local real=B.hideLive
    B.hideLive=function() error("test open boom",0) end
    local ok,err=pcall(B.toggleTest)
    B.hideLive=real
    check(not ok and err=="test open boom" and not B.testShown() and sounds==0,
        "a throw while opening the Test banner reaches the caller and shows nothing")
    B.toggleTest()
    check(B.testShown() and sounds==1,"after a failed open the next toggle shows the Test banner with its cue")
    B.toggleTest()
    check(not B.testShown(),"and the toggle after that hides it")
    -- A toggle raised while the Test banner is opening is dropped: one banner, one cue.
    B.hideLive=function() B.hideLive=real; B.toggleTest() end
    B.toggleTest()
    check(B.testShown() and sounds==2,"a toggle raised while opening is dropped, so the open completes once")
end

do
    -- A throw inside an update frame (a scan, or the fade) reaches the OnUpdate caller and releases inUpdate; later frames run normally.
    local sites={
        {"a failing scan",function(_,A) return A.encounterLedger,"revision" end},
        {"a failing fade",function(p) return p.BlacklistBanner,"fade" end},
    }
    for _,site in ipairs(sites) do
        local p,s,e,A=fresh()
        local sounds=0
        local told,standard={},s.errorHandler
        s.errorHandler=function(err) told[#told+1]=err end
        e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
        local alpha,beta=s:add("Alpha One","a1"),s:add("Beta Two","b2")
        local owner,key=site[2](p,A)
        local real,armed,throws=owner[key],false,0
        owner[key]=function(...)
            if armed then throws=throws+1; error("frame throw",0) end
            return real(...)
        end
        s:set("target",alpha.fullName,alpha.guid,true)
        local update=s.observer:GetScript("OnUpdate")
        check(update and T.upvalue(update,"inUpdate")==false,site[1]..": the fixture polls an idle frame")
        armed=true
        local ok,err=true
        for _=1,600 do
            ok,err=pcall(s.tick,s,1/60)
            if not ok then break end
        end
        check(not ok and err=="frame throw" and T.upvalue(update,"inUpdate")==false,
            site[1].." reaches the frame caller with its own message and releases inUpdate")
        check(site[1]~="a failing scan" or #told>=1 and told[1]=="frame throw","the flush after a failed scan reports its failure")
        check(site[1]=="a failing scan" or #told==0,"a failing fade is raised to the frame caller, not reported")
        s.errorHandler=standard
        armed=false
        local before=throws
        check(pcall(s.tick,s,1/60) and throws==before,site[1].." leaves the next frame running normally")
        s:set("target",nil,nil,true)
        for _=1,40 do s:tick(1) end
        check(not s.observer:GetScript("OnUpdate") and T.upvalue(update,"inUpdate")==false,
            site[1].." leaves polling able to stop once the banner is gone")
        local sound=sounds
        s:set("target",beta.fullName,beta.guid,true)
        local live=e.WhowhoBlacklistLiveBanner
        check(shown(live) and live.character:GetText()=="Beta Two" and sounds==sound+1,
            site[1].." leaves a later scan alerting and sounding")
    end
end

do
    -- A throw inside a scan must reach the caller, release the scanner, and leave later scans alerting.
    local sites={
        {"bannerLookup",function(p) return p.GuildBlacklist,"bannerLookup" end},
        {"ledger.revision",function(_,A) return A.encounterLedger,"revision" end},
        {"ledger.start",function(_,A) return A.encounterLedger,"start" end},
        {"showLive",function(p) return p.BlacklistBanner,"showLive" end},
        {"saveBlacklistObservations",function(_,A) return A,"saveBlacklistObservations" end},
        {"testShown",function(p) return p.BlacklistBanner,"testShown" end},
    }
    for _,site in ipairs(sites) do
        local p,s,e,A=fresh()
        local sounds=0
        e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
        local sample=T.upvalue(p.BlacklistBanner.sightingsGuildChanged,"sample")
        local alpha,beta=s:add("Alpha One","a1"),s:add("Beta Two","b2")
        local owner,key=site[2](p,A)
        local real,thrown=owner[key],false
        owner[key]=function(...)
            if not thrown then thrown=true; error("scan throw",0) end
            return real(...)
        end
        local ok,err=pcall(s.set,s,"target",alpha.fullName,alpha.guid,true)
        check(thrown and not ok and err=="scan throw",site[1].." failure reaches the event with its own message")
        check(T.upvalue(sample,"scanning")==false,site[1].." failure releases the scanner")
        s:set("target",nil,nil,true)
        for _=1,40 do s:tick(1) end
        local before=sounds
        s:set("target",beta.fullName,beta.guid,true)
        local live=e.WhowhoBlacklistLiveBanner
        check(shown(live) and live.character:GetText()=="Beta Two" and sounds==before+1
            and A.encounterLedger.latestBlacklistObservation(beta),
            site[1].." failure leaves a later scan alerting, sounding and recording")
    end
end

do
    -- A repaint behind a scan signal is reported once and never reaches the event; the scan finishes and later scans alert.
    local sites={
        {"Shell.RefreshBlacklistLastSeen",function(p) return p.Shell,"RefreshBlacklistLastSeen" end},
    }
    for _,site in ipairs(sites) do
        local p,s,e,A=fresh()
        local sounds=0
        e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
        local reports,failure={},{}
        s.errorHandler=function(err) reports[#reports+1]=err end
        local sample=T.upvalue(p.BlacklistBanner.sightingsGuildChanged,"sample")
        local alpha,beta=s:add("Alpha One","a1"),s:add("Beta Two","b2")
        local owner,key=site[2](p)
        local real,thrown=owner[key],false
        owner[key]=function(...)
            if not thrown then thrown=true; error(failure) end
            return real(...)
        end
        local ok=pcall(s.set,s,"target",alpha.fullName,alpha.guid,true)
        check(thrown and ok and #reports==1 and reports[1]==failure,site[1].." failure is reported once and does not reach the event")
        check(T.upvalue(sample,"scanning")==false and A.encounterLedger.latestBlacklistObservation(alpha),site[1].." failure leaves the scan finished")
        s:set("target",nil,nil,true)
        for _=1,40 do s:tick(1) end
        local before=sounds
        s:set("target",beta.fullName,beta.guid,true)
        local live=e.WhowhoBlacklistLiveBanner
        check(shown(live) and live.character:GetText()=="Beta Two" and sounds==before+1 and #reports==1
            and A.encounterLedger.latestBlacklistObservation(beta),
            site[1].." failure leaves a later scan alerting, sounding and recording")
    end
end

do
    -- A failing metadata repaint behind a scan is reported once; the last-seen repaint and the scan still finish.
    local p,s,e,A=fresh()
    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    e.UnitFactionGroup=function() return "Horde" end
    e.UnitClass=function() return "Mage","MAGE" end
    e.GetRealZoneText=function() return "Durotar" end
    local default=s.errorHandler
    local reports,failure={},{}
    s.errorHandler=function(err) reports[#reports+1]=err end
    local sample=T.upvalue(p.BlacklistBanner.sightingsGuildChanged,"sample")
    local alpha,beta=s:add("Alpha One","a1"),s:add("Beta Two","b2")
    local metas,lastSeen,thrown=0,0,false
    p.Shell.RefreshBlacklistMetadata=function()
        metas=metas+1
        if not thrown then thrown=true; error(failure) end
    end
    p.Shell.RefreshBlacklistLastSeen=function() lastSeen=lastSeen+1 end
    local store=A.store
    local ok=pcall(s.set,s,"target",alpha.fullName,alpha.guid,true)
    check(thrown and ok and A.store~=store and #reports==1 and reports[1]==failure,
        "a failing metadata repaint is reported once and does not reach the event")
    check(lastSeen==1 and T.upvalue(sample,"scanning")==false and A.encounterLedger.latestBlacklistObservation(alpha),
        "a failing metadata repaint leaves the last-seen repaint run and the scan finished")
    s:set("target",nil,nil,true)
    for _=1,40 do s:tick(1) end
    local before,seen=sounds,lastSeen
    s:set("target",beta.fullName,beta.guid,true)
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.character:GetText()=="Beta Two" and sounds==before+1 and metas==2 and lastSeen>seen and #reports==1
        and A.encounterLedger.latestBlacklistObservation(beta),
        "a failing metadata repaint leaves a later scan alerting, repainting and recording without a new report")
    s.errorHandler=default
end

do
    -- A persistent throw must not repeat every frame: updates wait one poll, then double it per failure in a row; the first event still scans at once.
    -- Over 10 s the waits .25, .5, 1, 2 and 4 give 5 errors and 6 scans (a fixed poll gave 26-37); blacklist_scan_backoff covers an hour.
    local sites={
        -- A fault at the start of the scan (the last-seen check reads the ledger revision at its end now).
        {"bannerLookup",function(p) return p.GuildBlacklist,"bannerLookup" end},
        {"saveBlacklistObservations",function(_,A) return A,"saveBlacklistObservations" end},
        -- The failed scan left a rescan request behind, which an update would otherwise act on every frame.
        {"saveBlacklistObservations with a rescan pending",function(_,A) return A,"saveBlacklistObservations" end,true},
    }
    for _,site in ipairs(sites) do
        local p,s,e,A=fresh()
        local sounds=0
        e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
        local alpha,beta,gamma=s:add("Alpha One","a1"),s:add("Beta Two","b2"),s:add("Gamma Three","g3")
        s:set("target",alpha.fullName,alpha.guid,true)
        s:tick(1.5)
        local owner,key=site[2](p,A)
        local sampleHeld=T.upvalue(T.upvalue(p.BlacklistBanner.sightingsGuildChanged,"sample"),"sampleHeld")
        local real,throws,armed=owner[key],0,true
        owner[key]=function(...)
            if armed then
                throws=throws+1
                if site[3] then
                    for i=1,debug.getinfo(sampleHeld,"u").nups do
                        if debug.getupvalue(sampleHeld,i)=="pending" then debug.setupvalue(sampleHeld,i,true) end
                    end
                end
                error("scan throw",0)
            end
            return real(...)
        end
        pcall(s.set,s,"mouseover",beta.fullName,beta.guid,true)
        local errors=0
        for _=1,600 do
            if not pcall(s.tick,s,1/60) then errors=errors+1 end
        end
        -- The scan runs at the back-off pace (counted by throws); the session budget lets at most 3 of those errors out.
        check(throws>=5 and throws<=7 and errors<=3,site[1].." failure backs off over 10 seconds: five retries at most, not one per poll")
        armed=false
        s:set("mouseover",nil,nil,true)
        s:set("target",nil,nil,true)
        for _=1,40 do s:tick(1) end
        local before=sounds
        s:set("target",gamma.fullName,gamma.guid,true)
        local live=e.WhowhoBlacklistLiveBanner
        check(shown(live) and live.character:GetText()=="Gamma Three" and sounds==before+1,
            site[1].." failure leaves a later scan alerting once the throw stops")
    end
    -- The first wait covers update scans only: an event right after one failure scans at once.
    local p,s,e=fresh()
    e.C_Sound={PlaySoundWithOptions=function() end}
    local alpha,beta=s:add("Alpha One","a1"),s:add("Beta Two","b2")
    local real,armed=p.GuildBlacklist.bannerLookup,true
    p.GuildBlacklist.bannerLookup=function(...)
        if armed then error("scan throw",0) end
        return real(...)
    end
    check(not pcall(s.set,s,"target",alpha.fullName,alpha.guid,true),"the first scan fails")
    armed=false
    s:set("target",beta.fullName,beta.guid,true)
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.character:GetText()=="Beta Two","an event right after a failed scan alerts without waiting for a poll")
end

-- The banner expiry is a one-shot trigger: one inside the wait after a failed scan must still show the queued player.
do
    local p,s,e=fresh()
    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    local alpha,beta=s:add("Alpha One","a1"),s:add("Beta Two","b2")
    s:set("target",alpha.fullName,alpha.guid,true)
    local live=e.WhowhoBlacklistLiveBanner
    s:set("mouseover",beta.fullName,beta.guid,true)
    s:set("mouseover",nil,nil,true)
    local real,armed=p.GuildBlacklist.bannerLookup,false
    p.GuildBlacklist.bannerLookup=function(...)
        if armed then error("scan throw",0) end
        return real(...)
    end
    -- The banner expires at 8.5 s; a scan failing at 8.4 s holds update scans until 8.65 s, across the expiry.
    for _=1,840 do s:tick(.01) end
    check(shown(live) and live.character:GetText()=="Alpha One","Alpha is still shown just before the expiry")
    armed=true
    check(not pcall(s.event,s,"PLAYER_TARGET_CHANGED"),"the scan fails shortly before the expiry")
    armed=false
    local before=sounds
    for _=1,60 do s:tick(.01) end
    check(shown(live) and live.character:GetText()=="Beta Two" and sounds==before+1,
        "a queued player shows within half a second of the expiry without a new event, once")
    for _=1,200 do s:tick(.01) end
    check(sounds==before+1,"the wait scan does not alert again")
end

print("RESULT blacklist-banner and encounters simulated "..T.count().." passed; no client capability established")
