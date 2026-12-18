-- Friends refresh button and batch status line. Shell state is read through P.Shell at call time.
local P = WhowhoPreview
local B = {}
P.BatchRefreshControls = B
local L,C=P.L,P.colors
local placeLabel=P.PlaceLabel
-- shownBatch: message on refreshStatus now. supersededBatch: message a newer footer text replaced; it stays hidden until the batch message changes.
local shownBatch,supersededBatch
-- A newer footer text hides the batch message until the batch message changes.
function B.Supersede()
    if shownBatch then supersededBatch,shownBatch=shownBatch,nil; P.Shell.refreshStatus:Hide() end
end
-- S.Create passes Shell locals; friendsChangedWhileHidden is a function because Shell reassigns the flag.
function B.Create(w,list,rosterPointerBlocked,watchMidnight,friendsChangedWhileHidden)
    local S=P.Shell
    local help="Checks your group, guild, and Recent Allies. Check status can also try Who for an eligible Friend."
    do
        local batch=P.manual.batchRefresh
        S.refreshStatus=placeLabel(w,"",24,31-P.LayoutMetrics.windowHeight,"meta",C.muted)
        S.refreshStatus:SetWordWrap(false)
        -- Icon-only: the name, help and countdown live in the tooltip.
        S.refreshButton=P.Button(list,"",32,32,function(button)
            if S.section~="friend" or not button:IsVisible() or rosterPointerBlocked() then return end
            supersededBatch=nil
            batch.run()
            S.Refresh()
        end)
        S.refreshNow=S.refreshButton
        local function tip()
            local busy,seconds=batch.state()
            local line=busy and L("Refreshing…") or seconds==nil and L("Refresh is unavailable right now.")
                or seconds>0 and L("Ready in %d s",seconds)
            return L("Refresh rosters").."\n"..L(help)..(line and "\n"..line or "")
        end
        P.Tooltip(S.refreshButton,tip)
        local elapsed=0
        -- A throw in UpdateBatchRefresh leaves this script armed and repeats every 0.25 s: it backs off.
        local refreshButtonState=P.Signals.guard(function() S.UpdateBatchRefresh() end)
        local function tick(_,delta)
            elapsed=elapsed+delta
            if elapsed>=0.25 then
                elapsed=0
                refreshButtonState()
            end
        end
        function S.UpdateBatchRefresh()
            local button=S.refreshButton
            button:SetShown(S.section=="friend")
            if not button:IsVisible() then
                button:SetScript("OnUpdate",nil)
                elapsed=0
                S.refreshStatus:Hide(); shownBatch=nil
                S.footer:Show()
                return
            end
            local busy,seconds,message,issue=batch.state()
            local cooling=seconds and seconds>0
            if GameTooltip:GetOwner()==button and GameTooltip:IsShown() then P.ShowTooltip(button,tip()) end
            local enabled=seconds~=nil and not busy and not cooling
            if button:IsEnabled()~=enabled then P.SetEnabled(button,enabled) end
            button:SetScript("OnUpdate",cooling and tick or nil)
            local status=L(message or "")
            if S.refreshStatus:GetText()~=status then S.refreshStatus:SetText(status) end
            P.SetPaletteText(S.refreshStatus,issue and C.warning or C.muted)
            if message~=supersededBatch then supersededBatch=nil end
            local show=message~=nil and supersededBatch==nil
            shownBatch=show and message or nil
            S.refreshStatus:SetShown(show)
            S.footer:SetShown(not show)
        end
        w:HookScript("OnShow",S.UpdateBatchRefresh)
        w:HookScript("OnShow",function()
            local needsVisibleLayout=S.facetLayoutHidden and S.list:IsVisible()
                and (S.section=="friend" or S.section=="blacklist")
            if needsVisibleLayout then S.facetLayoutDirty=true end
            if needsVisibleLayout or friendsChangedWhileHidden() then S.Refresh() end
        end)
        w:HookScript("OnHide",S.UpdateBatchRefresh)
        watchMidnight(w)
    end
    S.refreshButton.iconOnly=true; S.refreshButton.label:Hide()
    P.ButtonIcon(S.refreshButton,"refreshAll",22)
end
