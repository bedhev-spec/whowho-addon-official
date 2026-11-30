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
local function waiting(s)
    for _,n in ipairs(s.nodes) do if n.events.PLAYER_REGEN_ENABLED and n.kind=="Frame" and not n.name then return true end end
    return false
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
check(e.WhowhoPreviewDB.newLookNoticeSeen==nil or e.WhowhoPreviewDB.newLookNoticeSeen==false,"not seen until dismissed")
local f=notice(e)
check(texts(f)=="WhoWho has gained some personality|Have a look around the new design.","title and body text")
local got=find(f,"Button","Got it")
check(got and got.rounded=="primary","Got it is the primary button")
local rim,case
for _,n in ipairs(s.nodes) do
    if n.texture==p.media.."LedgerRim.tga" and n.parent.parent==f then rim=n end
    if n.texture==p.media.."LedgerCase.tga" and n.parent==f then case=n end
end
check(rim and table.concat(rim.sliceMargins,",")=="20,20,20,20","frame uses the Rim material")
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

-- The close button also sets the flag.
local p3,_,e3=login{prefs=copy(existing)}
local x=find(notice(e3),"Button","")
check(x and shown(e3),"close button exists")
x:Click()
check(not shown(e3) and p3.db.newLookNoticeSeen==true,"the close button hides and sets the flag")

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

print("RESULT new_look_notice "..count.." passed")
