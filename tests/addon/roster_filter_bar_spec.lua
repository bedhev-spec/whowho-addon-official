-- Filter bar: facet captions, per-facet clear, Clear filters link, header sort, page memory.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; assert(value,label) end

for _,locale in ipairs({"enUS","frFR","deDE"}) do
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

    -- The compact Filters button is 124 px fixed, with a 20 px icon and a 7 px gap; no page shows it today.
    local toggle=S.filterToggle
    for _,text in ipairs({p.L("Filters"),p.L("Filters (%d)",3)}) do
        toggle.label:SetText(text)
        check(toggle.label:GetUnboundedStringWidth()+toggle.icon:GetWidth()+7<=toggle:GetWidth(),locale.." fits the button: "..text)
    end
end

-- French and German at the narrowest window, hidden labels measuring 0 (as the guild strip spec models).
for _,language in ipairs({"frFR","deDE"}) do
    local clock={region=3,time=100}
    local p,s,e=H.fresh(root,nil,{440,740},clock)
    e.GetLocale=function() return language end
    local create=e.CreateFrame
    e.CreateFrame=function(...)
        local frame=create(...)
        local createLabel=frame.CreateFontString
        function frame:CreateFontString(...)
            local label=createLabel(self,...)
            local measure=label.GetUnboundedStringWidth
            function label:GetUnboundedStringWidth()
                if not self:IsVisible() then return 0 end
                return measure(self)
            end
            return label
        end
        return frame
    end
    s:event("ADDON_LOADED","WhoWho")
    p.Toggle()
    local S=p.Shell
    local C=p.colors
    for i=1,14 do check(p.manual.save(nil,"friend","Person"..string.char(64+i).." Kin",""),"saved") end
    S.Refresh()
    local role,class,status=S.facetLinks.roleFilter,S.facetLinks.classFilter,S.facetLinks.statusFilter
    local function linkInside(label)
        local _,x=S.resetFacets:GetPoint()
        check(S.resetFacets:IsVisible() and S.resetFacets:GetWidth()>=math.ceil(S.resetFacets.label:GetUnboundedStringWidth())+10
            and x+S.resetFacets:GetWidth()<=S.list:GetWidth()-24,label.." link is sized and stays inside the list")
    end
    status:Click(); S.filterChoices.statusFilter.ALL:Click()
    S.statusFilter=nil
    S.Refresh()
    role:Click(); S.filterChoices.roleFilter.UNASSIGNED:Click()
    linkInside("first pick")
    S.roleFilter=nil; S.Refresh()
    class:Click(); S.filterChoices.classFilter.UNASSIGNED:Click()
    S.statusFilter=nil
    S.nav.blacklist:Click(); S.nav.friend:Click()
    check(S.classFilter=="UNASSIGNED" and S.resetFacets:IsVisible(),"class alone shows the link")
    S.classFilter=nil; S.Refresh()
    status:Click()
    local choice
    for key,button in pairs(S.filterChoices.statusFilter) do if key~="ALL" then choice=button break end end
    choice:Click()
    check(S.statusFilter~=nil and S.resetFacets:IsVisible(),"presence alone shows the link")
    linkInside("presence")
    do
        local _,sx,sy=status:GetPoint(); local _,lx,ly=S.resetFacets:GetPoint()
        check(sy==ly and lx==sx+status:GetWidth()+6,"link sits 6 px after the last facet")
    end
    S.statusFilter=nil; S.Refresh()

    -- x details: offset reset, menu closed, tooltip gone, level above the shield, flush with its facet.
    role:Click(); S.filterChoices.roleFilter.UNASSIGNED:Click()
    local x=role.clear
    check(x:GetFrameLevel()>S.filterShield:GetFrameLevel() and x:GetFrameLevel()>role:GetFrameLevel()
        and x:GetWidth()==16 and select(2,x:GetPoint())==0,"x sits inside its facet above the shield")
    check(S.filterChoices.roleFilter.UNASSIGNED.indicator.vertexColor[1]==C.copper[1]
        and S.filterChoices.roleFilter.UNASSIGNED.indicator.vertexColor[2]==C.copper[2],"selected check is bronze")
    check(S.resetFacets.label.textColor[1]==C.muted[1] and S.resetFacets.label.textColor[2]==C.muted[2],"link is muted")
    -- One accent: active facet and selected choice read bronze (never teal) and follow a preset.
    local function lum(c) local function lin(v) return v<=.03928 and v/12.92 or ((v+.055)/1.055)^2.4 end return .2126*lin(c[1])+.7152*lin(c[2])+.0722*lin(c[3]) end
    local function ratio(f,g) local x,y=lum(f),lum(g); if x<y then x,y=y,x end return (x+.05)/(y+.05) end
    local choice=S.filterChoices.roleFilter.UNASSIGNED
    for _,id in ipairs({p.defaultInterfaceColor,"cyanSlate","slateBlue","forestGreen","beige","graphite","umber"}) do
        p.SetInterfaceColor(id)
        check(role.label.textColor[1]==C.copperHover[1] and role.label.textColor[3]==C.copperHover[3]
            and choice.label.textColor[2]==C.copperHover[2] and role.label.textColor[3]~=C.teal[3],id.." active facet and selected choice are bronze, not teal")
        for _,surface in ipairs({"panel","raised","hover","selectedHover","friendSelected"}) do
            check(ratio(C.copperHover,C[surface])>=4.5,id.." active text reaches 4.5:1 on "..surface)
        end
    end
    p.SetInterfaceColor(p.defaultInterfaceColor)
    S.offset=3
    s:fire(class,"OnEnter")
    check(S.filterMenu:IsShown(),"hover opens a menu")
    s:fire(x,"OnEnter"); check(e.GameTooltip:IsShown(),"x shows its tooltip")
    x:Click()
    check(not S.filterMenu:IsShown() and S.offset==0 and S.roleFilter==nil and not e.GameTooltip:IsShown(),"x closes the menu, resets the page, hides its tooltip")
    s:fire(role,"OnEnter")
    check(not S.filterMenu:IsShown(),"no hover-open right after x")
    role:Click()
    check(S.filterMenu:IsShown(),"a click still opens inside the window")
    S.filterMenu:Hide()
    clock.time=clock.time+1
    s:fire(role,"OnEnter")
    check(S.filterMenu:IsShown(),"hover works again later")
    S.filterMenu:Hide()
    -- Without a readable clock the x sets no block.
    local getTime=e.GetTime
    role:Click(); S.filterChoices.roleFilter.UNASSIGNED:Click()
    e.GetTime=function() return nil end
    S.hoverBlockUntil=nil
    role.clear:Click()
    s:fire(role,"OnEnter")
    check(S.filterMenu:IsShown(),"hover opens when the clock is unreadable")
    S.filterMenu:Hide(); e.GetTime=getTime

    -- Blacklist x.
    S.nav.blacklist:Click()
    class:Click(); S.filterChoices.classFilter.WARLOCK:Click()
    check(S.classFilter=="WARLOCK" and class.clear:IsShown() and S.resetFacets:IsVisible(),"blacklist class active")
    linkInside("blacklist")
    class.clear:Click()
    check(S.classFilter==nil and not S.resetFacets:IsShown(),"blacklist x clears the class")
end
print("RESULT roster_filter_bar "..count.." passed")
