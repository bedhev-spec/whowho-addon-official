-- Amber marks only a failure or refusal; success, progress and a check that found nothing stay muted.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local checks=0
local function check(ok,message) assert(ok,message); checks=checks+1 end
local function colored(label,color)
    local c=label.textColor
    return c~=nil and c[1]==color[1] and c[2]==color[2] and c[3]==color[3]
end

-- Refresh status: a found roster is muted, a combat pause is amber.
do
    local config={region=3,time=100}
    local p,s,e=H.fresh(root,nil,nil,config)
    local combat=false
    e.InCombatLockdown=function() return combat end
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return 0 end
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    local A,S=p.manual,p.Shell
    assert(A.save(nil,"friend","Ari North","",nil))
    check(p.colors.muted[1]~=p.colors.warning[1] or p.colors.muted[2]~=p.colors.warning[2],"the palette tells muted from amber")
    S.UpdateBatchRefresh()
    S.refreshNow:Click()
    check(S.refreshStatus:GetText():find("Roster status found",1,true) and colored(S.refreshStatus,p.colors.muted),
        "a completed refresh is muted")
    local _,_,_,issue=A.batchRefresh.state()
    check(issue==false,"a completed refresh reports no issue")
    config.time=200; S.UpdateBatchRefresh()
    combat=true
    S.refreshNow:Click()
    check(S.refreshStatus:GetText()=="Refresh is paused during combat." and colored(S.refreshStatus,p.colors.warning),
        "a refused refresh is amber")
    combat=false
    config.time=300; S.UpdateBatchRefresh()
    S.refreshNow:Click()
    check(colored(S.refreshStatus,p.colors.muted),"the next completed refresh returns to muted")
end

-- Footer: an invite request is muted, a refusal is amber.
do
    local config={region=3,time=100}
    local p,s,e=H.fresh(root,nil,{484,800},config)
    local units,invites,canInvite,combat={}, {}, true, false
    e.UnitExists=function(unit) return units[unit]~=nil end
    e.UnitIsPlayer=function(unit) return units[unit]~=nil end
    e.GetUnitName=function(unit) return units[unit] and units[unit].name end
    e.UnitGUID=function(unit) return units[unit] and units[unit].guid end
    e.UnitClass=function() return "Mage","MAGE" end
    e.UnitLevel=function() return 22 end
    e.UnitFactionGroup=function() return "Alliance" end
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return 0 end
    e.InCombatLockdown=function() return combat end
    e.date=function() return "2026-11-19 12:30" end
    e.C_PartyInfo={CanInvite=function() return canInvite end,InviteUnit=function(name) invites[#invites+1]=name end}
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    local A,S=p.manual,p.Shell
    assert(A.save(nil,"friend","Ari North","",nil))
    S.Refresh(); S.Select(S.rows[1].record)
    local button=S.rows[1].inviteButton
    button:Click()
    check(#invites==1 and S.footer:GetText():find("Invitation requested",1,true) and colored(S.footer,p.colors.muted),
        "a requested invitation is muted")
    -- The row stays enabled until the next refresh, so the request itself must refuse.
    S.footer:SetText("")
    combat=true
    button:Click()
    combat=false
    check(#invites==1 and S.footer:GetText()~="" and colored(S.footer,p.colors.warning),"a refused invitation is amber")

    -- Check status: an observed target and a check that found nothing are muted, an identity conflict is amber.
    units.target={name="Ari North",guid="ari"}
    S.checkStatus:Click()
    check(S.footer:GetText()=="You targeted them." and colored(S.footer,p.colors.muted),"an observed target is muted")
    units.target={name="Other North",guid="other"}
    S.checkStatus:Click()
    local record=S.selected
    check(S.footer:GetText()~="You targeted them." and colored(S.footer,p.colors.muted),"a check that found nothing is muted: "..S.footer:GetText())
    check(record.attemptWarning==true and S.detail.attempt:GetText()=="Not checked" and colored(S.detail.attempt,p.colors.body),
        "a check that found nothing is not amber in the detail")
    units.target={name="Ari North",guid="other"}
    S.checkStatus:Click()
    check(S.footer:GetText()=="Identity conflict. Nothing was saved." and colored(S.footer,p.colors.warning),"an identity conflict is amber: "..S.footer:GetText())
    check(colored(S.detail.attempt,p.colors.warning),"an identity conflict is amber in the detail")
end
print(("RESULT status-color %d passed; simulated, no client capability established"):format(checks))
