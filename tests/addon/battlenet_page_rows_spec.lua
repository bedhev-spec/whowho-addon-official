-- Rows and detail pane of the Battle.net and All views: a Battle.net row, a person in both lists and a saved Friend.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/battlenet_support.lua")(root,H)
local check,eq=K.check,K.eq
local picture="Interface\\FriendsFrame\\Battlenet-Portrait"

local function world(options)
    options=options or {}
    options.friends=options.friends or {
        K.friend("Jaina Proudmoore",{classFilename="MAGE",characterLevel=60,areaName="Dustwallow Marsh",tag="Jaina#1187",afk=true}),
        K.friend("Rexxar Beastmaster",{tag="Rexxar#2184"}),
        K.friend("Tyrande Whisperwind",{classFilename="PRIEST",characterLevel=60,areaName="Winterspring",tag="Tyrande#1420",dnd=true}),
    }
    local W=K.world(options)
    W.save("Jaina Proudmoore","friend","Portals","DAMAGER")
    W.save("Cairne Bloodhoof","friend","Steady tank","TANK")
    return W
end

local function color(label,want,msg)
    for i=1,3 do K.check(math.abs(label.textColor[i]-want[i])<1e-9,msg.." colour "..i) end
end
local function anchored(frame) local point=frame.points[#frame.points]; return point[1],point[2],point[3],point[4],point[5] end

local function run(theme)
    local tag=(theme or "default")..": "
    local W=world({theme=theme})
    W.e.C_ClassColor={GetClassColor=function() return {r=.25,g=.78,b=.92} end}
    local S=W.open("battlenet")
    local C=W.p.colors
    if theme then check(W.p.skin~=nil,tag.."the skin runs") end

    -- A Battle.net row.
    local row=W.row("Rexxar Beastmaster")
    eq(row.battleNetIcon.texture,picture,tag.."the game's picture")
    check(row.battleNetIcon:IsShown(),tag.."shown")
    eq(row.battleNetIcon:GetWidth(),20,tag.."20 px in the star's slot")
    local _,_,_,x=anchored(row.battleNetIcon)
    eq(x,23,tag.."centred where the star is")
    check(not row.favoriteButton:IsShown(),tag.."no star")
    check(not row.deleteButton:IsShown(),tag.."no delete")
    check(row.copyButton:IsShown() and row.copyButton:IsEnabled(),tag.."copy works")
    check(row.inviteButton:IsShown() and row.inviteButton:IsEnabled(),tag.."invite offered")
    eq(row.role:GetText(),"",tag.."no role")
    check(not row.roleIcon:IsShown(),tag.."no role icon")
    eq(row.note:GetText(),"Hunter 47 · Desolace · Rexxar#2184",tag.."line under the name")
    eq(row.note:GetWidth(),row.subWidth+row.roleRoom,tag.."the line takes the Role column's room")
    check(row.roleRoom>0,tag.."which is not empty")
    eq(row.status:GetText(),"Online",tag.."status")
    color(row.status,C.online,tag.."online")
    check(not row.statusHover:IsShown(),tag.."no 'may have changed' tooltip")
    W.s.env.GameTooltip:Hide()
    row.statusHover.scripts.OnEnter(row.statusHover)
    check(not W.s.env.GameTooltip:IsShown(),tag.."not even when asked")
    check(not row.classMarker:IsShown(),tag.."a live class needs no mark")
    eq(W.row("Jaina Proudmoore").status:GetText(),"Away",tag.."away")
    color(W.row("Jaina Proudmoore").status,C.warning,tag.."away")
    eq(W.row("Tyrande Whisperwind").status:GetText(),"Busy",tag.."busy")
    color(W.row("Tyrande Whisperwind").status,C.warning,tag.."busy")
    check(not S.columnRole:IsShown(),tag.."no Role header")
    check(S.columnPresence:IsShown(),tag.."Status header")

    -- Its detail: name, class and level, three lines, nothing to act on.
    W.select("Jaina Proudmoore")
    eq(W.detail(),"Jaina Proudmoore|Mage  ·  Level 60|Status|Away|Zone|Dustwallow Marsh|BattleTag|Jaina#1187",tag.."Battle.net detail")
    check(not S.editButton:IsShown() and not S.moveButton:IsShown() and not S.checkStatus:IsShown(),tag.."no toolbar")
    check(not S.addNote:IsShown() and not S.detail.noteView:IsShown() and not S.detail.noteEdge:IsShown(),tag.."no note")
    color(S.detail.current,C.warning,tag.."detail status")
    local statusAt=select(3,S.detail.heading:GetPoint())

    -- All: a person in both, a saved Friend and a Battle.net friend.
    W.view("all")
    check(S.columnRole:IsShown(),tag.."Role header stays in All")
    local both=W.row("Jaina Proudmoore")
    eq(both.battleNetIcon:GetWidth(),14,tag.."small picture")
    check(both.battleNetIcon:IsShown(),tag.."after the name")
    local _,to,_,gap=anchored(both.battleNetIcon)
    check(to==both.name and gap>0,tag.."anchored to the name")
    check(both.name:GetWidth()+gap+14<=both.subWidth,tag.."the name leaves it room")
    check(both.favoriteButton:IsShown() and both.deleteButton:IsShown(),tag.."the normal row")
    eq(both.note:GetText(),"Mage 60 · Portals",tag.."live class and level, saved note")
    eq(both.status:GetText(),"Away",tag.."live status")
    color(both.status,C.warning,tag.."live status")
    check(not both.statusHover:IsShown(),tag.."no tooltip on a live status")
    color(both.name,(function() local r,g,b=W.p.NameColor(nil,true,"MAGE"); return {r,g,b} end)(),tag.."live class colour")
    check(not both.classMarker:IsShown(),tag.."no (?) with a live class")
    local saved=W.row("Cairne Bloodhoof")
    check(not saved.battleNetIcon:IsShown(),tag.."none on a plain Friend")
    check(saved.classMarker:IsShown(),tag.."(?) without any class")
    eq(saved.note:GetText(),"Class unknown · Steady tank",tag.."plain Friend line")
    check(saved.statusHover:IsShown(),tag.."its tooltip stays")
    check(W.record("Jaina Proudmoore").class==nil and W.record("Jaina Proudmoore").level==nil,tag.."nothing written")

    W.select("Jaina Proudmoore")
    local detail=W.detail()
    for _,part in ipairs({"Mage  ·  Level 60","|DPS|","Status|Away|Zone|Dustwallow Marsh|BattleTag|Jaina#1187","Note","Portals"}) do
        check(detail:find(part,1,true),tag.."both: "..part.." in "..detail)
    end
    check(not detail:find("Last seen",1,true) and not detail:find("Checked",1,true),tag.."Zone and BattleTag take their place")
    check(S.editButton:IsShown() and S.moveButton:IsShown() and S.checkStatus:IsShown(),tag.."the usual buttons")
    check(not S.detail.statusHover:IsShown(),tag.."no detail tooltip")
    eq(select(3,S.detail.heading:GetPoint()),statusAt,tag.."Status stands where the Battle.net pane has it")
    W.select("Cairne Bloodhoof")
    detail=W.detail()
    check(detail:find("Last seen",1,true) and detail:find("Checked",1,true) and not detail:find("Zone",1,true),tag.."a plain Friend: "..detail)

    -- A saved Friend without class has the live class colour on the pane's name too.
    local function hex(label) return ("%.3f %.3f %.3f"):format(label.textColor[1],label.textColor[2],label.textColor[3]) end
    W.select("Jaina Proudmoore")
    local live=hex(S.detail.name)
    eq(live,hex(W.row("Jaina Proudmoore").name),tag.."the pane name has the row's colour")
    W.view("whowho")
    check(hex(S.detail.name)~=live,tag.."which is the live class's: "..live)
    W.view("all")
    W.select("Tyrande Whisperwind")
    eq(hex(S.detail.name),hex(W.row("Tyrande Whisperwind").name),tag.."a Battle.net row's pane name has the row's colour")

    -- The same saved record drops its live data with the view, and takes it back.
    W.select("Jaina Proudmoore")
    W.view("whowho")
    detail=W.detail()
    check(detail:find("Class unknown",1,true) and detail:find("Checked",1,true) and not detail:find("BattleTag",1,true),tag.."WhoWho pane: "..detail)
    eq(W.row("Jaina Proudmoore").note:GetText(),"Class unknown · Portals",tag.."WhoWho line")
    check(not W.row("Jaina Proudmoore").battleNetIcon:IsShown(),tag.."no picture on WhoWho")
    W.view("all")
    check(W.detail():find("BattleTag",1,true),tag.."back")

    -- Row frames are reused across kinds, pages and sections.
    W.view("battlenet")
    local first=S.rows[1]
    check(first.battleNetIcon:IsShown() and not first.deleteButton:IsShown(),tag.."a Battle.net row")
    W.view("whowho")
    check(not first.battleNetIcon:IsShown() and first.deleteButton:IsShown() and first.favoriteButton:IsShown(),tag.."then a Friend row")
    W.view("battlenet")
    W.save("Shared Stone","blacklist","n")
    S.SetSection("blacklist")
    check(not first.battleNetIcon:IsShown() and first.deleteButton:IsShown(),tag.."then a Blacklist row")
    S.SetSection("friend")
    check(first.battleNetIcon:IsShown() and not first.deleteButton:IsShown(),tag.."and back")
    for i=#W.rows()+1,#S.rows do check(not S.rows[i]:IsShown(),tag.."spare rows hidden") end
end
run(nil); run("forever")

-- Missing parts are left out; no live class or zone means no such text.
do
    local W=world({friends={
        K.friend("Nameless Parts",{classFilename=false,characterLevel=false,areaName=false,tag=false}),
        K.friend("Level Only",{classFilename=false,areaName=false,tag=false}),
    }})
    local S=W.open("battlenet")
    eq(W.row("Nameless Parts").note:GetText(),"","nothing to say")
    eq(W.row("Level Only").note:GetText(),"Level 47","a level alone")
    check(W.row("Level Only").classMarker:IsShown(),"(?) without a class")
    W.select("Nameless Parts")
    eq(W.detail(),"Add to WhoWho|Nameless Parts|Class unknown|Status|Online","no Zone or BattleTag line")
end

-- Compact rows: "Class Level ·", status, "· Zone · BattleTag".
do
    local W=world({width=484})
    local S=W.open("battlenet")
    check(S.compactRows,"compact")
    local row=W.row("Rexxar Beastmaster")
    eq(row.note:GetText(),"Hunter 47 ·","prefix")
    eq(row.status:GetText(),"Online","status")
    eq(row.suffix:GetText(),"· Desolace · Rexxar#2184","suffix")
    check(row.suffix:IsShown(),"shown")
    eq(row.roleRoom,0,"no column to take")
    W.view("all")
    eq(W.row("Jaina Proudmoore").note:GetText(),"Mage 60 · DPS ·","a saved Friend's compact prefix")
end

-- Two rows with one full name keep their own data and actions: a stale saved Friend and another character.
do
    local W=K.world({friends={K.friend("Twin Name",{playerGuid="Player-1-AA01",gameAccountID=21,areaName="Barrens"})}})
    assert(W.p.manual.save(nil,"friend","Twin Name","old one"))
    W.record("Twin Name").guid=nil
    W.p.manual.store.holderId=function() return nil end
    local S=W.open("all")
    eq(W.names(),"Twin Name,Twin Name","two rows")
    local mine,theirs=W.row("Twin Name","friend"),W.row("Twin Name","battlenet")
    eq(mine.status:GetText(),"Unknown","the saved row keeps its own status")
    check(not mine.battleNetIcon:IsShown() and theirs.battleNetIcon:IsShown(),"only the other is Battle.net")
    mine.inviteButton:Click(); theirs.inviteButton:Click()
    eq(table.concat(W.client.named,","),"Twin Name","the saved row invites by name")
    eq(table.concat(W.client.sent,","),"21","the other by account")
end

-- Skip delete confirmation: X deletes at once, unless Battle.net moved the list under 1 second ago.
-- options: width; view (default "all", false stays on WhoWho); offline (Battle.net down at the first paint).
local function quickAt(options,friends,...)
    local list={}
    for i,name in ipairs(friends) do list[i]=K.friend(name) end
    local W=K.world({friends=list,width=options.width})
    W.client.connected=not options.offline
    for _,name in ipairs({...}) do W.save(name) end
    W.p.db.skipDeleteConfirmation=true
    local clock=100
    W.e.GetTime=function() return clock end
    function W.later() clock=clock+1 end
    function W.login(...)
        W.client.friends={}
        for i,name in ipairs({...}) do W.client.friends[i]=K.friend(name) end
        W.events("BN_FRIEND_INFO_CHANGED")
    end
    function W.x(name) W.row(name).deleteButton:Click() end
    function W.atOnce(name,msg)
        W.x(name)
        check(not W.S.deleteDialog:IsShown() and not W.record(name),msg..": deleted at once")
    end
    function W.asks(name,msg)
        W.x(name)
        check(W.S.deleteDialog:IsShown() and W.record(name),msg..": asks")
        check(W.S.deleteHeading:GetText():find(name,1,true),msg..": names "..W.S.deleteHeading:GetText())
        W.S.deleteCancel:Click()
        check(W.record(name),msg..": Cancel deletes nobody")
    end
    local view=options.view
    if view==nil then view="all" end
    W.open(view or nil)
    function W.battleNet(connected)
        W.client.connected=connected
        W.events(connected and "BN_CONNECTED" or "BN_DISCONNECTED")
    end
    return W
end
local function quick(friends,...) return quickAt({},friends,...) end

do
    local W=quick({"Carl Stone"},"Bob Stone","Carl Stone")
    W.atOnce("Bob Stone","an offline Friend in All")
    W.later()
    W.atOnce("Carl Stone","a live Friend in All")
    eq(W.row("Carl Stone").record.membership,"battlenet","who stays as a Battle.net row")
end

do
    local W=quick({},"Adam Stone","Carl Stone","Dora Stone")
    local x=W.row("Dora Stone").deleteButton
    W.login("Bea Vale")
    eq(W.names(),"Adam Stone,Bea Vale,Carl Stone,Dora Stone","a login moves the rows below it")
    check(W.row("Carl Stone").deleteButton==x,"another Friend under the resting pointer")
    W.asks("Carl Stone","a login")
    W.x("Carl Stone"); W.S.deleteConfirm:Click()
    check(not W.record("Carl Stone") and W.record("Dora Stone"),"Delete removes exactly the named one")
    W.login("Bea Vale","Cleo Vale")
    W.asks("Adam Stone","a row above the newcomer")
    W.later()
    W.login("Abe Vale","Bea Vale","Cleo Vale")
    W.asks("Dora Stone","another login")
    W.later()
    W.atOnce("Dora Stone","one second later")
end

for _,repaint in ipairs({"event","refresh"}) do
    local W=quick({"Bea Vale"},"Adam Stone","Carl Stone")
    W.client.friends={}
    if repaint=="event" then W.events("BN_FRIEND_INFO_CHANGED") else W.S.Refresh() end
    eq(W.names(),"Adam Stone,Carl Stone",repaint..": a logout moves rows up")
    W.asks("Carl Stone",repaint..": a logout")
end

do
    local W=quick({"Bea Vale"},"Adam Stone","Carl Stone")
    W.client.connected=false
    W.events("BN_DISCONNECTED")
    eq(W.S.friendsView,"whowho","Battle.net lost: back on WhoWho")
    W.asks("Carl Stone","the fallback")
    W.later()
    W.atOnce("Carl Stone","one second after the fallback")
end

-- What the player does asks nothing.
do
    local W=quick({},"Adam Stone","Carl Stone","Dora Stone","Erik Stone","Finn Stone")
    W.view("whowho"); W.view("all")
    W.atOnce("Adam Stone","after switching lists")
    W.later()
    W.S.searchBox:SetText("Dora")
    W.atOnce("Dora Stone","after a search")
    W.later()
    W.S.searchBox:SetText("")
    W.atOnce("Carl Stone","after deleting another Friend")
    W.later()
    W.login("Abe Vale")
    W.view("whowho")
    W.asks("Erik Stone","a switch right after a login")
    W.later()
    W.atOnce("Erik Stone","one second after that login")
    W.later()
    W.view("all")
    local game=W.client.friends[1].game
    game.areaName="Feralas"
    W.events("BN_FRIEND_INFO_CHANGED")
    eq(W.row("Abe Vale").note:GetText(),"Hunter 47 · Feralas · Abe#1234","the zone changed")
    W.atOnce("Finn Stone","a zone change that moves no row")
end

do
    local W=quick({},"Adam Stone","Carl Stone")
    W.S.searchBox:SetText("Stone")
    W.login("Zed Vale")
    W.S.searchBox:SetText("")
    W.atOnce("Adam Stone","a player action after a login that changed no visible row")
end

do
    local W=quick({},"Adam Stone","Carl Stone")
    local render=W.S.RenderRecord
    W.S.RenderRecord=function() error("boom") end
    W.client.friends={K.friend("Bea Vale")}
    check(not pcall(W.events,"BN_FRIEND_INFO_CHANGED"),"the paint threw")
    W.S.RenderRecord=render
    W.events("BN_FRIEND_INFO_CHANGED")
    eq(W.names(),"Adam Stone,Bea Vale,Carl Stone","repainted")
    W.asks("Carl Stone","after a paint that threw")
end

-- The switch coming or going moves the buttons, though each keeps its person.
local function top(row) return select(3,row:GetPoint()) end
-- The row now under a pointer that rested in the middle of the row whose top was y.
local function under(W,y)
    local height=W.p.LayoutMetrics.rowHeight
    local p=y-height/2
    for _,row in ipairs(W.rows()) do
        if top(row)>=p and top(row)-height<p then return row end
    end
    check(false,"no row under the pointer")
end
local narrow=484
for _,case in ipairs({
    {tag="A, Favorites bands",favorite=true,pointer="Carl Stone",connected=false},
    {tag="B, narrow All",width=narrow,pointer="Bea Stone",connected=false},
    {tag="C, narrow WhoWho",width=narrow,view=false,pointer="Bea Stone",connected=false},
    {tag="D, Battle.net back",width=narrow,view=false,offline=true,pointer="Bea Stone",connected=true},
}) do
    local W=quickAt(case,{},"Adam Stone","Bea Stone","Carl Stone")
    if case.favorite then assert(W.p.manual.setFavorite(W.record("Adam Stone"),true)); W.S.Refresh() end
    local row=W.row(case.pointer)
    local y=top(row)
    W.battleNet(case.connected)
    check(top(row)~=y,case.tag..": the button moved")
    local now=under(W,y).record.fullName
    check(now~=case.pointer,case.tag..": another Friend under the pointer")
    W.asks(now,case.tag)
    W.later()
    W.atOnce(now,case.tag..", one second later")
end

do
    local W=quick({},"Adam Stone","Carl Stone")
    local render=W.S.RenderRecord
    W.S.RenderRecord=function() error("boom") end
    check(not pcall(W.battleNet,false),"the fallback paint threw")
    W.S.RenderRecord=render
    W.later()
    W.S.Refresh()
    W.asks("Carl Stone","after a fallback paint that threw")
end

do
    local W=quick({},"Adam Stone","Carl Stone")
    local read=W.e.GetTime
    W.e.GetTime=function() return nil end
    W.battleNet(false)
    W.e.GetTime=read
    W.later()
    W.asks("Carl Stone","a switch change at an unreadable time")
end

do
    local W=quick({},"Adam Stone","Carl Stone")
    W.login("Bea Vale")
    W.record("Carl Stone").guid="Player-1-NEW"
    W.S.Refresh()
    W.asks("Carl Stone","a record rebuilt right after the move")
end

-- A move with no readable time counts from the first click that reads one: it asks, and 1 second later is over.
do
    local W=quick({},"Adam Stone","Carl Stone")
    local read=W.e.GetTime
    W.e.GetTime=function() return nil end
    W.login("Bea Vale")
    W.e.GetTime=read
    W.later()
    W.asks("Carl Stone","a move at an unreadable time")
    W.later()
    W.atOnce("Carl Stone","one second after that click")
end

do
    local W=quickAt({view=false},{},"Adam Stone","Carl Stone")
    W.atOnce("Adam Stone","the first paint of the session")
    W.later()
    W.S.SetSection("blacklist"); W.S.SetSection("friend")
    W.atOnce("Carl Stone","back from another page")
end

do
    local W=quick({},"Adam Stone")
    W.p.db.skipDeleteConfirmation=false
    W.asks("Adam Stone","setting off")
    W.save("Shared Stone","blacklist","n")
    W.p.db.skipDeleteConfirmation=true
    W.S.SetSection("blacklist")
    W.atOnce("Shared Stone","Personal Blacklist")
end

K.done("battlenet-page-rows")
