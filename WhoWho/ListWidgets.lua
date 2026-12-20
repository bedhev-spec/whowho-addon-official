-- Shared list widgets: the section band (caption left, optional count right) and the icon pager.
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
    P.Dress("sectionBand",band)
    function band:SetCaption(text) self.caption:SetText(text) end
    -- nil hides the count; a shown count bounds the caption so a long one cannot run under it.
    function band:SetCount(text)
        self.count:SetText(text~=nil and tostring(text) or "")
        self.count:SetShown(text~=nil)
        self.caption:ClearAllPoints(); self.caption:SetPoint("LEFT",8,0)
        if text~=nil then self.caption:SetPoint("RIGHT",self.count,"LEFT",-8,0) end
        -- A bounded caption must clip, not wrap to two lines inside the 22 px band.
        self.caption:SetWordWrap(text==nil)
    end
    return band
end

P.PagerHeight=24

-- Prev/next icon buttons around a "1 of 3" label; onPage(page) gets the requested page, unclamped.
function P.Pager(parent,onPage,blocked)
    local height=P.PagerHeight
    local pager={page=1,pages=1}
    -- Square icon button; the caption stays as its name and tooltip but is not drawn.
    local function pagerButton(caption,glyph,step)
        local button=P.Button(parent,P.L(caption),height,height,function() onPage(pager.page+step) end)
        P.RoundButton(button)
        button.label:Hide()
        button:SetSize(height,height) -- RoundButton forces 32 px high
        button.iconOnly=true
        P.ButtonIcon(button,glyph,16)
        button:HookScript("OnEnter",function(self)
            if self:IsVisible() and not blocked() then P.ShowTooltip(self,P.L(caption)) end
        end)
        button:HookScript("OnLeave",P.HideTooltip)
        button:HookScript("OnHide",P.HideTooltip)
        return button
    end
    pager.label=P.Label(parent,"","small",C.muted)
    pager.label:SetWordWrap(false)
    pager.label:SetSize(72,height)
    pager.label:SetJustifyH("CENTER")
    pager.prev=pagerButton("Previous","chevronLeft",-1)
    pager.next=pagerButton("Next","chevronRight",1)
    -- Buttons and label are siblings in parent, so callers keep reading their own anchors.
    function pager:Place(x,y)
        self.prev:ClearAllPoints()
        self.prev:SetPoint("BOTTOMLEFT",x,y)
        self.label:ClearAllPoints()
        self.label:SetPoint("LEFT",self.prev,"RIGHT",0,0)
        self.next:ClearAllPoints()
        self.next:SetPoint("BOTTOMLEFT",x+height+self.label:GetWidth(),y)
    end
    -- canPrev and canNext override the page-number rule (the roster wheel leaves offsets between pages).
    function pager:SetPage(page,pages,canPrev,canNext)
        self.page,self.pages=page,pages
        self.prev:SetShown(pages>1)
        self.next:SetShown(pages>1)
        self.label:SetText(pages>1 and P.L("%d of %d",page,pages) or "")
        P.SetEnabled(self.prev,canPrev==nil and page>1 or canPrev==true)
        P.SetEnabled(self.next,canNext==nil and page<pages or canNext==true)
    end
    return pager
end
