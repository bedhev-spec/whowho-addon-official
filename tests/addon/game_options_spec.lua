-- WhoWho's page in the game's Options > AddOns: registration, texts, the button and the gamepad fallback. Simulated Blizzard API.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

-- A panel method raises unless it is called with the panel itself, as the client does for a method called with a dot.
local function method(r,fn)
    return function(self,...)
        if self~=r.e.SettingsPanel then error("panel method called without the panel") end
        return fn(...)
    end
end

-- Fake Settings API and options panel; the panel follows Blizzard's show and leave sequence.
local function rig(opts)
    opts=opts or {}
    local p,s,e=H.fresh(root,nil,{1280,800},{region=3,time=100})
    -- The harness has no button template: the smallest fake gives the button the template's text region.
    local create=e.CreateFrame
    e.CreateFrame=function(kind,name,parent,template)
        local f=create(kind,name,parent,template)
        if template~=nil then
            assert(template=="UIPanelButtonTemplate","unknown template "..tostring(template))
            local fs=f:CreateFontString(nil,"OVERLAY","GameFontNormal")
            f.GetFontString=function() return fs end
            f.SetText=function(_,text) fs:SetText(text) end
            f.GetText=function() return fs:GetText() end
        end
        return f
    end
    local r={p=p,s=s,e=e,combat=false,registered={},added={},closes={},reports={}}
    e.GetLocale=function() return opts.locale or "enUS" end
    e.InCombatLockdown=function() return r.combat end
    s.errorHandler=function(err) r.reports[#r.reports+1]=tostring(err) end
    e.Enum={InputDeviceInterfaceType={KeyboardAndMouse=1,Gamepad=2}}
    r.style=1
    e.C_InputInterfaceStyle={GetCurrentStyle=function() return r.style end}
    if not opts.noSettings then
        e.Settings={
            RegisterCanvasLayoutCategory=function(frame,name)
                if opts.registerThrows then error("register boom") end
                local category={frame=frame,name=name}; r.registered[#r.registered+1]=category; return category
            end,
            RegisterAddOnCategory=function(category) r.added[#r.added+1]=category end,
        }
        if opts.partial then e.Settings[opts.partial]=nil end
    end
    r.panelShown=true
    e.SettingsPanel={
        IsShown=method(r,function() return r.panelShown end),
        Close=method(r,function(commit) r.closes[#r.closes+1]=commit; r.panelShown=false end),
    }
    if opts.mutate then opts.mutate(r) end
    s:event("ADDON_LOADED","WhoWho")
    return r
end

local function display(r,frame)
    r.canvas=r.canvas or r.e.CreateFrame("Frame",nil,r.e.UIParent)
    frame:SetParent(r.canvas); frame:ClearAllPoints(); frame:SetAllPoints(); frame:Show()
    if frame.OnRefresh then frame:OnRefresh() end
end
local function leave(frame) frame:SetParent(nil); frame:ClearAllPoints(); frame:Hide() end
local function page(r) return r.registered[1] and r.registered[1].frame end

-- Registered once, under our name, as an AddOns page that starts hidden.
do
    local r=rig()
    check(r.p.initialized,"boot completed")
    check(#r.registered==1 and r.registered[1].name=="WhoWho","one canvas category named WhoWho")
    check(#r.added==1 and r.added[1]==r.registered[1],"the same category is added to AddOns")
    check(not page(r):IsShown(),"the page starts hidden")
    r.p.GameOptions.install()
    check(#r.registered==1 and #r.added==1,"a second install registers nothing")
    check(#r.reports==0,"no error reported")
    check(r.e.Settings.RegisterCanvasLayoutCategory~=nil and r.p.Settings~=r.e.Settings,"our Settings module stays separate from Blizzard's")
end

-- Missing or partly missing API: nothing registered, boot goes on, no report.
for _,case in ipairs({{noSettings=true,label="no Settings"},{partial="RegisterCanvasLayoutCategory",label="no canvas function"},{partial="RegisterAddOnCategory",label="no add-on function"}}) do
    local r=rig(case)
    check(r.p.initialized and #r.reports==0,case.label..": boot completes without a report")
    check(#r.registered==0 and #r.added==0,case.label..": nothing is added")
end

-- A throw in Blizzard's function: reported once, boot continues, no registration, nothing visible.
do
    local r=rig({registerThrows=true})
    check(r.p.initialized and r.p.Launcher.button~=nil and r.e.WhowhoAchievementDB~=nil and r.e.WhowhoGroupDB~=nil,"the boot continues past the throw: later steps ran")
    check(#r.reports==1 and r.reports[1]:find("register boom",1,true),"the error is reported once")
    check(#r.added==0,"no category is added")
    local frame=r.p.GameOptions.frame()
    check(frame==nil or not frame:IsShown(),"no half-visible frame")
    r.p.GameOptions.install()
    check(#r.reports==1 and #r.registered==0,"no second try")
end

-- Texts: English and French, each show reads the language again.
local TEXTS={
    en={tagline="Friends, foes and run-ins",button="Open settings",note="Open WhoWho from its minimap button, then go to Settings."},
    fr={tagline="Vos amis, vos ennemis, vos rencontres",button="Ouvrir les paramètres",note="Ouvrez WhoWho depuis son bouton sur la minicarte, puis allez dans Paramètres."},
}
local function texts(r,frame,language)
    local want=TEXTS[language]
    check(frame.name:GetText()=="WhoWho","title ("..language..")")
    check(frame.tagline:GetText()==want.tagline,"tagline ("..language..")")
    check(frame.version:GetText()=="Version "..r.p.version,"version ("..language..")")
    check(frame.note:GetText()==want.note,"gamepad sentence ("..language..")")
    check(frame.button:GetText()==want.button,"button ("..language..")")
end
-- Bottom edge of the column relative to the page centre, walked down the real anchors from the mascot's top (+y is up).
local function bottom(frame,last)
    local y=frame.mascot.points[1][5]-frame.mascot.height
    for _,item in ipairs({frame.name,frame.tagline,frame.version}) do
        y=y+item.points[1][5]-item:GetStringHeight()
    end
    return y+last.points[1][5]-(last==frame.button and frame.button.height or last:GetStringHeight())
end
do
    local r=rig()
    local frame=page(r)
    display(r,frame)
    texts(r,frame,"en")
    check(frame.button:IsShown() and not frame.note:IsShown(),"button shown, gamepad sentence hidden")
    -- One centred column: each element hangs from the one above, centred, with a gap.
    local top=frame.mascot.points[1]
    check(top[1]=="TOP" and top[2]==frame and top[3]=="CENTER" and top[4]==0 and top[5]==220,"the mascot is centred, 220 px above the middle")
    local chain={{frame.name,frame.mascot},{frame.tagline,frame.name},{frame.version,frame.tagline},{frame.button,frame.version},{frame.note,frame.version}}
    local gaps={8,6,4,40,40}
    for index,pair in ipairs(chain) do
        check(pair[1].points[1][5]==-gaps[index],"gap "..index.." is "..gaps[index])
        local point=pair[1].points[1]
        check(#pair[1].points==1 and point[1]=="TOP" and point[2]==pair[2] and point[3]=="BOTTOM" and point[4]==0 and point[5]<0,"centred on and below the element above")
    end
    check(frame.mascot.texture==r.p.media.."MascotMain.tga" and frame.mascot.width==256 and frame.mascot.height==256,"the mascot texture at its native size")
    check(frame.name.font=="GameFontNormalHuge" and frame.tagline.font=="GameFontHighlightMedium" and frame.version.font=="GameFontHighlightMedium" and frame.note.font=="GameFontHighlightMedium","game font objects")
    local grey=frame.version.textColor
    check(grey and grey[1]==.6 and grey[2]==.6 and grey[3]==.6,"the version is grey")
    check(frame.button.template=="UIPanelButtonTemplate" and frame.button.height==40,"the game's button template, 40 high")
    check(frame.button.width>=220 and frame.button.width>=frame.button:GetFontString():GetStringWidth()+40,"button wide enough for its text (en)")
    check(frame.mascot.points[1][5]<=250 and bottom(frame,frame.button)>=-250,"the column fits a 500 px canvas")
    leave(frame)
    r.e.GetLocale=function() return "frFR" end
    r.p.InitLanguage()
    display(r,frame)
    texts(r,frame,"fr")
    check(frame.button.width>=220 and frame.button.width>=frame.button:GetFontString():GetStringWidth()+40,"button wide enough for its text (fr)")
    leave(frame)
    r.e.GetLocale=function() return "deDE" end
    r.p.InitLanguage()
    display(r,frame)
    check(frame.button.width>=220 and frame.button.width>=frame.button:GetFontString():GetStringWidth()+40,"button wide enough for its text (de)")
    check(bottom(frame,frame.note)>=-250,"the German column fits a 500 px canvas")
    -- A long text widens the button past its minimum, with 20 px on each side.
    leave(frame)
    frame.button:GetFontString().GetStringWidth=function() return 300 end
    display(r,frame)
    check(frame.button.width==340,"a long text widens the button")
    -- The gamepad sentence is centred, wrapped to a fixed width.
    check(frame.note.width==420 and frame.note.justifyH=="CENTER" and frame.note.SetWordWrapArgs and frame.note.SetWordWrapArgs[1]==true,"the sentence is centred and wrapped at 420")
    check(bottom(frame,frame.note)>=-250,"the column with the sentence fits a 500 px canvas")
    local r2=rig({locale="frFR"})
    display(r2,page(r2))
    texts(r2,page(r2),"fr")
end

-- Click: opens our window on Settings, then closes Blizzard's panel with commit.
do
    local r=rig()
    local S=r.p.Shell
    local frame=page(r)
    display(r,frame)
    frame.button:Click()
    check(S.window:IsShown() and S.section=="settings","closed window opens on Settings")
    check(#r.closes==1 and r.closes[1]==true,"Blizzard's panel closed once with true")
    check(S.window:IsShown(),"our window stays visible after the panel closes")
    check(#r.reports==0,"no error")

    -- From an open window on another page.
    S.SetSection("friends")
    check(S.section=="friends","moved to another page")
    r.panelShown=true; r.closes={}
    frame.button:Click()
    check(S.section=="settings" and S.window:IsShown(),"open window ends on Settings")
    check(#r.closes==1 and r.closes[1]==true,"panel closed again")

    -- A panel that is not shown is left alone.
    S.SetSection("friends"); r.panelShown=false; r.closes={}
    frame.button:Click()
    check(S.section=="settings" and #r.closes==0,"a hidden panel gets no Close")
end

-- Combat: our window opens, Blizzard's panel is left alone.
do
    local r=rig()
    r.combat=true
    local frame=page(r)
    display(r,frame)
    frame.button:Click()
    check(r.p.Shell.window:IsShown() and r.p.Shell.section=="settings","combat: window open on Settings")
    check(#r.closes==0,"combat: Close not called")
    check(#r.reports==0,"combat: no error")
end

-- Close missing or throwing: no error, our window stays open.
for _,case in ipairs({
    {label="no Close",panel=function(r) return {IsShown=method(r,function() return r.panelShown end)} end},
    {label="throwing Close",panel=function(r) return {IsShown=method(r,function() return true end),Close=method(r,function() error("close boom") end)} end},
    {label="no panel",panel=function() return nil end},
}) do
    local r=rig()
    r.e.SettingsPanel=case.panel(r)
    local frame=page(r)
    display(r,frame)
    local ok,err=pcall(frame.button.Click,frame.button)
    check(ok,case.label..": no error "..tostring(err))
    check(r.p.Shell.window:IsShown() and r.p.Shell.section=="settings",case.label..": window stays open")
    check(#r.reports==0,case.label..": nothing reported")
end

-- Unapplied settings: Blizzard's panel is left open; a method that is missing closes as before.
for _,case in ipairs({
    {label="unapplied",method=function() return true end,closes=0},
    {label="nothing unapplied",method=function() return false end,closes=1},
    {label="method missing",method=false,closes=1},
    {label="method throwing",method=function() error("unapplied boom") end,closes=0},
    {label="unreadable answer",method=function(r) return r.s.secret end,closes=0},
    {label="no answer",method=function() return nil end,closes=0},
}) do
    local r=rig()
    if case.method then r.e.SettingsPanel.HasUnappliedSettings=method(r,function() return case.method(r) end) end
    local frame=page(r)
    display(r,frame)
    local ok,err=pcall(frame.button.Click,frame.button)
    check(ok,case.label..": no error "..tostring(err))
    check(r.p.Shell.window:IsShown() and r.p.Shell.section=="settings",case.label..": our window on Settings")
    check(#r.closes==case.closes and (case.closes==0)==r.panelShown,case.label..": Close calls "..case.closes)
    check(#r.reports==0,case.label..": nothing reported")
end

-- A dialog scrim refuses the section change: no error, window still opens, panel closes.
do
    local r=rig()
    local S=r.p.Shell
    S.Open(); S.SetSection("friends")
    S.scrim:Show()
    local frame=page(r)
    display(r,frame)
    local ok,err=pcall(frame.button.Click,frame.button)
    check(ok,"scrim: no error "..tostring(err))
    check(#r.reports==0,"scrim: nothing reported")
    check(S.window:IsShown() and S.section=="friends","scrim: window open, section unchanged")
    check(#r.closes==1,"scrim: panel closed")
end

-- Our window fails to open: reported, Blizzard's panel stays.
do
    local r=rig()
    local S=r.p.Shell
    S.Open=function() error("open boom") end
    local frame=page(r)
    display(r,frame)
    local ok=pcall(frame.button.Click,frame.button)
    check(ok,"open failure: the click does not raise")
    check(#r.closes==0 and r.panelShown,"open failure: Blizzard's panel stays open")
    check(#r.reports==1 and r.reports[1]:find("open boom",1,true),"open failure: reported once")
end

-- The section switch throws: reported once, the window is open, so Blizzard's panel still closes.
do
    local r=rig()
    local S=r.p.Shell
    S.SetSection=function() error("section boom") end
    local frame=page(r)
    display(r,frame)
    check(pcall(frame.button.Click,frame.button),"section failure: the click does not raise")
    check(S.window:IsShown() and #r.closes==1,"section failure: window open, panel closed")
    check(#r.reports==1 and r.reports[1]:find("section boom",1,true),"section failure: reported once")
end

-- Minimap button hidden: the gamepad sentence names the command, chosen again on each show.
for _,case in ipairs({
    {"enUS","Type /wwpreview to open WhoWho, then go to Settings."},
    {"frFR","Tapez /wwpreview pour ouvrir WhoWho, puis allez dans Paramètres."},
}) do
    local r=rig({locale=case[1]})
    local frame=page(r)
    local language=case[1]:sub(1,2)
    r.style=2
    display(r,frame)
    texts(r,frame,language)
    leave(frame); r.p.db.minimapButton=false; display(r,frame)
    check(frame.note:IsShown() and frame.note:GetText()==case[2],"hidden button: command sentence ("..language..")")
    leave(frame); r.p.db.minimapButton=true; display(r,frame)
    texts(r,frame,language)
end

-- Gamepad: no button, a text instead; back to the button when the style changes.
do
    local r=rig()
    local frame=page(r)
    r.style=2
    display(r,frame)
    check(not frame.button:IsShown() and frame.note:IsShown(),"gamepad: no button, the sentence instead")
    texts(r,frame,"en")
    leave(frame)
    r.style=1
    display(r,frame)
    check(frame.button:IsShown() and not frame.note:IsShown(),"keyboard again: button back")
    texts(r,frame,"en")
    -- Unreadable style: the button stays.
    leave(frame)
    r.style=r.s.secret
    display(r,frame)
    check(frame.button:IsShown(),"unreadable style: button shown")
    texts(r,frame,"en")
    -- A throwing style read counts as not gamepad.
    leave(frame)
    r.e.C_InputInterfaceStyle.GetCurrentStyle=function() error("style boom") end
    display(r,frame)
    check(frame.button:IsShown(),"throwing style: button shown")
    -- No C_InputInterfaceStyle at all: no error, button shown.
    leave(frame)
    r.e.C_InputInterfaceStyle=nil
    check(pcall(display,r,frame),"missing style API: no error")
    check(frame.button:IsShown(),"missing style API: button shown")
    r.e.C_InputInterfaceStyle={GetCurrentStyle=function() return nil end}
    -- No Enum: not gamepad even when the style is nil.
    leave(frame)
    r.e.C_InputInterfaceStyle.GetCurrentStyle=function() return nil end
    r.e.Enum=nil
    display(r,frame)
    check(frame.button:IsShown(),"no Enum: button shown")
end

print("RESULT game_options "..count.." passed")
