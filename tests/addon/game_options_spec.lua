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
local function texts(r,frame,language)
    local P=r.p
    local pad=r.style==2
    local note=pad and ({en="Open WhoWho from its minimap button, then go to Settings.",fr="Ouvrez WhoWho depuis son bouton sur la minicarte, puis allez dans Paramètres."})[language]
        or ({en="WhoWho's settings are in its own window.",fr="Les paramètres de WhoWho se trouvent dans sa propre fenêtre."})[language]
    check(frame.name:GetText()=="WhoWho","title ("..language..")")
    check(frame.version:GetText()=="Version "..P.version,"version ("..language..")")
    check(frame.note:GetText()==note,"note ("..language..")")
    check(frame.button.label:GetText()==({en="Open WhoWho settings",fr="Ouvrir les paramètres de WhoWho"})[language],"button ("..language..")")
end
do
    local r=rig()
    local frame=page(r)
    display(r,frame)
    texts(r,frame,"en")
    check(frame.button:IsShown(),"button shown")
    local anchor=frame.button.points[1]
    check(anchor[1]=="TOPLEFT" and anchor[2]==frame.note and anchor[3]=="BOTTOMLEFT" and anchor[5]<0,"the button sits under the note")
    local mascot
    for _,child in ipairs(frame.children) do if child.kind=="Texture" then mascot=child end end
    check(mascot and mascot.texture==r.p.media.."MascotMain.tga" and mascot.width==96 and mascot.height==96,"the mascot texture and size")
    check(frame.button.width>=frame.button.label:GetUnboundedStringWidth()+32,"button fits its text (en)")
    leave(frame)
    r.e.GetLocale=function() return "frFR" end
    r.p.InitLanguage()
    display(r,frame)
    texts(r,frame,"fr")
    check(frame.button.width>=frame.button.label:GetUnboundedStringWidth()+32,"button fits its text (fr)")
    -- The line wraps inside the canvas: anchored left and right, wrap on.
    local left,right
    for _,point in ipairs(frame.note.points) do
        if point[1]=="TOPLEFT" then left=true elseif point[1]=="TOPRIGHT" then right=true end
    end
    check(left and right,"the line is anchored on both sides")
    check(frame.note.SetWordWrapArgs==nil or frame.note.SetWordWrapArgs[1]~=false,"the line wraps")
    local r2=rig({locale="frFR"})
    display(r2,page(r2))
    texts(r2,page(r2),"fr")
end

-- Every palette keeps the texts readable on Blizzard's dark panel.
do
    local r=rig()
    local P=r.p
    local function lum(c)
        local function lin(v) return v<=.03928 and v/12.92 or ((v+.055)/1.055)^2.4 end
        return .2126*lin(c[1])+.7152*lin(c[2])+.0722*lin(c[3])
    end
    local panel=lum({.1,.1,.1})
    local frame=page(r)
    for _,preset in ipairs(P.interfaceColors) do
        P.ApplyInterfaceColor(preset.id)
        display(r,frame)
        for _,label in ipairs({frame.name,frame.version,frame.note}) do
            check((lum(label.textColor)+.05)/(panel+.05)>=4.5,preset.id..": text contrast on a dark panel")
        end
        leave(frame)
    end
    P.ApplyInterfaceColor(P.defaultInterfaceColor)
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

-- Gamepad: no button, a text instead; back to the button when the style changes.
do
    local r=rig()
    local frame=page(r)
    r.style=2
    display(r,frame)
    check(not frame.button:IsShown(),"gamepad: no button")
    texts(r,frame,"en")
    leave(frame)
    r.style=1
    display(r,frame)
    check(frame.button:IsShown(),"keyboard again: button back")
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
