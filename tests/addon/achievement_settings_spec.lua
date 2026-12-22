-- Settings facts: Test banner (showing only), Test sound (played only) and palette swatch (a real change only).
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function list(t) return table.concat(t,",") end
local function clear(t) for i=#t,1,-1 do t[i]=nil end end
local BANNER,SOUND,COLORS="whowho.test-banner","whowho.test-sound","whowho.true-colors"

-- A login with Settings open. o: prefs (saved preferences), hook(p,e) before ADDON_LOADED.
-- Returns app, env, Shell, ids delivered to the listener, sound requests. Sound is available at build.
local sound
local function login(o)
    o=o or {}
    local p,s,e=H.fresh(root,o.prefs,nil,{region=3,time=1000})
    local calls=sound(e)
    if o.hook then o.hook(p,e) end
    s:event("ADDON_LOADED","WhoWho")
    p.Toggle()
    local S=p.Shell
    S.nav.settings:Click()
    local got={}
    if p.Achievements then
        p.Achievements.listen(function(id) got[#got+1]=id end)
        clear(got)
    end
    return p,e,S,got,calls,s
end
-- The sound API. fn(options) may answer or raise; calls records every request.
function sound(e,fn)
    local calls={}
    e.C_Sound={PlaySoundWithOptions=function(options)
        calls[#calls+1]=options
        if fn then return fn(options) end
    end}
    return calls
end
local function earned(p,id) return p.Achievements.state(id)=="earned" end

-- Test banner: showing earns False Alarm once; hiding, and showing again, earn nothing.
do
    local p,_,S,got=login()
    local B=p.BlacklistBanner
    B.toggleTest()
    check(B.testShown() and #got==0,"a test banner shown outside the button earns nothing")
    S.testBannerButton:Click()
    check(not B.testShown() and #got==0 and not earned(p,BANNER),"hiding the test banner earns nothing")
    S.testBannerButton:Click()
    check(B.testShown() and list(got)==BANNER and earned(p,BANNER),"showing the test banner earns False Alarm, got "..list(got))
    S.testBannerButton:Click(); S.testBannerButton:Click()
    check(B.testShown() and list(got)==BANNER,"hiding and showing again earn nothing new, got "..list(got))
end

-- A toggle that leaves the banner as it was (hidden, or already shown) earns nothing.
do
    local p,_,S,got=login()
    local B=p.BlacklistBanner
    local toggle=B.toggleTest
    B.toggleTest=function() end
    S.testBannerButton:Click()
    check(not B.testShown() and #got==0,"a toggle that shows nothing earns nothing")
    B.toggleTest=toggle
    B.toggleTest()
    B.toggleTest=function() end
    S.testBannerButton:Click()
    check(B.testShown() and #got==0,"a toggle that leaves the banner shown earns nothing")
end

-- Test sound: credit only when a play request was made.
do
    local p,e,S,got=login()
    local calls=sound(e)
    S.testSoundButton:Click()
    check(#calls==1 and list(got)==SOUND and earned(p,SOUND),"Test sound earns Is This Thing On?, got "..list(got))
    S.testSoundButton:Click()
    check(#calls==2 and list(got)==SOUND,"a second test sound earns nothing new, got "..list(got))
end
do
    local p,e,S,got=login({prefs={alertSoundEnabled=false}})
    local calls=sound(e)
    check(S.liveSoundToggle.checked==false,"live sound is off")
    S.testSoundButton:Click()
    check(#calls==1 and list(got)==SOUND,"the explicit test plays and earns with live sound off, got "..list(got))
end
do
    local p,e,S,got=login()
    local calls=sound(e)
    S.volumeSlider:SetValue(0)
    S.testSoundButton:Click()
    check(#calls==0 and #got==0 and not earned(p,SOUND),"volume 0 plays nothing and earns nothing")
end
do
    local p,e,S,got=login()
    e.C_Sound={}
    S.testSoundButton:Click()
    check(#got==0 and not earned(p,SOUND),"sound unavailable earns nothing")
end
do
    local p,e,S,got=login()
    local calls=sound(e,function() return false end)
    S.testSoundButton:Click()
    check(#calls==1 and #got==0 and not earned(p,SOUND),"a refused play request earns nothing")
end
do
    local p,e,S,got=login()
    local calls=sound(e,function() error("boom") end)
    S.testSoundButton:Click()
    check(#calls==1 and #got==0 and not earned(p,SOUND),"a raising play request earns nothing")
end
do
    local p,e,S,got=login()
    sound(e)
    p.BlacklistBanner.toggleTest()
    check(list(got)=="" and not earned(p,SOUND),"the test banner's own sound is not Test sound")
end

-- AlertSound.preview answers whether a play request was made.
do
    local p,e=login()
    local preview=p.manual.alertSound.preview
    local calls=sound(e)
    check(preview()==true and #calls==1,"preview: a request made returns true")
    sound(e,function() return true end)
    check(preview()==true,"preview: a true answer returns true")
    sound(e,function() return false end)
    check(preview()==false,"preview: a false answer returns false")
    sound(e,function() error("boom") end)
    check(preview()==false,"preview: a raising request returns false")
    p.manual.alertSound.setVolume(0)
    calls=sound(e)
    check(preview()==false and #calls==0,"preview: volume 0 returns false")
    p.manual.alertSound.setVolume(100)
    e.C_Sound={}
    check(preview()==false,"preview: unavailable sound returns false")
    local inner
    sound(e,function() inner=preview() end)
    check(preview()==true and inner==false,"preview: a request made while one is running returns false")
    check(preview()==true,"preview: the running guard is released")
end

-- Palette: a real change earns True Colors; the active preset and the Default login do not.
do
    local p,_,S,got=login()
    S.interfaceColorChoices[p.defaultInterfaceColor]:Click()
    check(#got==0 and not earned(p,COLORS),"clicking the active Default swatch earns nothing")
    p.SetInterfaceColor("graphite")
    check(#got==0,"changing the palette outside the swatch earns nothing")
    S.interfaceColorChoices.graphite:Click()
    check(#got==0 and not earned(p,COLORS) and p.db.interfaceColor=="graphite","clicking the active preset earns nothing")
    S.interfaceColorChoices.umber:Click()
    check(p.db.interfaceColor=="umber" and list(got)==COLORS and earned(p,COLORS),"another preset earns True Colors, got "..list(got))
    S.interfaceColorChoices.beige:Click()
    check(p.db.interfaceColor=="beige" and list(got)==COLORS,"a second change earns nothing new, got "..list(got))
end
do
    local p,_,S,got=login()
    S.interfaceColorChoices.beige:Click()
    check(list(got)==COLORS,"Default to another preset earns True Colors, got "..list(got))
end

-- Change log tab: opening it earns What's Up, Doc? once; the other tabs earn nothing.
do
    local DOC="whowho.whats-up-doc"
    local p,_,S,got=login()
    for _,tab in ipairs({"friends","general","alerts"}) do S.settingsTabs[tab]:Click() end
    check(#got==0 and not earned(p,DOC),"the other tabs earn nothing, got "..list(got))
    S.settingsTabs.changelog:Click()
    check(list(got)==DOC and earned(p,DOC),"opening the Change log earns What's Up, Doc?, got "..list(got))
    S.settingsTabs.general:Click(); S.settingsTabs.changelog:Click()
    check(list(got)==DOC,"opening it again earns nothing new, got "..list(got))
    local q,_,T=login()
    local seen={}
    q.Achievements={report=function(fact) seen[#seen+1]=fact.kind end}
    T.settingsTabs.changelog:Click()
    check(list(seen)=="changelog","opening the tab reports one changelog fact, got "..list(seen))
end

-- The engine is looked up per click; without one, or with one that throws, the handlers still work.
do
    local p,e,S,got=login()
    local seen={}
    p.Achievements={report=function(fact) seen[#seen+1]=fact.kind..":"..tostring(fact.region) end}
    sound(e)
    S.testBannerButton:Click()
    S.testSoundButton:Click()
    S.interfaceColorChoices.umber:Click()
    check(list(seen)=="testBanner:3,testSound:3,palette:3","a replaced engine receives the three facts, got "..list(seen))
    check(#got==0,"the first engine received nothing")
end
for _,mode in ipairs({"absent","throwing"}) do
    local p,e,S,_,_,s=login()
    local told,standard={},s.errorHandler
    s.errorHandler=function(err) told[#told+1]=err end
    if mode=="absent" then p.Achievements=nil else p.Achievements={report=function() error("boom") end} end
    local calls=sound(e)
    local B=p.BlacklistBanner
    S.testBannerButton:Click()
    check(B.testShown(),mode..": the test banner still shows")
    S.testBannerButton:Click()
    check(not B.testShown(),mode..": the test banner still hides")
    S.testSoundButton:Click()
    check(#calls>=1,mode..": the test sound still plays")
    S.interfaceColorChoices.umber:Click()
    check(p.db.interfaceColor=="umber" and S.interfaceColorChoices.umber:GetChecked(),mode..": the swatch still applies")
    check(mode~="throwing" or #told>=1 and tostring(told[1]):find("boom",1,true),mode..": the throwing engine is reported")
    s.errorHandler=standard
end
do
    local p,e,S,got=login({hook=function(p) p.Achievements=nil end})
    sound(e)
    S.testBannerButton:Click(); S.testSoundButton:Click(); S.interfaceColorChoices.umber:Click()
    check(p.db.interfaceColor=="umber" and p.BlacklistBanner.testShown() and #got==0,"no engine from boot: the handlers work")
end

print(string.format("RESULT achievement-settings %d passed 0 failed",count))
