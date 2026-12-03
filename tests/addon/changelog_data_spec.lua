-- Change log data shape: versions newest first, ordered sections, English and French lines paired. Simulated, not client-verified.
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
    check(type(entry.sections)=="table" and #entry.sections>=1,tag.."has sections")
    local rankOf={new=1,improved=2,fixed=3,misc=4}
    local previous=0
    for j,section in ipairs(entry.sections) do
        local st=tag.."section "..j..": "
        check(rankOf[section.kind],st.."known kind, not "..tostring(section.kind))
        check(rankOf[section.kind]>previous,st.."kinds are unique and ordered new, improved, fixed, misc")
        previous=rankOf[section.kind]
        check(M.titles[section.kind] and M.titles[section.kind]:find("%S"),st.."has a heading")
        check(type(section.en)=="table" and #section.en>=1,st.."is not empty")
        check(type(section.fr)=="table" and #section.fr==#section.en,st.."has one French line per English line")
        for _,language in ipairs({"en","fr"}) do
            for n,line in ipairs(section[language]) do
                check(type(line)=="string" and line:find("%S") and not line:find("[|\n]"),st..language.." line "..n.." is plain one-line text")
            end
        end
        check(M.lines(section)==section.en,st.."English client reads the English lines")
    end
end

local fr=boot("frFR")
local frSection=fr.Changelog.entries[1].sections[1]
check(fr.Changelog.lines(frSection)==frSection.fr,"French client reads the French lines")
local de=boot("deDE")
local deSection=de.Changelog.entries[1].sections[1]
check(de.Changelog.lines(deSection)==deSection.en,"another client language falls back to English")

check(H.forbiddenCalls==0,"no forbidden native call")
print(("RESULT changelog-data %d passed"):format(count))
