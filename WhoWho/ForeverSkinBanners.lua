-- WoW Forever look, third part: the Blacklist alert and its samples, the achievement and update banner, the save reminder.
-- The painters join ForeverSkin's. The ground is the banner's own interior with new art, so the opacity code keeps working on it.
-- Art and text share one frame: ground, shade and well BACKGROUND, edge BORDER, icon ARTWORK, lettering OVERLAY.
-- The frame (edge file) and the well are our own art in Media; the ground is the window's rock.
local P=WhowhoPreview
local C=P.colors
local I=P.ThemeInternal
local Skin=P.ForeverSkin
local K=Skin.kit
local painters,ownTexture,hide=K.painters,K.ownTexture,K.hide

local gold,caption=I.rgb("FFD100"),I.rgb("E8CFA5")
local iconFrame="loottoast-itemborder-gold"
Skin.atlases[#Skin.atlases+1]=iconFrame
local ground=K.rock
-- A backdrop edge file, no ground. The ground starts at 4 px, under the frame (1 to 4.6 px): its square corner stays hidden behind the cut corner.
local edge={edgeFile=P.media.."ForeverToastEdge.tga",tileEdge=true,edgeSize=26}
local inset=4
-- Round pictures cropped square, inside the gold frame.
local crop={.2,.8,.2,.8}
local frameMargin=15

local function own(object) object.skinOwn=true; return object end

local function shadow(labels) for _,label in ipairs(labels) do label:SetShadowColor(0,0,0,1) end end

-- Retextures the banner's interior as the ground and drops the bronze rim; the host (the banner, or the alert's content) draws the edge.
local function groundAndEdge(host,interior,rim)
    -- Dressed first: the palette's tint (already applied) must not come back, and the opacity code still sets the alpha.
    interior.dressed=true
    interior:ClearTextureSlice()
    interior:SetTexture(ground,"REPEAT","REPEAT")
    interior:SetHorizTile(true); interior:SetVertTile(true)
    interior:SetDesaturated(false); interior:SetVertexColor(1,.84,.72,1)
    interior:ClearAllPoints()
    interior:SetPoint("TOPLEFT",host,"TOPLEFT",inset,-inset); interior:SetPoint("BOTTOMRIGHT",host,"BOTTOMRIGHT",-inset,inset)
    hide(rim)
    -- Black from clear at the top to .76 at the bottom, over the ground: the approved look darkens downwards.
    local shade=ownTexture(host,"BACKGROUND",1)
    shade.dressed=true
    shade:SetTexture(P.media.."ForeverToastShade.tga")
    shade:SetPoint("TOPLEFT",host,"TOPLEFT",inset,-inset); shade:SetPoint("BOTTOMRIGHT",host,"BOTTOMRIGHT",-inset,inset)
    -- Only a frame made with BackdropTemplate has it; without, the ground stays without an edge.
    if type(host.SetBackdrop)=="function" then pcall(host.SetBackdrop,host,edge) end
    return shade
end

-- The well behind title and text: one nine-slice picture, black at .62 with a 1 px line, moved by the opacity.
-- Under the frame (BORDER), above ground and shade.
local function well(host)
    local texture=ownTexture(host,"BACKGROUND",2)
    texture.dressed=true
    texture:SetTexture(P.media.."ForeverToastWell.tga")
    texture:SetTextureSliceMargins(8,8,8,8)
    return texture
end
-- left, top: from the host's top left; right: from its right. The bottom is 1 px up: the frame's opaque line (1 to 4.6 px) hides the well's own edge.
local function placeWell(texture,host,left,top,right)
    texture:ClearAllPoints()
    texture:SetPoint("TOPLEFT",host,"TOPLEFT",left,-top); texture:SetPoint("BOTTOMRIGHT",host,"BOTTOMRIGHT",-right,1)
end

-- The gold frame with its picture inside, on two sublevels of the artwork layer.
local function goldFrame(plate,picture,size)
    plate:SetAtlas(iconFrame)
    plate:SetSize(size,size)
    picture:SetDrawLayer("ARTWORK",1)
    picture:ClearAllPoints(); picture:SetPoint("CENTER",plate,"CENTER")
    picture:SetSize(size-frameMargin,size-frameMargin)
    picture:SetTexCoord(unpack(crop))
end

-- The size only changes when it is not already that size: the client rebuilds the font on every call.
local function fontSize(label,size)
    local _,now=label:GetFont()
    if now~=size then P.FontSize(label,size) end
end

-- ---- Blacklist alert and its samples ----

-- Built with the banner: the ground, well and caption exist from the first paint and follow sizeBanner.
function painters.alertBanner(frame)
    local content=frame.content
    frame.skinShade=groundAndEdge(content,frame.interior,frame.rim)
    frame.skinWell=well(content)
    frame.skinCaption=own(P.Label(content,P.L("Blacklisted player"),"column",gold))
    frame.skinCaption:SetWordWrap(false)
    frame.labels[#frame.labels+1]=frame.skinCaption
    for _,label in ipairs(frame.labels) do label:SetJustifyH("LEFT") end
    -- A name with no class stays gold (paint asks again); the others keep the palette's body colours.
    frame.character:SetTextColor(unpack(gold)); frame.reasons:SetTextColor(unpack(C.body))
    if frame.more then frame.more:SetTextColor(unpack(caption)) end
    shadow(frame.labels)
end

function painters.alertName(frame)
    frame.character:SetTextColor(unpack(gold))
end

-- The opacity moves the ground (the caller), its shade and the well, never text, icons or edge; the lettering keeps its shadow at every value.
function painters.bannerOpacity(frame,alpha)
    if frame.skinWell then frame.skinWell:SetAlpha(alpha) end
    if frame.skinShade then frame.skinShade:SetAlpha(alpha) end
end

local function measure(label,width)
    label:SetWidth(width); label:SetHeight(0)
    local height=math.ceil(label:GetStringHeight())
    label:SetHeight(height)
    return height
end
-- Same contract as sizeBanner: sets frame.skinHeight to the on-screen height, or leaves it nil when owns() turned false on the way.
-- Below 215 layout units (a sample in a narrow pane) the small sizes of the approved look apply.
function painters.alertSize(frame,width,owns)
    frame.skinHeight=nil
    local layout=width*10/11
    local small=layout<215
    fontSize(frame.character,small and 15 or 18)
    fontSize(frame.reasons,small and 11 or 12)
    fontSize(frame.skinCaption,small and 11 or 12)
    if frame.more then fontSize(frame.more,small and 11 or 12) end
    -- Well 9 px from the left and right, text 8 px inside it on the left, 13 from the right.
    local textWidth=math.max(1,layout-9-8-13)
    local name,reasons=measure(frame.character,textWidth),measure(frame.reasons,textWidth)
    local inner=6+name+2+reasons+7
    if frame.groupProgress then
        local more=measure(frame.more,textWidth)
        inner=inner+frame.groupProgress*(3+more)
        -- Mid-growth only the part that has room shows: a pinned height clips the line, so it never leaves the well.
        frame.more:SetHeight(math.max(1,math.min(more,frame.groupProgress*(3+more)-3)))
    end
    local height=26+inner+9
    local shown=height*11/10
    -- A sample is moved between parents: above its siblings' art by level, as the client orders equal levels by layer across frames.
    local parent=frame:GetParent()
    if parent and frame:GetFrameLevel()<parent:GetFrameLevel()+5 then frame:SetFrameLevel(parent:GetFrameLevel()+5) end
    frame:SetSize(width,shown)
    if owns and not owns() then return end
    frame.content:SetSize(layout,height)
    if owns and not owns() then return end
    local content=frame.content
    frame.skinCaption:SetWidth(textWidth)
    frame.skinCaption:ClearAllPoints(); frame.skinCaption:SetPoint("TOPLEFT",content,"TOPLEFT",17,-9)
    placeWell(frame.skinWell,content,9,26,9)
    frame.character:ClearAllPoints(); frame.character:SetPoint("TOPLEFT",frame.skinWell,"TOPLEFT",8,-6)
    frame.reasons:ClearAllPoints(); frame.reasons:SetPoint("TOPLEFT",frame.character,"BOTTOMLEFT",0,-2)
    if frame.more then frame.more:ClearAllPoints(); frame.more:SetPoint("TOPLEFT",frame.reasons,"BOTTOMLEFT",0,-3) end
    frame.skinHeight=shown
end

-- ---- Achievement, update and save banners: today's size and text places, new dress ----

-- One frame for one achievement, several, the update and the save reminder: every call sets every piece it uses.
function painters.toastArrange(f,summary)
    f.skinIcon:SetShown(not summary)
    f.title:ClearAllPoints()
    if summary then
        f.title:SetPoint("TOPLEFT",f,"TOPLEFT",146,-21); f.title:SetWidth(228)
        f.hint:SetWidth(228)
        placeWell(f.skinWell,f,136,11,10)
    elseif f.caption then
        f.caption:ClearAllPoints(); f.caption:SetPoint("TOPLEFT",f,"TOPLEFT",95,-10)
        f.title:SetPoint("TOPLEFT",f,"TOPLEFT",100,-30)
        f.title:SetWidth(278); f.rule:SetWidth(278)
        placeWell(f.skinWell,f,91,28,10)
    else
        f.title:SetPoint("TOPLEFT",f,"TOPLEFT",100,-16)
        placeWell(f.skinWell,f,91,11,10)
    end
end

function painters.toast(f)
    f.skinShade=groundAndEdge(f,f.interior,f.rim)
    f.skinShade:SetAlpha(.9)  -- the ground's fixed opacity
    f.skinWell=well(f)
    f.skinIcon=ownTexture(f,"ARTWORK",0)
    f.skinIcon:SetPoint("LEFT",f,"LEFT",11,0)
    goldFrame(f.skinIcon,f.medallion,72)
    f.title:SetTextColor(unpack(gold)); f.rule:SetTextColor(unpack(C.body))
    if f.hint then f.hint:SetTextColor(unpack(C.body)) end
    if f.caption then f.caption:SetTextColor(unpack(gold)) end
    shadow(f.labels)
    for i,medal in ipairs(f.medals or {}) do
        medal:SetSize(43,43); medal:SetTexCoord(unpack(crop))
        local disc=f.discs[i]
        disc.dressed=true
        disc:SetAtlas(iconFrame)
        disc:SetDesaturated(false); disc:SetVertexColor(1,1,1,1)
        disc:SetSize(58,58)
    end
    -- The save reminder: the window's red close button in the corner, above the well and clear of the lettering.
    local close=f.close
    if close then
        close.skinClose=true
        hide(close.icon)
        close:SetFrameLevel(f:GetFrameLevel()+3)
        close:SetSize(24,24); close:ClearAllPoints(); close:SetPoint("TOPRIGHT",f,"TOPRIGHT",-10,-9)
        P.UpdateButton(close)
    end
    painters.toastArrange(f,false)
end

-- The summary's icons, overlapping; the first one in front.
function painters.toastMedals(f,n)
    for i=1,n do
        f.medals[i]:ClearAllPoints()
        f.medals[i]:SetPoint("CENTER",f,"LEFT",72+(i-(n+1)/2)*27,0)
    end
end

-- The effects' rim flash loses its texture: an alpha that others set would bring it back.
function painters.rimLight(texture)
    texture:SetTexture(nil)
end
