-- Detail cards in the WoW Forever look: the card, the band behind a name or prompt, the text under it, scrolling, the star. Simulated.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/skin_support.lua")(root,H)
local unpack=table.unpack or unpack
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function eq(a,b,msg) check(a==b,msg.." (got "..tostring(a)..", want "..tostring(b)..")") end
local function near(a,b,limit) return math.abs(a-b)<=(limit or 1e-6) end

local ribbon="Legacy-Challenge-Cards-Ribbon-Blue"
local docks={[true]={9,6,9,5},[false]={0,0,0,0}} -- left, top, right, bottom of the card, by docked
local long="Abcdefghijkl Mnopqrstuvwx Abcdefghijkl Mnopqrstuvwx"

local function find(frame,match)
    for _,child in ipairs(frame.children or {}) do
        if match(child) then return child end
        local found=find(child,match)
        if found then return found end
    end
end
local function ofKind(frame,kind,index)
    local n=0
    for _,child in ipairs(frame.children) do
        if child.kind==kind then n=n+1; if n==(index or 1) then return child end end
    end
end
-- A point set with SetPoint("TOPLEFT",x,-y): its x and y.
local function at(widget)
    local point=widget.points[#widget.points]
    return point[2],-point[3]
end
local function firstLine(label)
    local width=label:GetWidth()
    label:SetWidth(0)
    local height=math.ceil(label:GetStringHeight())
    label:SetWidth(width)
    return height
end

-- The band of an owner, read from its pieces: top, height and the facts of its two halves.
local function band(owner,panel,docked,tag)
    local head=assert(owner.skinHead,tag..": the owner has a band")
    local halves=head.view and head.moving or head.fixed
    local left,right=halves.left,halves.right
    local l,t,r,b=unpack(docks[docked])
    check(left.atlas==ribbon and right.atlas==ribbon,tag..": the band is the blue ribbon")
    local one,two=left.points[1],left.points[2]
    local three,four=right.points[1],right.points[2]
    check(one[1]=="TOPLEFT" and two[1]=="TOPRIGHT" and two[3]=="TOP" and two[4]==0,tag..": the left half ends at the middle")
    check(three[1]=="TOPLEFT" and three[3]=="TOP" and three[4]==0 and four[1]=="TOPRIGHT",tag..": the right half starts at the middle")
    check(one[5]==two[5] and one[5]==three[5] and one[5]==four[5] and left:GetHeight()==right:GetHeight(),tag..": both halves have one top and one height")
    local u,v=K.cut(ribbon)
    local function cut(half,from,to) return half.texCoord and near(half.texCoord[1],from) and near(half.texCoord[2],to) and near(half.texCoord[3],v) and near(half.texCoord[4],1-v) end
    check(cut(left,u,.5) and cut(right,.5,u),tag..": the halves are the art less 2 px on every side, the right one mirrored")
    -- On one frame level the draw layer decides: the ribbon must come after every card piece.
    local layers={BACKGROUND=1,BORDER=2,ARTWORK=3,OVERLAY=4}
    local function rank(t) return layers[t.layer]*100+(t.sublevel or 0) end
    for name,piece in pairs(panel.skinCard) do
        for _,half in ipairs({left,right}) do
            local level,pieceLevel=half.parent:GetFrameLevel(),piece.parent:GetFrameLevel()
            check(level>pieceLevel or level==pieceLevel and rank(half)>rank(piece),tag..": the ribbon is drawn over the card's "..name)
        end
    end
    local fixed=not head.view
    local first=fixed and one[2]==panel or one[2]==head.inner
    check(first,tag..": the halves hang on the "..(fixed and "pane" or "clipping frame"))
    -- Sides: on the card's 3 px bronze; a clipping frame is already that wide.
    if fixed then
        eq(one[4],l+3,tag..": 3 px inside the card on the left"); eq(four[4],-(r+3),tag..": and on the right")
    else
        local c1,c2=head.clip.points[1],head.clip.points[2]
        check(c1[4]==l+3 and c1[5]==-(t+3) and c2[4]==-(r+3) and c2[5]==b+3,tag..": the clipping frame is 3 px inside the card on all four sides")
    end
    return {top=-one[5]+(fixed and 0 or t+3),height=left:GetHeight(),head=head}
end
-- The checks every pane shares. name: top and height of its text, line: its first line (all in pane coordinates).
-- drop: how far the page's own controls push the band down (the compact Friends page, under Back).
local function covers(g,tag,docked,paneHeight,nameTop,nameHeight,line,drop)
    local _,t,_,b=unpack(docks[docked])
    eq(g.top,t+4+(drop or 0),tag..": the band starts 4 px under the card's top")
    check(g.top<=nameTop-4 and g.top+g.height>=nameTop+nameHeight+4,tag..": the band covers the text with 4 px to spare ("..g.top.."/"..g.height.." for "..nameTop.."/"..nameHeight..")")
    check(near(g.top+23,nameTop+line/2,.5),tag..": the first line is centred in the band ("..g.top.." "..nameTop.." "..line..")")
    check(g.top+g.height<=paneHeight-b,tag..": the band stays inside the card")
    return g.top+g.height
end

-- The stone: the list's rock in brown, tiled, 5 px inside the card (read from the card's own pieces), above them in draw order.
local layers={BACKGROUND=1,BORDER=2,ARTWORK=3,OVERLAY=4}
local function rank(t) return layers[t.layer]*100+(t.sublevel or 0) end
local function stoneOf(panel,tag)
    local card=panel.skinCard
    local stone=assert(card.stone,tag..": the card has its stone")
    check(stone.skinOwn and stone.texture=="Interface\\FrameGeneral\\UI-Background-Rock" and stone.horizTile==true and stone.vertTile==true,tag..": the stone is the list's rock, tiled both ways")
    check(stone.wrap and stone.wrap[1]=="REPEAT" and stone.wrap[2]=="REPEAT",tag..": and set to repeat")
    local c=stone.vertexColor
    check(c and near(c[1],.92) and near(c[2],.70) and near(c[3],.55),tag..": in brown")
    local top,bottom=card.top.points[1],card.bottom.points[1]
    local l,t,r=top[4],-top[5],-card.top.points[2][4]
    local b=bottom[5]
    local one,two=stone.points[1],stone.points[2]
    check(one[1]=="TOPLEFT" and one[2]==panel and one[4]==l+5 and one[5]==-(t+5) and two[1]=="BOTTOMRIGHT" and two[2]==panel and two[4]==-(r+5) and two[5]==b+5,tag..": the stone is 5 px inside the card on every side")
    for _,name in ipairs({"top","bottom","vertical"}) do
        check(rank(stone)>rank(card[name]) and stone.parent==card[name].parent,tag..": the stone is drawn over the card's "..name)
    end
    return stone
end

local function boot(width,language)
    local p,s,e,S=K.boot(width,{theme="forever"},nil,language)
    check(p.ForeverSkin.active(),width.." "..tostring(language)..": the skin runs")
    return p,s,e,S
end

-- 1. Friends and both Blacklists: a short name, the longest on two lines, nothing selected.
local function recordPane(p,S,width,language,section)
    local docked=S.layoutMode~="compact"
    local d=S.detail
    local panel=S.details
    local tag=width.." "..language.." "..section..(docked and " docked" or " stacked")
    local drop=docked and 0 or 53
    S.SetSection(section)
    -- The card, whole and in order.
    local card=panel.skinCard
    local l,t,r,b=unpack(docks[docked])
    eq(card.top.atlas,"Legacy-Challenge-Cards-tiled-top-Disable",tag..": the card's top"); eq(card.bottom.atlas,"Legacy-Challenge-Cards-tiled-bottom-Disable",tag..": bottom")
    eq(card.vertical.atlas,"Legacy-Challenge-Cards-tiled-vertical-Disable",tag..": and middle")
    eq(card.top:GetHeight(),34,tag..": the top piece keeps its height"); eq(card.bottom:GetHeight(),83,tag..": the bottom piece too")
    local top1,top2=card.top.points[1],card.top.points[2]
    check(top1[4]==l and top1[5]==-t and top2[4]==-r and top2[5]==-t,tag..": the card is inset "..l.." "..t.." "..r.." "..b)
    stoneOf(panel,tag)
    local vert1,vert2=card.vertical.points[1],card.vertical.points[2]
    check(vert1[5]==-(t+10) and vert2[5]==b+10 and vert1[4]==l and vert2[4]==-r,tag..": the middle runs from 10 px under the top to 10 px above the bottom, once")
    -- No selection: the prompt stands in the band.
    S.Select(nil)
    local prompt=d.prompt
    check(prompt:IsShown(),tag..": the prompt shows")
    local _,promptTop=at(prompt)
    local g=band(panel,panel,docked,tag.." prompt")
    covers(g,tag.." prompt",docked,panel:GetHeight(),promptTop,math.ceil(prompt:GetStringHeight()),firstLine(prompt),drop)
    for _,half in pairs(g.head.fixed) do check(half:IsShown(),tag..": the band is shown for the prompt") end
    -- A selection: short, then long.
    check(S.rows[1] and S.rows[1]:IsShown(),tag..": a row to select")
    S.rows[1]:Click()
    check(S.selected~=nil,tag..": a record is selected")
    for _,name in ipairs({"Frab Tester",long}) do
        if name==long then d.name:SetText(long); S.ArrangeRecordText() end
        local label=tag.." "..(name==long and "long name" or "short name")
        local nameX,nameTop=at(d.nameView)
        local nameHeight=d.nameView:GetHeight()
        local line=firstLine(d.name)
        if name==long then check(d.name:GetStringHeight()>=2*line,label..": the name has two lines") end
        local bottom=covers(band(panel,panel,docked,label),label,docked,panel:GetHeight(),nameTop,nameHeight,line,drop)
        local _,metaTop=at(d.meta)
        check(metaTop>=bottom+6,label..": the text under the band starts 6 px under it ("..metaTop.." vs "..bottom..")")
        if S.checkStatus:IsShown() then
            local _,buttonTop=at(S.checkStatus)
            check(near(buttonTop+S.checkStatus:GetHeight()/2,nameTop+line/2,1),label..": Check status is centred on the first line")
        end
        -- What follows stays inside the card.
        local boxes={d.noteEdge,d.reasonView}
        for _,box in ipairs(boxes) do
            if box:IsShown() then
                local x,y=at(box)
                check(x>=l and y>=t and x+box:GetWidth()<=panel:GetWidth()-r and y+box:GetHeight()<=panel:GetHeight()-b,label..": a box stays inside the card")
            end
        end
    end
    S.Select(nil)
end

-- 2. Encounters and group details, built whole: the stacked card scrolls.
local function groupEntry(key,name)
    return {key=key,name=name,color={1,1,1,1},meta="Mage  ·  Horde",lines={"One line","Another line","A third line","A fourth","A fifth","A sixth","A seventh","An eighth"},canAdd=true}
end
local function encounterGroup(key,name)
    local recent={}
    for i=1,3 do recent[i]={lastObservedAt="2024-05-0"..i.." 12:30",endedAt="2024-05-0"..i.." 13:30",zone="Durotar"} end
    return {key=key,row={name=name},count=3,recent=recent}
end
local function textUnder(content,view,band,tag)
    -- The first line under the name is the meta line: the second label of the content.
    local meta=ofKind(content,"FontString",2)
    local _,viewTop=at(view)
    local _,metaTop=at(meta)
    check(viewTop+metaTop>=band+6,tag..": the text under the band starts 6 px under it ("..(viewTop+metaTop).." vs "..band..")")
end
local function groupPanes(p,e,width,language)
    local tag0=width.." "..language
    local frame=e.CreateFrame("Frame",nil,e.UIParent)
    local enc=p.EncounterDetail.Create(frame,function() end)
    local grp=p.GroupDetail.Create(frame,function() end)
    for _,kind in ipairs({"encounter","group"}) do
        for _,dock in ipairs({true,false}) do
            local panel=kind=="encounter" and enc or grp
            local tag=tag0.." "..kind..(dock and " docked" or " stacked")
            local w,h=dock and 378 or 640,dock and 608 or 222
            panel:Arrange(0,0,w,h,dock)
            panel:Show()
            local view=ofKind(panel,"ScrollFrame")
            local content=view.scrollChild
            local l,t,r,b=unpack(docks[dock])
            -- No selection.
            panel:SetPrompt(kind=="encounter" and "Select an encounter to see details" or "Select a player to see details")
            panel:Display(nil)
            local prompt=ofKind(panel,"FontString")
            local _,promptTop=at(prompt)
            local g=band(panel,panel,dock,tag.." prompt")
            covers(g,tag.." prompt",dock,h,promptTop,math.ceil(prompt:GetStringHeight()),firstLine(prompt))
            for _,half in pairs(g.head.fixed) do check(half:IsShown(),tag..": the band is shown for the prompt") end
            -- A short name, then the longest one on two lines.
            local first
            for _,name in ipairs({"Frab Tester",long}) do
                local key="k"..#name
                if kind=="encounter" then panel:Display(encounterGroup(key,name),{"Spam","Harassment"},"Horde","Mage")
                else panel:Display(groupEntry(key,name)) end
                local label=tag.." "..(name==long and "long name" or "short name")
                local nameLabel=ofKind(content,"FontString",1)
                local _,viewTop=at(view)
                local _,nameY=at(nameLabel)
                local nameTop=viewTop+nameY
                local lineHeight=firstLine(nameLabel)
                local nameHeight=nameLabel:GetHeight()
                if name==long then check(nameLabel:GetStringHeight()>=2*lineHeight,label..": the name has two lines") end
                local g=band(panel,panel,dock,label)
                check(g.head.view==view,label..": the band follows the view")
                check(not g.head.fixed.left:IsShown() and g.head.clip:IsShown(),label..": only the band in the clipping frame shows")
                local bottom=covers(g,label,dock,h,nameTop,nameHeight,lineHeight)
                textUnder(content,view,bottom,label)
                -- The button beside an encounter's name.
                if kind=="encounter" then
                    local copy=ofKind(content,"Button")
                    local _,copyTop=at(copy)
                    check(near(viewTop+copyTop+copy:GetHeight()/2,nameTop+lineHeight/2,1),label..": Copy name is centred on the first line")
                else
                    -- The add buttons stay inside the card.
                    for _,button in ipairs(panel.children) do
                        if button.kind=="Button" and button:IsShown() then
                            local point=button.points[#button.points]
                            check(point[1]=="BOTTOMLEFT" and point[2]>=l and point[3]>=b and point[2]+button:GetWidth()<=w-r,label..": a button stays inside the card")
                        end
                    end
                end
                first=first or g
                -- The clipping frame sits below the text and cuts at the card's inner edge.
                local clip=g.head.clip
                check(clip.skinOwn and clip.SetClipsChildrenArgs and clip.SetClipsChildrenArgs[1]==true and clip:GetFrameLevel()<view:GetFrameLevel(),label..": a clipping frame of ours below the text")
                local one,two=clip.points[1],clip.points[2]
                check(one[4]==l+3 and one[5]==-(t+3) and two[4]==-(r+3) and two[5]==b+3,label..": cut at the card's bronze, 3 px in on all four sides")
                -- The halves hang on a frame inside it: the client clips child frames, not the clipping frame's own textures.
                local inner=g.head.inner
                check(inner.skinOwn and inner.parent==clip and inner.allPoints==clip and inner:GetFrameLevel()==clip:GetFrameLevel() and inner:GetFrameLevel()<view:GetFrameLevel(),label..": a frame of ours inside the clip, below the text")
                check(g.head.moving.left.parent==inner and g.head.moving.right.parent==inner,label..": the moving halves hang on it")
                for _,child in ipairs(clip.children) do check(child==inner,label..": the clip holds nothing but that frame") end
            end
            -- Scrolling: the band moves with the name; another player starts at the top again.
            if not dock then
                local g0=band(panel,panel,dock,tag.." before scroll")
                check(view:GetVerticalScrollRange()>0,tag..": the stacked card scrolls ("..view:GetVerticalScrollRange()..")")
                view:SetVerticalScroll(30)
                local g1=band(panel,panel,dock,tag.." scrolled")
                eq(g0.top-g1.top,30,tag..": the band moved up with the name")
                view:SetVerticalScroll(view:GetVerticalScrollRange())
                eq(g0.top-band(panel,panel,dock,tag.." end").top,view:GetVerticalScrollRange(),tag..": and to the end of the text")
                if kind=="encounter" then panel:Display(encounterGroup("another","Other Person"),{"Spam"},"Horde","Mage")
                else panel:Display(groupEntry("another","Other Person")) end
                eq(view:GetVerticalScroll(),0,tag..": another player starts at the top")
                eq(band(panel,panel,dock,tag.." another").top,g0.top,tag..": the band is back at the top")
            end
            -- The player goes: the clipping frame hides and the fixed band stands behind the prompt.
            panel:Display(nil)
            local head=panel.skinHead
            check(not head.clip:IsShown() and head.fixed.left:IsShown() and head.fixed.right:IsShown(),tag..": after a player, no selection: the fixed band shows, the clipping frame hides")
            local prompt=ofKind(panel,"FontString")
            local _,promptTop=at(prompt)
            covers(band(panel,panel,dock,tag.." gone"),tag.." gone",dock,h,promptTop,math.ceil(prompt:GetStringHeight()),firstLine(prompt))
        end
    end
end

-- 3. The Settings side pane: every section's title in its band.
local function settingsPane(p,S,width,language)
    local tag=width.." "..language.." settings"
    S.SetSection("settings")
    local side=S.settings.side
    check(side:IsShown(),tag..": the side pane shows")
    for key,tabKey in pairs({alerts="alerts",friends="friends",general="general",encounters="encounters"}) do
        S.settingsTabs[tabKey]:Click()
        local s=side.sections[key]
        check(s:IsShown(),tag.." "..key..": the section shows")
        local _,titleTop=at(s.title)
        local label=tag.." "..key
        local g=band(s,side,true,label)
        local bottom=covers(g,label,true,side:GetHeight(),titleTop,math.ceil(s.title:GetStringHeight()),firstLine(s.title))
        -- The alert samples start under the section (s.bottom) when it holds nothing else.
        local follower=s.meta or (s.rows[1] and s.rows[1].caption)
        local followerTop=follower and select(2,at(follower)) or s.bottom
        check(followerTop>=bottom+6,label..": the text under the band starts 6 px under it ("..followerTop.." vs "..bottom..")")
    end
    -- A title on two lines: its first line stays centred and the band grows by the second.
    S.settingsTabs.alerts:Click()
    local s=side.sections.alerts
    local one=band(s,side,true,tag.." one line")
    s.title:SetText("Abcdefghijkl Mnopqrstuvwx Abcdefghijkl Mnopqrstuvwx Abcdefghijkl")
    side:Arrange(side:GetWidth(),side:GetHeight())
    local line,height=firstLine(s.title),math.ceil(s.title:GetStringHeight())
    check(height>=2*line,tag..": the title has two lines")
    local _,titleTop=at(s.title)
    local g=band(s,side,true,tag.." two lines")
    local bottom=covers(g,tag.." two lines",true,side:GetHeight(),titleTop,height,line)
    eq(g.height,one.height+(height-line),tag..": the band grew by the second line")
    check(s.bottom>=bottom+6,tag..": and the text under it follows ("..s.bottom.." vs "..bottom..")")
end

-- 4. Same facts at the three widths, in both languages.
for _,width in ipairs({1284,1054,724}) do
    for _,language in ipairs({"enUS","frFR","deDE"}) do
        local p,_,e,S=boot(width,language)
        for _,section in ipairs({"friend","blacklist"}) do recordPane(p,S,width,language,section) end
        S.SetSection("guildBlacklist"); S.Select(nil)
        do
            local docked=S.layoutMode~="compact"
            local _,promptTop=at(S.detail.prompt)
            local g=band(S.details,S.details,docked,width.." "..language.." guild prompt")
            covers(g,width.." "..language.." guild prompt",docked,S.details:GetHeight(),promptTop,math.ceil(S.detail.prompt:GetStringHeight()),firstLine(S.detail.prompt),docked and 0 or 53)
        end
        groupPanes(p,e,width,language)
        if S.layoutMode~="compact" then settingsPane(p,S,width,language) end
    end
end

-- 4b. A prompt keeps the pane's text width after it is placed, wraps when long, and the band follows it. Both themes.
for _,skinned in ipairs({false,true}) do
    local p,_,e=K.boot(1284,skinned and {theme="forever"} or nil)
    check(p.ForeverSkin.active()==skinned,"the theme of the prompt test")
    local frame=e.CreateFrame("Frame",nil,e.UIParent)
    local pair={p.EncounterDetail.Create(frame,function() end),p.GroupDetail.Create(frame,function() end)}
    local longText="Select a player to see details of a long and very long prompt that goes on and on and on"
    for index,panel in ipairs(pair) do
        for _,dock in ipairs({true,false}) do
            local w,h=dock and 378 or 640,dock and 608 or 222
            local tag=(skinned and "skin " or "plain ")..(index==1 and "encounter" or "group")..(dock and " docked" or " stacked")
            panel:Arrange(0,0,w,h,dock); panel:Show()
            local prompt=ofKind(panel,"FontString")
            for _,text in ipairs({"Short","Select a player to see details",longText}) do
                panel:SetPrompt(text); panel:Display(nil)
                eq(prompt:GetWidth(),w-50,tag..": the prompt keeps the pane's text width ("..text:sub(1,12)..")")
                local line=firstLine(prompt)
                if text==longText then check(math.ceil(prompt:GetStringHeight())>=2*line,tag..": a long prompt still wraps") end
                if skinned then
                    local _,top=at(prompt)
                    covers(band(panel,panel,dock,tag.." "..text:sub(1,6)),tag.." "..text:sub(1,6),dock,h,top,math.ceil(prompt:GetStringHeight()),line)
                end
            end
            -- A resize with nothing selected.
            local w2,h2=dock and 300 or 500,dock and 600 or 200
            panel:Arrange(0,0,w2,h2,dock); panel:Display(nil)
            eq(prompt:GetWidth(),w2-50,tag..": and after a resize")
            if skinned then
                local _,top=at(prompt)
                covers(band(panel,panel,dock,tag.." resized"),tag.." resized",dock,h2,top,math.ceil(prompt:GetStringHeight()),firstLine(prompt))
            end
        end
    end
end

-- 5. Switching, resizing and reopening leave one card per pane and no band without its pane.
do
    local p,_,e,S=boot(1284,"enUS")
    local function count(match)
        local n=0
        local function walk(frame)
            for _,child in ipairs(frame.children or {}) do
                if match(child) then n=n+1 end
                walk(child)
            end
        end
        walk(e.UIParent)
        return n
    end
    local function tops() return count(function(x) return x.skinOwn and x.atlas=="Legacy-Challenge-Cards-tiled-top-Disable" end) end
    local function ribbons() -- The bands of the achievement rows are counted in their own spec.
    return count(function(x) return x.skinOwn and x.atlas==ribbon and not x.parent.skinRow end) end
    local function heads()
        local n=0
        local function walk(frame)
            for _,child in ipairs(frame.children or {}) do
                if child.skinHead then n=n+1+(child.skinHead.clip and 1 or 0) end
                walk(child)
            end
        end
        walk(e.UIParent)
        return n
    end
    local function stones() return count(function(x) return x.skinOwn and x.texture=="Interface\\FrameGeneral\\UI-Background-Rock" and x.parent.skinCard~=nil end) end
    -- Every card's stone, wherever the layout has put it.
    local function stoneChecks(tag)
        local function walk(frame)
            for _,child in ipairs(frame.children or {}) do
                if child.skinCard then stoneOf(child,tag) end
                walk(child)
            end
        end
        walk(e.UIParent)
    end
    local startTops,startRibbons=tops(),ribbons()
    eq(stones(),startTops,"one stone per card")
    eq(startTops,6,"one card per pane: Friends, Encounters, PvE, PvP, Settings, Leaderboard")
    eq(ribbons(),2*heads(),"two ribbon halves for every band")
    local width=1284
    for round=1,3 do
        for _,section in ipairs({"friend","blacklist","encounters","settings","friend"}) do
            S.SetSection(section)
            if S.rows[1] and S.rows[1]:IsShown() and (section=="friend" or section=="blacklist") then S.rows[1]:Click() end
        end
        for _,view in ipairs({"group","pvp","blacklist"}) do S.SetSection("encounters"); S.SetEncountersView(view) end
        for _,w in ipairs({1054,724,1284}) do e.UIParent:SetSize(w,800); S.Layout() end
        p.Toggle(); p.Toggle()
        eq(tops(),startTops,"round "..round..": still one card per pane")
        eq(stones(),startTops,"round "..round..": and one stone")
        stoneChecks("round "..round)
        eq(ribbons(),2*heads(),"round "..round..": no ribbon without its band")
    end
    -- A band is never left over the other text: exactly one of the two sets shows.
    local function walk(frame)
        for _,child in ipairs(frame.children or {}) do
            local head=child.skinHead
            if head then
                local fixed=head.fixed.left:IsShown()
                local moving=head.clip and head.clip:IsShown()
                check(fixed~=(moving==true),"a band shows from one set only")
            end
            walk(child)
        end
    end
    walk(e.UIParent)
end

-- 6. Contrast: text on the card keeps 4.5:1 against the client's art (card 2E241D, band 16332F, the lightest of both).
do
    local function lin(v) return v<=.03928 and v/12.92 or ((v+.055)/1.055)^2.4 end
    local function lum(r,g,b) return .2126*lin(r)+.7152*lin(g)+.0722*lin(b) end
    local function hex(h) return lum(tonumber(h:sub(1,2),16)/255,tonumber(h:sub(3,4),16)/255,tonumber(h:sub(5,6),16)/255) end
    local p,_,e,S=boot(1284,"enUS")
    -- The stone's lightest parts (37302E before the tint) as the card's own tint leaves them.
    S.SetSection("friend")
    local tint=S.details.skinCard.stone.vertexColor
    local stoneLight=lum(tonumber("37",16)/255*tint[1],tonumber("30",16)/255*tint[2],tonumber("2E",16)/255*tint[3])
    local floor=math.max(hex("2E241D"),hex("16332F"),stoneLight)
    local seen=0
    local function texts(frame,out)
        for _,child in ipairs(frame.children or {}) do
            if child.kind=="FontString" and child:IsVisible() and child.text and child.text~="" and child.textColor then out[#out+1]=child end
            texts(child,out)
        end
        return out
    end
    local function verify(pane,tag)
        for _,label in ipairs(texts(pane,{})) do
            seen=seen+1
            local c=label.textColor
            local ratio=(lum(c[1],c[2],c[3])+.05)/(floor+.05)
            check(ratio>=4.5,tag..": '"..label.text.."' keeps 4.5:1 on the card ("..string.format("%.2f",ratio)..")")
        end
    end
    S.SetSection("friend"); S.rows[1]:Click(); verify(S.details,"friend")
    S.Select(nil); verify(S.details,"friend prompt")
    S.SetSection("blacklist"); S.rows[1]:Click(); verify(S.details,"blacklist")
    S.SetSection("settings")
    for _,tab in ipairs({"alerts","friends","encounters","general","transfer"}) do S.settingsTabs[tab]:Click(); verify(S.settings.side,"settings "..tab) end
    check(seen>20,"the contrast check read many labels ("..seen..")")
end

-- 7. The star shows no box in any state, also after a repaint; its neighbours keep theirs.
do
    local p,_,e,S=boot(1284,"enUS")
    S.SetSection("friend")
    local row=S.rows[1]
    local function boxes(button)
        local shown=0
        for _,child in ipairs(button.children) do
            if child.kind=="Texture" and child.skinOwn and child.shown and child.color and child.color[4]>0 then shown=shown+1 end
        end
        return shown
    end
    local star,copy=row.favoriteButton,row.copyButton
    for _,state in ipairs({{false,false},{true,false},{true,true}}) do
        for _,button in ipairs({star,copy}) do button.hovered,button.pressed=state[1],state[2]; p.UpdateButton(button) end
        eq(boxes(star),0,"the star has no box (hovered "..tostring(state[1])..", pressed "..tostring(state[2])..")")
        check(state[1]==false or boxes(copy)>0,"its neighbour keeps the box (hovered "..tostring(state[1])..")")
    end
    star.hovered=true; S.Refresh(); p.UpdateButton(star)
    eq(boxes(star),0,"the star has no box after the list repaints")
    check(row.favoriteGlyph~=nil and row.favoriteGlyph:IsShown(),"and its glyph shows")
    check(star.scripts.OnEnter~=nil,"and its tooltip")
end

print(("RESULT skin cards %d passed"):format(count))
