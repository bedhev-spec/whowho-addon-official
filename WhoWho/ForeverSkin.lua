-- WoW Forever look: draws the shared widgets with the client's own art. Chosen once at load (Bootstrap);
-- without the art start() changes nothing and today's drawing stays. Everything the skin creates carries skinOwn.
local P=WhowhoPreview
local C=P.colors
local I=P.ThemeInternal
local Skin={}
P.ForeverSkin=Skin
local painters={}
local started

local heading,caption=I.rgb("FFD100"),I.rgb("E8CFA5")
-- Written into P.colors in place at start, so references held by widgets follow.
local palette={
    background="1C1A17",panel="120D0A",header="25201C",raised="201711",railTint="0E0A08",noteInset="0B0705",
    selected="33260C",friendSelected="3D2A0A",hover="241A10",pressed="0E0A07",selectedHover="4A360C",selectedPressed="2A1E08",
    line="5E4D37",rowRule="33281D",selectedRule="FFD100",
    copper="FFD100",copperHover="FFE066",copperPressed="D9AE00",copperEdge="8A6A10",ink="1E1606",
    secondaryText="FFD100",controlBorder="7A6148",controlTrack="4A3E33",favorite="FFD100",warning="FF8A4C",
    text="FFFFFF",priest="FFFFFF",body="EFE6D6",muted="BCAA90",disabled="7F7262",
    selection="5A4711",teal="B08850",online="5FE04A",listedOffline="BCAA90",deleteGlyph="E06A52",reward="FFD100",
}

-- Every atlas the painters use: the trial asks for all of them.
local atlases={
    "UI-Frame-PortraitMetal-CornerTopLeft","RedButton-Exit","RedButton-exit-pressed","RedButton-Highlight",
    "128-RedButton-Left","_128-RedButton-Center","128-RedButton-Right","128-RedButton-Highlight",
    "common-button-tertiary-normal","common-button-tertiary-hover","common-button-tertiary-pressed","common-button-tertiary-disabled",
    "common-button-square-gray-up","common-button-square-gray-down","Legacy-Challenge-Left-Sub-Tab","Legacy-Challenge-Left-Sub-Tab-selected",
    "common-button-list-collapseExpand","common-dropdown-bg","Legacy-Tree-Frame-divider-Vertical",
    "Options_Tab_Left","Options_Tab_Middle","Options_Tab_Right","Options_Tab_Active_Left","Options_Tab_Active_Middle","Options_Tab_Active_Right",
    "Legacy-Challenge-Cards-tiled-vertical-Disable","Legacy-Challenge-Cards-tiled-top-Disable","Legacy-Challenge-Cards-tiled-bottom-Disable",
    "Legacy-Challenge-Cards-Ribbon-Blue",
}
for _,piece in ipairs({"128-RedButton-Left","_128-RedButton-Center","128-RedButton-Right"}) do
    atlases[#atlases+1]=piece.."-Pressed"; atlases[#atlases+1]=piece.."-Disabled"
end
Skin.atlases=atlases
local frameLayout="PortraitFrameTemplate"
local sizes={} -- atlas name -> {width,height}, read by the trial
local answer

local function own(object) object.skinOwn=true; return object end
local function ownTexture(parent,layer,sub) return own(parent:CreateTexture(nil,layer,nil,sub)) end
local function ownFrame(parent,level)
    local frame=own(CreateFrame("Frame",nil,parent))
    frame:SetAllPoints(parent); frame:SetFrameLevel(parent:GetFrameLevel()+level)
    return frame
end

-- The whole check runs in one pcall: any missing or odd answer means the art is not there.
local function trial()
    for _,name in ipairs(atlases) do
        local info=C_Texture.GetAtlasInfo(name)
        if type(info)~="table" or type(info.width)~="number" or type(info.height)~="number" then return false end
        sizes[name]={info.width,info.height}
    end
    if type(NineSliceUtil.GetLayout(frameLayout))~="table" then return false end
    local probe=own(CreateFrame("Frame"))
    probe:Hide()
    NineSliceUtil.ApplyLayoutByName(probe,frameLayout)
    -- The window's Case and every plate rely on it.
    probe:CreateTexture():ClearTextureSlice()
    return true
end
-- Kept for the session. Settings asks too, so the player can see why the switch is off.
function Skin.available()
    if answer==nil then
        local ok,result=pcall(trial)
        answer=ok and result==true
    end
    return answer
end
function Skin.active() return started==true end

function Skin.start()
    if started then return true end
    if not Skin.available() then return false end
    for role,hex in pairs(palette) do
        local from,to=I.rgb(hex),C[role]
        if to then for i=1,4 do to[i]=from[i] end end
    end
    -- No second title under the title bar: the panes start right below it, and the menu clears the mascot's ring.
    local D=P.LayoutMetrics
    D.windowHeight=D.windowHeight-(D.headerHeight-22)
    D.headerHeight,D.navTop=22,44
    -- Detail names stand in a 46 px band 4 px under the card's top (6 more when docked); 14 px under the name clears the band by 6.
    D.headBand,D.headTop,D.headTopDocked,D.headGap=46,4,10,14
    P.skin=painters
    started=true
    return true
end

-- Hidden, not Hide()d: existing code calls SetShown on some of these. dressed keeps palette setters off them.
local function hide(texture)
    if not texture then return end
    texture.dressed=true; texture:SetAlpha(0)
end
local function hideAll(list) for _,texture in ipairs(list or {}) do hide(texture) end end
local function plain(texture,hex,alpha)
    local c=I.rgb(hex)
    texture.dressed=true; texture:SetColorTexture(c[1],c[2],c[3],alpha)
end
local sliced={}
-- A texture of ours showing an atlas, stretched: the client slices it itself when the atlas has slice data, else by margins.
local function setAtlas(texture,name,margins)
    -- Cleared first: margins set by hand on a reused texture would stay, while the atlas's own slice data loads after this.
    texture:ClearTextureSlice()
    texture:SetAtlas(name)
    if not margins then return end
    if sliced[name]==nil then
        local ok,info=pcall(C_Texture.GetAtlasInfo,name)
        sliced[name]=ok and type(info)=="table" and info.sliceData~=nil
    end
    if not sliced[name] then texture:SetTextureSliceMargins(unpack(margins)) end
end

function painters.font(label,size)
    label.wwBrand=nil
    I.applyFont(label,label:GetFont(),size)
    label:SetShadowColor(0,0,0,1); label:SetShadowOffset(1,-1)
end

local headings={brand=true,page=true,record=true,section=true}
function painters.label(label,role,color)
    if headings[role] and color==C.text then label:SetTextColor(unpack(heading))
    elseif role=="column" and color==C.muted then label:SetTextColor(unpack(caption)) end
end

-- Only the window's own pieces; the scrim and the notice use "Case" too and keep their look.
function painters.material(texture,frame,name)
    local S=P.Shell
    if name=="Case" and S and frame==S.window then
        texture.dressed=true
        texture:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock","REPEAT","REPEAT")
        texture:SetHorizTile(true); texture:SetVertTile(true); texture:ClearTextureSlice()
        texture:ClearAllPoints()
        texture:SetPoint("TOPLEFT",frame,"TOPLEFT",2,-21); texture:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-2,2)
        local shade=ownTexture(frame,"BACKGROUND",1)
        shade:SetColorTexture(0,0,0,.45)
        shade:SetPoint("TOPLEFT",frame,"TOPLEFT",2,-21); shade:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-2,2)
    elseif name=="Rim" then hide(texture)
    elseif name=="Rail" then plain(texture,"0E0A08",.8)
    elseif name=="Paper" then plain(texture,"1C140F",.92)
    else return false end
end

function painters.paint(texture,_,color)
    if color~=C.panel then return false end
    plain(texture,"120D0A",.55)
end

-- The divider straddles the pane's border, over the panes.
function painters.paneEdge(line,frame,side)
    hide(line)
    local host=ownFrame(frame,2)
    local divider=ownTexture(host,"BORDER")
    divider:SetAtlas("Legacy-Tree-Frame-divider-Vertical"); divider:SetWidth(12)
    divider:SetPoint("TOP",host,"TOP"..side); divider:SetPoint("BOTTOM",host,"BOTTOM"..side)
end

function painters.rowChrome(row)
    hide(row.rule); hide(row.leadingEdge)
end
function painters.rosterRow(row)
    row.background:ClearAllPoints()
    row.background:SetPoint("TOPLEFT"); row.background:SetPoint("BOTTOMRIGHT",0,3)
end

-- The client's font is lower than ours: centred in the sort button's row, not hung from its top.
function painters.rosterColumns(labels)
    for _,label in ipairs(labels) do label:SetHeight(20); label:SetJustifyV("MIDDLE") end
end

-- Detail cards: the client's grey card behind a pane, with a ribbon band behind the name or prompt.
local cardInset={9,6,9,5} -- left, top, right, bottom: a docked pane leaves its bronze divider free
local noInset={0,0,0,0}
local ribbonName="Legacy-Challenge-Cards-Ribbon-Blue"
local function layoutCard(panel,docked)
    local card=panel.skinCard
    local l,t,r,b=unpack(docked and cardInset or noInset)
    local top,bottom=sizes["Legacy-Challenge-Cards-tiled-top-Disable"][2],sizes["Legacy-Challenge-Cards-tiled-bottom-Disable"][2]
    -- A card too low for both ends squeezes the bottom one.
    bottom=math.min(bottom,math.max(0,panel:GetHeight()-t-b-top))
    card.top:ClearAllPoints(); card.top:SetPoint("TOPLEFT",panel,"TOPLEFT",l,-t); card.top:SetPoint("TOPRIGHT",panel,"TOPRIGHT",-r,-t); card.top:SetHeight(top)
    card.bottom:ClearAllPoints(); card.bottom:SetPoint("BOTTOMLEFT",panel,"BOTTOMLEFT",l,b); card.bottom:SetPoint("BOTTOMRIGHT",panel,"BOTTOMRIGHT",-r,b); card.bottom:SetHeight(bottom)
    -- One stretched copy: repeated, the art shows a line every 62 px.
    card.vertical:ClearAllPoints(); card.vertical:SetPoint("TOPLEFT",panel,"TOPLEFT",l,-(t+10)); card.vertical:SetPoint("BOTTOMRIGHT",panel,"BOTTOMRIGHT",-r,b+10)
end
function painters.detailPane(panel,fill)
    plain(fill,"0E0A08",1)
    local card={vertical=ownTexture(panel,"BACKGROUND",1),top=ownTexture(panel,"BACKGROUND",2),bottom=ownTexture(panel,"BACKGROUND",2)}
    card.vertical:SetAtlas("Legacy-Challenge-Cards-tiled-vertical-Disable")
    card.top:SetAtlas("Legacy-Challenge-Cards-tiled-top-Disable")
    card.bottom:SetAtlas("Legacy-Challenge-Cards-tiled-bottom-Disable")
    panel.skinCard=card
    layoutCard(panel,false)
end

-- The ribbon fades out on its right: its left half over the left half of the band, the same half mirrored over the right.
local function ribbon(parent,layer,sub)
    local halves={left=ownTexture(parent,layer,sub),right=ownTexture(parent,layer,sub)}
    for _,half in pairs(halves) do half:SetAtlas(ribbonName) end
    halves.left:SetTexCoord(0,.5,0,1); halves.right:SetTexCoord(.5,0,0,1)
    return halves
end
-- inset: how far the frame's sides lie outside the band; y: the band's top under the frame's top.
local function placeRibbon(halves,frame,inset,y,height)
    halves.left:ClearAllPoints()
    halves.left:SetPoint("TOPLEFT",frame,"TOPLEFT",inset,-y); halves.left:SetPoint("TOPRIGHT",frame,"TOP",0,-y); halves.left:SetHeight(height)
    halves.right:ClearAllPoints()
    halves.right:SetPoint("TOPLEFT",frame,"TOP",0,-y); halves.right:SetPoint("TOPRIGHT",frame,"TOPRIGHT",-inset,-y); halves.right:SetHeight(height)
end
-- A band behind text in a scroll view moves with it and is cut at the card's inner edge, so it lives in a clipping frame.
local function syncHead(head)
    local panel,view=head.panel,head.view
    local l,t,r,b=unpack(head.docked and cardInset or noInset)
    if head.clip then head.clip:SetShown(view~=nil) end
    for _,half in pairs(head.fixed) do half:SetShown(view==nil) end
    if view then
        head.clip:ClearAllPoints()
        head.clip:SetPoint("TOPLEFT",panel,"TOPLEFT",l+5,-(t+4)); head.clip:SetPoint("BOTTOMRIGHT",panel,"BOTTOMRIGHT",-(r+5),b+4)
        placeRibbon(head.moving,head.clip,0,head.y-(t+4)-view:GetVerticalScroll(),head.height)
    else
        placeRibbon(head.fixed,panel,l+5,head.y,head.height)
    end
end
-- owner: the pane or the part of it that holds the text; top, lineHeight, height: its first line and all its lines (pane
-- coordinates, unscrolled); view: the scroll frame the text is in.
function painters.detailHead(owner,top,lineHeight,height,docked,view)
    local panel=owner.skinCard and owner or owner:GetParent()
    layoutCard(panel,docked)
    local head=owner.skinHead
    if not head then
        head={panel=panel,fixed=ribbon(owner,"BACKGROUND",3)}
        owner.skinHead=head
    end
    local zone=P.LayoutMetrics.headBand
    head.y,head.height,head.docked,head.view=top+lineHeight/2-zone/2,zone+math.max(0,height-lineHeight),docked,view
    if view and not head.clip then
        local clip=own(CreateFrame("Frame",nil,panel))
        clip:SetClipsChildren(true)
        -- Below the text, above the pane's own art.
        clip:SetFrameLevel(math.max(0,view:GetFrameLevel()-1))
        -- BORDER: the clip frame has the pane's level, so its ribbon is ordered against the card pieces (BACKGROUND) by layer.
        head.clip,head.moving=clip,ribbon(clip,"BORDER")
        view:HookScript("OnVerticalScroll",function() syncHead(head) end)
    end
    syncHead(head)
end

function painters.sectionBand(band)
    hide(band.fill); hide(band.topEdge); hide(band.bottomEdge)
    local plate=ownTexture(band,"BACKGROUND",1)
    plate:SetAllPoints(band)
    setAtlas(plate,"common-button-list-collapseExpand",{12,10,12,10})
    band.caption:SetTextColor(unpack(heading)); band.count:SetTextColor(unpack(caption))
end

-- The line under a tab strip, drawn past the original's ends by overhang so it runs from the first tab to the list's edge.
function painters.tabRule(rule,overhang)
    hide(rule)
    local line=ownTexture(rule:GetParent(),"BORDER",1)
    plain(line,"634C2F",1); line:SetHeight(2)
    line:SetPoint("TOPLEFT",rule,"TOPLEFT",-overhang,0); line:SetPoint("TOPRIGHT",rule,"TOPRIGHT",overhang,0)
end

-- The choice rows of the editor repaint through PaintChoice on leave and hide: the plates follow, then today's painter runs.
function painters.choicePaint(button)
    if button.skinArt then P.UpdateButton(button) end
    return false
end

function painters.nav(button)
    button.label:SetTextColor(unpack(button.selected and C.text or heading))
end

-- Buttons. Each call looks at the fields again: the first one comes before the icon, the skin and the rounding exist.
local originals={"skin","pressEdge","flatFill","fill","background"}
local function art(b,key,layer,sub)
    b.skinArt=b.skinArt or {}
    if not b.skinArt[key] then b.skinArt[key]=ownTexture(b,layer,sub) end
    return b.skinArt[key]
end
local function hideArt(b)
    for _,texture in pairs(b.skinArt or {}) do texture:Hide() end
end
local function ink(b,enabled)
    local color=enabled and heading or C.disabled
    b.label:SetTextColor(unpack(color))
    if b.icon then b.icon:SetVertexColor(unpack(color)) end
end
-- target: what the plate covers, the button or its (hidden) background.
local function plate(b,key,name,margins,target)
    local texture=art(b,key,"BACKGROUND",key=="plate" and 1 or 2)
    texture:ClearAllPoints(); texture:SetAllPoints(target or b)
    setAtlas(texture,name,margins)
    texture:SetAlpha(1); texture:SetBlendMode("BLEND"); texture:Show()
    return texture
end

-- The two ends take height/128 of their width; on a narrower button they are cropped as ThreeSliceButtonMixin:UpdateScale does.
local function cropEnds(width,left,right)
    local extra=left+right-width
    if extra<=0 then return left,right end
    if left-extra>right then return left-extra,right end
    if right-extra>left then return left,right-extra end
    if left~=right then
        extra=extra-math.abs(left-right)
        left=math.min(left,right); right=left
    end
    return math.max(0,left-extra/2),math.max(0,right-extra/2)
end
local function layoutRed(b)
    local pieces=b.skinArt
    local width,height=b:GetWidth(),b:GetHeight()
    if not (pieces and pieces.redLeft and width>0 and height>0) then return end
    local leftSize,rightSize=sizes["128-RedButton-Left"],sizes["128-RedButton-Right"]
    local scale=height/leftSize[2]
    local fullLeft,fullRight=leftSize[1]*scale,rightSize[1]*scale
    local left,right=cropEnds(width,fullLeft,fullRight)
    pieces.redLeft:ClearAllPoints()
    pieces.redLeft:SetPoint("TOPLEFT",b,"TOPLEFT"); pieces.redLeft:SetPoint("BOTTOMLEFT",b,"BOTTOMLEFT")
    pieces.redLeft:SetWidth(left); pieces.redLeft:SetTexCoord(0,left/fullLeft,0,1)
    pieces.redRight:ClearAllPoints()
    pieces.redRight:SetPoint("TOPRIGHT",b,"TOPRIGHT"); pieces.redRight:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT")
    pieces.redRight:SetWidth(right); pieces.redRight:SetTexCoord(1-right/fullRight,1,0,1)
    pieces.redCenter:ClearAllPoints()
    pieces.redCenter:SetPoint("TOPLEFT",pieces.redLeft,"TOPRIGHT"); pieces.redCenter:SetPoint("BOTTOMRIGHT",pieces.redRight,"BOTTOMLEFT")
end
local function red(b,enabled,hovered,pressed)
    local suffix=not enabled and "-Disabled" or pressed and "-Pressed" or ""
    for key,name in pairs({redLeft="128-RedButton-Left",redCenter="_128-RedButton-Center",redRight="128-RedButton-Right"}) do
        local piece=art(b,key,"BACKGROUND",1)
        piece:SetAtlas(name..suffix); piece:Show()
    end
    layoutRed(b)
    if hovered then
        local light=art(b,"redLight","ARTWORK",-1)
        light:SetAllPoints(b); light:SetAtlas("128-RedButton-Highlight"); light:SetBlendMode("ADD"); light:Show()
    end
    if not b.skinSized then
        b.skinSized=true
        b:HookScript("OnSizeChanged",layoutRed)
    end
end

local function close(b,hovered,pressed)
    local face=art(b,"face","ARTWORK")
    face:SetAllPoints(b); face:SetAtlas(pressed and "RedButton-exit-pressed" or "RedButton-Exit"); face:Show()
    if hovered then
        local light=art(b,"light","ARTWORK",1)
        light:SetAllPoints(b); light:SetAtlas("RedButton-Highlight"); light:SetBlendMode("ADD"); light:Show()
    end
end

-- The game's small outline tabs (MinimalTabTemplate): pieces at the bottom of the unchanged button, sized by their atlases.
local function tab(b,hovered)
    local selected=b.selected==true
    b.tabSelected=selected
    hide(b.underline); b.underline:SetShown(selected)
    local kind=selected and "Options_Tab_Active_" or "Options_Tab_"
    local left,middle,right=art(b,"tabLeft","BACKGROUND",1),art(b,"tabMiddle","BACKGROUND",1),art(b,"tabRight","BACKGROUND",1)
    for _,piece in ipairs({left,middle,right}) do piece:Show() end
    left:SetAtlas(kind.."Left",true); middle:SetAtlas(kind.."Middle",true); right:SetAtlas(kind.."Right",true)
    left:ClearAllPoints(); left:SetPoint("BOTTOMLEFT",b,"BOTTOMLEFT")
    right:ClearAllPoints(); right:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT")
    middle:ClearAllPoints(); middle:SetPoint("TOPLEFT",left,"TOPRIGHT"); middle:SetPoint("TOPRIGHT",right,"TOPLEFT")
    local _,size=b.label:GetFont()
    if size~=12 then P.FontSize(b.label,12) end
    -- P.TextTab anchors the label at the centre after the first paint.
    b.label:ClearAllPoints(); b.label:SetPoint("BOTTOM",b,"BOTTOM",0,selected and 6 or 5)
    b.label:SetTextColor(unpack((selected or hovered) and C.text or heading))
end

function painters.button(b)
    local enabled=b:IsEnabled()
    local hovered=enabled and b.hovered
    local pressed=hovered and b.pressed
    hideArt(b)
    for _,key in ipairs(originals) do hide(b[key]) end
    hideAll(b.flatEdge); hideAll(b.edges)
    if b.underline then tab(b,hovered); return end
    if b.skinClose then close(b,hovered,pressed); return end
    if b.rounded=="primary" then
        red(b,enabled,hovered,pressed)
    elseif b.rounded and b.iconOnly or b.edges then
        -- The art has a soft empty border: unsliced and 5 px past the button, or only that border would show.
        local square=plate(b,"plate",pressed and "common-button-square-gray-down" or "common-button-square-gray-up")
        square:ClearAllPoints()
        square:SetPoint("TOPLEFT",b,"TOPLEFT",-5,5); square:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",5,-5)
        square:SetAlpha(enabled and 1 or .5)
    elseif b.rounded or b.skin then
        local state=not enabled and "disabled" or pressed and "pressed" or hovered and "hover" or "normal"
        plate(b,"plate","common-button-tertiary-"..state,{14,11,14,11})
    elseif b.viewSwitch then
        if b.chosen then plate(b,"plate","Legacy-Challenge-Left-Sub-Tab-selected",{14,10,14,10}) end
        return
    elseif b.iconOnly then
        -- The star of a list row shows no box; its row is the only one that names it.
        local row=b:GetParent()
        if row and row.favoriteButton==b then return end
        local wash=art(b,"wash","BACKGROUND",1)
        wash:SetAllPoints(b); wash:SetColorTexture(1,.82,0,hovered and .12 or 0); wash:Show()
        return
    elseif b.band and b.band:IsShown() then
        -- A group header row: its section band draws instead.
        return
    else
        local chosen=enabled and b.selected
        plate(b,"plate",chosen and "Legacy-Challenge-Left-Sub-Tab-selected" or "Legacy-Challenge-Left-Sub-Tab",{14,10,14,10},b.background)
        if hovered and not chosen then
            local glow=plate(b,"over","Legacy-Challenge-Left-Sub-Tab-selected",{14,10,14,10},b.background)
            glow:SetBlendMode("ADD"); glow:SetAlpha(.35)
        end
        return
    end
    ink(b,enabled)
end

function painters.viewSwitch(switch,base,ring)
    for _,b in pairs(switch.buttons) do b.viewSwitch=true end
    hide(base); hide(ring)
    local track=ownTexture(switch,"BACKGROUND",1)
    -- The art has an empty border: its frame must land on the switch's edges, not on the text.
    track:SetPoint("TOPLEFT",switch,"TOPLEFT",-8,7); track:SetPoint("BOTTOMRIGHT",switch,"BOTTOMRIGHT",8,-7)
    setAtlas(track,"common-dropdown-bg",{12,12,12,12})
end
function painters.viewSwitchPaint(switch,view)
    for key,b in pairs(switch.buttons) do
        b.chosen=key==view
        b.label:SetTextColor(unpack(b.chosen and C.text or heading))
        P.UpdateButton(b)
    end
end

function painters.window(w,parts)
    local front=ownFrame(w,6)
    front:EnableMouse(false)
    NineSliceUtil.ApplyLayoutByName(front,frameLayout)
    parts.badge:SetParent(front); parts.badge:ClearAllPoints(); parts.badge:SetSize(60,60); parts.badge:SetPoint("CENTER",w,"TOPLEFT",25,-23)
    -- The client's title strip is a 128 px tile: one plain piece over it, so a wide window shows no repeats.
    local bar=ownFrame(front,1)
    bar:EnableMouse(false)
    local strip=ownTexture(bar,"BACKGROUND"); plain(strip,"21130B",1)
    strip:SetPoint("TOPLEFT",w,"TOPLEFT",56,-3); strip:SetPoint("BOTTOMRIGHT",w,"TOPRIGHT",-5,-18)
    local title=own(P.Label(bar,"WhoWho","body",heading))
    title:SetPoint("CENTER",w,"TOP",0,-12)
    parts.brand:Hide()
    local button=parts.closeButton
    button.skinClose=true
    button:SetFrameLevel(w:GetFrameLevel()+8)
    button:SetSize(24,24); button:ClearAllPoints(); button:SetPoint("TOPRIGHT",w,"TOPRIGHT",1,0)
    hide(button.icon)
    P.UpdateButton(button)
    hide(parts.headerRule)
    plain(parts.footerRule,"5E4D37",1)
end
