-- Battle.net events: the Friends page repaints only when the segment or what it painted differs.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/battlenet_support.lua")(root,H)
local check,eq=K.check,K.eq

local function world()
    local W=K.world({friends={K.friend("Jaina Proudmoore",{classFilename="MAGE"}),K.friend("Rexxar Beastmaster"),
        K.friend("Other Game",{clientProgram="Pro",areaName="Lobby"})}})
    W.save("Jaina Proudmoore","friend","Portals")
    W.open()
    local paints,refresh={count=0},W.S.Refresh
    W.S.Refresh=function(...) paints.count=paints.count+1; return refresh(...) end
    return W,paints
end
local function burst(W) W.events("BN_FRIEND_INFO_CHANGED","BN_FRIEND_INFO_CHANGED","BN_FRIEND_LIST_SIZE_CHANGED","BN_FRIEND_INFO_CHANGED") end
local function game(W,i) return W.client.friends[i].game end

do
    local W,paints=world()
    local S=W.S
    game(W,2).areaName="Feralas"
    burst(W)
    eq(paints.count,0,"nothing on WhoWho")
    W.view("all"); paints.count=0
    game(W,2).areaName="Tanaris"
    burst(W)
    eq(paints.count,1,"a burst paints once")
    eq(W.row("Rexxar Beastmaster").note:GetText(),"Hunter 47 · Tanaris · Rexxar#1234","the new zone")
    burst(W)
    eq(paints.count,1,"nothing new, nothing painted")
    game(W,3).areaName="Elsewhere"
    burst(W)
    eq(paints.count,1,"a friend in another game changes nothing")
    W.client.friends={W.client.friends[2],W.client.friends[1],W.client.friends[3]}
    burst(W)
    eq(paints.count,1,"a new order changes nothing")
    W.client.friends={W.client.friends[2],W.client.friends[1],W.client.friends[3]}

    -- Each painted or invited part counts.
    for field,value in pairs({characterName="Rexxar Other",playerGuid="Player-1-FF",classFilename="DRUID",characterLevel=48,
        areaName="Ashenvale",factionName="Horde",gameAccountID=99,isGameAFK=true,isGameBusy=true}) do
        local old=game(W,2)[field]
        paints.count=0
        game(W,2)[field]=value
        burst(W)
        eq(paints.count,1,field.." repaints")
        game(W,2)[field]=old
        burst(W)
    end
    paints.count=0
    W.client.friends[2].account.battleTag="New#1"
    burst(W)
    eq(paints.count,1,"battleTag repaints")

    -- The pane follows the live data without losing its place.
    local resets,render=nil,S.RenderRecord
    S.RenderRecord=function(record,reset) resets=reset; return render(record,reset) end
    W.view("battlenet")
    W.select("Rexxar Beastmaster")
    eq(resets,true,"a new selection starts at the top")
    game(W,2).areaName="Moonglade"; resets=nil
    burst(W)
    check(W.detail():find("Moonglade",1,true),"pane repainted: "..W.detail())
    eq(resets,false,"the same Battle.net person keeps the scroll, though the row is a new table")
    W.view("all")
    W.select("Jaina Proudmoore")
    game(W,1).areaName="Theramore"; resets=nil
    burst(W)
    check(W.detail():find("Theramore",1,true),"a saved Friend's pane too: "..W.detail())
    eq(resets,false,"without moving")
    S.RenderRecord=render

    -- Lost and found connection.
    for _,view in ipairs({"battlenet","all"}) do
        W.view(view); paints.count=0
        W.client.connected=false
        W.events("BN_DISCONNECTED")
        eq(paints.count,1,view..": one repaint on disconnect")
        eq(S.friendsView,"whowho",view..": back to WhoWho")
        check(not S.friendsSwitch:IsShown(),view..": segment hidden")
        eq(W.names(),"Jaina Proudmoore",view..": no Battle.net row left")
        for _,row in ipairs(W.rows()) do check(not row.battleNetIcon:IsShown(),view..": no picture left") end
        W.row("Jaina Proudmoore").inviteButton:Click()
        eq(#W.client.sent,0,view..": no Battle.net invite left")
        W.client.connected=true
        W.events("BN_CONNECTED")
        check(S.friendsSwitch:IsShown(),view..": connecting brings the segment back")
        eq(S.friendsView,"whowho",view..": on WhoWho")
    end
    -- And on WhoWho itself.
    paints.count=0
    W.client.connected=false; W.events("BN_DISCONNECTED")
    eq(paints.count,1,"segment leaves WhoWho")
    check(not S.friendsSwitch:IsShown(),"hidden")
    burst(W)
    eq(paints.count,1,"and stays quiet while away")
    W.client.connected=true; W.events("BN_CONNECTED")
    eq(paints.count,2,"segment returns")

    -- Another page: nothing.
    W.view("all")
    S.SetSection("blacklist"); paints.count=0
    game(W,2).areaName="Silithus"; burst(W)
    eq(paints.count,0,"nothing on another page")
    S.SetSection("friend")
    check(W.row("Rexxar Beastmaster").note:GetText():find("Silithus",1,true),"painted on return")

    -- Hidden: marked, painted once at the next opening.
    W.p.Toggle(); paints.count=0
    game(W,2).areaName="Winterspring"
    burst(W); burst(W)
    eq(paints.count,0,"nothing while hidden")
    local shown=0
    local refresh=S.Refresh
    S.Refresh=function(...) refresh(...); shown=shown+1 end
    W.p.Toggle()
    check(shown>=1,"painted at the opening")
    check(W.row("Rexxar Beastmaster").note:GetText():find("Winterspring",1,true),"with the new zone")
    local once=shown
    W.p.Toggle(); W.p.Toggle()
    eq(shown,once,"the mark is spent")
end

-- The window never opened: events are harmless.
do
    local W=K.world({friends={K.friend("Jaina Proudmoore")}})
    check(W.frame~=nil,"installed at boot")
    W.events("BN_FRIEND_INFO_CHANGED","BN_DISCONNECTED")
    eq(W.client.reads,0,"nothing read")
end

-- A paint that throws midway forgets what was painted: the next event repaints, with the friends as the throw left
-- them or back to the last painted list.
for _,after in ipairs({"Feralas","Desolace"}) do
    local W,paints=world()
    local S=W.S
    W.view("all")
    local arrange=S.ArrangeRoster
    S.ArrangeRoster=function() error("boom") end
    game(W,2).areaName="Feralas"
    check(not pcall(burst,W),"the paint threw")
    S.ArrangeRoster=arrange
    game(W,2).areaName=after
    paints.count=0
    burst(W)
    eq(paints.count,1,"repainted after the throw")
    eq(W.row("Rexxar Beastmaster").note:GetText(),"Hunter 47 · "..after.." · Rexxar#1234","the whole row is current")
end

K.done("battlenet-page-events")
