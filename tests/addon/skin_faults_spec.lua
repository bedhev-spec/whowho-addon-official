-- WoW Forever look, faults: a painter that throws never stops what it dresses; its error is reported with back-off per error text.
-- Simulated: the fake keeps what the painters were given; the client's error handler is a recorder.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/skin_support.lua")(root,H)
local T=dofile(root.."/tests/addon/save_reminder_support.lua")(root)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function eq(a,b,msg) check(a==b,msg.." (got "..tostring(a)..", want "..tostring(b)..")") end
-- One login with the theme on, a virtual clock for the achievement banner, and a recorder as the client's error handler.
-- o.noHandler: no handler at all. Painters are broken with w.fail after the login, before anything is built.
local function world(o)
    o=o or {}
    local p,s,e=H.fresh(root,K.prefs({theme="forever"}),{1284,800},{region=3,time=1000})
    local w={p=p,s=s,e=e,errors={},now=0,timers={}}
    if o.noHandler then s.errorHandler=nil else s.errorHandler=function(err) w.errors[#w.errors+1]=tostring(err) end end
    e.InCombatLockdown=function() return false end
    e.C_Timer={NewTimer=function(delay,cb)
        local t={due=w.now+delay,cb=cb}
        function t:Cancel() self.cancelled=true end
        w.timers[#w.timers+1]=t
        return t
    end}
    e.C_Sound={PlaySoundWithOptions=function() end}
    e.ReloadUI=function() end
    K.install(e)
    -- The nth own texture made while a painter runs throws: a painter that stops half way.
    local made=e.CreateFrame
    e.CreateFrame=function(...)
        local frame=made(...)
        if w.noBackdrop and frame.SetBackdrop then frame.SetBackdrop=function() error("no backdrop",0) end end
        local create=frame.CreateTexture
        frame.CreateTexture=function(self,...)
            if w.armed then
                w.made=w.made+1
                if w.made==(w.stop or 3) then error("third texture",0) end
            end
            return create(self,...)
        end
        return frame
    end
    -- True Colors is already seen: the theme earns it, and its banner would come first.
    e.WhowhoAchievementDB={version=1,veteran=true,regions={[3]={earned={["whowho.new-chapter"]={at=1,announced=true},["whowho.thanks"]={at=1,announced=true},["whowho.true-colors"]={at=1,announced=true}},keys={}}}}
    s:event("ADDON_LOADED","WhoWho")
    function w.advance(dt)
        local target=w.now+dt
        while true do
            local nxt
            for _,t in ipairs(w.timers) do if not t.cancelled and not t.fired and t.due<=target and (not nxt or t.due<nxt.due) then nxt=t end end
            if not nxt then break end
            w.now=nxt.due; nxt.fired=true; nxt.cb()
        end
        w.now=target
    end
    -- how: "boom" (throws at once), "late" (does its work, then throws), "third" (stops at its third own texture).
    function w.fail(part,how)
        local good=assert(p.skin[part],part)
        p.skin[part]=function(...)
            if how=="late" then good(...); error("late "..part,0) end
            if how=="third" then
                w.armed,w.made=true,0
                local ok,err=pcall(good,...)
                w.armed=false
                check(w.made>=(w.stop or 3),part.." third: the armed fault fired ("..w.made.." of "..(w.stop or 3)..")")
                error(ok and "late "..part or err,0)
            end
            error("boom "..part,0)
        end
    end
    function w.enter() s:event("PLAYER_ENTERING_WORLD"); s:event("LOADING_SCREEN_DISABLED"); w.advance(15) end
    return w
end

-- ---- Blacklist alert ----
local function holds(frame,name,reasons,tag)
    check(frame:IsShown(),tag..": shows")
    eq(frame.character:GetText(),name,tag..": the name")
    eq(frame.reasons:GetText(),reasons,tag..": the reasons")
    check(frame.character.height>0 and frame.reasons.height>0,tag..": both lines are measured")
    check(frame.content.height>=frame.character.height+frame.reasons.height,tag..": the height holds the text")
    check(frame:GetHeight()>=frame.content.height,tag..": the input frame is as tall as the content")
end
local alertParts={"alertBanner","alertSize","alertName","bannerOpacity"}
for _,how in ipairs({"boom","late","third"}) do
    for _,part in ipairs(alertParts) do
        if how~="third" or part=="alertBanner" then
            local tag=part.." "..how
            local w=world()
            w.stop=3  -- the alert makes three own textures: the shade, the body and its line
            w.fail(part,how)
            local B=w.p.BlacklistBanner
            B.toggleTest()
            local test=w.e.WhowhoBlacklistTestBanner
            holds(test,"Chromie","Griefing · Ninja looting",tag.." Test banner")
            -- Its timer still ends it.
            local update=test.scripts.OnUpdate
            for _=1,8 do update(test,1) end
            check(test:IsShown(),tag..": held for 8 seconds")
            update(test,1); update(test,.5)
            check(not test:IsShown(),tag..": hidden after its time")
            B.showLive("Anduin","Spam",nil,nil)
            local live=w.e.WhowhoBlacklistLiveBanner
            holds(live,"Anduin","Spam",tag.." live alert")
            local first=live:GetHeight()
            B.showLive("Bob Rock","Spam · Harassment / toxicity · Ninja looting · Griefing · Advertising · Insults and threats in a group",nil,"MAGE")
            holds(live,"Bob Rock","Spam · Harassment / toxicity · Ninja looting · Griefing · Advertising · Insults and threats in a group",tag.." second alert")
            check(live:GetHeight()>=first,tag..": the second alert is sized to its own text")
            B.hideLive()
            check(not live:IsShown(),tag..": the live alert hides")
            check(#w.errors>=1,tag..": the error was reported ("..#w.errors..")")
            for i=1,60 do B.showLive("Name"..string.char(64+i%26+1),"Spam "..i,nil,nil) end
            check(#w.errors<=6,tag..": reports stay bounded over many paints ("..#w.errors..")")
            holds(live,live.character:GetText(),live.reasons:GetText(),tag.." after many paints")
        end
    end
end

-- ---- Achievement banner, update banner, save reminder ----
local function ids(p,n)
    local list={}
    for _,row in ipairs(p.AchievementCatalog.list) do
        if row.id~="whowho.new-chapter" and row.id~="whowho.thanks" and #list<n then list[#list+1]=row.id end
    end
    return list
end
local toastParts={"toast","toastArrange","rimLight"}
for _,how in ipairs({"boom","late","third"}) do
    for _,part in ipairs(toastParts) do
        if how~="third" or part=="toast" then
            local tag=part.." "..how
            local w=world()
            w.fail(part,how)
            w.enter()
            local p=w.p
            local AB=p.AchievementBanner
            local list=ids(p,4)
            local function frame() return w.e.WhowhoAchievementBanner end
            -- One now; two more queue while it holds, and come after it.
            AB.enqueue(list[1]); w.advance(1.01)
            local f=frame()
            check(f and f:IsShown() and f.title:GetText()==p.L(p.AchievementCatalog.byId[list[1]].title),tag..": one achievement shows")
            check(f.caption:IsShown() and f.rule:IsShown() and f.medallion:IsShown() and not f.hint:IsShown(),tag..": its pieces")
            AB.enqueue(list[2]); AB.enqueue(list[3])
            check(f:IsShown() and f.title:GetText()==p.L(p.AchievementCatalog.byId[list[1]].title),tag..": the first banner keeps the stage")
            w.advance(8)
            check(not f:IsShown(),tag..": the first banner ends")
            w.advance(30.01)
            check(f:IsShown() and f.title:GetText()==p.L("%d achievements earned",2),tag..": the next banner comes after it, nothing lost")
            check(f.hint:IsShown() and not f.rule:IsShown() and f.medals[1]:IsShown() and f.medals[2]:IsShown() and not f.medals[3]:IsShown(),tag..": the summary pieces")
            w.advance(8); w.advance(30.01)
            AB.enqueueUpdate("9.9.9"); w.advance(1.01)
            check(f:IsShown() and f.title:GetText()=="Version 9.9.9" and f.caption:IsShown() and not f.hint:IsShown(),tag..": the update banner shows on the same frame")
            w.advance(8); w.advance(30.01)
            check(not AB.active(),tag..": the queue is empty")
            check(#w.errors>=1 and #w.errors<=8,tag..": reported, and bounded ("..#w.errors..")")
        end
    end
end

-- A SetBackdrop that throws: the banner still shows with its texts, ground and body, only without the edge; nothing reaches the caller.
-- The body keeps the ground's sides and bottom, below the strip: inside the ground without an edge.
local function inside(body,top) local a,z=body.points[1],body.points[2]; return a[4]==4 and a[5]==-top and z[4]==-4 and z[5]==4 end
do
    local w=world()
    w.noBackdrop=true
    local B=w.p.BlacklistBanner
    B.toggleTest()
    local test=w.e.WhowhoBlacklistTestBanner
    holds(test,"Chromie","Griefing · Ninja looting","alert without an edge")
    check(test.content.backdrop==nil,"alert: no edge when SetBackdrop throws")
    check(test.interior.texture==w.p.ForeverSkin.kit.rock and test.skinBody and test.skinBody:IsShown() and test.skinShade,"alert: the ground, shade and body stay")
    check(inside(test.skinBody,27),"alert: the body stays inside the ground")
    eq(#w.errors,0,"alert: the failed edge is not reported as a painter error")
end
do
    local w=world()
    w.noBackdrop=true
    w.enter()
    local AB=w.p.AchievementBanner
    local list=ids(w.p,1)
    AB.enqueue(list[1]); w.advance(1.01)
    local f=w.e.WhowhoAchievementBanner
    check(f and f:IsShown() and f.title:GetText()==w.p.L(w.p.AchievementCatalog.byId[list[1]].title),"toast: shows with its title")
    check(f.backdrop==nil and f.skinBody and f.skinBody:IsShown() and f.skinShade and f.interior.texture==w.p.ForeverSkin.kit.rock,"toast: no edge, ground and body stay")
    check(inside(f.skinBody,27),"toast: the body stays inside the ground")
    eq(#w.errors,0,"toast: no error reported")
end

-- The reminder: still shows, text above, the close button works.
for _,how in ipairs({"boom","late","third"}) do
    for _,part in ipairs({"toast","toastArrange"}) do
        if how~="third" or part=="toast" then
            local tag="reminder "..part.." "..how
            local r=T.login{prefs={theme="forever"},timers=true,env=function(e,s)
                K.install(e)
                s.errorHandler=function() end
            end}
            local p=r.p
            local good=p.skin[part]
            local armed,made,fired=false,0,false
            local e=r.e
            local createFrame=e.CreateFrame
            e.CreateFrame=function(...)
                local frame=createFrame(...)
                local create=frame.CreateTexture
                frame.CreateTexture=function(self,...)
                    if armed then made=made+1; if made==3 then fired=true; error("third texture",0) end end
                    return create(self,...)
                end
                return frame
            end
            p.skin[part]=function(...)
                if how=="boom" then error("boom "..part,0) end
                if how=="late" then good(...); error("late "..part,0) end
                armed,made=true,0
                local ok,err=pcall(good,...)
                armed=false
                check(fired,tag..": the armed fault fired ("..made.." textures)")
                error(ok and "late "..part or err,0)
            end
            r.enter(); r.advance(180); r.change(); r.advance(45*60)
            local f=r.card()
            check(f and f:IsShown() and r.shown(),tag..": the reminder shows")
            eq(f.title:GetText(),"Save your data",tag..": its title")
            check(f.rule:GetText()=="Save in advance by using /reload. Click to reload.",tag..": its line")
            check(f.close:IsShown(),tag..": the close button")
            f.scripts.OnClick(f,"LeftButton")
            eq(r.reloads,1,tag..": a click reloads")
            f.close:Click()
            check(not f:IsShown() and not r.shown(),tag..": the close button dismisses it")
        end
    end
end

-- ---- The window ----
for _,part in ipairs({"button","field","label","font","rosterRow","window"}) do
    local w=world()
    w.fail(part,"boom")
    assert(w.p.manual.save(nil,"friend","Frab Tester","note"))
    assert(w.p.manual.save(nil,"friend","Frcd Tester","note","TANK"))
    w.p.Toggle()
    local S=w.p.Shell
    check(S.window and S.window:IsShown(),part..": the window opens")
    S.SetSection("friend")
    local seen={}
    for _,row in ipairs(S.rows) do if row:IsShown() then seen[#seen+1]=row end end
    check(#seen>=2,part..": the list shows its rows ("..#seen..")")
    S.SetSection("blacklist"); S.SetSection("settings"); S.SetSection("encounters"); S.SetSection("achievements")
    check(#w.errors>=1,part..": the error was reported")
    check(#w.errors<=12,part..": reports stay bounded across the pages ("..#w.errors..")")
end

-- ---- The filter menu ----
-- A choice whose painter fails shows one mark, on the chosen choice only: a selected plate, our check mark, or the dot.
local function marks(button)
    local list={}
    local plate=(button.skinArt or {}).plate
    if plate and plate:IsShown() and tostring(plate.atlas):find("selected",1,true) and not (plate.SetAlphaArgs and plate.SetAlphaArgs[1]==0) then list[#list+1]="plate" end
    local check=button.indicator
    if check and check:IsShown() and not (check.SetAlphaArgs and check.SetAlphaArgs[1]==0) then list[#list+1]="check" end
    if button.skinFilter and button.skinFilter.dot:IsShown() then list[#list+1]="dot" end
    return list
end
for _,how in ipairs({"boom","late","third"}) do
    local tag="filterChoice "..how
    local w=world()
    w.fail("filterChoice",how)
    w.p.Toggle()
    local S=w.p.Shell
    check(S.window and S.window:IsShown(),tag..": the window opens")
    S.SetSection("friend")
    S.facetLinks.roleFilter:Click()
    check(S.filterMenu:IsShown(),tag..": the Role menu opens")
    local function onlyOne(wanted,when)
        local with=0
        for value,button in pairs(S.filterChoices.roleFilter) do
            local list=marks(button)
            if value==wanted then
                check(#list>=1,tag..": "..when..": "..value.." is marked")
                -- The unskinned row shows its plate and its check mark; a painter that ran or stopped shows one mark.
                if how~="boom" then check(#list==1,tag..": "..when..": "..value.." carries one mark ("..table.concat(list,"+")..")") end
                with=with+1
            else
                check(#list==0,tag..": "..when..": "..value.." carries no mark ("..table.concat(list,"+")..")")
            end
        end
        eq(with,1,tag..": "..when..": the chosen choice is among the choices")
    end
    onlyOne("ALL","opened")
    local pick
    for value in pairs(S.filterChoices.roleFilter) do if value~="ALL" and (not pick or value<pick) then pick=value end end
    S.filterChoices.roleFilter[pick]:Click()
    eq(S.roleFilter,pick,tag..": the click filters")
    check(not S.filterMenu:IsShown(),tag..": and closes the menu")
    S.facetLinks.roleFilter:Click()
    check(S.filterMenu:IsShown(),tag..": the menu opens again")
    onlyOne(pick,"after the click")
    check(#w.errors>=1,tag..": the error was reported")
end

-- Two different parts failing: both are reported, neither silences the other.
do
    local w=world()
    w.fail("button","boom"); w.fail("field","boom"); w.fail("label","boom")
    w.p.Toggle()
    local function has(part) for _,err in ipairs(w.errors) do if err:find("boom "..part,1,true) then return true end end end
    check(has("button") and has("field") and has("label"),"each failing part is reported on its own")
    -- And a part that fails again later is not reported per call.
    local before=#w.errors
    for i=1,100 do w.p.Dress("button",{}) end
    check(#w.errors-before<=1,"a part that fails on every call does not flood ("..(#w.errors-before)..")")
end

-- With no error handler nothing raises and the look still draws; the harness handler is what fails a spec on a broken painter.
do
    local w=world{noHandler=true}
    w.fail("alertBanner","boom")
    local ok,err=pcall(w.p.BlacklistBanner.toggleTest)
    check(ok,"without a handler the painter's error does not stop what it dresses ("..tostring(err)..")")
    local w2=world{noHandler=true}
    local fine=pcall(w2.p.BlacklistBanner.toggleTest)
    check(fine,"and a working painter raises nothing")
end

print(("RESULT skin faults %d passed"):format(count))
