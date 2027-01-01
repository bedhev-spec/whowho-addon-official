-- The one-time guild leaderboard window: everybody gets it once after login, never in combat.
-- Only Disable and Keep it answer it. Escape and the client's own closing do not; nothing is sent before an answer.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/skin_support.lua")(root,H)
local T=dofile(root.."/tests/addon/leaderboard_support.lua")(root)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function copy(value)
    if type(value)~="table" then return value end
    local out={}
    for k,v in pairs(value) do out[k]=copy(v) end
    return out
end

-- C_Timer.After: the returned function runs what was queued, as the next frame does.
local function timers(env)
    local queue={}
    env.C_Timer={After=function(_,fn) queue[#queue+1]=fn end}
    return function()
        local due=queue; queue={}
        for _,fn in ipairs(due) do fn() end
    end
end
-- World entry: the client's handler closes every special window, before or after ours; then the next frame.
local function enterWorld(s,run,clientFirst)
    if clientFirst then s:closeSpecialWindows() end
    s:event("PLAYER_ENTERING_WORLD",true,false)
    if not clientFirst then s:closeSpecialWindows() end
    run()
end
-- One login. o: prefs (saved settings), combat (InCombatLockdown result), db (address book), without (no leaderboard file),
-- env (hook before the addon loads), stay (the world is not entered), clientFirst. answers lists the consent calls.
local function login(o)
    o=o or {}
    local p,s,e=H.fresh(root,o.prefs,nil,{region=3,time=1000,db=o.db})
    local state={combat=o.combat==true,answers={}}
    e.InCombatLockdown=function() return state.combat end
    state.run=timers(e)
    if o.env then o.env(e,s,p) end
    if o.without then p.GuildLeaderboard=nil
    else
        local consent=p.GuildLeaderboard.consent
        p.GuildLeaderboard.consent=function(startNow)
            state.answers[#state.answers+1]=tostring(startNow)
            return consent(startNow)
        end
    end
    s:event("ADDON_LOADED","WhoWho")
    if not o.stay then enterWorld(s,state.run,o.clientFirst) end
    return p,s,e,state
end
local function answers(state) return table.concat(state.answers,",") end
local function notice(e) return e.WhowhoPreviewNewLookNotice end
local function shown(e) local f=notice(e); return f~=nil and f:IsShown() end
local function button(f,text)
    for _,n in ipairs(f.children) do
        if n.kind=="Button" and n.label and n.label:GetText()==text then return n end
    end
end
-- Every node of a kind under a frame, in creation order.
local function nodes(f,kind,out)
    out=out or {}
    for _,n in ipairs(f.children) do
        if n.kind==kind then out[#out+1]=n end
        if n.kind=="Frame" then nodes(n,kind,out) end
    end
    return out
end
-- The title sits in the header frame, the two rows on the window.
local function strings(f)
    local title,rows
    rows={}
    for _,n in ipairs(f.children) do if n.kind=="FontString" then rows[#rows+1]=n end end
    for _,child in ipairs(f.children) do
        if child.kind=="Frame" and child.SetClipsChildrenArgs then title=nodes(child,"FontString")[1] end
    end
    return title,rows
end
local function header(f)
    for _,child in ipairs(f.children) do if child.kind=="Frame" and child.SetClipsChildrenArgs then return child end end
end
-- Other modules (Fellowship, invites) also listen on unnamed frames: a waiter is one more than a login with the window seen.
local baseline
local function regenFrames(s)
    local n=0
    for _,f in ipairs(s.nodes) do if f.events.PLAYER_REGEN_ENABLED and f.kind=="Frame" and not f.name then n=n+1 end end
    return n
end
local function waiting(s)
    if not baseline then
        local _,s0=login{prefs={scale=1,leaderboardNoticeSeen=true}}
        baseline=regenFrames(s0)
    end
    return regenFrames(s)>baseline
end

local TITLE="Guild leaderboard"
local ROWS={"New tab Guild > Leaderboard: who leads in Friends, Blacklist and achievements?","Shares your totals, never the names on your lists.","Time to share the addon with your guild!"}

-- A new install gets it too, with the plan's texts and Keep it as the primary button.
local p,s,e,state=login()
check(shown(e),"a new install gets the window")
check(p.NewLookNotice.waiting()==true,"banners wait while it is up")
check(p.db.leaderboardNoticeSeen==nil and answers(state)=="","nothing answered yet")
local f=notice(e)
local title,rows=strings(f)
check(title:GetText()==TITLE and #rows==3 and rows[1]:GetText()==ROWS[1] and rows[2]:GetText()==ROWS[2] and rows[3]:GetText()==ROWS[3],"title and three rows")
local keep,no=button(f,"Keep it"),button(f,"Disable")
check(keep and keep.rounded=="primary","Keep it is the primary button")
check(no and no.rounded=="quiet","Disable is the other one")
check(#nodes(f,"Button")==2,"Disable and Keep it only")
check(f:GetWidth()==390 and f:GetPoint()=="CENTER","390 wide, centred")
check(f:GetFrameStrata()=="FULLSCREEN_DIALOG","above the WhoWho window")
check(f.EnableMouseArgs and f.EnableMouseArgs[1]==true,"takes mouse clicks")
local medal
for _,n in ipairs(nodes(f,"Texture")) do
    if n.texture==p.media.."Achievement-friend-fellowship.tga" then medal=n end
end
check(medal and medal:GetWidth()==44 and medal:GetHeight()==44,"the medallion")
local entries=0
for _,name in ipairs(e.UISpecialFrames) do if name=="WhowhoPreviewNewLookNotice" then entries=entries+1 end end
check(entries==1,"one Escape entry")
check(not waiting(s),"no combat wait out of combat")

-- Dragged by the left button, held on screen, the place not kept; a window hidden mid-drag stops moving.
check(f.SetMovableArgs[1]==true and f.SetClampedToScreenArgs[1]==true and f.RegisterForDragArgs[1]=="LeftButton","draggable and clamped")
f.scripts.OnDragStart(f)
check(f.moving==true,"a drag moves the window")
f.scripts.OnDragStop(f)
check(f.moving==false and f.SetUserPlacedArgs[1]==false,"released: stopped, the place is not saved")
f.scripts.OnDragStart(f); f:Hide()
check(f.moving==false,"hidden mid-drag: stopped")
f.scripts.OnDragStop(f)
check(f.moving==false and p.db.leaderboardNoticeSeen==nil and answers(state)=="","the later release is harmless and answers nothing")
f:Show()
keep:Click()
check(not shown(e) and p.db.leaderboardNoticeSeen==true and p.NewLookNotice.waiting()==false,"Keep it closes it and marks it seen")
check(answers(state)=="true" and p.db.guildLeaderboard==true,"Keep it is one consent, sharing on: "..answers(state))

-- Second login: none, and the flag survives.
local saved=copy(p.db)
local _,s2,e2=login{prefs=saved}
check(notice(e2)==nil and not waiting(s2),"a second login shows nothing and waits for nothing")
check(e2.WhowhoPreviewDB.leaderboardNoticeSeen==true,"the flag survives a login")
check(login{prefs=copy(p.db),stay=true}.NewLookNotice.waiting()==false,"an answered window holds no banner before world entry")

-- An older save gets it, also one that only holds the address book, and one that had the old notice.
check(shown(select(3,login{db={version=1}})),"address book data alone")
check(shown(select(3,login{prefs={scale=1,newLookNoticeSeen=true}})),"the old notice's key means nothing now")

-- That is no answer: not marked, banners released, gone for this session, back at the next login.
local p3,s3,e3,state3=login{prefs={scale=1}}
s3:closeSpecialWindows()
check(not shown(e3),"Escape closes it")
check(p3.db.leaderboardNoticeSeen==nil and answers(state3)=="","Escape answers nothing: "..answers(state3))
check(p3.NewLookNotice.waiting()==false,"banners no longer wait")
p3.NewLookNotice.start()
check(not shown(e3) and p3.NewLookNotice.waiting()==false,"it stays closed for the session")
local _,_,again3=login{prefs=copy(p3.db)}
check(shown(again3),"and shows again after a reload")

-- A parent hide (Alt+Z) is no answer; the client also closes every window when the interface returns.
local p4,s4,e4,state4=login{prefs={scale=1}}
e4.UIParent:Hide(); e4.UIParent:Show(); s4:closeSpecialWindows()
check(p4.db.leaderboardNoticeSeen==nil and answers(state4)=="","a parent hide answers nothing")

-- Disable: one answer, sharing off, seen for good, and WhoWho stays closed.
local p5,_,e5,state5=login{prefs={scale=1}}
button(notice(e5),"Disable"):Click()
check(not shown(e5) and p5.db.leaderboardNoticeSeen==true and p5.NewLookNotice.waiting()==false,"Disable closes it and marks it seen")
check(answers(state5)=="false" and p5.db.guildLeaderboard==false,"one answer, sharing off: "..answers(state5))
check(not (p5.Shell.window and p5.Shell.window:IsShown()),"WhoWho does not open")
local _,_,e6=login{prefs=copy(p5.db)}
check(notice(e6)==nil,"it never comes back")

-- Combat defers the window until PLAYER_REGEN_ENABLED, then stops listening.
local p8,s8,e8,st=login{prefs={scale=1},combat=true}
check(notice(e8)==nil and waiting(s8) and p8.NewLookNotice.waiting()==true,"combat: no frame, waiting")
s8:event("PLAYER_REGEN_ENABLED")
check(notice(e8)==nil and waiting(s8),"still in combat lockdown: keeps waiting")
st.combat=false
s8:event("PLAYER_REGEN_ENABLED")
check(shown(e8),"combat ends: the window shows")
check(not waiting(s8),"PLAYER_REGEN_ENABLED is unregistered once shown")
s8:event("PLAYER_REGEN_ENABLED")
local frames=0
for _,n in ipairs(s8.nodes) do if n.name=="WhowhoPreviewNewLookNotice" then frames=frames+1 end end
check(frames==1,"one frame only")

-- The client closes the window at world entry: it comes one frame later, whichever handler runs first.
for _,clientFirst in ipairs({true,false}) do
    local tag=clientFirst and "client first: " or "client last: "
    local q,qs,qe,qst=login{prefs={scale=1},stay=true}
    check(notice(qe)==nil and q.NewLookNotice.waiting()==true,tag.."nothing at ADDON_LOADED, banners wait")
    enterWorld(qs,function() end,clientFirst)
    check(notice(qe)==nil and q.NewLookNotice.waiting()==true,tag.."nothing before the next frame")
    qst.run()
    check(shown(qe) and q.NewLookNotice.waiting()==true,tag.."shown after world entry")
    -- A loading screen closes it with no answer; nothing more this session.
    enterWorld(qs,function() end,clientFirst)
    check(not shown(qe) and q.NewLookNotice.waiting()==false and q.db.leaderboardNoticeSeen==nil,tag.."a loading screen is no answer and holds nothing")
    qst.run()
    check(not shown(qe) and answers(qst)=="",tag.."and shows nothing again")
end

-- The combat rule applies when the window would come, not when the addon loads.
do
    local q,qs,qe,qst=login{prefs={scale=1},stay=true}
    qst.combat=true
    enterWorld(qs,qst.run)
    check(notice(qe)==nil and q.NewLookNotice.waiting()==true,"combat at world entry: no window, waiting")
    local _,rs,re,rst=login{prefs={scale=1},stay=true,combat=true}
    rst.combat=false
    enterWorld(rs,rst.run)
    check(shown(re),"combat over at world entry: shown")
end

-- A refused registration: no window, and the banners are not held.
local function refusing(event,mode)
    return function(e,_,p)
        local start=p.NewLookNotice.start
        p.NewLookNotice.start=function()
            local create=e.CreateFrame
            e.CreateFrame=function(...)
                local f=create(...)
                local register=f.RegisterEvent
                f.RegisterEvent=function(self,asked)
                    if asked~=event then return register(self,asked) end
                    if mode=="throws" then error("cannot register") end
                    return false
                end
                return f
            end
            start()
            e.CreateFrame=create
        end
    end
end
for _,event in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_REGEN_ENABLED"}) do
    for _,mode in ipairs({"throws","false"}) do
        local tag=event.." "..mode..": "
        local q,_,qe=login{prefs={scale=1},combat=true,env=refusing(event,mode)}
        check(notice(qe)==nil and q.NewLookNotice.waiting()==false,tag.."no window, nothing waits")
        check(q.db.leaderboardNoticeSeen==nil,tag.."not marked")
    end
end

-- A missing timer, or one that fails: the same, and only the failure is reported.
for _,failing in ipairs({false,true}) do
    local reports={}
    local q,_,qe=login{prefs={scale=1},env=function(e,s)
        e.C_Timer=failing and {After=function() error("no timer") end} or {}
        s.errorHandler=function(err) reports[#reports+1]=tostring(err) end
    end}
    check(notice(qe)==nil and q.NewLookNotice.waiting()==false,"no timer: no window, nothing waits")
    check(q.db.leaderboardNoticeSeen==nil,"no timer: not marked")
    if failing then check(#reports==1 and reports[1]:find("no timer",1,true),"a failing timer is reported once")
    else check(#reports==0,"a missing timer is not reported: "..table.concat(reports," / ")) end
end

-- Started after the world was entered (P.Init from the slash command): no event is coming.
do
    local q,_,qe,qst=login{prefs={scale=1},stay=true,env=function(e) e.IsLoggedIn=function() return true end end}
    check(notice(qe)==nil and q.NewLookNotice.waiting()==true,"late start: waits one frame")
    qst.run()
    check(shown(qe),"late start: shown without an event")
end

-- Unreadable combat state keeps waiting.
local _,s13,e13=H.fresh(root,{scale=1},nil,{region=3,time=1000})
e13.InCombatLockdown=function() return nil end
local run13=timers(e13)
s13:event("ADDON_LOADED","WhoWho")
enterWorld(s13,run13)
check(notice(e13)==nil and waiting(s13),"unreadable combat state keeps waiting")

-- Without the leaderboard file (update applied with /reload): no window, nothing marked, nothing waits.
for _,combat in ipairs({false,true}) do
    local q,s9,e9=login{without=true,combat=combat,prefs={scale=1}}
    check(notice(e9)==nil and not waiting(s9) and q.NewLookNotice.waiting()==false,"no module: no window")
    check(q.db.leaderboardNoticeSeen==nil,"no module: not marked as seen")
end

-- A build that throws midway (rim frame) leaves nothing visible, even when started again.
local p14,s14,e14=H.fresh(root,{scale=1},nil,{region=3,time=1000})
e14.InCombatLockdown=function() return false end
local run14=timers(e14)
local realCreate=e14.CreateFrame
-- Only the window's own build throws: other boot steps create anonymous frames too.
local building=false
e14.CreateFrame=function(kind,name,...)
    if building and name==nil and kind=="Frame" and e14.WhowhoPreviewNewLookNotice then error("boom") end
    return realCreate(kind,name,...)
end
local reports14={}
s14.errorHandler=function(err) reports14[#reports14+1]=tostring(err) end
s14:event("ADDON_LOADED","WhoWho")
building=true
enterWorld(s14,run14)
building=false
check(p14.NewLookNotice.waiting()==false,"a failed build holds no banner")
check(p14.initialized==true and p14.db.leaderboardNoticeSeen==nil,"a throwing window does not break the boot or mark it seen")
check(#reports14==1 and reports14[1]:find("boom",1,true),"it is reported once")
check(e14.WhowhoPreviewNewLookNotice~=nil and not notice(e14):IsVisible(),"nothing of the half-built frame is visible")
p14.NewLookNotice.start()
enterWorld(s14,run14)
check(not notice(e14):IsVisible() and p14.NewLookNotice.waiting()==false,"a second start does not show it")
check(p14.db.leaderboardNoticeSeen==nil and #e14.UISpecialFrames==0,"no flag and no Escape entry after a failed build")

-- Layering: above the main window strata.
local p15,s15,e15=H.fresh(root,{scale=1},nil,{region=3,time=1000})
e15.InCombatLockdown=function() return false end
e15.IsInRaid=function() return false end
e15.GetNumSubgroupMembers=function() return 0 end
local run15=timers(e15)
s15:event("ADDON_LOADED","WhoWho")
enterWorld(s15,run15)
p15.Toggle()
local strata={BACKGROUND=1,LOW=2,MEDIUM=3,HIGH=4,DIALOG=5,FULLSCREEN=6,FULLSCREEN_DIALOG=7,TOOLTIP=8}
check(shown(e15) and p15.Shell.window:IsShown(),"window and notice both shown")
check(strata[notice(e15):GetFrameStrata()]>strata[p15.Shell.window:GetFrameStrata()],"the notice is above the window")

-- Three languages in both themes: header, separator, rows and buttons inside the window, nothing over anything else.
local heights={}
for _,language in ipairs({"enUS","frFR","deDE"}) do
    for _,theme in ipairs({"whowho","forever"}) do
        local tag=language.." "..theme..": "
        local forever=theme=="forever"
        local q,qs,qe=K.boot(1284,{leaderboardNoticeSeen=false,theme=forever and "forever" or nil},nil,language)
        qe.InCombatLockdown=function() return false end
        enterWorld(qs,timers(qe))
        local g=notice(qe)
        check(g and g:IsShown(),tag.."shown")
        check((g.skinSurface~=nil)==forever,tag.."dressed by the theme")
        local heading,lines=strings(g)
        check(heading:GetText()==q.L(TITLE) and lines[1]:GetText()==q.L(ROWS[1]) and lines[2]:GetText()==q.L(ROWS[2]) and #lines==3 and lines[3]:GetText()==q.L(ROWS[3]),tag.."texts")
        check(lines[1]:GetText():find(q.L("Guild").." > "..q.L("Leaderboard"),1,true),tag.."names the tab and the page as they are called")
        if language~="enUS" then check(lines[1]:GetText()~=ROWS[1] and lines[3]:GetText()~=ROWS[3] and heading:GetText()~=TITLE,tag.."translated") end
        local W,H_=g:GetWidth(),g:GetHeight()
        -- The header: inside the outline (1 px, or 8 in the Forever art), 56 high plus the separator, the copper line across it.
        local head=header(g)
        local inset=forever and 8 or 1
        local point,x,y=head:GetPoint(1)
        check(point=="TOPLEFT" and x==inset and y==-inset,tag.."header corner")
        point,x,y=head:GetPoint(2)
        check(point=="TOPRIGHT" and x==-inset and y==-inset and head:GetHeight()==57,tag.."header spans the inside")
        check(head.SetClipsChildrenArgs[1]==true,tag.."the header clips its fill")
        local band,line,medallion
        for _,n in ipairs(head.children) do
            if n.kind=="Texture" and n.layer=="BORDER" and n.height==1 then line=n
            elseif n.texture==q.media.."Achievement-friend-fellowship.tga" then medallion=n
            elseif n.kind=="Texture" and n.layer=="BACKGROUND" then band=n end
        end
        check(band and (forever or band.allPoints==g and band.texture==q.media.."LedgerDialogFill.tga"),tag.."the band fill")
        local fill,header_=forever and band.color or band.vertexColor,q.colors.header
        check(fill[1]==header_[1] and fill[2]==header_[2] and fill[3]==header_[3],tag.."the band in the header colour")
        check(line and line:GetPoint(1)=="BOTTOMLEFT" and line:GetPoint(2)=="BOTTOMRIGHT",tag.."the separator closes the header")
        local drawn,want=line.color,forever and q.colors.teal or q.colors.copper
        check(drawn[1]==want[1] and drawn[2]==want[2] and drawn[3]==want[3],tag.."the theme's bronze")
        if forever then check(math.floor(drawn[1]*255+.5)==0xB0 and math.floor(drawn[2]*255+.5)==0x88 and math.floor(drawn[3]*255+.5)==0x50,tag.."not the bright gold") end
        -- Title beside the medallion, both inside.
        local _,mx=medallion:GetPoint()
        local _,anchor,_,gap=heading:GetPoint()
        check(anchor==medallion and gap>0 and mx+inset==18,tag.."title right of the medallion")
        check(mx+inset+medallion:GetWidth()+gap+heading:GetWidth()<=W-18,tag.."title inside")
        check(heading:GetStringHeight()<=56 and medallion:GetHeight()<=56,tag.."title and medallion fit the band")
        -- Rows under the separator, each with its sign, the second 10 under the first.
        local _,rx,ry=lines[1]:GetPoint()
        local top=-ry
        check(top>inset+57 and rx==46 and rx+lines[1]:GetWidth()<=W-18,tag.."first row under the header, inside")
        -- Each row 10 under the one before, so none overlaps.
        for index=2,3 do
            local point,above,edge,dx,down=lines[index]:GetPoint()
            check(point=="TOPLEFT" and above==lines[index-1] and edge=="BOTTOMLEFT" and dx==0 and down==-10
                and lines[index]:GetWidth()==lines[1]:GetWidth(),tag.."row "..index.." under the one before")
        end
        -- One sign a row, centred in one column, left of the text: two glyphs, then the mascot.
        local signs={}
        for _,n in ipairs(g.children) do
            if n.kind=="Texture" then
                local point,owner,_,sx,sy=n:GetPoint()
                for index=1,3 do
                    if point=="CENTER" and owner==lines[index] then
                        check(not signs[index] and rx+sx==26 and sy==-8 and sx+n:GetWidth()/2<0,tag.."sign "..index.." in the column")
                        signs[index]=n
                    end
                end
            end
        end
        check(signs[1] and signs[2] and signs[3],tag.."three signs")
        check(signs[1].texture==q.media.."LedgerGlyphs.tga" and signs[2].texture==signs[1].texture
            and signs[3].texture==q.media.."MascotBadge.tga" and signs[3]:GetWidth()==18 and signs[3]:GetHeight()==18,tag.."the mascot closes")
        -- Buttons on one line, filling the inside width, under the rows.
        local n,k=button(g,q.L("Disable")),button(g,q.L("Keep it"))
        local np,nx,ny=n:GetPoint()
        local kp,kx,ky=k:GetPoint()
        check(np=="BOTTOMLEFT" and kp=="BOTTOMRIGHT" and nx==18 and kx==-18 and ny==16 and ky==16,tag.."button anchors")
        check(n:GetWidth()+8+k:GetWidth()==W-36 and n:GetWidth()>=112,tag.."the buttons fill the row")
        for _,b in ipairs({n,k}) do
            check(b.label:GetUnboundedStringWidth()+(b.icon and b.icon:GetWidth()+7 or 0)<=b:GetWidth(),tag.."caption fits")
        end
        local under=top+math.ceil(lines[1]:GetStringHeight())+10+math.ceil(lines[2]:GetStringHeight())+10+math.ceil(lines[3]:GetStringHeight())
        local space=H_-ny-n:GetHeight()-under
        check(space>=12 and space<=24,tag.."gap under the rows: "..space)
        -- The tick takes the caption's colour, also under the pointer.
        local function same()
            local a,b=k.icon.vertexColor,k.label.textColor
            return a[1]==b[1] and a[2]==b[2] and a[3]==b[3]
        end
        check(k.icon and not n.icon and same(),tag.."the tick is coloured as the caption")
        k.scripts.OnEnter(k)
        check(same(),tag.."also hovered")
        heights[language..theme]=H_
    end
end
check(heights.frFRwhowho>=heights.enUSwhowho,"the longer text makes a window at least as tall")

-- The height follows the measured text: a longer row grows the window by exactly what it gained, the buttons stay under.
local function measured(longer)
    local q,qs,qe=K.boot(1284,{leaderboardNoticeSeen=false},nil,"frFR",function(p)
        if longer then p.localeFr[ROWS[longer]]=string.rep(p.localeFr[ROWS[longer]].." ",4) end
    end)
    qe.InCombatLockdown=function() return false end
    enterWorld(qs,timers(qe))
    local g=notice(qe)
    local _,lines=strings(g)
    local heights,sum={},0
    for index,line in ipairs(lines) do heights[index]=math.ceil(line:GetStringHeight()); sum=sum+heights[index] end
    local _,_,top=lines[1]:GetPoint()
    local keep=button(g,q.L("Keep it"))
    local _,_,up=keep:GetPoint()
    -- Under the rows and their two 10 px gaps, down to the top of the buttons.
    return g:GetHeight(),heights,g:GetHeight()-up-keep:GetHeight()-(-top+sum+20)
end
local height0,before,space=measured()
for index=1,3 do
    local height,after,gap=measured(index)
    local gained=after[index]-before[index]
    check(gained>0 and height-height0==gained,"row "..index.." longer: the window grows by "..gained..", got "..(height-height0))
    check(gap==space and gap>0,"row "..index.." longer: the buttons stay under the rows")
end

-- Sending, with the real module and a guildmate.
local function world(roll)
    local b=T.bus()
    local c=b:member("New Player",{seen=false,roll=roll})
    c.e.InCombatLockdown=function() return false end
    b:advance(100)
    return b,c
end
for _,case in ipairs({{0,10},{T.LONGEST,20}}) do
    local b,c=world(case[1])
    check(shown(c.e) and #T.sent(b,c)==0,"nothing is sent while the window is up")
    button(notice(c.e),"Keep it"):Click()
    b:advance(case[2]-0.01)
    check(#T.sent(b,c)==0,"not before "..case[2].." seconds")
    b:advance(0.02)
    local messages=T.sent(b,c)
    check(#messages==1 and messages[1].totals~="","Keep it sends after "..case[2].." seconds")
end
-- Closed without an answer: nothing is sent now or after a reload, until a button is pressed.
do
    local b,c=world()
    c.s:closeSpecialWindows()
    b:advance(400)
    check(#T.sent(b,c)==0 and c.p.db.leaderboardNoticeSeen==nil,"Escape sends nothing")
    c.lb.setSharing(false); c.lb.setSharing(true)
    b:advance(400)
    check(#T.sent(b,c)==0,"switching off and on before an answer is no consent")
    c.online=false
    local again=b:member("New Player",{seen=false,prefs=c.e.WhowhoPreviewDB,board=c.e.WhowhoLeaderboardDB})
    again.e.InCombatLockdown=function() return false end
    b:advance(400)
    check(shown(again.e) and #T.sent(b,again)==0,"the next login asks again and still sends nothing")
    button(notice(again.e),"Keep it"):Click()
    b:advance(400)
    check(#T.sent(b,again)==1,"Keep it then sends")
    check(#b.reports==0,"no report: "..table.concat(b.reports," / "))
end
-- Disable: nothing now, at the next login, or ever; the switch turns it on again in the same session.
do
    local b,c=world()
    c.e.IsInRaid=function() return false end
    c.e.GetNumSubgroupMembers=function() return 0 end
    button(notice(c.e),"Disable"):Click()
    b:advance(400)
    check(#T.sent(b,c)==0 and not c.lb.sharing(),"Disable sends nothing")
    c.online=false
    local again=b:member("New Player",{seen=false,prefs=c.e.WhowhoPreviewDB,board=c.e.WhowhoLeaderboardDB})
    b:advance(400)
    check(notice(again.e)==nil and #T.sent(b,again)==0,"the next login neither asks nor sends")
    check(#b.reports==0,"no report: "..table.concat(b.reports," / "))
end
do
    local b,c=world()
    c.e.IsInRaid=function() return false end
    c.e.GetNumSubgroupMembers=function() return 0 end
    button(notice(c.e),"Disable"):Click()
    c.p.Shell.OpenSharingSetting()
    local share=c.p.Shell.guildLeaderboardShare
    check(share:IsVisible() and not share:GetChecked(),"the switch is off")
    share:Click()
    b:advance(1)
    local messages=T.sent(b,c)
    check(c.lb.sharing() and #messages==1 and messages[1].totals~="","on again in Settings sends at once: "..#messages)
    check(#b.reports==0,"no report: "..table.concat(b.reports," / "))
end
-- An earlier line of yours still out: Disable takes it back with one empty line.
do
    local b=T.bus()
    local c=b:member("Old Sharer")
    b:advance(100)
    check(#T.sent(b,c)==1,"setup: a line is out")
    c.online=false
    local prefs=copy(c.e.WhowhoPreviewDB); prefs.leaderboardNoticeSeen=nil
    local mark=#b.lb
    local again=b:member("Old Sharer",{seen=false,prefs=prefs,board=c.e.WhowhoLeaderboardDB})
    again.e.InCombatLockdown=function() return false end
    b:advance(1)
    check(shown(again.e),"setup: asked again")
    button(notice(again.e),"Disable"):Click()
    b:advance(400)
    local messages=T.sent(b,again,mark)
    check(#messages==1 and messages[1].totals=="","only the removal goes out: "..#messages)
end
-- Settings or the leaderboard page open behind the window show the off state at once.
for _,page in ipairs({"settings","leaderboard"}) do
    local q,qs,qe=K.boot(1284,{leaderboardNoticeSeen=false},nil,"enUS")
    qe.InCombatLockdown=function() return false end
    enterWorld(qs,timers(qe))
    local S=q.Shell
    if not S.window:IsShown() then q.Toggle() end
    if page=="settings" then
        S.nav.settings:Click(); S.settingsTabs.general:Click()
        check(S.guildLeaderboardShare:IsVisible() and S.guildLeaderboardShare:GetChecked(),"setup: the switch is on")
        button(notice(qe),"Disable"):Click()
        check(not S.guildLeaderboardShare:GetChecked(),"the switch shows off at once")
    else
        S.nav.guildBlacklist:Click(); S.guildSwitch.buttons.guildLeaderboard:Click()
        local about=S.leaderboard.about
        check(about:IsVisible() and not about.settings:IsVisible(),"setup: the page shows sharing on")
        button(notice(qe),"Disable"):Click()
        check(about.settings:IsVisible(),"the page shows the off state at once")
    end
end

check(H.forbiddenCalls==0 and T.H.forbiddenCalls==0,"no forbidden native call")
print("RESULT new_look_notice "..count.." passed")
