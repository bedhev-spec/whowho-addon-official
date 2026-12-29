-- Saved settings: the rules of P.SavedSettings alone, then the whole restore through the real P.Init.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function same(a,b)
    if type(a)~="table" or type(b)~="table" then return a==b end
    for key,item in pairs(a) do if not same(item,b[key]) then return false end end
    for key in pairs(b) do if a[key]==nil then return false end end
    return true
end
local function show(value)
    if type(value)~="table" then return tostring(value) end
    local keys={}
    for key in pairs(value) do keys[#keys+1]=key end
    table.sort(keys)
    local out={}
    for _,key in ipairs(keys) do out[#out+1]=key.."="..show(value[key]) end
    return "{"..table.concat(out,",").."}"
end
local nan,inf=0/0,math.huge

local p=H.fresh(root,nil,nil,{region=3,time=100})
local R=p.SavedSettings
local function restore(old,scale)
    local db=R.restore(old,scale or 1)
    check(p.db==db,"restore returns the table it assigns to P.db")
    return db
end

-- Every key the module owns, with the value an empty save gives it.
local owned={scale=1,minimapAngle=225,skipDeleteConfirmation=false,guildBlacklistDefaultWithNote=false,
    muteBlacklistWhispers=false,muteBlacklistPartyRaid=false,muteBlacklistCityTrade=false,muteBlacklistGuild=false,
    tooltipMembership=true,saveReminder=true,minimapButton=true,lfgHighlight=true,mailFriendSuggestions=true,guardWarn=true,guildLeaderboard=true,guardDeclineInvites=false,groupDwell=600}
check(same(restore({}),owned),"an empty save gives "..show(owned))
check(same(restore({},0.75),{scale=0.75,minimapAngle=225,skipDeleteConfirmation=false,
    guildBlacklistDefaultWithNote=false,muteBlacklistWhispers=false,muteBlacklistPartyRaid=false,muteBlacklistCityTrade=false,
    muteBlacklistGuild=false,tooltipMembership=true,saveReminder=true,minimapButton=true,lfgHighlight=true,mailFriendSuggestions=true,guardWarn=true,guildLeaderboard=true,guardDeclineInvites=false,groupDwell=600}),"the scale is taken as given")
check(restore({scale=3}).scale==1,"the old scale is ignored: the caller computes it")
for _,junk in ipairs({"abc",0/0,math.huge,-math.huge}) do check(R.restore({},junk).scale==1,"a non-finite scale becomes 1: "..tostring(junk)) end

-- Keys other modules restore, and unknown keys, are never copied.
local foreign={bannerOpacity=60,bannerPosition={x=1,y=2},interfaceColor="midnight",alertSoundVolume=10,alertSoundEnabled=false,
    achievementSoundVolume=20,achievementSoundEnabled=true,refreshReadyAt=250,language="frFR",unknownKey=7,lastVersion="old"}
check(same(restore(foreign),owned),"foreign keys and the old lastVersion are dropped")

-- minimapAngle: finite numbers wrap into 0..360, anything else is 225.
for _,case in ipairs({{nil,225},{false,225},{true,225},{"90",225},{{},225},{nan,225},{inf,225},{-inf,225},
    {0,0},{90,90},{225,225},{359.5,359.5},{360,0},{361,1},{-30,330},{720.5,0.5}}) do
    check(restore({minimapAngle=case[1]}).minimapAngle==case[2],"minimapAngle "..show(case[1]).." gives "..case[2])
end

-- position: kept as the same table only with two known anchors and finite x and y.
local anchors={"CENTER","TOP","BOTTOM","LEFT","RIGHT","TOPLEFT","TOPRIGHT","BOTTOMLEFT","BOTTOMRIGHT"}
for _,anchor in ipairs(anchors) do
    local saved={point=anchor,relativePoint=anchor,x=-12.5,y=40}
    check(restore({position=saved}).position==saved,"position anchored on "..anchor.." is kept as the same table")
end
local extra={point="TOP",relativePoint="BOTTOM",x=0,y=0,note="kept"}
check(restore({position=extra}).position==extra,"a valid position keeps its extra fields")
for name,bad in pairs({["false"]=false,number=5,string="TOP",
    emptyTable={},
    unknownPoint={point="MIDDLE",relativePoint="TOP",x=1,y=1},
    unknownRelative={point="TOP",relativePoint="MIDDLE",x=1,y=1},
    lowercase={point="top",relativePoint="top",x=1,y=1},
    noPoint={relativePoint="TOP",x=1,y=1},
    noRelative={point="TOP",x=1,y=1},
    noX={point="TOP",relativePoint="TOP",y=1},
    noY={point="TOP",relativePoint="TOP",x=1},
    stringX={point="TOP",relativePoint="TOP",x="1",y=1},
    stringY={point="TOP",relativePoint="TOP",x=1,y="1"},
    nanX={point="TOP",relativePoint="TOP",x=nan,y=1},
    nanY={point="TOP",relativePoint="TOP",x=1,y=nan},
    infX={point="TOP",relativePoint="TOP",x=inf,y=1},
    infY={point="TOP",relativePoint="TOP",x=1,y=-inf}}) do
    check(restore({position=bad}).position==nil,"position "..name.." is dropped")
end

-- Switches that default to off: only true turns them on.
for _,key in ipairs({"skipDeleteConfirmation","guildBlacklistDefaultWithNote","muteBlacklistWhispers","muteBlacklistPartyRaid",
    "muteBlacklistCityTrade","muteBlacklistGuild","guardDeclineInvites"}) do
    for _,case in ipairs({{nil,false},{false,false},{0,false},{1,false},{"true",false},{{},false},{true,true}}) do
        local db=restore({[key]=case[1]})
        check(db[key]==case[2],key.." "..show(case[1]).." gives "..tostring(case[2]))
    end
    check(restore({[key]=true})[key]==true and restore({})[key]==false,key.." is stored as a boolean, never absent")
end

-- Switches that default to on: only false turns them off.
for _,key in ipairs({"tooltipMembership","saveReminder","minimapButton","lfgHighlight","mailFriendSuggestions","guardWarn"}) do
    for _,case in ipairs({{nil,true},{true,true},{0,true},{1,true},{"false",true},{{},true},{false,false}}) do
        local db=restore({[key]=case[1]})
        check(db[key]==case[2],key.." "..show(case[1]).." gives "..tostring(case[2]))
    end
end

-- Automatic checks and the relog refresh: the key stays absent unless the save holds false.
for _,key in ipairs({"automaticTarget","automaticMouseover","relogRefresh"}) do
    for _,case in ipairs({{nil,nil},{true,nil},{0,nil},{1,nil},{"false",nil},{{},nil},{false,false}}) do
        local db=restore({[key]=case[1]})
        check(db[key]==case[2],key.." "..show(case[1]).." gives "..tostring(case[2]))
    end
end

-- Nameplates keep either boolean, and anything else leaves the key absent.
for _,case in ipairs({{nil,nil},{0,nil},{1,nil},{"true",nil},{"false",nil},{{},nil},{true,true},{false,false}}) do
    check(restore({automaticNameplates=case[1]}).automaticNameplates==case[2],"automaticNameplates "..show(case[1]).." gives "..tostring(case[2]))
end

-- The new-look notice is remembered only as true; absent otherwise.
for _,case in ipairs({{nil,nil},{false,nil},{0,nil},{1,nil},{"true",nil},{{},nil},{true,true}}) do
    check(restore({newLookNoticeSeen=case[1]}).newLookNoticeSeen==case[2],"newLookNoticeSeen "..show(case[1]).." gives "..tostring(case[2]))
end

-- The leaderboard window is remembered only as true; its switch is on unless exactly false.
for _,case in ipairs({{nil,nil},{false,nil},{0,nil},{"true",nil},{true,true}}) do
    check(restore({leaderboardNoticeSeen=case[1]}).leaderboardNoticeSeen==case[2],"leaderboardNoticeSeen "..show(case[1]).." gives "..tostring(case[2]))
end
for _,case in ipairs({{nil,true},{false,false},{0,true},{"false",true},{true,true}}) do
    check(restore({guildLeaderboard=case[1]}).guildLeaderboard==case[2],"guildLeaderboard "..show(case[1]).." gives "..tostring(case[2]))
end

-- A save of the wrong type everywhere falls back to the defaults, and the old table is left alone.
local wrong={}
for _,key in ipairs({"minimapAngle","position","automaticTarget","automaticMouseover","automaticNameplates","relogRefresh",
    "skipDeleteConfirmation","guildBlacklistDefaultWithNote","muteBlacklistWhispers","muteBlacklistPartyRaid",
    "muteBlacklistCityTrade","muteBlacklistGuild","tooltipMembership","saveReminder","minimapButton","lfgHighlight","mailFriendSuggestions","guardWarn","guardDeclineInvites","newLookNoticeSeen",
    "guildLeaderboard","leaderboardNoticeSeen"}) do wrong[key]="wrong" end
check(same(restore(wrong),owned),"a save of the wrong type everywhere gives the defaults")
check(wrong.minimapAngle=="wrong" and wrong.position=="wrong","restore does not change the old table")
local rich={minimapAngle=100,position={point="TOP",relativePoint="TOP",x=1,y=2},automaticTarget=false,automaticNameplates=true,
    skipDeleteConfirmation=true,guildBlacklistDefaultWithNote=true,muteBlacklistWhispers=true,tooltipMembership=false,
    saveReminder=false,minimapButton=false,lfgHighlight=false,mailFriendSuggestions=false,newLookNoticeSeen=true,bannerOpacity=60,unknownKey=7}
local snapshot={}
for key,item in pairs(rich) do snapshot[key]=item end
restore(rich)
check(same(rich,snapshot) and same(snapshot,rich),"restore leaves every key of the old table as it was")

local before=p.db
restore({})
check(p.db~=before,"each restore builds a new table")

-- Whole restore through the real P.Init. prefs is the old WhowhoPreviewDB; the result is P.db after boot.
local function boot(prefs,hook)
    local q,s,e=H.fresh(root,prefs,nil,{region=3,time=100})
    if hook then hook(e) end
    s:event("ADDON_LOADED","WhoWho")
    check(q.initialized and q.db==e.WhowhoPreviewDB,"boot restores one settings table for P.db and the saved variable")
    check(s.forbiddenCalls==0,"boot makes no guarded native call")
    return q,e
end
local function expect(prefs,expected,what)
    local q=boot(prefs)
    check(same(q.db,expected),what..": got "..show(q.db).." expected "..show(expected))
    return q
end

-- Fresh install: no saved table.
local q=expect(nil,{scale=1,minimapAngle=225,skipDeleteConfirmation=false,
    guildBlacklistDefaultWithNote=false,muteBlacklistWhispers=false,muteBlacklistPartyRaid=false,muteBlacklistCityTrade=false,
    muteBlacklistGuild=false,tooltipMembership=true,saveReminder=true,minimapButton=true,lfgHighlight=true,mailFriendSuggestions=true,guardWarn=true,guildLeaderboard=true,guardDeclineInvites=false,newLookNoticeSeen=true,automaticTarget=true,
    automaticMouseover=true,relogRefresh=true,interfaceColor="default",bannerOpacity=72,alertSoundVolume=100,
    alertSoundEnabled=true,achievementSoundVolume=100,achievementSoundEnabled=true,groupDwell=600,changelogSeen=p.Changelog.entries[1].version},"fresh install")
check(q.manual.automaticTargetEnabled() and q.manual.automaticMouseoverEnabled() and q.manual.relogRefreshEnabled(),
    "a fresh install turns the automatic checks and the relog refresh on")

-- A full valid save: every restored value survives; unknown and retired keys do not.
local saved={scale=0.9,minimapAngle=100,position={point="TOP",relativePoint="TOP",x=10,y=-20},automaticTarget=false,
    automaticMouseover=true,automaticNameplates=false,relogRefresh=false,skipDeleteConfirmation=true,
    guildBlacklistDefaultWithNote=true,muteBlacklistWhispers=true,muteBlacklistPartyRaid=true,muteBlacklistCityTrade=true,
    muteBlacklistGuild=true,tooltipMembership=false,saveReminder=false,minimapButton=false,lfgHighlight=false,mailFriendSuggestions=false,guardWarn=false,guildLeaderboard=false,guardDeclineInvites=true,newLookNoticeSeen=true,leaderboardNoticeSeen=true,bannerOpacity=70,
    bannerPosition={x=3,y=4},interfaceColor="graphite",alertSoundVolume=40,alertSoundEnabled=false,achievementSoundVolume=20,
    achievementSoundEnabled=true,refreshReadyAt=250,language="frFR",unknownKey=7}
q=expect(saved,{scale=0.9,minimapAngle=100,position={point="TOP",relativePoint="TOP",x=10,y=-20},
    automaticTarget=false,automaticMouseover=true,automaticNameplates=false,relogRefresh=false,skipDeleteConfirmation=true,
    guildBlacklistDefaultWithNote=true,muteBlacklistWhispers=true,muteBlacklistPartyRaid=true,muteBlacklistCityTrade=true,
    muteBlacklistGuild=true,tooltipMembership=false,saveReminder=false,minimapButton=false,lfgHighlight=false,mailFriendSuggestions=false,guardWarn=false,guildLeaderboard=false,guardDeclineInvites=true,newLookNoticeSeen=true,leaderboardNoticeSeen=true,bannerOpacity=70,
    bannerPosition={x=3,y=4},interfaceColor="graphite",alertSoundVolume=40,alertSoundEnabled=false,achievementSoundVolume=20,
    achievementSoundEnabled=true,refreshReadyAt=250,groupDwell=600},"full valid save")
check(q.db.position==saved.position,"a valid saved position stays the same table")
check(not q.manual.automaticTargetEnabled() and q.manual.automaticMouseoverEnabled() and not q.manual.relogRefreshEnabled(),
    "saved false switches keep the automatic target and the relog refresh off")

-- Every key of the wrong type: defaults, and the sounds fall back as their own setters decide.
local junk={}
for key in pairs(saved) do junk[key]="wrong" end
expect(junk,{scale=1,minimapAngle=225,skipDeleteConfirmation=false,guildBlacklistDefaultWithNote=false,
    muteBlacklistWhispers=false,muteBlacklistPartyRaid=false,muteBlacklistCityTrade=false,muteBlacklistGuild=false,
    tooltipMembership=true,saveReminder=true,minimapButton=true,lfgHighlight=true,mailFriendSuggestions=true,guardWarn=true,guildLeaderboard=true,guardDeclineInvites=false,automaticTarget=true,automaticMouseover=true,relogRefresh=true,
    interfaceColor="default",bannerOpacity=72,alertSoundVolume=0,alertSoundEnabled=false,achievementSoundVolume=0,
    achievementSoundEnabled=false,groupDwell=600},"every key of the wrong type")

-- A legacy save with only the first keys: the rest take their defaults. The notice stays unseen for an older save.
expect({scale=0.9,minimapAngle=300,language="enUS"},{scale=0.9,minimapAngle=300,
    skipDeleteConfirmation=false,guildBlacklistDefaultWithNote=false,muteBlacklistWhispers=false,muteBlacklistPartyRaid=false,
    muteBlacklistCityTrade=false,muteBlacklistGuild=false,tooltipMembership=true,saveReminder=true,minimapButton=true,lfgHighlight=true,mailFriendSuggestions=true,guardWarn=true,guildLeaderboard=true,guardDeclineInvites=false,automaticTarget=true,
    automaticMouseover=true,relogRefresh=true,interfaceColor="default",bannerOpacity=72,alertSoundVolume=100,
    alertSoundEnabled=true,achievementSoundVolume=100,achievementSoundEnabled=true,groupDwell=600},"legacy save")

-- groupDwell: the three choices survive a boot; anything else, including a near miss and the old 120, falls back to 600.
for _,seconds in ipairs({300,600,900}) do
    check(boot({groupDwell=seconds}).db.groupDwell==seconds,"a saved groupDwell of "..seconds.." is kept through boot")
end
for _,bad in ipairs({0,60,120,121,299,601,901,1200,-300,300.5,nan,math.huge,"300","900",true,false,{}}) do
    check(boot({groupDwell=bad}).db.groupDwell==600,"a saved groupDwell of "..show(bad).." falls back to 600")
end
check(boot({}).db.groupDwell==600,"a save with no groupDwell holds 600")

-- Scale is clamped by the client limits before it is saved; a position that fails is dropped through boot too.
local low,high=q.ScaleLimits()
check(low==0.5,"the test viewport allows scale down to 0.5")
check(boot({scale=5}).db.scale==1.5 and boot({scale=0.1}).db.scale==0.5 and boot({scale="x"}).db.scale==1,
    "scale is clamped to the slider's range and defaults to 1")
check(boot({position={point="TOP",relativePoint="TOP",x=1,y=nan}}).db.position==nil,"a position that fails is not restored")

-- Nameplates keep either boolean. With the client API present, only a saved false keeps the check off.
local function withNameplates(e) e.C_NamePlate={GetNamePlateForUnit=function() end,GetNamePlates=function() return {} end} end
local plates=boot(nil,withNameplates)
check(plates.db.automaticNameplates==true and plates.manual.automaticNameplatesEnabled(),"a fresh install turns nameplates on when the client has them")
plates=boot({automaticNameplates=false},withNameplates)
check(plates.db.automaticNameplates==false and not plates.manual.automaticNameplatesEnabled(),"a saved nameplates false stays off")
plates=boot({automaticNameplates="x"},withNameplates)
check(plates.db.automaticNameplates==true and plates.manual.automaticNameplatesEnabled(),"a saved nameplates of the wrong type turns on")
check(boot({automaticNameplates=true}).db.automaticNameplates==true,"a saved automatic nameplates true is kept")
check(boot({automaticNameplates=false}).db.automaticNameplates==false,"a saved automatic nameplates false is kept")
check(boot({automaticNameplates="x"}).db.automaticNameplates==nil,"a saved automatic nameplates of the wrong type is dropped")
local mouseoverOff=boot({automaticMouseover=false})
check(mouseoverOff.db.automaticMouseover==false and not mouseoverOff.manual.automaticMouseoverEnabled(),
    "a saved automatic mouseover false stays off")
check(boot({newLookNoticeSeen=1}).db.newLookNoticeSeen==nil,"a new-look notice flag that is not true is dropped for an older save")
check(boot({changelogSeen="1.0.0"}).db.changelogSeen=="1.0.0","the saved change log version is kept")
check(boot({changelogSeen=7}).db.changelogSeen==nil,"a change log version that is not a string is dropped")

-- Retry after a failed boot: one call before the boot completes throws once, and the next P.Init still reads the whole first save.
local function copy(value)
    if type(value)~="table" then return value end
    local out={}
    for key,item in pairs(value) do out[key]=copy(item) end
    return out
end
-- throwAt: UIParent, a P function (capitalized), a P.BlacklistBanner function, or a dotted path from P such as manual.init.
local function failedBoot(throwAt,retry)
    local prefs={scale=0.9,minimapAngle=100,position={point="TOP",relativePoint="TOP",x=10,y=-20},
        skipDeleteConfirmation=true,guildBlacklistDefaultWithNote=true,muteBlacklistWhispers=true,muteBlacklistPartyRaid=true,
        muteBlacklistCityTrade=true,muteBlacklistGuild=true,tooltipMembership=false,saveReminder=false,minimapButton=false,lfgHighlight=false,mailFriendSuggestions=false,automaticTarget=false,
        automaticMouseover=false,relogRefresh=false,automaticNameplates=false,newLookNoticeSeen=true,bannerOpacity=60,
        bannerPosition={x=3,y=4},alertSoundVolume=30,alertSoundEnabled=false,achievementSoundVolume=20,achievementSoundEnabled=true,
        interfaceColor="graphite",refreshReadyAt=250}
    local q,s,e=H.fresh(root,prefs,nil,{region=3,time=100})
    local thrown=0
    local function once(owner,name)
        local orig=owner[name]
        owner[name]=function(...) if thrown==0 then thrown=1; error("boom "..name) end return orig(...) end
    end
    local name=throwAt
    if throwAt=="UIParent" then name="HookScript"; once(e.UIParent,name)
    elseif throwAt:find(".",1,true) then
        local owner=q
        local parts={}
        for part in throwAt:gmatch("[^.]+") do parts[#parts+1]=part end
        name=parts[#parts]
        for i=1,#parts-1 do owner=owner[parts[i]] end
        once(owner,name)
    else once(throwAt:find("^[A-Z]") and q or q.BlacklistBanner,throwAt) end
    local ok,err=pcall(s.event,s,"ADDON_LOADED","WhoWho")
    check(not ok and tostring(err):find("boom "..name,1,true),throwAt..": the first ADDON_LOADED fails with the thrown error: "..tostring(err))
    check(thrown==1 and not q.initialized,throwAt..": the failed boot leaves P.initialized unset")
    if retry=="toggle" then check(pcall(q.Toggle),throwAt..": P.Toggle retries the boot") else s:event("ADDON_LOADED","WhoWho") end
    check(q.initialized==true and q.db==e.WhowhoPreviewDB,throwAt..": the retry completes the boot")
    local db=q.db
    for key,value in pairs({skipDeleteConfirmation=true,guildBlacklistDefaultWithNote=true,muteBlacklistWhispers=true,
        muteBlacklistPartyRaid=true,muteBlacklistCityTrade=true,muteBlacklistGuild=true,tooltipMembership=false,saveReminder=false,minimapButton=false,lfgHighlight=false,mailFriendSuggestions=false,
        automaticTarget=false,automaticMouseover=false,relogRefresh=false,automaticNameplates=false,newLookNoticeSeen=true,
        scale=0.9,minimapAngle=100}) do
        check(db[key]==value,throwAt..": after the retry "..key.." is still "..tostring(value).." (got "..tostring(db[key])..")")
    end
    check(same(db.position,{point="TOP",relativePoint="TOP",x=10,y=-20}),throwAt..": after the retry the position is kept")
    -- Keys other modules restore are kept too. The Toggle route opens the window, which clamps the refresh time, so only the event route checks it.
    for key,value in pairs({bannerOpacity=60,alertSoundVolume=30,alertSoundEnabled=false,achievementSoundVolume=20,
        achievementSoundEnabled=true,interfaceColor="graphite"}) do
        check(db[key]==value,throwAt..": after the retry "..key.." is still "..tostring(value).." (got "..tostring(db[key])..")")
    end
    check(same(db.bannerPosition,{x=3,y=4}),throwAt..": after the retry the banner position is kept")
    if retry~="toggle" then check(db.refreshReadyAt==250,throwAt..": after the retry the refresh time is kept (got "..tostring(db.refreshReadyAt)..")") end
    local kept=copy(db)
    q.manual.alertSound.setVolume(55)
    check(e.WhowhoPreviewDB.alertSoundVolume==55 and pcall(q.Toggle) and e.WhowhoPreviewDB==q.db,
        throwAt..": a setting changed after the retry reaches the saved variable")
    return kept
end
failedBoot("SavedSettings.restore","event")
failedBoot("SavedSettings.restore","toggle")
failedBoot("SetInterfaceColor","event")
failedBoot("SetInterfaceColor","toggle")
failedBoot("InitLanguage","event")
failedBoot("setOpacity","event")
failedBoot("savedPosition","toggle")
failedBoot("UIParent","event")
for _,site in ipairs({"manual.alertSound.setVolume","manual.alertSound.setEnabled","manual.achievementSound.setVolume",
    "manual.achievementSound.setEnabled","manual.batchRefresh.restore","manual.init","manual.encounterLedger.init"}) do
    failedBoot(site,"event")
    failedBoot(site,"toggle")
end
-- The saved variable keeps the loaded table until the restores finish, so the keys other modules restore survive a throw on the first call.
-- The banner default comes from a clean boot, not a copy of the constant.
local defaultBannerOpacity
do
    local q,s=H.fresh(root,{},nil,{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho")
    defaultBannerOpacity=q.db.bannerOpacity
end
check(type(defaultBannerOpacity)=="number" and defaultBannerOpacity~=60,"a clean boot gives a banner opacity default that differs from the saved 60")
local early=failedBoot("SetInterfaceColor","event")
check(early.bannerOpacity==60,"the retry keeps the saved banner opacity")
check(same(early.bannerPosition,{x=3,y=4}),"the retry keeps the saved banner position")
check(early.alertSoundVolume==30,"the retry keeps the saved alert sound volume")
check(early.alertSoundEnabled==false,"the retry keeps the saved alert sound switch")
check(early.refreshReadyAt==250,"the retry keeps the saved refresh time")

-- A boot that never completes leaves the loaded table as the saved variable, unchanged: this is what logout writes.
local kept={scale=0.9,skipDeleteConfirmation=true,bannerOpacity=60,alertSoundVolume=30,refreshReadyAt=250,interfaceColor="graphite",lastVersion="0.9"}
for _,site in ipairs({"SetInterfaceColor","ledger"}) do
    local given=copy(kept)
    local q,s,e=H.fresh(root,given,nil,{region=3,time=100})
    if site=="ledger" then q.manual.encounterLedger.init=function() error("boom") end else q[site]=function() error("boom") end end
    pcall(s.event,s,"ADDON_LOADED","WhoWho"); pcall(q.Toggle); pcall(q.Toggle)
    check(not q.initialized and rawequal(e.WhowhoPreviewDB,given) and same(given,kept),site..": a boot that never completes keeps the loaded save")
end

-- A fresh install whose first boot throws stays a fresh install on the retry: no new-look notice, not a veteran.
for _,site in ipairs({"SetInterfaceColor","ledger","manual"}) do
    local q,s,e=H.fresh(root,nil,nil,{region=3,time=100})
    local owner,name=q,site
    if site=="ledger" then owner,name=q.manual.encounterLedger,"init" end
    if site=="manual" then owner,name=q.manual,"init" end
    local orig,thrown=owner[name],false
    owner[name]=function(...) if not thrown then thrown=true; error("boom") end return orig(...) end
    check(not pcall(s.event,s,"ADDON_LOADED","WhoWho") and thrown,site..": the first boot of a fresh install fails")
    check(pcall(q.Toggle) and q.initialized and q.db==e.WhowhoPreviewDB,site..": the retry completes the boot")
    check(q.db.newLookNoticeSeen==true and not q.NewLookNotice.waiting(),site..": a fresh install gets no new-look notice after a retry")
    check(e.WhowhoAchievementDB and e.WhowhoAchievementDB.veteran==false,site..": a fresh install is not recorded as a veteran after a retry")
end

-- The roster rebuild after the ledger loads is a boot step: a throw there is reported, the boot completes, and a fresh
-- install stays a fresh install (a failed boot after the ledger save is non-empty would make the retry count it a veteran).
do
    local q,s,e=H.fresh(root,nil,nil,{region=3,time=100})
    local reports={}
    s.errorHandler=function(err) reports[#reports+1]=err end
    local refresh,thrown=q.manual.refresh,false
    q.manual.refresh=function(...) if not thrown then thrown=true; error("boom") end return refresh(...) end
    check(pcall(s.event,s,"ADDON_LOADED","WhoWho") and thrown and q.initialized,"a throwing roster rebuild does not fail the boot")
    check(#reports==1 and tostring(reports[1]):find("boom",1,true),"a throwing roster rebuild is reported once")
    check(q.db.newLookNoticeSeen==true and e.WhowhoAchievementDB and e.WhowhoAchievementDB.veteran==false,"a fresh install stays one after a throwing rebuild")
    check(q.Launcher.button~=nil,"the steps after the rebuild still ran")
end

-- A boot that re-enters P.Init midway still ends with the saved variable as the table the setters wrote (P.db).
do
    local q,s,e=H.fresh(root,copy(kept),nil,{region=3,time=100})
    local init,nested=q.manual.encounterLedger.init,false
    q.manual.encounterLedger.init=function(...)
        if not nested then nested=true; q.Toggle() end
        return init(...)
    end
    check(pcall(s.event,s,"ADDON_LOADED","WhoWho") and nested,"a boot that re-enters P.Init completes")
    check(q.initialized and q.db==e.WhowhoPreviewDB and q.db.bannerOpacity==60,"a boot that re-enters P.Init keeps P.db as the saved variable")
end

-- A throw after the boot is marked done is reported and the boot finishes, so P.db is the saved variable and the session's changes are saved.
do
    local q,s,e=H.fresh(root,copy(kept),nil,{region=3,time=100})
    local reports={}
    s.errorHandler=function(err) reports[#reports+1]=err end
    q.BlacklistBanner.installSightings=function() error("boom") end
    check(pcall(s.event,s,"ADDON_LOADED","WhoWho"),"a throwing install after the commit point does not fail the boot")
    check(#reports==1 and tostring(reports[1]):find("boom",1,true),"a throwing install after the commit point is reported once")
    check(q.initialized==true and q.db==e.WhowhoPreviewDB and q.db.bannerOpacity==60,"a throwing install after boot keeps P.db saved")
    check(q.Launcher.button~=nil and e.WhowhoAchievementDB~=nil,"the steps after a throwing install still ran")
    q.manual.alertSound.setVolume(55)
    check(e.WhowhoPreviewDB.alertSoundVolume==55,"a setting changed after a throwing install reaches the saved variable")
    check(pcall(q.Toggle) and q.Shell.window:IsShown(),"the window opens after a throwing install")
end

-- importMarks: only positive whole ids with true are kept; absent when empty; hover and import helpers.
do
    check(restore({}).importMarks==nil and restore({importMarks={}}).importMarks==nil,"no marks: the key is absent")
    check(same(restore({importMarks={[3]=true,[7]=true}}).importMarks,{[3]=true,[7]=true}),"valid marks are kept")
    local junk={[1]=true,[2]=false,[3]="yes",[4]=1,[0]=true,[-5]=true,[1.5]=true,[9007199254740991]=true,[1e300]=true,abc=true,[5]={}}
    check(same(restore({importMarks=junk}).importMarks,{[1]=true}),"only positive whole ids with true survive")
    check(restore({importMarks="x"}).importMarks==nil and restore({importMarks=5}).importMarks==nil and restore({importMarks={[2]=false}}).importMarks==nil,
        "not a table, or no valid mark: absent")
    local saved={[4]=true}
    check(restore({importMarks=saved}).importMarks~=saved,"the saved table is copied, not shared")
    restore({importMarks={[3]=true,[7]=true}})
    check(R.importMarked(3) and R.importMarked(7) and not R.importMarked(4) and not R.importMarked(nil),"importMarked reads the marks")
    R.clearImportMark(3)
    check(not R.importMarked(3) and R.importMarked(7),"clearImportMark drops one mark")
    R.clearImportMark(99)
    R.clearImportMark(7)
    check(p.db.importMarks==nil and not R.importMarked(7),"the last mark takes the table with it")
    R.markImported({5,6},function() return true end)
    check(same(p.db.importMarks,{[5]=true,[6]=true}),"markImported adds marks")
    R.markImported({8},function(id) return id~=5 end)
    check(same(p.db.importMarks,{[6]=true,[8]=true}),"markImported drops marks of entries that are gone")
    R.markImported({},function() return false end)
    check(p.db.importMarks==nil,"no mark is left: the key is absent")
    p.db=nil
    check(not R.importMarked(1) and pcall(R.clearImportMark,1) and pcall(R.markImported,{1},function() return true end),"no settings table: nothing to read, nothing to throw")
    restore({})
end

print(("RESULT saved settings %d checks passed"):format(count))
