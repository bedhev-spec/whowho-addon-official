-- WoW Forever look, detail toolbar icons and reason chips: a hover keeps the icon colour; chips have their own edge, fill and white text. Simulated.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/skin_support.lua")(root,H)
local E=dofile(root.."/tests/addon/encounter_support.lua")(root)
local unpack=table.unpack or unpack
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function near(a,b) return math.abs(a-b)<1e-6 end
local function hexIs(color,hex)
    if not color then return false end
    for i=1,3 do if not near(color[i],tonumber(hex:sub(i*2-1,i*2),16)/255) then return false end end
    return true
end
local function same(a,b)
    if not a or not b or #a~=#b then return false end
    for i=1,#a do if not near(a[i],b[i]) then return false end end
    return true
end
local function lin(v) return v<=.03928 and v/12.92 or ((v+.055)/1.055)^2.4 end
local function lum(c) return .2126*lin(c[1])+.7152*lin(c[2])+.0722*lin(c[3]) end
local function contrast(a,b) local x,y=lum(a)+.05,lum(b)+.05; if x<y then x,y=y,x end return x/y end
local function fire(b,event,...) b.scripts[event](b,...) end

-- Bordered icon buttons: the icon keeps one colour through every state.
local p,s,e,S=K.boot(1284,{theme="forever"})
local body,disabled=p.colors.body,p.colors.disabled
-- Which toolbar buttons the fixture shows and enables: all three on both.
local wanted={friend={edit=true,move=true,check=true},blacklist={edit=true,move=true,check=true}}
for _,section in ipairs({"friend","blacklist"}) do
    S.SetSection(section); S.Select(S.filtered[1])
    for name,button in pairs({edit=S.editButton,move=S.moveButton,check=S.checkStatus}) do
        local tag=section.." "..name
        check(button:IsShown()==wanted[section][name] and (not wanted[section][name] or button:IsEnabled()),tag..": shown and enabled as the fixture gives it")
        if wanted[section][name] then
            check(same(button.icon.vertexColor,body),tag..": the icon is body colour at rest")
            fire(button,"OnEnter"); check(same(button.icon.vertexColor,body),tag..": and under the pointer")
            fire(button,"OnMouseDown","LeftButton"); check(same(button.icon.vertexColor,body),tag..": and pressed")
            fire(button,"OnMouseUp","LeftButton"); check(same(button.icon.vertexColor,body),tag..": and released")
            fire(button,"OnLeave"); check(same(button.icon.vertexColor,body),tag..": and after leaving")
            p.SetEnabled(button,false); check(same(button.icon.vertexColor,disabled),tag..": a disabled icon is the disabled colour")
            p.SetEnabled(button,true); check(same(button.icon.vertexColor,body),tag..": enabling gives the body colour back without a new render")
        end
    end
end
-- A plain gold button (not bordered) keeps its gold label.
do
    local b=S.addButton
    check(b and not b.edges,"the Add button is no bordered icon button")
    check(b:IsShown() and b:IsEnabled() and hexIs(b.label.textColor,"FFD100"),"the Add button label is gold at rest")
    fire(b,"OnEnter"); check(hexIs(b.label.textColor,"FFD100"),"and under the pointer")
    fire(b,"OnLeave"); check(hexIs(b.label.textColor,"FFD100"),"and after leaving")
end

-- General rule: pointer in and out leaves every visible enabled button as it was.
local function walk(node,list)
    for _,child in ipairs(node.children or {}) do
        if child.kind=="Button" and child:IsVisible() and child:IsEnabled() and child.scripts and child.scripts.OnEnter and child.scripts.OnLeave then list[#list+1]=child end
        walk(child,list)
    end
    return list
end
local function audit(tag,bordered)
    local met=0
    for _,b in ipairs(walk(e.UIParent,{})) do
        local label=b.label and b.label.textColor and {unpack(b.label.textColor)}
        local icon=b.icon and b.icon.vertexColor and {unpack(b.icon.vertexColor)}
        fire(b,"OnEnter")
        if b.edges then met=met+1; check(same(icon,b.icon.vertexColor),tag..": a bordered icon is the same under the pointer") end
        fire(b,"OnLeave")
        local what=tag.." "..tostring(b.label and b.label.GetText and b.label:GetText())
        check(not label or same(label,b.label.textColor),what..": the label colour is the same after a hover")
        check(not icon or same(icon,b.icon.vertexColor),what..": the icon colour is the same after a hover")
    end
    check(met==(bordered or 0),tag..": the audit met "..met.." bordered icon buttons, wanted "..(bordered or 0))
end
-- The pages are rendered fresh with a record selected, so the detail toolbar is there to audit.
for _,section in ipairs({"friend","blacklist"}) do
    S.SetSection(section); S.Select(S.filtered[1])
    audit(section,3)
end
-- The editor, the filter menu and the delete dialog, opened over each list and closed again.
-- Not covered: the add dialog's inner pickers and the tooltips.
for _,section in ipairs({"friend","blacklist"}) do
    S.SetSection(section); S.Select(S.filtered[1])
    S.filterMenu:Show(); check(S.filterMenu:IsShown(),section..": the filter menu opens"); audit(section.." filter menu",3); S.filterMenu:Hide()
    S.editor.Open(S.selected,section,"",false); check(S.editor.IsShown(),section..": the editor opens"); audit(section.." editor",3); S.editor.Hide()
    S.rows[1].deleteButton:Click(); check(S.deleteDialog:IsShown(),section..": the delete dialog opens"); audit(section.." delete dialog",3)
    S.deleteDialog:Hide()
    check(not S.deleteDialog:IsShown() and not S.filterMenu:IsShown() and not S.editor.IsShown(),section..": all closed again")
end
for _,section in ipairs({"guildBlacklist","achievements"}) do S.SetSection(section); audit(section) end
S.SetSection("encounters")
for _,view in ipairs({"group","pvp","blacklist"}) do S.SetEncountersView(view); audit("encounters "..view) end
S.SetSection("settings")
for _,tab in ipairs({"alerts","friends","encounters","changelog","general","transfer"}) do S.settingsTabs[tab]:Click(); audit("settings "..tab) end

-- A pager's arrows are gold, not the cream of the bordered icons.
do
    local pager=p.Pager(e.UIParent,function() end,function() return false end)
    pager:SetPage(2,3)
    for name,b in pairs({prev=pager.prev,next=pager.next}) do
        check(b:IsEnabled() and hexIs(b.icon.vertexColor,"FFD100"),"pager "..name..": gold at rest")
        fire(b,"OnEnter"); check(hexIs(b.icon.vertexColor,"FFD100"),"pager "..name..": gold under the pointer")
        fire(b,"OnLeave"); check(hexIs(b.icon.vertexColor,"FFD100"),"pager "..name..": gold after leaving")
    end
end

-- Chips: Forever edge, fill and white text, readable.
local function chipsIn(frame)
    local list={}
    local function look(node)
        for _,child in ipairs(node.children or {}) do
            if type(child.text)=="table" and child:IsShown() and child:GetHeight()==20 then list[#list+1]=child end
            look(child)
        end
    end
    look(frame)
    return list
end
local function paintOf(chip)
    local edge,fill
    for _,t in ipairs(chip.children) do if t.layer=="BACKGROUND" then edge=t.color elseif t.layer=="BORDER" then fill=t.color end end
    return edge,fill,chip.text.textColor
end
local function chipLook(chip,tag)
    local edge,fill,ink=paintOf(chip)
    check(hexIs(edge,"A98C63") and edge[4]==1,tag..": edge A98C63, opaque")
    check(hexIs(fill,"4A3826") and fill[4]==1,tag..": fill 4A3826, opaque")
    check(same(ink,p.colors.text) and hexIs(ink,"FFFFFF"),tag..": white text")
    check(contrast(ink,fill)>=7,tag..": the text reads on the fill, 7 or more: small letters, 5.4 was not readable in the game ("..string.format("%.2f",contrast(ink,fill))..")")
end
S.SetSection("blacklist"); S.Select(S.filtered[1])
local shown=chipsIn(S.details)
check(#shown>=1,"the Blacklist detail shows a chip")
for i,chip in ipairs(shown) do chipLook(chip,"blacklist chip "..i) end
local heightBefore=shown[1]:GetHeight()
S.detail.reasonChips.Set({"One","Two","Three","Four","Five"},300,200,0)
shown=chipsIn(S.details)
check(#shown==5,"a second Set shows five chips")
for i,chip in ipairs(shown) do chipLook(chip,"blacklist chip after a second Set "..i); check(chip:GetHeight()==heightBefore,"chip "..i.." keeps its height") end
p.ApplyInterfaceColor(p.interfaceColors[2].id)
chipLook(chipsIn(S.details)[1],"after a palette switch")

do
    local c=E.world({},{},nil,nil,{theme="forever",leaderboardNoticeSeen=true},function(env) K.install(env) end)
    local person=c.s:add("Aria Stone","gx",{"griefing","spam","fraud"})
    c.record(person,100)
    c.open(); assert(c.pane:Refresh(1))
    S=c.p.Shell; p=c.p
    local list=chipsIn(c.pane)
    check(#list==3,"the encounter detail shows three chips")
    for i,chip in ipairs(list) do chipLook(chip,"encounter chip "..i) end
end

-- The WhoWho look keeps its chips.
do
    local w,ws,we=H.fresh(root,nil,{1284,800},{region=3,time=100})
    ws:event("ADDON_LOADED","WhoWho")
    assert(w.manual.save(nil,"blacklist","Shared Stone","n",nil,{"other"}))
    w.Toggle(); w.Shell.SetSection("blacklist"); w.Shell.Select(w.Shell.filtered[1])
    local list=chipsIn(w.Shell.details)
    check(#list==1,"the WhoWho look shows its chip")
    local edge,fill,ink=paintOf(list[1])
    check(same(edge,w.colors.controlBorder) and same(fill,w.colors.hover) and same(ink,w.colors.body),"the WhoWho chip keeps the palette colours")
end

print(("RESULT skin chips %d passed"):format(count))
