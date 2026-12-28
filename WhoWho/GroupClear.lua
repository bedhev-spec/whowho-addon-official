-- Clear list confirmation of the group panes: built on first use, it clears the PvE or the PvP list of the region it was opened for.
local P=WhowhoPreview
local L=P.L
local A=P.manual
local C=P.colors
local Clear={}
P.GroupClear=Clear

local dialog
local function confirmation(parent)
    if dialog then return dialog end
    local S=P.Shell -- needs the shell's scrim
    dialog=P.CreateDialog(parent,"WhowhoGroupClearDialog",S.scrim)
    dialog:SetSize(384,180)
    local heading=P.Label(dialog,"","record",C.text)
    dialog.heading=heading
    P.FontSize(heading,16)
    heading:SetPoint("TOP",0,-19); heading:SetSize(336,24); heading:SetJustifyH("CENTER"); heading:SetWordWrap(true)
    P.Rule(dialog,24,54,24)
    local message=P.Label(dialog,"","body",C.text)
    dialog.message=message
    message:SetPoint("TOP",0,-62); message:SetWidth(336); message:SetJustifyH("CENTER"); message:SetJustifyV("MIDDLE")
    message:SetWordWrap(true); message:SetNonSpaceWrap(true)
    local cancel=P.Button(dialog,L("Cancel"),100,34,function() dialog:Hide() end)
    local confirm=P.Button(dialog,L("Clear list"),100,34,function()
        local target=dialog.target
        dialog:Hide()
        local s,region=P.GroupStore.active,A.region
        -- The list is picked by mode: a PvP confirm never falls back to the PvE clear.
        local pvp=target and target.mode=="pvp"
        local api=s and (pvp and s.pvp or not pvp and s)
        if api and target and s==target.store and region==target.region and api.clear(region) then
            P.Signals.emit("groupsChanged")
            P.Signals.emit("userDataChanged") -- a Clear is a user edit: it starts the save reminder
        end
    end,"Destructive")
    P.RoundButton(confirm,true); P.RoundButton(cancel)
    P.ButtonIcon(confirm,"trash",16); P.FitButton(confirm)
    dialog.confirm,dialog.cancel=confirm,cancel
    dialog:SetScript("OnShow",function() P.ClearTooltip(); S.filterMenu:Hide(); S.scrim:Show() end)
    dialog:SetScript("OnHide",function()
        dialog.target=nil
        if not S.editor or not S.editor.IsShown() then S.scrim:Hide() end
    end)
    -- A click outside, or hiding the window, closes it as the delete dialog does.
    S.scrim:HookScript("OnMouseDown",function() dialog:Hide() end)
    parent:HookScript("OnHide",function() dialog:Hide() end)
    return dialog
end

-- Asks to clear the current store and region (mode "pvp": the PvP list only); confirming checks that both are still the same.
function Clear.Open(parent,mode)
    local box=confirmation(parent)
    local pvp=mode=="pvp"
    box.heading:SetText(L(pvp and "Clear the PvP group list?" or "Clear the PvE group list?"))
    box.message:SetText(L(pvp and "All PvP groups are removed. Your PvE groups and players stay."
        or "All PvE groups and their players are removed. Your Friends’ rows and PvP groups stay."))
    box.message:SetHeight(0)
    local bodyHeight=math.max(48,math.ceil(box.message:GetStringHeight()))
    box.message:SetHeight(bodyHeight)
    box:SetHeight(132+bodyHeight)
    -- As in the delete dialog: 12 px between the buttons, the pair centred. On every open, as the caption sets the width.
    box.cancel:ClearAllPoints(); box.cancel:SetPoint("BOTTOM",-(box.confirm:GetWidth()+12)/2,24)
    box.confirm:ClearAllPoints(); box.confirm:SetPoint("BOTTOM",(box.cancel:GetWidth()+12)/2,24)
    box.target={store=P.GroupStore.active,region=A.region,mode=mode}
    box:Show(); box:Raise()
end
