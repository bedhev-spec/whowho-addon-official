-- WoW Forever look, Delete and Clear list: Cancel's dark plate with red text and icon, never the red art of Save.
-- In both looks: the two buttons of each dialog stand 12 px apart, centred. Simulated.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/skin_support.lua")(root,H)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function eq(a,b,msg) check(a==b,msg.." (got "..tostring(a)..", want "..tostring(b)..")") end
local function rgb(hex) return {tonumber(hex:sub(1,2),16)/255,tonumber(hex:sub(3,4),16)/255,tonumber(hex:sub(5,6),16)/255} end
local function same(a,b)
    for i=1,3 do if math.abs(a[i]-b[i])>1e-6 then return false end end
    return true
end
local function lin(v) return v<=.03928 and v/12.92 or ((v+.055)/1.055)^2.4 end
local function lum(c) return .2126*lin(c[1])+.7152*lin(c[2])+.0722*lin(c[3]) end

local danger,gold,grey=rgb("FF6B57"),rgb("FFD100"),rgb("7F7262")
-- The lightest part of the plate between its margins, measured on the client's art.
local ground={normal=rgb("1D1D1D"),hover=rgb("282828"),pressed=rgb("1C1C1C")}
local redKeys={"redLeft","redCenter","redRight","redLight"}
local function shown(b,key) local t=b.skinArt and b.skinArt[key]; return t~=nil and t.shown end

-- Both dialogs as the player opens them, with their two buttons.
local function dialogs(width,saved,language)
    local p,s,e,S=K.boot(width,saved,nil,language)
    S.SetSection("friend"); S.rows[1].deleteButton:Click()
    check(S.deleteDialog:IsShown(),"the delete dialog opens")
    p.GroupClear.Open(S.groups)
    local box=e.WhowhoGroupClearDialog
    local function button(caption)
        for _,child in ipairs(box.children) do if child.kind=="Button" and child.label:GetText()==p.L(caption) then return child end end
    end
    return p,s,S,{Delete={S.deleteConfirm,S.deleteCancel},["Clear list"]={assert(button("Clear list")),assert(button("Cancel"))}}
end
local function place(b)
    local at=b.points[1]
    return ("%s x %s, %s %s %s, %d anchor"):format(b:GetWidth(),b:GetHeight(),tostring(at[1]),tostring(at[2]),tostring(at[3]),#b.points)
end

-- Both buttons on one line, 12 px apart, as far from the left as from the right, inside the dialog.
local function apart(box,pair,tag)
    local confirm,cancel=pair[1],pair[2]
    local a,b=cancel.points[1],confirm.points[1]
    check(#cancel.points==1 and #confirm.points==1 and a[1]=="BOTTOM" and b[1]=="BOTTOM" and a[3]==24 and b[3]==24,tag..": both 24 px above the bottom")
    local left,right=a[2]-cancel:GetWidth()/2,b[2]+confirm:GetWidth()/2
    eq(b[2]-confirm:GetWidth()/2-(a[2]+cancel:GetWidth()/2),12,tag..": the space between them")
    eq(left,-right,tag..": the pair is centred")
    check(right<=box:GetWidth()/2-24,tag..": inside the dialog's margins ("..right.." of "..box:GetWidth()/2 ..")")
end
local function spacing(p,S,buttons,tag,german)
    local clear=buttons["Clear list"]
    local box=clear[1]:GetParent()
    local function both(how)
        S.deleteDialog:Hide(); box:Hide(); S.scrim:Hide()
        S.rows[1].deleteButton:Click(); check(S.deleteDialog:IsShown(),tag..": the delete dialog opens "..how)
        apart(S.deleteDialog,buttons.Delete,tag.." Delete "..how)
        if not german then eq(buttons.Delete[1].points[1][2],56,tag.." Delete "..how..": Delete stays at its place") end
        for _,mode in ipairs({"pve","pvp"}) do
            p.GroupClear.Open(S.groups,mode); check(box:IsShown(),tag..": the clear dialog opens "..how)
            apart(box,clear,tag.." Clear "..mode.." "..how)
            if not german then eq(clear[1].points[1][2],56,tag.." Clear "..mode.." "..how..": Clear list stays at its place") end
        end
    end
    -- Only German has a Cancel wider than the asked 100 px.
    for name,pair in pairs(buttons) do
        local width=pair[2]:GetWidth()
        check(german and width>100 or not german and width==100,tag.." "..name..": the Cancel width ("..width..")")
    end
    both("as built")
    -- A failed delete keeps both buttons; a failed quick delete leaves Close alone in the middle.
    S.deleteDialog:Hide(); S.scrim:Hide()
    local delete,skip=p.manual.delete,p.db.skipDeleteConfirmation
    local cancel=buttons.Delete[2]
    p.manual.delete=function() return false,"Deleting is unavailable." end
    S.rows[1].deleteButton:Click(); buttons.Delete[1]:Click()
    check(S.deleteError:GetText()==p.L("Deleting is unavailable."),tag..": the failed delete is shown")
    apart(S.deleteDialog,buttons.Delete,tag.." Delete with its error")
    S.deleteDialog:Hide(); S.scrim:Hide()
    p.db.skipDeleteConfirmation=true
    S.rows[1].deleteButton:Click()
    p.db.skipDeleteConfirmation,p.manual.delete=skip,delete
    check(S.deleteDialog:IsShown() and cancel.label:GetText()==p.L("Close") and not buttons.Delete[1]:IsShown(),tag..": the error dialog offers Close only")
    check(#cancel.points==1 and cancel.points[1][2]==0,tag..": Close stands in the middle")
    check(cancel:GetWidth()>=cancel.label:GetUnboundedStringWidth()+32,tag..": Close fits its button")
    both("after the error state")
    check(cancel.label:GetText()==p.L("Cancel") and buttons.Delete[1]:IsShown(),tag..": Cancel and Delete are back")
    -- A width that changes after the build counts from the next time the dialog opens.
    for _,pair in pairs(buttons) do pair[1]:SetWidth(pair[1]:GetWidth()+21) end
    both("after a wider caption")
    for _,pair in pairs(buttons) do pair[2]:SetWidth(pair[2]:GetWidth()+13) end
    german=true
    both("after a wider Cancel")
end

-- The very first open already places them, from the PvE page (no mode) and from the PvP page: a new login each.
for look,saved in pairs({["WoW Forever"]={theme="forever"},WhoWho={}}) do
    for _,language in ipairs({"enUS","frFR","deDE"}) do
        for _,mode in ipairs({"pve","pvp"}) do
            local tag=look.." "..language.." first open "..mode
            local p,_,e,S=K.boot(1054,saved,nil,language)
            check(p.ForeverSkin.active()==(look=="WoW Forever") and e.WhowhoGroupClearDialog==nil,tag..": a new login, no dialog yet")
            p.GroupClear.Open(S.window,mode=="pvp" and mode or nil)
            local box=e.WhowhoGroupClearDialog
            check(box:IsShown(),tag..": the dialog opens")
            apart(box,{box.confirm,box.cancel},tag)
        end
    end
end

for _,width in ipairs({1284,1054,724}) do
    for _,language in ipairs({"enUS","frFR","deDE"}) do
        local p,s,S,themed=dialogs(width,{theme="forever"},language)
        check(p.ForeverSkin.active(),"the theme runs")
        local plain,ps,PS,plainPairs=dialogs(width,nil,language)
        check(not plain.ForeverSkin.active(),"and the other window has the WhoWho look")
        for name,pair in pairs(themed) do
            local b,cancel=pair[1],pair[2]
            local tag=width.." "..language.." "..name
            local home=place(b)
            local function state(kind,how)
                local at=tag.." "..how
                eq(b.skinArt.plate.atlas,"common-button-tertiary-"..kind,at..": the plate")
                check(b.skinArt.plate.shown and b.skinArt.plate.sliceMargins==nil,at..": shown, sliced by the art itself")
                for _,key in ipairs(redKeys) do check(not shown(b,key),at..": no red art, "..key) end
                check(b.flatFill.SetAlphaArgs[1]==0 and b.flatEdge[1].SetAlphaArgs[1]==0,at..": the WhoWho fill and edge are hidden")
                local ink=kind=="disabled" and grey or danger
                check(same(b.label.textColor,ink),at..": the text colour")
                check(same(b.icon.vertexColor,ink),at..": the trash icon has the text's colour")
                if ground[kind] then
                    local ratio=(lum(b.label.textColor)+.05)/(lum(ground[kind])+.05)
                    check(ratio>=4.5,at..": the text keeps 4.5:1 ("..string.format("%.2f",ratio)..")")
                end
                eq(place(b),home,at..": same size and place")
                check(cancel.skinArt.plate.atlas=="common-button-tertiary-normal" and same(cancel.label.textColor,gold),at..": Cancel keeps its plate and gold text")
            end
            state("normal","at rest")
            s:fire(b,"OnEnter"); state("hover","hovered")
            s:fire(b,"OnMouseDown","LeftButton"); state("pressed","pressed")
            s:fire(b,"OnMouseUp","LeftButton"); state("hover","released")
            s:fire(b,"OnLeave"); state("normal","left")
            s:fire(b,"OnEnter"); p.SetEnabled(b,false); state("disabled","disabled under the mouse")
            s:fire(b,"OnEnter"); state("disabled","hovered while disabled")
            p.SetEnabled(b,true); state("normal","enabled again")
            if name=="Delete" then
                -- A write that fails: the dialog stays with its error and Delete stays off until it is opened again.
                local delete,writes=p.manual.delete,0
                p.manual.delete=function() writes=writes+1; state("disabled","during the write"); return false,"Deleting is unavailable." end
                s:fire(b,"OnEnter"); s:fire(b,"OnMouseDown","LeftButton"); state("pressed","pressed to delete")
                b:Click()
                check(writes==1 and S.deleteDialog:IsShown() and S.deleteError:GetText()==p.L("Deleting is unavailable."),tag..": the failed write is tried once and shown")
                state("disabled","with the error shown")
                s:fire(b,"OnMouseUp","LeftButton"); state("disabled","after the late mouse up")
                b:Click(); check(writes==1,tag..": a second click writes nothing")
                cancel:Click(); check(not S.deleteDialog:IsShown(),tag..": Cancel closes it")
                state("disabled","closed")
                S.rows[1].deleteButton:Click()
                check(S.deleteDialog:IsShown() and S.deleteError:GetText()=="" and b:IsEnabled(),tag..": it opens again without the error")
                state("normal","opened again")
                p.manual.delete=delete
            end
            -- The WhoWho look: the danger fill with the normal text, as before.
            local old,C=plainPairs[name][1],plain.colors
            local function flat(fill,how)
                check(old.skinArt==nil and same(old.flatFill.vertexColor,fill) and same(old.label.textColor,C.text) and same(old.icon.vertexColor,C.text),tag.." WhoWho look "..how)
            end
            flat(C.danger,"at rest")
            ps:fire(old,"OnEnter"); flat(C.dangerHover,"hovered")
            ps:fire(old,"OnMouseDown","LeftButton"); flat(C.dangerPressed,"pressed")
            ps:fire(old,"OnLeave"); flat(C.danger,"left")
            eq(home,place(old),tag..": same size and place in both looks")
        end
        spacing(p,S,themed,width.." "..language.." WoW Forever",language=="deDE")
        spacing(plain,PS,plainPairs,width.." "..language.." WhoWho",language=="deDE")
        -- Save and Add keep the red art and the gold text.
        S.deleteDialog:Hide(); S.scrim:Hide()
        S.addButton:Click()
        for name,b in pairs({Add=assert(S.addButton),Save=assert(S.editor.controls.formSave)}) do
            local tag=width.." "..language.." "..name
            p.SetEnabled(b,true)
            for _,key in ipairs({"redLeft","redCenter","redRight"}) do check(shown(b,key),tag..": "..key) end
            check(not shown(b,"plate"),tag..": no dark plate")
            check(same(b.label.textColor,gold),tag..": gold text")
        end
        S.editor.Hide()
        -- Delete still deletes.
        local before=#S.filtered
        S.rows[1].deleteButton:Click(); S.deleteConfirm:Click()
        check(not S.deleteDialog:IsShown() and #S.filtered==before-1,width.." "..language..": a click on Delete deletes the entry")
    end
end
print(("RESULT skin danger %d passed"):format(count))
