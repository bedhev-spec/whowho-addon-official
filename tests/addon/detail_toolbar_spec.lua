-- Detail toolbar: Edit and Move are 24 px icon buttons under the meta line. Simulated: no client look established.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; if not value then print("FAIL "..label); os.exit(1) end end
local function top(widget) local _,_,y=widget:GetPoint(); return -y end

for _,locale in ipairs({"enUS","frFR"}) do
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
            local metaBottom=top(d.meta)+math.max(d.meta:GetStringHeight(),section=="friend" and d.role:GetStringHeight() or 0)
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
            s:fire(edit,"OnLeave")
            s:fire(move,"OnEnter"); check(e.GameTooltip:GetText()==p.L(friend and "Move to Blacklist" or "Make friend"),tag.." move tooltip")
            s:fire(move,"OnLeave")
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
    A.store=real; S.Select(S.selected)
    S.nav.guildBlacklist:Click()
    check(not S.editButton:IsShown() and not S.moveButton:IsShown(),"guild pages hide the toolbar")
    S.nav.blacklist:Click()
    -- A friend saved outside the search keeps the notice, return button and rule where they were.
    S.nav.friend:Click(); S.searchBox:SetText("zzz")
    S.addButton:Click(); form.formName:SetText("Elan Amber"); form.formSave:Click()
    check(S.savedOutside and S.detail.rule2:IsShown() and S.detail.rule2.points[1][3]==-479,"saved outside keeps the rule at 479")
    check(S.returnResults.points[1][3]==70 and S.details:GetHeight()+S.savedNotice.points[1][3]==608-485,"return button and notice keep their places")
    check(S.addNote:IsShown() and -S.addNote.points[1][3]+S.addNote:GetHeight()<=479,"the empty-note prompt stays above the saved-outside rule")
end

print("RESULT detail-toolbar "..count.." passed; simulated, no client look established")
