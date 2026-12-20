-- WoW Forever look, segments (view switches): the track over the page's header band and under the dividers, its rectangle, and the
-- chosen plate that fills its segment. Simulated: the draw order and the art's empty edges are the game's, seen on 18 December.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/skin_support.lua")(root,H)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function eq(a,b,msg) check(a==b,msg.." (got "..tostring(a)..", want "..tostring(b)..")") end
local rank={BACKGROUND=1,BORDER=2,ARTWORK=3,OVERLAY=4}
local function above(a,b) return rank[a.layer]*100+(a.sublevel or 0)>rank[b.layer]*100+(b.sublevel or 0) end
local function pointIs(texture,index,point,relative,x,y)
    local at=texture.points[index]
    return at and at[1]==point and at[2]==relative and at[3]==point and at[4]==x and at[5]==y
end

local p,s,e,S=K.boot(1284,{theme="forever"})
check(p.ForeverSkin.active(),"the skin runs")
local function trackOf(switch)
    local found
    for _,child in ipairs(switch.children) do if child.kind=="Texture" and child.skinOwn and child.atlas=="common-dropdown-bg" then found=child end end
    return found
end
local function dividersOf(switch)
    local list={}
    for _,child in ipairs(switch.children) do if child.kind=="Texture" and not child.skinOwn and child.layer=="BORDER" and child.width==1 then list[#list+1]=child end end
    return list
end
local function plateOf(button) return button.skinArt and button.skinArt.plate end

-- One switch: the track, its place and its order against the dividers (and the page's bands, when given).
local function trackCheck(switch,tag,bands,segments)
    local track=trackOf(switch)
    check(track~=nil,tag..": a track of ours")
    check(track.layer=="BORDER" and track.sublevel==-1 and track.parent==switch,tag..": the track is on BORDER -1")
    check(track.sliceMargins and track.sliceMargins[1]==12 and track.sliceMargins[2]==12 and track.sliceMargins[3]==12 and track.sliceMargins[4]==12,tag..": margins 12")
    check(#track.points==2 and pointIs(track,1,"TOPLEFT",switch,-7,4) and pointIs(track,2,"BOTTOMRIGHT",switch,7,-7),tag..": 7 past the sides, 4 past the top, 7 below")
    check(track.sliceMargins[2]+track.sliceMargins[4]<=switch:GetHeight()+4+7,tag..": its margins fit its height")
    local dividers=dividersOf(switch)
    eq(#dividers,segments-1,tag..": a divider between segments")
    for i,divider in ipairs(dividers) do check(above(divider,track),tag..": divider "..i.." lies over the track") end
    for i,band in ipairs(bands or {}) do check(above(track,band),tag..": the track lies over header band "..i) end
end

-- The chosen plate: one at a time, 3 past its button on every side, over the divider beside it.
local function plateCheck(switch,tag)
    local keys={}
    for key in pairs(switch.buttons) do keys[#keys+1]=key end
    table.sort(keys)
    local dividers=dividersOf(switch)
    for round=1,2 do
        for _,key in ipairs(keys) do
            switch:Paint(key)
            local shown=0
            for other,button in pairs(switch.buttons) do
                local plate=plateOf(button)
                if plate and plate:IsShown() then
                    shown=shown+1
                    eq(other,key,tag..": the plate is on the chosen segment")
                    check(plate.atlas=="Legacy-Challenge-Left-Sub-Tab-selected" and plate.sliceMargins and plate.sliceMargins[1]==14,tag..": the selected art, sliced by margins")
                    check(#plate.points==2 and pointIs(plate,1,"TOPLEFT",button,-3,3) and pointIs(plate,2,"BOTTOMRIGHT",button,3,-3),tag..": "..key..": 3 past the button on all four sides")
                    -- The dividers beside it lie inside it.
                    local left,right=button.points[1][2],button.points[1][2]+button:GetWidth()
                    for _,divider in ipairs(dividers) do
                        local x=divider.points[1][2]
                        if x+1==left or x==right then check(x>=left-3 and x+1<=right+3,tag..": "..key..": the plate covers the divider beside it") end
                    end
                end
            end
            eq(shown,1,tag..": after choosing "..key..": exactly one plate")
            -- Hover and repaint keep it so.
            for _,button in pairs(switch.buttons) do button.hovered=true; p.UpdateButton(button); button.hovered=false; p.UpdateButton(button) end
            local again=0
            for _,button in pairs(switch.buttons) do if plateOf(button) and plateOf(button):IsShown() then again=again+1 end end
            eq(again,1,tag..": after hover and repaint: still one plate")
        end
    end
end

-- Two and three segments, on a bare frame.
local U=e.UIParent
for _,items in ipairs({{{"a","A"},{"b","Bee"}},{{"a","A"},{"b","Bee"},{"c","Sea"}}}) do
    local switch=p.CreateViewSwitch(U,function() end,items)
    local tag=#items.." segments"
    trackCheck(switch,tag,nil,#items)
    plateCheck(switch,tag)
end

-- The real ones: Encounters over its three pages' header bands, and the two in Settings.
S.SetSection("encounters")
do
    local bands={S.encounters.header,S.groups.header,S.pvpGroups.header}
    for i,band in ipairs(bands) do check(band and band.layer=="BORDER" and band.sublevel==-2,"page header band "..i.." is on BORDER -2") end
    for _,pane in ipairs({S.encounters,S.groups,S.pvpGroups}) do
        eq(S.viewSwitch:GetFrameLevel(),pane:GetFrameLevel(),"the Encounters switch stands on its pages' level: only the layer orders them")
    end
    trackCheck(S.viewSwitch,"Encounters switch",bands,3)
    plateCheck(S.viewSwitch,"Encounters switch")
end
S.SetSection("settings")
for _,tab in ipairs({"alerts","friends","encounters","changelog","general","transfer"}) do S.settingsTabs[tab]:Click() end
local seen={theme=0,other=0}
for _,node in ipairs(s.nodes) do
    if node.kind=="Frame" and node.buttons and node~=S.viewSwitch and trackOf(node) then
        local segments=0
        for _ in pairs(node.buttons) do segments=segments+1 end
        local kind=node.buttons.forever and "theme" or "other"
        seen[kind]=seen[kind]+1
        trackCheck(node,"Settings switch "..kind.." "..seen[kind],nil,segments)
        plateCheck(node,"Settings switch "..kind.." "..seen[kind])
    end
end
check(seen.theme==1 and seen.other>=1,"the Settings tour met the Theme switch and the record-after switch ("..seen.theme..", "..seen.other..")")

print(("RESULT skin segments %d passed"):format(count))
