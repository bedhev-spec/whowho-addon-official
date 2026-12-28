-- Settings Encounters tab: tab order, the two moved bands, the group counts in the side pane, and the compact tab strip. Simulated, not client-verified.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local W=dofile(root.."/tests/addon/group_pane_support.lua")(root)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local function boot(viewport,locale)
    local p,s,e=H.fresh(root,nil,viewport,{region=3,time=100})
    if locale then e.GetLocale=function() return locale end end
    s:event("ADDON_LOADED","WhoWho")
    p.Toggle()
    local S=p.Shell
    S.SetSection("settings")
    return p,s,S,e
end
local function captions(frame,out)
    out=out or {}
    for _,child in ipairs(frame.children or {}) do
        if child.kind=="FontString" and child:IsVisible() and child:GetText() then out[child:GetText()]=child end
        captions(child,out)
    end
    return out
end
local ORDER={"alerts","friends","encounters","general","transfer","changelog"}

-- Tab order and captions, both languages; the strip fits the pane at every width.
for _,case in ipairs({{"enUS",{"Alerts","Friends","Encounters","General","Import/Export","Change log"}},
        {"frFR",{"Alertes","Amis","Rencontres","Général","Import/Export","Nouveautés"}},
        {"deDE",{"Alarme","Freunde","Treffen","Allgemein","Import/Export","Neuerungen"}}}) do
    for _,width in ipairs({484,724,1064,1284}) do
        local p,_,S=boot({width,800},case[1])
        local pane=S.settings
        local last,lastY=0,nil
        for i,key in ipairs(ORDER) do
            local tab=S.settingsTabs[key]
            local _,x,y=tab:GetPoint()
            check(tab.label:GetText()==case[2][i],case[1].." "..width..": tab "..key.." reads "..case[2][i])
            check(not lastY or (x>=last and y==lastY) or (x<last and y<lastY),case[1].." "..width..": tab "..key.." follows the previous one, on its line or the next")
            lastY=y
            check(tab:GetWidth()>=math.ceil(tab.label:GetUnboundedStringWidth()),case[1].." "..width..": the caption fits its tab")
            last=x+tab:GetWidth()+6
        end
        check(last-6<=pane:GetWidth()-24,case[1].." "..width..": the last tab ends inside the pane, at "..(last-6).." of "..pane:GetWidth())
        if width>=1064 then
            for _,key in ipairs(ORDER) do
                check(S.settingsTabs[key]:GetWidth()==S.settingsTabs[key].fullWidth,case[1].." "..width..": a wide pane keeps the full tab padding")
            end
        end
    end
end

-- Resize in one session: the trim is recomputed from fullWidth, never compounded.
do
    local p,_,S,e=boot({640,800}) -- the strip is trimmed here; narrower, it takes two lines
    local function widths() local w={} for i,key in ipairs(ORDER) do w[i]=S.settingsTabs[key]:GetWidth() end return w end
    local function trims() local t={} for i,key in ipairs(ORDER) do t[i]=S.settingsTabs[key].fullWidth-S.settingsTabs[key]:GetWidth() end return t end
    local function fits()
        local last=0
        for _,key in ipairs(ORDER) do local _,x=S.settingsTabs[key]:GetPoint(); last=x+S.settingsTabs[key]:GetWidth() end
        return last<=S.settings:GetWidth()-24
    end
    local first=trims()
    check(first[1]>0 and fits(),"compact: the tabs are trimmed and fit")
    for i=2,#ORDER do check(first[i]==first[1],"compact: every tab gives up the same amount") end
    local firstWidths=widths()
    e.UIParent:SetSize(1284,800)
    S.Layout()
    for _,key in ipairs(ORDER) do
        check(S.settingsTabs[key]:GetWidth()==S.settingsTabs[key].fullWidth,"widened: "..key.." is back to its full width")
    end
    e.UIParent:SetSize(640,800)
    S.Layout()
    local again=trims()
    for i=1,#ORDER do check(again[i]==first[i],"narrowed again: tab "..ORDER[i].." gives up the same amount, "..again[i].." vs "..first[i]) end
    check(fits(),"narrowed again: the strip fits")
    local w=widths()
    for i=1,#ORDER do check(w[i]==firstWidths[i],"narrowed again: tab "..ORDER[i].." has its first compact width") end
end

-- The Encounters tab holds Group browser and Groups; Alerts and General no longer do.
do
    local p,_,S=boot({1284,800})
    local want={alerts={absent={"Group browser","Groups","Record a player after"}},
        friends={absent={"Group browser","Groups","Record a player after"}},
        general={absent={"Group browser","Groups","Record a player after"}},
        encounters={present={"Group browser","Groups","Record a player after","Highlight Friends and blacklisted players in the group browser"},
            absent={"Mouseover tooltip","Blacklist banner","Window","Mute chat"}}}
    for _,key in ipairs(ORDER) do
        S.settingsTabs[key]:Click()
        local text=captions(S.settings)
        for _,t in ipairs(want[key] and want[key].present or {}) do check(text[t],key..": shows "..t) end
        for _,t in ipairs(want[key] and want[key].absent or {}) do check(not text[t],key..": does not show "..t) end
    end
    check(not S.settingsTabs.encounters.selected and S.settingsTabs.changelog.selected,"the last click left Encounters")
    -- Guard and action: the row and the choice are live from this tab.
    S.settingsTabs.encounters:Click()
    check(S.lfgHighlight:IsVisible() and S.groupDwell:IsVisible(),"both controls are visible on Encounters")
    S.lfgHighlight:Click()
    check(p.db.lfgHighlight==false,"the highlight toggle saves from Encounters")
    S.settingsTabs.general:Click()
    check(S.mailFriendSuggestions:IsVisible() and p.db.mailFriendSuggestions==true,"the mail toggle is visible on General and on by default")
    S.mailFriendSuggestions:Click()
    check(p.db.mailFriendSuggestions==false,"the mail toggle saves from General")
    S.settingsTabs.encounters:Click()
    for _,child in ipairs(S.groupDwell.children) do
        if child.label and child.label:GetText()=="15 min" then child:Click() end
    end
    check(p.db.groupDwell==900,"the stay choice saves from Encounters")
end

-- SelectTab by key still reaches the change log and ignores a key that is not a tab.
do
    local p,_,S=boot({1284,800})
    S.settings:SelectTab("changelog")
    check(S.settingsTabs.changelog.selected and not S.settingsTabs.alerts.selected,"SelectTab(changelog) opens the change log")
    S.settings:SelectTab("encounters")
    check(S.settingsTabs.encounters.selected and not S.settingsTabs.changelog.selected,"SelectTab(encounters) opens Encounters")
    S.settings:SelectTab("nope")
    check(S.settingsTabs.encounters.selected,"an unknown key changes nothing")
end

-- Side pane counts: PvE groups, players, PvP groups; a dash where the store cannot be read.
local function section(S) return S.settings.side.sections.encounters end
local function values(S)
    local out={}
    for i,row in ipairs(section(S).rows) do out[i]=row.value:GetText() end
    return table.concat(out,"|")
end
do
    local c=W.world()
    W.seed(c)
    local pvp=assert(c.store.pvp.begin(3,{kind="arena",place="Nagrand Arena"},c.now-60))
    assert(c.store.pvp["end"](3,pvp,c.now-60))
    c.e.UIParent:SetSize(1284,800)
    c.p.Toggle()
    local S=c.p.Shell
    S.SetSection("settings")
    S.settingsTabs.encounters:Click()
    local side=section(S)
    check(side:IsShown() and not S.settings.side.sections.general:IsShown(),"the Encounters section shows alone")
    local text=captions(side)
    check(text["Encounters"] and text["Kept for 30 days"] and text["PvE groups"] and text["Players"] and text["PvP groups"],"title, meta line and captions")
    check(values(S)=="4|15|1","seeded store: 4 PvE groups, 15 players, 1 PvP group, got "..values(S))
    -- A new group refreshes the open pane.
    local m=W.member("Newcomer Ashdown",70,"MAGE")
    local id=assert(c.store.beginGroup(3,{kind="party",place="Duskwood"},c.now-10))
    assert(c.store.noteMember(3,{guid=m.guid,name=m.name,class=m.class,kind="party",place="Duskwood"},c.now-10,"2026-12-05")~=nil)
    c.p.Signals.emit("groupsChanged")
    check(values(S)=="5|16|1","a group change recounts the pane, got "..values(S))
    assert(c.store.pvp.begin(3,{kind="battleground",place="Warsong Gulch"},c.now-5))
    c.p.Signals.emit("groupsChanged")
    check(values(S)=="5|16|2","a PvP group counts too, got "..values(S))
    -- The counts are not drawn on another tab, and a tab change recounts.
    S.settingsTabs.general:Click()
    check(not side:IsShown(),"another tab hides the section")
    c.store.clear(3)
    S.settingsTabs.encounters:Click()
    check(values(S)=="0|1|2","showing the tab reads the store again (a Friend's row stays), got "..values(S))
    -- No region: a dash everywhere.
    c.p.manual.region=nil
    S.settings:RefreshSummary()
    check(values(S)=="—|—|—","no region shows dashes, got "..values(S))
    c.p.manual.region=3
    -- No store: dashes, no error.
    c.p.GroupStore.active=nil
    check(pcall(S.settings.RefreshSummary,S.settings) and values(S)=="—|—|—","no store shows dashes, got "..values(S))
end

-- One unreadable list shows a dash and leaves the other count.
do
    local c=W.world()
    W.seed(c)
    c.e.UIParent:SetSize(1284,800)
    c.p.Toggle()
    local S=c.p.Shell
    S.SetSection("settings")
    S.settingsTabs.encounters:Click()
    check(values(S)=="4|15|0","a seeded store with no PvP groups counts 0 PvP, got "..values(S))
    -- A player row the build cannot read is not counted.
    c.e.WhowhoGroupDB.regions[3].players["Player-1-JUNK"]={days="x"}
    S.settings:RefreshSummary()
    check(values(S)=="4|15|0","an unreadable player row is not counted, got "..values(S))
    c.e.WhowhoGroupDB.regions[3].pvpGroups="junk"
    S.settings:RefreshSummary()
    check(values(S)=="4|15|—","a bad PvP list shows a dash, got "..values(S))
    c.e.WhowhoGroupDB.regions[3].pvpGroups=nil
    c.e.WhowhoGroupDB.regions[3].groups="junk"
    S.settings:RefreshSummary()
    check(values(S)=="—|—|0","a bad PvE list shows dashes, got "..values(S))
end

-- French pane text.
do
    local p,_,S=boot({1284,800},"frFR")
    S.settingsTabs.encounters:Click()
    local text=captions(S.settings.side.sections.encounters)
    check(text["Rencontres"] and text["Conservés 30 jours"] and text["Groupes JcE"] and text["Joueurs"] and text["Groupes JcJ"],"French pane text")
    local band=captions(S.settings)
    check(band["Recherche de groupe"] and band["Groupes"],"French bands")
end

-- From two lines to one and back in one session: the positions of the first time return.
do
    local p,_,S,e=boot({484,800})
    local function layout() local out={} for i,key in ipairs(ORDER) do local _,x,y=S.settingsTabs[key]:GetPoint(); out[i]=x.."/"..y.."/"..S.settingsTabs[key]:GetWidth() end return table.concat(out," ") end
    local first=layout()
    check(select(3,S.settingsTabs.changelog:GetPoint())==-111,"484: the last tab is on the second line")
    e.UIParent:SetSize(1284,800); S.Layout()
    check(select(3,S.settingsTabs.changelog:GetPoint())==-71,"1284: one line")
    e.UIParent:SetSize(484,800); S.Layout()
    check(layout()==first,"484 again: the same positions and widths as the first time")
end

print(("RESULT settings-encounters %d passed"):format(count))
