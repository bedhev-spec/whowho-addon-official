-- Filters, search and empty texts of the Battle.net and All views.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/battlenet_support.lua")(root,H)
local check,eq=K.check,K.eq

local function world(list,options)
    options=options or {}
    options.friends=list or {
        K.friend("Jaina Proudmoore",{classFilename="MAGE",tag="Frost#11"}),
        K.friend("Rexxar Beastmaster",{tag="Beast#22"}),
    }
    local W=K.world(options)
    W.save("Jaina Proudmoore","friend","Portals","DAMAGER")
    W.save("Cairne Bloodhoof","friend","Tank","TANK")
    return W
end

do
    local W=world()
    local S=W.open()
    local function links()
        return tostring(S.facetLinks.roleFilter:IsShown())..","..tostring(S.facetLinks.classFilter:IsShown())..","..tostring(S.facetLinks.statusFilter:IsShown())
    end
    eq(links(),"true,true,true","three links on WhoWho")
    local function place(link) local point=link.points[#link.points]; return point[2]..","..point[3] end
    local first=place(S.facetLinks.roleFilter)
    S.facetLinks.roleFilter:Click(); S.filterChoices.roleFilter.TANK:Click()
    S.facetLinks.statusFilter:Click(); S.filterChoices.statusFilter.Unknown:Click()
    eq(W.names(),"Cairne Bloodhoof","WhoWho filtered")
    eq(S.count:GetText(),"1 of 2 friends","and counted")

    for _,view in ipairs({"battlenet","all"}) do
        W.view(view)
        eq(links(),"false,true,false",view..": Class only")
        eq(place(S.facetLinks.classFilter),first,view..": where Role was")
        eq(S.count:GetText(),view=="all" and "3 friends" or "2 friends",view..": the hidden filters do not narrow")
        check(not S.resetFacets:IsShown() and not S.clearFilters:IsShown(),view..": nor offer to be cleared")
    end
    S.facetLinks.classFilter:Click(); S.filterChoices.classFilter.MAGE:Click()
    eq(W.names(),"Jaina Proudmoore","class filter by the live class in All")
    eq(S.count:GetText(),"1 of 3 friends","counted")
    W.view("battlenet")
    eq(W.names(),"Jaina Proudmoore","and on Battle.net")
    check(S.resetFacets:IsShown(),"Clear filters offered for the class")
    S.resetFacets:Click()
    eq(W.names(),"Jaina Proudmoore,Rexxar Beastmaster","class cleared")
    eq(S.roleFilter,"TANK","Role kept for WhoWho")
    eq(S.statusFilter,"Unknown","Presence kept for WhoWho")
    W.view("whowho")
    eq(W.names(),"Cairne Bloodhoof","and applied again")
    eq(links(),"true,true,true","its links are back")
    S.resetFacets:Click()
    check(S.roleFilter==nil and S.statusFilter==nil,"WhoWho clears them all")

    -- Search also finds a BattleTag.
    W.view("battlenet"); S.searchBox:SetText("beast#22")
    eq(W.names(),"Rexxar Beastmaster","by BattleTag")
    W.view("all"); S.searchBox:SetText("frost")
    eq(W.names(),"Jaina Proudmoore","a saved row by its live BattleTag")
    W.view("whowho")
    eq(W.names(),"","WhoWho does not search BattleTags")
    S.searchBox:SetText("")

    -- No match keeps the usual texts.
    W.view("battlenet"); S.searchBox:SetText("zzz")
    eq(S.emptyLabel:GetText(),"No friends match","search without a match")
    check(S.clearSearch:IsShown() and not S.emptyAdd:IsShown(),"with Clear search")
    S.searchBox:SetText("")
    S.facetLinks.classFilter:Click(); S.filterChoices.classFilter.DRUID:Click()
    eq(S.emptyLabel:GetText(),"No friends match","class without a match")
    check(S.clearFilters:IsShown(),"with Clear filters")
    S.clearFilters:Click()
    eq(#W.rows(),2,"cleared")
end

-- Nobody from Battle.net in Forever.
for _,case in ipairs({{nil,"No Battle.net friends in Forever right now"},{"frFR","Aucun ami Battle.net dans Forever pour le moment"}}) do
    local W=world({},{language=case[1]})
    local S=W.open("battlenet")
    check(S.emptyLabel:IsShown(),"empty text shown")
    eq(S.emptyLabel:GetText(),case[2],"its words")
    check(not S.emptyAdd:IsShown(),"no Add friend in the empty area")
    check(S.addButton:IsShown() and S.addButton:IsEnabled(),"the title button stays")
    check(S.friendsSwitch:IsShown(),"and the segment")
    eq(S.detail.prompt:GetText(),W.p.L("Select a friend to see details"),"ordinary prompt")
    W.view("all")
    check(not S.emptyLabel:IsShown(),"All lists the saved ones")
end

-- All without anyone at all keeps today's empty state.
do
    local W=K.world({friends={}})
    local S=W.open("all")
    eq(S.emptyLabel:GetText(),"No friends yet","usual text")
    check(S.emptyAdd:IsShown(),"with Add friend")
end

-- French status words.
do
    local W=world({K.friend("Un Ami",{}),K.friend("Deux Ami",{afk=true}),K.friend("Trois Ami",{dnd=true})},{language="frFR"})
    W.open("battlenet")
    eq(W.row("Un Ami").status:GetText(),"En ligne","online")
    eq(W.row("Deux Ami").status:GetText(),"Absent","away")
    eq(W.row("Trois Ami").status:GetText(),"Occupé","busy")
    W.select("Un Ami")
    check(W.detail():find("BattleTag",1,true),"BattleTag in French")
end

K.done("battlenet-page-filters")
