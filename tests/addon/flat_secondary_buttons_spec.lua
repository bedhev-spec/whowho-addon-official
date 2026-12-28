-- Clear search, Clear filters, Back and Return to results use the flat secondary skin, 32 px, sized from the label.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

for _,language in ipairs({"enUS","frFR","deDE"}) do
    for _,viewport in ipairs({{1284,800},{496,800}}) do
        local p,s=H.fresh(root,{language=language},viewport,{region=3,time=100})
        s:event("ADDON_LOADED","WhoWho"); p.Toggle()
        local S=p.Shell
        assert(p.manual.save(nil,"friend","Ari North","",nil))
        p.manual.refresh()
        S.Select(p.manual.records[1])
        S.compactDetail=true; S.savedOutside=true
        S.Refresh(); S.Layout()
        local tag=" "..language.." at "..viewport[1]
        for name,button in pairs({clearSearch=S.clearSearch,clearFilters=S.clearFilters,back=S.backButton,returnResults=S.returnResults}) do
            local labelWidth=button.label:GetUnboundedStringWidth()
            check(button.rounded=="quiet" and not button.skin:IsShown(),name.." uses the flat secondary skin"..tag)
            check(button:GetHeight()==32,name.." is 32 px high"..tag)
            local icon=button.icon and not button.iconOnly and (button.icon:GetWidth()+7) or 0
            check(button:GetWidth()==math.ceil(labelWidth+icon)+32,name.." is its label plus 32 px padding"..tag)
        end
        check(S.backButton:IsShown() or viewport[1]>900,"Back is shown in the compact detail"..tag)
    end
end
print(("RESULT flat-secondary-buttons %d passed"):format(count))
