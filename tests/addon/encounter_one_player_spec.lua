-- Simulated widgets and native reads. Real game defaults and placement need client validation.
-- Encounters: one player is one row across the Personal and Guild Blacklists (region and GUID decide).
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,guildWorld,deepCopy,visibleField=T.check,T.guildWorld,T.deepCopy,T.visibleField

local IDS={"griefing","spam"}
-- A live Guild entry for every name in world.listed, with reasons, and the Guild page calls the opener needs.
local function withReasons(p,world)
    local key=p.GuildBlacklistName.Key
    p.GuildBlacklist.context=function() return "write","ready","read:guild-a" end
    p.GuildBlacklist.list=function()
        local list={}
        for name in pairs(world.listed) do list[#list+1]={name=name,class="MAGE",reasonIds=IDS} end
        return list
    end
    p.GuildBlacklist.peerCount=function() end
    p.GuildBlacklist.requestSync=function() end
    p.GuildBlacklist.bannerLookup=function()
        return function(name)
            for listed in pairs(world.listed) do
                if key(listed)==key(name) then return "guild:1:"..key(listed),"x",IDS end
            end
        end
    end
end
local function rows(e) return e.WhowhoEncounterDB.regions[3] or {} end
local function groupOf(ledger,e,guid)
    local found={}
    for _,g in ipairs(ledger.groups(3,e.GetServerTime())) do if g.row.guid==guid then found[#found+1]=g end end
    return found
end
local function one(ledger,e,count,msg,guid)
    local g=groupOf(ledger,e,guid or "gp")
    check(#g==1 and g[1].count==count,msg.." (groups "..#g..", count "..tostring(g[1] and g[1].count)..")")
    return g[1]
end
local function sighting(personal,name)
    if personal then return {id=personal.id,name=personal.fullName,guid="gp"} end
    return {id="guild:1:x",name=name or "Guild Person",guid="gp",guild=true}
end
local function begin(ledger,who,at)
    local id=assert(ledger.start(who,3,at))
    ledger.observe(id,true,false,0,"Durotar")
    return id
end

-- Guild then Personal, and Personal then Guild, as separate meetings: one group, count 2.
do
    local _,s,e,A,world=guildWorld()
    local ledger=A.encounterLedger
    world.meet("Guild Person","gp")
    s:tick(700)
    local personal=s:add("Guild Person","gp")
    world.meet("Guild Person","gp")
    local g=one(ledger,e,2,"Guild then Personal: one group, count 2")
    check(#rows(e)==2 and g.row.playerId==personal.id,"Guild then Personal: two stored rows, the group follows the Personal entry")
    assert(A.delete(personal))
    s:tick(700)
    world.meet("Guild Person","gp")
    one(ledger,e,3,"Personal then Guild: one group, count 3")
    check(#rows(e)==3,"three stored rows")
end

-- The player stays in view while the Personal entry is added: one meeting, before, during and after the grace.
do
    for _,stay in ipairs({3,700}) do
        local _,s,e,A,world=guildWorld()
        local ledger=A.encounterLedger
        s:set("target","Guild Person","gp",true)
        for _=1,stay==3 and 3 or 70 do s:tick(stay==3 and 1 or 10) end
        local personal=s:add("Guild Person","gp")
        s:tick(2)
        one(ledger,e,1,"stay "..stay..": added while in view, count 1 at once")
        s:set("target",nil,nil,true)
        s:tick(2)
        one(ledger,e,1,"stay "..stay..": count 1 during the grace")
        s:tick(10)
        local g=one(ledger,e,1,"stay "..stay..": count 1 after leaving")
        check(#rows(e)==1 and g.row.playerId==personal.id,"stay "..stay..": one stored row")
    end
end

-- Both closing orders, directly through the ledger.
do
    for _,guildFirst in ipairs({true,false}) do
        for _,guildCloses in ipairs({true,false}) do
            local _,s,e,A=guildWorld()
            local ledger=A.encounterLedger
            local personal=s:add("Guild Person","gp")
            local a=begin(ledger,guildFirst and sighting(nil) or sighting(personal),1000)
            local b=begin(ledger,guildFirst and sighting(personal) or sighting(nil),1020)
            local first,second=a,b
            if not guildCloses then first,second=b,a end
            one(ledger,e,1,"open together")
            ledger.stop(first,50)
            one(ledger,e,1,"first closed")
            ledger.stop(second,60)
            one(ledger,e,1,"both closed")
            check(#rows(e)==1,"one stored row, whichever closes first")
        end
    end
end

-- Reasons and the View target.
do
    local p,s,e,A,world=guildWorld()
    withReasons(p,world)
    local ledger=A.encounterLedger
    p.Toggle()
    p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    local view
    for _,child in ipairs(pane.children) do
        if child.kind=="Button" and child.label:GetText()=="View Blacklist entry" then view=child end
    end
    local function shown(text) return visibleField(pane,function(t) return t==text end)~=nil end
    local function open(row)
        p.Shell.SetSection("encounters")
        assert(pane:Refresh(row.id))
    end
    local function press()
        s:fire(view,"OnMouseDown","LeftButton"); view:Click()
    end
    world.meet("Guild Person","gp")
    local row=rows(e)[1]
    open(row)
    check(view:IsEnabled() and shown("Griefing") and shown("Spam / advertising"),"Guild only: Guild reasons")
    press()
    check(p.Shell.section=="guildBlacklist","Guild only: View opens the Guild page")
    -- Both lists: Personal reasons, Personal page.
    local personal=s:add("Guild Person","gp")
    open(row)
    check(view:IsEnabled() and shown(A.reasonLabel("other")) and not shown("Griefing"),"both lists: Personal reasons")
    press()
    check(p.Shell.section=="blacklist" and p.Shell.selectedId==personal.id,"both lists: View opens the Personal page")
    -- Merge into a Personal row, then delete the Personal entry: Guild reasons and page return, also after a reload.
    s:tick(700)
    world.meet("Guild Person","gp")
    check(rows(e)[1].playerId==personal.id,"the newest row is recorded under the Personal entry")
    assert(A.delete(personal))
    open(rows(e)[1])
    check(view:IsEnabled() and shown("Griefing"),"Guild only after deleting the Personal entry: Guild reasons")
    press()
    check(p.Shell.section=="guildBlacklist","and View opens the Guild page")
    s:event("PLAYER_LOGOUT")
    local p2,s2,e2,A2,world2=guildWorld(deepCopy(e.WhowhoEncounterDB))
    withReasons(p2,world2)
    p2.Toggle(); p2.Shell.SetSection("encounters")
    local pane2=p2.Shell.encounters
    local view2
    for _,child in ipairs(pane2.children) do
        if child.kind=="Button" and child.label:GetText()=="View Blacklist entry" then view2=child end
    end
    assert(pane2:Refresh(rows(e2)[1].id))
    check(view2:IsEnabled() and visibleField(pane2,function(t) return t=="Griefing" end)~=nil,
        "after a reload the Guild reasons are still shown")
    s2:fire(view2,"OnMouseDown","LeftButton"); view2:Click()
    check(p2.Shell.section=="guildBlacklist","after a reload View still opens the Guild page")
    -- Neither list: Unknown, View disabled.
    world2.listed={}
    p2.Shell.SetSection("encounters")
    assert(pane2:Refresh(rows(e2)[1].id))
    check(not view2:IsEnabled() and visibleField(pane2,function(t) return t=="Unknown" end)~=nil,"neither list: Unknown, View disabled")
    -- A Friend with the GUID of a Guild row: still the Guild reasons and page.
    world2.listed={["Guild Person"]=true}
    s2:add("Guild Person","gp",nil,"friend")
    p2.Shell.SetSection("encounters")
    assert(pane2:Refresh(rows(e2)[1].id))
    check(view2:IsEnabled() and visibleField(pane2,function(t) return t=="Griefing" end)~=nil,"Friend and Guild: Guild reasons")
    s2:fire(view2,"OnMouseDown","LeftButton"); view2:Click()
    check(p2.Shell.section=="guildBlacklist","Friend and Guild: View opens the Guild page")
end

-- An old split save (a Guild row and a Personal row of one GUID) loads as one row; stored rows stay unchanged.
do
    local function row(id,playerId,name,at)
        return {id=id,playerId=playerId,region=3,name=name,guid="gp",zone="Durotar",target=true,
            startedAt=at,lastObservedAt=at+5,endedAt=at+8}
    end
    local save={version=1,nextId=5,nextGuildId=1e9+1,guildIds={["3:12:guild person2:gp"]=1e9},regions={[3]={
        row(3,1,"Guild Person",5000),row(2,1e9,"Guild Person",1000),
        {id=4,playerId=1e9+1,region=4,name="Guild Person",guid="gp",zone="Durotar",target=true,startedAt=1000,lastObservedAt=1005,endedAt=1008},
    }}}
    save.regions[3][3]=nil
    save.regions[4]={row(4,1e9,"Guild Person",1000)}
    save.regions[4][1].region=4
    save.regions[3]={row(3,1,"Guild Person",5000),row(2,1e9,"Guild Person",1000)}
    local before=deepCopy(save)
    local _,_,e,A=guildWorld(save)
    local ledger=A.encounterLedger
    local g=groupOf(ledger,e,"gp")
    check(#g==1 and g[1].count==2,"a split save loads as one group, count 2")
    check(#ledger.groups(4,5000)==1,"the same GUID in another region stays its own group")
    local function byId(list) local m={} for _,r in ipairs(list) do m[r.id]=r end return m end
    local function same(a,b)
        if type(a)~="table" or type(b)~="table" then return a==b end
        for k,v in pairs(a) do if not same(v,b[k]) then return false end end
        for k in pairs(b) do if a[k]==nil then return false end end
        return true
    end
    check(same(byId(e.WhowhoEncounterDB.regions[3]),byId(before.regions[3])),"stored rows are unchanged field by field")
end

-- Another GUID under the same name is another row.
do
    local _,s,e,A,world=guildWorld()
    local ledger=A.encounterLedger
    world.meet("Guild Person","gp")
    world.meet("Guild Person","gp2")
    check(#ledger.groups(3,e.GetServerTime())==2,"another GUID under the same name is another group")
    local _=s
end

-- Last seen on the Personal page uses the Guild sighting; the group is found under either displayed name.
do
    local p,s,e,A,world=guildWorld()
    local ledger=A.encounterLedger
    world.listed["Guild Other"]=true
    world.meet("Guild Person","gp")
    s:tick(700)
    world.meet("Guild Other","gp")
    local personal=s:add("Guild Person","gp")
    check(ledger.latestBlacklistObservation(personal)==rows(e)[1].lastObservedAt,"Last seen reads the Guild sighting")
    local g=one(ledger,e,2,"two names: one group")
    local M=p.EncounterModel
    check(M.matches(g,"guild person") and M.matches(g,"guild other"),"search finds the row by either displayed name")
end

-- Achievements: no again across lists, separate credit per list, and the same after a reload.
do
    local p,s,e,A,world=guildWorld()
    local ledger=A.encounterLedger
    local facts={}
    local engine=p.Achievements
    local report=engine.report
    engine.report=function(fact) facts[#facts+1]=fact; return report(fact) end
    world.meet("Guild Person","gp")
    s:tick(3000)
    s:add("Guild Person","gp")
    world.meet("Guild Person","gp")
    local guild,personal=0,0
    for _,f in ipairs(facts) do
        if f.kind=="encounter" then
            if f.guild then guild=guild+1 else personal=personal+1 end
            check(not f.again,"no again across the two lists")
        end
    end
    check(guild==1 and personal==1,"one Guild fact and one Personal fact")
    local all={}
    ledger.eachStored(3,function(f) all[#all+1]=f end)
    check(#all==2 and all[1].guild and not all[2].guild and not all[1].again and not all[2].again,
        "eachStored keeps the lists apart")
    -- A merge inside the window flips the row to Personal; the Guild fact stays reported once.
    local q,t,e2,A2,world2=guildWorld()
    local facts2={}
    local report2=q.Achievements.report
    q.Achievements.report=function(fact) facts2[#facts2+1]=fact; return report2(fact) end
    world2.meet("Guild Person","gp")
    t:add("Guild Person","gp")
    world2.meet("Guild Person","gp")
    local g2,p2=0,0
    for _,f in ipairs(facts2) do
        if f.kind=="encounter" then if f.guild then g2=g2+1 else p2=p2+1 end end
    end
    check(g2==1 and p2==1 and #rows(e2)==1 and not rows(e2)[1].again,"the Guild credit of the first part survives a merge to Personal")
    local after={}
    local _,_,e3,A3=guildWorld(deepCopy(e2.WhowhoEncounterDB))
    A3.encounterLedger.eachStored(3,function(f) after[#after+1]=f end)
    check(#after==1 and not after[1].guild,"eachStored after a reload reads the merged row once")
end

-- A Personal entry without reasons shows and opens the Guild entry; one deleted while the page opens selects nothing.
do
    local p,s,e,A,world=guildWorld()
    withReasons(p,world)
    local ledger=A.encounterLedger
    world.meet("Guild Person","gp")
    local row=rows(e)[1]
    local personal=s:add("Guild Person","gp")
    for _,record in ipairs(A.records) do
        if record.id==personal.id then record.reasonIds=nil end -- an older save can hold such an entry
    end
    p.Toggle(); p.Shell.SetSection("encounters")
    local pane=p.Shell.encounters
    local view
    for _,child in ipairs(pane.children) do
        if child.kind=="Button" and child.label:GetText()=="View Blacklist entry" then view=child end
    end
    assert(pane:Refresh(row.id))
    check(view:IsEnabled() and visibleField(pane,function(t) return t=="Griefing" end)~=nil,
        "a Personal entry without reasons: the pane shows the Guild reasons")
    s:fire(view,"OnMouseDown","LeftButton"); view:Click()
    check(p.Shell.section=="guildBlacklist","and View opens the Guild page")
    -- With reasons, the entry is deleted while the Personal page opens: nothing is selected.
    A.refresh()
    p.Shell.SetSection("encounters")
    assert(pane:Refresh(row.id))
    local set=p.Shell.SetSection
    p.Shell.SetSection=function(name)
        p.Shell.SetSection=set
        if name=="blacklist" then assert(A.delete(personal)) end
        return set(name)
    end
    s:fire(view,"OnMouseDown","LeftButton"); view:Click()
    p.Shell.SetSection=set
    check(p.Shell.selectedId==nil and not p.Shell.revealSaved and not p.Shell.compactDetail,
        "an entry deleted while its page opens selects nothing")
end

-- A Guild-range row of a saved Friend takes the missing class from the Friend's lastKnown.
do
    local _,s,e,A,world=guildWorld()
    e.UnitClass=function() return nil end
    e.UnitFactionGroup=function() return nil end
    local friend=s:add("Guild Person","gp",nil,"friend")
    assert(A.store.observe(friend.id,3,"Guild Person","gp","Target",100,"WARLOCK"))
    world.meet("Guild Person","gp")
    check(rows(e)[1] and rows(e)[1].playerId>=1e9 and rows(e)[1].class=="WARLOCK","a Friend's class fills the Guild row")
end

print("RESULT encounter-one-player simulated "..T.count().." passed; no client capability established")
