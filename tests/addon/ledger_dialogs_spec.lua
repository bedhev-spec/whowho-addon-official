-- Add/Edit, Delete and Copy dialogs in the Ledger skin: shared radio/checkbox, trash button, Close-only copy. Simulated.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function same(a,b)
    if not a or #a~=#b then return false end
    for i,v in ipairs(b) do if math.abs(a[i]-v)>1e-9 then return false end end
    return true
end
local function hex(h) return {tonumber(h:sub(1,2),16)/255,tonumber(h:sub(3,4),16)/255,tonumber(h:sub(5,6),16)/255,1} end
local function run(locale)
    local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
    if locale then e.GetLocale=function() return locale end end
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    local S,C=p.Shell,p.colors
    local c=S.editor.controls
    local tag=locale or "en"

    -- Friend roles: radios, exclusive, clicking the chosen one clears it.
    S.nav.friend:Click(); S.addButton:Click()
    local tank,healer=c.roleOptions.TANK,c.roleOptions.HEALER
    check(not tank.selected and same(tank.box.fill.vertexColor,C.noteInset) and not tank.mark:IsShown(),tag.." role starts off")
    tank:Click()
    check(tank.selected and same(tank.box.fill.vertexColor,C.copper) and same(tank.box.edge.vertexColor,C.copperEdge) and tank.mark:IsShown(),tag.." selected role is bronze with a dot")
    healer:Click()
    check(not tank.selected and healer.selected and not tank.mark:IsShown() and same(tank.box.fill.vertexColor,C.noteInset),tag.." roles stay exclusive")
    healer:Click()
    check(not healer.selected and not healer.mark:IsShown() and same(healer.box.fill.vertexColor,C.noteInset),tag.." clicking the selected role clears it")
    check(same(C.copper,hex("B08A68")),tag.." accent is bronze B08A68")
    check(same(tank.mark.vertexColor,C.ink) and tank.box:GetWidth()==18 and tank.mark:GetWidth()==8 and tank.mark.texture==p.media.."LedgerRoundFill.tga",
        tag.." radio is an 18 px round box with an 8 px ink dot")
    tank:Click(); p.SetInterfaceColor("umber")
    check(same(tank.box.fill.vertexColor,C.copper) and same(tank.mark.vertexColor,C.ink) and not same(C.copper,hex("B08A68")),tag.." a selected radio follows the palette")
    p.SetInterfaceColor("default")
    check(same(tank.box.fill.vertexColor,hex("B08A68")),tag.." and follows it back")
    tank:Click()
    check(c.roleLabel:IsVisible() and c.formSave.rounded=="primary" and c.formCancel.rounded=="quiet",tag.." Save is primary, Cancel secondary")
    c.formName:SetText("Elan Amber"); tank:Click(); c.formSave:Click()
    check(S.records[1] and S.records[1].role=="TANK",tag.." the chosen role is saved")

    -- Blacklist reasons: bronze checkboxes, at least one required.
    S.nav.blacklist:Click(); S.addButton:Click()
    local other,spam=c.reasonOptions.other,c.reasonOptions.spam
    check(not other.mark:IsShown() and same(other.box.fill.vertexColor,C.noteInset) and not other.selected,tag.." reason starts unchecked")
    c.formName:SetText("Bad Actor"); c.formSave:Click()
    check(c.form:IsShown() and #S.records==1 and same(c.reasonHelp.textColor,C.warning),tag.." no reason: nothing saved, prompt turns warning")
    other:Click(); spam:Click()
    check(other.selected and spam.selected and other.mark:IsShown() and same(other.box.fill.vertexColor,C.copper) and same(other.box.edge.vertexColor,C.copperEdge),tag.." checked reasons are bronze")
    spam:Click()
    check(not spam.selected and not spam.mark:IsShown() and same(spam.box.fill.vertexColor,C.noteInset) and other.selected,tag.." unchecking restores the box")
    check(c.formSave.rounded=="primary",tag.." blacklist Save is primary")
    check(same(other.mark.vertexColor,C.ink) and other.box:GetWidth()==17,tag.." check mark is ink on a 17 px box")
    c.formCancel:Click()

    -- Guild share checkbox: same look, shared and direct paths, disabled paint.
    local real=p.GuildBlacklist
    p.GuildBlacklist={canShareNote=real.canShareNote,context=function() return "guild-a","ready","read:guild-a" end,
        list=function() return {} end,add=function() return "shared" end,peerCount=function() end,requestSync=function() end}
    S.addButton:Click()
    local share=c.guildShare
    check(share:IsShown() and not share.selected and not share.mark:IsShown() and same(share.box.fill.vertexColor,C.noteInset),tag.." guild share starts off")
    share:Click()
    check(share.selected and share.mark:IsShown() and same(share.box.fill.vertexColor,C.copper) and same(share.box.edge.vertexColor,C.copperEdge),tag.." guild share is bronze when on")
    share:Click()
    check(not share.selected and not share.mark:IsShown() and same(share.box.fill.vertexColor,C.noteInset),tag.." guild share turns off")
    share:SetEnabled(false); p.PaintChoice(share)
    check(same(share.box.edge.vertexColor,C.line) and share.box.SetAlphaArgs[1]==.6 and same(share.label.textColor,C.muted),tag.." disabled choice dims edge, box and label")
    share:SetEnabled(true)
    c.formCancel:Click()
    S.nav.guildBlacklist:Click(); S.addButton:Click()
    check(share:IsShown() and not share.selected,tag.." direct personal option starts off")
    share:Click()
    check(share.selected and share.mark:IsShown() and same(share.box.fill.vertexColor,C.copper),tag.." direct personal option is bronze when on")
    share:Click()
    check(not share.selected and not share.mark:IsShown(),tag.." direct personal option turns off")
    c.formCancel:Click(); p.GuildBlacklist=real
    S.nav.friend:Click()

    -- Delete: dark red primary with the trash glyph, secondary Cancel.
    S.nav.friend:Click(); S.rows[1]:Click(); S.rows[1].deleteButton:Click()
    local del=S.deleteConfirm
    check(S.deleteDialog:IsShown() and del.rounded=="primary" and del.destructive and del.label:GetText()==p.L("Delete"),tag.." delete button is the destructive primary")
    check(same(del.flatFill.vertexColor,hex("8C3D36")) and same(del.label.textColor,C.text),tag.." delete fill is 8C3D36 with a light label")
    local want=p.Glyph(S.window,"trash",16,C.muted).texCoord
    check(del.icon and same(del.icon.texCoord,want) and same(del.icon.vertexColor,C.text),tag.." delete carries the trash glyph in the label colour")
    check(S.deleteCancel.rounded=="quiet",tag.." Cancel is secondary")
    S.deleteCancel:Click()

    -- Editor: the name hint sits under its label, above the field.
    S.nav.friend:Click(); S.addButton:Click()
    local function pt(w) local _,x,y=w:GetPoint(); return x,-y end
    local lx,ly=pt(c.nameLabel); local hx,hy=pt(c.nameHint); local fx,fy=pt(c.formName); local _,ry=pt(c.roleLabel:GetParent())
    check(c.nameHint:GetText()==p.L("Full name as shown in game") and hx==lx and hy-ly>=16 and fy>=hy+math.ceil(c.nameHint:GetStringHeight()) and ry>=fy+c.formName:GetHeight(),
        tag.." name hint is below the label and above the field")
    c.formCancel:Click()

    -- Delete dialog text: body size, font set once, long title wraps (client clips a wrapped string to its set height).
    check(p.manual.save(nil,"friend","Al Bo","",nil),tag.." short friend saved")
    p.manual.refresh(); S.nav.friend:Click(); S.Refresh()
    local function rowFor(name) for _,row in ipairs(S.rows) do if row.record and row.record.fullName==name then return row end end end
    local msg,head=S.deleteMessage,S.deleteHeading
    local fontSets=0
    local setFont=msg.SetFont
    msg.SetFont=function(...) fontSets=fontSets+1; return setFont(...) end
    for _,w in ipairs({head,msg}) do
        local measure=w.GetStringHeight
        w.GetStringHeight=function(self) local h,set=measure(self),self:GetHeight(); return set and set>0 and math.min(h,set) or h end
    end
    check(msg.fontStyle[2]==14 and msg.fontStyle[1]:find("NotoSans",1,true),tag.." delete body is created at body size in the sans font")
    for pass=1,2 do
        S.nav.friend:Click(); S.Select(rowFor("Al Bo").record); rowFor("Al Bo").deleteButton:Click()
        check(msg.fontStyle[2]==14 and msg.fontStyle[1]:find("NotoSans",1,true) and fontSets==0,tag.." open "..pass..": body stays 14 px sans, font never reset")
        check(head:GetHeight()==24 and S.deleteDialog:GetHeight()==180,tag.." open "..pass..": a short title keeps one line")
        S.deleteCancel:Click()
    end
    check(p.manual.save(nil,"friend","Alexandrianna Winterweaverton","",nil),tag.." long friend saved")
    S.nav.friend:Click()
    p.manual.refresh(); S.Refresh()
    S.Select(rowFor("Alexandrianna Winterweaverton").record)
    rowFor("Alexandrianna Winterweaverton").deleteButton:Click()
    local headingH=head:GetHeight()
    check(S.deleteDialog:IsShown() and headingH>24,tag.." a long title wraps instead of clipping, got "..headingH)
    local _,_,msgY=msg:GetPoint()
    check(-msgY>=19+headingH and S.deleteDialog:GetHeight()==70+(-msgY)+msg:GetHeight() and fontSets==0,tag.." wrapped title clears the body and the dialog grows")
    S.deleteCancel:Click()
    S.Select(rowFor("Al Bo").record); rowFor("Al Bo").deleteButton:Click()
    check(head:GetHeight()==24 and S.deleteDialog:GetHeight()==180,tag.." a short title after a long one returns to one line")
    S.deleteCancel:Click()

    local function ty(w) local _,_,yy=w:GetPoint(); return -yy end
    -- No x button on any dialog (Cancel/Close, Escape and the scrim dismiss), heading uses the full content width.
    local closeCoord=p.ActionGlyph(S.window,"close",20,C.muted).texCoord
    for name,dialog in pairs({editor=c.form,delete=S.deleteDialog,copy=S.copyDialog}) do
        for _,node in ipairs(s.nodes) do
            local inside=false; local up=node
            while up do if up==dialog then inside=true; break end; up=up:GetParent() end
            check(not(inside and node.kind=="Button" and node.icon and same(node.icon.texCoord,closeCoord)),tag.." "..name.." dialog has no x close button")
        end
    end
    check(head:GetWidth()==S.deleteDialog:GetWidth()-48 and head:GetWidth()==msg:GetWidth(),tag.." delete heading spans the content width, like the body")
    -- Harness width model: chars*size*.56 per line (16 px heading: 37 chars in 336). Colour escapes are not drawn by the client, so strip them from the count.
    local counted=head.GetStringHeight
    head.GetStringHeight=function(self)
        local t=self.text; self.text=t:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")
        local h=counted(self); self.text=t; return h
    end
    check(p.manual.save(nil,"friend","Grimshadow Silentdeath","",nil),tag.." two-part 22-char friend saved")
    check(p.manual.save(nil,"friend","Alexandriannaxx Winterweavertonxxxx","",nil),tag.." very long friend saved")
    p.manual.refresh(); S.nav.friend:Click(); S.Refresh()
    S.Select(rowFor("Grimshadow Silentdeath").record); rowFor("Grimshadow Silentdeath").deleteButton:Click()
    check(S.deleteDialog:IsShown() and head:GetText():find("Grimshadow Silentdeath",1,true) and head:GetHeight()==24 and S.deleteDialog:GetHeight()==180,tag.." a long two-part name fits the title on one line")
    check(ty(S.deleteRule)>=19+head:GetHeight()+4 and ty(S.deleteRule)+5<=ty(msg),tag.." rule clears the one-line long-name title")
    S.deleteCancel:Click()
    S.Select(rowFor("Alexandriannaxx Winterweavertonxxxx").record); rowFor("Alexandriannaxx Winterweavertonxxxx").deleteButton:Click()
    check(head:GetHeight()>24 and ty(S.deleteRule)>=19+head:GetHeight()+4 and ty(S.deleteRule)+5<=ty(msg),tag.." a much longer name still wraps and the rule clears it")
    S.deleteCancel:Click()
    head.GetStringHeight=counted

    -- The body is measured with no pinned height: a long failure body after a short one is not clipped to the old 48 px.
    do
        local seen
        local clipped=msg.GetStringHeight
        msg.GetStringHeight=function(self) local h=clipped(self); seen={height=self:GetHeight(),measured=h}; return h end
        S.Select(rowFor("Al Bo").record); rowFor("Al Bo").deleteButton:Click()
        check(seen.height==0 and msg:GetHeight()==48 and S.deleteDialog:GetHeight()==180,tag.." a short body is measured unpinned and keeps the 48 px floor")
        S.deleteCancel:Click()
        check(p.manual.save(nil,"friend","Zed Quick","",nil),tag.." quick friend saved")
        p.manual.refresh(); S.Refresh()
        local row=rowFor("Zed Quick")
        local record=row.record
        local deleteRecord=p.manual.delete
        p.manual.delete=function() return false,"Record changed." end
        p.db.skipDeleteConfirmation=true
        record.fullName=("Longname "):rep(20)
        row.deleteButton:Click()
        local longHeight=seen.measured
        check(S.deleteHeading:GetText()==p.L("Could not delete entry") and msg:GetText()==record.fullName and seen.height==0,tag.." the long body is measured with no pinned height")
        check(longHeight>48 and msg:GetHeight()==longHeight and S.deleteDialog:GetHeight()==97+(-select(3,msg:GetPoint()))+longHeight,tag.." the long body is pinned to its full measure, not the old 48 px")
        S.deleteCancel:Click()
        p.manual.delete=deleteRecord; p.db.skipDeleteConfirmation=false; record.fullName="Zed Quick"
        S.Select(record); row.deleteButton:Click()
        check(S.deleteDialog:IsShown() and seen.height==0 and msg:GetHeight()==48,tag.." a short body after a long one returns to the 48 px floor")
        S.deleteConfirm:Click()
        check(not S.deleteDialog:IsShown() and not rowFor("Zed Quick"),tag.." the dialog still deletes the entry")
        msg.GetStringHeight=clipped
    end

    -- Scrim click (outside the dialog) closes the open dialog like Cancel/Close; a dialog is mouse-enabled and has no click handler, so inside clicks stay put.
    local function outside() s:fire(S.scrim,"OnMouseDown","LeftButton") end
    outside(); check(not S.scrim:IsShown() or not (S.deleteDialog:IsShown() or S.copyDialog:IsShown() or c.form:IsShown()),tag.." scrim click with no dialog open does nothing")
    S.nav.friend:Click(); S.Refresh()
    S.addButton:Click(); c.formName:SetText("Scrim Draft")
    check(c.form:IsShown() and S.scrim:IsShown(),tag.." editor open for the scrim test")
    outside(); check(c.form:IsShown() and S.scrim:IsShown() and c.formName:GetText()=="Scrim Draft",tag.." scrim click leaves the editor open with its typed text")
    c.formCancel:Click()
    rowFor("Al Bo").copyButton:Click(); check(S.copyDialog:IsShown(),tag.." copy open")
    outside(); check(not S.copyDialog:IsShown() and not S.scrim:IsShown(),tag.." scrim click closes copy")
    S.Select(rowFor("Al Bo").record); rowFor("Al Bo").deleteButton:Click(); check(S.deleteDialog:IsShown(),tag.." delete open")
    outside(); check(not S.deleteDialog:IsShown() and S.deleteTarget==nil and not S.scrim:IsShown() and rowFor("Al Bo")~=nil,tag.." scrim click closes delete and keeps the entry")
    for name,dialog in pairs({editor=c.form,delete=S.deleteDialog,copy=S.copyDialog}) do
        check(dialog.EnableMouseArgs and dialog.EnableMouseArgs[1] and not dialog.scripts.OnMouseDown and dialog:GetParent()~=S.scrim,tag.." "..name.." dialog swallows its own clicks and never reaches the scrim")
    end
    check(S.scrim.scripts.OnMouseWheel~=nil,tag.." scrim still swallows the wheel")

    -- Vertical order in every editor mode: name, role or reasons, note, guild rows, error, rule, Save; nothing overlaps.
    local function order(mode)
        local formH=c.form:GetHeight()
        local stack={{"name",ty(c.formName),c.formName:GetHeight()}}
        local group=c.roleLabel:GetParent():IsShown() and c.roleLabel:GetParent() or c.reasonLabel:GetParent()
        stack[#stack+1]={"group",ty(group),group==c.reasonLabel:GetParent() and group:GetHeight() or 25+c.roleOptions.TANK:GetHeight()} -- the role frame is taller than its buttons
        stack[#stack+1]={"noteLabel",ty(c.noteLabel),math.ceil(c.noteLabel:GetStringHeight())}
        stack[#stack+1]={"noteView",ty(c.noteView),c.noteView:GetHeight()}
        if c.guildShare:IsShown() then
            stack[#stack+1]={"guildShare",ty(c.guildShare),c.guildShare:GetHeight()}
            stack[#stack+1]={"guildHelp",ty(c.guildHelp),math.ceil(c.guildHelp:GetStringHeight())}
            if c.guildNoteHelp:IsShown() then stack[#stack+1]={"guildNoteHelp",ty(c.guildNoteHelp),math.ceil(c.guildNoteHelp:GetStringHeight())} end
        end
        stack[#stack+1]={"error",ty(c.formError),math.ceil(c.formError:GetStringHeight())}
        stack[#stack+1]={"rule",ty(c.actionRule),1}
        stack[#stack+1]={"save",formH-select(3,c.formSave:GetPoint())-c.formSave:GetHeight(),c.formSave:GetHeight()} -- read from its BOTTOMRIGHT offset
        for i=2,#stack do
            local name=stack[i][1]
            local gap=name=="rule" and 12 or name=="save" and 8 or (name=="guildHelp" or name=="guildNoteHelp") and 0 or 4 -- the action rule keeps clear air; help sits under its checkbox
            check(stack[i][2]>=stack[i-1][2]+stack[i-1][3]+gap,tag.." "..mode..": "..stack[i][1].." ("..stack[i][2]..") clears "..stack[i-1][1].." ending at "..(stack[i-1][2]+stack[i-1][3]))
        end
        check(stack[#stack][2]+stack[#stack][3]<=formH,tag.." "..mode..": Save stays inside the form")
    end
    local relabel=p.GuildBlacklist
    p.manual.save(nil,"blacklist","Bad Actor","",nil,{"other"})
    p.manual.refresh()
    p.GuildBlacklist={canShareNote=function() return false end,context=function() return "guild-a","ready","read:guild-a" end,
        list=function() return {} end,add=function() return "shared" end,peerCount=function() end,requestSync=function() end}
    S.nav.friend:Click(); S.Refresh(); S.addButton:Click(); order("Add friend"); c.formCancel:Click()
    S.Select(rowFor("Elan Amber").record); S.editButton:Click(); order("Edit friend"); c.formCancel:Click()
    S.moveButton:Click(); order("move to Blacklist"); c.formCancel:Click()
    S.addButton:Click(); c.formName:SetText("Elan Amber"); c.formSave:Click()
    check(c.formError:GetText()~="","duplicate name sets an error"); order("duplicate-name error"); c.formCancel:Click()
    S.nav.blacklist:Click(); S.Refresh(); S.addButton:Click(); order("Add Blacklist entry")
    c.formNote:SetText("private"); c.guildShare:Click(); check(c.guildNoteHelp:IsShown(),"unshareable note shows its help"); order("Add Blacklist, guild share, private note"); c.formCancel:Click()
    S.Select(rowFor("Bad Actor").record); S.editButton:Click(); order("Edit Blacklist entry"); c.formCancel:Click()
    S.nav.guildBlacklist:Click(); S.addButton:Click(); order("guild direct"); c.formCancel:Click()
    -- Title rule: shown only when no hint sits under the title; clear of the title and of the next element.
    local function titleRule(mode,shown)
        local r=c.titleRule
        local y=ty(r); local top=19+math.ceil(c.formTitle:GetStringHeight())
        check(r:IsShown()==shown and (c.formHint:GetText()=="")==shown,tag.." "..mode..": title rule "..(shown and "shown" or "hidden"))
        check(y>=top+4 and y+1+4<=ty(c.nameLabel),tag.." "..mode..": title rule ("..y..") sits between the title (ends "..top..") and the name label ("..ty(c.nameLabel)..")")
    end
    S.nav.friend:Click(); S.Refresh(); S.addButton:Click(); titleRule("Add friend",true); c.formCancel:Click()
    S.Select(rowFor("Elan Amber").record); S.editButton:Click(); titleRule("Edit friend",false); c.formCancel:Click()
    S.moveButton:Click(); titleRule("move to Blacklist",false); c.formCancel:Click()
    S.nav.blacklist:Click(); S.Refresh(); S.addButton:Click(); titleRule("Add Blacklist entry",false); c.formCancel:Click()
    S.Select(rowFor("Bad Actor").record); S.editButton:Click(); titleRule("Edit Blacklist entry",false); c.formCancel:Click()
    S.nav.guildBlacklist:Click(); S.addButton:Click(); titleRule("guild direct",false); c.formCancel:Click()
    assert(p.manual.store.add({fullName="Draft Pal",membership="friend",identityState="unresolved",note="",role="TANK"},100)); p.manual.refresh()
    S.nav.friend:Click(); S.Refresh()
    local draftRec=rowFor("Draft Pal").record
    check(draftRec.identityState=="unresolved","unresolved friend fixture")
    S.Select(draftRec); S.editButton:Click(); titleRule("Edit unresolved friend",true); c.formCancel:Click()
    -- Title rules wear the action rule colour (C.line is not a themed role, so it holds across presets).
    local function ruleColours(when)
        S.addButton:Click()
        check(same(c.titleRule.color,c.actionRule.color) and same(c.titleRule.color,C.line),tag.." editor title rule is the line colour "..when)
        c.formCancel:Click()
        rowFor("Elan Amber").copyButton:Click()
        check(same(S.copyRule.color,C.line),tag.." copy rule is the line colour "..when); S.copyDialog:Hide()
        rowFor("Elan Amber").deleteButton:Click()
        check(same(S.deleteRule.color,C.line),tag.." delete rule is the line colour "..when)
        S.deleteCancel:Click()
    end
    ruleColours("by default")
    p.SetInterfaceColor("umber"); ruleColours("on umber"); p.SetInterfaceColor("default")
    rowFor("Elan Amber").deleteButton:Click()
    local realDelete=p.manual.delete
    p.manual.delete=function() return false,"Deleting is unavailable." end
    S.deleteConfirm:Click(); p.manual.delete=realDelete
    check(S.deleteDialog:IsShown() and S.deleteError:GetText()~="" and S.deleteRule:IsShown(),tag.." delete rule stays shown in the delete error state")
    S.deleteCancel:Click()
    -- Same rule on the quick-delete failure path (opens straight in the error state).
    local priorSkip=p.db.skipDeleteConfirmation
    p.db.skipDeleteConfirmation=true
    p.manual.delete=function() return false,"Deleting is unavailable." end
    rowFor("Elan Amber").deleteButton:Click(); p.manual.delete=realDelete; p.db.skipDeleteConfirmation=priorSkip
    check(S.deleteDialog:IsShown() and S.deleteHeading:GetText()==p.L("Could not delete entry") and S.deleteRule:IsShown(),tag.." delete rule stays shown when quick delete opens the error state")
    S.deleteCancel:Click()
    S.nav.friend:Click(); S.Refresh()
    S.Select(rowFor("Elan Amber").record); rowFor("Elan Amber").copyButton:Click()
    local cr=S.copyRule
    check(cr:IsShown() and ty(cr)>=16+22+4 and ty(cr)+5<=ty(S.copyBox),tag.." copy rule sits under the title and above the name field")
    S.copyDialog:Hide()
    rowFor("Elan Amber").deleteButton:Click()
    check(S.deleteRule:IsShown() and ty(S.deleteRule)>=19+head:GetHeight()+4 and ty(S.deleteRule)+5<=ty(msg),tag.." delete rule clears a one-line heading and the body")
    S.deleteCancel:Click()
    rowFor("Alexandrianna Winterweaverton").deleteButton:Click()
    check(head:GetHeight()>24 and ty(S.deleteRule)>=19+head:GetHeight()+4 and ty(S.deleteRule)+5<=ty(msg),tag.." delete rule clears a wrapped heading and the body")
    S.deleteCancel:Click()
    p.GuildBlacklist=relabel

    -- Frames: dialogs wear the thin rim, the main window keeps the full one.
    for name,dialog in pairs({editor=c.form,delete=S.deleteDialog,copy=S.copyDialog}) do
        local rim=dialog.rim
        local fill=dialog.fill
        for _,node in ipairs(s.nodes) do
            check(not(node:GetParent()==dialog and node.texture==p.media.."LedgerSheet.tga"),tag.." "..name.." dialog has no Sheet texture under the fill")
        end
        check(fill and fill.texture==p.media.."LedgerDialogFill.tga" and same(fill.sliceMargins,{20,20,20,20}) and fill.allPoints==dialog and same(fill.vertexColor,hex("242C30")),tag.." "..name.." dialog sits on the tinted DialogFill")
        check(rim:GetParent():GetFrameLevel()>dialog:GetFrameLevel()+2 and not (rim:GetParent().EnableMouseArgs and rim:GetParent().EnableMouseArgs[1]),tag.." "..name.." rim frame is above the dialog children and not mouse-enabled")
        check(rim and rim.texture==p.media.."LedgerRimThin.tga" and same(rim.sliceMargins,{20,20,20,20}) and rim:GetParent():GetParent()==dialog and rim:GetParent().allPoints==dialog,tag.." "..name.." dialog uses the thin rim over its sheet")
    end
    local rims,thin=0,0
    for _,node in ipairs(s.nodes) do
        if node.texture==p.media.."LedgerRim.tga" then rims=rims+1; check(node:GetParent():GetParent()==S.window,tag.." the full rim belongs to the window") end
        if node.texture==p.media.."LedgerRimThin.tga" and node:GetParent():GetParent():GetParent()==S.window then thin=thin+1 end -- the New Look notice wears one too
    end
    p.SetInterfaceColor("umber")
    for name,dialog in pairs({editor=c.form,delete=S.deleteDialog,copy=S.copyDialog}) do
        check(same(dialog.fill.vertexColor,C.raised) and not same(C.raised,hex("242C30")),tag.." "..name.." fill follows the palette")
    end
    p.SetInterfaceColor("default")
    check(rims==1 and thin==3,tag.." one full window rim and three thin dialog rims")

    -- Copy: name pre-selected, Close only.
    S.nav.friend:Click(); S.Refresh()
    S.Select(rowFor("Elan Amber").record); rowFor("Elan Amber").copyButton:Click()
    check(S.copyDialog:IsShown() and S.copyBox:GetText()=="Elan Amber" and S.copyBox.highlight and S.copyBox.highlight[1]==0 and S.copyBox.highlight[2]==-1,tag.." copy name is pre-selected")
    local buttons={}
    for _,node in ipairs(s.nodes) do
        if node.kind=="Button" and node:GetParent()==S.copyDialog then buttons[#buttons+1]=node end
    end
    check(#buttons==1 and buttons[1].label:GetText()==p.L("Close") and buttons[1].rounded=="quiet",tag.." copy dialog has Close only")
    local copyTitle
    for _,node in ipairs(s.nodes) do
        if node.kind=="FontString" and node:GetParent()==S.copyDialog and node:GetText()==p.L("Copy name") then copyTitle=node end
    end
    check(copyTitle and ty(copyTitle)==19 and ty(S.copyRule)==54 and ty(S.copyHint)==121 and select(3,buttons[1]:GetPoint())==24,
        tag.." copy dialog: title top 19, rule 54, hint 121, Close bottom 24 (the editor scale)")
    S.copyDialog:Hide()
    rowFor("Elan Amber").deleteButton:Click()
    check(ty(S.deleteHeading)==19 and ty(S.deleteRule)==S.deleteHeading:GetHeight()+30 and select(3,S.deleteCancel:GetPoint())==24
        and select(3,S.deleteConfirm:GetPoint())==24,tag.." delete dialog: heading top 19, rule 30 under it, buttons bottom 24")
    S.deleteCancel:Click()
end
run(); run("frFR"); run("deDE")
print("RESULT ledger-dialogs "..count.." passed; simulated, no client look established")
