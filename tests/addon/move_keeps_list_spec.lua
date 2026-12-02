-- Moving an entry between Friends and the Blacklist keeps the current list and selects its neighbour. Simulated.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; if not value then print("FAIL "..label); os.exit(1) end end

local function setup(config)
    local p,s,e=H.fresh(root,nil,nil,config or {region=3,time=100})
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    return p,p.Shell,p.manual,e
end
local function names(S) local out={}; for i,r in ipairs(S.filtered) do out[i]=r.fullName end; return table.concat(out,",") end
local function pick(S,name) for _,r in ipairs(S.filtered) do if r.fullName==name then S.Select(r); return end end; error("no "..name) end
local function sectionHas(A,membership,name) for _,r in ipairs(A.records) do if r.membership==membership and r.fullName==name then return true end end end
-- Move the selected Friend through the Blacklist editor.
local function moveFriend(S)
    local form=S.editor.controls
    S.moveButton:Click(); form.reasonOptions.other:Click(); form.formSave:Click()
end

do -- Blacklist to Friends: middle entry selects the next one
    local p,S,A=setup()
    for _,n in ipairs({"Aaa Test","Bbb Test","Ccc Test"}) do assert(A.save(nil,"blacklist",n,"",nil,{"other"})) end
    S.nav.blacklist:Click(); S.Refresh(); pick(S,"Bbb Test")
    S.moveButton:Click()
    check(S.section=="blacklist" and sectionHas(A,"friend","Bbb Test"),"moved to Friends, still on the Blacklist")
    check(names(S)=="Aaa Test,Ccc Test" and S.selected.fullName=="Ccc Test" and S.selectedId==S.selected.id,"the next entry is selected, got "..names(S))
    check(S.count:GetText()=="2 entries","the count drops, got "..tostring(S.count:GetText()))
    check(not S.savedOutside and not S.revealSaved,"no saved-outside reveal")
    S.nav.friend:Click()
    check(S.count:GetText()=="1 friend" and names(S)=="Bbb Test","the Friends list holds it, got "..tostring(S.count:GetText()))
end

do -- last row selects the previous one; the final entry leaves an empty list
    local p,S,A=setup()
    for _,n in ipairs({"Aaa Test","Bbb Test"}) do assert(A.save(nil,"blacklist",n,"",nil,{"other"})) end
    S.nav.blacklist:Click(); S.Refresh(); pick(S,"Bbb Test")
    S.moveButton:Click()
    check(S.selected.fullName=="Aaa Test" and names(S)=="Aaa Test","the previous entry is selected after the last row")
    S.moveButton:Click()
    check(S.section=="blacklist" and #S.filtered==0 and S.selected==nil and S.selectedId==nil,"an emptied list selects nothing")
    check(not S.detail.name:IsShown() or S.detail.name:GetText()=="","the detail pane is cleared")
    check(S.count:GetText()=="0 entries","the empty count, got "..tostring(S.count:GetText()))
end

do -- Friends to Blacklist from a filtered list: neighbour in the visible order
    local p,S,A=setup()
    for _,n in ipairs({"Ann Kozo","Ben Kozo","Cy Kozo","Dan Other"}) do assert(A.save(nil,"friend",n,"",nil)) end
    S.nav.friend:Click(); S.searchBox:SetText("Kozo"); S.Refresh()
    check(names(S)=="Ann Kozo,Ben Kozo,Cy Kozo","the search narrows the list, got "..names(S))
    pick(S,"Ben Kozo"); moveFriend(S)
    check(S.section=="friend" and sectionHas(A,"blacklist","Ben Kozo"),"moved to the Blacklist, still on Friends")
    check(names(S)=="Ann Kozo,Cy Kozo" and S.selected.fullName=="Cy Kozo","the next visible entry is selected, not a hidden one, got "..names(S))
    check(S.count:GetText():find("2 of 3",1,true),"the filtered count updates, got "..tostring(S.count:GetText()))
    pick(S,"Cy Kozo"); moveFriend(S)
    check(S.selected.fullName=="Ann Kozo","the previous visible entry follows the last row")
    S.nav.blacklist:Click()
    check(sectionHas(A,"blacklist","Cy Kozo") and S.section=="blacklist","the Blacklist page still opens")
end

do -- a failed move changes nothing
    local config={region=3,time=100}
    local p,S,A=setup(config)
    for _,n in ipairs({"Aaa Test","Bbb Test"}) do assert(A.save(nil,"blacklist",n,"",nil,{"other"})) end
    S.nav.blacklist:Click(); S.Refresh(); pick(S,"Aaa Test")
    local before=S.count:GetText()
    config.region=4; S.moveButton:Click(); config.region=3
    check(S.section=="blacklist" and S.selected.fullName=="Aaa Test" and names(S)=="Aaa Test,Bbb Test" and S.count:GetText()==before,"a refused move keeps selection, list and count")
    check(sectionHas(A,"blacklist","Aaa Test"),"the entry did not move")
end

do -- compact layout: the detail closes and the list shows the neighbour
    local p,s,e=H.fresh(root,nil,{484,800},{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    local S,A=p.Shell,p.manual
    for _,n in ipairs({"Aaa Test","Bbb Test","Ccc Test"}) do assert(A.save(nil,"blacklist",n,"",nil,{"other"})) end
    S.nav.blacklist:Click(); S.Refresh(); pick(S,"Bbb Test")
    S.compactDetail=true; S.Refresh()
    check(S.details:IsShown() and not S.list:IsShown(),"compact detail is open before the move")
    S.moveButton:Click()
    check(S.compactDetail==false and S.list:IsShown() and not S.details:IsShown(),"the list shows again after the move")
    check(S.selected.fullName=="Ccc Test","the neighbour is selected in compact layout")
end

do -- a revealed-outside entry: flags clear and the first row is selected
    local p,S,A=setup()
    for _,n in ipairs({"Aaa Test","Bbb Test"}) do assert(A.save(nil,"blacklist",n,"",nil,{"other"})) end
    S.nav.blacklist:Click(); S.searchBox:SetText("Aaa"); S.Refresh()
    local outside
    for _,r in ipairs(A.records) do if r.fullName=="Bbb Test" then outside=r end end
    S.revealSaved=true; S.savedOutside=true; S.Select(outside)
    check(S.selected.fullName=="Bbb Test" and names(S)=="Aaa Test","Bbb Test is shown outside the results, got "..names(S))
    S.moveButton:Click()
    check(not S.revealSaved and not S.savedOutside and not S.compactDetail,"the reveal flags are cleared")
    check(S.selected and S.selected.fullName=="Aaa Test","the first listed row is selected, not nothing")
end

do -- footer feedback names the destination, in both languages
    local p,S,A=setup()
    assert(A.save(nil,"blacklist","Aaa Test","",nil,{"other"})); assert(A.save(nil,"friend","Ben Kozo","",nil))
    S.nav.blacklist:Click(); S.Refresh(); pick(S,"Aaa Test"); S.moveButton:Click()
    check(S.footer:GetText()=="Moved to Friends.","blacklist move footer, got "..tostring(S.footer:GetText()))
    S.nav.friend:Click(); S.Refresh(); pick(S,"Ben Kozo"); moveFriend(S)
    check(S.footer:GetText()=="Moved to Blacklist.","friend move footer, got "..tostring(S.footer:GetText()))
    S.ResetFooter()
    check(S.footer:GetText()~="Moved to Blacklist.","ResetFooter clears the notice")
    local p2,s2,e2=H.fresh(root,nil,nil,{region=3,time=100})
    e2.GetLocale=function() return "frFR" end
    s2:event("ADDON_LOADED","WhoWho"); p2.Toggle()
    local S2,A2=p2.Shell,p2.manual
    assert(A2.save(nil,"blacklist","Aaa Test","",nil,{"other"}))
    S2.nav.blacklist:Click(); S2.Refresh(); pick(S2,"Aaa Test"); S2.moveButton:Click()
    check(S2.footer:GetText()=="Déplacé dans les amis.","French friends notice, got "..tostring(S2.footer:GetText()))
    assert(A2.save(nil,"friend","Ben Kozo","",nil))
    S2.nav.friend:Click(); S2.Refresh(); pick(S2,"Ben Kozo"); moveFriend(S2)
    check(S2.footer:GetText()=="Déplacé dans la liste noire.","French blacklist notice, got "..tostring(S2.footer:GetText()))
end

print("RESULT move-keeps-list "..count.." passed; simulated, no client capability established")
