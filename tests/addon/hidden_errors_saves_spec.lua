-- Simulated: what a failing save leaves behind today. The code inside the call throws; the caller keeps its result, raises
-- nothing, and the next action works. Covers the Who saves, the Guild Blacklist share and add, the logout flush,
-- the group recorder on leaving the world, the group store's helpers and the Blacklist export.
local root=arg[1] or "."
local K=dofile(root.."/tests/addon/hidden_errors_support.lua")()
local check,collect,thrower=K.check,K.collect,K.thrower
local H=dofile(root.."/tests/addon/harness.lua")
-- The error handler heard text n times (any number from 1 when n is nil), and nothing else; the list is emptied.
local function heard(reports,text,n,msg)
    local all=#reports>=1 and (n==nil or #reports==n)
    for _,err in ipairs(reports) do all=all and err==text end
    check(all,msg or ("the error is reported: "..text.." ("..#reports..")"))
    for i=#reports,1,-1 do reports[i]=nil end
end

-- Who answers: one Who world (who_click_support), a Friend or Personal Blacklist entry and its answer.
do
    local W=dofile(root.."/tests/addon/who_click_support.lua")(root)
    local s,A=W.s,W.A
    local reports=collect(s)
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

    -- Personal class check: the save of the Who class throws; the class still shows for the session and is told as not saved.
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
        check(notes[#notes]=="Class found, but not saved." and W.item("Kai Throwsave").blacklistWhoClass=="SHAMAN","the class shows for the session and is told as not saved")
        check(W.record("Kai Throwsave").whoSeen==nil,"nothing was saved")
        heard(reports,"observe down",1)
        check(not W.filter and not A.whoLookup.running(entry.id),"the check is finished")
        -- Next: another entry's check saves its class.
        W.tick()
        local next_=personal("Lia Savesok")
        local nextNotes={}
        check(A.whoLookup.requestBlacklist(next_,function(_,text) nextNotes[#nextNotes+1]=text end,false,true)=="Checking Who…","the next check asks Who")
        W.answer("Lia Savesok")
        local saved=W.record("Lia Savesok")
        check(nextNotes[#nextNotes]=="Class found through Who." and saved.whoSeen and saved.whoSeen.class=="SHAMAN","the next check saves its class")
        -- The session class holds the Check class button back until its report ends (300 s); then a second check saves.
        check(not A.whoLookup.canCheckBlacklist(W.item("Kai Throwsave")),"while the session class shows, Check class is not offered")
        W.config.time=W.config.time+301
        A.refresh()
        local again=W.item("Kai Throwsave")
        check(again.blacklistWhoClass==nil and A.whoLookup.canCheckBlacklist(again),"after the report ends, Check class is offered again")
        local againNotes={}
        check(A.whoLookup.requestBlacklist(again,function(_,text) againNotes[#againNotes+1]=text end)=="Checking Who…","the second check asks Who")
        W.answer("Kai Throwsave")
        check(againNotes[#againNotes]=="Class found through Who." and W.record("Kai Throwsave").whoSeen and W.record("Kai Throwsave").whoSeen.class=="SHAMAN","the second check saves the class")
        check(#reports==0,"fixture: nothing else was reported")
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
        heard(reports,"observe who down",1)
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
        local fail=thrower("observe guid down")
        local real=A.observe
        A.observe=fail.fn
        A.checkFriend(entry)
        W.answer("Oda Guided")
        A.observe=real
        local attempt=A.targetCheck.attempts[saved.id]
        check(fail.calls>=1,"the guid-bound save ran and threw")
        check(attempt.message=="Exact Who result found." and attempt.observed==true,"the check still reports an exact result")
        heard(reports,"observe guid down",fail.calls)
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
        heard(reports,"refresh down",1,"the cleanup's own error is reported once; the first error went to the caller")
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

-- The notice of a Personal class check by what the record holds after the save: the Who class kept (saved, unchanged, or a
-- refusal behind the same class) is "found"; anything else is "not saved". The real save runs; a stub stands only for a refusal
-- or a throw that cannot be reached otherwise. French as written.
do
    local W=dofile(root.."/tests/addon/who_click_support.lua")(root)
    local A=W.A
    local reports=collect(W.s)
    -- saved: what whoSeen holds before the answer ({class=,level=,after=seconds past the answer's time}); stub: replaces observeWho.
    local function check_(name,saved,stub)
        W.tick(); W.target=nil
        assert(A.save(nil,"blacklist",name,"",nil,{"other"}))
        A.refresh()
        local entry=W.item(name)
        if saved then assert(A.store.observeWho(entry.id,3,name,W.config.time+(saved.after or 0),saved.class,saved.level)) end
        local notes={}
        local real=A.observeWho
        if stub then A.observeWho=stub end
        A.whoLookup.requestBlacklist(entry,function(_,text) notes[#notes+1]=text end,false,true)
        W.answer(name)
        A.observeWho=real
        return notes[#notes]
    end
    local FOUND,LOST="Class found through Who.","Class found, but not saved."
    check(check_("Una Saved")==FOUND,"saved: found")
    check(check_("Vao Unchanged",{class="SHAMAN",level=41})==FOUND,"the same class, level and time already saved: found")
    check(check_("Xia Stale",{class="SHAMAN",level=41,after=100})==FOUND,"a later save of the same class refuses the older answer: found")
    check(check_("Yul Other",{class="MAGE",level=41,after=100})==LOST,"a later save of another class refuses the answer: not saved")
    check(check_("Zed Refused",nil,function() return false end)==LOST,"a refusal with nothing saved: not saved")
    check(check_("Ana Silent",nil,function() end)==LOST,"no answer and nothing saved: not saved")
    check(#reports==0,"none of these is an error")
    local q,_,e=H.fresh(root,nil,nil,{region=3,time=100})
    e.GetLocale=function() return "frFR" end
    q.InitLanguage()
    check(q.L(LOST)=="Classe trouvée, mais non enregistrée.","the French text")
end

-- The footer through the real window: a Who class that could not be saved shows as a warning, in English and in French.
do
    local W=dofile(root.."/tests/addon/who_click_support.lua")(root)
    local p,S,A,form=W.p,W.S,W.A,W.form
    collect(W.s)
    local function addAndAnswer(name)
        W.tick(); W.target=nil
        S.SetSection("blacklist"); S.addButton:Click()
        form.formName:SetText(name); form.reasonOptions.other:Click(); form.formSave:Click()
        W.answer(name)
    end
    local real=A.observeWho
    A.observeWho=function() error("save down",0) end
    addAndAnswer("Bo Footer")
    check(S.footer:GetText()=="Class found, but not saved." and S.footer.textColor[1]==p.colors.warning[1]
        and S.footer.textColor[2]==p.colors.warning[2],"a failed save shows the notice in the warning color: "..tostring(S.footer:GetText()))
    W.e.GetLocale=function() return "frFR" end
    p.InitLanguage()
    addAndAnswer("Cy Footer")
    check(S.footer:GetText()=="Classe trouvée, mais non enregistrée." and S.footer.textColor[1]==p.colors.warning[1],"in French too: "..tostring(S.footer:GetText()))
    A.observeWho=real
    addAndAnswer("Di Footer")
    check(S.footer:GetText()=="Classe trouvée via Who." and S.footer.textColor[1]==p.colors.muted[1],"a kept class stays a muted progress notice")
end

-- Guild Blacklist share and add: the backend throws; the caller keeps its fallback.
do
    local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho")
    local reports=collect(s)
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
    heard(reports,"share down",1)
    mode.share=false
    check(G.share(record,"read:g",{})=="shared","the next share works")

    local function save(alsoPersonal,name)
        return G.save(name,{"fraud"},"note","read:g",alsoPersonal,"note",nil,function() return true end)
    end
    mode.add=true
    local ok,issue=save(false,"Sol Added")
    check(ok==nil and issue=="Guild Blacklist is unavailable." and add.calls==1,"a throwing add answers unavailable")
    heard(reports,"add down",1)
    entries.p1=nil
    ok,issue=save(true,"Tia Added")
    check(ok==nil and issue=="Saved to your Blacklist. Guild sharing unavailable." and add.calls==2,"a throwing add after the personal save says so")
    heard(reports,"add down",1)
    check(entries.p1 and entries.p1.fullName=="Tia Added","the personal entry stays saved")
    mode.add=false
    entries.p1=nil
    check(save(true,"Uri Added")==true,"the next save works")
end

-- Logout flush: a throwing save of the online times raises nothing; the next flush saves them.
do
    local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho")
    local reports=collect(s)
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
    heard(reports,"export down",1)
    local lastKnown=A.store.get(saved.id).lastKnown
    check(not lastKnown.onlineAt,"nothing was saved")
    s:event("PLAYER_LOGOUT")
    check(A.store.get(saved.id).lastKnown.onlineAt==95 and e.WhowhoAddressBookDB~=nil,"the next flush saves the online time")
end

-- Group recorder: leaving the world with a throwing stamp raises nothing; the next leave stamps the group.
do
    local R=dofile(root.."/tests/addon/group_recorder_support.lua")(root)
    local r=R.boot()
    local reports=collect(r.s)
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
    heard(reports,"touch down",1)
    r.s:event("PLAYER_LEAVING_WORLD")
    check(r.groups()[1].endAt==r.config.time,"the next leave stamps the group")
    -- The recorder keeps recording after it.
    r.party({R.member(1),R.member(2),R.member(3)})
    r.settle()
    check(#r.groups()[1].members==3,"the group still records new members")
end

-- Group store: a throwing Friend predicate keeps the row, a throwing clock does not stop the open.
do
    local p,s=H.fresh(root,nil,nil,{region=3,time=100})
    local reports=collect(s)
    local Store=p.GroupStore
    local DAY=86400
    local now=100*DAY
    local isFriend=thrower("friend down")
    local saved,store=Store.open({version=1,regions={[3]={players={a={name="Ann Test",lastAt=1}},groups={}}}},{isFriend=isFriend.fn,now=function() return now end})
    check(isFriend.calls>=1 and saved.regions[3].players.a~=nil,"a throwing predicate keeps the old row on open")
    heard(reports,"friend down")
    check(store.noteMember(3,{guid="b",name="Bo Test"},now,"2026-12-01")==true and saved.regions[3].players.b~=nil,"the next write saves")
    local calls=isFriend.calls
    check(store.clear(3)==true and saved.regions[3].players.a~=nil and isFriend.calls>calls,"clear keeps the rows too")
    heard(reports,"friend down")

    local clock=thrower("clock down")
    local saved2,store2=Store.open({version=1,regions={[3]={players={a={name="Ann Test",lastAt=1}},groups={}}}},{now=clock.fn})
    check(clock.calls==1 and store2~=nil and saved2.regions[3].players.a~=nil,"a throwing clock does not stop the open and trims nothing")
    heard(reports,"clock down",1)
    check(store2.noteMember(3,{guid="b",name="Bo Test"},now,"2026-12-01")==true,"the next write saves")
end

-- Blacklist export: a throwing store export answers invalid_data; the next encode works.
do
    local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho")
    local reports=collect(s)
    local BT,store=p.BlacklistTransfer,p.manual.store
    assert(store.add({membership="blacklist",identityState="resolved",region=3,fullName="Wen Exported",reasonIds={"other"}},100))
    local fail=thrower("export down")
    local real=store.export
    store.export=fail.fn
    local text,reason=BT.encode(store,3,true)
    store.export=real
    check(fail.calls==1 and text==nil and reason=="invalid_data","a throwing export answers invalid_data")
    heard(reports,"export down",1)
    local good,count=BT.encode(store,3,true)
    check(good and count==1,"the next export works")
end

K.finish("hidden-errors-saves")
