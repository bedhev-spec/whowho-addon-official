-- Translation tables agree: same keys, non-empty texts, same %s/%d order as the English key, no other % use.
-- Every literal L("...") key of the addon is in both tables.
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
    .."['Fr','De'].map(n=>'Locale'+n+'.lua').concat(f.readdirSync(d).filter(n=>n.endsWith('.lua')&&n!=='LocaleFr.lua'&&n!=='LocaleDe.lua'))"
    ..".map(n=>'[=====['+f.readFileSync(d+'/'+n,'utf8')+']=====]').join()+'}')"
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

-- The source without its comments; strings stay, so a "--" inside one is kept.
local function uncommented(source)
    local out,i={},1
    while true do
        local at=source:find("[\"'%[%-]",i)
        if not at then out[#out+1]=source:sub(i); return table.concat(out) end
        out[#out+1]=source:sub(i,at-1)
        local c=source:sub(at,at)
        local comment=source:sub(at,at+1)=="--"
        local level=source:match(comment and "^%-%-%[(=*)%[" or "^%[(=*)%[",at)
        local stop
        if level then stop=select(2,source:find("]"..level.."]",at,true)) or #source
        elseif comment then stop=(source:find("\n",at,true) or #source+1)-1
        elseif c=='"' or c=="'" then
            stop=at+1
            while stop<=#source and source:sub(stop,stop)~=c do stop=stop+(source:sub(stop,stop)=="\\" and 2 or 1) end
        else stop=at end
        if not comment then out[#out+1]=source:sub(at,stop) end
        i=stop+1
    end
end
local literal=0
for index=3,#sources do
    local code=uncommented(sources[index])
    for at in code:gmatch('%f[%w_]L%(%s*()["\']') do
        local quote,stop=code:sub(at,at),at+1
        while stop<=#code and code:sub(stop,stop)~=quote do stop=stop+(code:sub(stop,stop)=="\\" and 2 or 1) end
        local key=assert(load("return "..code:sub(at,stop)))()
        literal=literal+1
        -- A key with no letters, such as "%s · %s", reads the same in every language.
        if key:gsub("%%[sd%%]",""):find("%a") then
            check(p.localeFr[key]~=nil,"French misses the literal key: "..key)
            check(p.localeDe[key]~=nil,"German misses the literal key: "..key)
        end
    end
end
check(literal>150,"the source scan finds the literal keys, not "..literal)

if #failures>0 then
    table.sort(failures)
    print("FAIL "..table.concat(failures,"\nFAIL "))
    os.exit(1)
end
print(("RESULT locale-tables %d passed"):format(count))
