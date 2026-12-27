-- Actions on the Battle.net and All views: nothing acts on a Battle.net row, invites go to the account, nothing is saved.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/battlenet_support.lua")(root,H)
local check,eq=K.check,K.eq

local function world(extra)
    local W=K.world({friends={
        K.friend("Jaina Proudmoore",{gameAccountID=11,classFilename="MAGE"}),
        K.friend("Rexxar Beastmaster",{gameAccountID=22}),
        K.friend("Thrall Warchief",{gameAccountID=33,factionName="Horde"}),
        extra,
    }})
    W.save("Jaina Proudmoore","friend","Portals","DAMAGER")
    W.save("Cairne Bloodhoof","friend","Tank")
    return W
end

local function dump(value)
    if type(value)~="table" then return type(value)..":"..tostring(value) end
    local keys={}
    for key in pairs(value) do keys[#keys+1]=key end
    table.sort(keys,function(a,b) return tostring(a)<tostring(b) end)
    local out={}
    for _,key in ipairs(keys) do out[#out+1]=tostring(key).."="..dump(value[key]) end
    return "{"..table.concat(out,",").."}"
end
local function saved(e)
    return dump({e.WhowhoPreviewDB,e.WhowhoAddressBookDB,e.WhowhoEncounterDB,e.WhowhoGuildBlacklistDB,e.WhowhoAchievementDB,e.WhowhoGroupDB})
end

-- Every control of a Battle.net row refuses, even when its handler is called directly. A saved Friend's own
-- Battle.net row carries the saved id, and refuses the same.
for _,name in ipairs({"Rexxar Beastmaster","Jaina Proudmoore"}) do
    local W=world()
    local S=W.open("battlenet")
    local before=saved(W.e)
    local calls={}
    for _,name in ipairs({"setFavorite","delete","move","checkFriend","save"}) do
        local real=W.p.manual[name]
        W.p.manual[name]=function(...) calls[#calls+1]=name; return real(...) end
    end
    local record=W.select(name)
    eq(record.membership,"battlenet","a Battle.net row is selected")
    local mine=W.record(name)
    if mine then eq(record.id,mine.id,"under the saved id") end
    local row=W.row(name)
    local footer=W.footer()
    local function untouched(label)
        check(not S.editor.IsShown() and not S.deleteDialog:IsShown() and not S.scrim:IsShown(),label..": no dialog")
        eq(#calls,0,label..": no book call")
        eq(W.footer(),footer,label..": no footer message")
        eq(W.s.env.WhowhoAddressBookDB and saved(W.e),before,label..": nothing saved")
    end
    S.EditSelected(); untouched("edit")
    for label,button in pairs({edit=S.editButton,move=S.moveButton,check=S.checkStatus,note=S.addNote}) do
        button.scripts.OnClick(button,"LeftButton"); untouched(label.." button")
    end
    for label,button in pairs({favorite=row.favoriteButton,delete=row.deleteButton}) do
        button.scripts.OnClick(button,"LeftButton"); untouched("row "..label)
    end
    W.p.db.skipDeleteConfirmation=true
    before=saved(W.e)
    row.deleteButton.scripts.OnClick(row.deleteButton,"LeftButton"); untouched("quick delete")
    row.copyButton:Click()
    check(S.copyDialog:IsShown(),"copy works")
    eq(S.copyBox:GetText(),name,"with the name")
    S.copyDialog:Hide()
end

-- Invites go to the account, whatever the view and the row.
do
    local W=world()
    local S=W.open("battlenet")
    W.row("Rexxar Beastmaster").inviteButton:Click()
    eq(table.concat(W.client.sent,","),"22","the account id")
    eq(W.footer(),"Invitation requested for Rexxar Beastmaster.","footer as today")
    eq(#W.client.named,0,"never by name")
    local horde=W.row("Thrall Warchief").inviteButton
    check(not horde:IsEnabled(),"greyed for the other faction")
    horde.scripts.OnEnter(horde)
    eq(W.e.GameTooltip:GetText(),"This player is in the other faction.","with the reason")
    horde.scripts.OnClick(horde,"LeftButton")
    eq(#W.client.sent,1,"and sends nothing even when forced")
    local rexxar=W.row("Rexxar Beastmaster").inviteButton
    rexxar.scripts.OnEnter(rexxar)
    eq(W.e.GameTooltip:GetText(),"Invite Rexxar Beastmaster","tooltip as today")

    W.view("all")
    W.row("Jaina Proudmoore").inviteButton:Click()
    eq(W.client.sent[2],11,"a person in both uses the account")
    W.row("Cairne Bloodhoof").inviteButton:Click()
    eq(W.client.named[1],"Cairne Bloodhoof","a plain Friend by name")

    -- A row whose friend has just left does nothing; a saved one falls back to its name.
    W.view("battlenet")
    local row=W.row("Rexxar Beastmaster")
    W.client.named,W.client.sent={},{}
    S.live[row.record.id]=nil
    S.ResetFooter()
    local footer=W.footer()
    row.inviteButton:Click()
    eq(W.footer(),footer,"a left friend: no message")
    eq(#W.client.sent+#W.client.named,0,"a left friend: nothing")

    -- A press on one row and a release after the row changed owner does nothing.
    row=W.rows()[1]
    eq(row.record.fullName,"Jaina Proudmoore","first row")
    W.press(row.inviteButton); W.press(row.copyButton); W.press(row)
    S.selected,S.selectedId=nil,nil
    table.remove(W.client.friends,1)
    S.Refresh()
    eq(row.record.fullName,"Rexxar Beastmaster","the frame has another owner")
    W.release(row.inviteButton); W.release(row.copyButton); W.release(row)
    eq(#W.client.sent,0,"no invite")
    check(not S.copyDialog:IsShown(),"no copy")
    check(S.selected==nil,"no selection")
    -- The same owner across a repaint still answers: Battle.net rows are new tables each time.
    W.press(row.inviteButton); S.Refresh(); W.release(row.inviteButton)
    eq(W.client.sent[1],22,"same friend, same press")
end

-- A renamed Friend keeps the saved name on its row; the invite goes to the live account.
local function renamed()
    local W=K.world({friends={K.friend("New Name",{playerGuid="Player-1-5A5E",gameAccountID=44})}})
    assert(W.p.manual.save(nil,"friend","Old Name","",nil,nil,nil,{name="Old Name",guid="Player-1-5A5E",source="Target"}))
    W.p.manual.store.holderId=function() return W.record("Old Name").id end
    W.open("all")
    return W
end
do
    local W=renamed()
    eq(W.names(),"Old Name","the saved name")
    W.row("Old Name").inviteButton:Click()
    eq(table.concat(W.client.sent,","),"44","the live account")
    eq(#W.client.named,0,"not the old name")
    eq(W.footer(),"Invitation requested for New Name.","says who")
end

-- The friend leaves or arrives between press and release.
do
    local function sends(W) return table.concat(W.client.sent,",").."/"..table.concat(W.client.named,",") end
    local function move(W,friends) W.client.friends=friends; W.events("BN_FRIEND_INFO_CHANGED") end

    local W=renamed()
    local button=W.row("Old Name").inviteButton
    local live=W.client.friends
    W.press(button); move(W,{}); W.release(button)
    eq(sends(W),"/","left during the press: nothing")
    W.press(button); W.release(button)
    eq(sends(W),"/Old Name","a full click after leaving: by the saved name")

    W=renamed()
    button=W.row("Old Name").inviteButton
    W.press(button); W.events("BN_FRIEND_INFO_CHANGED"); W.release(button)
    eq(sends(W),"44/","stayed: by account")

    W=renamed()
    move(W,{})
    button=W.row("Old Name").inviteButton
    W.press(button); move(W,live); W.release(button)
    eq(sends(W),"44/","arrived during the press: by account")
end

-- Add friend from each view, and where the new Friend shows.
for _,view in ipairs({"whowho","battlenet","all"}) do
    local W=world()
    local S=W.open(view)
    S.addButton:Click()
    check(S.editor.IsShown(),view..": the form opens")
    local form=S.editor.controls
    form.formName:SetText("Doran Vale"); form.formSave:Click()
    check(W.record("Doran Vale")~=nil,view..": saved")
    eq(S.friendsView,view=="battlenet" and "whowho" or view,view..": view after saving")
    eq(S.selected and S.selected.fullName,"Doran Vale",view..": revealed")
    check(not S.savedOutside,view..": inside the list")
end

-- A Friend already saved, opened from the duplicate message.
for _,view in ipairs({"battlenet","all"}) do
    local W=world()
    local S=W.open(view)
    S.addButton:Click()
    local form=S.editor.controls
    form.formName:SetText("Cairne Bloodhoof"); form.formSave:Click()
    check(S.editor.IsShown() and form.formSave.label:GetText()=="Open existing",view..": offered")
    form.formSave:Click()
    eq(S.friendsView,view=="battlenet" and "whowho" or view,view..": view after opening")
    eq(S.selected and S.selected.fullName,"Cairne Bloodhoof",view..": revealed")
end

-- The player menu's Add while on Battle.net.
do
    local W=world()
    local S=W.open("battlenet")
    S.SetSection("settings")
    S.OpenPlayerAdd("friend","Doran Vale")
    check(S.editor.IsShown(),"the form opens")
    S.editor.controls.formSave:Click()
    eq(S.friendsView,"whowho","WhoWho shows the new Friend")
    eq(S.selected and S.selected.fullName,"Doran Vale","revealed")
end

-- Never saved: every view and every action leaves all saved data as it was, and the real name is never read.
do
    local W=world()
    local S=W.open()
    local before=saved(W.e)
    for _,view in ipairs({"battlenet","all","whowho","all"}) do
        W.view(view)
        for _,row in ipairs(W.rows()) do
            row:Click(); row.copyButton:Click(); S.copyDialog:Hide()
            row.inviteButton:Click()
        end
        S.sortButton:Click(); S.searchBox:SetText("a"); S.searchBox:SetText("")
        S.facetLinks.classFilter:Click()
        S.filterChoices.classFilter.MAGE:Click(); S.resetFacets:Click()
        W.events("BN_FRIEND_INFO_CHANGED")
        S.SetSection("settings"); S.SetSection("friend")
    end
    check(#W.client.sent>0,"invites were sent")
    eq(saved(W.e),before,"SavedVariables unchanged")
    eq(W.client.accountName,0,"accountName never read")
end

K.done("battlenet-page-actions")
