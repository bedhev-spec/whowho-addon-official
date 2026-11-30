-- The detail name shares the page title's baseline; the meta line stays under it. Simulated: baseline = line centre + .3 em.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; assert(value,label) end
local function top(widget) local _,_,y=widget:GetPoint(); return -y end
local function baseline(label,boxTop,boxHeight)
    local _,size=label:GetFont()
    return boxTop+boxHeight/2+.3*size
end

for _,locale in ipairs({"enUS","frFR"}) do
    for _,viewport in ipairs({{1280,800},{1000,800},{700,800}}) do
        local p,s,e=H.fresh(root,nil,viewport,{region=3,time=100})
        e.GetLocale=function() return locale end
        s:event("ADDON_LOADED","WhoWho"); p.Toggle()
        local S,A=p.Shell,p.manual
        local friend=assert(A.save(nil,"friend","Fenris Kozo","",nil))
        assert(A.save(nil,"blacklist","Villain Kin","",nil,{"other"}))
        for _,section in ipairs({"friend","blacklist"}) do
            S.nav[section]:Click()
            S.Select(S.rows[1].record)
            local d=S.detail
            local tag=locale.." "..viewport[1].." "..section
            local title=baseline(S.pageTitle,top(S.pageTitle),S.pageTitle:GetHeight())
            if S.layoutMode~="compact" then
                local name=baseline(d.name,top(d.nameView),d.nameView:GetHeight())
                check(math.abs(title-name)<=1,tag.." name baseline "..name.." vs title "..title)
            end
            check(top(d.meta)>=top(d.nameView)+d.nameView:GetHeight(),tag.." meta stays below the name")
            if section=="friend" then
                local point,relative=S.checkStatus:GetPoint()
                check(point=="LEFT" and relative==d.name,tag.." check button follows the name line")
            end
        end
    end
end
print("RESULT detail-name-align "..count.." passed; simulated, no client look established")
