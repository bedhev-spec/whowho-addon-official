local addonName = ...
WhowhoPreview = WhowhoPreview or {}
local P = WhowhoPreview
P.media = "Interface\\AddOns\\" .. addonName .. "\\Media\\"

local function rgb(hex)
    return {tonumber(hex:sub(1,2),16)/255, tonumber(hex:sub(3,4),16)/255, tonumber(hex:sub(5,6),16)/255, 1}
end
P.colors = {
    background=rgb("111619"), panel=rgb("171D20"), header=rgb("20282B"), raised=rgb("242C30"), railTint={0,0,0,0},
    selected=rgb("18292D"), friendSelected=rgb("23363A"), hover=rgb("2A3439"), pressed=rgb("121C20"),
    selectedHover=rgb("21383E"), selectedPressed=rgb("142226"),
    line=rgb("465055"), rowRule=rgb("343F44"), selectedRule=rgb("79BCC1"),
    copper=rgb("B08A68"), copperHover=rgb("C29A78"), copperPressed=rgb("A28062"),
    danger=rgb("8C3D36"), dangerHover=rgb("A84C43"), dangerPressed=rgb("6F302B"), dangerEdge=rgb("6E2F2A"), copperEdge=rgb("8E6C50"),
    secondary=rgb("263033"), secondaryHover=rgb("2E393D"), secondaryPressed=rgb("1E272A"), secondaryEdge=rgb("66777D"), secondaryText=rgb("E4E8E6"),
    noteInset=rgb("1C2428"), controlBorder=rgb("68777C"), controlTrack=rgb("465055"), favorite=rgb("E2C79F"), ink=rgb("281B14"), warning=rgb("F4CB7B"),
    text=rgb("F2EEE5"), priest=rgb("FFF1CE"), body=rgb("D5DBD9"), muted=rgb("B0BCBC"), disabled=rgb("889396"),
    selection=rgb("345863"), teal=rgb("9CDCE0"), online=rgb("B7D58D"), listedOffline=rgb("B0BCBC"), deleteGlyph=rgb("C98279"),
    lfgBlacklist={.75,.25,.22,.8}, lfgBlacklistText=rgb("E03C31"), lfgFriend=rgb("2AB647"),
    reward=rgb("E0B060"),
    clear={0,0,0,0}, actionHover={1,1,1,.075}, actionPressed={176/255,138/255,104/255,.24}
}
local C = P.colors
local defaultPalette="default"
P.defaultInterfaceColor=defaultPalette
local cyanSlate="cyanSlate"
P.interfaceColors = {
    {id=defaultPalette,label="Default",swatch=rgb("7C9A9E")},
    {id=cyanSlate,label="Cyan Slate",swatch=rgb("86CCD1"),colors={
        background="131A1D",panel="131A1D",header="202A2E",raised="202A2E",noteInset="1B2428",
        selected="1A3035",friendSelected="1A3035",hover="223136",selectedHover="223136",
        selectedRule="86CCD1",teal="86CCD1",controlBorder="64777D",controlTrack="64777D",
        copper="F0AE78",copperHover="F5BC90",copperPressed="D99868",ink="201710"
    }},
    {id="slateBlue",label="Harbor Blue",colors={
        background="131B25",panel="131B25",header="1D2938",raised="1D2938",noteInset="192332",railTint="1D2938",
        selected="233349",friendSelected="233349",hover="26374B",pressed="141E2C",selectedHover="2A3C53",selectedPressed="192738",
        selectedRule="91C2E8",selection="3A5578",teal="91C2E8",controlBorder="687D97",controlTrack="687D97",
        copper="B0CEF0",copperHover="C3DBF5",copperPressed="94B4D9",ink="141E2C"
    }},
    {id="forestGreen",label="Moss Green",colors={
        background="171D18",panel="171D18",header="242D25",raised="242D25",noteInset="1F2820",railTint="242D25",
        selected="27362C",friendSelected="27362C",hover="2B382E",pressed="182218",selectedHover="2E3F33",selectedPressed="1F2D23",
        selectedRule="ABD2B1",selection="3D5A47",teal="ABD2B1",controlBorder="718275",controlTrack="718275",
        copper="C0D8AE",copperHover="D0E4C0",copperPressed="A9C499",ink="182218"
    }},
    {id="beige",label="Beige",colors={
        background="171613",panel="201E1A",header="28241F",raised="28241F",noteInset="211E19",railTint="28241F",
        selected="27231D",friendSelected="27231D",hover="29261F",pressed="151410",selectedHover="312B22",selectedPressed="211E17",
        selectedRule="D8C198",selection="554934",teal="D8C198",controlBorder="8F816A",controlTrack="8F816A",
        copper="DCC7A4",copperHover="E8D4B3",copperPressed="C7B08A",ink="241D14"
    }},
    {id="graphite",label="Graphite",colors={
        background="18191A",panel="18191A",header="26282A",raised="26282A",noteInset="202223",railTint="26282A",
        selected="2F3235",friendSelected="2F3235",hover="2D2F32",pressed="151617",selectedHover="373B3F",selectedPressed="222426",
        selectedRule="C5CCD3",selection="4A5057",teal="C5CCD3",controlBorder="777D83",controlTrack="777D83",
        copper="D5D9DD",copperHover="E3E6E9",copperPressed="BCC1C6",ink="1B1D1F"
    }},
    {id="umber",label="Umber",colors={
        background="1A1714",panel="1A1714",header="2A241F",raised="2A241F",noteInset="221D19",railTint="2A241F",
        selected="352A22",friendSelected="352A22",hover="312923",pressed="151210",selectedHover="3E3128",selectedPressed="271F19",
        selectedRule="C29A7C",selection="5A4334",teal="C29A7C",controlBorder="857264",controlTrack="857264",
        copper="C9A183",copperHover="D7B398",copperPressed="AF8A6F",ink="221810"
    }}
}
local retiredPresets={copper=cyanSlate,copperTheme=cyanSlate}
local defaults,presets,themeColors={},{},{}
-- A row an import changed: 20 % warning over the list background (panel), derived once per theme.
local function marked(panel) local w=C.warning; return {panel[1]*.8+w[1]*.2,panel[2]*.8+w[2]*.2,panel[3]*.8+w[3]*.2,1} end
C.importMark=marked(C.panel)
defaults.importMark={unpack(C.importMark)}; themeColors[C.importMark]=true
-- Button roles a preset does not set follow its own surfaces; the primary edge is a shade of its accent.
local buttonRoles={secondary="raised",secondaryHover="hover",secondaryPressed="pressed",secondaryEdge="controlBorder"}
for _,preset in ipairs(P.interfaceColors) do
    local colors={}
    for role,hex in pairs(preset.colors or {}) do
        colors[role]=rgb(hex)
        defaults[role]={unpack(C[role])}
        themeColors[C[role]]=true
    end
    if preset.colors then
        local copper=colors.copper
        local derived={copperEdge={copper[1]*.79,copper[2]*.79,copper[3]*.79,1},actionPressed={copper[1],copper[2],copper[3],.24}}
        for role,from in pairs(buttonRoles) do derived[role]=colors[from] end
        derived.importMark=marked(colors.panel)
        for role,color in pairs(derived) do
            colors[role]=color
            defaults[role]={unpack(C[role])}
            themeColors[C[role]]=true
        end
    end
    presets[preset.id]=colors
    preset.swatch=preset.swatch or colors.copper
    preset.swatchInk=colors.ink or {unpack(C.background)}
end
presets[defaultPalette]=defaults

-- Optional painters by part name for a second look, set by ForeverSkin.start. Dress runs one and tells the caller:
-- a painter that returns false declines and today's drawing runs; one that returns nothing has drawn.
P.skin=nil
-- A painter that throws must not stop what it dresses: P.skinUndo gives its textures back, today's drawing runs, and the error is
-- reported (back-off per error text, at most 3 times per session). Signals loads after this file; skin is only set once every file has loaded.
function P.Dress(part,...)
    local paint=P.skin and P.skin[part]
    if not paint then return false end
    local ok,result=P.Signals.try(paint,...)
    local undo=not ok and P.skinUndo and P.skinUndo[part]
    if undo then P.Signals.try(undo,...) end
    return ok and result~=false
end
local activePalette=defaultPalette
local repaint=setmetatable({}, {__mode="k"})
function P.BindPalette(widget,apply)
    repaint[widget]=apply
    if apply then apply(widget,activePalette) end
end
local function validColor(id)
    if type(id)~="string" then id=defaultPalette end
    id=retiredPresets[id] or id
    if not presets[id] then id=defaultPalette end
    return id
end
function P.ApplyInterfaceColor(id)
    id=validColor(id)
    if id~=activePalette then
        activePalette=id
        -- Preserve references already held by selection and pointer feedback.
        for role,default in pairs(defaults) do
            local color=presets[id][role] or default
            for channel,value in ipairs(color) do C[role][channel]=value end
        end
        for widget,apply in pairs(repaint) do if not widget.dressed then apply(widget,id) end end
    end
    return id
end
-- While a skin is on its own palette stays; the choice is only kept, for the WhoWho theme.
function P.SetInterfaceColor(value)
    if P.skin then P.db.interfaceColor=validColor(value); return end
    P.db.interfaceColor=P.ApplyInterfaceColor(value)
end
local function bindColor(widget,method,color)
    if themeColors[color] then
        P.BindPalette(widget,function(self) method(self,unpack(color)) end)
    else
        repaint[widget]=nil
        method(widget,unpack(color))
    end
end
function P.SetPaletteFill(texture,color)
    if texture.dressed then return end
    bindColor(texture,texture.SetColorTexture,color)
end
function P.SetPaletteTint(texture,color)
    if texture.dressed then return end
    bindColor(texture,texture.SetVertexColor,color)
end
function P.SetPaletteText(label,color)
    bindColor(label,label.SetTextColor,color)
end
local white={1,1,1,1}
-- Row fills a name can sit on; the lightest one sets the contrast floor.
local nameSurfaces={"panel","raised","hover","friendSelected","selectedHover","importMark"}
local function luminance(r,g,b)
    local function lin(v) return v<=.03928 and v/12.92 or ((v+.055)/1.055)^2.4 end
    return .2126*lin(r)+.7152*lin(g)+.0722*lin(b)
end
local function toHsl(r,g,b)
    local hi,lo=math.max(r,g,b),math.min(r,g,b)
    local l,d=(hi+lo)/2,hi-lo
    if d==0 then return 0,0,l end
    local s=l>.5 and d/(2-hi-lo) or d/(hi+lo)
    local h
    if hi==r then h=(g-b)/d+(g<b and 6 or 0) elseif hi==g then h=(b-r)/d+2 else h=(r-g)/d+4 end
    return h/6,s,l
end
local function fromHsl(h,s,l)
    local q=l<.5 and l*(1+s) or l+s-l*s
    local p=2*l-q
    local function channel(t)
        t=t%1
        if t<1/6 then return p+(q-p)*6*t elseif t<.5 then return q elseif t<2/3 then return p+(q-p)*(2/3-t)*6 end
        return p
    end
    return channel(h+1/3),channel(h),channel(h-1/3)
end
-- Lifts HSL lightness only, until the color reaches 4.5:1 on the lightest active row surface.
local function readableOnRows(r,g,b)
    local surface=0
    for _,role in ipairs(nameSurfaces) do
        local c=C[role]
        surface=math.max(surface,luminance(c[1],c[2],c[3]))
    end
    local function ok(cr,cg,cb) return (luminance(cr,cg,cb)+.05)/(surface+.05)>=4.5 end
    if ok(r,g,b) then return r,g,b end
    local h,s,lo=toHsl(r,g,b)
    local hi=1
    for _=1,24 do
        local mid=(lo+hi)/2
        if ok(fromHsl(h,s,mid)) then hi=mid else lo=mid end
    end
    return fromHsl(h,s,hi)
end
function P.NameColor(record, whiteRosterName, verifiedClass)
    local class=verifiedClass or (record and record.class)
    local trusted=verifiedClass~=nil or (record and WhowhoPreview.manual.sameName(record.evidenceName,record.fullName))
    if (trusted and class=="PRIEST") or (whiteRosterName and record and not class) then
        return unpack(whiteRosterName and white or C.priest)
    end
    local r,g,b = C.text[1],C.text[2],C.text[3]
    local function safeTable(value)
        if type(issecretvalue)~="function" then return false end
        local ok, secret=pcall(issecretvalue,value)
        if not ok or secret~=false or type(value)~="table" then return false end
        if type(issecrettable)~="function" then return false end
        local checked, hidden=pcall(issecrettable,value)
        if not checked then return false end
        local valid, restricted=pcall(issecretvalue,hidden)
        return valid and restricted==false and hidden==false
    end
    if trusted and class and safeTable(C_ClassColor) then
        local accessed, fn=pcall(function() return C_ClassColor.GetClassColor end)
        local checked, secret=pcall(issecretvalue,fn)
        local ok, color=false,nil
        if accessed and checked and secret==false and type(fn)=="function" then ok,color=pcall(fn,class) end
        if ok and safeTable(color) then
            local read,cr,cg,cb=pcall(function() return color.r,color.g,color.b end)
            if read then
                local a,ar=pcall(issecretvalue,cr); local b2,br=pcall(issecretvalue,cg); local c,cr2=pcall(issecretvalue,cb)
                if a and b2 and c and ar==false and br==false and cr2==false and type(cr)=="number" and type(cg)=="number" and type(cb)=="number" then r,g,b=readableOnRows(cr,cg,cb) end
            end
        end
    end
    return r,g,b,1
end
function P.Paint(frame, color)
    local texture = frame:CreateTexture(nil, "BACKGROUND")
    texture:SetAllPoints(frame)
    P.SetPaletteFill(texture,color)
    P.Dress("paint",texture,color)
    return texture
end
function P.Material(frame, name, slice, layer)
    local texture=frame:CreateTexture(nil,layer or "BACKGROUND")
    texture:SetAllPoints(frame)
    texture:SetTexture(P.media.."Ledger"..name..".tga")
    if slice then texture:SetTextureSliceMargins(unpack(slice)) end
    P.Dress("material",texture,frame,name)
    return texture
end
function P.TintMaterial(texture,alternateTint)
    if texture.dressed then return end
    P.BindPalette(texture,function(self,id)
        local alternate=id~=defaultPalette and id~=cyanSlate
        self:SetDesaturated(alternate)
        self:SetVertexColor(unpack(alternate and alternateTint or white))
    end)
end
-- Match a reference pixel by channel while retaining the material's texture and alpha.
local function tintToReference(texture,color,reference)
    -- A tint cannot add red to the cool art, so warmer colors start from its gray.
    local warmer=color[1]>reference[1]
    texture:SetDesaturated(warmer)
    if warmer then
        local gray=.3*reference[1]+.59*reference[2]+.11*reference[3]
        reference={gray,gray,gray}
    end
    texture:SetVertexColor(math.min(1,color[1]/reference[1]),math.min(1,color[2]/reference[2]),math.min(1,color[3]/reference[3]),1)
end
local function clearTint(texture)
    texture:SetDesaturated(false)
    texture:SetVertexColor(unpack(white))
end
local caseReference=rgb("1C2225")
function P.TintCaseMaterial(texture)
    if texture.dressed then return end
    P.BindPalette(texture,function(self,id)
        if id==defaultPalette then clearTint(self)
        else tintToReference(self,C.background,caseReference) end
    end)
end
function P.PopupMaterial(frame, name)
    return P.Material(frame,name or "Sheet",{8,8,8,8})
end
function P.Rule(frame,x,y,right,color)
    local line=frame:CreateTexture(nil,"BORDER")
    line:SetHeight(1); line:SetPoint("TOPLEFT",x,-y); line:SetPoint("TOPRIGHT",-right,-y)
    P.SetPaletteFill(line,color or C.line)
    return line
end
function P.RosterRowChrome(row)
    local fill=row.background
    fill:ClearAllPoints()
    fill:SetPoint("TOPLEFT",6,-4); fill:SetPoint("BOTTOMRIGHT",-6,4)
    row.rule=P.Rule(row,6,0,6,C.rowRule)
    local edge=row:CreateTexture(nil,"BORDER")
    edge:SetPoint("TOPLEFT",fill,"TOPLEFT"); edge:SetPoint("BOTTOMLEFT",fill,"BOTTOMLEFT")
    edge:SetWidth(3); P.SetPaletteFill(edge,C.copper); edge:Hide()
    row.leadingEdge=edge
    P.Dress("rowChrome",row)
end
-- Pooled 1 px dashes along horizontal or vertical runs; Begin hides the last set, the pool only grows.
function P.Dashes(parent,dash,gap,color)
    local pool,used,set={},0,{}
    set.pool=pool
    function set.Begin() for i=1,used do pool[i]:Hide() end used=0 end
    function set.Add(x,y,length,vertical)
        local pos=0
        while pos<length do
            used=used+1
            local t=pool[used]
            if not t then t=parent:CreateTexture(nil,"BORDER"); P.SetPaletteFill(t,color); pool[used]=t end
            local size=math.min(dash,length-pos)
            t:ClearAllPoints(); t:SetPoint("TOPLEFT",vertical and x or x+pos,-(vertical and y+pos or y))
            t:SetSize(vertical and 1 or size,vertical and size or 1); t:Show()
            pos=pos+dash+gap
        end
    end
    return set
end
function P.PaneEdge(frame,side)
    local line=frame:CreateTexture(nil,"BORDER")
    line:SetWidth(1); line:SetPoint("TOP"..side); line:SetPoint("BOTTOM"..side)
    line:SetColorTexture(unpack(C.line))
    P.Dress("paneEdge",line,frame,side)
    return line
end
P.ThemeInternal={rgb=rgb,repaint=repaint,tintToReference=tintToReference,clearTint=clearTint}
