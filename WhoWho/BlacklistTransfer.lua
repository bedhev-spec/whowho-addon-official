-- Personal Blacklist as one line of text: encode, decode (hostile input) and the merge plan. No frames, no save.
local _, namespace = ...
local P = WhowhoPreview
local T = {}
P.BlacklistTransfer = T
local book = namespace.AddressBook

local PREFIX, VERSION = "WhoWho", 1
local MAX_TEXT, MAX_RAW, MAX_PLAYERS, MAX_NOTE, KEEP_NOTES = 500000, 8 * 1024 * 1024, 5000, 256, 5
local MAX_PASTE = 2000000 -- pasted text, before the spaces a chat app adds are stripped
local MAX_NOTE_BYTES, MAX_REASON_SCAN = 4096, 64
local CALLS = {"CompressString", "DecompressString", "EncodeBase64", "DecodeBase64", "SerializeCBOR", "DeserializeCBOR"}

-- True when every encoder call exists.
function T.available()
    if type(C_EncodingUtil) ~= "table" then return false end
    for _, name in ipairs(CALLS) do
        if type(C_EncodingUtil[name]) ~= "function" then return false end
    end
    return true
end

-- One encoder call with default options; nil when it throws or returns the wrong type (four may return nothing).
local function call(name, kind, ...)
    local ok, result = pcall(C_EncodingUtil[name], ...)
    if ok and type(result) == kind then return result end
end

-- Length of a plain 1..n list of at most limit items; nil otherwise (second value true when too long).
local function plainList(value, limit)
    if type(value) ~= "table" then return nil end
    local n = 0
    for key in next, value do
        if type(key) ~= "number" or key < 1 or key % 1 ~= 0 then return nil end
        n = n + 1
        if n > limit then return nil, true end
    end
    for i = 1, n do
        if rawget(value, i) == nil then return nil end
    end
    return n
end

-- A received note as AddressBook note() accepts it: control and hidden characters out, line breaks as \n, cut to 256 whole characters.
-- At most 4096 bytes are read (the note ends on a whole character there); invalid UTF-8 before the end means no note.
local function cleanNote(value)
    if type(value) ~= "string" then return nil end
    local out, kept, i, length = {}, 0, 1, math.min(#value, MAX_NOTE_BYTES)
    local cut = #value > MAX_NOTE_BYTES
    while i <= length and kept < MAX_NOTE do
        local first = value:byte(i)
        local size = first < 128 and 1 or (first >= 194 and first <= 223 and 2)
            or (first >= 224 and first <= 239 and 3) or (first >= 240 and first <= 244 and 4)
        if not size then return nil end
        if i + size - 1 > length then
            if cut then break end
            return nil
        end
        local second = size > 1 and value:byte(i + 1) or 0
        for offset = 1, size - 1 do
            local byte = value:byte(i + offset)
            if byte < 128 or byte > 191 then return nil end
        end
        if (first == 224 and second < 160) or (first == 237 and second > 159)
            or (first == 240 and second < 144) or (first == 244 and second > 143) then return nil end
        local char = value:sub(i, i + size - 1)
        i = i + size
        if first == 13 then
            if value:byte(i) == 10 then i = i + 1 end
            char = "\n"
        elseif (size == 1 and first ~= 10 and (first < 32 or first == 127)) or (first == 194 and second <= 159)
            or size > 1 and P.CharacterName.HiddenChar(char) then
            char = nil
        end
        if char then kept, out[#out + 1] = kept + 1, char end
    end
    local text = table.concat(out)
    if text ~= "" then return text end
end

-- Known reason ids among the first 64 entries of a raw value, repeats dropped, in catalog order.
local function cleanReasons(value)
    local present = {}
    if type(value) == "table" then
        local key, id
        for _ = 1, MAX_REASON_SCAN do
            key, id = next(value, key)
            if key == nil then break end
            if type(id) == "string" then present[id] = true end
        end
    end
    local out = {}
    for _, reason in ipairs(book.reasons) do
        if present[reason.id] then out[#out + 1] = reason.id end
    end
    return out
end

-- The nine Forever classes. GuildBlacklist.classes holds the same list but loads after this file; a spec keeps them equal.
local CLASSES = {WARRIOR=true, PALADIN=true, HUNTER=true, ROGUE=true, PRIEST=true, SHAMAN=true, MAGE=true, WARLOCK=true, DRUID=true}
local function forever(value)
    if type(value) == "string" and CLASSES[value] then return value end
end
T.classes = CLASSES

-- Personal Blacklist entries of a region as text and the player count; nil and a reason ("too_big": decode would refuse it).
-- classes: the class the sender's list shows, by record id; a row carries it as "c" and a missing one carries none.
function T.encode(store, region, withNotes, classes)
    if not T.available() then return nil, "unavailable" end
    local ok, data = P.Signals.try(store.export)
    if not ok or type(data) ~= "table" or type(data.regions) ~= "table" then return nil, "invalid_data" end
    local records = data.regions[region] or {}
    if type(records) ~= "table" then return nil, "invalid_data" end
    local ids = {}
    for id in pairs(records) do ids[#ids + 1] = id end
    table.sort(ids)
    local list = {}
    local C = P.CharacterName
    for _, id in ipairs(ids) do
        local record = records[id]
        -- Names plan would skip are left out, so the sender's count is what a receiver can take.
        if record.membership == "blacklist" and record.identityState == "resolved" and type(record.fullName) == "string"
            and not C.Unsupported(record.fullName) and C.IsComplete(record.fullName) and book.validReasons(record.reasonIds) then
            local row = {n = record.fullName, r = cleanReasons(record.reasonIds)}
            -- A note saved before hidden characters were stripped is exported without them.
            local note = withNotes and type(record.note) == "string" and C.StripHidden(record.note)
            if note and note ~= "" then row.t = note end
            row.c = classes and forever(classes[id])
            list[#list + 1] = row
        end
    end
    if #list > MAX_PLAYERS then return nil, "too_big" end
    local cbor = call("SerializeCBOR", "string", {v = VERSION, region = region, list = list})
    local packed = cbor and call("CompressString", "string", cbor)
    local text = packed and call("EncodeBase64", "string", packed)
    if not text then return nil, "unavailable" end
    text = PREFIX .. VERSION .. ":" .. text
    if #text > MAX_TEXT then return nil, "too_big" end
    return text, #list
end

-- Checked rows {name, reasons, note, class} and the count of unusable rows; nil and "damaged", "region", "newer" or "unavailable".
function T.decode(text, region)
    if not T.available() then return nil, "unavailable" end
    if type(text) ~= "string" or #text > MAX_PASTE then return nil, "damaged" end
    text = text:gsub("[^!-~]", "") -- the text is ASCII: drop spaces, line breaks and any invisible or no-break character
    if #text > MAX_TEXT then return nil, "damaged" end
    local number, body = text:match("^" .. PREFIX .. "(%d+):(.*)$")
    if not number then return nil, "damaged" end
    if tonumber(number) > VERSION then return nil, "newer" end
    if number ~= tostring(VERSION) then return nil, "damaged" end
    local packed = call("DecodeBase64", "string", body)
    local cbor = packed and call("DecompressString", "string", packed)
    if not cbor or #cbor > MAX_RAW then return nil, "damaged" end
    local data = call("DeserializeCBOR", "table", cbor)
    if not data then return nil, "damaged" end
    local version = rawget(data, "v")
    if type(version) ~= "number" or version ~= version or version < 1 then return nil, "damaged" end
    if version > VERSION then return nil, "newer" end
    if version ~= VERSION then return nil, "damaged" end
    if rawget(data, "region") ~= region then return nil, type(rawget(data, "region")) == "nil" and "damaged" or "region" end
    local source = rawget(data, "list")
    local n, many = plainList(source, MAX_PLAYERS)
    if many or not n then return nil, "damaged" end
    local rows, bad = {}, 0
    for i = 1, n do
        local row = rawget(source, i)
        local name = type(row) == "table" and rawget(row, "n")
        if type(name) ~= "string" then bad = bad + 1
        else rows[#rows + 1] = {name = name, reasons = cleanReasons(rawget(row, "r")), note = cleanNote(rawget(row, "t")), class = forever(rawget(row, "c"))} end
    end
    return {rows = rows, bad = bad}
end

-- An entry's imported notes with new ones appended, the 5 newest kept.
function T.keepNotes(existing, added)
    local out = {}
    for _, list in ipairs({existing or {}, added}) do
        for _, item in ipairs(list) do out[#out + 1] = item end
    end
    while #out > KEEP_NOTES do table.remove(out, 1) end
    return out
end

-- What an import would do, without changing anything: add, update (id, resulting reasons, resulting imported notes
-- when the import brings notes), unchanged and skipped counts, Friend names met. A player repeated in the text is merged into one.
function T.plan(list, store, region, ownName, withNotes)
    if type(ownName) ~= "string" then return nil, "self_unavailable" end
    local N, C = P.GuildBlacklistName, P.CharacterName
    local ownKey = N.Key(ownName)
    local plan = {add = {}, update = {}, unchanged = 0, skipped = list.bad or 0, friends = {}}
    local groups, order = {}, {}
    for _, row in ipairs(list.rows) do
        if C.Unsupported(row.name) or not C.IsComplete(row.name) then
            plan.skipped = plan.skipped + 1
        else
            local key = N.Key(row.name)
            local group = groups[key]
            if not group then
                group = {name = row.name, key = key, reasons = {}, notes = {}}
                groups[key], order[#order + 1] = group, group
            end
            if #row.reasons > 0 then
                group.good = true
                group.class = row.class or group.class -- the last valid class wins
                for _, id in ipairs(row.reasons) do group.reasons[id] = true end
                if withNotes and row.note then
                    group.notes[#group.notes + 1] = row.note
                    if #group.notes > KEEP_NOTES then table.remove(group.notes, 1) end
                end
            end
        end
    end
    for _, group in ipairs(order) do
        local imported = {}
        for _, reason in ipairs(book.reasons) do
            if group.reasons[reason.id] then imported[#imported + 1] = reason.id end
        end
        local existing, issue = nil, nil
        if group.good then existing, issue = store.find(region, group.name) end
        if not group.good or group.key == ownKey or (not existing and issue ~= "not_found") then
            plan.skipped = plan.skipped + 1
        elseif not existing then
            plan.add[#plan.add + 1] = {name = C.NormalizeTyped(group.name) or group.name, reasons = imported, notes = group.notes, class = group.class}
        elseif existing.membership == "friend" then
            plan.skipped, plan.friends[#plan.friends + 1] = plan.skipped + 1, group.name
        else
            local valid = book.validReasons(existing.reasonIds)
            local merged = {}
            for _, id in ipairs(cleanReasons(existing.reasonIds)) do merged[id] = true end
            local grew = not valid
            for _, id in ipairs(imported) do
                if not merged[id] then merged[id], grew = true, true end
            end
            local notes, same = {}, true
            if #group.notes > 0 then
                local before = type(existing.importedNotes) == "table" and existing.importedNotes or {}
                notes = T.keepNotes(before, group.notes)
                same = #notes == #before
                for i = 1, #notes do same = same and notes[i] == before[i] end
            end
            -- A class is taken only when the entry has none of its own (a unit read or a Who answer).
            local known, seen = existing.lastKnown, existing.whoSeen
            local own = type(known) == "table" and type(known.class) == "table" and known.class.value
                or type(seen) == "table" and seen.class
            local class = group.class and not own and existing.importedClass ~= group.class and group.class or nil
            if grew or not same or class then
                local reasons = {}
                for _, reason in ipairs(book.reasons) do
                    if merged[reason.id] then reasons[#reasons + 1] = reason.id end
                end
                plan.update[#plan.update + 1] = {id = existing.id, name = existing.fullName, reasons = reasons, notes = notes, class = class}
            else
                plan.unchanged = plan.unchanged + 1
            end
        end
    end
    return plan
end
