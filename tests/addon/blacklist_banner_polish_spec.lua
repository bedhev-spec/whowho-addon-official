-- Simulated widgets and native reads. Real game defaults and placement need client validation.
-- Banner polish: reasons capped at two plus "+N".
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

print("RESULT blacklist-banner polish simulated "..T.count().." passed")
