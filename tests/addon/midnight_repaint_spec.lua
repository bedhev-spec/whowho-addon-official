-- Midnight: the shown window repaints "Today/Yesterday" once at local midnight, re-arms, and sleeps while hidden.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local checks=0
local function check(ok,message) assert(ok,message); checks=checks+1 end
local function stamp(day,hour,min,sec) return os.time{year=2026,month=11,day=day,hour=hour,min=min,sec=sec or 0} end

local function setup()
    local config={region=3,time=stamp(30,23,50)}
    local p,s,e=H.fresh(root,nil,nil,config)
    local timers={}
    e.C_Timer={NewTimer=function(delay,fn) local t={delay=delay,fn=fn}; timers[#timers+1]=t; return t end}
    e.date=function(format,at) return os.date(format,at) end
    e.InCombatLockdown=function() return false end
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return 0 end
    s:event("ADDON_LOADED","WhoWho")
    return p,e,config,timers
end
local function seenFriend(p,name,at)
    check(p.manual.save(nil,"friend",name,"",nil),"saved "..name)
    local record
    for _,item in ipairs(p.manual.records) do if item.fullName==name then record=item end end
    p.manual.noteOnline(record.id,3,name,record.guid,at)
    p.manual.refresh()
    for _,item in ipairs(p.manual.records) do if item.id==record.id then p.Shell.Select(item); return item end end
end

local p,_,config,timers=setup()
p.Toggle()
local S=p.Shell
seenFriend(p,"Ari North",stamp(30,23,40))
check(S.detail.observation:GetText()=="Today 23:40","shown today: "..S.detail.observation:GetText())
local armed=#timers
check(armed>=1 and timers[armed].delay==601,"timer waits for the next midnight (600 s plus 1), got "..tostring(timers[armed].delay))
-- Midnight passes: the timer repaints the day word and arms the next one.
config.time=os.time{year=2026,month=12,day=1,hour=0,min=0,sec=1}
timers[armed].fn()
check(S.detail.observation:GetText()=="Yesterday 23:40","repainted after midnight: "..S.detail.observation:GetText())
check(#timers==armed+1 and timers[#timers].delay==86400-1+1,"re-armed for the next midnight, got "..tostring(timers[#timers].delay))
-- Hidden: the old timer repaints nothing and arms nothing.
local live=timers[#timers]
p.Toggle()
check(not S.window:IsShown(),"window hidden")
S.detail.observation:SetText("stale")
local n=#timers
live.fn()
check(S.detail.observation:GetText()=="stale" and #timers==n,"a timer firing while hidden does nothing")
-- Shown again: a fresh timer; the timer from before the hide stays inert.
p.Toggle()
check(#timers==n+1,"showing arms a new timer")
n=#timers
live.fn()
check(#timers==n,"the pre-hide timer is stale after a re-show")
timers[#timers].fn()
check(#timers==n+1,"the current timer re-arms")

-- Unreadable clock at re-arm: a 60 s retry, not a silent stop.
do
    local p3,e3,_,timers3=setup()
    p3.Toggle()
    local n=#timers3
    local realDate=e3.date
    e3.date=function() return nil end
    timers3[n].fn()
    check(#timers3==n+1 and timers3[#timers3].delay==60,"unreadable clock: retry in 60 s")
    e3.date=realDate
    timers3[#timers3].fn()
    check(#timers3==n+2 and timers3[#timers3].delay>60,"clock back: the real midnight timer is armed")
end
-- A second unreadable clock keeps the retry chain; a stale retry after hide arms nothing.
do
    local p4,e4,_,timers4=setup()
    p4.Toggle()
    local n=#timers4
    e4.date=function() return nil end
    timers4[n].fn()
    timers4[#timers4].fn()
    check(#timers4==n+2 and timers4[#timers4].delay==60,"clock still unreadable: second 60 s retry")
    local stale=timers4[#timers4]
    p4.Toggle()
    local m=#timers4
    stale.fn()
    check(#timers4==m,"a stale retry after hide arms nothing")
end
-- No timer API: showing still works.
do
    local p2,e2=setup()
    e2.C_Timer={}
    p2.Toggle()
    check(p2.Shell.window:IsShown(),"no NewTimer: the window still opens")
end
print(("RESULT midnight-repaint %d passed"):format(checks))
