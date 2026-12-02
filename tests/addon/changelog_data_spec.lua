-- Change log data shape: versions newest first, English and French lines paired. Simulated, not client-verified.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local function boot(locale)
    local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
    if locale then e.GetLocale=function() return locale end end
    s:event("ADDON_LOADED","WhoWho")
    return p
end

local p=boot()
local M=p.Changelog
check(type(M.entries)=="table" and #M.entries>=1,"at least one entry")
local last
for i,entry in ipairs(M.entries) do
    local tag="entry "..i..": "
    local major,minor,patch=tostring(entry.version):match("^(%d+)%.(%d+)%.(%d+)$")
    check(major,tag.."version is a final x.y.z, not "..tostring(entry.version))
    local rank=major*1e6+minor*1e3+patch
    check(not last or rank<last,tag.."versions are unique and newest first")
    last=rank
    check(type(entry.en)=="table" and #entry.en>=1,tag.."has English lines")
    check(type(entry.fr)=="table" and #entry.fr==#entry.en,tag.."has one French line per English line")
    for _,language in ipairs({"en","fr"}) do
        for n,line in ipairs(entry[language]) do
            check(type(line)=="string" and line:find("%S") and not line:find("[|\n]"),tag..language.." line "..n.." is plain one-line text")
        end
    end
    check(M.lines(entry)==entry.en,tag.."English client reads the English lines")
end

local fr=boot("frFR")
check(fr.Changelog.lines(fr.Changelog.entries[1])==fr.Changelog.entries[1].fr,"French client reads the French lines")
local de=boot("deDE")
check(de.Changelog.lines(de.Changelog.entries[1])==de.Changelog.entries[1].en,"another client language falls back to English")

check(H.forbiddenCalls==0,"no forbidden native call")
print(("RESULT changelog-data %d passed"):format(count))
