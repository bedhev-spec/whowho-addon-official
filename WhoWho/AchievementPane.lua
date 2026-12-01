-- Achievements page: title with the earned count, then one scrolling list with a band per section
-- and a row per achievement. Reads the catalog and the engine; writes nothing.
local P=WhowhoPreview
local L=P.L
local C=P.colors
local K=P.SettingsControls
local Catalog,Engine=P.AchievementCatalog,P.Achievements
local inset,listTop,bandGap=24,72,14
local rowHeight,medalSize,statusMin=80,64,112
local textLeft=8+medalSize+12 -- row text starts after the medallion
local dim=.62
local sections={{"whowho","WhoWho"},{"classes","Classes"},{"friends","Friends"},{"blacklist","Blacklist"}}

local function artPath(art) return P.media.."Achievement-"..(art:gsub("/","-"))..".tga" end

local function earnedText(at)
    local date=type(at)=="number" and P.FormatDate(at)
    date=type(date)=="string" and date:match("^%S+")
    return date and L("Earned · %s",date) or L("Earned")
end

-- Medallion with a lock badge for locked rows.
local function createMedal(row)
    local medal=CreateFrame("Frame",nil,row)
    medal:SetSize(medalSize,medalSize); medal:SetPoint("TOPLEFT",8,-8)
    medal.art=medal:CreateTexture(nil,"ARTWORK"); medal.art:SetAllPoints()
    local badge=CreateFrame("Frame",nil,medal)
    badge:SetSize(22,22); badge:SetPoint("BOTTOMRIGHT",2,-2)
    P.Paint(badge,C.controlBorder)
    local fill=badge:CreateTexture(nil,"BORDER")
    fill:SetPoint("TOPLEFT",1,-1); fill:SetPoint("BOTTOMRIGHT",-1,1); P.SetPaletteFill(fill,C.raised)
    local lock=P.Glyph(badge,"lock",16,C.muted); lock:SetPoint("CENTER")
    medal.badge=badge
    return medal
end

local function createRow(parent,entry)
    local row=CreateFrame("Frame",nil,parent)
    row.entry=entry
    row.medal=createMedal(row)
    row.medal.art:SetTexture(artPath(entry.art))
    row.title=P.Label(row,L(entry.title),"body")
    P.FontSize(row.title,16,"brand")
    row.title:SetJustifyH("LEFT"); row.title:SetWordWrap(false)
    row.line=P.Label(row,L(entry.line),"meta",C.muted)
    row.line:SetJustifyH("LEFT"); row.line:SetJustifyV("TOP"); row.line:SetWordWrap(true)
    row.status=P.Label(row,"","meta",C.muted)
    row.status:SetJustifyH("RIGHT"); row.status:SetWordWrap(false)
    row.track=row:CreateTexture(nil,"ARTWORK"); row.track:SetHeight(6); P.SetPaletteFill(row.track,C.controlTrack)
    row.fill=row:CreateTexture(nil,"OVERLAY"); row.fill:SetHeight(6); P.SetPaletteFill(row.fill,C.copper)
    row.rule=P.Rule(row,6,rowHeight-1,6,C.rowRule)
    return row
end

-- Colour, badge, bar and status text from the engine state; true when the row is earned.
local function paintRow(row)
    local state,a,b=Engine.state(row.entry.id)
    local earned,progress,locked=state=="earned",state=="progress",state~="earned" and state~="progress"
    local art=row.medal.art
    art:SetDesaturated(not earned)
    local shade=locked and dim or 1
    art:SetVertexColor(shade,shade,shade,1)
    row.medal.badge:SetShown(locked)
    P.SetPaletteText(row.title,earned and C.text or C.body)
    local text,color=L("Locked"),C.muted
    if earned then text,color=earnedText(a),C.favorite
    elseif progress then text=L("In progress · %d/%d",a,b) end
    row.status:SetText(text); P.SetPaletteText(row.status,color)
    row.fraction=progress and math.max(0,math.min(1,a/b)) or nil
    row.track:SetShown(progress); row.fill:SetShown(progress)
    return earned
end

-- Sizes one row: the status column keeps its full width; the title and rule line take the rest.
local function layoutRow(row,width)
    row:SetSize(width,rowHeight)
    local statusWidth=math.max(statusMin,math.ceil(row.status:GetUnboundedStringWidth()))
    local textWidth=math.max(1,width-textLeft-statusWidth-24)
    row.statusWidth,row.textWidth=statusWidth,textWidth
    row.title:SetSize(textWidth,22)
    row.line:SetWidth(textWidth)
    local lineHeight=math.min(32,math.ceil(row.line:GetStringHeight()))
    row.line:SetHeight(lineHeight)
    local top=math.floor((rowHeight-24-lineHeight)/2)
    row.title:ClearAllPoints(); row.title:SetPoint("TOPLEFT",textLeft,-top)
    row.line:ClearAllPoints(); row.line:SetPoint("TOPLEFT",textLeft,-(top+24))
    local statusTop=row.fraction and 38 or 32
    row.status:SetSize(statusWidth,16)
    row.status:ClearAllPoints(); row.status:SetPoint("TOPRIGHT",-12,-statusTop)
    row.track:ClearAllPoints(); row.track:SetPoint("TOPRIGHT",-12,-27); row.track:SetWidth(statusWidth)
    row.fill:ClearAllPoints(); row.fill:SetPoint("TOPLEFT",row.track,"TOPLEFT",0,0)
    row.fill:SetWidth(math.max(1,math.floor(statusWidth*(row.fraction or 0))))
end

function P.CreateAchievementPane(parent)
    local pane=CreateFrame("Frame",nil,parent)
    P.Paint(pane,C.panel)
    pane.header=P.PageHeader(pane,66)
    local title=P.Label(pane,L("Achievements"),"page")
    pane.title=title
    title:SetPoint("TOPLEFT",inset,-15); title:SetHeight(36); title:SetJustifyV("MIDDLE")
    local count=P.Label(pane,"","small",C.muted)
    pane.count=count
    count:SetHeight(36); count:SetJustifyV("MIDDLE"); count:SetWordWrap(false)
    count:SetPoint("LEFT",title,"RIGHT",16,0)

    local view,content=K.scrollPage(pane)
    view:ClearAllPoints(); view:SetPoint("TOPLEFT",0,-listTop)
    pane.view,pane.content=view,content
    -- A pending row waits on a signal: it is neither built nor counted.
    local groups,total={},0
    for _,section in ipairs(sections) do
        local group={key=section[1],name=section[2],band=P.SectionBand(content),rows={}}
        group.band:SetCaption(L(section[2]))
        for _,entry in ipairs(Catalog.list) do
            if entry.section==group.key and not entry.pending then
                group.rows[#group.rows+1]=createRow(content,entry)
            end
        end
        total=total+#group.rows
        groups[#groups+1]=group
    end

    local width=0
    function pane:Arrange(available)
        width=available
        local contentWidth=math.max(1,available-2*inset)
        local y=8
        for _,group in ipairs(groups) do
            K.position(group.band,inset,y); group.band:SetWidth(contentWidth)
            y=y+P.SectionBandHeight
            for _,row in ipairs(group.rows) do
                K.position(row,inset,y); layoutRow(row,contentWidth)
                y=y+rowHeight
            end
            y=y+bandGap
        end
        K.arrangeScroll(view,content,available,math.max(1,self:GetHeight()-listTop-6),y)
    end

    -- Repaints from the engine; step 16 calls it on an unlock.
    function pane:Refresh()
        local earned=0
        for _,group in ipairs(groups) do
            local done=0
            for _,row in ipairs(group.rows) do
                if paintRow(row) then done=done+1 end
            end
            group.band:SetCount(L("%d of %d earned",done,#group.rows))
            earned=earned+done
        end
        count:SetText(L("%d of %d earned",earned,total))
        self:Arrange(width)
    end
    pane:SetScript("OnShow",function(self) self:Refresh() end)
    return pane
end
