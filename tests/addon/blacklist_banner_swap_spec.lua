-- Simulated widgets and native reads. Real game defaults and placement need client validation.
-- Banner: the Test sample swaps to its count exactly at the swap time; text boxes keep the frame margins.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local check,fresh=T.check,T.fresh

do
    local p,_,e=fresh()
    p.BlacklistBanner.toggleTest()
    local frame=e.WhowhoBlacklistTestBanner
    local update=frame:GetScript("OnUpdate")
    update(frame,2)
    check(frame.transition~=nil and frame.more:GetText()=="+1 other nearby","the sample starts its count exactly at the swap time")
end

do
    local p,s,e=fresh()
    local B=p.BlacklistBanner
    B.toggleTest()
    local test=e.WhowhoBlacklistTestBanner
    test:GetScript("OnUpdate")(test,2.4)
    check(test.character:GetWidth()==test.content:GetWidth()-48 and test.reasons:GetWidth()==test.content:GetWidth()-48
        and test.more:GetWidth()==test.content:GetWidth()-48,"the Test banner's text boxes sit 24 inside each side (20 px rim and a 4 px gap)")
    B.hideTest()
    local first=s:add("First Person","first",{"griefing"})
    s:set("target",first.fullName,first.guid,true)
    local live=e.WhowhoBlacklistLiveBanner
    check(live:IsShown() and live.character:GetWidth()==live.content:GetWidth()-48 and live.reasons:GetWidth()==live.content:GetWidth()-48,
        "the live banner's text boxes sit 24 inside each side (20 px rim and a 4 px gap)")
end

print("RESULT blacklist-banner swap and text width simulated "..T.count().." passed")
