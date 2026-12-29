-- The one-time guild leaderboard window: everybody gets it once after login, never in combat.
-- Only OK and Settings answer it. Escape and the client's own closing do not; nothing is sent before an answer.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/skin_support.lua")(root,H)
local T=dofile(root.."/tests/addon/leaderboard_support.lua")(root)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function copy(value)
    if type(value)~="table" then return value end
    local out={}
    for k,v in pairs(value) do out[k]=copy(v) end
    return out
end

-- One login. o: prefs (saved settings), combat (InCombatLockdown result), db (address book), without (no leaderboard file).
-- answers lists the consent calls.
local function login(o)
    o=o or {}
    local p,s,e=H.fresh(root,o.prefs,nil,{region=3,time=1000,db=o.db})
    local state={combat=o.combat==true,answers={}}
    e.InCombatLockdown=function() return state.combat end
    if o.without then p.GuildLeaderboard=nil
    else
        local consent=p.GuildLeaderboard.consent
        p.GuildLeaderboard.consent=function(startNow)
            state.answers[#state.answers+1]=tostring(startNow)
            return consent(startNow)
        end
    end
    s:event("ADDON_LOADED","WhoWho")
    return p,s,e,state
end
local function answers(state) return table.concat(state.answers,",") end
local function notice(e) return e.WhowhoPreviewNewLookNotice end
local function shown(e) local f=notice(e); return f~=nil and f:IsShown() end
local function button(f,text)
    for _,n in ipairs(f.children) do
        if n.kind=="Button" and n.label and n.label:GetText()==text then return n end
    end
end
local function strings(f)
    local out={}
    for _,n in ipairs(f.children) do if n.kind=="FontString" then out[#out+1]=n end end
    return out
end
-- Other modules (Fellowship, invites) also listen on unnamed frames: a waiter is one more than a login with the window seen.
local baseline
local function regenFrames(s)
    local n=0
    for _,f in ipairs(s.nodes) do if f.events.PLAYER_REGEN_ENABLED and f.kind=="Frame" and not f.name then n=n+1 end end
    return n
end
local function waiting(s)
    if not baseline then
        local _,s0=login{prefs={scale=1,leaderboardNoticeSeen=true}}
        baseline=regenFrames(s0)
    end
    return regenFrames(s)>baseline
end

local TITLE="New: the guild leaderboard"
local BODY="Who has the most Friends? Who fills the Blacklist? WhoWho now shares your totals with guildmates who use it, and shows only the order. Names on your lists are never sent."

-- A new install gets it too, with the plan's texts and OK as the primary button.
local p,s,e,state=login()
check(shown(e),"a new install gets the window")
check(p.NewLookNotice.waiting()==true,"banners wait while it is up")
check(p.db.leaderboardNoticeSeen==nil and answers(state)=="","nothing answered yet")
local f=notice(e)
local text=strings(f)
check(#text==2 and text[1]:GetText()==TITLE and text[2]:GetText()==BODY,"title and body")
local ok,settings=button(f,"OK"),button(f,"Settings")
check(ok and ok.rounded=="primary","OK is the primary button")
check(settings and settings.rounded=="quiet","Settings is the other one")
local buttons=0
for _,n in ipairs(f.children) do if n.kind=="Button" then buttons=buttons+1 end end
check(buttons==2,"OK and Settings only")
check(f:GetWidth()==430 and f:GetPoint()=="CENTER","430 wide, centred")
check(f:GetFrameStrata()=="FULLSCREEN_DIALOG","above the WhoWho window")
check(f.EnableMouseArgs and f.EnableMouseArgs[1]==true,"takes mouse clicks")
local medal
for _,n in ipairs(f.children) do
    if n.kind=="Texture" and n.texture==p.media.."Achievement-friend-fellowship.tga" then medal=n end
end
check(medal and medal:GetWidth()==56 and medal:GetHeight()==56,"the medallion")
local entries=0
for _,name in ipairs(e.UISpecialFrames) do if name=="WhowhoPreviewNewLookNotice" then entries=entries+1 end end
check(entries==1,"one Escape entry")
check(not waiting(s),"no combat wait out of combat")
ok:Click()
check(not shown(e) and p.db.leaderboardNoticeSeen==true and p.NewLookNotice.waiting()==false,"OK closes it and marks it seen")
check(answers(state)=="true","OK is one consent with sending: "..answers(state))

-- Second login: none, and the flag survives.
local saved=copy(p.db)
local _,s2,e2=login{prefs=saved}
check(notice(e2)==nil and not waiting(s2),"a second login shows nothing and waits for nothing")
check(e2.WhowhoPreviewDB.leaderboardNoticeSeen==true,"the flag survives a login")

-- An older save gets it, also one that only holds the address book, and one that had the old notice.
check(shown(select(3,login{db={version=1}})),"address book data alone")
check(shown(select(3,login{prefs={scale=1,newLookNoticeSeen=true}})),"the old notice's key means nothing now")

-- What Escape and the client do (CloseSpecialWindows): every shown special frame is hidden.
local function closeSpecialWindows(env)
    for _,name in ipairs(env.UISpecialFrames) do
        local special=env[name]
        if special and special:IsShown() then special:Hide() end
    end
end

-- That is no answer: not marked, banners released, gone for this session, back at the next login.
local p3,_,e3,state3=login{prefs={scale=1}}
closeSpecialWindows(e3)
check(not shown(e3),"Escape closes it")
check(p3.db.leaderboardNoticeSeen==nil and answers(state3)=="","Escape answers nothing: "..answers(state3))
check(p3.NewLookNotice.waiting()==false,"banners no longer wait")
p3.NewLookNotice.start()
check(not shown(e3) and p3.NewLookNotice.waiting()==false,"it stays closed for the session")
local _,_,again3=login{prefs=copy(p3.db)}
check(shown(again3),"and shows again after a reload")

-- A parent hide (Alt+Z) closes nothing: the window is there when the interface returns.
local p4,_,e4,state4=login{prefs={scale=1}}
e4.UIParent:Hide()
check(notice(e4):IsShown() and p4.db.leaderboardNoticeSeen==nil and answers(state4)=="","a parent hide answers nothing")
e4.UIParent:Show()
check(notice(e4):IsVisible() and p4.NewLookNotice.waiting()==true,"the window is back with the interface")

-- Settings: one consent without sending, the window closes, WhoWho opens on the switch.
local p5,_,e5,state5=login{prefs={scale=1}}
e5.IsInRaid=function() return false end
e5.GetNumSubgroupMembers=function() return 0 end
button(notice(e5),"Settings"):Click()
local S5=p5.Shell
check(not shown(e5) and p5.db.leaderboardNoticeSeen==true,"Settings closes it and marks it seen")
check(answers(state5)=="false","one consent, without sending: "..answers(state5))
check(S5.window:IsShown() and S5.section=="settings" and S5.settingsTabs.general.selected,"Settings > General opens")
check(S5.guildLeaderboardShare:IsVisible(),"with the switch on screen")

-- A failing open is reported and the answer stands.
local p6,s6,e6,state6=login{prefs={scale=1}}
local reports6={}
s6.errorHandler=function(err) reports6[#reports6+1]=tostring(err) end
p6.Shell.OpenSharingSetting=function() error("no page") end
button(notice(e6),"Settings"):Click()
check(#reports6==1 and reports6[1]:find("no page",1,true),"the failure is reported once")
check(not shown(e6) and p6.db.leaderboardNoticeSeen==true and answers(state6)=="false","the answer stands")

-- Combat defers the window until PLAYER_REGEN_ENABLED, then stops listening.
local p8,s8,e8,st=login{prefs={scale=1},combat=true}
check(notice(e8)==nil and waiting(s8) and p8.NewLookNotice.waiting()==true,"combat: no frame, waiting")
s8:event("PLAYER_REGEN_ENABLED")
check(notice(e8)==nil and waiting(s8),"still in combat lockdown: keeps waiting")
st.combat=false
s8:event("PLAYER_REGEN_ENABLED")
check(shown(e8),"combat ends: the window shows")
check(not waiting(s8),"PLAYER_REGEN_ENABLED is unregistered once shown")
s8:event("PLAYER_REGEN_ENABLED")
local frames=0
for _,n in ipairs(s8.nodes) do if n.name=="WhowhoPreviewNewLookNotice" then frames=frames+1 end end
check(frames==1,"one frame only")

-- Unreadable combat state keeps waiting.
local _,s13,e13=H.fresh(root,{scale=1},nil,{region=3,time=1000})
e13.InCombatLockdown=function() return nil end
s13:event("ADDON_LOADED","WhoWho")
check(notice(e13)==nil and waiting(s13),"unreadable combat state keeps waiting")

-- Without the leaderboard file (update applied with /reload): no window, nothing marked, nothing waits.
for _,combat in ipairs({false,true}) do
    local q,s9,e9=login{without=true,combat=combat,prefs={scale=1}}
    check(notice(e9)==nil and not waiting(s9) and q.NewLookNotice.waiting()==false,"no module: no window")
    check(q.db.leaderboardNoticeSeen==nil,"no module: not marked as seen")
end

-- A build that throws midway (rim frame) leaves nothing visible, even when started again.
local p14,s14,e14=H.fresh(root,{scale=1},nil,{region=3,time=1000})
e14.InCombatLockdown=function() return false end
local realCreate=e14.CreateFrame
-- Only the window's own build throws: other boot steps create anonymous frames too.
local building,realStart=false,p14.NewLookNotice.start
p14.NewLookNotice.start=function()
    building=true
    local fine,err=pcall(realStart)
    building=false
    if not fine then error(err,0) end
end
e14.CreateFrame=function(kind,name,...)
    if building and name==nil and kind=="Frame" and e14.WhowhoPreviewNewLookNotice then error("boom") end
    return realCreate(kind,name,...)
end
local reports14={}
s14.errorHandler=function(err) reports14[#reports14+1]=tostring(err) end
s14:event("ADDON_LOADED","WhoWho")
check(p14.initialized==true and p14.db.leaderboardNoticeSeen==nil,"a throwing window does not break the boot or mark it seen")
check(#reports14==1 and reports14[1]:find("boom",1,true),"it is reported once")
check(e14.WhowhoPreviewNewLookNotice~=nil and not notice(e14):IsVisible(),"nothing of the half-built frame is visible")
pcall(p14.NewLookNotice.start)
check(not notice(e14):IsVisible() and p14.NewLookNotice.waiting()==false,"a second start does not show it")
check(p14.db.leaderboardNoticeSeen==nil and #e14.UISpecialFrames==0,"no flag and no Escape entry after a failed build")

-- Layering: above the main window strata.
local p15,s15,e15=H.fresh(root,{scale=1},nil,{region=3,time=1000})
e15.InCombatLockdown=function() return false end
e15.IsInRaid=function() return false end
e15.GetNumSubgroupMembers=function() return 0 end
s15:event("ADDON_LOADED","WhoWho")
p15.Toggle()
local strata={BACKGROUND=1,LOW=2,MEDIUM=3,HIGH=4,DIALOG=5,FULLSCREEN=6,FULLSCREEN_DIALOG=7,TOOLTIP=8}
check(shown(e15) and p15.Shell.window:IsShown(),"window and notice both shown")
check(strata[notice(e15):GetFrameStrata()]>strata[p15.Shell.window:GetFrameStrata()],"the notice is above the window")

-- Three languages in both themes: the body ends above the buttons with no empty gap, both themes dress the window.
local heights={}
for _,language in ipairs({"enUS","frFR","deDE"}) do
    for _,theme in ipairs({"whowho","forever"}) do
        local tag=language.." "..theme..": "
        local q,qs,qe=K.boot(1284,{leaderboardNoticeSeen=false,theme=theme=="forever" and "forever" or nil},nil,language)
        -- K.boot gives no combat answer: the window comes up once combat is over.
        qe.InCombatLockdown=function() return false end
        qs:event("PLAYER_REGEN_ENABLED")
        local g=notice(qe)
        check(g and g:IsShown(),tag.."shown")
        local title,body=strings(g)[1],strings(g)[2]
        check(title:GetText()==q.L(TITLE) and body:GetText()==q.L(BODY),tag.."texts")
        if language~="enUS" then check(body:GetText()~=BODY and title:GetText()~=TITLE,tag.."translated") end
        check(button(g,q.L("OK")) and button(g,q.L("Settings")),tag.."buttons")
        local _,x,y=body:GetPoint()
        check(x==24 and body:GetWidth()==g:GetWidth()-48,tag.."the body keeps the side margins")
        local ko=button(g,q.L("OK"))
        local _,_,up=ko:GetPoint()
        local gap=g:GetHeight()-up-ko:GetHeight()-(-y+math.ceil(body:GetStringHeight()))
        check(gap>=12 and gap<=24,tag.."gap under the body: "..gap)
        check((g.skinSurface~=nil)==(theme=="forever"),tag.."dressed by the theme")
        heights[language]=g:GetHeight()
    end
end
check(heights.frFR>heights.enUS,"the longer text makes a taller window")

-- Sending, with the real module and a guildmate.
local function world(roll)
    local b=T.bus()
    local c=b:member("New Player",{seen=false,roll=roll})
    c.e.InCombatLockdown=function() return false end
    c.s:event("PLAYER_REGEN_ENABLED")
    b:advance(100)
    return b,c
end
for _,case in ipairs({{0,10},{T.LONGEST,20}}) do
    local b,c=world(case[1])
    check(shown(c.e) and #T.sent(b,c)==0,"nothing is sent while the window is up")
    button(notice(c.e),"OK"):Click()
    b:advance(case[2]-0.01)
    check(#T.sent(b,c)==0,"not before "..case[2].." seconds")
    b:advance(0.02)
    local messages=T.sent(b,c)
    check(#messages==1 and messages[1].totals~="","OK sends after "..case[2].." seconds")
end
-- Closed without an answer: nothing is sent now or after a reload, until a button is pressed.
do
    local b,c=world()
    closeSpecialWindows(c.e)
    b:advance(400)
    check(#T.sent(b,c)==0 and c.p.db.leaderboardNoticeSeen==nil,"Escape sends nothing")
    c.online=false
    local again=b:member("New Player",{seen=false,prefs=c.e.WhowhoPreviewDB,board=c.e.WhowhoLeaderboardDB})
    again.e.InCombatLockdown=function() return false end
    again.s:event("PLAYER_REGEN_ENABLED")
    b:advance(400)
    check(shown(again.e) and #T.sent(b,again)==0,"the next login asks again and still sends nothing")
    button(notice(again.e),"OK"):Click()
    b:advance(400)
    check(#T.sent(b,again)==1,"OK then sends")
    check(#b.reports==0,"no report: "..table.concat(b.reports," / "))
end
for _,stillOn in ipairs({true,false}) do
    local b,c=world()
    c.e.IsInRaid=function() return false end
    c.e.GetNumSubgroupMembers=function() return 0 end
    button(notice(c.e),"Settings"):Click()
    b:advance(400)
    check(#T.sent(b,c)==0,"Settings sends nothing in this session")
    if not stillOn then c.p.Shell.guildLeaderboardShare:Click() end
    b:advance(400)
    check(#T.sent(b,c)==0,"switching off sends nothing when nothing was shared")
    c.online=false
    local again=b:member("New Player",{seen=false,prefs=c.e.WhowhoPreviewDB,board=c.e.WhowhoLeaderboardDB})
    b:advance(400)
    check(notice(again.e)==nil,"the answered window does not come back")
    check(#T.sent(b,again)==(stillOn and 1 or 0),"the next login follows the switch: "..#T.sent(b,again))
    check(#b.reports==0,"no report: "..table.concat(b.reports," / "))
end
do
    local b,c=world()
    c.e.IsInRaid=function() return false end
    c.e.GetNumSubgroupMembers=function() return 0 end
    button(notice(c.e),"Settings"):Click()
    local share=c.p.Shell.guildLeaderboardShare
    share:Click(); share:Click()
    b:advance(1)
    local messages=T.sent(b,c)
    check(c.lb.sharing() and #messages==1 and messages[1].totals~="","off and on in Settings is consent: "..#messages)
    check(#b.reports==0,"no report: "..table.concat(b.reports," / "))
end

check(H.forbiddenCalls==0 and T.H.forbiddenCalls==0,"no forbidden native call")
print("RESULT new_look_notice "..count.." passed")
