-- The Leaderboard page: layouts, languages, both themes, tabs, pages, cups, states and medallions. Simulated widgets.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local T=dofile(root.."/tests/addon/leaderboard_page_support.lua")(root,H)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function eq(a,b,msg) check(a==b,msg.." (got "..tostring(a)..", want "..tostring(b)..")") end

local words={
    enUS={"Guild","Blacklist","Leaderboard","Settings",you="you",none="Nobody here yet.",
        tabs={{"Friendliest","Most Friends saved in WhoWho."},{"Strictest","Most players on a Personal Blacklist."},
            {"Guild watch","Most players added to the Guild Blacklist."},{"Achievers","Most WhoWho achievements."}},
        order="Only the order is shown, never the totals.",off="Sharing is off: you are not in the leaderboard.",
        no_guild="You’re not in a guild. Guild sync is unavailable.",unavailable="The leaderboard is unavailable.",
        empty="Nobody here yet. Guildmates need this version of WhoWho.",
        first="Nobody here yet. Add a player to the Guild Blacklist to be the first."},
    frFR={"Guilde","Liste noire","Classement","Paramètres",you="vous",none="Personne pour l’instant.",
        tabs={{"Sympas","Le plus d’amis enregistrés dans WhoWho."},{"Sévères","Le plus de joueurs sur une liste noire personnelle."},
            {"Vigies","Le plus d’ajouts à la liste noire de guilde."},{"Collectionneurs","Le plus de succès WhoWho."}},
        order="Seul l’ordre est affiché, jamais les totaux.",off="Partage désactivé : vous n’êtes pas dans le classement.",
        no_guild="Vous n’êtes pas dans une guilde. La synchronisation est indisponible.",unavailable="Le classement est indisponible.",
        empty="Personne pour l’instant. Les membres de la guilde ont besoin de cette version de WhoWho.",
        first="Personne pour l’instant. Ajoutez un joueur à la liste noire de guilde pour être le premier."},
    deDE={"Gilde","Blacklist","Rangliste","Optionen",you="ich",none="Noch niemand hier.",
        tabs={{"Gesellige","Die meisten Freunde in WhoWho."},{"Strenge","Die meisten Spieler auf einer eigenen Blacklist."},
            {"Wächter","Die meisten neuen Einträge auf der Gilden-Blacklist."},{"Sammler","Die meisten WhoWho-Erfolge."}},
        order="Nur die Reihenfolge ist sichtbar, nie die Zahlen.",off="Teilen ist aus: kein eigener Platz in der Rangliste.",
        no_guild="Keine Gilde. Gildenabgleich nicht verfügbar.",unavailable="Die Rangliste ist nicht verfügbar.",
        empty="Noch niemand hier. Gildenmitglieder brauchen diese Version von WhoWho.",
        first="Noch niemand hier. Wer zuerst einen Spieler auf die Gilden-Blacklist setzt, steht oben."},
}

local function friends()
    local list=T.rows(3)
    list[1]={name=T.names[1],class="HUNTER",place=1}
    list[2]={name=T.names[2],class="WARRIOR",place=2}
    list[3]={name=T.names[3],class="SHAMAN",place=3,own=true}
    return list
end

-- No pane or row text carries a digit; the pager is the only number.
local function noDigits(pane,tag)
    local seen=0
    for _,field in ipairs(T.texts(pane)) do
        if field~=pane.pager.label then
            seen=seen+1
            check(not field:GetText():find("%d"),tag.."a number on the page: "..field:GetText())
        end
    end
    check(seen>5,tag.."the page has text")
end

for language,w in pairs(words) do
    for _,case in ipairs({{"wide",1284},{"intermediate",1054},{"compact",724},{"smallest",496}}) do
        for _,theme in ipairs({false,"forever"}) do
            local tag=table.concat({language,case[1],theme or "whowho"}," ")..": "
            local b=T.backend(friends())
            local p,s,e,S,reports=T.boot(case[2],language,theme or nil,b)
            local pane=T.open(S)
            check(pane:IsVisible() and not S.list:IsShown() and not S.details:IsShown() and not S.addButton:IsVisible(),tag.."the page stands alone")
            eq(pane.title:GetText(),w[1],tag.."title")
            eq(S.guildSwitch.buttons.guildBlacklist.label:GetText(),w[2],tag.."switch Blacklist")
            eq(S.guildSwitch.buttons.guildLeaderboard.label:GetText(),w[3],tag.."switch Leaderboard")
            local docked=S.DetailWidth()
            local listWidth=pane:GetWidth()-docked
            local right,top=0,nil
            for i,tab in ipairs(pane.tabs) do
                eq(tab.label:GetText(),w.tabs[i][1],tag.."tab "..i)
                local x,y=T.at(tab)
                check(x>=right and y==(top or y),tag.."tabs in one line, no overlap")
                right,top=x+tab:GetWidth(),y
                eq(tab.selected==true,i==1,tag.."first tab selected")
                check(tab.label:GetUnboundedStringWidth()<=tab:GetWidth(),tag.."tab "..i.." holds its caption")
            end
            check(right<=listWidth-24,tag.."tabs fit the list ("..right.." of "..listWidth..")")
            check(S.guildSwitch:GetWidth()+48<=listWidth,tag.."the switch fits")
            local rows=T.shown(pane)
            eq(#rows,3,tag.."three rows")
            for i,row in ipairs(rows) do
                eq(row.name:GetText(),friends()[i].name,tag.."row "..i.." name")
                eq(row:GetHeight(),46,tag.."row height")
                eq(row.medal:GetWidth(),36,tag.."medallion size")
                eq(row.you:IsShown(),i==3,tag.."you on your own row only")
                eq(row.fill:IsShown() and row.edge:IsShown(),i==3,tag.."your row has the selected look")
                check(row.name.SetWordWrapArgs[1]==false,tag.."one line")
                check(not row.EnableMouseArgs and not row.scripts.OnMouseDown and row.kind=="Frame",tag.."rows are not clickable")
                local x=T.at(row)
                check(x+row:GetWidth()<=listWidth-18+1e-6,tag.."row inside the list")
            end
            eq(rows[3].you:GetText(),w.you,tag.."you")
            if theme then
                check(rows[1].skinPlate.atlas=="Legacy-Challenge-Left-Sub-Tab" and rows[3].skinPlate.atlas=="Legacy-Challenge-Left-Sub-Tab-selected",tag.."plates")
                check(rows[3].fill.dressed and rows[3].edge.dressed and rows[3].rule.dressed,tag.."our own fill and lines are hidden")
                check(pane.about.skinCard~=nil,tag.."the detail card")
            else
                check(not rows[1].skinPlate and not rows[3].fill.dressed,tag.."no skin art")
            end
            eq(pane.about:IsVisible(),docked>0,tag.."right pane in the docked layouts")
            eq(pane.info:IsVisible(),docked==0,tag.."one line in the narrow one")
            if docked>0 then
                eq(pane.about.title:GetText(),w.tabs[1][1],tag.."pane title")
                eq(pane.about.line:GetText(),w.tabs[1][2],tag.."what is counted")
                eq(pane.about.info:GetText(),w.order,tag.."order only")
                eq(pane.about.medal.texture,p.media.."Achievement-friend-fellowship.tga",tag.."ranking medallion")
                eq(pane.about.medal:GetWidth(),128,tag.."large medallion")
                local wrap=pane.about.line:GetWidth()
                check(wrap>0 and wrap<pane.about:GetWidth(),tag.."the line wraps inside the right pane")
                check(not pane.about.settings:IsShown(),tag.."no Settings button while sharing")
            else
                eq(pane.info:GetText(),w.tabs[1][2],tag.."what is counted")
            end
            noDigits(pane,tag)

            -- Each tab reads its own board and keeps its own words.
            b.boards={b.boards[1],T.rows(1),T.rows(2),T.rows(4)}
            local medals={"friend-fellowship","blacklist-little-black-book","general-test-alert","general-whowho-1-0"}
            for i=2,4 do
                pane.tabs[i]:Click()
                eq(#T.shown(pane),#b.boards[i],tag.."board "..i)
                eq((docked>0 and pane.about.line or pane.info):GetText(),w.tabs[i][2],tag.."line "..i)
                if docked>0 then eq(pane.about.medal.texture,p.media.."Achievement-"..medals[i]..".tga",tag.."medallion "..i) end
            end
            -- The tab is kept for the session.
            S.nav.friend:Click(); T.open(S)
            check(pane.tabs[4].selected and #T.shown(pane)==4,tag.."the tab is kept")
            pane.tabs[1]:Click()

            -- States.
            for _,state in ipairs({"no_guild","unavailable","ready"}) do
                b.state=state
                b.boards[1]={}
                p.Signals.emit("leaderboardChanged")
                eq(#T.shown(pane),0,tag..state..": no row")
                check(pane.empty:IsVisible(),tag..state..": a text")
                eq(pane.empty:GetText(),state=="ready" and w.empty or w[state],tag..state)
                check(not pane.pager.next:IsShown() and pane.pager.label:GetText()=="",tag..state..": no pager")
                noDigits(pane,tag..state..": ")
            end
            b.boards={{},{},{},{}}
            for i=4,1,-1 do
                pane.tabs[i]:Click()
                eq(pane.empty:GetText(),i==3 and w.first or w.empty,tag.."nobody on tab "..i)
                local _,textY=T.at(pane.empty)
                local _,tabY=T.at(pane.tabs[i])
                check(-textY>=-tabY+28,tag.."the text is under the tabs")
            end
            -- Guild watch with sharing off: adding a player would not put you there.
            b.on=false
            pane.tabs[3]:Click()
            eq(pane.empty:GetText(),w.none,tag.."Guild watch, sharing off")
            b.on=true
            pane.tabs[1]:Click()
            b.boards[1]=friends()
            b.on=false
            p.Signals.emit("leaderboardChanged")
            check(not pane.empty:IsVisible() and #T.shown(pane)==3,tag.."the board still shows with sharing off")
            if docked>0 then
                eq(pane.about.info:GetText(),w.off,tag.."why you are missing")
                local button=pane.about.settings
                check(button:IsVisible() and button.label:GetText()==w[4],tag.."Settings button")
                button:Click()
                check(S.section=="settings" and S.settingsTabs.general.selected,tag.."opens Settings > General")
            else
                eq(pane.info:GetText(),w.off,tag.."sharing off under the tabs")
            end
            eq(#reports,0,tag.."no report: "..table.concat(reports," / "))
        end
    end
end

-- Pages: buttons, wheel, clamping and page 1 on each tab and each visit.
do
    local b=T.backend(T.rows(30))
    b.boards[2]=T.rows(30)
    local p,s,e,S=T.boot(1284,nil,nil,b)
    local pane=T.open(S)
    local size=#T.shown(pane)
    local pages=math.ceil(30/size)
    check(size>=8 and pages>=3,"several pages ("..size.." rows)")
    local function page() return pane.pager.label:GetText() end
    local function first() return T.shown(pane)[1].name:GetText() end
    local function row(i) return b.boards[1][i].name end
    eq(page(),p.L("%d of %d",1,pages),"opens on page 1")
    check(not pane.pager.prev:IsEnabled() and pane.pager.next:IsEnabled(),"first page buttons")
    for _,line in ipairs(T.shown(pane)) do
        local _,y=T.at(line)
        check(-y+46<=pane:GetHeight()-40,"rows end above the pager")
    end
    local listWidth=S.list:GetWidth()
    check(pane.about:IsVisible() and listWidth<pane:GetWidth(),"docked")
    local headerRight=T.at(pane.header)
    local pagerLeft=T.at(pane.pager.prev)
    check(headerRight<=listWidth,"the header stays inside the list")
    check(pagerLeft+pane.pager.prev:GetWidth()+pane.pager.label:GetWidth()+pane.pager.next:GetWidth()<=listWidth,
        "the pager stays inside the list")
    pane.pager.next:Click()
    check(page()==p.L("%d of %d",2,pages) and first()==row(size+1),"next page")
    pane.tabs[1]:Click()
    eq(page(),p.L("%d of %d",2,pages),"the selected tab keeps the page")
    s:fire(pane,"OnMouseWheel",-1)
    eq(page(),p.L("%d of %d",3,pages),"wheel down")
    s:fire(pane,"OnMouseWheel",1)
    eq(page(),p.L("%d of %d",2,pages),"wheel up")
    for _=1,10 do s:fire(pane,"OnMouseWheel",-1) end
    check(page()==p.L("%d of %d",pages,pages) and #T.shown(pane)==30-(pages-1)*size,"stops at the last page")
    check(not pane.pager.next:IsEnabled(),"no next on the last page")
    b.boards[1]=T.rows(size+1)
    p.Signals.emit("leaderboardChanged")
    check(page()==p.L("%d of %d",2,2) and #T.shown(pane)==1,"a page past the end moves to the last one")
    pane.tabs[2]:Click()
    eq(page(),p.L("%d of %d",1,pages),"another tab opens on page 1")
    pane.pager.next:Click()
    pane.tabs[1]:Click()
    eq(page(),p.L("%d of %d",1,2),"and back too")
    pane.pager.next:Click()
    S.nav.friend:Click(); T.open(S)
    eq(page(),p.L("%d of %d",1,2),"a new visit opens on page 1")
    -- A shorter list hides the rows it no longer has room for.
    b.boards[1]=T.rows(30)
    e.UIParent:SetSize(496,800); S.Layout()
    check(#T.shown(pane)<size,"fewer rows in the smallest window ("..#T.shown(pane).." of "..size..")")
    for _,line in ipairs(T.shown(pane)) do
        local _,y=T.at(line)
        check(-y+46<=pane:GetHeight()-40,"they end above the pager")
    end
end

-- Cups follow the place, shared on ties, also across two pages.
do
    local gold,silver,bronze={.878,.690,.376},{.78,.82,.85},{.80,.52,.32}
    local function cup(row)
        if not row.cup:IsShown() then return "none" end
        local c=row.cup.vertexColor
        for name,color in pairs({gold=gold,silver=silver,bronze=bronze}) do
            if math.abs(c[1]-color[1])<.01 and math.abs(c[2]-color[2])<.01 and math.abs(c[3]-color[3])<.01 then return name end
        end
        return "other"
    end
    local b=T.backend()
    local p,_,_,S=T.boot(1284,nil,nil,b)
    local pane=T.open(S)
    for _,case in ipairs({{{1,2,2,4},"gold silver silver none"},{{1,1,3,4},"gold gold bronze none"},{{1,2,3,3,5},"gold silver bronze bronze none"},{{1},"gold"}}) do
        local list=T.rows(#case[1])
        for i,place in ipairs(case[1]) do list[i].place=place end
        b.boards[1]=list
        p.Signals.emit("leaderboardChanged")
        local seen={}
        for i,row in ipairs(T.shown(pane)) do seen[i]=cup(row) end
        eq(table.concat(seen," "),case[2],"cups "..table.concat(case[1],","))
    end
    local list=T.rows(30)
    for _,row in ipairs(list) do row.place=3 end
    b.boards[1]=list
    p.Signals.emit("leaderboardChanged")
    pane.pager.next:Click()
    for _,row in ipairs(T.shown(pane)) do eq(cup(row),"bronze","a tie keeps its cup on the next page") end
end

-- Long names end before the cup and before "you"; a pipe stays a pipe; class colours, a Priest white.
for _,language in ipairs({"enUS","deDE"}) do
    for _,width in ipairs({1284,496}) do
        local long=string.rep("Wwwwwwwwww",8).." Longname"
        local b=T.backend({{name=long,class="MAGE",place=1},{name=long,class="PRIEST",place=2,own=true},{name="Ab |c",class="MAGE",place=3}})
        local p,_,_,S=T.boot(width,language,nil,b,function() end)
        local pane=T.open(S)
        local rows=T.shown(pane)
        local tag=language.." "..width..": "
        for i=1,2 do
            local row=rows[i]
            local nameEnd=14+36+12+row.name:GetWidth()
            check(row.name:GetWidth()>0,tag.."row "..i.." has a bounded width")
            if row.you:IsShown() then nameEnd=nameEnd+8+row.you:GetUnboundedStringWidth() end
            check(nameEnd<=row:GetWidth()-16-22,tag.."row "..i.." ends before the cup")
            check(row.name:GetWidth()<row.name:GetUnboundedStringWidth(),tag.."row "..i.." is cut")
        end
        check(rows[2].name:GetWidth()<rows[1].name:GetWidth(),tag.."your row leaves room for you")
        eq(rows[3].name:GetText(),"Ab ||c",tag.."no client escape from a name")
        eq(rows[3].name:GetWidth(),0,tag.."a short name keeps its natural width")
        local white={rows[2].name.textColor[1],rows[2].name.textColor[2],rows[2].name.textColor[3]}
        check(white[1]==1 and white[2]==1 and white[3]==1,tag.."a Priest is white")
    end
end

-- A medallion for each of the nine classes, and every picture the page names is in the package.
do
    local b=T.backend(T.rows(9))
    local p,_,_,S=T.boot(1284,nil,nil,b)
    local pane=T.open(S)
    local rows=T.shown(pane)
    eq(#rows,9,"nine rows")
    local paths={}
    for i,row in ipairs(rows) do
        local token=T.classes[i]
        eq(row.medal.texture,p.media.."Achievement-classe-"..(token=="HUNTER" and "hunt" or token:lower())..".tga",token.." medallion")
        paths[#paths+1]=row.medal.texture
    end
    for i=1,4 do pane.tabs[i]:Click(); paths[#paths+1]=pane.about.medal.texture end
    local addon=assert(os.getenv("WHOWHO_ADDON_ROOT"))
    for _,path in ipairs(paths) do
        local name=assert(path:match("([^\\]+)$"))
        check(os.execute('node -e "process.exit(require(\'fs\').existsSync(process.argv[1])?0:1)" "'..addon.."/Media/"..name..'"'),name.." exists")
    end
end

-- A read that repaints the page wins: the older read paints nothing over it.
do
    local b=T.backend(T.rows(2))
    local p,_,_,S=T.boot(1284,nil,nil,b)
    local pane=T.open(S)
    local nested=false
    b.board=function()
        if nested then return T.rows(5) end
        nested=true
        p.Signals.emit("leaderboardChanged")
        return T.rows(2)
    end
    p.Signals.emit("leaderboardChanged")
    eq(#T.shown(pane),5,"the newest read is on screen")
end

check(H.forbiddenCalls==0,"no forbidden native call")
print(("RESULT leaderboard-pane %d passed"):format(count))
