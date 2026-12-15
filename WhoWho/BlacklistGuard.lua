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
local lastWarned,busy={},false
local timer,age,owns

local function stopTimer()
    if timer then timer:SetScript("OnUpdate",nil) end
    owns=nil
end
-- The live banner has no owner here, so this fades and hides it like the sightings do.
local function tick(_,elapsed)
    local B=P.BlacklistBanner
    age=age+elapsed
    local alpha=B.alphaAt(age)
    -- Fading clears the banner's own owner token: it is only checked while the banner holds.
    if not B.liveShown() or (alpha==1 and not owns()) then stopTimer(); return end
    if alpha<1 then B.fade(alpha) end
    if alpha==0 then B.hideLive(); stopTimer() end
end
local function startTimer(ownsBanner)
    timer=timer or CreateFrame("Frame")
    age,owns=0,ownsBanner
    timer:SetScript("OnUpdate",tick)
end

local function prune(now)
    for key,at in pairs(lastWarned) do
        if now-at>=30 then lastWarned[key]=nil end
    end
end

-- A whisper that chat mute hides gets no warning.
local function muted(store,region,name,guid)
    local mute=A.chatMute
    if not mute or not mute.available() then return false end
    local record=store.find(region,name,guid)
    return mute.canMute(record) and mute.muted(record)
end

local function handle(event,...)
    local spec=actions[event]
    if not spec or not P.db or P.db.guardWarn~=true then return end
    local store,region=A.store,A.region
    if not store or not region then return end
    local name,guid=(select(spec.name,...)),(select(spec.guid,...))
    if not readable(name) or type(name)~="string" or name=="" then return end
    if guid~=nil and (not readable(guid) or type(guid)~="string") then return end
    if event=="CHAT_MSG_WHISPER" and muted(store,region,name,guid) then return end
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
    local ownsBanner=P.BlacklistBanner.showLive(saved.name,saved.shown~="" and text.." · "..saved.shown or text,nil,saved.class or saved.hint)
    if not ownsBanner then return end
    if now then prune(now); lastWarned[key]=now end
    startTimer(ownsBanner)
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

-- register is Bootstrap's guarded event registration; returns whether both events are held.
function M.install(register)
    if not A.store then return false end
    local invite=register("PARTY_INVITE_REQUEST")
    local whisper=register("CHAT_MSG_WHISPER")
    return invite and whisper
end
