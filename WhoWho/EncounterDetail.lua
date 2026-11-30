-- Encounters detail panel: one selected row and its last three encounters.
local P=WhowhoPreview
local L=P.L
local A=P.manual
local C=P.colors
local M=P.EncounterModel
local dateText,placeName=M.dateText,M.placeName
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
    local reasonLabel=label(content,"Blacklist","small",C.muted)
    local reason=label(content,"","section",C.text)
    local identityRule=P.Rule(content,0,0,0)
    local subtitle=label(content,"","small",C.muted)
    local fields={}
    for i,key in ipairs({"First seen","Last seen","Zone"}) do
        fields[i]={title=label(content,key,"meta",C.muted),value=label(content,"","body",C.text)}
    end
    local footer=label(content,"","small",C.muted)
    local edge=P.NoteInset(content)
    local caption=label(content,"Last 3 Encounters","column",C.muted)
    local lines,separators={},{}
    for i=1,3 do
        lines[i]={when=label(content,"","small",C.muted),where=label(content,"","body",C.text)}
        if i>1 then separators[i]=P.Rule(content,10,0,10,C.rowRule) end
    end
    local copy=P.CopyNameButton(content,L("Copy name"),copyRecord)
    P.Tooltip(copy,L("Copy name"))
    local bound,paintedGroup,paintedReason,paintedFaction
    local function place(field,x,y,w)
        field:ClearAllPoints(); field:SetPoint("TOPLEFT",x,-y)
        field:SetWidth(w); field:SetWordWrap(true); field:SetNonSpaceWrap(true)
        field:SetJustifyV("TOP")
        local h=math.max(1,math.ceil(field:GetStringHeight()))
        field:SetHeight(h)
        return y+h
    end
    function panel:Arrange(x,y,w,h)
        paintedGroup=nil
        self:ClearAllPoints(); self:SetPoint("TOPLEFT",x,-y); self:SetSize(w,h)
        view:SetSize(w-36,math.max(1,h-70))
    end
    function panel:SetNameColor(r,g,b,a)
        name:SetTextColor(r,g,b,a)
    end
    function panel:Display(group,reasons,affiliation)
        self:SetShown(group~=nil)
        if not group then
            bound,paintedGroup=nil,nil
            return
        end
        if group==paintedGroup and reasons==paintedReason and affiliation==paintedFaction then return end
        if group~=paintedGroup then name:SetTextColor(unpack(C.text)) end
        paintedGroup,paintedReason,paintedFaction=group,reasons,affiliation
        local row=group.row
        local w=view:GetWidth()
        name:SetText((group.row.name:gsub("|","||")))
        local nameWidth=w-copy:GetWidth()-1
        local y=place(name,0,0,nameWidth)
        copy:ClearAllPoints()
        if name:GetUnboundedStringWidth()<=nameWidth then
            name:SetWidth(0)
            copy:SetPoint("LEFT",name,"RIGHT",1,4)
        else
            local _,fontSize=name:GetFont()
            copy:SetPoint("LEFT",name,"TOPRIGHT",1,-fontSize/2+2)
        end
        y=math.max(y,30)+4
        local reasonX=math.ceil(reasonLabel:GetUnboundedStringWidth())
        place(reasonLabel,0,y+2,reasonX)
        reasonX=reasonX+10
        reason:SetText(reasons~="" and reasons or L("Unknown"))
        y=place(reason,reasonX,y,w-reasonX)+6
        local started=dateText(row.startedAt)
        subtitle:SetText(started.." · "..L("Physical encounter"))
        y=place(subtitle,0,y,w)+12
        identityRule:ClearAllPoints(); identityRule:SetPoint("TOPLEFT",0,-y); identityRule:SetWidth(w)
        y=y+14
        -- The heading supplies the date for same-day times.
        local last=dateText(row.lastObservedAt)
        local day,firstTime=started:match("^(%S+) (%d%d:%d%d)$")
        local lastDay,lastTime=last:match("^(%S+) (%d%d:%d%d)$")
        local function fact(i,value,x,top,width)
            local cell=fields[i]
            cell.value:SetText(value)
            return place(cell.value,x,place(cell.title,x,top,width)+4,width)
        end
        local cellWidth=math.floor((w-16)/2)
        local firstBottom=fact(1,firstTime or started,0,y,cellWidth)
        local lastBottom=fact(2,day and day==lastDay and lastTime or last,cellWidth+16,y,cellWidth)
        y=fact(3,placeName(row),0,math.max(firstBottom,lastBottom)+12,w)+12
        local top=y
        y=place(caption,12,y+12,w-24)+10
        local whenWidth=math.min(86,math.floor(w*.35))
        for i,line in ipairs(lines) do
            local entry=group.recent[i]
            line.when:SetShown(entry~=nil)
            line.where:SetShown(entry~=nil)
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
                line.where:SetText(placeName(entry))
                y=math.max(place(line.when,12,y,whenWidth),place(line.where,24+whenWidth,y,w-36-whenWidth))+9
            end
        end
        edge:ClearAllPoints(); edge:SetPoint("TOPLEFT",0,-top); edge:SetSize(w,y-top+3)
        footer:SetText((row.endedAt and L("Ended %s",dateText(row.endedAt)).." · " or "")..L("Faction: %s",affiliation))
        y=place(footer,0,y+15,w)
        content:SetSize(w,math.max(view:GetHeight(),y+6))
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
