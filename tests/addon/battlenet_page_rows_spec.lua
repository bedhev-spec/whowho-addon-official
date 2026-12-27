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

-- Skip delete confirmation: a live list moves rows under a resting pointer, so All asks; the other lists delete at once.
do
    local W=K.world({friends={}})
    W.save("Bob Stone"); W.save("Carl Stone")
    W.p.db.skipDeleteConfirmation=true
    local S=W.open("all")
    eq(W.names(),"Bob Stone,Carl Stone","two saved Friends")
    local x=W.row("Carl Stone").deleteButton
    W.client.friends={K.friend("Aaron Vale")}
    W.events("BN_FRIEND_INFO_CHANGED")
    eq(W.rows()[2].record.fullName,"Bob Stone","Bob moved under the pointer")
    check(W.rows()[2].deleteButton==x,"the same button")
    x:Click()
    check(S.deleteDialog:IsShown(),"All asks")
    check(S.deleteHeading:GetText():find("Bob Stone",1,true),"names the clicked row's Friend: "..S.deleteHeading:GetText())
    check(W.record("Bob Stone") and W.record("Carl Stone"),"nobody deleted yet")
    S.deleteCancel:Click()
    check(W.record("Bob Stone") and W.record("Carl Stone"),"Cancel deletes nobody")
    x:Click(); S.deleteConfirm:Click()
    check(not W.record("Bob Stone") and W.record("Carl Stone"),"Delete removes exactly the named one")

    W.client.friends={}
    W.events("BN_FRIEND_INFO_CHANGED")
    W.row("Carl Stone").deleteButton:Click()
    check(S.deleteDialog:IsShown() and W.record("Carl Stone"),"All asks without any login")
    S.deleteCancel:Click()

    W.view("whowho")
    W.row("Carl Stone").deleteButton:Click()
    check(not S.deleteDialog:IsShown() and not W.record("Carl Stone"),"WhoWho deletes at once, right after All")

    W.save("Shared Stone","blacklist","n")
    W.view("all")
    S.SetSection("blacklist")
    -- The same row button ignores a second quick delete within half a second.
    local later=W.e.GetTime()+1
    W.e.GetTime=function() return later end
    W.row("Shared Stone").deleteButton:Click()
    check(not S.deleteDialog:IsShown() and not W.record("Shared Stone"),"Blacklist deletes at once, Friends last on All")
end

K.done("battlenet-page-rows")
