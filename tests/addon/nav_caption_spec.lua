-- Compact nav captions: every label fits the rail, two-line captions fit per line, and widening swaps them back.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function boot(viewport,language)
    local p,s,e=H.fresh(root,nil,viewport,{region=3,time=1000})
    e.GetLocale=function() return language or "enUS" end
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    return p,s,e,p.Shell
end
-- The harness measures width as characters * size * .56 (synthetic), per line.
local function lineWidths(label)
    local _,size=label:GetFont()
    local widest=0
    for line in (label:GetText().."\n"):gmatch("(.-)\n") do
        local _,chars=line:gsub("[^\128-\191]","")
        widest=math.max(widest,chars*size*.56)
    end
    return widest
end
local function top(widget) local _,_,y=widget:GetPoint(); return -y end
local order={"friend","blacklist","guildBlacklist","encounters","achievements","settings"}
-- Buttons start at y=32 and each sits exactly `gap` px below the previous one, whatever the heights.
local function checkPitch(S,gap,tag)
    check(top(S.nav[order[1]])==32,tag.." first button starts at 32")
    for i=2,#order do
        local prev,next=S.nav[order[i-1]],S.nav[order[i]]
        check(top(next)-top(prev)-prev:GetHeight()==gap,tag.." "..order[i].." sits "..gap.." px below "..order[i-1])
    end
end

for _,language in ipairs({"enUS","frFR","deDE"}) do
    local p,_,_,S=boot({724,800},language)
    local rail=p.LayoutMetrics.compactNavWidth
    check(S.navFrame:GetWidth()==rail,language.." compact nav")
    for _,section in ipairs({"friend","blacklist","guildBlacklist","encounters","achievements","settings"}) do
        S.SetSection(section)
        for key,button in pairs(S.nav) do
            local semi=button.label.fontStyle[1]:find("SemiBold",1,true)~=nil
            check(semi==(key==section),language.." weight follows selection: "..key)
            check(lineWidths(button.label)<=rail,language.." "..key.." fits the rail ("..(semi and "SemiBold" or "Regular").."): "..button.label:GetText())
        end
    end
    -- Each nav button with a compact caption lays out like Guild Blacklist: same height, label at the bottom.
    local g,a=S.nav.guildBlacklist,S.nav.achievements
    if language=="enUS" then check(a:GetHeight()>48,"two-line compact Achievements button is tall enough for the icon and label")
    else check(a:GetHeight()==S.nav.encounters:GetHeight(),"one-line compact Achievements button keeps the standard height") end
    checkPitch(S,4,language.." compact")
    -- Two-line compact captions never drop below the 60 px minimum.
    check(g:GetHeight()>=60,language.." two-line Guild Blacklist button is at least 60 px high")
    if language=="enUS" then check(a:GetHeight()>=60,"two-line Achievements button is at least 60 px high") end
    for _,key in ipairs({"guildBlacklist","achievements"}) do
        check(S.nav[key].label:GetWidth()==72,language.." compact "..key.." label is 72 wide")
    end
    -- The French Guild caption wraps to more lines in the synthetic metrics, so only English compares heights.
    if language=="enUS" then check(a:GetHeight()==g:GetHeight(),"two-line captions share a height") end
    check(a.icon:GetHeight()+a.label:GetStringHeight()+5<=a:GetHeight()==(g.icon:GetHeight()+g.label:GetStringHeight()+5<=g:GetHeight()),language.." icon and label fit alike")
    check(select(1,a.label:GetPoint())=="BOTTOM" and select(1,g.label:GetPoint())=="BOTTOM" and select(3,a.label:GetPoint())==select(3,g.label:GetPoint()),language.." same label anchor")
    check(top(a)+a:GetHeight()<top(S.nav.settings),language.." settings sits below Achievements")
    check(top(g)+g:GetHeight()<top(S.nav.encounters),language.." encounters sits below Guild Blacklist")
    if language=="enUS" then
        check(a.label:GetText()=="Achieve-\nments" and g.label:GetText()=="Guild\nBlacklist","English two-line captions")
    elseif language=="deDE" then
        check(a.label:GetText()=="Erfolge" and g.label:GetText()=="Gilden-\nBlacklist","German one-line Achievements, two-line Guild Blacklist")
    else
        check(a.label:GetText()=="Succès" and not a.label:GetText():find("\n"),"French Achievements is one line")
    end
end

-- Widening swaps to the normal caption, narrowing swaps back; the tooltip keeps the full name.
for _,language in ipairs({"enUS","frFR","deDE"}) do
    local p,s,e,S=boot({724,800},language)
    local a,g=S.nav.achievements,S.nav.guildBlacklist
    local compactA,compactG=p.L("Achieve-\nments"),p.L("Guild\nBlacklist")
    local function texts() return a.label:GetText(),g.label:GetText() end
    local x,y=texts(); check(x==compactA and y==compactG,language.." compact captions")
    e.UIParent:SetSize(1284,800); S.Layout()
    x,y=texts(); check(x==p.L("Achievements") and y==p.L("Guild Blacklist"),language.." wide captions")
    check(a:GetHeight()==40,language.." wide Achievements button keeps the standard height")
    checkPitch(S,10,language.." wide")
    for _,key in ipairs({"guildBlacklist","achievements"}) do
        check(S.nav[key].label:GetWidth()==105,language.." wide "..key.." label is 105 wide")
    end
    e.UIParent:SetSize(724,800); S.Layout()
    x,y=texts(); check(x==compactA and y==compactG,language.." compact captions come back")
    e.GameTooltip:Hide(); s:fire(a,"OnEnter")
    check(e.GameTooltip:GetText()==p.L("Achievements"),language.." compact tooltip names the full title")
end

print(("RESULT nav-caption %d passed"):format(count))
