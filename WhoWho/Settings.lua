local P=WhowhoPreview
local C=P.colors
local L=P.L
local K=P.SettingsControls
local position,contentTop,scrollPage,arrangeScroll,sidePane=K.position,K.contentTop,K.scrollPage,K.arrangeScroll,K.sidePane
local swatchHitSize,swatchGap,interfaceSwatch,report=K.swatchHitSize,K.swatchGap,K.interfaceSwatch,K.report
local slider,arrangeSlider,arrangeToggle,soundSlider,testSoundButton=K.slider,K.arrangeSlider,K.arrangeToggle,K.soundSlider,K.testSoundButton

-- After an update and /reload the client keeps its old file list, so files the update added are not loaded.
local RESTART="Restart the game to finish the update."

local function placeBand(b,x,y,width)
    position(b,x,y); b:SetWidth(width)
end

local generalRow={padding=6,lineGap=3,minHeight=52,singleLineHeight=44,center=true,
    scaleGap=42,titleGap=26,sectionGap=16,rowGap=5}
local tabTrimLimit,tabRowHeight=12,40 -- the most padding a tab can give up (16 down to 4), and one strip line
local compactGeneralRow={padding=3,lineGap=1,minHeight=44,center=true,compact=true,
    scaleGap=34,titleGap=26,sectionGap=10,rowGap=2}

function P.CreateSettings(window,S)
    local pane=CreateFrame("Frame",nil,window)
    P.Paint(pane,C.panel)
    local selected="alerts"
    local tabs={{"alerts","Alerts"},{"friends","Friends"},{"encounters","Encounters"},{"general","General"},{"transfer","Import/Export"},{"changelog","Change log"}}
    local pages={}
    S.settingsTabs={}
    local function label(text,role,color,parent) return K.label(text,role,color,parent or pane) end
    local function band(text,parent)
        local b=P.SectionBand(parent)
        b:SetCaption(L(text))
        return b
    end
    local function toggleRow(...)
        return K.toggleRow(function() pane:Arrange(pane:GetWidth()) end,...)
    end

    pane.header=P.PageHeader(pane,66)
    local title=label("Settings","page")
    pane.title=title
    title:SetHeight(36); title:SetJustifyV("MIDDLE")
    local tabRule=pane:CreateTexture(nil,"BORDER")
    tabRule:SetHeight(1); tabRule:SetColorTexture(unpack(C.line))
    P.Dress("tabRule",tabRule,0)
    local onSelect -- set once the side pane exists
    local function selectPage(key)
        selected=key
        for _,tab in ipairs(tabs) do
            local id=tab[1]
            local button=S.settingsTabs[id]
            button.selected=id==selected
            P.ResetButtonFeedback(button)
            pages[id]:SetShown(button.selected)
        end
        if key=="general" and pane.RefreshGuildAvailability then pane:RefreshGuildAvailability() end
        if key=="alerts" and pane.RefreshAlerts then pane:RefreshAlerts() end
        if key=="changelog" then K.report("changelog") end
        if onSelect then onSelect() end
    end
    for _,tab in ipairs(tabs) do
        local key,caption=unpack(tab)
        local page=CreateFrame("Frame",nil,pane)
        page:SetAllPoints(pane)
        pages[key]=page
        local button=P.TextTab(pane,L(caption),40,function() pane:SelectTab(key) end)
        button.fullWidth=button:GetWidth()
        S.settingsTabs[key]=button
    end
    -- Also the public way to open a tab (the update banner opens "changelog").
    function pane:SelectTab(key)
        if not pages[key] or selected==key then return end
        pane:CancelScale()
        P.ClearTooltip()
        selectPage(key)
    end
    selectPage(selected)

    local B=P.BlacklistBanner
    local function syncBannerButton()
        S.testBannerButton.label:SetText(L(B.testShown() and "Hide test banner" or "Test banner"))
    end

    local function buildAlerts()
        local A=P.manual
        local view,content=scrollPage(pages.alerts)
        local ui={view=view,content=content}
        ui.preview=CreateFrame("Frame",nil,content)
        P.Paint(ui.preview,C.raised)
        ui.previewTitle=label("Alert preview","section",nil,ui.preview)
        ui.sample=B.createPreview(ui.preview)
        ui.bannerTitle=band("Blacklist banner",content)
        ui.bannerHelp=label("Drag the test banner or a live alert to set its position.","small",C.muted,content)
        ui.bannerHelp:SetWordWrap(true)
        S.testBannerButton=P.Button(content,L("Hide test banner"),140,34,function()
            local was=B.testShown()
            B.toggleTest()
            if not was and B.testShown() then report("testBanner") end
        end)
        P.RoundButton(S.testBannerButton)
        local hideBannerWidth=S.testBannerButton.label:GetUnboundedStringWidth()
        syncBannerButton()
        S.testBannerButton:SetWidth(math.max(140,math.ceil(math.max(hideBannerWidth,S.testBannerButton.label:GetUnboundedStringWidth()))+32))
        B.settingsTestChanged=syncBannerButton
        ui.opacityTitle=label("Banner opacity","body",C.body,content)
        S.bannerOpacitySlider=slider(content,true)
        S.bannerOpacitySlider:SetMinMaxValues(B.opacityRange())
        S.bannerOpacitySlider:SetValueStep(1); S.bannerOpacitySlider:SetObeyStepOnDrag(true)
        S.bannerOpacitySlider:SetValue(P.db.bannerOpacity)
        S.bannerOpacityLabel=label(P.db.bannerOpacity.."%","body",C.body,content)
        S.bannerOpacitySlider:SetScript("OnValueChanged",function(_,value)
            S.bannerOpacityLabel:SetText(B.setOpacity(value).."%")
        end)
        ui.audioTitle=band("Sound",content)
        ui.volume=label("Volume","body",C.body,content)
        local tooltip=A.playerTooltip
        ui.tooltipTitle=band("Mouseover tooltip",content)
        ui.tooltipRow=toggleRow(content,"Show Friend and Blacklist on tooltips","A player's tooltip shows Friend or Blacklisted, with the Blacklist reasons.",
            "Membership labels are unavailable.",tooltip.enabled,tooltip.setEnabled,tooltip.available())
        S.tooltipMembership=ui.tooltipRow.control
        ui.guardTitle=band("Invites and whispers",content)
        ui.guardRow=toggleRow(content,"Warn when a blacklisted player invites or whispers you",nil,
            A.blacklistGuard and "Warnings are unavailable." or RESTART,function() return P.db.guardWarn~=false end,
            function(value) P.db.guardWarn=value; return true end,A.blacklistGuard~=nil and A.blacklistGuard.available())
        S.guardWarn=ui.guardRow.control
        ui.declineRow=toggleRow(content,"Decline group invites from blacklisted players",nil,
            A.blacklistGuard and "Declining invites is unavailable." or RESTART,function() return P.db.guardDeclineInvites==true end,
            function(value) P.db.guardDeclineInvites=value; return true end,A.blacklistGuard~=nil and A.blacklistGuard.declineAvailable())
        S.guardDeclineInvites=ui.declineRow.control
        local sound=A.alertSound
        local soundAvailable=sound.available()
        ui.audioRow=toggleRow(content,soundAvailable and "Play sound with alerts" or "Alert sound is unavailable.",
            nil,nil,sound.enabled,sound.setEnabled,soundAvailable)
        S.liveSoundToggle=ui.audioRow.control
        S.volumeSlider=soundSlider(content,sound,soundAvailable)
        S.volumeLabel=S.volumeSlider.percent
        S.testSoundButton=testSoundButton(content,sound,soundAvailable)
        local unlock=A.achievementSound
        local unlockAvailable=unlock.available()
        ui.unlockTitle=band("Achievement sound",content)
        ui.unlockVolume=label("Volume","body",C.body,content)
        ui.unlockRow=toggleRow(content,unlockAvailable and "Play sound with achievements" or "Achievement sound is unavailable.",
            nil,nil,unlock.enabled,unlock.setEnabled,unlockAvailable)
        S.achievementSoundToggle=ui.unlockRow.control
        S.achievementVolumeSlider=soundSlider(content,unlock,unlockAvailable)
        S.achievementVolumeLabel=S.achievementVolumeSlider.percent
        S.achievementTestSoundButton=testSoundButton(content,unlock,unlockAvailable)
        return ui
    end

    local function buildFriends()
        local A=P.manual
        local storeReady=A.store~=nil
        local ui={rows={}}
        ui.title=band("Update Friends automatically",pages.friends)
        local function refreshRow(...)
            local row=toggleRow(pages.friends,...)
            ui.rows[#ui.rows+1]=row
            return row.control
        end
        S.automaticTarget=refreshRow("When I target a Friend","Updates their status, class and level. Blacklist alerts work either way.",
            "Target scan unavailable.",A.automaticTargetEnabled,A.setAutomaticTarget,storeReady)
        S.automaticMouseover=refreshRow("When I hover a Friend","Same update, after a short pause on the player.",
            "Hover scan unavailable.",A.automaticMouseoverEnabled,A.setAutomaticMouseover,
            storeReady and A.targetCheck.mouseoverAvailable())
        S.relogRefresh=refreshRow("When I log in","Checks Friends in your guild and Recent Allies.",
            "Relog refresh unavailable.",A.relogRefreshEnabled,A.setRelogRefresh,storeReady)
        return ui
    end

    local function buildGeneral()
        local A=P.manual
        local storeReady=A.store~=nil
        local view,general=scrollPage(pages.general)
        local ui={view=view,content=general}
        ui.windowTitle=band("Window",general)
        ui.scaleTitle=label("Window scale","body",C.body,general)
        S.scaleSlider=slider(general,true); S.scaleLabel=label("","body",C.body,general)
        S.scaleSlider:SetMinMaxValues(P.ScaleLimits()); S.scaleSlider:SetValueStep(.05); S.scaleSlider:SetObeyStepOnDrag(true)
        local control=S.scaleSlider
        local dragging,released,syncing,cancelled=false,false,false,false
        local synced -- the slider's own value after the last sync: a release there is not a user change
        local function display(value)
            S.scaleLabel:SetText(string.format("%d%%",math.floor(value*100+.5)))
        end
        function pane:SyncScale(value)
            dragging=false; released=false; control:SetScript("OnUpdate",nil)
            syncing=true
            control:SetMinMaxValues(P.ScaleLimits())
            if control:GetValue()~=value then control:SetValue(value) end
            synced=control:GetValue()
            syncing=false
            display(value)
        end
        function pane:CancelScale()
            if dragging then cancelled=true; self:SyncScale(P.EffectiveScale()) end
        end
        local function finishGesture()
            if dragging then
                dragging=false; released=false; control:SetScript("OnUpdate",nil)
                local value=control:GetValue()
                if value~=synced then P.SetScale(value) end
            end
        end
        local function afterPointerEvents()
            -- Release can occur outside the track. Read the slider after native
            -- mouse-up/value callbacks have finished, with its parent still stable.
            if released or not IsMouseButtonDown("LeftButton") then finishGesture() end
        end
        -- Also the skipped hook: a wait after an error must not delay the release.
        local watch=P.Signals.guard(afterPointerEvents,afterPointerEvents)
        local function beginGesture()
            cancelled=false
            if not dragging then dragging=true; control:SetScript("OnUpdate",watch) end
        end
        pane:SyncScale(P.EffectiveScale())
        control:SetScript("OnMouseDown",function(_,button)
            if button=="LeftButton" then
                if released then finishGesture() end
                beginGesture()
            end
        end)
        control:SetScript("OnMouseUp",function(_,button)
            if button=="LeftButton" and dragging then released=true end
        end)
        control:SetScript("OnValueChanged",function(self,value)
            if syncing then return end
            if cancelled and not self:IsVisible() then pane:SyncScale(P.EffectiveScale()); return end
            -- A native track click may change the value before OnMouseDown.
            if IsMouseButtonDown("LeftButton") and (self:IsMouseOver() or self:IsDraggingThumb()) then beginGesture() end
            if dragging then display(value) else P.SetScale(value) end
        end)
        pane:SetScript("OnHide",function(self) self:CancelScale() end)
        local showNote
        pane:SetScript("OnShow",function()
            cancelled=false
            syncBannerButton()
            showNote() -- before RefreshAlerts, which arranges the pane
            if pane.RefreshGuildAvailability then pane:RefreshGuildAvailability() end
            if pane.RefreshAlerts then pane:RefreshAlerts() end
            pane:RefreshSummary()
        end)
        -- The theme is read at load: a click saves the choice, and a line asks for a reload when it differs from the running one.
        local skin=P.ForeverSkin
        local usable=skin~=nil and skin.available()
        local running=skin and skin.active() and "forever" or "whowho"
        ui.themeTitle=label("Theme","body",C.body,general)
        ui.themeNote=label("Reload to apply the theme.","small",C.muted,general)
        ui.themeNote:SetWordWrap(true)
        local function arrangePane()
            if pane:GetWidth()>0 then pane:Arrange(pane:GetWidth()) end
        end
        ui.themeReload=P.Button(general,L("Reload now"),100,32,function()
            showNote(P.SaveReminder.reload()==false)
            arrangePane()
        end)
        P.RoundButton(ui.themeReload)
        local function saved() return usable and P.db.theme=="forever" and "forever" or "whowho" end
        function showNote(refused)
            local differs=usable and saved()~=running
            ui.themeNote:SetText(L(not usable and (skin and "Not available in this game version." or RESTART)
                or refused and "Try again after combat." or "Reload to apply the theme."))
            ui.themeNote:SetShown(differs or not usable)
            ui.themeReload:SetShown(differs)
        end
        ui.themeSwitch=P.CreateViewSwitch(general,function(key)
            if not usable then return end
            P.db.theme=key=="forever" and "forever" or nil
            ui.themeSwitch:Paint(key)
            showNote()
            arrangePane()
        end,{{"whowho","WhoWho"},{"forever","Forever"}})
        ui.themeSwitch:Paint(saved())
        if not usable then
            ui.themeSwitch:SetAlpha(.5)
            for _,button in pairs(ui.themeSwitch.buttons) do P.SetEnabled(button,false) end
        end
        showNote()
        S.themeTitle,S.themeSwitch,S.themeNote,S.themeReload=ui.themeTitle,ui.themeSwitch,ui.themeNote,ui.themeReload
        ui.colorsTitle=label("Colors","body",C.body,general)
        S.colorsTitle=ui.colorsTitle
        S.interfaceColorChoices={}
        for _,preset in ipairs(P.interfaceColors) do
            S.interfaceColorChoices[preset.id]=interfaceSwatch(general,preset)
        end
        -- The skin keeps its own palette: the choice is hidden and takes no room.
        if skin and skin.active() then
            ui.colorsTitle:Hide()
            for _,swatch in pairs(S.interfaceColorChoices) do swatch:Hide() end
        end
        ui.minimapRow=toggleRow(general,"Show minimap button","Without it, open WhoWho with /wwpreview or from the game's Options > AddOns.",nil,function() return P.db.minimapButton~=false end,
            function(value) P.db.minimapButton=value; P.Signals.try(function() P.Launcher.Apply() end); return true end,true)
        S.minimapButton=ui.minimapRow.control
        ui.worldSightingsTitle=band("World sightings",general)
        ui.nameplateRow=toggleRow(general,"Use visible player nameplates",
            "Updates Friends and can trigger Blacklist alerts for either faction.",
            "Nameplates unavailable.",A.automaticNameplatesEnabled,A.setAutomaticNameplates,
            storeReady and A.nameplateCheck.available())
        S.automaticNameplates=ui.nameplateRow.control
        ui.bookTitle=band("Address book",general)
        local guildBlacklistRow=toggleRow(general,"Add to Guild Blacklist by default",
            "Name, class, reasons and note.",nil,
            function() return P.db.guildBlacklistDefaultWithNote==true end,
            function(value) P.db.guildBlacklistDefaultWithNote=value; return true end,true)
        ui.guildBlacklistRow=guildBlacklistRow
        S.guildBlacklistDefault=guildBlacklistRow.control
        -- Also shown without a guild: sharing must be switchable before joining one.
        ui.shareRow=toggleRow(general,"Share my place in the guild leaderboard",
            "Sends four totals to guildmates with WhoWho, which shows only the order. Names on your lists, notes and reasons are never sent.",
            RESTART,function() return P.GuildLeaderboard.sharing() end,
            function(value) return P.GuildLeaderboard.setSharing(value) end,P.GuildLeaderboard~=nil)
        S.guildLeaderboardShare=ui.shareRow.control
        -- The setting can change elsewhere.
        function pane:RefreshSharing()
            if P.GuildLeaderboard then ui.shareRow.sync(true) end
        end
        -- Selects General and scrolls to the Address book section, which holds the sharing switch.
        function pane:ShowSharing()
            self:SelectTab("general")
            local offset=math.min(ui.bookTop,view.scrollbar.range)
            view:SetVerticalScroll(offset); K.syncBar(view,offset)
        end
        local guildStatusNotice=label("You’re not in a guild. Guild sync is unavailable.","small",C.muted,general)
        ui.guildStatusNotice=guildStatusNotice
        guildStatusNotice:SetWordWrap(true)
        guildStatusNotice:Hide()
        local checkingGuild=false
        function pane:RefreshGuildAvailability()
            if checkingGuild or not general:IsVisible() or not P.GuildBlacklist then return end
            checkingGuild=true
            local _, status=P.GuildBlacklist.context()
            checkingGuild=false
            local noGuild=status=="no_guild"
            if noGuild==guildStatusNotice:IsShown() then return end
            guildStatusNotice:SetShown(noGuild)
            guildBlacklistRow.control:SetShown(not noGuild)
            if self:GetWidth()>0 then self:Arrange(self:GetWidth()) end
        end
        ui.muteTitle=band("Mute chat",general)
        local mute=A.chatMute
        local muteDescription=mute.baselineComplete()
            and "Whispers, Say and Yell. Individual choices take priority."
            or "Some chat types unavailable. Individual choices take priority."
        local muteRow=toggleRow(general,"Mute Personal Blacklist chat by default",
            muteDescription,
            "Chat muting is unavailable.",mute.defaultEnabled,mute.setDefault,mute.available(),S.Refresh)
        S.muteBlacklistWhispers=muteRow.control
        local partyRaidRow=toggleRow(general,"Include Party and Raid",
            "Includes messages from group leaders.","Party and Raid unavailable.",
            mute.partyRaidEnabled,mute.setPartyRaid,mute.partyRaidAvailable())
        S.muteBlacklistPartyRaid=partyRaidRow.control
        local cityTradeRow=toggleRow(general,"Include General and Trade","Built-in channels only, for muted players.",
            "General and Trade unavailable.",
            mute.cityTradeEnabled,mute.setCityTrade,mute.cityTradeAvailable())
        S.muteBlacklistCityTrade=cityTradeRow.control
        local guildRow=toggleRow(general,"Include Guild chat","Applies to muted players.",
            "Guild chat unavailable.",mute.guildEnabled,mute.setGuild,mute.guildAvailable())
        S.muteBlacklistGuild=guildRow.control
        P.Tooltip(guildRow.control,L("If you feel comfortable, consider talking with the player or a guild officer first."))
        guildRow.control:HookScript("OnHide",P.HideTooltip)
        ui.muteRows={muteRow,partyRaidRow,cityTradeRow,guildRow}
        ui.version=P.Label(general,L("Version %s",P.version),"meta",C.muted); ui.version:SetJustifyH("LEFT")
        ui.deleteRow=toggleRow(general,"Skip delete confirmation","Applies to Friends and Personal Blacklist. Guild Blacklist deletion is always confirmed.",
            "Deleting is unavailable.",function() return P.db.skipDeleteConfirmation end,
            function(value) P.db.skipDeleteConfirmation=value; return true end,storeReady)
        S.skipDeleteConfirmation=ui.deleteRow.control
        ui.saveRow=toggleRow(general,"Save reminder","Reminds you to save every 45 minutes if a change was detected. WoW still saves for you when you leave the game.",nil,function() return P.db.saveReminder~=false end,
            function(value) P.db.saveReminder=value; P.Signals.try(function() P.SaveReminder.refresh() end); return true end,true)
        S.saveReminder=ui.saveRow.control
        ui.mailRow=toggleRow(general,"Suggest Friends in mail recipients","Friends whose name starts with what you type in the To box come first, in teal.",RESTART,
            function() return P.db.mailFriendSuggestions~=false end,
            function(value) P.db.mailFriendSuggestions=value; return true end,P.MailSuggest~=nil)
        S.mailFriendSuggestions=ui.mailRow.control
        return ui
    end

    local function buildEncounters()
        local A=P.manual
        local page=pages.encounters
        local ui={}
        ui.lfgTitle=band("Group browser",page)
        ui.lfgRow=toggleRow(page,"Highlight Friends and blacklisted players in the group browser",nil,nil,
            function() return P.db.lfgHighlight~=false end,
            function(value)
            P.db.lfgHighlight=value
            local refresh=P.LfgHighlight and P.LfgHighlight.refresh
            if refresh then local ok,err=pcall(refresh); if not ok then P.Signals.report(err) end end
            return true
        end,true)
        S.lfgHighlight=ui.lfgRow.control
        ui.groupsTitle=band("Groups",page)
        local choices={{300,"5 min"},{600,"10 min"},{900,"15 min"}}
        ui.dwellRow=K.choiceRow(page,"Record a player after",
            "They must stay this long in the group. This avoids recording a layer change or a group formed for a single monster. The same stay applies to your team in battlegrounds and arenas.",
            -- A recorder that failed to load must not stop the window: the click then saves nothing.
            choices,function() return P.SavedSettings.groupDwell(P.db.groupDwell) end,
            function(value) return A.groupRecorder~=nil and A.groupRecorder.setDwell(value) end)
        S.groupDwell=ui.dwellRow.switch
        return ui
    end

    -- Read-only note box: every release, newest first.
    local function buildChangelog()
        local page=pages.changelog
        local ui={blocks={}}
        ui.edge=P.NoteInset(page)
        ui.view,ui.content=scrollPage(page)
        local function text(role,color,value,wrap)
            local t=P.Label(ui.content,value,role,color)
            t:SetJustifyH("LEFT"); t:SetWordWrap(wrap)
            return t
        end
        for i,entry in ipairs(P.Changelog.entries) do
            local block={heading=text("section",C.text,L("Version %s",entry.version),true),sections={}}
            for j,section in ipairs(entry.sections) do
                local items={}
                for k,line in ipairs(P.Changelog.lines(section)) do
                    local main=type(line)=="table" and line[1] or line
                    items[k]={mark=text("body",C.body,"-",false),text=text("body",C.body,main,true),subs={}}
                    for n,sub in ipairs(type(line)=="table" and line.sub or {}) do items[k].subs[n]=text("body",C.body,sub,true) end
                end
                block.sections[j]={heading=text("section",C.teal,L(P.Changelog.titles[section.kind]),true),items=items}
            end
            if i>1 then -- thin rule between versions
                block.rule=ui.content:CreateTexture(nil,"BORDER")
                block.rule:SetHeight(1); block.rule:SetColorTexture(unpack(C.line))
            end
            ui.blocks[i]=block
        end
        return ui
    end

    local alertsUi,friendsUi,encountersUi,generalUi,changelogUi=buildAlerts(),buildFriends(),buildEncounters(),buildGeneral(),buildChangelog()
    local transferUi,transferNote
    if P.SettingsTransfer then
        transferUi=P.SettingsTransfer.Build(pages.transfer,S,function()
            if transferUi and pane:GetWidth()>0 then pane:Arrange(pane:GetWidth()) end
        end)
    else
        transferNote=label(RESTART,"body",C.muted,pages.transfer)
        transferNote:SetWordWrap(true)
    end

    -- Right-hand pane, as wide as the roster detail pane; none in compact.
    local side=sidePane(pane)
    local sideAlerts=side:Section("alerts","Alert preview")
    local sideFriends=side:Section("friends","Friends",nil,P.RosterModel.presenceChoices)
    -- Fixed extra examples under the live sample; the narrow layout keeps the single preview.
    local alertSamples={alertsUi.sample,B.createPreview(sideAlerts,"Jaina Proudmoore","Spam / advertising",nil,"MAGE"),
        B.createPreview(sideAlerts,"Rexxar","Harassment / toxicity",2,"HUNTER")}
    local sideGeneral=side:Section("general","WhoWho",L("Version %s",P.version),{"Friends","Blacklist","Guild Blacklist"})
    local pageCounts={"friend","blacklist","guildBlacklist"}
    local sideEncounters=side:Section("encounters","Encounters",L("Kept for 30 days"),{"PvE groups","Players","PvP groups"})
    pane.side=side

    -- Recounts the shown tab; the Friends and Blacklist totals are the page headers' own.
    function pane:RefreshSummary()
        if not side:IsVisible() then return end
        if selected=="friends" then
            local totals={}
            for _,record in ipairs(S.records) do
                if record.membership=="friend" then
                    local _,caption=P.RosterModel.Presence(record)
                    totals[caption]=(totals[caption] or 0)+1
                end
            end
            for i,caption in ipairs(P.RosterModel.presenceChoices) do sideFriends.rows[i].value:SetText(tostring(totals[caption] or 0)) end
        elseif selected=="encounters" then
            local counts=K.groupCounts()
            for i,row in ipairs(sideEncounters.rows) do row.value:SetText(tostring(counts[i] or "—")) end
        elseif selected=="general" then
            for i,section in ipairs(pageCounts) do sideGeneral.rows[i].value:SetText(tostring(S.PageCount(section) or "—")) end
        end
    end

    -- Shows the pane and the tab's section; the banner sample lives in the pane when there is one.
    local function syncSide()
        local on=S.DetailWidth()>0
        -- The change log and Import/Export have no side pane: they and the tab rule take the whole width.
        local paneWidth=on and selected~="changelog" and selected~="transfer" and S.DetailWidth() or 0
        side:SetShown(paneWidth>0)
        tabRule:SetWidth(math.max(1,pane:GetWidth()-paneWidth-48))
        for key,section in pairs(side.sections) do section:SetShown(key==selected) end
        alertsUi.preview:SetShown(not on)
        local parent=on and sideAlerts or alertsUi.preview
        if alertsUi.sample:GetParent()~=parent then alertsUi.sample:SetParent(parent) end
    end
    onSelect=function() syncSide(); pane:RefreshSummary() end

    -- Re-reads the sample name, then re-sizes through the usual layout.
    function pane:RefreshAlerts()
        B.refreshPreview(alertsUi.sample)
        if self:GetWidth()>0 then self:Arrange(self:GetWidth()) end
    end

    local function arrangeAlerts(ui,x,content,right,width,groupY,rowY,viewHeight,inPane)
        local alertStart=groupY-contentTop
        placeBand(ui.tooltipTitle,x,alertStart,content)
        local bannerY=arrangeToggle(x,content,ui.tooltipRow,rowY-contentTop)+24
        placeBand(ui.bannerTitle,x,bannerY,content)
        local bannerButtonX=right-S.testBannerButton:GetWidth()
        local helpY=bannerY+P.SectionBandHeight+10
        local stacked=bannerButtonX-x-16<220
        ui.bannerHelp:SetWidth(stacked and content or bannerButtonX-x-16)
        ui.bannerHelp:SetHeight(0) -- a pinned height clips the measure
        local helpHeight=math.ceil(ui.bannerHelp:GetStringHeight())
        ui.bannerHelp:SetHeight(helpHeight)
        local buttonHeight=S.testBannerButton:GetHeight()
        position(ui.bannerHelp,x,helpY)
        local textBottom=helpY+helpHeight
        local bannerButtonY=stacked and textBottom+8 or math.max(bannerY+P.SectionBandHeight+6,(helpY+textBottom-buttonHeight)/2)
        position(S.testBannerButton,bannerButtonX,bannerButtonY)
        local opacityY=math.max(textBottom,bannerButtonY+buttonHeight)+8
        arrangeSlider(x,ui.opacityTitle,S.bannerOpacitySlider,S.bannerOpacityLabel,opacityY,right)
        local audioY=opacityY+46
        placeBand(ui.audioTitle,x,audioY,content)
        local volumeY=arrangeToggle(x,content,ui.audioRow,audioY+30)+8
        local buttonX=right-S.testSoundButton:GetWidth()
        local volumeEnd=arrangeSlider(x,ui.volume,S.volumeSlider,S.volumeLabel,volumeY,buttonX-8)
        position(S.testSoundButton,volumeEnd+8,volumeY)
        local unlockY=volumeY+34+24
        placeBand(ui.unlockTitle,x,unlockY,content)
        local unlockVolumeY=arrangeToggle(x,content,ui.unlockRow,unlockY+30)+8
        local unlockButtonX=right-S.achievementTestSoundButton:GetWidth()
        local unlockEnd=arrangeSlider(x,ui.unlockVolume,S.achievementVolumeSlider,S.achievementVolumeLabel,unlockVolumeY,unlockButtonX-8)
        position(S.achievementTestSoundButton,unlockEnd+8,unlockVolumeY)
        -- Last, so the sound controls above keep their place in a short pane.
        local guardY=unlockVolumeY+34+24
        placeBand(ui.guardTitle,x,guardY,content)
        local declineY=arrangeToggle(x,content,ui.guardRow,guardY+30)+4
        local audioBottom=arrangeToggle(x,content,ui.declineRow,declineY)

        if inPane then arrangeScroll(ui.view,ui.content,width,viewHeight,audioBottom+6); return end
        local previewY=audioBottom+10
        local previewWidth=math.max(1,content)
        position(ui.preview,x,previewY)
        position(ui.previewTitle,12,8)
        ui.previewTitle:SetWidth(math.max(1,previewWidth-24))
        local sampleHeight=ui.sample:SizeForWidth(math.max(1,math.min(B.maxWidth,previewWidth-24)))
        local titleBottom=8+math.ceil(ui.previewTitle:GetStringHeight())
        local previewHeight=math.max(126,titleBottom+10+sampleHeight+12)
        ui.preview:SetSize(previewWidth,previewHeight)
        local sampleTop=titleBottom+math.floor((previewHeight-titleBottom-sampleHeight)/2)
        ui.sample:ClearAllPoints(); ui.sample:SetPoint("TOP",ui.preview,"TOP",0,-sampleTop)
        arrangeScroll(ui.view,ui.content,width,viewHeight,previewY+previewHeight+6)
    end

    local function arrangeFriends(ui,x,content,groupY,rowY)
        placeBand(ui.title,x,groupY,content)
        local y=rowY
        for _,row in ipairs(ui.rows) do y=arrangeToggle(x,content,row,y)+4 end
    end

    local function arrangeEncounters(ui,x,content,groupY,rowY)
        placeBand(ui.lfgTitle,x,groupY,content)
        local groupsY=arrangeToggle(x,content,ui.lfgRow,rowY)+24
        placeBand(ui.groupsTitle,x,groupsY,content)
        arrangeToggle(x,content,ui.dwellRow,groupsY+30,content<450 and compactGeneralRow or generalRow)
    end

    local function arrangeGeneral(ui,x,content,right,width,groupY,viewHeight,inPane)
        local windowY=groupY-contentTop
        local layout=generalRow
        if content<450 then
            windowY=windowY-8
            layout=compactGeneralRow
        end
        placeBand(ui.windowTitle,x,windowY,content)
        local themeY=windowY+30
        position(ui.themeTitle,x,themeY)
        ui.themeTitle:SetHeight(32); ui.themeTitle:SetJustifyV("MIDDLE")
        position(ui.themeSwitch,x+math.ceil(ui.themeTitle:GetUnboundedStringWidth())+8,themeY+math.floor((32-ui.themeSwitch:GetHeight())/2))
        local colorsY=themeY+34
        if ui.themeNote:IsShown() then
            -- Beside the button when both fit, else the button under the text.
            local note,button=ui.themeNote,ui.themeReload
            local textWidth=math.ceil(note:GetUnboundedStringWidth())+2
            local buttonWidth=button:IsShown() and button:GetWidth() or 0
            local sameLine=textWidth+(buttonWidth>0 and 12 or 0)+buttonWidth<=content
            note:SetWidth(sameLine and textWidth or content); note:SetHeight(0)
            local noteHeight=math.ceil(note:GetStringHeight())
            note:SetHeight(noteHeight)
            if sameLine then
                position(note,x,colorsY+math.floor((32-noteHeight)/2))
                position(button,x+textWidth+12,colorsY)
                colorsY=colorsY+34
            else
                position(note,x,colorsY)
                colorsY=colorsY+noteHeight+4
                if buttonWidth>0 then position(button,x,colorsY); colorsY=colorsY+34 end
            end
        end
        local scaleY=colorsY
        if not (P.ForeverSkin and P.ForeverSkin.active()) then
            position(ui.colorsTitle,x,colorsY)
            ui.colorsTitle:SetHeight(32); ui.colorsTitle:SetJustifyV("MIDDLE")
            local swatchX=x+math.ceil(ui.colorsTitle:GetUnboundedStringWidth())+8
            for index,preset in ipairs(P.interfaceColors) do
                position(S.interfaceColorChoices[preset.id],swatchX+(index-1)*(swatchHitSize+swatchGap),colorsY+1)
            end
            scaleY=colorsY+34
        end
        arrangeSlider(x,ui.scaleTitle,S.scaleSlider,S.scaleLabel,scaleY,right,math.min(480,math.floor(content*.70)))
        local worldY=arrangeToggle(x,content,ui.minimapRow,scaleY+layout.scaleGap,layout)+layout.sectionGap
        placeBand(ui.worldSightingsTitle,x,worldY,content)
        local bookY=arrangeToggle(x,content,ui.nameplateRow,worldY+layout.titleGap,layout)+layout.sectionGap
        placeBand(ui.bookTitle,x,bookY,content)
        ui.bookTop=bookY
        local guildY=arrangeToggle(x,content,ui.deleteRow,bookY+layout.titleGap,layout)+layout.rowGap
        local guildBottom
        if ui.guildStatusNotice:IsShown() then
            ui.guildStatusNotice:SetWidth(content-28)
            local statusHeight=math.ceil(ui.guildStatusNotice:GetStringHeight())
            guildBottom=guildY+math.max(layout.singleLineHeight or layout.minHeight,statusHeight+8)+2*P.LayoutMetrics.cellPad
            position(ui.guildStatusNotice,x+14,guildY+math.floor((guildBottom-guildY-statusHeight)/2))
        else
            guildBottom=arrangeToggle(x,content,ui.guildBlacklistRow,guildY,compactGeneralRow)
        end
        guildBottom=arrangeToggle(x,content,ui.shareRow,guildBottom+layout.rowGap,layout)
        guildBottom=arrangeToggle(x,content,ui.saveRow,guildBottom+layout.rowGap,layout)
        guildBottom=arrangeToggle(x,content,ui.mailRow,guildBottom+layout.rowGap,layout)
        local muteY=guildBottom+layout.sectionGap
        placeBand(ui.muteTitle,x,muteY,content)
        local y=muteY+layout.titleGap
        for _,row in ipairs(ui.muteRows) do y=arrangeToggle(x,content,row,y,layout)+layout.rowGap end
        ui.version:SetShown(not inPane) -- the pane carries it
        if not inPane then position(ui.version,x,y+4); y=y+24 end
        arrangeScroll(ui.view,ui.content,width,viewHeight,y-layout.rowGap+8)
    end

    -- Note-box insets: 13 px to the text, 7 px above and below; the text narrows only when the bar shows.
    local function arrangeChangelog(ui,x,width,top,height)
        position(ui.edge,x,top); ui.edge:SetSize(width,height)
        local viewHeight=math.max(1,height-14)
        local textWidth=math.max(1,width-26)
        local function flow()
            local y=0
            for _,block in ipairs(ui.blocks) do
                if block.rule then
                    y=y+18; block.rule:SetWidth(textWidth); position(block.rule,0,y); y=y+1+18
                end
                block.heading:SetWidth(textWidth); position(block.heading,0,y)
                y=y+math.ceil(block.heading:GetStringHeight())+8
                for j,section in ipairs(block.sections) do
                    if j>1 then y=y+16 end
                    section.heading:SetWidth(textWidth); position(section.heading,0,y)
                    y=y+math.ceil(section.heading:GetStringHeight())+6
                    for k,item in ipairs(section.items) do
                        if k>1 then y=y+8 end
                        -- Hanging indent: the bullet sits in its own column, so wrapped lines align under the text.
                        item.mark:SetWidth(12); position(item.mark,0,y)
                        item.text:SetWidth(math.max(1,textWidth-14)); position(item.text,14,y)
                        y=y+math.ceil(item.text:GetStringHeight())
                        -- Sub-items: one more indent, no mark of their own.
                        for _,sub in ipairs(item.subs) do
                            y=y+5
                            sub:SetWidth(math.max(1,textWidth-28)); position(sub,28,y)
                            y=y+math.ceil(sub:GetStringHeight())
                        end
                    end
                end
            end
            return y
        end
        local bodyHeight=flow()
        if bodyHeight>viewHeight then textWidth=math.max(1,textWidth-14); bodyHeight=flow() end
        position(ui.view,x+13,top+7)
        arrangeScroll(ui.view,ui.content,math.max(1,width-14),viewHeight,bodyHeight)
    end

    function pane:Arrange(width)
        local x=24
        local paneWidth=S.DetailWidth()
        local column=width-paneWidth
        local content=math.min(column-2*x,640)
        local right=x+content
        syncSide()
        position(title,x,15)
        -- The tabs can be wider than the compact column: every tab gives up the same padding, down to a floor.
        -- Past it the strip takes two lines and the pages start tabRowHeight lower.
        local tabGap,strip=6,-6
        for _,tab in ipairs(tabs) do strip=strip+S.settingsTabs[tab[1]].fullWidth+tabGap end
        local room=column-2*x
        local trim=math.max(0,math.ceil((strip-room)/#tabs))
        local drop,tabX,tabY=0,x,71
        if trim>tabTrimLimit then
            trim=0
            for _,tab in ipairs(tabs) do
                local button=S.settingsTabs[tab[1]]
                if tabX>x and tabX+button.fullWidth>x+room then tabX,tabY,drop=x,tabY+tabRowHeight,tabRowHeight end
                button:SetWidth(button.fullWidth)
                position(button,tabX,tabY)
                tabX=tabX+button.fullWidth+tabGap
            end
        else
            for _,tab in ipairs(tabs) do
                local button=S.settingsTabs[tab[1]]
                button:SetWidth(button.fullWidth-trim)
                position(button,tabX,tabY)
                tabX=tabX+button:GetWidth()+tabGap
            end
        end
        position(tabRule,x,110+drop)

        local groupY,rowY=135+drop,165+drop
        local viewHeight=math.max(1,self:GetHeight()-contentTop-drop-6)
        for _,ui in ipairs({alertsUi,generalUi,transferUi}) do
            ui.view:ClearAllPoints(); ui.view:SetPoint("TOPLEFT",0,-(contentTop+drop))
        end
        local inPane=paneWidth>0
        arrangeAlerts(alertsUi,x,content,right,column,groupY-drop,rowY-drop,viewHeight,inPane)
        arrangeFriends(friendsUi,x,content,groupY,rowY)
        arrangeEncounters(encountersUi,x,content,groupY,rowY)
        arrangeGeneral(generalUi,x,content,right,column,groupY-drop,viewHeight,inPane)
        if transferUi then
            P.SettingsTransfer.Arrange(transferUi,x,math.min(width-2*x,640),width,viewHeight)
        else
            transferNote:SetWidth(math.min(width-2*x,640)); position(transferNote,x,groupY)
        end
        arrangeChangelog(changelogUi,x,math.max(1,width-2*x),groupY,math.max(1,self:GetHeight()-groupY-x))
        if not inPane then return end
        side:ClearAllPoints(); side:SetPoint("TOPRIGHT"); side:SetSize(paneWidth,self:GetHeight()); side:Arrange(paneWidth,self:GetHeight())
        local inner=paneWidth-50
        local y,bottom=sideAlerts.bottom+8,self:GetHeight()-12
        for index,frame in ipairs(alertSamples) do
            local height=frame:SizeForWidth(math.max(1,math.min(B.maxWidth,inner)))
            frame:ClearAllPoints(); frame:SetPoint("TOPLEFT",sideAlerts,"TOPLEFT",25,-y)
            -- Only the examples that fit below the title are shown; the live sample always is.
            if index>1 then frame:SetShown(y+height<=bottom) end
            y=y+height+10
        end
    end
    return pane
end
