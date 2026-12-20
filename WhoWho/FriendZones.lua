-- Friend zone sightings: reports where a Friend was met to the achievement engine.
local A = WhowhoPreview.manual
local read = A.nativeRead.read
local zones = {}
A.friendZones = zones

-- observed is the "YYYY-MM-DD HH:MM" stamp of the sighting; the zone is the player's own.
function zones.seen(region, guid, observed, unit)
    local engine = WhowhoPreview.Achievements
    if not engine or type(guid) ~= "string" or type(observed) ~= "string" then return end
    -- A party-frame unit can stand in another zone; a visible nameplate is always near.
    if not A.unitReader.nameplateToken(unit) and read(UnitIsVisible, unit) ~= true then return end
    local zone = A.text(read(GetRealZoneText))
    local day = observed:match("^(%d%d%d%d%-%d%d%-%d%d) ")
    if not zone or zone == "" or not day then return end
    WhowhoPreview.Signals.try(engine.report, {kind="friendSeen", region=region, guid=guid, zone=zone, day=day})
end
