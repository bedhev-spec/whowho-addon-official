-- Roster rows never cross or sit below the list's bottom rule, in every section and width.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; assert(value,label) end

local function audit(S,label)
    S.Refresh()
    local _,_,ruleV=S.bottomRule:GetPoint(1)
    local _,_,rightV=S.bottomRule:GetPoint(2)
    local rule=-ruleV
    check(rule>0 and rule<S.list:GetHeight(),label.." rule inside list")
    check(rightV==ruleV,label.." rule is level")
    local shown=0
    for _,row in ipairs(S.rows) do
        if row.record then
            shown=shown+1
            local _,_,v=row:GetPoint()
            check(-v+row:GetHeight()<=rule,label.." row "..shown.." ends above rule")
        end
    end
    check(shown>0,label.." rows shown")
end

for _,viewport in ipairs({{1280,800},{1000,800},{700,800}}) do
    local p,s,e=H.fresh(root,nil,viewport,{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    local S,A=p.Shell,p.manual
    local ids={}
    for i=1,8 do
        local name="Friend"..string.char(64+i).." Kin"
        ids[i]=assert(A.save(nil,"friend",name,"",nil)).id
        assert(A.save(nil,"blacklist","Villain"..string.char(64+i).." Kin","",nil,{"other"}))
    end
    S.nav.friend:Click()
    audit(S,viewport[1].." friends")
    A.setFavorite(A.store.get(ids[3]),true); A.setFavorite(A.store.get(ids[5]),true)
    audit(S,viewport[1].." friends favorites")
    check(S.favoriteHeading:IsShown() and S.otherFriendsHeading:IsShown(),viewport[1].." both headings shown")
    S.nav.blacklist:Click()
    audit(S,viewport[1].." blacklist")
end
print("RESULT roster_bottom_rule "..count.." passed")
