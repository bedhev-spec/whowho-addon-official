-- Simulated through the real window; the guild backend is a local fixture, not a client read.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; assert(value,label) end

local function fresh(viewport,locale)
    local p,s,e=H.fresh(root,nil,viewport,{region=3,time=100})
    if locale then e.GetLocale=function() return locale end end
    s:event("ADDON_LOADED","WhoWho")
    local state={token="guild-a",status="ready",scope="read:guild-a",entries={}}
    p.GuildBlacklist={
        canShareNote=function() return true end,
        context=function() return state.token,state.status,state.scope end,
        list=function() return state.entries end,
        peerCount=function() end,
        requestSync=function() end,
        add=function() return state.result or "shared" end,
        share=function() return state.result or "shared" end,
    }
    p.Toggle()
    return p,s,p.Shell,state
end
local function addRecord(p,section,name)
    check(p.manual.save(nil,section,name,"",nil,section=="blacklist" and {"other"} or nil),"saved "..name)
    p.Shell.Refresh()
end
local function addFriends(p,from,to) for i=from,to do addRecord(p,"friend","Friend"..string.char(64+i).." Kin") end end
local function addBlacklist(p,from,to) for i=from,to do addRecord(p,"blacklist","Villain"..string.char(64+i).." Kin") end end
local function setGuild(state,n)
    state.entries={}
    for i=1,n do state.entries[i]={name="Guilty"..string.char(64+i).." Kin",reasonIds={"other"}} end
end
local function search(S,text) S.searchBox:SetText(text); S.Refresh() end

-- Count text: friend and entry wording, "N of M" only while narrowed, overflow range, in English then French.
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local p,s,S,state=fresh({1284,800},locale)
    local function expect(format,...)
        local want=p.L(format,...)
        check(S.count:GetText()==want,locale.." count "..S.count:GetText().." ~= "..want)
    end
    expect(locale=="frFR" and "%d friend" or "%d friends",0)
    addFriends(p,1,1); addBlacklist(p,1,2); S.nav.friend:Click()
    expect("%d friend",1)
    addFriends(p,2,7); S.Refresh()
    -- Friends overflow keeps the friend wording while the wide count has no compact range.
    check(#S.filtered==7 and S.visibleRows<7,"fixture has more friends than rows")
    expect("%d friends",7)
    search(S,"FriendA")
    expect("%d of %d friends",1,7)
    -- French agrees on neither number: the narrowed form reads the same whatever the first number is.
    if locale=="frFR" then check(S.count:GetText()=="1 sur 7 amis","French narrowed friends: "..S.count:GetText()) end
    search(S,"FriendB")
    expect("%d of %d friends",1,7)
    search(S,"Villain")
    expect("%d of %d friends",0,7)
    search(S,"")
    expect("%d friends",7)
    check(S.emptyLabel:IsShown()==false,"friends list is not empty")

    S.nav.blacklist:Click(); S.Refresh()
    expect("%d entries",2)
    search(S,"VillainA"); expect("%d of %d entries",1,2)
    if locale=="frFR" then check(S.count:GetText()=="1 sur 2 entrées","French narrowed entries: "..S.count:GetText()) end
    search(S,"")
    -- The wide blacklist count stays plain beyond the row count.
    addBlacklist(p,3,12); S.Refresh()
    check(#S.filtered==12 and S.visibleRows<12,"fixture has more blacklist entries than rows")
    expect("%d entries",12)
    check(s.forbiddenCalls==0,"wide counts perform no forbidden actions")
end

-- Compact count: a blacklist whose list is too narrow for the title keeps the total; the range lives in the pager.
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local p,s,S=fresh({1000,800},locale)
    check(S.layoutMode=="intermediate" and S.navFrame:GetWidth()==p.LayoutMetrics.compactNavWidth,"intermediate layout narrows the list")
    S.nav.blacklist:Click()
    local function expect(format,...)
        check(S.count:GetText()==p.L(format,...),"compact count "..S.count:GetText())
    end
    expect(locale=="frFR" and "%d entry" or "%d entries",0)
    addBlacklist(p,1,1); S.Refresh(); expect("%d entry",1)
    addBlacklist(p,2,3); S.Refresh(); expect("%d entries",3)
    local rows=S.visibleRows
    addBlacklist(p,4,rows); S.Refresh()
    check(#S.filtered==rows,"fixture fills every row")
    expect("%d entries",rows)
    -- The title never turns into a range, fitting or not; the pager carries it.
    addBlacklist(p,rows+1,rows+1); S.Refresh()
    expect("%d entries",rows+1)
    check(S.pager.label:GetText()==p.L("%d of %d",1,2),"the pager shows the page: "..S.pager.label:GetText())
    addBlacklist(p,rows+2,rows+8); S.Refresh()
    expect("%d entries",rows+8)
    local total=rows+8
    local pages=math.ceil(total/rows)
    local function range(page)
        expect("%d entries",total)
        check(S.pager.label:GetText()==p.L("%d of %d",page,pages),"pager page "..S.pager.label:GetText())
    end
    S.offset=2; S.Refresh(); range(1)
    S.offset=total; S.Refresh(); range(pages)
    addFriends(p,1,7); S.nav.friend:Click(); S.Refresh()
    check(S.visibleRows<7,"friends overflow the rows")
    check(S.count:GetText()==p.L("%d friends",7),"friends keep the friend wording in the intermediate layout")
    check(s.forbiddenCalls==0,"compact counts perform no forbidden actions")
end

-- Count fit: the plain text's real width decides, not a fixed reserve.
for _,language in ipairs({"frFR","deDE"}) do
    local p,s,S=fresh({1272,800},language)
    S.nav.blacklist:Click()
    addBlacklist(p,1,12); S.Refresh()
    local room=S.list:GetWidth()-200-S.pageTitle:GetWidth()
    check(#S.filtered==12 and S.visibleRows<12,"fixture has more entries than rows")
    check(language~="frFR" or room<144,"reserve of the old rule would not fit: "..room)
    check(S.count:GetText()==p.L("%d entries",12),language.." count stays in the header: "..S.count:GetText())
    check(S.count:GetStringWidth()+16<=room,"count fits beside the title")
    search(S,"VillainA"); check(S.count:GetText()==p.L("%d of %d entries",1,12),"narrowed French form fits: "..S.count:GetText())
    -- Real text wider than the room falls back to the range.
    local old=S.count.GetStringWidth
    S.count.GetStringWidth=function() return room end
    search(S,""); check(S.count:GetText()==p.L("%d entries",12),"unfit text keeps the total: "..S.count:GetText())
    check(S.count:GetPoint()=="BOTTOMLEFT","unfit count sits bottom left")
    -- The width follows the text: the range is as wide as the room, the plain form is short. Only a
    -- measure of the plain form (not the shown range, the range or guild primer) puts the count back.
    S.count.GetStringWidth=function(self) return self:GetText():find("–",1,true) and room or 10 end
    S.Refresh()
    check(S.count:GetText()==p.L("%d entries",12),"plain form is measured, not the previous text: "..S.count:GetText())
    local point,rel=S.count:GetPoint()
    check(point=="LEFT" and rel==S.pageTitle,"fitting count returns beside the title")
    S.count.GetStringWidth=old
    check(s.forbiddenCalls==0,"count fit performs no forbidden actions")
end
-- Guild: the title keeps the total at a 3-digit offset; the pager shows the range.
for _,language in ipairs({"frFR","deDE"}) do
    local p,s,S,state=fresh({1280,800},language)
    S.nav.guildBlacklist:Click()
    for i=1,400 do state.entries[i]={name="Guilty"..string.char(65+i%26,97+i%7).." Kin"..string.char(65+i%25),reasonIds={"other"}} end
    S.Refresh()
    S.offset=300; S.Refresh()
    local room=S.list:GetWidth()-200-S.pageTitle:GetWidth()
    local old=S.count.GetStringWidth
    S.count.GetStringWidth=function() return room end
    S.Refresh()
    check(S.count:GetText()==p.L("%d entries",400),"guild title keeps the total at a 3-digit offset: "..S.count:GetText())
    check(S.pager.label:GetText()==p.L("%d of %d",math.floor(300/S.visibleRows)+1,math.ceil(400/S.visibleRows)),"guild pager page at a 3-digit offset: "..S.pager.label:GetText())
    check(S.count:GetPoint()=="BOTTOMLEFT","a count wider than the room goes bottom left")
    S.count.GetStringWidth=function() return 10 end
    S.Refresh()
    check(S.count:GetPoint()=="LEFT","a count that fits stays beside the title")
    S.count.GetStringWidth=old
end
-- The count is compact below 490 px whatever the text width.
do
    local p,s,S=fresh({1280,800},"enUS")
    local height=S.list:GetHeight()
    S.list:SetSize(489,height); local _,narrow=S.ArrangeRoster(0)
    S.list:SetSize(490,height); local _,wide=S.ArrangeRoster(0)
    check(narrow==true and wide==false,"compact count switches at 490")
end
do
    local p,s,S=fresh({1280,800},"enUS")
    S.nav.blacklist:Click()
    addBlacklist(p,1,12); S.Refresh()
    check(S.count:GetText()==p.L("%d entries",12),"English count stays in the header: "..S.count:GetText())
    S.nav.friend:Click(); addFriends(p,1,7); S.Refresh()
    check(S.count:GetText()==p.L("%d friends",7),"friends count unaffected")
end

-- A favorite takes one row, so the pager range ends one row earlier.
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local p,s,S=fresh({500,800},locale)
    for i=1,14 do addRecord(p,"friend","Friend"..string.char(64+i).." Kin") end
    S.nav.friend:Click(); S.Refresh()
    local rows=S.visibleRows
    check(rows>2 and rows<14,"fixture overflows the rows")
    check(S.count:GetText()==p.L("%d friends",14) and S.pager.label:GetText()==p.L("%d of %d",1,math.ceil(14/rows)),
        locale.." compact friends total and page without favorites: "..S.count:GetText().." "..S.pager.label:GetText())
    check(p.manual.setFavorite(p.manual.records[1],true),"favorite saved")
    S.Refresh()
    check(S.visibleRows==rows,"favorite keeps the raw row count")
    check(S.count:GetText()==p.L("%d friends",14) and S.pager.label:GetText()==p.L("%d of %d",1,math.ceil(14/(rows-1))),
        locale.." compact friends total and page with a favorite: "..S.count:GetText().." "..S.pager.label:GetText())
    check(s.forbiddenCalls==0,"favorite range performs no forbidden actions")
end

-- Favorites take one row: binding, scroll limit and the Other friends band use the reduced row count.
do
    local p,s,S=fresh({500,800})
    for i=1,14 do addRecord(p,"friend","Friend"..string.char(64+i).." Kin") end
    S.nav.friend:Click(); S.Refresh()
    local rows=S.visibleRows
    check(rows>=3 and rows<14 and #S.rows>=rows,"fixture overflows the rows")
    check(p.manual.setFavorite(p.manual.records[1],true),"first favorite saved")
    S.Refresh()
    for i=1,rows-1 do check(S.rows[i].record==S.filtered[i],"row "..i.." is bound") end
    check(S.rows[rows].record==nil,"the row a favorite displaces stays unbound")
    -- Scrolled past the only favorite, row 1 holds a non-favorite and takes no Other friends band.
    S.offset=1; S.Refresh()
    check(S.offset==1 and not S.filtered[2].favorite and not S.otherFriendsBand:IsShown(),
        "no Other friends band over the first row")
    -- The scroll limit leaves room for the favorite heading row.
    S.offset=14; S.Refresh()
    check(S.offset==14-(rows-1),"offset clamps to the reduced row count: "..S.offset)
    check(S.count:GetText()==p.L("%d friends",14) and S.pager.label:GetText()==p.L("%d of %d",math.ceil(14/S.pageSize),math.ceil(14/S.pageSize)),"last page: "..S.pager.label:GetText())
    check(S.rows[rows-1].record==S.filtered[14] and S.rows[rows].record==nil,"last friend is on the last bound row")
    -- With rows-1 favorites the first non-favorite sits on the unbound row, so no Other friends band.
    S.offset=0
    for i=2,rows-1 do check(p.manual.setFavorite(p.manual.records[i],true),"favorite "..i.." saved") end
    S.Refresh()
    check(S.offset==0 and S.rows[rows].record==nil,"fixture starts at the top")
    check(not S.otherFriendsBand:IsShown(),"no Other friends band beside an unbound row")
    -- One favorite fewer puts the boundary on a bound row, and the heading appears there.
    check(p.manual.setFavorite(p.manual.records[rows-1],false),"favorite removed")
    S.Refresh()
    check(S.otherFriendsBand:IsShown(),"Other friends band beside a bound row")
    check(s.forbiddenCalls==0,"favorite rows perform no forbidden actions")
end

-- Guild count: the total, never a friend wording; the range is in the pager.
do
    local p,s,S,state=fresh({1280,800})
    S.nav.guildBlacklist:Click()
    local function expect(format,...)
        check(S.count:GetText()==p.L(format,...),"guild count "..S.count:GetText())
    end
    expect("%d entries",0)
    setGuild(state,1); S.Refresh(); expect("%d entry",1)
    setGuild(state,2); S.Refresh(); expect("%d entries",2)
    local rows=S.visibleRows
    setGuild(state,rows); S.Refresh(); expect("%d entries",rows)
    local function range(page,total)
        check(S.pager.label:GetText()==p.L("%d of %d",page,math.ceil(total/rows)),"guild pager "..S.pager.label:GetText())
    end
    setGuild(state,rows+1); S.Refresh(); expect("%d entries",rows+1); range(1,rows+1)
    setGuild(state,rows+6); S.Refresh()
    expect("%d entries",rows+6); range(1,rows+6)
    S.offset=3; S.Refresh(); expect("%d entries",rows+6); range(1,rows+6)
    S.offset=rows+6; S.Refresh(); expect("%d entries",rows+6); range(math.ceil((rows+6)/rows),rows+6)
    check(s.forbiddenCalls==0,"guild counts perform no forbidden actions")
end

-- Empty text for every list state, in English then French.
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local p,s,S,state=fresh({1280,800},locale)
    local function expect(english,label)
        check(S.emptyLabel:IsShown() and S.emptyLabel:GetText()==p.L(english),locale.." "..label..": "..S.emptyLabel:GetText())
        if locale=="frFR" then check(S.emptyLabel:GetText()~=english,label.." is translated") end
    end
    -- No records at all: the text offers Add; clearing search or filters would not help.
    local function onlyAdd(label,add)
        check(S.emptyAdd:IsShown() and S.emptyAdd.label:GetText()==p.L(add),locale.." "..label.." offers "..add)
        check(not S.clearSearch:IsShown() and not S.clearFilters:IsShown(),locale.." "..label.." has nothing to clear")
    end
    expect("No friends yet","empty Friends"); onlyAdd("empty Friends","Add friend")
    S.emptyAdd:Click()
    check(S.scrim:IsShown(),"the empty-state Add opens the editor"); S.editor.controls.formCancel:Click()
    search(S,"nobody"); expect("No friends yet","empty Friends with search"); onlyAdd("empty Friends with search","Add friend")
    search(S,"")
    -- A filter on a page with no entries has nothing to clear: the text offers Add instead.
    S.roleFilter="TANK"; S.Refresh(); expect("No friends yet","empty Friends with filter"); onlyAdd("empty Friends with filter","Add friend")
    S.roleFilter=nil; S.Refresh()
    -- The empty-state Add mirrors the header Add: same width, and disabled while Add is.
    check(S.emptyAdd:IsEnabled() and S.addButton:IsEnabled(),locale.." Add is enabled with a store")
    check(S.emptyAdd:GetWidth()==S.addButton:GetWidth() and S.addButton:GetWidth()~=136,
        locale.." empty Add follows the header Add width: "..S.emptyAdd:GetWidth().." vs "..S.addButton:GetWidth())
    local store=p.manual.store; p.manual.store=nil; S.Refresh()
    check(not S.addButton:IsEnabled() and not S.emptyAdd:IsEnabled(),locale.." empty Add is disabled with Add")
    p.manual.store=store; S.Refresh()
    check(S.emptyAdd:IsEnabled(),locale.." empty Add is enabled again with Add")
    S.nav.blacklist:Click(); expect("No entries yet","empty Blacklist"); onlyAdd("empty Blacklist","Add entry")
    -- Records exist but search or a filter hides them: offer to clear, not to add.
    addFriends(p,1,2); addBlacklist(p,1,2)
    S.nav.friend:Click(); search(S,"nobody"); expect("No friends match","Friends search")
    check(S.clearSearch:IsShown() and not S.emptyAdd:IsShown(),locale.." Friends search offers Clear search")
    S.clearSearch:Click()
    check(S.emptyLabel:IsShown()==false and #S.filtered==2,locale.." Clear search restores Friends")
    S.roleFilter="TANK"; S.Refresh(); expect("No friends match","Friends filter")
    check(S.clearFilters:IsShown() and not S.emptyAdd:IsShown(),locale.." Friends filter offers Clear filters")
    S.clearFilters:Click()
    check(S.roleFilter==nil and #S.filtered==2 and not S.emptyLabel:IsShown(),locale.." Clear filters restores Friends")
    S.nav.blacklist:Click(); search(S,"nobody"); expect("No entries match","Blacklist search")
    check(S.clearSearch:IsShown() and not S.emptyAdd:IsShown(),locale.." Blacklist search offers Clear search")
    search(S,"")
    check(not S.emptyLabel:IsShown() and not S.emptyAdd:IsShown(),"listed Blacklist hides the empty label")

    S.nav.guildBlacklist:Click()
    expect("No shared entries from your guild yet.","guild without entries")
    check(not S.emptyAdd:IsShown(),"guild empty state keeps its own text without the Add action")
    state.token,state.status,state.scope=nil,"no_guild",nil; S.Refresh()
    expect("You’re not in a guild. Guild sync is unavailable.","no guild")
    state.token,state.status,state.scope=nil,"unavailable",nil; S.Refresh()
    expect("Guild Blacklist is unavailable.","guild unavailable")
    state.token,state.status,state.scope="guild-a","ready","read:guild-a"
    setGuild(state,3); S.Refresh()
    check(not S.emptyLabel:IsShown(),"listed guild entries hide the empty label")
    search(S,"nobody"); expect("No entries match","guild search")
    check(s.forbiddenCalls==0,"empty states perform no forbidden actions")
end

-- Empty detail pane: one prompt, no labels or buttons, until a record is selected.
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local p,s,S,state=fresh({1280,800},locale)
    addFriends(p,1,1); addBlacklist(p,1,1); setGuild(state,1)
    local d,C=S.detail,p.colors
    local hidden={"meta","role","heading","current","observationLabel","observation","attemptLabel","attempt",
        "noteLabel","noteView","reasonLabel","reasonView","affiliation","rule1","rule2","icon"}
    local function page(nav,english,placeholder)
        S.nav[nav]:Click(); S.Select(nil)
        check(S.searchLabel:GetText()==p.L(placeholder),locale.." "..nav.." search placeholder: "..S.searchLabel:GetText())
        check(d.prompt.SetWordWrapArgs and d.prompt.SetWordWrapArgs[1]==true,locale.." "..nav.." prompt wraps")
        check(select(3,d.prompt:GetPoint())==-23,locale.." "..nav.." prompt sits at the header top")
        check(S.selected==nil and d.prompt:GetText()==p.L(english),locale.." "..nav.." prompt: "..d.prompt:GetText())
        if locale=="frFR" then check(d.prompt:GetText()~=english,nav.." prompt is translated") end
        check(d.prompt:IsShown() and d.prompt.textColor[1]==C.muted[1] and d.prompt.textColor[3]==C.muted[3],
            locale.." "..nav.." prompt is a muted wrapping label")
        check(d.prompt:GetWidth()==S.details:GetWidth()-50,locale.." "..nav.." prompt spans the pane")
        check(not d.nameView:IsShown() and not d.name:IsVisible(),locale.." "..nav.." empty pane hides the record name")
        for _,key in ipairs(hidden) do check(not d[key]:IsShown(),locale.." "..nav.." empty pane hides "..key) end
        for _,button in ipairs({S.editButton,S.moveButton,S.checkStatus}) do
            check(not button:IsShown(),locale.." "..nav.." empty pane hides its buttons")
        end
        S.Select(S.filtered[1])
        check(d.name:GetText()==S.filtered[1].fullName and d.rule1:IsShown()==(nav=="friend"),locale.." "..nav.." selection restores the pane")
        check(d.name:IsVisible() and not d.prompt:IsShown(),locale.." "..nav.." selection restores the name and hides the prompt")
    end
    page("friend","Select a friend to see details","Search friends")
    check(d.heading:IsShown() and S.editButton:IsShown() and S.moveButton:IsShown(),"a selected friend shows its labels and buttons")
    page("blacklist","Select an entry to see details","Search blacklist")
    check(S.editButton:IsShown() and S.moveButton:IsShown(),"a selected entry shows its buttons")
    page("guildBlacklist","Select a guild entry to see details","Search guild blacklist")
    if locale=="frFR" then check(S.searchLabel:GetText()=="Rechercher dans la liste noire de guilde","French guild search placeholder") end
end
-- An empty page has nothing to select: its pane says so, and the hint returns with the first entry.
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local p,s,S,state=fresh({1280,800},locale)
    local d=S.detail
    local function prompt(nav,english,why)
        S.Refresh()
        check(S.selected==nil and d.prompt:GetText()==p.L(english),locale.." "..nav.." "..why..": "..tostring(d.prompt:GetText()))
    end
    local cases={
        {"friend","Select a friend to see details",function() addFriends(p,1,1) end,function() p.manual.delete(p.manual.records[1]) end},
        {"blacklist","Select an entry to see details",function() addBlacklist(p,1,1) end,function() p.manual.delete(p.manual.records[1]) end},
        {"guildBlacklist","Select a guild entry to see details",function() setGuild(state,1) end,function() setGuild(state,0) end},
    }
    for _,case in ipairs(cases) do
        local nav,hint,add,remove=case[1],case[2],case[3],case[4]
        S.nav[nav]:Click(); S.Select(nil)
        prompt(nav,"No entries yet","empty list")
        if locale=="frFR" then check(d.prompt:GetText()=="Aucune entrée pour l’instant",nav.." French empty hint") end
        add(); S.Select(nil)
        prompt(nav,hint,"first entry")
        search(S,"zzzz"); prompt(nav,hint,"filter without a match keeps the hint")
        search(S,"")
        remove(); S.Select(nil)
        prompt(nav,"No entries yet","last entry gone")
    end
    -- Without a readable guild list the list label says why; the pane must not claim the list is empty.
    S.nav.guildBlacklist:Click(); S.Select(nil)
    state.token,state.status,state.scope=nil,"no_guild",nil
    prompt("guildBlacklist","Select a guild entry to see details","not in a guild")
    state.token,state.status,state.scope=nil,"unavailable",nil
    prompt("guildBlacklist","Select a guild entry to see details","guild list unavailable")
    state.token,state.status,state.scope="guild-a","ready","read:guild-a"
    prompt("guildBlacklist","No entries yet","guild list readable and empty")
end
-- The compact layout shifts the empty prompt below the back-button band.
do
    local p,_,S=fresh({500,800})
    addFriends(p,1,1)
    S.nav.friend:Click(); S.Select(nil)
    check(S.layoutMode=="compact","a narrow window is compact")
    check(select(3,S.detail.prompt:GetPoint())==-(23+53),"compact prompt sits below the band")
end

-- Navigation paint: wide and narrow nav, selected and unselected buttons.
local function sameColor(a,b)
    if type(a)~="table" or type(b)~="table" or #a~=#b then return false end
    for i=1,#a do if a[i]~=b[i] then return false end end
    return true
end
for _,case in ipairs({{viewport={1280,800},wide=true},{viewport={1000,800},wide=false}}) do
    local p,s,S=fresh(case.viewport)
    check((S.navFrame:GetWidth()==p.LayoutMetrics.wideNavWidth)==case.wide,"nav width matches the layout")
    local sections={}
    for key in pairs(S.nav) do sections[#sections+1]=key end
    check(#sections>=5,"every section has a nav button")
    for _,section in ipairs(sections) do
        S.nav[section]:Click()
        check(S.section==section,"nav click selects "..section)
        for key,button in pairs(S.nav) do
            local selected=key==section
            local label=case.wide and (selected and "action" or "nav") or (selected and "compactSelected" or "compactNav")
            local size=({action=14,nav=14,compactSelected=12,compactNav=12})[label]
            local semi=label=="action" or label=="compactSelected"
            local what=key.." in "..section.." ("..(case.wide and "wide" or "narrow")..")"
            check(button.selected==selected,"selected flag "..what)
            check(button.label.fontStyle[2]==size,"type size "..what)
            check((button.label.fontStyle[1]:find("SemiBold",1,true)~=nil)==semi,"type weight "..what)
            check(sameColor(button.label.textColor,selected and p.colors.text or p.colors.body),"label color "..what)
            check(sameColor(button.icon.vertexColor,selected and p.colors.copper or p.colors.muted),"icon tint "..what)
            check(sameColor(button.background.color,selected and p.colors.selected or button.baseColor),"button fill "..what)
        end
    end
    check(s.forbiddenCalls==0,"navigation performs no forbidden actions")
end

-- Personal saves that miss the guild list share one set of messages on both save paths.
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local p,s,S,state=fresh({1280,800},locale)
    local function save(page,name)
        S.nav[page]:Click(); S.addButton:Click()
        local c=S.editor.controls
        c.formName:SetText(name); c.reasonOptions.other:Click(); c.guildShare:Click(); c.formSave:Click()
        return c
    end
    local limit,unavailable="Saved to your Blacklist. Guild list full.","Saved to your Blacklist. Guild sharing unavailable."
    -- Guild page Add: the form stays open and shows the message.
    for _,case in ipairs({{"limit",limit},{"unavailable",unavailable},{"surprise",unavailable}}) do
        state.result=case[1]
        local c=save("guildBlacklist","Guild"..case[1].." Kin")
        check(c.form:IsShown() and c.formError:GetText()==p.L(case[2]),locale.." guild page "..case[1]..": "..c.formError:GetText())
        if locale=="frFR" then check(c.formError:GetText()~=case[2],"guild page message is translated") end
        c.formCancel:Click()
    end
    -- Blacklist page Add: the footer shows the message after the save.
    for _,case in ipairs({{"limit",limit},{"deleted","Saved to your Blacklist. Deleted from guild list."},
            {"unavailable",unavailable},{"surprise",unavailable}}) do
        state.result=case[1]
        save("blacklist","Local"..case[1].." Kin")
        check(S.footer:GetText()==p.L(case[2]),locale.." blacklist page "..case[1]..": "..S.footer:GetText())
        check(S.footer.textColor[1]==p.colors.warning[1] and S.footer.textColor[2]==p.colors.warning[2],locale.." blacklist page "..case[1].." is amber")
        if locale=="frFR" then check(S.footer:GetText()~=case[2],"blacklist page message is translated") end
    end
    state.result=nil
    check(s.forbiddenCalls==0,"personal save messages perform no forbidden actions")
end

-- Friends and Blacklist search fold Unicode case like the Guild page: "élise" finds "Élise".
do
    for _,section in ipairs({"friend","blacklist"}) do
        local p,s,S=fresh({1284,800})
        addRecord(p,section,"Élise Durand"); addRecord(p,section,"Mira Stone")
        S.nav[section]:Click(); S.Refresh()
        for _,query in ipairs({"élise","ÉLISE","Élise","dur","ÉLISE DUR"}) do
            search(S,query)
            check(#S.filtered==1 and S.filtered[1].fullName=="Élise Durand",section.." search "..query.." finds the accented name")
        end
        search(S,"MIRA"); check(#S.filtered==1 and S.filtered[1].fullName=="Mira Stone",section.." ASCII case search unchanged")
        search(S,"elise"); check(#S.filtered==0,section.." search keeps accents distinct")
        search(S,""); check(#S.filtered==2,section.." empty search lists both")
        check(s.forbiddenCalls==0,"name search performs no forbidden actions")
    end
end

check(count>0,"checks ran")
print(string.format("RESULT shell refresh %d checks passed",count))
