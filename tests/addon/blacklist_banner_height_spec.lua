-- Simulated widgets. The harness ignores height when measuring, so a spy records the height at measure time.
-- Banner height: a reused label is measured unconstrained, then pinned to what it measured.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh=T.check,T.fresh

-- Records each label's height at the moment it is measured, and what the measure returned.
local function spy(frame)
    local seen={}
    for _,name in ipairs({"character","reasons","more"}) do
        local label=frame[name]
        if label then
            local measure=label.GetStringHeight
            label.GetStringHeight=function(self)
                local value=measure(self)
                seen[name]={height=self:GetHeight(),measured=value}
                return value
            end
        end
    end
    return seen
end

local longName=("Long name "):rep(12)
local longReasons=("Griefing, Ninja looting, "):rep(8)

do
    local p,_,e=fresh()
    local B=p.BlacklistBanner
    B.showLive("Short","Griefing")
    local frame=e.WhowhoBlacklistLiveBanner
    local oneLine=frame.reasons:GetHeight()
    local seen=spy(frame)
    B.showLive(longName,longReasons)
    check(seen.character.height==0 and seen.reasons.height==0,
        "a reused live banner measures its name and reasons with no pinned height")
    check(seen.reasons.measured>oneLine and frame.reasons:GetHeight()==seen.reasons.measured
        and frame.character:GetHeight()==seen.character.measured,
        "the wrapped reasons grow past the first alert's one line and are pinned to the measure")
    check(frame:GetHeight()==(24+frame.character:GetHeight()+6+frame.reasons:GetHeight())*11/10,
        "the banner grows to fit the wrapped lines")
end

do
    local p,_,e=fresh()
    local B=p.BlacklistBanner
    B.showLive("Short","Griefing")
    local frame=e.WhowhoBlacklistLiveBanner
    frame.groupProgress=1
    frame.more:SetText("+1 other nearby")
    B.resize()
    local seen=spy(frame)
    frame.more:SetText(("+1 other nearby "):rep(8))
    B.resize()
    check(seen.more.height==0 and frame.more:GetHeight()==seen.more.measured and seen.more.measured>0,
        "a reused count line is measured with no pinned height, then pinned")
end

do
    local p,_,e=fresh()
    local B=p.BlacklistBanner
    local sample=B.createPreview(e.UIParent,"A","Spam / advertising",3)
    sample:SizeForWidth(341)
    local seen=spy(sample)
    sample.character:SetText(longName)
    sample.reasons:SetText(longReasons)
    sample.more:SetText(("+3 others nearby "):rep(8))
    sample:SizeForWidth(200)
    check(seen.character.height==0 and seen.reasons.height==0 and seen.more.height==0,
        "a resized Settings sample measures every label with no pinned height")
    check(sample.character:GetHeight()==seen.character.measured and sample.reasons:GetHeight()==seen.reasons.measured
        and sample.more:GetHeight()==seen.more.measured,"the resized sample pins each label to its measure")
end

print("RESULT blacklist-banner height simulated "..T.count().." passed")
