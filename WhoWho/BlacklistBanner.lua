local P=WhowhoPreview
local C=P.colors
local B={}
P.BlacklistBanner=B

local margin=8
local holdSeconds, fadeSeconds=8,.5
local minOpacity, maxOpacity, defaultOpacity=50,100,72
local bannerMargins={20,20,20,20}
local sampleName, sampleReasons="Chromie", "Griefing · Ninja looting"
local sampleSwapAt, transitionTime, pulseZoom=2,.36,.15
-- Resting size is 110 % of the 310 px layout; the content frame is scaled, the input frame has the final size.
local restScale, maxWidth=1.1,341
B.maxWidth=maxWidth
local factionSample={Alliance="Warchief Thrall",Horde="Anduin Wrynn"}
local live, livePaint, test, dragging, openingTest
-- Who painted the live frame (kept through fades, unlike livePaint); nil once hidden.
local liveOwner
-- Counts the Test banner's openings: a right click acts on the opening it began on.
local testPaint=0
local banners=setmetatable({}, {__mode="k"})

function B.alphaAt(age)
    return math.max(0,math.min(1,1-(age-holdSeconds)/fadeSeconds))
end

local function finite(value)
    return type(value)=="number" and value==value and math.abs(value)<math.huge
end

local function applyOpacity(frame,value)
    frame.interior:SetAlpha(value/100)
    if P.Dress("bannerOpacity",frame,value/100) then return end
    local shadowed=value<defaultOpacity
    if frame.shadowed~=shadowed then
        frame.shadowed=shadowed
        for _,label in ipairs(frame.labels) do
            label:SetShadowColor(0,0,0,shadowed and .8 or 0)
        end
    end
end

function B.opacityRange()
    return minOpacity,maxOpacity
end

function B.setOpacity(value)
    value=math.floor(math.max(minOpacity,math.min(maxOpacity,finite(value) and value or defaultOpacity))+.5)
    if P.db.bannerOpacity~=value then
        P.db.bannerOpacity=value
        for frame in pairs(banners) do applyOpacity(frame,value) end
    end
    return value
end

function B.savedPosition(value)
    if type(value)=="table" and finite(value.x) and finite(value.y) then
        return {x=value.x,y=value.y}
    end
end

-- Both native banners and the Settings sample reserve real, wrapped text boxes. width is the final on-screen width.
local function sizeBanner(frame,width,owns)
    if P.Dress("alertSize",frame,width,owns) then return frame.skinHeight end
    local layoutWidth=width*10/11
    -- 20 px rim plus a 4 px gap on each side.
    local textWidth=math.max(1,layoutWidth-48)
    frame.character:SetWidth(textWidth)
    frame.reasons:SetWidth(textWidth)
    -- An explicit height clips the wrapped text and the measure with it, so measure unconstrained.
    frame.character:SetHeight(0)
    frame.reasons:SetHeight(0)
    local nameHeight=math.ceil(frame.character:GetStringHeight())
    local reasonHeight=math.ceil(frame.reasons:GetStringHeight())
    frame.character:SetHeight(nameHeight)
    frame.reasons:SetHeight(reasonHeight)
    local textHeight=nameHeight+6+reasonHeight
    if frame.groupProgress then
        local more=frame.more
        more:SetWidth(textWidth)
        more:SetHeight(0)
        local moreHeight=math.ceil(more:GetStringHeight())
        more:SetHeight(moreHeight)
        textHeight=textHeight+frame.groupProgress*(6+moreHeight)
    end
    local height=math.max(80,24+textHeight)
    local shownHeight=height*11/10
    frame:SetSize(width,shownHeight)
    if owns and not owns() then return end
    frame.content:SetSize(layoutWidth,height)
    if owns and not owns() then return end
    frame.character:ClearAllPoints()
    frame.character:SetPoint("TOP",frame.content,"TOP",0,-(height-textHeight)/2)
    return shownHeight
end

local function arrange(frame,owns)
    local width,height=UIParent:GetWidth(),UIParent:GetHeight()
    if not finite(width) or not finite(height) or width<=0 or height<=0 or owns and not owns() then return end
    local bannerWidth=math.max(1,math.min(maxWidth,width-margin*2))
    local measuredHeight=sizeBanner(frame,bannerWidth,owns)
    if not measuredHeight or owns and not owns() then return end
    local bannerHeight=math.max(1,math.min(height-margin*2,measuredHeight))
    frame:SetHeight(bannerHeight)
    if owns and not owns() then return end
    frame.content:SetHeight(bannerHeight*10/11)
    if owns and not owns() then return end
    local maxX=math.max(0,(width-bannerWidth)*.5-margin)
    local maxY=math.max(0,(height-bannerHeight)*.5-margin)
    local saved=P.db.bannerPosition
    local x=saved and saved.x or 0
    local y=saved and saved.y or height*.5-136
    x=math.max(-maxX,math.min(maxX,x))
    y=math.max(-maxY,math.min(maxY,y))
    -- The content zooms around the clamped center without moving the input frame.
    frame.pulseLimit=math.max(1,math.min((width-2*math.abs(x))/bannerWidth,(height-2*math.abs(y))/bannerHeight))
    if dragging==frame then return end
    frame:ClearAllPoints()
    frame:SetPoint("CENTER",UIParent,"CENTER",x,y)
end

local function readable(value)
    return P.manual.nativeRead.readable(value)
end

local function center(frame)
    local ok,x,y=pcall(frame.GetCenter,frame)
    if ok and readable(x) and readable(y) and finite(x) and finite(y) then return x,y end
end

local function dragAllowed()
    local A=P.manual
    return A.nativeRead.read(InCombatLockdown)==false
end

local function stopDrag(frame, save)
    if dragging~=frame then return end
    dragging=false
    local stopped=pcall(frame.StopMovingOrSizing,frame)
    if save and stopped then
        local x,y=center(frame)
        local rootX,rootY=center(UIParent)
        if x and rootX then P.db.bannerPosition=B.savedPosition({x=x-rootX,y=y-rootY}) end
    end
    arrange(frame)
end

local function startDrag(frame)
    -- A drag that outlived its hidden frame must not block this one.
    if dragging and dragging~=frame and not dragging:IsVisible() then stopDrag(dragging,false) end
    if dragging or not dragAllowed() or not pcall(frame.StartMoving,frame) then return end
    dragging=frame
    if frame.transition then frame.content:SetScale(restScale) end
end

-- Every banner that yields to a Blacklist alert or its test banner subscribes here; a throwing one skips only itself.
local stageHooks={}
function B.onStage(fn) if type(fn)=="function" then stageHooks[#stageHooks+1]=fn end end
local function stageTaken() for _,fn in ipairs(stageHooks) do P.Signals.try(fn) end end

local function testChanged()
    if B.settingsTestChanged then B.settingsTestChanged() end
    if B.sightingsTestChanged then B.sightingsTestChanged() end
end

local function resetTransition(frame)
    frame.transition=nil
    frame.content:SetScale(restScale)
end

local function testHidden(frame)
    stopDrag(frame,false)
    if frame:IsShown() or not frame:GetScript("OnUpdate") then return end
    frame:SetScript("OnUpdate",nil)
    resetTransition(frame)
    testChanged()
end

local function visibleForSound(frame)
    return P.manual.nativeRead.read(frame.IsVisible,frame)==true
end

-- The "+N others nearby" line, shared by live banners and Settings samples.
local function moreText(count)
    return P.L(P.Plural(count,"+%d other nearby","+%d others nearby")):format(count)
end

local function startTransition(frame,count)
    local change=frame.transition
    if change then
        change.count=count
    else
        frame.transition={count=count,age=0,from=frame.groupProgress or 0}
    end
end

local function applyPulse(frame,progress)
    local zoom=math.min(pulseZoom,(frame.pulseLimit or 1)-1)
    frame.content:SetScale(restScale*(1+zoom*math.sin(math.pi*progress)))
end

local function advanceTransition(frame,elapsed,stillOwns)
    local change=frame.transition
    if not change then return end
    local count=change.count
    local function owns()
        return (not stillOwns or stillOwns()) and frame.transition==change and change.count==count
    end
    if not owns() then return end
    change.age=change.age+elapsed
    local progress=math.min(1,change.age/transitionTime)
    local eased=progress*progress*(3-2*progress)
    local newText=change.paintedCount~=count
    if newText then
        frame.more:SetText(moreText(count))
        if not owns() then return end
    end
    if frame.groupProgress~=1 then
        frame.groupProgress=change.from+(1-change.from)*eased
        arrange(frame,owns)
        if not owns() then return end
    end
    frame.more:SetAlpha(eased)
    if not owns() then return end
    if newText then
        frame.more:Show()
        if not owns() then return end
        change.paintedCount=count
    end
    if progress==1 then
        resetTransition(frame)
    else
        applyPulse(frame,progress)
    end
    return true
end

local function startTestTimer(frame)
    local age=0
    local pending=true
    local update
    -- The motion backs off if it throws every frame; the age stays outside so the banner still ends on time.
    local move=P.Signals.guard(function(self,elapsed,alpha)
        if pending and age>=sampleSwapAt then
            pending=false
            startTransition(self,1)
            elapsed=age-sampleSwapAt
        end
        advanceTransition(self,elapsed)
        if alpha<1 and self:GetScript("OnUpdate")==update then self:SetAlpha(alpha) end
    end)
    function update(self,elapsed)
        if dragging==self or self:GetScript("OnUpdate")~=update then return end
        age=age+elapsed
        local alpha=B.alphaAt(age)
        if alpha==0 then self:Hide(); return end
        move(self,elapsed,alpha)
    end
    frame:SetScript("OnUpdate",update)
    return function()
        return visibleForSound(frame) and frame:GetScript("OnUpdate")==update and age<=holdSeconds
    end
end

-- Right click: a press then release over the same paint of a banner hides it (live and Test share this).
-- token() names the current paint and is nil while there is none; a repaint between press and release hides nothing.
local function rightClick(frame,token,hide)
    local armed
    return {
        reset=function() armed=nil end,
        press=function(button)
            if P.manual.text(button)=="RightButton" then armed=frame:IsVisible() and token() or nil end
        end,
        -- True for a right button, whether or not it hid the banner.
        release=function(button)
            if P.manual.text(button)~="RightButton" then return false end
            local was=armed
            armed=nil
            if was and was==token() and frame:IsVisible() and P.manual.nativeRead.read(frame.IsMouseOver,frame)==true then hide() end
            return true
        end,
    }
end

-- The live banner takes the mouse while visible: left-drag moves it, a left click opens the bound Blacklist entry
-- (the Encounters page instead while the banner counts "+N others nearby"), and a right click hides it.
-- A press in the first clickDelay seconds after a paint is ignored (it popped up under the cursor).
local clickDelay=.5
local function installLiveMouse(frame)
    local A=P.manual
    local read=A.nativeRead.read
    local entry, pressed, enabled, binding, paintedAt=nil,nil,false,0,nil
    local right=rightClick(frame,function() return liveOwner end,function() B.hideLive() end)
    local function clock()
        local now=read(GetTime)
        if type(now)=="number" and now==now then return now end
    end
    pcall(function()
        frame:SetMovable(true)
        frame:SetClampedToScreen(true)
        frame:RegisterForDrag("LeftButton")
    end)
    local function sync()
        local wanted=not not frame:IsVisible()
        if wanted~=enabled then enabled=wanted; frame:EnableMouse(wanted) end
        if not wanted then pressed=nil; right.reset() end
    end
    -- A new paint: the saved entry to open and the time it appeared.
    function frame:bindEntry(saved)
        binding=binding+1
        pressed=nil
        entry=saved
        paintedAt=clock()
        sync()
    end
    frame:SetScript("OnShow",sync)
    frame:SetScript("OnHide",function(self) stopDrag(self,false); sync() end)
    frame:SetScript("OnLeave",function() pressed=nil; right.reset() end)
    frame:SetScript("OnDragStart",function(self) pressed=nil; startDrag(self) end)
    frame:SetScript("OnDragStop",function(self) stopDrag(self,true) end)
    frame:SetScript("OnMouseDown",function(self,button)
        right.press(button)
        if A.text(button)=="LeftButton" then
            local now=clock()
            pressed=enabled and entry and not (now and paintedAt and now-paintedAt<clickDelay) and binding or nil
        end
    end)
    frame:SetScript("OnMouseUp",function(self,button)
        if right.release(button) or A.text(button)~="LeftButton" then return end
        local owner,saved=pressed,entry
        pressed=nil
        local function owns()
            return self:IsVisible() and binding==owner
        end
        if owner and enabled and read(self.IsMouseOver,self)==true and owns() then
            -- groupProgress is set only while the "+N" line is painted; paint() clears it.
            if self.groupProgress then P.Shell.OpenEncounters(saved,owns) else P.Shell.OpenBlacklistEntry(saved,owns) end
        end
    end)
end

-- Registers a frame for the opacity setting (interior and label shadow only); it never counts as a live or test alert.
local function adopt(frame)
    banners[frame]=true
    for _,label in ipairs(frame.labels) do label:SetShadowOffset(1,-1) end
    applyOpacity(frame,P.db.bannerOpacity)
end
B.adopt=adopt

local function styleBanner(frame,allowGroup)
    -- The WoW Forever edge is a backdrop on this frame, so it lies between the ground and the lettering by layer.
    local content=CreateFrame("Frame",nil,frame,P.skin and "BackdropTemplate" or nil)
    content:SetPoint("CENTER",frame,"CENTER")
    content:SetScale(restScale)
    content:SetClipsChildren(true)
    frame.content=content
    -- The window's bronze rim over a palette-tinted interior; only the interior follows the opacity setting.
    frame.interior=P.Material(content,"BannerInterior",bannerMargins)
    P.TintMaterial(frame.interior,C.teal)
    frame.rim=P.Material(content,"RimThin",bannerMargins,"BORDER")
    frame.character=P.Label(content,"","record",C.text)
    frame.reasons=P.Label(content,"","body",C.muted)
    frame.labels={frame.character,frame.reasons}
    frame.reasons:SetPoint("TOP",frame.character,"BOTTOM",0,-6)
    if allowGroup then
        frame.more=P.Label(content,"","body",C.text)
        frame.more:SetPoint("TOP",frame.reasons,"BOTTOM",0,-6)
        frame.more:Hide()
        frame.labels[#frame.labels+1]=frame.more
    end
    for _,label in ipairs(frame.labels) do
        label:SetJustifyH("CENTER")
        label:SetWordWrap(true)
        label:SetNonSpaceWrap(true)
        -- Fixed offset: only the shadow alpha follows the opacity, so the lettering never moves.
        label:SetShadowOffset(1,-1)
    end
    P.Dress("alertBanner",frame)
    adopt(frame)
end

-- Proper nouns, never localized; the neutral name covers an unreadable faction.
local function sampleFor()
    local A=P.manual
    local faction=A.playerFaction(A.region)
    return faction and factionSample[faction] or sampleName
end

-- Created with the neutral name; Settings applies the faction name when the page is shown, not at load.
function B.refreshPreview(frame)
    frame.character:SetText(sampleFor())
end

-- A Settings sample. With a name it is a fixed extra example, class-coloured when a class is given; a count adds the "+N others nearby" line.
function B.createPreview(parent,name,reasons,count,class)
    local frame=CreateFrame("Frame",nil,parent)
    styleBanner(frame,count~=nil)
    frame.character:SetText(name or sampleName)
    if class then frame.character:SetTextColor(P.NameColor(nil,false,class)) end
    frame.reasons:SetText(P.L(reasons or sampleReasons))
    if count then
        frame.groupProgress=1
        frame.more:SetText(moreText(count))
        frame.more:Show()
    end
    frame.SizeForWidth=sizeBanner
    return frame
end

local function frameForTest(isTest)
    local frame=CreateFrame("Frame",isTest and "WhowhoBlacklistTestBanner" or "WhowhoBlacklistLiveBanner",UIParent)
    frame:Hide()
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    styleBanner(frame,true)
    if isTest then
        frame:SetScript("OnDragStart",startDrag)
        frame:SetScript("OnDragStop",function(self) stopDrag(self,true) end)
        frame:SetScript("OnHide",testHidden)
        local right=rightClick(frame,function() return testPaint end,B.hideTest)
        frame:SetScript("OnMouseDown",function(_,button) right.press(button) end)
        frame:SetScript("OnMouseUp",function(_,button) right.release(button) end)
        frame:SetScript("OnLeave",right.reset)
    else
        installLiveMouse(frame)
    end
    return frame
end

-- A frame is reused: the name colour is set on every paint (class when known and readable, else plain).
local function paint(frame,name,reasons,class)
    resetTransition(frame)
    frame.groupProgress=nil
    frame.more:Hide()
    frame.character:SetText((name:gsub("|","||")))
    frame.character:SetTextColor(P.NameColor(nil,false,class))
    if not class then P.Dress("alertName",frame) end
    frame.reasons:SetText(reasons)
    frame:SetAlpha(1)
    arrange(frame)
end

function B.testShown()
    return test~=nil and test:IsShown()
end

function B.hideTest()
    if not B.testShown() then return end
    test:Hide()
    -- A hidden ancestor can prevent the native OnHide callback.
    if not test:IsShown() and test:GetScript("OnUpdate") then testHidden(test) end
end

-- Builds and shows the Test banner; returns whether its timer owns the appearance.
local function openTest()
    local name=sampleFor()
    if not test then test=frameForTest(true) end
    if dragAllowed() and not test.dragReady then
        -- Silent on purpose: no dragging is cosmetic, and the flag retries on the next open.
        test.dragReady=pcall(function()
            test:SetMovable(true)
            test:SetClampedToScreen(true)
            test:RegisterForDrag("LeftButton")
            test:EnableMouse(true)
        end)
    end
    testPaint=testPaint+1
    B.hideLive()
    paint(test,name,P.L(sampleReasons))
    local ownsAppearance=startTestTimer(test)
    test:Show()
    return ownsAppearance,name
end

function B.toggleTest()
    if openingTest then return end
    if B.testShown() then B.hideTest(); return end
    openingTest=true
    local A=P.manual
    -- A throw must not leave the Test button dead until reload: release the guard, then re-raise.
    local ok,ownsAppearance,name=pcall(openTest)
    openingTest=false
    if not ok then error(ownsAppearance,0) end
    testChanged()
    stageTaken()
    A.alertSound.playBanner(ownsAppearance,name,P.L(sampleReasons))
end

function B.showLive(name,reasons,entry,class)
    if B.testShown() then return false end
    if not live then live=frameForTest(false) end
    local owner={}
    livePaint,liveOwner=owner,owner
    paint(live,name,reasons,class)
    live:bindEntry(entry)
    live:Show()
    stageTaken()
    return function()
        return visibleForSound(live) and livePaint==owner
    end
end

function B.liveShown()
    return live~=nil and live:IsShown()
end

function B.addLive(count,owns)
    local owner=livePaint
    if not owner or not visibleForSound(live) or not owns() or owner~=livePaint then return false end
    -- The observer still owns its queue here. Widget calls run next update.
    startTransition(live,count)
    return true
end

function B.advanceLive(elapsed,justAdded,owns)
    local owner=livePaint
    local change=owner and live.transition
    if change and (not justAdded or change.age>0) and live:IsVisible()
        and owner==livePaint and live.transition==change then return advanceTransition(live,elapsed,owns) end
end

function B.liveOwner() return liveOwner end

function B.hideLive()
    if not live then return end
    livePaint,liveOwner=nil,nil
    resetTransition(live)
    live:Hide()
end

function B.fade(alpha)
    if alpha<1 then
        livePaint=nil
        if live and live.transition then resetTransition(live) end
    end
    if live and live:IsShown() then live:SetAlpha(alpha) end
end

local function resizeBanner(frame)
    local change=frame.transition
    arrange(frame)
    if change and frame.transition==change then applyPulse(frame,math.min(1,change.age/transitionTime)) end
end

function B.resize()
    if live and live:IsShown() then resizeBanner(live) end
    if B.testShown() and dragging~=test then resizeBanner(test) end
end
