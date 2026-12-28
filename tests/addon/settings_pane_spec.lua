-- Settings side pane: frame, per-tab content, counts, version and preview placement per layout. Simulated, not client-verified.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local classRgb={MAGE={.25,.78,.92},HUNTER={.67,.83,.45}}
local function boot(viewport,locale)
    local p,s,e=H.fresh(root,nil,viewport,{region=3,time=100})
    e.C_ClassColor={GetClassColor=function(class) local c=classRgb[class]; return c and {r=c[1],g=c[2],b=c[3]} or nil end}
    if locale then e.GetLocale=function() return locale end end
    s:event("ADDON_LOADED","WhoWho")
    local state={token="guild-a",status="ready",scope="read:guild-a",entries={}}
    p.GuildBlacklist={
        canShareNote=function() return true end,
        context=function() return state.token,state.status,state.scope end,
        list=function() return state.entries end,
        peerCount=function() end,
        requestSync=function() end,
    }
    p.Toggle()
    local S=p.Shell
    S.SetSection("settings")
    return p,s,S,state,e
end
local unpack=table.unpack

local function same(a,b) for i=1,3 do if math.abs(a[i]-b[i])>1e-6 then return false end end return true end
local function fields(frame,out)
    out=out or {}
    for _,child in ipairs(frame.children or {}) do
        if child.kind=="FontString" and child:IsVisible() then out[#out+1]=child end
        fields(child,out)
    end
    return out
end
local function textOf(frame)
    local map={}
    for _,f in ipairs(fields(frame)) do map[f:GetText() or ""]=f end
    return map
end
local function rect(w)
    local pt={w:GetPoint(#w.points)}
    if pt[1]~="TOPLEFT" or type(pt[2])~="number" then return nil end
    return pt[2],-pt[3],w:GetWidth(),math.max(w:GetHeight(),w.GetStringHeight and w:GetStringHeight() or 0)
end

-- Saving rebuilds the record objects, so a Friend is always looked up by name.
local function friend(p,i)
    local name="Pal"..string.char(64+i).." Kin"
    for _,record in ipairs(p.manual.records) do if record.fullName==name then return record end end
end
local function setPresence(p,i,presence)
    local record=friend(p,i); record.presence=presence; record.connectionEvidence=true
end
-- Friend 1 is seen online, 2 and 3 offline, the rest unknown.
local function addFriends(p,n)
    for i=1,n do assert(p.manual.save(nil,"friend","Pal"..string.char(64+i).." Kin","",nil,nil)) end
    setPresence(p,1,"Online")
    for i=2,math.min(n,3) do setPresence(p,i,"Offline") end
end

local MODES={
    {"wide",{1284,800},1064,378,638},
    {"intermediate",{1064,800},948,300,600},
    {"compact",{724,800},nil,0,nil},
}

for _,locale in ipairs({"enUS","frFR","deDE"}) do
    for _,mode in ipairs(MODES) do
        local name,viewport,paneWidth,sideWidth,content=unpack(mode)
        local p,s,S,state=boot(viewport,locale)
        local tag=name.." "..locale..": "
        local L,C=p.L,p.colors
        for i=1,2 do assert(p.manual.save(nil,"blacklist","Foe"..string.char(64+i).." Kin","",nil,{"other"})) end
        addFriends(p,6) -- last: presence lives on the rebuilt records
        for i=1,3 do state.entries[i]={name="Guilty"..string.char(64+i).." Kin",reasonIds={"other"}} end
        S.Refresh()
        local pane=S.settings
        local side=pane.side
        check(S.layoutMode==name,tag.."layout mode")
        if paneWidth then check(pane:GetWidth()==paneWidth and pane:GetHeight()==608,tag.."Settings pane size") end
        check(S.DetailWidth()==sideWidth,tag.."the shared detail width")
        check(side:IsShown()==(sideWidth>0),tag.."side pane is shown only outside compact")
        content=content or math.min(pane:GetWidth()-48,640)
        local column=pane:GetWidth()-sideWidth
        check(S.tooltipMembership:GetWidth()==content,tag.."the Alerts rows use the column content width")
        local view=S.tooltipMembership:GetParent():GetParent()
        check(view:GetWidth()==column,tag.."the scroll view is clipped to the left column")
        if sideWidth>0 then
            check(side:GetWidth()==sideWidth and side:GetHeight()==pane:GetHeight(),tag.."pane is the detail width and the full height")
            local p1=side.points[1]
            check(p1[1]=="TOPRIGHT" and #side.points==1,tag.."pane sits on the right edge")
            local fill,edge
            for _,child in ipairs(side.children) do
                if child.kind=="Texture" and child.color and same(child.color,C.raised) then fill=child end
                if child.kind=="Texture" and child:GetWidth()==1 and child.points[1] and child.points[1][1]=="TOPLEFT"
                    and child.points[2] and child.points[2][1]=="BOTTOMLEFT" then edge=child end
            end
            check(fill,tag.."pane has the raised fill")
            check(edge and same(edge.color,C.line),tag.."pane has the left edge line")
            check(view:GetWidth()+sideWidth==pane:GetWidth(),tag.."column and pane tile the Settings pane")
        end

        -- Alerts
        S.settingsTabs.alerts:Click()
        local sample
        for _,node in ipairs(s.nodes) do if node.SizeForWidth and not sample then sample=node end end
        local frameTexts=textOf(pane)
        if sideWidth>0 then
            local section=side.sections.alerts
            check(section:IsShown() and not side.sections.friends:IsShown() and not side.sections.encounters:IsShown() and not side.sections.general:IsShown(),tag.."only the Alerts section shows")
            check(sample:GetParent()==section and sample:IsVisible(),tag.."the banner sample lives in the pane")
            local want=math.min(341,sideWidth-50)
            check(sample:GetWidth()==want,tag.."the preview is min(real banner width, pane content): "..sample:GetWidth())
            local _,_,_,sx,sy=sample:GetPoint(); sy=-sy
            local sw,sh=sample:GetWidth(),sample:GetHeight()
            check(sx>=25 and sx+sw<=sideWidth-25 and sy+sh<=pane:GetHeight(),tag.."the sample sits inside the pane padding")
            local title=frameTexts[L("Alert preview")]
            check(title and title:GetParent()==section,tag.."the pane titles the preview")
            local _,_,titleY=title:GetPoint()
            check(sy>=-titleY+math.ceil(title:GetStringHeight()),tag.."the sample clears the pane title")
            local previews=0
            for _,f in ipairs(fields(pane)) do if f:GetText()==L("Alert preview") then previews=previews+1 end end
            check(previews==1,tag.."the stacked preview is gone while the pane has it")
        else
            local previews=0
            for _,f in ipairs(fields(pane)) do if f:GetText()==L("Alert preview") then previews=previews+1 end end
            check(previews==1 and sample:GetParent():GetParent()==S.tooltipMembership:GetParent(),tag.."compact stacks the preview in the scroll body")
            check(sample:GetWidth()==math.min(341,content-24),tag.."the stacked preview width follows the content")
        end

        -- Friends: Seen online / Offline / Unknown
        S.settingsTabs.friends:Click()
        local texts=textOf(pane)
        local captions={L("Seen online"),L("Offline"),L("Unknown")}
        if sideWidth>0 then
            local section=side.sections.friends
            check(section:IsShown() and not side.sections.alerts:IsShown(),tag.."only the Friends section shows")
            local title=texts[L("Friends")]
            check(title and title:GetParent()==section,tag.."the Friends pane has its title")
            for i,caption in ipairs(captions) do
                local row=section.rows[i]
                check(row.caption:GetText()==caption and row.caption:IsVisible(),tag.."row caption "..caption)
                check(row.value:GetText()==tostring(({1,2,3})[i]),tag.."count for "..caption.." is "..row.value:GetText())
                check(row.caption:GetUnboundedStringWidth()<=row.caption:GetWidth(),tag.."caption fits: "..caption)
                check(row.value:GetStringWidth()<=row.value:GetWidth(),tag.."value fits")
                check(row.rule:IsVisible() and same(row.rule.color,C.rowRule) and row.rule:GetWidth()==sideWidth-50,tag.."a solid rule under each row")
            end
            -- Rows never overlap each other.
            local boxes={}
            for _,row in ipairs(section.rows) do
                boxes[#boxes+1]={rect(row.caption)}; boxes[#boxes+1]={rect(row.value)}
            end
            for i=1,#boxes do for j=i+1,#boxes do
                local a,b=boxes[i],boxes[j]
                check(a[1]>=b[1]+b[3] or b[1]>=a[1]+a[3] or a[2]>=b[2]+b[4] or b[2]>=a[2]+a[4],tag.."pane text boxes do not overlap")
            end end
        else
            check(not side:IsVisible(),tag.."compact hides the Friends summary")
            for _,caption in ipairs(captions) do check(texts[caption]==nil,tag.."no summary caption shows in compact: "..caption) end
        end

        -- General: title, version, counts
        S.settingsTabs.general:Click()
        local version=L("Version %s",p.version)
        local versions={}
        for _,f in ipairs(fields(pane)) do if f:GetText()==version then versions[#versions+1]=f end end
        check(#versions==1,tag.."exactly one visible version line")
        if sideWidth>0 then
            local section=side.sections.general
            check(section:IsShown() and versions[1]:GetParent()==section,tag.."the version line moved into the pane")
            local title=textOf(section)["WhoWho"]
            check(title and title:GetParent()==section,tag.."the General pane is titled WhoWho")
            local _,_,titleY=title:GetPoint()
            local _,_,versionY=versions[1]:GetPoint()
            check(-versionY>=-titleY+math.ceil(title:GetStringHeight()),tag.."the version sits under the title")
            local want={{L("Friends"),"6"},{L("Blacklist"),"2"},{L("Guild Blacklist"),"3"}}
            for i,pair in ipairs(want) do
                local row=section.rows[i]
                check(row.caption:GetText()==pair[1] and row.value:GetText()==pair[2],tag.."General count "..pair[1].." = "..tostring(row.value:GetText()))
                check(row.caption:GetUnboundedStringWidth()<=row.caption:GetWidth(),tag.."caption fits: "..pair[1])
                local _,y1=rect(row.caption)
                check(-versionY<y1,tag.."the counts sit under the version")
            end
        else
            check(versions[1]:GetParent()==S.skipDeleteConfirmation:GetParent() and not side:IsVisible(),tag.."compact keeps the version at the bottom of General")
            local _,_,versionY=versions[1]:GetPoint()
            local lowest=0
            for _,child in ipairs(versions[1]:GetParent().children) do
                if child~=versions[1] and child:IsVisible() and child.points and child.points[1] and type(child.points[1][3])=="number" and child.kind~="Texture" then
                    lowest=math.max(lowest,-child.points[1][3])
                end
            end
            check(-versionY>=lowest,tag.."compact version sits below every General row")
        end
    end
end

-- The guild count shows a dash while the guild list is unavailable.
do
    local p,_,S,state=boot({1284,800})
    state.scope=nil; state.status="no_guild"
    S.settingsTabs.general:Click()
    S.Refresh()
    check(S.settings.side.sections.general.rows[3].value:GetText()=="—","an unavailable guild list shows a dash")
    check(S.settings.side.sections.general.rows[1].value:GetText()=="0","no Friends counts zero")
end

-- Counts refresh while Settings stays open: S.Refresh, S.RefreshFriends, the guild refresh, tab show and pane show.
do
    local p,_,S,state=boot({1284,800})
    local side=S.settings.side
    local fr,ge=side.sections.friends,side.sections.general
    S.settingsTabs.friends:Click()
    local function friendValues() return fr.rows[1].value:GetText()..fr.rows[2].value:GetText()..fr.rows[3].value:GetText() end
    check(friendValues()=="000","an empty list counts zero")
    addFriends(p,3)
    S.RefreshFriends()
    check(friendValues()=="120","the added Friends split by presence: "..friendValues())
    setPresence(p,1,"Offline")
    S.Refresh()
    check(friendValues()=="030","S.Refresh recounts a changed presence: "..friendValues())
    local deleted=p.manual.delete(friend(p,3))
    check(deleted,"fixture: Friend deleted")
    -- Rebuilt records carry no presence, so the survivors are marked again.
    setPresence(p,1,"Offline"); setPresence(p,2,"Offline")
    S.Refresh()
    check(friendValues()=="020","S.Refresh recounts a removed Friend: "..friendValues())
    -- Tab show.
    S.settingsTabs.general:Click()
    check(ge.rows[1].value:GetText()=="2","General shows the Friends total")
    assert(p.manual.save(nil,"friend","Late Friend","",nil,nil))
    S.settingsTabs.alerts:Click(); S.settingsTabs.general:Click()
    check(ge.rows[1].value:GetText()=="3","showing the tab recounts")
    -- Pane show.
    S.settings:Hide()
    assert(p.manual.save(nil,"friend","Later Friend","",nil,nil))
    S.settings:Show()
    check(ge.rows[1].value:GetText()=="4","showing the pane recounts")
    -- Guild list changes while Settings is open.
    state.entries[1]={name="Guilty Kin",reasonIds={"other"}}
    S.RefreshGuildBlacklist()
    check(ge.rows[3].value:GetText()=="1","a guild list change recounts")
    -- A hidden tab does not recount: the counts follow the shown tab only.
    S.settingsTabs.friends:Click()
    local before=ge.rows[1].value:GetText()
    assert(p.manual.save(nil,"friend","Hidden Friend","",nil,nil))
    S.RefreshFriends()
    check(ge.rows[1].value:GetText()==before,"the General counts wait for their own tab")
    check(fr.rows[1].value:GetText()+fr.rows[2].value:GetText()+fr.rows[3].value:GetText()==5,"the shown Friends tab recounted every Friend: "..friendValues())
end

-- The pane follows a layout change while Settings is open.
do
    local p,s,S,_,e=boot({1284,800})
    local side=S.settings.side
    local sample
    for _,node in ipairs(s.nodes) do if node.SizeForWidth and not sample then sample=node end end
    local alerts,body=side.sections.alerts,S.tooltipMembership:GetParent()
    local function inPane() return sample:GetParent()==alerts end
    local function stacked() return sample:GetParent():GetParent()==body and sample:GetParent()~=alerts end
    S.settingsTabs.general:Click()
    check(side:IsShown() and side:GetWidth()==378,"wide opens with the 378 pane")
    check(inPane(),"wide: the sample is in the pane")
    e.UIParent:SetSize(1064,800); S.Layout()
    check(S.layoutMode=="intermediate" and side:GetWidth()==300 and side:IsShown(),"intermediate narrows the pane to 300")
    check(inPane(),"intermediate: the sample stays in the pane")
    e.UIParent:SetSize(724,800); S.Layout()
    check(S.layoutMode=="compact" and not side:IsShown(),"compact removes the pane")
    check(stacked(),"compact: the sample returns under the stacked preview")
    local count=0
    for _,f in ipairs(fields(S.settings)) do if f:GetText()==p.L("Version %s",p.version) then count=count+1 end end
    check(count==1,"compact shows the version line once")
    e.UIParent:SetSize(1284,800); S.Layout()
    check(S.layoutMode=="wide" and side:IsShown() and side:GetWidth()==378,"wide brings the pane back")
    check(inPane(),"wide again: the sample is back in the pane")
    e.UIParent:SetSize(724,800); S.Layout()
    e.UIParent:SetSize(1064,800); S.Layout()
    check(S.layoutMode=="intermediate" and inPane(),"compact to intermediate: the sample is in the pane")
end

-- Nothing is counted while the pane is hidden.
do
    local p,_,S,state=boot({724,800})
    local calls=0
    local count=S.PageCount
    S.PageCount=function(...) calls=calls+1; return count(...) end
    S.settingsTabs.general:Click()
    S.Refresh(); S.RefreshFriends(); S.RefreshGuildBlacklist()
    check(calls==0,"compact counts nothing: "..calls)
    local e2
    p,_,S,state,e2=boot({1284,800})
    S.settingsTabs.general:Click()
    count=S.PageCount
    S.PageCount=function(...) calls=calls+1; return count(...) end
    S.Refresh()
    check(calls>0,"the visible pane counts")
    calls=0
    p.Toggle()
    check(not S.window:IsVisible(),"fixture: window hidden")
    S.Refresh(); S.RefreshFriends(); S.RefreshGuildBlacklist()
    check(calls==0,"a hidden window counts nothing: "..calls)
end

-- Left column: no widget crosses into the pane, and no sibling overlaps a section band, in both languages.
do
    for _,locale in ipairs({"enUS","frFR","deDE"}) do
        for _,mode in ipairs(MODES) do
            local name,viewport,paneWidth,sideWidth=unpack(mode)
            local p,s,S=boot(viewport,locale)
            for _,tab in ipairs({"alerts","friends","encounters","general"}) do
                S.settingsTabs[tab]:Click()
                local column=S.settings:GetWidth()-sideWidth
                local bands={}
                for _,node in ipairs(s.nodes) do
                    if node.topEdge and node.caption and node:IsVisible() then bands[#bands+1]=node end
                end
                check(#bands>0,name.." "..tab.." has bands")
                for _,band in ipairs(bands) do
                    local bx,by,bw,bh=rect(band)
                    check(bx+bw<=column-24+1,name.." "..tab.." band stays in the column")
                    for _,node in ipairs(s.nodes) do
                        if node~=band and node:IsVisible() and node:GetParent()==band:GetParent() then
                            local x,y,w,h=rect(node)
                            if x and w>0 and h>0 then
                                check(x>=bx+bw or x+w<=bx or y>=by+bh or y+h<=by,
                                    name.." "..tab.." widget at y "..y.." overlaps band at y "..by.." ("..locale..")")
                            end
                        end
                    end
                end
                for _,key in ipairs({"tooltipMembership","lfgHighlight","groupDwell","testBannerButton","bannerOpacitySlider","testSoundButton","automaticTarget",
                    "scaleSlider","minimapButton","muteBlacklistGuild","skipDeleteConfirmation"}) do
                    local w=S[key]
                    if key=="groupDwell" then w=w:GetParent() end -- the switch is anchored inside its row; the row spans the column
                    if w:IsVisible() then
                        local x,_,ww=rect(w)
                        check(x+ww<=column,name.." "..tab.." "..key.." stays in the left column")
                    end
                end
            end
        end
    end
end

-- Alerts side pane: the live sample plus fixed examples, as many as fit; the stacked preview stays single.
do
    for _,case in ipairs({{"enUS",1284},{"frFR",1284},{"enUS",1064},{"frFR",1064},{"deDE",1284},{"deDE",1064}}) do
        local locale,viewport=case[1],case[2]
        local p,s,S,_,e=boot({viewport,800},locale)
        local L,C=p.L,p.colors
        local tag="samples "..locale.." "..viewport..": "
        S.settingsTabs.alerts:Click()
        local alerts=S.settings.side.sections.alerts
        local function samples(parent)
            local out={}
            for _,node in ipairs(s.nodes) do
                if node.SizeForWidth and node:IsVisible() and (not parent or node:GetParent()==parent) then out[#out+1]=node end
            end
            return out
        end
        local all=samples()
        check(#all==3 and #samples(alerts)==3,tag.."three samples show in the side pane at the default size")
        local top
        for i,frame in ipairs(all) do
            local _,_,_,x,y=frame:GetPoint(); y=-y
            check(x==25 and frame:GetWidth()==math.min(341,S.DetailWidth()-50) and y+frame:GetHeight()<=S.settings:GetHeight()-12,tag.."sample "..i.." sits at the real width inside the pane")
            if top then check(y==top+10,tag.."sample "..i.." is 10 px under the previous one") end
            top=y+frame:GetHeight()
            if i==1 then check(same(frame.character.textColor,C.text),tag.."the live sample keeps the plain name colour")
            else
                local r,g,b=p.NameColor(nil,false,i==2 and "MAGE" or "HUNTER")
                check(same(frame.character.textColor,{r,g,b}) and not same(frame.character.textColor,C.text),tag.."extra sample "..i.." shows its class colour")
            end
            check(not frame.EnableMouseArgs and not frame:GetScript("OnClick"),tag.."sample "..i.." is not interactive")
        end
        check(all[1].more==nil and all[2].more==nil,tag.."only the last example carries the waiting line")
        check(all[2].character:GetText()=="Jaina Proudmoore" and all[2].reasons:GetText()==L("Spam / advertising"),
            tag.."the Mage example reads its name and reason")
        check(all[3].character:GetText()=="Rexxar" and all[3].reasons:GetText()==L("Harassment / toxicity"),
            tag.."the Hunter example reads its name and reason")
        check(all[2].reasons:GetText()~=all[3].reasons:GetText(),tag.."the examples give different reasons")
        local more=all[3].more
        local want=locale=="frFR" and "+2 autres à proximité" or L("+%d others nearby",2)
        check(more:IsShown() and more:GetText()==want,tag.."the waiting line reads "..want)
        -- Names wrap differently in the narrow pane, so heights only compare at the wide size.
        if viewport==1284 then check(all[3]:GetHeight()>all[2]:GetHeight(),tag.."the waiting line adds height") end
        for _,preset in ipairs(p.interfaceColors) do
            p.ApplyInterfaceColor(preset.id)
            check(same(all[1].character.textColor,C.text),tag..preset.id..": the live sample follows the palette text")
            for i,class in ipairs({"MAGE","HUNTER"}) do
                check(same(all[i+1].character.textColor,{p.NameColor(nil,false,class)}),tag..preset.id..": extra sample "..(i+1).." keeps its class colour")
            end
        end
        p.BlacklistBanner.toggleTest()
        check(e.WhowhoBlacklistTestBanner and same(e.WhowhoBlacklistTestBanner.character.textColor,C.text),tag.."the test banner name stays plain")
        p.BlacklistBanner.hideTest()
        S.bannerOpacitySlider:SetValue(50)
        for i,frame in ipairs(all) do check(frame.interior.SetAlphaArgs[1]==.5,tag.."opacity reaches sample "..i) end
        -- A pane too short for every example keeps the live sample and drops the extras that do not fit.
        local _,_,_,_,y2=all[2]:GetPoint()
        local fit=-y2+all[2]:GetHeight()+12
        S.settings:SetSize(S.settings:GetWidth(),fit); S.settings:Arrange(S.settings:GetWidth())
        local short=samples(alerts)
        check(#short==2 and short[1]==all[1] and short[2]==all[2],tag.."a short pane drops the examples that do not fit")
        S.settings:SetSize(S.settings:GetWidth(),fit-.5); S.settings:Arrange(S.settings:GetWidth())
        check(#samples(alerts)==1,tag.."an example needs the full 12 px bottom margin to stay")
        S.settings:SetSize(S.settings:GetWidth(),20); S.settings:Arrange(S.settings:GetWidth())
        local tiny=samples(alerts)
        check(#tiny==1 and tiny[1]==all[1],tag.."the live sample stays even when nothing fits")
        S.settings:SetSize(S.settings:GetWidth(),608); S.settings:Arrange(S.settings:GetWidth())
        check(#samples(alerts)==3,tag.."the examples return when the pane grows")
        -- Compact layout: the single stacked preview, no pane samples.
        e.UIParent:SetSize(724,800); S.Layout()
        local stacked=samples()
        check(#stacked==1 and stacked[1]==all[1] and stacked[1]:GetParent()~=alerts,tag.."compact shows only the single stacked preview")
        e.UIParent:SetSize(1284,800); S.Layout()
        local back=samples()
        check(#back==3 and back[1]==all[1] and #samples(alerts)==3 and all[1]:GetParent()==alerts,tag.."widening again shows each sample once")
        local nodes=0
        for _,node in ipairs(s.nodes) do if node.SizeForWidth then nodes=nodes+1 end end
        check(nodes==3,tag.."switching width creates no duplicate samples")
    end
end

check(H.forbiddenCalls==0,"no forbidden native call")
print(("RESULT settings-pane %d passed"):format(count))
