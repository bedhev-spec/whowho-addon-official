-- WhoWho's page in the game's Options > AddOns: one centred column (mascot, name, tagline, version, button) that opens our own window on Settings.
-- It looks like the game's own UI on purpose: game font objects and the game's button template, none of our palette or fonts.
-- No settings live here. Nothing of Blizzard's is hooked or replaced; the page only registers itself with the public Settings API.
local P=WhowhoPreview
local G={}
P.GameOptions=G
local installed=false
local frame

-- An unreadable style, or an Enum that is missing, counts as not gamepad: the button stays.
local function gamepad()
    local read=P.manual.nativeRead.read
    local kinds=type(Enum)=="table" and Enum.InputDeviceInterfaceType
    local pad=type(kinds)=="table" and kinds.Gamepad
    if not pad or type(C_InputInterfaceStyle)~="table" then return false end
    return read(C_InputInterfaceStyle.GetCurrentStyle)==pad
end

-- Closes Blizzard's options after our window opened; never in combat, and never with unapplied settings (Close would only raise a discard popup whose buttons bring the game menu back).
local function closeBlizzard()
    local panel=SettingsPanel
    if type(panel)~="table" or type(panel.Close)~="function" then return end
    local read=P.manual.nativeRead.read
    if read(InCombatLockdown)~=false or read(panel.IsShown,panel)~=true then return end
    -- shortcut: a missing method closes as before; any answer but a readable false keeps the panel open.
    if type(panel.HasUnappliedSettings)=="function" and read(panel.HasUnappliedSettings,panel)~=false then return end
    pcall(panel.Close,panel,true)
end

-- Opens our window first: if that fails, Blizzard's panel stays as it is.
function G.click()
    local S=P.Shell
    local ok,err=pcall(S.Open)
    if not ok then P.Signals.report(err); return end
    -- A dialog over our window refuses the switch without an error.
    ok,err=pcall(S.SetSection,"settings")
    if not ok then P.Signals.report(err) end
    closeBlizzard()
end

local function refresh()
    local isPad=gamepad()
    frame.tagline:SetText(P.L("Friends, foes and run-ins"))
    frame.version:SetText(P.L("Version %s",P.version))
    frame.note:SetText(P.L(P.db.minimapButton==false and "Type /wwpreview to open WhoWho, then go to Settings."
        or "Open WhoWho from its minimap button, then go to Settings."))
    frame.button:SetText(P.L("Open settings"))
    frame.button:SetWidth(math.max(220,math.ceil(frame.button:GetFontString():GetStringWidth())+40))
    frame.button:SetShown(not isPad)
    frame.note:SetShown(isPad)
end

-- Each element hangs from the one above, centred; the column is about 440 px high around the canvas centre.
local function build()
    local f=CreateFrame("Frame",nil,UIParent)
    f:Hide()
    local mascot=f:CreateTexture(nil,"ARTWORK")
    mascot:SetSize(256,256); mascot:SetPoint("TOP",f,"CENTER",0,220); mascot:SetTexture(P.media.."MascotMain.tga")
    f.mascot=mascot
    local function line(font,above,gap)
        local text=f:CreateFontString(nil,"OVERLAY",font)
        text:SetPoint("TOP",above,"BOTTOM",0,-gap)
        return text
    end
    f.name=line("GameFontNormalHuge",mascot,8); f.name:SetText("WhoWho")
    f.tagline=line("GameFontHighlightMedium",f.name,6)
    f.version=line("GameFontHighlightMedium",f.tagline,4); f.version:SetTextColor(.6,.6,.6)
    f.button=CreateFrame("Button",nil,f,"UIPanelButtonTemplate")
    f.button:SetSize(220,40); f.button:SetPoint("TOP",f.version,"BOTTOM",0,-40)
    f.button:SetScript("OnClick",G.click)
    -- Gamepad: this sentence takes the button's place, wrapped to a fixed width.
    f.note=line("GameFontHighlightMedium",f.version,40)
    f.note:SetWidth(420); f.note:SetJustifyH("CENTER"); f.note:SetWordWrap(true)
    -- Texts are read on every show: the language and the input style can change between two shows.
    f:SetScript("OnShow",refresh)
    frame=f
    return f
end

-- Registers the page once. A missing Settings API is not an error; a throw is left to the boot step to report.
function G.install()
    if installed then return end
    if type(Settings)~="table" or type(Settings.RegisterCanvasLayoutCategory)~="function" or type(Settings.RegisterAddOnCategory)~="function" then return end
    installed=true
    local category=Settings.RegisterCanvasLayoutCategory(build(),"WhoWho")
    Settings.RegisterAddOnCategory(category)
end
G.frame=function() return frame end
