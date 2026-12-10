-- Name.Key memo: same keys as an unmemoized copy, one fold per name, bounded at 4096. Simulated client; no in-game proof.
local root=arg[1] or "."
local function load()
    local env={WhowhoPreview={},string=string,table=table,math=math,ipairs=ipairs,type=type,tonumber=tonumber}
    local path=root.."/WhoWho/GuildBlacklistName.lua"
    local chunk
    if _VERSION=="Lua 5.1" then chunk=assert(loadfile(path)); setfenv(chunk,env)
    else chunk=assert(loadfile(path,"t",env)) end
    chunk()
    return env.WhowhoPreview.GuildBlacklistName.Key
end
local passed,failed=0,0
local function check(ok,msg)
    if ok then passed=passed+1 else failed=failed+1; print("FAIL name_key_memo: "..msg) end
end

local key,reference=load(),load()
local names={"Alice Moonbrook","Étoile Çedille","Άλφα ΣΑΣ ς","Ά Έ Ή Ί","ẞtraße Ǆa","ǅa Ǉb","Solo","","ÿ Ÿ","İstanbul Kelvin"}
local literal={["Alice Moonbrook"]="alice moonbrook",["Étoile Çedille"]="étoile çedille",["ẞtraße Ǆa"]="ßtraße ǆa",["ǅa Ǉb"]="ǆa ǉb",["Solo"]="solo",[""]=""}
local first={}
for _,name in ipairs(names) do first[name]=key(name) end
for _,name in ipairs(names) do
    check(first[name]==reference(name),"first call matches a fresh copy: "..name)
    check(key(name)==first[name] and key(name)==first[name],"repeat call matches: "..name)
    if literal[name] then check(first[name]==literal[name],"literal key: "..name) end
end

-- Non-strings stay nil, before and after strings were memoized.
local fresh=load()
for _,pass in ipairs({"before","after"}) do
    local k=pass=="before" and fresh or key
    check(k(nil)==nil and k(7)==nil and k({})==nil and k(true)==nil,pass..": nil, number, table, true give nil")
    if pass=="before" then fresh("Alice") end
end

-- The second call does not fold again.
do
    local calls,real=0,string.gsub
    string.gsub=function(...) calls=calls+1; return real(...) end
    local k=load()
    local ok,err=pcall(function()
        k("Memo Name"); local afterFirst=calls
        k("Memo Name"); k("Memo Name")
        check(afterFirst>=1 and calls==afterFirst,"repeat call does not call gsub again")
    end)
    string.gsub=real
    assert(ok,err)
end

-- Cap reset: results stay right and the memo is bounded.
do
    local k=load()
    local function name(i) return "Nom"..string.rep("A",i%7).." Éa"..string.rep("b",math.floor(i/7)) end
    local count,real=0,string.gsub
    local earlyKey=k(name(1))
    for i=2,4096 do k(name(i)) end
    local lastBeforeReset=k(name(4097))
    local early,late,atReset=reference(name(1)),reference(name(5000)),reference(name(4097))
    for i=4098,5000 do k(name(i)) end
    check(k(name(1))==early and earlyKey==early,"early name right after the reset")
    check(k(name(5000))==late,"late name right after the reset")
    check(lastBeforeReset==atReset and k(name(4097))==atReset,"name stored at the reset")
    string.gsub=function(...) count=count+1; return real(...) end
    local ok,err=pcall(function()
        local probe=load()
        for i=1,4097 do probe(name(i)) end
        local before=count
        probe(name(4097)); check(count==before,"name stored at the reset is still memoized")
        probe(name(1)); check(count>before,"early name folds again after the reset")
    end)
    string.gsub=real
    assert(ok,err)
end

-- The size restarts at the reset, and a full memo of exactly 4096 names keeps all of them.
do
    local function name(i) return "Tam"..string.rep("A",i%7).." Éa"..string.rep("b",math.floor(i/7)) end
    local calls,real=0,string.gsub
    string.gsub=function(...) calls=calls+1; return real(...) end
    local ok,err=pcall(function()
        local k=load()
        for i=1,4096 do k(name(i)) end
        local before=calls
        k(name(1)); k(name(4096))
        check(calls==before,"4096 stored names are all still memoized")
        k(name(4097))
        k(name(6000)); k(name(6001))
        before=calls
        k(name(6000)); k(name(6001))
        check(calls==before,"after the reset the size restarts: two new names both stay memoized")
    end)
    string.gsub=real
    assert(ok,err)
end

-- Exactly one return value.
check(select("#",key("Alice"))==1 and select("#",key("Alice"))==1,"one return value, folded and memoized")
check(select("#",key(nil))==1,"one return value for a non-string")

if failed>0 then os.exit(1) end
print("RESULT name_key_memo "..passed.." passed")
