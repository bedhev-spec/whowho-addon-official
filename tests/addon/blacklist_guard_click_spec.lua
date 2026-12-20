-- The warning banner's mouse: a left click opens the saved entry, a right click dismisses it. Simulated widgets only.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,shown=T.check,T.shown

-- refuse: the client refuses the modifier event; clicks no longer depend on it.
local function world(refuse)
    local prepare=refuse and function(e)
        local create=e.CreateFrame
        e.CreateFrame=function(kind,name,...)
            local frame=create(kind,name,...)
            if name=="WhowhoBlacklistLiveBanner" then
                local register=frame.RegisterEvent
                frame.RegisterEvent=function(self,event)
                    if event=="MODIFIER_STATE_CHANGED" then return false end
                    return register(self,event)
                end
            end
            return frame
        end
    end
    local p,s,e,A,w=T.guildWorld(nil,prepare)
    e.C_Sound={PlaySoundWithOptions=function() end}
    w.live=function() return e.WhowhoBlacklistLiveBanner end
    function w.invite(name,guid) s:event("PARTY_INVITE_REQUEST",name,false,false,false,false,false,false,guid) end
    function w.press(button) s:routePointer({w.live()},"OnMouseDown",button) end
    function w.release(button) s:routePointer({w.live()},"OnMouseUp",button) end
    -- A press in the first half second after a paint is ignored: a click moves the clock past it first.
    function w.settle() s.advance(.6) end
    function w.click(button) if button=="LeftButton" then w.settle() end w.press(button); w.release(button) end
    function w.timer()
        local found
        for _,node in ipairs(s.nodes) do
            if node.handlers and node.handlers.OnUpdate and node~=s.observer and node~=w.live() then found=node end
        end
        return found
    end
    -- A Guild Blacklist page with one entry; the guild transport itself is not simulated.
    function w.guildRows(names)
        local key=p.GuildBlacklistName.Key
        p.GuildBlacklistActions.records=function()
            local rows={}
            for i,name in ipairs(names) do
                rows[i]={id="g\0"..key(name),scope="g",searchKey=key(name),fullName=name,membership="guildBlacklist",reasonIds={}}
            end
            return rows,"g","ready"
        end
    end
    return p,s,e,A,w
end

local function selectedName(p) return p.Shell.selected and p.Shell.selected.fullName end

do
    local p,s,e,A,w=world()
    local rex=s:add("Rex Hunter","gp1")
    s:add("Other Person","gp2")
    w.invite("Rex Hunter","gp1")
    local live=w.live()
    check(shown(live),"fixture: a warning is up")
    -- Ctrl is not needed, and holding it changes nothing.
    e.IsControlKeyDown=function() return false end
    w.click("LeftButton")
    check(p.Shell.window:IsShown() and p.Shell.section=="blacklist" and selectedName(p)==rex.fullName,
        "a plain left click opens the Blacklist page on the warned Personal entry")
    check(shown(live),"the warning stays up")
    p.Shell.window:Hide()
    p.Shell.Select(nil)
    e.IsControlKeyDown=function() return true end
    w.click("LeftButton")
    check(p.Shell.window:IsShown() and p.Shell.section=="blacklist" and selectedName(p)==rex.fullName,
        "a left click with Ctrl held opens it too")
end

do
    -- A press during the first half second after the paint opens nothing; a later click does.
    local p,s,e,A,w=world()
    local rex=s:add("Rex Hunter","gp1")
    w.invite("Rex Hunter","gp1")
    s.advance(.4)
    w.press("LeftButton"); w.release("LeftButton")
    check(not p.Shell.window,"a press right after the paint opens nothing")
    w.press("LeftButton")
    s.advance(.2)
    w.release("LeftButton")
    check(not p.Shell.window,"a press that began early stays spent when released after the delay")
    w.press("LeftButton"); w.release("LeftButton")
    check(p.Shell.window:IsShown() and selectedName(p)==rex.fullName,"a click after the delay opens the entry")
end

do
    -- A clock that cannot be read never blocks a click: not at the press, not at the paint.
    local p,s,e,A,w=world()
    local rex=s:add("Rex Hunter","gp1")
    local clock=e.GetTime
    w.invite("Rex Hunter","gp1")
    e.GetTime=function() return nil end
    w.press("LeftButton"); w.release("LeftButton")
    check(p.Shell.window:IsShown() and selectedName(p)==rex.fullName,"an unreadable clock at the press allows the click")
    local q,qs,qe,QA,qw=world()
    local rex2=qs:add("Rex Hunter","gp1")
    local qclock=qe.GetTime
    qe.GetTime=function() return nil end
    qw.invite("Rex Hunter","gp1")
    qe.GetTime=qclock
    qw.press("LeftButton"); qw.release("LeftButton")
    check(q.Shell.window:IsShown() and selectedName(q)==rex2.fullName,"an unreadable clock at the paint allows the click")
end

do
    -- A release away from the banner opens nothing.
    local p,s,e,A,w=world()
    s:add("Rex Hunter","gp1")
    w.invite("Rex Hunter","gp1")
    w.settle()
    w.press("LeftButton")
    w.live().pointerOver=false
    s:fire(w.live(),"OnMouseUp","LeftButton")
    check(not p.Shell.window,"a left release off the banner opens nothing")
    w.live().pointerOver=true
    s:fire(w.live(),"OnLeave")
    w.release("LeftButton")
    check(not p.Shell.window,"a left release after leaving the banner opens nothing")
    -- Only a left press arms a left release.
    w.settle()
    w.press("MiddleButton")
    w.release("LeftButton")
    check(not p.Shell.window,"a left release after a middle press opens nothing")
    w.press("RightButton")
    w.release("LeftButton")
    check(not p.Shell.window,"a left release after a right press opens nothing")
end

do
    -- A player on both the Personal and the Guild Blacklist opens the Personal page, from a warning and from an alert.
    for _,viaAlert in ipairs({false,true}) do
        local p,s,e,A,w=world()
        local rex=s:add("Rex Hunter","gp1")
        w.listed={["Rex Hunter"]=true}
        w.guildRows({"Other Guild","Rex Hunter"})
        if viaAlert then s:set("target","Rex Hunter","gp1",true) else w.invite("Rex Hunter","gp1") end
        check(shown(w.live()) and not w.live().reasons:GetText():find("Guild Blacklist",1,true),"fixture: a Personal banner")
        w.click("LeftButton")
        check(p.Shell.section=="blacklist" and selectedName(p)==rex.fullName,
            "a Personal and Guild player opens the Personal entry, from "..(viaAlert and "an alert" or "a warning"))
    end
end

do
    -- A left press then a middle release opens nothing.
    local p,s,e,A,w=world()
    s:add("Rex Hunter","gp1")
    w.invite("Rex Hunter","gp1")
    w.settle()
    w.press("LeftButton")
    w.release("MiddleButton")
    check(not p.Shell.window,"a left press followed by a middle release opens nothing")
end

do
    -- A drag moves the banner and saves its position; the release opens nothing.
    local p,s,e,A,w=world()
    s:add("Rex Hunter","gp1")
    w.invite("Rex Hunter","gp1")
    local live=w.live()
    w.settle()
    w.press("LeftButton")
    s:fire(live,"OnDragStart")
    s:fire(live,"OnDragStop")
    w.release("LeftButton")
    check(not p.Shell.window and p.db.bannerPosition,"a drag opens nothing and saves the position")
end

do
    -- A click in combat opens the window without an error.
    local p,s,e,A,w=world()
    local rex=s:add("Rex Hunter","gp1")
    w.invite("Rex Hunter","gp1")
    local errors=0
    s.errorHandler=function() errors=errors+1 end
    s.combat(true)
    check(pcall(w.click,"LeftButton") and errors==0,"a click in combat raises no error")
end

do
    -- A Friend who is also on the Guild Blacklist is warned as a Guild entry and opens the Guild page.
    local p,s,e,A,w=world()
    s:add("Guild Friend","gf9",nil,"friend")
    w.listed={["Guild Friend"]=true}
    w.guildRows({"Other Guild","Guild Friend"})
    w.invite("Guild Friend","gf9")
    check(shown(w.live()) and w.live().reasons:GetText():find("Guild Blacklist",1,true),"fixture: a Guild warning for a Friend")
    w.click("LeftButton")
    check(p.Shell.section=="guildBlacklist" and selectedName(p)=="Guild Friend","a Friend on the Guild list opens the Guild page")
end

do
    -- The window sits on another page and the Blacklist page filter hides the entry.
    local p,s,e,A,w=world()
    local rex=s:add("Rex Hunter","gp1")
    s:add("Other Person","gp2")
    p.Toggle()
    p.Shell.nav.blacklist:Click()
    p.Shell.searchBox:SetText("Other")
    p.Shell.nav.friend:Click()
    check(p.Shell.section=="friend","fixture: the window sits on the Friends page")
    w.invite("Rex Hunter","gp1")
    w.click("LeftButton")
    check(p.Shell.section=="blacklist" and p.Shell.searchBox:GetText()=="Other","the click switches to the filtered Blacklist page")
    check(selectedName(p)==rex.fullName,"and the entry the filter hides is selected")
end

do
    -- A renamed Personal player is found by the saved record, not the name on the banner.
    local p,s,e,A,w=world()
    local rex=s:add("Rex Hunter","gp1")
    w.invite("New Name","gp1")
    check(w.live().character:GetText()=="New Name","fixture: the banner shows the new name")
    w.click("LeftButton")
    check(p.Shell.section=="blacklist" and selectedName(p)==rex.fullName,"a renamed Personal player opens the saved entry")
end

do
    -- A Guild-only player opens on the Guild Blacklist page.
    local p,s,e,A,w=world()
    w.listed={["Guild Only"]=true}
    w.guildRows({"Other Guild","Guild Only"})
    w.invite("Guild Only","gg2")
    check(shown(w.live()) and w.live().reasons:GetText():find("Guild Blacklist",1,true),"fixture: a Guild warning")
    w.click("LeftButton")
    check(p.Shell.window:IsShown() and p.Shell.section=="guildBlacklist" and selectedName(p)=="Guild Only",
        "a left click opens the Guild Blacklist page on the entry")
end

do
    -- A sightings alert opens the entry for a Personal, a renamed, a Guild-only and a Friend-on-Guild player.
    local cases={
        {"Personal","Rex Hunter","gp1","blacklist","Rex Hunter",function(w,s) s:add("Rex Hunter","gp1") end},
        {"renamed","New Name","gp1","blacklist","Rex Hunter",function(w,s) s:add("Rex Hunter","gp1") end},
        {"Guild-only","Guild Only","gg2","guildBlacklist","Guild Only",function(w) w.listed={["Guild Only"]=true}; w.guildRows({"Other Guild","Guild Only"}) end},
        {"Friend on the Guild list","Guild Friend","gf9","guildBlacklist","Guild Friend",function(w,s)
            s:add("Guild Friend","gf9",nil,"friend"); w.listed={["Guild Friend"]=true}; w.guildRows({"Other Guild","Guild Friend"}) end},
    }
    for _,case in ipairs(cases) do
        local label,name,guid,page,selected,prepare=table.unpack(case)
        local p,s,e,A,w=world()
        prepare(w,s)
        s:set("target",name,guid,true)
        check(shown(w.live()) and w.live().character:GetText()==name,label..": fixture: a sightings alert is up")
        local recorded=A.encounterLedger.snapshot(3,nil).Now
        local count,start=#recorded,recorded[1] and recorded[1].lastObservedAt
        w.click("LeftButton")
        check(p.Shell.window:IsShown() and p.Shell.section==page and selectedName(p)==selected,
            label..": a left click on the alert opens the entry's page with it selected")
        local after=A.encounterLedger.snapshot(3,nil).Now
        check(shown(w.live()) and #after==count and (not start or after[1].lastObservedAt==start),
            label..": the alert stays up and the encounter row is as recorded")
    end
end

do
    -- The entry is gone before the click: nothing opens, nothing breaks.
    local p,s,e,A,w=world()
    local rex=s:add("Rex Hunter","gp1")
    w.invite("Rex Hunter","gp1")
    w.settle()
    w.press("LeftButton")
    assert(A.store.move(rex.id,"friend",e.GetServerTime()))
    A.refresh()
    w.release("LeftButton")
    check(not p.Shell.window and shown(w.live()),"a deleted Personal entry opens nothing")
    local q,qs,qe,QA,qw=world()
    qw.listed={["Guild Only"]=true}
    qw.guildRows({"Other Guild","Guild Only"})
    qw.invite("Guild Only","gg2")
    qw.guildRows({})
    qw.click("LeftButton")
    check(not q.Shell.window,"a removed Guild entry opens nothing")
end

do
    -- A dialog is up: the click opens nothing and does not break the next one.
    local p,s,e,A,w=world()
    local rex=s:add("Rex Hunter","gp1")
    p.Toggle()
    p.Shell.scrim:Show()
    w.invite("Rex Hunter","gp1")
    w.click("LeftButton")
    check(p.Shell.section~="blacklist" or selectedName(p)~=rex.fullName,"a dialog scrim blocks the open")
    p.Shell.scrim:Hide()
    w.click("LeftButton")
    check(p.Shell.section=="blacklist" and selectedName(p)==rex.fullName,"and the next click works")
end

do
    -- A repaint between press and release spends the click.
    local p,s,e,A,w=world()
    s:add("Rex Hunter","gp1"); s:add("Other Person","gp2")
    w.invite("Rex Hunter","gp1")
    w.settle()
    w.press("LeftButton")
    s.advance(2)
    w.invite("Other Person","gp2")
    w.release("LeftButton")
    check(not p.Shell.window,"a repaint between press and release opens nothing")
    w.press("RightButton")
    s.advance(2)
    w.invite("Rex Hunter","gp1")
    w.release("RightButton")
    check(shown(w.live()),"a repaint between a right press and release dismisses nothing")
end

do
    -- Right click dismisses the warning; the next warning and the next alert still show.
    local p,s,e,A,w=world()
    local B=p.BlacklistBanner
    s:add("Rex Hunter","gp1")
    w.invite("Rex Hunter","gp1")
    local live=w.live()
    local timer=w.timer()
    w.release("RightButton")
    check(shown(live),"a release with no press dismisses nothing")
    w.click("RightButton")
    check(not shown(live) and not B.liveOwner(),"a right click dismisses the warning")
    timer.handlers.OnUpdate(timer,.1)
    check(not timer.handlers.OnUpdate,"and the guard timer stops at its next frame")
    s.advance(2)
    w.invite("Rex Hunter","gp1")
    check(shown(live) and live.character:GetText()=="Rex Hunter","the next warning still shows")
    w.click("RightButton")
    s.advance(5)
    local target=s:add("Target Person","gt1")
    s:set("target",target.fullName,target.guid,true)
    s.advance(3)
    check(shown(live) and live.character:GetText()=="Target Person","the next sightings alert still shows")
    w.click("RightButton")
    check(not shown(live),"a right click on a sightings alert dismisses it")
end

do
    -- With the modifier event refused the clicks still work, and the banner fades and hides on its timer.
    local p,s,e,A,w=world(true)
    local rex=s:add("Rex Hunter","gp1")
    w.invite("Rex Hunter","gp1")
    w.click("LeftButton")
    check(p.Shell.section=="blacklist" and selectedName(p)==rex.fullName and shown(w.live()),
        "with the modifier event refused a left click still opens the entry")
    w.click("RightButton")
    check(not shown(w.live()),"with the modifier event refused a right click still dismisses")
end

do
    -- The same refusal: the warning still fades and hides on its timer.
    local p,s,e,A,w=world(true)
    s:add("Rex Hunter","gp1")
    w.invite("Rex Hunter","gp1")
    local timer=w.timer()
    timer.handlers.OnUpdate(timer,9)
    check(not shown(w.live()) and not timer.handlers.OnUpdate and not p.BlacklistBanner.liveOwner(),"the banner still fades and hides on its timer")
end

do
    -- Two Blacklist entries: the warned one is not first in the book, and it is the one selected.
    local p,s,e,A,w=world()
    local aaa=s:add("Aaa Blocked","ga1")
    local rex=s:add("Rex Hunter","gp1")
    local first
    for _,record in ipairs(A.records) do
        if record.membership=="blacklist" then first=first or record end
    end
    check(first and first.id==aaa.id and first.id~=rex.id,"fixture: the warned entry is not the first Blacklist record")
    w.invite("Rex Hunter","gp1")
    w.click("LeftButton")
    check(selectedName(p)==rex.fullName,"the warned entry is selected, not the first Blacklist entry")
    local q,qs,qe,QA,qw=world()
    qs:add("Aaa Blocked","ga1")
    local renamed=qs:add("Rex Hunter","gp1")
    qw.invite("New Name","gp1")
    qw.click("LeftButton")
    check(selectedName(q)==renamed.fullName,"a renamed player is matched by id, not by the first entry")
end

-- Something changes while the window opens or the page switches: the click selects nothing wrong and raises no error.
local changes={
    repaint=function(p,s,e,A,w) w.invite("Other Person","gp2") end,
    removed=function(p,s,e,A,w,rex) assert(A.store.move(rex.id,"friend",e.GetServerTime())); A.refresh() end,
    scrim=function(p) p.Shell.scrim:Show() end,
    client_region=function(p,s) s.region(4) end,
    book_region=function(p,s,e,A) A.region=4 end,
    store=function(p,s,e,A) A.store={} end,
    page=function(p) p.Shell.SetSection("friend") end,
    hidden=function(p,s,e,A,w) w.live():Hide() end,
}
local stages={
    open={name="Open",skip={page=true}},
    section={name="SetSection"},
}
for stage,spec in pairs(stages) do
    for label,change in pairs(changes) do
        if not spec.skip or not spec.skip[label] then
            local p,s,e,A,w=world()
            s:add("Aaa Friend","gf1",nil,"friend")
            local rex=s:add("Rex Hunter","gp1")
            s:add("Other Person","gp2")
            p.Toggle(); p.Shell.window:Hide()
            local realStore,realRegion=A.store,A.region
            w.invite("Rex Hunter","gp1")
            local ran=false
            local real=p.Shell[spec.name]
            p.Shell[spec.name]=function(...)
                local results=table.pack(real(...))
                if not ran then ran=true; change(p,s,e,A,w,rex) end
                return table.unpack(results,1,results.n)
            end
            w.click("LeftButton")
            p.Shell[spec.name]=real
            A.store,A.region=realStore,realRegion
            check(ran,stage.."/"..label..": the change ran")
            check(selectedName(p)~=rex.fullName and not p.Shell.revealSaved,stage.."/"..label..": the entry is not selected")
            -- Ownership lost while the window opened: the page does not even switch.
            if stage=="open" and (label=="repaint" or label=="client_region" or label=="book_region" or label=="store") then
                check(p.Shell.section=="friend",stage.."/"..label..": the page stays put")
            end
            -- Undo the change: the next, clean click selects the entry.
            if label=="scrim" or label=="repaint" then
                p.Shell.scrim:Hide()
                s.advance(2)
                w.invite("Rex Hunter","gp1")
                w.click("LeftButton")
                check(p.Shell.section=="blacklist" and selectedName(p)==rex.fullName,stage.."/"..label..": a clean click afterwards selects the entry")
            end
        end
    end
end

do
    -- A right press that leaves the banner, or is released off it, dismisses nothing.
    local p,s,e,A,w=world()
    s:add("Rex Hunter","gp1")
    w.invite("Rex Hunter","gp1")
    local live=w.live()
    w.press("RightButton")
    s:fire(live,"OnLeave")
    w.release("RightButton")
    check(shown(live),"a right press that left the banner dismisses nothing, even released over it")
    w.press("RightButton")
    live.pointerOver=false
    s:fire(live,"OnMouseUp","RightButton")
    check(shown(live),"a right release off the banner dismisses nothing")
    w.click("RightButton")
    check(not shown(live),"fixture: a clean right click still dismisses")
end

-- A right click on a sightings alert: the player and its "+N nearby" stay quiet, the recording goes on, others still alert.
do
    local s,e,A,list,live,sounds=T.gathering({"First Person","Second Person","Third Person","Fourth Person"})
    local errors=0
    s.errorHandler=function() errors=errors+1 end
    local function right(down,up)
        s:routePointer({live},"OnMouseDown","RightButton")
        s:routePointer({live},up or "OnMouseUp","RightButton")
    end
    s:tick(2)
    T.spot(s,list[2])
    s:tick(.25); s:tick(.4)
    check(live.more:GetText()=="+1 other nearby" and sounds()==1,"fixture: an alert with one counted player")
    local recorded=#A.encounterLedger.snapshot(3,nil).Now
    right()
    check(not shown(live),"a right click closes the sightings alert")
    -- A scan before the next update frame, then the frames: no error, nothing alerts again.
    s:event("PLAYER_TARGET_CHANGED")
    s:tick(1)
    check(errors==0 and not shown(live) and sounds()==1,"a scan and an update after the dismissal raise nothing and stay quiet")
    check(#A.encounterLedger.snapshot(3,nil).Now==recorded,"the encounter recording is unaffected")
    s:set("mouseover",nil,nil,true)
    s:tick(1)
    T.spot(s,list[2])
    s:tick(2)
    check(not shown(live) and sounds()==1,"the counted player does not alert because of the dismissal")
    s:set("target",nil,nil,true)
    s:tick(1)
    s:set("target",list[1].fullName,list[1].guid,true)
    s:tick(2)
    check(not shown(live) and sounds()==1,"the dismissed player does not alert again inside its cooldown")
    T.spot(s,list[3])
    s:tick(1); s:tick(1)
    check(shown(live) and live.character:GetText()=="Third Person" and sounds()==2,"a different player still alerts")
    check(errors==0,"no error along the way")
end

do
    -- A right click during the fade (the last half second) still closes a sightings alert.
    for _,pressBefore in ipairs({false,true}) do
        local s,e,A,list,live,sounds=T.gathering({"First Person"})
        s:tick(7.9)
        if pressBefore then s:routePointer({live},"OnMouseDown","RightButton") end
        s:tick(.35)
        check(shown(live) and live.SetAlphaArgs[1]<1,"fixture: the alert is fading")
        if not pressBefore then s:routePointer({live},"OnMouseDown","RightButton") end
        s:routePointer({live},"OnMouseUp","RightButton")
        check(not shown(live),"a right click closes a fading alert"..(pressBefore and " pressed before the fade" or ""))
    end
end

do
    -- Right click: press and release across a repaint, or off the banner, dismiss nothing.
    local s,e,A,list,live,sounds=T.gathering({"First Person","Second Person"})
    s:tick(1)
    s:routePointer({live},"OnMouseDown","RightButton")
    s:event("PLAYER_TARGET_CHANGED")
    A.blacklistGuard.onEvent("PARTY_INVITE_REQUEST","Second Person",false,false,false,false,false,false,list[2].guid)
    check(shown(live) and live.character:GetText()=="Second Person","fixture: a warning repainted the frame")
    s:routePointer({live},"OnMouseUp","RightButton")
    check(shown(live),"a repaint between a right press and release dismisses nothing")
    s:routePointer({live},"OnMouseDown","RightButton")
    live.pointerOver=false
    s:fire(live,"OnMouseUp","RightButton")
    check(shown(live),"a right release off the banner dismisses nothing")
    s:routePointer({live},"OnMouseDown","LeftButton")
    s:routePointer({live},"OnMouseUp","RightButton")
    check(shown(live),"only a right press arms a right release")
    s:routePointer({live},"OnMouseDown","RightButton")
    s:fire(live,"OnLeave")
    s:routePointer({live},"OnMouseUp","RightButton")
    check(shown(live),"leaving the banner cancels the right press")
    s:routePointer({live},"OnMouseDown","RightButton")
    s:routePointer({live},"OnMouseUp","RightButton")
    check(not shown(live),"a clean right click still closes it after those cancelled ones")
end

do
    -- The Test banner: a right click closes it and the Settings button reads "Test banner" again.
    local p,s,e,A=T.fresh()
    p.Toggle()
    p.Shell.nav.settings:Click(); p.Shell.settingsTabs.alerts:Click()
    local button=p.Shell.testBannerButton
    button:Click()
    local test=e.WhowhoBlacklistTestBanner
    check(shown(test) and button.label:GetText()=="Hide test banner","fixture: the Test banner is up")
    s:routePointer({test},"OnMouseDown","LeftButton")
    s:routePointer({test},"OnMouseUp","LeftButton")
    check(shown(test),"a left click leaves the Test banner")
    s:routePointer({test},"OnMouseDown","RightButton")
    test.pointerOver=false
    s:fire(test,"OnMouseUp","RightButton")
    check(shown(test),"a right release off the Test banner closes nothing")
    s:routePointer({test},"OnMouseDown","RightButton")
    s:fire(test,"OnLeave")
    s:routePointer({test},"OnMouseUp","RightButton")
    check(shown(test),"leaving the Test banner cancels the right press")
    s:routePointer({test},"OnMouseDown","RightButton")
    button:Click(); button:Click()
    check(shown(test) and button.label:GetText()=="Hide test banner","fixture: the Test banner was reopened")
    s:routePointer({test},"OnMouseUp","RightButton")
    check(shown(test),"a press on an earlier opening closes nothing")
    s:routePointer({test},"OnMouseDown","RightButton")
    s:routePointer({test},"OnMouseUp","RightButton")
    check(not shown(test) and button.label:GetText()=="Test banner" and not test:GetScript("OnUpdate"),
        "a right click closes the Test banner and the button reads Test banner")
    button:Click()
    check(shown(test),"the Test banner opens again")
end

-- A left click on an alert that counts others ("+N others nearby") opens the Encounters page, Blacklist view, with the
-- shown player's row selected; with no "+N" line it opens the Blacklist entry.
local function paneRows(p)
    local rows={}
    for _,row in ipairs(p.Shell.encounters.children) do
        if row.entry and row:IsShown() then rows[#rows+1]=row end
    end
    return rows
end
local function selectedRow(p)
    for _,row in ipairs(paneRows(p)) do if row.selected then return row.entry.row end end
end
local function listed(p,playerId)
    for _,row in ipairs(paneRows(p)) do if row.entry.row.playerId==playerId then return true end end
end
local function pressTab(p,caption)
    for _,child in ipairs(p.Shell.encounters.children) do
        if child.label and child.label:GetText()==caption then child:Click(); return true end
    end
end
-- First and second are saved players; the alert shows the first and counts the second.
local function plusAlert(w,s,first,second)
    s:set("target",first.fullName,first.guid,true)
    s:set("mouseover",second.fullName,second.guid,true)
    s:tick(.25); s:tick(.4)
    local live=w.live()
    check(shown(live) and live.more:GetText()=="+1 other nearby" and live.groupProgress,
        "fixture: an alert that counts one other player")
    return live
end
local function plusWorld(extra)
    local p,s,e,A,w=world()
    local first=s:add("Rex Hunter","gp1")
    local second=s:add("Other Person","gp2")
    if extra then extra(p,s,e,A,w) end
    return p,s,e,A,w,first,second
end

do
    -- From another page, with the Encounters page on a group view, on another tab, or searching for someone else.
    local setups={
        {"another page",function(p) p.Toggle(); p.Shell.nav.friend:Click() end},
        {"a closed window",function() end},
        {"a group view",function(p) p.Toggle(); p.Shell.SetSection("encounters"); p.Shell.SetEncountersView("group") end},
        {"another tab",function(p) p.Toggle(); p.Shell.SetSection("encounters"); check(pressTab(p,"Recent"),"fixture: the tab is pressed") end},
        {"a search that hides the player",function(p)
            p.Toggle(); p.Shell.SetSection("encounters")
            for _,child in ipairs(p.Shell.encounters.children) do
                if child.kind=="EditBox" then child:SetText("zzz") end
            end
            check(#paneRows(p)==0,"fixture: the search hides every encounter")
        end},
    }
    for _,setup in ipairs(setups) do
        local label,prepare=setup[1],setup[2]
        local p,s,e,A,w,first,second=plusWorld()
        prepare(p,s,e,A,w)
        plusAlert(w,s,first,second)
        w.click("LeftButton")
        check(p.Shell.window:IsShown() and p.Shell.section=="encounters" and p.Shell.encountersView=="blacklist"
            and p.Shell.encounters:IsShown(),label..": a click on a counted alert opens Encounters on the Blacklist view")
        local row=selectedRow(p)
        check(row and row.playerId==first.id,label..": the shown player's row is selected")
        check(listed(p,second.id),label..": the counted player is listed too")
        check(shown(w.live()),label..": the alert stays up")
    end
end

do
    -- Before the "+N" line is painted the click opens the entry; once the next alert repaints without it, again.
    local p,s,e,A,w=plusWorld()
    local rex,other
    for _,record in ipairs(A.records) do
        if record.fullName=="Rex Hunter" then rex=record elseif record.fullName=="Other Person" then other=record end
    end
    s:set("target","Rex Hunter","gp1",true)
    s:set("mouseover","Other Person","gp2",true)
    s:tick(.25)
    local live=w.live()
    check(shown(live) and not live.groupProgress,"fixture: the count is staged but not painted")
    w.click("LeftButton")
    check(p.Shell.section=="blacklist" and selectedName(p)==rex.fullName,"a click before the +N line is painted opens the entry")
    s:tick(.4)
    check(live.groupProgress,"fixture: the count is painted")
    p.Shell.window:Hide(); p.Shell.Select(nil)
    s:tick(8.5)
    local third=s:add("Third Person","gp3")
    s:set("mouseover",third.fullName,third.guid,true)
    s:tick(.25)
    check(shown(live) and live.character:GetText()=="Third Person" and not live.more:IsShown() and not live.groupProgress,
        "fixture: the next alert repaints without a count")
    w.click("LeftButton")
    check(p.Shell.section=="blacklist" and selectedName(p)=="Third Person","after a repaint without +N the click opens the entry again")
end

do
    -- A warning that replaces a counted alert opens the entry.
    local p,s,e,A,w,first,second=plusWorld()
    local live=plusAlert(w,s,first,second)
    s:add("Warned Person","gp4")
    s.advance(2)
    w.invite("Warned Person","gp4")
    check(shown(live) and live.character:GetText()=="Warned Person" and not live.groupProgress,"fixture: the warning repainted the frame")
    w.click("LeftButton")
    check(p.Shell.section=="blacklist" and selectedName(p)=="Warned Person","a warning after a +N alert opens the entry")
end

do
    -- No recorded encounter (clock unavailable): the page opens, nothing is selected, nothing breaks.
    local p,s,e,A,w=world()
    local first=s:add("Rex Hunter","gp1")
    local second=s:add("Other Person","gp2")
    local clock=e.GetServerTime
    e.GetServerTime=function() return nil end
    local errors=0
    s.errorHandler=function() errors=errors+1 end
    plusAlert(w,s,first,second)
    e.GetServerTime=clock
    check(pcall(w.click,"LeftButton") and errors==0,"a click with no recorded encounter raises no error")
    check(p.Shell.section=="encounters" and p.Shell.encounters:IsShown() and selectedRow(p)==nil,
        "the page opens with nothing selected")
end

do
    -- An alert whose meeting has no row (never recorded, or gone by the click) clears an earlier pick and shows no one's details.
    local function pick(p,s,name)
        p.Shell.Open(); p.Shell.SetEncountersView("blacklist"); p.Shell.SetSection("encounters")
        for _,row in ipairs(paneRows(p)) do
            if row.entry.row.name==name then s:fire(row,"OnMouseDown","LeftButton"); row:Click(); return row end
        end
        error("no row "..name)
    end
    local function viewButton(p)
        for _,child in ipairs(p.Shell.encounters.children) do
            if child.kind=="Button" and child.label and child.label:GetText()=="View Blacklist entry" then return child end
        end
    end
    local function cleared(p,label)
        check(p.Shell.window:IsShown() and p.Shell.section=="encounters" and p.Shell.encountersView=="blacklist",
            label..": Encounters opens on the Blacklist view")
        check(selectedRow(p)==nil,label..": no row is selected")
        local view=viewButton(p)
        check(view and not view:IsVisible(),label..": the other player's details are gone")
    end
    local function earlierPick(w,s,p)
        s:add("Third Person","gp3")
        w.meet("Third Person","gp3")
        local row=pick(p,s,"Third Person")
        check(row.selected and viewButton(p):IsVisible(),"fixture: another player's row is picked")
        p.Shell.window:Hide()
        s:tick(8.5) -- the earlier player's own alert fades out
    end

    do
        local p,s,e,_,w,first,second=plusWorld()
        earlierPick(w,s,p)
        local clock=e.GetServerTime
        e.GetServerTime=function() return nil end
        plusAlert(w,s,first,second)
        e.GetServerTime=clock
        w.click("LeftButton")
        cleared(p,"a meeting never recorded")
    end

    do
        local p,s,e,_,w,first,second=plusWorld()
        earlierPick(w,s,p)
        plusAlert(w,s,first,second)
        w.meet(first.fullName,first.guid)
        local rows=e.WhowhoEncounterDB.regions[3]
        for i=#rows,1,-1 do if rows[i].playerId==first.id then table.remove(rows,i) end end
        w.click("LeftButton")
        cleared(p,"a meeting whose row is gone")
    end

    -- A typed filter and its list stay; only the pick goes (typing alone clears the pick, so pick again after it).
    do
        local p,s,e,_,w,first,second=plusWorld()
        earlierPick(w,s,p)
        p.Shell.Open(); p.Shell.SetSection("encounters")
        local box
        for _,child in ipairs(p.Shell.encounters.children) do if child.kind=="EditBox" then box=child end end
        box:SetText("Third")
        check(#paneRows(p)==1 and pick(p,s,"Third Person").selected,"fixture: the one listed row is picked under the filter")
        p.Shell.window:Hide()
        local clock=e.GetServerTime
        e.GetServerTime=function() return nil end
        plusAlert(w,s,first,second)
        e.GetServerTime=clock
        w.click("LeftButton")
        check(box:GetText()=="Third" and #paneRows(p)==1 and selectedRow(p)==nil,
            "a click with no row keeps the typed filter and the list and selects nothing")
    end

    -- An alert that waited behind another one: the "+N" click still selects the player it names, even when the meeting ended.
    local function waited(setup,steps,plus)
        local p,s,e,_,w,first,second=plusWorld()
        if setup then setup(w,s,p) end
        local blocker=s:add("Fourth Person","gp4")
        s:set("target",blocker.fullName,blocker.guid,true); s.advance(1)
        steps(s,first,e)
        for _=1,100 do
            local live=w.live()
            if shown(live) and live.character:GetText()==first.fullName then break end
            s:tick(.25)
        end
        local live=w.live()
        check(shown(live) and live.character:GetText()==first.fullName,"fixture: the waiting alert names the right player")
        if plus then
            s:set("mouseover",second.fullName,second.guid,true); s:tick(.25); s:tick(.4)
            check(live.more:GetText()=="+1 other nearby" and live.groupProgress,"fixture: the waited alert counts one other player")
        end
        return p,s,e,w,first
    end
    local function ended(e,first)
        for _,row in ipairs(e.WhowhoEncounterDB.regions[3]) do
            if row.playerId==first.id and row.endedAt then return true end
        end
    end
    local function leaves(s,first) s:set("target",first.fullName,first.guid,true); s:set("target",nil,nil,true) end

    do
        local p,_,e,w,first=waited(nil,leaves,true)
        check(ended(e,first),"fixture: the meeting had ended before the alert showed")
        w.click("LeftButton")
        local row=selectedRow(p)
        check(p.Shell.section=="encounters" and row and row.playerId==first.id,"a waited alert, player gone: their row is selected")
    end

    do
        local p,_,e,w,first=waited(earlierPick,leaves,true)
        check(ended(e,first),"fixture: the meeting had ended before the alert showed, another row was picked before")
        w.click("LeftButton")
        local row=selectedRow(p)
        check(row and row.playerId==first.id,"a waited alert with another row picked before: their row is selected, not the other one")
    end

    do
        -- The player left for over 5 s and came back before the alert showed.
        local p,_,_,w,first=waited(nil,function(s,first)
            leaves(s,first); s:tick(5.5)
            s:set("target",first.fullName,first.guid,true); s:tick(.5); s:set("target",nil,nil,true)
        end,true)
        w.click("LeftButton")
        local row=selectedRow(p)
        check(row and row.playerId==first.id,"a waited alert, player left and came back: their row is selected")
    end

    do
        -- The identity turns unreadable, the first meeting ends, the same episode meets again in another zone: the open one wins.
        local p,s,e,_,w,first,second=plusWorld()
        local blocker=s:add("Fourth Person","gp4")
        s:set("target",blocker.fullName,blocker.guid,true); s:tick(8.2)
        local zone="Durotar"
        e.GetRealZoneText=function() return zone end
        s:set("target",first.fullName,first.guid,true)
        s:tick(.25)
        s.units.target.restricted=true; s:event("PLAYER_TARGET_CHANGED")
        s:tick(6.5)
        check(w.groups(first.guid)[1].row.endedAt,"fixture: the first meeting ended")
        zone="Orgrimmar"
        s.units.target.restricted=nil; s:event("PLAYER_TARGET_CHANGED")
        for _=1,60 do
            if shown(w.live()) and w.live().character:GetText()==first.fullName then break end
            s:tick(.25)
        end
        local live=w.live()
        check(shown(live) and live.character:GetText()==first.fullName,"fixture: the alert names the right player")
        s:set("mouseover",second.fullName,second.guid,true); s:tick(.25); s:tick(.4)
        check(live.more:GetText()=="+1 other nearby" and live.groupProgress,"fixture: the alert counts one other player")
        local groups=w.groups(first.guid)
        check(#groups==1 and not groups[1].row.endedAt,"fixture: a meeting is open when the alert shows")
        w.click("LeftButton")
        local row=selectedRow(p)
        check(row and row.playerId==first.id and row.zone=="Orgrimmar","the open meeting wins over the one that ended")
    end

    do
        -- No "+N": the click opens the entry of the player the alert names.
        local p,_,_,w,first=waited(nil,leaves,false)
        w.click("LeftButton")
        check(p.Shell.section=="blacklist" and selectedName(p)==first.fullName,"a waited alert without +N opens that player's entry")
    end

    do
        -- The alert goes away just before the page reads its owner: the earlier pick stays.
        local p,s,_,_,w,first,second=plusWorld()
        earlierPick(w,s,p)
        plusAlert(w,s,first,second)
        local pane,reached=p.Shell.encounters
        local real=pane.Refresh
        pane.Refresh=function(self,id,...)
            if id then reached=true; w.live():Hide() end
            return real(self,id,...)
        end
        w.click("LeftButton")
        pane.Refresh=real
        local row=selectedRow(p)
        check(reached,"fixture: the page was asked to select the shown player")
        check(row and row.name=="Third Person","an alert that is gone before the page reads its owner changes nothing")
    end
end

do
    -- A renamed player and a Guild player: the shown name is not the saved name, the row is still the player's.
    local p,s,e,A,w=world()
    local rex=s:add("Rex Hunter","gp1")
    local other=s:add("Other Person","gp2")
    s:set("target","New Name","gp1",true)
    s:set("mouseover",other.fullName,other.guid,true)
    s:tick(.25); s:tick(.4)
    check(w.live().character:GetText()=="New Name" and w.live().groupProgress,"fixture: a renamed player's counted alert")
    w.click("LeftButton")
    check(p.Shell.section=="encounters" and selectedRow(p) and selectedRow(p).playerId==rex.id,"a renamed player's row is selected")

    local q,qs,qe,QA,qw=world()
    qw.listed={["Guild Only"]=true}
    qw.guildRows({"Other Guild","Guild Only"})
    local friend=qs:add("Rex Hunter","gp1")
    qs:set("target","Guild Only","gg2",true)
    qs:set("mouseover",friend.fullName,friend.guid,true)
    qs:tick(.25); qs:tick(.4)
    check(qw.live().character:GetText()=="Guild Only" and qw.live().groupProgress,"fixture: a Guild player's counted alert")
    qw.click("LeftButton")
    local row=selectedRow(q)
    check(q.Shell.section=="encounters" and row and row.name=="Guild Only","a Guild player's row is selected")
end

do
    -- Press rules, drag and right click are unchanged on a counted alert.
    local p,s,e,A,w,first,second=plusWorld()
    local live=plusAlert(w,s,first,second)
    w.settle()
    w.press("LeftButton")
    s:fire(live,"OnDragStart")
    s:fire(live,"OnDragStop")
    w.release("LeftButton")
    check(not p.Shell.window and p.db.bannerPosition,"a drag opens nothing and saves the position")
    w.click("RightButton")
    check(not p.Shell.window and not shown(live),"a right click closes the banner and opens nothing")
end

do
    -- The window opens or the page switches and something changes: nothing is selected, nothing breaks.
    local changes={
        repaint=function(p,s,e,A,w) w.invite("Other Person","gp2") end,
        scrim=function(p) p.Shell.scrim:Show() end,
        client_region=function(p,s) s.region(4) end,
        book_region=function(p,s,e,A) A.region=4 end,
        store=function(p,s,e,A) A.store={} end,
        hidden=function(p,s,e,A,w) w.live():Hide() end,
    }
    for _,stage in ipairs({"Open","SetSection"}) do
        for label,change in pairs(changes) do
            local p,s,e,A,w,first,second=plusWorld()
            p.Toggle(); p.Shell.window:Hide()
            local realStore,realRegion=A.store,A.region
            plusAlert(w,s,first,second)
            local ran=false
            local real=p.Shell[stage]
            p.Shell[stage]=function(...)
                local results=table.pack(real(...))
                if not ran then ran=true; change(p,s,e,A,w) end
                return table.unpack(results,1,results.n)
            end
            local errors=0
            s.errorHandler=function() errors=errors+1 end
            w.click("LeftButton")
            p.Shell[stage]=real
            A.store,A.region=realStore,realRegion
            check(ran and errors==0,stage.."/"..label..": the change ran without an error")
            check(selectedRow(p)==nil or not p.Shell.encounters:IsShown(),stage.."/"..label..": nothing is selected")
        end
    end
end

do
    -- The shown player's entry leaves the Blacklist before the click, moved to Friends or deleted: nothing opens.
    for _,how in ipairs({"moved to Friends","deleted"}) do
        local p,s,e,A,w,first,second=plusWorld()
        plusAlert(w,s,first,second)
        w.settle()
        w.press("LeftButton")
        if how=="deleted" then
            assert(A.store.delete(first.id,first.region,first.fullName,first.guid))
        else
            assert(A.store.move(first.id,"friend",e.GetServerTime()))
        end
        A.refresh()
        w.release("LeftButton")
        check(not p.Shell.window,"a shown entry "..how.." opens nothing")
    end
end

do
    -- The click follows what the banner shows at release: mid fade-in of the "+N" line, and a join painted after the press.
    local p,s,e,A,w,first,second=plusWorld()
    s:set("target",first.fullName,first.guid,true)
    s:set("mouseover",second.fullName,second.guid,true)
    s:tick(.25); s:tick(.1)
    local live=w.live()
    check(shown(live) and live.groupProgress and live.groupProgress>0 and live.groupProgress<1,
        "fixture: the +N line is still fading in")
    w.click("LeftButton")
    check(p.Shell.section=="encounters","a click while the +N line fades in opens Encounters")

    local q,qs,qe,QA,qw,qfirst,qsecond=plusWorld()
    qs:set("target",qfirst.fullName,qfirst.guid,true)
    qs:tick(1)
    local qlive=qw.live()
    check(shown(qlive) and not qlive.groupProgress,"fixture: a plain alert")
    qw.settle()
    qw.press("LeftButton")
    qs:set("mouseover",qsecond.fullName,qsecond.guid,true)
    qs:tick(.25); qs:tick(.4)
    check(qlive.groupProgress,"fixture: a join was painted after the press")
    qw.release("LeftButton")
    check(q.Shell.section=="encounters","a press on a plain alert released after a join opens Encounters")
end

print("RESULT blacklist-guard-click simulated "..T.count().." passed; no client capability established")
