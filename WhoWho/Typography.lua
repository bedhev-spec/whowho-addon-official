-- Number formats, fonts, labels and glyph textures.
local P = WhowhoPreview
local C = P.colors
function P.FormatDate(text)
    if type(text)=="number" then
        local A=P.manual
        return A.text(A.nativeRead.read(date,"%d/%m/%Y %H:%M",text))
    end
    -- Observations and check summaries keep their raw ISO dates in the fixtures.
    return (text:gsub("(%d%d%d%d)%-(%d%d)%-(%d%d)", "%3/%2/%1"))
end
local typeRoles={
    brand={27,"brand"}, page={26,"brand"}, record={22,"brand"}, name={15,"semi"},
    presence={14}, section={16,"semi"}, nav={14}, body={14}, action={14,"semi"},
    small={13}, meta={12}, column={12,"semi"}, compactNav={12}, compactSelected={12,"semi"}
}
-- Gelasio covers U+0020..U+017F and the punctuation block U+2000..U+203F (dashes, quotes, ellipsis);
-- any other scalar (Cyrillic, Greek...) or invalid UTF-8 needs Noto. Returns nil when the text cannot be scanned.
local function gelasioCovers(text)
    -- Silent on purpose: unscannable text just takes the other font (nil).
    local ok,rest=pcall(function()
        return text:gsub("[%z\1-\127]",""):gsub("[\194-\197][\128-\191]",""):gsub("\226\128[\128-\191]","")
    end)
    if ok then return rest=="" end
end
local function brandFile(covers)
    return P.media..(covers==false and "NotoSans-SemiBold.ttf" or "Gelasio-Regular.ttf")
end
-- Sets the font and redraws; true when the client accepted it.
local function applyFont(label,file,size)
    -- Silent on purpose (also the redraw below): runs on every SetText, and the caller falls back to the next font.
    local ok,result=pcall(label.SetFont,label,file,size,"")
    if not ok or result==false then return false end
    -- The client skips SetText when the text is unchanged: clear first so a font change redraws.
    local text=label:GetText()
    if text then
        label.wwBusy=true
        -- A failing redraw must not leave the label busy or empty.
        if not pcall(function() label:SetText(""); label:SetText(text) end) then pcall(label.SetText,label,text) end
        label.wwBusy=nil
    end
    return true
end
P.ThemeInternal.applyFont=applyFont
-- Brand labels re-pick Gelasio or Noto SemiBold each time their text is set.
local function followText(label)
    if label.wwFollow or type(label.SetText)~="function" then return end
    label.wwFollow=true
    local set=label.SetText
    label.SetText=function(self,...)
        set(self,...)
        if not self.wwBrand or self.wwBusy then return end
        -- Cleared or unreadable text keeps the current font.
        local text=self:GetText()
        local covers=gelasioCovers(text)
        if covers==nil or text=="" then return end
        local file=brandFile(covers)
        if file~=self.wwFile and applyFont(self,file,self.wwBrand) then self.wwFile=file end
    end
end
function P.FontSize(label,size,weight)
    if P.Dress("font",label,size,weight) then return end
    local path=label:GetFont()
    local locale=P.clientLocale or "enUS"
    local latin=locale=="enUS" or locale=="enGB" or locale=="frFR" or locale=="deDE" or locale=="esES" or locale=="esMX" or locale=="ptBR" or locale=="itIT"
    local preferred=path
    label.wwBrand=nil
    if weight=="brand" and latin then
        preferred=brandFile(gelasioCovers(label:GetText())); label.wwBrand=size; followText(label)
    elseif latin then preferred=P.media..(weight=="semi" and "NotoSans-SemiBold.ttf" or "NotoSans-Regular.ttf") end
    if applyFont(label,preferred,size) then label.wwFile=preferred
    else
        label.wwFile=nil
        if path then pcall(label.SetFont,label,path,size,"") end
    end
    label:SetShadowColor(0,0,0,0); label:SetShadowOffset(0,0)
end
-- Loads every (font, size) pair the roles use at login so the first paint finds each glyph ready.
-- Shown near-invisible because the client only builds glyphs for strings it actually renders.
P.fontPreload=CreateFrame("Frame",nil,UIParent); P.fontPreload:SetSize(1,1)
P.fontPreload:SetPoint("TOPLEFT",UIParent,"TOPLEFT",0,0); P.fontPreload:SetAlpha(0.01)
-- OnUpdate runs before each draw: hide on the third one, after two drawn frames, so nothing stays on the game screen.
P.fontPreload:SetScript("OnUpdate",function(self)
    self.ticks=(self.ticks or 0)+1
    if self.ticks>2 then self:SetScript("OnUpdate",nil); self:Hide() end
end)
for role,spec in pairs(typeRoles) do
    local label=P.fontPreload:CreateFontString(nil,"OVERLAY","GameFontNormal")
    label:SetPoint("TOPLEFT"); P.FontSize(label,spec[1],spec[2])
    label:SetText("Aa+?0123456789 ·/"); P.fontPreload[role]=label
end
P.fontPreload.semi,P.fontPreload.regular,P.fontPreload.brand=P.fontPreload.name,P.fontPreload.presence,P.fontPreload.brand
function P.Type(label,role)
    P.FontSize(label,unpack(typeRoles[role]))
end
function P.Label(parent,text,role,color)
    local label=parent:CreateFontString(nil,"OVERLAY","GameFontNormal")
    P.Type(label,role or "body")
    P.SetPaletteText(label,color or C.text); label:SetText(text or "")
    P.Dress("label",label,role or "body",color or C.text)
    return label
end
-- Shared by EditorDialog, RosterRows and Shell. P.L is read at call time: Locale loads after Theme.
function P.PlaceLabel(parent,text,x,y,font,color)
    local label=P.Label(parent,P.L(text),font,color)
    label:SetPoint("TOPLEFT",x,y)
    label:SetJustifyH("LEFT")
    return label
end
function P.DisplayText(text) return (text:gsub("|","||")) end
local glyphIndices={friends=0,blacklist=1,encounters=2,settings=3,search=4,filter=5,online=6,unknown=7,copy=14,trash=16,guildBlacklist=17,refreshAll=18,trophy=20,lock=21,chevronLeft=22,chevronUp=9,chevronDown=10,chevronRight=23}
function P.Glyph(parent, name, size, color)
    local icon=parent:CreateTexture(nil,"ARTWORK")
    icon:SetSize(size,size); icon:SetTexture(P.media .. "LedgerGlyphs.tga")
    P.SetGlyph(icon,name,color)
    return icon
end
function P.SetGlyph(icon, name, color)
    local index=glyphIndices[name] or glyphIndices.unknown
    local col=index%4; local row=math.floor(index/4)
    icon:SetTexCoord((col*32+4)/128,(col*32+28)/128,(row*32+4)/256,(row*32+28)/256)
    P.SetPaletteTint(icon,color or C.muted)
end

local actions={plus=0,edit=1,mute=2,close=3,down=4,warning=5,back=6,caret=7}
function P.ActionGlyph(parent,name,size,color)
    if not actions[name] then return P.Glyph(parent,name,size,color) end
    local icon=parent:CreateTexture(nil,"ARTWORK")
    local x=(actions[name]%4)*32+6; local y=math.floor(actions[name]/4)*32+6
    icon:SetSize(size,size); icon:SetTexture(P.media.."LedgerActions.tga")
    icon:SetTexCoord(x/128,(x+20)/128,y/64,(y+20)/64); icon:SetVertexColor(unpack(color))
    return icon
end
