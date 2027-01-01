-- The two views of the Guild page: switch, nav button, what the Blacklist view keeps, the ways into a Guild entry
-- from the Leaderboard view, and today's page without one of the new files. Simulated widgets.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local T=dofile(root.."/tests/addon/leaderboard_page_support.lua")(root,H)
local E=dofile(root.."/tests/addon/encounter_support.lua")(root)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function eq(a,b,msg) check(a==b,msg.." (got "..tostring(a)..", want "..tostring(b)..")") end

-- A ready guild list of n entries in place of the real module.
local function guild(p,n)
    local entries={}
    for i=1,n do
        entries[i]={name="Entry "..string.rep("a",i),class="MAGE",reasonIds={"other"}}
    end
    local world={entries=entries,pulls=0}
    p.GuildBlacklist.context=function() return "write","ready","read:guild-a" end
    p.GuildBlacklist.list=function() return entries end
    p.GuildBlacklist.peerCount=function() return 2 end
    p.GuildBlacklist.requestSync=function() world.pulls=world.pulls+1 end
    return world
end

local function samePlace(a,b) for i=1,5 do if a[i]~=b[i] then return false end end return true end
local function place(frame) local at=frame.points[#frame.points]; return {at[1],at[2],at[3],at[4],at[5]} end

-- One switch, one nav button, the same place in both views.
for _,language in ipairs({"enUS","frFR","deDE"}) do
    for _,width in ipairs({1284,1054,724,496}) do
        local tag=language.." "..width..": "
        local b=T.backend(T.rows(3))
        local p,s,_,S,reports=T.boot(width,language,nil,b)
        guild(p,3)
        S.nav.guildBlacklist:Click()
        local switch=S.guildSwitch
        check(switch:IsVisible() and S.section=="guildBlacklist" and not S.leaderboard:IsShown(),tag.."the button opens Blacklist")
        eq(b.asks,0,tag.."nothing asked on Blacklist")
        local blacklist=place(switch)
        local level=switch:GetFrameLevel()
        check(level>S.list:GetFrameLevel() and level<S.scrim:GetFrameLevel(),tag.."over the list, under the scrim")
        local _,y=T.at(S.searchBox)
        local listWidth=S.list:GetWidth()
        if listWidth>=680 then
            local point,x,top=blacklist[1],blacklist[4],blacklist[5]
            local addLeft=listWidth-24-S.addButton:GetWidth()
            check(point=="TOPRIGHT" and x==addLeft-12,tag.."left of Add entry")
            local _,addY=T.at(S.addButton)
            eq(-top+switch:GetHeight()/2,-addY+S.addButton:GetHeight()/2,tag.."level with Add entry")
            local _,peersY=T.at(S.guildPeers)
            eq(-peersY,80,tag.."the page keeps its places")
        else
            check(blacklist[1]=="TOPLEFT" and blacklist[4]==24 and blacklist[5]==-80,tag.."its own line under the title")
            check(-y>=80+switch:GetHeight()+10,tag.."the Blacklist view makes room for it")
            local _,peersY=T.at(S.guildPeers)
            check(-peersY>=80+switch:GetHeight(),tag.."the peers line too")
        end
        switch.buttons.guildLeaderboard:Click()
        check(S.section=="guildLeaderboard" and S.leaderboard:IsVisible() and switch:IsVisible(),tag.."Leaderboard view")
        check(samePlace(place(switch),blacklist),tag.."the switch does not move")
        eq(b.asks,1,tag.."asked on entering")
        check(S.nav.guildBlacklist.selected and not S.nav.friend.selected,tag.."Guild stays selected")
        if S.leaderboard.tabs[1]:IsVisible() and listWidth<680 then
            local _,tabY=T.at(S.leaderboard.tabs[1])
            check(-tabY>=80+switch:GetHeight(),tag.."tabs under the switch")
        end
        -- Clicking the shown view again changes nothing.
        switch.buttons.guildLeaderboard:Click()
        eq(b.asks,1,tag.."no second ask")
        S.Layout()
        check(samePlace(place(switch),blacklist) and S.leaderboard:IsVisible(),tag.."after a relayout")
        -- Closing and opening the window enters the page again.
        p.Toggle(); p.Toggle()
        eq(b.asks,2,tag.."asked when the window opens on the page")
        S.nav.guildBlacklist:Click()
        check(S.section=="guildBlacklist" and S.list:IsVisible() and not S.leaderboard:IsShown(),tag.."the nav button opens Blacklist")
        switch.buttons.guildLeaderboard:Click()
        eq(b.asks,3,tag.."asked each time")
        S.nav.friend:Click()
        check(not switch:IsShown() and not S.leaderboard:IsShown(),tag.."gone on other pages")
        eq(#reports,0,tag.."no report: "..table.concat(reports," / "))
    end
end

-- Search, scroll and selection of the Blacklist view are still there after a look at the leaderboard.
for _,width in ipairs({1284,724}) do
    local b=T.backend(T.rows(3))
    local p,s,_,S=T.boot(width,nil,nil,b)
    guild(p,30)
    S.nav.guildBlacklist:Click()
    S.searchBox:SetText("Entry aaa")
    s:fire(S.list,"OnMouseWheel",-1); s:fire(S.list,"OnMouseWheel",-1)
    local offset=S.offset
    check(offset==2,"scrolled")
    S.rows[1]:Click()
    local id=assert(S.selectedId)
    if width==724 then
        check(S.details:IsVisible() and not S.guildSwitch:IsShown(),"hidden while an entry is open in the narrow layout")
        S.backButton:Click()
        check(S.guildSwitch:IsVisible(),"back on the list")
        eq(S.selectedId,id,"the entry stays selected")
        offset=S.offset
    end
    S.guildSwitch.buttons.guildLeaderboard:Click()
    eq(S.searchBox:GetText(),"","the leaderboard has no search")
    S.guildSwitch.buttons.guildBlacklist:Click()
    eq(S.searchBox:GetText(),"Entry aaa",width..": search kept")
    eq(S.offset,offset,width..": scroll kept")
    eq(S.selectedId,id,width..": selection kept")
end

-- A banner click opens its Guild entry from the Leaderboard view.
do
    local b=T.backend(T.rows(3))
    local p,_,_,S=T.boot(724,nil,nil,b)
    local world=guild(p,3)
    T.open(S)
    S.OpenBlacklistEntry({guild=true,name=world.entries[2].name},function() return true end)
    check(S.section=="guildBlacklist" and S.selected and S.selected.fullName==world.entries[2].name,"the banner reaches the entry")
    check(S.details:IsVisible() and not S.leaderboard:IsShown() and not S.guildSwitch:IsShown(),"and shows it")
end

-- So does an encounter's View button after the leaderboard was the last Guild view.
do
    local b=T.backend(T.rows(3))
    local c=E.world({},nil,nil,nil,nil,nil)
    local p,s=c.p,c.s
    p.GuildLeaderboard=b
    guild(p,0)
    local key=p.GuildBlacklistName.Key
    local entry={name="Guild Person",class="MAGE",reasonIds={"other"}}
    p.GuildBlacklist.list=function() return {entry} end
    p.GuildBlacklist.bannerLookup=function()
        return function(name) if key(name)==key(entry.name) then return "guild:1","x",entry.reasonIds end end
    end
    c.e.GetRealZoneText=function() return "Durotar" end
    s:set("target","Guild Person","gp",true)
    local row=assert(c.ledger.snapshot(3,c.now).Now[1],"a guild encounter")
    p.Toggle()
    local S=p.Shell
    T.open(S)
    S.SetSection("encounters")
    assert(S.encounters:Refresh(row.id))
    local view=assert(E.find(S.encounters,function(f) return f.label and f.label:GetText()=="View Blacklist entry" end))
    s:fire(view,"OnMouseDown","LeftButton"); view:Click()
    check(S.section=="guildBlacklist" and S.selected and S.selected.fullName==entry.name,"View reaches the Guild entry")
    check(S.list:IsShown() or S.details:IsShown(),"on the Blacklist view")
end

-- The signal repaints a visible page only, and is harmless without one.
do
    local b=T.backend(T.rows(2))
    local p,_,_,S,reports=T.boot(1284,nil,nil,b)
    p.Signals.emit("leaderboardChanged")
    eq(b.reads,0,"not read before the page is opened")
    local pane=T.open(S)
    local reads=b.reads
    b.boards[1]=T.rows(4)
    p.Signals.emit("leaderboardChanged")
    check(b.reads==reads+1 and #T.shown(pane)==4,"a visible page repaints")
    reads=b.reads
    S.RefreshAchievements()
    eq(b.reads,reads+1,"an unlock repaints it too")
    S.nav.friend:Click()
    reads=b.reads
    p.Signals.emit("leaderboardChanged")
    S.Layout()
    eq(b.reads,reads,"a hidden page is not read")
    T.open(S); p.Toggle()
    reads=b.reads
    p.Signals.emit("leaderboardChanged")
    eq(b.reads,reads,"nor in a closed window")
    eq(#reports,0,"no report: "..table.concat(reports," / "))
end

-- Without the data module or the page file (an update applied with /reload), today's Guild page.
local getenv=os.getenv
for _,missing in ipairs({"GuildLeaderboard.lua","LeaderboardPane.lua"}) do
    -- The harness loads what this TOC text lists.
    local toc,found=("\n"..assert(getenv("WHOWHO_PREVIEW_TOC"))):gsub("\n"..missing:gsub("%.","%%.").."(\r?)","\n# gone%1")
    eq(found,1,missing.." is in the TOC")
    os.getenv=function(name) if name=="WHOWHO_PREVIEW_TOC" then return toc:sub(2) end return getenv(name) end
    for _,width in ipairs({1284,724}) do
        local tag="no "..missing.." "..width..": "
        local backend=missing=="LeaderboardPane.lua" and T.backend(T.rows(2)) or nil
        local p,s,_,S,reports=T.boot(width,nil,nil,backend)
        eq(p.CreateLeaderboardPane==nil,missing=="LeaderboardPane.lua",tag.."the page file")
        eq(p.GuildLeaderboard==nil,missing=="GuildLeaderboard.lua",tag.."the module")
        guild(p,3)
        S.nav.guildBlacklist:Click()
        check(S.guildSwitch==nil and S.leaderboard==nil,tag.."no switch, no page")
        local _,y=T.at(S.searchBox)
        local _,peersY=T.at(S.guildPeers)
        check(-peersY==80 and -y>80 and -y<80+26+10+16,tag.."the page keeps its places")
        p.Signals.emit("leaderboardChanged")
        p.Toggle(); p.Toggle()
        S.Layout()
        check(S.list:IsVisible() and S.section=="guildBlacklist",tag.."still works")
        eq(#reports,0,tag.."no report: "..table.concat(reports," / "))
        if backend then eq(backend.asks+backend.reads,0,tag.."the module is not asked or read") end
    end
end
os.getenv=getenv

check(H.forbiddenCalls==0,"no forbidden native call")
print(("RESULT leaderboard-views %d passed"):format(count))
