-- WoW Forever look, third part: the Blacklist alert and its samples, the achievement and update banner, the save reminder.
-- The painters join ForeverSkin's. The ground is the banner's own interior with new art, so the opacity code keeps working on it.
-- Art and text share one frame: ground BACKGROUND, edge and well BORDER, icon ARTWORK, lettering OVERLAY.
local P=WhowhoPreview
local C=P.colors
local I=P.ThemeInternal
local Skin=P.ForeverSkin
local K=Skin.kit
local painters,ownTexture,hide,plain=K.painters,K.ownTexture,K.hide,K.plain

local gold,caption=I.rgb("FFD100"),I.rgb("E8CFA5")
local iconFrame="loottoast-itemborder-gold"
Skin.atlases[#Skin.atlases+1]=iconFrame
local ground="Interface\\FriendsFrame\\UI-Toast-Background"
-- Blizzard's BACKDROP_TOAST_12_12 without the ground: 12 px, tiled along the sides. The art's 5 px inset is the ground's.
local edge={edgeFile="Interface\\FriendsFrame\\UI-Toast-Border",tileEdge=true,edgeSize=12}
local inset=5
-- Round pictures cropped square, inside the gold frame.
local crop={.2,.8,.2,.8}
local frameMargin=15

-- The alert's own picture, as the Test banner shows it.
local alertPicture="Achievement-general-test-alert.tga"

local function own(object) object.skinOwn=true; return object end

local function shadow(labels) for _,label in ipairs(labels) do label:SetShadowColor(0,0,0,1) end end

-- Retextures the banner's interior as the ground and drops the bronze rim; the host (the banner, or the alert's content) draws the edge.
local function groundAndEdge(host,interior,rim)
    -- Dressed first: the palette's tint (already applied) must not come back, and the opacity code still sets the alpha.
    interior.dressed=true
    interior:ClearTextureSlice()
    interior:SetTexture(ground,"REPEAT","REPEAT")
    interior:SetHorizTile(true); interior:SetVertTile(true)
    interior:SetDesaturated(false); interior:SetVertexColor(1,1,1,1)
    interior:ClearAllPoints()
    interior:SetPoint("TOPLEFT",host,"TOPLEFT",inset,-inset); interior:SetPoint("BOTTOMRIGHT",host,"BOTTOMRIGHT",-inset,inset)
    hide(rim)
    -- Only a frame made with BackdropTemplate has it; without, the ground stays without an edge.
    if type(host.SetBackdrop)=="function" then pcall(host.SetBackdrop,host,edge) end
end

-- The well behind title and text: black at .62 and a 1 px line, from plain colour. One piece of five, all moved by the opacity.
local function well(host)
    local parts={fill=ownTexture(host,"BORDER",1)}
    plain(parts.fill,"000000",.62)
    for _,side in ipairs({"top","bottom","left","right"}) do
        parts[side]=ownTexture(host,"BORDER",2)
        plain(parts[side],"5E4D37",1)
    end
    local fill=parts.fill
    parts.top:SetPoint("TOPLEFT",fill,"TOPLEFT"); parts.top:SetPoint("TOPRIGHT",fill,"TOPRIGHT"); parts.top:SetHeight(1)
    parts.bottom:SetPoint("BOTTOMLEFT",fill,"BOTTOMLEFT"); parts.bottom:SetPoint("BOTTOMRIGHT",fill,"BOTTOMRIGHT"); parts.bottom:SetHeight(1)
    parts.left:SetPoint("TOPLEFT",fill,"TOPLEFT"); parts.left:SetPoint("BOTTOMLEFT",fill,"BOTTOMLEFT"); parts.left:SetWidth(1)
    parts.right:SetPoint("TOPRIGHT",fill,"TOPRIGHT"); parts.right:SetPoint("BOTTOMRIGHT",fill,"BOTTOMRIGHT"); parts.right:SetWidth(1)
    return parts
end
-- left, top: from the host's top left; right, bottom: from its bottom right.
local function placeWell(parts,host,left,top,right,bottom)
    parts.fill:ClearAllPoints()
    parts.fill:SetPoint("TOPLEFT",host,"TOPLEFT",left,-top); parts.fill:SetPoint("BOTTOMRIGHT",host,"BOTTOMRIGHT",-right,bottom)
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

-- Built with the banner: the ground, well, icon and caption exist from the first paint and follow sizeBanner.
function painters.alertBanner(frame)
    local content=frame.content
    groundAndEdge(content,frame.interior,frame.rim)
    frame.skinWell=well(content)
    frame.skinIcon=ownTexture(content,"ARTWORK",0)
    frame.skinPicture=ownTexture(content,"ARTWORK",1)
    frame.skinPicture:SetTexture(P.media..alertPicture)
    goldFrame(frame.skinIcon,frame.skinPicture,62)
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

-- The opacity moves the ground (the caller) and the well, never text, icon or edge; the lettering keeps its shadow at every value.
function painters.bannerOpacity(frame,alpha)
    for _,piece in pairs(frame.skinWell or {}) do piece:SetAlpha(alpha) end
    shadow(frame.labels)
end

local function measure(label,width)
    label:SetWidth(width); label:SetHeight(0)
    local height=math.ceil(label:GetStringHeight())
    label:SetHeight(height)
    return height
end
-- Same contract as sizeBanner: sets frame.skinHeight to the on-screen height, or leaves it nil when owns() turned false on the way.
-- Below 270 layout units (a sample in a narrow pane) the small sizes of the approved look apply.
function painters.alertSize(frame,width,owns)
    frame.skinHeight=nil
    local layout=width*10/11
    local small=layout<270
    local icon,left=small and 50 or 62,small and 64 or 78
    fontSize(frame.character,small and 15 or 18)
    fontSize(frame.reasons,small and 11 or 12)
    fontSize(frame.skinCaption,small and 11 or 12)
    if frame.more then fontSize(frame.more,small and 11 or 12) end
    -- 8 px inside the well on the left, 13 on the right.
    local textWidth=math.max(1,layout-left-8-13)
    local name,reasons=measure(frame.character,textWidth),measure(frame.reasons,textWidth)
    local inner=6+name+2+reasons+7
    if frame.groupProgress then
        local more=measure(frame.more,textWidth)
        inner=inner+frame.groupProgress*(3+more)
        -- Mid-growth only the part that has room shows: a pinned height clips the line, so it never leaves the well.
        frame.more:SetHeight(math.max(1,math.min(more,frame.groupProgress*(3+more)-3)))
    end
    local height=math.max(icon+20,26+inner+9)
    local shown=height*11/10
    -- A sample is moved between parents: above its siblings' art by level, as the client orders equal levels by layer across frames.
    local parent=frame:GetParent()
    if parent and frame:GetFrameLevel()<parent:GetFrameLevel()+5 then frame:SetFrameLevel(parent:GetFrameLevel()+5) end
    frame:SetSize(width,shown)
    if owns and not owns() then return end
    frame.content:SetSize(layout,height)
    if owns and not owns() then return end
    local content=frame.content
    frame.skinIcon:SetSize(icon,icon); frame.skinPicture:SetSize(icon-frameMargin,icon-frameMargin)
    frame.skinIcon:ClearAllPoints(); frame.skinIcon:SetPoint("LEFT",content,"LEFT",10,0)
    frame.skinCaption:SetWidth(textWidth+8)
    frame.skinCaption:ClearAllPoints(); frame.skinCaption:SetPoint("TOPLEFT",content,"TOPLEFT",left+3,-9)
    placeWell(frame.skinWell,content,left,26,9,9)
    frame.character:ClearAllPoints(); frame.character:SetPoint("TOPLEFT",frame.skinWell.fill,"TOPLEFT",8,-6)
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
        placeWell(f.skinWell,f,136,11,10,9)
    elseif f.caption then
        f.caption:ClearAllPoints(); f.caption:SetPoint("TOPLEFT",f,"TOPLEFT",95,-10)
        f.title:SetPoint("TOPLEFT",f,"TOPLEFT",100,-30)
        f.title:SetWidth(278); f.rule:SetWidth(278)
        placeWell(f.skinWell,f,91,28,10,9)
    else
        f.title:SetPoint("TOPLEFT",f,"TOPLEFT",100,-16)
        placeWell(f.skinWell,f,91,11,10,9)
    end
end

function painters.toast(f)
    groundAndEdge(f,f.interior,f.rim)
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
        close:SetSize(24,24); close:ClearAllPoints(); close:SetPoint("TOPRIGHT",f,"TOPRIGHT",-6,-6)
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
