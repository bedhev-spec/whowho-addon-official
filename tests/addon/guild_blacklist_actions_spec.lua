-- Simulated: drives P.GuildBlacklistActions with a recording backend, store and window check; no client capability is established.
-- The full form, footer and sync flows live in guild_blacklist_ui_spec.lua; this pins the service's own call order and refusals.
local root=arg[1] or "."; local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local p,s=H.fresh(root,nil,nil,{region=3,time=100})
s:event("ADDON_LOADED","WhoWho")
local A,G=p.manual,p.GuildBlacklistActions
local UNAVAILABLE="Guild Blacklist is unavailable."
local NAME="Élodie Brisevent"
local ORDER="ownsSave,context,region,ownsSave,view"

-- A recording world: every injected or stubbed call appends its name to t.log.
local function world(o)
    o=o or {}
    local t={log={},entries={},views=0,saveCalls=0,adds={},shares={},ctx={token="tok",status="ready",scope="read:g"},region=3,viewFalseAt=o.viewFalseAt}
    local function log(x) t.log[#t.log+1]=x end
    A.region=3
    A.nativeRead={read=function() log("region"); if t.onRegion then t.onRegion() end; return t.region end}
    A.store={
        get=function(id) log("get"); return t.entries[id] end,
        find=function(_,name) log("find"); for _,r in pairs(t.entries) do if r.fullName==name then return r end end end,
    }
    A.save=function(_,_,name,_,_,_,_,_,owns)
        log("save")
        t.saveCalls=t.saveCalls+1
        if t.saveOwns and not owns() then log("saveRefused"); return nil,"Save refused." end
        if t.saveFails then return nil,"Save failed." end
        t.entries.p1={id="p1",region=3,fullName=name,guid="g",membership="blacklist"}
        return t.entries.p1
    end
    p.GuildBlacklist={
        context=function() log("context"); local c=t.ctx; return c.token,c.status,c.scope end,
        add=function(name,reasons,note,token,owns)
            log("add")
            t.adds[#t.adds+1]={name=name,reasons=reasons,note=note,token=token,owns=owns}
            if t.onAdd then t.onAdd() end
            if t.addThrows then error(t.addThrows==true and "boom" or t.addThrows,0) end
            return t.addResult
        end,
        share=function(record,token,approval)
            log("share")
            t.shares[#t.shares+1]={record=record,token=token,approval=approval}
            if t.shareThrows then error("boom") end
            return t.shareResult
        end,
    }
    t.ownsSave=function() log("ownsSave"); return t.ownsSaveOk~=false and (not t.ownsSaveFalseAt or #t.log~=t.ownsSaveFalseAt) end
    t.ownsView=function()
        t.views=t.views+1; log("view")
        return t.views~=t.viewFalseAt
    end
    t.save=function(alsoPersonal,ownsSave)
        local ok,issue=G.save(NAME,{"fraud"},"shared note","read:g",alsoPersonal,"note",ownsSave==nil and t.ownsSave or ownsSave or nil,t.ownsView)
        return ok,issue,table.concat(t.log,",")
    end
    return t
end
local function entry(t,membership)
    t.entries.p1={id="p1",region=3,fullName=NAME,guid="g",membership=membership or "blacklist"}
end

-- Call order of a plain save: two full ownership passes, then the token read and the add.
do
    local t=world()
    t.addResult="shared"
    local ok,issue,log=t.save(false)
    check(ok==true and issue==nil and log==ORDER..","..ORDER..",context,add","plain save order: "..log)
    local add=t.adds[1]
    check(add.name==NAME and add.reasons[1]=="fraud" and add.note=="shared note" and add.token=="tok" and type(add.owns)=="function",
        "add gets name, reasons, note, token and the ownership check")
    t.log={}; t.views=0
    check(add.owns()==true and table.concat(t.log,",")==ORDER,"the check given to add runs the same pass")
    t.viewFalseAt=1; t.views=0
    check(not add.owns(),"the check given to add refuses when the window check refuses")
    local u=world(); u.addResult="unchanged"
    check(u.save(false)==true,"an unchanged add is a success")
end
-- Personal save too: find, save and the personal re-check (get) sit between the passes.
do
    local t=world(); t.addResult="shared"
    local ok,_,log=t.save(true)
    check(ok==true and log==ORDER..",find,"..ORDER..",save,"..ORDER..",get,context,add","personal save order: "..log)
    check(t.entries.p1 and t.saveCalls==1,"the personal entry is created once")
    local e=world(); entry(e); e.addResult="shared"
    local ok2,_,log2=e.save(true)
    check(ok2==true and log2==ORDER..",find,"..ORDER..",get,"..ORDER..",get,context,add" and e.saveCalls==0,
        "an existing personal Blacklist entry is reused, not saved again: "..log2)
    local f=world(); entry(f,"friend")
    local ok3,issue3,log3=f.save(true)
    check(ok3==nil and issue3=="Uncheck personal Blacklist or remove the Friends entry first." and log3==ORDER..",find" and #f.adds==0,
        "a Friends entry stops the save before another pass and any add: "..log3)
    local g=world(); g.saveFails=true
    local ok4,issue4,log4=g.save(true)
    check(ok4==nil and issue4=="Save failed." and #g.adds==0 and log4==ORDER..",find,"..ORDER..",save","a failed personal save is reported and adds nothing: "..log4)
end
-- The window check is refused at every point it is asked; nothing later runs.
do
    for k=1,2 do
        local t=world({viewFalseAt=k}); t.addResult="shared"
        local ok,issue,log=t.save(false)
        local expected=k==1 and ORDER or ORDER..","..ORDER
        check(ok==nil and issue==UNAVAILABLE and log==expected and #t.adds==0,"plain save refused at pass "..k..": "..log)
    end
    local first=world({viewFalseAt=1}); first.addResult="shared"
    local ok,issue,log=first.save(true)
    check(ok==nil and issue==UNAVAILABLE and log==ORDER and first.saveCalls==0,"personal save refused at pass 1: "..log)
    local second=world({viewFalseAt=2}); second.addResult="shared"
    ok,issue,log=second.save(true)
    check(ok==nil and issue==UNAVAILABLE and log==ORDER..",find,"..ORDER and second.saveCalls==0 and #second.adds==0,"personal save refused at pass 2: "..log)
    local inside=world({viewFalseAt=3}); inside.saveOwns=true; inside.addResult="shared"
    ok,issue,log=inside.save(true)
    check(ok==nil and issue=="Save refused." and log==ORDER..",find,"..ORDER..",save,"..ORDER..",saveRefused" and #inside.adds==0,
        "the personal save gets the check and its refusal is returned: "..log)
    -- Refused at the pass just before the add, after the personal entry was saved: the add never runs.
    local late=world({viewFalseAt=3}); late.addResult="shared"
    ok,issue,log=late.save(true)
    check(ok==nil and issue=="Saved to your Blacklist. Guild sharing unavailable." and #late.adds==0
        and log==ORDER..",find,"..ORDER..",save,"..ORDER..",get","refused before the add keeps the personal entry: "..log)
    local noPersonal=world({viewFalseAt=2}); noPersonal.addResult="shared"
    ok,issue,log=noPersonal.save(false)
    check(ok==nil and issue==UNAVAILABLE and #noPersonal.adds==0,"a refusal just before the add shares nothing")
end
-- Service checks short-circuit in the written order.
do
    local t=world(); t.ownsSaveFalseAt=1
    local ok,issue,log=t.save(false)
    check(ok==nil and issue==UNAVAILABLE and log=="ownsSave","a refused save check stops before any backend read: "..log)
    t=world(); t.ownsSaveFalseAt=4
    ok,issue,log=t.save(false)
    check(ok==nil and issue==UNAVAILABLE and log=="ownsSave,context,region,ownsSave","the second save check is asked and refuses: "..log)
    t=world(); t.ctx.status="paused"
    ok,issue,log=t.save(false)
    check(ok==nil and issue==UNAVAILABLE and log=="ownsSave,context,region,ownsSave","a paused guild stops before the window check: "..log)
    t=world(); t.ctx.scope="read:other"
    ok,issue,log=t.save(false)
    check(ok==nil and issue==UNAVAILABLE and log=="ownsSave,context,region,ownsSave","another guild stops before the window check: "..log)
    t=world(); t.ctx.token=nil
    ok,issue,log=t.save(false)
    check(ok==nil and issue==UNAVAILABLE and log=="ownsSave,context,region,ownsSave","no token stops before the window check: "..log)
    t=world(); t.region=4
    ok,issue,log=t.save(false)
    check(ok==nil and issue==UNAVAILABLE and log=="ownsSave,context,region","another native region stops before the second save check: "..log)
    t=world(); t.onRegion=function() A.region=4 end
    ok,issue,log=t.save(false)
    check(ok==nil and issue==UNAVAILABLE and log=="ownsSave,context,region","a stored region that changed stops before the second save check: "..log)
    A.region=3
    t=world(); t.addResult="shared"
    local ok5,_,log5=t.save(false,false)
    check(ok5==true and log5=="context,region,view,context,region,view,context,add","without a save check the passes skip it")
    p.GuildBlacklist=nil
    check(select("#",G.context())==0,"no backend, no context")
    local ok6,issue6=G.save(NAME,{"fraud"},nil,"read:g",false,nil,nil,function() return true end)
    check(ok6==nil and issue6==UNAVAILABLE,"no backend refuses")
    p.GuildBlacklist={context=function() end}
    ok6,issue6=G.save(NAME,{"fraud"},nil,"read:g",false,nil,nil,function() return true end)
    check(ok6==nil and issue6==UNAVAILABLE,"a backend without add refuses")
end
-- A failed guild add after a personal save: the message names what happened to the personal entry.
do
    local messages={limit="Saved to your Blacklist. Guild list full.",deleted="Saved to your Blacklist. Deleted from guild list.",
        unavailable="Saved to your Blacklist. Guild sharing unavailable.",invalid_note="Saved to your Blacklist. Guild sharing unavailable.",
        self="Saved to your Blacklist. Guild sharing unavailable."}
    for result,message in pairs(messages) do
        local t=world(); t.addResult=result
        local ok,issue=t.save(true)
        check(ok==nil and issue==message and t.saveCalls==1,"personal saved, add "..result..": "..tostring(issue))
        check(G.personalSaveMessage(result)==message,"personalSaveMessage "..result)
    end
    local nilResult=world()
    local ok,issue=nilResult.save(true)
    check(ok==nil and issue==messages.unavailable,"personal saved, add returns nothing")
    local thrown=world(); thrown.addThrows=true
    local told,standard={},s.errorHandler
    s.errorHandler=function(err) told[#told+1]=err end
    ok,issue=thrown.save(true)
    s.errorHandler=standard
    check(ok==nil and issue==messages.unavailable,"personal saved, add throws")
    check(#told==1 and told[1]=="boom","the throwing add is reported once")
    check(G.personalSaveMessage(nil)==messages.unavailable,"personalSaveMessage of nothing")
    -- The personal entry removed or changed during the add: the guild error replaces the personal message.
    local gone=world(); gone.addResult="limit"; gone.onAdd=function() gone.entries.p1=nil end
    ok,issue=gone.save(true)
    check(ok==nil and issue=="Guild Blacklist is full.","a removed personal entry gets the guild error")
    local moved=world(); moved.addResult="limit"; moved.onAdd=function() moved.entries.p1.membership="friend" end
    ok,issue=moved.save(true)
    check(ok==nil and issue=="Guild Blacklist is full.","a moved personal entry gets the guild error")
    local reused=world(); entry(reused); reused.addResult="deleted"
    ok,issue=reused.save(true)
    check(ok==nil and issue==messages.deleted,"an existing personal entry also gets the personal message")
end
-- The beforeAdd hook (the window's class lookup): once the personal entry is settled, before the add, never otherwise.
do
    local function save(t,alsoPersonal,hook)
        return G.save(NAME,{"fraud"},"shared note","read:g",alsoPersonal,"note",t.ownsSave,t.ownsView,hook)
    end
    local t=world(); t.addResult="shared"
    local calls=0
    check(save(t,false,function() calls=calls+1 end)==true and calls==0 and #t.adds==1,"no personal entry: the hook is not called")
    local failed=world(); failed.saveFails=true
    check(save(failed,true,function() calls=calls+1 end)==nil and calls==0 and #failed.adds==0,"a failed personal save: the hook is not called")
    local friend=world(); entry(friend,"friend")
    check(save(friend,true,function() calls=calls+1 end)==nil and calls==0,"a Friends entry stops the save: the hook is not called")
    local seen={}
    local created=world(); created.addResult="shared"
    check(save(created,true,function(personal) seen[#seen+1]={personal=personal,adds=#created.adds,saves=created.saveCalls} end)==true
        and #seen==1 and seen[1].personal==created.entries.p1 and seen[1].adds==0 and seen[1].saves==1 and #created.adds==1,
        "a new personal entry: the hook gets it once, after the save and before the add")
    seen={}
    local reused=world(); entry(reused); reused.addResult="shared"
    check(save(reused,true,function(personal) seen[#seen+1]={personal=personal,adds=#reused.adds} end)==true
        and #seen==1 and seen[1].personal==reused.entries.p1 and seen[1].adds==0 and #reused.adds==1,
        "an existing personal entry: the hook gets it once, before the add")
    -- The window stops owning the click inside the hook: the add is skipped and the personal save is reported.
    local flips=world(); flips.addResult="shared"
    local ok,issue=save(flips,true,function() flips.viewFalseAt=flips.views+1 end)
    check(ok==nil and issue=="Saved to your Blacklist. Guild sharing unavailable." and #flips.adds==0,
        "the check turning false inside the hook skips the add: "..tostring(issue))
    -- A throwing hook is reported and the add still runs.
    local thrown=world(); thrown.addResult="shared"
    local errors={}
    s.errorHandler=function(err) errors[#errors+1]=tostring(err) end
    ok=save(thrown,true,function() error("hook boom",0) end)
    check(ok==true and #thrown.adds==1 and #errors==1 and errors[1]:find("hook boom",1,true),"a throwing hook is reported and the add runs")
end
-- Without a personal save the add's result maps to the guild error.
do
    local errors={limit="Guild Blacklist is full.",invalid_name="Enter two name parts separated by a space.",
        invalid_reasons="Select at least one reason before saving.",invalid_note="This note cannot be shared with your guild.",
        self="You can't add your current character.",unavailable=UNAVAILABLE,deleted=UNAVAILABLE,somethingelse=UNAVAILABLE}
    for result,message in pairs(errors) do
        local t=world(); t.addResult=result
        local ok,issue=t.save(false)
        check(ok==nil and issue==message,"add "..result..": "..tostring(issue))
    end
    local thrown=world(); thrown.addThrows=true
    local ok,issue=thrown.save(false)
    check(ok==nil and issue==UNAVAILABLE,"a throwing add is unavailable")
    local lookalike=world(); lookalike.addThrows="shared"
    ok,issue=lookalike.save(false)
    check(ok==nil and issue==UNAVAILABLE,"an add that throws the word shared is still a failure")
    local silent=world()
    ok,issue=silent.save(false)
    check(ok==nil and issue==UNAVAILABLE,"an add with no result is unavailable")
end

-- share: every refusal leaves backend.share uncalled.
do
    local saved={id="p1",region=3,fullName=NAME,guid="g"}
    local approval={reasonIds={"fraud"}}
    local function setup(o)
        local t=world(o)
        entry(t)
        return t
    end
    local t=setup(); t.shareResult="shared"
    check(G.share(saved,"read:g",approval)=="shared" and #t.shares==1 and t.shares[1].token=="tok"
        and t.shares[1].approval==approval and t.shares[1].record==t.entries.p1,"share passes the stored record, the token and the approval")
    local function refused(label,change,expectShares)
        local w=setup(); w.shareResult="shared"
        if change then change(w) end
        local result=G.share(saved,"read:g",approval)
        check(result=="unavailable" and #w.shares==(expectShares or 0),"share refused: "..label)
        return w
    end
    check(G.share(saved,"read:g",nil)=="unavailable" and #t.shares==1,"share without approval is refused")
    local w=setup(); w.shareResult="shared"
    w.log={}
    G.share(saved,"read:g",nil)
    check(#w.log==0,"no approval reads nothing")
    refused("record missing",function(x) x.entries.p1=nil end)
    refused("region changed",function(x) x.entries.p1.region=4 end)
    refused("name changed",function(x) x.entries.p1.fullName="Other Name" end)
    refused("guid changed",function(x) x.entries.p1.guid="other" end)
    refused("membership changed",function(x) x.entries.p1.membership="friend" end)
    w=refused("scope changed",function(x) x.ctx.scope="read:other" end)
    check(table.concat(w.log,",")=="get,context","a scope mismatch reads the store then the context only: "..table.concat(w.log,","))
    refused("not ready",function(x) x.ctx.status="paused" end)
    refused("no token",function(x) x.ctx.token=nil end)
    local missingStore=setup(); A.store=nil
    check(G.share(saved,"read:g",approval)=="unavailable" and #missingStore.shares==0,"share without a store is refused")
    local noBackend=setup(); p.GuildBlacklist=nil
    check(G.share(saved,"read:g",approval)=="unavailable" and #noBackend.shares==0,"share without a backend is refused")
    local thrown=setup(); thrown.shareThrows=true
    check(G.share(saved,"read:g",approval)=="unavailable" and #thrown.shares==1,"a throwing share is unavailable")
    local plain=setup(); plain.shareResult="limit"
    check(G.share(saved,"read:g",approval)=="limit","the backend result passes through")
    local silent=setup()
    check(G.share(saved,"read:g",approval)=="unavailable","no backend result is unavailable")
end

-- records: the roster rows and the context re-read that drops them when the guild changed.
do
    local key=p.GuildBlacklistName.Key(NAME)
    local reads,peerReads,lists=0,0,0
    local reply
    local function install(replies)
        reads,peerReads,lists=0,0,0
        reply=replies
        p.GuildBlacklist={
            context=function() reads=reads+1; local r=reply[reads] or reply[#reply]; return r[1],r[2],r[3] end,
            list=function() lists=lists+1; return {{name=NAME,class="MAGE",reasonIds={"fraud"},note="shareable"},{name=NAME,class="MAGE",reasonIds={"fraud"},note="secret"}} end,
            peerCount=function(token) peerReads=peerReads+1; return token=="tok" and 3 or 9 end,
            canShareNote=function(note) return note=="shareable" end,
        }
    end
    install({{"tok","ready","read:g"}})
    local records,scope,status,peers,checked=G.records()
    check(reads==2 and scope=="read:g" and status=="ready" and peers==3 and checked=="tok" and #records==2,"records: two context reads and the rows")
    check(records[1].id=="read:g\0"..key and records[1].scope=="read:g" and records[1].searchKey==key and records[1].fullName==NAME
        and records[1].membership=="guildBlacklist" and records[1].class=="MAGE" and records[1].reasonIds[1]=="fraud","records: row fields")
    check(records[1].note=="shareable" and records[2].note==nil,"records: only a shareable note is kept")
    install({{"tok","ready","read:g"},{"tok2","ready","read:g"}})
    records,scope,status,peers,checked=G.records()
    check(#records==2 and scope=="read:g" and peers==nil and checked=="tok2","records: a new token drops the peer count")
    install({{"tok","ready","read:g"},{"tok","paused","read:h"}})
    records,scope,status,peers,checked=G.records()
    check(#records==0 and scope==nil and status=="paused" and peers==nil and checked==nil and lists==1 and reads==2,
        "records: a scope change between the reads drops the rows and reports the second status")
    install({{nil,"unsettled",nil}})
    records,scope,status=G.records()
    check(#records==0 and scope==nil and status=="unsettled" and lists==0 and reads==1,"records: no scope lists nothing and reads once")
    install({{nil,"ready","read:g"}})
    records,scope,status,peers=G.records()
    check(#records==2 and scope=="read:g" and peers==nil and peerReads==0,"records: no token reads no peer count")
    p.GuildBlacklist=nil
    check(select("#",G.context())==0,"context: no backend returns nothing")
end

-- The window wrapper: refresh only after a success, and the window check it hands over.
do
    local p2,s2=H.fresh(root,nil,nil,{region=3,time=100})
    local options
    local create=p2.EditorDialog.Create
    p2.EditorDialog.Create=function(parent,opts) options=opts; return create(parent,opts) end
    s2:event("ADDON_LOADED","WhoWho")
    p2.Toggle()
    local S=p2.Shell
    check(options and type(options.saveGuild)=="function","the shell hands the editor a guild save")
    local refreshes,seen,result=0,nil,{true}
    S.RefreshGuildBlacklist=function() refreshes=refreshes+1 end
    p2.GuildBlacklistActions.save=function(...)
        seen={...}
        return (table.unpack or unpack)(result)
    end
    local ownsSave=function() return true end
    local ok,issue,extra=options.saveGuild("Name Here",{"fraud"},"note","read:g",true,"private",ownsSave)
    check(ok==true and issue==nil and extra==nil and refreshes==1,"a successful save refreshes once and returns true")
    check(seen[1]=="Name Here" and seen[2][1]=="fraud" and seen[3]=="note" and seen[4]=="read:g" and seen[5]==true
        and seen[6]=="private" and seen[7]==ownsSave and type(seen[8])=="function","the action gets the editor's arguments and a window check")
    result={nil,"Nope."}; refreshes=0
    ok,issue=options.saveGuild("Name Here",{"fraud"},"note","read:g",false,nil,nil)
    check(ok==nil and issue=="Nope." and refreshes==0,"a refused save does not refresh and passes the message")
    result={nil,"Saved to your Blacklist. Guild list full."}
    ok,issue=options.saveGuild("Name Here",{"fraud"},"note","read:g",true,nil,nil)
    check(ok==nil and issue=="Saved to your Blacklist. Guild list full." and refreshes==0,"a personal-only result does not refresh")
    local view=seen[8]
    -- After a personal save the window shares through the service and shows its message for a refusal.
    local shared
    p2.GuildBlacklistActions.share=function(...) shared={...}; return result end
    local personal=p2.manual.save(nil,"blacklist","Shared Stone","n",nil,{"other"})
    local approval={reasonIds={"other"}}
    result="limit"
    options.onSaved(personal,"read:g",approval,false,false)
    check(shared and shared[1]==personal and shared[2]=="read:g" and shared[3]==approval,"the window hands the saved record, scope and approval to share")
    check(S.footer:GetText()=="Saved to your Blacklist. Guild list full.","a refused share shows the personal-save message")
    shared=nil; result="shared"
    options.onSaved(personal,nil,approval,false,false)
    check(shared==nil,"without a guild scope nothing is shared")
    local shown,visible=true,true
    S.section="guildBlacklist"
    S.editor={IsShown=function() return shown end}
    S.list={IsVisible=function() return visible end}
    check(view(),"the window check passes on the Guild page with the editor and list shown")
    shown=false
    check(not view(),"the window check fails with the editor hidden")
    shown=true; visible=false
    check(not view(),"the window check fails with the list hidden")
    visible=true; S.section="blacklist"
    check(not view(),"the window check fails off the Guild page")
end

-- Settings counts the Guild page only while the guild list is readable, whatever the backend still lists.
do
    local t=world()
    p.GuildBlacklist.list=function() return {{name=NAME},{name="Other Name"}} end
    check(p.Shell.PageCount("guildBlacklist")==2,"a readable guild list counts its two entries")
    t.ctx={status="no_guild"}
    check(p.Shell.PageCount("guildBlacklist")==nil,"no guild scope counts nothing, though the backend still lists two entries")
end

print(("RESULT guild-blacklist-actions %d passed; simulated, no client capability established"):format(count))
