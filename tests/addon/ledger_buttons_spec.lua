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

local p,s=H.fresh(root,nil,nil,{region=3,time=100})
s:event("ADDON_LOADED","WhoWho")
p.Toggle()
local S,C=p.Shell,p.colors

-- Default accent, edges and secondary skin; the other presets keep their own accent.
check(same(C.copper,rgb("B08A68")) and same(C.copperHover,rgb("C29A78")) and same(C.copperPressed,rgb("A28062")),
    "default accent is bronze B08A68 with hover and pressed")
check(same(C.copperEdge,rgb("8E6C50")) and same(C.dangerEdge,rgb("6E2F2A")) and same(C.danger,rgb("8C3D36")),
    "default primary edge is 8E6C50, delete fill 8C3D36 and edge 6E2F2A")
check(same(C.secondary,rgb("263033")) and same(C.secondaryEdge,rgb("66777D")) and same(C.secondaryText,rgb("E4E8E6"))
    and same(C.secondaryHover,rgb("2E393D")) and same(C.secondaryPressed,rgb("1E272A")),
    "default secondary is 263033 with edge 66777D, label E4E8E6, hover 2E393D and pressed 1E272A")
local presetCopper={cyanSlate="F0AE78",slateBlue="B0CEF0",forestGreen="C0D8AE",beige="DCC7A4",graphite="D5D9DD",umber="C9A183"}

-- Every flat button of the shell, by role.
-- parent narrows the search: the roster lists have their own Previous and Next.
local function named(caption,parent)
    for _,node in ipairs(s.nodes) do
        if node.kind=="Button" and node.rounded and node.label and node.label:GetText()==caption
            and (not parent or node.parent==parent) then return node end
    end
end
local controls=S.editor.controls
-- {button, minimum width its caller asked for}; width = icon group + label + 2 x 16 px.
local buttons={
    {S.addButton,112},{S.refreshButton,152},{S.deleteConfirm,100},{S.deleteCancel,100},
    {controls.formSave,94},{controls.formCancel,86},{S.testBannerButton,140},
    {named(p.L("Close")),100},{named(p.L("View Blacklist entry")),174},{named(p.L("Previous"),S.encounters),91},{named(p.L("Next"),S.encounters),91},
}
check(#buttons==11,"every page and dialog button is found")
local function fitWidth(button,min)
    local width=button.label:GetUnboundedStringWidth()
    if button.icon then width=width+16+7 end
    return math.max(min,math.ceil(width)+32)
end
for index,entry in ipairs(buttons) do
    local button,min=entry[1],entry[2]
    check(button.rounded=="primary" or button.rounded=="quiet","button "..index.." uses the flat skin")
    check(button.flatFill and #button.flatEdge==1 and not button.skin:IsShown(),"button "..index.." has a fill and one edge ring")
    local pagerButton=button.iconOnly and button~=S.refreshButton
    check(button:GetHeight()==(pagerButton and 24 or 32),"button "..index.." is "..(pagerButton and 24 or 32).." px high")
    check(button.scripts.OnClick~=nil,"button "..index.." is clickable")
    -- The caption plus 16 px on each side, never below the caller's minimum; the banner button also fits its other caption.
    -- Refresh rosters is a 32 px square icon button.
    if button==S.refreshButton then check(button:GetWidth()==32,"refresh is a 32 px square")
    elseif button==S.testBannerButton then
        -- It is sized for the wider of its two captions.
        local label,current,widest=button.label,button.label:GetText(),0
        for _,caption in ipairs({p.L("Hide test banner"),p.L("Test banner")}) do
            label:SetText(caption); widest=math.max(widest,label:GetUnboundedStringWidth())
        end
        label:SetText(current)
        check(button:GetWidth()==math.max(140,math.ceil(widest)+32),"banner button fits its wider caption")
    elseif button.iconOnly then check(button:GetWidth()==24 and button.icon and not button.label:IsShown(),"button "..index.." is a 24 px square icon button")
    else check(button:GetWidth()==fitWidth(button,min),"button "..index.." is label + 32 wide (min "..min.."), got "..button:GetWidth()) end
    -- Rounded art: a white fill below a white edge ring, both sliced at 5 px and covering the button.
    local fill,ring=button.flatFill,button.flatEdge[1]
    check(fill.texture==p.media.."LedgerFlatFill.tga" and ring.texture==p.media.."LedgerFlatEdge.tga","button "..index.." uses the flat fill and edge art")
    check(same(fill.sliceMargins,{5,5,5,5}) and same(ring.sliceMargins,{5,5,5,5}),"button "..index.." slices both textures at 5 px")
    check(fill.allPoints==button and ring.allPoints==button,"button "..index.." fill and edge cover the button")
    check(fill.layer=="BACKGROUND" and ring.layer=="BORDER","button "..index.." edge ring is drawn above the fill")
    check(fill.vertexColor and ring.vertexColor and not fill.color and not ring.color,"button "..index.." is tinted, not solid-colored")
end
check(S.addButton.icon and S.refreshButton.icon,"the add and refresh buttons carry icons")
check(S.addButton.rounded=="primary" and S.deleteConfirm.rounded=="primary" and controls.formSave.rounded=="primary"
    and S.refreshButton.rounded=="quiet" and controls.formCancel.rounded=="quiet",
    "primary and secondary kinds are kept")

-- Kinds and states.
local function release(button) s:fire(button,"OnMouseUp","LeftButton"); s:fire(button,"OnLeave") end
local function edges(button,color)
    for _,edge in ipairs(button.flatEdge) do if not same(edge.vertexColor,color) then return false end end
    return true
end
local function checkStates(id)
    local primary,quiet,danger=S.addButton,S.refreshButton,S.deleteConfirm
    check(same(primary.flatFill.vertexColor,C.copper) and edges(primary,C.copperEdge) and same(primary.label.textColor,C.ink),
        id.." primary rest: accent fill, accent edge, ink label")
    check(same(primary.icon.vertexColor,C.ink),id.." primary icon is tinted ink")
    s:fire(primary,"OnEnter"); check(same(primary.flatFill.vertexColor,C.copperHover) and edges(primary,C.copperEdge),id.." primary hover")
    s:fire(primary,"OnMouseDown","LeftButton"); check(same(primary.flatFill.vertexColor,C.copperPressed) and edges(primary,C.copperEdge),id.." primary pressed")
    release(primary); check(same(primary.flatFill.vertexColor,C.copper),id.." primary restores")
    check(same(quiet.flatFill.vertexColor,C.secondary) and edges(quiet,C.secondaryEdge) and same(quiet.label.textColor,C.secondaryText),
        id.." secondary rest: filled, own edge, light label")
    check(same(quiet.icon.vertexColor,C.secondaryText),id.." secondary icon is tinted like its label")
    s:fire(quiet,"OnEnter"); check(same(quiet.flatFill.vertexColor,C.secondaryHover) and edges(quiet,C.secondaryEdge),id.." secondary hover")
    s:fire(quiet,"OnMouseDown","LeftButton"); check(same(quiet.flatFill.vertexColor,C.secondaryPressed) and edges(quiet,C.secondaryEdge),id.." secondary pressed")
    release(quiet); check(same(quiet.flatFill.vertexColor,C.secondary),id.." secondary restores")
    check(same(danger.flatFill.vertexColor,C.danger) and edges(danger,C.dangerEdge) and same(danger.label.textColor,C.text),id.." destructive rest")
    s:fire(danger,"OnEnter"); check(same(danger.flatFill.vertexColor,C.dangerHover) and edges(danger,C.dangerEdge),id.." destructive hover")
    s:fire(danger,"OnMouseDown","LeftButton"); check(same(danger.flatFill.vertexColor,C.dangerPressed) and edges(danger,C.dangerEdge),id.." destructive pressed")
    release(danger)
    for _,button in ipairs({primary,quiet,danger}) do
        p.SetEnabled(button,false)
        check(same(button.flatFill.vertexColor,C.clear) and edges(button,C.line) and same(button.label.textColor,C.muted),
            id.." disabled reads as a muted outline")
        check(not button.icon or same(button.icon.vertexColor,button.iconOnly and C.disabled or C.muted),id.." disabled icon is muted")
        s:fire(button,"OnEnter"); check(same(button.flatFill.vertexColor,C.clear),id.." disabled ignores hover")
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
    for _,fill in ipairs({"secondary","secondaryHover","secondaryPressed"}) do
        check(ratio(C.secondaryText,C[fill])>=4.5,id.." label on "..fill.." reaches 4.5:1")
    end
    for _,name in ipairs(surfaces) do
        local surface=C[name]
        check(ratio(C.secondaryEdge,surface)>=3,id.." secondary edge on "..name.." reaches 3:1")
        check(ratio(C.copper,surface)>=3,id.." accent fill on "..name.." reaches 3:1")
        check(ratio(C.muted,surface)>=4.5,id.." disabled label on "..name.." reaches 4.5:1")
    end
end
checkContrast("default")

for _,preset in ipairs(p.interfaceColors) do
    if preset.id~=p.defaultInterfaceColor then
        p.SetInterfaceColor(preset.id)
        check(same(C.copper,rgb(presetCopper[preset.id])),preset.id.." keeps its own accent")
        check(same(S.addButton.flatFill.vertexColor,C.copper) and same(S.refreshButton.flatEdge[1].vertexColor,C.secondaryEdge),
            preset.id.." repaints the flat buttons")
        check(same(C.secondary,C.raised) and same(C.secondaryHover,C.hover) and same(C.secondaryEdge,C.controlBorder),
            preset.id.." secondary follows its own surfaces")
        check(same(C.secondaryPressed,rgb(preset.colors.pressed or "1E272A")),
            preset.id.." secondary pressed follows its own pressed role, or the default")
        check(same(C.copperEdge,{C.copper[1]*.79,C.copper[2]*.79,C.copper[3]*.79,1}),preset.id.." primary edge is a shade of its accent")
        checkStates(preset.id)
        checkContrast(preset.id)
    end
end
p.SetInterfaceColor(p.defaultInterfaceColor)
check(same(C.copper,rgb("B08A68")) and same(S.addButton.flatFill.vertexColor,rgb("B08A68")) and same(C.copperEdge,rgb("8E6C50"))
    and same(C.secondary,rgb("263033")),"default colors return")

-- One accent: the icon-button pressed overlay and the field focus ring are bronze, never teal, and follow a preset.
local bare=p.Button(S.window,"x",24,24,function() end,"action")
local function pressedFill() s:fire(bare,"OnEnter"); s:fire(bare,"OnMouseDown","LeftButton"); local c=bare.background.color; release(bare); return c end
local function focusRing()
    s:fire(S.searchBox,"OnEditFocusGained")
    local v,gray=S.searchBox.fieldSkin.vertexColor,.3*(0x9C/255)+.59*(0xDC/255)+.11*(0xE0/255)
    s:fire(S.searchBox,"OnEditFocusLost")
    return v,gray
end
for _,id in ipairs({p.defaultInterfaceColor,"umber"}) do
    p.SetInterfaceColor(id)
    check(same(pressedFill(),{C.copper[1],C.copper[2],C.copper[3],.24}),id.." pressed icon overlay is the accent")
    local v,gray=focusRing()
    check(math.abs(v[1]*gray-C.copper[1])<1e-6 and math.abs(v[2]*gray-C.copper[2])<1e-6 and math.abs(v[3]*gray-C.copper[3])<1e-6,
        id.." focus ring is the accent")
end
p.SetInterfaceColor(p.defaultInterfaceColor)
check(same(C.actionPressed,{rgb("B08A68")[1],rgb("B08A68")[2],rgb("B08A68")[3],.24}) and same(C.secondaryEdge,rgb("66777D"))
    and ratio(C.secondaryEdge,C.raised)>=3,"default secondary edge reaches 3:1 on raised")
-- Disabled icon buttons share one grey with the toolbar glyphs.
p.SetEnabled(S.refreshButton,false)
check(same(S.refreshButton.icon.vertexColor,C.disabled),"disabled refresh glyph uses the shared disabled grey")
p.SetEnabled(S.refreshButton,true)

-- Inputs: the default field art is tinted to the 1 px controlBorder boundary.
local tint,reference=S.searchBox.fieldSkin.vertexColor,rgb("718086")
check(tint and math.abs(tint[1]*reference[1]-C.controlBorder[1])<1e-9 and math.abs(tint[2]*reference[2]-C.controlBorder[2])<1e-9
    and math.abs(tint[3]*reference[3]-C.controlBorder[3])<1e-9,"default search field boundary is controlBorder")

-- Pages and dialogs: heights hold and buttons act.
check(S.addButton:GetHeight()==32,"Friends add button is 32 px high")
for _,nav in ipairs({"blacklist","guildBlacklist","encounters","settings","friend"}) do
    S.nav[nav]:Click()
    check(S.addButton:GetHeight()==32,nav.." keeps the add button 32 px high after relabel")
    local labelWidth=S.addButton.label:GetUnboundedStringWidth()
    check(S.addButton:GetWidth()==math.max(112,math.ceil(labelWidth+23)+32) and S.addButton:GetWidth()>=labelWidth+23+32,
        nav.." add button width follows its label")
end
S.addButton:Click()
check(S.editor.IsShown(),"add button opens the editor")
check(controls.formSave:GetHeight()==32 and controls.formCancel:GetHeight()==32,"editor buttons stay 32 px high")
controls.formCancel:Click()
check(not S.editor.IsShown(),"editor cancel closes it")
S.deleteDialog:Show()
S.deleteCancel:Click()
check(not S.deleteDialog:IsShown(),"delete cancel closes the dialog")
S.copyDialog:Show()
named(p.L("Close")):Click()
check(not S.copyDialog:IsShown(),"copy close closes the dialog")

-- Record footer: Edit and Move left the footer, so the rule only frames the saved-outside notice.
S.nav.friend:Click()
S.addButton:Click()
controls.formName:SetText("Elan Amber"); controls.formSave:Click()
check(S.selected and not S.detail.rule2:IsShown(),"a saved friend in the results has no footer rule")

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
local prev,nextPage=named(p.L("Previous"),pane),named(p.L("Next"),pane)
local pageLabel
for _,child in ipairs(pane.children) do
    if child.kind=="FontString" and child:GetText()=="" then pageLabel=child end
end
check(prev and nextPage and pageLabel,"the pager buttons and its page label exist")
local labelMid,buttonMid=vcenter(pageLabel,pane),vcenter(prev,pane)
check(math.abs(labelMid-buttonMid)<1e-9 and math.abs(vcenter(nextPage,pane)-buttonMid)<1e-9,
    "page label is centered on the pager buttons, label "..labelMid.." buttons "..buttonMid)
-- The label sits between the buttons: Previous, "1 of 3", Next.
local labelPt,labelRel,labelRelPt,labelX=pageLabel:GetPoint()
check(labelPt=="LEFT" and labelRel==prev and labelRelPt=="RIGHT" and labelX>=0
    and select(2,nextPage:GetPoint())==select(2,prev:GetPoint())+prev:GetWidth()+pageLabel:GetWidth(),
    "page label sits between Previous and Next, got "..tostring(labelPt).." "..tostring(labelRelPt).." "..tostring(labelX))

-- French and German captions are longer than English: widths follow them and neighbours keep clear.
for _,words in ipairs({
    {"frFR","French","Enregistrer","Ajouter","Ouvrir l’entrée existante","Supprimer","Précédent"},
    {"deDE","German","Speichern","Hinzufügen","Vorhandenen öffnen","Löschen","Zurück"},
}) do
    local locale,language,saveText,addText,openText,deleteText,previousText=table.unpack(words)
    local fp,fs,fe=H.fresh(root,nil,nil,{region=3,time=100})
    fe.GetLocale=function() return locale end
    fs:event("ADDON_LOADED","WhoWho")
    fp.Toggle()
    local FS=fp.Shell
    local fc=FS.editor.controls
    local function frNamed(caption)
        for _,node in ipairs(fs.nodes) do
            if node.kind=="Button" and node.rounded and node.label and node.label:GetText()==caption then return node end
        end
    end
    local save=fc.formSave
    check(save.label:GetText()==saveText and save:GetWidth()==math.ceil(save.label:GetUnboundedStringWidth())+32 and save:GetWidth()>94,
        language.." Save grows past its 94 px minimum to label + 32")
    local _,cancelX=fc.formCancel:GetPoint()
    check(cancelX==-(save:GetWidth()+36),language.." Cancel keeps 12 px clear of the wider Save")
    -- Minimums bind on short captions: addText and "Modifier" are narrower than the Add and Edit minimums.
    FS.nav.blacklist:Click()
    local addWidth=locale=="frFR" and 112 or math.ceil(FS.addButton.label:GetUnboundedStringWidth())+32+16+7 -- German outgrows the minimum
    check(FS.addButton.label:GetText()==addText and FS.addButton:GetWidth()==addWidth,language.." Add width, got "..FS.addButton:GetWidth())
    -- Duplicate caption, then back to Save: Save refits its caption each time.
    FS.nav.friend:Click()
    FS.addButton:Click()
    fc.formName:SetText("Elan Amber"); fc.formSave:Click()
    FS.addButton:Click()
    fc.formName:SetText("Elan Amber"); fc.formName:ClearFocus(); fc.formSave:Click()
    check(save.label:GetText()==openText and save:GetWidth()==math.ceil(save.label:GetUnboundedStringWidth())+32,
        language.." Open existing is label + 32 wide")
    _,cancelX=fc.formCancel:GetPoint()
    check(cancelX==-(save:GetWidth()+36),"Cancel follows the Open existing width")
    fc.formName:SetText("Elan Ambers")
    check(save.label:GetText()==saveText and save:GetWidth()==math.ceil(save.label:GetUnboundedStringWidth())+32,
        language.." Save refits after the duplicate clears")
    _,cancelX=fc.formCancel:GetPoint()
    check(cancelX==-(save:GetWidth()+36),"Cancel follows the Save width again")
    fc.formCancel:Click()
    -- The confirm label follows the list; open it for the saved friend.
    FS.rows[1].deleteButton:Click()
    local confirm,cancel=FS.deleteConfirm,FS.deleteCancel
    local want=math.ceil(confirm.label:GetUnboundedStringWidth())+32+16+7 -- trash icon group
    check(confirm.label:GetText()==deleteText,
        language.." Delete shows the localized label, got "..tostring(confirm.label:GetText()))
    check(confirm:GetWidth()>=100 and confirm:GetWidth()==math.max(100,want) and confirm:GetWidth()>100,
        language.." Delete grows past its 100 px minimum to icon + label + 32, got "..confirm:GetWidth())
    local _,cancelOffset=cancel:GetPoint()
    check(cancelOffset==-(confirm:GetWidth()+12)/2,language.." Cancel is anchored clear of the wider Delete")
    local _,confirmX=confirm:GetPoint()
    local gapBetween=(confirmX-confirm:GetWidth()/2)-(cancelOffset+cancel:GetWidth()/2)
    check(gapBetween>=8,language.." Delete and Cancel keep 8 px apart and do not overlap, got "..gapBetween)
    FS.deleteCancel:Click()
    FS.SetSection("encounters")
    local fprev,fnext=frNamed(fp.L("Previous")),frNamed(fp.L("Next"))
    check(fprev.label:GetText()==previousText and not fprev.label:IsShown() and fprev:GetWidth()==24 and fprev:GetHeight()==24
        and fnext:GetWidth()==24 and fnext:GetHeight()==24,language.." pager buttons stay 24 px squares")
    check(fprev.icon and fnext.icon and not fprev:IsEnabled(),language.." pager buttons keep their chevrons and Previous starts disabled")
end

-- Encounters pager: the list leaves the footer gap above the 24 px Previous and Next buttons.
do
    local c=dofile(root.."/tests/addon/encounter_support.lua")(root).world(
        {"Aria Stone","Bram Stone","Cora Stone","Dara Stone","Eli Stone","Fay Stone","Gus Stone","Hana Stone","Ivo Stone"},
        {100,200,300,400,500,600,700,800,900})
    local pane=c.open()
    pane:SetSize(1040,608); pane:Arrange(1040)
    local prev=c.button(c.p.L("Previous"))
    check(prev:GetHeight()==24,"pager buttons are 24 px high")
    -- 608 - 16 - 24 - 8 - 210 (178 plus the 32 px switch row) = 350 px of rows, 50 px each.
    check(#c.rows()==7,"encounter page holds 7 rows above the 24 px pager, got "..#c.rows())
end

-- The selected filter tab label is copperHover.
do
    S.RefreshFilterMenu()
    local selected
    for _,tab in pairs(S.filters) do if tab.selected then selected=tab end end
    check(selected and same(selected.label.textColor,C.copperHover),"the selected filter tab label is copperHover")
    check(same(S.blacklistFilterTitle.textColor,C.muted),"the Blacklist filter heading is a muted caption")
end

-- A button never sized by RoundButton still fits (no minWidth).
S.deleteCancel.minWidth=nil
p.FitButton(S.deleteCancel)
check(S.deleteCancel:GetWidth()==math.ceil(S.deleteCancel.label:GetUnboundedStringWidth())+32,"FitButton without a minimum follows the label")

print("RESULT ledger-buttons "..count.." passed; simulated, no client look established")
