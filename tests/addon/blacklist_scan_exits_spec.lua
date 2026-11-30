-- Simulated widgets and native reads. Real game defaults and placement need client validation.
-- Scan phases: queue order, discarded queue entries, encounter timing and lost-ownership recovery.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh,gathering,spot=T.check,T.fresh,T.gathering,T.spot

-- Matches that wait for the first banner to fade are shown in the order they were queued.
do
    local s,_,_,list,live,sounds=gathering({"First Person","Second Person","Third Person"})
    s:tick(8.1)
    spot(s,list[2])
    s:tick(.25)
    spot(s,list[3])
    s:tick(.25)
    check(live:IsShown() and live.character:GetText()=="Second Person" and sounds()==2,"the first queued match is shown first")
end

-- A queued match whose name starts a cooldown before its turn is dropped as handled, not queued again.
do
    local s,e,A,list,_,sounds=gathering({"First Person","Second Person"})
    s:tick(8.1)
    spot(s,list[2])
    assert(e.WhowhoPreview.BlacklistBanner.deferNewBlacklist(list[2],A.store))
    for _=1,40 do s:tick(5) end
    check(sounds()==1,"a match put on cooldown while queued stays quiet after the cooldown")
end

-- A player who returns exactly when the absence grace ends starts a new encounter.
do
    local _,s,e,A=fresh()
    local first=s:add("First Person","first")
    s:set("target",first.fullName,first.guid,true)
    s:tick(1)
    s:set("target",nil,nil,true)
    s.advance(5)
    s:set("target",first.fullName,first.guid,true)
    local started
    for _,row in ipairs(A.encounterLedger.snapshot(3,e.GetServerTime()).Now) do started=started or row.startedAt>=106 end
    check(started,"a player back as the absence grace ends starts a new encounter")
end

-- Listed players on records of their own. place(...) seats the numbered ones in the party (false: a counted
-- slot nobody fills); members(...) also fires the roster event.
local function world(names)
    local _,s,e,A=fresh()
    local sounds,size,list=0,0,{}
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return size end
    for i,name in ipairs(names) do list[i]=s:add(name,"g"..i) end
    local function place(...)
        size=select("#",...)
        for i=1,4 do s.units["party"..i]=nil end
        for i=1,size do
            local record=list[select(i,...) or 0]
            if record then s:set("party"..i,record.fullName,record.guid) end
        end
    end
    local function members(...) place(...); s:event("GROUP_ROSTER_UPDATE") end
    -- A replaced book holds the same data, as after a published save.
    local namespace=T.upvalue(A.init,"namespace")
    local function replaceBook() A.store=namespace.AddressBook.open(A.store.export()) end
    return s,e,A,list,function() return sounds end,members,place,replaceBook
end

-- A joiner next to a shown group member is not counted at the first poll: the roster is checked again first.
do
    local s,e,_,list,sounds,members=world({"Party One","Spot Person"})
    local counted=0
    local banner=e.WhowhoPreview.BlacklistBanner
    local addLive=banner.addLive
    banner.addLive=function(...) counted=counted+1; return addLive(...) end
    members(1)
    check(sounds()==1,"a listed group member is announced")
    spot(s,list[2])
    s:tick(.25)
    check(counted==0,"a join next to a group member waits for the roster check")
    s:tick(.25)
    s:tick(.25)
    local live=e.WhowhoBlacklistLiveBanner
    check(counted==1 and live.more:IsShown() and live.more:GetText()=="+1 other nearby","the join is counted after it")
end

-- A member counted into the open banner is not announced again when their roster join is read afterwards.
do
    local s,e,_,list,sounds,members,place=world({"First Person","Party One"})
    members()
    s:set("target",list[1].fullName,list[1].guid,true)
    s:tick(1)
    place(2)
    s:event("UPDATE_MOUSEOVER_UNIT")
    s:tick(.25)
    s:tick(.25)
    check(e.WhowhoBlacklistLiveBanner.more:IsShown() and sounds()==1,"a member in the group is counted into the open banner")
    members(2)
    for _=1,40 do s:tick(1) end
    check(sounds()==1,"a counted member's roster join does not alert again")
end

-- A staged group count is dropped when its member leaves; a later joiner is still counted, not announced alone.
do
    local s,e,_,list,sounds,members=world({"First Person","Party One","Party Two"})
    s:set("target",list[1].fullName,list[1].guid,true)
    s:tick(2)
    s:set("target",nil,nil,true)
    members(2)
    s:tick(.25)
    members(2,3)
    members(3,false)
    for _=1,2 do s:tick(.1) end
    for _=1,2 do s:tick(.25) end
    local live=e.WhowhoBlacklistLiveBanner
    check(live:IsShown() and live.more:IsShown() and live.more:GetText()=="+1 other nearby" and sounds()==1,
        "a joiner after a stale staged group is counted into the open banner")
end

-- A banner that expires while it opens leaves the next queued match to be shown by the following scan.
do
    local s,e,_,list,sounds,members=world({"First Person","Party One"})
    local banner=e.WhowhoPreview.BlacklistBanner
    local showLive,jump=banner.showLive,nil
    banner.showLive=function(...)
        local owns=showLive(...)
        if jump then s.advance(jump); jump=nil end
        return owns
    end
    e.UIParent:Hide()
    members()
    s:set("target",list[1].fullName,list[1].guid,true)
    for _=1,5 do s:tick(1) end
    members(2)
    for _=1,6 do s:tick(1) end
    s:tick(.75)
    jump=.5
    e.UIParent:Show()
    s:tick(.25)
    s:tick(.25)
    s:tick(.25)
    local live=e.WhowhoBlacklistLiveBanner
    check(sounds()==1 and live:IsShown() and live.character:GetText()=="Party One","the match queued behind an expired one is shown next")
end

-- A scan that finds the book replaced under it is repeated at the next update, not on a retry wait.
-- The book is replaced the first time the named point of the scan is reached.
local function interrupted(point)
    local s,e,A,list,sounds,_,_,replaceBook=world({"First Person"})
    local armed,scanning=true,point~="identity"
    local function swap()
        if armed and scanning then
            armed=false
            replaceBook()
        end
    end
    if point=="identity" then
        local guild=e.WhowhoPreview.GuildBlacklist
        local lookup=guild.bannerLookup
        guild.bannerLookup=function(...) scanning=true; return lookup(...) end
        local guid=e.UnitGUID
        e.UnitGUID=function(...) swap(); return guid(...) end
    elseif point=="parent" then
        local visible=e.UIParent.IsVisible
        e.UIParent.IsVisible=function(...) swap(); return visible(...) end
    elseif point=="show" then
        local banner=e.WhowhoPreview.BlacklistBanner
        local showLive=banner.showLive
        banner.showLive=function(...) local owns=showLive(...); swap(); return owns end
    elseif point=="saved" then
        local ledger,calls,find=A.encounterLedger,0,A.encounterLedger.findBlacklist
        ledger.findBlacklist=function(...) calls=calls+1; if calls==2 then swap() end return find(...) end
    end
    s:set("target",list[1].fullName,list[1].guid,true)
    for _=1,4 do s:tick(.25) end
    check(sounds()==1 and e.WhowhoBlacklistLiveBanner:IsShown(),"a book replaced at "..point.." does not strand the match")
end
for _,point in ipairs({"identity","parent","show","saved"}) do interrupted(point) end

-- A poll that finds the book replaced while checking the shown banner is repeated at the next update.
do
    local s,e,A,list,_,_,_,replaceBook=world({"First Person","Second Person"})
    local banner=e.WhowhoPreview.BlacklistBanner
    local guild=e.WhowhoPreview.GuildBlacklist
    local lookup,ledger=guild.bannerLookup,A.encounterLedger
    local find,calls,armed=ledger.findBlacklist,0,false
    guild.bannerLookup=function(...) calls=0; return lookup(...) end
    -- The third saved-entry lookup of the poll is the shown banner's own check, after target and mouseover.
    ledger.findBlacklist=function(...)
        calls=calls+1
        if armed and calls==3 then
            armed=false
            replaceBook()
        end
        return find(...)
    end
    local counted=0
    local addLive=banner.addLive
    banner.addLive=function(...) counted=counted+1; return addLive(...) end
    s:set("target",list[1].fullName,list[1].guid,true)
    s:tick(1)
    spot(s,list[2])
    armed=true
    s:tick(.25)
    s:tick(.1)
    check(counted==1,"the join is counted by the update after the interrupted poll")
end

-- A scan that loses its book while counting joiners reads no further saved entries.
do
    local s,e,A,list,_,members,place,replaceBook=world({"First Person","Party One","Party Two"})
    local guild=e.WhowhoPreview.GuildBlacklist
    local lookup,ledger=guild.bannerLookup,A.encounterLedger
    local find,calls,armed,lost=ledger.findBlacklist,0,false,nil
    guild.bannerLookup=function(...) calls=0; return lookup(...) end
    -- The fifth lookup is the first joiner's: target, two members and the shown banner come before it.
    ledger.findBlacklist=function(...)
        calls=calls+1
        local found,issue=find(...)
        if armed and calls==5 then
            armed=false
            lost=calls
            replaceBook()
        end
        return found,issue
    end
    members()
    s:set("target",list[1].fullName,list[1].guid,true)
    s:tick(1)
    place(2,3)
    s:event("UPDATE_MOUSEOVER_UNIT")
    armed=true
    s:tick(.25)
    check(lost and calls==lost,"no saved entry is read after the book was replaced")
end

-- A paint scan that loses its book keeps its staged group, so the next scan paints the count.
do
    local s,e,_,list,_,members,place,replaceBook=world({"First Person","Party One"})
    local banner=e.WhowhoPreview.BlacklistBanner
    local showLive,addLive,armed,counted=banner.showLive,banner.addLive,false,0
    banner.showLive=function(...)
        local owns=showLive(...)
        return owns and function()
            if armed then
                armed=false
                replaceBook()
            end
            return owns()
        end
    end
    banner.addLive=function(...) counted=counted+1; return addLive(...) end
    members()
    s:set("target",list[1].fullName,list[1].guid,true)
    s:tick(1)
    place(2)
    s:event("UPDATE_MOUSEOVER_UNIT")
    s:tick(.25)
    armed=true
    s:tick(.25)
    check(counted==0,"the paint scan that lost its book painted nothing")
    s:tick(.25)
    check(counted==1,"the next scan paints the staged count")
end

-- A paint that fails after the count was staged shows the queued joiner at the next scan, not the same one.
do
    local s,e,_,list,sounds,members,place=world({"First Person","Party One"})
    local banner=e.WhowhoPreview.BlacklistBanner
    local advance,fail=banner.advanceLive,false
    banner.advanceLive=function(...)
        if fail then fail=false; return false end
        return advance(...)
    end
    members()
    s:set("target",list[1].fullName,list[1].guid,true)
    s:tick(1)
    place(2)
    s:event("UPDATE_MOUSEOVER_UNIT")
    s:tick(.25)
    fail=true
    s:tick(.25)
    local live=e.WhowhoBlacklistLiveBanner
    check(not fail and sounds()==1 and not live:IsShown(),"a failed paint hides the banner and shows nothing in the same scan")
    s:tick(.25)
    check(sounds()==2 and live:IsShown() and live.character:GetText()=="Party One","the next scan shows the queued joiner")
end

print("RESULT blacklist-scan exits simulated "..T.count().." passed")
