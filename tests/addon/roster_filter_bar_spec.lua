-- Filter bar: facet captions, per-facet clear, Clear filters link, header sort, page memory.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; assert(value,label) end

for _,locale in ipairs({"enUS","frFR"}) do
    local p,s,e=H.fresh(root,nil,{1280,800},{region=3,time=100})
    e.GetLocale=function() return locale end
    s:event("ADDON_LOADED","WhoWho")
    p.Toggle()
    local S=p.Shell
    local function caption(key,option) return p.L("%s: %s",p.L(key),p.L(option)) end
    for _,name in ipairs({"Alpha Kin","Bravo Kin"}) do check(p.manual.save(nil,"friend",name,""),"saved") end
    S.Refresh()
    local role,class=S.facetLinks.roleFilter,S.facetLinks.classFilter
    check(not role.clear:IsShown() and not S.resetFacets:IsShown(),locale.." nothing to clear at first")
    check(role.label:GetText()==p.L("Role"),locale.." idle facet shows only its name")

    role:Click(); S.filterChoices.roleFilter.TANK:Click()
    check(S.roleFilter=="TANK" and role.label:GetText()==caption("Role","Tank"),locale.." facet reads Role: Tank")
    check(role.clear:IsShown() and not role.caret:IsShown() and S.resetFacets:IsShown(),locale.." active facet offers x and the link")
    class:Click(); S.filterChoices.classFilter.MAGE:Click()
    check(S.classFilter=="MAGE" and class.clear:IsShown(),locale.." second facet active")
    check(S.filterChoices.roleFilter.TANK.indicator:IsShown(),locale.." selected option shows its check")

    -- Pages remember their filters across navigation.
    S.nav.blacklist:Click(); check(S.roleFilter==nil and S.classFilter==nil,locale.." other page has its own filters")
    S.nav.friend:Click()
    check(S.roleFilter=="TANK" and S.classFilter=="MAGE" and role.label:GetText()==caption("Role","Tank"),locale.." saved filters reload")

    role.clear:Click()
    check(S.roleFilter==nil and S.classFilter=="MAGE" and not role.clear:IsShown() and role.caret:IsShown()
        and class.clear:IsShown(),locale.." x clears only its facet")
    S.resetFacets:Click()
    check(S.roleFilter==nil and S.classFilter==nil and S.statusFilter==nil and not S.resetFacets:IsShown()
        and class.label:GetText()==p.L("Class"),locale.." Clear filters link clears all")

    local before=S.sortButton.label:GetText()
    S.sortButton:Click()
    check(S.sortByName==false and S.sortButton.label:GetText()~=before,locale.." Character header toggles sort")
    S.sortButton:Click()
    check(S.sortByName and S.sortButton.label:GetText()==before,locale.." sort toggles back")
end
print("RESULT roster_filter_bar "..count.." passed")
