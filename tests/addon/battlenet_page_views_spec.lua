-- The WhoWho / Battle.net / All segment: what each view lists, what it keeps and when it is offered.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/battlenet_support.lua")(root,H)
local check,eq=K.check,K.eq

local function friends()
    return {K.friend("Jaina Proudmoore",{classFilename="MAGE"}),K.friend("Rexxar Beastmaster")}
end
local function world(list)
    local W=K.world({friends=list})
    W.save("Jaina Proudmoore","friend","Portals","DAMAGER")
    W.save("Cairne Bloodhoof","friend","Tank","TANK")
    return W
end

-- The WhoWho page: what is on screen in the list.
local function page(W)
    local S=W.S
    return table.concat({W.texts(S.list),W.names(),tostring(S.favoriteBand:IsShown()),tostring(S.columnRole:IsShown())},"/")
end

do
    local W=world(friends())
    local S=W.open()
    eq(S.friendsView,"whowho","opens on WhoWho")
    check(S.friendsSwitch:IsVisible(),"the segment shows")
    eq(S.friendsSwitch.buttons.whowho.label:GetText(),"WhoWho","first caption")
    eq(S.friendsSwitch.buttons.battlenet.label:GetText(),"Battle.net","second caption")
    eq(S.friendsSwitch.buttons.all.label:GetText(),"All","third caption")
    eq(W.names(),"Cairne Bloodhoof,Jaina Proudmoore","WhoWho lists the saved Friends")
    eq(W.client.reads,0,"the WhoWho view does not read the friend list")

    W.view("battlenet")
    eq(W.names(),"Jaina Proudmoore,Rexxar Beastmaster","Battle.net lists the friends in Forever, A to Z")
    eq(S.count:GetText(),"2 friends","Battle.net count")
    check(not S.favoriteBand:IsShown() and not S.otherFriendsBand:IsShown(),"no bands")
    eq(W.rows()[1].record.membership,"battlenet","a saved Friend is a Battle.net row there")

    W.view("all")
    eq(W.names(),"Cairne Bloodhoof,Jaina Proudmoore,Rexxar Beastmaster","All lists both, one row per person")
    eq(S.count:GetText(),"3 friends","All count")
    eq(W.row("Jaina Proudmoore").record.membership,"friend","the person in both is the saved row")

    -- Favorites are not first in All.
    assert(W.p.manual.setFavorite(W.record("Jaina Proudmoore"),true)); S.Refresh()
    eq(W.names(),"Cairne Bloodhoof,Jaina Proudmoore,Rexxar Beastmaster","All stays A to Z")
    check(not S.favoriteBand:IsShown(),"no Favorites band in All")
    S.sortButton:Click()
    eq(W.names(),"Rexxar Beastmaster,Jaina Proudmoore,Cairne Bloodhoof","the sort button reverses All")
    S.sortButton:Click()

    -- The choice survives pages and the window.
    S.SetSection("blacklist")
    check(not S.friendsSwitch:IsShown(),"no segment on Blacklist")
    check(S.live==nil,"nothing live on another page")
    S.SetSection("settings"); S.SetSection("friend")
    eq(S.friendsView,"all","kept across pages")
    eq(#W.rows(),3,"and its rows")
    W.p.Toggle(); W.p.Toggle()
    eq(S.friendsView,"all","kept across closing")
    check(W.e.WhowhoPreviewDB.friendsView==nil,"never saved")

    -- The switch leaves the offset and the saved-outside state behind, and keeps a selection the new list holds.
    W.select("Jaina Proudmoore")
    S.offset=1; S.savedOutside=true
    W.view("whowho")
    eq(S.offset,0,"offset 0")
    check(S.savedOutside==false,"saved-outside state cleared")
    eq(S.selected and S.selected.fullName,"Jaina Proudmoore","selection kept")
    W.view("all"); W.select("Rexxar Beastmaster")
    W.view("battlenet")
    eq(S.selected and S.selected.fullName,"Rexxar Beastmaster","kept from All to Battle.net")
    W.view("whowho")
    check(S.selected==nil,"dropped when the list does not hold it")

    -- A dialog or the filter menu under the pointer blocks the pick.
    S.editor.Open(nil,"friend","",false)
    check(S.scrim:IsShown(),"a dialog is open")
    W.view("all")
    eq(S.friendsView,"whowho","a dialog blocks the switch")
    S.editor.Hide()
    S.facetLinks.classFilter:Click()
    check(S.filterMenu:IsShown(),"filter menu open")
    S.filterMenu.pointerOver=true
    W.view("all")
    eq(S.friendsView,"whowho","the filter menu under the pointer blocks it")
    S.filterMenu.pointerOver=false
    W.view("all")
    eq(S.friendsView,"all","else it switches")
    check(not S.filterMenu:IsShown(),"and closes the menu")
    -- A click on a hidden button does nothing.
    S.friendsSwitch:Hide()
    local battlenet=S.friendsSwitch.buttons.battlenet
    battlenet.scripts.OnClick(battlenet,"LeftButton")
    eq(S.friendsView,"all","a stale pick is ignored")
end

-- A person in both lists keeps the selection across every view; the pane shows that view's version.
do
    local W=world(friends())
    local S=W.open()
    W.select("Jaina Proudmoore")
    for _,view in ipairs({"battlenet","whowho","all","battlenet","all","whowho"}) do
        W.view(view)
        eq(S.selected and S.selected.fullName,"Jaina Proudmoore","kept on "..view)
        eq(S.selected.membership,view=="battlenet" and "battlenet" or "friend",view..": that view's row")
        check(W.row("Jaina Proudmoore").selected,view..": the row is marked")
        eq(W.detail():find("Portals",1,true)~=nil,view~="battlenet",view..": the saved note only off Battle.net: "..W.detail())
        check(S.editButton:IsShown()==(view~="battlenet"),view..": edit with the saved version")
    end
    W.view("battlenet"); W.select("Rexxar Beastmaster")
    for _,view in ipairs({"all","battlenet"}) do
        W.view(view)
        eq(S.selected and S.selected.fullName,"Rexxar Beastmaster","only on Battle.net: kept on "..view)
    end
end

-- More friends than one page: a switch and the fallback to WhoWho both start at the top.
do
    local W=world(friends())
    for i=1,30 do
        local name="Filler "..string.char(64+math.ceil(i/26))..string.char(97+(i-1)%26)
        W.save(name,"friend","")
        W.client.friends[#W.client.friends+1]=K.friend(name)
    end
    local S=W.open("all")
    local function scroll()
        S.offset=3; S.Refresh()
        eq(S.offset,3,"scrolled")
    end
    scroll()
    W.view("battlenet")
    eq(S.offset,0,"a switch starts at the top")
    scroll()
    W.client.connected=false
    S.Refresh()
    eq(S.friendsView,"whowho","fell back")
    eq(S.offset,0,"at the top")
end

-- The WhoWho page is the same with and without Battle.net friends.
do
    local W=world(friends()); W.open()
    local with=page(W)
    local without=world({}); without.open()
    eq(page(without),with,"same WhoWho page with no Battle.net friend")
    local off=world(friends()); off.client.connected=false; off.open()
    check(not off.S.friendsSwitch:IsShown(),"disconnected: no segment")
    local shown={}
    for text in with:gmatch("[^|/]+") do
        if text~="WhoWho" and text~="Battle.net" and text~="All" then shown[#shown+1]=text end
    end
    local plain={}
    for text in page(off):gmatch("[^|/]+") do plain[#plain+1]=text end
    eq(table.concat(plain,"|"),table.concat(shown,"|"),"only the segment differs")
end

-- A view whose list cannot be read goes back to WhoWho in the same paint.
for label,break_ in pairs({disconnected=function(W) W.client.connected=false end,
    ["friends() is nil"]=function(W) W.p.manual.battleNet.friends=function() return nil end end}) do
    for _,view in ipairs({"battlenet","all"}) do
        local W=world(friends())
        local S=W.open(view)
        S.offset=1
        break_(W)
        S.Refresh()
        eq(S.friendsView,"whowho",label.." on "..view)
        check(not S.friendsSwitch:IsShown(),label..": segment gone")
        eq(W.names(),"Cairne Bloodhoof,Jaina Proudmoore",label..": the saved Friends")
        check(S.live==nil,label..": nothing live")
        check(S.facetLinks.roleFilter:IsShown(),label..": WhoWho's links are back")
    end
end

-- A newer paint from inside the native reads wins.
do
    local W=world(friends())
    local S=W.open("all")
    local read=W.p.manual.battleNet.friends
    W.p.manual.battleNet.friends=function()
        W.p.manual.battleNet.friends=read
        S.SetFriendsView("whowho")
        return read()
    end
    S.Refresh()
    eq(S.friendsView,"whowho","the nested choice stands")
    check(S.live==nil,"the stale paint leaves no live data")
    eq(W.names(),"Cairne Bloodhoof,Jaina Proudmoore","nor its rows")
end

K.done("battlenet-page-views")
