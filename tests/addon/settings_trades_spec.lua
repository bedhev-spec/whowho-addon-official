-- Settings > Alerts > Trades: the two three-way choices save, show the saved value, disable when unavailable and drive the guard. Simulated, not client-verified.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,shown=T.check,T.shown

local function open(p)
    p.Toggle()
    local S=p.Shell
    S.window:Show(); S.nav.settings:Click(); S.settingsTabs.alerts:Click()
    S.settings:SetSize(900,900); S.settings:Arrange(900)
    return S
end
local function buttons(switch)
    local map={}
    for _,child in ipairs(switch.children) do
        if child.label then map[child.label:GetText()]=child end
    end
    return map
end
local function same(a,b) for i=1,3 do if math.abs(a[i]-b[i])>1e-6 then return false end end return true end
-- The captions of the painted buttons, joined.
local function chosen(p,switch)
    local found={}
    for caption,button in pairs(buttons(switch)) do
        if same(button.baseColor,p.colors.copper) then found[#found+1]=caption end
    end
    return table.concat(found,",")
end
local function texts(frame,out)
    out=out or {}
    for _,child in ipairs(frame.children or {}) do
        if child.kind=="FontString" and child:IsVisible() and child:GetText() then out[child:GetText()]=child end
        texts(child,out)
    end
    return out
end
local function top(widget) local pt={widget:GetPoint(#widget.points)}; return -pt[3] end

local function world(prepare)
    local p,s,e,A,w=T.guildWorld(nil,prepare)
    w.log={}
    e.print=function(text) w.log[#w.log+1]="print:"..text end
    return p,s,e,A,w
end

do
    local p,s,e,A,w=world(function(e) e.CancelTrade=function() end end)
    e.CancelTrade=function() w.log[#w.log+1]="cancel" end
    s:add("Rude Person","gr1",{"other"})
    local S=open(p)
    local all=texts(S.settings)
    check(all["Trades"] and all["Alert when a blacklisted player opens a trade with you"] and all["Decline trades from blacklisted players"],
        "the Trades band and its two rows are shown")
    local invites,trades=all["Invites and whispers"]:GetParent(),all["Trades"]:GetParent()
    local warnRow,declineRow=S.guardTradeWarn:GetParent(),S.guardTradeDecline:GetParent()
    check(top(invites)<top(S.guardDeclineInvites) and top(S.guardDeclineInvites)<top(trades) and top(trades)<top(warnRow)
        and top(warnRow)<top(declineRow),"Trades comes after Invites and whispers, alert above decline")
    check(chosen(p,S.guardTradeWarn)=="Only scam" and chosen(p,S.guardTradeDecline)=="Off","a fresh save shows Only scam and Off")
    local warn,decline=buttons(S.guardTradeWarn),buttons(S.guardTradeDecline)
    for caption,value in pairs({["Only scam"]="fraud",All="all",Off="off"}) do
        warn[caption]:Click(); decline[caption]:Click()
        check(p.db.guardTradeWarn==value and p.db.guardTradeDecline==value
            and chosen(p,S.guardTradeWarn)==caption and chosen(p,S.guardTradeDecline)==caption,caption.." saves "..value.." and paints")
    end

    -- The guard follows the clicked value.
    local live=function() return e.WhowhoBlacklistLiveBanner end
    local function request() p.BlacklistBanner.hideLive(); w.log={}; s.advance(2); s:event("TRADE_REQUEST","Rude Person") end
    warn["Only scam"]:Click(); decline.Off:Click(); request()
    check(not shown(live()) and #w.log==0,"Only scam: a non-scam trade is silent")
    warn.All:Click(); request()
    check(shown(live()) and #w.log==0,"All: it is alerted")
    decline.All:Click(); request()
    check(w.log[1]=="cancel" and not shown(live()),"decline All: it is cancelled")
    decline.Off:Click(); warn.Off:Click(); request()
    check(not shown(live()) and #w.log==0,"both Off: nothing")
end

-- An available row has no empty help line, a text-coloured heading and body captions; the Groups stay row is as before.
do
    local p=T.fresh(nil,nil,nil,nil,function(e) e.CancelTrade=function() end end)
    local S=open(p)
    for _,switch in ipairs({S.guardTradeWarn,S.guardTradeDecline}) do
        for _,child in ipairs(switch:GetParent().children) do
            if child.kind=="FontString" then
                check(child:GetText()~="" or not child:IsShown(),"an available row shows no empty help line")
                if child:GetText()~="" then check(same(child.textColor,p.colors.text),"an available heading is not muted") end
            end
        end
    end
    check(same(buttons(S.guardTradeWarn).All.label.textColor,p.colors.body),"an available unchosen caption is not muted")
    S.settingsTabs.encounters:Click()
    local b=buttons(S.groupDwell)
    local row=texts(S.groupDwell:GetParent())
    check(same(row["Record a player after"].textColor,p.colors.text) and same(b["2 min"].label.textColor,p.colors.body)
        and same(b["5 min"].label.textColor,p.colors.ink) and b["2 min"]:IsEnabled(),"the Groups stay row is unchanged")
end

-- Available again restores the captions.
do
    local p=T.fresh()
    local S=open(p)
    local b=buttons(S.guardTradeDecline)
    S.guardTradeDecline:SetAvailable(true)
    check(b.All:IsEnabled() and same(b.All.label.textColor,p.colors.body),"a switch made available again is not muted")
end

-- Off and on again, a switch paints its saved choice once more.
do
    local p=T.fresh(nil,nil,nil,nil,function(e) e.CancelTrade=function() end end)
    local S=open(p)
    buttons(S.guardTradeWarn).All:Click()
    check(chosen(p,S.guardTradeWarn)=="All","the clicked choice is painted")
    S.guardTradeWarn:SetAvailable(false)
    S.guardTradeWarn:SetAvailable(true)
    check(chosen(p,S.guardTradeWarn)=="All","available again, the saved choice is painted again")
end

-- A saved value is shown again.
do
    local p,s,e=T.fresh({guardTradeWarn="all",guardTradeDecline="fraud"},nil,nil,nil,function(e) e.CancelTrade=function() end end)
    local S=open(p)
    check(chosen(p,S.guardTradeWarn)=="All" and chosen(p,S.guardTradeDecline)=="Only scam","saved choices are shown again")
end

-- Unavailable rows are disabled with their text and paint nothing.
local function unavailable(S,p,switch,text,msg)
    local b=buttons(switch)
    for caption,button in pairs(b) do check(same(button.label.textColor,p.colors.muted),msg..": the "..caption.." caption is muted") end
    local row=texts(switch:GetParent())
    for caption,node in pairs(row) do
        if caption:find("trade") and caption~=text then check(same(node.textColor,p.colors.muted),msg..": the heading is muted") end
    end
    check(not b["Only scam"]:IsEnabled() and not b.All:IsEnabled() and not b.Off:IsEnabled() and chosen(p,switch)==""
        and texts(switch:GetParent())[text],msg)
end
do
    local p=T.fresh()
    local S=open(p)
    check(buttons(S.guardTradeWarn).All:IsEnabled(),"without CancelTrade the alert row stays available")
    unavailable(S,p,S.guardTradeDecline,"Declining trades is unavailable.","without CancelTrade the decline row is unavailable")
    buttons(S.guardTradeDecline).All:Click()
    check(p.db.guardTradeDecline=="off","an unavailable row saves nothing")
    local q,qs,qe,QA=T.fresh()
    qe.CancelTrade=function() end
    QA.blacklistGuard.install(function(event) return event~="TRADE_REQUEST" end)
    local Q=open(q)
    unavailable(Q,q,Q.guardTradeWarn,"Trade alerts are unavailable.","without TRADE_REQUEST the alert row is unavailable")
    unavailable(Q,q,Q.guardTradeDecline,"Declining trades is unavailable.","and the decline row too")
end

-- The narrowest pane in French: each switch stays inside its row.
do
    local p=T.fresh(nil,nil,nil,nil,function(e) e.GetLocale=function() return "frFR" end; e.CancelTrade=function() end end)
    local S=open(p)
    S.settings:SetSize(472,700); S.settings:Arrange(472)
    for _,switch in ipairs({S.guardTradeWarn,S.guardTradeDecline}) do
        check(switch:GetWidth()+28<=switch:GetParent():GetWidth(),"the French switch fits its row")
    end
end

local f,fs,fe=T.H.fresh(root,nil,nil,{region=3,time=100})
fe.GetLocale=function() return "frFR" end
fs:event("ADDON_LOADED","WhoWho")
for english,french in pairs({Trades="Échanges",["Alert when a blacklisted player opens a trade with you"]="Alerter quand un joueur de la liste noire vous propose un échange",
    ["Decline trades from blacklisted players"]="Refuser les échanges des joueurs de la liste noire",["Only scam"]="Arnaque seulement",All="Tous",Off="Désactivé",
    ["Trade alerts are unavailable."]="Les alertes d’échange sont indisponibles.",["Declining trades is unavailable."]="Le refus des échanges est indisponible."}) do
    check(f.L(english)==french,"French text for "..english)
end

print("RESULT settings-trades simulated "..T.count().." passed; no client capability established")
