-- WhoWho's page in the game's Options > AddOns: mascot, version and one button that opens our own window on Settings.
-- No settings live here. Nothing of Blizzard's is hooked or replaced; the page only registers itself with the public Settings API.
local P=WhowhoPreview
local G={}
P.GameOptions=G
local C=P.colors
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
    frame.name:SetText("WhoWho")
    frame.version:SetText(P.L("Version %s",P.version))
    frame.note:SetText(isPad and P.L("Open WhoWho from its minimap button, then go to Settings.") or P.L("WhoWho's settings are in its own window."))
    frame.button.label:SetText(P.L("Open WhoWho settings"))
    P.FitButton(frame.button)
    frame.button:SetShown(not isPad)
end

local function build()
    local f=CreateFrame("Frame",nil,UIParent)
    f:Hide()
    local mascot=f:CreateTexture(nil,"ARTWORK")
    mascot:SetSize(96,96); mascot:SetPoint("TOPLEFT",f,"TOPLEFT",24,-24); mascot:SetTexture(P.media.."MascotMain.tga")
    f.name=P.Label(f,"","page"); f.name:SetPoint("TOPLEFT",mascot,"TOPRIGHT",16,-14); f.name:SetJustifyH("LEFT")
    f.version=P.Label(f,"","body",C.muted); f.version:SetPoint("TOPLEFT",f.name,"BOTTOMLEFT",0,-6); f.version:SetJustifyH("LEFT")
    -- Two anchors give the line its width, so it wraps inside whatever canvas Blizzard gives.
    f.note=P.Label(f,"","body"); f.note:SetJustifyH("LEFT")
    f.note:SetPoint("TOPLEFT",mascot,"BOTTOMLEFT",0,-20); f.note:SetPoint("TOPRIGHT",f,"TOPRIGHT",-24,-140)
    f.button=P.Button(f,"",1,32,G.click); P.RoundButton(f.button,true)
    f.button:SetPoint("TOPLEFT",f.note,"BOTTOMLEFT",0,-16)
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
