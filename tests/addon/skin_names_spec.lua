-- WoW Forever look, names in Russian and Greek letters: the client's font while its letters are surely there, Noto Sans otherwise. Simulated fonts.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/skin_support.lua")(root,H)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local CLIENT="SIMULATED_NATIVE_FONT"

-- The wanted rule, decoded scalar by scalar (the addon works on bytes).
local function covered(text,locale)
    if not utf8.len(text) then return false end
    for _,c in utf8.codes(text) do
        local ok=c<=0x7F or (c>=0xA0 and c<=0xFF) or c==0x152 or c==0x153 or c==0x178 or (c>=0x2000 and c<=0x203F)
        if locale=="ruRU" and c>=0x400 and c<=0x4FF then ok=true end
        if not ok then return false end
    end
    return true
end
-- Every label has the font its text needs (Noto Sans Regular, never SemiBold); every edit box has Noto Sans Regular. koKR and zhCN keep the client's font.
local function visible(node)
    while node do
        if node.shown==false then return false end
        if node.SetAlphaArgs and node.SetAlphaArgs[1]==0 then return false end
        node=node.parent
    end
    return true
end
local seen
local function audit(world,s,locale,tag)
    local own=locale~="koKR" and locale~="zhCN"
    for _,node in ipairs(s.nodes) do
        local file=node.fontStyle and tostring(node.fontStyle[1])
        if file and node.parent~=world.fontPreload then
            check(not file:find("Gelasio",1,true) and not file:find("SemiBold",1,true),tag..": Gelasio on a label ("..tostring(node.text)..")")
            if node.kind=="EditBox" then
                check(file:find("NotoSans-Regular",1,true)==nil==(not own) and (own or file==CLIENT),tag..": an edit box has "..(own and "Noto Sans Regular" or "the client's font"))
                seen.box=seen.box+1
            elseif node.kind=="FontString" and node.text and node.text~="" and visible(node) then
                local needs=own and not covered(node.text,locale)
                check((file:find("NotoSans",1,true)~=nil)==needs and (needs or file==CLIENT),tag..": wrong font for ("..node.text..") "..file)
                if needs then seen.noto=seen.noto+1 elseif node.text:find("[\128-\255]") then seen.accent=seen.accent+1 end
            end
        end
    end
end

local names={"Тралл Вождь","Αχιλλέας Πηλείδης","Тралл Firelord","Łukasz Żuraw","Éléonore Œuvrière"}
local function world(locale)
    local w,s,e,S=K.boot(1284,{theme="forever"},nil,locale)
    for _,name in ipairs(names) do assert(w.manual.save(nil,"friend",name,"Заметка Тралла")) end
    assert(w.manual.save(nil,"blacklist","Гаррош Крик","Заметка Ηλίθιος",nil,{"other"}))
    assert(w.manual.save(nil,"blacklist","Έκτορας Πριαμίδης","note",nil,{"other"}))
    return w,s,e,S
end
local function typed(box,text)
    box:SetFocus(); box:SetText(text)
    if box.scripts.OnTextChanged then box.scripts.OnTextChanged(box,true) end
end

local function scenes(locale)
    seen={noto=0,accent=0,box=0}
    local w,s,e,S=world(locale)
    local function step(what) audit(w,s,locale,locale.." "..what) end
    for _,section in ipairs({"friend","blacklist"}) do
        S.SetSection(section); step(section)
        for i=1,#S.rows do
            if S.rows[i]:IsShown() then S.rows[i]:Click(); step(section.." detail "..i) end
        end
        S.rows[1]:Click(); S.editButton:Click(); step(section.." editor"); S.editor.Hide()
        if S.rows[1].deleteButton then S.rows[1].deleteButton:Click(); step(section.." delete"); S.deleteDialog:Hide() end
        S.addButton:Click(); step(section.." add"); S.editor.Hide()
    end
    -- A reused row: Russian names, then French ones, then back; no label keeps the wrong font.
    S.SetSection("friend")
    local box=S.searchBox
    typed(box,"Тралл"); step("search Cyrillic")
    typed(box,"Éléonore"); step("search French")
    typed(box,"Αχιλλέας"); step("search Greek")
    typed(box,"Тралл"); step("search Cyrillic again")
    typed(box,""); box:ClearFocus(); step("search cleared")
    S.copyBox:SetText("Тралл Вождь"); S.copyDialog:Show(); step("copy dialog"); S.copyDialog:Hide()
    -- The alert: live, the samples and the "+N" line.
    w.BlacklistBanner.showLive("Тралл Вождь","Спам",nil,nil); step("live alert")
    w.BlacklistBanner.hideLive()
    w.BlacklistBanner.showLive("Łukasz Żuraw","Spam",nil,nil); step("live alert Latin"); w.BlacklistBanner.hideLive()
    w.BlacklistBanner.toggleTest(); step("test alert"); w.BlacklistBanner.hideTest()
    local sample=w.BlacklistBanner.createPreview(S.window,"Αχιλλέας Πηλείδης","Griefing",3)
    sample:Show(); step("sample with a count")
    S.SetSection("settings")
    for _,tab in ipairs({"alerts","friends"}) do S.settingsTabs[tab]:Click(); step("settings "..tab) end
    S.SetSection("encounters")
    for _,view in ipairs({"group","pvp","blacklist"}) do S.SetEncountersView(view); step("encounters "..view) end
    return w,s,e,S
end

-- The Encounters list and its detail, with encounters saved for such names.
local E=dofile(root.."/tests/addon/encounter_support.lua")(root)
local function encounters(locale)
    seen={noto=0,accent=0,box=0}
    for _,name in ipairs(names) do
        local c=E.world({name},{100},nil,nil,{theme="forever",newLookNoticeSeen=true},function(env)
            K.install(env); env.GetLocale=function() return locale end
        end)
        c.open(); c.pane:Refresh()
        audit(c.p,c.s,locale,locale.." encounters "..name)
        local row=c.rows()[1]
        check(row,locale..": "..name.." has an encounter row")
        assert(c.pane:Refresh(row.entry.row.id)); audit(c.p,c.s,locale,locale.." encounter detail "..name)
    end
end
encounters("enUS"); check(seen.noto>2 and seen.accent>2,"the Encounters list met both kinds of name ("..seen.noto..","..seen.accent..")")
encounters("ruRU"); encounters("koKR")

-- Both group views: bands, members, details and search.
local G=dofile(root.."/tests/addon/group_pane_support.lua")(root)
local function groups(locale)
    seen={noto=0,accent=0,box=0}
    local c=G.world(nil,{theme="forever",newLookNoticeSeen=true},function(env)
        K.install(env); env.GetLocale=function() return locale end
    end)
    local m=G.member
    local list={}
    for i,name in ipairs(names) do list[i]=m(name,i,i%2==0 and "WARLOCK" or "PALADIN") end
    c.group{kind="party",place="Оргриммар",ago=600,played={{id=36,name="Ρωσία"}},members=list}
    local at=c.now-300
    local id=assert(c.store.pvp.begin(3,{kind="arena",place="Nagrand Arena"},at))
    for i,name in ipairs(names) do assert(c.store.pvp.member(3,id,{guid=G.guid(30+i),name=name,class="MAGE"},at)) end
    assert(c.store.pvp["end"](3,id,at))
    c.show(1280)
    local S=c.p.Shell
    for _,view in ipairs({"group","pvp"}) do
        S.SetEncountersView(view)
        c.pane=({group=S.groups,pvp=S.pvpGroups})[view]
        audit(c.p,c.s,locale,locale.." "..view)
        local pressed=0
        for _,slot in ipairs(c.slots()) do
            if slot.entry.member then c.press(slot); pressed=pressed+1; audit(c.p,c.s,locale,locale.." "..view.." detail "..slot.name:GetText()) end
        end
        check(pressed>=1,locale..": "..view.." has member rows")
        local box=G.find(c.pane,function(f) return f.kind=="EditBox" end)
        typed(box,"Тралл"); audit(c.p,c.s,locale,locale.." "..view.." search"); typed(box,""); box:ClearFocus()
        audit(c.p,c.s,locale,locale.." "..view.." search cleared")
    end
end
groups("enUS"); check(seen.noto>2 and seen.accent>2,"the group views met both kinds of name ("..seen.noto..","..seen.accent..")")
groups("ruRU"); groups("zhCN")

local w,s,e,S=scenes("enUS")
check(seen.noto>10 and seen.accent>3 and seen.box>=3,"the tour met names of both kinds and the edit boxes ("..seen.noto..","..seen.accent..","..seen.box..")")
scenes("frFR")
check(seen.noto>10 and seen.accent>3,"frFR: the same")
-- Russian client: Cyrillic is the client's, Greek still Noto.
scenes("ruRU")
check(seen.noto>2 and seen.accent>10,"ruRU: Greek takes Noto, Cyrillic the client's font ("..seen.noto..","..seen.accent..")")
-- Korean and Chinese clients: the client's font for everything.
for _,locale in ipairs({"koKR","zhCN"}) do
    scenes(locale)
    check(seen.noto==0 and seen.box>=3,locale..": nothing takes Noto Sans")
end

-- The rule at its edges, on one label in the theme.
do
    local w2,s2,e2,S2=world("enUS")
    local box=w2.Label(S2.window,"","body")
    local function font(text) box:SetText(text); return (box:GetFont()) end
    local NOTO=w2.media.."NotoSans-Regular.ttf"
    for _,case in ipairs({
        {"a\195\191",false,"U+00FF"},{"a\196\128",true,"U+0100"},{"Œœ",false,"Œ œ"},{"Ÿ",false,"Ÿ"},{"a\197\160",true,"U+0160"},
        {"a\208\128",true,"U+0400"},{"a\211\191",true,"U+04FF"},{"a\206\134",true,"U+0386"},
        {"a\226\128\191",false,"U+203F"},{"a\226\129\128",true,"U+2040"},{"a\194\159",true,"U+009F"},{"a\194\160",false,"U+00A0"},
        {"Bad\255",true,"invalid byte"},{"Bad\128",true,"stray continuation byte"},{"\194a\160",true,"a lead byte and a continuation apart"},
        {"a\226\128",true,"a cut sequence"},
    }) do
        check((font(case[1])==NOTO)==case[2],"edge "..case[3])
    end
    check(font("Тралл")==NOTO and font("Thrall")==CLIENT,"Cyrillic to Noto and back to the client's font")
    font("Тралл"); check(font("")==NOTO,"cleared text keeps the Noto font")
    font("Thrall"); check(font("")==CLIENT,"cleared text keeps the client's font")
    -- A later size starts from the client's font, not the Noto the label has now.
    box:SetText("Тралл"); w2.FontSize(box,20,"semi"); check(select(1,box:GetFont())==NOTO and select(2,box:GetFont())==20,"a new size and weight on Noto text: Regular, the new size")
    box:SetText("Thrall"); check(box:GetFont()==CLIENT,"and back to the client's font, at the new size")
    w2.FontSize(box,14); check(box:GetFont()==CLIENT,"a size change on Latin text starts from the client's font")
    -- One redraw per swap, no loop.
    local calls={}
    local raw=box.SetText
    box.SetText=function(self,t,...) calls[#calls+1]=t; return raw(self,t,...) end
    box:SetText("Тралл"); check(table.concat(calls,"|")=="Тралл||Тралл","one swap: the text, one clear, one re-set")
    -- Typing: the edit box's font is Noto and stays so.
    local field=w2.Field(S2.window,200,30)
    check(field:GetFont()==NOTO,"an edit box starts on Noto Sans Regular")
    field:SetText("Тралл"); check(field:GetFont()==NOTO,"and keeps it with Cyrillic text")
end

-- Russian client: the Cyrillic block U+0400..U+04FF is the client's, its neighbours are not.
do
    local w4,s4,e4,S4=world("ruRU")
    local box=w4.Label(S4.window,"","body")
    for _,case in ipairs({{"a\208\128",false,"U+0400"},{"a\211\191",false,"U+04FF"},{"a\212\128",true,"U+0500"},{"a\207\191",true,"U+03FF"},{"a\206\134",true,"Greek U+0386"}}) do
        box:SetText(case[1])
        check((box:GetFont()==w4.media.."NotoSans-Regular.ttf")==case[2],"ruRU edge "..case[3])
    end
end

-- A long Russian name takes the same box as a Latin one.
do
    local w3,s3,e3,S3=K.boot(724,{theme="forever"})
    local latin,russian=string.rep("Abcdef",6).." Zyxwvu",string.rep("Тралл",6).." Вождь"
    assert(w3.manual.save(nil,"friend",latin,"n")); assert(w3.manual.save(nil,"friend",russian,"n"))
    S3.SetSection("friend"); S3.Refresh()
    local a,b
    for _,r in ipairs(S3.rows) do
        if r:IsShown() and r.name:GetText()==latin then a=r.name elseif r:IsShown() and r.name:GetText()==russian then b=r.name end
    end
    check(a and b,"both long names have a row")
    check(a:GetWidth()==b:GetWidth() and a:GetHeight()==b:GetHeight(),"the same box for both names")
    check(a.wordWrap==b.wordWrap and #a.points==#b.points,"cut the same way")
end

print(("RESULT skin names %d passed"):format(count))
