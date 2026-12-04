-- First open in combat: no restricted setter runs; the filter menu still blocks input to rows below.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; assert(value,label) end

-- Harness model: restricted setters raise in combat and record out of it.
do
    local _,s,e=H.fresh(root,nil,{1280,800},{region=3,time=100})
    local frame=e.CreateFrame("Frame","CombatProbe",e.UIParent)
    local combat=false
    e.InCombatLockdown=function() return combat end
    for _,name in ipairs({"SetPropagateMouseClicks","SetPropagateMouseMotion","SetPropagateKeyboardInput","SetPassThroughButtons"}) do
        combat=false
        local ok=pcall(frame[name],frame,true)
        check(ok and frame[name.."Args"][1]==true,name.." records out of combat")
        combat=true
        local before=s.blockedCalls or 0
        local blocked,err=pcall(frame[name],frame,false)
        check(not blocked and tostring(err):find(name,1,true) and (s.blockedCalls or 0)==before+1,name.." raises in combat")
        check(frame[name.."Args"][1]==true,name.." leaves state unchanged in combat")
    end
end

-- The menu owns the pointer and the row below never sees the click or the hover.
local function menuSwallows(s,S,row,label)
    local seen={}
    for _,event in ipairs({"OnClick","OnEnter"}) do
        local original=row.scripts[event]
        row.scripts[event]=function(...) seen[event]=(seen[event] or 0)+1; if original then return original(...) end end
        check(s:routePointer({S.filterMenu,row},event)==S.filterMenu and not seen[event],label..": menu owns "..event.." and the row below does not see it")
        row.scripts[event]=original
    end
    check(s:routePointer({S.filterMenu,row},"OnMouseWheel",1)==S.filterMenu,label..": menu owns the wheel")
end

local openers={
    minimap=function(_,e) e.WhowhoPreviewMinimapButton.scripts.OnClick(e.WhowhoPreviewMinimapButton) end,
    slash=function(_,e) e.SlashCmdList.WHOWHOPREVIEW("") end,
}
for _,way in ipairs({"minimap","slash"}) do
    local p,s,e=H.fresh(root,nil,{1280,800},{region=3,time=100})
    local combat=true
    e.InCombatLockdown=function() return combat end
    s:event("ADDON_LOADED","WhoWho")
    local ok,err=pcall(openers[way],p,e)
    check(ok,way.." open in combat: "..tostring(err))
    local S=p.Shell
    check(S.window:IsShown() and (s.blockedCalls or 0)==0,way.." window built in combat with no restricted call")
    combat=false
    for _,name in ipairs({"Alpha Kin","Bravo Kin"}) do p.manual.save(nil,"friend",name,"") end
    S.Refresh()
    local row=S.rows[1]; local before=S.selectedId
    S.facetLinks.roleFilter:Click()
    check(S.filterMenu:IsShown(),way.." filters open after a combat open")
    menuSwallows(s,S,row,way)
    check(S.selectedId==before,way.." selection unchanged by the menu click")
    S.filterChoices.roleFilter.TANK:Click()
    check(S.roleFilter=="TANK" and not S.filterMenu:IsShown(),way.." choice applies after a combat open")
end

-- Same menu behaviour for a window built out of combat.
do
    local p,s,e=H.fresh(root,nil,{1280,800},{region=3,time=100})
    e.InCombatLockdown=function() return false end
    s:event("ADDON_LOADED","WhoWho")
    p.Toggle()
    local S=p.Shell
    for _,name in ipairs({"Alpha Kin","Bravo Kin"}) do p.manual.save(nil,"friend",name,"") end
    S.Refresh()
    local row=S.rows[1]; local before=S.selectedId
    S.facetLinks.roleFilter:Click()
    menuSwallows(s,S,row,"out of combat")
    check(S.selectedId==before,"out of combat: selection unchanged by the menu click")
    S.filterChoices.roleFilter.TANK:Click()
    check(S.roleFilter=="TANK" and not S.filterMenu:IsShown(),"out of combat: choice applies")
end
print("RESULT combat_open "..count.." passed")
