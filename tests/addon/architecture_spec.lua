-- Keeps dependencies one-way: a module may use its own layer or a lower one (core < ports < services < UI < composition).
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local layers={}
for layer,names in ipairs({
    "Signals SavedSettings Locale LocaleFr LocaleDe CharacterName GuildBlacklistName LfgMatch SavedStanding AddressBook GuildBlacklistDetails AchievementCatalog AchievementRules AchievementStore GroupStore EncounterModel GroupModel RosterModel WhoResult Changelog LayoutMetrics",
    "NativeRead BlacklistTransfer UnitReader LfgRead BattleNetFriends GuildRosterRead",
    "ManualAddressBook TargetCheck NameplateCheck PlayerEvidence RosterRefresh RelogCycle BatchRefresh WhoLookup EncounterLedger GuildBlacklist GuildBlacklistActions GuildLeaderboard BlacklistSightingRead BlacklistParty BlacklistPlates BlacklistSightings BlacklistChatMute BlacklistGuard AutomaticChecks Achievements FriendGroup GroupRecorder FriendZones FriendInvite AlertSound",
    "Theme Typography Buttons Fields ListWidgets ForeverSkin ForeverSkinControls ForeverSkinBanners RosterRows RosterFilters BlacklistBanner SettingsControls SettingsTransfer Settings AchievementBannerFx AchievementBanner SaveReminder EditorDialog RosterDelete RosterActions BatchRefreshControls Shell RecordDetail Layout Launcher GameOptions NewLookNotice EncounterDetail EncounterPane GroupDetail GroupClear GroupPane AchievementPane LeaderboardPane PlayerMenu PlayerTooltip LfgPanel LfgHighlight MailSuggest",
    "Bootstrap",
}) do for name in names:gmatch("%S+") do layers[name]=layer end end

-- Known upward references ("File>Module"); remove an entry when the reference goes away.
local allowed={}
for entry in ([[
AchievementRules>GuildBlacklist EncounterModel>Typography Locale>NativeRead
GuildBlacklistDetails>ManualAddressBook GuildRosterRead>ManualAddressBook WhoResult>ManualAddressBook WhoResult>NativeRead
ManualAddressBook>BlacklistBanner GuildBlacklist>BlacklistBanner BlacklistSightings>BlacklistBanner BlacklistGuard>BlacklistBanner
Launcher>Bootstrap
]]):gmatch("%S+") do allowed[entry]=true end

-- Fengari has no file reading: node writes every source as one Lua table.
local addon=assert(os.getenv("WHOWHO_ADDON_ROOT"))
local dump=os.tmpname()
local js="const f=require('fs'),d=process.argv[1],o=['return {'];"
    .."for(const n of f.readdirSync(d).filter(function(n){return n.endsWith('.lua')}))"
    .."o.push('['+JSON.stringify(n)+']=[=====['+f.readFileSync(d+'/'+n,'utf8')+']=====],');"
    .."o.push('}');f.writeFileSync(process.argv[2],o.join(String.fromCharCode(10)))"
check(os.execute('node -e "'..js..'" "'..addon..'" "'..dump..'"'),"node writes the source dump")
local loaded,sources=pcall(dofile,dump)
os.remove(dump)
check(loaded,"the source dump loads")

local order={}
for line in (os.getenv("WHOWHO_PREVIEW_TOC").."\n"):gmatch("([^\r\n]*)[\r\n]+") do
    local file=line:match("^%s*(%a%w*)%.lua%s*$")
    if file then
        order[#order+1]=file
        check(layers[file],file.." is listed in the TOC but has no layer")
        check(sources[file..".lua"],file.." is listed in the TOC but missing on disk")
    end
end
for file in pairs(layers) do
    local listed=false
    for _,name in ipairs(order) do listed=listed or name==file end
    check(listed,file.." has a layer but is not in the TOC")
end

local function code(file) return (sources[file..".lua"]:gsub("%-%-[^\n]*","")) end
local ownerOf,ownerOfManual={},{}
-- Names a file assigns on a namespace: "X.a=", "X.a,X.b=" or "function X.a".
local function exports(text,prefix,map,file)
    local function claim(name) if not map[name] then map[name]=file end end
    for name in text:gmatch("function%s+"..prefix.."%.([%w_]+)") do claim(name) end
    for line in (text.."\n"):gmatch("([^\n]*)\n") do
        for statement in (";"..line):gmatch(";([^;]*)") do
            local lhs=statement:match("^%s*([%a_][%w_%.,%s]*)=[^=]")
            -- A write to a field of a name ("P.db.x=") does not claim the name.
            for name in (lhs or ""):gmatch("%f[%w_]"..prefix.."%.([%w_]+)%f[^%w_.]") do claim(name) end
        end
    end
end
-- True when the file binds A to the manual namespace (any "local ... A ... = ... .manual" line).
local function aliasesManual(text)
    for line in text:gmatch("[^\n]+") do
        local left,right=line:match("^%s*local%s+([^=]-)=(.*)")
        if left and right:find("%.manual%f[%W]") and left:find("%f[%w_]A%f[%W]") then return true end
    end
end
for _,file in ipairs(order) do
    local text=code(file)
    exports(text,"P",ownerOf,file)
    exports(text,"WhowhoPreview",ownerOf,file)
    -- A is the manual namespace: ManualAddressBook and Bootstrap define on it, other files register sub-modules.
    if file=="ManualAddressBook" or aliasesManual(text) then
        exports(text,"A",ownerOfManual,file)
    end
end

-- Usable from any layer: text helpers; P.manual is the shared namespace ports and services hang on until it is split.
local free={L=true,Plural=true,InitLanguage=true,version=true,manual=true}
local seen={}
for _,file in ipairs(order) do
    local text=code(file)
    local found={}
    local function use(map,name)
        local owner=map[name]
        if owner and owner~=file and not free[name] then found[owner]=true end
    end
    for name in text:gmatch("%f[%w_]P%.([%w_]+)") do use(ownerOf,name) end
    for name in text:gmatch("%f[%w_]WhowhoPreview%.([%w_]+)") do use(ownerOf,name) end
    if aliasesManual(text) then
        for name in text:gmatch("%f[%w_]A%.([%w_]+)") do use(ownerOfManual,name) end
    end
    for name in text:gmatch("%f[%w_]P%.manual%.([%w_]+)") do use(ownerOfManual,name) end
    for owner in pairs(found) do
        local key=file..">"..owner
        if layers[owner]>layers[file] then
            seen[key]=true
            check(allowed[key],key.." depends on a higher layer")
        end
    end
end
for key in pairs(allowed) do check(seen[key],key.." is allowed but no longer occurs; remove it") end

-- Every emitted signal has a subscriber and the reverse; a name must be a literal so a typo cannot hide.
local emitted,subscribed={},{}
for _,file in ipairs(order) do
    if file~="Signals" then
        local text=code(file)
        local emits,ons=0,0
        for name in text:gmatch("Signals%.emit%s*[,%(]%s*\"([%w_]+)\"") do emitted[name]=true; emits=emits+1 end
        for name in text:gmatch("Signals%.on%s*%(%s*\"([%w_]+)\"") do subscribed[name]=true; ons=ons+1 end
        local _,allEmits=text:gsub("Signals%.emit","")
        local _,allOns=text:gsub("Signals%.on","")
        check(emits==allEmits,file.." passes every Signals.emit a literal name")
        check(ons==allOns,file.." passes every Signals.on a literal name")
    end
end
check(next(emitted)~=nil,"the scan finds emitted signals")
for name in pairs(emitted) do check(subscribed[name],"signal "..name.." is emitted but never subscribed") end
for name in pairs(subscribed) do check(emitted[name],"signal "..name.." is subscribed but never emitted") end

-- Size report: informs the split decisions, asserts nothing.
local sizes,longest={},{}
for _,file in ipairs(order) do
    local n=0
    local start,name
    for line in (sources[file..".lua"].."\n"):gmatch("([^\n]*)\n") do
        n=n+1
        local fn=line:match("^function%s+([%w_.:]+)") or line:match("^local%s+function%s+([%w_]+)")
        if fn then start,name=n,fn end
        if start and line:match("^end%f[%W]") then
            longest[#longest+1]={n=n-start+1,at=file..":"..name}
            start=nil
        end
    end
    sizes[#sizes+1]={n=n,at=file}
end
local function top(list)
    table.sort(list,function(a,b) return a.n>b.n end)
    local out={}
    for i=1,math.min(5,#list) do out[i]=list[i].at.." "..list[i].n end
    return table.concat(out,", ")
end
-- Raw pcall is for questions to the client, where a failure is a normal answer. WhoWho's own code goes through P.Signals.try, which
-- reports a failure. Each file has an exact number of raw pcall (comments and strings excluded); a file not listed has none.
-- Signals and NativeRead are where pcall belongs. Replacing one raw call with another in the same file is not noticed.
local rawPcall={}
for file,n in ([[
AchievementBanner=8 AchievementBannerFx=5 Achievements=2 AddressBook=1 AlertSound=1 AutomaticChecks=1 BatchRefresh=1 BlacklistBanner=6
BlacklistChatMute=1 BlacklistGuard=6 BlacklistSightingRead=1 BlacklistSightings=2 BlacklistTransfer=1 Bootstrap=9 EditorDialog=1
EncounterPane=1 Fields=1 ForeverSkin=2 ForeverSkinBanners=1 FriendGroup=2 FriendInvite=4 GameOptions=3 GroupPane=1 GroupRecorder=4 GuildBlacklist=7 GuildBlacklistActions=1 GuildLeaderboard=1
GuildRosterRead=2 LfgHighlight=9 LfgPanel=1 MailSuggest=3 ManualAddressBook=2 NameplateCheck=1 NativeRead=4 NewLookNotice=2 PlayerEvidence=2 PlayerMenu=2
PlayerTooltip=6 RelogCycle=4 RosterActions=2 RosterDelete=2 RosterRefresh=5 SaveReminder=2 Settings=1 Shell=6 Signals=7 TargetCheck=12
Theme=10 Typography=6 UnitReader=2 WhoLookup=15 WhoResult=2
]]):gmatch("(%w+)=(%d+)") do rawPcall[file]=tonumber(n) end
for _,file in ipairs(order) do
    local text=" "..code(file):gsub('"[^"\n]*"','""'):gsub("'[^'\n]*'","''")
    local _,found=text:gsub("[^%w_.]pcall%f[^%w_]","")
    local allowed=rawPcall[file] or 0
    check(found==allowed,file.." has "..found.." raw pcall, the list allows "..allowed
        ..": a call to your own code goes through P.Signals.try (it reports a failure); a question to the client may stay a pcall, then change the list")
end
for file in pairs(rawPcall) do check(layers[file],file.." is in the pcall list but is not a module") end

print("largest files: "..top(sizes))
print("longest top-level functions: "..top(longest))

print(("RESULT architecture %d checks passed"):format(count))
