local P=WhowhoPreview
local A=P.manual
local murlocAggro=416
-- Classic LEVELUP kit; the Forever level-up kit is unverified (client listening test pending).
local levelUp=888

local function playFunction()
    local play=A.nativeRead.member(C_Sound,"PlaySoundWithOptions")
    if type(play)=="function" then return play end
end

local function always() return true end

-- One sound channel: its own kit, saved volume, toggle and gain (the volume override at 100%), and reentrancy guard.
local function channel(kit,volumeKey,enabledKey,gain)
    local S={}
    local playing=false

    function S.available()
        return playFunction()~=nil
    end

    function S.volume()
        return P.db[volumeKey]
    end

    function S.setVolume(value)
        if type(value)~="number" or value~=value or math.abs(value)==math.huge then value=0 end
        value=math.floor(math.max(0,math.min(100,value))+.5)
        P.db[volumeKey]=value
        return value
    end

    function S.enabled()
        return P.db[enabledKey]==true
    end

    function S.setEnabled(value)
        P.db[enabledKey]=value==true
        return true
    end

    local function bannerReady(ownsBanner)
        local ok,owns=P.Signals.try(ownsBanner)
        return ok and owns==true and S.enabled()
    end

    -- True only when the client accepted a play request (the call did not error and did not answer false).
    local function play(ownsBanner)
        if playing or S.volume()==0 or ownsBanner and not S.enabled() then return false end
        playing=true
        local played=false
        local fn=playFunction()
        if fn and (not ownsBanner or bannerReady(ownsBanner)) then
            local volume=S.volume()
            if volume>0 then
                local ok,result=pcall(fn,{
                    soundKitID=kit,
                    forceNoDuplicates=true,
                    volumeOverride=volume*gain/100,
                })
                played=ok and result~=false
            end
        end
        playing=false
        return played
    end

    function S.preview()
        return play()
    end
    return S,play,bannerReady
end

local alert,alertPlay,alertReady=channel(murlocAggro,"alertSoundVolume","alertSoundEnabled",1.2)
A.alertSound=alert
-- Speaks the banner with the game's text to speech settings.
-- Not Blizzard's TextToSpeech_Speak: its queue lives in locals that addon code would taint.
local function speak(ownsBanner,name,reasons)
    local N=A.nativeRead
    if N.read(GetCVarBool,"textToSpeech")~=true then return end
    local voices=N.read(N.member(C_VoiceChat,"GetTtsVoices"))
    local chosen=N.read(N.member(C_TTSSettings,"GetVoiceOptionID"),N.member(N.member(Enum,"TtsVoiceType"),"Standard"))
    local voice,id
    local i=1
    repeat
        id=N.member(N.member(voices,i),"voiceID")
        if type(id)=="number" and (not voice or id==chosen) then voice=id end
        i=i+1
    until id==nil
    if not voice then return end
    local rate=N.read(N.member(C_TTSSettings,"GetSpeechRate"))
    local volume=N.read(N.member(C_TTSSettings,"GetSpeechVolume"))
    local say=N.member(C_VoiceChat,"SpeakText")
    local text=name..", "..P.L("Blacklisted")
    if reasons~="" then text=text..", "..reasons:gsub(" · ",", ") end
    -- SpeakText reads XML tags on Windows, and names come from other players.
    text=text:gsub("[<>&]"," ")
    if not alertReady(ownsBanner) then return end
    -- Overlap on: an alert must not wait behind chat being read aloud.
    N.read(say,voice,text,type(rate)=="number" and rate or 0,type(volume)=="number" and volume or 100,true)
end

function alert.playBanner(ownsBanner,name,reasons)
    alertPlay(ownsBanner)
    speak(ownsBanner,name,reasons)
end

local achievement,achievementPlay=channel(levelUp,"achievementSoundVolume","achievementSoundEnabled",1)
A.achievementSound=achievement
-- Unlock sound: only while the toggle is on and the volume is above 0.
function achievement.playUnlock()
    return achievementPlay(always)
end
