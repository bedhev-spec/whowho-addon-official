-- Roster rows stay inside the list and no bottom rule is drawn, in every section and width.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; assert(value,label) end

local function audit(S,label,section)
    S.Refresh()
    check(S.bottomRule==nil,label.." has no bottom rule")
    local rule=S.rowsBottom
    local inset=40 -- the 24 px pager plus an 8 px gap on each side, on every roster page
    check(rule==S.list:GetHeight()-inset,label.." rows area ends "..inset.." px above the list bottom")
    local shown=0
    for _,row in ipairs(S.rows) do
        if row.record then
            shown=shown+1
            local _,_,v=row:GetPoint()
            check(-v+row:GetHeight()<=rule,label.." row "..shown.." ends inside the row area")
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
    audit(S,viewport[1].." friends","friend")
    A.setFavorite(A.store.get(ids[3]),true); A.setFavorite(A.store.get(ids[5]),true)
    audit(S,viewport[1].." friends favorites","friend")
    check(S.favoriteBand:IsShown() and S.otherFriendsBand:IsShown(),viewport[1].." both headings shown")
    S.nav.blacklist:Click()
    audit(S,viewport[1].." blacklist","blacklist")
end
print("RESULT roster_bottom_rule "..count.." passed")
