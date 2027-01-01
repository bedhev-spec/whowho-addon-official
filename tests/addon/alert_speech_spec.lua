-- Blacklist alerts spoken with the game's text to speech. Simulated client.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,shown=T.check,T.shown

local REASONS={"griefing","ninja_looting"}
local SPOKEN="Sylvanas Windrunner, Blacklisted, Griefing, Ninja looting"

-- A logged-in world with speech on. w.spoken and w.order record the calls; w.hooks run inside a native read or call.
local function world(prepare)
    local p,s,e,A,w=T.guildWorld(nil,prepare)
    w.spoken,w.order,w.hooks,w.sounds,w.declined={},{},{},0,0
    local function hook(name) if w.hooks[name] then w.hooks[name]() end end
    w.voices={{voiceID=7,name="First"},{voiceID=9,name="Second"}}
    w.chosen,w.rate,w.volume=9,3,60
    e.Enum={TtsVoiceType={Standard=0}}
    e.GetCVarBool=function(name) assert(name=="textToSpeech"); return true end
    e.C_Sound={PlaySoundWithOptions=function() w.sounds=w.sounds+1; w.order[#w.order+1]="sound"; hook("sound") end}
    e.C_TTSSettings={
        GetVoiceOptionID=function(kind) assert(kind==0); return w.chosen end,
        GetSpeechRate=function() hook("rate"); return w.rate end,
        GetSpeechVolume=function() hook("volume"); return w.volume end,
    }
    e.C_VoiceChat={
        GetTtsVoices=function() return w.voices end,
        SpeakText=function(...)
            w.spoken[#w.spoken+1]={n=select("#",...),...}
            w.order[#w.order+1]="speech"
            hook("speak")
        end,
    }
    e.DeclineGroup=function() w.declined=w.declined+1 end
    function w.sight(name,guid,reasons)
        s:add(name,guid,reasons or REASONS)
        s:set("target",name,guid,true)
    end
    function w.invite(name,guid) s:event("PARTY_INVITE_REQUEST",name,false,false,false,false,false,false,guid) end
    function w.whisper(name,guid) s:event("CHAT_MSG_WHISPER","hi",name,"","","","",0,0,"",0,0,guid) end
    function w.testButton()
        p.Toggle()
        p.Shell.nav.settings:Click()
        p.Shell.testBannerButton:Click()
    end
    w.live=function() return e.WhowhoBlacklistLiveBanner end
    return p,s,e,A,w
end

-- Exactly one call with these arguments.
local function said(w,text,voice,rate,volume,label)
    local call=w.spoken[1]
    check(#w.spoken==1 and call.n==5 and call[1]==(voice or 9) and call[2]==text and call[3]==(rate or 3)
        and call[4]==(volume or 60) and call[5]==true,
        label..": spoken once, got "..#w.spoken.." "..tostring(call and call[1]).." "..tostring(call and call[2])
            .." "..tostring(call and call[3]).." "..tostring(call and call[4]))
end

do
    local _,_,_,_,w=world()
    w.sight("Sylvanas Windrunner","s1")
    said(w,SPOKEN,nil,nil,nil,"sighting")
    check(w.order[1]=="sound" and w.order[2]=="speech","the sound plays before the speech")
end

for _,case in ipairs({{"invite","Invited you"},{"whisper","Whispered you"}}) do
    local _,s,_,_,w=world()
    s:add("Sylvanas Windrunner","s1",REASONS)
    w[case[1]]("Sylvanas Windrunner","s1")
    said(w,"Sylvanas Windrunner, Blacklisted, "..case[2]..", Griefing, Ninja looting",nil,nil,nil,case[1])
end

do
    local _,_,e,_,w=world()
    e.UnitFactionGroup=function() return "Horde" end
    w.testButton()
    check(shown(e.WhowhoBlacklistTestBanner),"the Test button shows its banner")
    said(w,"Anduin Wrynn, Blacklisted, Griefing, Ninja looting",nil,nil,nil,"test banner")
end

-- Off, missing or unreadable setting: nothing spoken, banner and sound as before.
for _,case in ipairs({"off","missing","secret","error","string"}) do
    local _,s,e,_,w=world()
    local values={off=function() return false end,secret=function() return s.secret end,
        error=function() error("simulated") end,string=function() return "1" end}
    e.GetCVarBool=values[case]
    w.sight("Sylvanas Windrunner","s1")
    check(shown(w.live()) and w.sounds==1 and #w.spoken==0,"setting "..case..": silent, banner and sound unchanged")
end

do
    local _,_,e,_,w=world()
    e.C_VoiceChat=nil
    w.sight("Sylvanas Windrunner","s1")
    check(shown(w.live()) and w.sounds==1,"without C_VoiceChat the banner and sound are unchanged")
end

-- Without the speech settings the first voice speaks at the default rate and volume.
do
    local _,_,e,_,w=world()
    e.C_TTSSettings=nil
    w.sight("Sylvanas Windrunner","s1")
    said(w,SPOKEN,7,0,100,"no C_TTSSettings")
end

for _,case in ipairs({"secret","text"}) do
    local _,s,_,_,w=world()
    local bad=case=="secret" and s.secret or "loud"
    w.rate,w.volume=bad,bad
    w.sight("Sylvanas Windrunner","s1")
    said(w,SPOKEN,nil,0,100,case.." rate and volume")
end

for _,case in ipairs({"empty","unreadable"}) do
    local _,s,_,_,w=world()
    w.voices=case=="empty" and {} or s.secret
    w.sight("Sylvanas Windrunner","s1")
    check(shown(w.live()) and w.sounds==1 and #w.spoken==0,"no voices ("..case.."): silent")
end

do
    local _,_,_,_,w=world()
    w.chosen=42
    w.sight("Sylvanas Windrunner","s1")
    said(w,SPOKEN,7,nil,nil,"chosen voice missing")
end

do
    local _,_,_,A,w=world()
    A.alertSound.setEnabled(false)
    w.sight("Sylvanas Windrunner","s1")
    check(shown(w.live()) and w.sounds==0 and #w.spoken==0,"the sound toggle also silences speech")
end

do
    local _,_,_,A,w=world()
    A.alertSound.setVolume(0)
    w.sight("Sylvanas Windrunner","s1")
    check(w.sounds==0,"volume 0 plays no sound")
    said(w,SPOKEN,nil,nil,nil,"volume 0")
end

for _,case in ipairs({"missing","failing"}) do
    local _,_,e,_,w=world()
    e.C_Sound=nil
    if case=="failing" then e.C_Sound={PlaySoundWithOptions=function() error("simulated") end} end
    w.sight("Sylvanas Windrunner","s1")
    said(w,SPOKEN,nil,nil,nil,"C_Sound "..case)
end

-- The banner changes hands, or the toggle goes off, during a native call: nothing is spoken.
for _,at in ipairs({"sound","rate","volume"}) do
    for _,case in ipairs({"hidden","toggle"}) do
        for _,path in ipairs({"sight","invite","testButton"}) do
            local p,s,_,A,w=world()
            local lost=false
            w.hooks[at]=function()
                lost=true
                if case=="toggle" then A.alertSound.setEnabled(false)
                elseif path=="testButton" then p.BlacklistBanner.hideTest()
                else p.BlacklistBanner.hideLive() end
            end
            if path=="sight" then w.sight("Sylvanas Windrunner","s1")
            elseif path=="invite" then s:add("Sylvanas Windrunner","s1",REASONS); w.invite("Sylvanas Windrunner","s1")
            else w.testButton() end
            check(lost and #w.spoken==0,case.." during "..at.." ("..path.."): nothing spoken")
        end
    end
end

do
    local p,s,_,_,w=world()
    p.db.guardDeclineInvites=true
    s:add("Sylvanas Windrunner","s1",REASONS)
    w.hooks.speak=function() error("simulated") end
    w.invite("Sylvanas Windrunner","s1")
    check(#w.spoken==1 and w.sounds==1 and shown(w.live()) and w.declined==1,
        "a throwing SpeakText leaves the banner, the sound and the decline")
end

do
    local _,_,_,A,w=world()
    A.alertSound.playBanner(function() return true end,"Some Name","")
    said(w,"Some Name, Blacklisted",nil,nil,nil,"empty reasons")
end

do
    local _,_,_,A,w=world()
    A.alertSound.playBanner(function() return true end,"<a>&b","x<y>")
    said(w," a  b, Blacklisted, x y ",nil,nil,nil,"XML characters")
end

for _,case in ipairs({{"frFR","Sur liste noire"},{"deDE","Auf Blacklist"}}) do
    local _,_,_,A,w=world(function(e) e.GetLocale=function() return case[1] end end)
    A.alertSound.playBanner(function() return true end,"Some Name","")
    said(w,"Some Name, "..case[2],nil,nil,nil,case[1])
end

do
    local _,s,_,_,w=world()
    w.sight("Sylvanas Windrunner","s1")
    local other=s:add("Jaina Proudmoore","j1",REASONS)
    s:tick(2)
    s:set("target",nil,nil,true)
    T.spot(s,other)
    s:tick(.25)
    s:tick(.4)
    check(w.live().more:GetText()=="+1 other nearby","the second player joins the banner")
    said(w,SPOKEN,nil,nil,nil,"+N update")
end

do
    local _,s,_,_,w=world()
    s:set("target","Guild Person","g1",true)
    check(shown(w.live()) and w.live().reasons:GetText()=="Guild Blacklist · Griefing","the guild banner's own text")
    said(w,"Guild Person, Blacklisted, Guild Blacklist, Griefing",nil,nil,nil,"guild-listed")
end

-- Past two reasons the banner shortens its text, and that is what is spoken.
do
    local _,_,_,_,w=world()
    w.sight("Sylvanas Windrunner","s1",{"griefing","ninja_looting","spam"})
    check(w.live().reasons:GetText()=="Griefing · Ninja looting · +1","the banner shows the shortened reasons")
    said(w,"Sylvanas Windrunner, Blacklisted, Griefing, Ninja looting, +1",nil,nil,nil,"shortened reasons")
end

print("RESULT alert-speech "..T.count().." passed 0 failed")
