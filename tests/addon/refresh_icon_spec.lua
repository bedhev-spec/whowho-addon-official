-- Refresh rosters icon button: icon-only skin, state tooltip and header layout. Simulated widgets only.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; if not value then print("FAIL "..label); os.exit(1) end end

local function fresh(viewport,locale)
    local config={region=3,time=100}
    local p,s,e=H.fresh(root,nil,viewport,config)
    if locale then e.GetLocale=function() return locale end end
    e.InCombatLockdown=function() return false end
    e.C_Secrets={ShouldUnitIdentityBeSecret=function() return false end}
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return 0 end
    e.C_Club={GetGuildClubId=function() end,AreMembersReady=function() return true end,GetClubMembers=function() return {} end}
    e.Enum={ClubMemberPresence={Online=1,Away=2,Busy=3,Offline=4}}
    e.C_RecentAllies={IsSystemSupported=function() return true end,IsSystemEnabled=function() return true end,
        IsRecentAllyDataReady=function() return true end,GetRecentAllies=function() return {} end}
    s:event("ADDON_LOADED","WhoWho")
    p.Toggle()
    return p,s,e,p.Shell,config
end
local function addFriend(p,letter)
    check(p.manual.save(nil,"friend","Friend"..letter.." Kin","",nil,nil),"saved friend "..letter)
    p.Shell.Refresh()
end
local function tipLines(e) return e.GameTooltip:GetText() end

-- Icon only: no caption, 32 x 32, the refreshAll glyph centered, secondary skin.
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local p,s,e,S=fresh(nil,locale)
    local b=S.refreshButton
    check(b.label:GetText()=="" and not b.label:IsShown(),locale.." no label text")
    check(b:GetWidth()==32 and b:GetHeight()==32,locale.." 32 px square")
    check(b.rounded=="quiet" and b.flatFill and #b.flatEdge==1,locale.." secondary rounded skin")
    local col,row=18%4,math.floor(18/4)
    check(b.icon and b.icon.texCoord[1]==(col*32+4)/128 and b.icon.texCoord[3]==(row*32+4)/256,locale.." glyph is refreshAll (18)")
    local point,_,_,x,y=b.icon:GetPoint()
    check(point=="CENTER" and x==0 and y==0,locale.." glyph centered on the button")
    check(b.icon:GetWidth()==22 and b.icon:GetHeight()==22,locale.." glyph is 22 px in the 32 px button")
end

-- Tooltip: title, help and a state line for ready, cooldown, running and blocked, in both languages.
for _,case in ipairs({
    {"enUS","Refresh rosters","Ready in 30 s","Refreshing…","Refresh is unavailable right now."},
    {"frFR","Actualiser","Prêt dans 30 s",nil,"Actualisation indisponible pour l’instant."},
    {"deDE","Aktualisieren","Bereit in 30 s",nil,"Aktualisieren ist gerade nicht verfügbar."},
}) do
    local locale,title,cooling,busyLine,blockedLine=case[1],case[2],case[3],case[4],case[5]
    local p,s,e,S,config=fresh(nil,locale)
    local b,L=S.refreshButton,p.L
    addFriend(p,"A")
    local help=L("Checks your group, guild, and Recent Allies. Check status can also try Who for an eligible Friend.")
    s:fire(b,"OnEnter")
    check(tipLines(e)==title.."\n"..help and b:IsEnabled(),locale.." ready tooltip is the title and the help")
    s:fire(b,"OnLeave")
    b:Click()
    check(not b:IsEnabled() and b:IsShown(),locale.." a click starts the refresh and disables the button")
    s:fire(b,"OnEnter")
    check(tipLines(e)==title.."\n"..help.."\n"..cooling,locale.." cooldown tooltip counts down: "..tipLines(e))
    check(b:GetScript("OnUpdate")~=nil,locale.." the countdown ticks while cooling")
    config.time=config.time+10; s:fire(b,"OnUpdate",.25)
    check(e.GameTooltip:IsShown() and tipLines(e)==title.."\n"..help.."\n"..L("Ready in %d s",20),locale.." the shown tooltip updates live")
    s:fire(b,"OnLeave")
    local batch=p.manual.batchRefresh
    local real=batch.state
    batch.state=function() return true,0,"Refreshing Friends…" end
    S.UpdateBatchRefresh(); s:fire(b,"OnEnter")
    check(not b:IsEnabled() and tipLines(e)==title.."\n"..help.."\n"..L("Refreshing…"),locale.." running tooltip and disabled look")
    check(busyLine==nil or tipLines(e):find(busyLine,1,true),locale.." running line text")
    s:fire(b,"OnLeave")
    batch.state=function() return false,nil end
    S.UpdateBatchRefresh(); s:fire(b,"OnEnter")
    check(not b:IsEnabled() and tipLines(e)==title.."\n"..help.."\n"..L("Refresh is unavailable right now."),locale.." blocked tooltip")
    check(blockedLine==nil or tipLines(e):find(blockedLine,1,true),locale.." blocked line text")
    s:fire(b,"OnLeave")
    batch.state=real
end
do
    local p=fresh(nil,"frFR")
    check(p.L("Ready in %d s",16)=="Prêt dans 16 s","French countdown reads Prêt dans 16 s")
end

-- Disabled look: outline, faint edge and muted glyph; the click does nothing.
do
    local p,s,e,S=fresh()
    local b,C=S.refreshButton,p.colors
    local function same(a,c) for i=1,4 do if math.abs(a[i]-c[i])>1e-9 then return false end end return true end
    addFriend(p,"A")
    check(same(b.icon.vertexColor,C.secondaryText),"enabled glyph is tinted like the secondary label")
    b:Click()
    check(same(b.flatFill.vertexColor,C.clear) and same(b.icon.vertexColor,C.disabled),"disabled button is an outline with the shared disabled glyph grey")
    local before=p.db.refreshReadyAt
    b:Click()
    check(p.db.refreshReadyAt==before,"a second click inside the cooldown changes nothing")
end

-- Header: title, count, Refresh and Add never overlap, at minimum, compact, intermediate and wide windows.
local function box(frame,x,width) return {x,x+width} end
local function apart(a,b) return a[2]<=b[1] or b[2]<=a[1] end
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    for _,viewport in ipairs({{504,800},{606,800},{720,800},{984,800},{1010,800},{1292,800}}) do
        local p,s,e,S=fresh(viewport,locale)
        for _,letter in ipairs({"A","B","C","D","E","F","G"}) do addFriend(p,letter) end
        S.nav.friend:Click(); S.Refresh()
        local tag=locale.." "..viewport[1]..": "
        local W=S.list:GetWidth()
        local add=S.addButton
        local addBox={W-24-add:GetWidth(),W-24}
        local title=box(S.pageTitle,24,math.ceil(S.pageTitle:GetUnboundedStringWidth())+2)
        local refresh
        local point=S.refreshButton:GetPoint()
        if point=="RIGHT" then
            refresh={addBox[1]-8-32,addBox[1]-8}
            local cnt=box(S.count,title[2]+16,math.ceil(S.count:GetUnboundedStringWidth()))
            check(apart(title,refresh) and apart(cnt,refresh) and apart(cnt,addBox) and apart(refresh,addBox),tag.."inline header does not overlap")
            check(apart(title,cnt) and cnt[2]<=refresh[1],tag.."count sits between the title and Refresh")
        else
            local _,x,y=S.refreshButton:GetPoint()
            check(x==24 and -y>=15+36,tag.."stacked Refresh sits below the title row")
            local cnt=box(S.count,24+32+10,math.ceil(S.count:GetUnboundedStringWidth()))
            check(cnt[2]<=W-24,tag.."stacked count stays inside the list")
        end
        check(refresh==nil or (refresh[1]>=24 and refresh[2]<=addBox[1]),tag.."Refresh stays left of Add")
        check(addBox[1]>=24,tag.."Add stays inside the list")
        check(S.refreshButton:IsVisible(),tag.."Refresh is visible")
    end
end

-- Tick guards: a left or foreign tooltip is not reshown by the countdown.
do
    local p,s,e,S,config=fresh()
    local b=S.refreshButton
    addFriend(p,"A"); b:Click()
    s:fire(b,"OnEnter"); s:fire(b,"OnLeave")
    config.time=config.time+5; s:fire(b,"OnUpdate",.25)
    check(not e.GameTooltip:IsShown(),"a tick after the mouse left keeps the tooltip hidden")
    p.ShowTooltip(S.addButton,"other")
    config.time=config.time+5; s:fire(b,"OnUpdate",.25)
    check(e.GameTooltip:IsShown() and e.GameTooltip:GetOwner()==S.addButton and tipLines(e)=="other","a tick leaves another frame's tooltip alone")
    -- A function with no text shows nothing.
    local frame=e.CreateFrame("Frame",nil,S.list)
    p.Tooltip(frame,function() end)
    p.ClearTooltip(); s:fire(frame,"OnEnter")
    check(not e.GameTooltip:IsShown(),"a tooltip function returning nil shows nothing")
end

-- Threshold: Refresh sits inline from list width 470, stacked below it.
for _,case in ipairs({{504,"stacked"},{540,"stacked"},{585,"stacked"},{586,"RIGHT"},{600,"RIGHT"}}) do
    local p,s,e,S=fresh({case[1],800})
    addFriend(p,"A"); S.nav.friend:Click(); S.Refresh()
    local point=S.refreshButton:GetPoint()
    check(point==(case[2]=="stacked" and "TOPLEFT" or "RIGHT"),"viewport "..case[1].." (list "..S.list:GetWidth().."): Refresh is "..case[2])
    local cp=S.count:GetPoint()
    check(cp=="LEFT","count anchors LEFT at viewport "..case[1])
    local _,rel=S.count:GetPoint()
    check((rel==S.refreshButton)==(case[2]=="stacked"),"count follows Refresh only when stacked at viewport "..case[1])
end

print("RESULT refresh-icon "..count.." passed")
