-- Group browser highlight: a red frame on listings that hold a Blacklist player, install and repaint. Simulated client; no taint proof.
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
-- "none": every edge hidden or no edge yet; "red": four edges shown in the opaque Blacklist red; else "other".
local function shade(p,row)
    local list=textures(row)
    local shown=0
    for _,edge in ipairs(list) do if edge.shown then shown=shown+1 end end
    if shown==0 then return "none" end
    local c=p.colors.lfgBlacklist
    for _,edge in ipairs(list) do
        local color=edge.color
        if not (edge.shown and color and color[1]==c[1] and color[2]==c[2] and color[3]==c[3] and color[4]==1) then return "other" end
    end
    return #list==4 and "red" or "other"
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
    check(shade(p,mem)=="red","a blacklisted member paints it the same red")
    check(shade(p,clean)=="none" and #textures(clean)==0,"a Friend and an unknown name paint nothing")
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
    check(#textures(lead)==4,"the four edges are created once per row")
end

-- Loads later, with guild lookups. The waiter hooks once when Blizzard's addon loads.
local b=T.bus()
local saved={version=1,scopes={["3:101"]={["Guild Person"]={rev=0,reasonIds={"spam","fraud"}}}}}
local c=b:client("Spec User",{shared=saved})
b:advance(5)
local p,s,e=c.p,c.s,c.e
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
    check(shade(p,row)=="red" and #textures(row)==4,"a recycled row paints its new listing, on the same four edges")
    check(keys(row)==before,"still no field written on the row after recycling")
    -- No ResultBG: the row is the anchor. Each edge spans two corners, 2 px thick, on the overlay layer.
    local top,bottom,left,right=table.unpack(textures(row))
    local function anchored(edge,anchor,a,b)
        local first,second=edge.points[1],edge.points[2]
        return edge.layer=="OVERLAY" and #edge.points==2
            and first[1]==a[1] and first[2]==anchor and first[3]==a[2] and first[4]==a[3] and first[5]==a[4]
            and second[1]==b[1] and second[2]==anchor and second[3]==b[2] and second[4]==b[3] and second[5]==b[4]
    end
    check(anchored(top,row,{"TOPLEFT","TOPLEFT",0,0},{"BOTTOMRIGHT","TOPRIGHT",0,-2}),"the top edge is 2 px, on the overlay layer, anchored to the row")
    check(anchored(bottom,row,{"TOPLEFT","BOTTOMLEFT",0,2},{"BOTTOMRIGHT","BOTTOMRIGHT",0,0}),"the bottom edge is 2 px")
    check(anchored(left,row,{"TOPLEFT","TOPLEFT",0,0},{"BOTTOMRIGHT","BOTTOMLEFT",2,0}),"the left edge is 2 px")
    check(anchored(right,row,{"TOPLEFT","TOPRIGHT",-2,0},{"BOTTOMRIGHT","BOTTOMRIGHT",0,0}),"the right edge is 2 px")
    check(top.color[4]==1,"the frame is opaque and has no fill")
    for _,edge in ipairs({top,bottom,left,right}) do
        check(edge.layer=="OVERLAY" and edge.sublevel==7,"every edge draws on overlay sublevel 7, above the row's own art")
    end
    -- A readable ResultBG is the anchor; a hidden one falls back to the row.
    local barRow=w.row(1)
    barRow.ResultBG=e.CreateFrame("Frame")
    e.LFGBrowseSearchEntry_Update(barRow)
    local bar=table.unpack(textures(barRow))
    check(bar.points[1][2]==barRow.ResultBG and bar.points[2][2]==barRow.ResultBG,"the frame hugs the row's ResultBG bar")
    local hiddenRow=w.row(1)
    hiddenRow.ResultBG=s.secret
    e.LFGBrowseSearchEntry_Update(hiddenRow)
    check(shade(p,hiddenRow)=="red" and textures(hiddenRow)[1].points[1][2]==hiddenRow,"a hidden ResultBG falls back to the row")
    -- A bar the client flags as a secret table is never an anchor, though its value reads.
    local flagged=w.row(1)
    flagged.ResultBG=e.CreateFrame("Frame")
    local issecrettable=e.issecrettable
    e.issecrettable=function(value) return value==flagged.ResultBG end
    e.LFGBrowseSearchEntry_Update(flagged)
    e.issecrettable=issecrettable
    check(shade(p,flagged)=="red" and textures(flagged)[1].points[1][2]==flagged and textures(flagged)[1].points[2][2]==flagged,"a ResultBG flagged secret falls back to the row")
    -- A second flagged row has its own four edges.
    check(#textures(barRow)==4 and textures(barRow)[1]~=textures(row)[1],"every row owns its edges")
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
    -- During the guard's back-off a skipped call still clears its row.
    local other=w.row(1)
    e.LFGBrowseSearchEntry_Update(other)
    check(shade(p,other)=="red","setup: a painted row before the back-off")
    p.Signals.setClock(function() return 1000 end)
    s.errorHandler=function() end
    p.LfgRead.listing=function() error("boom",0) end
    local third=w.row(1)
    e.LFGBrowseSearchEntry_Update(third); e.LFGBrowseSearchEntry_Update(third)
    e.LFGBrowseSearchEntry_Update(other)
    p.LfgRead.listing=read
    check(shade(p,other)=="none","a call skipped by the back-off clears its row")
    p.Signals.setClock(nil)
    s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
    -- Without a client error handler Signals.report raises: the hooked update must still not.
    local handler=e.geterrorhandler
    e.geterrorhandler=nil
    p.LfgRead.listing=function() error("boom",0) end
    check(pcall(e.LFGBrowseSearchEntry_Update,other),"a failing paint without an error handler does not raise into Blizzard's update")
    check(shade(p,other)=="none","and the row is cleared")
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
    for _,name in ipairs({"bookChanged","userDataChanged","guildChanged"}) do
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

-- Missing global after the addon loads: the feature is off for the session, silently.
do
    local p2,s2,e2=T.H.fresh(root,nil,nil,{region=3,time=100})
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
    e3.LFGBrowseSearchEntry_Update=function() end
    check(pcall(s3.event,s3,"ADDON_LOADED","WhoWho") and p3.initialized,"no hooksecurefunc: boot carries on")
    check(p3.LfgHighlight.frame==nil,"no hooksecurefunc: the feature is off, no waiter")
end

print("RESULT lfg-highlight simulated "..T.count().." passed")
