-- The warning banner's mouse: Ctrl + left click opens the saved entry, a right click dismisses it. Simulated widgets only.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,shown=T.check,T.shown

-- refuse: the client refuses the Ctrl watcher, so the banner has no Ctrl + click.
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
    function w.click(button) w.press(button); w.release(button) end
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
    e.IsControlKeyDown=function() return false end
    w.click("LeftButton")
    check(not p.Shell.window,"a left click without Ctrl does nothing")
    e.IsControlKeyDown=function() return true end
    w.click("LeftButton")
    check(p.Shell.window:IsShown() and p.Shell.section=="blacklist" and selectedName(p)==rex.fullName,
        "Ctrl + left click opens the Blacklist page on the warned Personal entry")
    check(shown(live),"the warning stays up")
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
        "Ctrl + left click opens the Guild Blacklist page on the entry")
end

do
    -- The entry is gone before the click: nothing opens, nothing breaks.
    local p,s,e,A,w=world()
    local rex=s:add("Rex Hunter","gp1")
    w.invite("Rex Hunter","gp1")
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
    -- With the Ctrl watcher refused the banner has no click actions; it still fades and hides on its timer.
    local p,s,e,A,w=world(true)
    s:add("Rex Hunter","gp1")
    w.invite("Rex Hunter","gp1")
    w.click("LeftButton")
    check(not p.Shell.window and shown(w.live()),"without the Ctrl watcher a Ctrl-click opens nothing")
    w.click("RightButton")
    check(shown(w.live()),"without the Ctrl watcher a right click dismisses nothing")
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
    -- A rebind without a repaint neither blocks nor causes a dismissal.
    s:routePointer({live},"OnMouseDown","RightButton")
    e.WhowhoPreview.BlacklistBanner.clearLiveEncounter()
    s:routePointer({live},"OnMouseUp","RightButton")
    check(not shown(live),"a rebind without a repaint does not stop a right click")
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

print("RESULT blacklist-guard-click simulated "..T.count().." passed; no client capability established")
