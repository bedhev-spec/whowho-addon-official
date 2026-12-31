-- Save reminder banner: look, click reloads, close dismisses, priority against the achievement and Blacklist banners.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/save_reminder_support.lua")(root)
local check,login=T.check,T.login
local MIN=60
local MEDALLION="Interface\\AddOns\\WhoWho\\Media\\Achievement-general-whowho-1-0.tga"

-- A login with an unsaved change and the world entered; the 15 s login grace and the first-run banner have drained, and the reminder falls due 45 minutes on.
local function due(o)
    o=o or {}
    o.timers=true
    local r=login(o)
    r.enter()
    r.advance(180)
    r.change()
    return r
end
-- The first reminder is due 45 minutes after the change; the achievement banner has long finished by then.
local function show(r)
    r.advance(45*MIN)
    return r.card()
end

-- Look: the achievement banner frame on the Blacklist alert field and rim, the logo medallion, English text.
do
    local r=due()
    check(r.card()==nil,"nothing is built before the reminder falls due")
    local f=show(r)
    check(f and f:IsShown() and r.shown(),"the banner shows when due")
    check(f.kind=="Button" and f:GetFrameStrata()=="FULLSCREEN_DIALOG","a button above the world, in the Blacklist alert layer")
    check(f.EnableMouseArgs and f.EnableMouseArgs[1]==true,"it takes the mouse")
    check(f.width==400 and f.medallion.width==68 and f.medallion.texture==MEDALLION,"400 wide with the logo medallion")
    check(f.title:GetText()=="Save your data","title")
    check(f.rule:GetText()=="Save in advance by using /reload. Click to reload.","line")
    local point,anchor,relative,x,y=f:GetPoint()
    check(point=="TOP" and anchor==r.e.UIParent and relative=="TOP" and x==0 and y==-24,"top center, 3% of the screen height down")
    local interior,rim
    for _,n in ipairs(r.s.nodes) do
        if n.parent==f and n.texture==r.p.media.."LedgerBannerInterior.tga" then interior=n end
        if n.parent==f and n.texture==r.p.media.."LedgerRimThin.tga" then rim=n end
    end
    check(interior and rim,"the banner field and the bronze rim")
    check(f.close and f.close:IsShown() and f.close.width==24,"a small close button")
    check(f.interior.SetAlphaArgs[1]==.9 and f.rim.SetAlphaArgs==nil,"fixed 90 % field, no alpha on the rim")
    local fr=due{locale="frFR"}
    local card=show(fr)
    check(card.title:GetText()=="Sauvegardez vos données","French title")
    check(card.rule:GetText()=="Sauvegardez à l’avance avec /reload. Cliquez pour recharger.","French line")
    for _,locale in ipairs({"frFR","deDE"}) do
        local q=due{locale=locale}
        local shown=show(q)
        check(shown.title:GetText()==q.p.L("Save your data") and shown.title:GetUnboundedStringWidth()<=shown.title:GetWidth(),locale.." title fits one line")
        check(shown.rule:GetStringHeight()<=2*math.ceil(select(2,shown.rule:GetFont())*1.3),locale.." line fits two lines")
    end
end

-- Opacity: fixed 90 % whatever the Blacklist banner slider says; plain lettering, constant 1,-1 offset.
do
    local r=due{prefs={bannerOpacity=50}}
    local f=show(r)
    local function plain()
        for _,label in ipairs({f.title,f.rule}) do
            if label.shadowColor[4]~=0 or label.shadowOffset[1]~=1 or label.shadowOffset[2]~=-1 then return false end
        end
        return true
    end
    check(f.interior.SetAlphaArgs[1]==.9 and plain(),"a saved 50 % slider does not touch it: interior .9, plain lettering")
    for _,value in ipairs({30,50,71,72,100}) do
        r.p.BlacklistBanner.setOpacity(value)
        check(f.interior.SetAlphaArgs[1]==.9 and plain(),value.." %: the slider never reaches the save reminder")
    end
end

-- Click reloads the UI once, from the click only.
do
    local r=due()
    check(r.reloads==0,"nothing reloads by itself")
    r.advance(10*MIN)
    check(r.reloads==0,"nor while the banner waits for the next period")
    r.advance(35*MIN)
    local f=r.card()
    check(f:IsShown() and r.reloads==0,"showing the banner does not reload")
    f:Click()
    check(r.reloads==1,"a click reloads the UI")
end

-- Never in combat: the click is ignored, the banner stays.
do
    local r=due()
    local f=show(r)
    r.combat=true
    f:Click()
    check(r.reloads==0 and r.shown(),"a click in combat does nothing")
    r.combat=false
    f:Click()
    check(r.reloads==1,"and works again out of combat")
end

-- A hidden banner or a missing or failing ReloadUI cannot break the click.
do
    local r=due{reload=false}
    local f=show(r)
    check(pcall(f.Click,f) and r.shown(),"no ReloadUI: the click is harmless")
    local q=due{env=function(e) e.ReloadUI=function() error("blocked") end end}
    local g=show(q)
    check(pcall(g.Click,g),"a failing ReloadUI does not raise")
    local idle=due()
    check(idle.p.SaveReminder.click()==nil and idle.reloads==0,"a click with no banner on screen does nothing")
end

-- Close dismisses until the next 45 minutes, without reloading.
do
    local r=due()
    local f=show(r)
    r.advance(3)
    f.close:Click()
    check(not f:IsShown() and not r.shown() and r.reloads==0,"close hides it and does not reload")
    r.advance(45*MIN-3-1)
    check(not f:IsShown(),"it stays away until the next period")
    r.advance(1)
    check(f:IsShown(),"and comes back after 45 minutes")
    r.advance(15)
    check(not f:IsShown(),"shown 15 seconds")
end

-- Right click dismisses like the close button: no reload, back after 45 minutes; left click and other buttons as before.
do
    local r=due()
    local f=show(r)
    check(f.RegisterForClicksArgs and f.RegisterForClicksArgs[1]=="LeftButtonUp" and f.RegisterForClicksArgs[2]=="RightButtonUp","the banner registers left and right clicks")
    f:Click("MiddleButton")
    check(f:IsShown() and r.reloads==0,"another button does nothing")
    r.advance(3)
    f:Click("RightButton")
    check(not f:IsShown() and not r.shown() and r.reloads==0,"a right click hides it and never reloads")
    r.advance(45*MIN-3-1)
    check(not f:IsShown(),"it stays away until the next period")
    r.advance(1)
    check(f:IsShown(),"and comes back after 45 minutes")
    f:Click("LeftButton")
    check(r.reloads==1,"a left click still reloads")
end

-- Priority: a Blacklist alert or its test banner. The reminder waits, and an alert on screen takes it down.
do
    local r=due()
    local B=r.p.BlacklistBanner
    -- The first-run achievement banner drains first, so it does not hold the reminder later.
    r.advance(40)
    B.showLive("Chromie","Griefing")
    r.advance(45*MIN-40)
    check(not r.shown() and r.card()==nil,"held while a Blacklist alert is visible")
    r.advance(30)
    check(not r.shown(),"still held")
    B.hideLive()
    r.advance(2)
    check(r.shown() and r.card():IsShown(),"shown within a poll after the alert is gone")
    B.showLive("Chromie","Griefing")
    check(not r.shown() and not r.card():IsShown(),"an alert arriving takes the banner down")
    r.advance(30)
    check(not r.card():IsShown(),"nothing shows over the alert")
    B.hideLive()
    r.advance(2)
    check(r.card():IsShown(),"it returns after the alert")
    r.advance(14)
    check(r.card():IsShown(),"for a fresh 15 seconds")
    r.advance(1)
    check(not r.card():IsShown(),"and then goes")

    local t=due()
    local TB=t.p.BlacklistBanner
    t.advance(40)
    TB.toggleTest()
    t.advance(45*MIN-40)
    check(not t.shown(),"held behind the Settings test banner")
    TB.hideTest()
    t.advance(2)
    check(t.shown(),"shown once the test banner is gone")
end

-- The Settings test banner opening takes the reminder down like a live alert; it returns with a fresh 15 seconds.
do
    local r=due()
    local TB=r.p.BlacklistBanner
    local f=show(r)
    check(f:IsShown(),"fixture: shown")
    r.advance(5)
    TB.toggleTest()
    check(TB.testShown() and not r.shown() and not f:IsShown(),"the test banner takes the reminder down")
    r.advance(30)
    check(not f:IsShown(),"nothing shows over the test banner")
    TB.hideTest()
    r.advance(2)
    check(f:IsShown(),"it returns after the test banner")
    r.advance(14)
    check(f:IsShown(),"for a fresh 15 seconds")
    r.advance(1)
    check(not f:IsShown(),"and then goes")
end

-- Combat starting while it shows hides it; it returns after combat with a fresh 15 seconds.
do
    local r=due()
    local f=show(r)
    r.advance(5)
    r.startCombat()
    check(not r.shown() and not f:IsShown(),"combat starting takes the banner down")
    r.advance(30)
    check(not f:IsShown(),"it stays away during combat")
    r.endCombat()
    check(f:IsShown(),"it returns when combat ends")
    r.advance(14)
    check(f:IsShown(),"for a fresh 15 seconds")
    r.advance(1)
    check(not f:IsShown(),"and then goes")
end

-- A failing offset read falls back to a fixed distance from the top.
do
    local r=due{env=function(e) e.UIParent.GetHeight=function() return nil end end}
    local f=show(r)
    local _,_,_,_,y=f:GetPoint()
    check(y==-24,"an unreadable screen height puts the banner 24 down")
end

-- Priority: an achievement banner. The reminder waits for it, and achievements never show over the reminder.
do
    local r=due()
    r.advance(45*MIN-2)
    r.report("testBanner")
    r.advance(1)
    check(r.title()=="False Alarm","fixture: an achievement banner is on screen")
    r.advance(1)
    check(not r.shown(),"the reminder waits while the achievement banner is up")
    r.advance(8)
    check(r.title()==nil and not r.shown(),"and through its 30 s gap")
    r.advance(30)
    check(r.shown(),"it shows once the achievement banner is done")
    r.report("testSound")
    r.advance(5)
    check(r.title()==nil and r.shown(),"an achievement unlocked meanwhile does not show over the reminder")
    r.advance(10)
    check(not r.shown(),"the reminder ends")
    r.advance(1)
    check(r.title()=="Is This Thing On?","and the waiting achievement follows")
end

-- Priority: the new-look notice.
do
    -- A marked change, not a real save: a real Friend add would earn an achievement that waits behind the notice too.
    local r=login{timers=true,prefs={scale=1,leaderboardNoticeSeen=false},settled=true}
    r.enter()
    r.s:closeSpecialWindows()
    r.p.SaveReminder.mark()
    r.advance(45*MIN)
    check(r.e.WhowhoPreviewNewLookNotice:IsShown() and not r.shown(),"held behind the new-look notice")
    for _,n in ipairs(r.e.WhowhoPreviewNewLookNotice.children) do
        if n.kind=="Button" and n.label and n.label:GetText()=="Keep it" then n:Click() end
    end
    r.advance(2)
    check(r.shown(),"shown after the notice is closed")
end

-- A Blacklist alert still pulls a shown achievement banner back (the reminder chains the hook).
do
    local r=login{timers=true}
    r.enter()
    r.advance(17)
    check(r.title()=="Thanks for Sticking Around","fixture: an achievement banner is up after the login grace")
    r.p.BlacklistBanner.showLive("Chromie","Griefing")
    check(r.title()==nil,"the alert pulls it back")
end

-- A banner that cannot be built is dropped for the period and not retried every poll.
do
    local built=0
    local r=login{timers=true,env=function(e)
        local create=e.CreateFrame
        e.CreateFrame=function(kind,name,...)
            if name=="WhowhoSaveReminder" then built=built+1; error("build failed") end
            return create(kind,name,...)
        end
    end}
    local told,standard={},r.s.errorHandler
    r.s.errorHandler=function(err) told[#told+1]=err end
    r.enter(); r.change()
    r.advance(45*MIN)
    check(built==1 and not r.shown(),"a failing build shows nothing")
    check(#told==1 and tostring(told[1]):find("build failed",1,true),"the failed build is reported once")
    r.s.errorHandler=standard
    r.advance(45*MIN)
    check(built==1,"and a failed build is not retried at the next period")
end

-- A change made inside the achievement login grace is not held by it: its reminder comes 45 minutes after the change.
do
    local r=login{timers=true}
    r.enter()
    r.advance(10)
    r.change()
    check(r.title()==nil and r.running(),"fixture: in the grace, the clock runs for the change")
    r.advance(45*MIN-1)
    check(not r.shown(),"not before 45 minutes after the change")
    r.advance(1)
    check(r.shown() and r.card():IsShown(),"shown 45 minutes after the change, although the grace ended meanwhile")
end

-- Due before the world loads: with only the update banner pending, the reminder waits through the login grace and the update, then shows.
do
    local function earned(e) e.WhowhoAchievementDB.regions[3].earned["friend.hello-stranger"]={at=1,announced=true} end
    local r=login{timers=true,settled=true,prefs={changelogSeen="0.0.1"},env=earned}
    r.change()
    r.advance(45*MIN)
    r.enter()
    r.advance(4)
    check(r.title()==nil and not r.shown(),"the reminder does not jump the held update banner")
    r.advance(11)
    check(r.title()=="Version "..r.p.Changelog.entries[1].version and not r.shown(),"the update banner shows first")
    r.advance(8+30-1)
    check(not r.shown(),"the reminder waits out the update and its gap")
    r.advance(3)
    check(r.shown(),"then the reminder shows")
end

print(string.format("RESULT save-reminder-banner %d passed 0 failed",T.count))
