-- Shared world for the leaderboard_*_spec family: a stand-in for the data module and a booted window. Simulated widgets.
return function(root,H)
local K=dofile(root.."/tests/addon/skin_support.lua")(root,H)
local T={K=K}
T.names={"Sylvanas Windrunner","Cairne Bloodhoof","Thrall Warchief","Aegwynn Magna"}
T.classes={"DRUID","HUNTER","MAGE","PALADIN","PRIEST","ROGUE","SHAMAN","WARLOCK","WARRIOR"}

-- n rows in order, one place each, classes in turn.
function T.rows(n,prefix)
    local list={}
    for i=1,n do list[i]={name=(prefix or "Guild Mate").." "..string.rep("a",i%5+1),class=T.classes[(i-1)%9+1],place=i} end
    return list
end

-- The module's interface only, boot and guild hooks empty; asks and reads count the calls.
function T.backend(friends)
    local b={state="ready",on=true,asks=0,reads=0,boards={friends or {},{},{},{}}}
    b.status=function() return b.state end
    b.board=function(index) b.reads=b.reads+1; return b.boards[index] end
    b.sharing=function() return b.on end
    b.ask=function() b.asks=b.asks+1 end
    b.install,b.contextChanged,b.added=function() end,function() end,function() end
    return b
end

-- A returning player's window with the stand-in. theme: nil or "forever".
function T.boot(width,language,theme,backend,beforeLoad)
    local p,s,e,S=K.boot(width,theme and {theme=theme} or nil,nil,language,function(p)
        p.GuildLeaderboard=backend
        if beforeLoad then beforeLoad(p) end
    end)
    local reports={}
    s.errorHandler=function(err) reports[#reports+1]=tostring(err) end
    return p,s,e,S,reports
end

function T.open(S) S.nav.guildBlacklist:Click(); S.guildSwitch.buttons.guildLeaderboard:Click(); return S.leaderboard end

function T.shown(pane)
    local list={}
    for _,row in ipairs(pane.rows) do if row:IsVisible() then list[#list+1]=row end end
    return list
end

-- Every visible text under a frame.
function T.texts(frame,out)
    out=out or {}
    for _,child in ipairs(frame.children or {}) do
        if child.kind=="FontString" and child:IsVisible() then out[#out+1]=child end
        T.texts(child,out)
    end
    return out
end

-- The offsets of a frame's one point.
function T.at(frame)
    local point=frame.points[#frame.points]
    return point[#point-1],point[#point]
end

return T
end
