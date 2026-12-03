-- Simulated widgets. Real rendering, contrast and wording fit need client validation.
-- Banner look: thin rim material, white serif name, muted reasons, no caption, "others nearby" count.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh=T.check,T.fresh

local function same(color,expected)
    for i=1,3 do if math.abs(color[i]-expected[i])>.001 then return false end end
    return true
end

local function sameLook(p,frame,label)
    local rim=frame.rim
    check(rim.texture==p.media.."LedgerRimThin.tga" and table.concat(rim.sliceMargins,",")=="20,20,20,20",
        label.." wears the thin rim material with its 20 px margins")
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
    check(frame:GetHeight()==height*11/10 and height>80 and frame.character:GetWidth()==frame.content:GetWidth()-48
        and frame.reasons:GetWidth()==frame.content:GetWidth()-48,"long wrapped text grows the banner by 24 + name + 6 + reasons, inset clear of the rim")
    B.hideTest()
end

do
    local p,_,e=fresh()
    p.BlacklistBanner.toggleTest()
    local frame=e.WhowhoBlacklistTestBanner
    check(24+frame.character:GetHeight()+6+frame.reasons:GetHeight()<80 and frame:GetHeight()==88 and frame.content:GetHeight()==80,
        "short text keeps the banner at exactly 80 px")
    local textHeight=frame.character:GetHeight()+6+frame.reasons:GetHeight()
    local point,relative,anchor,x,y=frame.character:GetPoint()
    check(point=="TOP" and relative==frame.content and anchor=="TOP" and x==0 and y==-(80-textHeight)/2,
        "the text block is centered in the 80 px layout")
    frame:GetScript("OnUpdate")(frame,2.4)
    local text=24+frame.character:GetHeight()+6+frame.reasons:GetHeight()
    local height=text+6+frame.more:GetHeight()
    check(frame.groupProgress==1 and height>80 and frame:GetHeight()==height*11/10,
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

do
    local p,_,e=fresh()
    local B=p.BlacklistBanner
    B.toggleTest()
    local frame=e.WhowhoBlacklistTestBanner
    check(frame:GetWidth()==341 and frame:GetHeight()==88 and frame.content:GetScale()==1.1
        and frame.content:GetWidth()==310 and frame.content:GetHeight()==80,
        "the banner rests at 110 % of 310 x 80 and its input frame has the final size")
    frame:GetScript("OnUpdate")(frame,2.18)
    check(math.abs(frame.content:GetScale()-1.1*1.15)<.0001,"the pulse peaks at 115 % of the new size")
    B.hideTest()
    e.UIParent:SetSize(360,800)
    B.resize()
    B.toggleTest()
    frame=e.WhowhoBlacklistTestBanner
    frame:GetScript("OnUpdate")(frame,2.18)
    check(frame:GetWidth()==341 and math.abs(frame.content:GetScale()-1.1*360/341)<.0001,
        "near a screen edge the pulse is limited to the viewport")
    B.hideTest()
    e.UIParent:SetSize(484,800)
    B.resize()
    p.db.bannerPosition={x=900,y=0}
    B.toggleTest()
    local _,_,_,x=e.WhowhoBlacklistTestBanner:GetPoint()
    check(x==(484-341)/2-8,"a saved position beyond the screen is pulled back for the larger banner")
    B.hideTest()
end

do
    local p,_,e=fresh()
    local B=p.BlacklistBanner
    e.UIParent:SetSize(484,400)
    p.db.bannerPosition={x=0,y=1000}
    B.toggleTest()
    local frame=e.WhowhoBlacklistTestBanner
    frame.character:SetText(("Long name "):rep(12))
    frame.reasons:SetText(("Griefing, Ninja looting, "):rep(8))
    B.resize()
    local _,_,_,_,y=frame:GetPoint()
    local limit=(400-2*math.abs(y))/frame:GetHeight()
    check(limit<(484/341) and limit>1,"a tall banner at the top edge is limited by height")
    frame:GetScript("OnUpdate")(frame,2.18)
    _,_,_,_,y=frame:GetPoint()
    limit=(400-2*math.abs(y))/frame:GetHeight()
    check(limit<1.15 and math.abs(frame.content:GetScale()-1.1*limit)<.0001,"the vertical limit caps the pulse")
    B.hideTest()
end

do
    local p,_,e=fresh()
    local sample=p.BlacklistBanner.createPreview(e.UIParent)
    check(sample:SizeForWidth(341)==88 and sample:GetHeight()==88 and sample:GetWidth()==341 and sample.content:GetScale()==1.1
        and sample:SizeForWidth(200)>=88 and sample:GetWidth()==200,
        "the Settings sample uses the new size and shrinks to fit a narrow pane")
end

do
    local p,_,e=fresh()
    local B=p.BlacklistBanner
    local one,many=B.createPreview(e.UIParent,"A","Spam / advertising",1),B.createPreview(e.UIParent,"B","Spam / advertising",3)
    check(one.more:GetText()=="+1 other nearby" and many.more:GetText()=="+3 others nearby",
        "the Settings sample words the waiting line singular or plural like a live banner")
end

print("RESULT blacklist-banner look simulated "..T.count().." passed")
