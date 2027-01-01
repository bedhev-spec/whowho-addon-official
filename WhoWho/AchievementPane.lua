-- Achievements page: title with the earned count, then one scrolling list with a foldable band per
-- section, a row per achievement and a placeholder row after each section. Reads the catalog and
-- the engine; writes nothing.
local P=WhowhoPreview
local L=P.L
local C=P.colors
local K=P.SettingsControls
local Catalog,Engine=P.AchievementCatalog,P.Achievements
local inset,listTop,bandGap=24,72,14
-- 8 px above and below the 64 px medallion; the rule line may wrap to two 12 px lines beside it.
local rowHeight,medalSize,statusMin=80,64,112
local textLeft=8+medalSize+12
local dim=.62
local sections={{"whowho","WhoWho"},{"classes","Classes"},{"friends","Friends"},{"blacklist","Blacklist"}}

local function artPath(art) return P.media.."Achievement-"..(art:gsub("/","-"))..".tga" end
P.AchievementArt=artPath -- the leaderboard page shows the same medallions

local function earnedText(at)
    local date=type(at)=="number" and P.FormatDate(at)
    date=type(date)=="string" and date:match("^%S+")
    return date and L("Earned · %s",date) or L("Earned")
end

-- Medallion; unearned rows are desaturated and dimmed.
local function createMedal(row)
    local medal=CreateFrame("Frame",nil,row)
    medal:SetSize(medalSize,medalSize); medal:SetPoint("TOPLEFT",8,-8)
    medal.art=medal:CreateTexture(nil,"ARTWORK"); medal.art:SetAllPoints()
    return medal
end

-- A list row with its rule line; the title is optional (placeholders have only a line).
local function newRow(parent,title,line,lineRole,maxLine)
    local row=CreateFrame("Frame",nil,parent)
    row.maxLine=maxLine
    if title then
        row.title=P.Label(row,title,"body")
        P.FontSize(row.title,16,"brand")
        row.title:SetJustifyH("LEFT"); row.title:SetWordWrap(false)
    end
    row.line=P.Label(row,line,lineRole,C.muted)
    row.line:SetJustifyH("LEFT"); row.line:SetJustifyV("TOP"); row.line:SetWordWrap(true)
    row.rule=P.Rule(row,6,rowHeight-1,6,C.rowRule)
    return row
end

local function createRow(parent,entry)
    local row=newRow(parent,L(entry.title),L(entry.line),"meta",32)
    row.entry=entry
    row.medal=createMedal(row)
    row.medal.art:SetTexture(artPath(entry.art))
    row.status=P.Label(row,"","meta",C.muted)
    row.status:SetJustifyH("RIGHT"); row.status:SetWordWrap(false)
    row.track=row:CreateTexture(nil,"ARTWORK"); row.track:SetHeight(6); P.SetPaletteFill(row.track,C.controlTrack)
    row.fill=row:CreateTexture(nil,"OVERLAY"); row.fill:SetHeight(6); P.SetPaletteFill(row.fill,C.copper)
    -- The hover text repeats the full title and rule, which a narrow row may cut.
    row:EnableMouse(true)
    row:SetScript("OnEnter",function(self) P.ShowTooltip(self,L(entry.title).."\n"..L(entry.line),"ANCHOR_CURSOR") end)
    row:SetScript("OnLeave",P.HideTooltip)
    row:SetScript("OnHide",P.HideTooltip)
    return row
end

-- Placeholder row: a dashed circle holding glyph ("+" or "?"), a title (optional) and a line.
local function createNote(parent,glyph,title,line)
    local row=newRow(parent,title,line,title and "meta" or "small",title and 32 or 34)
    local circle=CreateFrame("Frame",nil,row)
    circle:SetSize(medalSize,medalSize); circle:SetPoint("TOPLEFT",8,-8)
    local ring=circle:CreateTexture(nil,"ARTWORK")
    ring:SetAllPoints(); ring:SetTexture(P.media.."LedgerRing.tga")
    P.SetPaletteTint(ring,C.controlBorder)
    local mark=P.Label(circle,glyph,glyph=="?" and "section" or "record",C.muted)
    mark:SetPoint("CENTER")
    -- First paint can beat the font load: redraw the glyph each time the circle is shown.
    circle:SetScript("OnShow",function() mark:SetText(""); mark:SetText(glyph) end)
    row.circle=circle
    return row
end

-- Colour, bar and status text from the engine state; true when the row is earned.
local function paintRow(row)
    local state,a,b=Engine.state(row.entry.id)
    local earned,progress,locked=state=="earned",state=="progress",state~="earned" and state~="progress"
    local art=row.medal.art
    art:SetDesaturated(not earned)
    local shade=locked and dim or 1
    art:SetVertexColor(shade,shade,shade,1)
    P.SetPaletteText(row.title,earned and C.text or C.body)
    local text,color=L("Not earned yet"),C.muted
    if earned then text,color=earnedText(a),C.favorite
    elseif progress then text=L("In progress · %d/%d",a,b) end
    row.status:SetText(text); P.SetPaletteText(row.status,color)
    row.fraction=progress and math.max(0,math.min(1,a/b)) or nil
    row.track:SetShown(progress); row.fill:SetShown(progress)
    P.Dress("achievementPaint",row,earned,progress)
    return earned
end

-- Title and rule line, centred as one block beside the medallion.
local function layoutText(row,textWidth)
    row.textWidth,row.textLeft=textWidth,textLeft
    row.line:SetWidth(textWidth)
    row.line:SetHeight(0) -- a pinned height would clip the measure when the row relays out
    local lineHeight=math.min(row.maxLine,math.ceil(row.line:GetStringHeight()))
    row.line:SetHeight(lineHeight)
    local titleHeight=row.title and 24 or 0
    local top=math.floor((rowHeight-titleHeight-lineHeight)/2)
    if row.title then
        row.title:SetSize(textWidth,22)
        row.title:ClearAllPoints(); row.title:SetPoint("TOPLEFT",textLeft,-top)
    end
    row.line:ClearAllPoints(); row.line:SetPoint("TOPLEFT",textLeft,-(top+titleHeight))
end

-- Sizes one row: the status column keeps its full width; the title shortens and the line wraps.
local function layoutRow(row,width)
    row:SetSize(width,rowHeight)
    local statusWidth=math.max(statusMin,math.ceil(row.status:GetUnboundedStringWidth()))
    row.statusWidth=statusWidth
    layoutText(row,math.max(1,width-textLeft-statusWidth-24))
    row.status:SetSize(statusWidth,16)
    row.status:ClearAllPoints(); row.status:SetPoint("TOPRIGHT",-12,-(row.fraction and 38 or 32))
    row.track:ClearAllPoints(); row.track:SetPoint("TOPRIGHT",-12,-27); row.track:SetWidth(statusWidth)
    row.fill:ClearAllPoints(); row.fill:SetPoint("TOPLEFT",row.track,"TOPLEFT",0,0)
    row.fill:SetWidth(math.max(1,math.floor(statusWidth*(row.fraction or 0))))
    P.Dress("achievementRow",row,width)
end

local function layoutNote(row,width)
    row:SetSize(width,rowHeight)
    layoutText(row,math.max(1,width-textLeft-12))
    P.Dress("achievementRow",row,width)
end

-- Chevron and caption of a foldable band; the count stays visible while folded.
local function createBand(parent,name,toggle)
    local band=P.SectionBand(parent)
    band:SetCaption(L(name))
    if toggle then
        band.chevron=P.Glyph(band,"chevronDown",16,C.muted)
        band.chevron:SetPoint("LEFT",6,0)
        local hit=CreateFrame("Button",nil,band)
        hit:SetAllPoints(); hit:SetScript("OnClick",toggle)
        local lit=false
        hit:SetScript("OnEnter",function() lit=true; P.SetPaletteFill(band.fill,C.hover); P.Dress("bandHover",band,true) end)
        -- OnLeave is not always delivered when the window hides under the pointer.
        local function unlight() if lit then lit=false; P.SetPaletteFill(band.fill,C.noteInset); P.Dress("bandHover",band,false) end end
        hit:SetScript("OnLeave",unlight)
        hit:SetScript("OnHide",unlight)
        band.hit=hit
    end
    return band
end

local function setBandCount(band,text)
    band:SetCount(text)
    if band.chevron then
        band.caption:ClearAllPoints()
        band.caption:SetPoint("LEFT",28,0); band.caption:SetPoint("RIGHT",band.count,"LEFT",-8,0)
    end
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
    local width,folded=0,{} -- folds last for the session only
    local arrange
    -- A pending row waits on a signal: it is neither built nor counted; placeholders never count.
    local groups={}
    -- A hidden row (never earnable for this player) is skipped like a pending one; read on each paint.
    local function isHidden(id)
        local hidden=P.Achievements and P.Achievements.hidden
        return hidden~=nil and hidden(id)==true
    end
    for _,section in ipairs(sections) do
        local key,name=section[1],section[2]
        local group={key=key,rows={}}
        group.band=createBand(content,name,function()
            folded[key]=not folded[key]
            arrange()
        end)
        group.note=createNote(content,"+",nil,L("More %s achievements to come",L(name)))
        for _,entry in ipairs(Catalog.list) do
            if entry.section==key and not entry.pending then
                group.rows[#group.rows+1]=createRow(content,entry)
            end
        end
        groups[#groups+1]=group
    end
    local soon=createBand(content,"Coming soon")
    soon:SetCount(nil)
    local soonRow=createNote(content,"?",L("New sections"),L("New sections and achievements arrive with future updates."))

    function arrange()
        local contentWidth=math.max(1,width-2*inset)
        local y=8
        for _,group in ipairs(groups) do
            local open=not folded[group.key]
            K.position(group.band,inset,y); group.band:SetWidth(contentWidth)
            P.SetGlyph(group.band.chevron,open and "chevronDown" or "chevronRight",C.muted)
            y=y+P.SectionBandHeight
            for _,row in ipairs(group.rows) do
                local shown=open and not row.skipped
                row:SetShown(shown)
                if shown then K.position(row,inset,y); layoutRow(row,contentWidth); y=y+rowHeight+P.LayoutMetrics.rowGap end
            end
            group.note:SetShown(open)
            if open then K.position(group.note,inset,y); layoutNote(group.note,contentWidth); y=y+rowHeight+P.LayoutMetrics.rowGap end
            y=y+bandGap
        end
        K.position(soon,inset,y); soon:SetWidth(contentWidth)
        y=y+P.SectionBandHeight
        K.position(soonRow,inset,y); layoutNote(soonRow,contentWidth)
        K.arrangeScroll(view,content,width,math.max(1,pane:GetHeight()-listTop-6),y+rowHeight+P.LayoutMetrics.rowGap+bandGap)
    end

    -- Repaints from the engine; step 16 calls it on an unlock.
    local function paint()
        local earned,total=0,0
        for _,group in ipairs(groups) do
            local done,n=0,0
            for _,row in ipairs(group.rows) do
                row.skipped=isHidden(row.entry.id)
                if not row.skipped then
                    n=n+1
                    if paintRow(row) then done=done+1 end
                end
            end
            setBandCount(group.band,L("%d of %d earned",done,n))
            earned=earned+done; total=total+n
        end
        count:SetText(L("%d of %d earned",earned,total))
    end
    function pane:Refresh() paint(); arrange() end
    -- A resize repaints too, so the status text is measured at its final font.
    function pane:Arrange(available)
        width=available
        if self:IsShown() then paint() end
        arrange()
    end
    pane:SetScript("OnShow",function(self) self:Refresh() end)
    return pane
end
