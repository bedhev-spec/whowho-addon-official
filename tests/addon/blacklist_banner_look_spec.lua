-- Simulated widgets. Real rendering, contrast and wording fit need client validation.
-- Banner look: window rim material, white serif name, muted reasons, no caption, "others nearby" count.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh=T.check,T.fresh

local function same(color,expected)
    for i=1,3 do if math.abs(color[i]-expected[i])>.001 then return false end end
    return true
end

local function sameLook(p,frame,label)
    local rim=frame.rim
    check(rim.texture==p.media.."LedgerRim.tga" and table.concat(rim.sliceMargins,",")=="20,20,20,20",
        label.." wears the window rim material with its 20 px margins")
    check(frame.character:GetFont()==p.media.."Gelasio-Regular.ttf" and same(frame.character.textColor,p.colors.text),
        label.." name is white serif")
    check(same(frame.reasons.textColor,{0xB0/255,0xBC/255,0xBC/255}),label.." reasons use B0BCBC")
    check(#frame.labels==(frame.more and 3 or 2),label.." has no caption")
    check(rim.layer=="BORDER" and frame.interior.layer=="BACKGROUND",label.." draws the rim above the interior")
end

do
    local p,s,e=fresh()
    local B=p.BlacklistBanner
    sameLook(p,B.createPreview(e.UIParent),"the Settings sample")
    B.toggleTest()
    sameLook(p,e.WhowhoBlacklistTestBanner,"the test banner")
    B.hideTest()
    local first=s:add("First Person","first")
    s:set("target",first.fullName,first.guid,true)
    sameLook(p,e.WhowhoBlacklistLiveBanner,"the live banner")
end

do
    local p,_,e=fresh()
    local B=p.BlacklistBanner
    B.toggleTest()
    local frame=e.WhowhoBlacklistTestBanner
    frame.character:SetText("A very long character name that wraps across several lines of the banner")
    frame.reasons:SetText("Griefing, Ninja looting, Harassment, Boosting, Scamming and more")
    B.resize()
    local height=24+frame.character:GetHeight()+6+frame.reasons:GetHeight()
    check(frame:GetHeight()==height and height>80 and frame.character:GetWidth()==frame:GetWidth()-48
        and frame.reasons:GetWidth()==frame:GetWidth()-48,"long wrapped text grows the banner by 24 + name + 6 + reasons, inset clear of the rim")
    B.hideTest()
end

do
    local p,_,e=fresh()
    p.BlacklistBanner.toggleTest()
    local frame=e.WhowhoBlacklistTestBanner
    check(24+frame.character:GetHeight()+6+frame.reasons:GetHeight()<80 and frame:GetHeight()==80,
        "short text keeps the banner at exactly 80 px")
    frame:GetScript("OnUpdate")(frame,2.4)
    local text=24+frame.character:GetHeight()+6+frame.reasons:GetHeight()
    local height=text+6+frame.more:GetHeight()
    check(frame.groupProgress==1 and height>80 and frame:GetHeight()==height,
        "the shown count line adds 6 + its height to the banner")
    check(frame.more:GetText()=="+1 other nearby","one waiting player reads singular")
end

do
    local s,_,_,list,live=T.gathering({"First Person","Second Person","Third Person"})
    for i=2,3 do
        T.spot(s,list[i])
        s:tick(.25)
        s:tick(.4)
    end
    check(live.more:GetText()=="+2 others nearby","several waiting players read plural")
end

print("RESULT blacklist-banner look simulated "..T.count().." passed")
