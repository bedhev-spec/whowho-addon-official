-- Rules: roster summary and each named rule, on the real address book store and on fake stores.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local function session()
    local p,s=H.fresh(root,nil,nil,{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho")
    return p,p.manual.store
end
local p,store=session()
local C,R=p.AchievementCatalog,p.AchievementRules

local serial=0
local function name() serial=serial+1; return "Name"..string.char(96+serial%26+1).." Test"..math.floor(serial/26) end
local function friend(st,opts)
    opts=opts or {}
    local who,guid=opts.name or name(),"Player-"..serial
    local rec=assert(st.add({region=opts.region or 3,fullName=who,membership="friend",identityState="resolved",
        guid=guid,note="No note",role=opts.role},100))
    if opts.class then assert(st.observe(rec.id,opts.region or 3,who,guid,"Target",100,opts.class)) end
    return rec
end
local function blocked(st)
    local who=name()
    return assert(st.add({region=3,fullName=who,membership="blacklist",identityState="resolved",guid="Player-b"..serial,
        note="No note",reasonIds={"griefing"}},100))
end
local function earned(id,sum)
    local entry=C.byId[id]
    return R.rules[entry.rule].measure(sum,entry)>=entry.target
end
local function summary(st) return assert(R.summarize(st,3)) end
-- A store that serves the given records, to reach guards the real store never produces.
local function fakeStore(records)
    return {eachActive=function(_,fn) for _,r in ipairs(records) do fn(r) end return true end}
end

-- Empty book: nothing earned, no record counted.
local sum=summary(store)
check(sum.friends==0 and sum.blacklist==0 and sum.classCount==0 and sum.roleCount==0,"empty summary")
for _,row in ipairs(C.list) do
    if row.rule and R.rules[row.rule].measure then check(not earned(row.id,sum),row.id.." not earned on an empty book") end
end
check(R.summarize(nil,3)==nil and R.summarize({},3)==nil,"unreadable store gives no summary")
check(R.summarize(store,nil)==nil and R.summarize(store,0)==nil,"invalid region gives no summary")

-- Friend count: 1 and 25.
for i=1,24 do friend(store) end
sum=summary(store)
check(sum.friends==24 and earned("friend.hello-stranger",sum) and not earned("friend.booked-solid",sum),"24 friends: not booked solid")
friend(store)
sum=summary(store)
check(sum.friends==25 and earned("friend.booked-solid",sum),"25 friends: booked solid")

-- Blacklist count: 1 and 10; blacklisted players are not friends.
p,store=session(); C,R=p.AchievementCatalog,p.AchievementRules
blocked(store)
sum=summary(store)
check(sum.blacklist==1 and sum.friends==0,"one entry")
check(earned("blacklist.taking-names",sum) and not earned("blacklist.little-black-book",sum) and not earned("friend.hello-stranger",sum),"first entry only")
for i=1,8 do blocked(store) end
check(not earned("blacklist.little-black-book",summary(store)),"9 entries: not yet")
blocked(store)
check(earned("blacklist.little-black-book",summary(store)),"10 entries")

-- One class earns only its own row; 8 classes are not a reunion, 9 are.
local CLASSES={"MAGE","PALADIN","ROGUE","SHAMAN","PRIEST","WARRIOR","DRUID","WARLOCK","HUNTER"}
for _,class in ipairs(CLASSES) do
    p,store=session(); C,R=p.AchievementCatalog,p.AchievementRules
    friend(store,{class=class})
    sum=summary(store)
    for _,other in ipairs(CLASSES) do
        check(earned("class."..other:lower(),sum)==(other==class),class.." friend credits only class."..other:lower())
    end
    check(not earned("class.reunion",sum),"one class is not a reunion")
end
p,store=session(); C,R=p.AchievementCatalog,p.AchievementRules
for i=1,8 do friend(store,{class=CLASSES[i]}) end
friend(store,{class="DEATHKNIGHT"})
friend(store,{class="MAGE"})
sum=summary(store)
check(sum.classCount==8 and not earned("class.reunion",sum),"8 Forever classes, an unlisted class and a repeat: no reunion")
friend(store,{class=CLASSES[9]})
check(earned("class.reunion",summary(store)),"9 classes: reunion")

-- Class not in the Forever list gives no credit; the list is read at call time.
p,store=session(); C,R=p.AchievementCatalog,p.AchievementRules
friend(store,{class="DEATHKNIGHT"}); friend(store,{class="MAGE"})
sum=summary(store)
check(sum.classCount==1 and sum.classes.MAGE and not sum.classes.DEATHKNIGHT,"unlisted class ignored")
local forever=p.GuildBlacklist.classes
p.GuildBlacklist.classes={DEATHKNIGHT=true}
sum=summary(store)
p.GuildBlacklist.classes=forever
check(sum.classCount==1 and sum.classes.DEATHKNIGHT and not sum.classes.MAGE,"class list read at call time")

-- Roles.
p,store=session(); C,R=p.AchievementCatalog,p.AchievementRules
friend(store,{role="TANK"})
sum=summary(store)
check(earned("friend.tank",sum) and not earned("friend.healer",sum) and not earned("friend.dps",sum),"tank only")
friend(store,{role="HEALER"})
sum=summary(store)
check(earned("friend.healer",sum) and not earned("friend.dps",sum) and not earned("friend.trinity",sum),"two roles are not a trinity")
friend(store,{role="DAMAGER"})
sum=summary(store)
check(earned("friend.dps",sum) and earned("friend.trinity",sum) and sum.roleCount==3,"trinity")
p,store=session(); C,R=p.AchievementCatalog,p.AchievementRules
friend(store); friend(store,{role="TANK"}); friend(store,{role="TANK"})
check(summary(store).roleCount==1,"a role counts once")

-- Drafts, one-part names and other regions give no credit (real store).
p,store=session(); C,R=p.AchievementCatalog,p.AchievementRules
assert(store.add({fullName="Draftname",membership="friend",identityState="unresolved",note="No note",role="TANK"},100))
assert(store.add({fullName="Draftbl",membership="blacklist",identityState="unresolved",note="No note",reasonIds={"griefing"}},100))
friend(store,{region=4,role="HEALER",class="MAGE"})
local solo=assert(store.add({region=3,fullName="Solo",membership="friend",identityState="resolved",guid="Player-solo",
    note="No note",role="DAMAGER"},100))
assert(store.observe(solo.id,3,"Solo","Player-solo","Target",100,"ROGUE"))
sum=summary(store)
check(sum.friends==0 and sum.blacklist==0 and sum.classCount==0 and sum.roleCount==0,"draft, one-part name and region 4 give nothing")
friend(store,{role="TANK",class="PRIEST"})
sum=summary(store)
check(sum.friends==1 and earned("class.priest",sum) and earned("friend.tank",sum),"the region 3 friend still counts")
local seen=R.summarize(store,4)
check(seen.friends==1 and seen.classes.MAGE and not seen.classes.PRIEST,"region 4 sees its own friend only")

-- Guards a real store cannot produce: matching region on a draft, one-part name, blacklist class and role.
local function rec(extra)
    local r={region=3,membership="friend",identityState="resolved",fullName="Fake One",role="TANK",
        lastKnown={class={value="MAGE"}}}
    for k,v in pairs(extra) do if v=="nil" then r[k]=nil else r[k]=v end end
    return r
end
local function counted(extra) return R.summarize(fakeStore({rec(extra)}),3).friends==1 end
check(counted({}),"fake record counts")
check(not counted({identityState="unresolved"}),"unresolved with a region gives no credit")
check(not counted({fullName="Solo"}),"one-part name gives no credit")
check(not counted({fullName="nil"}),"missing name gives no credit")
check(not counted({region=4}),"other region gives no credit")
check(not counted({region="nil"}),"missing region gives no credit")
check(not counted({membership="other"}),"unknown membership gives no credit")
sum=R.summarize(fakeStore({rec({membership="other"})}),3)
check(sum.friends==0 and sum.blacklist==0 and sum.classCount==0 and sum.roleCount==0,"unknown membership is neither friend nor blacklist")
sum=R.summarize(fakeStore({rec({membership="blacklist"})}),3)
check(sum.blacklist==1 and sum.friends==0 and sum.classCount==0 and sum.roleCount==0,"blacklist entry gives no class or role")
sum=R.summarize(fakeStore({rec({lastKnown="bad"}),rec({lastKnown={class="MAGE"}}),rec({lastKnown={class={value=7}}}),
    rec({lastKnown={class={value="MAGE"}},role="BOSS"}),"junk"}),3)
check(sum.friends==4 and sum.classCount==1 and sum.roleCount==1,"unreadable class and role shapes are skipped")
for _,token in ipairs({"DPS","NONE","tank","DAMAGER "}) do
    sum=R.summarize(fakeStore({rec({role=token,lastKnown="nil"})}),3)
    check(sum.friends==1 and sum.roleCount==0 and not earned("friend.tank",sum) and not earned("friend.dps",sum),"role token "..token.." gives no credit")
end
check(R.summarize({eachActive=function() return nil,"invalid_region" end},3)==nil,"failed pass gives no summary")
check(R.summarize({eachActive=function(_,fn) fn(rec({})) return false end},3)==nil,"stopped pass gives no summary")

-- Facts: once.
local function fact(kind,extra)
    local f={kind=kind,region=3}
    for k,v in pairs(extra or {}) do f[k]=v end
    return f
end
local function key(id,f)
    local entry=C.byId[id]
    return R.rules[entry.rule].key(f,entry)
end
for id,kind in pairs({["whowho.thanks"]="load",["whowho.test-banner"]="testBanner",["whowho.test-sound"]="testSound",
    ["whowho.true-colors"]="palette",["whowho.whats-up-doc"]="changelog",["blacklist.forgive"]="blacklistRemoved"}) do
    check(key(id,fact(kind))~=nil,id.." has a key")
    for _,other in ipairs({"load","testBanner","testSound","palette","changelog","blacklistRemoved","roster","encounter"}) do
        check(R.listens(C.byId[id],other)==(other==kind),id.." listens only to "..kind)
    end
end

-- Facts: metAgain keeps personal and guild apart.
local AGAIN_P,AGAIN_G="blacklist.not-you-again","blacklist.guild-remembers"
check(key(AGAIN_P,fact("encounter",{again=true}))~=nil,"personal again")
check(key(AGAIN_P,fact("encounter",{again=true,guild=false}))~=nil,"personal again, guild false")
check(key(AGAIN_P,fact("encounter",{again=true,guild=true}))==nil,"guild again is not personal")
check(key(AGAIN_G,fact("encounter",{again=true,guild=true}))~=nil,"guild again")
check(key(AGAIN_G,fact("encounter",{again=true}))==nil,"personal again is not guild")
check(key(AGAIN_P,fact("encounter",{again=false}))==nil and key(AGAIN_G,fact("encounter",{guild=true}))==nil,"no again, no key")
check(key(AGAIN_P,fact("encounter",{again=true,guild=true}))==nil,"scope mismatch both ways")
check(R.rules.metAgain.key(fact("encounter",{again=true}),{arg="other"})==nil,"unknown scope gives nothing")

-- Facts: zone needs the near flag, a text zone and the matching scope.
local ZONE_P,ZONE_G="blacklist.everywhere","blacklist.most-wanted"
check(key(ZONE_P,fact("encounter",{zone="Elwynn Forest",near=true}))=="Elwynn Forest","personal zone key")
check(key(ZONE_G,fact("encounter",{zone="Elwynn Forest",near=true,guild=true}))=="Elwynn Forest","guild zone key")
check(key(ZONE_P,fact("encounter",{zone="Elwynn Forest",near=true,guild=true}))==nil,"guild zone is not personal")
check(key(ZONE_G,fact("encounter",{zone="Elwynn Forest",near=true}))==nil,"personal zone is not guild")
check(key(ZONE_P,fact("encounter",{zone="Elwynn Forest"}))==nil,"roster-only row gives no zone")
check(key(ZONE_P,fact("encounter",{zone="Elwynn Forest",near=false}))==nil,"near false gives no zone")
check(key(ZONE_P,fact("encounter",{near=true}))==nil,"nil zone gives no key")
check(key(ZONE_P,fact("encounter",{zone="",near=true}))==nil,"empty zone gives no key")
check(key(ZONE_P,fact("encounter",{zone=12,near=true}))==nil,"non-text zone gives no key")

-- Listening: each named rule hears only its own kind.
for _,row in ipairs(C.list) do
    if row.rule then
        local kinds={}
        for kind in pairs({roster=1,encounter=1,load=1,testBanner=1,testSound=1,palette=1,changelog=1,blacklistRemoved=1,friendGroup=1,friendSeen=1,other=1}) do
            if R.listens(row,kind) then kinds[#kinds+1]=kind end
        end
        local want=(R.rules[row.rule].measure and "roster") or (row.rule=="once" and row.arg) or (R.rules[row.rule].kinds.friendSeen and "friendSeen") or "encounter"
        check(#kinds==1 and kinds[1]==want,row.id.." listens only to "..want)
    end
end
check(not R.listens(nil,"roster") and not R.listens({rule="nope"},"roster"),"unknown rule listens to nothing")

print(string.format("RESULT achievement-rules %d passed 0 failed",count))
