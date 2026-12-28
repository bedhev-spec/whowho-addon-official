-- "Add to WhoWho" on a Battle.net friend's card: when it shows, what the form and Save do, and where the page stays.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/battlenet_support.lua")(root,H)
local check,eq=K.check,K.eq

local REXXAR="Rexxar Beastmaster"
local function world(options,extra)
    local fields={gameAccountID=987654,tag="Zed#9999"}
    for key,value in pairs(extra or {}) do fields[key]=value end
    options=options or {}
    options.friends={K.friend("Jaina Proudmoore",{gameAccountID=11,classFilename="MAGE"}),K.friend(REXXAR,fields)}
    local W=K.world(options)
    W.save("Jaina Proudmoore","friend","Portals","DAMAGER")
    W.save("Cairne Bloodhoof","friend","Tank")
    W.checks=0
    local real=W.p.manual.checkFriend
    W.p.manual.checkFriend=function(...) W.checks=W.checks+1; return real(...) end
    return W
end

local function dump(value)
    if type(value)~="table" then return tostring(value) end
    local keys={}
    for key in pairs(value) do keys[#keys+1]=key end
    table.sort(keys,function(a,b) return tostring(a)<tostring(b) end)
    local out={}
    for _,key in ipairs(keys) do out[#out+1]=tostring(key).."="..dump(value[key]) end
    return "{"..table.concat(out,",").."}"
end
local function saved(W)
    local e=W.e
    return dump({e.WhowhoPreviewDB,e.WhowhoAddressBookDB,e.WhowhoEncounterDB,e.WhowhoGuildBlacklistDB,e.WhowhoAchievementDB,e.WhowhoGroupDB})
end
-- The exported book's entry for a name.
local function exported(W,name)
    local found
    local function walk(node)
        if type(node)~="table" then return end
        if node.fullName==name then found=node end
        for _,child in pairs(node) do walk(child) end
    end
    walk(W.p.manual.store.export())
    return found
end
local function open(view,options,extra)
    local W=world(options,extra)
    local S=W.open(view)
    W.select(REXXAR)
    return W,S,S.addBattleNet
end
local function save(S) S.editor.controls.formSave:Click() end

-- Shown on a Battle.net friend's card only, in both languages.
for language,caption in pairs({enUS="Add to WhoWho",frFR="Ajouter à WhoWho"}) do
    local W=world({language=language})
    local S=W.open("battlenet")
    local button=S.addBattleNet
    W.S.Select(nil); check(not button:IsShown(),language..": no selection")
    for _,view in ipairs({"battlenet","all"}) do
        W.view(view)
        W.select(REXXAR)
        check(button:IsVisible(),language.." "..view..": shown")
        eq(button.label:GetText(),caption,language..": caption")
        check(button:GetWidth()>=button.label:GetUnboundedStringWidth(),language..": fits its text")
        W.select("Jaina Proudmoore")
        check(not button:IsShown(),language.." "..view..": not for a saved Friend")
        button.scripts.OnClick(button,"LeftButton")
        check(not S.editor.IsShown(),language..": a hidden button does nothing")
    end
    W.select("Cairne Bloodhoof"); check(not button:IsShown(),language..": not on a plain Friend's card")
    W.view("whowho"); W.select("Jaina Proudmoore"); check(not button:IsShown(),language..": not on the WhoWho list")
    W.view("battlenet"); W.select(REXXAR)
    S.SetSection("blacklist"); check(not button:IsVisible(),language..": not on the Blacklist page")
    S.SetSection("friend"); W.select(REXXAR)
    local store=W.p.manual.store
    W.p.manual.store=nil; S.Refresh()
    check(not button:IsShown(),language..": not without a book")
    W.p.manual.store=store
end

-- A second character that resolves to the same saved Friend is a Friend too.
do
    local W=world()
    local rows=W.p.RosterModel.FriendRows("battlenet",{{id=1,membership="friend",fullName="A B"}},
        {{name="A B"},{name="C D"}},3,function() return 1 end)
    check(rows[1].saved and rows[2].saved,"both characters are saved")
end

-- The click only fills the form; a repaint keeps it; Save writes what a menu add does.
do
    local W,S,button=open("battlenet")
    local before=saved(W)
    local opened=0
    local real=S.editor.OpenForPlayer
    S.editor.OpenForPlayer=function(...) opened=opened+1; return real(...) end
    button:Click()
    check(S.editor.IsShown(),"the form opens")
    eq(S.editor.controls.formTitle:GetText(),"Add friend","the Add friend form")
    eq(S.editor.controls.formName:GetText(),REXXAR,"filled in")
    eq(saved(W),before,"the click saves nothing")
    button:Click()
    eq(opened,1,"a click under the open form does nothing")
    W.client.friends[2].game.characterLevel=48
    W.events("BN_FRIEND_INFO_CHANGED")
    eq(S.editor.controls.formName:GetText(),REXXAR,"a repaint keeps the name")
    save(S)
    local entry=exported(W,REXXAR)
    eq(entry.membership,"friend","a Friend")
    eq(entry.region,3,"region")
    local known=entry.lastKnown
    eq(known.guid,W.client.friends[2].game.playerGuid,"GUID")
    for field,value in pairs({class="HUNTER",level=47}) do
        eq(known[field].value,value,field.." as read at the click")
        eq(known[field].source,"Player menu",field.." source")
        eq(known[field].at,100,field.." date")
    end
    eq(W.record(REXXAR).onlineAt,nil,"not Seen online")
    local all=saved(W)..dump(W.p.manual.store.export())
    for _,secret in ipairs({"Zed#9999","Desolace","987654","battle"}) do
        check(not all:find(secret,1,true),"not saved: "..secret)
    end
    eq(W.checks,0,"no Who request")
    eq(W.client.accountName,0,"accountName never read")
end

-- After Save: the person stays selected on the list that can show them, in compact and wide.
for _,width in ipairs({724,1284}) do
    for _,view in ipairs({"battlenet","all"}) do
        local W,S,button=open(view,{width=width})
        local tag=view.." "..width..": "
        button:Click(); save(S)
        eq(S.friendsView,view,tag.."same list")
        eq(S.selected and S.selected.fullName,REXXAR,tag.."selected")
        eq(S.selectedId,W.record(REXXAR).id,tag.."under the saved id")
        eq(S.selected.membership,view=="all" and "friend" or "battlenet",tag.."its row")
        eq(W.names():gsub(REXXAR,"",1):find(REXXAR),nil,tag.."one row")
        check(S.live[S.selectedId]~=nil,tag.."live status")
        check(not S.savedOutside and not S.savedNotice:IsShown(),tag.."no notice")
        check(S.details:IsVisible() and not button:IsShown(),tag.."the card stays, the button is gone")

        W,S,button=open(view,{width=width})
        local before,offset,id=saved(W),S.offset,S.selectedId
        button:Click(); S.editor.controls.formCancel:Click()
        check(not S.editor.IsShown() and button:IsVisible() and S.details:IsVisible(),tag.."cancel keeps the card")
        eq(S.friendsView,view,tag.."cancel keeps the list")
        eq(S.selectedId,id,tag.."cancel keeps the selection")
        eq(S.offset,offset,tag.."cancel keeps the scroll")
        eq(saved(W),before,tag.."cancel saves nothing")
        button:Click(); check(S.editor.IsShown(),tag.."and the button still works")
    end
end

-- Not in the live list any more, or another name: WhoWho shows the new Friend.
do
    local W,S,button=open("battlenet")
    button:Click()
    table.remove(W.client.friends,2); W.events("BN_FRIEND_LIST_SIZE_CHANGED")
    eq(S.editor.controls.formName:GetText(),REXXAR,"logged off: the form stays")
    save(S)
    eq(S.friendsView,"whowho","logged off: WhoWho")
    eq(S.selected and S.selected.fullName,REXXAR,"logged off: selected")
    eq(exported(W,REXXAR).lastKnown.class.value,"HUNTER","logged off: class kept")

    W,S,button=open("battlenet")
    button:Click(); S.editor.controls.formName:SetText("Doran Vale"); save(S)
    eq(S.friendsView,"whowho","other name: WhoWho")
    eq(S.selected and S.selected.fullName,"Doran Vale","other name: selected")
    eq(exported(W,"Doran Vale").lastKnown,nil,"other name: nothing of the friend's")
end

-- A stale card does nothing.
do
    local W,S,button=open("battlenet")
    S.live[S.selected.id]=nil
    button:Click()
    check(not S.editor.IsShown(),"a friend who left opens nothing")
end

-- On the Personal Blacklist: the button stays and leads to that entry.
for _,view in ipairs({"battlenet","all"}) do
    local W=world()
    W.save(REXXAR,"blacklist")
    local S=W.open(view)
    W.select(REXXAR)
    check(S.addBattleNet:IsVisible(),view..": shown")
    S.addBattleNet:Click(); save(S)
    eq(S.editor.controls.formError:GetText(),"Already in Blacklist: "..REXXAR,view..": said")
    eq(S.editor.controls.formSave.label:GetText(),"Open existing",view..": offered")
    save(S)
    eq(S.section,"blacklist",view..": its page")
    eq(S.selected and S.selected.fullName,REXXAR,view..": the entry")
    eq(S.selected.membership,"blacklist",view..": still blacklisted")
end

-- Without a GUID only the name is saved; without a class the usual classless check runs.
do
    local W,S,button=open("battlenet",nil,{playerGuid=false})
    button:Click(); save(S)
    local entry=exported(W,REXXAR)
    check(entry and not entry.lastKnown,"no GUID: the name alone")
    eq(W.checks,1,"no GUID: the classless check")
    eq(S.friendsView,"battlenet","no GUID: matched by name")
    check(not button:IsShown(),"no GUID: button gone")

    W,S,button=open("battlenet",nil,{classFilename=false})
    button:Click(); save(S)
    local known=exported(W,REXXAR).lastKnown
    check(not known.class and known.level.value==47,"no class: level and GUID only")
    eq(W.checks,1,"no class: the classless check")
end

-- The faction is the session hint of a player menu add, never saved.
do
    local W,S,button=open("all",nil,{factionName="Horde"})
    button:Click(); save(S)
    eq(W.record(REXXAR).quickAddFaction,"Horde","faction hint")
    check(not dump(W.p.manual.store.export()):find("Horde",1,true),"faction not in the book")
end

-- The form's name takes the class color, as from a player menu; what is saved is the same without it.
do
    local function form(extra,strip)
        local W,S,button=open("battlenet",nil,extra)
        W.e.issecrettable=function() return false end
        W.e.C_ClassColor={GetClassColor=function() return {r=.67,g=.83,b=.45} end}
        local real=S.editor.OpenForPlayer
        S.editor.OpenForPlayer=function(section,name,evidence)
            if strip then evidence.observation=nil end
            return real(section,name,evidence)
        end
        button:Click()
        return W,S,S.editor.controls.formName.textColor
    end
    local W,S,color=form()
    local hunter,plain={W.p.NameColor(nil,nil,"HUNTER")},{W.p.NameColor()}
    check(dump(hunter)~=dump(plain),"the two colors differ")
    eq(dump(color),dump(hunter),"class color")
    save(S)
    local with=dump(exported(W,REXXAR))
    W,S=form(nil,true); save(S)
    eq(dump(exported(W,REXXAR)),with,"saved the same without the observation")
    W,S,color=form({classFilename=false})
    eq(dump(color),dump(plain),"no class: plain color")
end

-- A Blacklist entry under an old name with this friend's GUID (renamed player). The form's name check cannot see it:
-- Save refuses, as from the player menu, and the entry is untouched.
do
    local guid=K.friend(REXXAR).game.playerGuid
    local function renamed()
        local W=world()
        local A=W.p.manual
        assert(A.save(nil,"blacklist","Old Name","Ninja",nil,{"other"},nil,{quickAdd=true,name="Old Name",guid=guid,
            source="Player menu",store=A.store,region=A.region,
            direct={region=A.region,name="Old Name",guid=guid,source="Player menu",class="HUNTER",at=100}}))
        eq(exported(W,"Old Name").lastKnown.guid,guid,"the entry holds the GUID")
        return W
    end
    local function refused(W,S,tag)
        local before,entry=saved(W),dump(exported(W,"Old Name"))
        save(S)
        check(S.editor.IsShown(),tag..": the form stays")
        eq(S.editor.controls.formError:GetText(),"Record changed; no changes saved.",tag..": says so")
        eq(S.editor.controls.formSave.label:GetText(),"Save",tag..": no Open existing")
        eq(saved(W),before,tag..": nothing saved")
        eq(dump(exported(W,"Old Name")),entry,tag..": Blacklist entry intact")
        eq(exported(W,REXXAR),nil,tag..": no Friend")
    end
    for _,view in ipairs({"battlenet","all"}) do
        local W=renamed()
        local S=W.open(view)
        W.select(REXXAR)
        check(S.addBattleNet:IsVisible(),view..": button shown")
        S.addBattleNet:Click()
        refused(W,S,view)
    end

    local W=renamed()
    local e,tags=W.e,{}
    e.Menu={ModifyMenu=function(tag,callback) tags[tag]=callback end}
    e.UnitExists=function() return true end
    e.UnitIsPlayer=function() return true end
    e.GetUnitName=function(unit) return unit=="target" and REXXAR or "Current Character" end
    e.UnitGUID=function(unit) return unit=="target" and guid or "Player-1-ME" end
    e.UnitClass=function() return "Hunter","HUNTER" end
    e.UnitLevel=function() return 47 end
    e.UnitIsConnected=function() return true end
    W.p.manual.playerMenu.install()
    local add
    tags.MENU_UNIT_PLAYER(nil,{CreateButton=function(_,_,callback) add=add or callback end},{unit="target"})
    add()
    local S=W.p.Shell
    check(S.editor.IsShown(),"menu: the form opens")
    eq(S.editor.controls.formName:GetText(),REXXAR,"menu: same name")
    refused(W,S,"menu")
end

-- The button stays inside the card and under its content.
local function top(frame) return -frame.points[#frame.points][3] end
for _,language in ipairs({"enUS","frFR","deDE"}) do
    for _,window in ipairs({472,951,952,1131,1132,1260}) do
        local tag=language.." "..window..": "
        local W=world({language=language,width=window+24})
        local S=W.open("battlenet")
        W.select(REXXAR)
        local button,d=S.addBattleNet,S.detail
        check(button:IsVisible(),tag.."shown")
        local point,x,y=table.unpack(button.points[#button.points])
        check(point=="BOTTOMLEFT" and x==25 and y==24,tag.."at the bottom left")
        check(button:GetWidth()<=S.details:GetWidth()-50,tag.."fits the card")
        local start=S.details:GetHeight()-24-button:GetHeight()
        for _,value in ipairs({d.current,d.observation,d.attempt}) do
            check(value:IsShown() and top(value)+value:GetStringHeight()<=start,tag.."clear of the card's rows")
        end
        check(not S.savedNotice:IsShown() and not S.returnResults:IsShown() and not d.noteView:IsShown(),tag.."nothing else at the bottom")
    end
end

K.done("battlenet-add")
