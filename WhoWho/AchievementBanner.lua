-- Achievement unlock banner: one session queue, one banner at a time, fixed at 90 % opacity; a left click opens the Achievements page, a right click dismisses it.
-- The same frame also carries the one-time "WhoWho updated" banner (own banner, first in line; a click opens Settings > Change log, a right click dismisses it).
-- Holds the login catch-up (not live unlocks) for 15 seconds after the first loading screen of a login or reload; everything waits while the world loads, in combat, behind the new-look notice, the save reminder and a Blacklist alert or its test banner.
local P=WhowhoPreview
local C=P.colors
local AB={}
P.AchievementBanner=AB

-- Above every other addon frame (the Blacklist banner and the notice use FULLSCREEN_DIALOG).
local strata="TOOLTIP"
-- gapSeconds: pause after a banner before the next one.
local holdSeconds,gapSeconds,pollSeconds,settleSeconds,graceSeconds=8,30,.5,1,15
local topFraction=.03
-- Frame: 400 wide; the rule line takes 1 or 2 lines of 18 px, so the height is 94 or 112.
local width,medallion,textLeft,textWidth,lineHeight=400,68,96,280,18
local baseHeight=76
local margins={20,20,20,20}
-- Summary: up to 3 medallions in a 112 px slot, the text to its right, fixed 94 tall.
local maxMedals,summaryMedallion,discSize,medalStep,slotLeft,slotWidth=3,52,56,30,12,112
local summaryLeft,summaryTextWidth,summaryHeight=138,238,94

local pending,shown,frame,events={}
local soundDone,broken,regen={},false,true
-- busy: settling, showing, in the gap or holding; waiting: holding for a trigger; away: loading screen (true until the first entry).
-- grace: the login hold, started once per session, on its own timer; it holds only the catch-up (early) ids.
-- early: catch-up ids (boot replay while the engine's listen runs, or queued before the grace starts); a live unlock is never held by the grace.
local busy,waiting,away,generation,timer=false,false,true,0,nil
local grace,graceStarted,early,booting=false,false,{},false
-- The update banner: pendingUpdate is the version waiting (held by the grace like catch-up); updating is the one on screen.
local pendingUpdate,updating
-- changelogSeen as it was before the update banner of that version marked it; put back when its click could not show the change log.
local seenBefore
local report=P.Signals.reporter()
-- fallbackSeconds: wait for LOADING_SCREEN_DISABLED after an entry before assuming the screen is gone; armed: that wait runs; lsd: the event registered.
local fallbackSeconds,armed,lsd=10,false,false
local pump,resume

local function cancel()
    generation=generation+1
    local old=timer
    timer=nil
    if old then pcall(function() old:Cancel() end) end
end

-- One timer at a time (callers cancel first); a stale callback sees a newer generation and does nothing.
local function schedule(delay,fn)
    local newTimer=P.manual.nativeRead.member(C_Timer,"NewTimer")
    if type(newTimer)~="function" then return false end
    local mine=generation
    local ok,handle=pcall(newTimer,delay,function() if mine==generation then timer=nil; fn() end end)
    if not ok then return false end
    timer=handle
    return true
end

-- The Blacklist banner frame (teal field, bronze rim); the reward shows in the medallion, its gold glow, the caption and a rim flash.
local function build()
    -- BackdropTemplate only under the WoW Forever theme: its edge is drawn by the frame itself.
    local f=CreateFrame("Frame","WhowhoAchievementBanner",UIParent,P.skin and "BackdropTemplate" or nil)
    f:Hide()
    f:SetSize(width,baseHeight+2*lineHeight)
    f:SetFrameStrata(strata)
    f:EnableMouse(true)
    f:SetScript("OnMouseUp",function(_,button)
        local name=P.manual.text(button)
        if name=="LeftButton" then AB.click() elseif name=="RightButton" then AB.dismiss() end
    end)
    f.interior=P.Material(f,"BannerInterior",margins)
    P.TintMaterial(f.interior,C.teal)
    f.rim=P.Material(f,"RimThin",margins,"BORDER")
    f.medallion=f:CreateTexture(nil,"ARTWORK")
    f.medallion:SetSize(medallion,medallion)
    f.medallion:SetPoint("LEFT",f,"LEFT",14,0)
    f.caption=P.Label(f,"","column",C.reward)
    f.title=P.Label(f,"","record",C.text)
    P.FontSize(f.title,20,"brand")
    f.rule=P.Label(f,"","small",C.muted)
    for _,label in ipairs({f.caption,f.title,f.rule}) do
        label:SetWidth(textWidth)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
    end
    f.caption:SetHeight(16)
    f.title:SetHeight(26)
    f.rule:SetWordWrap(true)
    f.rule:SetMaxLines(2)
    f.rule:SetJustifyV("TOP")
    f.rule:SetPoint("TOPLEFT",f.title,"BOTTOMLEFT",0,-4)
    f.hint=P.Label(f,"","small",C.muted)
    f.hint:SetSize(summaryTextWidth,lineHeight)
    f.hint:SetJustifyH("LEFT")
    f.hint:SetWordWrap(false)
    f.hint:SetPoint("TOPLEFT",f.title,"BOTTOMLEFT",0,-4)
    -- Summary medallions, first unlocked in front; each sits on a disc that cuts a ring where they overlap.
    f.medals,f.discs={}, {}
    for i=1,maxMedals do
        local disc=f:CreateTexture(nil,"ARTWORK",nil,7-2*i)
        disc:SetTexture(P.media.."LedgerBannerInterior.tga")
        disc:SetSize(discSize,discSize)
        P.TintMaterial(disc,C.teal)
        local medal=f:CreateTexture(nil,"ARTWORK",nil,8-2*i)
        medal:SetSize(summaryMedallion,summaryMedallion)
        disc:SetPoint("CENTER",medal,"CENTER")
        f.medals[i],f.discs[i]=medal,disc
    end
    f.slotCenter=slotLeft+slotWidth/2
    f.labels={f.caption,f.title,f.rule,f.hint}
    -- Not registered with the Blacklist banner opacity setting: always 90 %, plain lettering.
    f.interior:SetAlpha(.9)
    for _,label in ipairs(f.labels) do label:SetShadowOffset(1,-1); label:SetShadowColor(0,0,0,0) end
    P.Dress("toast",f)
    P.AchievementBannerFx.build(f)
    return f
end

-- Top center, a fixed share of the screen height from the top edge.
local function place()
    local screen=UIParent:GetHeight()
    local offset=type(screen)=="number" and screen==screen and screen>0 and screen<math.huge and screen*topFraction or 24
    frame:ClearAllPoints()
    frame:SetPoint("TOP",UIParent,"TOP",0,-offset)
end

local function artPath(row) return P.media.."Achievement-"..row.art:gsub("/","-")..".tga" end

-- Shows the pieces of one arrangement: one achievement with its rule line, or a summary of several.
local function arrange(summary)
    frame.medallion:SetShown(not summary)
    frame.caption:SetShown(not summary)
    frame.rule:SetShown(not summary)
    frame.hint:SetShown(summary)
    for i=1,maxMedals do
        frame.medals[i]:Hide()
        frame.discs[i]:Hide()
    end
    P.AchievementBannerFx.arrange(frame,summary)
    frame.title:SetWidth(summary and summaryTextWidth or textWidth)
    frame.title:ClearAllPoints()
    if summary then
        frame.title:SetPoint("TOPLEFT",frame,"TOPLEFT",summaryLeft,-(summaryHeight-(26+4+lineHeight))/2)
    else
        frame.caption:SetPoint("TOPLEFT",frame,"TOPLEFT",textLeft,-14)
        frame.title:SetPoint("TOPLEFT",frame.caption,"BOTTOMLEFT",0,-2)
    end
    P.Dress("toastArrange",frame,summary)
end

-- rows: the achievements of one banner; 2 or more make the summary.
local function paint(rows)
    local summary=#rows>1
    arrange(summary)
    if summary then
        frame.title:SetText(P.L("%d achievements earned",#rows))
        frame.hint:SetText(P.L("See the Achievements tab."))
        local n=math.min(#rows,maxMedals)
        local left=slotLeft+(slotWidth-(summaryMedallion+(n-1)*medalStep))/2
        for i=1,n do
            frame.medals[i]:SetTexture(artPath(rows[i]))
            frame.medals[i]:ClearAllPoints()
            frame.medals[i]:SetPoint("LEFT",frame,"LEFT",left+(i-1)*medalStep,0)
            frame.medals[i]:Show()
            frame.discs[i]:Show()
        end
        P.Dress("toastMedals",frame,n)
    else
        local row=rows[1]
        frame.medallion:SetTexture(artPath(row))
        frame.caption:SetText(P.L("Achievement earned"))
        frame.title:SetText(P.L(row.title))
        frame.rule:SetText(P.L(row.line or ""))
    end
    place()
end

-- The update banner: the window mascot, no unlock art.
local function paintUpdate(version)
    arrange(false)
    frame.medallion:SetTexture(P.media.."MascotBadge.tga")
    frame.caption:SetText(P.L("WhoWho updated"))
    frame.title:SetText(P.L("Version %s",version))
    frame.rule:SetText(P.L("Click to open the change log."))
    place()
end

-- Rule lines (1 or 2) as laid out; 2 when the client gives no usable number.
local function ruleLines(rule)
    local ok,n=pcall(function() return rule:GetNumLines() end)
    if not ok or type(n)~="number" or n~=n or n<1 or n==math.huge then
        local tall
        ok,tall=pcall(function() return rule:GetStringHeight() end)
        n=ok and type(tall)=="number" and tall==tall and tall>0 and tall<math.huge and math.ceil(tall/lineHeight) or 2
    end
    return math.max(1,math.min(2,math.ceil(n)))
end

-- The client skips SetText with unchanged text and lays nothing out on a frame never shown: after Show, clear and re-set.
local function settle()
    for _,label in ipairs({frame.caption,frame.title,frame.rule,frame.hint}) do
        local text=label:GetText()
        if text and text~="" then label:SetText(""); label:SetText(text) end
    end
    frame:SetHeight(frame.hint:IsShown() and summaryHeight or baseHeight+lineHeight*ruleLines(frame.rule))
end

local function release()
    busy=false
    pump()
end

local function finish()
    P.AchievementBannerFx.stop(frame)
    frame:Hide()
    shown,updating=nil,nil
    if not schedule(gapSeconds,release) then release() end
end

-- A banner is on screen and the pointer is over it.
local function over() return shown and P.manual.nativeRead.read(frame.IsMouseOver,frame)==true end

-- Right release over the banner: end it like its hold, opening nothing (the update banner stays seen).
function AB.dismiss()
    if not over() then return end
    cancel()
    finish()
end

-- Left release over the banner: end it first (a banner shown while the window opens is never hidden unseen), then open the window (allowed in combat, like the minimap button) on the Achievements page when it exists, or Settings > Change log for the update banner.
function AB.click()
    if not over() then return end
    local update,before=updating,seenBefore
    cancel()
    finish()
    local S=P.Shell
    -- Each failure is reported once; a failed or refused update click leaves the version unread, so the banner returns next login.
    local function try(fn,...)
        local ok,err=pcall(fn,...)
        if not ok then report(err) end
        return ok
    end
    local function unread() if update and before then P.db.changelogSeen=before.value end end
    if not (S and S.Open and try(S.Open)) then unread(); return end
    if update then
        local opened=false
        if S.SetSection and S.settings and try(S.SetSection,"settings") then
            -- A refused switch (editor or copy dialog open) must not move the hidden tab.
            opened=S.section=="settings" and try(S.settings.SelectTab,S.settings,"changelog")
        end
        if not opened then unread() end
    elseif S.RefreshAchievements and S.SetSection then
        try(S.SetSection,"achievements")
    end
end

-- The frame, built once. A build that throws is not retried: each try would create another global-named frame.
local function ensureFrame()
    if not frame and not broken then
        local ok,built=pcall(build)
        if ok then frame=built else broken=true end
    end
    return frame
end

-- True when the update banner is on screen (seen from then on, even if ignored). Without a timer it cannot be hidden again, so it is not shown.
local function displayUpdate()
    if not ensureFrame() or not schedule(holdSeconds,finish) then return false end
    local version=pendingUpdate
    pendingUpdate,updating=nil,version
    -- A banner pulled back and shown again keeps the first value.
    if not seenBefore or seenBefore.version~=version then seenBefore={version=version,value=P.db.changelogSeen} end
    busy=true
    shown={}
    paintUpdate(version)
    frame:Show()
    settle()
    P.AchievementBannerFx.play(frame)
    P.db.changelogSeen=version
    return true
end

-- True when the banner is on screen. Without a timer it cannot be hidden again, so it is not shown.
local function display(ids)
    if not ensureFrame() then return false end
    if not schedule(holdSeconds,finish) then return false end
    local rows,fresh={},false
    for i,id in ipairs(ids) do rows[i]=P.AchievementCatalog.byId[id]; fresh=fresh or not soundDone[id] end
    busy=true
    shown=ids
    paint(rows)
    frame:Show()
    settle()
    P.AchievementBannerFx.play(frame)
    -- On screen: from here a reload never replays them.
    for _,id in ipairs(ids) do pcall(P.Achievements.markAnnounced,id) end
    -- One sound per banner; a batch pulled back and shown again stays silent.
    local sound=P.manual.achievementSound
    if sound and fresh then
        for _,id in ipairs(ids) do soundDone[id]=true end
        pcall(sound.playUnlock)
    end
    local refresh=P.Shell and P.Shell.RefreshAchievements
    if refresh then pcall(refresh) end
    return true
end

-- Once per session: hold the catch-up ids for graceSeconds. Without a timer there is no hold.
-- Its own timer: a live banner in the grace uses the shared one. At its end a fallback wait (armed) or a busy slot pumps on its own.
local function startGrace()
    if graceStarted then return end
    graceStarted=true
    local newTimer=P.manual.nativeRead.member(C_Timer,"NewTimer")
    grace=type(newTimer)=="function" and (pcall(newTimer,graceSeconds,function()
        grace=false
        if armed then return end
        if waiting then resume() elseif not busy then pump() end
    end)) or false
end

-- The loading screen is gone: the first time starts the login grace, later ones release the loading hold.
local function ready()
    armed=false
    away=false
    startGrace()
    if waiting then resume() else pump() end
end

-- "event": a game event resumes; "poll": another banner or the notice has no event, so a timer rechecks.
local function blocked()
    if away then return "event" end
    -- UIParent hidden (Alt+Z, cinematic): a banner shown now is lost unseen.
    if P.manual.nativeRead.read(UIParent.IsVisible,UIParent)~=true then return "poll" end
    if P.manual.nativeRead.read(InCombatLockdown)~=false then return regen and "event" or "poll" end
    local B,S=P.BlacklistBanner,P.SaveReminder
    if P.NewLookNotice.waiting() or B.liveShown() or B.testShown() or S and S.shown() then return "poll" end
end

-- A slot opens: one pending achievement is a single banner, two or more make one summary.
-- In the grace the catch-up ids stay queued (its timer pumps them) and only live unlocks show.
function pump()
    if busy then return end
    local kept,ids,held={},{},{}
    for _,id in ipairs(pending) do
        if P.AchievementCatalog.byId[id] then
            kept[#kept+1]=id
            local list=grace and early[id] and held or ids
            list[#list+1]=id
        end
    end
    pending=kept
    -- The update banner is its own banner and goes first; the grace holds it like catch-up.
    local update=pendingUpdate and not grace
    if not ids[1] and not update then return end
    local kind=blocked()
    if kind then
        if kind=="poll" and not schedule(pollSeconds,resume) then return end
        busy,waiting=true,true
        return
    end
    if update then displayUpdate(); return end
    pending=held
    if not display(ids) then
        for i=#ids,1,-1 do table.insert(pending,1,ids[i]) end
    end
end

function resume()
    cancel()
    busy,waiting=false,false
    pump()
end

-- The engine listener: only queues. A free slot settles first, so unlocks of one report become one banner.
function AB.enqueue(id)
    if type(id)~="string" or not P.AchievementCatalog.byId[id] then return end
    -- Catch-up: the boot replay, or anything found before the loading screen ends (the load itself, not a player action).
    if booting or not graceStarted then early[id]=true end
    for _,queued in ipairs(pending) do if queued==id then return end end
    pending[#pending+1]=id
    if not busy and not (grace and early[id]) and not blocked() and schedule(settleSeconds,resume) then busy=true; return end
    pump()
end

-- Boot: the ids the engine replays while its listen runs (saved unannounced ones and the boot sweep) are catch-up.
function AB.listen(listen)
    booting=true
    local ok,err=pcall(listen,AB.enqueue)
    booting=false
    if not ok then error(err,0) end
end

-- The version of a new change log entry: shown once, before any achievement. The caller decides that it is new.
function AB.enqueueUpdate(version)
    if type(version)~="string" or version=="" then return end
    pendingUpdate=version
    pump()
end

-- True while a banner is settling, showing, in its gap or holding, or catch-up waits for the grace; the save reminder waits for it.
function AB.active() return busy or grace and (pending[1]~=nil or pendingUpdate~=nil) end

-- A Blacklist alert or its test banner took the stage, or the world is left: pull the banner back to the queue front until it is clear.
function AB.interrupt()
    if not shown then return end
    local ids=shown
    cancel()
    P.AchievementBannerFx.stop(frame)
    frame:Hide()
    shown=nil
    if updating then pendingUpdate,updating=updating,nil end
    for i=#ids,1,-1 do table.insert(pending,1,ids[i]) end
    busy=false
    pump()
end

function AB.install()
    if events then return end
    events=CreateFrame("Frame")
    events:SetScript("OnEvent",function(_,event)
        if event=="PLAYER_LEAVING_WORLD" then
            if armed then armed=false; cancel() end
            -- Away first: the banner pulled back must not re-show on this loading screen. Its hold would run out unseen.
            away=true
            AB.interrupt()
            return
        end
        if event=="LOADING_SCREEN_DISABLED" then
            if armed then cancel(); ready() end
            return
        end
        if event=="PLAYER_ENTERING_WORLD" then
            if armed then return end
            -- A banner on screen keeps its timer: there the entry alone releases the hold. The login grace runs on its own timer.
            if lsd and not shown then
                -- A poll, settle or gap timer would show at the entry: drop it, keep the ids, and let ready() resume.
                if timer then cancel(); busy,waiting=true,true end
                armed,away=true,true
                if schedule(fallbackSeconds,ready) then return end
                armed=false
            end
            ready()
            return
        end
        -- The fallback timer ends its own hold; a resume now would cancel it.
        if armed then return end
        if waiting then resume() else pump() end
    end)
    for _,event in ipairs({"PLAYER_LEAVING_WORLD","PLAYER_ENTERING_WORLD","LOADING_SCREEN_DISABLED","PLAYER_REGEN_ENABLED"}) do
        local ok,registered=pcall(events.RegisterEvent,events,event)
        -- Without the event a combat hold has no end signal, so it polls instead.
        if event=="PLAYER_REGEN_ENABLED" then regen=ok and registered~=false end
        -- Unproven in the client: without it the entry waits a fallback delay instead.
        if event=="LOADING_SCREEN_DISABLED" then lsd=ok and registered~=false end
    end
    -- Installed after the world was entered (late Init): no loading screen is coming.
    if P.manual.nativeRead.read(IsLoggedIn)==true then away=false; startGrace() end
    P.BlacklistBanner.onStage(AB.interrupt)
end
