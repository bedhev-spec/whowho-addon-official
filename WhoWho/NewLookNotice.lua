-- The one-time guild leaderboard window, for everybody, after the world is entered and never in combat. Only its buttons
-- answer it: the client closes it like Escape does (full-screen panel, loss of control), so an unanswered one returns at the next login.
-- File, frame and module keep the old new-look notice's names: a renamed file would not load after a /reload update.
local P = WhowhoPreview
local C = P.colors
local L = P.L
local N = {}
P.NewLookNotice = N
local NAME = "WhowhoPreviewNewLookNotice"
local WIDTH, MARGIN, BAND, SIGN, BUTTONS = 390, 18, 56, 28, 32
local ROW_GAP, BELOW_ROWS = 10, 16 + BUTTONS + 16 -- gap, buttons and bottom margin
local frame, rows, rowsTop, waiter, pending
local function stopMoving(f) f:StopMovingOrSizing(); f:SetUserPlaced(false) end -- the place is not saved
-- The band and its line, inside the outline: 1 px in, or 8 px where the Forever art lies.
local function header(f)
    local forever = f.skinSurface ~= nil
    local inset = forever and 8 or 1
    local head = CreateFrame("Frame", nil, f); head:SetClipsChildren(true)
    head:SetPoint("TOPLEFT", inset, -inset); head:SetPoint("TOPRIGHT", -inset, -inset); head:SetHeight(BAND + 1)
    if forever then
        P.Paint(head, C.header)
    else
        -- The whole window's cut fill, clipped to the header: the corners stay cut.
        local band = P.Material(head, "DialogFill", {20, 20, 20, 20})
        band:ClearAllPoints(); band:SetAllPoints(f); P.SetPaletteTint(band, C.header)
    end
    local line = head:CreateTexture(nil, "BORDER")
    line:SetHeight(1); line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT"); P.SetPaletteFill(line, forever and C.teal or C.copper) -- Forever: copper is the captions' bright gold, teal its bronze
    local medal = head:CreateTexture(nil, "ARTWORK"); medal:SetSize(44, 44); medal:SetPoint("LEFT", MARGIN - inset, 0)
    medal:SetTexture(P.media .. "Achievement-friend-fellowship.tga")
    local title = P.Label(head, L("Guild leaderboard"), "record", C.text)
    title:SetPoint("LEFT", medal, "RIGHT", 12, 0); title:SetWidth(WIDTH - 2 * MARGIN - 56)
    title:SetJustifyH("LEFT"); title:SetWordWrap(true)
    return inset + BAND + 1
end
local function row(f, sign, text, above)
    local line = P.Label(f, L(text), "body", C.body)
    line:SetWidth(WIDTH - 2 * MARGIN - SIGN); line:SetJustifyH("LEFT"); line:SetWordWrap(true)
    if above then line:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -ROW_GAP)
    else line:SetPoint("TOPLEFT", MARGIN + SIGN, -rowsTop) end
    sign:SetPoint("CENTER", line, "TOPLEFT", 8 - SIGN, -8)
    return line
end
local function build(parent)
    local f = P.CreateDialog(parent, NAME)
    f:SetSize(WIDTH, 224); f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetMovable(true); f:SetClampedToScreen(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", stopMoving)
    f:HookScript("OnHide", stopMoving)
    rowsTop = header(f) + 14
    local first = row(f, P.Glyph(f, "trophy", 16, C.reward), "New tab Guild > Leaderboard: who leads in Friends, Blacklist and achievements?")
    local second = row(f, P.Glyph(f, "friends", 16, C.muted), "Shares your totals, never the names on your lists.", first)
    local mascot = f:CreateTexture(nil, "ARTWORK"); mascot:SetSize(18, 18); mascot:SetTexture(P.media .. "MascotBadge.tga")
    rows = {first, second, row(f, mascot, "Time to share the addon with your guild!", second)}
    local function answer(share)
        return function()
            P.GuildLeaderboard.consent(share)
            f:Hide()
        end
    end
    local no = P.Button(f, L("Disable"), 112, BUTTONS, answer(false))
    no:SetPoint("BOTTOMLEFT", MARGIN, 16); P.RoundButton(no)
    local keep = P.Button(f, L("Keep it"), 112, BUTTONS, answer(true))
    keep:SetPoint("BOTTOMRIGHT", -MARGIN, 16); P.RoundButton(keep, true)
    P.ButtonIcon(keep, "online", 16)
    keep:SetWidth(WIDTH - 2 * MARGIN - 8 - no:GetWidth())
    frame = f
end
local function inCombat()
    return P.manual.nativeRead.read(InCombatLockdown) ~= false
end
local function unregister(event) pcall(waiter.UnregisterEvent, waiter, event) end
local function register(event)
    local ok, registered = pcall(waiter.RegisterEvent, waiter, event)
    return ok and registered ~= false
end
-- True while the window is up or may still come; false once it is closed or cannot come.
function N.waiting()
    return (frame ~= nil and frame:IsShown()) or pending == true
end
local function show()
    pending = false
    unregister("PLAYER_REGEN_ENABLED")
    -- A built window was shown already: closed without an answer, it stays closed for the session.
    if frame or P.db.leaderboardNoticeSeen then return end
    -- CreateDialog hides only near its end: the holder lets a build that throws midway leave nothing visible.
    local holder = CreateFrame("Frame", nil, UIParent); holder:SetAllPoints(UIParent)
    if not P.Signals.try(build, holder) then holder:Hide(); return end
    frame:Show()
    -- The text height is read once shown: every language fits without a gap.
    local height = rowsTop + ROW_GAP * (#rows - 1) + BELOW_ROWS
    for _, line in ipairs(rows) do height = height + math.ceil(line:GetStringHeight()) end
    frame:SetHeight(height)
end
-- One tick after the world is entered; in combat the window waits for its end.
local function arrive()
    if not inCombat() then return show() end
    pending = register("PLAYER_REGEN_ENABLED")
end
-- At world entry the client closes every open window: showing one tick later comes after that, whichever handler runs first.
local function nextTick()
    local after = P.manual.nativeRead.member(C_Timer, "After")
    pending = true
    if type(after) ~= "function" or not P.Signals.try(after, 0, arrive) then pending = false end
end
function N.start()
    -- No leaderboard after an update applied with /reload: nothing to tell, nothing marked.
    if not P.GuildLeaderboard or P.db.leaderboardNoticeSeen then return end
    -- Once a session, also after a failed build or an answerless close.
    if waiter then return end
    -- shortcut: without its events or its timer the window does not come; it returns next login.
    waiter = CreateFrame("Frame")
    waiter:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_ENTERING_WORLD" then
            unregister(event); nextTick()
        elseif not inCombat() then show() end
    end)
    -- Started after the world was entered (late Init): the event does not come again.
    if P.manual.nativeRead.read(IsLoggedIn) == true then return nextTick() end
    pending = register("PLAYER_ENTERING_WORLD")
end
