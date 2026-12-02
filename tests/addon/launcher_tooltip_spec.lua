-- Minimap launcher tooltip: title plus two grey hint lines, EN and FR. Simulated widgets.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

for _,case in ipairs({
    {"enUS","WhoWho Preview","Click to open or show","Drag to move"},
    {"frFR","Aperçu de WhoWho","Cliquez pour ouvrir ou afficher","Faites glisser pour déplacer"},
}) do
    local p,s,e=H.fresh(root,{language=case[1]},{1284,800},{region=3,time=100})
    e.GetLocale=function() return case[1] end; s:event("ADDON_LOADED","WhoWho")
    local tip,muted=e.GameTooltip,p.colors.muted
    s:fire(p.Launcher.button,"OnEnter")
    local tag=" "..case[1]
    check(tip:IsShown() and tip:GetText()==case[2].."\n"..case[3].."\n"..case[4],"title and two hint lines"..tag)
    check(#tip.addedLines==2,"two added lines"..tag)
    check(tip.showLines[#tip.showLines]==2,"last Show after both hint lines"..tag)
    check(tip.tooltipArgs.r==1 and tip.tooltipArgs.g==0.9 and tip.tooltipArgs.b==0.7,"title keeps its colour"..tag)
    for i=2,3 do
        local line=tip.addedLines[i-1]
        check(line[1]==case[i+1] and line[2]==muted[1] and line[3]==muted[2] and line[4]==muted[3],"hint "..(i-1).." is muted grey"..tag)
    end
    s:fire(p.Launcher.button,"OnLeave")
    check(not tip:IsShown(),"leave hides"..tag)
    s:fire(p.Launcher.button,"OnEnter")
    check(#tip.addedLines==2,"re-enter does not stack lines"..tag)
end

print(("RESULT launcher-tooltip %d passed"):format(count))
