-- Guild leaderboard page: one tab per ranking, a paged list of guildmates and, in the docked layouts, what is counted.
-- Only the order is shown, never a total or a place number. Reads P.GuildLeaderboard, writes nothing.
local P=WhowhoPreview
local L=P.L
local C=P.colors
local D=P.LayoutMetrics
local inset,tabHeight,rowHeight,medalSize=24,28,46,36
local nameLeft,cupRoom=14+medalSize+12,16+22+8
-- Tab caption, what is counted, and the achievement whose medallion stands for the ranking; the index is the board's.
local rankings={
    {"Friendliest","Most Friends saved in WhoWho.","friend.fellowship"},
    {"Strictest","Most players on a Personal Blacklist.","blacklist.little-black-book"},
    {"Guild watch","Most players added to the Guild Blacklist.","whowho.test-banner"},
    {"Achievers","Most WhoWho achievements.","whowho.new-chapter"},
}
-- Cup tints of places 1, 2 and 3.
local cups={C.reward,{.78,.82,.85},{.80,.52,.32}}

local function art(id)
    local entry=P.AchievementCatalog.byId[id]
    return entry and P.AchievementArt(entry.art) or nil
end

local function createRow(pane)
    local row=CreateFrame("Frame",nil,pane)
    row:SetHeight(rowHeight)
    row.fill=P.Paint(row,C.friendSelected)
    row.edge=row:CreateTexture(nil,"BORDER")
    row.edge:SetPoint("TOPLEFT"); row.edge:SetPoint("BOTTOMLEFT"); row.edge:SetWidth(3); P.SetPaletteFill(row.edge,C.copper)
    row.rule=P.Rule(row,0,rowHeight-1,0,C.rowRule)
    row.medal=row:CreateTexture(nil,"ARTWORK"); row.medal:SetSize(medalSize,medalSize); row.medal:SetPoint("LEFT",14,0)
    row.name=P.Label(row,"","name"); row.name:SetPoint("LEFT",row.medal,"RIGHT",12,0)
    row.name:SetJustifyH("LEFT"); row.name:SetWordWrap(false)
    row.you=P.Label(row,L("you"),"small",C.muted); row.you:SetPoint("LEFT",row.name,"RIGHT",8,0); row.you:SetWordWrap(false)
    row.cup=P.Glyph(row,"trophy",22,C.reward); row.cup:SetPoint("RIGHT",-16,0)
    return row
end

local function paintRow(row,entry,width)
    local own=entry.own==true
    row:SetWidth(width)
    row.medal:SetTexture(art("class."..entry.class:lower()))
    local cup=cups[entry.place]
    row.cup:SetShown(cup~=nil)
    if cup then row.cup:SetVertexColor(cup[1],cup[2],cup[3],1) end
    row.you:SetShown(own)
    row.name:SetText(P.DisplayText(entry.name))
    row.name:SetTextColor(P.NameColor(nil,true,entry.class))
    -- The name is cut before the cup's place and, on your own row, before "you".
    local room=width-nameLeft-cupRoom-(own and math.ceil(row.you:GetUnboundedStringWidth())+8 or 0)
    -- Width 0 is the natural width: only a name too long for its room gets one.
    row.name:SetWidth(math.ceil(row.name:GetUnboundedStringWidth())>room and math.max(1,room) or 0)
    row.fill:SetShown(own); row.edge:SetShown(own)
    P.Dress("leaderRow",row,own)
end

-- The right pane: the ranking's name and medallion, what it counts, and why you are missing while sharing is off.
local function createAbout(pane)
    local about=CreateFrame("Frame",nil,pane)
    P.Dress("detailPane",about,P.Paint(about,C.raised))
    P.PaneEdge(about,"LEFT")
    about.title=P.Label(about,"","record",C.text); about.title:SetJustifyH("LEFT")
    about.medal=about:CreateTexture(nil,"ARTWORK"); about.medal:SetSize(128,128); about.medal:SetPoint("TOP",0,-88)
    about.line=P.Label(about,"","body",C.body); about.line:SetJustifyH("CENTER"); about.line:SetWordWrap(true)
    about.line:SetPoint("TOP",about.medal,"BOTTOM",0,-18)
    about.rule=P.Rule(about,25,0,25)
    about.rule:ClearAllPoints(); about.rule:SetPoint("TOP",about.line,"BOTTOM",0,-18)
    about.info=P.Label(about,"","small",C.muted); about.info:SetJustifyH("CENTER"); about.info:SetWordWrap(true)
    about.info:SetPoint("TOP",about.rule,"BOTTOM",0,-14)
    about.settings=P.Button(about,L("Settings"),120,30,function(button)
        if not button:IsVisible() then return end
        local S=P.Shell
        S.SetSection("settings")
        if S.section=="settings" then S.settings:SelectTab("general") end
    end)
    P.RoundButton(about.settings)
    about.settings:SetPoint("TOP",about.info,"BOTTOM",0,-14)
    return about
end

local function paintAbout(about,ranking,docked,height,off)
    about:ClearAllPoints(); about:SetPoint("TOPRIGHT"); about:SetSize(docked,height)
    about.title:SetText(L(ranking[1])); about.title:SetWidth(docked-50)
    local line=P.FirstLine(about.title)
    local top=D.headAt(true,line,23)
    about.title:ClearAllPoints(); about.title:SetPoint("TOPLEFT",25,-top)
    P.Dress("detailHead",about,top,line,line,true)
    about.medal:SetTexture(art(ranking[3]))
    about.line:SetText(L(ranking[2])); about.line:SetWidth(docked-60)
    about.rule:SetWidth(docked-50)
    about.info:SetText(off and L("Sharing is off: you are not in the leaderboard.") or L("Only the order is shown, never the totals."))
    about.info:SetWidth(docked-60)
    about.settings:SetShown(off)
end

function P.CreateLeaderboardPane(parent)
    local pane=CreateFrame("Frame",nil,parent)
    P.Paint(pane,C.panel)
    pane.header=P.PageHeader(pane,66)
    pane.title=P.Label(pane,L("Guild"),"page")
    pane.title:SetPoint("TOPLEFT",inset,-15); pane.title:SetHeight(36); pane.title:SetJustifyV("MIDDLE")
    local tabRule=P.Rule(pane,inset,0,inset)
    P.Dress("tabRule",tabRule,6)
    local info=P.Label(pane,"","small",C.muted); info:SetJustifyH("LEFT"); info:SetWordWrap(true)
    local empty=P.Label(pane,"","body",C.muted); empty:SetJustifyH("LEFT"); empty:SetWordWrap(true)
    local about=createAbout(pane)
    local tabs,rows={},{}
    local current,page,pages,pass=1,1,1,0 -- the tab is kept for the session
    local width,pager

    local function pageBy(step)
        if not pane:IsVisible() then return end
        local target=math.max(1,math.min(pages,page+step))
        if target~=page then page=target; pane:Refresh() end
    end
    pager=P.Pager(pane,function(target) pageBy(target-page) end,function() return false end)
    pane:EnableMouseWheel(true)
    pane:SetScript("OnMouseWheel",function(_,delta)
        if delta~=0 then pageBy(delta>0 and -1 or 1) end
    end)

    for index,ranking in ipairs(rankings) do
        local tab=P.TextTab(pane,L(ranking[1]),tabHeight,function(self)
            if index==current or not self:IsVisible() then return end
            current,page=index,1
            pane:Refresh()
        end)
        tab.fullWidth=tab:GetWidth()
        tabs[index]=tab
    end
    pane.tabs,pane.rows,pane.pager,pane.about,pane.info,pane.empty=tabs,rows,pager,about,info,empty

    function pane:Refresh()
        if not width then return end
        pass=pass+1
        local mine=pass
        local board=P.GuildLeaderboard
        local status=board.status()
        local list=board.board(current) -- empty unless ready
        local off=not board.sharing()
        if mine~=pass then return end -- a read above repainted: that paint is newer

        local docked,height=P.Shell.DetailWidth(),self:GetHeight()
        local listWidth=width-docked
        local inner=listWidth-2*inset
        self.header:ClearAllPoints(); self.header:SetPoint("TOPLEFT")
        self.header:SetPoint("TOPRIGHT",self,"TOPLEFT",listWidth,0); self.header:SetHeight(66)
        -- The view switch, placed by Shell, stands under the title when the list is narrow.
        local top=D.underTitle
        if listWidth<D.guildSwitchMin then top=top+D.switchHeight+10 end

        local gap=docked>0 and 6 or 0
        local strip=-gap
        for _,tab in ipairs(tabs) do strip=strip+tab.fullWidth+gap end
        -- In the smallest window every tab gives up the same padding.
        local trim=math.max(0,math.ceil((strip-inner)/#tabs))
        local x=inset
        for i,tab in ipairs(tabs) do
            tab.selected=i==current
            tab:SetWidth(tab.fullWidth-trim)
            tab:ClearAllPoints(); tab:SetPoint("TOPLEFT",x,-top)
            P.UpdateButton(tab)
            x=x+tab:GetWidth()+gap
        end
        top=top+tabHeight
        tabRule:ClearAllPoints(); tabRule:SetPoint("TOPLEFT",inset+6,-top); tabRule:SetWidth(inner-12)
        top=top+8

        local ranking=rankings[current]
        about:SetShown(docked>0); info:SetShown(docked==0)
        if docked>0 then paintAbout(about,ranking,docked,height,off)
        else
            info:SetText(off and L("Sharing is off: you are not in the leaderboard.") or L(ranking[2]))
            info:SetWidth(inner-12); info:ClearAllPoints(); info:SetPoint("TOPLEFT",inset+6,-top)
            top=top+math.ceil(info:GetStringHeight())+8
        end

        local size=math.max(1,math.floor((height-top-P.PagerHeight-16)/rowHeight))
        pages=math.max(1,math.ceil(#list/size))
        page=math.min(page,pages)
        for i=#rows+1,size do rows[i]=createRow(self) end
        for i,row in ipairs(rows) do
            local entry=i<=size and list[(page-1)*size+i] or nil
            row:SetShown(entry~=nil)
            if entry then
                row:ClearAllPoints(); row:SetPoint("TOPLEFT",inset-6,-(top+(i-1)*rowHeight))
                paintRow(row,entry,inner+12)
            end
        end
        empty:SetShown(#list==0)
        empty:SetText(status=="no_guild" and L("You’re not in a guild. Guild sync is unavailable.")
            or status~="ready" and L("The leaderboard is unavailable.")
            -- Guild watch starts empty for everybody, whatever version guildmates run.
            or current==3 and L("Nobody here yet. Add a player to the Guild Blacklist to be the first.")
            or L("Nobody here yet. Guildmates need this version of WhoWho."))
        empty:SetWidth(inner-32); empty:ClearAllPoints(); empty:SetPoint("TOPLEFT",inset+16,-(top+25))
        pager:Place(listWidth-24-2*P.PagerHeight-pager.label:GetWidth(),8)
        pager:SetPage(page,pages)
    end

    function pane:Arrange(available)
        width=available
        if self:IsShown() then self:Refresh() end
    end
    pane:SetScript("OnShow",function(self) page=1; self:Refresh() end)
    pane:Hide() -- the first OnShow paints it
    return pane
end
