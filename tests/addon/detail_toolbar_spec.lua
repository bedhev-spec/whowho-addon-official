-- Detail toolbar: Edit and Move are 24 px icon buttons under the meta line. Simulated: no client look established.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; if not value then print("FAIL "..label); os.exit(1) end end
local function left(widget) local _,x=widget:GetPoint(); return x end
local function top(widget) local _,_,y=widget:GetPoint(); return -y end
-- One rounded 9-slice edge ring (the flat skin's FlatEdge) with a rounded fill, edge tinted with the given colour.
local function bordered(button,color)
    local t=button.edges and button.edges[1]
    if not t or #button.edges~=1 or not t:IsShown() or t.allPoints~=button then return false end
    if not tostring(t.texture):find("LedgerFlatEdge.tga",1,true) or table.concat(t.sliceMargins or {},",")~="5,5,5,5" then return false end
    local fill=button.fill
    if not fill or not tostring(fill.texture):find("LedgerFlatFill.tga",1,true) or table.concat(fill.sliceMargins or {},",")~="5,5,5,5" then return false end
    for k=1,3 do if t.vertexColor[k]~=color[k] then return false end end
    return true
end

for _,locale in ipairs({"enUS","frFR","deDE"}) do
    for _,viewport in ipairs({{1280,800},{1000,800},{700,800}}) do
        local p,s,e=H.fresh(root,nil,viewport,{region=3,time=100})
        e.GetLocale=function() return locale end
        s:event("ADDON_LOADED","WhoWho"); p.Toggle()
        local S,A=p.Shell,p.manual
        assert(A.save(nil,"friend","Fenris Kozo","Remember me",nil))
        assert(A.save(nil,"blacklist","Villain Kin","",nil,{"other"}))
        S.Refresh()
        local d=S.detail
        local edit,move=S.editButton,S.moveButton
        for _,section in ipairs({"friend","blacklist"}) do
            S.nav[section]:Click()
            S.Select(S.filtered[1])
            local tag=locale.." "..viewport[1].." "..section
            check(edit:IsShown() and move:IsShown(),tag.." toolbar shown")
            check(edit:GetWidth()==24 and edit:GetHeight()==24 and move:GetWidth()==24 and move:GetHeight()==24,tag.." buttons are 24 px")
            check(not edit.label:IsShown() and not move.label:IsShown() and edit.icon:GetWidth()==16,tag.." icon only")
            local point,rel,relPoint,gap=move:GetPoint()
            check(point=="LEFT" and rel==edit and relPoint=="RIGHT" and gap==4,tag.." 4 px apart")
            local nameX=select(2,d.nameView:GetPoint())
            check(select(2,edit:GetPoint())==nameX,tag.." left-aligned with the name")
            -- 12 px under the meta line, 8 px above what follows.
            local stacked=section=="friend" and d.role.points[1][1]=="TOPLEFT" -- the role sits on its own line when it does not fit beside the meta
            local metaBottom=top(d.meta)+(stacked and d.meta:GetStringHeight()+d.role:GetHeight() or math.max(d.meta:GetStringHeight(),section=="friend" and d.role:GetStringHeight() or 0))
            check(top(edit)==metaBottom+12,tag.." toolbar 12 px under the meta line, got "..(top(edit)-metaBottom))
            check(top(edit)+24+8<=top(d.rule1)-5,tag.." toolbar clears the rule by 8 px")
            if d.affiliation:IsShown() and section=="friend" then check(top(edit)+24+8<=top(d.affiliation),tag.." toolbar clears the affiliation") end
            if section=="friend" then check(top(edit)+24<=top(d.heading),tag.." toolbar clears Status") end
            if section=="blacklist" then check(top(edit)+24<=top(d.reasonLabel),tag.." toolbar clears Reasons") end
            check(top(d.noteView)>top(edit)+24 and -d.noteView.points[1][3]+d.noteView:GetHeight()<=S.details:GetHeight()-12,
                tag.." note box sits below the toolbar and inside the pane")
            check(d.noteEdge.points[1][3]~=nil and -d.noteEdge.points[1][3]+d.noteEdge:GetHeight()<=S.details:GetHeight(),tag.." note frame inside the pane")
            -- Glyph and tooltip name the action.
            local friend=section=="friend"
            check(edit.icon.texture==p.media.."LedgerActions.tga",tag.." edit uses the action glyph")
            check(move.icon.texture==p.media.."LedgerGlyphs.tga",tag.." move uses a section glyph")
            -- LedgerGlyphs cells: friends 0, blacklist 1, 32 px wide in a 128 px sheet.
            check(math.abs(move.icon.texCoord[1]-((friend and 1 or 0)*32+4)/128)<1e-9,tag.." move glyph is "..(friend and "blacklist" or "friends"))
            s:fire(edit,"OnEnter"); check(e.GameTooltip:GetText()==p.L(friend and "Edit friend" or "Edit entry"),tag.." edit tooltip")
            s:fire(edit,"OnLeave"); check(not e.GameTooltip:IsShown(),tag.." edit tooltip hides on leave")
            s:fire(move,"OnEnter"); check(e.GameTooltip:GetText()==p.L(friend and "Move to Blacklist" or "Make friend"),tag.." move tooltip")
            s:fire(move,"OnLeave"); check(not e.GameTooltip:IsShown(),tag.." move tooltip hides on leave")
            local tip=move.tip; move.tip=nil; s:fire(move,"OnEnter")
            check(not e.GameTooltip:IsShown(),tag.." no tip, no tooltip"); move.tip=tip; s:fire(move,"OnLeave")
            check(edit.icon.vertexColor[1]==p.colors.body[1] and move.icon.vertexColor[1]==p.colors.body[1],tag.." enabled icons use the body tint")
            check(bordered(edit,p.colors.line) and bordered(move,p.colors.line),tag.." buttons have a rounded line-coloured edge")
            check(edit.icon:GetWidth()>=14 and move.icon:GetWidth()>=14 and edit.icon:IsShown() and move.icon:IsShown(),tag.." icons are 14-16 px and shown")
            check(edit.fill.layer=="BACKGROUND" and edit.edges[1].layer=="BORDER" and edit.icon.layer=="ARTWORK",tag.." fill below edge below icon")
            s:fire(edit,"OnMouseDown","LeftButton"); check(bordered(edit,p.colors.copper),tag.." pressed border is copper")
            check(edit.fill.vertexColor[4]==p.colors.actionPressed[4] and p.colors.actionPressed[4]~=p.colors.actionHover[4],tag.." pressed fill is the pressed colour")
            s:fire(edit,"OnMouseUp","LeftButton"); check(bordered(edit,p.colors.line),tag.." border returns after the press")
            s:fire(edit,"OnEnter"); check(bordered(edit,p.colors.line) and edit.fill.vertexColor[4]==p.colors.actionHover[4],tag.." hover keeps the rounded edge and tints the fill"); s:fire(edit,"OnLeave")
            if section=="friend" then -- a palette switch while pressed repaints the bound edge with the new copper
                local old={table.unpack(p.colors.copper)}
                s:fire(edit,"OnMouseDown","LeftButton")
                p.SetInterfaceColor("forestGreen")
                check(p.colors.copper[1]~=old[1] and bordered(edit,p.colors.copper),tag.." edge follows the palette")
                p.SetInterfaceColor(nil)
                check(bordered(edit,old),tag.." edge returns with the default palette")
                s:fire(edit,"OnMouseUp","LeftButton")
            end
            if not friend then check(move:IsShown() and move.tip==p.L("Make friend") and left(edit)+24+4+24<=S.details:GetWidth()-25,tag.." Make friend is shown inside the pane with its tooltip text") end
            -- Friends note box ends 8 px above the footer line (pane height - 12).
            if friend then check(-d.noteEdge.points[1][3]+d.noteEdge:GetHeight()==S.details:GetHeight()-12-8,tag.." note box runs to the footer") end
            check(edit:IsEnabled() and move:IsEnabled(),tag.." enabled")
            check(not d.rule2:IsShown(),tag.." no footer rule without footer buttons")
        end
    end
end

do -- rules: guild hides, draft and no store disable, clicks still work
    local p,s=H.fresh(root,nil,nil,{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    local S,A=p.Shell,p.manual
    local form=S.editor.controls
    assert(A.save(nil,"friend","Fenris Kozo","",nil))
    S.Refresh(); S.nav.friend:Click(); S.Select(S.filtered[1])
    S.editButton:Click()
    check(S.editor.IsShown() and form.formName:GetText()=="Fenris Kozo","Edit still opens the editor")
    form.formCancel:Click()
    S.moveButton:Click()
    check(S.editor.IsShown(),"Move on a friend opens the Blacklist editor")
    form.formCancel:Click()
    S.addButton:Click(); form.formName:SetText("Ari"); form.formSave:Click()
    check(S.selected.identityState=="unresolved" and S.editButton:IsEnabled() and not S.moveButton:IsEnabled(),"a draft disables Move only")
    S.Select(S.filtered[1])
    local real=A.store
    A.store=nil; S.Select(S.selected)
    check(not S.editButton:IsEnabled() and not S.moveButton:IsEnabled(),"no store disables both")
    check(bordered(S.editButton,p.colors.rowRule) and bordered(S.moveButton,p.colors.rowRule),"disabled buttons dim the border to rowRule")
    s:fire(S.editButton,"OnMouseDown","LeftButton"); check(bordered(S.editButton,p.colors.rowRule),"a disabled button has no pressed border"); s:fire(S.editButton,"OnMouseUp","LeftButton")
    A.store=real; S.Select(S.selected)
    -- Disabled icons dim; no store disables Move on a real (non-draft) record too.
    local nonDraft
    for _,record in ipairs(S.filtered) do if record.identityState~="unresolved" then nonDraft=record end end
    S.Select(nonDraft)
    check(S.moveButton:IsEnabled(),"a resolved friend enables Move")
    A.store=nil; S.Select(nonDraft)
    check(not S.moveButton:IsEnabled() and not S.editButton:IsEnabled(),"no store disables Move without a draft")
    check(S.editButton.icon.vertexColor[1]==p.colors.disabled[1] and S.moveButton.icon.vertexColor[1]==p.colors.disabled[1],"disabled icons use the disabled tint")
    A.store=real; S.Select(nonDraft)
    check(S.editButton.icon.vertexColor[1]==p.colors.body[1] and S.moveButton.icon.vertexColor[1]==p.colors.body[1],"re-enabled icons use the body tint")
    -- A modal scrim blocks both clicks.
    S.scrim:Show()
    S.editButton:Click()
    check(not S.editor.IsShown(),"a scrim blocks the Edit click"); form.formCancel:Click(); S.scrim:Show()
    S.moveButton:Click()
    check(not S.editor.IsShown(),"a scrim blocks the Move click"); form.formCancel:Click()
    S.scrim:Hide()
    local entries={{name="Guild Foe",class="MAGE",reasonIds={"other"}}}
    p.GuildBlacklist={canShareNote=p.GuildBlacklist.canShareNote,context=function() return "guild-a","ready","read:guild-a" end,
        list=function() return entries end,peerCount=function() end,requestSync=function() end}
    S.nav.guildBlacklist:Click(); S.RefreshGuildBlacklist(); S.Select(S.filtered[1])
    check(S.selected and S.selected.membership=="guildBlacklist" and not S.editButton:IsShown() and not S.moveButton:IsShown(),"guild pages hide the toolbar")
    -- No toolbar rule on Blacklist pages; the reasons caption keeps a 6 px pad where the toolbar was, plus the 4 px gap.
    check(not S.detail.rule1:IsShown() and math.abs(-S.detail.reasonLabel.points[1][3]-(-S.detail.meta.points[1][3]+S.detail.meta:GetStringHeight()+6+4))<1e-6,"guild page keeps a 6 px pad where the toolbar was")
    S.nav.blacklist:Click()
    -- A friend saved outside the search keeps the notice, return button and rule where they were.
    S.nav.friend:Click(); S.searchBox:SetText("zzz")
    S.addButton:Click(); form.formName:SetText("Elan Amber"); form.formSave:Click()
    check(S.savedOutside and S.detail.rule2:IsShown() and S.detail.rule2.points[1][3]==-479,"saved outside keeps the rule at 479")
    check(S.returnResults.points[1][3]==70 and S.details:GetHeight()+S.savedNotice.points[1][3]==608-485,"return button and notice keep their places")
    check(S.addNote:IsShown() and -S.addNote.points[1][3]+S.addNote:GetHeight()<=479,"the empty-note prompt stays above the saved-outside rule")
end

print("RESULT detail-toolbar "..count.." passed; simulated, no client look established")
