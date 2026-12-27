-- Change log data shape: versions newest first, ordered sections, English, French and German lines paired. Simulated, not client-verified.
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

-- A line is plain one-line text, or {text, sub={...}} of plain texts; French and German pair with English line for line and sub-item for sub-item.
local function plain(s) return type(s)=="string" and s:find("%S") and not s:find("[|\n]") end
local LANGUAGES={{"fr","French"},{"de","German"}}
local function pairedLines(section)
    for _,language in ipairs(LANGUAGES) do
        local key,name=language[1],language[2]
        local lines=section[key]
        if type(lines)~="table" or #lines~=#section.en then return false,"has one "..name.." line per English line" end
        for n,en in ipairs(section.en) do
            local other=lines[n]
            for _,line in ipairs({en,other}) do
                local main=type(line)=="table" and line[1] or line
                if not plain(main) then return false,name.." line "..n.." is plain one-line text" end
                for _,sub in ipairs(type(line)=="table" and line.sub or {}) do
                    if not plain(sub) then return false,name.." line "..n.." sub-item is plain one-line text" end
                end
            end
            local ens,others=type(en)=="table" and #(en.sub or {}) or 0,type(other)=="table" and #(other.sub or {}) or 0
            if ens~=others then return false,name.." line "..n.." has the same sub-item count as the English one" end
            if type(en)=="table" and (type(en.sub)~="table" or ens==0) then return false,"line "..n.." has sub-items when it is a table" end
        end
    end
    return true
end
-- The pairing rule catches what it must, and accepts plain and nested lines. Each case breaks one language only.
for _,language in ipairs(LANGUAGES) do
    local key,name=language[1],language[2]
    local function pair(en,other)
        local section={en=en,fr=en,de=en}
        section[key]=other
        return (pairedLines(section))
    end
    check(pair({"a",{"b",sub={"c","d"}}},{"a",{"b",sub={"c","d"}}}),name..": plain and nested lines pair")
    check(not pair({{"b",sub={"c","d"}}},{{"b",sub={"c"}}}),name..": fewer translated sub-items is caught")
    check(not pair({{"b",sub={"c"}}},{{"b",sub={"c","d"}}}),name..": fewer English sub-items is caught")
    check(not pair({{"b",sub={"c"}}},{"b"}),name..": a translated line without sub-items is caught")
    check(not pair({"b"},{{"b",sub={"c"}}}),name..": an English line without sub-items is caught")
    check(not pair({{"b",sub={"c\nd"}}},{{"b",sub={"c"}}}),name..": a multi-line sub-item is caught")
    check(not pair({{"b",sub={"c"}}},{{"b",sub={"c\nd"}}}),name..": a multi-line translated sub-item is caught")
    check(not pair({"a","b"},{"a"}),name..": a missing translated line is caught")
    check(not pair({"a"},nil),name..": a missing block is caught")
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
        local ok,why=pairedLines(section)
        check(ok,st..tostring(why))
        check(M.lines(section)==section.en,st.."English client reads the English lines")
    end
end

local fr=boot("frFR")
local frSection=fr.Changelog.entries[1].sections[1]
check(fr.Changelog.lines(frSection)==frSection.fr,"French client reads the French lines")
local de=boot("deDE")
for _,entry in ipairs(de.Changelog.entries) do
    for _,section in ipairs(entry.sections) do
        check(de.Changelog.lines(section)==section.de,"German client reads the German lines: "..entry.version.." "..section.kind)
    end
end
local bare={en={"a"},fr={"b"}}
check(de.Changelog.lines(bare)==bare.en,"a section without German reads English on a German client")
local es=boot("esES")
local esSection=es.Changelog.entries[1].sections[1]
check(es.Changelog.lines(esSection)==esSection.en,"a language without translation reads English")

check(H.forbiddenCalls==0,"no forbidden native call")
print(("RESULT changelog-data %d passed"):format(count))
