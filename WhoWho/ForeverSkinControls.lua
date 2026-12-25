-- WoW Forever look, second part: fields, checks and radios, setting rows, sliders, scroll bars and dialogs, in the client's art.
-- The painters join ForeverSkin's; every piece we draw carries skinOwn and our own textures stay hidden, not removed.
local P=WhowhoPreview
local C=P.colors
local K=P.ForeverSkin.kit
local painters,sizes,ownTexture,hide,plain,setAtlas=K.painters,K.sizes,K.ownTexture,K.hide,K.plain,K.setAtlas
local undo,show=K.undo,K.show

local fieldArt={"common-search-border-left","common-search-border-middle","common-search-border-right"}
local grooveArt={"Minimal_SliderBar_Left","_Minimal_SliderBar_Middle","Minimal_SliderBar_Right"}
local trackArt={"minimal-scrollbar-track-top","!minimal-scrollbar-track-middle","minimal-scrollbar-track-bottom"}
local thumbArt={"minimal-scrollbar-small-thumb-top","minimal-scrollbar-small-thumb-middle","minimal-scrollbar-small-thumb-bottom"}
local knob="Minimal_SliderBar_Button"
-- The art is centred on the 17 or 18 px box; the mark has the same rectangle.
local checkArt={box="checkbox-minimal",mark="checkmark-minimal",off="checkmark-minimal-disabled",width=21,height=20}
local radioArt={box="common-radiobutton-circle",mark="common-radiobutton-dot",width=20,height=20}
local rowPlate,rowGlow,rowMargins=K.rowPlate,K.rowGlow,K.rowMargins
local cardArt,cardMargins="Legacy-Challenge-Cards-Disable",{12,12,12,12}
-- The trial asks for every one of them.
for _,list in ipairs({fieldArt,grooveArt,trackArt,thumbArt,{knob,checkArt.box,checkArt.mark,checkArt.off,radioArt.box,radioArt.mark}}) do
    for _,name in ipairs(list) do P.ForeverSkin.atlases[#P.ForeverSkin.atlases+1]=name end
end

local gold=K.heading

-- Three pieces along one axis: the ends at their art's size, the middle between them.
local function strip(frame,names,layer,sub,vertical)
    local pieces={}
    for i,name in ipairs(names) do pieces[i]=ownTexture(frame,layer,sub); pieces[i]:SetAtlas(name) end
    local first,last=vertical and "TOP" or "LEFT",vertical and "BOTTOM" or "RIGHT"
    pieces[1]:SetPoint(first,frame,first); pieces[1]:SetSize(unpack(sizes[names[1]]))
    pieces[3]:SetPoint(last,frame,last); pieces[3]:SetSize(unpack(sizes[names[3]]))
    pieces[2]:SetPoint(first,pieces[1],last); pieces[2]:SetPoint(last,pieces[3],first)
    if vertical then pieces[2]:SetWidth(sizes[names[2]][1]) else pieces[2]:SetHeight(sizes[names[2]][2]) end
    return pieces
end

-- Text fields: the search border as nine hand-cropped pieces over the field's rectangle, a second copy as gold light while it has
-- the focus. Never sliced: a slice with 0 side margins stretches the top and bottom border with the width (seen in the game).
-- The client draws this art at half size: sides 8 wide, top and bottom 6 high (12 art px of 40), the rest stretched. The pieces
-- are regions of the frame that owns the field's texture, on its layer, so the text above them stays readable.
local fieldEdge,fieldScale=12,.5
local function fieldPieces(owner)
    local side={sizes[fieldArt[1]][1]*fieldScale,0,sizes[fieldArt[3]][1]*fieldScale}
    local edge=fieldEdge*fieldScale
    -- Per column: its left and right sides as (anchor, offset); per row: its top and bottom.
    local across={{"LEFT",0,"LEFT",side[1]},{"LEFT",side[1],"RIGHT",-side[3]},{"RIGHT",-side[3],"RIGHT",0}}
    local down={{"TOP",0,"TOP",-edge},{"TOP",-edge,"BOTTOM",edge},{"BOTTOM",edge,"BOTTOM",0}}
    local base,light={},{}
    for column,name in ipairs(fieldArt) do
        local cut=fieldEdge/sizes[name][2]
        local crops={{0,cut},{cut,1-cut},{1-cut,1}}
        for row=1,3 do
            local x,y=across[column],down[row]
            local function piece(sub)
                local texture=ownTexture(owner,"BACKGROUND",sub)
                texture:SetAtlas(name); texture:SetTexCoord(0,1,crops[row][1],crops[row][2])
                return texture
            end
            local one=piece(1)
            one:SetPoint("TOPLEFT",owner,y[1]..x[1],x[2],y[2]); one:SetPoint("BOTTOMRIGHT",owner,y[3]..x[3],x[4],y[4])
            local glow=piece(2)
            glow:SetAllPoints(one); glow:SetBlendMode("ADD"); glow:SetVertexColor(unpack(gold))
            base[#base+1],light[#light+1]=one,glow
        end
    end
    return {base=base,light=light}
end
function painters.field(box,focused)
    local skin=box.fieldSkin
    hide(skin)
    -- The multiline field's texture belongs to its parent, so do the pieces.
    local pieces=box.skinField or fieldPieces(skin:GetParent())
    box.skinField=pieces
    local enabled=box:IsEnabled()
    for i=1,#pieces.base do
        pieces.base[i]:SetAlpha(enabled and 1 or .5)
        pieces.light[i]:SetShown(enabled and focused==true)
    end
end
function undo.field(box)
    show(box.fieldSkin)
    -- Pieces of an earlier good run would keep its focus light; a good run brings them back.
    local pieces=box.skinField
    if pieces then for i,piece in ipairs(pieces.base) do piece:SetAlpha(0); pieces.light[i]:Hide() end end
end

-- Checks and radios: the box keeps its frame, the art is drawn centred on it; no plate and no glow behind the text.
function painters.choice(button,radio)
    local art=radio and radioArt or checkArt
    local box=button.box
    K.hideArt(button)
    button.skinChoice=true
    hide(box.fill); hide(box.edge); hide(button.mark)
    local pieces={face=ownTexture(box,"ARTWORK",1),light=ownTexture(box,"ARTWORK",2),mark=ownTexture(box,"ARTWORK",3),art=art}
    button.skinPieces=pieces
    for _,key in ipairs({"face","light","mark"}) do
        pieces[key]:SetSize(art.width,art.height); pieces[key]:SetPoint("CENTER",box,"CENTER")
    end
    pieces.face:SetAtlas(art.box)
    pieces.light:SetAtlas(art.box); pieces.light:SetBlendMode("ADD"); pieces.light:SetAlpha(.35)
end
function undo.choice(button)
    show(button.box.fill); show(button.box.edge); show(button.mark)
    local pieces=button.skinPieces
    if pieces then pieces.face:Hide(); pieces.light:Hide(); pieces.mark:Hide(); button.skinPieces=nil end
end
undo.choicePaint=undo.choice
-- Also a setting row's hover: its scripts call this with hovered set, after the row's own plate was made.
function painters.choicePaint(button)
    local pieces=button.skinPieces
    if not pieces then return false end
    local enabled=button:IsEnabled()
    local lit=enabled and button.hovered==true
    button.label:SetTextColor(unpack(enabled and C.text or C.disabled))
    pieces.light:SetShown(lit)
    pieces.mark:SetAtlas(not enabled and pieces.art.off or pieces.art.mark)
    pieces.mark:SetDesaturated(not enabled)
    pieces.mark:SetShown(button.selected==true)
    button.box:SetAlpha(enabled and 1 or .6)
    if button.skinRowGlow then button.skinRowGlow:SetShown(lit) end
end

-- A choice of the filter menu: no plate and no box, the game's radio ring before the text, its dot on the chosen one, the ring
-- lit on hover. Our check mark stays invisible: alpha 0, since the menu's refresh calls SetShown on it after every paint.
function painters.filterChoice(button)
    K.hideArt(button)
    hide(button.indicator)
    local pieces={ring=ownTexture(button,"ARTWORK",1),light=ownTexture(button,"ARTWORK",2),dot=ownTexture(button,"ARTWORK",3)}
    for _,piece in pairs(pieces) do piece:SetSize(16,16); piece:SetPoint("LEFT",button,"LEFT",3,0) end
    pieces.ring:SetAtlas(radioArt.box)
    pieces.light:SetAtlas(radioArt.box); pieces.light:SetBlendMode("ADD"); pieces.light:SetAlpha(.35)
    pieces.dot:SetAtlas(radioArt.mark)
    button.skinFilter=pieces
    -- The text starts at 24 and ends 2 before the edge; the menu's widths (text + 34) leave 10 after it.
    button.label:ClearAllPoints()
    button.label:SetPoint("LEFT",button,"LEFT",24,0); button.label:SetPoint("RIGHT",button,"RIGHT",-2,0)
    button.label:SetJustifyH("LEFT")
    P.UpdateButton(button)
end

-- A setting row is a list row's plate; the glow is shown by choicePaint.
function painters.settingRow(control,edge,surface)
    hide(edge); hide(surface)
    local plate=ownTexture(control,"BACKGROUND",1)
    plate:SetAllPoints(control); setAtlas(plate,rowPlate,rowMargins)
    local glow=ownTexture(control,"BACKGROUND",2)
    glow:SetAllPoints(control); setAtlas(glow,rowGlow,rowMargins)
    glow:SetBlendMode("ADD"); glow:SetAlpha(.35); glow:Hide()
    control.skinRowGlow=glow
end
function undo.settingRow(_,edge,surface) show(edge); show(surface) end

-- Sliders: the groove from three pieces at its own height, no filled part, the game's bronze diamond untinted.
function painters.slider(control,track,enabled)
    hide(track); hide(control.fill)
    local pieces=strip(control,grooveArt,"BACKGROUND",1)
    local thumb=control:GetThumbTexture()
    -- Dressed: the palette tinted the thumb gold, and must not again.
    thumb.dressed=true
    thumb:SetAtlas(knob); thumb:SetSize(unpack(sizes[knob])); thumb:SetVertexColor(1,1,1,1)
    pieces[#pieces+1]=thumb
    for _,piece in ipairs(pieces) do piece:SetAlpha(enabled and 1 or .5); piece:SetDesaturated(not enabled) end
end
function undo.slider(control,track) show(track); show(control.fill) end

-- Scroll bars: a groove and a thumb, each from three pieces, 8 px wide in the 12 px bar. The thumb's own size is set by
-- sizeThumb, the pieces follow it; the click areas stay as they were.
function painters.scrollBar(bar)
    hide(bar.rail); hide(bar.thumb.fill)
    strip(bar,trackArt,"BACKGROUND",1,true)
    bar.skinThumb=strip(bar.thumb,thumbArt,"ARTWORK",1,true)
end
function undo.scrollBar(bar) show(bar.rail); show(bar.thumb.fill) end
function painters.scrollThumb(bar)
    local shade=(bar.thumb.hovered or bar.dragging) and 1 or .75
    for _,piece in ipairs(bar.skinThumb) do piece:SetVertexColor(shade,shade,shade,1) end
end

-- Dialogs: an opaque ground 3 px inside the frame, the card over it and the list's brown stone over the card, 5 units inside it
-- (the card's bronze frame and dark line stay). The inner surface is made here and nowhere else.
local function innerSurface(frame)
    local card=ownTexture(frame,"BACKGROUND",2)
    card:SetPoint("TOPLEFT",frame,"TOPLEFT",3,-3); card:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-3,3)
    setAtlas(card,cardArt,cardMargins)
    local stone=ownTexture(frame,"BACKGROUND",3)
    K.brownStone(stone)
    stone:SetPoint("TOPLEFT",frame,"TOPLEFT",8,-8); stone:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-8,8)
    frame.skinStone=stone
    return card
end
function painters.dialog(frame)
    hide(frame.fill); hide(frame.rim)
    local ground=ownTexture(frame,"BACKGROUND",1)
    plain(ground,"0E0A08",1)
    ground:SetPoint("TOPLEFT",frame,"TOPLEFT",3,-3); ground:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-3,3)
    frame.skinSurface=innerSurface(frame)
end
