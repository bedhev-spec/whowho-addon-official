-- Clear list confirmation of the Group pane: built on first use, it clears the saved groups of the region it was opened for.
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
    local heading=P.Label(dialog,L("Clear the Group list?"),"record",C.text)
    P.FontSize(heading,16)
    heading:SetPoint("TOP",0,-19); heading:SetSize(336,24); heading:SetJustifyH("CENTER"); heading:SetWordWrap(true)
    P.Rule(dialog,24,54,24)
    local message=P.Label(dialog,L("All groups and players are removed. Your Friends’ rows stay."),"body",C.text)
    message:SetPoint("TOP",0,-62); message:SetWidth(336); message:SetJustifyH("CENTER"); message:SetJustifyV("MIDDLE")
    message:SetWordWrap(true); message:SetNonSpaceWrap(true)
    message:SetHeight(0)
    local bodyHeight=math.max(48,math.ceil(message:GetStringHeight()))
    message:SetHeight(bodyHeight)
    dialog:SetHeight(132+bodyHeight)
    local cancel=P.Button(dialog,L("Cancel"),100,34,function() dialog:Hide() end)
    cancel:SetPoint("BOTTOM",-56,24)
    local confirm=P.Button(dialog,L("Clear list"),100,34,function()
        local target=dialog.target
        dialog:Hide()
        local s,region=P.GroupStore.active,A.region
        if target and s==target.store and region==target.region and s.clear(region) then
            P.Signals.emit("groupsChanged")
        end
    end,"Destructive")
    confirm:SetPoint("BOTTOM",56,24)
    P.RoundButton(confirm,true); P.RoundButton(cancel)
    P.ButtonIcon(confirm,"trash",16); P.FitButton(confirm)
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

-- Asks to clear the current store and region; confirming checks that both are still the same.
function Clear.Open(parent)
    local box=confirmation(parent)
    box.target={store=P.GroupStore.active,region=A.region}
    box:Show(); box:Raise()
end
