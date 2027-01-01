-- Group browser hover tooltip: which listing our lines follow (LfgHighlight's shown state) across hover, data change, setting and failure. Simulated client; no taint proof.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
local L=dofile(root.."/tests/addon/lfg_support.lua")()
local check=T.check
local BROWSER,TIP="Blizzard_GroupFinder_VanillaStyle","LFGBrowseSearchEntryTooltip_UpdateAndShow"
local WIDTH,HEIGHT=210,137

local b=T.bus()
local c=b:client("Spec User",{shared={version=1,scopes={}}})
b:advance(5)
local p,s,e=c.p,c.s,c.e
e.hooksecurefunc=function(name,fn)
    if name~="LFGBrowseSearchEntry_Update" and name~=TIP then return end
    local original=assert(e[name],"hooksecurefunc: no such function "..name)
    e[name]=function(...) original(...); fn(...) end
end
e.LFGBrowseSearchEntry_Update=function() end
e[TIP]=function(self) self:SetWidth(WIDTH); self:SetHeight(HEIGHT); self:Show() end
local panel=e.CreateFrame("Frame")
panel:SetSize(WIDTH,HEIGHT)
panel:Hide()
local function hover(id) e[TIP](panel,id) end
s:event("ADDON_LOADED",BROWSER)
T.add(c,"Veyra Ashfall",nil,"note",{"fraud"})
assert(p.manual.save(nil,"friend","Mira Stone","",nil))

-- Our frame is the child of Blizzard's tooltip; the text is shown only while that frame is.
local function lines()
    for _,node in ipairs(panel.children) do
        if node.kind=="Frame" and node.shown then
            for _,child in ipairs(node.children) do if child.kind=="FontString" then return child:GetText() end end
        end
    end
end
local function label()
    for _,node in ipairs(panel.children) do
        for _,child in ipairs(node.children or {}) do if child.kind=="FontString" then return child end end
    end
end
local function exact(text) return lines()==text and panel.height==HEIGHT+label():GetStringHeight()+6 end
local function red(text) return "|cffe03c31"..text.."|r" end
local function green(text) return "|cff2ab647"..text.." - Friend|r" end
local function failing(fn)
    local reported={}
    s.errorHandler=function(err) reported[#reported+1]=err end
    local read=p.LfgRead.listing
    p.LfgRead.listing=function() error("boom",0) end
    fn()
    p.LfgRead.listing=read
    s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
    return reported
end
s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end

L.listing(s,1,"Veyra Ashfall",{"Veyra Ashfall"})
L.listing(s,2,"Clean Person",{"Clean Person"})
L.listing(s,3,"Mira Stone",{"Mira Stone"})

-- Hover: a Blacklist listing shows its lines, a clean one none, and the lines follow each hover.
hover(1)
check(lines()==red("Veyra Ashfall - Scam / trade fraud") and panel.height>HEIGHT,"a Blacklist listing shows its line and grows the tooltip")
hover(2)
check(lines()==nil and panel.height==HEIGHT,"a clean listing shows no line and keeps Blizzard's size")
hover(3)
check(lines()==green("Mira Stone"),"a Friend listing shows its green line")

-- Data change under an open tooltip: the lines follow the listing of the last show.
hover(2)
T.add(c,"Clean Person",nil,"note",{"other"})
check(lines()==red("Clean Person - Other"),"a clean listing hovered, then its name blacklisted: the lines appear without a hover")
hover(1)
p.Signals.emit("bookChanged")
check(lines()==red("Veyra Ashfall - Scam / trade fraud"),"a data change keeps the hovered listing, not an earlier one")
hover(2)
hover(1)
L.listing(s,1,"Doran Vale",{})
p.Signals.emit("bookChanged")
check(lines()==nil and panel.height==HEIGHT,"the hovered listing no longer matches: lines hide, Blizzard's size is back")
L.listing(s,1,"Veyra Ashfall",{"Veyra Ashfall"})

-- A hidden tooltip is not refreshed.
hover(1)
panel:Hide()
L.listing(s,1,"Doran Vale",{})
local shows,show=0,p.LfgPanel.show
p.LfgPanel.show=function(tooltip,...) shows=shows+1; return show(tooltip,...) end
p.Signals.emit("bookChanged")
p.LfgPanel.show=show
check(shows==0,"a hidden tooltip gets no panel work on a data change")
L.listing(s,1,"Veyra Ashfall",{"Veyra Ashfall"})
hover(1)
check(lines()~=nil,"and the next Blizzard show works")
check(exact(red("Veyra Ashfall - Scam / trade fraud")),"the next Blizzard show: exact line and height")

-- Setting off hides the lines at once and a data change shows none; turning it on shows them again.
p.db.lfgHighlight=false
p.LfgHighlight.refresh()
check(lines()==nil,"setting off hides the lines at once")
p.Signals.emit("bookChanged")
check(lines()==nil,"a data change with the setting off shows no line")
hover(1)
check(lines()==nil,"a hover with the setting off shows no line")
p.db.lfgHighlight=true
p.LfgHighlight.refresh()
check(lines()~=nil,"setting back on: the open tooltip's lines return on the next refresh")
check(exact(red("Veyra Ashfall - Scam / trade fraud")),"setting back on: exact line and height")
hover(2)
p.db.lfgHighlight=false
p.LfgHighlight.refresh()
p.db.lfgHighlight=true
hover(1)
check(lines()~=nil,"a hover after on again shows the lines")
check(exact(red("Veyra Ashfall - Scam / trade fraud")),"a hover after on again: exact line and height")

-- A failing hover: reported, our lines hidden, the next hover works.
hover(1)
local reported=failing(function() check(pcall(e[TIP],panel,1),"a failing read does not raise into Blizzard's chain") end)
check(#reported==1 and tostring(reported[1]):find("boom",1,true),"the failure is reported once")
check(lines()==nil and panel.height==HEIGHT,"and the lines are hidden with Blizzard's size left")
hover(1)
check(lines()~=nil,"the next hover shows the lines again")
-- The error undo forgets the listing it failed on: a throw on another listing, then a data change, draws nothing.
hover(1)
p.Signals.setClock(function() return 3000 end)
failing(function() pcall(e[TIP],panel,3) end)
p.Signals.emit("bookChanged")
check(lines()==nil and panel.height==HEIGHT,"a failing hover on another listing: a data change then draws no lines and keeps Blizzard's size")
p.Signals.setClock(function() return 3100 end)
hover(1)
p.Signals.setClock(function() return p.manual.nativeRead.read(e.GetTime) end)

-- A failing refresh: reported, lines and their room are gone, the next data change shows them again.
reported=failing(function() check(pcall(p.Signals.emit,"bookChanged"),"a failing refresh does not raise out of the signal") end)
check(#reported>=1 and lines()==nil and panel.height==HEIGHT,"a failing refresh is reported and hides the lines and their room")
p.Signals.emit("bookChanged")
check(lines()~=nil,"the next data change shows them again")

-- showPanel forgets the old listing for an id that is not a readable number: a data change then redraws nothing.
for _,case in ipairs({{"a hidden id",s.secret},{"a non-number id","7"},{"no id",nil}}) do
    hover(1)
    check(exact(red("Veyra Ashfall - Scam / trade fraud")),"setup: lines for listing 1 before "..case[1])
    hover(case[2])
    L.listing(s,1,"Veyra Ashfall",{"Veyra Ashfall"})
    -- matches() and readable() already give no lines for such an id, so the only trace of a kept id is refresh work on the tooltip.
    local shows,show=0,p.LfgPanel.show
    p.LfgPanel.show=function(tooltip,...) if tooltip==panel then shows=shows+1 end return show(tooltip,...) end
    p.Signals.emit("bookChanged")
    p.LfgPanel.show=show
    check(lines()==nil and panel.height==HEIGHT,case[1]..": a data change does not redraw the old listing")
    check(shows==0,case[1]..": and the tooltip follows no listing, so a data change does no panel work on it")
end

-- A number the client flags secret is not kept either: once readable again, a data change must not draw it.
do
    hover(2)
    local flagged=e.issecretvalue
    e.issecretvalue=function(v) return v==1 or flagged(v) end
    hover(1)
    e.issecretvalue=flagged
    p.Signals.emit("bookChanged")
    check(lines()==nil and panel.height==HEIGHT,"a secret numeric id is not kept: a later data change draws nothing")
end

-- Back-off: two throws put the guard to sleep; a hover on a clean listing then is skipped, and a data change must not redraw listing 1.
do
    hover(1)
    p.Signals.setClock(function() return 2000 end)
    s.errorHandler=function() end
    local read=p.LfgRead.listing
    p.LfgRead.listing=function() error("boom",0) end
    e[TIP](panel,1); e[TIP](panel,1)
    p.LfgRead.listing=read
    hover(2)
    check(lines()==nil and panel.height==HEIGHT,"a clean listing hovered during back-off shows nothing")
    p.Signals.emit("bookChanged")
    check(lines()==nil and panel.height==HEIGHT,"and a data change then does not redraw the old listing's lines")
    p.Signals.setClock(function() return 2100 end)
    s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
    hover(1)
    check(exact(red("Veyra Ashfall - Scam / trade fraud")),"after the wait the hover shows its lines again")
    p.Signals.setClock(function() return p.manual.nativeRead.read(e.GetTime) end)
end

print("RESULT lfg-tooltip-state simulated "..T.count().." passed")
