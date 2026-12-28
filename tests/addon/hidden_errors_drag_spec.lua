-- Simulated: the drags that run on every frame report a failure within the session budget, and each one still ends on release,
-- also while the wait after an error skips its frames. Fake widgets and cursor; no client proof.
local root=arg[1] or "."
local K=dofile(root.."/tests/addon/hidden_errors_support.lua")()
local check=K.check
local H=dofile(root.."/tests/addon/harness.lua")

-- A booted addon with a moved clock and a cursor the spec sets or breaks.
local function world()
    local p,s,e=H.fresh(root,{},nil,{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho")
    local w={p=p,s=s,e=e,now=100,x=1210,y=110,heard=K.collect(s),raised=0}
    p.Signals.setClock(function() return w.now end)
    e.GetCursorPosition=function() return w.x,w.y end
    local isDown=e.IsMouseButtonDown
    function w.break_(name) e[name]=function() error(name.." fault",0) end end
    function w.heal() e.GetCursorPosition=function() return w.x,w.y end; e.IsMouseButtonDown=isDown end
    -- One frame; a raise is what the client would count.
    function w.frame(f)
        w.now=w.now+.1
        local script=f.scripts.OnUpdate
        if script and not pcall(script,f,.1) then w.raised=w.raised+1 end
    end
    function w.hold(f,move) for _=1,3000 do if move then move() end; w.frame(f) end end
    function w.budget(label)
        local total=w.raised+#w.heard
        check(total>=1 and total<=3,label..": five minutes of one fault reach the handler at most 3 times ("..total..")")
        w.raised=0
        for i=#w.heard,1,-1 do w.heard[i]=nil end
    end
    return w
end

-- Minimap button.
do
    local w=world()
    local b=w.p.Launcher.button
    local function angle() return w.p.db.minimapAngle end
    local function start() b.scripts.OnDragStart(b) end
    local function stop() b.scripts.OnDragStop(b); check(b.scripts.OnUpdate==nil,"minimap: release ends the drag") end
    start(); w.frame(b)
    local first=angle(); w.x,w.y=0,900; w.frame(b)
    check(angle()~=first and w.raised==0,"minimap: a healthy drag moves the button")
    w.break_("GetCursorPosition")
    w.hold(b); w.budget("minimap")
    stop()
    w.heal(); w.now=w.now+31
    first=angle(); w.x,w.y=1210,110; start(); w.frame(b)
    check(angle()~=first and w.raised==0 and #w.heard==0,"minimap: healed, the next drag moves it")
    stop()
end

-- Window scale slider: its release is only noted by OnMouseUp and applied by the next frame.
do
    local w=world()
    local p,s=w.p,w.s
    p.Toggle()
    local S=p.Shell
    S.nav.settings:Click(); S.settingsTabs.general:Click()
    local slider=S.scaleSlider
    local low,high=p.ScaleLimits()
    local function other() return p.db.scale+.2<=high and p.db.scale+.2 or p.db.scale-.2 end
    local function press(value) s.leftDown=true; slider.scripts.OnMouseDown(slider,"LeftButton"); slider:SetValue(value) end
    local function release() slider.scripts.OnMouseUp(slider,"LeftButton"); s.leftDown=false; w.frame(slider) end
    local value=other()
    check(value>=low,"setup: the slider has room to move")
    press(value); w.frame(slider)
    check(slider.scripts.OnUpdate and p.db.scale~=value,"scale: a held drag previews only")
    release()
    check(slider.scripts.OnUpdate==nil and p.db.scale==value,"scale: a healthy release applies it")
    value=other(); press(value)
    w.break_("IsMouseButtonDown")
    w.hold(slider); w.budget("scale")
    check(slider.scripts.OnUpdate~=nil and p.db.scale~=value,"scale: a held drag survives the wait")
    release()
    check(slider.scripts.OnUpdate==nil and p.db.scale==value,"scale: a release during the wait ends the drag at once")
    check(w.raised==0,"scale: and raises nothing")
    w.heal(); w.now=w.now+31
    value=other(); press(value); w.frame(slider); release()
    check(slider.scripts.OnUpdate==nil and p.db.scale==value and w.raised==0 and #w.heard==0,"scale: healed, a drag applies again")
    -- Two failed frames leave a wait of at least .25 s; the release falls inside it and no OnMouseUp reports it.
    w.now=w.now+31; value=other(); press(value)
    w.break_("IsMouseButtonDown")
    w.frame(slider); w.frame(slider); w.heal()
    s.leftDown=false; w.frame(slider)
    check(slider.scripts.OnUpdate==nil and p.db.scale==value,"scale: a release without OnMouseUp ends the drag during the wait")
end

-- A scrollbar tall enough to drag, on the General page.
local function scrolled()
    local w=world()
    local p,s=w.p,w.s
    p.Toggle()
    local S=p.Shell
    S.nav.settings:Click(); S.settingsTabs.general:Click()
    S.layoutMode="compact"
    S.settings:SetSize(900,300); S.settings:Arrange(900)
    for _,node in ipairs(s.nodes) do
        if node.kind=="ScrollFrame" and node.scrollbar and node:IsVisible() then w.view=node end
    end
    w.bar=w.view.scrollbar
    w.bar.top=600
    check(w.bar:IsVisible() and w.bar.range>0,"setup: the page overflows")
    function w.at(offset) w.y=(600-offset)*w.bar:GetEffectiveScale() end
    return w
end

-- Scrollbar thumb.
do
    local w=scrolled()
    local s,bar,view=w.s,w.bar,w.view
    local thumb=bar.thumb
    local function press() w.at(bar.thumbTop+3); s.leftDown=true; s:fire(thumb,"OnMouseDown","LeftButton") end
    local function drag(by) w.at(bar.thumbTop+3+by); w.frame(thumb) end
    local function idle() return not bar.dragging and thumb.scripts.OnUpdate==nil end
    local function moves(label)
        local before=view:GetVerticalScroll()
        drag(before>0 and -20 or 20)
        check(view:GetVerticalScroll()~=before and w.raised==0 and #w.heard==0,label)
    end
    press(); moves("thumb: a healthy drag scrolls")
    w.break_("GetCursorPosition")
    w.hold(thumb); w.budget("thumb")
    check(bar.dragging and thumb.scripts.OnUpdate~=nil,"thumb: a held drag survives the wait")
    s.leftDown=false; w.frame(thumb)
    check(idle() and w.raised==0,"thumb: a button let go during the wait ends the drag at once")
    w.heal(); w.now=w.now+31
    press(); moves("thumb: healed, it drags again")
    s.leftDown=false; s:fire(thumb,"OnMouseUp","LeftButton")
    check(idle(),"thumb: release ends the drag")
    -- The button read itself failing: OnMouseUp still ends the drag.
    press()
    w.break_("IsMouseButtonDown")
    w.hold(thumb); w.budget("thumb, button read")
    s:fire(thumb,"OnMouseUp","LeftButton")
    check(idle(),"thumb: release ends the drag while the button read fails")
end

-- Held track click.
do
    local w=scrolled()
    local s,bar,view=w.s,w.bar,w.view
    local sets=0
    local rawSet=view.SetVerticalScroll
    view.SetVerticalScroll=function(self,v) sets=sets+1; return rawSet(self,v) end
    local function idle() return bar.scripts.OnUpdate==nil end
    local function press() view:SetVerticalScroll(0); w.p.Shell.settings:Arrange(900); w.at(bar:GetHeight()-1); s.leftDown=true; sets=0; s:fire(bar,"OnMouseDown","LeftButton") end
    local function repeats(label)
        check(sets==1,label..": the click pages once")
        for _=1,3 do w.frame(bar) end
        check(sets==1,label..": and waits before repeating")
        for _=1,4 do w.frame(bar) end
        check(sets>=2 and w.raised==0,label..": then repeats")
    end
    press(); repeats("track")
    s.leftDown=false; s:fire(bar,"OnMouseUp","LeftButton")
    check(idle(),"track: release ends the repeat")
    press()
    w.break_("GetCursorPosition")
    w.hold(bar); w.budget("track")
    check(not idle(),"track: a held press survives the wait")
    s.leftDown=false; w.frame(bar)
    check(idle() and w.raised==0,"track: a button let go during the wait ends the repeat at once")
    w.heal(); w.now=w.now+31
    press(); repeats("track, healed")
    s.leftDown=false; w.frame(bar)
    check(idle(),"track: a repeat with the button up ends")
    -- Each press starts its own delay and direction. The cursor is far off the track, so the thumb never reaches it.
    local function hold(top,cursor) view:SetVerticalScroll(top); w.p.Shell.settings:Arrange(900); w.at(cursor); s.leftDown=true; sets=0; s:fire(bar,"OnMouseDown","LeftButton") end
    local function letGo() s.leftDown=false; s:fire(bar,"OnMouseUp","LeftButton") end
    local function after(dt,pages,label) bar.scripts.OnUpdate(bar,dt); check(sets==pages,label.." ("..sets..")") end
    local below=bar:GetHeight()+50
    hold(0,below); after(.45,1,"track: no repeat before half a second"); letGo()
    hold(0,below); after(.45,1,"track: a new press starts its own delay")
    after(.1,2,"track: the first repeat after half a second")
    after(.11,3,"track: then one every tenth of a second")
    after(.11,4,"track: and again")
    letGo()
    hold(bar.range,-50); after(.55,2,"track: a press the other way repeats that way")
    check(view:GetVerticalScroll()<bar.range and w.raised==0 and #w.heard==0,"track: upward, and nothing raised")
    letGo()
end

K.finish("hidden-errors-drag")
