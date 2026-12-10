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

-- A Personal entry with a GUID-checked class: the add sends it, a new row and a peer (current or older) get it.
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
    check(a.g.add(name,{"spam"},nil,scope,nil,own.id)=="shared","the add succeeds")
    b:advance(5)
    check(rows(a)[name].class=="MAGE" and rows(peer)[name].class=="MAGE" and rows(old)[name].class=="MAGE",
        "a GUID-checked Personal class reaches the guild row, current and older peers alike")
    local packets=sent(b,a,from,"^E|")
    check(#packets==1 and packets[1]:match("^E|3:101|MAGE,%d+,"..name.."$"),"the wire row is the plain class,rev,name item")
    check(a.g.add(name,{"spam"},nil,scope,nil,own.id)=="unchanged","the same class again is unchanged")
end

-- No Personal id, an entry for another name, or no class: no class is sent.
do
    local b=bus()
    local a=b:client("Quiet Author")
    local peer=b:client("Quiet Receiver")
    b:advance(5)
    local scope=a.g.context()
    local own=add(a,"Mage Other","MAGE")
    check(a.g.add("Guild Only",{"spam"},nil,scope)=="shared" and not rows(a)["Guild Only"].class,"a Guild-only add sends no class")
    check(a.g.add("Wrong Entry",{"spam"},nil,scope,nil,own.id)=="shared" and not rows(a)["Wrong Entry"].class,
        "another name's Personal entry gives no class")
    local classless=add(a,"Classless Both")
    check(a.g.add("Classless Both",{"spam"},nil,scope,nil,classless.id)=="shared" and not rows(a)["Classless Both"].class,
        "an entry with no class sends none")
    local who=add(a,"Whoseen Both")
    check(a.a.store.observeWho(who.id,3,"Whoseen Both",a.e.GetServerTime(),"SHAMAN",41),"fixture: a Who class on the entry")
    check(a.a.store.get(who.id).whoSeen.class=="SHAMAN" and not a.a.store.get(who.id).lastKnown,"fixture: Who class only")
    check(a.g.add("Whoseen Both",{"spam"},nil,scope,nil,who.id)=="shared" and not rows(a)["Whoseen Both"].class,
        "a Who class is never sent")
    check(a.g.add("Bogus Id",{"spam"},nil,scope,nil,"nope")=="shared" and not rows(a)["Bogus Id"].class,
        "an unreadable id gives no class")
    b:advance(5)
    check(not rows(peer)["Whoseen Both"].class and not rows(peer)["Guild Only"].class,"peers got classless rows")
end

-- An existing row: a class fills a classless one; a different one is newer evidence; none leaves it.
do
    local b=bus()
    local a=b:client("Row Author")
    local peer=b:client("Row Receiver")
    b:advance(5)
    local scope=a.g.context()
    check(a.g.add("Row Mage",{"spam"},nil,scope)=="shared" and not rows(a)["Row Mage"].class,"fixture: a classless guild row")
    local mage=add(a,"Row Mage","MAGE")
    check(a.g.add("Row Mage",{"spam"},nil,scope,nil,mage.id)=="shared" and rows(a)["Row Mage"].class=="MAGE",
        "an add with a class fills a classless row")
    b:advance(1)
    check(a.a.store.observeBlacklist(mage.id,{region=3,name="Row Mage",guid="private-guid",source="Target",
        class="DRUID",at=a.e.GetServerTime()}),"fixture: the Personal entry reads another class later")
    check(a.g.add("Row Mage",{"spam"},nil,scope,nil,mage.id)=="shared" and rows(a)["Row Mage"].class=="DRUID",
        "a changed Personal class is newer evidence, as on a Personal-page share")
    check(a.g.add("Row Mage",{"fraud"},nil,scope)=="shared" and rows(a)["Row Mage"].class=="DRUID",
        "an add with no Personal entry leaves a row's class untouched")
    b:advance(5)
    check(rows(peer)["Row Mage"].class=="DRUID","the peer holds the newer class")
end

check(T.H.forbiddenCalls==0,"the fake bus never invokes real native actions")
print(string.format("RESULT guild-class-share %d passed",T.count()))
