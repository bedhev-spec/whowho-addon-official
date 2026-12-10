-- Simulated Forever transport and widgets only; real client behaviour needs in-game checks.
-- R5/D1 B: a Guild add that carries a Personal entry shares only that entry's GUID-checked class, never a Who class;
-- the wire row is the one a Personal-page share already sends.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
local check,bus,add,rows,event=T.check,T.bus,T.add,T.rows,T.event

local function sent(b, c, from, pattern)
    local found={}
    for index=from+1,#b.packets do
        local packet=b.packets[index]
        if packet.client==c and packet.message:match(pattern) then found[#found+1]=packet.message end
    end
    return found
end

-- A Personal Blacklist entry of the name with a GUID-checked class: the add sends it, a new row and a peer (current or older) get it.
do
    local b=bus()
    local a=b:client("Add Author")
    local peer=b:client("Add Receiver")
    local old=b:client("Older Receiver",{legacy=true})
    b:advance(5)
    local scope=a.g.context()
    local name="Mage Both"
    local own=add(a,name,"MAGE")
    local from=#b.packets
    check(a.g.add(name,{"spam"},nil,scope)=="shared","the add succeeds")
    b:advance(5)
    check(rows(a)[name].class=="MAGE" and rows(peer)[name].class=="MAGE" and rows(old)[name].class=="MAGE",
        "a GUID-checked Personal class reaches the guild row, current and older peers alike")
    local packets=sent(b,a,from,"^E|")
    check(#packets==1 and packets[1]:match("^E|3:101|MAGE,%d+,"..name.."$"),"the wire row is the plain class,rev,name item")
    check(a.g.add(name,{"spam"},nil,scope)=="unchanged","the same class again is unchanged")
end

-- No Personal entry for the name, a Friend, or no GUID-checked class: no class is sent.
do
    local b=bus()
    local a=b:client("Quiet Author")
    local peer=b:client("Quiet Receiver")
    b:advance(5)
    local scope=a.g.context()
    local own=add(a,"Mage Other","MAGE")
    check(a.g.add("Guild Only",{"spam"},nil,scope)=="shared" and not rows(a)["Guild Only"].class,"a Guild-only add sends no class")
    check(a.g.add("Wrong Entry",{"spam"},nil,scope)=="shared" and not rows(a)["Wrong Entry"].class,
        "another name's Personal entry gives no class")
    local friend=assert(a.a.save(nil,"friend","Friend Mage","",nil,nil,false,{store=a.a.store,region=3,name="Friend Mage",
        guid="friend-guid",class="MAGE",faction="Alliance",source="Target",at=math.floor(a.e.GetServerTime())}))
    check(a.a.store.get(friend.id).lastKnown and a.a.store.get(friend.id).lastKnown.class,"fixture: a Friend with a class")
    check(a.g.add("Friend Mage",{"spam"},nil,scope)=="shared" and not rows(a)["Friend Mage"].class,
        "a Friend entry is not a Personal Blacklist entry")
    local classless=add(a,"Classless Both")
    check(a.g.add("Classless Both",{"spam"},nil,scope)=="shared" and not rows(a)["Classless Both"].class,
        "an entry with no class sends none")
    local who=add(a,"Whoseen Both")
    check(a.a.store.observeWho(who.id,3,"Whoseen Both",a.e.GetServerTime(),"SHAMAN",41),"fixture: a Who class on the entry")
    check(a.a.store.get(who.id).whoSeen.class=="SHAMAN" and not a.a.store.get(who.id).lastKnown,"fixture: Who class only")
    check(a.g.add("Whoseen Both",{"spam"},nil,scope)=="shared" and not rows(a)["Whoseen Both"].class,
        "a Who class is never sent")
    b:advance(5)
    check(not rows(peer)["Whoseen Both"].class and not rows(peer)["Guild Only"].class,"peers got classless rows")
end

-- An existing row: a class fills a classless one; a different one replaces it when the read is newer than the row; none leaves it.
do
    local b=bus()
    local a=b:client("Row Author")
    local peer=b:client("Row Receiver")
    b:advance(5)
    local scope=a.g.context()
    check(a.g.add("Row Mage",{"spam"},nil,scope)=="shared" and not rows(a)["Row Mage"].class,"fixture: a classless guild row")
    local mage=add(a,"Row Mage","MAGE")
    check(a.g.add("Row Mage",{"spam"},nil,scope)=="shared" and rows(a)["Row Mage"].class=="MAGE",
        "an add with a class fills a classless row")
    b:advance(1)
    check(a.a.store.observeBlacklist(mage.id,{region=3,name="Row Mage",guid="private-guid",source="Target",
        class="DRUID",at=a.e.GetServerTime()}),"fixture: the Personal entry reads another class later")
    check(a.g.add("Row Mage",{"spam"},nil,scope)=="shared" and rows(a)["Row Mage"].class=="DRUID",
        "a Personal class read after the row was set replaces it, as on a Personal-page share")
    event(a,"E|3:101|PRIEST,12800,Row Peer")
    add(a,"Row Peer")
    check(rows(a)["Row Peer"].class=="PRIEST" and a.g.add("Row Peer",{"spam"},nil,scope)=="shared"
        and rows(a)["Row Peer"].class=="PRIEST","a classless Personal entry leaves a peer's class on the row")
    b:advance(5)
    check(rows(peer)["Row Mage"].class=="DRUID","the peer holds the newer class")
end

-- A different class already on the row: your read replaces it only when it is newer than the row's class (D-3 c).
do
    local b=bus()
    local a=b:client("Age Author")
    b:advance(5)
    local scope=a.g.context()
    local now=math.floor(a.e.GetServerTime())
    -- A guildmate's class set after your read: it stays, on an add and on a share.
    local fresh=add(a,"Row Fresh","MAGE")
    event(a,("E|3:101|PRIEST,%d,Row Fresh"):format((now+2)*128))
    check(rows(a)["Row Fresh"].class=="PRIEST","fixture: the row holds a newer class")
    a.g.add("Row Fresh",{"spam"},nil,scope)
    check(rows(a)["Row Fresh"].class=="PRIEST","an older read does not replace the guildmate's newer class on an add")
    a.g.share(fresh,scope,nil)
    check(rows(a)["Row Fresh"].class=="PRIEST","nor on a share")
end

-- A guildmate's class set in the same tick as your read: not older, so it stays.
do
    local b=bus()
    local a=b:client("Tie Author")
    b:advance(5)
    local scope=a.g.context()
    local now=math.floor(a.e.GetServerTime())
    add(a,"Row Tied","MAGE")
    event(a,("E|3:101|PRIEST,%d,Row Tied"):format(now*128))
    a.g.add("Row Tied",{"spam"},nil,scope)
    check(rows(a)["Row Tied"].class=="PRIEST","a read at the row's own tick does not replace its class")
end

-- A guildmate's class set before your read: your read replaces it.
do
    local b=bus()
    local a=b:client("Stale Author")
    local peer=b:client("Stale Receiver")
    b:advance(5)
    local scope=a.g.context()
    local now=math.floor(a.e.GetServerTime())
    add(a,"Row Stale","MAGE")
    event(a,("E|3:101|PRIEST,%d,Row Stale"):format((now-40)*128))
    check(rows(a)["Row Stale"].class=="PRIEST","fixture: the row holds an older class")
    check(a.g.add("Row Stale",{"spam"},nil,scope)=="shared" and rows(a)["Row Stale"].class=="MAGE","a newer read replaces the older class")
    b:advance(5)
    check(rows(peer)["Row Stale"].class=="MAGE","the peer holds the newer read")
end

-- A class time that is not a whole second, or is zero, never replaces another class (fail-safe) but still fills a classless row.
for _,odd in ipairs({{"fractional",0.5},{"zero",false}}) do
    local b=bus()
    local a=b:client("Odd Author")
    b:advance(5)
    local scope=a.g.context()
    local now=math.floor(a.e.GetServerTime())
    local at=odd[2] and now+odd[2] or 0
    local record=add(a,"Odd Mage")
    check(a.a.store.observeBlacklist(record.id,{region=3,name="Odd Mage",guid="private-guid",source="Target",class="DRUID",at=at}),
        "fixture: a "..odd[1].." class time")
    event(a,("E|3:101|PRIEST,%d,Odd Mage"):format((now-40)*128))
    a.g.add("Odd Mage",{"spam"},nil,scope)
    check(rows(a)["Odd Mage"].class=="PRIEST","a "..odd[1].." class time never replaces another class")
    a.g.add("Odd Fill",{"spam"},nil,scope)
    check(rows(a)["Odd Fill"] and not rows(a)["Odd Fill"].class,"fixture: a classless row")
    local fill=add(a,"Odd Fill")
    check(a.a.store.observeBlacklist(fill.id,{region=3,name="Odd Fill",guid="fill-guid",source="Target",class="DRUID",at=at}),
        "fixture: a "..odd[1].." class time on a classless row")
    a.g.add("Odd Fill",{"spam"},nil,scope)
    check(rows(a)["Odd Fill"].class=="DRUID","a "..odd[1].." class time still fills a classless row")
end

-- A guildmate's rename of the row keeps its class revision, so a newer read still replaces the class.
do
    local b=bus()
    local a=b:client("Rename Author")
    b:advance(5)
    local scope=a.g.context()
    local now=math.floor(a.e.GetServerTime())
    add(a,"Row Renamed","MAGE")
    event(a,("E|3:101|PRIEST,%d,Row Renamed"):format((now-40)*128))
    event(a,("E|3:101|PRIEST,%d,ROW RENAMED"):format((now-40)*128))
    a.g.add("Row Renamed",{"spam"},nil,scope)
    local class
    for _,row in ipairs(a.g.list()) do if row.name:lower()=="row renamed" then class=row.class end end
    check(class=="MAGE","a rename edit after the read does not stop the newer class replacing the guild's")
end

-- Same value re-read: the class time stays that of the first save, so a guildmate's later class on the row keeps winning.
do
    local b=bus()
    local a=b:client("Same Author")
    b:advance(5)
    local scope=a.g.context()
    local now=math.floor(a.e.GetServerTime())
    local record=add(a,"Row Same","MAGE")
    b:advance(5)
    event(a,("E|3:101|PRIEST,%d,Row Same"):format((now+3)*128))
    check(not a.a.store.observeBlacklist(record.id,{region=3,name="Row Same",guid="private-guid",source="Target",class="MAGE",
        at=a.e.GetServerTime()}),"fixture: the same class read again changes nothing")
    a.g.add("Row Same",{"spam"},nil,scope)
    check(rows(a)["Row Same"].class=="PRIEST","a same-value re-read keeps its old class time (known limit)")
end

-- The same on a Personal-page share: a newer read replaces the row's older class.
do
    local b=bus()
    local a=b:client("Share Author")
    b:advance(5)
    local scope=a.g.context()
    local now=math.floor(a.e.GetServerTime())
    local record=add(a,"Row Shared","MAGE")
    event(a,("E|3:101|PRIEST,%d,Row Shared"):format((now-40)*128))
    check(rows(a)["Row Shared"].class=="PRIEST","fixture: the row holds an older class")
    check(a.g.share(record,scope,nil)=="shared" and rows(a)["Row Shared"].class=="MAGE","a share of a newer read replaces it")
end

-- A share of a Personal record saved in another region than the guild's is refused and pushes nothing.
do
    local b=bus()
    local a=b:client("Region Author")
    b:advance(5)
    local record=add(a,"Region Mage","MAGE")
    a.region=5
    a.s:event("PLAYER_ENTERING_WORLD",false,false)
    b:advance(5)
    local scope=a.g.context()
    local before=#b.packets
    check(scope and record.region==3 and T.share(a,record,scope)=="invalid_record","a record of another region is refused")
    b:advance(5)
    check(not rows(a)["Region Mage"] and #b.packets==before,"and nothing was queued or pushed")
end

-- The real window, G.save, G.add and verifiedClass together: the pushed row carries the Personal entry's class.
do
    local b=bus()
    local a=b:client("Click Author")
    local peer=b:client("Click Receiver")
    b:advance(5)
    add(a,"Click Reused","MAGE")
    local evidence={store=a.a.store,region=3,name="Click Unticked",guid="unticked-guid",class="MAGE",faction="Alliance",
        source="Target",at=math.floor(a.e.GetServerTime())}
    local kept=assert(a.a.save(nil,"blacklist","Click Unticked","private note",nil,{"fraud"},false,evidence))
    add(a,"Click Classless")
    add(a,"Click Ticked")
    local e=a.e
    -- What a Who check needs beyond the bus: the Who API, a chat filter and a timer; the target is absent.
    local whos=0
    e.C_FriendList={SendWho=function() whos=whos+1 end,GetNumWhoResults=function() return 0,0 end,GetWhoInfo=function() end}
    e.Enum={SocialWhoOrigin={Chat=2},GameRule={IngameWhoListDisabled=5}}
    e.C_GameRules={IsGameRuleActive=function() return false end}
    e.C_NameUtil={ReplaceSurnameSeparatorWithLinkSeparator=function(name) return (name:gsub(" ","-")) end}
    e.WHO_NUM_RESULTS="%d players total"; e.WHO_TAG_EXACT="x-"
    e.UnitFactionGroup=function() return "Alliance" end
    e.InCombatLockdown=function() return false end
    e.UnitExists=function(unit) return unit=="player" end
    e.ChatFrameUtil={AddMessageEventFilter=function() end,RemoveMessageEventFilter=function() end}
    e.hooksecurefunc=function(api,key,callback)
        local original=api[key]
        api[key]=function(...) original(...); callback(...) end
    end
    local after=e.C_Timer.After
    e.C_Timer={After=after,NewTimer=function(_,callback) return {callback=callback,Cancel=function() end} end}
    check(a.a.whoLookup.install(true),"fixture: the Who monitor installs on the stubbed API")
    a.p.Toggle()
    local S=a.p.Shell
    local form=S.editor.controls
    local function click(name, personal)
        S.nav.guildBlacklist:Click(); S.addButton:Click()
        form.formName:SetText(name); form.reasonOptions.other:Click()
        if personal then form.guildShare:Click() end
        form.formSave:Click()
        check(not form.form:IsShown() and rows(a)[name],"fixture: the guild add ran for "..name)
        b:advance(5)
    end
    click("Click Reused",true)
    check(whos==0,"ticked, classed entry: no Who sent")
    check(rows(a)["Click Reused"].class=="MAGE" and rows(peer)["Click Reused"].class=="MAGE",
        "ticked, reused entry: the click shares its class")
    local before=a.a.store.get(kept.id)
    click("Click Unticked",false)
    check(whos==0,"unticked, classed entry: no lookup, no Who sent")
    local after=a.a.store.get(kept.id)
    local row=rows(a)["Click Unticked"]
    check(row.class=="MAGE" and rows(peer)["Click Unticked"].class=="MAGE","unticked: the existing entry's class is shared")
    check(after.updatedAt==before.updatedAt and after.note==before.note and after.lastKnown.class.at==before.lastKnown.class.at,
        "unticked: the Personal entry is not touched")
    check(not row.note and table.concat(row.reasonIds,",")=="other","unticked: its note and reasons are not shared")
    click("Click Nobody",false)
    check(not rows(a)["Click Nobody"].class and not a.a.store.find(3,"Click Nobody"),"unticked, no entry: no class, none created")
    click("Click Classless",false)
    check(not rows(a)["Click Classless"].class and whos==0,"unticked, classless entry: no class, no lookup, no Who sent")
    click("Click Ticked",true)
    check(whos==1,"ticked, classless entry: one Who sent in the click")
    check(not rows(a)["Click Ticked"].class,"and the Who answer is not shared")
end

check(T.H.forbiddenCalls==0,"the fake bus never invokes real native actions")
print(string.format("RESULT guild-class-share %d passed",T.count()))
