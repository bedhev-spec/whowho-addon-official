-- New-look notice: existing saves get one frame after login, never in combat; fresh installs none.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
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

-- One login. o: prefs (saved settings), combat (InCombatLockdown result), db (address book).
local function login(o)
    o=o or {}
    local p,s,e=H.fresh(root,o.prefs,nil,{region=3,time=1000,db=o.db})
    local state={combat=o.combat==true}
    e.InCombatLockdown=function() return state.combat end
    s:event("ADDON_LOADED","WhoWho")
    return p,s,e,state
end
local function notice(e) return e.WhowhoPreviewNewLookNotice end
local function shown(e) local f=notice(e); return f~=nil and f:IsShown() end
-- Other modules (Fellowship, invites) also listen on unnamed frames: a notice waiter is one more than a login with the notice already seen.
local baseline
local function regenFrames(s)
    local n=0
    for _,f in ipairs(s.nodes) do if f.events.PLAYER_REGEN_ENABLED and f.kind=="Frame" and not f.name then n=n+1 end end
    return n
end
local function waiting(s)
    if not baseline then
        local _,s0=login{prefs={scale=1,newLookNoticeSeen=true}}
        baseline=regenFrames(s0)
    end
    return regenFrames(s)>baseline
end
local function find(f,kind,text)
    for _,n in ipairs(f.children) do
        if n.kind==kind and (text==nil or n.label and n.label:GetText()==text) then return n end
    end
end
local function texts(f)
    local out={}
    for _,n in ipairs(f.children) do if n.kind=="FontString" then out[#out+1]=n:GetText() end end
    return table.concat(out,"|")
end
local existing={scale=1,minimapAngle=100}

-- Existing save: one notice with the plan text and a primary button.
local p,s,e=login{prefs=copy(existing)}
check(shown(e),"existing save shows the notice")
check(e.WhowhoPreviewDB.newLookNoticeSeen==nil,"not seen until dismissed")
local f=notice(e)
check(texts(f)=="WhoWho has gained some personality|Have a look around the new design.","title and body text")
local got=find(f,"Button","Got it")
check(got and got.rounded=="primary","Got it is the primary button")
local rim,case
for _,n in ipairs(s.nodes) do
    if n.texture==p.media.."LedgerRimThin.tga" and n.parent.parent==f then rim=n end
    if n.texture==p.media.."LedgerCase.tga" and n.parent==f then case=n end
end
check(rim and table.concat(rim.sliceMargins,",")=="20,20,20,20","frame uses the RimThin material")
check(case,"frame uses the Case interior")
check(not waiting(s),"no combat wait when out of combat")
got:Click()
check(not shown(e) and p.db.newLookNoticeSeen==true,"Got it hides and sets the flag")

-- Second login with the saved flag: none, and the flag survives P.Init.
local saved=copy(p.db)
local _,_,e2=login{prefs=saved}
check(saved.newLookNoticeSeen==true,"fixture keeps the flag")
check(notice(e2)==nil,"second login shows nothing")
check(e2.WhowhoPreviewDB.newLookNoticeSeen==true,"the flag survives P.Init")

-- No close button: Got it and Escape close the notice.
local _,_,e3=login{prefs=copy(existing)}
local f3=notice(e3)
check(find(f3,"Button","")==nil,"no close button")
local buttons=0
for _,c in ipairs(f3.children) do if c.kind=="Button" then buttons=buttons+1 end end
check(buttons==1,"Got it is the only button")

-- Escape (hide) counts as seen.
local p4,_,e4=login{prefs=copy(existing)}
notice(e4):Hide()
check(p4.db.newLookNoticeSeen==true,"hiding the frame sets the flag")

-- Fresh install: no notice on this or any later login.
local p5,_,e5=login{}
check(notice(e5)==nil,"fresh install shows nothing")
check(p5.db.newLookNoticeSeen==true,"fresh install sets the flag on first run")
local _,_,e6=login{prefs=copy(p5.db)}
check(notice(e6)==nil,"fresh install: still nothing next login")

-- A save with only address book data counts as existing.
local _,_,e7=login{db={version=1}}
check(shown(e7),"address book data alone counts as an existing save")

-- Combat defers the notice until PLAYER_REGEN_ENABLED, then stops listening.
local p8,s8,e8,st=login{prefs=copy(existing),combat=true}
check(notice(e8)==nil and waiting(s8),"combat: no frame, waiting for PLAYER_REGEN_ENABLED")
s8:event("PLAYER_REGEN_ENABLED")
check(notice(e8)==nil and waiting(s8),"still in combat lockdown: keeps waiting")
st.combat=false
s8:event("PLAYER_REGEN_ENABLED")
check(shown(e8),"combat ends: the notice shows")
check(not waiting(s8),"PLAYER_REGEN_ENABLED is unregistered once shown")
s8:event("PLAYER_REGEN_ENABLED")
check(#(function() local t={} for _,n in ipairs(s8.nodes) do if n.name=="WhowhoPreviewNewLookNotice" then t[#t+1]=n end end return t end)()==1,"one frame only")

-- Not registered at all when nothing waits.
local _,s9=login{prefs=copy(existing)}
check(not waiting(s9),"no PLAYER_REGEN_ENABLED registration without a waiting notice")
local _,s10=login{}
check(not waiting(s10),"fresh install registers nothing")

-- Frame shape, one Escape registration, parent hide is not a dismissal.
local p11,_,e11=login{prefs=copy(existing)}
local f11=notice(e11)
check(f11:GetWidth()==380 and f11:GetHeight()==190,"frame size 380x190")
check(f11.strata=="FULLSCREEN_DIALOG","FULLSCREEN_DIALOG strata (above the DIALOG main window)")
check(f11.EnableMouseArgs and f11.EnableMouseArgs[1]==true,"frame takes mouse clicks")
local n=0
for _,name in ipairs(e11.UISpecialFrames) do if name=="WhowhoPreviewNewLookNotice" then n=n+1 end end
check(n==1,"UISpecialFrames holds the frame exactly once")
f11.scripts.OnHide(f11)
check(f11:IsShown() and p11.db.newLookNoticeSeen==nil,"a parent hide (frame still shown) does not set the flag")
f11:Hide()
check(p11.db.newLookNoticeSeen==true,"the frame's own hide sets the flag")

-- Unreadable combat state keeps waiting.
local _,s13,e13=H.fresh(root,copy(existing),nil,{region=3,time=1000})
e13.InCombatLockdown=function() return nil end
s13:event("ADDON_LOADED","WhoWho")
check(notice(e13)==nil and waiting(s13),"unreadable combat state keeps waiting")

-- A build that throws midway (rim frame) leaves nothing visible, even when started again.
local p14,s14,e14=H.fresh(root,copy(existing),nil,{region=3,time=1000})
e14.InCombatLockdown=function() return false end
local realCreate=e14.CreateFrame
-- Only the notice's own build throws: other boot steps create anonymous frames too.
local building,realStart=false,p14.NewLookNotice.start
p14.NewLookNotice.start=function(...)
    building=true
    local ok,err=pcall(realStart,...)
    building=false
    if not ok then error(err,0) end
end
e14.CreateFrame=function(kind,name,...)
    if building and name==nil and kind=="Frame" and e14.WhowhoPreviewNewLookNotice then error("boom") end
    return realCreate(kind,name,...)
end
local reports14={}
s14.errorHandler=function(err) reports14[#reports14+1]=err end
s14:event("ADDON_LOADED","WhoWho")
check(p14.initialized==true and p14.db.newLookNoticeSeen==nil,"a throwing notice does not break P.Init or set the flag")
check(#reports14==1 and tostring(reports14[1]):find("boom",1,true),"a throwing notice is reported once")
check(e14.WhowhoPreviewNewLookNotice~=nil and not e14.WhowhoPreviewNewLookNotice:IsShown(),"half-built frame is hidden")
pcall(p14.NewLookNotice.start,true)
check(not e14.WhowhoPreviewNewLookNotice:IsShown(),"a second start does not show the half-built frame")
check(p14.db.newLookNoticeSeen==nil and #e14.UISpecialFrames==0,"no flag and no Escape entry after a failed build")

-- Layering: the notice sits above the main window strata, and window raises never cover it.
local p15,s15,e15=H.fresh(root,copy(existing),nil,{region=3,time=1000})
e15.InCombatLockdown=function() return false end
e15.IsInRaid=function() return false end
e15.GetNumSubgroupMembers=function() return 0 end
s15:event("ADDON_LOADED","WhoWho")
p15.Toggle()
local strata={BACKGROUND=1,LOW=2,MEDIUM=3,HIGH=4,DIALOG=5,FULLSCREEN=6,FULLSCREEN_DIALOG=7,TOOLTIP=8}
check(shown(e15) and p15.Shell.window:IsShown(),"notice and window both shown")
check(strata[notice(e15):GetFrameStrata()]>strata[p15.Shell.window:GetFrameStrata()],"notice strata "..notice(e15):GetFrameStrata().." is above the window "..p15.Shell.window:GetFrameStrata())

print("RESULT new_look_notice "..count.." passed")
