-- WoW Forever look: draws the shared widgets with the client's own art. Chosen once at load (Bootstrap);
-- without the art start() changes nothing and today's drawing stays. Everything the skin creates carries skinOwn.
local P=WhowhoPreview
local C=P.colors
local I=P.ThemeInternal
local Skin={}
P.ForeverSkin=Skin
local painters={}
-- Per part, run by P.Dress after that painter raised: gives back the textures it may have hidden.
local undo={}
local started

local heading,caption,danger=I.rgb("FFD100"),I.rgb("E8CFA5"),I.rgb("FF6B57")
-- Written into P.colors in place at start, so references held by widgets follow.
local palette={
    background="1C1A17",panel="120D0A",header="25201C",raised="201711",railTint="0E0A08",noteInset="0B0705",
    selected="33260C",friendSelected="3D2A0A",hover="241A10",pressed="0E0A07",selectedHover="4A360C",selectedPressed="2A1E08",
    importMark="412617", -- 20 % warning over panel, as Theme.lua derives it
    line="5E4D37",rowRule="33281D",selectedRule="FFD100",
    copper="FFD100",copperHover="FFE066",copperPressed="D9AE00",copperEdge="8A6A10",ink="1E1606",
    secondaryText="FFD100",controlBorder="7A6148",controlTrack="4A3E33",favorite="FFD100",warning="FF8A4C",
    text="FFFFFF",priest="FFFFFF",body="EFE6D6",muted="BCAA90",disabled="7F7262",
    selection="5A4711",teal="B08850",online="5FE04A",listedOffline="BCAA90",deleteGlyph="E06A52",reward="FFD100",
}

-- The plate of a list row, its selected art (also the glow of a hover) and the margins of both.
local rowPlate,rowGlow,rowMargins="Legacy-Challenge-Left-Sub-Tab","Legacy-Challenge-Left-Sub-Tab-selected",{14,10,14,10}
-- Every atlas the painters use: the trial asks for all of them.
local atlases={
    "UI-Frame-PortraitMetal-CornerTopLeft","RedButton-Exit","RedButton-exit-pressed","RedButton-Highlight",
    "128-RedButton-Left","_128-RedButton-Center","128-RedButton-Right","128-RedButton-Highlight",
    "common-button-tertiary-normal","common-button-tertiary-hover","common-button-tertiary-pressed","common-button-tertiary-disabled",
    "common-button-square-gray-up","common-button-square-gray-down",rowPlate,rowGlow,
    "common-button-list-collapseExpand","common-dropdown-bg","Legacy-Tree-Frame-divider-Vertical",
    "Options_Tab_Left","Options_Tab_Middle","Options_Tab_Right","Options_Tab_Active_Left","Options_Tab_Active_Middle","Options_Tab_Active_Right",
    "Legacy-Challenge-Cards-tiled-vertical-Disable","Legacy-Challenge-Cards-tiled-top-Disable","Legacy-Challenge-Cards-tiled-bottom-Disable",
    "Legacy-Challenge-Cards-Ribbon-Blue","Legacy-Challenge-Cards-Ribbon-Blue-Disable","Legacy-Challenge-Cards","Legacy-Challenge-Cards-Disable",
    "Legacy-Progressbar-BG","Legacy-Progressbar-Fill","Legacy-Progressbar-Frame",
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
    -- The three banners are made with this template; a client without it would throw at their build.
    local probe=own(CreateFrame("Frame",nil,nil,"BackdropTemplate"))
    if type(probe.SetBackdrop)~="function" then return false end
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
    -- Two more units between the achievement cards.
    D.rowGap=2
    -- One more unit above and below the text of a Settings cell.
    D.cellPad=1
    -- Two-line cells: the lines stand centred in the full plate (roster rows 56 high; group rows with a "joined in" line 50).
    D.rowNameTop,D.rowNoteTop,D.joinedNameTop,D.joinedLateTop=8,29,5,27
    P.skin,P.skinUndo=painters,undo
    started=true
    return true
end

-- Hidden, not Hide()d: existing code calls SetShown on some of these. dressed keeps palette setters off them.
local function hide(texture)
    if not texture then return end
    texture.dressed=true; texture:SetAlpha(0)
end
local function show(texture)
    if not (texture and texture.dressed) then return end
    texture.dressed=nil; texture:SetAlpha(1)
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

-- The window's stone, tiled both ways.
local rock="Interface\\FrameGeneral\\UI-Background-Rock"
local function tileStone(texture)
    texture:SetTexture(rock,"REPEAT","REPEAT")
    texture:SetHorizTile(true); texture:SetVertTile(true)
end
-- The list's stone in brown: laid over a card's grain by the detail panes and the dialogs.
local function brownStone(texture)
    tileStone(texture); texture:SetVertexColor(.92,.70,.55)
end

function painters.font(label,size)
    I.clientFont(label,size)
    label:SetShadowColor(0,0,0,1); label:SetShadowOffset(1,-1)
end

local headings={brand=true,page=true,record=true,section=true}
function painters.label(label,role,color)
    if headings[role] and color==C.text then label:SetTextColor(unpack(heading))
    elseif role=="column" and color==C.muted then label:SetTextColor(unpack(caption)) end
end

function painters.material(texture,frame,name)
    if name=="Rail" then plain(texture,"0E0A08",.8)
    elseif name=="Paper" then plain(texture,"1C140F",.92)
    elseif name=="Sheet" then
        -- Only the filter menu has one; the game's menu art: its frame lies 7 px past the sides and 4 past the top, 7 below (measured).
        hide(texture)
        frame.skinSheet=true
        -- The art is a little transparent: an opaque ground 2 px inside keeps what lies behind the menu from showing.
        local ground=ownTexture(frame,"BACKGROUND",0)
        plain(ground,"100B08",1)
        ground:SetPoint("TOPLEFT",frame,"TOPLEFT",2,-2); ground:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-2,2)
        local menu=ownTexture(frame,"BACKGROUND",1)
        menu:SetPoint("TOPLEFT",frame,"TOPLEFT",-7,4); menu:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",7,-7)
        setAtlas(menu,"common-dropdown-bg",{12,12,12,12})
    else return false end
end

function painters.fieldFont(box) I.fieldFont(box) end

-- The menu's own inset is hidden: dressed, so the later SetPaletteFill leaves it alone.
function painters.noteInset(edge,fill,parent)
    if not parent.skinSheet then return false end
    hide(edge); hide(fill)
end

function painters.paint(texture,color)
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
    -- Fuller cell: 1 unit from the row's top and bottom (4 by default); roster rows set their own after this.
    row.background:ClearAllPoints()
    row.background:SetPoint("TOPLEFT",6,-1); row.background:SetPoint("BOTTOMRIGHT",-6,1)
end
function painters.rosterRow(row)
    row.background:ClearAllPoints()
    row.background:SetPoint("TOPLEFT"); row.background:SetPoint("BOTTOMRIGHT")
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
    card.top:ClearAllPoints(); card.top:SetPoint("TOPLEFT",panel,"TOPLEFT",l,-t); card.top:SetPoint("TOPRIGHT",panel,"TOPRIGHT",-r,-t); card.top:SetHeight(top)
    card.bottom:ClearAllPoints(); card.bottom:SetPoint("BOTTOMLEFT",panel,"BOTTOMLEFT",l,b); card.bottom:SetPoint("BOTTOMRIGHT",panel,"BOTTOMRIGHT",-r,b); card.bottom:SetHeight(bottom)
    -- The list's stone in brown over the card's grain, inside its bronze frame and its dark line.
    card.stone:ClearAllPoints(); card.stone:SetPoint("TOPLEFT",panel,"TOPLEFT",l+5,-(t+5)); card.stone:SetPoint("BOTTOMRIGHT",panel,"BOTTOMRIGHT",-(r+5),b+5)
    -- One stretched copy: repeated, the art shows a line every 62 px.
    card.vertical:ClearAllPoints(); card.vertical:SetPoint("TOPLEFT",panel,"TOPLEFT",l,-(t+10)); card.vertical:SetPoint("BOTTOMRIGHT",panel,"BOTTOMRIGHT",-r,b+10)
end
function painters.detailPane(panel,fill)
    plain(fill,"0E0A08",1)
    local card={vertical=ownTexture(panel,"BACKGROUND",1),top=ownTexture(panel,"BACKGROUND",2),bottom=ownTexture(panel,"BACKGROUND",2),stone=ownTexture(panel,"BACKGROUND",3)}
    brownStone(card.stone)
    card.vertical:SetAtlas("Legacy-Challenge-Cards-tiled-vertical-Disable")
    card.top:SetAtlas("Legacy-Challenge-Cards-tiled-top-Disable")
    card.bottom:SetAtlas("Legacy-Challenge-Cards-tiled-bottom-Disable")
    panel.skinCard=card
    layoutCard(panel,false)
end

-- The ribbon fades out on its right: its left half over the left half of the band, the same half mirrored over the right.
-- SetAtlas resets the coordinates, so they follow every change of art.
local function ribbonArt(halves,name)
    for _,half in pairs(halves) do half:SetAtlas(name) end
    -- The art has about 1.5 empty px on every side: 2 art px cut, so the band reaches its frame.
    local u,v=2/sizes[name][1],2/sizes[name][2]
    halves.left:SetTexCoord(u,.5,v,1-v); halves.right:SetTexCoord(.5,u,v,1-v)
end
local function ribbon(parent,layer,sub)
    local halves={left=ownTexture(parent,layer,sub),right=ownTexture(parent,layer,sub)}
    ribbonArt(halves,ribbonName)
    return halves
end
-- inset: how far the frame's sides lie outside the band; y: the band's top under the frame's top.
local function placeRibbon(halves,frame,inset,y,height)
    halves.left:ClearAllPoints()
    halves.left:SetPoint("TOPLEFT",frame,"TOPLEFT",inset,-y); halves.left:SetPoint("TOPRIGHT",frame,"TOP",0,-y); halves.left:SetHeight(height)
    halves.right:ClearAllPoints()
    halves.right:SetPoint("TOPLEFT",frame,"TOP",0,-y); halves.right:SetPoint("TOPRIGHT",frame,"TOPRIGHT",-inset,-y); halves.right:SetHeight(height)
end
-- A band behind text in a scroll view moves with it and is cut at the card's inner edge: its halves hang on a frame inside a
-- clipping frame (the client clips child frames, not the clipping frame's own textures).
local function syncHead(head)
    local panel,view=head.panel,head.view
    local l,t,r,b=unpack(head.docked and cardInset or noInset)
    if head.clip then head.clip:SetShown(view~=nil) end
    for _,half in pairs(head.fixed) do half:SetShown(view==nil) end
    if view then
        head.clip:ClearAllPoints()
        head.clip:SetPoint("TOPLEFT",panel,"TOPLEFT",l+3,-(t+3)); head.clip:SetPoint("BOTTOMRIGHT",panel,"BOTTOMRIGHT",-(r+3),b+3)
        placeRibbon(head.moving,head.inner,0,head.y-(t+3)-view:GetVerticalScroll(),head.height)
    else
        placeRibbon(head.fixed,panel,l+3,head.y,head.height)
    end
end
-- owner: the pane or the part of it that holds the text; top, lineHeight, height: its first line and all its lines (pane
-- coordinates, unscrolled); view: the scroll frame the text is in.
function painters.detailHead(owner,top,lineHeight,height,docked,view)
    local panel=owner.skinCard and owner or owner:GetParent()
    layoutCard(panel,docked)
    local head=owner.skinHead
    if not head then
        head={panel=panel,fixed=ribbon(owner,"BACKGROUND",4)}
        owner.skinHead=head
    end
    local zone=P.LayoutMetrics.headBand
    head.y,head.height,head.docked,head.view=top+lineHeight/2-zone/2,zone+math.max(0,height-lineHeight),docked,view
    if view and not head.clip then
        local clip=own(CreateFrame("Frame",nil,panel))
        clip:SetClipsChildren(true)
        -- Below the text, above the pane's own art: the view's level less one, for the clip and for the frame in it (a new
        -- child would take the view's own level).
        local level=math.max(0,view:GetFrameLevel()-1)
        clip:SetFrameLevel(level)
        local inner=own(CreateFrame("Frame",nil,clip))
        inner:SetAllPoints(clip); inner:SetFrameLevel(level)
        -- BORDER: that level is the pane's, so the ribbon is ordered against the card pieces (BACKGROUND) by layer.
        head.clip,head.inner,head.moving=clip,inner,ribbon(inner,"BORDER")
        view:HookScript("OnVerticalScroll",function() syncHead(head) end)
    end
    syncHead(head)
end

-- Achievement rows. The bar's fill is the art's green desaturated and tinted gold.
local barTint={1,.78,.2}
local barWidth=117
local textLit,textDim=I.rgb("FFFFFF"),I.rgb("A8997F")
-- Size and cut of the fill and of its light, kept in step.
local function fillBar(piece,fraction)
    piece:ClearAllPoints(); piece:SetPoint("TOPLEFT",piece.ground,"TOPLEFT",0,0)
    piece:SetSize(math.max(1,math.floor(barWidth*fraction)),12)
    piece:SetTexCoord(0,math.max(.01,fraction),0,1)
end
-- On the row frame, by draw layer: card, band, bar ground, fill, light, frame, then the text; the medal is a frame above all of them.
local function rowPieces(row)
    if row.skinRow then return row.skinRow end
    local p={card=ownTexture(row,"BACKGROUND",1)}
    if row.entry then
        p.band=ribbon(row,"BACKGROUND",2)
        p.ground,p.bar,p.light,p.frame=ownTexture(row,"BORDER",1),ownTexture(row,"BORDER",2),ownTexture(row,"BORDER",3),ownTexture(row,"BORDER",4)
        p.bar.ground,p.light.ground=p.ground,p.ground
        hide(row.track); hide(row.fill)
    end
    hide(row.rule)
    row.skinRow=p
    return p
end
-- Art and ink follow the state: earned and in progress are lit, the others grey.
function painters.achievementPaint(row,earned,progress)
    local p=rowPieces(row)
    p.progress=progress
    -- 12 px corners of the frame stay whole when 484x120 is stretched to a row.
    setAtlas(p.card,earned and "Legacy-Challenge-Cards" or "Legacy-Challenge-Cards-Disable",{12,12,12,12})
    ribbonArt(p.band,earned and ribbonName or "Legacy-Challenge-Cards-Ribbon-Blue-Disable")
    local ink=(earned or progress) and textLit or textDim
    -- The status keeps the colours paintRow gave it: gold when earned, muted otherwise.
    for _,text in ipairs({row.title,row.line}) do text:SetTextColor(unpack(ink)) end
    p.ground:SetAtlas("Legacy-Progressbar-BG"); p.bar:SetAtlas("Legacy-Progressbar-Fill"); p.frame:SetAtlas("Legacy-Progressbar-Frame")
    p.light:SetAtlas("Legacy-Progressbar-Fill"); p.light:SetBlendMode("ADD")
    for _,piece in ipairs({p.bar,p.light}) do piece:SetDesaturated(true); piece:SetVertexColor(unpack(barTint)) end
    for _,piece in ipairs({p.ground,p.bar,p.frame}) do piece:SetShown(progress==true) end
    -- A desaturated green is dark and a tint only darkens it: the same fill added once more brings the gold up.
    p.light:SetShown(progress==true)
end
-- Places the pieces and the text of a row of this width: title and status in the band, the rule line beside the bar.
function painters.achievementRow(row,width)
    local p=rowPieces(row)
    p.card:ClearAllPoints(); p.card:SetPoint("TOPLEFT",row,"TOPLEFT",0,-1); p.card:SetPoint("BOTTOMRIGHT",row,"BOTTOMRIGHT",0,1)
    if not row.entry then
        -- A placeholder: the grey card, no band.
        setAtlas(p.card,"Legacy-Challenge-Cards-Disable",{12,12,12,12})
        row.line:SetTextColor(unpack(textDim))
        if row.title then row.title:SetTextColor(unpack(textDim)) end
        return
    end
    placeRibbon(p.band,row,3,4,30)
    row.title:ClearAllPoints(); row.title:SetPoint("TOPLEFT",row,"TOPLEFT",row.textLeft,-8)
    row.status:ClearAllPoints(); row.status:SetPoint("TOPRIGHT",-14,-11)
    -- The bar's frame lies 8 px outside the bar: the text ends 8 px before it.
    local right=width-14-(p.progress and barWidth+16 or 0)
    row.line:SetWidth(math.max(1,right-row.textLeft))
    row.line:SetHeight(0)
    local height=math.min(row.maxLine,math.ceil(row.line:GetStringHeight()))
    row.line:SetHeight(height)
    row.line:ClearAllPoints(); row.line:SetPoint("TOPLEFT",row,"TOPLEFT",row.textLeft,-math.floor(55-height/2))
    if not p.progress then return end
    p.ground:ClearAllPoints(); p.ground:SetPoint("TOPRIGHT",row,"TOPRIGHT",-14,-49); p.ground:SetSize(barWidth,12)
    local fraction=row.fraction or 0
    fillBar(p.bar,fraction); fillBar(p.light,fraction)
    p.frame:ClearAllPoints(); p.frame:SetPoint("TOPLEFT",p.ground,"TOPLEFT",-8,7); p.frame:SetPoint("BOTTOMRIGHT",p.ground,"BOTTOMRIGHT",8,-10)
end

-- Leaderboard rows: the list plate of the other pages, the gold one on your own line.
function painters.leaderRow(row,mine)
    hide(row.fill); hide(row.edge); hide(row.rule)
    local plate=row.skinPlate or ownTexture(row,"BACKGROUND",1)
    row.skinPlate=plate
    plate:SetAllPoints(row)
    setAtlas(plate,mine and rowGlow or rowPlate,rowMargins)
    plate:Show()
end
function undo.leaderRow(row)
    show(row.fill); show(row.edge); show(row.rule)
    if row.skinPlate then row.skinPlate:Hide() end
end

-- A folding band lights under the pointer: its own fill is hidden here, so one glow of ours shows while lit.
function painters.bandHover(band,lit)
    local glow=band.skinGlow
    if not glow then
        glow=ownTexture(band,"BACKGROUND",2)
        glow:SetAllPoints(band)
        setAtlas(glow,"common-button-list-collapseExpand",{12,10,12,10})
        glow:SetBlendMode("ADD"); glow:SetAlpha(.35)
        band.skinGlow=glow
    end
    glow:SetShown(lit)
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

function painters.nav(button)
    button.label:SetTextColor(unpack(button.selected and C.text or heading))
end

-- The size only changes when it is not already that size: the client rebuilds the font on every call.
local function fontSize(label,size)
    local _,now=label:GetFont()
    if now~=size then P.FontSize(label,size) end
end

-- Buttons. Each call looks at the fields again: the first one comes before the icon, the skin and the rounding exist.
-- "mark": a roster row's square import highlight; our rounded fill replaces it.
local originals={"skin","pressEdge","flatFill","fill","background","mark"}
local function art(b,key,layer,sub)
    b.skinArt=b.skinArt or {}
    if not b.skinArt[key] then b.skinArt[key]=ownTexture(b,layer,sub) end
    return b.skinArt[key]
end
local function hideArt(b)
    for _,texture in pairs(b.skinArt or {}) do texture:Hide() end
end
-- A bordered icon button has a cream icon, as the detail pane sets it; Delete and Clear list are red; the others take the gold.
local function ink(b,enabled)
    local color=enabled and (b.destructive and danger or b.edges and C.body or heading) or C.disabled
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
    fontSize(b.label,12)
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
    -- A choice of the filter menu: the ring lights on hover, the dot shows on the chosen one.
    if b.skinFilter then
        b.skinFilter.light:SetShown(hovered==true); b.skinFilter.dot:SetShown(b.selected==true)
        return
    end
    -- A check or radio row (ForeverSkinControls) shows no plate and no glow behind its text.
    if b.skinChoice then return end
    if b.underline then tab(b,hovered); return end
    if b.skinClose then close(b,hovered,pressed); return end
    -- A destructive button takes the dark plate below, or it would look like Save.
    if b.rounded=="primary" and not b.destructive then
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
        if b.chosen then
            -- The art has an empty edge of 3: the plate reaches 3 past the button and covers the divider beside it.
            local chosen=plate(b,"plate",rowGlow,rowMargins)
            chosen:ClearAllPoints(); chosen:SetPoint("TOPLEFT",b,"TOPLEFT",-3,3); chosen:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",3,-3)
        end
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
        plate(b,"plate",chosen and rowGlow or rowPlate,rowMargins,b.background)
        -- An import's row keeps its plate with a flat fill inside the frame; selected and hovered keep the gold art.
        if b.marked and not chosen and not hovered then
            local mark=art(b,"mark","BACKGROUND",2)
            mark:ClearAllPoints(); mark:SetPoint("TOPLEFT",b.background,"TOPLEFT",4,-4); mark:SetPoint("BOTTOMRIGHT",b.background,"BOTTOMRIGHT",-4,4)
            -- Rounded like the plate's line, which lies 4 in from the background.
            mark:SetTexture(P.media.."LedgerFlatFill.tga"); mark:SetTextureSliceMargins(5,5,5,5)
            mark:SetVertexColor(unpack(C.importMark)); mark:Show()
        end
        if hovered and not chosen then
            local glow=plate(b,"over",rowGlow,rowMargins,b.background)
            glow:SetBlendMode("ADD"); glow:SetAlpha(.35)
        end
        return
    end
    ink(b,enabled)
end

function undo.button(b)
    hideArt(b)
    -- A check or radio row: its textures are painters.choice's.
    if b.skinChoice then return end
    for _,key in ipairs(originals) do
        -- A group header row keeps its background out of sight (GroupPane).
        if not (key=="background" and b.band and b.band:IsShown()) then show(b[key]) end
    end
    for _,list in ipairs({b.flatEdge or {},b.edges or {}}) do
        for _,texture in ipairs(list) do show(texture) end
    end
    show(b.underline); show(b.icon)
end

-- A reason chip: a light edge round a dark beige fill, set off from the detail card; white text.
function painters.chip(frame,edge,inner)
    plain(edge,"A98C63",1); plain(inner,"4A3826",1)
    P.SetPaletteText(frame.text,C.text)
end

function painters.viewSwitch(switch,base,ring)
    for _,b in pairs(switch.buttons) do b.viewSwitch=true end
    hide(base); hide(ring)
    -- BORDER -1: over the page's header band (BORDER -2, same level), under the dividers (BORDER 0).
    local track=ownTexture(switch,"BORDER",-1)
    -- The art has an empty border: its frame must land on the switch's edges, not on the text.
    track:SetPoint("TOPLEFT",switch,"TOPLEFT",-7,4); track:SetPoint("BOTTOMRIGHT",switch,"BOTTOMRIGHT",7,-7)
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
    local case=parts.case
    case.dressed=true
    tileStone(case); case:ClearTextureSlice()
    case:ClearAllPoints()
    case:SetPoint("TOPLEFT",w,"TOPLEFT",2,-21); case:SetPoint("BOTTOMRIGHT",w,"BOTTOMRIGHT",-2,2)
    local shade=ownTexture(w,"BACKGROUND",1)
    shade:SetColorTexture(0,0,0,.45)
    shade:SetPoint("TOPLEFT",w,"TOPLEFT",2,-21); shade:SetPoint("BOTTOMRIGHT",w,"BOTTOMRIGHT",-2,2)
    hide(parts.rim)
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

-- What ForeverSkinControls and ForeverSkinBanners need from this file.
Skin.kit={rock=rock,brownStone=brownStone,painters=painters,undo=undo,show=show,sizes=sizes,own=own,ownTexture=ownTexture,hide=hide,plain=plain,setAtlas=setAtlas,hideArt=hideArt,
    heading=heading,caption=caption,fontSize=fontSize,rowPlate=rowPlate,rowGlow=rowGlow,rowMargins=rowMargins}
