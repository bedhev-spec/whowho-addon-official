-- Group browser hover panel: lines, order, cap, hiding, no field on Blizzard's panel. Simulated client; no taint proof.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
local L=dofile(root.."/tests/addon/lfg_support.lua")()
local check=T.check
local BROWSER,TIP="Blizzard_GroupFinder_VanillaStyle","LFGBrowseSearchEntryTooltip_UpdateAndShow"

-- Fakes for Blizzard's browser: hooksecurefunc for both targets (a missing target raises, as in the client) and a hover panel.
local function fakes(e,withTip)
    local w={rowHooks=0,tipHooks=0}
    e.hooksecurefunc=function(name,fn)
        if name~="LFGBrowseSearchEntry_Update" and name~=TIP then return end
        local original=assert(e[name],"hooksecurefunc: no such function "..name)
        if name==TIP then w.tipHooks=w.tipHooks+1 else w.rowHooks=w.rowHooks+1 end
        e[name]=function(...) original(...); fn(...) end
    end
    e.LFGBrowseSearchEntry_Update=function() end
    if withTip~=false then e[TIP]=function(self) if self.Show then self:Show() end end end
    w.panel=e.CreateFrame("Frame")
    -- Seeded so the harness's own bookkeeping fields exist before the field snapshot.
    w.panel:HookScript("OnHide",function() end)
    w.panel:Hide()
    w.hookCalls=0
    local hookScript=w.panel.HookScript
    w.panel.HookScript=function(self,...) w.hookCalls=w.hookCalls+1; return hookScript(self,...) end
    function w.hover(id) e[TIP](w.panel,id) end
    return w
end

local function keys(t)
    local list={}
    for key in pairs(t) do list[#list+1]=tostring(key) end
    table.sort(list)
    return table.concat(list,",")
end
-- Our frame is the one anchored to Blizzard's panel; its text is the single FontString.
local function ours(s,panel)
    for _,node in ipairs(s.nodes) do
        if node.kind=="Frame" and node.points[1] and node.points[1][2]==panel then
            for _,child in ipairs(node.children) do if child.kind=="FontString" then return node,child end end
        end
    end
end
local function lines(s,w)
    local frame,label=ours(s,w.panel)
    if not frame or not frame.shown then return nil end
    return label:GetText()
end
local function count(text)
    local n=0
    for _ in (text.."\n"):gmatch("[^\n]*\n") do n=n+1 end
    return n
end

local b=T.bus()
local saved={version=1,scopes={["3:101"]={["Guild Person"]={rev=0,reasonIds={"spam","fraud"}}}}}
local c=b:client("Spec User",{shared=saved})
b:advance(5)
local p,s,e=c.p,c.s,c.e
local w=fakes(e,true)
s:event("ADDON_LOADED",BROWSER)
check(w.rowHooks==1 and w.tipHooks==1,"the browser's addon loads: the row update and the hover panel are each hooked once")
T.add(c,"Veyra Ashfall",nil,"note",{"fraud"})
T.add(c,"Doran Vale",nil,"note",{"spam"})
assert(p.manual.save(nil,"friend","Mira Stone","",nil))
local before=keys(w.panel)

-- Lines and order: leader first (a Guild leader ahead of a Personal member), both sources, reasons as labels.
L.listing(s,1,"Guild Person",{"Veyra Ashfall","Mira Stone","Ari North","Doran Vale"})
w.hover(1)
check(lines(s,w)=="Leader · Guild Person: Scam / trade fraud, Spam / advertising\nMember · Veyra Ashfall: Scam / trade fraud\nMember · Doran Vale: Spam / advertising",
    "leader first, then members in listing order; Guild and Personal; reasons as their labels; a Friend and an unknown name get no line")
local frame,label=ours(s,w.panel)
check(frame.parent==e.UIParent and frame.strata=="TOOLTIP","our frame is ours: on the UI parent, tooltip strata")
check(frame.SetClampedToScreenArgs and frame.SetClampedToScreenArgs[1]==true,"our frame stays on screen")
check(frame.points[1][1]=="TOPLEFT" and frame.points[1][3]=="BOTTOMLEFT" and #frame.points==1,"anchored under Blizzard's panel, one point")
check(frame.mouseEnabled~=true and not frame.scripts.OnEnter,"our frame takes no mouse: Blizzard's panel keeps its hover")

-- A second hover on another listing replaces the lines; size follows the text.
local wide,tall=frame.width,frame.height
L.listing(s,2,"Doran Vale",{})
w.hover(2)
check(lines(s,w)=="Leader · Doran Vale: Spam / advertising","a second hover replaces the lines: no stale line")
check(ours(s,w.panel)==frame,"the same frame is reused")
check(frame.height<tall and frame.width<wide,"the frame shrinks to the shorter text")
local short=frame.width
check(label:GetWidth()==math.ceil(label:GetStringWidth())+2,"the label is its text's width plus 2")
check(#frame.points==1,"a re-hover leaves one anchor point")
w.hover(1)
check(frame.width==wide and frame.height==tall,"and grows back to the longer text")
check(label:GetText()~="" and frame.width==label:GetWidth()+16 and frame.height==label:GetStringHeight()+16,"size is the label's plus its padding")
check(short<wide,"setup: two different widths")
-- The text is cleared before it is set again, so the client lays it out again.
local sets={}
local setText=label.SetText
label.SetText=function(self,v,...) sets[#sets+1]=v; return setText(self,v,...) end
w.hover(1)
check(#sets==4 and sets[1]=="" and sets[2]==label:GetText() and sets[3]=="" and sets[4]==sets[2],"the same text is cleared before each set")
label.SetText=nil

-- Hidden with Blizzard's panel; shown again by the next hover.
w.panel:Hide()
check(lines(s,w)==nil and not frame.shown,"our frame hides with Blizzard's panel")
w.hover(1)
check(lines(s,w)~=nil and frame.shown,"the next hover shows it again")

-- Nothing without a match, and nothing for a delisted, own, secret or missing listing: a shown frame is hidden.
L.listing(s,3,"Mira Stone",{"Ari North"})
L.listing(s,5,"Veyra Ashfall",{"Doran Vale"},{isDelisted=true})
L.listing(s,6,"Veyra Ashfall",{"Doran Vale"},{hasSelf=true})
s.listings[7]={info=s.secret}
local cases={{3,"a listing without a match"},{5,"a delisted listing"},{6,"the user's own listing"},{7,"a secret listing"},{99,"a missing listing"},{s.secret,"a hidden result id"},{nil,"no result id"}}
for _,case in ipairs(cases) do
    w.hover(1)
    check(lines(s,w)~=nil,"setup: shown before "..case[2])
    w.hover(case[1])
    check(lines(s,w)==nil,case[2].." shows nothing and hides the panel")
end
w.hover(1)
check(lines(s,w)~=nil,"a listing with a match shows after all of them")
do
    local issecretvalue=e.issecretvalue
    e.issecretvalue=function(v) return v==1 or issecretvalue(v) end
    w.hover(1)
    e.issecretvalue=issecretvalue
    check(lines(s,w)==nil,"a result id the client flags secret shows nothing and hides the panel")
    w.hover(1)
    check(lines(s,w)~=nil,"and the next hover with a readable id shows it again")
end

-- Cap: 5 lines, then "+N more".
local names={"Test Aaa","Test Bbb","Test Ccc","Test Ddd","Test Eee","Test Fff","Test Ggg"}
for _,name in ipairs(names) do T.add(c,name,nil,"note",{"other"}) end
local function members(n) local list={} for i=2,n do list[#list+1]=names[i] end return list end
L.listing(s,10,names[1],members(5))
w.hover(10)
check(count(lines(s,w))==5 and not lines(s,w):find("more",1,true),"five matches: five lines, no \"+N more\"")
L.listing(s,11,names[1],members(6))
w.hover(11)
local six=lines(s,w)
check(count(six)==6 and six:match("\n%+1 more$") and six:find("Test Eee",1,true) and not six:find("Test Fff",1,true),"six matches: five lines then \"+1 more\"")
L.listing(s,12,names[1],members(7))
w.hover(12)
check(lines(s,w):match("\n%+2 more$") and count(lines(s,w))==6,"seven matches: five lines then \"+2 more\"")
check(p.L("+%d more",3)=="+3 more" and p.L("+1 more")=="+1 more","enUS keeps the plain counts")
check(lines(s,w):match("^Leader · Test Aaa: Other\nMember · Test Bbb: Other\n"),"the leader line comes first in the capped list")
w.hover(1)
check(count(lines(s,w))==3,"a shorter list after a capped one has no leftover line")

-- A long list wraps at the cap width instead of growing without limit.
local capped=ours(s,w.panel)
w.hover(12)
check(capped.width<=380+16,"the frame width is capped")

-- Hooked once; no field written on Blizzard's panel.
for _=1,5 do w.hover(1); w.hover(3) end
check(w.hookCalls==1,"OnHide is hooked once across many hovers")
check(#w.panel.hooks.OnHide==2,"the seeded OnHide hook and one of ours")
check(keys(w.panel)==before,"no field is written on Blizzard's panel")

-- A failing read does not raise into Blizzard's chain: reported, and the panel is hidden.
do
    local reported={}
    s.errorHandler=function(err) reported[#reported+1]=err end
    local read=p.LfgRead.listing
    w.hover(1)
    check(lines(s,w)~=nil,"setup: our frame shows before the failing hover")
    p.LfgRead.listing=function() error("boom",0) end
    check(pcall(e[TIP],w.panel,1),"a failing read does not raise into Blizzard's update")
    check(#reported==1 and tostring(reported[1]):find("boom",1,true),"the failure reaches the error handler")
    check(lines(s,w)==nil,"and the panel is not left showing the previous lines")
    p.LfgRead.listing=read
    s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
    w.hover(1)
    check(lines(s,w)~=nil,"the next hover works again")
    -- During the guard's back-off a skipped hover still hides our frame.
    p.Signals.setClock(function() return 2000 end)
    s.errorHandler=function() end
    p.LfgRead.listing=function() error("boom",0) end
    e[TIP](w.panel,1); e[TIP](w.panel,1)
    p.LfgRead.listing=read
    ours(s,w.panel):Show()
    w.hover(1)
    check(lines(s,w)==nil,"a hover skipped by the back-off hides our frame")
    -- Past the wait (resume at 2000.25); then back to Bootstrap's clock.
    p.Signals.setClock(function() return 2100 end)
    s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
    w.hover(1)
    check(lines(s,w)~=nil,"and the next hover after the wait shows it again")
    p.Signals.setClock(function() return p.manual.nativeRead.read(e.GetTime) end)
end

-- A secret panel is left alone.
local nodes=#s.nodes
check(pcall(e[TIP],s.secret,1) and #s.nodes==nodes,"a hidden panel does not raise and builds nothing")
do
    local flagged=e.CreateFrame("Frame")
    local before=#s.nodes
    local issecrettable=e.issecrettable
    e.issecrettable=function(value) return value==flagged end
    local ok=pcall(e[TIP],flagged,1)
    e.issecrettable=issecrettable
    check(ok and #s.nodes==before and ours(s,flagged)==nil,"a table the client flags secret builds nothing and does not raise")
    w.hover(1)
    check(lines(s,w)~=nil,"and the next normal hover works")
end

-- A panel we cannot hook gets no frame for that hover, and nothing raises.
do
    local reported={}
    s.errorHandler=function(err) reported[#reported+1]=err end
    local stuck=e.CreateFrame("Frame")
    stuck.HookScript=function() error("no hook",0) end
    check(pcall(e[TIP],stuck,1),"a failing HookScript does not raise into Blizzard's update")
    check(#reported==0 and ours(s,stuck)==nil,"and builds nothing, reports nothing")
    s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
end

-- A build that throws leaves the panel unhooked; the retry builds one frame and hooks once.
do
    local fresh=e.CreateFrame("Frame")
    local hooks=0
    local hookScript=fresh.HookScript
    fresh.HookScript=function(self,...) hooks=hooks+1; return hookScript(self,...) end
    local label=p.Label
    local calls=0
    p.Label=function(...) calls=calls+1; if calls==1 then error("boom",0) end return label(...) end
    local frames=0
    local createFrame=e.CreateFrame
    e.CreateFrame=function(...) frames=frames+1; return createFrame(...) end
    s.errorHandler=function() end
    pcall(e[TIP],fresh,1)
    check(hooks==0,"a throwing build hooks nothing")
    pcall(e[TIP],fresh,1)
    p.Label=label
    e.CreateFrame=createFrame
    s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
    check(hooks==1 and ours(s,fresh)~=nil,"the retry hooks once and shows the panel")
    check(frames==2,"one frame orphaned by the throw, one built by the retry, none per later hover")
end

-- A match without reasons is a line without the ": ..." tail.
do
    local lookups=p.LfgHighlight.lookups
    p.LfgHighlight.lookups=function() return {personal=function(name) if name=="Nora Quill" then return {} end end} end
    L.listing(s,20,"Nora Quill",{})
    w.hover(20)
    p.LfgHighlight.lookups=lookups
    check(lines(s,w)=="Leader · Nora Quill","a match with no reasons has no \": \" tail")
end

-- Without Blizzard's hover function only the panel is off: the row highlight still hooks.
do
    local p2,s2,e2=T.H.fresh(root,nil,nil,{region=3,time=100})
    local w2=fakes(e2,false)
    check(pcall(s2.event,s2,"ADDON_LOADED","WhoWho") and p2.initialized,"no hover function: boot carries on")
    assert(p2.manual.save(nil,"blacklist","Veyra Ashfall","",nil,{"fraud"}))
    check(w2.rowHooks==1 and w2.tipHooks==0,"the row update is hooked, the hover panel is not")
    L.listing(s2,1,"Veyra Ashfall",{})
    local row=e2.CreateFrame("Button"); row.resultID=1
    e2.LFGBrowseSearchEntry_Update(row)
    local painted
    for _,child in ipairs(row.children) do if child.kind=="Texture" and child.shown then painted=true end end
    check(painted,"the row highlight still paints")
end

-- Setting: off hides a shown panel at once and keeps it hidden; on shows it at the next hover.
do
    p.Toggle(); p.Shell.window:Show(); p.Shell.nav.settings:Click()
    local toggle=p.Shell.lfgHighlight
    L.listing(s,1,"Guild Person",{"Veyra Ashfall"})
    w.hover(1)
    check(lines(s,w)~=nil and p.db.lfgHighlight==true,"setup: on by default, the panel shows")
    toggle:Click()
    check(p.db.lfgHighlight==false and lines(s,w)==nil,"off hides the shown panel at once")
    w.hover(1)
    check(lines(s,w)==nil,"a hover while off shows no panel")
    toggle:Click()
    check(p.db.lfgHighlight==true,"the row turns the setting on again")
    w.hover(1)
    check(lines(s,w)~=nil,"on shows the panel at the next hover")
end

-- French: the strings exist and the panel uses them.
do
    check(p.localeFr["Leader"]=="Chef" and p.localeFr["Member"]=="Membre" and p.localeFr["+%d more"]=="+%d autres","the French entries exist")
    local p2,s2,e2=T.H.fresh(root,nil,nil,{region=3,time=100})
    e2.GetLocale=function() return "frFR" end
    local w2=fakes(e2,true)
    s2:event("ADDON_LOADED","WhoWho")
    assert(p2.manual.save(nil,"blacklist","Veyra Ashfall","",nil,{"fraud"}))
    for i=2,7 do assert(p2.manual.save(nil,"blacklist",names[i],"",nil,{"other"})) end
    L.listing(s2,1,"Veyra Ashfall",{"Test Bbb","Test Ccc","Test Ddd","Test Eee","Test Fff","Test Ggg"})
    w2.hover(1)
    local text=lines(s2,w2)
    check(text:match("^Chef · Veyra Ashfall: Arnaque / fraude\nMembre · Test Bbb: Autre\n") and text:match("\n%+2 autres$"),"the panel lines are French")
    L.listing(s2,2,"Veyra Ashfall",{"Test Bbb","Test Ccc","Test Ddd","Test Eee","Test Fff"})
    w2.hover(2)
    check(lines(s2,w2):match("\n%+1 autre$"),"one more match reads \"+1 autre\" in French")
    check(p2.L("Group browser")=="Recherche de groupe" and p2.L("Highlight blacklisted players in the group browser")=="Surligner les joueurs de la liste noire dans la recherche de groupe","the settings band and row read French")
end

print("RESULT lfg-panel simulated "..T.count().." passed")
