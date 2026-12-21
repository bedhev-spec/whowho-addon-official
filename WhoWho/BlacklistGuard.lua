-- Warns when a blacklisted player invites, whispers or opens a trade with you: the Blacklist banner, with the action named.
-- A left click on it opens the entry.
local P=WhowhoPreview
local A=P.manual
local read,readable=A.nativeRead.read,A.nativeRead.readable
local M={}
A.blacklistGuard=M

-- Payload positions of the sender name and GUID; window is the seconds a repeat from one sender stays silent.
-- An invite repeats only as a duplicate event; a whisper follows the sightings' 30 s per-player cooldown.
-- A repeated trade request is still declined; the window throttles only its chat line and alert.
local actions={
    PARTY_INVITE_REQUEST={text="Invited you",name=1,guid=8,window=1},
    CHAT_MSG_WHISPER={text="Whispered you",name=2,guid=12,window=30},
    -- Only the other player's trade raises it (the "Trade with X?" popup); it carries no GUID.
    TRADE_REQUEST={text="Opened a trade with you",name=1,window=1},
}
local lastWarned,busy,registered,tradeRegistered={},false,false,false
local timer,age,mine

local function stopTimer()
    if timer then timer:SetScript("OnUpdate",nil) end
    mine=nil
end
-- The sightings' update loop does not time this banner, so the guard fades and hides it itself.
-- It acts only while it still owns the live frame: a banner painted by another owner is left alone.
local tick=P.Signals.guard(function(_,elapsed)
    local B=P.BlacklistBanner
    if not mine or B.liveOwner()~=mine then stopTimer(); return end
    age=age+elapsed
    local alpha=B.alphaAt(age)
    if alpha<1 then B.fade(alpha) end
    if alpha==0 then B.hideLive(); stopTimer() end
end,function(_,elapsed) age=age+elapsed end)
local function startTimer(owner)
    timer=timer or CreateFrame("Frame")
    age,mine=0,owner
    timer:SetScript("OnUpdate",tick)
end

local function prune(now)
    for key,at in pairs(lastWarned) do
        if now-at>=30 then lastWarned[key]=nil end
    end
end

-- Declines the pending group invite like the popup's own cancel, then closes its popups and prints one line.
-- A failed decline leaves the popups and the chat alone, so the player can still answer.
local function decline(name)
    if not readable(DeclineGroup) or not pcall(DeclineGroup) then return end
    if readable(StaticPopup_Hide) then pcall(StaticPopup_Hide,"PARTY_INVITE") end
    -- The role-invite popup; both globals may be absent in Forever.
    if readable(StaticPopupSpecial_Hide) and readable(LFGInvitePopup) and LFGInvitePopup~=nil then
        pcall(StaticPopupSpecial_Hide,LFGInvitePopup)
    end
    pcall(print,P.L("Declined a group invite from %s."):format(name))
end

-- Shows the warning banner with its sound; true when it appeared.
local function warn(spec,saved)
    local B=P.BlacklistBanner
    if not P.BlacklistSightingRead.allowsLiveBanner() then return false end
    local text=P.L(spec.text)
    local ownsBanner=B.showLive(saved.name,saved.shown~="" and text.." · "..saved.shown or text,saved,saved.class or saved.hint)
    if not ownsBanner then return false end
    startTimer(B.liveOwner())
    A.alertSound.playBanner(ownsBanner)
    return true
end

-- Whether a trade setting ("fraud", "all", "off") covers this entry.
local function inScope(mode,saved) return mode=="all" or mode=="fraud" and saved.fraud==true end

-- Cancels the trade request like its popup's No, closes the popup and prints one line unless quiet; false when the cancel failed.
local function declineTrade(name,quiet)
    if not readable(CancelTrade) or not pcall(CancelTrade) then return false end
    if readable(StaticPopup_Hide) then pcall(StaticPopup_Hide,"TRADE") end
    if not quiet then pcall(print,P.L("Declined a trade from %s."):format(name)) end
    return true
end

local function handle(event,...)
    local spec=actions[event]
    if not spec or not P.db then return end
    local trade=event=="TRADE_REQUEST"
    local warns=P.db.guardWarn==true
    local declines=event=="PARTY_INVITE_REQUEST" and P.db.guardDeclineInvites==true
    local warnMode,declineMode
    if trade then
        local choice=P.SavedSettings.tradeChoice
        warnMode,declineMode=choice(P.db.guardTradeWarn,"fraud"),choice(P.db.guardTradeDecline,"off")
        warns,declines=warnMode~="off",declineMode~="off"
    end
    if not warns and not declines then return end
    local store,region=A.store,A.region
    if not store or not region then return end
    local raw,guid=(select(spec.name,...)),nil
    if spec.guid then guid=(select(spec.guid,...)) end
    if not readable(raw) or type(raw)~="string" or raw=="" then return end
    if guid~=nil and (not readable(guid) or type(guid)~="string") then return end
    if guid=="" then guid=nil end
    local name=raw
    if event=="CHAT_MSG_WHISPER" then
        -- A whisper chat mute hides gets no warning; it judges the author as sent, the match uses the plain name.
        if A.chatMute.hidesWhisper(raw,guid) then return end
        name=A.playerEvidence.chatName(raw)
        if not name then return end
    end
    local key=event..(guid or P.GuildBlacklistName.Key(name))
    local now=read(GetTime)
    if type(now)~="number" or now~=now then now=nil end
    local recent=now and lastWarned[key] and now-lastWarned[key]<spec.window
    -- Each trade request opens its own popup, so a trade decline is never throttled, only its chat line.
    if recent and not (trade and declines) then return end
    local G=P.GuildBlacklist
    local lookup=type(G)=="table" and type(G.bannerLookup)=="function" and (G.bannerLookup(region)) or nil
    local R=P.BlacklistSightingRead
    local saved=R.savedSighting(store,region,name,guid,lookup,trade)
    -- Native reads can dispatch other callbacks: the book and region must still be the ones matched.
    if not saved or A.store~=store or A.region~=region or read(GetCurrentRegion)~=region then return end
    if trade then warns,declines=inScope(warnMode,saved),inScope(declineMode,saved) end
    -- A Friend on the Guild Blacklist is warned, never declined.
    declines=declines and P.SavedStanding.of(store,region,name,guid,lookup).kind~="friend"
    -- A declined trade shows no alert; a failed cancel falls through to it.
    if trade and declines then
        if declineTrade(saved.name,recent) then
            if now and not recent then prune(now); lastWarned[key]=now end
            return
        end
        declines=false
    end
    if recent then return end
    if warns then
        -- A banner fault must not block the decline.
        local ok,shown=pcall(warn,spec,saved)
        if not ok then P.Signals.report(shown) elseif shown and now then prune(now); lastWarned[key]=now end
    end
    -- The stamp is set first: one event, one decline.
    if declines then
        if now then prune(now); lastWarned[key]=now end
        decline(saved.name)
    end
end

-- Events arrive with the client payload; a throw here must not reach the event loop.
function M.onEvent(event,...)
    if busy then return end
    busy=true
    local ok,err=pcall(handle,event,...)
    busy=false
    if not ok then P.Signals.report(err) end
end

-- Whether declining invites is possible here.
function M.declineAvailable() return registered and type(DeclineGroup)=="function" end

-- Whether trade requests are registered (alerts and declines both need them).
function M.tradeAvailable() return tradeRegistered end

-- Whether declining trades is possible here.
function M.tradeDeclineAvailable() return tradeRegistered and type(CancelTrade)=="function" end

-- True only when install registered both invite and whisper events.
function M.available() return registered end

-- register is Bootstrap's guarded event registration.
function M.install(register)
    if not A.store then return false end
    local invite=register("PARTY_INVITE_REQUEST")
    local whisper=register("CHAT_MSG_WHISPER")
    registered=invite and whisper
    tradeRegistered=register("TRADE_REQUEST")
    return registered
end
