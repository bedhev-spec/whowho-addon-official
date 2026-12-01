-- Achievement banner effects: glow, light sweep, glints, entry pop and exit fade.
-- Cosmetic only: every animation call is guarded and nothing here decides when the banner shows, hides or counts as announced.
local P=WhowhoPreview
local C=P.colors
local Fx={}
P.AchievementBannerFx=Fx

local restGlow=.35
-- Glint offsets from the glow centre and their start delays.
local glints={{28,26,.30},{-30,16,.45},{32,-22,.60}}
local shineInset=32
local sweepWidth=40

-- One group on a region. Step: kind, duration, optional order, delay, smooth, from and to (Translation: x and y).
local function group(groups,region,toFinal,steps)
    local g=region:CreateAnimationGroup()
    if toFinal then g:SetToFinalAlpha(true) end
    for _,s in ipairs(steps) do
        local a=g:CreateAnimation(s.kind)
        a:SetOrder(s.order or 1)
        a:SetDuration(s.duration)
        if s.delay then a:SetStartDelay(s.delay) end
        if s.smooth then a:SetSmoothing(s.smooth) end
        if s.kind=="Alpha" then
            a:SetFromAlpha(s.from); a:SetToAlpha(s.to)
        elseif s.kind=="Scale" then
            a:SetScaleFrom(s.from,s.from); a:SetScaleTo(s.to,s.to); a:SetOrigin("CENTER",0,0)
        else
            a:SetOffset(s.x,s.y)
        end
    end
    groups[#groups+1]=g
end

local function groups(f)
    local all={}
    group(all,f,false,{{kind="Alpha",duration=.18,smooth="OUT",from=0,to=1},{kind="Scale",duration=.18,smooth="OUT",from=.96,to=1}})
    group(all,f,true,{{kind="Alpha",duration=.25,delay=2.70,from=1,to=0}})
    for _,region in ipairs({f.medallion,f.medals[1],f.medals[2],f.medals[3],f.discs[1],f.discs[2],f.discs[3]}) do
        group(all,region,false,{
            {kind="Scale",duration=.20,delay=.06,smooth="OUT",from=.7,to=1.08},
            {kind="Scale",duration=.10,order=2,smooth="IN_OUT",from=1.08,to=1}})
    end
    group(all,f.glow,true,{
        {kind="Alpha",duration=.20,delay=.10,from=0,to=.9},
        {kind="Alpha",duration=.80,order=2,from=.9,to=restGlow}})
    group(all,f.sweep,false,{{kind="Translation",duration=.65,delay=.30,smooth="IN_OUT",x=f.shineWidth+2*sweepWidth,y=0}})
    group(all,f.sweep,false,{
        {kind="Alpha",duration=.325,delay=.30,from=0,to=1},
        {kind="Alpha",duration=.325,order=2,from=1,to=0}})
    for i,spot in ipairs(glints) do
        local glint=f.glints[i]
        group(all,glint,true,{
            {kind="Alpha",duration=.01,delay=spot[3],from=0,to=1},
            {kind="Scale",duration=.15,delay=spot[3],from=.2,to=1},
            {kind="Alpha",duration=.20,order=2,from=1,to=0}})
    end
    return all
end

local function additive(texture,color,alpha)
    texture:SetTexture(P.media.."LedgerGlow.tga")
    texture:SetBlendMode("ADD")
    texture:SetVertexColor(color[1],color[2],color[3],alpha or 1)
end

-- Static pieces first (a failure in the animation API leaves them as a still glow), then the groups.
local function pieces(f)
    f.glow=f:CreateTexture(nil,"ARTWORK",nil,-1)
    additive(f.glow,C.reward)
    f.glow:SetAlpha(restGlow)
    local shine=CreateFrame("Frame",nil,f)
    shine:SetClipsChildren(true)
    shine:SetPoint("TOPLEFT",f,"TOPLEFT",shineInset,-3)
    shine:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-shineInset,3)
    f.shineWidth=f:GetWidth()-2*shineInset
    f.sweep=shine:CreateTexture(nil,"OVERLAY")
    additive(f.sweep,C.text,.35)
    f.sweep:SetWidth(sweepWidth)
    f.sweep:SetPoint("TOPLEFT",shine,"TOPLEFT",-sweepWidth,0)
    f.sweep:SetPoint("BOTTOMLEFT",shine,"BOTTOMLEFT",-sweepWidth,0)
    f.sweep:SetAlpha(0)
    f.glints={}
    for i,spot in ipairs(glints) do
        local glint=CreateFrame("Frame",nil,f)
        glint:SetSize(18,18)
        glint:SetPoint("CENTER",f.glow,"CENTER",spot[1],spot[2])
        glint:SetAlpha(0)
        for _,size in ipairs({{16,3},{3,16}}) do
            local arm=glint:CreateTexture(nil,"OVERLAY")
            additive(arm,C.text)
            arm:SetSize(size[1],size[2])
            arm:SetPoint("CENTER")
        end
        f.glints[i]=glint
    end
    local ok,all=pcall(groups,f)
    f.fxGroups=ok and all or nil
end

-- A failure in the pieces leaves a plain banner: no glow, no groups.
function Fx.build(f)
    if not pcall(pieces,f) then f.glow,f.fxGroups=nil,nil end
end

-- The glow follows the medallion (single) or the medallion slot (summary).
function Fx.arrange(f,summary)
    if not f.glow then return end
    f.glow:ClearAllPoints()
    if summary then
        f.glow:SetSize(176,128)
        f.glow:SetPoint("CENTER",f,"LEFT",f.slotCenter,0)
    else
        f.glow:SetSize(128,128)
        f.glow:SetPoint("CENTER",f.medallion,"CENTER")
    end
end

-- Rest state first: a group that throws on Stop must not leave the frame faded out.
local function reset(f)
    f:SetAlpha(1)
    f.glow:SetAlpha(restGlow)
    for _,g in ipairs(f.fxGroups) do pcall(g.Stop,g) end
end

-- Back to the still banner; also used when a group call throws.
function Fx.stop(f)
    if f.fxGroups then pcall(reset,f) end
end

function Fx.play(f)
    if not f.fxGroups then return end
    local ok=pcall(function()
        reset(f)
        for _,g in ipairs(f.fxGroups) do g:Play() end
    end)
    if not ok then Fx.stop(f) end
end
