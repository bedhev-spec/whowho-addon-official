-- Encounters detail panel: one selected row and its last three encounters.
local P=WhowhoPreview
local L=P.L
local A=P.manual
local C=P.colors
local M=P.EncounterModel
local dateText,zoneName=M.dateText,M.zoneName
local copySize,copyIcon,chipHeight,chipPad,chipGap=24,20,18,8,6
local read,member=A.nativeRead.read,A.nativeRead.member
local D={}
P.EncounterDetail=D

local function label(parent,text,role,color)
    local field=P.Label(parent,L(text),role,color)
    field:SetJustifyH("LEFT")
    field:SetWordWrap(false)
    return field
end

local function clipped(field,singleLine)
    local truncated=read(member(field,"IsTruncated"),field)
    if type(truncated)=="boolean" then return truncated end
    if singleLine then return field:GetUnboundedStringWidth()>field:GetWidth() end
    return field:GetStringHeight()>field:GetHeight()
end

-- The scroll area owns its text; the record action remains accessible below it.
function D.Create(pane,copyRecord)
    local panel=CreateFrame("Frame",nil,pane)
    P.Paint(panel,C.raised)
    local view=CreateFrame("ScrollFrame",nil,panel)
    local content=CreateFrame("Frame",nil,view)
    view:SetScrollChild(content)
    view:SetPoint("TOPLEFT",18,-18)
    view:SetScript("OnMouseWheel",function(self,delta)
        self:SetVerticalScroll(math.max(0,math.min(self:GetVerticalScrollRange(),self:GetVerticalScroll()-delta*32)))
    end)
    local name=label(content,"","record",C.text)
    local meta=label(content,"","small",C.muted)
    local chips={}
    local identityRule=P.Rule(content,0,0,0)
    local edge=P.NoteInset(content)
    local caption=label(content,"Last 3 Encounters","column",C.muted)
    local lines,separators={},{}
    for i=1,3 do
        lines[i]={when=label(content,"","small",C.muted),where=label(content,"","body",C.text),
            ended=label(content,"","small",C.muted)}
        lines[i].ended:SetJustifyH("RIGHT")
        if i>1 then separators[i]=P.Rule(content,10,0,10,C.rowRule) end
    end
    local copy=P.CopyNameButton(content,L("Copy name"),copyRecord,copySize,copyIcon)
    P.Tooltip(copy,L("Copy name"))
    local bound,paintedGroup,paintedKey
    local function place(field,x,y,w)
        field:ClearAllPoints(); field:SetPoint("TOPLEFT",x,-y)
        field:SetWidth(w); field:SetWordWrap(true); field:SetNonSpaceWrap(true)
        field:SetJustifyV("TOP")
        local h=math.max(1,math.ceil(field:GetStringHeight()))
        field:SetHeight(h)
        return y+h
    end
    -- A small bordered chip: a 1 px border fill under an inner fill, with one centered caption.
    local function chip(index)
        if chips[index] then return chips[index] end
        local frame=CreateFrame("Frame",nil,content)
        frame:SetHeight(chipHeight)
        P.Paint(frame,C.chipBorder)
        local inner=frame:CreateTexture(nil,"BORDER")
        inner:SetPoint("TOPLEFT",1,-1); inner:SetPoint("BOTTOMRIGHT",-1,1)
        P.SetPaletteFill(inner,C.raised)
        frame.text=P.Label(frame,"","meta",C.muted)
        frame.text:SetPoint("CENTER")
        frame.text:SetWordWrap(false)
        chips[index]=frame
        return frame
    end
    function panel:Arrange(x,y,w,h)
        paintedGroup=nil
        self:ClearAllPoints(); self:SetPoint("TOPLEFT",x,-y); self:SetSize(w,h)
        view:SetSize(w-36,math.max(1,h-70))
    end
    function panel:SetNameColor(r,g,b,a)
        name:SetTextColor(r,g,b,a)
    end
    -- reasons: saved reason labels (empty when none resolve); className is nil when the class is unknown.
    function panel:Display(group,reasons,affiliation,className)
        self:SetShown(group~=nil)
        if not group then
            bound,paintedGroup=nil,nil
            return
        end
        local key=table.concat(reasons,"\31").."\30"..affiliation.."\30"..(className or "")
        if group==paintedGroup and key==paintedKey then return end
        if group~=paintedGroup then name:SetTextColor(unpack(C.text)) end
        paintedGroup,paintedKey=group,key
        local row=group.row
        local w=view:GetWidth()
        name:SetText((row.name:gsub("|","||")))
        local nameWidth=w-copy:GetWidth()-6
        -- The 0.77 em baseline and the 4 px art offset were calibrated together in-game (rc.37, 22 px) to put
        -- the icon art on the baseline; only their difference matters. If y<0, the name moves down instead.
        local _,fontSize=name:GetFont()
        local copyY=math.floor(fontSize*0.77+0.5)-(copy:GetHeight()-4)
        local shift=math.max(0,-copyY)
        local y=place(name,0,shift,nameWidth)
        local single=name:GetUnboundedStringWidth()<=nameWidth
        copy:ClearAllPoints()
        copy:SetPoint("TOPLEFT",single and math.ceil(name:GetUnboundedStringWidth())+6 or nameWidth+6,-(copyY+shift))
        y=math.max(y,copyY+shift+copy:GetHeight())+4
        local parts={}
        if className then parts[#parts+1]=className end
        if affiliation~=L("Unknown") then parts[#parts+1]=affiliation end
        parts[#parts+1]=L(group.count==1 and "%d encounter" or "%d encounters",group.count)
        meta:SetText(table.concat(parts," · "))
        y=place(meta,0,y,w)+10
        local labels=#reasons>0 and reasons or {L("Unknown")}
        local x,rowY=0,y
        for index,text in ipairs(labels) do
            local frame=chip(index)
            frame.text:SetText(text)
            local width=math.min(w,math.ceil(frame.text:GetUnboundedStringWidth())+2*chipPad)
            if x>0 and x+width>w then x=0; rowY=rowY+chipHeight+chipGap end
            frame:ClearAllPoints(); frame:SetPoint("TOPLEFT",x,-rowY); frame:SetWidth(width)
            frame:Show()
            x=x+width+chipGap
        end
        for index=#labels+1,#chips do chips[index]:Hide() end
        y=rowY+chipHeight+12
        identityRule:ClearAllPoints(); identityRule:SetPoint("TOPLEFT",0,-y); identityRule:SetWidth(w)
        y=y+14
        local top=y
        y=place(caption,12,y+12,w-24)+10
        -- Time and end read as exact dates here; the list carries the relative age.
        local whenWidth=math.min(86,math.floor(w*.35))
        local endWidth=math.min(70,math.floor(w*.25))
        local whereWidth=w-36-whenWidth-endWidth-8
        for i,line in ipairs(lines) do
            local entry=group.recent[i]
            line.when:SetShown(entry~=nil)
            line.where:SetShown(entry~=nil)
            line.ended:SetShown(entry~=nil)
            local rule=separators[i]
            if rule then
                rule:SetShown(entry~=nil)
                rule:ClearAllPoints(); rule:SetPoint("TOPLEFT",10,-y); rule:SetWidth(w-20)
            end
            if entry then
                if rule then y=y+7 end
                local stamp=dateText(entry.lastObservedAt)
                local datePart,timePart=stamp:match("^(%S+) (%d%d:%d%d)$")
                line.when:SetText(timePart and (timePart.."\n"..datePart) or stamp)
                line.where:SetText(zoneName(entry))
                local endText=L("In progress")
                if entry.endedAt then
                    local ended=dateText(entry.endedAt)
                    local endDate,endTime=ended:match("^(%S+) (%d%d:%d%d)$")
                    endText=endTime and (endDate==datePart and endTime or endTime.."\n"..endDate) or ended
                end
                line.ended:SetText(endText)
                y=math.max(place(line.when,12,y,whenWidth),place(line.where,24+whenWidth,y,whereWidth),
                    place(line.ended,w-12-endWidth,y,endWidth))+9
            end
        end
        edge:ClearAllPoints(); edge:SetPoint("TOPLEFT",0,-top); edge:SetSize(w,y-top+3)
        y=y+6
        content:SetSize(w,math.max(view:GetHeight(),y))
        local scroll=bound==group.key and view:GetVerticalScroll() or 0
        local limit=math.max(0,content:GetHeight()-view:GetHeight())
        view:SetVerticalScroll(math.min(scroll,limit))
        view:EnableMouseWheel(limit>0)
        bound=group.key
    end
    panel:Hide()
    return panel,copy
end

D.label,D.clipped=label,clipped
