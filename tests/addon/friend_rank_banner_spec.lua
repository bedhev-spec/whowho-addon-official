-- Friendship rank-up banner: one per rise of a Friend, none on reload or for the Blacklist, behind Blacklist alerts. Simulated.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local HOLD,GAP=8,30
local function badge(n) return string.format("Interface\\PvPRankBadges\\PvPRank%02d",n) end
local function copy(value)
    if type(value)~="table" then return value end
    local out={}
    for k,v in pairs(value) do out[k]=copy(v) end
    return out
end

-- One login on a virtual clock. o.saved: the tables of an earlier login, kept across a reload.
local function login(o)
    o=o or {}
    local p,s,e=H.fresh(root,{newLookNoticeSeen=true},{484,800},{region=3,time=1000})
    local r={now=0,timers={},sounds={},p=p,s=s,e=e}
    e.InCombatLockdown=function() return false end
    e.C_Timer={NewTimer=function(delay,cb)
        local t={due=r.now+delay,cb=cb}
        function t:Cancel() self.cancelled=true end
        r.timers[#r.timers+1]=t
        return t
    end}
    e.C_Sound={PlaySoundWithOptions=function(options) r.sounds[#r.sounds+1]=options end}
    e.WhowhoAchievementDB={version=1,veteran=true,regions={[3]={earned={["whowho.new-chapter"]={at=1,announced=true},["whowho.thanks"]={at=1,announced=true}},keys={}}}}
    if o.saved then e.WhowhoGroupDB,e.WhowhoAddressBookDB,e.WhowhoAchievementDB=copy(o.saved.group),copy(o.saved.book),copy(o.saved.ach) end
    s:event("ADDON_LOADED","WhoWho")
    function r.advance(dt)
        local target=r.now+dt
        while true do
            local nxt
            for _,t in ipairs(r.timers) do
                if not t.cancelled and not t.fired and t.due<=target and (not nxt or t.due<nxt.due) then nxt=t end
            end
            if not nxt then break end
            r.now=nxt.due; nxt.fired=true; nxt.cb()
        end
        r.now=target
    end
    function r.frame() return e.WhowhoAchievementBanner end
    function r.title()
        local f=e.WhowhoAchievementBanner
        return f and f:IsShown() and f.title:GetText() or nil
    end
    -- Every notice handed to the banner, whatever it shows.
    local banner=p.AchievementBanner
    local notice=banner.notice
    r.notices={}
    banner.notice=function(row) r.notices[#r.notices+1]=row; return notice(row) end
    -- The first entry is followed by the 15 s login grace.
    s:event("PLAYER_ENTERING_WORLD"); s:event("LOADING_SCREEN_DISABLED"); r.advance(15)
    function r.save() return {group=copy(e.WhowhoGroupDB),book=p.manual.store.export(),ach=copy(e.WhowhoAchievementDB)} end
    -- A Friend whose GUID comes from a Target observation.
    function r.friend(name,guid)
        local A=p.manual
        local saved=assert(A.save(nil,"friend",name,"",nil))
        assert(A.store.observe(saved.id,3,name,guid,"Target",100,"MAGE",60))
        A.refresh()
        -- Adding a Friend can earn an achievement (Hello, Stranger!): let its banner pass.
        r.advance(HOLD+GAP+2)
        return saved
    end
    -- Raises a player's points to total (one day point per distinct day) and signals the change, as the recorder does.
    local given={}
    function r.points(guid,name,total)
        for i=(given[guid] or 0)+1,total do assert(p.GroupStore.active.noteMember(3,{guid=guid,name=name},100,string.format("%04d-01-01",2000+i))~=nil) end
        given[guid]=total
        p.Signals.emit("groupsChanged")
    end
    function r.row(guid) return p.GroupStore.active.player(3,guid) end
    return r
end

-- One banner per rank-up, with the badge, caption and sentence; the baseline and sub-threshold gains show nothing.
do
    local r=login()
    r.friend("Ari North","Player-3-1")
    local sounds=#r.sounds
    r.points("Player-3-1","Ari North",1)
    r.advance(2)
    check(r.title()==nil and #r.notices==0 and r.row("Player-3-1").announced==1,"the first sighting only records rank 1")
    r.points("Player-3-1","Ari North",4)
    r.advance(2)
    check(r.title()==nil and #r.notices==0,"4 points is still rank 1: no banner")
    r.points("Player-3-1","Ari North",5)
    check(r.title()==nil,"the banner settles for a second first")
    r.advance(1)
    local f=r.frame()
    check(r.title()=="Friend" and f.caption:GetText()=="Friendship" and f.rule:GetText()=="Ari North is now Friend",
        "rank 2 banner reads Friendship / Friend / name is now Friend")
    check(f.medallion.texture==badge(2) and f:GetFrameStrata()=="TOOLTIP","the medallion is the rank 2 badge, in the banner frame")
    check(r.row("Player-3-1").announced==2,"the announced rank is saved on the row")
    check(#r.sounds==sounds,"a rank-up plays no achievement sound")
    -- Repeated signals and a quiet period: still one banner.
    r.p.Signals.emit("groupsChanged"); r.p.Signals.emit("bookChanged")
    r.advance(HOLD+GAP+1)
    check(r.title()==nil and #r.notices==1,"the same rank is not announced again")
    -- The next rise is its own banner.
    r.points("Player-3-1","Ari North",15)
    r.advance(1)
    check(r.title()=="Best Friend" and r.frame().medallion.texture==badge(3) and r.row("Player-3-1").announced==3,"rank 3 is a second banner")
    r.advance(HOLD+GAP+1)
    r.points("Player-3-1","Ari North",100)
    r.advance(1)
    check(r.title()=="Sworn Ally" and r.frame().medallion.texture==badge(5),"a jump over ranks announces the rank reached")
    r.advance(HOLD+GAP+1)
    r.points("Player-3-1","Ari North",150)
    r.advance(2)
    check(r.title()==nil and #r.notices==3,"points past the top rank announce nothing")
end

-- French text.
do
    local r=login()
    r.e.GetLocale=function() return "frFR" end
    r.p.InitLanguage()
    r.friend("Ari North","Player-3-1")
    r.points("Player-3-1","Ari North",1)
    r.points("Player-3-1","Ari North",5)
    r.advance(1)
    local f=r.frame()
    check(r.title()=="Ami" and f.caption:GetText()=="Amitié" and f.rule:GetText()=="Ari North est maintenant Ami","French banner text")
end

-- A reload keeps the announced rank: nothing replays, the next rise still shows.
do
    local r=login()
    r.friend("Ari North","Player-3-1")
    r.points("Player-3-1","Ari North",1)
    r.points("Player-3-1","Ari North",5)
    r.advance(1)
    check(r.title()=="Friend","before the reload")
    local saved=r.save()
    local q=login{saved=saved}
    q.advance(HOLD+GAP+1)
    check(q.title()==nil and #q.notices==0 and q.row("Player-3-1").announced==2,"no banner after a reload")
    q.p.Signals.emit("groupsChanged"); q.p.Signals.emit("bookChanged"); q.advance(2)
    check(q.title()==nil and #q.notices==0,"signals after a reload still announce nothing")
    q.points("Player-3-1","Ari North",15)
    q.advance(1)
    check(q.title()=="Best Friend","a rise after a reload shows its banner")
end

-- A Friend first added at a high rank announces nothing for ranks reached as a stranger.
do
    local r=login()
    r.points("Player-3-1","Ari North",20)
    r.friend("Ari North","Player-3-1")
    r.advance(2)
    check(r.title()==nil and #r.notices==0 and r.row("Player-3-1").announced==3,"added at rank 3: recorded, not announced")
    r.points("Player-3-1","Ari North",40)
    r.advance(1)
    check(r.title()=="Ally","the next rise while a Friend shows")
end

-- The Blacklist: no banner for its records; a Friend moved there and back keeps the points and announces nothing new.
do
    local r=login()
    local A=r.p.manual
    local ari=r.friend("Ari North","Player-3-1")
    r.points("Player-3-1","Ari North",1)
    r.points("Player-3-1","Ari North",5)
    r.advance(1)
    check(r.title()=="Friend","rank 2 as a Friend")
    r.advance(HOLD+GAP+1)
    local item
    for _,i in ipairs(A.records) do if i.id==ari.id then item=i end end
    assert(A.save(item,"blacklist",item.fullName,"",nil,{"other"},true))
    for _,i in ipairs(A.records) do if i.id==ari.id then item=i end end
    check(item.membership=="blacklist","moved to the Blacklist")
    check(r.p.FriendRankUi.info(item)==nil,"a Blacklist record has no rank")
    r.advance(HOLD+GAP+2) -- an achievement banner of the move passes
    r.points("Player-3-1","Ari North",15)
    r.advance(2)
    check(#r.notices==1,"a rise on the Blacklist queues no banner")
    check(r.row("Player-3-1").announced==3 and r.row("Player-3-1").days==15,"the Blacklist keeps the row and follows its rank silently")
    assert(A.move(item))
    for _,i in ipairs(A.records) do if i.id==ari.id then item=i end end
    r.advance(HOLD+GAP+2)
    local info=r.p.FriendRankUi.info(item)
    check(item.membership=="friend" and info.points==15 and info.rank==3,"back to Friends: the points are kept")
    check(#r.notices==1,"back to Friends: nothing is announced for the Blacklist stay")
    r.points("Player-3-1","Ari North",40)
    r.advance(1)
    check(r.title()=="Ally","the next rise as a Friend shows")
end

-- A Blacklist alert has priority: the banner waits and returns after it.
do
    local r=login()
    local B=r.p.BlacklistBanner
    r.friend("Ari North","Player-3-1")
    r.points("Player-3-1","Ari North",1)
    B.showLive("Chromie","Griefing")
    r.points("Player-3-1","Ari North",5)
    r.advance(5)
    check(r.title()==nil and r.row("Player-3-1").announced==2,"held while a Blacklist alert is up")
    B.hideLive()
    r.advance(1)
    check(r.title()=="Friend","shown after the alert")
    -- An alert arriving while the rank-up shows pulls it back, and it returns whole.
    r.advance(1)
    B.showLive("Chromie","Griefing")
    check(r.title()==nil,"a new alert pulls the rank-up back")
    B.hideLive()
    r.advance(1)
    check(r.title()=="Friend" and r.frame().rule:GetText()=="Ari North is now Friend","the rank-up returns")
end

-- Two Friends rising together: two banners in turn, never a summary.
do
    local r=login()
    r.friend("Ari North","Player-3-1"); r.friend("Bea North","Player-3-2")
    r.points("Player-3-1","Ari North",1); r.points("Player-3-2","Bea North",1)
    r.points("Player-3-1","Ari North",5); r.points("Player-3-2","Bea North",5)
    r.advance(1)
    local first=r.frame().rule:GetText()
    check(r.title()=="Friend" and (first=="Ari North is now Friend" or first=="Bea North is now Friend"),"the first rank-up shows alone")
    r.advance(HOLD+GAP)
    local second=r.frame().rule:GetText()
    check(r.title()=="Friend" and second~=first,"the second follows after the gap")
    r.advance(HOLD+GAP+1)
    check(r.title()==nil,"no third banner")
end

-- A notice never joins an achievement summary: the achievements keep their summary, the rank-up shows alone, in queue order.
do
    local r=login()
    r.friend("Ari North","Player-3-1")
    r.points("Player-3-1","Ari North",1)
    r.p.AchievementBanner.enqueue("whowho.test-banner")
    r.p.AchievementBanner.enqueue("whowho.test-sound")
    r.points("Player-3-1","Ari North",5)
    r.advance(1)
    check(r.title()=="2 achievements earned","the two achievements make their summary")
    r.advance(HOLD+GAP)
    check(r.title()=="Friend" and r.frame().rule:GetText()=="Ari North is now Friend","the rank-up follows alone")
    r.advance(HOLD+GAP+1)
    -- A notice first: it shows alone, the achievements after it.
    r.points("Player-3-1","Ari North",15)
    r.p.AchievementBanner.enqueue("whowho.test-banner")
    r.p.AchievementBanner.enqueue("whowho.test-sound")
    r.advance(1)
    check(r.title()=="Best Friend","a queued rank-up shows first, alone")
    r.advance(HOLD+GAP)
    check(r.title()=="2 achievements earned","the achievements follow as a summary")
end

-- Boot: saved rows without an announced rank are baselined at login, with no banner.
do
    local r=login()
    r.friend("Ari North","Player-3-1")
    r.points("Player-3-1","Ari North",1)
    r.points("Player-3-1","Ari North",20)
    r.advance(1)
    r.advance(HOLD+GAP+1)
    local saved=r.save()
    local stripped=0
    local function strip(t)
        for k,v in pairs(t) do
            if k=="announced" and type(v)=="number" then t[k]=nil; stripped=stripped+1 elseif type(v)=="table" then strip(v) end
        end
    end
    strip(saved.group)
    check(stripped==1,"fixture: the saved row loses its announced rank")
    local q=login{saved=saved}
    q.advance(HOLD+GAP+1)
    check(#q.notices==0 and q.title()==nil and q.row("Player-3-1").announced==3,"the boot step baselines the saved row without a banner")
end

-- A click on a rank-up banner opens Friends, not Achievements, and ends the banner.
do
    local r=login()
    local S=r.p.Shell
    r.friend("Ari North","Player-3-1")
    r.points("Player-3-1","Ari North",1)
    r.points("Player-3-1","Ari North",5)
    r.advance(1)
    check(r.title()=="Friend","fixture: the rank-up shows")
    r.p.Toggle(); S.SetSection("achievements")
    check(S.section=="achievements","fixture: the window sits on Achievements")
    r.frame().pointerOver=true
    r.frame().scripts.OnMouseUp(r.frame(),"LeftButton")
    check(S.section=="friend" and r.title()==nil,"a click on the rank-up opens Friends and ends the banner")
end

-- Bad notices are ignored.
do
    local r=login()
    local B=r.p.AchievementBanner
    B.notice(nil); B.notice("x"); B.notice({title=1,texture="a"}); B.notice({title="a"})
    B.notice({title="Hello",texture=badge(2),line="Line"})
    r.advance(5)
    check(r.title()==nil,"a notice needs a text caption, title and texture")
    B.notice({title="Hello",texture=badge(2),caption="Cap",line="Line"})
    r.advance(1)
    check(r.title()=="Hello" and r.frame().caption:GetText()=="Cap" and r.frame().rule:GetText()=="Line","a valid notice shows as given")
end

-- A Friend deleted and re-added after earning points while not a Friend: no banner for the ranks reached meanwhile.
do
    local r=login()
    local saved=r.friend("Ari North","Player-3-1")
    r.points("Player-3-1","Ari North",1); r.advance(2)
    r.points("Player-3-1","Ari North",5); r.advance(1)
    check(r.title()=="Friend" and #r.notices==1,"fixture: rank 2 shows once")
    r.advance(HOLD+GAP+1)
    local item
    for _,x in ipairs(r.p.manual.records) do if x.id==saved.id then item=x end end
    check(r.p.manual.delete(item),"fixture: the Friend is deleted")
    r.p.manual.refresh()
    r.points("Player-3-1","Ari North",15); r.advance(2)
    r.friend("Ari North","Player-3-1"); r.advance(2)
    check(r.title()==nil and #r.notices==1 and r.row("Player-3-1").announced==3,"re-added: no banner, announced is the current rank")
    r.points("Player-3-1","Ari North",100); r.advance(1)
    check(r.title()=="Sworn Ally" and #r.notices==2,"a later real rise still shows")
end

-- An aborted pass keeps the last Friend set: a Friend it never reached is not "new" on the next check, so its rank-up still shows.
local function twoRisen()
    local r=login()
    r.friend("Ari North","Player-3-1"); r.friend("Bea North","Player-3-2")
    r.points("Player-3-1","Ari North",1); r.points("Player-3-2","Bea North",1)
    r.advance(HOLD+GAP+2)
    -- Both reach 5 points with no signal between: one check sees both rises.
    for i=2,5 do
        for _,x in ipairs({{"Player-3-1","Ari North"},{"Player-3-2","Bea North"}}) do
            assert(r.p.GroupStore.active.noteMember(3,{guid=x[1],name=x[2]},100,string.format("%04d-01-01",2000+i))~=nil)
        end
    end
    return r
end
do
    local r=twoRisen()
    local AB=r.p.AchievementBanner
    local real,calls=AB.notice,0
    AB.notice=function(row) calls=calls+1; if calls==1 then error("boom",0) end return real(row) end
    local n0=#r.notices
    check(not pcall(r.p.FriendRankUi.check) and calls==1,"fixture: the first banner throws and aborts the pass")
    AB.notice=real
    r.p.FriendRankUi.check()
    check(#r.notices-n0==1 and r.notices[#r.notices].title=="Friend","the Friend the pass never reached still gets its banner")
    check(r.row("Player-3-1").announced==2 and r.row("Player-3-2").announced==2,"both rows are marked")
    r.p.FriendRankUi.check()
    check(#r.notices-n0==1,"a further check adds nothing")
end
do
    local r=twoRisen()
    local store=r.p.GroupStore.active
    local real,first,thrown=store.player,nil,false
    store.player=function(region,guid)
        first=first or guid
        if guid==first and not thrown then thrown=true; error("read",0) end
        return real(region,guid)
    end
    local n0=#r.notices
    check(not pcall(r.p.FriendRankUi.check) and thrown,"fixture: a read throws and aborts the pass")
    store.player=real
    r.p.FriendRankUi.check()
    check(#r.notices-n0==2 and r.row("Player-3-1").announced==2 and r.row("Player-3-2").announced==2,"both Friends get a banner once the read recovers")
end

print(string.format("RESULT friend-rank-banner %d passed",count))
