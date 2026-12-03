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

-- Refresh status: no Friends is information, an unreadable clock is a warning, and a cooling re-read keeps its color.
do
    local config={region=3,time=100}
    local p,s,e=H.fresh(root,nil,nil,config)
    e.InCombatLockdown=function() return false end
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return 0 end
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    local A,S=p.manual,p.Shell
    local batch=A.batchRefresh
    batch.run()
    local _,_,text,issue=batch.state()
    check(text=="Add a Friend to refresh their status." and issue==false,"no Friends is not a warning")
    S.UpdateBatchRefresh()
    check(colored(S.refreshStatus,p.colors.muted),"no Friends shows muted")
    config.time=nil
    _,_,text,issue=batch.state()
    check(text:find("Server time unavailable",1,true) and issue==true,"an unreadable clock is a warning")
    S.UpdateBatchRefresh()
    check(colored(S.refreshStatus,p.colors.warning),"an unreadable clock shows amber")

    config.time=150
    assert(A.save(nil,"friend","Ari North","",nil))
    config.time=200
    batch.run()
    _,_,text,issue=batch.state()
    check(text:find("Roster status found",1,true) and issue==false,"a found roster is not a warning")
    config.time=210
    batch.run()
    local remaining
    remaining,text,issue=select(2,batch.state()),select(3,batch.state()),select(4,batch.state())
    check(remaining>0 and text:find("Roster status found",1,true) and issue==false,"a cooling re-read keeps a muted result muted")

    local manual=A.relogRefresh.manual
    A.relogRefresh.manual=function() end
    config.time=300
    batch.run()
    A.relogRefresh.manual=manual
    _,_,text,issue=batch.state()
    check(text=="The roster changed. Try refreshing again." and issue==true,"a changed roster is a warning")
    config.time=310
    batch.run()
    remaining,text,issue=select(2,batch.state()),select(3,batch.state()),select(4,batch.state())
    check(remaining>0 and text=="The roster changed. Try refreshing again." and issue==true,"a cooling re-read keeps a warning amber")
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
    check(record.attemptWarning==true and S.detail.attempt:GetText()=="Not checked" and colored(S.detail.attempt,p.colors.text),
        "a check that found nothing is not amber in the detail")
    units.target={name="Ari North",guid="other"}
    S.checkStatus:Click()
    check(S.footer:GetText()=="Identity conflict. Nothing was saved." and colored(S.footer,p.colors.warning),"an identity conflict is amber: "..S.footer:GetText())
    check(colored(S.detail.attempt,p.colors.warning),"an identity conflict is amber in the detail")

    -- Footer failures: each refusal stays amber; the stale-attempt guard keeps an unrelated message muted.
    local function footerIs(color,text) return S.footer:GetText():find(text,1,true) and colored(S.footer,color) end
    local function fresh() S.ResetFooter(); check(colored(S.footer,p.colors.muted),"footer starts muted") end
    -- A message that is not the stored attempt must not borrow its warning.
    fresh()
    local checkFriend=A.checkFriend
    A.checkFriend=function() return "Target check already in progress." end
    S.checkStatus:Click()
    A.checkFriend=checkFriend
    check(S.selected.attemptWarning and footerIs(p.colors.muted,"already in progress"),
        "a Check status message other than the stored attempt is muted")
    -- Favorite refused.
    fresh()
    config.region=4
    S.rows[1].favoriteButton:Click()
    config.region=3
    check(footerIs(p.colors.warning,"Region"),"a refused favorite is amber: "..S.footer:GetText())
    -- Chat mute refused.
    A.save(nil,"blacklist","Bad North","",nil,{"other"})
    S.SetSection("blacklist")
    fresh()
    -- Chat muting is unavailable in this fixture; the real refusal reaches the footer.
    S.rows[1].inviteButton:Enable()
    S.rows[1].inviteButton:Click()
    check(footerIs(p.colors.warning,"Chat muting is unavailable."),"a refused chat mute is amber: "..S.footer:GetText())
    -- Move refused.
    S.Select(S.rows[1].record)
    fresh()
    config.region=4
    S.moveButton:Click()
    config.region=3
    check(footerIs(p.colors.warning,"Region"),"a refused move is amber: "..S.footer:GetText())
end

-- Refresh status and footer share one line: the newest message wins and a superseded refresh status stays hidden.
do
    local config={region=3,time=100}
    local p,s,e=H.fresh(root,nil,{484,800},config)
    local units,combat={},false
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
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    local A,S=p.manual,p.Shell
    assert(A.save(nil,"friend","Ari North","",nil))
    S.Refresh(); S.Select(S.rows[1].record)
    units.target={name="Ari North",guid="ari"}
    local function refreshOnly(text,what)
        check(S.refreshStatus:IsShown() and not S.footer:IsShown() and S.refreshStatus:GetText():find(text,1,true),
            what.." shows the refresh status alone")
    end
    local function footerOnly(text,what)
        check(not S.refreshStatus:IsShown() and S.footer:IsShown() and S.footer:GetText():find(text,1,true),
            what.." shows the footer alone")
    end
    local function tick() S.refreshNow:GetScript("OnUpdate")(S.refreshNow,0.3) end

    local function refuse()
        combat=true
        S.UpdateBatchRefresh(); S.refreshNow:Click()
        combat=false
    end
    refuse()
    refreshOnly("paused during combat","a refused refresh")
    S.checkStatus:Click()
    footerOnly("You targeted them.","a later Check status")
    check(colored(S.footer,p.colors.muted),"the footer keeps its own color")

    -- Ticks, redraws and a reopened window do not bring the superseded status back.
    S.UpdateBatchRefresh(); S.UpdateBatchRefresh(); S.Refresh()
    p.Toggle(); p.Toggle()
    footerOnly("You targeted them.","redraws")

    -- The same refusal asked for again is a new run and shows again.
    refuse()
    refreshOnly("paused during combat","a repeated refusal")
    S.checkStatus:Click()
    footerOnly("You targeted them.","a footer message after the repeated refusal")

    -- A different result arriving without a button press shows again.
    A.batchRefresh.run()
    S.UpdateBatchRefresh()
    refreshOnly("Roster status found","a new result")
    check(colored(S.refreshStatus,p.colors.muted),"the new result keeps its palette")

    -- A cooling result superseded by the footer stays hidden through cooling ticks until it ends.
    S.checkStatus:Click()
    footerOnly("You targeted them.","a footer message during cooling")
    config.time=110
    S.UpdateBatchRefresh(); tick(); tick()
    footerOnly("You targeted them.","cooling ticks")
    config.time=140
    S.UpdateBatchRefresh()
    check(S.refreshNow:GetScript("OnUpdate")==nil,"the tick stops with the cooldown")
    footerOnly("You targeted them.","the end of cooling")

    -- A new run after cooling shows again.
    config.time=200
    S.UpdateBatchRefresh(); S.refreshNow:Click()
    refreshOnly("Roster status found","a run after cooling")

    -- Leaving Friends shows the footer; coming back keeps the newest message.
    S.checkStatus:Click()
    footerOnly("You targeted them.","a footer message")
    S.SetSection("blacklist")
    check(not S.refreshStatus:IsShown() and S.footer:IsShown(),"leaving Friends shows the footer alone")
    S.SetSection("friend")
    footerOnly("You targeted them.","returning to Friends")
    config.time=300
    S.UpdateBatchRefresh(); S.refreshNow:Click()
    S.SetSection("blacklist")
    check(not S.refreshStatus:IsShown() and S.footer:IsShown(),"leaving Friends with a refresh status shows the footer")
    S.SetSection("friend")
    refreshOnly("Roster status found","returning to an unsuperseded status")

    -- A reset footer leaves a visible refresh status alone.
    S.ResetFooter()
    refreshOnly("Roster status found","a footer reset")
    S.UpdateBatchRefresh()
    refreshOnly("Roster status found","a redraw after a footer reset")

    -- A footer shown in another section does not supersede a status that was not on screen.
    assert(A.save(nil,"blacklist","Bad North","",nil,{"other"}))
    S.SetSection("blacklist")
    S.Select(S.rows[1].record)
    config.region=4
    S.moveButton:Click()
    config.region=3
    check(S.footer:GetText():find("Region",1,true),"the other section shows its own footer")
    S.SetSection("friend")
    refreshOnly("Roster status found","returning after a footer in another section")
end
print(("RESULT status-color %d passed; simulated, no client capability established"):format(checks))
