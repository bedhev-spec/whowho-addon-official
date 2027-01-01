-- Boot wiring: P.Init binds the achievement engine and runs the login sweep at its very end.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function deepCopy(value)
    if type(value)~="table" then return value end
    local copy={}
    for key,item in pairs(value) do copy[key]=deepCopy(item) end
    return copy
end
local function plain(value)
    local kind=type(value)
    if kind=="table" then
        if getmetatable(value)~=nil then return false end
        for key,item in pairs(value) do
            if type(key)=="table" or not plain(item) then return false end
        end
        return true
    end
    return kind=="number" or kind=="string" or kind=="boolean"
end
local function same(a,b)
    if type(a)~="table" or type(b)~="table" then return a==b end
    for key,item in pairs(a) do if not same(item,b[key]) then return false end end
    for key in pairs(b) do if a[key]==nil then return false end end
    return true
end
local function ids(earned)
    local out={}
    for id in pairs(earned or {}) do out[#out+1]=id end
    table.sort(out)
    return table.concat(out,",")
end

-- One login. o: ach (saved achievement table), prefs, db (address book), noRegion, time, hook(p) before ADDON_LOADED.
local function login(o)
    o=o or {}
    local cfg={region=not o.noRegion and 3 or nil,time=o.time==nil and 1000 or o.time,db=o.db}
    if o.time==false then cfg.time=nil end
    local p,s,e=H.fresh(root,o.prefs,nil,cfg)
    e.WhowhoAchievementDB=o.ach
    if o.hook then o.hook(p,e,cfg,s) end
    s:event("ADDON_LOADED","WhoWho")
    return p,s,e,cfg
end
local function earned(e,region)
    local db=e.WhowhoAchievementDB
    return db and db.regions and db.regions[region or 3] and db.regions[region or 3].earned or {}
end

-- An address book to boot with: a friend, a Blacklist entry, a draft and a one-part name.
local serial=0
local function add(store,fields)
    serial=serial+1
    local record={region=3,fullName="Name"..string.char(96+serial).." Test",membership="friend",identityState="resolved",
        guid="Player-"..serial,note="No note"}
    for k,v in pairs(fields or {}) do record[k]=v end
    if record.guid==false then record.guid=nil end
    if record.region==false then record.region=nil end
    return assert(store.add(record,100))
end
local function book(fill)
    local p=login()
    local store=p.manual.store
    fill(store)
    return deepCopy(store.export())
end
local fullBook=book(function(store)
    add(store,{role="TANK"})
    add(store,{membership="blacklist",reasonIds={"griefing"}})
    add(store,{fullName="Draftname",identityState="unresolved",region=false,guid=false,role="HEALER"})
    add(store,{fullName="Draftbl",membership="blacklist",identityState="unresolved",region=false,guid=false,reasonIds={"griefing"}})
    add(store,{fullName="Solo",guid="Player-solo",role="DAMAGER"})
end)
local emptyBook=book(function() end)

-- Fresh install: no achievement table. The engine creates it and Thanks is earned, unannounced.
do
    local p,_,e=login{db=deepCopy(emptyBook)}
    local db=e.WhowhoAchievementDB
    check(type(db)=="table" and db.version==1 and type(db.regions)=="table","fresh install creates the table")
    local row=earned(e)["whowho.thanks"]
    check(row and row.at==1000 and row.announced==false,"Thanks earned at the server time, unannounced")
    check(ids(earned(e))=="whowho.new-chapter,whowho.thanks","an empty book earns only the two load awards")
    check(next(db.regions[3].keys)==nil,"no key sets saved")
    check(p.Achievements.state("whowho.thanks")=="earned","engine is on")
    check(p.initialized and p.Launcher.button~=nil,"boot completed")
    check(p.defaultInterfaceColor=="default" and p.interfaceColors[1].id==p.defaultInterfaceColor,"default palette id is exposed")
    check(p.manual.currentRegion()==3,"currentRegion is exported")
end

-- Saves from before this feature have no achievement table: everything else loads as it was.
do
    local p,_,e=login{db=deepCopy(fullBook),prefs={scale=0.75,minimapAngle=90}}
    check(e.WhowhoAchievementDB~=nil,"the table appears after the first load")
    check(#p.manual.records==5 and p.manual.store~=nil,"all five saved entries are loaded")
    check(p.db.scale==0.75 and p.db.minimapAngle==90,"settings are kept")
    check(same(p.manual.store.export(),fullBook),"address book data is intact")
end

-- First load awards what the address book already meets; drafts and one-part names give nothing.
do
    local p,_,e=login{db=deepCopy(fullBook)}
    check(ids(earned(e))=="blacklist.taking-names,friend.hello-stranger,friend.tank,whowho.new-chapter,whowho.thanks","existing roster earns at first load, got "..ids(earned(e)))
    local state,n=p.Achievements.state("friend.booked-solid")
    check(state=="progress" and n==1,"only the one complete resolved friend counts")
    local got={}
    p.Achievements.listen(function(id) got[#got+1]=id end)
    check(table.concat(got,",")=="whowho.new-chapter,whowho.thanks,friend.hello-stranger,friend.tank,blacklist.taking-names","all five wait for the listener, got "..table.concat(got,","))
end
do
    local _,_,e=login{db=book(function(store)
        add(store,{fullName="Draftname",identityState="unresolved",region=false,guid=false,role="HEALER"})
        add(store,{fullName="Draftbl",membership="blacklist",identityState="unresolved",region=false,guid=false,reasonIds={"griefing"}})
        add(store,{fullName="Solo",guid="Player-solo",role="DAMAGER"})
    end)}
    check(ids(earned(e))=="whowho.new-chapter,whowho.thanks","drafts and one-part names earn only the load awards, got "..ids(earned(e)))
end

-- A second boot fed copies of the first session's tables earns nothing new and keeps announced flags.
do
    local p1,_,e1=login{db=deepCopy(fullBook),prefs={interfaceColor="cyanSlate"}}
    check(earned(e1)["whowho.true-colors"],"first boot earned True Colors")
    check(p1.Achievements.markAnnounced("whowho.thanks"),"Thanks is marked announced")
    local ach,prefs,db=deepCopy(e1.WhowhoAchievementDB),deepCopy(e1.WhowhoPreviewDB),deepCopy(p1.manual.store.export())
    check(plain(ach) and plain(prefs) and plain(db),"saved tables hold plain values only")
    local before=deepCopy(ach)
    local p2,_,e2=login{ach=ach,prefs=prefs,db=db,time=9000}
    check(same(e2.WhowhoAchievementDB,before) and e2.WhowhoAchievementDB==ach,"second boot changes nothing in the saved table")
    check(earned(e2)["whowho.thanks"].at==1000 and earned(e2)["whowho.thanks"].announced==true,"announced flag and time are kept")
    local got={}
    p2.Achievements.listen(function(id) got[#got+1]=id end)
    local seen=table.concat(got,",")
    check(seen=="whowho.new-chapter,whowho.true-colors,friend.hello-stranger,friend.tank,blacklist.taking-names","only the unannounced ids replay, got "..seen)
end

-- Palette: a saved non-default preset earns True Colors at load; the default or none does not.
do
    local _,_,e=login{prefs={interfaceColor="cyanSlate"},db=deepCopy(emptyBook)}
    check(ids(earned(e))=="whowho.new-chapter,whowho.thanks,whowho.true-colors","saved non-default palette earns True Colors, got "..ids(earned(e)))
    for _,prefs in ipairs({{interfaceColor="default"},{},{interfaceColor="noSuchPreset"},{interfaceColor=7}}) do
        local p,_,e2=login{prefs=prefs,db=deepCopy(emptyBook)}
        check(ids(earned(e2))=="whowho.new-chapter,whowho.thanks","the default palette does not earn True Colors, got "..ids(earned(e2)))
        p.SetInterfaceColor("cyanSlate")
        check(not earned(e2)["whowho.true-colors"],"P.SetInterfaceColor never earns it by itself")
    end
end

-- Palette: the running WoW Forever theme earns True Colors at load, once; a theme without its art does not.
do
    local K=dofile(root.."/tests/addon/skin_support.lua")(root,H)
    local TRUE="whowho.true-colors"
    local function themed(prefs,mode,ach)
        return login{prefs=prefs,ach=ach,time=ach and 9000 or nil,db=deepCopy(emptyBook),hook=function(_,e) K.install(e,mode) end}
    end
    local function announcements(p)
        local n=0
        p.Achievements.listen(function(id) if id==TRUE then n=n+1 end end)
        return n
    end
    local p,_,e=themed{theme="forever"}
    check(p.skin~=nil and p.db.interfaceColor==p.defaultInterfaceColor,"the theme runs with the default colors")
    check(ids(earned(e))=="whowho.new-chapter,whowho.thanks,whowho.true-colors","the running theme earns True Colors, got "..ids(earned(e)))
    check(earned(e)[TRUE].at==1000 and announcements(p)==1,"earned at load and announced once")
    check(p.Achievements.markAnnounced(TRUE),"True Colors is marked announced")
    for look,prefs in pairs({theme={theme="forever"},WhoWho={}}) do
        local again,_,e2=themed(prefs,nil,deepCopy(e.WhowhoAchievementDB))
        check((again.skin~=nil)==(look=="theme"),"the next login runs the "..look.." look")
        check(earned(e2)[TRUE].at==1000 and earned(e2)[TRUE].announced==true,"it stays earned in the "..look.." look")
        check(announcements(again)==0,"and is not announced again in the "..look.." look")
    end
    local q,_,e3=themed{}
    check(q.ForeverSkin.available() and not earned(e3)[TRUE],"the WhoWho look with the default colors does not earn it")
    for _,mode in ipairs({"noTexture","noNine","applyThrows"}) do
        local r,_,e4=themed({theme="forever"},mode)
        check(r.db.theme=="forever" and r.skin==nil,mode..": the theme is chosen but cannot start")
        check(ids(earned(e4))=="whowho.new-chapter,whowho.thanks",mode..": a theme that cannot start does not earn it, got "..ids(earned(e4)))
    end
end

-- The sweep is one reportAll: load, then palette (a non-default color or the running theme), then roster (with a store only).
local function sweep(o)
    local sent
    o.hook=function(p)
        local reportAll=p.Achievements.reportAll
        p.Achievements.reportAll=function(list) sent=list; return reportAll(list) end
    end
    local p,s,e=login(o)
    local kinds,regions={},{}
    for i,fact in ipairs(sent or {}) do kinds[i]=fact.kind; regions[i]=tostring(fact.region) end
    return table.concat(kinds,","),table.concat(regions,","),sent,p,e
end
do
    local kinds,regions,sent,p=sweep{db=deepCopy(emptyBook)}
    check(kinds=="load,roster" and regions=="3,3","default sweep, got "..kinds)
    check(sent[2].store==p.manual.store and p.manual.store~=nil,"the roster fact carries the live store")
    kinds,regions=sweep{db=deepCopy(emptyBook),prefs={interfaceColor="cyanSlate"}}
    check(kinds=="load,palette,roster" and regions=="3,3,3","palette sits between load and roster, got "..kinds)
    kinds=sweep{db="not a book"}
    check(kinds=="load","no store, no roster fact, got "..kinds)
    kinds,regions=sweep{noRegion=true}
    check(kinds=="load" and regions=="nil","no region, no store: load only, got "..kinds)
end

-- A failed address book open still binds the engine, with no roster fact.
do
    local p,_,e=login{db="not a book"}
    check(p.manual.store==nil and p.manual.region==3,"address book did not open")
    check(ids(earned(e))=="whowho.new-chapter","a fresh install without a roster earns A New Chapter only")
    local _,_,ev=login{db="not a book",prefs={scale=1}}
    check(ids(earned(ev))=="whowho.new-chapter,whowho.thanks","Thanks without a roster, for a veteran")
end

-- The achievement table is a SavedVariable, after the four existing ones; the group table follows.
do
    local line=os.getenv("WHOWHO_PREVIEW_TOC"):match("## SavedVariables:[^%c]*")
    check(line=="## SavedVariables: WhowhoPreviewDB, WhowhoAddressBookDB, WhowhoEncounterDB, WhowhoGuildBlacklistDB, WhowhoAchievementDB, WhowhoGroupDB, WhowhoLeaderboardDB","TOC lists WhowhoLeaderboardDB last, got "..tostring(line))
end

-- Facts carry the session region and the clock: the engine reads both through the injected readers.
do
    local p,_,e,cfg=login{db=deepCopy(emptyBook)}
    cfg.time=2000
    p.Achievements.report({kind="testBanner",region=3})
    check(earned(e)["whowho.test-banner"] and earned(e)["whowho.test-banner"].at==2000,"time comes from GetServerTime")
    cfg.region=4
    p.Achievements.report({kind="testSound",region=3})
    check(not earned(e)["whowho.test-sound"],"region comes from the current region read")
    local _,_,e3=login{db=deepCopy(emptyBook),time=false}
    check(ids(earned(e3))=="","an unreadable server time earns nothing")
    check(e3.WhowhoAchievementDB.version==1,"the table is still created")
    -- A secret server time is never read: nothing is earned or written.
    local ach={version=1,regions={}}
    local _,_,e4=login{ach=ach,db=deepCopy(fullBook),time=1234,hook=function(_,_,_,s) s.secret=1234 end}
    check(e4.WhowhoAchievementDB==ach and next(ach.regions)==nil,"a secret server time earns and writes nothing")
end

-- No region: the engine stays off and the saved table is untouched, except the one veteran flag.
do
    local ach={version=1,regions={[3]={earned={["friend.tank"]={at=5,announced=true}},keys={}}}}
    local before=deepCopy(ach)
    local p,_,e=login{noRegion=true,ach=ach}
    check(p.initialized and p.manual.region==nil,"booted without a region")
    check(ach.veteran==false,"the veteran verdict is recorded without a region")
    ach.veteran=nil
    check(e.WhowhoAchievementDB==ach and same(ach,before),"the saved table is kept as it was")
    check(p.Achievements.state("friend.tank")=="locked" and p.Achievements.markAnnounced("friend.tank")==false,"engine is off")
    local _,_,e2=login{noRegion=true}
    check(type(e2.WhowhoAchievementDB)=="table" and next(e2.WhowhoAchievementDB.regions)==nil,"no region earns nothing")
end

-- A newer table is kept untouched, engine off.
do
    local ach={version=2,regions={[3]={earned={}}},extra="newer"}
    local before=deepCopy(ach)
    local p,_,e=login{ach=ach,db=deepCopy(fullBook)}
    check(e.WhowhoAchievementDB==ach and same(ach,before),"a version 2 table is kept untouched")
    check(p.Achievements.state("friend.hello-stranger")=="locked","engine is off for it")
end

-- An engine error never breaks P.Init: the window and the launcher are built, the saved table is kept.
do
    local launcherBuilt
    local ach={version=1,regions={}}
    local told,std,sess={}
    local p,_,e=login{ach=ach,hook=function(p,_,_,s)
        sess,std=s,s.errorHandler
        s.errorHandler=function(err) told[#told+1]=err end
        p.Achievements.init=function() launcherBuilt=p.Launcher.button~=nil; error("init boom") end
    end}
    check(#told==1 and tostring(told[1]):find("init boom",1,true),"a throwing init is reported once")
    sess.errorHandler=std
    check(p.initialized and p.Launcher.button~=nil,"init throwing leaves boot complete")
    check(launcherBuilt==true,"the sweep runs after the launcher is built")
    check(e.WhowhoAchievementDB==ach,"a throwing init does not touch the global")
    p.Toggle()
    check(p.Shell.window~=nil and p.Shell.window:IsShown(),"the window still opens")
    local told2,std2,sess2={}
    local p2,_,e2=login{db=deepCopy(fullBook),hook=function(p,_,_,s)
        sess2,std2=s,s.errorHandler
        s.errorHandler=function(err) told2[#told2+1]=err end
        p.Achievements.reportAll=function() error("sweep boom") end
    end}
    check(#told2==1 and tostring(told2[1]):find("sweep boom",1,true),"a throwing sweep is reported once")
    sess2.errorHandler=std2
    check(p2.initialized and p2.Launcher.button~=nil and e2.WhowhoAchievementDB.version==1,"a throwing sweep leaves boot complete")
    local after,fellowship={},{}
    local p4=login{hook=function(p,_,_,s)
        s.errorHandler=function(err) fellowship[#fellowship+1]=err end
        p.manual.friendGroup.install=function() error("fellowship boom") end
        for _,pair in ipairs{{p.NewLookNotice,"start"},{p.AchievementBanner,"install"},
            {p.SaveReminder,"install"},{p.Achievements,"listen"}} do
            local owner,key=pair[1],pair[2]
            local fn=owner[key]
            owner[key]=function(...) after[#after+1]=key; return fn(...) end
        end
    end}
    check(p4.initialized and table.concat(after,",")=="start,install,install,listen",
        "a throwing Fellowship install still runs the notice, banner, reminder and listen steps")
    check(#fellowship==1 and tostring(fellowship[1]):find("fellowship boom",1,true),"a throwing Fellowship install is reported once")
    local p3=login{hook=function(p) p.Achievements=nil end}
    check(p3.initialized and p3.Launcher.button~=nil,"a missing engine leaves boot complete")
end

-- P.Init twice does nothing the second time.
do
    local inits,sweeps=0,0
    local p,s,e=login{db=deepCopy(emptyBook),hook=function(p)
        local init,reportAll=p.Achievements.init,p.Achievements.reportAll
        p.Achievements.init=function(...) inits=inits+1; return init(...) end
        p.Achievements.reportAll=function(...) sweeps=sweeps+1; return reportAll(...) end
    end}
    local kept=e.WhowhoAchievementDB
    p.Init(); p.Toggle(); s:event("ADDON_LOADED","WhoWho")
    check(inits==1 and sweeps==1,"init and the sweep run once per session")
    check(e.WhowhoAchievementDB==kept,"the saved table is not rebound")
end

-- A throwing sweep step cannot keep The Fellowship from being installed.
do
    local told,std,sess={}
    local p=login{hook=function(p,_,_,s) sess,std=s,s.errorHandler; s.errorHandler=function(err) told[#told+1]=err end; p.Achievements.reportAll=function() error("sweep failed") end end}
    check(p.manual.friendGroup.frame~=nil,"the group listener is installed after a failed sweep")
    check(#told==1 and tostring(told[1]):find("sweep failed",1,true),"the failed sweep is reported once")
    sess.errorHandler=std
end

-- Boot-level failures are kept in lastError, not dropped.
do
    local told,std,sess={}
    local function hear(s) sess,std=s,s.errorHandler; s.errorHandler=function(err) told[#told+1]=err end end
    local p=login{hook=function(p,_,_,s) hear(s); p.Achievements.reportAll=function() error("sweep failed") end end}
    check(p.Achievements.lastError and p.Achievements.lastError:find("^sweep: ") and p.Achievements.lastError:find("sweep failed"),"a failed sweep sets lastError")
    check(#told==1 and tostring(told[1]):find("sweep failed",1,true),"and is reported once, as the error itself")
    sess.errorHandler=std
    told={}
    p=login{hook=function(p,_,_,s) hear(s); p.Achievements.listen=function() error("listen failed") end end}
    check(p.Achievements.lastError and p.Achievements.lastError:find("^listen: ") and p.Achievements.lastError:find("listen failed"),"a failed listen sets lastError")
    check(#told==1 and tostring(told[1]):find("listen failed",1,true),"and is reported once")
    sess.errorHandler=std
    p=login{}
    check(p.Achievements.lastError==nil,"a clean login leaves lastError nil")
end

-- Veterans: only older WhoWho data makes one; the verdict is saved once.
do
    local p,_,e=login{}
    check(e.WhowhoAchievementDB.veteran==false and ids(earned(e))=="whowho.new-chapter","a fresh install is not a veteran: A New Chapter, no Thanks")
    check(p.Achievements.hidden("whowho.thanks") and p.Achievements.state("whowho.thanks")=="locked","Thanks is hidden and locked")
    -- Next load: the first session left its saves behind; the verdict must not flip.
    local ach,prefs=deepCopy(e.WhowhoAchievementDB),deepCopy(e.WhowhoPreviewDB)
    local p2,_,e2=login{ach=ach,prefs=prefs,db=deepCopy(p.manual.store.export())}
    check(e2.WhowhoAchievementDB.veteran==false and ids(earned(e2))=="whowho.new-chapter" and p2.Achievements.hidden("whowho.thanks"),"the saved verdict is not re-guessed")
    local _,_,ev=login{prefs={scale=0.9}}
    check(ev.WhowhoAchievementDB.veteran==true and ids(earned(ev))=="whowho.new-chapter,whowho.thanks","older settings make a veteran")
    _,_,ev=login{db=deepCopy(emptyBook)}
    check(ev.WhowhoAchievementDB.veteran==true and ids(earned(ev))=="whowho.new-chapter,whowho.thanks","an older address book makes a veteran")
    _,_,ev=login{hook=function(_,e) e.WhowhoGuildBlacklistDB={version=1,scopes={}} end}
    check(ev.WhowhoAchievementDB.veteran==true,"an older guild blacklist makes a veteran")
    _,_,ev=login{hook=function(_,e) e.WhowhoEncounterDB={version=1,nextId=1,regions={}} end}
    check(ev.WhowhoAchievementDB.veteran==true,"an older encounter save makes a veteran")
    local rc,_,er=login{ach={version=1,regions={[3]={earned={["whowho.thanks"]={at=7,announced=true}},keys={}}}}}
    check(er.WhowhoAchievementDB.veteran==true and earned(er)["whowho.thanks"].at==7 and not rc.Achievements.hidden("whowho.thanks"),"an rc save with Thanks keeps it")
    local pn,_,en=login{noRegion=true}
    check(en.WhowhoAchievementDB.veteran==false and next(en.WhowhoAchievementDB.regions)==nil,"no region: the engine is off, only the flag is written")
    check(pn.Achievements.hidden("whowho.thanks")==true,"no region: Thanks stays hidden for a non-veteran")
    -- A fresh install whose first session had no region is not a veteran in session 2.
    local ns=deepCopy(en.WhowhoAchievementDB)
    local p2n,_,e2n=login{ach=ns,prefs=deepCopy(en.WhowhoPreviewDB)}
    check(e2n.WhowhoAchievementDB.veteran==false and ids(earned(e2n))=="whowho.new-chapter" and p2n.Achievements.hidden("whowho.thanks") and p2n.Achievements.state("whowho.thanks")=="locked","session 2 keeps the fresh install a non-veteran")
end

-- A New Chapter goes to everyone at the first load of this version; rc saves get it on their next load.
do
    local _,_,e=login{}
    check(earned(e)["whowho.new-chapter"] and earned(e)["whowho.new-chapter"].announced==false,"a fresh install earns A New Chapter")
    local rc=login{ach={version=1,veteran=true,regions={[3]={earned={["whowho.thanks"]={at=7,announced=true}},keys={}}}}}
    local got={}
    rc.Achievements.listen(function(id) got[#got+1]=id end)
    check(table.concat(got,",")=="whowho.new-chapter","an rc save gets A New Chapter, unannounced, on its next load, got "..table.concat(got,","))
end

-- lastVersion: an old save that holds it loads with its other settings, and the key is not saved again.
do
    local p,_,e=login{prefs={scale=0.75,skipDeleteConfirmation=true,lastVersion="0.9.0"}}
    check(p.db.scale==0.75 and e.WhowhoPreviewDB.scale==0.75 and e.WhowhoPreviewDB.skipDeleteConfirmation==true,"an old save with lastVersion keeps its settings")
    check(e.WhowhoPreviewDB.lastVersion==nil and p.db.lastVersion==nil,"lastVersion is dropped on load")
    local _,_,e3=login{}
    check(e3.WhowhoPreviewDB.lastVersion==nil and e3.WhowhoPreviewDB.scale~=nil,"a fresh install does not save it")
end

print(string.format("RESULT achievement-boot %d passed 0 failed",count))
