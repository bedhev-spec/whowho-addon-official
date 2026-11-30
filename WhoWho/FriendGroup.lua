-- The Fellowship: reports a group of exactly 5 players whose other members are all Friends.
local P = WhowhoPreview
local A = P.manual
local read, member = A.nativeRead.read, A.nativeRead.member
local reader = A.unitReader
local group = {}
A.friendGroup = group

local RETRIES, DELAY = 2, 2
local revision = 0

-- true: all Friends; false: not such a group or skipped (combat ends with an event); nil: names not loaded yet.
local function evaluate()
    local store, region = A.store, A.region
    if not store then return false end
    local prefix, count = reader.groupRoster()
    if not prefix then return false end
    if count ~= (prefix == "party" and 4 or 5) or read(InCombatLockdown) ~= false then return false end
    for i = 1, count do
        local name, guid, issue = reader.playerIdentity(prefix .. i)
        -- A raid lists the player too; that token is skipped.
        if issue ~= "self" then
            if not name then return nil end
            local record = store.find(region, name, guid)
            if not record or record.membership ~= "friend" then return false end
        end
    end
    return true
end

local run
local function later(left, mine)
    local newTimer = member(C_Timer, "NewTimer")
    if type(newTimer) == "function" then pcall(newTimer, DELAY, function() run(left, mine) end) end
end

-- A newer event bumps revision, which retires the older retries.
function run(left, mine)
    if mine ~= revision or P.Achievements.state("friend.fellowship") == "earned" then return end
    local result = evaluate()
    if result == true then pcall(P.Achievements.report, {kind="friendGroup", region=A.region})
    elseif result == nil and left > 0 then later(left - 1, mine) end
end

function group.install()
    if group.frame or type(CreateFrame) ~= "function" then return end
    local frame = CreateFrame("Frame")
    group.frame = frame
    frame:SetScript("OnEvent", function()
        revision = revision + 1
        run(RETRIES, revision)
    end)
    -- Combat end re-reads a skipped group; entering the world covers a login or reload inside one.
    for _, event in ipairs({"GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD"}) do
        pcall(frame.RegisterEvent, frame, event)
    end
end
