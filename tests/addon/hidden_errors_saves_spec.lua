-- Simulated: what a failing save leaves behind today. The code inside the call throws; the caller keeps its result, raises
-- nothing, and the next action works. Covers the Who saves, the Guild Blacklist share and add, the logout flush,
-- the group recorder on leaving the world, the group store's helpers and the Blacklist export.
local root=arg[1] or "."
local K=dofile(root.."/tests/addon/hidden_errors_support.lua")()
local check,collect,thrower=K.check,K.collect,K.thrower
local H=dofile(root.."/tests/addon/harness.lua")

-- Who answers: one Who world (who_click_support), a Friend or Personal Blacklist entry and its answer.
do
    local W=dofile(root.."/tests/addon/who_click_support.lua")(root)
    local s,A=W.s,W.A
    collect(s)
    local sends=W.sends
    local function personal(name)
        assert(A.save(nil,"blacklist",name,"",nil,{"other"}))
        A.refresh()
        return W.item(name)
    end
    local function friend(name,guid)
        local saved=assert(A.save(nil,"friend",name,"",nil))
        if guid then assert(A.store.observe(saved.id,3,name,guid,"Target",100,nil,30)) end
        A.refresh()
        return W.item(name),saved
    end

    -- Personal class check: the save of the Who class throws; the class still shows for the session and is told as found.
    do
        W.tick(); W.target=nil
        local entry=personal("Kai Throwsave")
        local notes,fail={}, thrower("observe down")
        local real=A.observeWho
        A.observeWho=fail.fn
        local message=A.whoLookup.requestBlacklist(entry,function(_,text) notes[#notes+1]=text end,false,true)
        check(message=="Checking Who…" and W.filter,"the Personal check asks Who")
        W.answer("Kai Throwsave")
        A.observeWho=real
        check(fail.calls==1,"the save of the Who class ran and threw")
        check(notes[#notes]=="Class found through Who." and W.item("Kai Throwsave").blacklistWhoClass=="SHAMAN","the class shows for the session and is told as found")
        check(W.record("Kai Throwsave").whoSeen==nil,"nothing was saved")
        check(not W.filter and not A.whoLookup.running(entry.id),"the check is finished")
        -- Next: another entry's check saves its class.
        W.tick()
        local next_=personal("Lia Savesok")
        local nextNotes={}
        check(A.whoLookup.requestBlacklist(next_,function(_,text) nextNotes[#nextNotes+1]=text end,false,true)=="Checking Who…","the next check asks Who")
        W.answer("Lia Savesok")
        local saved=W.record("Lia Savesok")
        check(nextNotes[#nextNotes]=="Class found through Who." and saved.whoSeen and saved.whoSeen.class=="SHAMAN","the next check saves its class")
    end

    -- Friend check: the save of the Who class (no guid yet) throws; the result is still found and shown.
    do
        W.tick(); W.target=nil
        local entry,saved=friend("Mira Friendly")
        local fail=thrower("observe who down")
        local real=A.observeWho
        A.observeWho=fail.fn
        A.checkFriend(entry)
        check(W.filter and A.whoLookup.running(saved.id),"the Friend check asks Who")
        W.answer("Mira Friendly")
        A.observeWho=real
        local attempt=A.targetCheck.attempts[saved.id]
        check(fail.calls==1,"the save of the Who class ran and threw")
        check(attempt.message=="Exact Who result found." and attempt.observed==true,"the check still reports an exact result")
        check(W.item("Mira Friendly").class=="SHAMAN","the class shows")
        check(A.store.get(saved.id).whoSeen==nil,"nothing was saved")
        W.tick()
        local entry2,saved2=friend("Noa Friendly")
        A.checkFriend(entry2)
        W.answer("Noa Friendly")
        check(A.store.get(saved2.id).whoSeen and A.store.get(saved2.id).whoSeen.class=="SHAMAN","the next check saves its class")
    end

    -- Friend check with a known guid: the guid-bound save throws after the Who note was saved.
    do
        W.tick(); W.target=nil
        local entry,saved=friend("Oda Guided","Player-1-0000AAA1")
        local fail=thrower("observe down")
        local real=A.observe
        A.observe=fail.fn
        A.checkFriend(entry)
        W.answer("Oda Guided")
        A.observe=real
        local attempt=A.targetCheck.attempts[saved.id]
        check(fail.calls>=1,"the guid-bound save ran and threw")
        check(attempt.message=="Exact Who result found." and attempt.observed==true,"the check still reports an exact result")
        check(A.store.get(saved.id).whoSeen and A.store.get(saved.id).whoSeen.class=="SHAMAN","the Who note was saved")
        W.tick()
        local entry2,saved2=friend("Pia Guided","Player-1-0000AAA2")
        A.checkFriend(entry2)
        W.answer("Pia Guided")
        check(A.store.get(saved2.id).whoSeen and A.store.get(saved2.id).whoSeen.class=="SHAMAN","the next check saves")
    end

    -- A request that fails before the send, then a cleanup that fails too: the first error reaches the caller, nothing stays pending.
    do
        W.tick(); W.target=nil
        local entry,saved=friend("Quin Cleanup")
        local gets,armed=thrower("store down"),false
        local refresh=thrower("refresh down")
        local realGet,realRefresh=A.store.get,A.refresh
        local store=A.store
        store.get=function(...)
            if W.filter then armed=true; return gets.fn() end
            return realGet(...)
        end
        A.refresh=function(...)
            if armed then return refresh.fn() end
            return realRefresh(...)
        end
        local ok,err=pcall(A.checkFriend,entry)
        store.get,A.refresh=realGet,realRefresh
        check(gets.calls==1 and refresh.calls>=1,"the request and its cleanup both ran and threw")
        check(not ok and err=="store down","the caller gets the request's error")
        check(not W.filter and not A.whoLookup.running(saved.id),"the request is no longer pending")
        check(A.targetCheck.attempts[saved.id].message=="Who check unavailable.","the attempt says so")
        local before=#sends
        W.tick()
        A.checkFriend(entry)
        check(#sends==before+1 and W.filter,"the next check sends its Who")
        W.rows={}
        assert(W.chat("0 players total")); W.flush()
    end
end

-- Guild Blacklist share and add: the backend throws; the caller keeps its fallback.
do
    local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho")
    collect(s)
    local A,G=p.manual,p.GuildBlacklistActions
    local entries={}
    A.region=3
    A.nativeRead={read=function() return 3 end}
    A.store={get=function(id) return entries[id] end,find=function(_,name) for _,r in pairs(entries) do if r.fullName==name then return r end end end}
    A.save=function(_,_,name)
        entries.p1={id="p1",region=3,fullName=name,guid="g",membership="blacklist"}
        return entries.p1
    end
    local share,add=thrower("share down"),thrower("add down")
    local mode={}
    p.GuildBlacklist={
        context=function() return "tok","ready","read:g" end,
        share=function(...) if mode.share then return share.fn(...) end return "shared" end,
        add=function(...) if mode.add then return add.fn(...) end return "shared" end,
    }
    local record={id="p1",region=3,fullName="Rae Shared",guid="g",membership="blacklist"}
    entries.p1=record
    mode.share=true
    check(G.share(record,"read:g",{})=="unavailable" and share.calls==1,"a throwing share answers unavailable")
    mode.share=false
    check(G.share(record,"read:g",{})=="shared","the next share works")

    local function save(alsoPersonal,name)
        return G.save(name,{"fraud"},"note","read:g",alsoPersonal,"note",nil,function() return true end)
    end
    mode.add=true
    local ok,issue=save(false,"Sol Added")
    check(ok==nil and issue=="Guild Blacklist is unavailable." and add.calls==1,"a throwing add answers unavailable")
    entries.p1=nil
    ok,issue=save(true,"Tia Added")
    check(ok==nil and issue=="Saved to your Blacklist. Guild sharing unavailable." and add.calls==2,"a throwing add after the personal save says so")
    check(entries.p1 and entries.p1.fullName=="Tia Added","the personal entry stays saved")
    mode.add=false
    entries.p1=nil
    check(save(true,"Uri Added")==true,"the next save works")
end

-- Logout flush: a throwing save of the online times raises nothing; the next flush saves them.
do
    local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho")
    collect(s)
    local A=p.manual
    local saved=assert(A.save(nil,"friend","Vik Online","",nil))
    assert(A.store.observe(saved.id,3,"Vik Online","Player-1-0000BBB1","Target",90,nil,30))
    A.noteOnline(saved.id,3,"Vik Online","Player-1-0000BBB1",95)
    local fail=thrower("export down")
    local store=A.store
    local real=store.export
    store.export=fail.fn
    check(pcall(s.event,s,"PLAYER_LOGOUT"),"a throwing flush is not raised out of the logout event")
    store.export=real
    check(fail.calls==1,"the flush ran and threw")
    local lastKnown=A.store.get(saved.id).lastKnown
    check(not lastKnown.onlineAt,"nothing was saved")
    s:event("PLAYER_LOGOUT")
    check(A.store.get(saved.id).lastKnown.onlineAt==95 and e.WhowhoAddressBookDB~=nil,"the next flush saves the online time")
end

-- Group recorder: leaving the world with a throwing stamp raises nothing; the next leave stamps the group.
do
    local R=dofile(root.."/tests/addon/group_recorder_support.lua")(root)
    local r=R.boot()
    collect(r.s)
    r.party({R.member(1),R.member(2)})
    r.settle()
    local fail=thrower("touch down")
    local store=r.store()
    local real=store.touchGroup
    store.touchGroup=fail.fn
    local start=r.groups()[1].endAt
    r.config.time=r.config.time+90
    check(pcall(r.s.event,r.s,"PLAYER_LEAVING_WORLD"),"a throwing stamp is not raised out of the event")
    store.touchGroup=real
    check(fail.calls==1 and r.groups()[1].endAt==start and r.groups()[1].open==true,"the group stays open and unstamped")
    r.s:event("PLAYER_LEAVING_WORLD")
    check(r.groups()[1].endAt==r.config.time,"the next leave stamps the group")
    -- The recorder keeps recording after it.
    r.party({R.member(1),R.member(2),R.member(3)})
    r.settle()
    check(#r.groups()[1].members==3,"the group still records new members")
end

-- Group store: a throwing Friend predicate keeps the row, a throwing clock does not stop the open.
do
    local p=H.fresh(root,nil,nil,{region=3,time=100})
    local Store=p.GroupStore
    local DAY=86400
    local now=100*DAY
    local isFriend=thrower("friend down")
    local saved,store=Store.open({version=1,regions={[3]={players={a={name="Ann Test",lastAt=1}},groups={}}}},{isFriend=isFriend.fn,now=function() return now end})
    check(isFriend.calls>=1 and saved.regions[3].players.a~=nil,"a throwing predicate keeps the old row on open")
    check(store.noteMember(3,{guid="b",name="Bo Test"},now,"2026-12-01")==true and saved.regions[3].players.b~=nil,"the next write saves")
    local calls=isFriend.calls
    check(store.clear(3)==true and saved.regions[3].players.a~=nil and isFriend.calls>calls,"clear keeps the rows too")

    local clock=thrower("clock down")
    local saved2,store2=Store.open({version=1,regions={[3]={players={a={name="Ann Test",lastAt=1}},groups={}}}},{now=clock.fn})
    check(clock.calls==1 and store2~=nil and saved2.regions[3].players.a~=nil,"a throwing clock does not stop the open and trims nothing")
    check(store2.noteMember(3,{guid="b",name="Bo Test"},now,"2026-12-01")==true,"the next write saves")
end

-- Blacklist export: a throwing store export answers invalid_data; the next encode works.
do
    local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho")
    collect(s)
    local BT,store=p.BlacklistTransfer,p.manual.store
    assert(store.add({membership="blacklist",identityState="resolved",region=3,fullName="Wen Exported",reasonIds={"other"}},100))
    local fail=thrower("export down")
    local real=store.export
    store.export=fail.fn
    local text,reason=BT.encode(store,3,true)
    store.export=real
    check(fail.calls==1 and text==nil and reason=="invalid_data","a throwing export answers invalid_data")
    local good,count=BT.encode(store,3,true)
    check(good and count==1,"the next export works")
end

K.finish("hidden-errors-saves")
