-- Simulated widgets and native reads. Real game defaults and placement need client validation.
-- Banner and encounters: +N grouping, drag, modifier, click-through and View entry.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh,shown,visibleField,gathering,spot=T.check,T.fresh,T.shown,T.visibleField,T.gathering,T.spot

-- A match spotted while the banner is fully visible joins it, even if the shown player is gone.
do
    local s,e,A,list,live,sounds=gathering({"First Person","Second Person"})
    check(shown(live) and sounds()==1,"the first match alerts")
    s:tick(2)
    s:set("target",nil,nil,true)
    spot(s,list[2])
    s:tick(.25)
    s:tick(.4)
    check(live.more:GetText()=="+1 other nearby" and live.character:GetText()=="First Person" and sounds()==1,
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
    check(live.more:GetText()=="+1 other nearby" and sounds()==1,"a match spotted while still fully visible joins")
    -- The join restarts the hold; fade starts 8 s after it.
    s:tick(7.75)
    spot(s,list[3])
    s:tick(.25)
    check(live.more:GetText()=="+1 other nearby" and shown(live) and sounds()==1,"a match spotted once fading starts waits")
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
    check(live.more:GetText()=="+8 others nearby" and sounds()==1,"joins stop at the pending limit")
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
    check(live.more:GetText()=="+1 other nearby" and sounds==1,"a roster join counts after the staged paint check")
    size=1
    s:set("party1",nil)
    s:event("GROUP_ROSTER_UPDATE")
    s:tick(6)
    size=2
    s:set("party1","Party Person","party")
    s:event("GROUP_ROSTER_UPDATE")
    s:tick(.25)
    s:tick(.4)
    check(live.more:GetText()=="+1 other nearby" and sounds==1,"a counted player who rejoins is not counted twice")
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
    check(live.more:GetText()=="+1 other nearby" and sounds==1,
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
    check(live.more:GetText()=="+2 others nearby" and sounds()==1,"matches at +3 s and +7.5 s join")
    s:tick(.85)
    spot(s,list[4])
    s:tick(.25)
    check(live.more:GetText()=="+2 others nearby" and sounds()==1,"a match after the first eight seconds does not join")
    s:tick(6)
    check(live.character:GetText()=="First Person" and live.more:GetText()=="+2 others nearby",
        "the last join keeps the banner for a full hold")
    s:tick(1.25)
    check(shown(live) and live.character:GetText()=="Fourth Person" and not live.more:IsShown() and sounds()==2,
        "the late match gets its own banner once the joined banner ends, about 16 seconds in")
end

-- Live banner: always draggable, a click without a drag opens the player's Blacklist entry.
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
    -- A press in the first half second after a paint is ignored, so the clock moves past it first.
    local function click(s,live) s.advance(.6); s:routePointer({live},"OnMouseDown","LeftButton"); s:routePointer({live},"OnMouseUp","LeftButton") end
    local function opened(p) return p.Shell.window and p.Shell.window:IsShown() and p.Shell.section=="blacklist"
        and p.Shell.selected and p.Shell.selected.fullName=="First Person" end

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
    check(liveX==63.5 and liveY==-140,"the dragged live banner settles at the clamped position")
    s:tick(9)
    check(not shown(live) and live.EnableMouseArgs[1]==false,"a hidden live banner releases the mouse")
    p.BlacklistBanner.toggleTest()
    local test=e.WhowhoBlacklistTestBanner
    local _,_,_,testX,testY=test:GetPoint()
    check(shown(test) and testX==63.5 and testY==-140,"the test banner opens where the live banner was dropped")
    p.BlacklistBanner.hideTest()
    s:set("target",nil,nil,true)
    s:set("target","Second Person","second",true)
    local _,_,_,againX,againY=live:GetPoint()
    check(shown(live) and againX==63.5 and againY==-140,"a new live banner keeps the saved position")

    p,s,e,live,control=setup()
    control(true)
    click(s,live)
    check(opened(p),"a left click with Ctrl held, without a drag, opens the player's Blacklist entry")

    p,s,e,live,control=setup()
    control(true)
    s.advance(.6)
    s:routePointer({live},"OnMouseDown","LeftButton")
    s:fire(live,"OnDragStart")
    s:fire(live,"OnDragStop")
    s:routePointer({live},"OnMouseUp","LeftButton")
    check(not p.Shell.window and p.db.bannerPosition,"a drag with Ctrl held moves the banner and never opens the entry")

    p,s,e,live,control=setup()
    s.advance(.6)
    s:routePointer({live},"OnMouseDown","LeftButton")
    s:fire(live,"OnDragStart")
    s:fire(live,"OnDragStop")
    s:routePointer({live},"OnMouseUp","LeftButton")
    check(not p.Shell.window and p.db.bannerPosition.x==198,"a plain drag moves the banner, saves it and opens nothing")

    p,s,e,live,control=setup()
    click(s,live)
    check(opened(p) and not p.db.bannerPosition,"a plain click opens the entry and does not move the banner")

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
    check(live.moving and live.more:GetText()=="+1 other nearby" and after[4]==30 and after[5]==-20,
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

-- Live banner mouse: refused modifier event, pending-press lifetime, stale drags.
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
    -- A press in the first half second after a paint is ignored, so the clock moves past it first.
    local function down(s,live) s.advance(.6); s:routePointer({live},"OnMouseDown","LeftButton") end
    local function up(s,live) s:routePointer({live},"OnMouseUp","LeftButton") end
    local function opened(p) return p.Shell.window and p.Shell.window:IsShown() and p.Shell.section=="blacklist"
        and p.Shell.selected and p.Shell.selected.fullName=="First Person" end

    local p,s,e,live,control=setup("MODIFIER_STATE_CHANGED")
    control(true)
    down(s,live)
    up(s,live)
    check(opened(p),"a refused modifier event still lets a click open the entry")
    s:fire(live,"OnDragStart")
    check(live.moving,"a refused modifier event keeps the drag")
    s:fire(live,"OnDragStop")
    check(p.db.bannerPosition.x==198,"a refused modifier event still saves a drag")

    p,s,e,live,control=setup()
    down(s,live)
    control(true)
    s:event("MODIFIER_STATE_CHANGED","LCTRL",1)
    up(s,live)
    check(opened(p),"Ctrl pressed after the mouse went down does not cancel the click")

    p,s,e,live,control=setup()
    control(true)
    down(s,live)
    control(false)
    s:event("MODIFIER_STATE_CHANGED","LCTRL",0)
    up(s,live)
    check(opened(p),"Ctrl released between press and release does not cancel the click")

    p,s,e,live,control=setup()
    control(true)
    down(s,live)
    s:fire(live,"OnLeave")
    up(s,live)
    check(not p.Shell.window,"leaving the banner cancels a pending click")

    p,s,e,live,control=setup()
    control(true)
    down(s,live)
    up(s,live)
    check(opened(p),"fixture: the first release opens the entry")
    p.Shell.window:Hide()
    up(s,live)
    check(not p.Shell.window:IsShown(),"a release consumes the pending press")

    p,s,e,live,control=setup()
    control(true)
    s.advance(.6)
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
    check(opened(p),"the same click does open the player's Blacklist entry")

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
        check(live.more:GetText()=="+1 other nearby" and count==1,"setup: the second player is counted on the first banner")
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

    -- A counted Guild player is freed too: the banner cooldown sits on the plain key the early hide undoes.
    do
        local p,s,e,A=fresh({automaticTarget=false,automaticMouseover=false})
        local count=0
        e.C_Sound={PlaySoundWithOptions=function() count=count+1 end}
        p.GuildBlacklist.bannerLookup=function()
            return function(name) if name=="Guild Person" then return "guild:1","" end end
        end
        local first=s:add("First Person","first")
        s:set("target","First Person","first",true)
        s:tick(.25)
        s:set("mouseover","Guild Person","guild",true)
        for _=1,6 do s:tick(.25) end
        local live=e.WhowhoBlacklistLiveBanner
        check(live.more:GetText()=="+1 other nearby" and count==1,"setup: a Guild player is counted on the first banner")
        s:tick(1)
        assert(A.delete(A.store.get(first.id)))
        s:tick(.25)
        check(shown(live) and live.character:GetText()=="Guild Person" and count==2,
            "a counted Guild player is named at once when the first entry is deleted")
    end

    -- A Guild banner starts the plain-key cooldown, so a Personal row of that name added after it stays quiet.
    do
        local p,s,e=fresh({automaticTarget=false,automaticMouseover=false})
        local count=0
        e.C_Sound={PlaySoundWithOptions=function() count=count+1 end}
        local listed=true
        p.GuildBlacklist.bannerLookup=function()
            return function(name) if listed and name=="Guild Person" then return "guild:1","" end end
        end
        s:set("target","Guild Person","guild",true)
        for _=1,8 do s:tick(.25) end
        check(count==1,"setup: the Guild player alerts")
        s:set("target",nil,nil,true)
        for _=1,60 do s:tick(.25) end
        listed=false
        p.BlacklistBanner.sightingsGuildChanged()
        s:add("Guild Person","guild")
        s:set("target","Guild Person","guild",true)
        for _=1,8 do s:tick(.25) end
        check(count==1,"the Guild banner's cooldown also holds for a Personal row added afterwards")
    end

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
        check(sounds==2 and live.more:GetText()=="+1 other nearby","setup: a grouped player joins through the bypass")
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
    e.C_ClassColor={GetClassColor=function() return {r=.4,g=.8,b=1} end}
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
    check(slot.name.textColor[1]==.4 and slot.faction:GetText()=="Alliance" and view:IsEnabled()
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
    check(slot.name.textColor[1]==.4 and slot.faction:GetText()=="Alliance"
        and ledger.knownFor(slot.entry.row).class.value=="SHAMAN"
        and visibleField(pane,function(t) return t:find("Shaman  ·  Alliance  ·  ",1,true) end),
        "a Friend keeps the class color and faction saved before the move")
    check(not ledger.blacklistRecord(slot.entry.row) and not view:IsEnabled()
        and not visibleField(pane,function(t) return t=="Other" end),
        "a Friend shows no reasons and cannot open a Blacklist entry")
    button("Recent"):Click()
    check(row(wrong) and row(wrong).name.textColor[1]==p.colors.text[1] and row(wrong).faction:GetText()=="Unknown"
        and not ledger.knownFor(row(wrong).entry.row),
        "a conflicting GUID gets no class or faction")
    check(not ledger.knownFor({region=3,name="Tagada",guid="g1",playerId=saved.id})
        and ledger.knownFor({region=3,name=saved.fullName,guid="g1",playerId=saved.id}),
        "a one-part name gets no class or faction")
    check(ledger.knownFor({region=3,name=saved.fullName,guid="g1",playerId=saved.id+1}).class.value=="SHAMAN",
        "another record ID with the saved GUID is the same player and gets its class")
    check(not ledger.knownFor({region=3,name=saved.fullName,guid="other",playerId=saved.id+1}),
        "another record ID with another GUID gets no class or faction")
end

print("RESULT blacklist-banner and encounters simulated "..T.count().." passed; no client capability established")
