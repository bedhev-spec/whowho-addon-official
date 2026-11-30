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

-- Count text: friends, overflow range and character wording, in English then French.
for _,locale in ipairs({"enUS","frFR"}) do
    local p,s,S,state=fresh({1280,800},locale)
    local function expect(format,...)
        local want=p.L(format,...)
        check(S.count:GetText()==want,locale.." count "..S.count:GetText().." ~= "..want)
    end
    expect("%d of %d friends",0,0)
    addFriends(p,1,1); addBlacklist(p,1,2); S.nav.friend:Click()
    expect("%d of %d friend",1,1)
    addFriends(p,2,7); S.Refresh()
    -- Friends overflow keeps the friend wording while the wide count has no compact range.
    check(#S.filtered==7 and S.visibleRows<7,"fixture has more friends than rows")
    expect("%d of %d friends",7,7)
    search(S,"FriendA")
    expect("%d of %d friends",1,7)
    search(S,"FriendB")
    expect("%d of %d friends",1,7)
    search(S,"Villain")
    expect("%d of %d friends",0,7)
    search(S,"")
    check(S.emptyLabel:IsShown()==false,"friends list is not empty")

    S.nav.blacklist:Click(); S.Refresh()
    expect("%d characters",2)
    -- The wide blacklist count stays plain beyond the row count.
    addBlacklist(p,3,12); S.Refresh()
    check(#S.filtered==12 and S.visibleRows<12,"fixture has more blacklist entries than rows")
    expect("%d characters",12)
    check(s.forbiddenCalls==0,"wide counts perform no forbidden actions")
end

-- Compact count: a blacklist whose list is too narrow for the title switches to the range text.
for _,locale in ipairs({"enUS","frFR"}) do
    local p,s,S=fresh({1000,800},locale)
    check(S.layoutMode=="intermediate" and S.navFrame:GetWidth()==p.LayoutMetrics.compactNavWidth,"intermediate layout narrows the list")
    S.nav.blacklist:Click()
    local function expect(format,...)
        check(S.count:GetText()==p.L(format,...),"compact count "..S.count:GetText())
    end
    expect("%d characters",0)
    addBlacklist(p,1,1); S.Refresh(); expect("%d character",1)
    addBlacklist(p,2,3); S.Refresh(); expect("%d characters",3)
    local rows=S.visibleRows
    addBlacklist(p,4,rows); S.Refresh()
    check(#S.filtered==rows,"fixture fills every row")
    expect("%d characters",rows)
    addBlacklist(p,rows+1,rows+1); S.Refresh()
    expect("%d–%d of %d",1,rows,rows+1)
    addBlacklist(p,rows+2,rows+8); S.Refresh()
    local total=rows+8
    expect("%d–%d of %d",1,rows,total)
    S.offset=2; S.Refresh()
    expect("%d–%d of %d",3,rows+2,total)
    S.offset=total; S.Refresh()
    expect("%d–%d of %d",total-rows+1,total,total)
    addFriends(p,1,7); S.nav.friend:Click(); S.Refresh()
    check(S.visibleRows<7,"friends overflow the rows")
    check(S.count:GetText()==p.L("%d of %d friends",7,7),"friends keep the friend wording in the intermediate layout")
    check(s.forbiddenCalls==0,"compact counts perform no forbidden actions")
end

-- A favorite takes one row, so the friends range ends one row earlier.
for _,locale in ipairs({"enUS","frFR"}) do
    local p,s,S=fresh({500,800},locale)
    for i=1,14 do addRecord(p,"friend","Friend"..string.char(64+i).." Kin") end
    S.nav.friend:Click(); S.Refresh()
    local rows=S.visibleRows
    check(rows>2 and rows<14,"fixture overflows the rows")
    check(S.count:GetText()==p.L("%d–%d of %d",1,rows,14),locale.." compact friends range without favorites: "..S.count:GetText())
    check(p.manual.setFavorite(p.manual.records[1],true),"favorite saved")
    S.Refresh()
    check(S.visibleRows==rows,"favorite keeps the raw row count")
    check(S.count:GetText()==p.L("%d–%d of %d",1,rows-1,14),locale.." compact friends range with a favorite: "..S.count:GetText())
    check(s.forbiddenCalls==0,"favorite range performs no forbidden actions")
end

-- Favorites take one row: binding, scroll limit and the Other Friends heading use the reduced row count.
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
    -- Scrolled past the only favorite, row 1 holds a non-favorite and takes no Other Friends heading.
    S.offset=1; S.Refresh()
    check(S.offset==1 and not S.filtered[2].favorite and not S.otherFriendsHeading:IsShown(),
        "no Other Friends heading over the first row")
    -- The scroll limit leaves room for the favorite heading row.
    S.offset=14; S.Refresh()
    check(S.offset==14-(rows-1),"offset clamps to the reduced row count: "..S.offset)
    check(S.count:GetText()==p.L("%d–%d of %d",S.offset+1,14,14),"last page range: "..S.count:GetText())
    check(S.rows[rows-1].record==S.filtered[14] and S.rows[rows].record==nil,"last friend is on the last bound row")
    -- With rows-1 favorites the first non-favorite sits on the unbound row, so no Other Friends heading.
    S.offset=0
    for i=2,rows-1 do check(p.manual.setFavorite(p.manual.records[i],true),"favorite "..i.." saved") end
    S.Refresh()
    check(S.offset==0 and S.rows[rows].record==nil,"fixture starts at the top")
    check(not S.otherFriendsHeading:IsShown(),"no Other Friends heading beside an unbound row")
    -- One favorite fewer puts the boundary on a bound row, and the heading appears there.
    check(p.manual.setFavorite(p.manual.records[rows-1],false),"favorite removed")
    S.Refresh()
    check(S.otherFriendsHeading:IsShown(),"Other Friends heading beside a bound row")
    check(s.forbiddenCalls==0,"favorite rows perform no forbidden actions")
end

-- Guild count: always a range when it overflows, never a friend wording.
do
    local p,s,S,state=fresh({1280,800})
    S.nav.guildBlacklist:Click()
    local function expect(format,...)
        check(S.count:GetText()==p.L(format,...),"guild count "..S.count:GetText())
    end
    expect("%d characters",0)
    setGuild(state,1); S.Refresh(); expect("%d character",1)
    setGuild(state,2); S.Refresh(); expect("%d characters",2)
    local rows=S.visibleRows
    setGuild(state,rows); S.Refresh(); expect("%d characters",rows)
    setGuild(state,rows+1); S.Refresh(); expect("%d–%d of %d",1,rows,rows+1)
    setGuild(state,rows+6); S.Refresh()
    expect("%d–%d of %d",1,rows,rows+6)
    S.offset=3; S.Refresh(); expect("%d–%d of %d",4,rows+3,rows+6)
    S.offset=rows+6; S.Refresh(); expect("%d–%d of %d",7,rows+6,rows+6)
    check(s.forbiddenCalls==0,"guild counts perform no forbidden actions")
end

-- Empty text for every list state, in English then French.
for _,locale in ipairs({"enUS","frFR"}) do
    local p,s,S,state=fresh({1280,800},locale)
    local function expect(english,label)
        check(S.emptyLabel:IsShown() and S.emptyLabel:GetText()==p.L(english),locale.." "..label..": "..S.emptyLabel:GetText())
        if locale=="frFR" then check(S.emptyLabel:GetText()~=english,label.." is translated") end
    end
    expect("No matching records","empty Friends")
    S.nav.blacklist:Click(); expect("No matching records","empty Blacklist")
    addFriends(p,1,2); addBlacklist(p,1,2)
    S.nav.friend:Click(); search(S,"nobody"); expect("No matching records","Friends search")
    S.nav.blacklist:Click(); search(S,"nobody"); expect("No matching records","Blacklist search")
    search(S,"")
    check(not S.emptyLabel:IsShown(),"listed Blacklist hides the empty label")

    S.nav.guildBlacklist:Click()
    expect("No shared entries from your guild yet.","guild without entries")
    state.token,state.status,state.scope=nil,"no_guild",nil; S.Refresh()
    expect("You’re not in a guild. Guild sync is unavailable.","no guild")
    state.token,state.status,state.scope=nil,"unavailable",nil; S.Refresh()
    expect("Guild Blacklist is unavailable.","guild unavailable")
    state.token,state.status,state.scope="guild-a","ready","read:guild-a"
    setGuild(state,3); S.Refresh()
    check(not S.emptyLabel:IsShown(),"listed guild entries hide the empty label")
    search(S,"nobody"); expect("No matching records","guild search")
    check(s.forbiddenCalls==0,"empty states perform no forbidden actions")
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
            local label=case.wide and (selected and "section" or "nav") or (selected and "compactSelected" or "compactNav")
            local size=({section=16,nav=14,compactSelected=12,compactNav=12})[label]
            local semi=label=="section" or label=="compactSelected"
            local what=key.." in "..section.." ("..(case.wide and "wide" or "narrow")..")"
            check(button.selected==selected,"selected flag "..what)
            check(button.label.fontStyle[2]==size,"type size "..what)
            check((button.label.fontStyle[1]:find("SemiBold",1,true)~=nil)==semi,"type weight "..what)
            check(sameColor(button.label.textColor,selected and p.colors.text or p.colors.body),"label color "..what)
            check(sameColor(button.icon.vertexColor,selected and p.colors.teal or p.colors.muted),"icon tint "..what)
            check(sameColor(button.background.color,selected and p.colors.selected or button.baseColor),"button fill "..what)
        end
    end
    check(s.forbiddenCalls==0,"navigation performs no forbidden actions")
end

-- Personal saves that miss the guild list share one set of messages on both save paths.
for _,locale in ipairs({"enUS","frFR"}) do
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

check(count>0,"checks ran")
print(string.format("RESULT shell refresh %d checks passed",count))
