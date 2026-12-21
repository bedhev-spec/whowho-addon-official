-- Exercise native tooltip callback ownership against the manual TOC and real address book.
local root = arg[1] or "."
local H = dofile(root .. "/tests/addon/harness.lua")
local config = {region=3, time=100}
local p, s, e = H.fresh(root, nil, nil, config)
local name, guid, isPlayer, safe, combat = "Élodie Pâlemont", "g1", true, true, false
local callback, primary, forbidden
local lines, registrations, nameReads = {}, 0, 0
e.Enum = {TooltipDataType={Unit=2}}
e.TooltipDataProcessor = {AddTooltipPostCall=function(kind, handler)
    assert(kind == 2)
    registrations = registrations + 1
    callback = handler
end}
e.UnitExists = function(token) return token == "mouseover" end
e.UnitIsPlayer = function() return isPlayer end
e.InCombatLockdown = function() return combat end
e.C_Secrets = {ShouldUnitIdentityBeSecret=function() return not safe end}
e.GetUnitName = function(token, complete)
    assert(token == "mouseover" and complete and safe and isPlayer)
    nameReads = nameReads + 1
    return name
end
e.UnitGUID = function() return guid end
local tooltip = e.GameTooltip
local nativeHook = tooltip.HookScript
tooltip.IsForbidden = function() return forbidden or false end
tooltip.GetPrimaryTooltipData = function() return primary end
local chromeCalls = 0
local function chrome() chromeCalls = chromeCalls+1 end
tooltip.GetPrimaryTooltipInfo = function() end
tooltip.IsAnchoringRestricted = function() return false end
tooltip.IsAnchoringSecret = function() return false end
tooltip.HookScript = chrome
tooltip.AddLine = function(self, label, r, g, b)
    assert(self == e.GameTooltip)
    lines[#lines+1] = {label, r, g, b}
    callback(self, primary)
end
e.hooksecurefunc = function(target)
    if target == tooltip then chrome() end
end

s:event("ADDON_LOADED", "WhoWho")
p.manual.playerTooltip.install()
assert(registrations == 1)
local preference = p.manual.playerTooltip
assert(preference.available() and preference.enabled() and p.db.tooltipMembership == true)
local store = p.manual.store
local function add(fullName, membership, resolved, savedGuid, region)
    return assert(store.add({
        fullName=fullName, membership=membership,
        identityState=resolved and "resolved" or "unresolved",
        region=resolved and (region or 3) or nil, guid=savedGuid,
        reasonIds=membership=="blacklist" and {"griefing"} or nil,
    }, 100))
end
local friend = add(name, "friend", true, guid)
local blacklisted = add("Alden Vale", "blacklist", true, "g2")
add("Far North", "friend", true, "g9", 4)
add("Élodie", "friend", false)

local function show(data, frame, usePrimary)
    lines = {}
    primary = data
    callback(frame or tooltip, usePrimary == false and {guid=data.guid} or data)
    return lines[1]
end
local function expect(label, color, second)
    local line = show({guid=guid})
    assert(line and #lines == (second and 2 or 1) and line[1] == label)
    for index=1,3 do assert(line[index+1] == color[index]) end
    if second then -- the second line is plain text in the same colour
        assert(lines[2][1] == second)
        for index=1,3 do assert(lines[2][index+1] == color[index]) end
    end
end
local function language(code) e.GetLocale = function() return code end; p.InitLanguage() end
-- Reason lists split after the first reason: label + r1, then r2 and a "+N" for the rest.
local reasonCases = {
    {{"ninja_looting"}, "Blacklisted · Ninja looting", nil, "Sur liste noire · Vol de butin", nil},
    {{"ninja_looting", "griefing"}, "Blacklisted · Ninja looting", "Griefing", "Sur liste noire · Vol de butin", "Comportement nuisible"},
    {{"ninja_looting", "griefing", "other"}, "Blacklisted · Ninja looting", "Griefing · +1", "Sur liste noire · Vol de butin", "Comportement nuisible · +1"},
    {{"ninja_looting", "griefing", "other", "spam"}, "Blacklisted · Ninja looting", "Griefing · +2", "Sur liste noire · Vol de butin", "Comportement nuisible · +2"},
}
local function expectReasonCases(setIds)
    for _, case in ipairs(reasonCases) do
        setIds(case[1])
        language("enUS"); expect(case[2], p.colors.deleteGlyph, case[3])
        language("frFR"); expect(case[4], p.colors.deleteGlyph, case[5])
    end
    language("enUS")
end
expect("Friend", p.colors.online)
assert(#tooltip.children == 0)
expect("Friend", p.colors.online) -- native rebuild starts with a fresh set of lines
assert(not show({guid="g2"})) -- a different tooltip cannot borrow mouseover identity
assert(not show({guid=guid}, {}))
assert(not show({guid=guid}, tooltip, false))
assert(not show({guid=s.secret}))
do -- A lowercase-typed Friend still gets the badge for the capitalized world name.
    local oldName, oldGuid, reads = name, guid, nameReads
    add("case west", "friend", true, "g7"); name, guid = "Case West", "g7"
    expect("Friend", p.colors.online)
    name, guid, nameReads = oldName, oldGuid, reads
end
assert(not show(s.secret))
assert(not show({})) -- primary data without a unit identity
name, guid = "Alden Vale", "g2"
expect("Blacklisted · Griefing", p.colors.deleteGlyph)
assert(store.edit(blacklisted.id, {reasonIds={"ninja_looting", "griefing"}}, 100))
expect("Blacklisted · Ninja looting", p.colors.deleteGlyph, "Griefing")
assert(store.edit(blacklisted.id, {reasonIds={"ninja_looting", "griefing", "other"}}, 100))
expect("Blacklisted · Ninja looting", p.colors.deleteGlyph, "Griefing · +1")
expectReasonCases(function(ids) assert(store.edit(blacklisted.id, {reasonIds=ids}, 100)) end)
assert(store.edit(blacklisted.id, {reasonIds={"ninja_looting", "griefing", "other"}}, 100))
local find, findByGuid = store.find, store.findByGuid
local function bare(record, issue)
    if record then record.reasonIds = nil end
    return record, issue
end
store.find = function(...) return bare(find(...)) end
store.findByGuid = function(...) return bare(findByGuid(...)) end -- the GUID is looked up first
expect("Blacklisted", p.colors.deleteGlyph) -- older entries may lack reasons
language("frFR"); expect("Sur liste noire", p.colors.deleteGlyph); language("enUS")
store.find, store.findByGuid = find, findByGuid
name, guid = "Unknown Person", "g2"
-- Rule change: the GUID decides first, as in the Group pane, so the saved player is labelled under any name.
expect("Blacklisted · Ninja looting", p.colors.deleteGlyph, "Griefing · +1")
name, guid = "Unknown", "g2"
assert(not show({guid=guid}), "a one-part name never resolves, even with a saved GUID")
name, guid = "Alden Vale", "different"
assert(not show({guid=guid})) -- same name with conflicting GUID
name, guid = "Name Only", "first"
local nameOnly = add(name, "blacklist", true)
expect("Blacklisted · Griefing", p.colors.deleteGlyph)
local ledger = p.manual.encounterLedger
local observation = assert(ledger.start({id=nameOnly.id,name=name,guid=guid},3,100))
ledger.observe(observation,true,false,0,"Durotar")
guid="replacement"
assert(not show({guid=guid}),"a different GUID cannot inherit the tooltip from an active observation")
ledger.stop(observation,0)
assert(not show({guid=guid}),"a different GUID cannot inherit the tooltip from retained history")
guid="first"
expect("Blacklisted · Griefing", p.colors.deleteGlyph)
guid="replacement"
local serverTime=e.GetServerTime
config.time=100+30*86400
e.GetServerTime=function() return nil end
assert(not show({guid=guid}),"unreadable current time keeps existing GUID evidence")
e.GetServerTime=serverTime
expect("Blacklisted · Griefing", p.colors.deleteGlyph)
assert(#e.WhowhoEncounterDB.regions[3]==1,"the expiry cutoff applies before the tooltip archive is physically trimmed")
config.time=100
name, guid = "Alden Vale", "g2"
forbidden = true; assert(not show({guid=guid})); forbidden = false
do -- in combat the text lines still show for a readable identity; a hidden one gives nothing and no report
    local reports, handler = 0, s.errorHandler
    s.errorHandler = function() reports = reports + 1 end
    combat = true
    expect("Blacklisted · Ninja looting", p.colors.deleteGlyph, "Griefing · +1")
    forbidden = true; assert(not show({guid=guid}), "a forbidden tooltip gets no line in combat"); forbidden = false
    safe = false; assert(not show({guid=guid}), "a hidden identity gets no line in combat"); safe = true
    isPlayer = false; assert(not show({guid=guid})); isPlayer = true
    local realName = name
    name = s.secret; assert(not show({guid=guid}), "a secret name gets no line in combat"); name = realName
    guid = s.secret; assert(not show({guid=guid}), "a secret GUID gets no line in combat"); guid = "g2"
    assert(not show({guid=s.secret}), "secret tooltip GUID gets no line in combat")
    combat = false
    s.errorHandler = handler
    assert(reports == 0, "hidden identities in combat report nothing")
end
local before = nameReads
safe = false; assert(not show({guid=guid})); safe = true
isPlayer = false; assert(not show({guid=guid})); isPlayer = true
assert(nameReads == before)
name, guid = "Élodie", "g1"; assert(not show({guid=guid}))
name, guid = "Far North", "g9"; assert(not show({guid=guid}))
name, guid = "Élodie Pâlemont", "g1"
assert(store.move(friend.id, "blacklist", 100, {"griefing"}))
expect("Blacklisted · Griefing", p.colors.deleteGlyph)
assert(store.delete(friend.id, 3, name, guid))
assert(not show({guid=guid}))
-- Guild Blacklist: labels players with no Friend or Personal record
local G = p.GuildBlacklist
local bannerLookup = G.bannerLookup
-- guildState mirrors the real lookup: "ready" closure, "unknown" (nil,nil,true), "none" (nil); flipAt turns it unknown on that call.
local guildState, calls, flipAt = "ready", 0, nil
local guildOnlyIds = {"ninja_looting"}
local function fakeLookup(region)
    calls = calls + 1
    if flipAt and calls >= flipAt then guildState = "unknown" end
    if region ~= 3 then return end
    if guildState == "unknown" then return nil, nil, true end
    if guildState == "none" then return end
    return function(who)
        if who == "Guild Only" then return "k:guildonly", "Ninja looting", guildOnlyIds end
        if who == "Alden Vale" then return "k:alden", "Spam", {"spam"} end
        if who == "Guild Two" then return "k:guildtwo", "Ninja looting", {"ninja_looting"} end
    end
end
G.bannerLookup = fakeLookup
name, guid = "Guild Only", "gg"
expect("Blacklisted · Ninja looting", p.colors.deleteGlyph)
combat = true; expect("Blacklisted · Ninja looting", p.colors.deleteGlyph); combat = false -- the Guild line shows in combat too
guildState = "unknown"
assert(not show({guid=guid}), "no label while guild membership is unsettled")
guildState = "ready"
name, guid = "Nobody Known", "g5"
assert(not show({guid=guid}), "a settled guild list does not label players it does not list")
name, guid = "Alden Vale", "different"
assert(not show({guid=guid}), "a conflicting identity gets no Guild fallback")
name, guid = "Guild Only", "gg"
calls, flipAt = 0, 2
assert(not show({guid=guid}), "a Guild row lost before AddLine adds no line")
calls, flipAt, guildState = 0, nil, "ready"
name, guid = "Alden Vale", "g2"
expect("Blacklisted · Ninja looting", p.colors.deleteGlyph, "Griefing · +1") -- Personal record wins over Guild
local friendRow = add("Guild Only", "friend", true, "gg")
name, guid = "Guild Only", "gg"
expect("Friend", p.colors.online)
combat = true; expect("Friend", p.colors.online); combat = false -- a Friend shows in combat too
assert(store.delete(friendRow.id, 3, name, guid))
preference.setEnabled(false)
assert(not show({guid=guid}), "toggle off hides the Guild label")
preference.setEnabled(true)
name, guid = "Guild Only", "gg"
expectReasonCases(function(ids) guildOnlyIds = ids end)
guildOnlyIds = {}
expect("Blacklisted", p.colors.deleteGlyph) -- a Guild row without valid reasons keeps one line
language("frFR"); expect("Sur liste noire", p.colors.deleteGlyph); language("enUS")
guildOnlyIds = {"ninja_looting"}
G.bannerLookup = bannerLookup
name, guid = "Alden Vale", "g2"
local addLine = tooltip.AddLine
tooltip.AddLine = function() error("unavailable") end
local reported, defaultHandler = {}, s.errorHandler
s.errorHandler = function(err) reported[#reported+1] = err end
assert(not show({guid=guid}))
assert(#reported == 1 and tostring(reported[1]):find("unavailable"), "a throwing annotation reaches the error handler")
for _ = 1, 50 do show({guid=guid}) end
assert(#reported >= 2 and #reported < 10, "a persistent throw backs off")
s.errorHandler = defaultHandler
tooltip.AddLine = addLine
expect("Blacklisted · Ninja looting", p.colors.deleteGlyph, "Griefing · +1")
do -- unit frame hover: tooltip built for "target" while "mouseover" is absent or stale
    local units = {}
    local exists, getName, getGuid = e.UnitExists, e.GetUnitName, e.UnitGUID
    e.UnitExists = function(t) return units[t] ~= nil end
    local tokenNameReads = {}
    e.GetUnitName = function(t) tokenNameReads[t] = (tokenNameReads[t] or 0) + 1; return units[t] and units[t][1] end
    e.UnitGUID = function(t) return units[t] and units[t][2] end
    local alden, other, friendUnit = {"Alden Vale", "g2"}, {"Far North", "g9"}, {"Kind Soul", "g5"}
    local function blacklistShown() local l = show({guid="g2"}); return l and l[1] == "Blacklisted · Ninja looting" and lines[2] and lines[2][1] == "Griefing · +1" end
    units = {target=alden}
    assert(blacklistShown(), "portrait first hover: mouseover absent, target matches")
    assert(#lines == 2)
    units = {mouseover=alden, target=alden}
    assert(blacklistShown() and #lines == 2, "health bar hover")
    tokenNameReads = {}
    units = {mouseover=other, target=alden}
    assert(blacklistShown(), "stale mouseover on another player, target matches")
    assert(not tokenNameReads.mouseover, "different readable GUID is rejected before the identity read")
    tokenNameReads = {}
    units = {mouseover={"Some Creature", "Creature-0-1-2-3-4-5"}, target=alden}
    assert(blacklistShown() and not tokenNameReads.mouseover, "non-player GUID is rejected before the identity read")
    units = {mouseover=alden}
    assert(blacklistShown(), "plain mouseover")
    units = {mouseover=alden, target=other}
    assert(blacklistShown(), "order independence")
    units = {mouseover=other, target=other}
    assert(not show({guid="g2"}), "tooltip guid matches neither unit")
    add("Kind Soul", "friend", true, "g5")
    units = {target=friendUnit}
    local friendLine = show({guid="g5"})
    assert(friendLine and friendLine[1] == "Friend")
    units = {target={"Stranger Nobody", "g77"}}
    assert(not show({guid="g77"}), "non-saved player unaffected")
    assert(not show({guid="g2"}), "no styling leak to the next tooltip")
    units = {target=alden}
    combat = true; assert(blacklistShown(), "a target-resolved tooltip shows in combat"); combat = false
    units = {target={"Alden Vale", s.secret}}
    assert(not show({guid="g2"}), "secret target GUID gives no styling")
    units = {target=alden}
    safe = false; assert(not show({guid="g2"}), "unsafe target identity gives no styling"); safe = true
    -- raid/party frame hover: GetUnit token resolves while mouseover is stale and nothing is targeted
    local getInfo, args = tooltip.GetPrimaryTooltipInfo, {"raid5"}
    tooltip.GetPrimaryTooltipInfo = function() return {getterName="GetUnit", getterArgs=args} end
    units = {raid5=alden, mouseover=other}
    assert(blacklistShown(), "raid frame hover with stale mouseover and no target")
    units = {raid5=alden}
    assert(blacklistShown(), "raid frame hover with absent mouseover")
    units = {raid5=friendUnit}
    local frameFriend = show({guid="g5"})
    assert(frameFriend and frameFriend[1] == "Friend", "raid frame hover labels a Friend")
    units = {raid5=other, mouseover=other}
    assert(not show({guid="g2"}), "frame token with another GUID gives no line")
    units = {raid5={"Alden Vale", s.secret}}
    assert(not show({guid="g2"}), "secret frame token GUID gives no line")
    units = {raid5=alden}
    combat = true; assert(blacklistShown(), "a frame-token tooltip shows in combat"); combat = false
    args = {"mouseover"}; units = {mouseover=alden}
    assert(blacklistShown() and #lines == 2, "mouseover as frame token is not duplicated")
    args = {s.secret}; units = {raid5=alden, target=alden}
    assert(blacklistShown(), "secret frame token falls back to target")
    args = {"raid5"}; units = {raid5=alden}
    for _, bad in ipairs({s.secret, "", 5, {}}) do
        args = {bad}
        assert(not show({guid="g2"}), "unusable frame token gives no line")
    end
    for _, bad in ipairs({s.secret, "raid5", 5}) do
        args = bad
        assert(not show({guid="g2"}), "unusable getterArgs gives no line")
    end
    args = {"raid5"}
    tooltip.GetPrimaryTooltipInfo = function() return {getterName="GetWorldCursor", getterArgs=args} end
    assert(not show({guid="g2"}), "frame token ignored for a non-GetUnit getter")
    tooltip.GetPrimaryTooltipInfo = function() return {getterName="GetUnit", getterArgs=args} end
    units = {raid5=alden, target=alden}
    assert(blacklistShown(), "frame token plus target both match")
    do -- real secret strings: never compared, never an error, fall back to the old tokens
        local isSecret, secretStr, errors = e.issecretvalue, nil, 0
        e.issecretvalue = function(v) return (secretStr ~= nil and v == secretStr) or isSecret(v) end
        local handler = s.errorHandler
        s.errorHandler = function() errors = errors + 1 end
        local info = {getterName="GetUnit", getterArgs={"raid5"}}
        tooltip.GetPrimaryTooltipInfo = function() return info end
        units = {raid5=alden}
        secretStr = "raid5"
        assert(not show({guid="g2"}), "secret frame token string gives no line")
        secretStr = "GetUnit"
        assert(not show({guid="g2"}), "secret getterName string gives no line")
        units = {raid5=alden, target=alden}
        assert(blacklistShown(), "secret getterName falls back to target")
        secretStr = nil
        info = s.secret
        units = {raid5=alden}
        assert(not show({guid="g2"}), "secret info table gives no line")
        assert(errors == 0, "secret reads raise no error")
        s.errorHandler, e.issecretvalue = handler, isSecret
    end
    do -- frame token goes first; "mouseover" or "target" as the token is not read twice
        local reads, base = {}, e.UnitGUID
        e.UnitGUID = function(t) reads[t] = (reads[t] or 0) + 1; return base(t) end
        tooltip.GetPrimaryTooltipInfo = function() return {getterName="GetUnit", getterArgs=args} end
        args = {"raid5"}; units = {raid5=alden, target=alden, mouseover=other}
        assert(blacklistShown() and reads.raid5 and not reads.target and not reads.mouseover,
            "frame token is tried before mouseover and target")
        reads = {}; args = {"mouseover"}; units = {mouseover=other}
        assert(not show({guid="g2"}) and reads.mouseover == 1, "mouseover as frame token is read once")
        reads = {}; args = {"target"}; units = {mouseover=other, target=other}
        assert(not show({guid="g2"}) and reads.target == 1, "target as frame token is read once")
        e.UnitGUID = base
    end
    tooltip.GetPrimaryTooltipInfo = getInfo
    e.UnitExists, e.GetUnitName, e.UnitGUID = exists, getName, getGuid
end
for swapAt=1,4 do -- identity replaced at any GUID read, including the cheap pre-read
    local reads = 0
    e.UnitGUID = function()
        reads = reads + 1
        return reads == swapAt and "replaced" or guid
    end
    assert(not show({guid=guid}), swapAt)
end
for swapAt=1,4 do -- tooltip replacement during the identity reads
    local reads = 0
    e.UnitGUID = function()
        reads = reads + 1
        if reads == swapAt then primary = {guid="unrelated-tooltip"} end
        return guid
    end
    assert(not show({guid=guid}), swapAt)
end
e.UnitGUID = function() return guid end
config.region = 4
assert(not show({guid=guid}))
config.region = 3

expect("Blacklisted · Ninja looting", p.colors.deleteGlyph, "Griefing · +1")
callback(tooltip, {guid="appended"})
assert(#lines == 2 and chromeCalls == 0 and #tooltip.children == 0)
assert(store.move(blacklisted.id, "friend", 100))
expect("Friend", p.colors.online)

e.SlashCmdList.WHOWHOPREVIEW()
local shell = p.Shell
shell.nav.settings:Click()
local toggle = shell.tooltipMembership
assert(shell.settingsTabs.alerts.selected and toggle:IsVisible() and toggle:IsEnabled() and toggle:GetChecked())
assert(shell.testBannerButton:IsVisible() and not shell.automaticTarget:IsVisible() and not shell.scaleSlider:IsVisible())
shell.settingsTabs.friends:Click()
assert(shell.automaticTarget:IsVisible() and shell.automaticMouseover:IsVisible()
    and not shell.automaticNameplates:IsVisible() and shell.relogRefresh:IsVisible())
assert(not toggle:IsVisible() and not shell.testBannerButton:IsVisible() and not shell.scaleSlider:IsVisible())
shell.settingsTabs.general:Click()
assert(shell.scaleSlider:IsVisible() and shell.skipDeleteConfirmation:IsVisible()
    and shell.automaticNameplates:IsVisible())
assert(not shell.automaticTarget:IsVisible() and not toggle:IsVisible())
shell.settingsTabs.alerts:Click()
expect("Friend", p.colors.online)
toggle:Click()
before = nameReads
assert(not toggle:GetChecked() and not toggle.selected and p.db.tooltipMembership == false)
assert(not show({guid=guid}) and nameReads == before)
assert(chromeCalls == 0 and #tooltip.children == 0)

local slice = e.CreateFrame("Frame", nil, tooltip)
local nativeEdge = slice:CreateTexture()
local nativeStatusBar = e.CreateFrame("StatusBar", nil, tooltip)
nativeEdge:SetVertexColor(.8,.7,.6,1)
tooltip.NineSlice = slice
slice:SetFrameLevel(3)
local layout, getter = "TooltipDefaultLayout", "GetWorldCursor"
local anchorSecret, clearHandler, reanchor
slice.GetFrameLayoutType = function() return layout end
slice.IsAnchoringRestricted = function() return false end
slice.IsAnchoringSecret = function() return anchorSecret == true end
tooltip.GetPrimaryTooltipInfo = function() return {getterName=getter,tooltipData=primary} end
tooltip.HookScript = nativeHook
tooltip.ClearHandlerInfo = function() end
e.hooksecurefunc = function(target, method, fn)
    assert(target==tooltip and method=="ClearHandlerInfo" and clearHandler==nil)
    clearHandler=fn
end
local owned
local layoutSizes = {
    TopLeftCorner={10,12}, TopRightCorner={11,13}, BottomLeftCorner={14,15}, BottomRightCorner={16,17},
    TopEdge={30,6}, BottomEdge={31,7}, LeftEdge={5,40}, RightEdge={4,41},
}
local function applyLayout(frame, layoutName)
    assert(frame~=slice and layoutName==layout)
    owned=frame
    for _,pieceName in ipairs({"TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
        "TopEdge", "BottomEdge", "LeftEdge", "RightEdge", "Center"}) do
        local piece=frame[pieceName] or frame:CreateTexture()
        piece.GetAtlas=function() return pieceName end
        piece.SetDesaturated=function(self,value) self.desaturated=value end
        frame[pieceName]=piece
        local size=layoutSizes[pieceName]
        if size then piece:SetSize(size[1], size[2]) end -- a layout apply resets each piece to its atlas size
    end
    if reanchor then reanchor() end
end
local function expectRim(r,g,b)
    assert(owned:IsShown() and owned:GetParent()==tooltip and owned.allPoints==slice and owned:GetFrameLevel()==4)
    assert(not owned.EnableMouseArgs[1] and not owned.EnableMouseWheelArgs[1] and not owned.Center:IsShown())
    assert(#owned.children==9)
    for _,piece in ipairs(owned.children) do
        if piece~=owned.Center then
            local color=piece.vertexColor
            assert(piece.desaturated and color[1]==r/255 and color[2]==g/255 and color[3]==b/255 and color[4]==1)
        end
    end
    assert(nativeEdge.vertexColor[1]==.8 and nativeStatusBar:GetParent()==tooltip and chromeCalls==0)
end
-- Border tints are the group browser's marks, read from the palette so a palette change is caught by value.
for index, value in ipairs({47/255,203/255,79/255}) do assert(p.colors.tooltipFriendRim[index]==value) end
for index, value in ipairs({224/255,60/255,49/255}) do assert(p.colors.tooltipBlacklistRim[index]==value) end

toggle:Click()
expect("Friend", p.colors.online) -- no NineSliceUtil: line fallback
assert(not owned)
e.NineSliceUtil = {ApplyLayoutByName=applyLayout}
anchorSecret=true; expect("Friend", p.colors.online); assert(not owned); anchorSecret=false
getter="GetItem"; expect("Friend", p.colors.online); assert(not owned); getter="GetWorldCursor"
combat = true; anchorSecret = true; expect("Friend", p.colors.online)
assert(owned == nil and clearHandler == nil, "secret anchoring in combat creates no border")
anchorSecret = false; combat = false
do -- the first creation of the rim can happen in combat
    combat = true; expect("Friend", p.colors.online); expectRim(47,203,79)
    assert(clearHandler, "the clear hooks are installed when the rim is created in combat")
    combat = false
end
expect("Friend", p.colors.online); expectRim(47,203,79)
do -- the border is one physical pixel thicker and its inner edge stays where the NineSlice put it
    local factor = 0.5
    local reports, handler = 0, s.errorHandler
    s.errorHandler = function() reports = reports + 1 end
    local grows = { -- which dimensions of each piece are its thickness
        TopLeftCorner="WH", TopRightCorner="WH", BottomLeftCorner="WH", BottomRightCorner="WH",
        TopEdge="H", BottomEdge="H", LeftEdge="W", RightEdge="W",
    }
    local function expectPixel(px)
        assert(owned.allPoints == nil and #owned.points == 2, "the border is anchored by two corners, not SetAllPoints")
        local a, b = owned.points[1], owned.points[2]
        assert(a[1] == "TOPLEFT" and a[2] == slice and a[3] == "TOPLEFT" and a[4] == -px and a[5] == px, "outer edge 1 pixel past the NineSlice")
        assert(b[1] == "BOTTOMRIGHT" and b[2] == slice and b[3] == "BOTTOMRIGHT" and b[4] == px and b[5] == -px)
        for name, size in pairs(layoutSizes) do
            local w, h = owned[name].width, owned[name].height
            assert(w == size[1] + (grows[name]:find("W") and px or 0), name .. " width")
            assert(h == size[2] + (grows[name]:find("H") and px or 0), name .. " height")
        end
    end
    local function expectPlain()
        assert(owned.allPoints == slice and #owned.points == 0, "no readable pixel size: the NineSlice's own border")
        for name, size in pairs(layoutSizes) do assert(owned[name].width == size[1] and owned[name].height == size[2], name .. " unchanged") end
    end
    local rawLayout, rawScale = layout, tooltip.scale
    e.PixelUtil = {GetPixelToUIUnitFactor=function() return factor end}
    expect("Friend", p.colors.online); expectPixel(factor)
    expect("Friend", p.colors.online); expectPixel(factor) -- a second show grows from the layout's sizes, not from the grown ones
    tooltip:SetScale(0.8); expect("Friend", p.colors.online); expectPixel(factor / 0.8)
    tooltip:SetScale(2); expect("Friend", p.colors.online); expectPixel(factor / 2)
    tooltip:SetScale(rawScale)
    layout = "TooltipDefaultDarkLayout"; expect("Friend", p.colors.online); expectPixel(factor) -- a fresh layout apply grows again
    layout = rawLayout; expect("Friend", p.colors.online)
    for _, bad in ipairs({0, -1, math.huge, 0/0, "1", s.secret}) do
        e.PixelUtil = {GetPixelToUIUnitFactor=function() return bad end}
        expect("Friend", p.colors.online); expectPlain()
    end
    e.PixelUtil = {GetPixelToUIUnitFactor=function() error("native failure") end}
    expect("Friend", p.colors.online); expectPlain()
    e.PixelUtil = {}
    expect("Friend", p.colors.online); expectPlain()
    e.PixelUtil = {GetPixelToUIUnitFactor=function() return factor end}
    tooltip:SetScale(0); expect("Friend", p.colors.online); expectPlain() -- an unusable scale
    tooltip:SetScale(rawScale)
    local rawHeight = owned.TopEdge.GetHeight
    owned.TopEdge.GetHeight = function() return s.secret end
    layout = "TooltipDefaultDarkLayout"; expect("Friend", p.colors.online); expectPlain() -- unreadable layout size: nothing grows
    owned.TopEdge.GetHeight = rawHeight
    layout = rawLayout; expect("Friend", p.colors.online); expectPixel(factor)
    assert(reports == 0, "an unreadable pixel size or layout size reports nothing")
    local seen = {}
    s.errorHandler = function(err) reports = reports + 1; seen[#seen + 1] = tostring(err) end
    owned.SetPoint = function() error("anchoring refused") end
    expect("Friend", p.colors.online); expectPlain() -- an anchor the client refuses: the NineSlice's border, sizes untouched
    assert(reports == 1 and #seen == 1 and seen[1]:find("anchoring refused", 1, true), "a refused anchor is reported once")
    owned.SetPoint = nil
    expect("Friend", p.colors.online); expectPixel(factor) -- the next show with anchoring working grows again
    reports = 0
    e.PixelUtil = nil
    expect("Friend", p.colors.online); expectPlain() -- PixelUtil gone: back to the NineSlice's border, sizes restored
    expectRim(47,203,79)
    assert(reports == 0, "only the refused anchor was reported")
    s.errorHandler = handler
end
do -- combat start keeps a correct border and its player binding
    combat = true; s:event("PLAYER_REGEN_DISABLED")
    assert(owned:IsShown(), "combat start does not clear a correct border")
    callback(tooltip, {guid="appended"}); assert(owned:IsShown() and #lines == 1)
    expect("Friend", p.colors.online); expectRim(47,203,79)
    guid = "stale"; callback(tooltip, {guid="appended"})
    assert(not owned:IsShown(), "a border shown at combat start clears for another player")
    guid = "g2"; combat = false
end
do -- restricted or secret anchoring in combat: the line stays, the border stays off, nothing is reported
    local rawTooltip, rawSlice = tooltip.IsAnchoringRestricted, slice.IsAnchoringRestricted
    combat = true
    expect("Friend", p.colors.online); expectRim(47,203,79)
    tooltip.IsAnchoringRestricted = function() return true end
    expect("Friend", p.colors.online); assert(not owned:IsShown(), "restricted tooltip anchoring gives no border")
    tooltip.IsAnchoringRestricted = rawTooltip
    slice.IsAnchoringRestricted = function() return true end
    expect("Friend", p.colors.online); assert(not owned:IsShown(), "restricted NineSlice anchoring gives no border")
    slice.IsAnchoringRestricted = rawSlice
    anchorSecret = true
    expect("Friend", p.colors.online); assert(not owned:IsShown(), "secret NineSlice anchoring gives no border")
    anchorSecret = false
    local rawSecret = tooltip.IsAnchoringSecret
    tooltip.IsAnchoringSecret = function() return true end
    expect("Friend", p.colors.online); assert(not owned:IsShown(), "secret tooltip anchoring gives no border")
    tooltip.IsAnchoringSecret = rawSecret
    expect("Friend", p.colors.online); expectRim(47,203,79)
    combat = false
end
callback(tooltip, {guid="appended"})
assert(owned:IsShown() and #lines==1)
config.region=4
callback(tooltip, {guid="appended"})
assert(not owned:IsShown(), "the rim must clear when the native region changes")
config.region=3
expect("Friend", p.colors.online); expectRim(47,203,79)
guid="stale"
callback(tooltip, {guid="appended"})
assert(not owned:IsShown())
guid="g2"
expect("Friend", p.colors.online)
primary={guid="replacement"}
callback(tooltip, {guid="appended"})
assert(not owned:IsShown())
expect("Friend", p.colors.online); expectRim(47,203,79)
assert(store.move(blacklisted.id, "blacklist", 100, {"griefing"}))
callback(tooltip, {guid="appended"})
assert(not owned:IsShown(), "the old rim color must clear when the saved membership changes")
expect("Blacklisted · Griefing", p.colors.deleteGlyph); expectRim(224,60,49)
combat=true; expect("Blacklisted · Griefing", p.colors.deleteGlyph); expectRim(224,60,49); combat=false -- Personal Blacklist in combat
forbidden=true; assert(not show({guid=guid}) and not owned:IsShown()); forbidden=false
expect("Blacklisted · Griefing", p.colors.deleteGlyph); expectRim(224,60,49)
isPlayer=false; assert(not show({guid=guid}) and not owned:IsShown()); isPlayer=true
expect("Blacklisted · Griefing", p.colors.deleteGlyph)
assert(not show({}) and not owned:IsShown())
for _,inCombat in ipairs({false, true}) do
    combat = inCombat
    for _,event in ipairs({"OnHide", "OnTooltipCleared", "ClearHandlerInfo"}) do
        expect("Blacklisted · Griefing", p.colors.deleteGlyph); expectRim(224,60,49)
        if event=="ClearHandlerInfo" then clearHandler() else s:fire(tooltip,event) end
        assert(not owned:IsShown(), event)
    end
end
combat = false
layout="TooltipDefaultDarkLayout"
reanchor=function() assert(store.move(blacklisted.id, "friend", 100)) end
expect("Blacklisted · Griefing", p.colors.deleteGlyph)
assert(not owned:IsShown(), "a membership change during layout prevents stale rim publication")
assert(store.move(blacklisted.id, "blacklist", 100, {"griefing"}))
layout="TooltipDefaultLayout"
reanchor=function() clearHandler(); primary={guid="replaced"} end
expect("Blacklisted · Griefing", p.colors.deleteGlyph); assert(not owned:IsShown())
reanchor=nil
expect("Blacklisted · Griefing", p.colors.deleteGlyph); expectRim(224,60,49)
owned.BottomLeftCorner.GetAtlas=function() return nil end
expect("Blacklisted · Griefing", p.colors.deleteGlyph); assert(not owned:IsShown())
owned.BottomLeftCorner.GetAtlas=function() return "valid" end
expect("Blacklisted · Griefing", p.colors.deleteGlyph); expectRim(224,60,49)
assert(store.delete(blacklisted.id, 3, name, guid))
callback(tooltip, {guid="appended"})
assert(not owned:IsShown(), "the rim must clear when its saved record is deleted")
local rimmed = add(name, "blacklist", true, guid)
expect("Blacklisted · Griefing", p.colors.deleteGlyph); expectRim(224,60,49)
do -- owner refresh: a record that no longer fits the shown player clears the rim
    assert(store.delete(rimmed.id, 3, name, guid))
    local clash = add(name, "blacklist", true, "other-guid")
    callback(tooltip, {guid="appended"})
    assert(not owned:IsShown(), "the rim must clear when the name now belongs to another GUID")
    assert(not show({guid=guid}), "and that conflict shows nothing")
    assert(store.delete(clash.id, 3, name, "other-guid"))
    rimmed = add(name, "blacklist", true, guid)
    expect("Blacklisted · Griefing", p.colors.deleteGlyph); expectRim(224,60,49)
    assert(store.delete(rimmed.id, 3, name, guid))
    local renamed = add("Renamed Holder", "blacklist", true, guid)
    callback(tooltip, {guid="appended"})
    assert(not owned:IsShown(), "the rim must clear when another record holds the GUID")
    assert(store.delete(renamed.id, 3, "Renamed Holder", guid))
    rimmed = add(name, "blacklist", true, guid)
    expect("Blacklisted · Griefing", p.colors.deleteGlyph); expectRim(224,60,49)
end
assert(store.edit(rimmed.id, {reasonIds={"griefing", "ninja_looting", "spam"}}, 100))
expect("Blacklisted · Griefing", p.colors.deleteGlyph, "Ninja looting · +1"); expectRim(224,60,49)
assert(store.edit(rimmed.id, {reasonIds={"griefing"}}, 100))
do -- unit-frame tooltips (getter GetUnit) get the same border as world tooltips
    local exists, getName, getGuid, getInfo = e.UnitExists, e.GetUnitName, e.UnitGUID, tooltip.GetPrimaryTooltipInfo
    local units, args, foreign = {}, {"target"}, nil
    e.UnitExists = function(t) return units[t] ~= nil end
    e.GetUnitName = function(t) return units[t] and units[t][1] end
    e.UnitGUID = function(t) return units[t] and units[t][2] end
    tooltip.GetPrimaryTooltipInfo = function() return {getterName="GetUnit", getterArgs=args, tooltipData=foreign or primary} end
    local foe, ally, guildy, stranger = {"Frame Foe", "gb1"}, {"Frame Friend", "gf1"}, {"Guild Only", "gg"}, {"Stranger Nobody", "g77"}
    add("Frame Foe", "blacklist", true, "gb1"); add("Frame Friend", "friend", true, "gf1")
    local function hover(token, who, extra)
        args, units, foreign = {token}, {[token]=who}, nil
        for k, v in pairs(extra or {}) do units[k] = v end
        return show({guid=who[2]})
    end
    G.bannerLookup, guildState = fakeLookup, "ready"
    for _, inCombat in ipairs({false, true}) do -- the same border in and out of combat
        combat = inCombat
        for _, token in ipairs({"target", "party2", "raid7"}) do
            assert(hover(token, foe)[1] == "Blacklisted · Griefing"); expectRim(224,60,49)
            assert(hover(token, ally)[1] == "Friend"); expectRim(47,203,79)
            assert(hover(token, guildy)[1] == "Blacklisted · Ninja looting"); expectRim(224,60,49)
        end
    end
    combat = false
    assert(hover("raid7", foe, {mouseover=ally})[1] == "Blacklisted · Griefing" and #lines == 1)
    expectRim(224,60,49) -- a stale mouseover does not decide the shown player
    hover("raid7", ally); assert(owned:IsShown())
    assert(not hover("raid7", stranger) and not owned:IsShown(), "moving to an unsaved player clears the border")
    combat = true
    hover("raid7", ally); assert(owned:IsShown())
    assert(not hover("raid7", stranger) and not owned:IsShown(), "moving to an unsaved player clears the border in combat")
    combat = false
    hover("raid7", foe); expectRim(224,60,49)
    units.raid7 = ally
    callback(tooltip, {guid="appended"})
    assert(not owned:IsShown(), "the border clears once the frame token shows another player")
    assert(not show({guid=foe[2]}) and not owned:IsShown(), "a frame token on another player gives no line and no border")
    foreign = {guid=foe[2]}; units = {raid7=foe}
    assert(show({guid=foe[2]})[1] == "Blacklisted · Griefing" and not owned:IsShown(), "tooltip data that is not the primary data gets no border")
    foreign = nil
    for _, inCombat in ipairs({false, true}) do
        combat = inCombat
        for _, event in ipairs({"OnHide", "OnTooltipCleared", "ClearHandlerInfo"}) do
            hover("raid7", foe); expectRim(224,60,49)
            if event == "ClearHandlerInfo" then clearHandler() else s:fire(tooltip, event) end
            assert(not owned:IsShown(), event)
        end
    end
    combat = false
    G.bannerLookup = bannerLookup
    e.UnitExists, e.GetUnitName, e.UnitGUID, tooltip.GetPrimaryTooltipInfo = exists, getName, getGuid, getInfo
end
do -- target-resolved tooltip draws the rim and owns it by token
    local exists, getName, getGuid, secrets = e.UnitExists, e.GetUnitName, e.UnitGUID, e.C_Secrets
    local present, hidden = {target=true}, {}
    e.UnitExists = function(t) return present[t] == true end
    e.GetUnitName = function(t) return present[t] and name or nil end
    e.UnitGUID = function(t) return present[t] and guid or nil end
    e.C_Secrets = {ShouldUnitIdentityBeSecret=function(t) return hidden[t] == true end}
    hidden.mouseover = true -- a hidden mouseover must not veto a safe target
    expect("Blacklisted · Griefing", p.colors.deleteGlyph); expectRim(224,60,49)
    callback(tooltip, {guid="appended"})
    assert(owned:IsShown() and #lines == 1, "target-owned rim survives an unrelated callback")
    hidden.mouseover = nil
    present.mouseover = true -- same player now also mouseover: token changes
    callback(tooltip, {guid="appended"})
    assert(not owned:IsShown(), "rim owned by target clears once mouseover resolves the tooltip")
    present.mouseover = nil; hidden.target = true
    assert(not show({guid=guid}) and not owned:IsShown(), "unsafe target gives no rim")
    e.UnitExists, e.GetUnitName, e.UnitGUID, e.C_Secrets = exists, getName, getGuid, secrets
end
do -- Guild-only rim: shown, kept by unrelated callbacks, cleared by unsettled, left guild or a new Friend record
    G.bannerLookup = fakeLookup
    guildState = "ready"
    name, guid = "Guild Only", "gg"
    expect("Blacklisted · Ninja looting", p.colors.deleteGlyph); expectRim(224,60,49)
    combat = true; expect("Blacklisted · Ninja looting", p.colors.deleteGlyph); expectRim(224,60,49); combat = false -- Guild Blacklist in combat
    callback(tooltip, {guid="appended"})
    assert(owned:IsShown() and #lines == 1, "guild rim survives an unrelated callback")
    guildState = "unknown"
    callback(tooltip, {guid="appended"})
    assert(not owned:IsShown(), "guild rim clears while membership is unsettled")
    guildState = "ready"
    expect("Blacklisted · Ninja looting", p.colors.deleteGlyph); expectRim(224,60,49)
    guildState = "none"
    callback(tooltip, {guid="appended"})
    assert(not owned:IsShown(), "guild rim clears when the player leaves the guild")
    guildState = "ready"
    expect("Blacklisted · Ninja looting", p.colors.deleteGlyph); expectRim(224,60,49)
    add("Guild Only", "friend", true, "gg")
    callback(tooltip, {guid="appended"})
    assert(not owned:IsShown(), "guild rim clears once a Friend record exists")
    name, guid = "Guild Two", "g3"
    expect("Blacklisted · Ninja looting", p.colors.deleteGlyph); expectRim(224,60,49)
    add("Guild Two", "friend", true, "g4")
    callback(tooltip, {guid="appended"})
    assert(not owned:IsShown(), "guild rim clears once a same-name Friend with another GUID conflicts")
    G.bannerLookup = bannerLookup
end
toggle:Click()
assert(not owned:IsShown() and not show({guid=guid}))

local q, sim, env = H.fresh(root, e.WhowhoPreviewDB, nil, config)
env.Enum, env.TooltipDataProcessor = e.Enum, e.TooltipDataProcessor
sim:event("ADDON_LOADED", "WhoWho")
env.SlashCmdList.WHOWHOPREVIEW()
q.Shell.nav.settings:Click()
local restored = q.Shell.tooltipMembership
assert(restored:IsEnabled() and not restored:GetChecked() and not restored.selected)
assert(q.db.tooltipMembership == false and not q.manual.playerTooltip.enabled())
restored:Click()
assert(restored:GetChecked() and restored.selected and q.db.tooltipMembership == true)

local unavailable, unsupportedSim, unsupported = H.fresh(root, nil, nil, config)
unsupported.Enum = e.Enum
unsupported.TooltipDataProcessor = {AddTooltipPostCall=function() error("registration unavailable") end}
unsupportedSim:event("ADDON_LOADED", "WhoWho")
unsupported.SlashCmdList.WHOWHOPREVIEW()
unavailable.Shell.nav.settings:Click()
local disabled = unavailable.Shell.tooltipMembership
assert(disabled:IsVisible() and not disabled:IsEnabled() and not disabled.box:IsVisible())
assert(unavailable.db.tooltipMembership == true and not unavailable.manual.playerTooltip.available())
disabled:Click()
assert(unavailable.db.tooltipMembership == true)
assert(s.forbiddenCalls + sim.forbiddenCalls + unsupportedSim.forbiddenCalls == 0)
print("RESULT world tooltip membership, native chrome and Settings tabs passed in simulation")
