-- The segment's place at the plan's widths, in both languages: it touches nothing, rows and pager stay in their area.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/battlenet_support.lua")(root,H)
local check,eq=K.check,K.eq

local function anchor(frame) local p=frame.points[#frame.points]; return p[1],p[2],p[3],p[4],p[5] end

for _,language in ipairs({"enUS","frFR","deDE"}) do
    -- Window widths; the viewport adds the 24 px margin.
    for _,window in ipairs({472,951,952,1131,1132,1260}) do
        local tag=language.." "..window..": "
        local friends={}
        for i=1,9 do friends[i]=K.friend("Friend Number"..string.char(64+i)) end
        local W=K.world({friends=friends,language=language,width=window+24})
        -- The harness draws text wider than the addon's fonts; half the size per character is nearer NotoSans and still not narrower.
        local methods=getmetatable(W.e.UIParent).__index
        local function textWidth(self)
            local _,size=self:GetFont()
            local _,count=self:GetText():gsub("[^\128-\191]","")
            return count*size*.5
        end
        methods.GetStringWidth,methods.GetUnboundedStringWidth=textWidth,textWidth
        for i=1,115 do W.save("Saved Pal"..string.char(65+math.floor(i/26))..string.char(97+i%26),"friend") end
        local S=W.open()
        eq(S.window:GetWidth(),window,tag.."window width")
        W.view("all")
        S.searchBox:SetText("number")
        eq(S.count:GetText(),W.p.L("%d of %d friends",9,124),tag.."the longest kind of count")
        local switch,list=S.friendsSwitch,S.list
        local width=list:GetWidth()
        check(switch:IsShown(),tag.."segment")
        eq(switch:GetHeight(),26,tag.."its height")
        check(switch:GetWidth()<=width-48,tag.."fits the list: "..switch:GetWidth())

        -- Title band boxes, in list coordinates (y grows down).
        local titleRight=select(2,anchor(S.pageTitle))+S.pageTitle:GetUnboundedStringWidth()
        local band=S.rosterHeader:GetHeight()
        local point,to,relative,x,y=anchor(switch)
        if width>=680 then
            eq(point,"RIGHT",tag.."in the title band")
            check(to==S.refreshButton and relative=="LEFT" and x<=-8 and x>=-12,tag.."8 to 12 px left of Refresh")
            check((y or 0)==0,tag.."on Refresh's row")
            local addLeft=width-24-S.addButton:GetWidth()
            local left=addLeft-8-S.refreshButton:GetWidth()+x-switch:GetWidth()
            local countRight=titleRight+16+S.count:GetStringWidth()
            check(left>=countRight+4,tag.."clear of title and count: "..left.." vs "..countRight)
        else
            eq(point,"TOPLEFT",tag.."on its own line")
            eq(to,24,tag.."aligned with the search box")
            local top=-relative
            check(top>=band,tag.."under the title band")
            local searchTop=-S.searchBox.points[#S.searchBox.points][3]
            check(searchTop>=top+switch:GetHeight()+4,tag.."the search box moves down")
            if S.refreshButton.points[#S.refreshButton.points][1]=="TOPLEFT" then
                check(top>=-S.refreshButton.points[#S.refreshButton.points][3]+S.refreshButton:GetHeight(),tag.."under the lowered Refresh")
            end
        end

        -- Rows stay above the pager.
        local rows=W.rows()
        check(#rows>0,tag.."rows")
        local last=rows[#rows]
        check(-last.points[#last.points][3]+last:GetHeight()<=S.rowsBottom,tag.."rows stay in their area")
        check(S.rowsBottom<=list:GetHeight()-30,tag.."above the pager")

        -- The segment leaves with Battle.net and the list moves back up.
        local searchTop=-S.searchBox.points[#S.searchBox.points][3]
        W.client.connected=false; W.events("BN_DISCONNECTED")
        check(not switch:IsShown(),tag.."gone")
        local now=-S.searchBox.points[#S.searchBox.points][3]
        if width>=680 then eq(now,searchTop,tag.."band layout unchanged") else eq(now,searchTop-36,tag.."moved back up") end
    end
end

K.done("battlenet-page-layout")
