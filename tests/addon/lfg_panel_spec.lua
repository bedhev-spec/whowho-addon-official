-- Group browser hover tooltip: our red Blacklist and green Friend lines inside Blizzard's tooltip, sizing, cap, hiding, no field on Blizzard's frame. Simulated client; no taint proof.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
local L=dofile(root.."/tests/addon/lfg_support.lua")()
local check=T.check
local BROWSER,TIP="Blizzard_GroupFinder_VanillaStyle","LFGBrowseSearchEntryTooltip_UpdateAndShow"

-- Fakes for Blizzard's browser: hooksecurefunc for both targets (a missing target raises, as in the client) and a hover tooltip.
-- Blizzard's function sets the size from scratch on every call, as the client does.
local WIDTH,HEIGHT=210,137
local function fakes(e,withTip)
    local w={rowHooks=0,tipHooks=0}
    e.hooksecurefunc=function(name,fn)
        if name~="LFGBrowseSearchEntry_Update" and name~=TIP then return end
        local original=assert(e[name],"hooksecurefunc: no such function "..name)
        if name==TIP then w.tipHooks=w.tipHooks+1 else w.rowHooks=w.rowHooks+1 end
        e[name]=function(...) original(...); fn(...) end
    end
    e.LFGBrowseSearchEntry_Update=function() end
    w.tipWidth=WIDTH
    if withTip~=false then e[TIP]=function(self) if self.Show then self:SetWidth(w.tipWidth); self:SetHeight(HEIGHT); self:Show() end end end
    w.panel=e.CreateFrame("Frame")
    w.panel:SetSize(WIDTH,HEIGHT)
    w.panel:Hide()
    function w.hover(id) e[TIP](w.panel,id) end
    return w
end

local function keys(t)
    local list={}
    for key in pairs(t) do list[#list+1]=tostring(key) end
    table.sort(list)
    return table.concat(list,",")
end
-- Our frame is the child of Blizzard's tooltip; its text is the single FontString.
local function ours(_,panel)
    for _,node in ipairs(panel.children) do
        if node.kind=="Frame" then
            for _,child in ipairs(node.children) do if child.kind=="FontString" then return node,child end end
        end
    end
end
local function lines(s,w)
    local frame,label=ours(s,w.panel)
    if not frame or not frame.shown then return nil end
    return label:GetText()
end
local function red(text) return "|cffe03c31"..text.."|r" end
local function green(text) return "|cff2ab647"..text.." - Friend|r" end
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
p.Signals.limits.text,p.Signals.limits.total=math.huge,math.huge -- these cases pin the waits; the session budget has its own spec
local w=fakes(e,true)
s:event("ADDON_LOADED",BROWSER)
check(w.rowHooks==1 and w.tipHooks==1,"the browser's addon loads: the row update and the hover panel are each hooked once")
T.add(c,"Veyra Ashfall",nil,"note",{"fraud"})
T.add(c,"Doran Vale",nil,"note",{"spam"})
assert(p.manual.save(nil,"friend","Mira Stone","",nil))
local before=keys(w.panel)

-- Lines and order: Blacklist first in listing order, both sources, "Name - first reason +N" in red; then the Friend, "Name - Friend", in green.
L.listing(s,1,"Guild Person",{"Veyra Ashfall","Mira Stone","Ari North","Doran Vale"})
w.hover(1)
check(lines(s,w)==red("Guild Person - Scam / trade fraud +1").."\n"..red("Veyra Ashfall - Scam / trade fraud").."\n"..red("Doran Vale - Spam / advertising").."\n"..green("Mira Stone"),
    "Blacklist first in listing order, Guild and Personal, first reason then +N, red; the Friend after them, green with the word; an unknown name gets no line")
local frame,label=ours(s,w.panel)
check(frame.parent==w.panel and frame.allPoints==w.panel,"our frame is a child of Blizzard's tooltip and covers it")
check(frame.mouseEnabled~=true and not frame.scripts.OnEnter,"our frame takes no mouse: Blizzard's tooltip keeps its hover")
check(label.points[1][1]=="BOTTOMLEFT" and label.points[1][2]==w.panel and label.points[1][4]==11 and label.points[1][5]==10,"the lines sit at the bottom of the tooltip")

-- Size: Blizzard's size plus our lines; width follows the lines when they are wider.
check(w.panel.height==HEIGHT+label:GetStringHeight()+6,"the tooltip grows by the lines' height and a gap")
check(w.panel.width==math.max(WIDTH,label:GetWidth()+22),"the tooltip is at least as wide as the lines and their sides")
check(label:GetWidth()==math.min(math.ceil(label:GetStringWidth())+2,380),"the label is its text's width plus 2, at most 380")
local tall=w.panel.height

-- A tooltip already wider than our lines keeps its width; a wide one is never shrunk to the lines.
do
    w.tipWidth=400
    L.listing(s,31,"Doran Vale",{})
    w.hover(31)
    local _,short=ours(s,w.panel)
    check(short:GetWidth()+22<400,"setup: the lines are narrower than the tooltip")
    check(w.panel.width==400 and w.panel.height==HEIGHT+short:GetStringHeight()+6,"a wider tooltip keeps Blizzard's width; the height still grows")
    w.tipWidth=WIDTH
    w.hover(1)
end
-- The label is measured at its natural width, whatever width the previous hover left on it.
do
    local measured={}
    local getWidth=label.GetStringWidth
    label.GetStringWidth=function(self) measured[#measured+1]=self:GetWidth(); return getWidth(self) end
    w.hover(1)
    label.GetStringWidth=nil
    check(label:GetWidth()>0 and measured[1]==0,"the previous width is cleared before the text is measured")
end

-- A second hover on another listing replaces the lines; the size is rebuilt from Blizzard's, never piled up.
L.listing(s,2,"Doran Vale",{})
w.hover(2)
check(lines(s,w)==red("Doran Vale - Spam / advertising"),"a second hover replaces the lines: no stale line")
check(ours(s,w.panel)==frame,"the same frame is reused")
check(w.panel.height<tall and w.panel.height==HEIGHT+label:GetStringHeight()+6,"the tooltip shrinks to the shorter text")
w.hover(1)
check(w.panel.height==tall,"and grows back to the longer text")
for _=1,5 do w.hover(1) end
check(w.panel.height==tall and #w.panel.points==0,"many hovers add nothing and anchor nothing")
-- The text is cleared before it is set again, so the client lays it out again.
local sets={}
local setText=label.SetText
label.SetText=function(self,v,...) sets[#sets+1]=v; return setText(self,v,...) end
w.hover(1)
check(#sets==4 and sets[1]=="" and sets[2]==label:GetText() and sets[3]=="" and sets[4]==sets[2],"the same text is cleared before each set")
label.SetText=nil

-- A tooltip we cannot read the size of is left alone, and our lines are hidden.
do
    w.hover(1)
    local frameBefore=frame.shown
    w.panel.GetHeight=function() return s.secret end
    e[TIP](w.panel,1)
    w.panel.GetHeight=nil
    check(frameBefore and not frame.shown and w.panel.height==HEIGHT and w.panel.width==WIDTH,"a secret size: no lines, Blizzard's size untouched")
    w.panel.GetWidth=function() return nil end
    e[TIP](w.panel,1)
    w.panel.GetWidth=nil
    check(not frame.shown and w.panel.height==HEIGHT,"a missing size: the same")
    w.hover(1)
    check(frame.shown and w.panel.height==tall,"the next readable hover shows the lines again")
end

-- Nothing without a match, and nothing for a delisted, own, secret or missing listing: a shown frame is hidden.
-- The tooltip keeps Blizzard's size when it is shown for a clean row.
L.listing(s,3,"Ari North",{"Nora Quill"})
L.listing(s,5,"Veyra Ashfall",{"Doran Vale"},{isDelisted=true})
L.listing(s,6,"Veyra Ashfall",{"Doran Vale"},{hasSelf=true})
s.listings[7]={info=s.secret}
local cases={{3,"a listing without a match"},{5,"a delisted listing"},{6,"the user's own listing"},{7,"a secret listing"},{99,"a missing listing"},{s.secret,"a hidden result id"},{nil,"no result id"}}
for _,case in ipairs(cases) do
    w.hover(1)
    check(lines(s,w)~=nil,"setup: shown before "..case[2])
    w.hover(case[1])
    check(lines(s,w)==nil and w.panel.height==HEIGHT and w.panel.width==WIDTH,case[2].." shows nothing, hides the lines and leaves Blizzard's size")
end
w.hover(1)
check(lines(s,w)~=nil,"a listing with a match shows after all of them")
-- A row that turns from blacklisted to clean under the same hover loses its lines.
do
    L.listing(s,30,"Doran Vale",{})
    w.hover(30)
    check(lines(s,w)~=nil,"setup: lines for a blacklisted listing")
    L.listing(s,30,"Ari North",{})
    w.hover(30)
    check(lines(s,w)==nil and w.panel.height==HEIGHT,"the same id, now clean: no lines")
end
do
    local issecretvalue=e.issecretvalue
    e.issecretvalue=function(v) return v==1 or issecretvalue(v) end
    w.hover(1)
    e.issecretvalue=issecretvalue
    check(lines(s,w)==nil,"a result id the client flags secret shows nothing and hides the lines")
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
check(lines(s,w):sub(1,#red("Test Aaa - Other")+1+#red("Test Bbb - Other"))==red("Test Aaa - Other").."\n"..red("Test Bbb - Other"),"the capped list keeps the listing order")
w.hover(1)
check(count(lines(s,w))==4,"a shorter list after a capped one has no leftover line")

-- The cap counts both kinds; Blacklist lines come first, so the cap drops Friends before a Blacklist player.
for _,name in ipairs({"Nina Fox","Omar Wren","Pia Dane","Quin Hale"}) do assert(p.manual.save(nil,"friend",name,"",nil)) end
L.listing(s,13,"Mira Stone",{"Nina Fox","Omar Wren","Pia Dane","Test Aaa","Test Bbb"})
w.hover(13)
check(lines(s,w)==red("Test Aaa - Other").."\n"..red("Test Bbb - Other").."\n"..green("Mira Stone").."\n"..green("Nina Fox").."\n"..green("Omar Wren").."\n+1 more",
    "six matches of both kinds: five lines, Blacklist first, then \"+1 more\"")
L.listing(s,14,"Mira Stone",{"Ari North","Nina Fox"})
w.hover(14)
check(lines(s,w)==green("Mira Stone").."\n"..green("Nina Fox"),"Friends only: green \"Name - Friend\" lines, no reason, in listing order")
check(w.panel.height==HEIGHT+select(2,ours(s,w.panel)):GetStringHeight()+6,"the tooltip grows for Friend lines too")
L.listing(s,15,"Test Aaa",{"Test Bbb","Test Ccc","Test Ddd","Test Eee","Test Fff","Mira Stone"})
w.hover(15)
check(not lines(s,w):find("Mira",1,true) and lines(s,w):match("\n%+2 more$"),"a Friend past the cap is dropped, never a Blacklist player")

-- A long list wraps at the cap width instead of growing without limit.
local capped=ours(s,w.panel)
w.hover(12)
check(w.panel.width<=380+22,"the tooltip width stays capped")

-- Nothing hooked on the tooltip itself; no field written on Blizzard's frame.
for _=1,5 do w.hover(1); w.hover(3) end
check(w.panel.hooks==nil and next(w.panel.scripts)==nil,"no script is hooked or set on Blizzard's tooltip")
check(keys(w.panel)==before,"no field is written on Blizzard's tooltip")

-- A failing read does not raise into Blizzard's chain: reported, and our lines are hidden.
do
    local reported={}
    s.errorHandler=function(err) reported[#reported+1]=err end
    local read=p.LfgRead.listing
    w.hover(1)
    check(lines(s,w)~=nil,"setup: our frame shows before the failing hover")
    p.LfgRead.listing=function() error("boom",0) end
    check(pcall(e[TIP],w.panel,1),"a failing read does not raise into Blizzard's update")
    check(#reported==1 and tostring(reported[1]):find("boom",1,true),"the failure reaches the error handler")
    check(lines(s,w)==nil,"and the tooltip is not left showing the previous lines")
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

-- A secret tooltip is left alone.
local nodes=#s.nodes
check(pcall(e[TIP],s.secret,1) and #s.nodes==nodes,"a hidden tooltip does not raise and builds nothing")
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

-- A build that throws leaves the tooltip's size alone; the retry builds one frame and sizes it once.
do
    local fresh=e.CreateFrame("Frame")
    fresh:SetSize(WIDTH,HEIGHT)
    local label=p.Label
    local calls=0
    p.Label=function(...) calls=calls+1; if calls==1 then error("boom",0) end return label(...) end
    local frames=0
    local createFrame=e.CreateFrame
    e.CreateFrame=function(...) frames=frames+1; return createFrame(...) end
    s.errorHandler=function() end
    pcall(e[TIP],fresh,1)
    check(fresh.width==WIDTH and fresh.height==HEIGHT,"a throwing build leaves the tooltip's size alone")
    pcall(e[TIP],fresh,1)
    p.Label=label
    e.CreateFrame=createFrame
    s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
    check(ours(s,fresh)~=nil and fresh.height>HEIGHT,"the retry shows our lines")
    check(frames==2,"one frame orphaned by the throw, one built by the retry, none per later hover")
end

-- A match without reasons is a line without the " - ..." tail.
do
    local lookups=p.LfgHighlight.lookups
    p.LfgHighlight.lookups=function() return {personal=function(name) if name=="Nora Quill" then return "blacklist",{} end end} end
    L.listing(s,20,"Nora Quill",{})
    w.hover(20)
    p.LfgHighlight.lookups=lookups
    check(lines(s,w)==red("Nora Quill"),"a match with no reasons has no \" - \" tail")
end

-- Without Blizzard's hover function only the tooltip lines are off: the row highlight still hooks.
do
    local p2,s2,e2=T.H.fresh(root,nil,nil,{region=3,time=100})
    p2.Signals.limits.text,p2.Signals.limits.total=math.huge,math.huge -- these cases pin the waits; the session budget has its own spec
    local w2=fakes(e2,false)
    check(pcall(s2.event,s2,"ADDON_LOADED","WhoWho") and p2.initialized,"no hover function: boot carries on")
    assert(p2.manual.save(nil,"blacklist","Veyra Ashfall","",nil,{"fraud"}))
    check(w2.rowHooks==1 and w2.tipHooks==0,"the row update is hooked, the hover tooltip is not")
    L.listing(s2,1,"Veyra Ashfall",{})
    local row=e2.CreateFrame("Button"); row.resultID=1
    e2.LFGBrowseSearchEntry_Update(row)
    local painted=0
    for _,child in ipairs(row.children) do if child.kind=="Texture" and child.shown then painted=painted+1 end end
    check(painted==2,"the row highlight still paints")
end

-- A data change under an open tooltip updates our lines for its listing without a new hover; a hidden tooltip is left alone.
do
    L.listing(s,40,"Lane Hart",{"Mira Stone"})
    L.listing(s,41,"Mira Stone",{})
    w.hover(40)
    check(lines(s,w)==green("Mira Stone") and w.panel.height>HEIGHT,"setup: the open tooltip shows the Friend line")
    local _,own=ours(s,w.panel)
    T.add(c,"Lane Hart",nil,"note",{"other"})
    check(lines(s,w)==red("Lane Hart - Other").."\n"..green("Mira Stone"),"a name blacklisted under the open tooltip: the lines follow without a hover")
    check(w.panel.height==HEIGHT+own:GetStringHeight()+6,"and the size is rebuilt from Blizzard's, not added to ours")
    for _,name in ipairs({"bookChanged","guildChanged","bookChanged"}) do p.Signals.emit(name) end
    check(w.panel.height==HEIGHT+own:GetStringHeight()+6,"more signals add nothing to the size")
    -- The refresh follows the listing of the last Blizzard show.
    w.hover(41)
    p.Signals.emit("bookChanged")
    check(lines(s,w)==green("Mira Stone"),"another listing hovered: the refresh keeps that listing")
    w.hover(40)
    -- The name leaves the Blacklist (the listing changes under the same id): lines and size go.
    L.listing(s,40,"Ari North",{})
    p.Signals.emit("bookChanged")
    check(lines(s,w)==nil and w.panel.height==HEIGHT and w.panel.width==WIDTH,"a listing that no longer matches: the lines hide and Blizzard's size is back")
    -- The setting off keeps the lines hidden through a data change.
    L.listing(s,40,"Lane Hart",{})
    w.hover(40)
    check(lines(s,w)~=nil,"setup: lines for the listing")
    p.db.lfgHighlight=false
    p.Signals.emit("bookChanged")
    check(lines(s,w)==nil and w.panel.height==HEIGHT,"setting off: a data change shows no lines and restores the size")
    p.db.lfgHighlight=true
    -- A hidden tooltip shows nothing: no lines, no size change, and the next hover works.
    w.hover(40)
    w.panel:Hide()
    L.listing(s,40,"Veyra Ashfall",{})
    local panelHeight,shows,show=w.panel.height,0,p.LfgPanel.show
    p.LfgPanel.show=function(tooltip,...) if tooltip==w.panel then shows=shows+1 end return show(tooltip,...) end
    p.Signals.emit("bookChanged")
    p.LfgPanel.show=show
    check(shows==0 and w.panel.height==panelHeight,"a hidden tooltip: the data change shows no panel")
    w.hover(40)
    check(lines(s,w)==red("Veyra Ashfall - Scam / trade fraud"),"and the next Blizzard show works")
    -- A failing refresh is reported, not raised, and hides our lines and the room they took.
    local reported={}
    s.errorHandler=function(err) reported[#reported+1]=err end
    local read=p.LfgRead.listing
    p.LfgRead.listing=function() error("boom",0) end
    check(pcall(p.Signals.emit,"bookChanged"),"a failing refresh does not raise out of the signal")
    p.LfgRead.listing=read
    s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
    check(#reported>=1 and tostring(reported[1]):find("boom",1,true) and lines(s,w)==nil,"the failure is reported and the stale lines are hidden")
    check(w.panel.height==HEIGHT and w.panel.width==WIDTH,"and the tooltip is back to Blizzard's size")
    p.Signals.emit("bookChanged")
    check(lines(s,w)~=nil and w.panel.height==HEIGHT+select(2,ours(s,w.panel)):GetStringHeight()+6,"the next signal shows them again, the size still built from Blizzard's")
    -- A refresh rebuilds from the stored base: a size the client cannot read does not hide the lines or leave the room behind.
    L.listing(s,40,"Veyra Ashfall",{"Doran Vale"})
    w.panel.GetHeight=function() return s.secret end
    p.Signals.emit("bookChanged")
    w.panel.GetHeight=nil
    check(lines(s,w)==red("Veyra Ashfall - Scam / trade fraud")..string.char(10)..red("Doran Vale - Spam / advertising") and w.panel.height==HEIGHT+select(2,ours(s,w.panel)):GetStringHeight()+6,
        "an unreadable size on a refresh: the lines follow, sized from the stored base")
    L.listing(s,40,"Ari North",{})
    w.panel.GetHeight=function() return s.secret end
    p.Signals.emit("bookChanged")
    w.panel.GetHeight=nil
    check(lines(s,w)==nil and w.panel.height==HEIGHT,"an unreadable size on a refresh to no lines: Blizzard's size is back")
end

-- A new hover on a tooltip of another size forgets the old base: the next refresh builds on the new Blizzard size.
do
    local function sized(width) w.tipWidth=width; return width end
    L.listing(s,50,"Veyra Ashfall",{})
    L.listing(s,51,"Ari North",{})
    sized(500)
    w.hover(50)
    check(lines(s,w)~=nil and w.panel.width==500,"setup: lines at Blizzard's width 500")
    sized(450)
    w.hover(51)
    check(lines(s,w)==nil and w.panel.width==450,"setup: a listing without a match at Blizzard's width 450")
    L.listing(s,51,"Veyra Ashfall",{})
    p.Signals.emit("bookChanged")
    check(lines(s,w)~=nil and w.panel.width==450,"the refresh builds on width 450, not on the stale 500")
    L.listing(s,51,"Ari North",{})
    p.Signals.emit("bookChanged")
    check(lines(s,w)==nil and w.panel.width==450 and w.panel.height==HEIGHT,"and gives 450 back when the lines go")
    w.tipWidth=WIDTH
end

-- Setting: off hides shown lines at once and keeps them hidden; on shows them at the next hover.
do
    p.Toggle(); p.Shell.window:Show(); p.Shell.nav.settings:Click()
    local toggle=p.Shell.lfgHighlight
    L.listing(s,1,"Guild Person",{"Veyra Ashfall"})
    w.hover(1)
    check(lines(s,w)~=nil and p.db.lfgHighlight==true,"setup: on by default, the lines show")
    toggle:Click()
    check(p.db.lfgHighlight==false and lines(s,w)==nil,"off hides the shown lines at once")
    w.hover(1)
    check(lines(s,w)==nil,"a hover while off shows no lines")
    toggle:Click()
    check(p.db.lfgHighlight==true,"the row turns the setting on again")
    w.hover(1)
    check(lines(s,w)~=nil,"on shows the lines at the next hover")
end

-- French: the strings exist and the panel uses them.
do
    check(p.localeFr["Leader"]==nil and p.localeFr["Member"]==nil and p.localeFr["+%d more"]=="+%d autres","the French entries exist, the old Leader and Member are gone")
    local p2,s2,e2=T.H.fresh(root,nil,nil,{region=3,time=100})
    p2.Signals.limits.text,p2.Signals.limits.total=math.huge,math.huge -- these cases pin the waits; the session budget has its own spec
    e2.GetLocale=function() return "frFR" end
    local w2=fakes(e2,true)
    s2:event("ADDON_LOADED","WhoWho")
    assert(p2.manual.save(nil,"blacklist","Veyra Ashfall","",nil,{"fraud"}))
    for i=2,7 do assert(p2.manual.save(nil,"blacklist",names[i],"",nil,{"other"})) end
    L.listing(s2,1,"Veyra Ashfall",{"Test Bbb","Test Ccc","Test Ddd","Test Eee","Test Fff","Test Ggg"})
    w2.hover(1)
    local text=lines(s2,w2)
    check(text:sub(1,#red("Veyra Ashfall - Arnaque / fraude")+1+#red("Test Bbb - Autre"))==red("Veyra Ashfall - Arnaque / fraude").."\n"..red("Test Bbb - Autre") and text:match("\n%+2 autres$"),"the tooltip lines are French")
    L.listing(s2,2,"Veyra Ashfall",{"Test Bbb","Test Ccc","Test Ddd","Test Eee","Test Fff"})
    w2.hover(2)
    check(lines(s2,w2):match("\n%+1 autre$"),"one more match reads \"+1 autre\" in French")
    assert(p2.manual.save(nil,"friend","Mira Stone","",nil))
    L.listing(s2,3,"Mira Stone",{})
    w2.hover(3)
    check(lines(s2,w2)=="|cff2ab647Mira Stone - Ami|r","the Friend line ends in the French word")
    check(p2.L("Group browser")=="Recherche de groupe" and p2.L("Highlight Friends and blacklisted players in the group browser")=="Surligner les amis et les joueurs de la liste noire dans la recherche de groupe","the settings band and row read French")
end

-- German: our own strings, and each line stays one line inside the 380 px cap.
do
    local p3,s3,e3=T.H.fresh(root,nil,nil,{region=3,time=100})
    p3.Signals.limits.text,p3.Signals.limits.total=math.huge,math.huge
    e3.GetLocale=function() return "deDE" end
    local w3=fakes(e3,true)
    s3:event("ADDON_LOADED","WhoWho")
    assert(p3.manual.save(nil,"blacklist","Veyra Ashfall","",nil,{"fraud"}))
    for i=2,7 do assert(p3.manual.save(nil,"blacklist",names[i],"",nil,{"other"})) end
    local function fit(id,members,last)
        L.listing(s3,id,"Veyra Ashfall",members)
        w3.hover(id)
        local text=lines(s3,w3)
        check(text:sub(-#last-1)=="\n"..last,"German last line: "..last)
        local _,label=ours(s3,w3.panel)
        local size=select(2,label:GetFont())
        for line in (text.."\n"):gmatch("([^\n]*)\n") do
            local _,chars=line:gsub("|cff%x%x%x%x%x%x",""):gsub("|r",""):gsub("[^\128-\191]","")
            check(chars*size*.56<=380,"German tooltip line fits: "..line)
        end
    end
    fit(1,{"Test Bbb","Test Ccc","Test Ddd","Test Eee","Test Fff","Test Ggg"},p3.L("+%d more",2))
    fit(2,{"Test Bbb","Test Ccc","Test Ddd","Test Eee","Test Fff"},p3.L("+1 more"))
end

print("RESULT lfg-panel simulated "..T.count().." passed")
