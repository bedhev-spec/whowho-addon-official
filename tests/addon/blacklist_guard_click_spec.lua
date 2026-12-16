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
    w.guildRows({"Guild Only","Other Guild"})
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
    qw.guildRows({"Guild Only"})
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
    -- Right click dismisses the warning only; the next warning and the next alert still show.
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
    check(not timer.handlers.OnUpdate,"and leaves no guard timer running")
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
    check(shown(live),"a right click on a sightings alert does nothing")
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

print("RESULT blacklist-guard-click simulated "..T.count().." passed; no client capability established")
