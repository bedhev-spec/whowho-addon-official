-- Settings "Import/Export" tab: copy the Personal Blacklist as text, paste a text to merge it, and the confirmation that shows the counts.
local P=WhowhoPreview
local C=P.colors
local L=P.L
local K=P.SettingsControls
local position,label,scrollPage,arrangeScroll=K.position,K.label,K.scrollPage,K.arrangeScroll
local X={}
P.SettingsTransfer=X

local NAMES_SHOWN=5
local UNAVAILABLE="Export and import are unavailable."
local DECODE={damaged="This text is incomplete or damaged. Copy it again.",region="This list comes from another region.",
    newer="This text was made by a newer WhoWho. Update to import it.",unavailable=UNAVAILABLE}

-- Why the tab cannot work now, or nil.
local function unavailableReason()
    local A=P.manual
    if not A.store or not A.region then return "Address book unavailable." end
    if not P.BlacklistTransfer.available() then return UNAVAILABLE end
end

local function checkbox(parent,caption,on)
    local choice=CreateFrame("CheckButton",nil,parent)
    choice:SetSize(25,28)
    choice.label=P.Label(choice,L(caption),"body",C.body)
    choice.background=P.Paint(choice,C.clear)
    P.ButtonContent(choice,23,1,"LEFT")
    P.Choice(choice,"check")
    P.BindChoice(choice)
    P.SetChoice(choice,on)
    choice:SetWidth(23+math.ceil(choice.label:GetUnboundedStringWidth())+10)
    choice:SetScript("OnClick",function(self) P.SetChoice(self,not self.selected) end)
    return choice
end

local function note(parent,role,color)
    local text=label("",role or "small",color or C.muted,parent)
    text:SetWordWrap(true); text:Hide()
    return text
end

local function setNote(text,value)
    text:SetText(value or ""); text:SetShown(value~=nil and value~="")
end

-- Friend names met, cut like the reason list: "+N" for the rest.
local function friendsText(names)
    if #names==0 then return nil end
    local shown={}
    for i=1,math.min(#names,NAMES_SHOWN) do shown[i]=P.DisplayText(names[i]) end
    if #names>NAMES_SHOWN then shown[#shown+1]="+"..(#names-NAMES_SHOWN) end
    return L("In your Friends, not changed: %s",table.concat(shown,", "))
end

local function playersText(n) return L(P.Plural(n,"%d player","%d players"),n) end

local function resultText(result)
    return L("%d added, %d updated, %d unchanged, %d skipped.",result.added,result.updated,result.unchanged,result.skipped)
end

-- The result line and Friends line; an import that adds and updates nothing says so.
local function outcomeText(result)
    local line=resultText(result)
    if result.added+result.updated==0 then line=L("Nothing new to import.").." "..line end
    return line,friendsText(result.friends)
end

-- Confirmation, built on first use. It holds the decoded list and the notes choice as they were when it opened.
local function confirmation(ui,S)
    if ui.dialog then return ui.dialog end
    local dialog=P.CreateDialog(S.window,"WhowhoImportDialog",S.scrim)
    ui.dialog=dialog
    dialog:SetSize(384,180)
    dialog.heading=P.Label(dialog,L("Import"),"record",C.text)
    P.FontSize(dialog.heading,16)
    dialog.heading:SetPoint("TOP",0,-19); dialog.heading:SetSize(336,24); dialog.heading:SetJustifyH("CENTER")
    P.Rule(dialog,24,54,24)
    dialog.message=P.Label(dialog,"","body",C.text)
    dialog.message:SetPoint("TOP",0,-62); dialog.message:SetWidth(336); dialog.message:SetJustifyH("CENTER"); dialog.message:SetJustifyV("MIDDLE")
    dialog.message:SetWordWrap(true); dialog.message:SetNonSpaceWrap(true)
    dialog.cancel=P.Button(dialog,L("Cancel"),100,34,function() dialog:Hide() end)
    dialog.confirm=P.Button(dialog,L("Import"),100,34,function()
        local target=dialog.target
        dialog:Hide()
        if target then ui.finish(target) end
    end)
    P.RoundButton(dialog.confirm,true); P.RoundButton(dialog.cancel)
    -- As in the delete dialog: 12 px between the buttons, the pair centred.
    dialog.cancel:SetPoint("BOTTOM",-(dialog.confirm:GetWidth()+12)/2,24)
    dialog.confirm:SetPoint("BOTTOM",(dialog.cancel:GetWidth()+12)/2,24)
    dialog:SetScript("OnShow",function() P.ClearTooltip(); S.filterMenu:Hide(); S.scrim:Show() end)
    dialog:SetScript("OnHide",function()
        dialog.target=nil
        ui.refresh()
        local others=S.editor and S.editor.IsShown() or S.copyDialog:IsShown() or S.deleteDialog and S.deleteDialog:IsShown()
        if not others then S.scrim:Hide() end
    end)
    -- A click outside, hiding the window or leaving the tab closes it and drops the decoded list.
    S.scrim:HookScript("OnMouseDown",function() dialog:Hide() end)
    S.window:HookScript("OnHide",function() dialog:Hide() end)
    ui.page:HookScript("OnHide",function() dialog:Hide() end)
    ui.page:GetParent():HookScript("OnHide",function() dialog:Hide() end)
    return dialog
end

function X.Build(page,S,arrange)
    local ui={page=page}
    S.transfer=ui
    ui.view,ui.content=scrollPage(page)
    local content=ui.content
    local function band(text)
        local b=P.SectionBand(content)
        b:SetCaption(L(text))
        return b
    end
    local function button(caption,click)
        local b=P.Button(content,L(caption),100,34,click)
        P.RoundButton(b,true)
        return b
    end
    ui.exportBand=band("Export")
    ui.exportHelp=label("Copies your Personal Blacklist. Anyone who has the text can read it.","small",C.muted,content)
    ui.exportHelp:SetWordWrap(true)
    ui.exportNotes=checkbox(content,"Include my notes",true)
    ui.exportButton=button("Generate",function() ui.export() end)
    ui.exportField=P.Field(content,100,34)
    ui.exportField:SetMaxLetters(0)
    ui.exportInfo=note(content)
    ui.importBand=band("Import")
    ui.importField=P.Field(content,100,36)
    ui.importField:SetMaxLetters(0)
    ui.importHint=P.PlaceLabel(ui.importField,"Paste a WhoWho text here",12,-10,"small",C.muted)
    ui.importHint:SetWordWrap(false)
    local function syncHint(box) box.hint:SetShown(box:GetText()=="" and not box:HasFocus()) end
    ui.importField.hint=ui.importHint
    ui.importField:HookScript("OnTextChanged",syncHint)
    ui.importField:HookScript("OnEditFocusGained",syncHint)
    ui.importField:HookScript("OnEditFocusLost",syncHint)
    -- Typing makes the old answer stale, so the next click shows a new one; an addon SetText keeps it.
    ui.importField:HookScript("OnTextChanged",function(_,userInput)
        if userInput and not ui.reasonShown and (ui.result:IsShown() or ui.friends:IsShown()) then setNote(ui.result,nil); setNote(ui.friends,nil); arrange() end
    end)
    ui.importNotes=checkbox(content,"Import notes",false)
    P.Tooltip(ui.importNotes,L("Be careful: you don't know what people wrote. WhoWho does not check these notes, is not responsible for them and does not endorse them."))
    ui.importNotes:HookScript("OnHide",P.HideTooltip)
    ui.importButton=button("Import",function() ui.start() end)
    ui.result=note(content,"body",C.text)
    ui.friends=note(content)

    local function showResult(text,friends)
        setNote(ui.result,text); setNote(ui.friends,friends)
        arrange()
    end
    -- The dialog's OnHide runs refresh, so busy reads the target it clears first, not the frame's shown state.
    local function busy() return ui.dialog~=nil and ui.dialog.target~=nil end
    -- The export field is live only while it holds a generated text.
    local function syncExport()
        local f=ui.exportField
        local on=unavailableReason()==nil and not busy() and f:GetText()~=""
        P.SetFieldEnabled(f,on)
        if not on then f:ClearFocus() end
    end
    local function setExport(text) ui.exportField:SetText(text); syncExport() end

    -- Enables the controls when the tab can work and no confirmation is open; says why when it cannot.
    function ui.refresh()
        local reason=unavailableReason()
        local on=reason==nil and not busy()
        for _,b in ipairs({ui.exportButton,ui.importButton}) do P.SetEnabled(b,on) end
        P.SetFieldEnabled(ui.importField,on); syncExport()
        for _,c in ipairs({ui.exportNotes,ui.importNotes}) do c:SetEnabled(on); P.PaintChoice(c) end
        if not on then ui.importField:ClearFocus(); ui.exportField:ClearFocus() end
        if reason then
            setNote(ui.exportInfo,L(reason)); setNote(ui.result,L(reason)); setNote(ui.friends,nil)
            ui.reasonShown=true
        elseif ui.reasonShown then
            ui.reasonShown=nil
            setNote(ui.exportInfo,nil); setNote(ui.result,nil)
        end
        arrange()
    end

    ui.exportNotes:HookScript("OnClick",function()
        setExport(""); setNote(ui.exportInfo,nil); arrange()
    end)
    -- A hand-emptied field goes off with its line; only user edits count, the addon's own SetText never reaches this.
    ui.exportField:HookScript("OnTextChanged",function(box,userInput)
        if userInput and box:GetText()=="" then syncExport(); setNote(ui.exportInfo,nil); arrange() end
    end)
    function ui.export()
        if unavailableReason() or busy() then return end
        local A=P.manual
        local withNotes=ui.exportNotes.selected==true
        local T=P.BlacklistTransfer
        local classes={}
        for _,item in ipairs(A.records) do
            if item.membership=="blacklist" then classes[item.id]=P.RosterModel.DisplayClass(item,true) end
        end
        local text,count=T.encode(A.store,A.region,withNotes,classes)
        setExport("")
        if not text then
            local message=UNAVAILABLE
            if count=="too_big" then
                message="This list is too long to export."
                if withNotes and T.encode(A.store,A.region,false,classes) then message="This list is too long to export with your notes. Untick them and try again." end
            elseif count=="invalid_data" then message="Address book unavailable." end
            setNote(ui.exportInfo,L(message))
        elseif count==0 then
            setNote(ui.exportInfo,L("No players to export."))
        else
            setExport(text); ui.exportField:SetFocus(); ui.exportField:SetCursorPosition(0); ui.exportField:HighlightText(0,-1)
            setNote(ui.exportInfo,L("%s. Press Ctrl+C to copy.",playersText(count)))
        end
        arrange()
    end

    function ui.start()
        if unavailableReason() or busy() then return end
        local A=P.manual
        local withNotes=ui.importNotes.selected==true
        local pasted=ui.importField:GetText()
        if pasted:find("^%s*$") then return showResult(L("Paste a WhoWho text first.")) end
        local list,why=P.BlacklistTransfer.decode(pasted,A.region)
        if not list then return showResult(L(DECODE[why] or DECODE.damaged)) end
        local counts,message=A.importPreview(list,withNotes)
        if not counts then return showResult(L(message)) end
        if counts.added+counts.updated==0 then return showResult(outcomeText(counts)) end
        setNote(ui.result,nil); setNote(ui.friends,nil)
        local dialog=confirmation(ui,S)
        dialog.target={list=list,notes=withNotes,region=A.region}
        dialog.message:SetText(L("Add %s and update %d?",playersText(counts.added),counts.updated))
        dialog:Show(); dialog:Raise()
        ui.refresh()
    end

    -- Saves what the confirmation held; the plan is worked out again on the current book (saved since, maybe), and the region must be the same.
    function ui.finish(target)
        local A=P.manual
        local result,message
        if A.region==target.region then result,message=A.importBlacklist(target.list,target.notes)
        else message="Region or address book changed; no changes saved." end
        if not result then return showResult(L(message)) end
        ui.importField:SetText("")
        showResult(outcomeText(result))
    end

    -- An old export must not be copied later: the field and its line go when the page is shown again or the window closes.
    local function clearExport() setExport(""); setNote(ui.exportInfo,nil) end
    -- A missed OnHide must not leave the page frozen: no dialog is open when the page shows.
    page:HookScript("OnShow",function() if ui.dialog then ui.dialog.target=nil end; clearExport(); ui.refresh() end)
    page:GetParent():GetParent():HookScript("OnHide",clearExport)
    ui.refresh()
    return ui
end

-- Lays the page out in the scroll content from y=12 and sizes the scroll range.
function X.Arrange(ui,x,content,width,viewHeight)
    local function flow(text,y,w)
        if not text:IsShown() then return y end
        text:SetWidth(w); text:SetHeight(0)
        local height=math.ceil(text:GetStringHeight())
        text:SetHeight(height); position(text,x,y)
        return y+height+8
    end
    local y=12
    position(ui.exportBand,x,y); ui.exportBand:SetWidth(content); y=y+30
    ui.exportHelp:SetWidth(content); ui.exportHelp:SetHeight(0)
    local helpHeight=math.ceil(ui.exportHelp:GetStringHeight())
    ui.exportHelp:SetHeight(helpHeight); position(ui.exportHelp,x,y); y=y+helpHeight+8
    position(ui.exportNotes,x,y); y=y+36
    local buttonWidth=ui.exportButton:GetWidth()
    position(ui.exportButton,x,y)
    ui.exportField:SetWidth(content-buttonWidth-12)
    position(ui.exportField,x+buttonWidth+12,y); y=y+34+10
    y=flow(ui.exportInfo,y,content)
    y=y+16
    position(ui.importBand,x,y); ui.importBand:SetWidth(content); y=y+30
    position(ui.importField,x,y); ui.importField:SetWidth(content); y=y+36+8
    position(ui.importNotes,x,y); y=y+36
    position(ui.importButton,x,y); y=y+34+10
    y=flow(ui.result,y,content)
    y=flow(ui.friends,y,content)
    arrangeScroll(ui.view,ui.content,width,viewHeight,y+4)
end
