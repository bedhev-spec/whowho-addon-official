-- Translation tables agree: same keys, non-empty texts, same %s/%d order as the English key, no other % use.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count,failures=0,{}
local function check(cond,msg)
    count=count+1
    if not cond then failures[#failures+1]=msg end
end

local p=H.fresh(root,nil,nil,{region=3,time=100})
local tables={French=p.localeFr,German=p.localeDe}

-- Ordered %s/%d list, and whether any other "%" (besides %%) appears.
local function formats(text)
    local found,stray={},false
    for spec in text:gmatch("%%(.?)") do
        if spec=="s" or spec=="d" then found[#found+1]=spec
        elseif spec~="%" then stray=true end
    end
    return table.concat(found),stray
end

for language,texts in pairs(tables) do
    for otherLanguage,other in pairs(tables) do
        for key in pairs(texts) do
            check(other[key]~=nil,otherLanguage.." misses the "..language.." key: "..key)
        end
    end
    for key,value in pairs(texts) do
        local valid=type(value)=="string" and value:find("%S")~=nil
        check(valid,language.." text is empty or not a string: "..key)
        if valid then
            local specs,stray=formats(value)
            check(specs==formats(key),language.." placeholders differ from the English key: "..key)
            check(not stray,language.." has a % that is not %s, %d or %%: "..key)
        end
    end
end

-- Lua keeps only the last of two equal keys, so read the sources (Fengari has no file reading: node writes them as a table).
local dump=os.tmpname()
local js="const f=require('fs'),d=process.argv[1];f.writeFileSync(process.argv[2],'return {'+"
    .."['Fr','De'].map(function(n){return '[=====['+f.readFileSync(d+'/Locale'+n+'.lua','utf8')+']=====]'}).join()+'}')"
check(os.execute('node -e "'..js..'" "'..assert(os.getenv("WHOWHO_ADDON_ROOT"))..'" "'..dump..'"'),"node writes the source dump")
local loaded,sources=pcall(dofile,dump)
os.remove(dump)
assert(loaded,"the source dump loads")
for index,language in ipairs({"French","German"}) do
    local seen,entries,size={},0,0
    for key in sources[index]:gmatch('\n%s*%["(.-)"%]%s*=') do
        check(not seen[key],language.." lists a key twice: "..key)
        seen[key]=true; entries=entries+1
    end
    for _ in pairs(tables[language]) do size=size+1 end
    check(entries>=size,language.." source holds entries the duplicate check cannot read")
end

if #failures>0 then
    table.sort(failures)
    print("FAIL "..table.concat(failures,"\nFAIL "))
    os.exit(1)
end
print(("RESULT locale-tables %d passed"):format(count))
