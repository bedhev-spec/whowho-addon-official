-- Nav states and tooltips, header without build string, version line in Settings, footer band. Simulated.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function same(a,b)
    if not a or not b then return false end
    for i=1,4 do if math.abs((a[i] or 1)-(b[i] or 1))>1e-6 then return false end end
    return true
end
local function boot(viewport)
    local p,s,e=H.fresh(root,nil,viewport,{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    return p,s,e,p.Shell
end

for _,case in ipairs({{"wide",1284},{"intermediate",1054},{"compact",724}}) do
    local mode,vw=case[1],case[2]
    local p,s,e,S=boot({vw,800})
    local C=p.colors
    check(S.layoutMode==mode,mode.." layout mode")
    local compactNav=S.navFrame:GetWidth()==p.LayoutMetrics.compactNavWidth
    for _,section in ipairs({"friend","blacklist","guildBlacklist","encounters","achievements","settings"}) do
        S.SetSection(section)
        for key,button in pairs(S.nav) do
            local on=key==section
            local tag=key.." in "..section.." ("..mode..")"
            check(same(button.icon.vertexColor,on and C.copper or C.muted),"icon colour "..tag)
            check(same(button.label.textColor,on and C.text or C.body),"label colour "..tag)
            check((button.label.fontStyle[1]:find("SemiBold",1,true)~=nil)==on,"label weight "..tag)
            check(same(button.background.color,on and C.selected or button.baseColor),"fill "..tag)
        end
    end
    local g=S.nav.guildBlacklist
    if not compactNav then
        -- Layout ends in a Refresh that repaints the nav, so read the role Layout itself applies.
        local function layoutRole()
            local role,realType
            realType=p.Type
            p.Type=function(label,name) if label==g.label and not role then role=name end; return realType(label,name) end
            S.Layout(); p.Type=realType
            return role
        end
        S.SetSection("guildBlacklist")
        check(layoutRole()=="action","Layout gives the selected Guild Blacklist label the action role")
        local selectedHeight=g:GetHeight()
        check(g.label.fontStyle[2]==14 and g.label.fontStyle[1]:find("SemiBold",1,true),"wide Guild Blacklist label is 14 px semibold when selected")
        S.SetSection("friend")
        check(layoutRole()=="nav","Layout gives the unselected Guild Blacklist label the nav role")
        check(g.label.fontStyle[2]==14 and not g.label.fontStyle[1]:find("SemiBold",1,true),"wide Guild Blacklist label is 14 px regular when not selected")
        check(g:GetHeight()==selectedHeight,"Guild Blacklist nav height does not change with selection")
    end
    check(S.nav.guildBlacklist.icon.texCoord[3]==132/256,"Guild Blacklist keeps its own glyph")

    -- Compact nav is icons plus tooltips; wide nav shows labels and no tooltip.
    for key,button in pairs(S.nav) do
        e.GameTooltip:Hide()
        s:fire(button,"OnEnter")
        local shown=e.GameTooltip:IsShown()
        check(shown==compactNav,"nav tooltip only when compact: "..key.." ("..mode..")")
        if shown then check(e.GameTooltip:GetText()==p.L(button.caption),"tooltip names "..key) end
        s:fire(button,"OnLeave")
        check(not e.GameTooltip:IsShown(),"nav tooltip hides on leave: "..key.." ("..mode..")")
    end

    -- Header: no build string anywhere under the window title.
    for _,node in ipairs(s.nodes) do
        if node.kind=="FontString" and node:GetParent()==S.window then
            check(not tostring(node:GetText()):find(p.version,1,true),"no build string in the window header")
        end
    end

    -- Footer band: neutral fill under the panes, 1 px bronze rule on top, text inside.
    local band,rule=S.footerBand,S.footerRule
    check(same(band.color,C.raised) and same(rule.color,C.copper) and rule:GetHeight()==1,"footer band and rule colours ("..mode..")")
    local p1,p2=band.points[1],band.points[2]
    check(p1[1]=="TOPLEFT" and p1[2]==6 and p1[3]==-680 and p2[1]=="BOTTOMRIGHT" and p2[2]==-6 and p2[3]==6,
        "footer band spans the window under the panes ("..mode..")")
    check(rule.points[1][2]==band and rule.points[2][2]==band and rule.points[1][1]=="TOPLEFT" and rule.points[2][1]=="TOPRIGHT",
        "rule rides the band top edge ("..mode..")")
    -- Flush: the band corner (x+y=12) lies under the rim, which is opaque to x+y=20 and drawn above every pane.
    local rimFrame
    for _,node in ipairs(s.nodes) do if node.texture==p.media.."LedgerRim.tga" then rimFrame=node:GetParent() end end
    local above=rimFrame~=nil
    for _,pane in ipairs({S.navFrame,S.list,S.details,S.settings,S.encounters,S.achievements}) do
        above=above and rimFrame:GetFrameLevel()>pane:GetFrameLevel()
    end
    check(above,"rim frame is drawn above panes ("..mode..")")
    check(rule.layer=="ARTWORK" and band.layer=="BORDER","rule draws above the band ("..mode..")")
    local _,fx,fy=S.footer:GetPoint()
    local textH=S.footer:GetStringHeight(); local mid=-fy+textH/2
    check(fx==24 and math.abs(mid-697)<=2,"footer text is centred in the band ("..mode..")")
    check(fx+(720-(-fy+textH))>=21,"footer text clears the bottom-left chamfer ("..mode..")")
end

-- A palette swap recolours the band, rule and selected nav icon in wide and compact nav.
for _,vw in ipairs({1284,724}) do
    local p,s,e,S=boot({vw,800})
    local C=p.colors
    S.SetSection("friend")
    local before,copperBefore={table.unpack(C.raised)},{table.unpack(C.copper)}
    local palette=p.interfaceColors[2]
    p.ApplyInterfaceColor(palette.id)
    check(not same(before,C.raised) and not same(C.copper,copperBefore),"palette changes raised and copper")
    check(same(S.footerBand.color,C.raised) and same(S.footerRule.color,C.copper),"band and rule follow the palette at "..vw)
    check(same(S.nav.friend.icon.vertexColor,C.copper) and same(S.nav.blacklist.icon.vertexColor,C.muted),"nav icons follow the palette at "..vw)
    S.SetSection("blacklist")
    check(same(S.nav.friend.icon.vertexColor,C.muted) and same(S.nav.blacklist.icon.vertexColor,C.copper),"selection moves the copper icon at "..vw)
end

do
    -- Compact has no side pane, so the version stays the last line of General (the pane carries it otherwise).
    local p,s,e,S=boot({724,800})
    check(S.layoutMode=="compact","the viewport is a compact layout")
    S.SetSection("settings")
    S.settings:Arrange(S.settings:GetWidth())
    local found
    for _,node in ipairs(s.nodes) do
        if node.kind=="FontString" and node:GetText()==p.L("Version %s",p.version) and not found then found=node end
    end
    check(found,"Settings General shows the version line")
    check(found:GetText():find(p.version,1,true),"version line carries the build string")
    local content,title=found:GetParent()
    for _,node in ipairs(s.nodes) do
        if node.topEdge and node.caption:GetText()==p.L("Window") and node:GetParent()==content then title=node end
    end
    check(title,"version line shares its parent with the General section titles")
    local _,_,vy=found:GetPoint()
    for _,node in ipairs(s.nodes) do
        if node~=found and node:GetParent()==content and node.points[1] and node.points[1][1]=="TOPLEFT" and type(node.points[1][3])=="number" then
            check(-vy>=-node.points[1][3]+(node:GetHeight() or 0)-1,"version line sits below every General row")
        end
    end
    check(-vy+found:GetStringHeight()<=content:GetHeight(),"version line fits the General content height")
    check(same(found.textColor,p.colors.muted),"version line is muted")
end

print(("RESULT ledger-chrome %d passed"):format(count))
