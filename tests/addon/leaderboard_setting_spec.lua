-- Settings > General: the leaderboard's sharing switch, and the way to it from the window and the leaderboard page.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local T=dofile(root.."/tests/addon/leaderboard_page_support.lua")(root,H)
local K=T.K
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function eq(a,b,msg) check(a==b,msg.." (got "..tostring(a)..", want "..tostring(b)..")") end

local CAPTION="Share my place in the guild leaderboard"
local HELP="Sends four totals to guildmates with WhoWho, which shows only the order. Names on your lists, notes and reasons are never sent."

-- The one-time window comes one frame after world entry, past the client's close-all.
local function window(s,e)
    e.InCombatLockdown=function() return false end
    local queue={}
    e.C_Timer={After=function(_,fn) queue[#queue+1]=fn end}
    s:event("PLAYER_ENTERING_WORLD",true,false)
    s:closeSpecialWindows()
    for _,fn in ipairs(queue) do fn() end
    return e.WhowhoPreviewNewLookNotice
end
local function general(S) S.nav.settings:Click(); S.settingsTabs.general:Click() end
local function top(f) local _,y=T.at(f); return -y end
-- The page's scroll view and whether the row is inside it.
local function view(S) return S.guildLeaderboardShare:GetParent():GetParent() end
local function inView(S)
    local row,v=S.guildLeaderboardShare,view(S)
    local offset=v:GetVerticalScroll()
    return row:IsVisible() and top(row)>=offset and top(row)+row:GetHeight()<=offset+v:GetHeight()
end

-- On by default, both directions reach the module, and it stays off after a reload.
do
    local calls={}
    local p,_,_,S=K.boot(1284,nil,nil,nil,function(p)
        local set=p.GuildLeaderboard.setSharing
        p.GuildLeaderboard.setSharing=function(on) calls[#calls+1]=tostring(on); return set(on) end
    end)
    general(S)
    local row=S.guildLeaderboardShare
    check(row:IsVisible() and row:IsEnabled() and row.box:IsShown() and row:GetChecked(),"on by default")
    eq(row.label:GetText(),CAPTION,"caption")
    eq(row.help:GetText(),HELP,"help")
    check(row.help:IsShown(),"the help is shown")
    row:Click()
    check(not row:GetChecked() and p.db.guildLeaderboard==false,"off")
    row:Click()
    check(row:GetChecked() and p.db.guildLeaderboard==true,"on again")
    eq(table.concat(calls,","),"false,true","both reach the module")
    -- A change from elsewhere repaints the row, on screen or not.
    p.GuildLeaderboard.setSharing(false)
    check(not row:GetChecked(),"repainted while shown")
    S.SetSection("friend")
    p.GuildLeaderboard.setSharing(true)
    general(S)
    check(row:GetChecked(),"right when shown again")

    -- Directly under the Guild Blacklist default, above the save reminder.
    check(top(row)>=top(S.guildBlacklistDefault)+S.guildBlacklistDefault:GetHeight(),"under the Guild Blacklist default")
    check(top(row)-top(S.guildBlacklistDefault)-S.guildBlacklistDefault:GetHeight()<=10,"directly under it")
    check(top(S.saveReminder)>=top(row)+row:GetHeight(),"the save reminder follows")

    -- Without a guild the neighbour goes and this row stays.
    p.GuildBlacklist.context=function() return nil,"no_guild" end
    S.settings:RefreshGuildAvailability()
    check(not S.guildBlacklistDefault:IsShown() and row:IsVisible(),"shown without a guild")
    check(top(S.saveReminder)>=top(row)+row:GetHeight(),"nothing overlaps without a guild")
end
do
    local _,_,_,S=K.boot(1284,{guildLeaderboard=false})
    general(S)
    check(not S.guildLeaderboardShare:GetChecked(),"off is kept after a reload")
end

-- Without the module (update applied with /reload) the row says so and takes no click.
for _,language in ipairs({"enUS","frFR"}) do
    local p,_,_,S=K.boot(1284,nil,nil,language,function(p) p.GuildLeaderboard=nil end)
    general(S)
    local row=S.guildLeaderboardShare
    check(row:IsVisible() and not row:IsEnabled() and not row.box:IsShown() and not row:GetChecked(),"not usable")
    eq(row.help:GetText(),p.L("Restart the game to finish the update."),"says why")
    S.settings:RefreshSharing()
    row:Click()
    check(p.db.guildLeaderboard==true and not row:GetChecked(),"nothing changes")
end

-- Scrolled into view from the leaderboard page and from the window, wide, middle and narrow.
local modes={[1284]="wide",[1054]="intermediate",[724]="compact"}
local hidden=0
for width,mode in pairs(modes) do
    for _,language in ipairs({"enUS","frFR","deDE"}) do
        local tag=language.." "..mode..": "
        -- From the window, with WhoWho closed.
        local p,s,e,S=K.boot(width,{leaderboardNoticeSeen=false,guildLeaderboard=false},nil,language)
        eq(S.layoutMode,mode,tag.."layout")
        S.window:Hide()
        for _,n in ipairs(window(s,e).children) do
            if n.kind=="Button" and n.label:GetText()==p.L("Settings") then n:Click() end
        end
        check(S.window:IsShown() and S.section=="settings" and S.settingsTabs.general.selected,tag.."the window opens it")
        check(inView(S),tag.."the row is in view from the window")
        local v=view(S)
        local bar=v.scrollbar
        check(v:GetVerticalScroll()>0 and bar.thumbTop>0,tag.."scrolled, the thumb with it")
        eq(bar.thumbTop,(bar:GetHeight()-bar.thumb:GetHeight())*v:GetVerticalScroll()/bar.range,tag.."thumb in step")

        -- From the leaderboard page: same place, from the top of the page and from another tab.
        v:SetVerticalScroll(0)
        if not inView(S) then hidden=hidden+1 end
        S.settingsTabs.alerts:Click()
        local about=T.open(S).about
        if mode=="compact" then
            check(not about:IsShown(),tag.."no right pane in the narrow layout")
            S.OpenSharingSetting()
        else
            check(about.settings:IsVisible(),tag.."the button while sharing is off")
            about.settings:Click()
        end
        check(S.section=="settings" and S.settingsTabs.general.selected and inView(S),tag.."the row is in view from the page")
        -- Already there: it scrolls back.
        view(S):SetVerticalScroll(0)
        S.OpenSharingSetting()
        check(inView(S),tag.."in view when General was open")
    end
end
check(hidden>0,"the row is below the fold in some layout, so the scroll matters")

-- A dialog holds the window: the page does not change under it.
do
    local _,_,_,S=K.boot(1284)
    S.addButton:Click()
    check(S.scrim:IsShown(),"setup: a dialog is up")
    S.OpenSharingSetting()
    check(S.section=="friend","the page stays")
    -- Already on Settings, the tab stays too.
    S.editor.Hide(); S.nav.settings:Click(); S.settingsTabs.transfer:Click(); S.scrim:Show()
    S.OpenSharingSetting()
    check(S.settingsTabs.transfer.selected,"the tab stays under a dialog")
end

check(H.forbiddenCalls==0,"no forbidden native call")
print(("RESULT leaderboard-setting %d passed"):format(count))
