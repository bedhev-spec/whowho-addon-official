-- Simulated: the Friends refresh button guards and the repaint after Friends changed while the window was hidden.
local root=arg[1] or "."; local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local db
do
    local p,s=H.fresh(root,nil,nil,{region=3,time=100}); s:event("ADDON_LOADED","WhoWho")
    for i=1,3 do assert(p.manual.store.add({fullName="Person"..i.." North",region=3,identityState="resolved",membership="friend",note=""},100)) end
    db=p.manual.store.export()
end
local config={region=3,time=100,db=db}
local p,s,e=H.fresh(root,nil,nil,config)
e.InCombatLockdown=function() return false end
e.C_Secrets={ShouldUnitIdentityBeSecret=function() return false end}
e.IsInRaid=function() return false end
e.GetNumSubgroupMembers=function() return 0 end
e.UnitExists=function() return false end
e.UnitIsUnit=function() return false end
e.C_Club={GetGuildClubId=function() return 5 end,AreMembersReady=function() return true end,
    GetClubMembers=function() return {} end,GetMemberInfo=function() end}
e.Enum={ClubMemberPresence={Online=1,Away=2,Busy=3,Offline=4}}
e.C_RecentAllies={IsSystemSupported=function() return true end,IsSystemEnabled=function() return true end,
    IsRecentAllyDataReady=function() return true end,GetRecentAllies=function() return {} end}
s:event("ADDON_LOADED","WhoWho")
local batch=p.manual.batchRefresh
local runs=0
local run=batch.run
batch.run=function(...) runs=runs+1; return run(...) end
p.Toggle()
local S=p.Shell
local refreshes=0
local refresh=S.Refresh
S.Refresh=function(...) refreshes=refreshes+1; return refresh(...) end

-- A click under the scrim or on another page starts no refresh; the same click works once the guard is clear.
do
    check(S.refreshButton:IsVisible() and S.refreshButton:IsEnabled(),"fixture: the button is ready on Friends")
    S.scrim:Show(); S.refreshButton:Click(); S.scrim:Hide()
    check(runs==0,"a click under the scrim starts no refresh")
    S.section="blacklist"; S.refreshButton:Click(); S.section="friend"
    check(runs==0,"a click while another page is selected starts no refresh")
    S.refreshButton:Click()
    check(runs==1 and not S.refreshButton:IsEnabled(),"the same click starts one refresh and the button waits")
    S.refreshButton:Click()
    check(runs==1,"a second click during the cooldown starts nothing")
end

-- Friends that changed while hidden repaint on the next show; an unchanged window does not repaint.
do
    S.window:Hide()
    S.RefreshFriends()
    local before=refreshes
    S.window:Show()
    check(refreshes==before+1,"showing the window after a Friends change repaints once")
    S.window:Hide(); before=refreshes
    S.window:Show()
    check(refreshes==before,"showing it again without a change does not repaint")
end

check(s.forbiddenCalls==0,"no forbidden native call")
print(("RESULT batch-refresh-controls %d passed; simulated, no client capability established"):format(count))
