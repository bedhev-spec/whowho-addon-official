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

-- A line is plain one-line text, or {text, sub={...}} of plain texts; both languages pair line for line and sub-item for sub-item.
local function plain(s) return type(s)=="string" and s:find("%S") and not s:find("[|\n]") end
local function pairedLines(section)
    if type(section.fr)~="table" or #section.fr~=#section.en then return false,"has one French line per English line" end
    for n,en in ipairs(section.en) do
        local fr=section.fr[n]
        for _,line in ipairs({en,fr}) do
            local main=type(line)=="table" and line[1] or line
            if not plain(main) then return false,"line "..n.." is plain one-line text" end
            for _,sub in ipairs(type(line)=="table" and line.sub or {}) do
                if not plain(sub) then return false,"line "..n.." sub-item is plain one-line text" end
            end
        end
        local ens,frs=type(en)=="table" and #(en.sub or {}) or 0,type(fr)=="table" and #(fr.sub or {}) or 0
        if ens~=frs then return false,"line "..n.." has the same sub-item count in both languages" end
        if type(en)=="table" and (type(en.sub)~="table" or ens==0) then return false,"line "..n.." has sub-items when it is a table" end
    end
    return true
end
-- The pairing rule catches what it must, and accepts plain and nested lines.
check(pairedLines({en={"a",{"b",sub={"c","d"}}},fr={"a",{"b",sub={"c","d"}}}}),"plain and nested lines pair")
check(not pairedLines({en={{"b",sub={"c","d"}}},fr={{"b",sub={"c"}}}}),"fewer French sub-items is caught")
check(not pairedLines({en={{"b",sub={"c"}}},fr={{"b",sub={"c","d"}}}}),"fewer English sub-items is caught")
check(not pairedLines({en={{"b",sub={"c"}}},fr={"b"}}),"a French line without sub-items is caught")
check(not pairedLines({en={"b"},fr={{"b",sub={"c"}}}}),"an English line without sub-items is caught")
check(not pairedLines({en={{"b",sub={"c\nd"}}},fr={{"b",sub={"c"}}}}),"a multi-line sub-item is caught")
check(not pairedLines({en={"a","b"},fr={"a"}}),"a missing French line is caught")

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
local deSection=de.Changelog.entries[1].sections[1]
check(de.Changelog.lines(deSection)==deSection.en,"another client language falls back to English")

check(H.forbiddenCalls==0,"no forbidden native call")
print(("RESULT changelog-data %d passed"):format(count))
