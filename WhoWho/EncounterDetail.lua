-- Encounters detail panel: one selected row and its last three encounters.
local P=WhowhoPreview
local L=P.L
local A=P.manual
local C=P.colors
local M=P.EncounterModel
local dateText,zoneName=M.dateText,M.zoneName
local LM=P.LayoutMetrics
local copySize,copyIcon=24,20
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

-- Height of a field's first line: its text measured unwrapped.
local function firstLine(field)
    local width=field:GetWidth()
    field:SetWidth(0)
    local height=math.ceil(field:GetStringHeight())
    field:SetWidth(width)
    return height
end

-- The scroll area owns its text; the record action remains accessible below it.
function D.Create(pane,copyRecord)
    local panel=CreateFrame("Frame",nil,pane)
    P.Dress("detailPane",panel,P.Paint(panel,C.raised))
    local paneEdge=P.PaneEdge(panel,"LEFT")
    local prompt=label(panel,"Select an encounter to see details","body",C.muted)
    prompt:SetWordWrap(true); prompt:SetJustifyV("TOP")
    prompt:SetPoint("TOPLEFT",25,-23) -- as the Friends prompt: its first line centres on the page title
    local view=CreateFrame("ScrollFrame",nil,panel)
    local content=CreateFrame("Frame",nil,view)
    view:SetScrollChild(content)
    view:SetScript("OnMouseWheel",function(self,delta)
        self:SetVerticalScroll(math.max(0,math.min(self:GetVerticalScrollRange(),self:GetVerticalScroll()-delta*32)))
    end)
    local name=label(content,"","record",C.text)
    local meta=label(content,"","body",C.body)
    local chips=P.ChipFlow(content)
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
    local bound,paintedGroup,paintedKey,docked
    local viewTop=0 -- the view's top in the panel, set by Arrange
    -- With a band the prompt's first line centres in it.
    local function placePrompt()
        local line=firstLine(prompt)
        local top=LM.headAt(docked,line,23)
        prompt:ClearAllPoints(); prompt:SetPoint("TOPLEFT",25,-top)
        P.Dress("detailHead",panel,top,line,math.ceil(prompt:GetStringHeight()),docked==true)
    end
    local function place(field,x,y,w)
        field:ClearAllPoints(); field:SetPoint("TOPLEFT",x,-y)
        field:SetWidth(w); field:SetWordWrap(true); field:SetNonSpaceWrap(true)
        field:SetJustifyV("TOP")
        field:SetHeight(0) -- a pinned height would clip the measure of a reused field
        local h=math.max(1,math.ceil(field:GetStringHeight()))
        field:SetHeight(h)
        return y+h
    end
    -- docked: the full-height side pane with the Friends detail margins; otherwise the stacked card.
    function panel:Arrange(x,y,w,h,dock)
        paintedGroup,docked=nil,dock
        prompt:SetWidth(w-50)
        self:ClearAllPoints(); self:SetPoint("TOPLEFT",x,-y); self:SetSize(w,h)
        paneEdge:SetShown(docked)
        local pad,top,bottom=docked and 25 or 18,docked and 20 or 18,docked and 68 or 52
        if LM.headBand>0 then top=LM.headStart(docked) end
        viewTop=top
        view:ClearAllPoints(); view:SetPoint("TOPLEFT",pad,-top)
        view:SetSize(w-2*pad,math.max(1,h-top-bottom))
        if prompt:IsShown() then placePrompt() end
    end
    -- The no-selection prompt: the pane says why there is nothing to select when the tab has no encounters.
    function panel:SetPrompt(text)
        prompt:SetText(L(text))
        if prompt:IsShown() then placePrompt() end
    end
    function panel:SetNameColor(r,g,b,a)
        name:SetTextColor(r,g,b,a)
    end
    -- reasons: saved reason labels (empty when none resolve); className is nil when the class is unknown.
    function panel:Display(group,reasons,affiliation,className)
        -- Docked, the empty pane stays with its prompt; the stacked card hides.
        self:SetShown(group~=nil or docked==true)
        prompt:SetShown(group==nil); view:SetShown(group~=nil)
        if not group then
            bound,paintedGroup=nil,nil
            placePrompt()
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
        local copyTop=copyY+shift
        local line=firstLine(name)
        -- In a band the name and the button centre on its first line.
        if LM.headBand>0 then shift=LM.headRoom(line); copyTop=shift+(line-copy:GetHeight())/2 end
        local y=place(name,0,shift,nameWidth)
        local nameHeight=y-shift
        local single=name:GetUnboundedStringWidth()<=nameWidth
        copy:ClearAllPoints()
        copy:SetPoint("TOPLEFT",single and math.ceil(name:GetUnboundedStringWidth())+6 or nameWidth+6,-copyTop)
        y=math.max(y,copyTop+copy:GetHeight())+6+LM.headGap
        local parts={}
        if className then parts[#parts+1]=className end
        if affiliation~=L("Unknown") then parts[#parts+1]=affiliation end
        parts[#parts+1]=L(P.Plural(group.count,"%d encounter","%d encounters"),group.count)
        meta:SetText(table.concat(parts,"  ·  "))
        y=place(meta,0,y,w)+10
        local labels=#reasons>0 and reasons or {L("Unknown")}
        local bottom=chips.Set(labels,w,y)
        y=bottom+12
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
        P.Dress("detailHead",panel,viewTop+shift,line,nameHeight,docked==true,view)
        bound=group.key
    end
    panel:Hide()
    return panel,copy
end

D.label,D.clipped,D.firstLine=label,clipped,firstLine
