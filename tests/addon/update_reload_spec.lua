-- An update applied with /reload: the client runs the new code of files it knew, not the files the update added.
-- Simulated. That the client keeps its old file list until a restart is an assumption about Forever.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/skin_support.lua")(root,H)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function eq(a,b,msg) check(a==b,msg.." (got "..tostring(a)..", want "..tostring(b)..")") end

-- Files each release added, oldest first: add one line per release that adds a Lua file.
local releases={
    {"1.2.2",{"BlacklistGuard.lua"}},
    {"1.2.3",{"BlacklistTransfer.lua","SettingsTransfer.lua","GameOptions.lua"}},
    {"1.2.4",{"MailSuggest.lua"}},
    {"1.2.5",{"ForeverSkin.lua","ForeverSkinControls.lua","ForeverSkinBanners.lua"}},
    {"1.2.6",{"BattleNetFriends.lua"}},
    {"1.2.7",{"LocaleDe.lua"}},
    {"1.3.0",{"GuildLeaderboard.lua","LeaderboardPane.lua"}},
}
local tocBeforeThem=80 -- Lua files in the TOC of 1.2.1, which 1.2.0 shares
do
    local listed=0
    for _,release in ipairs(releases) do listed=listed+#release[2] end
    local _,s=H.fresh(root)
    eq(#s.loadedFiles-listed,tocBeforeThem,"a new Lua file in the TOC goes on its release's line in this spec")
end

local getenv=os.getenv
-- The harness loads what this TOC text lists.
local function without(missing)
    local toc=assert(getenv("WHOWHO_PREVIEW_TOC"))
    for file in pairs(missing) do
        local found
        toc,found=("\n"..toc):gsub("\n"..file:gsub("%.","%%.").."(\r?)","\n# gone%1")
        eq(found,1,file.." is in the TOC")
        toc=toc:sub(2)
    end
    os.getenv=function(name) if name=="WHOWHO_PREVIEW_TOC" then return toc end return getenv(name) end
end

-- guardWarn and guardDeclineInvites are saved away from their defaults.
local function boot(width,theme,language,mail)
    local p,s,e=H.fresh(root,K.prefs({theme=theme,guardWarn=false,guardDeclineInvites=true,mailFriendSuggestions=mail}),{width,800},{region=3,time=100})
    K.install(e)
    s.declines=0
    e.DeclineGroup=function() s.declines=s.declines+1 end
    if language then e.GetLocale=function() return language end end
    local reports={}
    s.errorHandler=function(err) reports[#reports+1]=tostring(err) end
    s:event("ADDON_LOADED","WhoWho")
    s:event("PLAYER_LOGIN")
    assert(p.manual.save(nil,"friend","Frab Tester","note"))
    assert(p.manual.save(nil,"blacklist","Shared Stone","n",nil,{"other"}))
    return p,s,e,reports
end

local function find(frame,text)
    for _,child in ipairs(frame.children or {}) do
        if child.kind=="FontString" and child:IsVisible() and child:GetText()==text then return child end
        local found=find(child,text)
        if found then return found end
    end
end

-- The two Alerts rows of the invite and whisper guard, with their saved values.
local guardRows={{"guardWarn",false},{"guardDeclineInvites",true}}

local sentences={enUS="Restart the game to finish the update.",frFR="Redémarrez le jeu pour terminer la mise à jour."}

-- A player coming from the release before releases[first] lacks its files and every later one's.
for first=#releases,1,-1 do
    local version=first>1 and releases[first-1][1] or "1.2.0 or 1.2.1"
    local missing={}
    for i=first,#releases do for _,file in ipairs(releases[i][2]) do missing[file]=true end end
    without(missing)
    for language,sentence in pairs(sentences) do
        for _,width in ipairs({1284,484}) do
            for _,theme in ipairs({"whowho","forever"}) do
                local tag=table.concat({"from "..version,language,width,theme}," ")..": "
                local saved=theme=="forever" and "forever" or nil
                local mail=theme=="whowho"
                local p,s,e,reports=boot(width,saved,language,mail)

                -- Only the boot steps that need a missing file report, in boot order.
                local want={}
                if saved and missing["ForeverSkin.lua"] then want[#want+1]="ForeverSkin" end
                if missing["BlacklistGuard.lua"] then want[#want+1]="blacklistGuard" end
                if missing["GameOptions.lua"] then want[#want+1]="GameOptions" end
                if missing["MailSuggest.lua"] then want[#want+1]="MailSuggest" end
                eq(#reports,#want,tag.."login reports: "..table.concat(reports," / "))
                for i,name in ipairs(want) do check(reports[i]:find(name,1,true),tag.."report "..i.." is "..name.."'s: "..reports[i]) end

                p.Toggle()
                local S=p.Shell
                check(S.window:IsShown(),tag.."the window opens")
                p.Toggle()
                check(not S.window:IsShown(),tag.."closes")
                p.Toggle()
                check(S.window:IsShown(),tag.."and opens again")
                K.tour(S)

                S.settingsTabs.alerts:Click()
                for _,row in ipairs(guardRows) do
                    local key,value=row[1],row[2]
                    local control=S[key]
                    if missing["BlacklistGuard.lua"] then
                        check(not control:IsEnabled() and not control.box:IsShown() and not control:GetChecked(),tag..key.." is off")
                        eq(control.help:GetText(),sentence,tag..key.." says why")
                        control:Click()
                        check(not control:IsEnabled() and not control:GetChecked(),tag..key.." stays off after a click")
                    else
                        check(control:IsEnabled() and control.box:IsShown(),tag..key.." works")
                    end
                    eq(p.db[key],value,tag..key.." keeps its saved value")
                end

                -- A blacklisted player's invite and whisper.
                if missing["BlacklistGuard.lua"] then
                    local listening=false
                    for _,node in ipairs(s.nodes) do listening=listening or node.events.PARTY_INVITE_REQUEST==true end
                    check(not listening,tag.."nothing listens for invites") -- whispers also feed PlayerEvidence
                    s:event("PARTY_INVITE_REQUEST","Shared Stone")
                    s:event("CHAT_MSG_WHISPER","hello","Shared Stone")
                    eq(s.declines,0,tag.."nothing is declined")
                end

                S.settingsTabs.general:Click()
                local row=S.mailFriendSuggestions
                if missing["MailSuggest.lua"] then
                    check(not row:IsEnabled() and not row.box:IsShown() and not row:GetChecked(),tag.."the mail row is off")
                    eq(row.help:GetText(),sentence,tag.."the mail row says why")
                    row:Click()
                    check(not row:IsEnabled() and not row:GetChecked(),tag.."the mail row stays off after a click")
                else
                    check(row:IsEnabled() and row.box:IsShown(),tag.."the mail row works")
                    eq(row:GetChecked(),mail,tag.."the mail row shows the saved value")
                end
                eq(p.db.mailFriendSuggestions,mail,tag.."the mail choice stays saved")
                if missing["ForeverSkin.lua"] then
                    check(S.themeNote:IsShown() and S.themeNote.text==sentence,tag.."the theme note: "..tostring(S.themeNote.text))
                    check(not S.themeReload:IsShown(),tag.."without a reload button")
                    eq(S.themeSwitch.SetAlphaArgs[1],.5,tag.."the switch is at half strength")
                    for _,button in pairs(S.themeSwitch.buttons) do
                        check(not button:IsEnabled(),tag.."a side takes no clicks")
                        button:Click()
                        if button.scripts.OnClick then button.scripts.OnClick(button,"LeftButton") end
                    end
                    check(S.themeSwitch.buttons.whowho.baseColor[4]>0 and S.themeSwitch.buttons.forever.baseColor[4]==0,tag.."shows WhoWho")
                    eq(p.db.theme,saved,tag.."the saved choice stays")
                    local color
                    for _,preset in ipairs(p.interfaceColors) do
                        local swatch=S.interfaceColorChoices[preset.id]
                        check(swatch:IsVisible(),tag.."Colors shown")
                        if preset.id~=p.defaultInterfaceColor then color=preset.id end
                    end
                    -- Placed under the theme note, not left where it was created.
                    local function top(f) return #f.points==1 and -f.points[1][3] end
                    check(top(S.colorsTitle) and top(S.colorsTitle)>top(S.themeNote),tag.."the Colors title is placed")
                    for _,swatch in pairs(S.interfaceColorChoices) do check(top(swatch) and top(swatch)>top(S.themeNote),tag.."a swatch is placed") end
                    S.interfaceColorChoices[color]:Click()
                    eq(p.db.interfaceColor,color,tag.."and working")
                else
                    for _,button in pairs(S.themeSwitch.buttons) do check(button:IsEnabled(),tag.."the theme switch works") end
                    eq(p.db.theme,saved,tag.."the saved choice stays")
                    check(not S.themeNote:IsShown() and not S.themeReload:IsShown(),tag.."the saved theme is the running one, no line")
                end

                S.settingsTabs.transfer:Click()
                if missing["SettingsTransfer.lua"] then
                    local line=find(S.settings,sentence)
                    check(line and line:GetWidth()>0 and #line.points==1,tag.."the Import/Export page says so")
                    check(S.transfer==nil and not find(S.settings,p.L("Import")) and not find(S.settings,p.L("Generate")),tag.."and nothing else")
                    eq(#line.parent.children,1,tag.."the page holds the line only")
                else
                    check(S.transfer and S.transfer.importButton:IsVisible() and not find(S.settings,sentence),tag.."Import/Export works")
                end

                -- Resize with each tab open, then switch again.
                for _,tab in ipairs({"alerts","friends","encounters","general","transfer","changelog"}) do
                    S.settingsTabs[tab]:Click()
                    for _,w in ipairs({400,1200,width}) do S.settings:Arrange(w) end
                end

                -- Friends without the Battle.net reader: the WhoWho page, even where Battle.net answers.
                if missing["BattleNetFriends.lua"] then
                    e.BNConnected=function() return true end
                    e.BNGetNumFriends=function() return 0 end
                    e.C_BattleNet={IsBattleNetFriendsListEnabled=function() return true end,
                        GetFriendNumGameAccounts=function() end,GetFriendGameAccountInfo=function() end,GetFriendAccountInfo=function() end}
                    S.SetSection("friend")
                    S.SetFriendsView("all"); S.RefreshFriends()
                    check(not S.friendsSwitch:IsShown(),tag.."no segment")
                    eq(S.friendsView,"whowho",tag.."the WhoWho page")
                    eq(S.rows[1].record.fullName,"Frab Tester",tag.."shows the Friend")
                    for _,node in ipairs(s.nodes) do check(not node.events.BN_CONNECTED,tag.."no Battle.net event") end
                end

                p.BlacklistBanner.showLive("Shared Stone","n")
                check(p.BlacklistBanner.liveShown(),tag.."a Blacklist alert still shows")
                eq(#reports,#want,tag.."nothing is reported after login: "..table.concat(reports," / "))
            end
        end
    end
end

-- With every file present none of this shows.
os.getenv=getenv
for language,sentence in pairs(sentences) do
    for _,theme in ipairs({"whowho","forever"}) do
        local p,s,e,reports=boot(1284,theme=="forever" and "forever" or nil,language)
        p.Toggle()
        local S=p.Shell
        K.tour(S)
        for _,tab in ipairs({"alerts","general","transfer"}) do
            S.settingsTabs[tab]:Click()
            check(not find(S.settings,sentence),language.." "..theme..": no restart line on "..tab)
        end
        eq(#reports,0,language.." "..theme..": no report: "..table.concat(reports," / "))
    end
end

check(H.forbiddenCalls==0,"no forbidden native call")
print(("RESULT update-reload %d passed; simulated, the client's kept file list is assumed"):format(count))
