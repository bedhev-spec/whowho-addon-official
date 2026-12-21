-- StripHidden skips its scan when no lead byte of a hidden character is present: every hidden character is still removed.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; if not value then print("FAIL "..label); os.exit(1) end end

local p,s=H.fresh(root,nil,nil,{region=3,time=100})
s:event("ADDON_LOADED","WhoWho")
local N=p.CharacterName

local function utf8Char(cp)
    if cp<0x80 then return string.char(cp) end
    if cp<0x800 then return string.char(0xC0+math.floor(cp/64),0x80+cp%64) end
    if cp<0x10000 then return string.char(0xE0+math.floor(cp/4096),0x80+math.floor(cp/64)%64,0x80+cp%64) end
    return string.char(0xF0+math.floor(cp/262144),0x80+math.floor(cp/4096)%64,0x80+math.floor(cp/64)%64,0x80+cp%64)
end

-- Every code point from U+00A0 up that HiddenChar (hence hiddenCp) calls hidden is stripped, alone and inside a text.
-- Every hidden character is in U+00A0..U+1FFFF or U+E0000..U+E0FFF.
local hidden,missed=0,nil
local function probe(cp)
    if cp>=0xD800 and cp<=0xDFFF then return end
    local char=utf8Char(cp)
    if N.HiddenChar(char) then
        hidden=hidden+1
        if N.StripHidden("ab"..char.."cd")~="abcd" or N.StripHidden(char)~="" then missed=missed or string.format("U+%04X",cp) end
    end
end
for cp=0xA0,0x1FFFF do probe(cp) end
for cp=0xE0000,0xE0FFF do probe(cp) end
check(hidden==389,"the scan found all 389 hidden characters ("..hidden..")")
check(missed==nil,"every hidden character is stripped"..(missed and (" (first missed: "..missed..")") or ""))

-- Text without one comes back identical.
for _,text in ipairs({"","plain","a\tb\nc\r\nd","Élan Ünder","Привет мир, это длинная заметка","Γειά σου κόσμε","日本語のメモ","a\1b\194\133c","\240\159\152\128 ok"}) do
    check(N.StripHidden(text)==text,"unchanged: "..text)
end
-- Text without a hidden lead byte is not validated or scanned at all; one with a lead byte takes the full path.
do
    local real,calls=N.CountScalars,0
    N.CountScalars=function(...) calls=calls+1; return real(...) end
    for _,text in ipairs({"Привет","Élan","plain Latin","Γειά σου"}) do
        calls=0; N.StripHidden(text)
        check(calls==0,"no scan for "..text)
    end
    for _,text in ipairs({"a\226\128\139b","caf\194\173e","\239\187\191x"}) do
        calls=0; N.StripHidden(text)
        check(calls==1,"scanned: a hidden lead byte is present")
    end
    N.CountScalars=real
end
-- Invalid UTF-8 comes back unchanged, with or without a hidden lead byte in it.
for _,text in ipairs({"a\255b","a\226\128","\226\128\139\255","\226\128\139\192"}) do
    check(N.StripHidden(text)==text,"invalid UTF-8 is unchanged")
end

print(string.format("RESULT hidden-strip %d passed",count))
