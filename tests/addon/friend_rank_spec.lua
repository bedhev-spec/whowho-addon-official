-- FriendRank: thresholds with their neighbours, next threshold, bad input and French names.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local function session(locale)
    local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
    e.GetLocale=function() return locale end
    s:event("ADDON_LOADED","WhoWho")
    return p.FriendRank,p
end

local R=session("enUS")
local cases={
    {0,1},{1,1},{4,1},{5,2},{6,2},{14,2},{15,3},{16,3},{39,3},{40,4},{41,4},{99,4},{100,5},{101,5},{5000,5},
    {-3,1},{0/0,1},{"7",1},{true,1},{{},1},{nil,1},
}
for _,c in ipairs(cases) do
    check(R.rank(c[1])==c[2],"rank of "..tostring(c[1]).." is "..c[2])
end

local want={{0,5},{5,15},{15,40},{40,100},{100,nil}}
for i,w in ipairs(want) do
    local points=({0,5,15,40,100})[i]
    local idx,cur,nxt=R.rank(points)
    check(idx==i and cur==w[1] and nxt==w[2],"thresholds at rank "..i)
    local _,cur2,nxt2=R.rank(points+1)
    check(cur2==w[1] and nxt2==w[2],"thresholds just above rank "..i)
end
check(select(3,R.rank(100000))==nil,"no next threshold at rank 5")
check(select(2,R.rank(nil))==0 and select(3,R.rank(nil))==5,"nil points read as 0")

local english={"Acquaintance","Friend","Best Friend","Ally","Sworn Ally"}
for i,n in ipairs(english) do check(R.name(i)==n,"English name "..i) end
check(R.name(0)=="Acquaintance" and R.name(nil)=="Acquaintance" and R.name(9)=="Acquaintance","unknown index falls back to rank 1")

local fr=session("frFR")
local french={"Connaissance","Ami","Meilleur ami","Allié","Allié juré"}
for i,n in ipairs(french) do check(fr.name(i)==n,"French name "..i) end
check(fr.name(fr.rank(41))=="Allié","French name of rank at 41 points")
local frR,frP=session("frFR")
check(frP.L("Friend")=="Ami","Friends list Friend key gives Ami")
frP.localeFr["Friend"]="Copain"
check(frR.name(2)=="Ami","rank 2 uses the rank context, not the plain Friend key")
check(frP.L("Friend")=="Copain","plain Friend key keeps its own French")
check(frP.LC("Ally","rank")=="Allié","LC falls back to L without a context entry")
check(select(2,session("enUS")).L("Friend")=="Friend","English Friend key unchanged")

print(string.format("RESULT friend-rank %d passed 0 failed",count))
