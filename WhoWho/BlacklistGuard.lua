-- Warns when a blacklisted player invites or whispers you: the Blacklist banner, with the action named.
local P=WhowhoPreview
local A=P.manual
local read,readable=A.nativeRead.read,A.nativeRead.readable
local M={}
A.blacklistGuard=M

-- Payload positions of the sender name and GUID; window is the seconds a repeat from one sender stays silent.
-- An invite repeats only as a duplicate event; a whisper follows the sightings' 30 s per-player cooldown.
local actions={
    PARTY_INVITE_REQUEST={text="Invited you",name=1,guid=8,window=1},
    CHAT_MSG_WHISPER={text="Whispered you",name=2,guid=12,window=30},
}
local lastWarned,busy,registered={},false,false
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

local function handle(event,...)
    local spec=actions[event]
    if not spec or not P.db or P.db.guardWarn~=true then return end
    local store,region=A.store,A.region
    if not store or not region then return end
    local raw,guid=(select(spec.name,...)),(select(spec.guid,...))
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
    if now and lastWarned[key] and now-lastWarned[key]<spec.window then return end
    local G=P.GuildBlacklist
    local lookup=type(G)=="table" and type(G.bannerLookup)=="function" and (G.bannerLookup(region)) or nil
    local R=P.BlacklistSightingRead
    local saved=R.savedSighting(store,region,name,guid,lookup)
    -- Native reads can dispatch other callbacks: the book and region must still be the ones matched.
    if not saved or A.store~=store or A.region~=region or read(GetCurrentRegion)~=region then return end
    if not R.allowsLiveBanner() then return end
    local text=P.L(spec.text)
    local B=P.BlacklistBanner
    local ownsBanner=B.showLive(saved.name,saved.shown~="" and text.." · "..saved.shown or text,nil,saved.class or saved.hint)
    if not ownsBanner then return end
    if now then prune(now); lastWarned[key]=now end
    startTimer(B.liveOwner())
    A.alertSound.playBanner(ownsBanner)
end

-- Events arrive with the client payload; a throw here must not reach the event loop.
function M.onEvent(event,...)
    if busy then return end
    busy=true
    local ok,err=pcall(handle,event,...)
    busy=false
    if not ok then P.Signals.report(err) end
end

-- True only when install registered both events.
function M.available() return registered end

-- register is Bootstrap's guarded event registration.
function M.install(register)
    if not A.store then return false end
    local invite=register("PARTY_INVITE_REQUEST")
    local whisper=register("CHAT_MSG_WHISPER")
    registered=invite and whisper
    return registered
end
