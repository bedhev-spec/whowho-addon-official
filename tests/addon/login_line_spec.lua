-- Login greeting: one chat line per login or reload, never on zone changes; a failing print breaks nothing.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local function boot(locale,throws,prefs)
    local q,s,e=H.fresh(root,prefs,nil,{region=3,time=100})
    if locale then e.GetLocale=function() return locale end end
    local lines={}
    e.print=function(text) if throws then error("boom print",0) end lines[#lines+1]=text end
    s.errorHandler=function() end
    s:event("ADDON_LOADED","WhoWho")
    return q,s,e,lines
end

local q,s,e,lines=boot()
check(#lines==0,"nothing printed at ADDON_LOADED")
local want="|cff9CDCE0WhoWho|r "..q.version.." by |cffF48CBAFozzy|r. Type |cffffff00/wwpreview|r to open the addon."
s:event("PLAYER_LOGIN")
check(#lines==1 and lines[1]==want,"PLAYER_LOGIN prints the English line (got "..tostring(lines[1])..")")
s:event("PLAYER_LOGIN")
s:event("PLAYER_ENTERING_WORLD",false,false)
s:event("PLAYER_ENTERING_WORLD",false,true)
check(#lines==1,"a second login event and zone changes print nothing more")

local _,fs,_,fr=boot("frFR")
fs:event("PLAYER_LOGIN")
check(#fr==1 and fr[1]=="|cff9CDCE0WhoWho|r "..q.version.." par |cffF48CBAFozzy|r. Tapez |cffffff00/wwpreview|r pour ouvrir l\u{2019}addon.",
    "frFR prints the French line (got "..tostring(fr[1])..")")

-- The name keeps the default theme colour whatever palette the player picked.
local uq,us,_,um=boot(nil,nil,{interfaceColor="umber"})
us:event("PLAYER_LOGIN")
check(uq.db.interfaceColor=="umber" and um[1]==want,"the line keeps the default colour under another interface colour (got "..tostring(um[1])..")")

local bq,bs=boot(nil,true)
check(pcall(bs.event,bs,"PLAYER_LOGIN"),"a throwing print does not raise")
check(pcall(bq.Toggle) and bq.Shell.window and bq.Shell.window:IsShown(),"the window still opens after a failed greeting")

print(("RESULT login_line %d passed"):format(count))
