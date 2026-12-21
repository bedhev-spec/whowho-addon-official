-- Group browser highlight: a red bar on each side for Blacklist players, green corner brackets for Friends, install and repaint. Simulated client; no taint proof.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
local L=dofile(root.."/tests/addon/lfg_support.lua")()
local check=T.check
local BROWSER="Blizzard_GroupFinder_VanillaStyle"

-- Fakes for Blizzard's browser: hooksecurefunc, the row update (when present), a ScrollBox over w.rows, and rows with a resultID.
local function fakes(e,withUpdate)
    local w={rows={},updates=0,hooks=0}
    e.hooksecurefunc=function(name,fn)
        -- Other modules hook other targets; only the browser's update is ours.
        if name~="LFGBrowseSearchEntry_Update" then return end
        w.hooks=w.hooks+1
        local original=e[name]
        e[name]=function(...) original(...); fn(...) end
    end
    if withUpdate then e.LFGBrowseSearchEntry_Update=function() w.updates=w.updates+1 end end
    e.LFGBrowseFrame={shown=true,IsShown=function(self) return self.shown end,ScrollBox={ForEachFrame=function(_,fn) for _,row in ipairs(w.rows) do fn(row) end end}}
    function w.row(id)
        local row=e.CreateFrame("Button")
        row.resultID=id
        w.rows[#w.rows+1]=row
        return row
    end
    return w
end

local function textures(row)
    local list={}
    for _,child in ipairs(row.children) do if child.kind=="Texture" then list[#list+1]=child end end
    return list
end
-- What is shown on the row: "none"; "red" (the two bars); "green" (the 8 bracket arms); "both"; else "other".
-- A region counts only if it is shown and in one of the two fixed colours, alpha included.
local function shade(p,row)
    local red,green,other=0,0,0
    local r,g=p.colors.lfgBlacklist,p.colors.lfgFriend
    for _,region in ipairs(textures(row)) do
        local color=region.color
        if region.shown then
            if color and color[4]==r[4] and color[1]==r[1] and color[2]==r[2] and color[3]==r[3] then red=red+1
            elseif color and color[4]==g[4] and color[1]==g[1] and color[2]==g[2] and color[3]==g[3] then green=green+1
            else other=other+1 end
        end
    end
    if other>0 then return "other" end
    if red==0 and green==0 then return "none" end
    if red==2 and green==0 then return "red" end
    if red==0 and green==8 then return "green" end
    if red==2 and green==8 then return "both" end
    return "other"
end
local function keys(t)
    local list={}
    for key in pairs(t) do list[#list+1]=tostring(key) end
    table.sort(list)
    return table.concat(list,",")
end

-- Already loaded: hooked at boot, no waiter. Manual book only (no guild).
do
    local config={region=3,time=100}
    local p,s,e=T.H.fresh(root,nil,nil,config)
    p.Signals.limits.text,p.Signals.limits.total=math.huge,math.huge -- these cases pin the waits; the session budget has its own spec
    local w=fakes(e,true)
    s:event("ADDON_LOADED","WhoWho")
    check(w.hooks==1 and p.LfgHighlight.frame==nil,"the browser is already loaded: hooked at once, no waiter")
    assert(p.manual.save(nil,"blacklist","Veyra Ashfall","",nil,{"fraud"}))
    assert(p.manual.save(nil,"blacklist","Doran Vale","",nil,{"spam"}))
    assert(p.manual.save(nil,"friend","Mira Stone","",nil))
    L.listing(s,1,"Veyra Ashfall",{"Doran Vale"})
    L.listing(s,2,"Mira Stone",{"Doran Vale"})
    L.listing(s,3,"Mira Stone",{"Ari North"})
    local lead,mem,clean=w.row(1),w.row(2),w.row(3)
    for _,row in ipairs({lead,mem,clean}) do e.LFGBrowseSearchEntry_Update(row) end
    check(shade(p,lead)=="red","a blacklisted leader paints the row red")
    check(shade(p,mem)=="both","a Friend leader with a blacklisted member: red bar and green brackets")
    check(shade(p,clean)=="green","a Friend with an unknown name: green brackets only")
    L.listing(s,4,"Ari North",{"Nora Quill"})
    local plain=w.row(4)
    e.LFGBrowseSearchEntry_Update(plain)
    check(shade(p,plain)=="none" and #textures(plain)==0,"unknown names paint nothing and build nothing")
    -- Installing again, and the browser's addon loading afterwards, hook nothing more.
    p.LfgHighlight.install(); p.LfgHighlight.install()
    s:event("ADDON_LOADED",BROWSER); s:event("ADDON_LOADED",BROWSER)
    check(w.hooks==1,"install runs once however often it is called")
    -- One read and one match per paint.
    local reads,finds=0,0
    local read,find=p.LfgRead.listing,p.LfgMatch.find
    p.LfgRead.listing=function(...) reads=reads+1; return read(...) end
    p.LfgMatch.find=function(...) finds=finds+1; return find(...) end
    e.LFGBrowseSearchEntry_Update(lead)
    check(reads==1 and finds==1,"a paint reads the listing once and matches once")
    p.LfgRead.listing,p.LfgMatch.find=read,find
    check(#textures(lead)==2,"the bars are created once per row")
end

-- Loads later, with guild lookups. The waiter hooks once when Blizzard's addon loads.
local b=T.bus()
local saved={version=1,scopes={["3:101"]={["Guild Person"]={rev=0,reasonIds={"spam","fraud"}}}}}
local c=b:client("Spec User",{shared=saved})
b:advance(5)
local p,s,e=c.p,c.s,c.e
p.Signals.limits.text,p.Signals.limits.total=math.huge,math.huge -- these cases pin the waits; the session budget has its own spec
local w=fakes(e,false)
check(w.hooks==0 and p.LfgHighlight.frame~=nil and p.LfgHighlight.frame.events.ADDON_LOADED,"browser not loaded: a waiter listens for its addon")
T.add(c,"Veyra Ashfall",nil,"note",{"fraud"})
T.add(c,"Doran Vale",nil,"note",{"spam"})
e.LFGBrowseSearchEntry_Update=function() w.updates=w.updates+1 end
s:event("ADDON_LOADED","Blizzard_Other")
s:event("ADDON_LOADED",s.secret)
check(w.hooks==0,"another addon, and a hidden name, hook nothing")
s:event("ADDON_LOADED",BROWSER)
check(w.hooks==1 and not p.LfgHighlight.frame.events.ADDON_LOADED,"the browser's addon loads: hooked once, the waiter stops listening")
local frame=p.LfgHighlight.frame
frame.scripts.OnEvent(frame,"ADDON_LOADED",BROWSER)
p.LfgHighlight.install()
check(w.hooks==1,"a repeated event or install does not hook again")

-- Recycled rows, delisted, own and unreadable listings.
do
    L.listing(s,1,"Veyra Ashfall",{"Doran Vale"})
    L.listing(s,2,"Mira Stone",{"Ari North"})
    -- A Friend of this profile: listing 8 holds a Friend and a Blacklist player, listing 9 only the Friend.
    assert(c.a.save(nil,"friend","Fenn Ward","",nil))
    L.listing(s,8,"Fenn Ward",{"Veyra Ashfall"})
    L.listing(s,9,"Fenn Ward",{"Ari North"})
    local row=w.row(1)
    local before=keys(row)
    e.LFGBrowseSearchEntry_Update(row)
    check(shade(p,row)=="red","the hooked update paints the row")
    check(keys(row)==before,"no field is written on the Blizzard row")
    row.resultID=2
    e.LFGBrowseSearchEntry_Update(row)
    check(shade(p,row)=="none","a recycled row loses its overlay when the new listing has no match")
    row.resultID=1
    e.LFGBrowseSearchEntry_Update(row)
    check(shade(p,row)=="red" and #textures(row)==2,"a recycled row paints its new listing, on the same bars")
    check(keys(row)==before,"still no field written on the row after recycling")
    -- No ResultBG: the row is the anchor. Two bars, 4 px wide on the left and right edges, 12 px short at the top and the bottom.
    check(#textures(row)==2,"a Blacklist-only row builds two bars: no bracket")
    local bar,rbar=textures(row)[1],textures(row)[2]
    local first,second=bar.points[1],bar.points[2]
    check(#bar.points==2 and first[1]=="TOPLEFT" and first[2]==row and first[3]=="TOPLEFT" and first[4]==0 and first[5]==-12,"the bar starts 12 px below the top-left corner")
    check(second[1]=="BOTTOMRIGHT" and second[2]==row and second[3]=="BOTTOMLEFT" and second[4]==4 and second[5]==12,"and ends 12 px above the bottom, 4 px from the left edge: 4 px wide")
    check(bar.layer=="OVERLAY" and bar.sublevel==7,"the bar draws on overlay sublevel 7, above the row's own art")
    check(bar.color[1]==.75 and bar.color[2]==.25 and bar.color[3]==.22 and bar.color[4]==.8,"the bar is brick red at .8 alpha")
    local rfirst,rsecond=rbar.points[1],rbar.points[2]
    check(#rbar.points==2 and rfirst[1]=="TOPRIGHT" and rfirst[2]==row and rfirst[3]=="TOPRIGHT" and rfirst[4]==0 and rfirst[5]==-12,"the right bar starts 12 px below the top-right corner")
    check(rsecond[1]=="BOTTOMLEFT" and rsecond[2]==row and rsecond[3]=="BOTTOMRIGHT" and rsecond[4]==-4 and rsecond[5]==12,"and ends 12 px above the bottom, 4 px from the right edge: 4 px wide")
    check(rbar.layer==bar.layer and rbar.sublevel==bar.sublevel and rbar.color[1]==bar.color[1] and rbar.color[2]==bar.color[2] and rbar.color[3]==bar.color[3] and rbar.color[4]==bar.color[4],"the right bar has the left bar's layer and colour")
    -- A readable ResultBG is the anchor; a hidden one falls back to the row.
    local barRow=w.row(1)
    barRow.ResultBG=e.CreateFrame("Frame")
    e.LFGBrowseSearchEntry_Update(barRow)
    local lit,rlit=table.unpack(textures(barRow))
    check(lit.points[1][2]==barRow.ResultBG and lit.points[2][2]==barRow.ResultBG and rlit.points[1][2]==barRow.ResultBG and rlit.points[2][2]==barRow.ResultBG,"both bars sit on the row's ResultBG bar")
    local hiddenRow=w.row(1)
    hiddenRow.ResultBG=s.secret
    e.LFGBrowseSearchEntry_Update(hiddenRow)
    check(shade(p,hiddenRow)=="red" and textures(hiddenRow)[1].points[1][2]==hiddenRow and textures(hiddenRow)[2].points[1][2]==hiddenRow,"a hidden ResultBG falls back to the row")
    -- A bar the client flags as a secret table is never an anchor, though its value reads.
    local flagged=w.row(1)
    flagged.ResultBG=e.CreateFrame("Frame")
    local issecrettable=e.issecrettable
    e.issecrettable=function(value) return value==flagged.ResultBG end
    e.LFGBrowseSearchEntry_Update(flagged)
    e.issecrettable=issecrettable
    check(shade(p,flagged)=="red" and textures(flagged)[1].points[1][2]==flagged and textures(flagged)[1].points[2][2]==flagged and textures(flagged)[2].points[1][2]==flagged and textures(flagged)[2].points[2][2]==flagged,"a ResultBG flagged secret falls back to the row")
    -- Friend brackets anchor like the bar: a readable ResultBG, else the row (a hidden or secret-flagged bar).
    local function anchoredTo(row,target)
        local regions=0
        for _,region in ipairs(textures(row)) do
            regions=regions+1
            for _,point in ipairs(region.points) do if point[2]~=target then return false end end
        end
        return regions>0
    end
    local friendBar=w.row(9)
    friendBar.ResultBG=e.CreateFrame("Frame")
    e.LFGBrowseSearchEntry_Update(friendBar)
    check(shade(p,friendBar)=="green" and #textures(friendBar)==8 and anchoredTo(friendBar,friendBar.ResultBG),"Friend brackets hug the row's ResultBG bar")
    local bothBar=w.row(8)
    bothBar.ResultBG=e.CreateFrame("Frame")
    e.LFGBrowseSearchEntry_Update(bothBar)
    check(shade(p,bothBar)=="both" and anchoredTo(bothBar,bothBar.ResultBG),"bar and brackets both sit on the ResultBG bar")
    local friendHidden=w.row(9)
    friendHidden.ResultBG=s.secret
    e.LFGBrowseSearchEntry_Update(friendHidden)
    check(shade(p,friendHidden)=="green" and anchoredTo(friendHidden,friendHidden),"a hidden ResultBG: the brackets fall back to the row")
    local friendFlagged=w.row(9)
    friendFlagged.ResultBG=e.CreateFrame("Frame")
    e.issecrettable=function(value) return value==friendFlagged.ResultBG end
    e.LFGBrowseSearchEntry_Update(friendFlagged)
    e.issecrettable=issecrettable
    check(shade(p,friendFlagged)=="green" and anchoredTo(friendFlagged,friendFlagged),"a ResultBG flagged secret: the brackets fall back to the row")
    -- A second flagged row has its own bar.
    check(#textures(barRow)==2 and textures(barRow)[1]~=textures(row)[1] and textures(barRow)[2]~=textures(row)[2],"every row owns its bars")
    -- A failing paint never reaches Blizzard's chain: reported, and the row is cleared.
    local reported={}
    s.errorHandler=function(err) reported[#reported+1]=err end
    local read=p.LfgRead.listing
    p.LfgRead.listing=function() error("boom",0) end
    check(pcall(e.LFGBrowseSearchEntry_Update,row),"a failing paint does not raise into Blizzard's update")
    check(#reported==1 and tostring(reported[1]):find("boom",1,true),"the failing paint reaches the error handler")
    check(shade(p,row)=="none","a failing paint clears the previous overlay")
    p.LfgRead.listing=read
    s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
    e.LFGBrowseSearchEntry_Update(row)
    check(shade(p,row)=="red","the next paint works again")
    -- A row with a Friend and a Blacklist player is cleared whole by a failing paint: bar and brackets.
    local bothRow=w.row(8)
    e.LFGBrowseSearchEntry_Update(bothRow)
    check(shade(p,bothRow)=="both","setup: a row painted red and green")
    -- A row's own guard waits after its second failure: a clock the spec moves gets past the wait.
    local now=500
    p.Signals.setClock(function() return now end)
    s.errorHandler=function() end
    p.LfgRead.listing=function() error("boom",0) end
    e.LFGBrowseSearchEntry_Update(bothRow); e.LFGBrowseSearchEntry_Update(bothRow)
    p.LfgRead.listing=read
    s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
    check(shade(p,bothRow)=="none","a failing paint clears the bar and the brackets")
    now=501
    e.LFGBrowseSearchEntry_Update(bothRow)
    check(shade(p,bothRow)=="both","and a both row paints again")
    p.Signals.setClock(nil)
    -- During a row's own back-off a skipped call still clears that row.
    local other=w.row(1)
    e.LFGBrowseSearchEntry_Update(other)
    check(shade(p,other)=="red","setup: a painted row")
    local otherBoth=w.row(8)
    e.LFGBrowseSearchEntry_Update(otherBoth)
    check(shade(p,otherBoth)=="both","setup: a red and green row")
    p.Signals.setClock(function() return 1000 end)
    s.errorHandler=function() end
    p.LfgRead.listing=function() error("boom",0) end
    for _,row in ipairs({other,otherBoth}) do e.LFGBrowseSearchEntry_Update(row); e.LFGBrowseSearchEntry_Update(row) end
    p.LfgRead.listing=read
    -- Stale marks the failures could not have left: only a skipped call's clear removes them.
    for _,row in ipairs({other,otherBoth}) do
        for _,region in ipairs(textures(row)) do region:SetShown(true) end
    end
    local reads=s.lfgPlayerReads
    e.LFGBrowseSearchEntry_Update(other)
    e.LFGBrowseSearchEntry_Update(otherBoth)
    check(s.lfgPlayerReads==reads,"setup: the calls were skipped by the back-off, no listing read")
    check(shade(p,other)=="none","a call skipped by the back-off clears its row")
    check(shade(p,otherBoth)=="none","a skipped call clears the bar and the brackets of a both row")
    p.Signals.setClock(nil)
    s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
    -- Without a client error handler Signals.report raises: the hooked update must still not.
    local handler=e.geterrorhandler
    e.geterrorhandler=nil
    p.LfgRead.listing=function() error("boom",0) end
    check(pcall(e.LFGBrowseSearchEntry_Update,other),"a failing paint without an error handler does not raise into Blizzard's update")
    check(shade(p,other)=="none","and the row is cleared")
    e.LFGBrowseSearchEntry_Update(otherBoth)
    check(shade(p,otherBoth)=="none","and a both row is cleared whole")
    p.LfgRead.listing=read
    e.geterrorhandler=handler
    e.LFGBrowseSearchEntry_Update(other)
    check(shade(p,other)=="red","the next paint works again after it")
    w.rows={}
    L.listing(s,5,"Veyra Ashfall",{"Doran Vale"},{isDelisted=true})
    L.listing(s,6,"Veyra Ashfall",{"Doran Vale"},{hasSelf=true})
    s.listings[7]={info=s.secret}
    local cases={{5,"a delisted listing"},{6,"the user's own listing"},{7,"a secret listing"},{99,"a missing listing"}}
    for _,case in ipairs(cases) do
        row.resultID=1; e.LFGBrowseSearchEntry_Update(row)
        check(shade(p,row)=="red","setup: red before "..case[2])
        row.resultID=case[1]; e.LFGBrowseSearchEntry_Update(row)
        check(shade(p,row)=="none",case[2].." is not painted and clears the overlay")
    end
    -- A result id that is not a number never reaches the client, even if the client would answer it.
    L.listing(s,"1","Veyra Ashfall",{"Doran Vale"})
    row.resultID=1; e.LFGBrowseSearchEntry_Update(row)
    check(shade(p,row)=="red","setup: red before a text result id")
    row.resultID="1"; e.LFGBrowseSearchEntry_Update(row)
    check(shade(p,row)=="none","a text result id paints nothing and clears the frame")
    row.resultID=s.secret; e.LFGBrowseSearchEntry_Update(row)
    check(shade(p,row)=="none","a hidden result id paints nothing")
    row.resultID=nil; e.LFGBrowseSearchEntry_Update(row)
    check(shade(p,row)=="none","a row without a result id paints nothing")
    w.rows={}
end

-- Repaint: each list-change signal repaints visible rows with our own paint, never Blizzard's update.
do
    L.listing(s,1,"Mira Stone",{})
    local row=w.row(1)
    e.LFGBrowseSearchEntry_Update(row)
    check(shade(p,row)=="none","setup: a clean listing")
    local updates=w.updates
    for _,name in ipairs({"bookChanged","guildChanged"}) do
        L.listing(s,1,"Mira Stone",{})
        e.LFGBrowseSearchEntry_Update(row)
        L.listing(s,1,"Veyra Ashfall",{})
        check(shade(p,row)=="none","the data changed under the row: not painted before the signal ("..name..")")
        updates=w.updates
        p.Signals.emit(name)
        check(shade(p,row)=="red","visible rows repaint on "..name)
        check(w.updates==updates,"the repaint on "..name.." does not call Blizzard's update")
    end
    -- A real save repaints through the emitting path.
    L.listing(s,1,"Newly Listed",{})
    e.LFGBrowseSearchEntry_Update(row)
    check(shade(p,row)=="none","setup: a name not yet blacklisted")
    updates=w.updates
    T.add(c,"Newly Listed",nil,"note",{"other"})
    check(shade(p,row)=="red" and w.updates==updates,"a Blacklist save repaints the visible row without Blizzard's update")
    -- Each edit walks the rows once: a Blacklist save emits bookChanged and userDataChanged, a Guild edit userDataChanged and guildChanged.
    local scroll=e.LFGBrowseFrame.ScrollBox
    local each,walks=scroll.ForEachFrame,0
    scroll.ForEachFrame=function(...) walks=walks+1; return each(...) end
    p.Signals.emit("userDataChanged")
    check(walks==0,"userDataChanged alone walks no rows: the edits that emit it also emit the signal that repaints")
    T.add(c,"Walk Once",nil,"note",{"other"})
    check(walks==1,"a Blacklist save walks the rows once")
    walks=0
    check(c.g.add("Walk Guild",{"spam"},nil,(assert(c.g.context())))=="shared","setup: a Guild add is shared")
    check(walks==1,"a Guild edit walks the rows once")
    scroll.ForEachFrame=each
    -- No ScrollBox, or one without ForEachFrame: nothing happens.
    local box=e.LFGBrowseFrame
    e.LFGBrowseFrame=nil
    check(pcall(p.LfgHighlight.repaint),"no browser frame: repaint does nothing")
    e.LFGBrowseFrame={}
    check(pcall(p.LfgHighlight.repaint),"no ScrollBox: repaint does nothing")
    e.LFGBrowseFrame={ScrollBox={}}
    check(pcall(p.LfgHighlight.repaint),"no ForEachFrame: repaint does nothing")
    e.LFGBrowseFrame=box
    w.rows={}
end

-- A walk that keeps throwing is reported at the back-off's pace, not once per signal; a working walk paints again.
do
    L.listing(s,1,"Mira Stone",{})
    local row=w.row(1)
    e.LFGBrowseSearchEntry_Update(row)
    L.listing(s,1,"Veyra Ashfall",{})
    local now,reported=7000,{}
    p.Signals.setClock(function() return now end)
    s.errorHandler=function(err) reported[#reported+1]=err end
    local box=e.LFGBrowseFrame.ScrollBox
    local each=box.ForEachFrame
    box.ForEachFrame=function() error("walk",0) end
    for _=1,5 do check(pcall(p.LfgHighlight.repaint),"a persistent walk fault does not raise") end
    check(#reported==2,"the first two failures are reported, the rest back off")
    now=7001
    p.LfgHighlight.repaint()
    check(#reported==3,"past the wait the fault is reported again")
    -- A lookup that throws is shielded the same way.
    local lookups=p.LfgHighlight.lookups
    p.LfgHighlight.lookups=function() error("lookups",0) end
    box.ForEachFrame=each
    now=8000
    check(pcall(p.LfgHighlight.repaint),"a throwing lookup does not raise out of the repaint")
    check(#reported==4 and tostring(reported[4]):find("lookups",1,true) and shade(p,row)=="none","the lookup failure is reported and nothing is painted")
    p.LfgHighlight.lookups=lookups
    s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
    p.LfgHighlight.repaint()
    check(shade(p,row)=="red","a working walk paints the row after the faults")
    p.Signals.setClock(nil)
    w.rows={}
end

-- A walk that throws is reported and does not escape; the rows it painted stay, and the next repaint paints the rest.
do
    L.listing(s,1,"Mira Stone",{})
    L.listing(s,2,"Mira Stone",{})
    local first,second=w.row(1),w.row(2)
    e.LFGBrowseSearchEntry_Update(first); e.LFGBrowseSearchEntry_Update(second)
    L.listing(s,1,"Veyra Ashfall",{})
    L.listing(s,2,"Veyra Ashfall",{})
    local reported={}
    s.errorHandler=function(err) reported[#reported+1]=err end
    local box=e.LFGBrowseFrame.ScrollBox
    local each=box.ForEachFrame
    box.ForEachFrame=function(_,fn) fn(first); error("walk once",0) end
    check(pcall(p.LfgHighlight.repaint),"a throwing walk does not raise out of the repaint")
    check(#reported==1 and tostring(reported[1]):find("walk",1,true),"the throwing walk reaches the error handler")
    check(shade(p,first)=="red" and shade(p,second)=="none","the row painted before the throw stays, the other is untouched")
    -- Without a client error handler Signals.report raises: the repaint must not.
    local handler=e.geterrorhandler
    e.geterrorhandler=nil
    check(pcall(p.LfgHighlight.repaint),"a throwing walk without an error handler does not raise either")
    e.geterrorhandler=handler
    box.ForEachFrame=each
    s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
    p.LfgHighlight.repaint()
    check(shade(p,first)=="red" and shade(p,second)=="red","the next repaint with a working walk paints every row")
    w.rows={}
end

-- Hidden browser: no listing reads and no change; shown again, the next signal repaints.
do
    L.listing(s,1,"Mira Stone",{})
    local row=w.row(1)
    e.LFGBrowseSearchEntry_Update(row)
    check(shade(p,row)=="none","setup: a clean listing under a hidden browser test")
    L.listing(s,1,"Veyra Ashfall",{})
    e.LFGBrowseFrame.shown=false
    local reads=s.lfgPlayerReads
    p.Signals.emit("bookChanged")
    check(s.lfgPlayerReads==reads and shade(p,row)=="none","a hidden browser: no listing read, the row is left alone")
    e.LFGBrowseFrame.shown=true
    p.Signals.emit("bookChanged")
    check(shade(p,row)=="red","shown again: the next repaint paints the row")
    -- An unreadable IsShown is not "hidden": the repaint goes on.
    L.listing(s,1,"Mira Stone",{})
    -- The harness cannot fail a boolean test on a secret: this only pins that a non-false answer paints.
    e.LFGBrowseFrame.IsShown=function() return s.secret end
    p.Signals.emit("bookChanged")
    check(shade(p,row)=="none","a hidden IsShown answer does not stop the repaint")
    e.LFGBrowseFrame.IsShown=function() error("boom",0) end
    L.listing(s,1,"Veyra Ashfall",{})
    p.Signals.emit("bookChanged")
    check(shade(p,row)=="red","a throwing IsShown does not stop the repaint")
    e.LFGBrowseFrame.IsShown=nil
    w.rows={}
end

-- One failing row is reported once, cleared, and the walk goes on.
do
    L.listing(s,1,"Veyra Ashfall",{})
    L.listing(s,2,"Veyra Ashfall",{})
    local bad,good=w.row(1),w.row(2)
    e.LFGBrowseSearchEntry_Update(bad); e.LFGBrowseSearchEntry_Update(good)
    check(shade(p,bad)=="red" and shade(p,good)=="red","setup: two painted rows")
    local reported={}
    s.errorHandler=function(err) reported[#reported+1]=err end
    local read=p.LfgRead.listing
    p.LfgRead.listing=function(id) if id==1 then error("boom",0) end return read(id) end
    L.listing(s,2,"Mira Stone",{})
    check(pcall(p.LfgHighlight.repaint),"a failing row does not raise out of the repaint")
    check(#reported==1 and tostring(reported[1]):find("boom",1,true),"the failing row is reported once")
    check(shade(p,bad)=="none","the failing row is cleared")
    check(shade(p,good)=="none","the next row is still repainted (its listing no longer matches)")
    p.LfgRead.listing=read
    s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
    p.Signals.emit("bookChanged")
    check(shade(p,bad)=="red","the failing row paints again once it reads")
    w.rows={}
end

-- One guard per row: a row that keeps failing backs off alone, whichever path paints it.
do
    local now,reported=3000,{}
    p.Signals.setClock(function() return now end)
    s.errorHandler=function(err) reported[#reported+1]=err end
    local read=p.LfgRead.listing
    local failing={}
    p.LfgRead.listing=function(id) if failing[id] then error("boom",0) end return read(id) end
    for id=20,22 do L.listing(s,id,"Veyra Ashfall",{}) end
    L.listing(s,23,"Mira Stone",{})
    w.rows={}
    local bad,good,bad2=w.row(20),w.row(21),w.row(22)
    for _,row in ipairs({bad,good,bad2}) do e.LFGBrowseSearchEntry_Update(row) end
    check(shade(p,bad)=="red" and shade(p,good)=="red" and shade(p,bad2)=="red","setup: three painted rows")
    -- A row throwing twice backs off alone: the other rows keep their marks on the next Blizzard update.
    failing[20]=true
    e.LFGBrowseSearchEntry_Update(bad); e.LFGBrowseSearchEntry_Update(bad)
    check(#reported==2 and shade(p,bad)=="none","setup: the bad row failed twice, was reported and cleared")
    e.LFGBrowseSearchEntry_Update(good); e.LFGBrowseSearchEntry_Update(bad2)
    check(shade(p,good)=="red" and shade(p,bad2)=="red","another row keeps its frame while the bad row backs off")
    check(#reported==2,"and nothing more is reported")
    -- The same listing keeps backing off, even once it reads again; the other rows do not.
    failing[20]=nil
    local reads=s.lfgPlayerReads
    e.LFGBrowseSearchEntry_Update(bad)
    check(s.lfgPlayerReads==reads and shade(p,bad)=="none","the same listing on the row is still backing off")
    e.LFGBrowseSearchEntry_Update(good)
    check(shade(p,good)=="red","and a row with its own guard paints on")
    -- Repaint uses the same guard as the hook, so it skips the backed-off row too.
    p.LfgHighlight.repaint()
    check(shade(p,bad)=="none" and shade(p,good)=="red" and shade(p,bad2)=="red","a repaint skips the backed-off row and paints the others")
    now=3001
    p.LfgHighlight.repaint()
    check(shade(p,bad)=="red","past the wait the row paints again")
    -- Blizzard reuses the row for another listing: the back-off belonged to the old one, on the hook path and on repaint.
    for _,path in ipairs({"hook","repaint"}) do
        bad.resultID=20
        failing[20]=true
        now=now+100
        e.LFGBrowseSearchEntry_Update(bad); e.LFGBrowseSearchEntry_Update(bad)
        failing[20]=nil
        reads=s.lfgPlayerReads
        e.LFGBrowseSearchEntry_Update(bad)
        check(s.lfgPlayerReads==reads and shade(p,bad)=="none","setup: the row backs off on its listing ("..path..")")
        bad.resultID=21
        if path=="hook" then e.LFGBrowseSearchEntry_Update(bad) else p.LfgHighlight.repaint() end
        check(shade(p,bad)=="red","a reused row paints its new listing at once ("..path..")")
    end
    -- A repeating fault on repaint is reported per row at the guard's pace, not once per repaint per row.
    bad.resultID=23
    failing[21],failing[22]=true,true
    reported={}
    now=4000
    for _=1,5 do p.LfgHighlight.repaint() end
    check(#reported==4,"two failing rows over five repaints: two reports each (the second failure starts the wait), then silence")
    -- Another row's report repeats at most per back-off: past the wait one more per failing row.
    now=4001
    p.LfgHighlight.repaint()
    check(#reported==6,"past the wait the faults report again, once per row")
    failing[21],failing[22]=nil,nil
    p.LfgRead.listing=read
    p.Signals.setClock(nil)
    s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
    w.rows={}
end

-- A row that is nil, text, hidden or flagged secret never reaches a guard: no raise, the good rows around it paint, the flagged row is left alone.
do
    L.listing(s,1,"Veyra Ashfall",{})
    w.rows={}
    local flagged=w.row(1)
    e.LFGBrowseSearchEntry_Update(flagged)
    check(shade(p,flagged)=="red","setup: a row painted red before the client flags it secret")
    local issecrettable=e.issecrettable
    e.issecrettable=function(value) return value==flagged end
    local box=e.LFGBrowseFrame.ScrollBox
    local each=box.ForEachFrame
    local odd={n=0}
    box.ForEachFrame=function(_,fn) for index=1,odd.n do fn(odd[index]) end end
    local function feed(first,second)
        odd={first,nil,"text",flagged,s.secret,second,n=6}
        return odd
    end
    local one,two=e.CreateFrame("Button"),e.CreateFrame("Button")
    one.resultID,two.resultID=1,1
    local hook=pcall(function()
        for index=1,6 do e.LFGBrowseSearchEntry_Update(feed(one,two)[index]) end
    end)
    check(hook,"the hook path never raises for a nil, text, flagged or hidden row")
    check(shade(p,one)=="red" and shade(p,two)=="red","the good rows around the odd ones paint on the hook path")
    local third,fourth=e.CreateFrame("Button"),e.CreateFrame("Button")
    third.resultID,fourth.resultID=1,1
    feed(third,fourth)
    check(pcall(p.LfgHighlight.repaint),"a repaint never raises for a nil, text, flagged or hidden row")
    check(shade(p,third)=="red" and shade(p,fourth)=="red","the good rows around the odd ones paint on repaint")
    check(shade(p,flagged)=="red","a row flagged secret is left alone by both paths, not cleared")
    box.ForEachFrame=each
    e.issecrettable=issecrettable
    w.rows={}
end

-- Setting: read at paint time; the Settings row repaints the visible rows at once, off and on.
do
    p.Toggle(); p.Shell.window:Show(); p.Shell.nav.settings:Click()
    local row,toggle=w.row(1),p.Shell.lfgHighlight
    L.listing(s,1,"Veyra Ashfall",{})
    e.LFGBrowseSearchEntry_Update(row)
    check(p.db.lfgHighlight==true and toggle:GetChecked() and shade(p,row)=="red","setup: on by default, the row is red")
    local updates=w.updates
    toggle:Click()
    check(p.db.lfgHighlight==false and not toggle:GetChecked(),"the Settings row turns the setting off")
    check(shade(p,row)=="none" and w.updates==updates,"off clears the visible row at once, without Blizzard's update")
    e.LFGBrowseSearchEntry_Update(row)
    check(shade(p,row)=="none","a paint while off shows nothing")
    p.Signals.emit("bookChanged")
    check(shade(p,row)=="none","a list change while off paints nothing")
    updates=w.updates
    toggle:Click()
    check(p.db.lfgHighlight==true and shade(p,row)=="red" and w.updates==updates,"on restores the visible row at once")
    -- Read at paint time: the stored key alone decides.
    p.db.lfgHighlight=false
    e.LFGBrowseSearchEntry_Update(row)
    check(shade(p,row)=="none","the key set off elsewhere is honoured at the next paint")
    p.db.lfgHighlight=nil
    e.LFGBrowseSearchEntry_Update(row)
    check(shade(p,row)=="red","a missing key counts as on")
    p.db.lfgHighlight=true
    w.rows={}
end

-- A repaint that throws with the setting off still leaves the hover panel hidden; the Settings toggle reports the error.
do
    local hidden,reported=0,{}
    local hideAll=p.LfgPanel.hideAll
    p.LfgPanel.hideAll=function() hidden=hidden+1; return hideAll() end
    local repaint=p.LfgHighlight.repaint
    p.LfgHighlight.repaint=function() error("boom",0) end
    s.errorHandler=function(err) reported[#reported+1]=err end
    p.Toggle(); p.Shell.window:Show(); p.Shell.nav.settings:Click()
    p.Shell.lfgHighlight:Click()
    check(p.db.lfgHighlight==false and hidden==1,"setting off: the panels are hidden even though the repaint throws")
    check(#reported==1 and tostring(reported[1]):find("boom",1,true),"and the repaint error is reported")
    p.Shell.lfgHighlight:Click()
    p.LfgHighlight.repaint=repaint
    p.LfgPanel.hideAll=hideAll
    s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
    check(p.db.lfgHighlight==true,"setup restored: on")
end

-- Guild lookup: absent while the guild state is unsettled, never cached, red once it settles and guildChanged repaints.
do
    local real=c.g.bannerLookup
    local unsettled=true
    c.g.bannerLookup=function(region)
        if unsettled then return nil,nil,true end
        return real(region)
    end
    L.listing(s,10,"Guild Person",{"Mira Stone"})
    local row=w.row(10)
    e.LFGBrowseSearchEntry_Update(row)
    check(shade(p,row)=="none","an unsettled guild state gives no Guild lookup: not painted")
    unsettled=false
    check(shade(p,row)=="none","the absence does not repaint by itself")
    p.Signals.emit("guildChanged")
    check(shade(p,row)=="red","guildChanged repaints the row red once the Guild lookup exists")
    unsettled=true
    p.Signals.emit("guildChanged")
    check(shade(p,row)=="none","a guild state that unsettles again clears the overlay on the next paint")
    unsettled=false
    e.LFGBrowseSearchEntry_Update(row)
    check(shade(p,row)=="red","the next Blizzard update finds the Guild lookup again: the absence was never cached")
    c.g.bannerLookup=real
    w.rows={}
end

-- Friends: green corner brackets; with a Blacklist player red bar plus brackets; a Friend wins over the Guild Blacklist.
do
    assert(c.a.save(nil,"friend","Mira Stone","",nil))
    assert(c.a.save(nil,"friend","Guild Person","",nil))
    local lookup=p.LfgHighlight.lookups(3)
    local kind,ids=lookup.personal("Mira Stone")
    check(kind=="friend" and ids==nil,"setup: the store gives the Friend lookup its kind")
    check(select(1,lookup.personal("Doran Vale"))=="blacklist" and lookup.personal("Ari North")==nil,"and a Blacklist player, and nobody")
    L.listing(s,40,"Ari North",{"Nora Quill"})
    L.listing(s,41,"Mira Stone",{"Ari North"})
    L.listing(s,42,"Ari North",{"Doran Vale"})
    L.listing(s,43,"Mira Stone",{"Doran Vale"})
    L.listing(s,44,"Guild Person",{"Ari North"})
    L.listing(s,45,"Ari North",{"Mira Stone"})
    w.rows={}
    local function paintOf(id)
        local row=w.row(id)
        e.LFGBrowseSearchEntry_Update(row)
        return row
    end
    check(shade(p,paintOf(40))=="none","no Friend, no Blacklist player: nothing")
    local friend=paintOf(41)
    check(shade(p,friend)=="green" and #textures(friend)==8,"a Friend leader: green brackets only, no red")
    check(shade(p,paintOf(42))=="red","a blacklisted member: red bar only, no brackets")
    local both=paintOf(43)
    check(shade(p,both)=="both" and #textures(both)==10,"a Friend and a blacklisted player: both red bars plus green brackets")
    -- Each bar stops short of the bracket arms on its side: their reach from the top or bottom edge is under the bar's inset.
    local bars={}
    for _,region in ipairs(textures(both)) do if region.color[4]==.8 then bars[#bars+1]=region end end
    check(#bars==2 and bars[1].points[1][1]=="TOPLEFT" and bars[2].points[1][1]=="TOPRIGHT","setup: a bar on each side, left and right")
    for i,side in ipairs({"LEFT","RIGHT"}) do
        local topInset,bottomInset=-bars[i].points[1][5],bars[i].points[2][5]
        local n=0
        for _,region in ipairs(textures(both)) do
            local pt=region.points[1]
            if region.color[4]~=.8 and (pt[1]=="TOP"..side or pt[1]=="BOTTOM"..side) then
                n=n+1
                local reach=math.abs(pt[5])+region.height
                check(reach<(pt[1]=="TOP"..side and topInset or bottomInset),"a "..side:lower().." bracket arm ends clear of the bar")
            end
        end
        check(n==4,"setup: four arms on the "..side:lower().." corners")
    end
    check(shade(p,paintOf(44))=="green","a Friend who is also on the Guild Blacklist counts as a Friend only")
    check(shade(p,paintOf(45))=="green","a Friend member paints the same brackets as a Friend leader")
    -- Bracket geometry: two 8 x 2 and 2 x 8 arms per corner, inset 2 px from the bar's corner, overlay sublevel 7.
    local arms,corners={},{}
    for _,region in ipairs(textures(friend)) do
        arms[#arms+1]=region.width.."x"..region.height
        local pt=region.points[1]
        corners[#corners+1]=pt[1]..":"..pt[4]..","..pt[5]
        check(#region.points==1 and pt[2]==friend and pt[3]==pt[1] and region.layer=="OVERLAY" and region.sublevel==7,"every arm is one point at a corner of the row, overlay sublevel 7")
    end
    table.sort(arms); table.sort(corners)
    check(table.concat(arms,",")=="2x8,2x8,2x8,2x8,8x2,8x2,8x2,8x2","four horizontal and four vertical arms")
    check(table.concat(corners,",")=="BOTTOMLEFT:2,2,BOTTOMLEFT:2,2,BOTTOMRIGHT:-2,2,BOTTOMRIGHT:-2,2,TOPLEFT:2,-2,TOPLEFT:2,-2,TOPRIGHT:-2,-2,TOPRIGHT:-2,-2","two arms at each corner, inset 2 px")
    -- A recycled row moves between every state on the same nine regions at most.
    local row=w.row(40)
    local seen={}
    for _,step in ipairs({{40,"none"},{41,"green"},{42,"red"},{43,"both"},{44,"green"},{40,"none"},{43,"both"},{42,"red"},{45,"green"},{43,"both"}}) do
        row.resultID=step[1]
        e.LFGBrowseSearchEntry_Update(row)
        check(shade(p,row)==step[2],"a recycled row shows "..step[2].." for listing "..step[1])
    end
    check(#textures(row)==10,"the recycled row built its bars and brackets once")
    -- The existing triggers repaint Friends: a save and a delete.
    row.resultID=40
    e.LFGBrowseSearchEntry_Update(row)
    check(shade(p,row)=="none","setup: Ari North is not a Friend")
    local saved=assert(c.a.save(nil,"friend","Ari North","",nil))
    check(shade(p,row)=="green","saving a Friend repaints the visible row")
    assert(c.a.delete(c.a.store.get(saved.id)))
    check(shade(p,row)=="none","deleting the Friend repaints it away")
    -- Setting off hides bar and brackets, on restores both.
    row.resultID=43
    e.LFGBrowseSearchEntry_Update(row)
    p.db.lfgHighlight=false
    p.Signals.emit("bookChanged")
    check(shade(p,row)=="none","the setting off hides the red bar and the brackets")
    e.LFGBrowseSearchEntry_Update(row)
    check(shade(p,row)=="none","a paint while off shows nothing")
    p.db.lfgHighlight=true
    p.Signals.emit("bookChanged")
    check(shade(p,row)=="both","the setting on restores both")
    -- The Friend removed and the same name blacklisted: green turns into red.
    row.resultID=41
    e.LFGBrowseSearchEntry_Update(row)
    check(shade(p,row)=="green","setup: Mira Stone is a Friend")
    assert(c.a.delete(c.a.store.find(3,"Mira Stone")))
    check(shade(p,row)=="none","the Friend deleted: nothing")
    T.add(c,"Mira Stone",nil,"note",{"spam"})
    check(shade(p,row)=="red","the same name blacklisted: the brackets stay hidden and the bar shows")
    w.rows={}
end

-- The deferred hook throws: reported once with its own text, nothing raised from the event, the waiter stops, install hooks nothing more.
-- Only the tooltip half goes: rows still paint, a hover shows no line. A healthy client with the same listing shows its line.
do
    local TIP="LFGBrowseSearchEntryTooltip_UpdateAndShow"
    -- A client whose browser loads late, with both of Blizzard's functions hookable as in the game; throwing: the tooltip hook fails once.
    local function lateClient(throwing)
        local p4,s4,e4=T.H.fresh(root,nil,nil,{region=3,time=100})
        local w4=fakes(e4,false)
        e4.hooksecurefunc=function(name,fn)
            if name~="LFGBrowseSearchEntry_Update" and name~=TIP then return end
            local original=assert(e4[name],"hooksecurefunc: no such function "..name)
            if name~=TIP then w4.hooks=w4.hooks+1 end
            e4[name]=function(...) original(...); fn(...) end
        end
        local reported={}
        s4.errorHandler=function(err) reported[#reported+1]=err end
        s4:event("ADDON_LOADED","WhoWho")
        check(w4.hooks==0 and p4.LfgHighlight.frame.events.ADDON_LOADED,"setup: waiting for the browser")
        e4.LFGBrowseSearchEntry_Update=function() w4.updates=w4.updates+1 end
        e4[TIP]=function(self) self:SetWidth(210); self:SetHeight(137); self:Show() end
        assert(p4.manual.save(nil,"friend","Mira Stone","",nil))
        L.listing(s4,1,"Mira Stone",{"Ari North"})
        L.listing(s4,2,"Mira Stone",{"Ari North"})
        if throwing then
            local guard=p4.Signals.guard
            p4.Signals.guard=function() p4.Signals.guard=guard; error("hook boom",0) end
        end
        local loaded=pcall(s4.event,s4,"ADDON_LOADED",BROWSER)
        local tip=e4.CreateFrame("Frame")
        tip:SetSize(210,137); tip:Hide()
        local function shownFrames()
            local n=0
            for _,node in ipairs(tip.children) do if node.kind=="Frame" and node.shown then n=n+1 end end
            return n
        end
        return {p=p4,s=s4,e=e4,w=w4,reported=reported,loaded=loaded,tip=tip,shownFrames=shownFrames}
    end

    local healthy=lateClient(false)
    check(healthy.loaded and #healthy.reported==0,"control: a healthy late hook raises and reports nothing")
    check(pcall(healthy.e[TIP],healthy.tip,1),"control: a hover raises nothing")
    check(healthy.shownFrames()==1,"control: a hover on the same listing shows its line")

    local failed=lateClient(true)
    local p4,s4,e4,w4,reported=failed.p,failed.s,failed.e,failed.w,failed.reported
    check(failed.loaded,"a failing deferred hook does not raise from the event")
    check(#reported==1 and reported[1]=="hook boom","the failed hook is reported once with its own text")
    check(not p4.LfgHighlight.frame.events.ADDON_LOADED,"the waiter stops listening")
    p4.LfgHighlight.install()
    check(w4.hooks==1,"no later install hooks the update again")
    -- Only the tooltip half is off: the row post-hook is on, so rows paint (state is private: repaint walks the rows only when it is "on").
    local hooked,walked=w4.row(1),w4.row(2)
    e4.LFGBrowseSearchEntry_Update(hooked)
    check(shade(p4,hooked)=="green","after the failed hook the row post-hook still paints a Friend")
    check(pcall(p4.LfgHighlight.repaint) and shade(p4,walked)=="green","and the state is on: a repaint walks the rows")
    -- Hovering raises nothing and shows no line: the tooltip hook failed to install.
    check(pcall(e4[TIP],failed.tip,1),"hovering the row raises nothing")
    check(failed.shownFrames()==0 and #reported==1,"no tooltip line is shown and nothing more is reported")
end

-- Missing global after the addon loads: the feature is off for the session, silently.
do
    local p2,s2,e2=T.H.fresh(root,nil,nil,{region=3,time=100})
    p2.Signals.limits.text,p2.Signals.limits.total=math.huge,math.huge -- these cases pin the waits; the session budget has its own spec
    local w2=fakes(e2,false)
    s2:event("ADDON_LOADED","WhoWho")
    check(w2.hooks==0 and p2.LfgHighlight.frame.events.ADDON_LOADED,"setup: waiting for the browser")
    check(pcall(s2.event,s2,"ADDON_LOADED",BROWSER),"the addon loads without the global: no error")
    check(w2.hooks==0 and not p2.LfgHighlight.frame.events.ADDON_LOADED,"nothing hooked and the waiter stops")
    e2.LFGBrowseSearchEntry_Update=function() w2.updates=w2.updates+1 end
    p2.LfgHighlight.frame.scripts.OnEvent(p2.LfgHighlight.frame,"ADDON_LOADED",BROWSER)
    p2.LfgHighlight.install()
    check(w2.hooks==0,"the feature stays off for the session, even if the global appears later")
    assert(p2.manual.save(nil,"blacklist","Veyra Ashfall","",nil,{"fraud"}))
    L.listing(s2,1,"Veyra Ashfall",{})
    local row=w2.row(1)
    check(shade(p2,row)=="none" and p2.LfgMatch.find({{name="Veyra Ashfall"}},p2.LfgHighlight.lookups(3))[1],"setup: the name is blacklisted in this profile")
    check(pcall(p2.LfgHighlight.repaint) and shade(p2,row)=="none","repaint while off does nothing")
    -- A client without hooksecurefunc: the same.
    local p3,s3,e3=T.H.fresh(root,nil,nil,{region=3,time=100})
    p3.Signals.limits.text,p3.Signals.limits.total=math.huge,math.huge -- these cases pin the waits; the session budget has its own spec
    e3.LFGBrowseSearchEntry_Update=function() end
    check(pcall(s3.event,s3,"ADDON_LOADED","WhoWho") and p3.initialized,"no hooksecurefunc: boot carries on")
    check(p3.LfgHighlight.frame==nil,"no hooksecurefunc: the feature is off, no waiter")
end

print("RESULT lfg-highlight simulated "..T.count().." passed")
