-- Friendship rank: pure points-to-rank rules (a Friend's points are days + runs of the group row).
local P = WhowhoPreview
local R = {}
P.FriendRank = R

local THRESHOLDS = { 0, 5, 15, 40, 100 }
local NAMES = { "Acquaintance", "Friend@rank", "Best Friend", "Ally", "Sworn Ally" }

R.thresholds = THRESHOLDS

-- Anything that is not a finite number of 0 or more counts as 0.
local function clean(points)
    if type(points) ~= "number" or points ~= points or points < 0 then return 0 end
    return points
end

-- Returns rank index 1..5, its threshold, and the next threshold (nil at the top rank).
function R.rank(points)
    points = clean(points)
    local index = 1
    while THRESHOLDS[index + 1] and points >= THRESHOLDS[index + 1] do index = index + 1 end
    return index, THRESHOLDS[index], THRESHOLDS[index + 1]
end

function R.name(index)
    return P.L(NAMES[index] or NAMES[1])
end
