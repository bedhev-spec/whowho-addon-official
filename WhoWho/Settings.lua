local P=WhowhoPreview
local C=P.colors
local L=P.L

local defaultRow={padding=8,lineGap=3,minHeight=56}
local generalRow={padding=6,lineGap=3,minHeight=52,singleLineHeight=44,center=true,
    scaleGap=42,titleGap=26,sectionGap=16,rowGap=5}
local compactGeneralRow={padding=3,lineGap=1,minHeight=44,center=true,compact=true,
    scaleGap=34,titleGap=24,sectionGap=10,rowGap=2}

local function position(widget,x,y)
    widget:ClearAllPoints(); widget:SetPoint("TOPLEFT",x,-y)
end

local contentTop=123
local function scrollPage(parent)
    local view=CreateFrame("ScrollFrame",nil,parent)
    view:SetPoint("TOPLEFT",0,-contentTop)
    view:SetClipsChildren(true)
    local content=CreateFrame("Frame",nil,view)
    view:SetScrollChild(content)
    view:SetScript("OnMouseWheel",function(self,delta)
        self:SetVerticalScroll(math.max(0,math.min(self:GetVerticalScrollRange(),self:GetVerticalScroll()-32*delta)))
    end)
    return view,content
end

local function arrangeScroll(view,content,width,viewHeight,bodyHeight)
    content:SetSize(width,bodyHeight)
    view:SetSize(width,viewHeight)
    local limit=math.max(0,bodyHeight-viewHeight)
    view:EnableMouseWheel(limit>0)
    view:SetVerticalScroll(math.min(view:GetVerticalScroll(),limit))
end

local function paintSwatch(button)
    local checked=not not button:GetChecked()
    button.mark:SetShown(checked)
    button.ring:SetShown(checked or button.hovered==true)
    button.ring:SetVertexColor(unpack(checked and C.text or C.muted))
end

-- Achievement fact for a Settings action; the engine is optional and never breaks the handler.
local function report(kind)
    local engine=P.Achievements
    if engine then pcall(function() engine.report({kind=kind,region=P.manual.region}) end) end
end

local swatchHitSize,swatchGap=30,8
local function interfaceSwatch(parent,preset)
    local button=CreateFrame("CheckButton",nil,parent)
    button:SetSize(swatchHitSize,swatchHitSize)
    local circle=CreateFrame("Frame",nil,button)
    circle:SetSize(20,20); circle:SetPoint("CENTER")
    local fill=P.Material(circle,"RoundFill")
    fill:SetVertexColor(unpack(preset.swatch))
    button.ring=P.Material(circle,"RoundEdge",nil,"ARTWORK")
    -- Outside the circle, so a pale swatch cannot swallow the ring.
    button.ring:ClearAllPoints(); button.ring:SetSize(26,26); button.ring:SetPoint("CENTER")
    button.mark=P.Glyph(circle,"online",12,preset.swatchInk)
    button.mark:SetPoint("CENTER")
    button:SetScript("OnClick",function(self)
        local before=P.db.interfaceColor
        P.SetInterfaceColor(preset.id)
        self:SetChecked(true)
        if P.db.interfaceColor~=before then report("palette") end
    end)
    P.BindButtonFeedback(button,paintSwatch)
    P.Tooltip(button,L(preset.label))
    button:HookScript("OnHide",P.HideTooltip)
    P.BindPalette(button,function(self,id)
        self:SetChecked(id==preset.id)
        paintSwatch(self)
    end)
    return button
end

function P.CreateSettings(window,S)
    local pane=CreateFrame("Frame",nil,window)
    P.Paint(pane,C.panel)
    local selected="alerts"
    local tabs={{"alerts","Alerts"},{"friends","Friends"},{"general","General"}}
    local pages={}
    S.settingsTabs={}
    local function label(text,role,color,parent)
        local f=P.Label(parent or pane,L(text),role,color)
        f:SetJustifyH("LEFT")
        return f
    end
    local function slider(parent,enabled)
        local control=CreateFrame("Slider",nil,parent)
        control:SetSize(142,24); control:SetOrientation("HORIZONTAL")
        local track=control:CreateTexture(nil,"BACKGROUND")
        track:SetPoint("LEFT",0,0); track:SetPoint("RIGHT",0,0); track:SetHeight(3)
        P.SetPaletteFill(track,enabled and C.controlTrack or C.line)
        control:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
        local thumb=control:GetThumbTexture(); thumb:SetSize(10,16); P.SetPaletteTint(thumb,enabled and C.teal or C.disabled)
        if not enabled then control:Disable() end
        return control
    end

    pane.header=P.PageHeader(pane,66)
    local title=label("Settings","page")
    pane.title=title
    title:SetHeight(36); title:SetJustifyV("MIDDLE")
    local tabRule=pane:CreateTexture(nil,"BORDER")
    tabRule:SetHeight(1); tabRule:SetColorTexture(unpack(C.line))
    local function selectPage(key)
        selected=key
        for _,tab in ipairs(tabs) do
            local id=tab[1]
            local button=S.settingsTabs[id]
            button.selected=id==selected
            button.label:SetTextColor(unpack(button.selected and C.teal or C.body))
            P.ResetButtonFeedback(button)
            pages[id]:SetShown(button.selected)
        end
        if key=="general" and pane.RefreshGuildAvailability then pane:RefreshGuildAvailability() end
        if key=="alerts" and pane.RefreshAlerts then pane:RefreshAlerts() end
    end
    for _,tab in ipairs(tabs) do
        local key,caption=unpack(tab)
        local page=CreateFrame("Frame",nil,pane)
        page:SetAllPoints(pane)
        pages[key]=page
        S.settingsTabs[key]=P.TextTab(pane,L(caption),40,function()
            if selected==key then return end
            pane:CancelScale()
            P.ClearTooltip()
            selectPage(key)
        end)
    end
    selectPage(selected)

    local B=P.BlacklistBanner
    local function syncBannerButton()
        S.testBannerButton.label:SetText(L(B.testShown() and "Hide test banner" or "Test banner"))
    end

    local function toggleRow(parent,caption,description,unavailable,get,set,available,onChanged)
        local control=CreateFrame("CheckButton",nil,parent)
        local edge=P.Paint(control,C.line)
        local surface=control:CreateTexture(nil,"BACKGROUND",nil,1)
        surface:SetPoint("TOPLEFT",edge,"TOPLEFT",1,-1)
        surface:SetPoint("BOTTOMRIGHT",edge,"BOTTOMRIGHT",-1,1)
        P.SetPaletteFill(surface,C.raised)
        control:SetScript("OnEnter",function(self)
            if self:IsEnabled() then P.SetPaletteFill(surface,C.hover) end
        end)
        local function clearHover() P.SetPaletteFill(surface,C.raised) end
        control:SetScript("OnLeave",clearHover)
        control:SetScript("OnHide",clearHover)
        local heading=label(caption,"body",C.text,control)
        local help=label("","small",C.muted,control)
        local checkBox=CreateFrame("Frame",nil,control)
        checkBox:SetSize(20,20)
        P.Paint(checkBox,C.controlTrack)
        local inset=checkBox:CreateTexture(nil,"BACKGROUND",nil,1)
        inset:SetPoint("TOPLEFT",1,-1); inset:SetPoint("BOTTOMRIGHT",-1,1); P.SetPaletteFill(inset,C.panel)
        local mark=P.Glyph(checkBox,"online",16,C.teal); mark:SetPoint("CENTER")
        control.state=label("Off","body",C.body,control); control.state:SetPoint("RIGHT",-14,0)
        local offWidth=control.state:GetUnboundedStringWidth()
        control.state:SetText(L("On"))
        local stateWidth=math.max(22,math.ceil(math.max(offWidth,control.state:GetUnboundedStringWidth())))
        local function sync(canToggle)
            canToggle=canToggle==true
            local on=get()
            control:SetChecked(canToggle and on)
            checkBox:SetShown(canToggle)
            mark:SetShown(canToggle and on)
            control.state:SetShown(canToggle)
            control.state:SetText(L(on and "On" or "Off"))
            P.SetPaletteText(control.state,on and C.teal or C.body)
            local detail
            if canToggle then detail=description else detail=unavailable end
            help:SetText(detail and L(detail) or "")
            help:SetShown(detail~=nil)
        end
        control:SetScript("OnClick",function()
            local before=get()
            local changed=set(not before)
            sync(changed)
            pane:Arrange(pane:GetWidth())
            local after=get()
            if changed and before~=after and onChanged then onChanged(after) end
        end)
        control:SetEnabled(available)
        sync(available)
        return {control=control,heading=heading,help=help,checkBox=checkBox,stateWidth=stateWidth}
    end

    local function arrangeSlider(x,caption,control,percent,y,limit,maxWidth)
        local gap,percentWidth=8,40
        local sliderX=x+math.ceil(caption:GetUnboundedStringWidth())+gap
        local sliderWidth=math.max(1,math.min(maxWidth or 240,limit-sliderX-percentWidth-gap))
        position(caption,x,y)
        caption:SetHeight(32); caption:SetJustifyV("MIDDLE")
        position(control,sliderX,y+4); control:SetWidth(sliderWidth)
        position(percent,sliderX+sliderWidth+gap,y)
        percent:SetHeight(32); percent:SetJustifyV("MIDDLE")
        percent:SetWidth(percentWidth); percent:SetJustifyH("RIGHT")
        return sliderX+sliderWidth+gap+percentWidth
    end

    local function arrangeToggle(x,content,row,y,layout)
        layout=layout or defaultRow
        local showState=not layout.compact or content>=450
        local textWidth=content-(showState and 74+row.stateWidth or 54)
        row.checkBox:ClearAllPoints()
        row.checkBox:SetPoint("RIGHT",showState and -26-row.stateWidth or -14,0)
        row.control.state:SetShown(row.checkBox:IsShown() and showState)
        row.heading:SetWidth(textWidth); row.heading:SetWordWrap(true)
        row.help:SetWidth(textWidth); row.help:SetWordWrap(true)
        local headingHeight=math.ceil(row.heading:GetStringHeight())
        local hasHelp=row.help:IsShown()
        local helpOffset=headingHeight+layout.lineGap
        local textHeight=hasHelp and helpOffset+math.ceil(row.help:GetStringHeight()) or headingHeight
        local minHeight=hasHelp and layout.minHeight or layout.singleLineHeight or layout.minHeight
        local height=math.max(minHeight,textHeight+2*layout.padding)
        local headingY=(layout.center or not hasHelp) and math.floor((height-textHeight)/2) or layout.padding
        position(row.control,x,y); row.control:SetSize(content,height)
        position(row.heading,14,headingY)
        position(row.help,14,headingY+helpOffset)
        return y+height
    end

    -- Volume slider with its % label (control.percent) for one sound channel.
    local function soundSlider(parent,channel,available)
        local control=slider(parent,available)
        control:SetMinMaxValues(0,100)
        control:SetValueStep(1); control:SetObeyStepOnDrag(true)
        control:SetValue(channel.volume())
        control.percent=label(channel.volume().."%","body",C.body,parent)
        control:SetScript("OnValueChanged",function(_,value)
            control.percent:SetText(channel.setVolume(value).."%")
        end)
        return control
    end

    -- Test sound button with the play mark; earns the testSound fact only when the sound played.
    local function testSoundButton(parent,channel,available)
        local button=P.Button(parent,L("Test sound"),108,32,function()
            if channel.preview() then report("testSound") end
        end,"action")
        local playMark=button:CreateTexture(nil,"ARTWORK")
        playMark:SetSize(12,12); playMark:SetTexture(P.media.."LedgerPlay.tga","CLAMP","CLAMP","LINEAR")
        playMark:SetVertexColor(unpack(available and C.body or C.disabled))
        button.label:ClearAllPoints()
        button.label:SetPoint("CENTER",8,0)
        playMark:SetPoint("RIGHT",button.label,"LEFT",-6,0)
        button.label:SetTextColor(unpack(available and C.body or C.disabled))
        button:SetWidth(math.max(108,math.ceil(button.label:GetUnboundedStringWidth())+16))
        P.SetEnabled(button,available)
        return button
    end

    local function buildAlerts()
        local A=P.manual
        local view,content=scrollPage(pages.alerts)
        local ui={view=view,content=content}
        ui.preview=CreateFrame("Frame",nil,content)
        P.Paint(ui.preview,C.raised)
        ui.previewTitle=label("Alert preview","section",nil,ui.preview)
        ui.sample=B.createPreview(ui.preview)
        ui.bannerTitle=label("Blacklist banner","section",nil,content)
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
        ui.audioTitle=label("Sound","section",nil,content)
        ui.volume=label("Volume","body",C.body,content)
        local tooltip=A.playerTooltip
        ui.tooltipTitle=label("Mouseover tooltip","section",nil,content)
        ui.tooltipRow=toggleRow(content,"Show Friend and Blacklisted labels","Adds a colored membership line to the player tooltip.",
            "Membership labels are unavailable.",tooltip.enabled,tooltip.setEnabled,tooltip.available())
        S.tooltipMembership=ui.tooltipRow.control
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
        ui.unlockTitle=label("Achievement sound","section",nil,content)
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
        ui.title=label("Update Friends automatically","section",nil,pages.friends)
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
        ui.windowTitle=label("Window","section",nil,general)
        ui.scaleTitle=label("Window scale","body",C.body,general)
        S.scaleSlider=slider(general,true); S.scaleLabel=label("","body",C.body,general)
        S.scaleSlider:SetMinMaxValues(P.ScaleLimits()); S.scaleSlider:SetValueStep(.05); S.scaleSlider:SetObeyStepOnDrag(true)
        local control=S.scaleSlider
        local dragging,released,syncing,cancelled=false,false,false,false
        local function display(value)
            S.scaleLabel:SetText(string.format("%d%%",math.floor(value*100+.5)))
        end
        function pane:SyncScale(value)
            dragging=false; released=false; control:SetScript("OnUpdate",nil)
            syncing=true
            control:SetMinMaxValues(P.ScaleLimits())
            if control:GetValue()~=value then control:SetValue(value) end
            syncing=false
            display(value)
        end
        function pane:CancelScale()
            if dragging then cancelled=true; self:SyncScale(P.db.scale) end
        end
        local function finishGesture()
            if dragging then
                dragging=false; released=false; control:SetScript("OnUpdate",nil)
                P.SetScale(control:GetValue())
            end
        end
        local function afterPointerEvents()
            -- Release can occur outside the track. Read the slider after native
            -- mouse-up/value callbacks have finished, with its parent still stable.
            if released or not IsMouseButtonDown("LeftButton") then finishGesture() end
        end
        local function beginGesture()
            cancelled=false
            if not dragging then dragging=true; control:SetScript("OnUpdate",afterPointerEvents) end
        end
        pane:SyncScale(P.db.scale)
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
            if cancelled and not self:IsVisible() then pane:SyncScale(P.db.scale); return end
            -- A native track click may change the value before OnMouseDown.
            if IsMouseButtonDown("LeftButton") and (self:IsMouseOver() or self:IsDraggingThumb()) then beginGesture() end
            if dragging then display(value) else P.SetScale(value) end
        end)
        pane:SetScript("OnHide",function(self) self:CancelScale() end)
        pane:SetScript("OnShow",function()
            cancelled=false
            syncBannerButton()
            if pane.RefreshGuildAvailability then pane:RefreshGuildAvailability() end
            if pane.RefreshAlerts then pane:RefreshAlerts() end
        end)
        ui.colorTitle=label("Interface color","section",nil,general)
        S.interfaceColorChoices={}
        for _,preset in ipairs(P.interfaceColors) do
            S.interfaceColorChoices[preset.id]=interfaceSwatch(general,preset)
        end
        ui.worldSightingsTitle=label("World sightings","section",nil,general)
        ui.nameplateRow=toggleRow(general,"Use visible player nameplates",
            "Updates Friends and can trigger Blacklist alerts for either faction.",
            "Nameplates unavailable.",A.automaticNameplatesEnabled,A.setAutomaticNameplates,
            storeReady and A.nameplateCheck.available())
        S.automaticNameplates=ui.nameplateRow.control
        ui.bookTitle=label("Address book","section",nil,general)
        local guildBlacklistRow=toggleRow(general,"Add to Guild Blacklist by default",
            "Name, class, reasons and note.",nil,
            function() return P.db.guildBlacklistDefaultWithNote==true end,
            function(value) P.db.guildBlacklistDefaultWithNote=value; return true end,true)
        ui.guildBlacklistRow=guildBlacklistRow
        S.guildBlacklistDefault=guildBlacklistRow.control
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
        ui.muteTitle=label("Mute Chat","section",nil,general)
        local mute=A.chatMute
        local muteDescription=mute.baselineComplete()
            and "Whispers, Say and Yell. Individual choices take priority."
            or "Some chat types unavailable. Individual choices take priority."
        local muteRow=toggleRow(general,"Mute Blacklist chat by default",
            muteDescription,
            "Chat muting is unavailable.",mute.defaultEnabled,mute.setDefault,mute.available(),S.Refresh)
        S.muteBlacklistWhispers=muteRow.control
        local partyRaidRow=toggleRow(general,"Include Party and Raid",
            "Includes messages from group leaders.","Party and Raid unavailable.",
            mute.partyRaidEnabled,mute.setPartyRaid,mute.partyRaidAvailable())
        S.muteBlacklistPartyRaid=partyRaidRow.control
        local channelDescription=mute.tradeSupported()
            and "Built-in channels only, for muted players."
            or "Built-in General only. Trade is unavailable."
        local cityTradeRow=toggleRow(general,"Include General and Trade",channelDescription,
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
        ui.deleteRow=toggleRow(general,"Skip delete confirmation","Applies to Friends and Personal Blacklist.",
            "Deleting is unavailable.",function() return P.db.skipDeleteConfirmation end,
            function(value) P.db.skipDeleteConfirmation=value; return true end,storeReady)
        S.skipDeleteConfirmation=ui.deleteRow.control
        ui.saveRow=toggleRow(general,"Save reminder",nil,nil,function() return P.db.saveReminder~=false end,
            function(value) P.db.saveReminder=value; pcall(function() P.SaveReminder.refresh() end); return true end,true)
        S.saveReminder=ui.saveRow.control
        P.Tooltip(ui.deleteRow.control,L("Guild Blacklist deletion is always confirmed."))
        ui.deleteRow.control:HookScript("OnHide",P.HideTooltip)
        return ui
    end

    local alertsUi,friendsUi,generalUi=buildAlerts(),buildFriends(),buildGeneral()

    -- Re-reads the sample name, then re-sizes through the usual layout.
    function pane:RefreshAlerts()
        B.refreshPreview(alertsUi.sample)
        if self:GetWidth()>0 then self:Arrange(self:GetWidth()) end
    end

    local function arrangeAlerts(ui,x,content,right,width,groupY,rowY,viewHeight)
        local splitPreview=width>=780
        if splitPreview then content=math.min(content,math.floor(width*.49)); right=x+content end
        local alertStart=groupY-contentTop
        position(ui.tooltipTitle,x,alertStart)
        local bannerY=arrangeToggle(x,content,ui.tooltipRow,rowY-contentTop)+24
        position(ui.bannerTitle,x,bannerY)
        local bannerButtonX=right-S.testBannerButton:GetWidth()
        local helpY=bannerY+math.ceil(ui.bannerTitle:GetStringHeight())+10
        local stacked=bannerButtonX-x-16<220
        ui.bannerHelp:SetWidth(stacked and content or bannerButtonX-x-16)
        local helpHeight=math.ceil(ui.bannerHelp:GetStringHeight())
        ui.bannerHelp:SetHeight(helpHeight)
        local buttonHeight=S.testBannerButton:GetHeight()
        position(ui.bannerHelp,x,helpY)
        local textBottom=helpY+helpHeight
        local bannerButtonY=stacked and textBottom+8 or (bannerY+textBottom-buttonHeight)/2
        position(S.testBannerButton,bannerButtonX,bannerButtonY)
        local opacityY=math.max(textBottom,bannerButtonY+buttonHeight)+8
        arrangeSlider(x,ui.opacityTitle,S.bannerOpacitySlider,S.bannerOpacityLabel,opacityY,right)
        local audioY=opacityY+46
        position(ui.audioTitle,x,audioY)
        local volumeY=arrangeToggle(x,content,ui.audioRow,audioY+30)+8
        local buttonX=right-S.testSoundButton:GetWidth()
        local volumeEnd=arrangeSlider(x,ui.volume,S.volumeSlider,S.volumeLabel,volumeY,buttonX-8)
        position(S.testSoundButton,volumeEnd+8,volumeY)
        local unlockY=volumeY+34+24
        position(ui.unlockTitle,x,unlockY)
        local unlockVolumeY=arrangeToggle(x,content,ui.unlockRow,unlockY+30)+8
        local unlockButtonX=right-S.achievementTestSoundButton:GetWidth()
        local unlockEnd=arrangeSlider(x,ui.unlockVolume,S.achievementVolumeSlider,S.achievementVolumeLabel,unlockVolumeY,unlockButtonX-8)
        position(S.achievementTestSoundButton,unlockEnd+8,unlockVolumeY)
        local audioBottom=unlockVolumeY+34

        local previewX=splitPreview and right+20 or x
        local previewY=splitPreview and alertStart or audioBottom+10
        local previewWidth=math.max(1,splitPreview and width-previewX-x or content)
        position(ui.preview,previewX,previewY)
        position(ui.previewTitle,12,8)
        ui.previewTitle:SetWidth(math.max(1,previewWidth-24))
        local sampleHeight=ui.sample:SizeForWidth(math.max(1,math.min(B.maxWidth,previewWidth-24)))
        local titleBottom=8+math.ceil(ui.previewTitle:GetStringHeight())
        local previewHeight=math.max(splitPreview and 230 or 126,titleBottom+10+sampleHeight+12)
        ui.preview:SetSize(previewWidth,previewHeight)
        local sampleTop=titleBottom+math.floor((previewHeight-titleBottom-sampleHeight)/2)
        ui.sample:ClearAllPoints(); ui.sample:SetPoint("TOP",ui.preview,"TOP",0,-sampleTop)
        arrangeScroll(ui.view,ui.content,width,viewHeight,math.max(audioBottom,previewY+previewHeight)+6)
    end

    local function arrangeFriends(ui,x,content,groupY,rowY)
        position(ui.title,x,groupY)
        local y=rowY
        for _,row in ipairs(ui.rows) do y=arrangeToggle(x,content,row,y)+4 end
    end

    local function arrangeGeneral(ui,x,content,right,width,groupY,rowY,viewHeight)
        local windowY,scaleY=groupY-contentTop,rowY-contentTop
        local layout=generalRow
        if content<450 then
            windowY,scaleY=windowY-8,scaleY-8
            layout=compactGeneralRow
        end
        local colorY=scaleY+layout.scaleGap
        position(ui.colorTitle,x,colorY)
        local swatchY=colorY+layout.titleGap
        for index,preset in ipairs(P.interfaceColors) do
            local swatch=S.interfaceColorChoices[preset.id]
            position(swatch,x+(index-1)*(swatchHitSize+swatchGap),swatchY)
        end
        local worldY=swatchY+swatchHitSize+layout.sectionGap
        position(ui.worldSightingsTitle,x,worldY)
        local bookY=arrangeToggle(x,content,ui.nameplateRow,worldY+layout.titleGap,layout)+layout.sectionGap
        position(ui.bookTitle,x,bookY)
        local guildY=arrangeToggle(x,content,ui.deleteRow,bookY+layout.titleGap,layout)+layout.rowGap
        local guildBottom
        if ui.guildStatusNotice:IsShown() then
            ui.guildStatusNotice:SetWidth(content-28)
            local statusHeight=math.ceil(ui.guildStatusNotice:GetStringHeight())
            guildBottom=guildY+math.max(layout.singleLineHeight or layout.minHeight,statusHeight+8)
            position(ui.guildStatusNotice,x+14,guildY+math.floor((guildBottom-guildY-statusHeight)/2))
        else
            guildBottom=arrangeToggle(x,content,ui.guildBlacklistRow,guildY,compactGeneralRow)
        end
        guildBottom=arrangeToggle(x,content,ui.saveRow,guildBottom+layout.rowGap,layout)
        local muteY=guildBottom+layout.sectionGap
        position(ui.muteTitle,x,muteY)
        local y=muteY+layout.titleGap
        for _,row in ipairs(ui.muteRows) do y=arrangeToggle(x,content,row,y,layout)+layout.rowGap end
        position(ui.version,x,y+4); y=y+24
        position(ui.windowTitle,x,windowY)
        arrangeSlider(x,ui.scaleTitle,S.scaleSlider,S.scaleLabel,scaleY,right,math.min(480,math.floor(content*.70)))
        arrangeScroll(ui.view,ui.content,width,viewHeight,y-layout.rowGap+8)
    end

    function pane:Arrange(width)
        local x=24
        local content=math.min(width-2*x,640)
        local right=x+content
        position(title,x,15)
        local tabX=x
        for _,tab in ipairs(tabs) do
            local button=S.settingsTabs[tab[1]]
            position(button,tabX,71)
            tabX=tabX+button:GetWidth()+6
        end
        position(tabRule,x,110); tabRule:SetWidth(width-2*x)

        local groupY,rowY=135,165
        local viewHeight=math.max(1,self:GetHeight()-contentTop-6)
        arrangeAlerts(alertsUi,x,content,right,width,groupY,rowY,viewHeight)
        arrangeFriends(friendsUi,x,content,groupY,rowY)
        arrangeGeneral(generalUi,x,content,right,width,groupY,rowY,viewHeight)
    end
    return pane
end
