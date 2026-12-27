-- Achievement sound: second sound channel (kit, saved keys, preview) and its Settings > Alerts row.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function list(t) return table.concat(t,",") end
local function clear(t) for i=#t,1,-1 do t[i]=nil end end
local SOUND="whowho.test-sound"

-- Login with Settings open. fn(options) may answer or raise; noApi leaves the sound API missing; locale sets GetLocale.
local function login(prefs,fn,noApi,locale)
    local p,s,e=H.fresh(root,prefs,nil,{region=3,time=1000})
    local calls={}
    if not noApi then
        e.C_Sound={PlaySoundWithOptions=function(options)
            calls[#calls+1]=options
            if fn then return fn(options) end
        end}
    end
    if locale then e.GetLocale=function() return locale end end
    s:event("ADDON_LOADED","WhoWho")
    p.Toggle()
    local S=p.Shell
    S.nav.settings:Click()
    S.layoutMode="compact" -- row geometry on the single column; the side pane is covered by settings_pane_spec
    local got={}
    p.Achievements.listen(function(id) got[#got+1]=id end)
    clear(got)
    return p,e,S,got,calls
end

-- Defaults on a fresh and an old save; P.Init keeps and clamps stored keys.
do
    local p=login()
    check(p.db.achievementSoundEnabled==true and p.db.achievementSoundVolume==100,"a fresh save defaults to on at 100%")
    check(p.manual.achievementSound.enabled() and p.manual.achievementSound.volume()==100,"the channel reads the defaults")
    local old,_,OS=login({scale=.9,alertSoundVolume=40,alertSoundEnabled=false})
    check(old.db.achievementSoundEnabled==false and old.db.achievementSoundVolume==40,"missing keys copy the alert sound off and its volume")
    check(old.db.alertSoundVolume==40 and old.db.alertSoundEnabled==false,"the alert keys of an old save are untouched")
    check(not OS.achievementSoundToggle.checked and OS.achievementVolumeSlider:GetValue()==40
        and OS.achievementVolumeLabel:GetText()=="40%","Settings shows the copied values")
    local loud,_,LS=login({alertSoundVolume=65,alertSoundEnabled=true})
    check(loud.db.achievementSoundEnabled==true and loud.db.achievementSoundVolume==65,"missing keys copy the alert sound on and a non-default volume")
    check(LS.achievementSoundToggle.checked and LS.achievementVolumeLabel:GetText()=="65%","Settings shows the copied on state")
    local quiet=login({alertSoundVolume=0})
    check(quiet.db.achievementSoundVolume==0 and quiet.db.achievementSoundEnabled==true,"a muted alert volume is copied too")
    local mixed=login({alertSoundEnabled=false,alertSoundVolume=30,achievementSoundVolume=80})
    check(mixed.db.achievementSoundVolume==80 and mixed.db.achievementSoundEnabled==false,"each missing key copies on its own, a present one is kept")
    local apart=login({alertSoundEnabled=false,alertSoundVolume=30,achievementSoundEnabled=true,achievementSoundVolume=90})
    check(apart.db.achievementSoundEnabled==true and apart.db.achievementSoundVolume==90,"present achievement keys are not overwritten by the alert setup")
    local kept=login({achievementSoundEnabled=false,achievementSoundVolume=35})
    check(kept.db.achievementSoundEnabled==false and kept.db.achievementSoundVolume==35,"P.Init keeps saved achievement keys")
    local high=login({achievementSoundVolume=140})
    check(high.db.achievementSoundVolume==100,"an over-range volume is clamped to 100")
    local low=login({achievementSoundVolume=-5})
    check(low.db.achievementSoundVolume==0,"a negative volume is clamped to 0")
    local junk=login({achievementSoundVolume="75"})
    check(junk.db.achievementSoundVolume==0,"a non-numeric volume becomes 0")
    local flag=login({achievementSoundEnabled="yes"})
    check(flag.db.achievementSoundEnabled==false,"a malformed enabled flag reads as off, like the alert flag")
    local off=login({achievementSoundEnabled=false})
    check(off.db.achievementSoundVolume==100 and off.db.achievementSoundEnabled==false,"a lone off flag keeps the default volume")
end

-- Toggle and slider persist through a reload, independent of the alert sound.
do
    local p,_,S=login()
    S.achievementSoundToggle:Click()
    check(S.achievementSoundToggle.checked==false and p.db.achievementSoundEnabled==false,"the toggle turns the achievement sound off")
    check(p.db.alertSoundEnabled==true and S.liveSoundToggle.checked,"the alert toggle is untouched")
    S.achievementVolumeSlider:SetValue(42)
    check(p.db.achievementSoundVolume==42 and S.achievementVolumeLabel:GetText()=="42%","the slider saves and labels its volume")
    check(p.db.alertSoundVolume==100 and S.volumeLabel:GetText()=="100%","the alert volume is untouched")
    S.volumeSlider:SetValue(10)
    check(p.db.achievementSoundVolume==42 and p.db.alertSoundVolume==10,"the alert slider leaves the achievement volume alone")
    local again,_,S2=login(p.db)
    check(again.db.achievementSoundEnabled==false and again.db.achievementSoundVolume==42,"toggle and volume survive a reload")
    check(S2.achievementVolumeSlider:GetValue()==42 and S2.achievementVolumeLabel:GetText()=="42%"
        and not S2.achievementSoundToggle.checked,"the reloaded widgets show the saved state")
end

-- Preview: kit 888 with the volume override; played only when the client accepted the request.
do
    local p,_,_,_,calls=login()
    local U=p.manual.achievementSound
    check(U.preview()==true and #calls==1 and calls[1].soundKitID==888 and calls[1].forceNoDuplicates==true
        and calls[1].volumeOverride==1,"the achievement preview plays kit 888 at full native volume at 100%")
    U.setVolume(25)
    check(U.preview()==true and calls[2].volumeOverride==.25,"25% previews at 25% of native volume")
    U.setEnabled(false)
    check(U.preview()==true and #calls==3,"the preview plays with the toggle off, like the alert test")
    check(p.manual.alertSound.preview()==true and calls[4].soundKitID==416 and calls[4].volumeOverride==1.2,
        "the alert channel still plays kit 416 with its 1.2 boost")
    p.manual.alertSound.setVolume(50)
    check(p.manual.alertSound.preview()==true and calls[5].volumeOverride==.60,"the alert channel at 50% plays .6")
end
do
    local p,_,_,_,calls=login()
    local U=p.manual.achievementSound
    U.setVolume(0)
    check(U.preview()==false and #calls==0,"volume 0 plays nothing")
end
do
    local p,_,_,_,calls=login(nil,function() return false end)
    check(p.manual.achievementSound.preview()==false and #calls==1,"an API answering false is not played")
end
do
    local p,_,_,_,calls=login(nil,function() error("boom") end)
    check(p.manual.achievementSound.preview()==false and #calls==1,"an erroring API is not played")
end
do
    local p,_,S=login(nil,nil,true)
    check(p.manual.achievementSound.available()==false and p.manual.achievementSound.preview()==false,"no sound API: unavailable and not played")
    check(not S.achievementSoundToggle:IsEnabled() and not S.achievementTestSoundButton:IsEnabled()
        and not S.achievementVolumeSlider:IsEnabled(),"no sound API disables the achievement widgets")
end
do
    local p,e=login()
    local U=p.manual.achievementSound
    local reenter,inner=true
    e.C_Sound.PlaySoundWithOptions=function()
        if reenter then reenter=false; inner=U.preview() end
    end
    check(U.preview()==true and inner==false,"a nested preview is refused by the guard")
    check(U.preview()==true,"the guard is released after the call")
    check(p.manual.alertSound.preview()==true,"the alert channel has its own guard")
end
do
    local p,e=login()
    local U=p.manual.achievementSound
    e.C_Sound.PlaySoundWithOptions=function() error("boom") end
    check(U.preview()==false,"an error call is not played")
    e.C_Sound.PlaySoundWithOptions=function() return true end
    check(U.preview()==true,"the guard is released after an error")
end

-- playUnlock: only with the toggle on and volume above 0.
do
    local p,_,_,_,calls=login()
    local U=p.manual.achievementSound
    check(U.playUnlock()==true and #calls==1 and calls[1].soundKitID==888,"playUnlock plays kit 888 when enabled")
    U.setEnabled(false)
    check(U.playUnlock()==false and #calls==1,"playUnlock is silent with the toggle off")
    U.setEnabled(true); U.setVolume(0)
    check(U.playUnlock()==false and #calls==1,"playUnlock is silent at volume 0")
    U.setVolume(50)
    check(U.playUnlock()==true and calls[2].volumeOverride==.5,"playUnlock uses the saved volume with no boost")
    p.manual.alertSound.setEnabled(false)
    check(U.playUnlock()==true,"the alert toggle does not gate the achievement sound")
end
do
    local p,_,_,_,calls=login(nil,function() error("boom") end)
    check(p.manual.achievementSound.playUnlock()==false and #calls==1,"a failing unlock sound does not raise")
end

-- Alert channel behavior is unchanged: banner gating still depends on its own toggle and volume.
do
    local p,_,_,_,calls=login()
    local A=p.manual.alertSound
    A.playBanner(function() return true end)
    check(#calls==1 and calls[1].soundKitID==416,"the live alert plays kit 416")
    A.setEnabled(false)
    A.playBanner(function() return true end)
    check(#calls==1,"the live alert respects its toggle")
    check(p.manual.achievementSound.playUnlock()==true and calls[2].soundKitID==888,"the achievement toggle is separate")
end

-- Test sound button earns Is This Thing On? once, and only when played.
do
    local p,_,S,got,calls=login()
    S.achievementTestSoundButton:Click()
    check(#calls==1 and calls[1].soundKitID==888 and list(got)==SOUND,"the achievement Test sound earns Is This Thing On?, got "..list(got))
    S.achievementTestSoundButton:Click()
    check(#calls==2 and list(got)==SOUND,"a second achievement test earns nothing new")
    check(p.Achievements.state(SOUND)=="earned","the fact is earned")
end
do
    local _,_,S,got,calls=login(nil,function() return false end)
    S.achievementTestSoundButton:Click()
    check(#calls==1 and #got==0,"a refused achievement test earns nothing")
end
do
    local p,_,S,got,calls=login()
    S.achievementVolumeSlider:SetValue(0)
    S.achievementTestSoundButton:Click()
    check(#calls==0 and #got==0 and p.Achievements.state(SOUND)~="earned","achievement volume 0 earns nothing")
end
do
    local _,_,S,got,calls=login()
    S.achievementSoundToggle:Click()
    S.achievementTestSoundButton:Click()
    check(#calls==1 and list(got)==SOUND,"the explicit test plays and earns with the toggle off")
end
do
    local _,_,S,got,calls=login()
    S.testSoundButton:Click()
    check(#calls==1 and calls[1].soundKitID==416 and list(got)==SOUND,"the alert Test sound still plays kit 416 and earns")
end

-- Layout: widgets exist, are sized, visible and clickable, and sit below the alert row in every layout.
local function bounds(w)
    local _,x,y=w:GetPoint()
    return x,-y,x+w:GetWidth(),-y+w:GetHeight()
end
local function overlaps(a,b)
    local l1,t1,r1,b1=bounds(a)
    local l2,t2,r2,b2=bounds(b)
    return l1<r2 and l2<r1 and t1<b2 and t2<b1
end
-- Compact widths no longer split at 780; the wide and intermediate pane widths keep the side pane open.
for _,case in ipairs({{1000,"compact"},{780,"compact"},{779,"compact"},{640,"compact"},{484,"compact"},{420,"compact"},
    {1064,"wide"},{948,"intermediate"}}) do
    local width=case[1]
    local _,_,S=login()
    S.layoutMode=case[2]
    S.settings:Arrange(width)
    local tag="at "..width.." "..case[2]..": "
    local row,slider,label,button=S.achievementSoundToggle,S.achievementVolumeSlider,S.achievementVolumeLabel,S.achievementTestSoundButton
    for name,w in pairs({row=row,slider=slider,label=label,button=button}) do
        check(w:GetWidth()>0 and w:GetHeight()>0 and w:IsVisible(),tag.."achievement "..name.." is sized and visible")
    end
    check(row:IsEnabled() and slider:IsEnabled() and button:IsEnabled(),tag.."achievement controls are enabled")
    check(slider:GetWidth()>=96,tag.."the slider keeps a usable width")
    local _,_,_,alertBottom=bounds(S.testSoundButton)
    local _,_,_,rowBottom=bounds(S.liveSoundToggle)
    local _,achievementTop=bounds(row)
    check(achievementTop>=alertBottom and achievementTop>=rowBottom,tag.."the achievement row sits below the alert sound row")
    for _,a in ipairs({row,slider,label,button}) do
        for _,b in ipairs({S.liveSoundToggle,S.volumeSlider,S.volumeLabel,S.testSoundButton}) do
            check(not overlaps(a,b),tag.."achievement and alert widgets do not overlap")
        end
    end
    check(not overlaps(slider,button) and not overlaps(label,button) and not overlaps(slider,label),
        tag.."the achievement slider, label and button do not overlap")
    local _,_,sliderY=slider:GetPoint()
    local _,_,buttonY=button:GetPoint()
    check(sliderY==buttonY-4,tag.."the slider is aligned with the button")
    local _,_,right=bounds(button)
    check(right<=width-S.DetailWidth()-24,tag.."the button stays inside the pane column")
    check(S.achievementSoundToggle:GetWidth()<=width-48,tag.."the row fits the pane")
end

-- Section title and button: title aligned with the alert "Sound" title, 58px below the alert button, same width rule.
local function titled(content,text)
    for _,child in ipairs(content.children) do
        if child.caption and child.caption:GetText()==text then return child end
    end
end
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    for _,width in ipairs({1000,484}) do
        local p,_,S=login(nil,nil,false,locale)
        S.settings:Arrange(width)
        local tag=locale.." at "..width..": "
        local content=S.achievementSoundToggle:GetParent()
        local sound,unlock=titled(content,p.L("Sound")),titled(content,p.L("Achievement sound"))
        check(sound and unlock,tag.."both section titles exist")
        local _,soundX=sound:GetPoint()
        local _,unlockX,unlockY=unlock:GetPoint()
        local _,_,alertY=S.testSoundButton:GetPoint()
        check(unlockX==soundX,tag.."the achievement title aligns with the alert Sound title")
        check(unlockY==alertY-58,tag.."the achievement title sits 58px below the alert sound row")
        local button,alert=S.achievementTestSoundButton,S.testSoundButton
        check(button:GetWidth()>=button.label:GetUnboundedStringWidth()+32,tag.."the achievement button fits its label")
        check(button:GetWidth()==alert:GetWidth(),tag.."the achievement button width follows the alert button rule")
        check(alert:GetWidth()==math.ceil(alert.label:GetUnboundedStringWidth())+32,tag.."the Test sound width is exactly label+32, no minimum")
    end
end

-- The scrolled body reaches the new row.
do
    local _,_,S=login()
    S.settings:Arrange(484)
    local _,_,_,buttonBottom=bounds(S.achievementTestSoundButton)
    local content=S.achievementSoundToggle:GetParent()
    check(content:GetHeight()>=buttonBottom,"the scroll body is tall enough for the achievement row")
end

-- First text of a toggle row is its caption.
local function caption(control)
    for _,child in ipairs(control.children) do
        if child.kind=="FontString" then return child:GetText() end
    end
end

-- French strings.
do
    local p,_,S=login(nil,nil,false,"frFR")
    check(caption(S.achievementSoundToggle)=="Jouer un son avec les succès","the toggle caption is French")
    check(S.achievementTestSoundButton.label:GetText()=="Tester","the test button is French")
    check(p.L("Achievement sound")=="Son des succès","the section title is French")
    check(p.L("Achievement sound is unavailable.")=="Le son des succès est indisponible.","the unavailable text is French")
    local _,_,S2=login(nil,nil,true,"frFR")
    check(caption(S2.achievementSoundToggle)=="Le son des succès est indisponible.","the unavailable caption is French")
    local _,_,S3=login(nil,nil,true)
    check(caption(S3.achievementSoundToggle)=="Achievement sound is unavailable.","the unavailable caption is English")
    local _,_,S4=login()
    check(caption(S4.achievementSoundToggle)=="Play sound with achievements","the toggle caption is English")
end

print(string.format("RESULT achievement-sound %d passed 0 failed",count))
