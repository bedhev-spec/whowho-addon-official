-- Simulated widgets and native reads. Real game defaults and placement need client validation.
-- Banner polish: reasons capped at two plus "+N"; class-coloured live names.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh,shown=T.check,T.fresh,T.shown

local all={"griefing","sabotage","ninja_looting","camping","harassment","fraud","spam","other"}
local function take(n) return {table.unpack(all,1,n)} end

local function liveText(ids,french)
    local p,s,e=fresh()
    if french then e.GetLocale=function() return "frFR" end; p.InitLanguage() end
    s:add("Reason Person","rp",ids)
    s:set("target","Reason Person","rp",true)
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live),"the live banner opens for "..#ids.." reasons")
    return live.reasons:GetText()
end

do
    local _,_,_,A=fresh()
    check(A.reasonText({}," · ",2)=="" and A.reasonText(nil," · ",2)=="","no valid reasons give an empty text")
    check(A.reasonText(take(3)," · ")==A.reasonText(take(3)," · ",nil) and not A.reasonText(take(3)," · "):find("+",1,true),
        "without a limit every reason stays")
    check(liveText(take(1))=="Griefing","one reason shows alone")
    check(liveText(take(2))=="Griefing · Gameplay sabotage","two reasons show without a count")
    check(liveText(take(3))=="Griefing · Gameplay sabotage · +1","three reasons show two and +1")
    check(liveText(take(8))=="Griefing · Gameplay sabotage · +6","eight reasons show two and +6")
    check(liveText(take(1),true)=="Comportement nuisible","French one reason")
    check(liveText(take(2),true)=="Comportement nuisible · Sabotage de jeu","French two reasons")
    check(liveText(take(3),true)=="Comportement nuisible · Sabotage de jeu · +1","French three reasons")
    check(liveText(take(8),true)=="Comportement nuisible · Sabotage de jeu · +6","French eight reasons")
end

-- Guild entries keep their source prefix and cap only the reasons.
do
    local p,s,e=fresh()
    local key=p.GuildBlacklistName.Key
    p.GuildBlacklist.bannerLookup=function()
        return function(name)
            if key(name)==key("Guild Person") then return "guild:1","Griefing · Gameplay sabotage · Ninja looting · Repeated camping",take(4) end
        end
    end
    e.IsControlKeyDown=function() return true end
    s:set("target","Guild Person","gp",true)
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and live.reasons:GetText()=="Guild Blacklist · Griefing · Gameplay sabotage · +2",
        "a Guild Blacklist alert caps its reasons after the source")
end

-- The Test banner and the group line keep their own text.
do
    local p,_,e=fresh()
    p.BlacklistBanner.toggleTest()
    check(e.WhowhoBlacklistTestBanner.reasons:GetText()=="Griefing · Ninja looting","the Test banner sample is unchanged")
    local p2,s,e2=fresh()
    local first=s:add("First Person","first",take(3))
    local second=s:add("Second Person","second",take(8))
    e2.IsControlKeyDown=function() return true end
    s:set("target",first.fullName,first.guid,true)
    local live=e2.WhowhoBlacklistLiveBanner
    s:set("mouseover",second.fullName,second.guid,true)
    s:tick(.25)
    s:routePointer({live},"OnMouseDown","LeftButton")
    s:tick(.18)
    check(live.more:IsShown() and live.more:GetText()=="+1 other nearby"
        and live.reasons:GetText()=="Griefing · Gameplay sabotage · +1","the group line stays unchanged")
end

-- The live name takes a known, readable class colour; everything else stays plain.
local function same(label,r,g,b)
    local c=label.textColor
    return c and c[1]==r and c[2]==g and c[3]==b
end
local function classWorld()
    local p,s,e=fresh()
    e.C_ClassColor={GetClassColor=function(class) return class=="MAGE" and {r=.4,g=.8,b=1} or class=="WARLOCK" and {r=.8,g=.6,b=1} or nil end}
    return p,s,e
end
local function sawClass(p,s,name,guid,class)
    local record=s:add(name,guid,take(2))
    if class then
        assert(p.manual.store.observeBlacklist(record.id,{region=3,name=name,guid=guid,class=class,faction="Horde",source="Target",at=100}))
        p.manual.refresh()
    end
    s:set("target",name,guid,true)
    return record
end
do
    local p,s,e=classWorld()
    sawClass(p,s,"Known Mage","km","MAGE")
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and same(live.character,p.NameColor(nil,false,"MAGE")) and not same(live.character,p.NameColor()),
        "a saved class colours the live name")
    p.BlacklistBanner.showLive("Plain Person","Griefing")
    check(same(live.character,p.NameColor()),"a reused frame does not keep the previous class colour")
    p.BlacklistBanner.showLive("Other Mage","Griefing",nil,"MAGE")
    check(same(live.character,p.NameColor(nil,false,"MAGE")),"showLive colours from the class it is given")
    p.BlacklistBanner.showLive("Odd Class","Griefing",nil,"NOTACLASS")
    check(same(live.character,p.NameColor()),"an unknown class token stays plain")
    p.BlacklistBanner.toggleTest()
    check(same(e.WhowhoBlacklistTestBanner.character,p.NameColor()),"the Test banner name stays plain")
end
do
    local p,s,e=classWorld()
    sawClass(p,s,"Unknown Class","uc")
    check(same(e.WhowhoBlacklistLiveBanner.character,p.NameColor()),"an unknown class leaves the name plain")
end
do
    local p,s,e=classWorld()
    e.C_ClassColor={GetClassColor=function() return s.secret end}
    sawClass(p,s,"Hidden Color","hc","MAGE")
    check(same(e.WhowhoBlacklistLiveBanner.character,p.NameColor()),"an unreadable class colour leaves the name plain")
end
do
    local p,s,e=classWorld()
    local key=p.GuildBlacklistName.Key
    p.GuildBlacklist.bannerLookup=function()
        return function(name)
            if key(name)==key("Guild Warlock") then return "guild:1","Griefing",take(1),"WARLOCK" end
        end
    end
    e.IsControlKeyDown=function() return true end
    s:set("target","Guild Warlock","gw",true)
    check(same(e.WhowhoBlacklistLiveBanner.character,p.NameColor(nil,false,"WARLOCK")),"a Guild Blacklist class colours the live name")
end

-- First-ever sighting: no stored class yet, the live unit read colours the banner and is saved once.
-- opens counts publishes through the engine report; reads counts UnitClass calls.
local function firstSight(token,liveClass,secretClass)
    local p,s,e=classWorld()
    e.UnitFactionGroup=function() return "Horde" end
    local reads={n=0}
    e.UnitClass=function() reads.n=reads.n+1; if secretClass then return s.secret,s.secret end; return "Mage",liveClass end
    local record=s:add("First Seen","fs")
    local opens={n=0}
    p.Achievements={report=function(fact) if fact.kind=="roster" then opens.n=opens.n+1 end end}
    s:set(token,"First Seen","fs",true)
    return p,s,e,record,reads,opens
end
for _,token in ipairs({"target","mouseover"}) do
    local p,s,e,record,reads,opens=firstSight(token,"MAGE")
    local live=e.WhowhoBlacklistLiveBanner
    check(shown(live) and same(live.character,p.NameColor(nil,false,"MAGE")),"a first sighting from "..token.." is coloured")
    local saved=p.manual.store.get(record.id).lastKnown.class
    check(saved and saved.value=="MAGE","the first "..token.." sighting saves the class")
    check(reads.n==1 and opens.n==1,"the first "..token.." sighting reads the class and saves it once")
end
do
    local p,s,e=firstSight("target",nil,true)
    check(shown(e.WhowhoBlacklistLiveBanner) and same(e.WhowhoBlacklistLiveBanner.character,p.NameColor()),"a secret unit class leaves the first banner plain")
end
do
    local p,s,e=classWorld()
    e.UnitFactionGroup=function() return "Horde" end
    local reads=0
    e.UnitClass=function() reads=reads+1; return "Warlock","WARLOCK" end
    sawClass(p,s,"Stored Mage","sm","MAGE")
    local live=e.WhowhoBlacklistLiveBanner
    check(same(live.character,p.NameColor(nil,false,"MAGE")),"a stored class wins over the unit read")
end
do
    local p,s,e=classWorld()
    e.UnitFactionGroup=function() return "Horde" end
    e.UnitClass=function() return "Warlock","WARLOCK" end
    local key=p.GuildBlacklistName.Key
    p.GuildBlacklist.bannerLookup=function()
        return function(name)
            if key(name)==key("Guild Warlock") then return "guild:1","Griefing",take(1),nil end
        end
    end
    e.IsControlKeyDown=function() return true end
    s:set("target","Guild Warlock","gw",true)
    check(same(e.WhowhoBlacklistLiveBanner.character,p.NameColor(nil,false,"WARLOCK")),"a guild entry without a class takes the unit class")
end

-- A class found by Who lives only on the roster item: it colours the first alert.
do
    local p,s,e=classWorld()
    local record=s:add("Who Found","wf")
    for _,item in ipairs(p.manual.records) do
        if item.id==record.id then item.blacklistWhoClass="WARLOCK" end
    end
    s:set("target","Who Found","wf",true)
    check(same(e.WhowhoBlacklistLiveBanner.character,p.NameColor(nil,false,"WARLOCK")),"a Who-found class colours the banner")
end

print("RESULT blacklist-banner polish simulated "..T.count().." passed")
