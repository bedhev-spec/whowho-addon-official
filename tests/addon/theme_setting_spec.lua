-- Settings > General theme switch: the saved choice, the reload line, the answer in combat, the unavailable state, the hidden Colors row and the layout. Simulated.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/skin_support.lua")(root,H)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function eq(a,b,msg) check(a==b,msg.." (got "..tostring(a)..", want "..tostring(b)..")") end

-- The general tab of a login. combat and reloads are the spec's to steer.
local function open(width,saved,mode,language)
    local p,s,e,S=K.boot(width,saved,mode,language)
    local state={combat=false,reloads=0}
    e.InCombatLockdown=function() return state.combat end
    e.ReloadUI=function() state.reloads=state.reloads+1 end
    S.SetSection("settings"); S.settingsTabs.general:Click()
    return p,e,S,state
end
local function chosen(S)
    local function on(button) return button.baseColor[4]>0 end
    return on(S.themeSwitch.buttons.forever) and "forever" or on(S.themeSwitch.buttons.whowho) and "whowho"
end
local function lineShown(S) return S.themeNote:IsShown() end
local function top(f) local at=f.points[#f.points]; return -at[3] end

-- Choice and line, both directions.
do
    local p,e,S,state=open(1284,nil)
    eq(chosen(S),"whowho","no saved theme shows WhoWho")
    check(not lineShown(S) and not S.themeReload:IsShown(),"no line at rest")
    check(S.themeSwitch.SetAlphaArgs==nil,"the switch is at full strength")
    S.themeSwitch.buttons.forever:Click()
    eq(p.db.theme,"forever","a click saves the choice")
    eq(chosen(S),"forever","and shows it")
    check(lineShown(S) and S.themeNote.text=="Reload to apply the theme." and S.themeReload:IsShown() and S.themeReload.label.text=="Reload now","the reload line and button appear")
    check(not p.ForeverSkin.active() and p.skin==nil and p.colors.copper[1]<.8,"nothing else changes on screen")
    eq(state.reloads,0,"a choice never reloads")
    S.themeSwitch.buttons.whowho:Click()
    check(p.db.theme==nil and chosen(S)=="whowho" and not lineShown(S) and not S.themeReload:IsShown(),"choosing the running theme again removes the line")
    S.themeSwitch.buttons.forever:Click()
    S.themeReload:Click()
    eq(state.reloads,1,"Reload now reloads once")
    state.combat=true
    S.themeReload:Click()
    eq(state.reloads,1,"and never in combat")
    state.combat=false
    e.ReloadUI=nil
    check(pcall(S.themeReload.Click,S.themeReload),"a missing ReloadUI is harmless")
end
do
    local p,e,S,state=open(1284,{theme="forever"})
    eq(chosen(S),"forever","a saved forever shows Forever")
    check(not lineShown(S) and p.ForeverSkin.active(),"running it: no line")
    S.themeSwitch.buttons.whowho:Click()
    check(p.db.theme==nil and lineShown(S) and S.themeReload:IsShown(),"leaving it saves nothing and asks for a reload")
    S.themeSwitch.buttons.forever:Click()
    check(p.db.theme=="forever" and not lineShown(S),"choosing it again removes the line")
    check(p.ForeverSkin.active() and p.skin~=nil,"the running skin is untouched")
    eq(state.reloads,0,"no reload without the button")
end
-- The two names the player reads, exactly, in both languages and with each theme running.
for _,language in ipairs({"enUS","frFR","deDE"}) do
    for _,saved in ipairs({{},{theme="forever"}}) do
        local _,_,S=open(1284,saved,nil,language)
        local tag=language.." "..(saved.theme or "whowho").." running"
        eq(S.themeSwitch.buttons.whowho.label:GetText(),"WhoWho",tag..": the first name")
        eq(S.themeSwitch.buttons.forever.label:GetText(),"Forever",tag..": the second name")
    end
end
-- The reload from the banner still works and the button uses the same path.
do
    local p,e,S,state=open(1284,nil)
    p.SaveReminder.reload(); eq(state.reloads,1,"SaveReminder.reload reloads")
    state.combat=true; p.SaveReminder.reload(); eq(state.reloads,1,"not in combat")
    state.combat=false; p.SaveReminder.click(); eq(state.reloads,1,"the banner click does nothing while no banner shows")
end

-- A click in combat is answered on the line; a pick and a reopened page bring the usual line back.
local lines={enUS={"Reload to apply the theme.","Try again after combat."},
    frFR={"Rechargez l’interface pour appliquer le thème.","Impossible en combat. Réessayez après le combat."},
    deDE={"Zum Anwenden des Designs neu laden.","Nach dem Kampf erneut versuchen."}}
local themes={whowho="forever",forever="whowho"}
for running,other in pairs(themes) do
    for language,text in pairs(lines) do
        local tag=running.." "..language
        local p,e,S,state=open(1284,{theme=running=="forever" and "forever" or nil},nil,language)
        local function refuse(how)
            state.combat=true; S.themeReload:Click()
            eq(S.themeNote.text,text[2],tag..": a click in combat says so "..how)
            check(lineShown(S) and S.themeReload:IsShown(),tag..": the line and the button stay "..how)
        end
        local function usual(how)
            eq(S.themeNote.text,text[1],tag..": the usual line is back "..how)
            check(lineShown(S) and S.themeReload:IsShown(),tag..": with its button "..how)
            eq(S.themeNote:GetWidth(),math.ceil(S.themeNote:GetUnboundedStringWidth())+2,tag..": at its own width "..how)
        end
        S.themeSwitch.buttons[other]:Click()
        refuse("at first"); refuse("again")
        eq(state.reloads,0,tag..": and does not reload")
        S.themeSwitch.buttons[other]:Click()
        usual("after the same pick")
        refuse("after a pick")
        S.themeSwitch.buttons[running]:Click()
        check(not lineShown(S) and not S.themeReload:IsShown(),tag..": the running theme removes the line")
        S.themeSwitch.buttons[other]:Click()
        usual("after both picks")
        refuse("before the page closes")
        S.SetSection("friend"); S.SetSection("settings")
        usual("on a reopened page")
        eq(state.reloads,0,tag..": still no reload")
        refuse("before the fight ends")
        state.combat=false; S.themeReload:Click()
        eq(state.reloads,1,tag..": a click after combat reloads once")
        eq(S.themeNote.text,text[1],tag..": and no longer speaks of combat")
    end
end

-- Not available: the switch shows WhoWho, takes no clicks and says why; the saved choice stays.
for _,saved in ipairs({{},{theme="forever"}}) do
    local p,e,S=open(1284,saved,"noTexture")
    local tag=saved.theme and "saved forever" or "nothing saved"
    eq(chosen(S),"whowho",tag..": shows WhoWho")
    eq(S.themeSwitch.SetAlphaArgs[1],.5,tag..": drawn at half strength")
    check(lineShown(S) and S.themeNote.text=="Not available in this game version." and not S.themeReload:IsShown(),tag..": the note, without a button")
    for _,button in pairs(S.themeSwitch.buttons) do
        check(not button:IsEnabled(),tag..": a side takes no clicks")
        button:Click()
        if button.scripts.OnClick then button.scripts.OnClick(button,"LeftButton") end
    end
    eq(p.db.theme,saved.theme,tag..": the saved choice is not changed")
    eq(chosen(S),"whowho",tag..": and still shows WhoWho")
end

-- French texts.
do
    local p,e,S=open(1284,nil,nil,"frFR")
    eq(S.themeTitle.text,"Thème","French title")
    S.themeSwitch.buttons.forever:Click()
    eq(S.themeNote.text,"Rechargez l’interface pour appliquer le thème.","French reload line")
    eq(S.themeReload.label.text,"Recharger","French button")
    local q,_,T=open(1284,nil,"noNine","frFR")
    eq(T.themeNote.text,"Indisponible dans cette version du jeu.","French unavailable line")
end

-- The theme switch's track under the skin fits its height.
do
    local _,_,S=open(1284,{theme="forever"})
    local track
    for _,child in ipairs(S.themeSwitch.children) do if child.skinOwn and child.atlas=="common-dropdown-bg" then track=child end end
    check(track and track.sliceMargins[2]+track.sliceMargins[4]<=S.themeSwitch:GetHeight(),"the theme switch's track margins fit its height")
end

-- Colors: shown with the WhoWho theme, hidden and without room under the skin.
do
    local p,e,S=open(1284,nil)
    check(S.colorsTitle:IsShown(),"Colors is shown with the WhoWho theme")
    local count=0
    for _,swatch in pairs(S.interfaceColorChoices) do count=count+1; check(swatch:IsShown(),"and so are its swatches") end
    check(count>0,"there are swatches")
    local scaleOff=top(S.scaleSlider)
    local q,_,T=open(1284,{theme="forever"})
    check(not T.colorsTitle:IsShown(),"Colors is hidden under the skin")
    for _,swatch in pairs(T.interfaceColorChoices) do check(not swatch:IsShown(),"and so are its swatches") end
    eq(scaleOff-top(T.scaleSlider),34,"the Colors row takes no space (the scale control moves up by its 34 px)")
    -- The line below the switch pushes everything under it down.
    S.themeSwitch.buttons.forever:Click()
    check(top(S.scaleSlider)>scaleOff,"the reload line moves the rows below down")
    S.themeSwitch.buttons.whowho:Click()
    eq(top(S.scaleSlider),scaleOff,"and removing it moves them back")
end

-- Layout: nothing overlaps at the three widths, in both languages, with and without the line.
local function rect(f,kind)
    local at=f.points[#f.points]
    local w,h=f:GetWidth(),f:GetHeight()
    if kind=="label" then w=math.ceil(f:GetUnboundedStringWidth()); h=math.max(h,math.ceil(f:GetStringHeight())) end
    return {x=at[2],y=-at[3],w=w,h=h}
end
local function disjoint(a,b) return a.x+a.w<=b.x+1e-6 or b.x+b.w<=a.x+1e-6 or a.y+a.h<=b.y+1e-6 or b.y+b.h<=a.y+1e-6 end
local sides={}
-- click: the theme to pick; refused: then a reload click in combat.
local function layout(width,language,saved,mode,click,narrow,refused)
    local p,e,S,state=open(width,saved,mode,language)
    if click then S.themeSwitch.buttons[click]:Click() end
    if refused then
        local before=rect(S.themeReload)
        state.combat=true; S.themeReload:Click()
        eq(S.themeNote.text,lines[language][2],width.." "..language..": the layout under test shows the combat line")
        -- The other text moves the button; a second click at the same spot must still meet it.
        local after=rect(S.themeReload)
        local x,y=before.x+before.w/2,before.y+before.h/2
        check(x>after.x and x<after.x+after.w and y>after.y and y<after.y+after.h,
            width.." "..language.." to "..click..": the mouse stays on the button after a refused click (from "..before.x..","..before.y.." to "..after.x..","..after.y..")")
    end
    -- A pane narrower than the line and the button together puts the button under the text.
    if narrow then S.settings:SetWidth(narrow); S.settings:Arrange(narrow) end
    local tag=width.." "..tostring(language).." "..tostring(mode or (refused and "combat line" or click and "line" or "plain"))
    local parts={{"title",rect(S.themeTitle,"label")},{"switch",rect(S.themeSwitch)},{"slider",rect(S.scaleSlider)}}
    if S.themeNote:IsShown() then parts[#parts+1]={"note",rect(S.themeNote,"label")} end
    if S.themeReload:IsShown() then parts[#parts+1]={"button",rect(S.themeReload)} end
    if S.colorsTitle:IsShown() then
        parts[#parts+1]={"colors",rect(S.colorsTitle,"label")}
        for id,swatch in pairs(S.interfaceColorChoices) do parts[#parts+1]={"swatch "..id,rect(swatch)} end
    end
    if S.themeReload:IsShown() then
        local note,button=rect(S.themeNote,"label"),rect(S.themeReload)
        sides[button.y>=note.y+note.h and "under" or "beside"]=true
        -- Beside the button, the line is centred on it.
        if button.y<note.y+note.h then eq(note.y,button.y+math.floor((button.h-note.h)/2),tag..": the line is centred beside its button") end
    end
    for i=1,#parts do
        local r=parts[i][2]
        check(r.x>=0 and r.x+r.w<=S.settings:GetWidth(),tag..": "..parts[i][1].." fits the pane ("..r.x.."+"..r.w.." in "..S.settings:GetWidth()..")")
        for j=i+1,#parts do check(disjoint(r,parts[j][2]),tag..": "..parts[i][1].." and "..parts[j][1].." do not overlap") end
    end
    return S
end
for _,width in ipairs({1284,1054,724}) do
    for _,language in ipairs({"enUS","frFR","deDE"}) do
        layout(width,language,nil)
        layout(width,language,nil,nil,"forever")
        layout(width,language,nil,nil,"forever",nil,true)
        layout(width,language,{theme="forever"})
        layout(width,language,{theme="forever"},nil,false)
        layout(width,language,{theme="forever"},nil,"whowho",nil,true)
        layout(width,language,nil,"noTexture")
    end
end

layout(724,"frFR",nil,nil,"forever",420)
layout(724,"frFR",nil,nil,"forever",420,true)
layout(724,"deDE",nil,nil,"forever",420)
layout(724,"deDE",nil,nil,"forever",420,true)
check(sides.under and sides.beside,"the button sits beside the line when it fits and under it when not")
print(("RESULT theme setting %d passed"):format(count))
