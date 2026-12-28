-- Achievement cards in the WoW Forever look: card, band, text, bar and the order they are drawn in. Simulated.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/skin_support.lua")(root,H)
local unpack=table.unpack or unpack
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function eq(a,b,msg) check(a==b,msg.." (got "..tostring(a)..", want "..tostring(b)..")") end
local function near(a,b,limit) return math.abs(a-b)<=(limit or 1e-6) end

local function lin(v) return v<=.03928 and v/12.92 or ((v+.055)/1.055)^2.4 end
local function lum(c) return .2126*lin(c[1])+.7152*lin(c[2])+.0722*lin(c[3]) end
local function hex(h) return {tonumber(h:sub(1,2),16)/255,tonumber(h:sub(3,4),16)/255,tonumber(h:sub(5,6),16)/255} end
-- The lightest fills the text can stand on (measured on the client's art: card 2E241D, band 16332F).
local floor=math.max(lum(hex("2E241D")),lum(hex("16332F")))
local function contrast(c) return (lum(c)+.05)/(floor+.05) end
local layers={BACKGROUND=1,BORDER=2,ARTWORK=3,OVERLAY=4}
local function rank(t) return layers[t.layer]*100+(t.sublevel or 0) end

-- The rows of the page: achievements, then the placeholders.
local function rows(pane)
    local list,notes={},{}
    for _,child in ipairs(pane.content.children) do
        if child.skinRow then table.insert(child.entry and list or notes,child) end
    end
    return list,notes
end

local width_of={1284,1054,724}
for _,width in ipairs(width_of) do
    for _,language in ipairs({"enUS","frFR","deDE"}) do
        local tag=width.." "..language
        local p,_,_,S=K.boot(width,{theme="forever"},nil,language)
        S.SetSection("achievements")
        local pane=S.achievements
        local list,notes=rows(pane)
        check(#list>=10 and #notes>=2,tag..": the page has its rows ("..#list.." and "..#notes..")")
        local states=0
        for _,row in ipairs(list) do
            if row:IsShown() then
                local piece=row.skinRow
                local W=row:GetWidth()
                local state=p.Achievements.state(row.entry.id)
                local earned,progress=state=="earned",state=="progress"
                local label=tag.." "..row.entry.id.." ("..tostring(state)..")"
                -- Card: one stretched piece, 1 px in at the top and bottom, corners whole.
                eq(piece.card.atlas,earned and "Legacy-Challenge-Cards" or "Legacy-Challenge-Cards-Disable",label..": the card")
                local one,two=piece.card.points[1],piece.card.points[2]
                check(one[1]=="TOPLEFT" and one[2]==row and one[4]==0 and one[5]==-1 and two[1]=="BOTTOMRIGHT" and two[4]==0 and two[5]==1,label..": 1 px in at the top and bottom")
                local m=piece.card.sliceMargins
                check(m and m[1]==12 and m[2]==12 and m[3]==12 and m[4]==12,label..": the frame's 12 px corners")
                check(m[2]+m[4]<=row:GetHeight()-2 and m[1]+m[3]<=W,label..": the margins fit the card")
                check(not piece.card.dressed and piece.card.skinOwn,label..": the card is ours")
                -- Band: 4 to 34, the ribbon and its mirror.
                local l,r=piece.band.left,piece.band.right
                eq(l.atlas,earned and "Legacy-Challenge-Cards-Ribbon-Blue" or "Legacy-Challenge-Cards-Ribbon-Blue-Disable",label..": the band")
                eq(r.atlas,l.atlas,label..": both halves are one art")
                check(l.points[1][5]==-4 and l:GetHeight()==30 and r:GetHeight()==30 and l.points[2][3]=="TOP" and r.points[1][3]=="TOP",label..": from 4 to 34, meeting in the middle")
                -- The art's empty edge is cut (2 art px on every side) and the halves reach the card's 3 px bronze.
                local u,v=K.cut(l.atlas)
                local function cut(half,from,to) return half.texCoord and near(half.texCoord[1],from) and near(half.texCoord[2],to) and near(half.texCoord[3],v) and near(half.texCoord[4],1-v) end
                check(cut(l,u,.5) and cut(r,.5,u),label..": the halves are cut by 2 art px, the right one mirrored")
                check(l.points[1][1]=="TOPLEFT" and l.points[1][4]==3 and r.points[2][1]=="TOPRIGHT" and r.points[2][4]==-3,label..": the band starts 3 px inside the card on both sides")
                -- Title and status centred in the band (centre 19); the title stops before the status.
                local title=row.title.points[#row.title.points]
                check(title[1]=="TOPLEFT" and title[4]==84 and title[5]==-8 and row.title:GetHeight()==22,label..": the title at its left, 22 high from 8")
                local status=row.status.points[#row.status.points]
                check(status[1]=="TOPRIGHT" and status[2]==-14 and status[3]==-11 and row.status:GetHeight()==16,label..": the status 14 px from the right, centred in the band")
                local titleRight=84+row.title:GetWidth()
                local statusLeft=W-14-row.statusWidth
                check(titleRight<=statusLeft-4,label..": the title ends before the status ("..titleRight.." vs "..statusLeft..")")
                check(row.status:GetUnboundedStringWidth()<=row.statusWidth,label..": the whole status fits its column")
                -- The rule line: centred at 55, at most two lines, ending before the bar's frame.
                local line=row.line.points[#row.line.points]
                check(row.line:GetHeight()<=32 and near(-line[5]+row.line:GetHeight()/2,55,.5),label..": the rule line is centred at 55")
                check(-line[5]>=34,label..": under the band")
                local lineRight=84+row.line:GetWidth()
                -- Bar.
                for _,part in ipairs({"ground","bar","light","frame"}) do eq(piece[part]:IsShown(),progress,label..": the bar's "..part.." shows only in progress") end
                if progress then
                    local ground,bar,frame=piece.ground,piece.bar,piece.frame
                    check(ground.atlas=="Legacy-Progressbar-BG" and bar.atlas=="Legacy-Progressbar-Fill" and frame.atlas=="Legacy-Progressbar-Frame",label..": the bar's art")
                    check(ground:GetWidth()==117 and ground:GetHeight()==12 and ground.points[1][4]==-14 and ground.points[1][5]==-49,label..": 117x12, 14 px from the right, centred at 55")
                    local a,b=frame.points[1],frame.points[2]
                    check(a[2]==ground and a[4]==-8 and a[5]==7 and b[2]==ground and b[4]==8 and b[5]==-10,label..": the frame 8 px out at the sides, 7 above, 10 below")
                    local frameLeft=W-14-117-8
                    check(lineRight<=frameLeft-8,label..": the text ends 8 px before the bar's frame ("..lineRight.." vs "..frameLeft..")")
                    check(bar:GetWidth()==math.max(1,math.floor(117*row.fraction)) and bar.texCoord[2]==math.max(.01,row.fraction),label..": the fill is cut, not squeezed")
                    check(bar.desaturated==true and bar.vertexColor[1]==1 and bar.vertexColor[2]==.78 and bar.vertexColor[3]==.2,label..": the fill is gold: the art desaturated and tinted")
                    -- The same fill once more, added: a tint alone only darkens the desaturated green.
                    local light=piece.light
                    check(light:IsShown() and light.SetBlendModeArgs and light.SetBlendModeArgs[1]=="ADD",label..": the light is shown and additive")
                    check(light.atlas==bar.atlas and light:GetWidth()==bar:GetWidth() and light:GetHeight()==bar:GetHeight() and light.texCoord[2]==bar.texCoord[2] and light.texCoord[4]==bar.texCoord[4],label..": the light has the fill's art, size and cut")
                    check(light.desaturated==bar.desaturated and light.vertexColor[1]==bar.vertexColor[1] and light.vertexColor[2]==bar.vertexColor[2] and light.vertexColor[3]==bar.vertexColor[3],label..": and its tint")
                    check(rank(bar)<rank(light) and rank(light)<rank(piece.frame),label..": the light lies between the fill and the frame")
                else
                    check(lineRight<=W-14,label..": the rule line stays in the row")
                end
                -- Text: white when earned or in progress, else A8997F; contrast against the lightest fill.
                local want=(earned or progress) and {1,1,1} or hex("A8997F")
                -- The status keeps today's colours: gold when earned, muted otherwise.
                local statusWant=earned and p.colors.favorite or p.colors.muted
                local sc=row.status.textColor
                check(near(sc[1],statusWant[1],1e-3) and near(sc[2],statusWant[2],1e-3) and near(sc[3],statusWant[3],1e-3),label..": the status ink is "..(earned and "gold" or "muted"))
                check(contrast(sc)>=4.5,label..": the status keeps 4.5:1 ("..string.format("%.2f",contrast(sc))..")")
                for _,field in ipairs({"title","line"}) do
                    local c=row[field].textColor
                    check(near(c[1],want[1],1e-3) and near(c[2],want[2],1e-3) and near(c[3],want[3],1e-3),label..": the "..field.." ink")
                    check(contrast(c)>=4.5,label..": the "..field.." keeps 4.5:1 ("..string.format("%.2f",contrast(c))..")")
                end
                -- Draw order on the row's own level: card, band, bar ground, fill, frame, then the text; the medal is a frame above.
                local order={piece.card,l,piece.ground,piece.bar,piece.light,piece.frame}
                for i=2,#order do check(rank(order[i])>rank(order[i-1]),label..": piece "..i.." is drawn after piece "..(i-1)) end
                check(rank(r)==rank(l),label..": the two halves share a layer")
                for _,field in ipairs({"title","status","line"}) do check(rank(row[field])>rank(piece.frame),label..": the "..field.." is drawn over the bar") end
                check(row.medal:GetFrameLevel()>row:GetFrameLevel(),label..": the medal is a frame above the row")
                check(row.rule.dressed and row.rule.SetAlphaArgs[1]==0 and row.track.dressed and row.fill.dressed,label..": the row rule and the old bar are hidden")
                states=states+1
            end
        end
        check(states>=5,tag..": rows were read ("..states..")")
        -- The placeholders: the grey card, no band, today's place for the text.
        local titled=0
        for _,row in ipairs(notes) do
            if row:IsShown() then
                -- Its title, when it has one, and its rule line both have the dim ink.
                for _,field in ipairs({"title","line"}) do
                    if row[field] then
                        if field=="title" then titled=titled+1 end
                        local ink=row[field].textColor
                        check(near(ink[1],hex("A8997F")[1],1e-3) and near(ink[2],hex("A8997F")[2],1e-3) and near(ink[3],hex("A8997F")[3],1e-3),tag..": a placeholder's "..field.." has the dim ink")
                    end
                end
                check(row.skinRow.card.atlas=="Legacy-Challenge-Cards-Disable" and row.skinRow.band==nil and row.skinRow.bar==nil,tag..": a placeholder has the grey card and no band")
                local c=row.line.textColor
                check(near(c[1],hex("A8997F")[1],1e-3) and contrast(c)>=4.5,tag..": and grey ink that reads")
            end
        end
        check(titled>=1,tag..": a placeholder with a title was read")
        -- Every state of one row, whatever the engine says: earned, in progress, neither.
        do
            local row=list[1]
            local piece=row.skinRow
            for _,case in ipairs({{true,false,"Legacy-Challenge-Cards","Legacy-Challenge-Cards-Ribbon-Blue"},{false,true,"Legacy-Challenge-Cards-Disable","Legacy-Challenge-Cards-Ribbon-Blue-Disable"},{false,false,"Legacy-Challenge-Cards-Disable","Legacy-Challenge-Cards-Ribbon-Blue-Disable"}}) do
                row.fraction=case[2] and .5 or nil
                p.Dress("achievementPaint",row,case[1],case[2])
                p.Dress("achievementRow",row,row:GetWidth())
                eq(piece.card.atlas,case[3],tag..": the card of state "..tostring(case[1])..tostring(case[2]))
                eq(piece.band.left.atlas,case[4],tag..": the band of that state")
                -- SetAtlas resets the coordinates: the cut follows the art.
                local u,v=K.cut(case[4])
                local tc=piece.band.left.texCoord; local rc=piece.band.right.texCoord
                check(near(tc[1],u) and near(tc[2],.5) and near(tc[3],v) and near(tc[4],1-v) and near(rc[1],.5) and near(rc[2],u) and near(rc[3],v) and near(rc[4],1-v),tag..": the cut stays after the state changes")
                eq(piece.bar:IsShown(),case[2],tag..": the bar of that state")
                if case[2] then eq(piece.bar:GetWidth(),58,tag..": half a bar") end
                eq(piece.light:IsShown(),case[2],tag..": the light follows the bar")
                if case[2] then eq(piece.light:GetWidth(),piece.bar:GetWidth(),tag..": and its size") end
            end
        end
        -- The light and the fill stay one piece at several fractions.
        do
            local row=list[1]
            local piece=row.skinRow
            for _,fraction in ipairs({0,.05,.33,.5,.99,1}) do
                row.fraction=fraction
                p.Dress("achievementPaint",row,false,true)
                p.Dress("achievementRow",row,row:GetWidth())
                local bar,light=piece.bar,piece.light
                check(light:GetWidth()==bar:GetWidth() and light:GetHeight()==bar:GetHeight() and light.texCoord[2]==bar.texCoord[2] and light.points[1][2]==bar.points[1][2] and light.points[1][1]==bar.points[1][1],tag..": the light follows the fill at "..fraction)
                check(light.atlas==bar.atlas and light.desaturated==bar.desaturated and light.vertexColor[2]==bar.vertexColor[2],tag..": with its art and tint at "..fraction)
                -- An empty bar is never 0 wide or cut to nothing.
                check(bar:GetWidth()>=1 and light:GetWidth()>=1,tag..": the fill is at least 1 px wide at "..fraction)
                check(bar.texCoord[2]>=.01 and light.texCoord[2]>=.01,tag..": and its cut is at least .01 at "..fraction)
            end
        end
        -- Two more units under every card: the pitch is 82, the scroll range holds the last placeholder, folding closes the gap.
        do
            local function top(widget) return -widget.points[#widget.points][3] end
            local shown={}
            for _,child in ipairs(pane.content.children) do
                if child.skinRow and child:IsShown() then shown[#shown+1]=child end
            end
            table.sort(shown,function(a,b) return top(a)<top(b) end)
            local pitched=0
            for i=2,#shown do
                local a,b=shown[i-1],shown[i]
                if a.entry and b.entry and a.entry.section==b.entry.section then
                    eq(top(b)-top(a),82,tag..": achievements are 82 apart"); pitched=pitched+1
                end
            end
            check(pitched>=5,tag..": pitches were read ("..pitched..")")
            local lastOfFirst
            for _,row in ipairs(shown) do if row.entry and row.entry.section==list[1].entry.section then lastOfFirst=row end end
            eq(top(notes[1])-top(lastOfFirst),82,tag..": the placeholder is 82 under the last achievement")
            local last=shown[#shown]
            eq(pane.content:GetHeight(),top(last)+80+2+14,tag..": the scroll range ends 2 px under the last placeholder, then the band gap")
            -- A hidden achievement takes no room, so no gap either: the rows around it are 82 apart.
            do
                local original=p.Achievements.hidden
                local skipped=list[2]
                p.Achievements.hidden=function(id) return id==skipped.entry.id end
                pane:Refresh()
                check(not skipped:IsShown(),tag..": the hidden achievement is skipped")
                eq(top(list[3])-top(list[1]),82,tag..": a hidden achievement leaves no gap")
                p.Achievements.hidden=original
                pane:Refresh()
                check(skipped:IsShown() and top(list[3])-top(list[1])==164,tag..": and the rows are back")
            end
            local bands={}
            for _,child in ipairs(pane.content.children) do if child.hit then bands[#bands+1]=child end end
            table.sort(bands,function(a,b) return top(a)<top(b) end)
            eq(top(bands[2])-top(notes[1]),80+2+14,tag..": the next band is 2 px lower, under the placeholder's gap")
            local first=list[1]
            local before=top(notes[1])
            local group
            for _,child in ipairs(pane.content.children) do if child.hit then group=child; break end end
            group.hit:Click()
            check(not first:IsShown() and not notes[1]:IsShown(),tag..": folding hides the rows and the note")
            group.hit:Click()
            check(first:IsShown() and top(notes[1])==before,tag..": unfolding puts the rows back where they were")
        end
        -- A folding band lights under the pointer, goes dark on leave and on hide, and keeps one glow.
        do
            local band
            for _,child in ipairs(pane.content.children) do if child.hit then band=child; break end end
            local function glows()
                local n,shown=0,0
                for _,node in ipairs(band.children) do
                    if node.kind=="Texture" and node.skinOwn and node.atlas=="common-button-list-collapseExpand" and node.blendMode~=nil then n=n+1 end
                    if node.kind=="Texture" and node.skinOwn and node.shown and node.atlas=="common-button-list-collapseExpand" and node.SetBlendModeArgs and node.SetBlendModeArgs[1]=="ADD" then shown=shown+1 end
                end
                return n,shown
            end
            local _,lit0=glows()
            eq(lit0,0,tag..": a band at rest has no glow")
            for _=1,5 do band.hit.scripts.OnEnter(band.hit) end
            local _,lit1=glows()
            eq(lit1,1,tag..": the band lights on enter")
            local glow=band.skinGlow
            check(glow.SetBlendModeArgs and glow.SetBlendModeArgs[1]=="ADD" and glow.SetAlphaArgs and glow.SetAlphaArgs[1]==.35 and glow.sliceMargins and glow.sliceMargins[1]==12 and glow.sliceMargins[2]==10 and glow.allPoints==band,tag..": an additive plate with the band's margins")
            band.hit.scripts.OnLeave(band.hit)
            eq(select(2,glows()),0,tag..": and goes dark on leave")
            band.hit.scripts.OnEnter(band.hit); band.hit.scripts.OnHide(band.hit)
            eq(select(2,glows()),0,tag..": and when the window hides under the pointer")
            local plates=0
            for _,node in ipairs(band.children) do if node.skinOwn and node.atlas=="common-button-list-collapseExpand" then plates=plates+1 end end
            eq(plates,2,tag..": the plate and one glow, however often the pointer came")
            check(band.skinGlow==glow,tag..": the same glow")
        end
        -- Folding hides the rows and shows them again; repainting adds no pieces; the hover tooltip stays.
        do
            local row=list[1]
            local pieces=#row.children+#row.skinRow.card.parent.children
            local band
            for _,child in ipairs(pane.content.children) do if child.hit then band=child; break end end
            band.hit:Click()
            check(not row:IsShown(),tag..": folding hides the rows")
            band.hit:Click()
            check(row:IsShown(),tag..": and unfolding shows them")
            pane:Refresh(); pane:Arrange(pane:GetWidth())
            eq(#row.children+#row.skinRow.card.parent.children,pieces,tag..": repainting adds no pieces")
            check(row.scripts.OnEnter~=nil and row.scripts.OnLeave~=nil,tag..": the hover tooltip stays")
        end
    end
end

print(("RESULT skin achievements %d passed"):format(count))
