-- Offline localization through the manual entry point and real SavedVariables shape.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")

local function fresh(getLocale,preferences,viewport)
    local p,s,e=H.fresh(root,preferences,viewport,{region=3,time=100})
    e.GetLocale=getLocale and function() return getLocale(s) end or nil
    s:event("ADDON_LOADED","WhoWho")
    assert(p.initialized)
    return p,s,e,p.Shell
end

for _,getLocale in ipairs({
    function() return "enUS" end,
    function() return "enGB" end,
    function() return "esES" end,
    function() return "fr" end,
    function() return 1 end,
    function(s) return s.secret end,
    function() error("locale unavailable") end,
    false,
}) do
    local p,_,e,S=fresh(getLocale,{language="frFR"})
    p.Toggle()
    assert(S.nav.settings.label:GetText()=="Settings" and S.pageTitle:GetText()=="Friends")
    assert(e.WhowhoPreviewDB.language==nil)
end

do
    local p,_,_,S=fresh(function() return "frFR" end)
    p.Toggle()
    assert(S.refreshNow:IsEnabled())
    S.refreshNow:Click()
    assert(S.refreshStatus:IsVisible() and S.refreshStatus:GetText()=="Ajoutez un ami pour actualiser son état.")
end

do
    local p,_,_,S=fresh(function() return "deDE" end)
    p.Toggle()
    assert(S.nav.settings.label:GetText()=="Optionen" and S.pageTitle:GetText()=="Freunde")
    assert(p.L("Delete %s?","Thrall")=="Thrall löschen?",p.L("Delete %s?","Thrall"))
    assert(p.L("Untranslated %s","key")=="Untranslated key","a missing German key falls back to English")
    assert(p.Plural(0,"one","many")=="many" and p.Plural(1,"one","many")=="one" and p.Plural(2,"one","many")=="many")
end
for locale,zero in pairs({frFR="one",enUS="many"}) do
    local p=fresh(function() return locale end)
    assert(p.Plural(0,"one","many")==zero and p.Plural(1,"one","many")=="one" and p.Plural(2,"one","many")=="many",locale.." plural")
end

local calls=0
local p,s,e,S=fresh(function()
    calls=calls+1
    return "frFR"
end,{language="enUS",position={point="TOP",relativePoint="TOP",x=14,y=-22}},{484,800})
assert(calls==1 and e.WhowhoPreviewDB.language==nil)
assert(p.L("Settings")=="Paramètres")
assert(p.RosterRows.ClassName("SHAMAN")=="Chaman" and p.RosterRows.ClassName(nil)==p.L("Class unknown"))
assert(p.L("Seen nearby in the last 5 minutes.")=="Aperçu à proximité il y a moins de 5 minutes.")
assert(p.L("Untranslated format %s","100% ready")=="Untranslated format 100% ready")
e.GetLocale=function() error("the UI must retain its startup locale") end

local store=p.manual.store
local friend=assert(store.add({region=3,fullName="Other Friends",membership="friend",
    identityState="resolved",note="No note",role="HEALER"},100))
local blocked=assert(store.add({region=3,fullName="Name Unknown",membership="blacklist",
    identityState="resolved",guid="blocked",note="No note",reasonIds={"griefing"}},100))
p.manual.refresh()
p.Toggle()
assert(S.nav.settings.label:GetText()=="Paramètres" and S.pageTitle:GetText()=="Amis")
local footer="Manual checks use target, group, guild and Recent Allies."
assert(S.footer:GetText()==p.L(footer) and S.footer:GetText()~=footer)
assert(S.detail.name:GetText()==friend.fullName and S.detail.note:GetText()==friend.note)
assert(S.detail.role:GetText()=="Soigneur" and S.count:GetText()=="1 ami")
do
    local shown=S.selected; S.Select(nil)
    assert(S.detail.prompt:GetText()=="Sélectionnez un ami pour voir les détails","French empty detail prompt")
    S.Select(shown)
end
assert(S.filterChoices.roleFilter.HEALER.label:GetText()=="Soigneur")
assert(not S.filterToggle:IsVisible() and S.facetLinks.roleFilter:IsVisible())
s:fire(S.facetLinks.roleFilter,"OnEnter")
assert(S.filterMenu:IsVisible() and S.filterShield:IsVisible())
S.filterChoices.roleFilter.HEALER:Click()
assert(S.roleFilter=="HEALER" and S.rows[1].record.id==friend.id and not S.filterMenu:IsShown())
assert(S.facetLinks.roleFilter.label:GetText()=="Rôle : Soigneur" and S.resetFacets:IsVisible())
local choices=S.filterChoices.statusFilter
local record=S.rows[1].record
local cases={
    {"Online",true},{"Offline",true},
    {"Listed online",false,"listed",true},{"Listed offline",false,"listed",false},
    {"Was online",false,"checked",true},{"Was offline",false,"checked",false},
    {"Seen"},{"Unknown"},{"Draft"},
}
for _,case in ipairs(cases) do
    local caption=case[1]
    record.presence=caption
    record.identityState=caption=="Draft" and "unresolved" or nil
    record.connectionEvidence=case[2]
    record.presenceReport=case[3] and {kind=case[3],online=case[4],source="Guild"} or nil
    record.source="Target"; record.observed="2026-11-17 12:00"
    S.facetLinks.statusFilter:Click()
    -- Every online state, and a recent sighting, display as "Seen online".
    local bucket=case[2] and (caption=="Online" and "Seen online" or caption)
        or case[3] and (case[4] and "Seen online" or "Offline") or caption=="Seen" and "Seen online" or "Unknown"
    choices[bucket]:Click()
    assert(S.rows[1].record==record and S.facetLinks.statusFilter.label:GetText()==p.L("%s: %s",p.L("Presence"),choices[bucket].label:GetText()))
    assert(not S.filterMenu:IsShown())
    local rowCaption=p.L(bucket)
    assert(S.rows[1].status:GetText()==rowCaption)
    assert(S.facetLinks.statusFilter.label:GetUnboundedStringWidth()+20<=S.facetLinks.statusFilter:GetWidth())
end
assert(not choices["Listed offline"] and not choices.Seen and not choices.Online and not choices.Draft)
for _,width in ipairs({484,1360}) do
    e.UIParent:SetSize(width,800); S.Layout()
    S.facetLinks.statusFilter:Click()
    assert(S.layoutMode==(width==484 and "compact" or "wide"))
    assert(S.filterMenu:GetWidth()+24<S.list:GetWidth() and S.filterMenu:GetHeight()+114<S.list:GetHeight())
    local firstY=select(3,choices.ALL:GetPoint())
    local secondX,secondY=select(2,choices["Seen online"]:GetPoint())
    assert(secondY==firstY and secondX>8,"choices share a horizontal row")
    for _,choice in pairs(choices) do
        local _,x,y=choice:GetPoint()
        assert(choice:IsVisible() and x+choice:GetWidth()<=S.filterMenu:GetWidth())
        assert(choice.label:GetUnboundedStringWidth()<=choice:GetWidth()-28)
        assert(-y+choice:GetHeight()<S.filterMenu:GetHeight())
    end
end
e.UIParent:SetSize(484,800); S.Layout()
record.identityState=nil; record.presence=nil; record.connectionEvidence=nil; record.presenceReport=nil; record.source=nil; record.observed=nil
choices.ALL:Click()
-- Moving away from a hover-open list should restore input to the roster.
s:fire(S.facetLinks.classFilter,"OnEnter")
s:fire(S.filterMenu,"OnUpdate",0.2)
assert(not S.filterMenu:IsShown() and not S.filterShield:IsShown())
S.facetLinks.roleFilter:Click()
s:fire(S.filterMenu,"OnUpdate",0.2)
assert(S.filterMenu:IsShown(),"clicked filters stay open until dismissed")
s:fire(S.filterShield,"OnMouseUp","LeftButton")
assert(not S.filterMenu:IsShown() and S.roleFilter=="HEALER")
assert(S.sortButton:GetParent()==S.list and S.sortButton.label:GetText()=="Personnage · A–Z")
S.sortButton:Click()
assert(S.sortButton.label:GetText()=="Personnage · Z–A" and S.sortButton.label:GetUnboundedStringWidth()+28<S.sortButton:GetWidth())
S.sortButton:Click()
local point,_,relativePoint,x,y=S.window:GetPoint()
assert(point=="TOP" and relativePoint=="TOP" and x==14 and y==-22)
s:fire(S.rows[1].copyButton,"OnEnter")
assert(e.GameTooltip:GetText()=="Copier Other Friends")
s:fire(S.rows[1].copyButton,"OnLeave")

local inviteButton=S.rows[1].inviteButton
assert(not inviteButton:IsEnabled())
s:fire(inviteButton,"OnEnter")
assert(e.GameTooltip:GetText()=="Les invitations de groupe sont indisponibles.")
s:fire(inviteButton,"OnLeave")

-- A prior observation supplies faction evidence after the live target has gone.
e.InCombatLockdown=function() return false end
e.UnitExists=function() return false end
e.UnitFactionGroup=function(unit) if unit=="player" then return "Alliance" end end
e.GetServerTime=function() return 401 end
p.manual.targetCheck.observations[friend.id]={id=friend.id,region=3,name=friend.fullName,
    faction="Horde",source="Target",observed="2026-11-21 18:20",at=100}
p.manual.refresh()
S.RefreshFriends()
S.rows[1]:Click()
assert(S.checkStatus:IsVisible() and S.checkStatus:IsEnabled())
assert(not S.checkStatus.label:IsShown() and S.checkStatus.icon:IsVisible() and S.checkStatus:GetWidth()==24)
local point=S.checkStatus:GetPoint()
assert(point=="TOPLEFT","check status is placed on the name line (detail_rows_spec pins the geometry)")
assert(S.checkStatus.icon.texture==p.media.."LedgerGlyphs.tga" and S.checkStatus.icon:GetWidth()==16)
local _,_,headingTop=S.detail.heading:GetPoint()
local _,_,presenceTop=S.detail.current:GetPoint()
assert(math.abs(headingTop-presenceTop)<10,"presence caption and value share one line")
assert(S.detail.noteEdge:IsVisible() and S.detail.noteFill:IsVisible())
local originalNote=S.detail.note:GetText()
assert(-S.detail.noteEdge.points[1][3]+S.detail.noteEdge:GetHeight()==608-12-8,"the note box runs down to the footer")
S.detail.note:SetText(string.rep("Longue note\n",20))
S.ArrangeRecordText()
for i=1,30 do s:fire(S.detail.noteView,"OnMouseWheel",-1) end
assert(S.detail.noteView:GetVerticalScroll()>0 and S.detail.noteView:GetVerticalScroll()==S.detail.noteView:GetVerticalScrollRange())
assert(S.editButton:IsVisible() and S.moveButton:IsVisible())
-- No footer buttons: a long note takes the freed bottom area and stays inside the pane.
assert(S.detail.noteView:GetHeight()>96 and -S.detail.noteView.points[1][3]+S.detail.noteView:GetHeight()<=S.details:GetHeight()-12)
local bar=S.detail.noteView.scrollbar
assert(bar:IsVisible() and bar.thumbTop==bar:GetHeight()-bar.thumb:GetHeight())
do
    -- Dragging the thumb to the top scrolls the note back to its start.
    bar.top=500
    local cursor=bar.thumbTop+3
    e.GetCursorPosition=function() return 0,500-cursor end
    s.leftDown=true; s:fire(bar.thumb,"OnMouseDown","LeftButton")
    cursor=-5000; bar.thumb.scripts.OnUpdate(bar.thumb,0)
    s.leftDown=false; s:fire(bar.thumb,"OnMouseUp","LeftButton")
    assert(S.detail.noteView:GetVerticalScroll()==0 and bar.thumbTop==0)
end
S.detail.note:SetText(originalNote); S.ArrangeRecordText()
do
    local checked,realCheck=0,p.manual.checkFriend
    p.manual.checkFriend=function(...) checked=checked+1; return realCheck(...) end
    S.scrim:Show(); S.checkStatus:Click(); S.scrim:Hide()
    assert(checked==0,"a modal scrim blocks Check status")
    p.manual.checkFriend=realCheck
end
S.checkStatus:Click()
local whoFeedback="Who est indisponible pour l’autre faction."
assert(S.footer:IsVisible() and S.footer:GetText()==whoFeedback and S.detail.attempt:GetText()==whoFeedback)
for _,width in ipairs({1000,484}) do
    e.UIParent:SetSize(width,800)
    S.Layout()
    local _,labelX=S.detail.observationLabel:GetPoint()
    local _,valueX=S.detail.observation:GetPoint()
    assert(labelX==25 and valueX+S.detail.observation:GetWidth()<=25+S.details:GetWidth()-50+25 and valueX>labelX)
    assert(S.detail.observationLabel:IsVisible() and S.detail.observationLabel:GetText()=="Dernière vue")
    assert(labelX+S.detail.observationLabel:GetUnboundedStringWidth()<valueX)
end

S.nav.blacklist:Click()
assert(S.pageTitle:GetText()=="Liste noire personnelle")
assert(S.rows[1].name:GetText()==blocked.fullName)
assert(S.rows[1].note:GetText()==p.L("Griefing") and S.rows[1].note:GetText()~="Griefing")
S.Select(S.rows[1].record)
assert(S.detail.reasons:GetText()==p.L("Griefing") and S.detail.note:GetText()==blocked.note)
S.editor.Open(S.rows[1].record,"blacklist")
local form=S.editor.controls
assert(form.reasonOptions.griefing.mark:IsShown() and form.reasonOptions.griefing.label:GetText()==p.L("Griefing"))
assert(form.formName:GetText()==blocked.fullName and form.formNote:GetText()==blocked.note)
form.formCancel:Click()
assert(store.get(blocked.id).reasonIds[1]=="griefing")

local tooltipCallback
e.Enum={TooltipDataType={Unit=2}}
e.TooltipDataProcessor={AddTooltipPostCall=function(_,callback) tooltipCallback=callback end}
e.InCombatLockdown=function() return false end
e.UnitExists=function(token) return token=="mouseover" end
e.UnitIsPlayer=e.UnitExists
e.GetUnitName=function() return blocked.fullName end
e.UnitGUID=function() return blocked.guid end
e.GameTooltip.IsForbidden=function() return false end
local primary={guid=blocked.guid}
e.GameTooltip.GetPrimaryTooltipData=function() return primary end
p.manual.playerTooltip.install()
tooltipCallback(e.GameTooltip,primary)
assert(e.GameTooltip:GetText():find(p.L("Blacklisted").." · "..p.L("Griefing"),1,true))

S.nav.encounters:Click()
local found=false
for _,child in ipairs(S.encounters.children) do
    if child.kind=="FontString" and child:IsVisible() and child:GetText()==p.L("No encounters in the last hour.") then found=true end
end
assert(found and p.L("No encounters in the last hour.")~="No encounters in the last hour.")
local ledger=p.manual.encounterLedger
local encounterId=assert(ledger.start({id=blocked.id,name=blocked.fullName,guid=blocked.guid},3,100))
assert(p.manual.store.observeBlacklist(blocked.id,{region=3,name=blocked.fullName,guid=blocked.guid,
    source="Target",at=100,faction="Horde",class="MAGE"}))
p.manual.refresh()
e.C_ClassColor={GetClassColor=function(class) return class=="MAGE" and {r=.4,g=.8,b=1} or nil end}
ledger.observe(encounterId,true,false,0,"Unknown")
assert(S.encounters:Refresh(encounterId))
local liveRow
for _,child in ipairs(S.encounters.children) do
    if child.entry then liveRow=child; break end
end
assert(liveRow and liveRow.name:GetText()==blocked.fullName and liveRow.name.textColor[1]==.4)
assert(not liveRow.time:GetText():find("En cours",1,true) and liveRow.time:GetText():match("^.+ · Unknown · Horde$"))
assert(liveRow.count:GetText()=="1 rencontre")
ledger.stop(encounterId,0)
local laterId=assert(ledger.start({id=blocked.id,name=blocked.fullName,guid=blocked.guid},3,700))
ledger.observe(laterId,true,false,0,"Unknown")
assert(S.encounters:Refresh(laterId) and liveRow.count:GetText()=="2 rencontres" and p.L("Count")=="Total")
e.GetServerTime=function() return 100000 end
for i,at in ipairs({96400,13600}) do
    local id=assert(ledger.start({id=blocked.id+i,name="Alden Vale",guid="locale"..i},3,at))
    ledger.observe(id,true,false,0,"Durotar")
    ledger.stop(id,0)
end
S.encounters:Refresh()
local frenchHelp={
    ["Dernière heure"]="Le joueur est actuellement ciblé ou sous votre curseur, ou la rencontre s’est terminée il y a moins d’une heure.",
    ["Récentes"]="La rencontre s’est terminée il y a au moins une heure et il y a moins de 24 heures.",
    ["Antérieures"]="La rencontre s’est terminée il y a au moins 24 heures.",
}
local count=0
for _,child in ipairs(S.encounters.children) do
    if child.kind=="Button" and frenchHelp[child.label:GetText()] and child:IsVisible() then
        s:routePointer({child},"OnEnter")
        assert(e.GameTooltip:IsShown() and e.GameTooltip:GetText()==frenchHelp[child.label:GetText()])
        local _,x=child:GetPoint()
        assert(child.label:GetUnboundedStringWidth()<=child:GetWidth()-16
            and x+child:GetWidth()<=S.encounters:GetWidth()-24)
        s:fire(child,"OnLeave")
        count=count+1
    end
end
assert(count==3)
S.nav.settings:Click()
assert(S.settingsTabs.alerts.label:GetText()=="Alertes" and S.settingsTabs.general.label:GetText()=="Général"
    and S.settingsTabs.encounters.label:GetText()=="Rencontres")
assert(S.testSoundButton.label:GetText()=="Tester" and S.liveSoundToggle.box and not S.liveSoundToggle.state)
local function verifySoundControls()
    local _,sliderX,sliderY=S.volumeSlider:GetPoint()
    local _,percentX,percentY=S.volumeLabel:GetPoint()
    local _,testX,testY=S.testSoundButton:GetPoint()
    assert(S.volumeSlider:GetWidth()>=96 and sliderY-S.volumeSlider:GetHeight()/2==percentY-S.volumeLabel:GetHeight()/2)
    assert(sliderX+S.volumeSlider:GetWidth()<percentX and percentX+S.volumeLabel:GetWidth()<S.settings:GetWidth())
    assert(testX+S.testSoundButton:GetWidth()<S.settings:GetWidth(), "test sound extends past the Settings width")
    assert(-testY+S.testSoundButton:GetHeight()<S.settings:GetHeight(), ("test sound ends at %s in a %s-high pane"):format(-testY+S.testSoundButton:GetHeight(),S.settings:GetHeight()))
    assert(sliderY==testY-4 and percentX+S.volumeLabel:GetWidth()<testX)
end
verifySoundControls()
e.UIParent:SetSize(1360,832); p.SetScale(1)
verifySoundControls()
e.UIParent:SetSize(484,800); p.SetScale(1)
S.testBannerButton:Click()
local banner=e.WhowhoBlacklistTestBanner
assert(banner.character:GetText()=="Warchief Thrall" and banner.reasons:GetText()==p.L("Griefing · Ninja looting"))
assert(banner.reasons:GetText()~="Griefing · Ninja looting")
s:fire(banner,"OnUpdate",2.4)
assert(banner.more:IsShown() and banner.more:GetText()=="+1 autre à proximité")
assert(p.L("+%d others nearby"):format(2)=="+2 autres à proximité")
assert(banner.character:GetText()=="Warchief Thrall" and banner.reasons:GetText()==p.L("Griefing · Ninja looting"))
S.testBannerButton:Click()
S.settingsTabs.general:Click()
assert(S.scaleSlider:IsVisible() and S.scaleSlider:GetWidth()>=96)
assert(S.languageButtons==nil and S.resetPositionButton==nil)
assert(S.nav.settings.label:GetWidth()>=S.nav.settings.label:GetUnboundedStringWidth())

local function sameColor(actual,expected)
    assert(actual and #actual==#expected)
    for index,value in ipairs(expected) do assert(actual[index]==value) end
end
local colors=p.colors
local window=S.window
local swatches=S.interfaceColorChoices
local choices={
    {"default","Par défaut","Default",{"111619","171D20","20282B","242C30","18292D","23363A","79BCC1","B08A68","281B14","68777C","465055"}},
    {"cyanSlate","Ardoise cyan","Cyan Slate",{"131A1D","131A1D","202A2E","202A2E","1A3035","1A3035","86CCD1","F0AE78","201710","64777D","64777D"}},
    {"slateBlue","Bleu portuaire","Harbor Blue",{"131B25","131B25","1D2938","1D2938","233349","233349","91C2E8","B0CEF0","141E2C","687D97","687D97"},"1D2938"},
    {"forestGreen","Vert mousse","Moss Green",{"171D18","171D18","242D25","242D25","27362C","27362C","ABD2B1","C0D8AE","182218","718275","718275"},"242D25"},
    {"beige","Beige","Beige",{"171613","201E1A","28241F","28241F","27231D","27231D","D8C198","DCC7A4","241D14","8F816A","8F816A"},"28241F"},
    {"graphite","Graphite","Graphite",{"18191A","18191A","26282A","26282A","2F3235","2F3235","C5CCD3","D5D9DD","1B1D1F","777D83","777D83"},"26282A"},
    {"umber","Terre d’ombre","Umber",{"1A1714","1A1714","2A241F","2A241F","352A22","352A22","C29A7C","C9A183","221810","857264","857264"},"2A241F"},
}
local roles={"background","panel","header","raised","selected","friendSelected","selectedRule","copper","ink","controlBorder","controlTrack"}
local extraRoles={"noteInset","hover","pressed","selectedHover","selectedPressed","selection","teal","copperHover","copperPressed"}
local extras={
    graphite={"202223","2D2F32","151617","373B3F","222426","4A5057","C5CCD3","E3E6E9","BCC1C6"},
    umber={"221D19","312923","151210","3E3128","271F19","5A4334","C29A7C","D7B398","AF8A6F"},
}
local function rgb(hex)
    return {tonumber(hex:sub(1,2),16)/255,tonumber(hex:sub(3,4),16)/255,tonumber(hex:sub(5,6),16)/255,1}
end
local function checkMaterialTint(material,reference,desired)
    local base=rgb(reference)
    local warmer=desired[1]>base[1]
    assert(not not material.desaturated==warmer)
    if warmer then
        local gray=.3*base[1]+.59*base[2]+.11*base[3]
        base={gray,gray,gray}
    end
    for index=1,3 do
        assert(math.abs(material.vertexColor[index]*base[index]-math.min(base[index],desired[index]))<1e-9)
    end
end
local function checkSwatches(shell)
    local previousX,previousY
    for index,choice in ipairs(choices) do
        local button=assert(shell.interfaceColorChoices[choice[1]])
        local _,x,y=button:GetPoint()
        local circle=button.mark:GetParent()
        assert(button:IsVisible() and not button.label and button:GetWidth()==30 and button:GetHeight()==30)
        assert(circle:GetWidth()==20 and circle:GetHeight()==20 and circle:GetPoint()=="CENTER")
        assert(button.ring:GetWidth()==26 and button.ring:GetHeight()==26 and button.ring:GetPoint()=="CENTER")
        assert(not button.ring.allPoints)
        assert(button.mark:GetWidth()==12 and button.mark:GetHeight()==12)
        assert(not previousX or (x-previousX==38 and y==previousY))
        assert(x+button:GetWidth()+24<=shell.settings:GetWidth())
        assert(p.interfaceColors[index].id==choice[1])
        if choice[1]=="cyanSlate" then
            local fill
            for _,texture in ipairs(circle.children) do
                if texture.texture==p.media.."LedgerRoundFill.tga" then fill=texture; break end
            end
            sameColor(assert(fill).vertexColor,rgb("86CCD1"))
            sameColor(button.mark.vertexColor,rgb("201710"))
        end
        previousX,previousY=x,y
    end
end
assert(#p.interfaceColors==#choices)
assert(S.layoutMode=="compact")
checkSwatches(S)
for _,choice in ipairs(choices) do
    local button=swatches[choice[1]]
    s:fire(button,"OnEnter")
    assert(e.GameTooltip:GetOwner()==button and e.GameTooltip:GetText()==choice[2] and e.GameTooltip:IsShown())
    s:fire(button,"OnLeave")
    assert(not e.GameTooltip:IsShown())
end
e.UIParent:SetSize(1280,800); p.SetScale(1)
checkSwatches(S)
assert(e.WhowhoPreviewDB.interfaceColor=="default" and swatches.default:GetChecked() and swatches.default.mark:IsShown())
swatches.default:SetChecked(false) -- A native CheckButton toggles itself before OnClick.
swatches.default:Click()
assert(swatches.default:GetChecked() and swatches.default.mark:IsShown())

local function railColors(shell,owner)
    local material,tint
    for _,region in ipairs(shell.navFrame.children) do
        if region.texture==owner.media.."LedgerRail.tga" then material=region end
        if region.allPoints==shell.navFrame and region.color then tint=region end
    end
    assert(material and tint and tint.SetAlphaArgs[1]==.62)
    sameColor(tint.color,owner.colors.railTint)
    return tint.color
end
sameColor(railColors(S,p),{0,0,0,0})

local banners={}
for _,widget in ipairs(s.nodes) do
    if widget.texture==p.media.."LedgerBannerInterior.tga" then banners[#banners+1]=widget end
end
assert(#banners==4) -- Three Settings samples and the movable test banner share styling.
local canvas,rim,mascot,listPanel
for _,node in ipairs(s.nodes) do
    if node:GetParent()==window and node.texture==p.media.."LedgerCase.tga" then canvas=node end
    if node.texture==p.media.."LedgerRim.tga" and not rim then rim=node end
    if node.texture==p.media.."MascotBadge.tga" then mascot=node end
    if node.allPoints==S.list and node.color then listPanel=node end
end
assert(canvas and rim and mascot and listPanel)
local scaleTrack
for _,node in ipairs(S.scaleSlider.children) do
    if node.kind=="Texture" and node.color and node~=S.scaleSlider.fill then scaleTrack=node end
end
assert(scaleTrack)
local originalWarning,originalOnline,originalDelete={table.unpack(colors.warning)},{table.unpack(colors.online)},{table.unpack(colors.deleteGlyph)}
local nativeClass=e.C_ClassColor.GetClassColor
local shaman={r=0,g=.44,b=.87}
e.C_ClassColor.GetClassColor=function(class) return class=="SHAMAN" and shaman or nativeClass(class) end
S.nav.friend:Click()
local selectedRow=S.rows[1]
selectedRow.record.class="SHAMAN"
selectedRow.record.evidenceName=selectedRow.record.fullName
selectedRow:Click()
assert(selectedRow.selected)
S.nav.settings:Click()
for _,choice in ipairs(choices) do
    local id=choice[1]
    local original=id=="default"
    local button=swatches[id]
    button:Click()
    assert(e.WhowhoPreviewDB.interfaceColor==id and S.window==window and button:IsVisible())
    for key,swatch in pairs(swatches) do
        assert(swatch:GetChecked()==(key==id) and swatch.mark:IsShown()==(key==id))
    end
    for index,role in ipairs(roles) do sameColor(colors[role],rgb(choice[4][index])) end
    for index,hex in ipairs(extras[id] or {}) do sameColor(colors[extraRoles[index]],rgb(hex)) end
    if original then sameColor(canvas.vertexColor,{1,1,1,1})
    else checkMaterialTint(canvas,"1C2225",colors.background) end
    sameColor(listPanel.color,colors.panel)
    sameColor(S.rosterHeader.color,colors.header)
    sameColor(S.blacklistDetailsBackground.color,colors.raised)
    sameColor(S.addButton.flatFill.vertexColor,colors.copper)
    sameColor(S.addButton.label.textColor,colors.ink)
    sameColor(S.refreshButton.flatEdge[1].vertexColor,colors.secondaryEdge)
    sameColor(scaleTrack.color,colors.controlTrack)
    sameColor(S.scaleSlider.fill.color,colors.copper)
    checkMaterialTint(S.searchBox.fieldSkin,"718086",colors.controlBorder)
    sameColor(S.scaleSlider:GetThumbTexture().vertexColor,colors.copper)
    assert(not rim.vertexColor and not mascot.vertexColor)
    sameColor(railColors(S,p),choice[5] and rgb(choice[5]) or {0,0,0,0})
    for _,material in ipairs(banners) do
        local tinted=id~="default" and id~="cyanSlate"
        assert(material.desaturated==tinted)
        sameColor(material.vertexColor,tinted and colors.teal or {1,1,1,1})
    end
    sameColor(colors.warning,originalWarning)
    sameColor(colors.online,originalOnline)
    sameColor(colors.deleteGlyph,originalDelete)
    S.nav.friend:Click()
    assert(selectedRow:IsVisible() and selectedRow.selected and selectedRow.leadingEdge:IsShown())
    sameColor(selectedRow.background.color,colors.friendSelected)
    sameColor(selectedRow.leadingEdge.color,colors.copper)
    do -- the dark Shaman blue is lifted to 4.5:1 on this palette's lightest row fill
        local function lum(c) local t={} for i=1,3 do t[i]=c[i]<=.03928 and c[i]/12.92 or ((c[i]+.055)/1.055)^2.4 end return .2126*t[1]+.7152*t[2]+.0722*t[3] end
        local light=0
        for _,role in ipairs({"panel","raised","hover","friendSelected","selectedHover"}) do light=math.max(light,lum(colors[role])) end
        local name=selectedRow.name.textColor
        assert((lum(name)+.05)/(light+.05)>=4.5 and name[3]>=shaman.b and name[1]>shaman.r)
    end
    if id=="cyanSlate" then
        s:fire(selectedRow,"OnEnter")
        sameColor(selectedRow.background.color,rgb("223136"))
        s:fire(selectedRow,"OnLeave")
        sameColor(selectedRow.background.color,rgb("1A3035"))
    end
    S.nav.settings:Click()
    local restored,rs,re,restoredShell=fresh(function() return "enUS" end,e.WhowhoPreviewDB,{484,800})
    restored.Toggle()
    restoredShell.nav.settings:Click()
    restoredShell.settingsTabs.general:Click()
    assert(restoredShell.layoutMode=="compact" and restored.db.interfaceColor==id)
    checkSwatches(restoredShell)
    sameColor(restoredShell.rosterHeader.color,colors.header)
    sameColor(railColors(restoredShell,restored),railColors(S,p))
    for _,other in ipairs(choices) do
        local restoredSwatch=restoredShell.interfaceColorChoices[other[1]]
        assert(restoredSwatch:GetChecked()==(other[1]==id) and restoredSwatch.mark:IsShown()==(other[1]==id))
        rs:fire(restoredSwatch,"OnEnter")
        assert(re.GameTooltip:GetText()==other[3] and re.GameTooltip:GetOwner()==restoredSwatch)
        rs:fire(restoredSwatch,"OnLeave")
    end
end
for old,expected in pairs({copper="cyanSlate",copperTheme="cyanSlate",unknown="default",[false]="default"}) do
    local migrated=fresh(function() return "enUS" end,{interfaceColor=old})
    assert(migrated.db.interfaceColor==expected)
end
swatches.default:Click()
sameColor(railColors(S,p),{0,0,0,0})
sameColor(S.rosterHeader.color,rgb("20282B"))
sameColor(S.addButton.flatFill.vertexColor,rgb("B08A68"))
for _,material in ipairs(banners) do
    assert(not material.desaturated)
    sameColor(material.vertexColor,{1,1,1,1})
end
S.nav.friend:Click()
S.Select(selectedRow.record)
local formName=S.editor.controls.formName
S.editButton:Click()
assert(formName:IsVisible() and not formName:IsEnabled() and formName.fieldSkin.texture==p.media.."LedgerDisabled.tga")
sameColor(formName.fieldSkin.vertexColor,{1,1,1,1})
S.editor.controls.formCancel:Click()
S.addButton:Click()
assert(formName:IsVisible() and formName:HasFocus() and formName.fieldSkin.texture==p.media.."LedgerFocus.tga")
checkMaterialTint(formName.fieldSkin,"9CDCE0",colors.copper)
p.SetInterfaceColor("cyanSlate")
checkMaterialTint(formName.fieldSkin,"9CDCE0",colors.copper)
formName:ClearFocus()
assert(formName.fieldSkin.texture==p.media.."LedgerField.tga")
checkMaterialTint(formName.fieldSkin,"718086",colors.controlBorder)
formName:SetFocus()
p.SetInterfaceColor("umber")
checkMaterialTint(formName.fieldSkin,"9CDCE0",colors.copper)
p.SetInterfaceColor("cyanSlate")
checkMaterialTint(formName.fieldSkin,"9CDCE0",colors.copper)
p.SetInterfaceColor("umber")
p.SetInterfaceColor("default")
checkMaterialTint(formName.fieldSkin,"9CDCE0",colors.copper)
p.SetInterfaceColor("umber")
p.SetFieldEnabled(formName,false)
assert(not formName.fieldSkin.desaturated)
sameColor(formName.fieldSkin.vertexColor,{1,1,1,1})
S.editor.controls.formCancel:Click()
assert(s.forbiddenCalls==0)
do
    local function counts(locale)
        local p,_,_,S=fresh(function() return locale end)
        p.Toggle()
        local n={}
        for i=0,2 do n[i]=p.L(p.Plural(i,"%d friend","%d friends"),i) end
        return n,S.count:GetText(),p
    end
    local fr,frShell,pf=counts("frFR")
    assert(fr[0]=="0 ami" and fr[1]=="1 ami" and fr[2]=="2 amis")
    assert(frShell=="0 ami")
    assert(pf.L(pf.Plural(0,"%d entry","%d entries"),0)=="0 entrée")
    assert(pf.L(pf.Plural(1,"%d of %d entry","%d of %d entries"),0,1)=="0 sur 1 entrée")
    local function found(m,t) return pf.L(pf.Plural(t,"Roster status found for %d of %d Friend.","Roster status found for %d of %d Friends."),m,t) end
    assert(found(0,5)=="État trouvé pour 0 sur 5 amis." and found(0,1)=="État trouvé pour 0 sur 1 ami.")
    assert(found(1,1)=="État trouvé pour 1 sur 1 ami." and found(2,5)=="État trouvé pour 2 sur 5 amis.")
    local en,enShell=counts("enUS")
    assert(en[0]=="0 friends" and en[1]=="1 friend" and en[2]=="2 friends")
    assert(enShell=="0 friends")
end
print("RESULT manual locale and interface color localization, live rendering and preference restore passed")
