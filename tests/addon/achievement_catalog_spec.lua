-- Catalog data: frozen ids, targets, rule names and the French text of every title and rule line.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local p=H.fresh(root,nil,nil,{region=3,time=100})
local C,R=p.AchievementCatalog,p.AchievementRules
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local FROZEN={
    "whowho.new-chapter","whowho.thanks","whowho.test-banner","whowho.test-sound","whowho.true-colors","whowho.whats-up-doc",
    "class.mage","class.paladin","class.rogue","class.shaman","class.priest","class.warrior",
    "class.druid","class.warlock","class.hunter","class.reunion",
    "friend.hello-stranger","friend.small-world","friend.fellowship","friend.booked-solid",
    "friend.around-azeroth","friend.what-are-the-odds","friend.tank","friend.healer","friend.dps","friend.trinity",
    "blacklist.taking-names","blacklist.little-black-book","blacklist.not-you-again","blacklist.guild-remembers",
    "blacklist.everywhere","blacklist.most-wanted","blacklist.nothing-personal","blacklist.forgive",
    "blacklist.complicated","blacklist.fool-me-twice",
}
local PENDING={["blacklist.nothing-personal"]=true}

check(#FROZEN==36 and #C.list==36,"36 rows")
local lookups=0
for _,row in pairs(C.byId) do lookups=lookups+1; check(C.byId[row.id]==row,"by-id lookup returns the row") end
check(lookups==36,"by-id lookup has no extra or missing rows")
for i,id in ipairs(FROZEN) do
    check(C.list[i].id==id,"id "..i.." is "..id.." not "..tostring(C.list[i].id))
    check(C.byId[id]==C.list[i],"lookup of "..id)
end

local SECTION={whowho="whowho",class="classes",friend="friends",blacklist="blacklist"}
local texts,lines={},{}
for i,row in ipairs(C.list) do
    local id=row.id
    check(SECTION[id:match("^(%a+)%.")]==row.section,id.." section")
    check(type(row.target)=="number" and row.target%1==0,id.." target is an integer")
    check(row.target>=1,id.." target at least 1")
    check(type(row.art)=="string" and row.art:match("^[a-z]+/[a-z0-9-]+$"),id.." art path")
    check(type(row.title)=="string" and row.title~="" and not texts[row.title],id.." unique title")
    check(type(row.line)=="string" and row.line~="" and not lines[row.line],id.." unique rule line")
    texts[row.title],lines[row.line]=true,true
    check(p.localeFr[row.title] and p.localeFr[row.title]~="" and p.localeFr[row.title]~=row.title,id.." French title")
    check(p.localeFr[row.line] and p.localeFr[row.line]~="" and p.localeFr[row.line]~=row.line,id.." French rule line")
    if PENDING[id] then
        check(type(row.pending)=="string" and row.pending~="","pending row "..id.." names its signal")
        check(row.rule==nil and row.arg==nil,"pending row "..id.." has no rule")
        check(not R.listens(row,"roster") and not R.listens(row,"encounter") and not R.listens(row,"load"),"pending row "..id.." listens to nothing")
    else
        check(row.pending==nil,id.." is not pending")
        local rule=R.rules[row.rule]
        check(type(rule)=="table","rule "..tostring(row.rule).." of "..id.." exists")
        check((rule.measure~=nil)~=(rule.key~=nil),id.." rule is a measure or a key, not both")
    end
end

-- Pending rows: signal and target.
local SIGNAL={["blacklist.nothing-personal"]="duels"}
for id in pairs(PENDING) do
    check(C.byId[id].pending==SIGNAL[id],id.." signal "..SIGNAL[id])
    check(C.byId[id].target==1,id.." pending target")
end

-- Target literals of the design.
local TARGET={["class.reunion"]=9,["friend.booked-solid"]=25,["friend.trinity"]=3,["friend.hello-stranger"]=1,
    ["blacklist.taking-names"]=1,["blacklist.little-black-book"]=10,["blacklist.everywhere"]=5,["blacklist.most-wanted"]=5,
    ["blacklist.not-you-again"]=1,["blacklist.guild-remembers"]=1}
for id,target in pairs(TARGET) do check(C.byId[id].target==target,id.." target "..target) end

-- Arguments: once rows pick distinct fact kinds, class and role rows name real tokens, scopes are personal or guild.
local KIND={["whowho.new-chapter"]="load",["whowho.thanks"]="load",["whowho.test-banner"]="testBanner",["whowho.test-sound"]="testSound",
    ["whowho.true-colors"]="palette",["whowho.whats-up-doc"]="changelog",["blacklist.forgive"]="blacklistRemoved"}
for id,kind in pairs(KIND) do
    check(C.byId[id].rule=="once" and C.byId[id].arg==kind,id.." listens to "..kind)
end
local seenClass,seenRole={},{}
for _,row in ipairs(C.list) do
    if row.rule=="friendClass" then
        check(p.GuildBlacklist.classes[row.arg] and not seenClass[row.arg],row.id.." class token "..tostring(row.arg))
        seenClass[row.arg]=true
    elseif row.rule=="friendRole" then
        check(({TANK=1,HEALER=1,DAMAGER=1})[row.arg] and not seenRole[row.arg],row.id.." role token "..tostring(row.arg))
        seenRole[row.arg]=true
    elseif row.rule=="metAgain" or row.rule=="zone" then
        check(row.arg=="personal" or row.arg=="guild",row.id.." scope")
    end
end
local nClass=0
for _ in pairs(seenClass) do nClass=nClass+1 end
check(nClass==9 and C.byId["class.reunion"].target==nClass,"one row per Forever class, Class Reunion needs them all")

-- Guild rows reuse the personal art.
check(C.byId["blacklist.guild-remembers"].art==C.byId["blacklist.not-you-again"].art,"guild remembers reuses art")
check(C.byId["blacklist.most-wanted"].art==C.byId["blacklist.everywhere"].art,"most wanted reuses art")

-- Wording the design overrides.
local L=p.localeFr
check(C.byId["blacklist.guild-remembers"].line=="Meet a player from your Guild Blacklist again, at least 45 min after the last time."
    and L["Meet a player from your Guild Blacklist again, at least 45 min after the last time."]=="Recroiser un joueur de la liste noire de guilde au moins 45 min après la dernière fois.","guild remembers line")
check(C.byId["blacklist.everywhere"].line=="See, target or hover blacklisted players in 5 different zones."
    and L[C.byId["blacklist.everywhere"].line]=="Voir, cibler ou survoler des joueurs de la liste noire dans 5 zones différentes.","everywhere line")
check(C.byId["blacklist.most-wanted"].line=="See, target or hover Guild Blacklist players in 5 different zones."
    and L[C.byId["blacklist.most-wanted"].line]=="Voir, cibler ou survoler des joueurs de la liste noire de guilde dans 5 zones différentes.","most wanted line")
-- Measured on the current Friends list, so earned class achievements cannot make "4/9" look wrong.
check(C.byId["class.reunion"].line=="Have a friend of every class at the same time."
    and L[C.byId["class.reunion"].line]=="Avoir en même temps un ami de chaque classe.","reunion line says at the same time")
check(C.byId["friend.trinity"].line=="Have a Tank, a Healer and a DPS friend at the same time."
    and L[C.byId["friend.trinity"].line]=="Avoir en même temps un ami tank, un ami soigneur et un ami DPS.","trinity line says at the same time")
check(C.byId["whowho.thanks"].line=="Used WhoWho before 1.0." and L["Used WhoWho before 1.0."]=="Avoir utilisé WhoWho avant la 1.0." and C.byId["whowho.thanks"].veteran==true,"thanks is a veteran row, no Ledger")
check(C.byId["whowho.new-chapter"].line=="Use WhoWho 1.0." and C.byId["whowho.new-chapter"].art=="general/whowho-1-0"
    and L["A New Chapter"]=="Un nouveau chapitre" and L["Use WhoWho 1.0."]=="Utiliser WhoWho 1.0."
    and not C.byId["whowho.new-chapter"].veteran and C.list[1]==C.byId["whowho.new-chapter"],"A New Chapter: first, for everyone, 1.0 line")
check(C.byId["whowho.true-colors"].line=="Change the WhoWho colors or theme in Settings."
    and L[C.byId["whowho.true-colors"].line]=="Changer les couleurs ou le thème de WhoWho dans les paramètres.","true colors line names the theme too")
check(L["Most Wanted"]=="Avis de recherche" and L["The Guild Remembers"]=="La guilde n’oublie pas","guild titles")

print(string.format("RESULT achievement-catalog %d passed 0 failed",count))
