-- Shared list widgets: the section band (caption left, optional count right).
local P=WhowhoPreview
local C=P.colors

P.SectionBandHeight=22

function P.SectionBand(parent)
    local band=CreateFrame("Frame",nil,parent)
    band:SetHeight(P.SectionBandHeight)
    band.fill=P.Paint(band,C.noteInset)
    band.topEdge=band:CreateTexture(nil,"BORDER")
    band.topEdge:SetHeight(1); band.topEdge:SetPoint("TOPLEFT"); band.topEdge:SetPoint("TOPRIGHT")
    P.SetPaletteFill(band.topEdge,C.rowRule)
    band.bottomEdge=band:CreateTexture(nil,"BORDER")
    band.bottomEdge:SetHeight(1); band.bottomEdge:SetPoint("BOTTOMLEFT"); band.bottomEdge:SetPoint("BOTTOMRIGHT")
    P.SetPaletteFill(band.bottomEdge,C.rowRule)
    band.caption=P.Label(band,"","small",C.muted)
    band.caption:SetPoint("LEFT",8,0); band.caption:SetJustifyH("LEFT")
    band.count=P.Label(band,"","small",C.muted)
    band.count:SetPoint("RIGHT",-8,0); band.count:SetJustifyH("RIGHT")
    band.count:Hide()
    function band:SetCaption(text) self.caption:SetText(text) end
    -- nil hides the count; a shown count bounds the caption so a long one cannot run under it.
    function band:SetCount(text)
        self.count:SetText(text~=nil and tostring(text) or "")
        self.count:SetShown(text~=nil)
        self.caption:ClearAllPoints(); self.caption:SetPoint("LEFT",8,0)
        if text~=nil then self.caption:SetPoint("RIGHT",self.count,"LEFT",-8,0) end
    end
    return band
end
