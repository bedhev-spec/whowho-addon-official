-- The rule above the roster rows: shown while the page holds entries, hidden over an empty page.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local checks=0
local function check(value,message)
    assert(value,message)
    checks=checks+1
end

local function fresh()
    local p,s,e=H.fresh(root,nil,{484,800},{region=3,time=100})
    e.GetLocale=function() return "enUS" end
    e.C_FriendList={}
    e.C_Timer={}
    s:event("ADDON_LOADED","WhoWho")
    local state={scope="guild-a",status="ready",entries={}}
    p.GuildBlacklist={
        canShareNote=assert(p.GuildBlacklist.canShareNote),
        context=function() return state.status=="ready" and state.scope or nil,state.status,state.scope and "read:"..state.scope end,
        list=function() return state.entries end,
        peerCount=function() end,
        requestSync=function() end,
    }
    p.Toggle()
    return p,p.Shell,p.manual,state
end

-- name: the entry that page takes; add and delete move it in and out of the list.
local pages={
    friend={nav="friend",add=function(A,name) return assert(A.save(nil,"friend",name,"",nil)) end},
    blacklist={nav="blacklist",add=function(A,name) return assert(A.save(nil,"blacklist",name,"",nil,{"other"})) end},
}

for _,section in ipairs({"friend","blacklist"}) do
    local page=pages[section]
    local p,S,A=fresh()
    S.nav[page.nav]:Click(); S.Refresh()
    check(S.section==section and not S.rosterRule:IsShown(),section..": an empty page has no rule")
    local record=page.add(A,"Ari North")
    S.Refresh()
    check(S.rows[1].record and S.rosterRule:IsShown(),section..": the first entry brings the rule")
    S.searchBox:SetText("zzz")
    check(#S.filtered==0 and S.rosterRule:IsShown(),section..": an entry hidden by the search keeps the rule")
    S.searchBox:SetText("")
    check(S.rosterRule:IsShown(),section..": clearing the search keeps the rule")
    assert(A.store.delete(record.id,record.region,record.fullName,record.guid))
    A.refresh(); S.Refresh()
    check(#S.filtered==0 and not S.rosterRule:IsShown(),section..": deleting the last entry removes the rule")
end

do
    -- Guild page: no guild, an empty list, entries, a search that hides them, then the list emptied again.
    local p,S,A,state=fresh()
    state.status,state.scope="no_guild",nil
    S.nav.guildBlacklist:Click(); S.RefreshGuildBlacklist()
    check(S.section=="guildBlacklist" and not S.searchBox:IsShown(),"fixture: the Guild page without a guild")
    check(not S.rosterRule:IsShown(),"guild: no rule without a guild")
    state.status,state.scope="ready","guild-a"
    S.RefreshGuildBlacklist()
    check(S.searchBox:IsShown() and not S.rosterRule:IsShown(),"guild: no rule over an empty list")
    state.entries={{name="Lune Pale"}}
    S.RefreshGuildBlacklist()
    check(#S.filtered==1 and S.rosterRule:IsShown(),"guild: one entry brings the rule")
    S.searchBox:SetText("zzz")
    check(#S.filtered==0 and S.rosterRule:IsShown(),"guild: an entry hidden by the search keeps the rule")
    S.searchBox:SetText("")
    state.entries={}
    S.RefreshGuildBlacklist()
    check(#S.filtered==0 and not S.rosterRule:IsShown(),"guild: emptying the list removes the rule")
    state.entries={{name="Lune Pale"}}
    S.RefreshGuildBlacklist()
    state.status,state.scope="no_guild",nil
    S.RefreshGuildBlacklist()
    check(not S.rosterRule:IsShown(),"guild: leaving the guild removes the rule")
end

print("RESULT roster_rule "..checks.." passed; simulated, no client capability established")
