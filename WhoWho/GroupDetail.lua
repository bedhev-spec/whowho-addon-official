-- Group detail: basic facts of one grouped player and the add actions. It reads nothing: the pane hands it a plain entry.
local P=WhowhoPreview
local L=P.L
local C=P.colors
local label,firstLine=P.EncounterDetail.label,P.EncounterDetail.firstLine
local LM=P.LayoutMetrics
local D={}
P.GroupDetail=D

local chipHeight,buttonGap=20,8

-- A fixed-width bordered caption: "Friend" or "Blacklist" in place of the add buttons.
function D.chip(parent,width)
    local frame=CreateFrame("Frame",nil,parent)
    frame:SetSize(width,chipHeight)
    P.Paint(frame,C.controlBorder)
    local inner=frame:CreateTexture(nil,"BORDER")
    inner:SetPoint("TOPLEFT",1,-1); inner:SetPoint("BOTTOMRIGHT",-1,1)
    P.SetPaletteFill(inner,C.hover)
    frame.caption=P.Label(frame,"","meta",C.body)
    frame.caption:SetPoint("CENTER"); frame.caption:SetWordWrap(false)
    return frame
end

-- add(section) runs for a button press; the pane decides whether the entry may still be added.
function D.Create(pane,add)
    local panel=CreateFrame("Frame",nil,pane)
    P.Dress("detailPane",panel,P.Paint(panel,C.raised))
    local paneEdge=P.PaneEdge(panel,"LEFT")
    local prompt=label(panel,"Select a player to see details","body",C.muted)
    prompt:SetWordWrap(true); prompt:SetJustifyV("TOP")
    prompt:SetPoint("TOPLEFT",25,-23)
    local view=CreateFrame("ScrollFrame",nil,panel)
    local content=CreateFrame("Frame",nil,view)
    view:SetScrollChild(content)
    view:SetScript("OnMouseWheel",function(self,delta)
        self:SetVerticalScroll(math.max(0,math.min(self:GetVerticalScrollRange(),self:GetVerticalScroll()-delta*32)))
    end)
    local name=label(content,"","record",C.text)
    local meta=label(content,"","body",C.body)
    local lines={}
    local friendButton=P.Button(panel,L("Add friend"),96,34,function(button)
        if button:IsVisible() then add("friend") end
    end)
    P.RoundButton(friendButton,true)
    local listButton=P.Button(panel,L("Add to Blacklist"),96,34,function(button)
        if button:IsVisible() then add("blacklist") end
    end)
    P.RoundButton(listButton)
    local chip=D.chip(panel,84)
    local docked,entry,bound

    local function place(field,y,w)
        field:ClearAllPoints(); field:SetPoint("TOPLEFT",0,-y)
        field:SetWidth(w); field:SetWordWrap(true); field:SetNonSpaceWrap(true)
        field:SetJustifyV("TOP")
        field:SetHeight(0) -- a pinned height would clip the measure of a reused field
        local h=math.max(1,math.ceil(field:GetStringHeight()))
        field:SetHeight(h)
        return y+h
    end
    -- Buttons side by side when both fit the card, else one above the other; returns the height they take.
    local function placeActions(pad,w)
        local together=not docked and friendButton:GetWidth()+buttonGap+listButton:GetWidth()<=w
        friendButton:ClearAllPoints(); listButton:ClearAllPoints(); chip:ClearAllPoints()
        local bottom=docked and 24 or 16
        listButton:SetPoint("BOTTOMLEFT",pad,bottom)
        if together then friendButton:SetPoint("BOTTOMLEFT",pad+listButton:GetWidth()+buttonGap,bottom)
        else friendButton:SetPoint("BOTTOMLEFT",pad,bottom+34+buttonGap) end
        local actions=bottom+(together and 34 or 68+buttonGap)
        -- A Guild chip sits above the buttons it leaves in place; a personal chip takes their place.
        if entry and entry.guild then
            chip:SetPoint("BOTTOMLEFT",pad,actions+buttonGap)
            return actions+buttonGap+chipHeight+12
        end
        chip:SetPoint("BOTTOMLEFT",pad,bottom)
        if entry and entry.saved then return bottom+chipHeight+12 end
        return actions+12
    end
    -- With a band the prompt's first line centres in it. Display(nil) runs it: every Arrange and SetPrompt is followed by a Display.
    local function placePrompt()
        local line=firstLine(prompt)
        local top=LM.headAt(docked,line,23)
        prompt:ClearAllPoints(); prompt:SetPoint("TOPLEFT",25,-top)
        P.Dress("detailHead",panel,top,line,math.ceil(prompt:GetStringHeight()),docked==true)
    end
    -- keep: the same player stays at the scroll position it had.
    local function layout(keep)
        local w=panel:GetWidth()
        local pad,top=docked and 25 or 18,docked and 20 or 18
        if LM.headBand>0 then top=LM.headStart(docked) end
        local reserve=placeActions(pad,w-2*pad)
        view:ClearAllPoints(); view:SetPoint("TOPLEFT",pad,-top)
        view:SetSize(w-2*pad,math.max(1,panel:GetHeight()-top-reserve))
        prompt:SetWidth(w-50)
        if not entry then return end
        local cw=view:GetWidth()
        local first=firstLine(name)
        local shift=LM.headBand>0 and LM.headRoom(first) or 0
        local y=place(name,shift,cw)
        local nameHeight=y-shift
        y=place(meta,y+4+LM.headGap,cw)+12
        for _,line in ipairs(lines) do
            if line:IsShown() then y=place(line,y,cw)+4 end
        end
        content:SetSize(cw,math.max(view:GetHeight(),y))
        local limit=math.max(0,content:GetHeight()-view:GetHeight())
        view:SetVerticalScroll(keep and math.min(view:GetVerticalScroll(),limit) or 0)
        view:EnableMouseWheel(limit>0)
        P.Dress("detailHead",panel,top+shift,first,nameHeight,docked==true,view)
    end
    -- docked: the full-height side pane with the Friends detail margins; otherwise the stacked card.
    function panel:Arrange(x,y,w,h,dock)
        docked=dock
        self:ClearAllPoints(); self:SetPoint("TOPLEFT",x,-y); self:SetSize(w,h)
        paneEdge:SetShown(docked)
        layout(true)
    end
    function panel:SetPrompt(text) prompt:SetText(L(text)) end
    -- e: key, name, class, color (r,g,b,a), meta (text), lines (texts), saved ("friend", "blacklist" or nil), guild (listed by the
    -- Guild Blacklist only: a chip beside the buttons), blocked (no add), canAdd.
    function panel:Display(e)
        local keep=e~=nil and bound==e.key
        entry=e
        bound=e and e.key
        self:SetShown(e~=nil or docked==true)
        prompt:SetShown(e==nil); view:SetShown(e~=nil)
        local addable=e~=nil and not e.saved and not e.blocked
        friendButton:SetShown(addable); listButton:SetShown(addable)
        chip:SetShown(e~=nil and (e.saved~=nil or e.guild==true))
        if not e then placePrompt(); return end
        name:SetText(e.name); name:SetTextColor(unpack(e.color))
        meta:SetText(e.meta)
        for i,text in ipairs(e.lines) do
            lines[i]=lines[i] or label(content,"","body",C.body)
            lines[i]:SetText(text); lines[i]:Show()
        end
        for i=#e.lines+1,#lines do lines[i]:Hide() end
        if e.saved then chip.caption:SetText(L(e.saved=="friend" and "Friend" or "Blacklist"))
        elseif e.guild then chip.caption:SetText(L("Guild Blacklist")) end
        chip:SetWidth(e.guild and math.max(84,math.ceil(chip.caption:GetUnboundedStringWidth())+16) or 84)
        P.SetEnabled(friendButton,e.canAdd); P.SetEnabled(listButton,e.canAdd)
        layout(keep)
    end
    panel:Hide()
    return panel
end
