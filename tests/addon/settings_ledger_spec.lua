-- Settings Ledger controls: bronze checkboxes, flat Alerts buttons, page scrollbar. Simulated, not client-verified.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local function setup(saved)
    local p,s=H.fresh(root,saved,nil,{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho")
    p.Toggle()
    local S=p.Shell
    S.window:Show(); S.nav.settings:Click()
    return p,s,S
end
local TOGGLES={"tooltipMembership","liveSoundToggle","achievementSoundToggle","automaticTarget","automaticMouseover",
    "relogRefresh","automaticNameplates","guildBlacklistDefault","muteBlacklistWhispers","muteBlacklistPartyRaid",
    "muteBlacklistCityTrade","muteBlacklistGuild","skipDeleteConfirmation"}

do
    local p,_,S=setup()
    for _,key in ipairs(TOGGLES) do
        local row=S[key]
        check(row and row.box and row.box:GetWidth()==17 and not row.state,key.." is a P.Choice check with no On/Off label")
        check(row.box.fill and row.box.edge and row.mark and row.mark:GetParent()==row.box,key.." uses the shared bronze box")
    end
    local row=S.skipDeleteConfirmation
    S.settingsTabs.general:Click()
    check(not row.selected and not row.mark:IsShown(),"an off setting shows an empty box")
    local same=function(a,b) for i=1,3 do if math.abs(a[i]-b[i])>1e-6 then return false end end return true end
    check(same(row.box.fill.vertexColor,p.colors.noteInset),"off box is not bronze")
    row:Click()
    check(row.selected and row.mark:IsShown() and same(row.box.fill.vertexColor,p.colors.copper) and same(row.box.edge.vertexColor,p.colors.copperEdge),
        "clicking the row fills the box bronze")
    check(p.db.skipDeleteConfirmation==true and row:GetChecked(),"clicking the row saves the value")
    -- The box has no click target of its own; a click on it reaches the row.
    row.box:EnableMouse(false)
    row:Click()
    check(not row.selected and p.db.skipDeleteConfirmation==false and not row.mark:IsShown(),"clicking again clears it and saves")
end

do
    local _,_,S=setup()
    S.settingsTabs.general:Click()
    local parities={}
    local function sweep(tag)
        for _,width in ipairs({560,700,900,1400}) do
            S.settings:SetSize(width,700); S.settings:Arrange(width)
            for _,key in ipairs(TOGGLES) do
                local row=S[key]
                local h=row:GetHeight()
                local point={row.box:GetPoint(#row.box.points)}
                local y=point[5]
                check(point[1]=="TOPRIGHT" and y==math.floor(y) and y==-math.floor((h-17)/2),key.." box y is a whole pixel at width "..width..tag)
                parities[h%2]=true
            end
        end
    end
    sweep("")
    -- Tall wrapped captions give rows of odd height.
    for _,key in ipairs(TOGGLES) do S[key].label.GetStringHeight=function() return 61 end end
    sweep(" (tall captions)")
    check(parities[0] and parities[1],"rows of odd and even height were both checked")
end

do
    -- An unavailable setting stays disabled, shows its help and hides the box.
    local _,_,S=setup()
    S.settingsTabs.general:Click()
    local row=S.muteBlacklistGuild
    check(row:IsEnabled()==row.box:IsShown() and not row.selected,"box shows exactly when the row is available")
end

do
    local p,_,S=setup()
    S.settingsTabs.alerts:Click()
    for _,button in ipairs({S.testBannerButton,S.testSoundButton,S.achievementTestSoundButton}) do
        check(button.rounded=="quiet" and button.flatFill and button.flatEdge and not button.skin:IsShown(),"Alerts button uses the flat secondary skin")
        check(button:GetHeight()==32 and button:GetWidth()>=button.label:GetUnboundedStringWidth()+32,"Alerts button is sized to its label")
    end
    check(S.testSoundButton:GetWidth()==math.ceil(S.testSoundButton.label:GetUnboundedStringWidth())+32,"Test sound has no fixed minimum width")
end

local function scrollView(s,page)
    for _,node in ipairs(s.nodes) do
        if node.kind=="ScrollFrame" and node.scrollbar and node:GetParent()==page then return node end
    end
end

do
    local _,s,S=setup()
    for _,tab in ipairs({"alerts","general"}) do
        S.settingsTabs[tab]:Click()
        local page=S.settings.pages and S.settings.pages[tab]
        local view
        for _,node in ipairs(s.nodes) do
            if node.kind=="ScrollFrame" and node.scrollbar and node:IsVisible() then view=node end
        end
        check(view,tab.." page has a scroll view with a scrollbar")
        local bar=view.scrollbar
        S.settings:SetSize(900,3000); S.settings:Arrange(900)
        check(not bar:IsShown(),tab.." scrollbar is hidden when the page fits")
        S.settings:SetSize(900,300); S.settings:Arrange(900)
        local limit=view:GetVerticalScrollRange()
        check(limit>0 and bar:IsShown(),tab.." scrollbar shows on overflow")
        local thumb=bar:GetThumbTexture()
        check(bar:GetWidth()==12 and thumb:GetWidth()==6 and thumb:GetHeight()>=12 and thumb:GetHeight()<view:GetHeight() and bar:GetValue()==0,
            tab.." scrollbar is a thin thumb sized to the visible share")
        view.scripts.OnMouseWheel(view,-1)
        check(view:GetVerticalScroll()==32 and bar:GetValue()==32,tab.." wheel moves the bar with the page")
        bar:SetValue(10)
        check(view:GetVerticalScroll()==10,tab.." dragging the bar scrolls the page")
        S.settings:SetSize(900,3000); S.settings:Arrange(900)
        check(not bar:IsShown() and view:GetVerticalScroll()==0,tab.." scrollbar hides again and the page returns to the top")
    end
end

do
    local p,_,S=setup({skipDeleteConfirmation=true,tooltipMembership=false})
    S.settingsTabs.general:Click()
    check(S.skipDeleteConfirmation.selected and S.skipDeleteConfirmation:GetChecked() and not S.tooltipMembership.selected,"existing saves load into the checkboxes")
    check(p.db.skipDeleteConfirmation==true,"saved value is kept")
end
check(H.forbiddenCalls==0,"no forbidden native call")

print(("RESULT settings-ledger %d passed"):format(count))
