-- Simulated widgets and native reads. Real game defaults and placement need client validation.
-- Banner and encounters: Settings test button, re-add, instances and zones, opacity, French Alerts.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh,shown,visibleField,checkTabs,H=T.check,T.fresh,T.shown,T.visibleField,T.checkTabs,T.H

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
    local function verifyScaleRow(minTrackWidth,lines)
        S.settingsTabs.general:Click()
        checkTabs(p,S.settings,{"Alerts","Friends","Encounters","General","Import/Export","Change log"},4,2,lines)
        local _,sliderX,sliderY=S.scaleSlider:GetPoint()
        local _,percentX,percentY=S.scaleLabel:GetPoint()
        check(S.scaleSlider:IsVisible() and not button:IsVisible()
            and percentY-S.scaleLabel:GetHeight()/2==sliderY-S.scaleSlider:GetHeight()/2
            and S.scaleSlider:GetWidth()>=minTrackWidth,"slider and percentage stay on one usable row")
        check(sliderX+S.scaleSlider:GetWidth()<percentX and percentX+S.scaleLabel:GetWidth()<S.settings:GetWidth(),
            "scale controls have a gap and keep the percentage in bounds")
        S.settingsTabs.alerts:Click()
    end
    verifyScaleRow(48,2)
    e.UIParent:SetSize(1360,832); p.SetScale(1)
    verifyScaleRow(200,1)
    e.UIParent:SetSize(484,800); p.SetScale(1)
    check(p.db.bannerPosition==nil,"invalid saved coordinates use the default anchor")
    s:set("target","Veyra Ashfall","first")
    local before=s.reads()
    button:Click()
    local test=e.WhowhoBlacklistTestBanner
    check(shown(test) and button.label:GetText()=="Hide test banner" and test.EnableMouseArgs[1]
        and test:GetFrameStrata()=="FULLSCREEN_DIALOG" and p.Shell.window:GetFrameStrata()=="DIALOG",
        "Settings opens a draggable full-size test above the addon window")
    check(test.character:GetText()=="Chromie" and test.reasons:GetText()=="Griefing · Ninja looting","test uses its fixed sample")
    check(test.rim.texture==p.media.."LedgerRimThin.tga" and table.concat(test.rim.sliceMargins,",")=="20,20,20,20"
        and test.rim:GetParent()==test.character:GetParent(),"test banner wears the thin rim material")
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
    check(clampedX==63.5 and clampedY==-140,"saved position is clamped to the viewport")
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
        {name="Veyra"}, {name="veyra Ashfall"}, {name="Veyra Ashfall",guid="unsaved"}, -- not "other": that GUID is a saved player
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
    local lookup,byGuid=A.store.find,A.store.findByGuid
    local function bare(record,issue)
        if record then record.reasonIds={} end
        return record,issue
    end
    A.store.find=function(...) return bare(lookup(...)) end
    A.store.findByGuid=function(...) return bare(byGuid(...)) end -- the GUID is looked up first
    s:set("target","Veyra Ashfall","saved",true)
    check(not shown(e.WhowhoBlacklistLiveBanner),"a match requires explicit catalog reasons")
    A.store.find,A.store.findByGuid=lookup,byGuid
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
        local sample=assert(visibleField(title:GetParent(),function(t) return t=="Chromie" end)):GetParent():GetParent()
        local _,_,_,_,sampleY=sample:GetPoint()
        local _,_,titleY=title:GetPoint()
        local _,relative,anchor,_,gap=sample.reasons:GetPoint()
        check(-sampleY>=-titleY+title:GetStringHeight()+4
            and -sampleY+sample:GetHeight()<=title:GetParent():GetHeight()-4
            and relative==sample.character and anchor=="BOTTOM" and gap<=-4,
            "the framed Settings sample clears its own heading and separates the two text blocks")
        -- Wide: the sample sits in the side pane; the scroll body is found from its own caption.
        local caption=assert(visibleField(pane,function(t) return t=="Banner opacity" end))
        local body=caption:GetParent()
        local view=body:GetParent()
        local slider,percent=p.Shell.bannerOpacitySlider,p.Shell.bannerOpacityLabel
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
    local sample=assert(visibleField(S.settings,function(t) return t=="Chromie" end)):GetParent():GetParent()
    B.showLive("Example Person","Griefing")
    local live=e.WhowhoBlacklistLiveBanner
    local first,last=table.unpack(slider.SetMinMaxValuesArgs)
    check(first==50 and last==100 and slider.SetValueStepArgs[1]==1
        and p.db.bannerOpacity==72 and slider:GetValue()==72 and percent:GetText()=="72%",
        "the 50–100 percent slider defaults old saves to 72%")
    local function shadow(frame,opacity)
        -- frame.labels also holds the group banner's `more` line.
        for _,label in ipairs(frame.labels) do
            if label.shadowColor[4]~=opacity or label.shadowOffset[1]~=1 or label.shadowOffset[2]~=-1 then
                return false
            end
        end
        return true
    end
    check(live.more and #live.labels==3 and #sample.labels==2,"the live banner styles its group line with the other labels")
    check(sample.interior:IsShown() and sample.rim:IsShown() and sample.interior.SetAlphaArgs[1]==.72
        and shadow(sample,0),"the default draws the interior at 72% with an inactive shadow")
    local function adjusted(frame,alpha)
        return frame.interior:IsShown() and frame.rim:IsShown()
            and frame.interior.texture==p.media.."LedgerBannerInterior.tga"
            and frame.rim.texture==p.media.."LedgerRimThin.tga"
            and frame.interior.SetAlphaArgs[1]==alpha and not frame.rim.SetAlphaArgs
            and not frame.character.SetAlphaArgs and not frame.reasons.SetAlphaArgs
            and table.concat(frame.interior.sliceMargins,",")=="20,20,20,20"
            and table.concat(frame.rim.sliceMargins,",")=="20,20,20,20"
    end
    slider:SetValue(50)
    check(adjusted(sample,.5) and adjusted(live,.5) and live.SetAlphaArgs[1]==1
        and shadow(sample,.8) and shadow(live,.8)
        and e.WhowhoPreviewDB.bannerOpacity==50 and percent:GetText()=="50%",
        "50% updates preview and live interiors and adds a dark shadow without dimming text")
    B.fade(.5)
    slider:SetValue(100)
    check(adjusted(sample,1) and adjusted(live,1) and live.SetAlphaArgs[1]==.5 and shadow(live,0)
        and percent:GetText()=="100%",
        "100% makes the background fully opaque before fade and preserves a live fade in progress")
    S.testBannerButton:Click()
    local test=e.WhowhoBlacklistTestBanner
    check(adjusted(test,1) and test:IsShown() and test.SetAlphaArgs[1]==1,
        "the movable test opens with the current setting and starts its own hold")
    p.SetInterfaceColor("forestGreen")
    for _,frame in ipairs({sample,live,test}) do
        check(adjusted(frame,1) and frame.interior.desaturated and not frame.rim.desaturated
            and frame.interior.vertexColor[2]==p.colors.teal[2],
            "changing interface color tints the interior, keeps the bronze rim, and leaves opacity alone")
    end
    s:fire(test,"OnUpdate",8.25)
    slider:SetValue(50)
    check(adjusted(test,.5) and test.SetAlphaArgs[1]==.5 and shadow(test,.8),
        "drag-preview opacity updates without restarting the test fade")
    s:fire(test,"OnUpdate",.25)
    check(not test:IsShown(),"the test expires on schedule after an opacity change")
    slider:SetValue(72)
    check(sample.interior:IsShown() and sample.interior.SetAlphaArgs[1]==.72
        and sample.interior.desaturated and shadow(sample,0),
        "returning to the default restores 72% with the selected tint and clears the shadow alpha without moving the offset")
    slider:SetValue(85)
    local reloaded=fresh(e.WhowhoPreviewDB)
    reloaded.Toggle()
    local restored=reloaded.Shell
    restored.SetSection("settings")
    local restoredSample=assert(visibleField(restored.settings,function(t) return t=="Chromie" end)):GetParent():GetParent()
    check(reloaded.db.bannerOpacity==85 and reloaded.db.interfaceColor=="forestGreen"
        and restored.bannerOpacitySlider:GetValue()==85 and restored.bannerOpacityLabel:GetText()=="85%"
        and adjusted(restoredSample,.85) and restoredSample.interior.desaturated,
        "reload applies both saved preferences to the control and sample")
    check(fresh({bannerOpacity=math.huge}).db.bannerOpacity==72,"invalid saved opacity falls back to the legacy default")
    check(fresh({bannerOpacity=5}).db.bannerOpacity==50,"saved opacity below the range clamps to 50%")
    check(fresh({bannerOpacity=101}).db.bannerOpacity==100,"saved opacity above the range clamps to 100%")
end

for _,words in ipairs({
    {"frFR","Opacité de la bannière",{"Alertes","Amis","Rencontres","Général","Import/Export","Nouveautés"},{"Dernière heure","Récentes","Antérieures"},"Terminées"},
    {"deDE","Deckkraft des Banners",{"Alarme","Freunde","Treffen","Allgemein","Import/Export","Neuerungen"},{"Letzte Stunde","Neulich","Früher"},"Beendet"},
}) do
    local locale,opacityText,settingsTabs,encounterTabs,endedText=table.unpack(words)
    local p,s,e=H.fresh(root,nil,{484,800},{region=3,time=100})
    e.GetLocale=function() return locale end
    s:event("ADDON_LOADED","WhoWho")
    p.Toggle()
    local S=p.Shell
    S.SetSection("settings")
    local caption=assert(visibleField(S.settings,function(t) return t==opacityText end))
    local _,captionX=caption:GetPoint()
    local _,sliderX=S.bannerOpacitySlider:GetPoint()
    check(sliderX>=captionX+caption:GetUnboundedStringWidth()+8 and S.bannerOpacitySlider:GetWidth()>=48
        and S.bannerOpacityLabel:GetText()=="72%","compact "..locale.." Alerts keeps a usable localized opacity row")
    checkTabs(p,S.settings,settingsTabs,1,2,2)
    S.settingsTabs.general:Click()
    checkTabs(p,S.settings,settingsTabs,4,2,2)
    S.SetSection("encounters")
    local final=visibleField(S.encounters,function(text) return text==encounterTabs[3] end):GetParent()
    final:Click()
    checkTabs(p,S.encounters,encounterTabs,3)
    local finalWidth=final:GetWidth()
    e.GetServerTime=function() return nil end
    S.encounters:Refresh()
    encounterTabs[3]=endedText
    checkTabs(p,S.encounters,encounterTabs,3)
    check(final:GetWidth()==finalWidth,"changing the last tab caption keeps the tab strip stable")
    e.UIParent:SetSize(1280,800)
    S.Layout()
    checkTabs(p,S.encounters,encounterTabs,3)
    S.SetSection("settings")
    checkTabs(p,S.settings,settingsTabs,4,2,1)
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
    local p,s,e=fresh()
    local faction
    e.UnitFactionGroup=function() return faction end
    p.Toggle()
    local S=p.Shell
    local function previewName()
        local title=assert(visibleField(S.settings,function(t) return t=="Alert preview" end))
        for _,name in ipairs({"Chromie","Anduin Wrynn","Warchief Thrall"}) do
            if visibleField(title:GetParent(),function(t) return t==name end) then return name end
        end
    end
    S.SetSection("settings")
    check(previewName()=="Chromie","the preview starts with the neutral name while the faction is unreadable")
    local sample=assert(visibleField(S.settings,function(t) return t=="Chromie" end)):GetParent():GetParent()
    local sizings,size=0,sample.SizeForWidth
    sample.SizeForWidth=function(...) sizings=sizings+1; return size(...) end
    faction="Horde"
    S.settingsTabs.general:Click(); S.settingsTabs.alerts:Click()
    check(previewName()=="Anduin Wrynn" and sizings>0,
        "the preview follows a Horde player once Alerts is shown again, then is sized for the new name")
    faction="Alliance"
    S.SetSection("blacklist"); S.SetSection("settings")
    check(previewName()=="Warchief Thrall","the preview follows an Alliance player when Settings opens")
    faction=s.secret
    S.settingsTabs.general:Click(); S.settingsTabs.alerts:Click()
    check(previewName()=="Chromie","a secret faction falls back to the neutral preview name")
    local found
    for viewport=400,760,4 do
        e.UIParent:SetSize(viewport,800)
        S.Layout()
        local sample=assert(visibleField(S.settings,function(t) return t=="Chromie" end)):GetParent():GetParent()
        local room=sample:GetParent():GetWidth()-24
        if room>310 and room<341 then
            found=true
            check(sample:GetWidth()==room,"a pane between 310 and 341 px wide gives the sample its full width")
            break
        end
    end
    check(found,"a viewport leaves the sample between 310 and 341 px of room")
    e.UIParent:SetSize(484,800); p.SetScale(1)
    local arranged,arrange,width=0,S.settings.Arrange,0
    S.settings.Arrange=function(...) arranged=arranged+1; return arrange(...) end
    S.settings.GetWidth=function() return width end
    S.settings:RefreshAlerts()
    check(arranged==0,"refreshing Alerts while the pane has no width does not lay it out")
    width=640
    S.settings:RefreshAlerts()
    check(arranged==1,"refreshing Alerts lays the pane out once it has a width")
end

print("RESULT blacklist-banner and encounters simulated "..T.count().." passed; no client capability established")
