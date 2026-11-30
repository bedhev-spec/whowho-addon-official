-- Simulated Forever units, frames and ordinary plate events.
-- New-entry deferral, guild add under another casing and guild rows.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/nameplate_support.lua")(root)
local check,fresh,polling,grouped,party,guilded,ally,hostile,allyGuid,hostileGuid,addEvent,removeEvent,unpack=T.check,T.fresh,T.polling,T.grouped,T.party,T.guilded,T.ally,T.hostile,T.allyGuid,T.hostileGuid,T.addEvent,T.removeEvent,T.unpack

do
    local function quiet(add)
        local s=fresh({guildRows={[hostile]={rev=0}},guildLive=true})
        s:unit("target",ally,allyGuid,"Alliance")
        s:tick(.25)
        local before=s.sounds()
        add(s)
        return s,before
    end
    local function reseen(s,gap)
        s:unit("target")
        s:tick(gap)
        s:unit("target",ally,allyGuid,"Alliance")
        s:tick(.25)
    end
    local s,before=quiet(function(s) assert(s.A.save(nil,"blacklist",ally,"",nil,{"other"})) end)
    reseen(s,100)
    check(s.sounds()==before and not s:live(),"a personal add stays quiet before three minutes")
    reseen(s,79)
    check(s.sounds()==before and not s:live(),"a personal add is still quiet at 179 seconds")
    reseen(s,6)
    check(s.sounds()==before+1 and s:live(),"a personal add alerts on a fresh sighting after 180 seconds")

    s=quiet(function(s)
        local G=s.e.WhowhoPreview.GuildBlacklist
        check(G.add(ally,{"griefing"},nil,(G.context()))=="shared","a guild add of a visible player is saved")
    end)
    check(s.sounds()==0 and not s:live(),"a new Guild Blacklist add of a visible player stays quiet")
    reseen(s,100)
    check(s.sounds()==0 and not s:live(),"a Guild Blacklist add stays quiet before three minutes")
    reseen(s,79)
    check(s.sounds()==0 and not s:live(),"a Guild Blacklist add is still quiet at 179 seconds")
    reseen(s,6)
    check(s.sounds()==1 and s:live(),"a Guild Blacklist add alerts on a fresh sighting after 180 seconds")

    s=quiet(function() end)
    local G=s.e.WhowhoPreview.GuildBlacklist
    s:event("CHAT_MSG_ADDON","WhowhoGuildBL1","E|3:101|,0,"..ally,"GUILD","Fake Peer")
    check(G.list()[1] and s.sounds()==1,"a guildmate's new row still alerts at once")
end

do
    local function folded(typed,other)
        local rows={}
        if other then rows[other]={rev=0} end
        local s=fresh({guildRows=rows,guildLive=true})
        s:unit("target",ally,allyGuid,"Alliance")
        s:tick(.25)
        local G=s.e.WhowhoPreview.GuildBlacklist
        s:unit("target")
        s:tick(6)
        check(G.add(typed,{"griefing"},nil,(G.context()))=="shared","a guild add under another casing is saved")
        return s
    end
    local s=folded("ARI CREEK")
    s:unit("target",ally,allyGuid,"Alliance")
    s:tick(.25)
    check(s.sounds()==0 and not s:live(),"a guild add quiets the player its row matches under another casing")
    s:unit("target")
    s:tick(100)
    s:unit("target",ally,allyGuid,"Alliance")
    s:tick(.25)
    check(s.sounds()==0 and not s:live(),"a guild add under another casing stays quiet before three minutes")
    s:unit("target")
    s:tick(80)
    s:unit("target",ally,allyGuid,"Alliance")
    s:tick(.25)
    check(s.sounds()==1 and s:live(),"a guild add under another casing alerts after three minutes")

    s=fresh({guildRows={},guildLive=true})
    s:add(ally,allyGuid)
    local G=s.e.WhowhoPreview.GuildBlacklist
    check(G.add("ari creek",{"griefing"},nil,(G.context()))=="shared","a guild add beside a personal entry is saved")
    s:unit("target",ally,allyGuid,"Alliance")
    s:tick(.25)
    check(s.sounds()==1,"a personal entry is not quieted by a guild add under another casing")

    local accented="Ári Creek"
    s=folded("Ari Creek",accented)
    s:unit("target",accented,allyGuid,"Alliance")
    s:tick(.25)
    check(s.sounds()==1 and s:live(),"a guild add does not quiet a name that differs by an accent")
end

do
    local function pendingJoin(guildAdd)
        local s=party({guildRows={},guildLive=true})
        assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
        s:members()
        s.e.GetNumSubgroupMembers=function() return 1 end
        s.units.party1={guid=hostileGuid,faction="Horde"}
        s:event("GROUP_ROSTER_UPDATE")
        if guildAdd then
            local G=s.e.WhowhoPreview.GuildBlacklist
            assert(G.add(ally,{"griefing"},nil,(G.context()))=="shared")
        end
        s.units.party1.name=hostile
        s:wait(10)
        return s.sounds()
    end
    check(pendingJoin(false)==1,"a join read late alerts inside the new-entry cooldown")
    check(pendingJoin(true)==1,"a guild add does not drop another player's pending join alert")
end

do
    local s=fresh({guildRows={[hostile]={rev=0}},guildLive=true})
    s:plate("nameplate1",hostile,hostileGuid,"Horde")
    s:tick(.25)
    check(s.sounds()==1,"an existing guild row alerts")
    local G=s.e.WhowhoPreview.GuildBlacklist
    check(G.add(hostile,{"griefing"},"Edited",(G.context()))=="shared","editing a guild row is saved")
    s:removePlate("nameplate1")
    s:tick(40)
    s:plate("nameplate1",hostile,hostileGuid,"Horde")
    s:tick(.25)
    check(s.sounds()==2,"editing an existing guild row starts no quiet window")
end

do
    local s=fresh({guildRows={[ally]={rev=0}}})
    s:unit("target",ally,allyGuid,"Alliance")
    check(s.sounds()==1,"a guild row alerts on its first sighting")
    s:unit("target")
    s:tick(20)
    s:unit("target",ally,allyGuid,"Alliance")
    check(s.sounds()==1,"a guild sighting stays quiet inside the 30 second banner cooldown")
end

do
    -- A player still in view when the new-entry cooldown ends alerts once.
    local function inView(source,add)
        local s=fresh({guildRows={},guildLive=true})
        if source=="target" then s:unit("target",ally,allyGuid,"Alliance")
        else s:plate("nameplate1",ally,allyGuid,"Alliance") end
        s:tick(.25)
        add(s)
        s:event("PLAYER_TARGET_CHANGED")
        return s
    end
    local function personal(s) assert(s.A.save(nil,"blacklist",ally,"",nil,{"other"})) end
    local function guild(s)
        local G=s.e.WhowhoPreview.GuildBlacklist
        assert(G.add(ally,{"griefing"},nil,(G.context()))=="shared")
    end
    for _,source in ipairs({"target","nameplate"}) do
        for name,add in pairs({personal=personal,guild=guild}) do
            local s=inView(source,add)
            s:tick(.25)
            s:tick(100)
            s:tick(79)
            check(s.sounds()==0 and not s:live(),"a "..name.." add in view stays quiet at 179 seconds ("..source..")")
            s:tick(1)
            check(s.sounds()==1 and s:live(),"a "..name.." add in view alerts when the cooldown ends ("..source..")")
            for _=1,12 do s:tick(30) end
            check(s.sounds()==1,"a "..name.." add in view alerts once while still in view ("..source..")")
        end
    end

    local s=fresh({guildRows={},guildLive=true})
    s:add(ally,allyGuid)
    s:unit("target",ally,allyGuid,"Alliance")
    s:tick(.25)
    for _=1,20 do s:tick(30) end
    check(s.sounds()==1,"a shown alert never re-arms for a player who stays in view")

    s=inView("target",personal)
    s:tick(10)
    s.instance("party")
    s:event("PLAYER_LEAVING_WORLD")
    s:event("PLAYER_ENTERING_WORLD")
    s:tick(30)
    s.instance(nil)
    s:event("PLAYER_LEAVING_WORLD")
    s:event("PLAYER_ENTERING_WORLD")
    for _=1,20 do s:tick(10) end
    check(s.sounds()==0 and not s:live(),"a sighting carried out of an instance stays quiet after the cooldown")

    s=fresh({guildRows={},guildLive=true})
    s:add(ally,allyGuid)
    s:unit("target",ally,allyGuid,"Alliance")
    s:tick(.25)
    s:unit("target")
    s:tick(6)
    s:unit("target",ally,allyGuid,"Alliance")
    s:tick(.25)
    for _=1,12 do s:tick(30) end
    check(s.sounds()==1,"a return inside the banner cooldown stays quiet for as long as the player is in view")

    s=party({guildRows={},guildLive=true})
    s:members()
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    s:members(hostile)
    s:wait(5)
    check(s.sounds()==1,"a join during the new-entry cooldown alerts")
    s:wait(250)
    check(s.sounds()==1,"a join alert is not repeated when the new-entry cooldown ends")

    s=fresh({guildRows={},guildLive=true})
    s:unit("target",ally,allyGuid,"Alliance")
    s:tick(.25)
    local saved=assert(s.A.save(nil,"blacklist",ally,"",nil,{"other"}))
    s:tick(100)
    assert(s.A.delete(saved))
    s:tick(100)
    check(s.sounds()==0 and not s:live(),"a player removed during the cooldown never alerts")
end

do
    -- A re-arm episode samples once when its cooldown ends, then idles.
    local function personal(s) assert(s.A.save(nil,"blacklist",ally,"",nil,{"other"})) end
    local function started(source)
        local s=fresh({guildRows={},guildLive=true})
        if source=="target" then s:unit("target",ally,allyGuid,"Alliance")
        else s:plate("nameplate1",ally,allyGuid,"Alliance") end
        s:tick(.25)
        personal(s)
        s:event("PLAYER_TARGET_CHANGED")
        s:tick(.25)
        return s
    end

    local s=started("target")
    s:tick(100)
    s:tick(79)
    s.units.target.restricted=true
    s:tick(1)
    local checks=s.secretChecks()
    for _=1,2400 do s:tick(.25) end
    check(s.secretChecks()-checks<=60,"an unreadable re-arm episode follows the retry backoff")
    check(not s.observer:GetScript("OnUpdate"),"an unreadable re-arm episode lets the observer idle")
    check(s.sounds()==0,"an unreadable re-arm episode never alerts")

    s=started("target")
    s:tick(179)
    s.units.target.restricted=true
    s:tick(1)
    check(s.sounds()==0,"the forced sample at the end of the cooldown sees an unreadable unit")
    s.units.target.restricted=false
    for _=1,11 do s:tick(.25) end
    check(s.sounds()==0,"a readable unit waits for the first retry wait")
    s:tick(.25)
    check(s.sounds()==1,"a unit readable again alerts at the next retry wait")
    for _=1,400 do s:tick(.25) end
    check(s.sounds()==1,"an episode readable again after the cooldown alerts once through the retry waits")

    s=started("target")
    s:tick(179)
    s:tick(1)
    check(s.sounds()==1,"a re-arm alert shows at the end of the cooldown")
    for _=1,160 do s:tick(.5) end
    check(not s:live() and s.sounds()==1 and not s.observer:GetScript("OnUpdate"),
        "the observer idles once the re-arm banner has faded")

    s=started("nameplate")
    s:tick(100)
    s.A.delete(s.A.store.find(3,ally,allyGuid) or s.A.store.find(3,ally))
    s:tick(100)
    check(s.sounds()==0 and not s.observer:GetScript("OnUpdate"),
        "the observer idles after the entry is deleted during the wait")

    -- A join banner extends only the banner scope; the re-arm waits for it.
    s=party({guildRows={},guildLive=true})
    s:members()
    assert(s.B.deferNewBlacklist(s:add(hostile,hostileGuid),s.A.store))
    s:wait(169)
    s:members(hostile)
    s:wait(1)
    check(s.sounds()==1,"a join near the end of the new-entry cooldown alerts")
    s:members()
    s:removePlate("nameplate1")
    s:wait(6)
    s:plate("nameplate1",hostile,hostileGuid,"Horde")
    s:wait(6)
    check(s.sounds()==1,"a return after the new-entry cooldown stays inside the banner cooldown")
    s:wait(30)
    check(s.sounds()==2,"the re-arm alerts once the banner cooldown ends too")
    s:wait(60)
    check(s.sounds()==2,"the re-arm alerts only once")

    -- The wait costs about one due-check per poll interval, not one per frame.
    s=fresh({guildRows={},guildLive=true})
    local G=s.e.WhowhoPreview.GuildBlacklist
    s:unit("target",ally,allyGuid,"Alliance")
    s:tick(.25)
    assert(G.add(ally,{"griefing"},nil,(G.context()))=="shared")
    s:event("PLAYER_TARGET_CHANGED")
    s:tick(10)
    local names,keys=s.e.WhowhoPreview.GuildBlacklistName,0
    local key=names.Key
    names.Key=function(...) keys=keys+1; return key(...) end
    for _=1,60 do s:tick(1/60) end
    names.Key=key
    check(keys>0 and keys<=6,"a waiting re-arm episode is checked once per poll interval, not every frame")

    -- An episode of the old region neither forces a sample nor alerts after a region change.
    s=started("target")
    s:tick(10)
    s.A.region=4; s.region(4)
    reads=s.reads()
    for _=1,16 do s:tick(.25) end
    check(s.reads()==reads,"a region change leaves the old region's re-arm episode alone")

    -- A deadline set while the clock was unreadable re-arms 180 seconds after it is armed.
    local now=100
    s=fresh({guildRows={},guildLive=true})
    local function step(seconds)
        now=now+seconds
        local update=s.observer:GetScript("OnUpdate")
        if update then update(s.observer,seconds) end
    end
    s.e.GetTime=function() return nil end
    personal(s)
    s:unit("target",ally,allyGuid,"Alliance")
    for _=1,40 do step(10) end
    check(s.sounds()==0,"an untimed deadline never re-arms")
    s.e.GetTime=function() return now end
    s:event("PLAYER_TARGET_CHANGED")
    for _=1,17 do step(10) end
    check(s.sounds()==0,"an armed deadline waits the full 180 seconds")
    step(11)
    check(s.sounds()==1,"an armed deadline re-arms once, 180 seconds after arming")
end

do
    -- An unreadable plate is polled early only while the banner is fully visible, and joins it.
    local function banner(flip)
        local s=fresh({guildRows={},guildLive=true})
        s:add(ally,allyGuid)
        s:add(hostile,hostileGuid)
        s:unit("target",ally,allyGuid,"Alliance")
        s:tick(.25)
        s:plate("nameplate1",hostile,hostileGuid,"Horde",{restricted=true})
        s:tick(.25)
        for _=1,flip*4-2 do s:tick(.25) end
        s.units.nameplate1.restricted=false
        return s
    end
    local s=banner(5)
    local live=s.e.WhowhoBlacklistLiveBanner
    for _=1,4 do s:tick(.25) end
    check(s.sounds()==1 and live.more:GetText()=="+1 other nearby",
        "a plate that becomes readable after three seconds joins the visible banner")
    s:tick(12)
    check(s.sounds()==1,"a plate that joined the banner never alerts on its own")

    s=banner(5)
    s.units.nameplate1.restricted=true
    for _=1,18 do s:tick(.25) end
    check(not s:live(),"the banner is hidden")
    local checks=s.secretChecks()
    for _=1,8 do s:tick(.25) end
    check(s.secretChecks()==checks,"a hidden banner does not poll plates early")

    -- A join restarts the hold but not the early polling window.
    s=fresh({guildRows={},guildLive=true})
    s:add(ally,allyGuid)
    s:add(hostile,hostileGuid)
    s:add("Cara Dale","Player-701-00000003")
    s:unit("target",ally,allyGuid,"Alliance")
    s:tick(.25)
    s:plate("nameplate1",hostile,hostileGuid,"Horde",{restricted=true})
    for _=1,27 do s:tick(.25) end
    s:unit("mouseover","Cara Dale","Player-701-00000003","Alliance")
    for _=1,3 do s:tick(.25) end
    check(s.e.WhowhoBlacklistLiveBanner.more:GetText()=="+1 other nearby","a late listed player joins the banner")
    s:unit("mouseover")
    for _=1,10 do s:tick(.25) end
    s.units.nameplate1.restricted=false
    for _=1,3 do s:tick(.25) end
    check(s:live() and s.e.WhowhoBlacklistLiveBanner.more:GetText()=="+1 other nearby" and s.sounds()==1,
        "a plate readable after the first hold is refused by the join gate")
end

-- A loading screen keeps a grouped member's pending re-arm.
do
    for _,load in ipairs({"none","loading","target-loading"}) do
        local s=party({guildRows={},guildLive=true})
        s:members(hostile)
        s:wait(2)
        if load=="target-loading" then s:unit("target",hostile,hostileGuid,"Horde") end
        assert(s.A.save(nil,"blacklist",hostile,"",nil,{"other"}))
        s:event("GROUP_ROSTER_UPDATE")
        s:wait(60)
        if load~="none" then
            s:event("PLAYER_LEAVING_WORLD")
            s:event("PLAYER_ENTERING_WORLD")
            s:event("GROUP_ROSTER_UPDATE")
        end
        s:wait(110)
        check(s.sounds()==0,"a grouped member listed in view stays quiet inside the cooldown ("..load..")")
        s:wait(21)
        check(s.sounds()==1,"a grouped member alerts once when the cooldown ends ("..load..")")
        s:wait(60)
        check(s.sounds()==1,"the re-armed alert does not repeat ("..load..")")
    end

    local s=party({guildRows={},guildLive=true})
    s:members(hostile)
    s:wait(2)
    assert(s.A.save(nil,"blacklist",hostile,"",nil,{"other"}))
    s:event("GROUP_ROSTER_UPDATE")
    s:wait(10)
    s.instance("party")
    s:event("PLAYER_LEAVING_WORLD")
    s:event("PLAYER_ENTERING_WORLD")
    s:wait(30)
    s.instance(nil)
    s:event("PLAYER_LEAVING_WORLD")
    s:event("PLAYER_ENTERING_WORLD")
    s:event("GROUP_ROSTER_UPDATE")
    for _=1,20 do s:wait(10) end
    check(s.sounds()==0 and not s:live(),"a grouped member carried out of an instance stays quiet after the cooldown")
end

print(("RESULT simulated Blacklist nameplate guild %d checks passed"):format(T.count()))
