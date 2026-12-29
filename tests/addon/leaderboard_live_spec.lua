-- The Leaderboard page on the real data module: two simulated clients, one with the page open. Simulated widgets.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/leaderboard_support.lua")(root)
local check,sent,friends=T.check,T.sent,T.friends
local OFF="Sharing is off: you are not in the leaderboard."

local function open(c)
    c.p.Toggle()
    local S=c.p.Shell
    S.nav.guildBlacklist:Click()
    S.guildSwitch.buttons.guildLeaderboard:Click()
    return S.leaderboard,S
end

local function names(pane)
    local list={}
    for _,row in ipairs(pane.rows) do if row:IsVisible() then list[#list+1]=row.name:GetText() end end
    return table.concat(list,", ")
end

local function says(pane)
    if pane.about:IsShown() then return pane.about.info:GetText() end
    return pane.info:GetText()
end

local b=T.bus()
local a=b:member("Alma First")
friends(a,2)
b:advance(200)
local mark=#b.lb
local pane,S=open(a)
check(names(pane)=="Alma First","your own line alone: "..names(pane))
b:advance(1)
local asked=sent(b,a,mark)[1]
check(asked and asked.ask=="1","opening the page asks")

local z=b:member("Zora Second",{class="ROGUE"})
friends(z,3)
b:advance(200)
check(names(pane)=="Zora Second, Alma First","a received line appears on the open page: "..names(pane))

check(says(pane)~=OFF,"setup: sharing is on")
z.lb.setSharing(false)
b:advance(200)
check(names(pane)=="Alma First","a removal disappears: "..names(pane))
z.lb.setSharing(true)
b:advance(200)
check(names(pane)=="Zora Second, Alma First","and comes back: "..names(pane))

friends(a,2)
check(names(pane)=="Alma First, Zora Second","your new Friends count on the open page: "..names(pane))

a.lb.setSharing(false)
check(names(pane)=="Zora Second","sharing off takes your own line off the open page: "..names(pane))
check(says(pane)==OFF,"and says why: "..tostring(says(pane)))

T.guildEvent(a,false)
b:advance(30)
check(names(pane)=="" and pane.empty:IsVisible(),"no line of the guild you left: "..names(pane))
check(pane.empty:GetText():find("not in a guild",1,true),"says you have no guild: "..tostring(pane.empty:GetText()))
check(S.section=="guildLeaderboard" and pane:IsVisible(),"the page never closed")

check(#b.reports==0,"no report: "..table.concat(b.reports," / "))
check(T.H.forbiddenCalls==0,"no forbidden native call")
print(("RESULT leaderboard-live %d passed"):format(T.count()))
