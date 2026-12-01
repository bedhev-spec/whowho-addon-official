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
    {S.addButton,112},{S.refreshButton,152},{S.editButton,0},{S.moveButton,0},{S.deleteConfirm,100},{S.deleteCancel,100},
    {controls.formSave,94},{controls.formCancel,86},{S.testBannerButton,140},
    {named(p.L("Close")),100},{named(p.L("View Blacklist entry")),174},{named(p.L("Previous"),S.encounters),91},{named(p.L("Next"),S.encounters),91},
}
check(#buttons==13,"every page and dialog button is found")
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
    and S.refreshButton.rounded=="quiet" and S.editButton.rounded=="quiet" and controls.formCancel.rounded=="quiet",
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

-- Record footer: the rule sits 10 px above the footer buttons.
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

-- French captions are longer: widths follow them and neighbours keep clear.
do
    local fp,fs,fe=H.fresh(root,nil,nil,{region=3,time=100})
    fe.GetLocale=function() return "frFR" end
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
    check(save.label:GetText()=="Enregistrer" and save:GetWidth()==math.ceil(save.label:GetUnboundedStringWidth())+32 and save:GetWidth()>94,
        "French Save grows past its 94 px minimum to label + 32")
    local _,cancelX=fc.formCancel:GetPoint()
    check(cancelX==-(save:GetWidth()+36),"French Cancel keeps 12 px clear of the wider Save")
    -- Minimums bind on short captions: "Ajouter" and "Modifier" are narrower than the Add and Edit minimums.
    FS.nav.blacklist:Click()
    check(FS.addButton.label:GetText()=="Ajouter" and FS.addButton:GetWidth()==112,"French Add keeps its 112 px minimum")
    check(FS.editButton.label:GetText()=="Modifier" and FS.editButton:GetWidth()==math.ceil(FS.editButton.label:GetUnboundedStringWidth()+23)+32,
        "French Edit follows its caption without a minimum")
    -- Duplicate caption, then back to Save: Save refits its caption each time.
    FS.nav.friend:Click()
    FS.addButton:Click()
    fc.formName:SetText("Elan Amber"); fc.formSave:Click()
    FS.addButton:Click()
    fc.formName:SetText("Elan Amber"); fc.formName:ClearFocus(); fc.formSave:Click()
    check(save.label:GetText()=="Ouvrir l'entrée existante" and save:GetWidth()==math.ceil(save.label:GetUnboundedStringWidth())+32,
        "French Open existing is label + 32 wide")
    _,cancelX=fc.formCancel:GetPoint()
    check(cancelX==-(save:GetWidth()+36),"Cancel follows the Open existing width")
    fc.formName:SetText("Elan Ambers")
    check(save.label:GetText()=="Enregistrer" and save:GetWidth()==math.ceil(save.label:GetUnboundedStringWidth())+32,
        "French Save refits after the duplicate clears")
    _,cancelX=fc.formCancel:GetPoint()
    check(cancelX==-(save:GetWidth()+36),"Cancel follows the Save width again")
    fc.formCancel:Click()
    -- The confirm label follows the list; open it for the saved friend.
    FS.rows[1].deleteButton:Click()
    local confirm,cancel=FS.deleteConfirm,FS.deleteCancel
    local want=math.ceil(confirm.label:GetUnboundedStringWidth())+32+16+7 -- trash icon group
    check(confirm.label:GetText()=="Supprimer",
        "French Delete shows the localized label, got "..tostring(confirm.label:GetText()))
    check(confirm:GetWidth()>=100 and confirm:GetWidth()==math.max(100,want) and confirm:GetWidth()>100,
        "French Delete grows past its 100 px minimum to icon + label + 32, got "..confirm:GetWidth())
    local _,cancelOffset=cancel:GetPoint()
    check(cancelOffset==-(confirm:GetWidth()+12)/2,"French Cancel is anchored clear of the wider Delete")
    local _,confirmX=confirm:GetPoint()
    local gapBetween=(confirmX-confirm:GetWidth()/2)-(cancelOffset+cancel:GetWidth()/2)
    check(gapBetween>=8,"French Delete and Cancel keep 8 px apart and do not overlap, got "..gapBetween)
    FS.deleteCancel:Click()
    FS.SetSection("encounters")
    local fprev,fnext=frNamed(fp.L("Previous")),frNamed(fp.L("Next"))
    check(fprev.label:GetText()=="Précédent" and not fprev.label:IsShown() and fprev:GetWidth()==24 and fprev:GetHeight()==24
        and fnext:GetWidth()==24 and fnext:GetHeight()==24,"French pager buttons stay 24 px squares")
    check(fprev.icon and fnext.icon and not fprev:IsEnabled(),"French pager buttons keep their chevrons and Previous starts disabled")
end

-- Detail footer at 1000 px (300 px pane): Edit and Move stay inside the pane, Move stacks under Edit only when needed.
do
    -- left, right and bottom (above the pane bottom) of a footer button, following its first anchor.
    local function box(button)
        local _,a,b,c=button:GetPoint()
        if type(a)=="table" then
            local _,right,bottom=box(a)
            return right+c,right+c+button:GetWidth(),bottom
        end
        return a,a+button:GetWidth(),b
    end
    local function probe(locale,stubEdit,stubMove,outside)
        local ep,es,ee=H.fresh(root,nil,nil,{region=3,time=100})
        if locale then ee.GetLocale=function() return locale end end
        es:event("ADDON_LOADED","WhoWho")
        ep.Toggle()
        local E=ep.Shell
        ee.UIParent:SetSize(1000,800); E.Layout()
        E.nav.friend:Click()
        E.addButton:Click()
        -- A search that hides the new friend leaves it saved outside the results.
        if outside then E.searchBox:SetText("zzz") end
        E.editor.controls.formName:SetText("Elan Amber"); E.editor.controls.formSave:Click()
        if stubEdit then
            E.editButton.label:SetText(stubEdit); ep.FitButton(E.editButton,0)
        end
        if stubMove then E.moveButton.label:SetText(stubMove); ep.FitButton(E.moveButton,0) end
        if stubEdit or stubMove then E.ArrangeRecordText() end
        local paneWidth=E.details:GetWidth()
        local editLeft,editRight,editBottom=box(E.editButton)
        local moveLeft,moveRight,moveBottom=box(E.moveButton)
        local top=math.max(editBottom+E.editButton:GetHeight(),moveBottom+E.moveButton:GetHeight())
        local ruleTop=-E.detail.rule2.points[1][3]
        local noteBottom=-E.detail.noteEdge.points[1][3]+E.detail.noteEdge:GetHeight()
        return {width=paneWidth,editLeft=editLeft,editRight=editRight,editBottom=editBottom,moveLeft=moveLeft,moveRight=moveRight,
            moveBottom=moveBottom,gap=E.details:GetHeight()-top-ruleTop,noteBottom=noteBottom,ruleTop=ruleTop,mode=E.layoutMode,
            editH=E.editButton:GetHeight(),outside=E.savedOutside,
            returnBottom=E.returnResults.points[1][3],returnH=E.returnResults:GetHeight(),
            noticeTop=E.details:GetHeight()+E.savedNotice.points[1][3],noticeH=E.savedNotice:GetStringHeight(),
            paneHeight=E.details:GetHeight()}
    end
    local function inside(r,id)
        check(r.mode=="intermediate" and r.width==300,id.." runs in the 300 px intermediate pane")
        check(r.editRight<=r.width and r.moveRight<=r.width,id.." edit ends "..r.editRight.." and move "..r.moveRight.." inside "..r.width)
        check(r.gap==10 and r.noteBottom<=r.ruleTop,id.." footer rule stays 10 px above the buttons and below the note")
    end
    local en=probe(nil)
    inside(en,"English")
    check(en.editLeft==25 and en.editBottom==12 and en.moveLeft==en.editRight+6 and en.moveBottom==12,"English keeps Edit and Move on one row")
    local make=probe(nil,nil,"Make friend")
    inside(make,"English Make friend")
    check(make.moveLeft==make.editRight+6 and make.moveBottom==12 and make.moveRight>290,"English Make friend still fits on one row")
    local fr=probe("frFR")
    inside(fr,"French")
    check(fr.moveLeft==25 and fr.moveBottom==12 and fr.editBottom==12+fr.editH+6,"French stacks Move under Edit with a 6 px gap")
    local long=probe(nil,"Edit this friend entry")
    inside(long,"A long label")
    check(long.moveLeft==25 and long.editBottom==12+long.editH+6,"A long label stacks Move under Edit")
    -- A saved friend outside the results: the return button, notice and rule rise with the stack and keep their gaps.
    local function savedGaps(r)
        return {r.returnBottom-(math.max(r.editBottom,r.moveBottom)+r.editH),
            r.noticeTop-(r.returnBottom+r.returnH),
            (r.paneHeight-r.ruleTop)-r.noticeTop}
    end
    local enOut,frOut=probe(nil,nil,nil,true),probe("frFR",nil,nil,true)
    check(enOut.outside and frOut.outside,"a search that hides the saved friend marks it saved outside the results")
    check(enOut.editBottom==12 and enOut.returnBottom==70 and enOut.noticeTop==608-485 and enOut.ruleTop==479,
        "English saved outside keeps the return button, notice and rule where they were")
    check(frOut.moveBottom==12 and frOut.editBottom==12+frOut.editH+6,"French saved outside stacks Move under Edit")
    local enGap,frGap=savedGaps(enOut),savedGaps(frOut)
    check(frOut.returnBottom>=frOut.editBottom+frOut.editH+enGap[1],
        "French return button clears the stacked Edit by "..enGap[1].." px, bottom "..frOut.returnBottom.." edit top "..(frOut.editBottom+frOut.editH))
    check(frGap[1]==enGap[1] and frGap[2]==enGap[2] and frGap[3]==enGap[3],
        "French stacked footer keeps the one-row gaps: "..table.concat(frGap,",").." vs "..table.concat(enGap,","))
    check(frOut.noticeTop-frOut.noticeH>=frOut.returnBottom+frOut.returnH,"French notice sits above the return button")
    check(frOut.noteBottom<=frOut.ruleTop,"French saved outside keeps the note above the rule")
    -- A hidden footer button adds no width to the stack decision.
    local function hiddenProbe(hide)
        local hp,hs,he=H.fresh(root,nil,nil,{region=3,time=100})
        he.GetLocale=function() return "frFR" end
        hs:event("ADDON_LOADED","WhoWho")
        hp.Toggle()
        local E=hp.Shell
        he.UIParent:SetSize(1000,800); E.Layout()
        E.nav.friend:Click()
        E.addButton:Click()
        E.editor.controls.formName:SetText("Elan Amber"); E.editor.controls.formSave:Click()
        check(E.moveButton:GetPoint()=="BOTTOMLEFT","French friend starts stacked")
        E[hide]:Hide(); E.ArrangeRecordText()
        local _,_,editY=E.editButton:GetPoint()
        return E,editY
    end
    -- The Edit caption is refit before the stack decision: Friend, Blacklist, Friend each re-decide on the current width.
    do
        local sp,ss,se=H.fresh(root,nil,nil,{region=3,time=100})
        se.GetLocale=function() return "frFR" end
        ss:event("ADDON_LOADED","WhoWho")
        sp.Toggle()
        local E=sp.Shell
        se.UIParent:SetSize(1000,800); E.Layout()
        local function save(section,name)
            E.nav[section]:Click()
            E.addButton:Click()
            local c=E.editor.controls
            c.formName:SetText(name)
            if section=="blacklist" then c.reasonOptions[sp.manual.reasons[1].id]:Click() end
            c.formSave:Click()
            return E.selected
        end
        local function stacked() return E.moveButton:GetPoint()=="BOTTOMLEFT" end
        -- Every arrangement must see Edit already fitted to its current caption.
        local arranged,stale,arrange=0,0,E.ArrangeRecordText
        E.ArrangeRecordText=function(...)
            arranged=arranged+1
            if E.editButton:GetWidth()~=fitWidth(E.editButton,0) then stale=stale+1 end
            return arrange(...)
        end
        local friend=save("friend","Elan Amber")
        check(stacked() and E.editButton.label:GetText()==sp.L("Edit friend"),"French friend stacks with the long Edit caption")
        check(save("blacklist","Bram Stone")~=nil,"a blacklist entry is saved and selected")
        check(E.editButton.label:GetText()==sp.L("Edit entry") and not stacked(),"French blacklist entry fits one row with its shorter Edit caption")
        E.SetSection("friend"); E.Select(friend)
        check(E.editButton.label:GetText()==sp.L("Edit friend") and stacked(),"French friend stacks again after the blacklist entry")
        check(arranged>0 and stale==0,"Edit is fitted to its caption before every arrangement, "..stale.." of "..arranged.." were stale")
    end
    local E,editY=hiddenProbe("moveButton")
    check(editY==12 and E.moveButton:GetPoint()=="LEFT","a hidden Move leaves the shown Edit on one row")
    E,editY=hiddenProbe("editButton")
    check(E.moveButton:GetPoint()=="LEFT" and editY==12,"a hidden Edit leaves the shown Move on one row")
end

-- Encounters pager: the list leaves the footer gap above the 24 px Previous and Next buttons.
do
    local c=dofile(root.."/tests/addon/encounter_support.lua")(root).world(
        {"Aria Stone","Bram Stone","Cora Stone","Dara Stone","Eli Stone","Fay Stone","Gus Stone","Hana Stone","Ivo Stone"},
        {100,200,300,400,500,600,700,800,900})
    local pane=c.open()
    pane:SetSize(1040,574); pane:Arrange(1040)
    local prev=c.button(c.p.L("Previous"))
    check(prev:GetHeight()==24,"pager buttons are 24 px high")
    -- 574 - 16 - 24 - 8 - 150 = 376 px of rows, 50 px each.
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
S.moveButton.minWidth=nil
p.FitButton(S.moveButton)
check(S.moveButton:GetWidth()==math.ceil(S.moveButton.label:GetUnboundedStringWidth())+32,"FitButton without a minimum follows the label")

print("RESULT ledger-buttons "..count.." passed; simulated, no client look established")
