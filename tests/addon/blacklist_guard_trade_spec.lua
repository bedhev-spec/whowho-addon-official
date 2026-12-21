-- Trade alert and decline for a blacklisted partner. Simulated; the client's trade events are unverified.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,shown=T.check,T.shown

local function world()
    local p,s,e,A,w=T.guildWorld()
    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    w.sounds=function() return sounds end
    w.live=function() return e.WhowhoBlacklistLiveBanner end
    w.log={}
    e.CancelTrade=function() w.log[#w.log+1]="cancel" end
    e.StaticPopup_Hide=function(which) w.log[#w.log+1]="hide:"..tostring(which) end
    e.print=function(text) w.log[#w.log+1]="print:"..text end
    -- The other player opens the trade; the request carries only the name.
    function w.theyOpen(name) s:event("TRADE_REQUEST",name) end
    function w.reset() p.BlacklistBanner.hideLive(); w.log={}; s.advance(2) end
    return p,s,e,A,w
end

local p,s,e,A,w=world()
local live=w.live
local errors=0
s.errorHandler=function() errors=errors+1 end
local fraud={"fraud"}
s:add("Scam Person","gs1",fraud)
s:add("Rude Person","gr1",{"other"})
s:add("Guild Friend","gf1",nil,"friend")
w.listed={["Guild Friend"]=true,["Guild Scammer"]=true,["Guild Rude"]=true}
-- Guild rows carry their reason ids through the lookup answer.
local plain=p.GuildBlacklist.bannerLookup
p.GuildBlacklist.bannerLookup=function(region)
    local lookup,b,c=plain(region)
    if not lookup then return lookup,b,c end
    return function(name)
        local id,reasons=lookup(name)
        if id and name=="Guild Scammer" then return id,"Scam / trade fraud",{"fraud"} end
        if id then return id,reasons,{"other"} end
    end
end

check(A.blacklistGuard.tradeAvailable() and A.blacklistGuard.tradeDeclineAvailable(),"trades are available once the events are registered")
check(p.db.guardTradeWarn=="fraud" and p.db.guardTradeDecline=="off","defaults: alert only scam, decline off")

-- Alert scope: Only scam / All / Off.
w.reset(); w.theyOpen("Scam Person")
check(shown(live()) and live().reasons:GetText():find("^Opened a trade with you") and w.sounds()==1 and #w.log==0,
    "Only scam: a scam entry shows the banner with its sound and prints nothing")
w.reset(); w.theyOpen("Rude Person")
check(not shown(live()) and w.sounds()==1,"Only scam: a non-scam entry gives nothing")
w.reset(); w.theyOpen("Guild Scammer")
check(shown(live()) and live().reasons:GetText():find("Guild Blacklist",1,true),"Only scam: a Guild scam entry shows the banner")
w.reset(); w.theyOpen("Guild Rude")
check(not shown(live()),"Only scam: a Guild non-scam entry gives nothing")
p.db.guardTradeWarn="all"
w.reset(); w.theyOpen("Rude Person")
check(shown(live()) and w.sounds()==3,"All: a non-scam entry shows the banner and sound")
p.db.guardTradeWarn="off"
w.reset(); local before=w.sounds(); w.theyOpen("Scam Person")
check(not shown(live()) and w.sounds()==before and #w.log==0,"Off: no banner, no sound")
w.reset(); w.theyOpen("Nobody Here")
check(#w.log==0 and not shown(live()),"an unlisted player gives nothing")

-- Decline scope, and decline wins.
p.db.guardTradeWarn="all"
p.db.guardTradeDecline="fraud"
w.reset(); before=w.sounds(); w.theyOpen("Scam Person")
check(table.concat(w.log,"|")=="cancel|hide:TRADE|print:Declined a trade from Scam Person." and not shown(live()) and w.sounds()==before,
    "Decline Only scam: a scam trade is cancelled with one line, no banner, no sound")
w.reset(); w.theyOpen("Rude Person")
check(#w.log==0 and shown(live()),"Decline Only scam: a non-scam entry is only alerted")
p.db.guardTradeDecline="all"
w.reset(); before=w.sounds(); w.theyOpen("Rude Person")
check(table.concat(w.log,"|")=="cancel|hide:TRADE|print:Declined a trade from Rude Person." and not shown(live()) and w.sounds()==before,
    "Decline All: any entry is cancelled with no alert")
w.reset(); w.theyOpen("Guild Rude")
check(w.log[1]=="cancel" and not shown(live()),"Decline All: a Guild entry is cancelled")

-- A Friend on the Guild Blacklist is alerted, never declined.
w.reset(); w.theyOpen("Guild Friend")
check(#w.log==0 and shown(live()) and live().reasons:GetText():find("Guild Blacklist",1,true),"a Friend on the Guild list is alerted, not declined")

-- A failed cancel prints nothing and falls back to the alert.
local good=e.CancelTrade
for _,broken in ipairs({"throw","missing"}) do
    e.CancelTrade=broken=="throw" and function() error("no cancel",0) end or nil
    w.reset(); w.theyOpen("Rude Person")
    check(#w.log==0 and shown(live()) and errors==0,"a "..broken.." CancelTrade keeps the popup, prints nothing and still alerts")
    check(broken=="throw" or not A.blacklistGuard.tradeDeclineAvailable(),"declining is unavailable without CancelTrade")
end
e.CancelTrade=good

-- Decline off, alert All: alert only (guard plus follow-up).
p.db.guardTradeDecline="off"
w.reset(); w.theyOpen("Rude Person")
check(#w.log==0 and shown(live()) and live().reasons:GetText():find("^Opened a trade with you"),"decline off: the trade stays open and is alerted")

-- A trade you open yourself raises no TRADE_REQUEST; its window opening is not handled.
w.reset(); s:event("TRADE_SHOW")
check(#w.log==0 and not shown(live()),"a trade window alone gives no alert and no decline")

-- Duplicate TRADE_REQUEST inside 1 s: one decline, one alert; a later one counts again.
p.db.guardTradeDecline="all"
w.reset(); w.theyOpen("Scam Person"); w.theyOpen("Scam Person")
check(#w.log==3,"a duplicate request declines once")
s.advance(2); w.theyOpen("Scam Person")
check(#w.log==6,"a later request is declined again")
p.db.guardTradeDecline="off"; p.db.guardTradeWarn="all"
w.reset(); before=w.sounds(); w.theyOpen("Scam Person"); p.BlacklistBanner.hideLive(); w.theyOpen("Scam Person")
check(w.sounds()==before+1 and not shown(live()),"a duplicate request alerts once")
s.advance(2); w.theyOpen("Scam Person")
check(w.sounds()==before+2 and shown(live()),"a later request alerts again")
p.db.guardTradeDecline="all"

-- Unreadable name, one-part name.
local function attempt(name)
    w.reset(); w.theyOpen(name)
    return #w.log==0 and not shown(live())
end
w.listed["Scam"]=true
check(attempt("Scam"),"a one-part name never matches, Personal or Guild")
check(attempt(nil) and attempt("") and attempt(5),"a missing or non-string name is ignored")
check(attempt(s.secret),"a secret name is ignored")
local real=e.issecretvalue
e.issecretvalue=function(v) return v=="Scam Person" or real(v) end
check(attempt("Scam Person"),"a secret string name is ignored")
e.issecretvalue=real
check(errors==0,"no error was reported")

-- A renamed player is missed: the request has no GUID.
check(attempt("New Name"),"a renamed saved player is not matched")

-- Both choices off does nothing, even with a stale request.
p.db.guardTradeWarn="off"; p.db.guardTradeDecline="off"
w.reset(); w.theyOpen("Scam Person")
check(#w.log==0 and not shown(live()),"both off: nothing happens")

-- Settings: only fraud, all, off are kept.
local S=p.SavedSettings
local ok=true
for _,value in ipairs({"fraud","all","off"}) do
    local db=S.restore({guardTradeWarn=value,guardTradeDecline=value},1,"x")
    ok=ok and db.guardTradeWarn==value and db.guardTradeDecline==value
end
check(ok,"the three choices are kept")
for _,bad in ipairs({true,false,1,"ALL","","x",{}}) do
    local db=S.restore({guardTradeWarn=bad,guardTradeDecline=bad},1,"x")
    check(db.guardTradeWarn=="fraud" and db.guardTradeDecline=="off","bad value "..tostring(bad).." falls back to the defaults")
end
local db=S.restore({},1,"x")
check(db.guardTradeWarn=="fraud" and db.guardTradeDecline=="off","an old save without the keys gets the defaults")

-- Availability: TRADE_REQUEST must register.
local G=A.blacklistGuard
G.install(function(event) return event~="TRADE_REQUEST" end)
check(not G.tradeAvailable() and not G.tradeDeclineAvailable() and G.available(),
    "trades are unavailable when TRADE_REQUEST is refused; invites stay")
G.install(function() return true end)
check(G.tradeAvailable() and G.tradeDeclineAvailable(),"trades are available once it registers")

local f,fs,fe=T.H.fresh(root,nil,nil,{region=3,time=100})
fe.GetLocale=function() return "frFR" end
fs:event("ADDON_LOADED","WhoWho")
for english,french in pairs({["Opened a trade with you"]="Vous propose un échange",
    ["Declined a trade from %s."]="Échange de %s refusé."}) do
    check(f.L(english)==french,"French text for "..english)
end

print("RESULT blacklist-guard-trade simulated "..T.count().." passed; no client capability established")
