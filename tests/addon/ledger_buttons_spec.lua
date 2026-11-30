-- Flat Ledger buttons, accent and input boundary. Simulated widgets: no client look established.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function rgb(hex)
    return {tonumber(hex:sub(1,2),16)/255,tonumber(hex:sub(3,4),16)/255,tonumber(hex:sub(5,6),16)/255,1}
end
local function same(actual,expected)
    if not actual or #actual~=#expected then return false end
    for i,v in ipairs(expected) do if math.abs(actual[i]-v)>1e-9 then return false end end
    return true
end
local function lum(c)
    local function lin(v) return v<=.03928 and v/12.92 or ((v+.055)/1.055)^2.4 end
    return .2126*lin(c[1])+.7152*lin(c[2])+.0722*lin(c[3])
end
local function ratio(a,b)
    local x,y=lum(a),lum(b)
    if x<y then x,y=y,x end
    return (x+.05)/(y+.05)
end
local function over(top,under)
    local a=top[4]
    return {top[1]*a+under[1]*(1-a),top[2]*a+under[2]*(1-a),top[3]*a+under[3]*(1-a),1}
end

local p,s=H.fresh(root,nil,nil,{region=3,time=100})
s:event("ADDON_LOADED","WhoWho")
p.Toggle()
local S,C=p.Shell,p.colors

-- Default accent and the other presets' own values.
check(same(C.copper,rgb("B08A68")) and same(C.copperHover,rgb("C29A78")) and same(C.copperPressed,rgb("A28062")),
    "default accent is bronze B08A68 with hover and pressed")
local presetCopper={cyanSlate="F0AE78",slateBlue="B0CEF0",forestGreen="C0D8AE",beige="DCC7A4",graphite="D5D9DD",umber="C9A183"}

-- Every flat button of the shell, by role.
local function named(caption)
    for _,node in ipairs(s.nodes) do
        if node.kind=="Button" and node.rounded and node.label and node.label:GetText()==caption then return node end
    end
end
local controls=S.editor.controls
local buttons={
    S.addButton,S.refreshButton,S.editButton,S.moveButton,S.deleteConfirm,S.deleteCancel,
    controls.formSave,controls.formCancel,S.testBannerButton,
    named(p.L("Close")),named(p.L("View Blacklist entry")),named(p.L("Previous")),named(p.L("Next")),
}
check(#buttons==13,"every page and dialog button is found")
for index,button in ipairs(buttons) do
    check(button.rounded=="primary" or button.rounded=="quiet","button "..index.." uses the flat skin")
    check(button.flatFill and #button.flatEdge==4 and not button.skin:IsShown(),"button "..index.." has a fill and four edges")
    check(button:GetHeight()==24,"button "..index.." is 24 px high")
    check(button:GetWidth()>0 and button.scripts.OnClick~=nil,"button "..index.." is sized and clickable")
    check(button.flatFill.allPoints==button and button.flatFill.layer=="BACKGROUND","button "..index.." fill covers the button, behind its edges")
    -- Top, bottom, left, right: own corners, exactly 1 px thick, drawn above the fill.
    for side,sides in ipairs({{"TOPLEFT","TOPRIGHT",true},{"BOTTOMLEFT","BOTTOMRIGHT",true},{"TOPLEFT","BOTTOMLEFT",false},{"TOPRIGHT","BOTTOMRIGHT",false}}) do
        local edge=button.flatEdge[side]
        local thick,long=edge:GetHeight(),edge:GetWidth()
        if not sides[3] then thick,long=long,thick end
        check(#edge.points==2 and edge.points[1][1]==sides[1] and edge.points[2][1]==sides[2],
            "button "..index.." edge "..side.." is anchored to its own side")
        check(thick==1 and long==0,"button "..index.." edge "..side.." is exactly 1 px thick")
        check(edge.layer=="BORDER" and edge.layer~=button.flatFill.layer,"button "..index.." edge "..side.." is drawn above the fill")
    end
end
check(S.addButton.icon and S.refreshButton.icon,"the add and refresh buttons carry icons")
check(S.addButton.rounded=="primary" and S.deleteConfirm.rounded=="primary" and controls.formSave.rounded=="primary"
    and S.refreshButton.rounded=="quiet" and S.editButton.rounded=="quiet" and controls.formCancel.rounded=="quiet",
    "primary and secondary kinds are kept")

-- Kinds and states.
local function press(button) s:fire(button,"OnEnter"); s:fire(button,"OnMouseDown","LeftButton") end
local function release(button) s:fire(button,"OnMouseUp","LeftButton"); s:fire(button,"OnLeave") end
local function edges(button,color)
    for _,edge in ipairs(button.flatEdge) do if not same(edge.color,color) then return false end end
    return true
end
local function checkStates(id)
    local primary,quiet,danger=S.addButton,S.refreshButton,S.deleteConfirm
    check(same(primary.flatFill.color,C.copper) and edges(primary,C.clear) and same(primary.label.textColor,C.ink),
        id.." primary rest: accent fill, ink label, no outline")
    check(same(primary.icon.vertexColor,C.ink),id.." primary icon is tinted ink")
    s:fire(primary,"OnEnter"); check(same(primary.flatFill.color,C.copperHover),id.." primary hover")
    s:fire(primary,"OnMouseDown","LeftButton"); check(same(primary.flatFill.color,C.copperPressed),id.." primary pressed")
    release(primary); check(same(primary.flatFill.color,C.copper),id.." primary restores")
    check(same(quiet.flatFill.color,C.clear) and edges(quiet,C.controlBorder) and same(quiet.label.textColor,C.body),
        id.." secondary rest: clear fill, controlBorder outline")
    check(same(quiet.icon.vertexColor,C.body),id.." secondary icon is tinted body")
    s:fire(quiet,"OnEnter"); check(same(quiet.flatFill.color,C.actionHover) and edges(quiet,C.controlBorder),id.." secondary hover")
    s:fire(quiet,"OnMouseDown","LeftButton"); check(same(quiet.flatFill.color,C.actionPressed),id.." secondary pressed")
    release(quiet); check(same(quiet.flatFill.color,C.clear),id.." secondary restores")
    check(same(danger.flatFill.color,C.danger) and same(danger.label.textColor,C.text),id.." destructive rest")
    s:fire(danger,"OnEnter"); check(same(danger.flatFill.color,C.dangerHover),id.." destructive hover")
    s:fire(danger,"OnMouseDown","LeftButton"); check(same(danger.flatFill.color,C.dangerPressed),id.." destructive pressed")
    release(danger)
    for _,button in ipairs({primary,quiet,danger}) do
        p.SetEnabled(button,false)
        check(same(button.flatFill.color,C.clear) and edges(button,C.line) and same(button.label.textColor,C.muted),
            id.." disabled reads as a muted outline")
        check(not button.icon or same(button.icon.vertexColor,C.muted),id.." disabled icon is muted")
        s:fire(button,"OnEnter"); check(same(button.flatFill.color,C.clear),id.." disabled ignores hover")
        s:fire(button,"OnLeave")
        p.SetEnabled(button,true)
    end
end
checkStates("default")

-- Contrast of every pair, every preset.
local surfaces={"background","panel"}
local function checkContrast(id)
    for _,fill in ipairs({"copper","copperHover","copperPressed"}) do
        check(ratio(C.ink,C[fill])>=4.5,id.." ink on "..fill.." reaches 4.5:1")
    end
    for _,fill in ipairs({"danger","dangerHover","dangerPressed"}) do
        check(ratio(C.text,C[fill])>=4.5,id.." text on "..fill.." reaches 4.5:1")
    end
    for _,name in ipairs(surfaces) do
        local surface=C[name]
        check(ratio(C.controlBorder,surface)>=3,id.." outline on "..name.." reaches 3:1")
        check(ratio(C.body,surface)>=4.5 and ratio(C.muted,surface)>=4.5,id.." labels on "..name.." reach 4.5:1")
        for _,state in ipairs({"actionHover","actionPressed"}) do
            check(ratio(C.body,over(C[state],surface))>=4.5,id.." body label on "..state.." over "..name.." reaches 4.5:1")
        end
    end
end
checkContrast("default")

for _,preset in ipairs(p.interfaceColors) do
    if preset.id~=p.defaultInterfaceColor then
        p.SetInterfaceColor(preset.id)
        check(same(C.copper,rgb(presetCopper[preset.id])),preset.id.." keeps its own accent")
        check(same(S.addButton.flatFill.color,C.copper) and same(S.refreshButton.flatEdge[1].color,C.controlBorder),
            preset.id.." repaints the flat buttons")
        checkStates(preset.id)
        checkContrast(preset.id)
    end
end
p.SetInterfaceColor(p.defaultInterfaceColor)
check(same(C.copper,rgb("B08A68")) and same(S.addButton.flatFill.color,rgb("B08A68")),"default accent returns")

-- Inputs: the default field art is tinted to the 1 px controlBorder boundary.
local tint,reference=S.searchBox.fieldSkin.vertexColor,rgb("718086")
check(tint and math.abs(tint[1]*reference[1]-C.controlBorder[1])<1e-9 and math.abs(tint[2]*reference[2]-C.controlBorder[2])<1e-9
    and math.abs(tint[3]*reference[3]-C.controlBorder[3])<1e-9,"default search field boundary is controlBorder")

-- Pages and dialogs: heights hold and buttons act.
check(S.addButton:GetHeight()==24,"Friends add button is 24 px high")
for _,nav in ipairs({"blacklist","guildBlacklist","encounters","settings","friend"}) do
    S.nav[nav]:Click()
    check(S.addButton:GetHeight()==24,nav.." keeps the add button 24 px high after relabel")
    local labelWidth=S.addButton.label:GetUnboundedStringWidth()
    check(S.addButton:GetWidth()==math.max(112,math.ceil(labelWidth)+45) and S.addButton:GetWidth()>=labelWidth+45,
        nav.." add button width follows its label")
end
S.addButton:Click()
check(S.editor.IsShown(),"add button opens the editor")
check(controls.formSave:GetHeight()==24 and controls.formCancel:GetHeight()==24,"editor buttons stay 24 px high")
controls.formCancel:Click()
check(not S.editor.IsShown(),"editor cancel closes it")
S.deleteDialog:Show()
S.deleteCancel:Click()
check(not S.deleteDialog:IsShown(),"delete cancel closes the dialog")
S.copyDialog:Show()
named(p.L("Close")):Click()
check(not S.copyDialog:IsShown(),"copy close closes the dialog")

-- Record footer: the rule sits 10 px above the footer buttons, as before the 24 px height.
S.nav.friend:Click()
S.addButton:Click()
controls.formName:SetText("Elan Amber"); controls.formSave:Click()
check(S.selected and S.detail.rule2:IsShown(),"a saved friend is selected with its footer rule")
local ruleTop=-S.detail.rule2.points[1][3]
local buttonTop=S.details:GetHeight()-S.editButton.points[1][3]-S.editButton:GetHeight()
check(buttonTop-ruleTop==10,"footer rule is 10 px above the footer buttons, got "..(buttonTop-ruleTop))

-- Encounters pager: the page label is centered on the Previous and Next buttons.
-- Vertical center of a frame above the pane bottom, following its first anchor.
local function vcenter(frame,pane)
    if frame==pane then return pane:GetHeight()/2 end
    local pt,rel,relPt,_,y=frame:GetPoint()
    if type(rel)~="table" then rel,relPt,y=pane,pt,select(3,frame:GetPoint()) end
    local half=rel:GetHeight()/2
    local base=vcenter(rel,pane)+(relPt:find("TOP") and half or relPt:find("BOTTOM") and -half or 0)
    local own=frame:GetHeight()>0 and frame:GetHeight() or frame:GetStringHeight()
    return base+y-(pt:find("TOP") and own/2 or pt:find("BOTTOM") and -own/2 or 0)
end
S.SetSection("encounters")
local pane=S.encounters
local prev,nextPage=named(p.L("Previous")),named(p.L("Next"))
local pageLabel
for _,child in ipairs(pane.children) do
    if child.kind=="FontString" and child:GetText()=="" then pageLabel=child end
end
check(prev and nextPage and pageLabel,"the pager buttons and its page label exist")
local labelMid,buttonMid=vcenter(pageLabel,pane),vcenter(prev,pane)
check(math.abs(labelMid-buttonMid)<1e-9 and math.abs(vcenter(nextPage,pane)-buttonMid)<1e-9,
    "page label is centered on the pager buttons, label "..labelMid.." buttons "..buttonMid)
-- Label left edge must sit at or right of the Next button's right edge.
local labelPt,labelRel,labelRelPt,labelX=pageLabel:GetPoint()
check(labelPt=="LEFT" and labelRel==nextPage and labelRelPt=="RIGHT" and labelX>=0,
    "page label starts at or right of the Next button's right edge, got "..tostring(labelPt).." "..tostring(labelRelPt).." "..tostring(labelX))

print("RESULT ledger-buttons "..count.." passed; simulated, no client look established")
