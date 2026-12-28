-- WoW Forever look, controls: fields, checks and radios, setting rows, sliders, scroll bars, dialogs and the filter menu. Simulated.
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
local function near(a,b) return math.abs(a-b)<1e-6 end
local function colorIs(color,hex)
    if not color then return false end
    for i=1,3 do if not near(color[i],tonumber(hex:sub(i*2-1,i*2),16)/255) then return false end end
    return true
end
local function hidden(texture) return texture.dressed==true and texture.SetAlphaArgs and texture.SetAlphaArgs[1]==0 end
local function blend(t) return t.SetBlendModeArgs and t.SetBlendModeArgs[1] end
local function alpha(t) return t.SetAlphaArgs and t.SetAlphaArgs[1] end
local function grey(t,v) return t.vertexColor and near(t.vertexColor[1],v) and near(t.vertexColor[2],v) and near(t.vertexColor[3],v) and t.vertexColor[4]==1 end
local function sliceIs(t,a,b,c,d) return t.sliceMargins and t.sliceMargins[1]==a and t.sliceMargins[2]==b and t.sliceMargins[3]==c and t.sliceMargins[4]==d and #t.sliceMargins==4 end
-- Our own textures directly on a frame, in creation order.
local function ours(frame)
    local list={}
    for _,child in ipairs(frame.children) do if child.kind=="Texture" and child.skinOwn then list[#list+1]=child end end
    return list
end
-- A texture is anchored to a frame (or texture) by this point.
local function pointIs(texture,index,point,relative,relativePoint,x,y)
    local at=texture.points[index]
    return at and at[1]==point and at[2]==relative and at[3]==(relativePoint or point) and (at[4] or 0)==(x or 0) and (at[5] or 0)==(y or 0)
end
local rank={BACKGROUND=1,BORDER=2,ARTWORK=3,OVERLAY=4}
local function above(a,b) return rank[a.layer]*100+(a.sublevel or 0)>rank[b.layer]*100+(b.sublevel or 0) end

local fieldArt={"common-search-border-left","common-search-border-middle","common-search-border-right"}
local grooveArt={"Minimal_SliderBar_Left","_Minimal_SliderBar_Middle","Minimal_SliderBar_Right"}
local trackArt={"minimal-scrollbar-track-top","!minimal-scrollbar-track-middle","minimal-scrollbar-track-bottom"}
local thumbArt={"minimal-scrollbar-small-thumb-top","minimal-scrollbar-small-thumb-middle","minimal-scrollbar-small-thumb-bottom"}
local plate,glowArt="Legacy-Challenge-Left-Sub-Tab","Legacy-Challenge-Left-Sub-Tab-selected"

local p,s,e,S=K.boot(1284,{theme="forever"})
local U=e.UIParent
check(p.ForeverSkin.active(),"the skin runs")
-- Every atlas of this milestone is on the list the trial reads.
do
    local listed={}
    for _,name in ipairs(p.ForeverSkin.atlases) do listed[name]=true end
    for _,list in ipairs({fieldArt,grooveArt,trackArt,thumbArt,{"Minimal_SliderBar_Button","checkbox-minimal","checkmark-minimal","checkmark-minimal-disabled","common-radiobutton-circle","common-radiobutton-dot","common-dropdown-bg",plate,glowArt}}) do
        for _,name in ipairs(list) do check(listed[name] and K.sizes[name],"the atlas "..name.." is checked at load") end
    end
end
-- Hidden textures: dressed and fully transparent. They are kept to be checked again after the palette changes.
local hiddenList={}
local function stays(texture,tag)
    check(hidden(texture),tag..": hidden")
    hiddenList[#hiddenList+1]={texture=texture,tag=tag,color=texture.color,vertexColor=texture.vertexColor}
end

-- 1. Fields: nine cropped pieces, never sliced; column-major, index (column-1)*3+row.
-- A piece's rectangle in an owner of this size: x and y from the owner's top-left, as the two points place it.
local function rect(piece,width,height)
    local function corner(at)
        local point,_,relative,x,y=at[1],at[2],at[3],at[4] or 0,at[5] or 0
        check(point:find("^TOP") or point:find("^BOTTOM"),"a piece point has a vertical part")
        local px=relative:find("RIGHT$") and width or 0
        local py=relative:find("^BOTTOM") and height or 0
        return px+x,py-y
    end
    check(#piece.points==2 and piece.points[1][1]=="TOPLEFT" and piece.points[2][1]=="BOTTOMRIGHT","a piece has its two corners")
    local x1,y1=corner(piece.points[1]); local x2,y2=corner(piece.points[2])
    return {x1,y1,x2,y2}
end
local function rectIs(got,want,msg) for i=1,4 do eq(got[i],want[i],msg.." ["..i.."]") end end
-- The nine rectangles of a field of this size: sides 8, top and bottom 6, the rest between.
local function expected(width,height)
    local xs,ys={0,8,width-8,width},{0,6,height-6,height}
    local list={}
    for column=1,3 do for row=1,3 do list[(column-1)*3+row]={xs[column],ys[row],xs[column+1],ys[row+1]} end end
    return list
end
local function fieldCheck(box,owner,tag)
    local f=box.skinField
    check(f and #f.base==9 and #f.light==9,tag..": nine pieces and nine lights")
    -- Regions of the frame that owns the field's texture, on its layer: no frame of ours, no scale.
    for _,child in ipairs(owner.children) do check(not (child.kind=="Frame" and child.skinOwn),tag..": no frame of ours between the field and its pieces") end
    check(owner.EnableMouseArgs==nil or owner.EnableMouseArgs[1]~=false,tag..": the box still takes the mouse")
    stays(box.fieldSkin,tag.." original field texture")
    local layer,sub=box.fieldSkin.layer,box.fieldSkin.sublevel or 0
    local height=box:GetHeight()
    if owner~=box then height=owner:GetHeight() end
    for column,name in ipairs(fieldArt) do
        local cut=12/K.sizes[name][2]
        local crops={{0,cut},{cut,1-cut},{1-cut,1}}
        for row=1,3 do
            local at=tag..": piece "..column..","..row
            local b,l=f.base[(column-1)*3+row],f.light[(column-1)*3+row]
            check(b.skinOwn and l.skinOwn and b.atlas==name and l.atlas==name and b.parent==owner and l.parent==owner,at.." is ours, on the owner, "..name)
            check(b.layer==layer and l.layer==layer and (b.sublevel or 0)>sub and (l.sublevel or 0)>(b.sublevel or 0),at..": on the field texture's layer, the light over its piece")
            -- No slice at all: a slice with 0 side margins stretches the border with the width.
            check(b.sliceMargins==nil and l.sliceMargins==nil,at..": not sliced")
            check(b.texCoord and near(b.texCoord[1],0) and near(b.texCoord[2],1) and near(b.texCoord[3],crops[row][1]) and near(b.texCoord[4],crops[row][2]),at..": cropped to its row, whole across")
            check(l.texCoord and near(l.texCoord[3],b.texCoord[3]) and near(l.texCoord[4],b.texCoord[4]) and near(l.texCoord[1],0) and near(l.texCoord[2],1),at..": the light has the same crop")
            check(blend(l)=="ADD" and colorIs(l.vertexColor,"FFD100") and l.allPoints==b and blend(b)==nil,at..": the light is the piece again, added, in gold")
        end
    end
    -- At several widths the nine rectangles are the ones the client draws, and tile the field.
    for _,width in ipairs({30,120,438,900}) do
        local want=expected(width,height)
        local area=0
        for index,piece in ipairs(f.base) do
            local got=rect(piece,width,height)
            rectIs(got,want[index],tag..": width "..width..", piece "..index)
            area=area+(got[3]-got[1])*(got[4]-got[2])
        end
        eq(area,width*height,tag..": width "..width..": the pieces cover the field exactly")
        for i=1,9 do for j=i+1,9 do
            local a,b=want[i],want[j]
            check(math.min(a[3],b[3])<=math.max(a[1],b[1]) or math.min(a[4],b[4])<=math.max(a[2],b[2]),tag..": pieces "..i.." and "..j.." do not overlap")
        end end
    end
    check(owner:GetHeight()>=24 or owner==box,tag..": the margins fit")
end
local function fieldState(box,tag)
    local f=box.skinField
    local enabled=box:IsEnabled()
    for i=1,#f.base do
        eq(alpha(f.base[i]),enabled and 1 or .5,tag..": piece "..i.." strength")
        eq(f.light[i]:IsShown(),enabled and box:HasFocus(),tag..": light "..i)
    end
end
do
    S.SetSection("friend")
    local box=S.searchBox
    fieldCheck(box,box,"search box")
    local before,beforeKids=#ours(box),#box.children
    fieldState(box,"rest")
    for round=1,3 do
        box:SetFocus(); fieldState(box,"focus "..round)
        box:ClearFocus(); fieldState(box,"blur "..round)
        p.SetFieldEnabled(box,false); fieldState(box,"disabled "..round)
        -- A focus flag that outlives the disabling shows no light.
        box.focused=true; p.SetFieldEnabled(box,false); fieldState(box,"disabled but flagged "..round); box.focused=false
        p.SetFieldEnabled(box,true); fieldState(box,"enabled again "..round)
    end
    check(#ours(box)==before and before==18 and #box.children==beforeKids,"many paints leave no second set of pieces on the search box")
    -- The light is on only while the focus is: the real script path.
    box.scripts.OnEditFocusGained(box); check(box.skinField.light[1]:IsShown(),"the focus script lights it")
    box.scripts.OnEditFocusLost(box); check(not box.skinField.light[1]:IsShown(),"the blur script puts it out")
    -- The 36 px search field is not squeezed: both corner margins fit in it.
    check(box:GetHeight()==36 and 12+12<=box:GetHeight(),"the search field keeps its corners")

    S.SetSection("blacklist"); S.addButton:Click()
    local form=S.editor.controls
    fieldCheck(form.formName,form.formName,"name field")
    -- The note field is multiline: its pieces belong to the scroll view that owns its texture.
    fieldCheck(form.formNote,form.noteView,"note field")
    eq(#ours(form.formNote),0,"the note box itself owns no piece")
    eq(#ours(form.noteView),18,"the scroll view owns the nine pieces and the nine lights")
    form.formNote:SetFocus(); fieldState(form.formNote,"note focus")
    form.noteView:SetHeight(196); check(form.noteView:GetHeight()>=24,"a tall note keeps its corners")
    form.formNote:ClearFocus(); fieldState(form.formNote,"note blur")
    -- An entry of a saved character: the name is fixed, so its field is disabled and dimmed.
    p.SetFieldEnabled(form.formName,false); fieldState(form.formName,"fixed name")
    p.SetFieldEnabled(form.formName,true); fieldState(form.formName,"editable name")
    -- All the fields of the world.
    local seen=0
    for _,node in ipairs(s.nodes) do
        if node.kind=="EditBox" and node.fieldSkin then seen=seen+1; check(node.skinField~=nil,"every field is drawn ("..seen..")") end
    end
    check(seen>=5,"the world has its fields ("..seen..")")
    S.editor.Hide()
end

-- 2. Checks and radios.
local function box(button) return button.box end
local function choiceCheck(button,radio,tag)
    local pc=button.skinPieces
    check(pc and pc.face.skinOwn and pc.light.skinOwn and pc.mark.skinOwn,tag..": three pieces of ours")
    local b=box(button)
    local w,h=radio and 20 or 21,20
    eq(b:GetWidth(),radio and 18 or 17,tag..": the box keeps its frame width"); eq(b:GetHeight(),radio and 18 or 17,tag..": and height")
    eq(#ours(b),3,tag..": three own textures on the box")
    for key,texture in pairs({face=pc.face,light=pc.light,mark=pc.mark}) do
        check(texture.parent==b and texture:GetWidth()==w and texture:GetHeight()==h and #texture.points==1 and pointIs(texture,1,"CENTER",b),tag..": "..key.." is "..w.."x"..h.." and centred on the box")
    end
    eq(pc.face.atlas,radio and "common-radiobutton-circle" or "checkbox-minimal",tag..": box art")
    eq(pc.light.atlas,pc.face.atlas,tag..": the light is the box art again")
    check(blend(pc.light)=="ADD" and alpha(pc.light)==.35,tag..": added at .35")
    check(above(pc.light,pc.face) and above(pc.mark,pc.light),tag..": face, light, mark in that order")
    stays(b.fill,tag.." box fill"); stays(b.edge,tag.." box edge"); stays(button.mark,tag.." original mark")
end
local function choiceState(button,radio,tag)
    local pc=button.skinPieces
    local enabled=button:IsEnabled()
    local lit=enabled and button.hovered==true
    eq(pc.light:IsShown(),lit,tag..": hover light")
    eq(pc.mark:IsShown(),button.selected==true,tag..": mark shown only when selected")
    eq(pc.mark.atlas,(radio or enabled) and (radio and "common-radiobutton-dot" or "checkmark-minimal") or "checkmark-minimal-disabled",tag..": mark art")
    eq(pc.mark.desaturated,not enabled,tag..": a disabled mark is grey")
    check(colorIs(button.label.textColor,enabled and "FFFFFF" or "7F7262"),tag..": label ink")
    eq(alpha(button.box),enabled and 1 or .6,tag..": box strength")
    check(not (button.skinArt and button.skinArt.plate and button.skinArt.plate:IsShown()) and not (button.skinArt and button.skinArt.over and button.skinArt.over:IsShown()),tag..": no plate and no glow")
end
local function choiceTour(button,radio,tag)
    choiceCheck(button,radio,tag)
    local before=#ours(box(button))
    for round=1,3 do
        button.hovered=false; button:Enable(); p.SetChoice(button,false); choiceState(button,radio,tag.." rest")
        button.hovered=true; p.PaintChoice(button); choiceState(button,radio,tag.." hover")
        p.SetChoice(button,true); choiceState(button,radio,tag.." selected hover")
        button.hovered=false; p.PaintChoice(button); choiceState(button,radio,tag.." selected")
        button:Disable(); button.hovered=true; p.PaintChoice(button); choiceState(button,radio,tag.." disabled (a stale hover is ignored)")
        button.hovered=false; p.SetChoice(button,false); choiceState(button,radio,tag.." disabled, not selected")
        button:Enable(); p.PaintChoice(button); choiceState(button,radio,tag.." enabled again")
    end
    check(#ours(box(button))==before,tag..": many paints leave no second set of textures")
    button:Enable(); button.hovered=false; p.SetChoice(button,false)
end
do
    S.SetSection("blacklist"); S.addButton:Click()
    local form=S.editor.controls
    local role
    for _,button in pairs(form.roleOptions) do role=button; break end
    choiceTour(role,true,"role")
    choiceTour(form.reasonOptions.other,false,"reason")
    choiceTour(form.guildShare,false,"guild checkbox")
    S.editor.Hide()
    -- The role and reason rows had a plate from their first paint, before the box existed: it is gone and stays gone.
    for _,row in ipairs({role,form.reasonOptions.other}) do
        local first=row.skinArt and row.skinArt.plate
        check(first~=nil and not first:IsShown(),"the plate made before P.Choice is hidden")
        row.scripts.OnEnter(row); row.scripts.OnLeave(row); row.scripts.OnMouseDown(row,"LeftButton"); row.scripts.OnMouseUp(row,"LeftButton")
        check(not first:IsShown() and not (row.skinArt.over and row.skinArt.over:IsShown()),"mouse feedback draws no plate on a choice row")
        p.SetEnabled(row,false); p.SetEnabled(row,true)
        check(not first:IsShown(),"nor does enabling it again")
    end
    -- A row that never got a box is painted as before: the skin declines.
    local bare=p.Button(U,"Bare",120,28,nil,"row")
    p.PaintChoice(bare)
    check(colorIs(bare.label.textColor,"EFE6D6") and bare.skinPieces==nil,"PaintChoice without a box keeps today's drawing")
    -- The first paint of a fresh choice: the label ink and the hidden mark are right before any later call.
    for _,kind in ipairs({"check","radio"}) do
        local row=p.Button(U,"Fresh",120,28,nil,"row")
        check(row.skinArt and row.skinArt.plate and row.skinArt.plate:IsShown(),kind..": P.Button painted a plate before P.Choice")
        row.selected=true
        p.Choice(row,kind)
        check(not row.skinArt.plate:IsShown() and row.skinChoice and row.skinPieces.mark:IsShown() and colorIs(row.label.textColor,"FFFFFF"),kind..": the first paint of P.Choice is the new look")
        p.BindChoice(row)
        choiceState(row,kind=="radio",kind.." fresh")
    end
end

-- 3. Setting rows.
do
    S.SetSection("settings")
    for _,tab in ipairs({"alerts","friends","encounters","changelog","general","transfer"}) do S.settingsTabs[tab]:Click() end
    local toggles,switches={},{}
    for _,node in ipairs(s.nodes) do
        if node.skinRowGlow then
            if node.kind=="CheckButton" then toggles[#toggles+1]=node else switches[#switches+1]=node end
        end
    end
    check(#toggles>=5 and #switches>=1,"the settings have toggle rows ("..#toggles..") and switch rows ("..#switches..")")
    local disabledRows=0
    for index,row in ipairs(toggles) do
        local tag="toggle row "..index
        local list=ours(row)
        eq(#list,2,tag..": a plate and a glow")
        local base,glow=list[1],list[2]
        check(base.atlas==plate and base.allPoints==row and sliceIs(base,14,10,14,10) and base.layer=="BACKGROUND" and base:IsShown(),tag..": the list row's plate, margins 14,10")
        check(glow.atlas==glowArt and glow.allPoints==row and sliceIs(glow,14,10,14,10) and blend(glow)=="ADD" and alpha(glow)==.35 and above(glow,base),tag..": the glow, added at .35, over the plate")
        check(row.skinRowGlow==glow and not glow:IsShown(),tag..": no glow at rest")
        for _,child in ipairs(row.children) do
            if child.kind=="Texture" and not child.skinOwn and child~=row.box.fill and child~=row.box.edge and child~=row.mark and child.parent==row and child.layer=="BACKGROUND" then stays(child,tag.." original edge or surface") end
        end
        if row:IsEnabled() then
            row.scripts.OnEnter(row); check(glow:IsShown(),tag..": the pointer lights it")
            row.scripts.OnLeave(row); check(not glow:IsShown(),tag..": leaving puts it out")
            row.scripts.OnEnter(row); row.scripts.OnHide(row); check(not glow:IsShown(),tag..": hiding puts it out")
            check(colorIs(row.label.textColor,"FFFFFF"),tag..": heading ink")
        else
            disabledRows=disabledRows+1
            row.scripts.OnEnter(row)
            check(not glow:IsShown() and not row.hovered,tag..": a row that cannot be used shows no glow")
            check(colorIs(row.label.textColor,"7F7262"),tag..": and a grey heading")
        end
    end
    check(disabledRows>=1,"a row that cannot be used was tried ("..disabledRows..")")
    for index,row in ipairs(switches) do
        local tag="switch row "..index
        local list=ours(row)
        check(#list==2 and list[1].atlas==plate and sliceIs(list[1],14,10,14,10),tag..": a plate")
        check(row.scripts.OnEnter==nil and not list[2]:IsShown(),tag..": a row with a switch has no hover, as before")
        stays(row.children[1],tag.." original edge")
    end
end

-- 4. Sliders.
local function sliderCheck(sl,enabled,tag)
    local list=ours(sl)
    eq(#list,3,tag..": three pieces of ours")
    for i,name in ipairs(grooveArt) do check(list[i].atlas==name and list[i].layer=="BACKGROUND" and list[i].sublevel==1,tag..": groove piece "..i.." is "..name) end
    check(#list[1].points==1 and pointIs(list[1],1,"LEFT",sl) and list[1]:GetWidth()==11 and list[1]:GetHeight()==17,tag..": the left end, 11x17")
    check(#list[3].points==1 and pointIs(list[3],1,"RIGHT",sl) and list[3]:GetWidth()==11 and list[3]:GetHeight()==17,tag..": the right end, 11x17")
    check(#list[2].points==2 and pointIs(list[2],1,"LEFT",list[1],"RIGHT") and pointIs(list[2],2,"RIGHT",list[3],"LEFT") and list[2]:GetHeight()==17 and list[2]:GetWidth()==0,tag..": the middle fills between, 17 high")
    local thumb=sl:GetThumbTexture()
    eq(thumb.atlas,"Minimal_SliderBar_Button",tag..": the bronze diamond")
    check(thumb:GetWidth()==20 and thumb:GetHeight()==19,tag..": 20x19")
    check(thumb.dressed==true and grey(thumb,1),tag..": untinted and dressed")
    local all={list[1],list[2],list[3],thumb}
    for _,piece in ipairs(all) do
        eq(alpha(piece),enabled and 1 or .5,tag..": strength")
        eq(piece.desaturated==true,not enabled,tag..": grey when disabled")
    end
    local originals={}
    for _,child in ipairs(sl.children) do if child.kind=="Texture" and not child.skinOwn and child~=thumb then originals[#originals+1]=child end end
    eq(#originals,2,tag..": the track and the filled part are the others")
    for i,texture in ipairs(originals) do stays(texture,tag.." original "..i) end
    eq(sl:GetHeight(),24,tag..": the slider keeps its height")
    sl:Hide()
    for i,piece in ipairs(all) do check(not piece:IsVisible(),tag..": a hidden slider hides piece "..i) end
    sl:Show()
    -- A slider on a page that is not shown stays unseen, whatever its own state.
    for i,piece in ipairs(all) do eq(piece:IsVisible(),sl:IsVisible(),tag..": a shown slider shows piece "..i) end
end
do
    local sliders=0
    for _,node in ipairs(s.nodes) do
        if node.kind=="Slider" then sliders=sliders+1; sliderCheck(node,node:IsEnabled(),"slider "..sliders) end
    end
    check(sliders>=3,"the settings have sliders ("..sliders..")")
    sliderCheck(p.SettingsControls.slider(U,true),true,"enabled slider")
    sliderCheck(p.SettingsControls.slider(U,false),false,"disabled slider")
    local volume=p.SettingsControls.soundSlider(U,{volume=function() return 40 end,setVolume=function(v) return v end,preview=function() return true end},false)
    sliderCheck(volume,false,"unavailable sound slider")
end

-- 5. Scroll bars.
local function scrollWorld(world,env)
    local frame=env.CreateFrame("Frame",nil,env.UIParent); frame:SetSize(300,400)
    local view,content=world.SettingsControls.scrollPage(frame)
    return view,content,view.scrollbar
end
local function shades(pieces,v) for _,piece in ipairs(pieces) do if not grey(piece,v) then return false end end return true end
do
    local view,content,bar=scrollWorld(p,e)
    p.SettingsControls.arrangeScroll(view,content,280,120,480)
    local thumb=bar.thumb
    check(bar:IsShown(),"the bar shows when the content is taller")
    local groove,pieces=ours(bar),bar.skinThumb
    eq(#groove,3,"three groove pieces on the bar"); eq(#pieces,3,"three thumb pieces")
    eq(#ours(thumb),3,"and they are on the thumb")
    for i=1,3 do
        check(groove[i].atlas==trackArt[i] and groove[i].layer=="BACKGROUND" and groove[i].parent==bar,"groove piece "..i)
        check(pieces[i].atlas==thumbArt[i] and pieces[i].layer=="ARTWORK" and pieces[i].parent==thumb and pieces[i].skinOwn,"thumb piece "..i)
    end
    for _,set in ipairs({{groove,bar},{pieces,thumb}}) do
        local list,frame=set[1],set[2]
        check(#list[1].points==1 and pointIs(list[1],1,"TOP",frame) and list[1]:GetWidth()==8 and list[1]:GetHeight()==8,"the top end is 8x8 at the top, centred")
        check(#list[3].points==1 and pointIs(list[3],1,"BOTTOM",frame) and list[3]:GetWidth()==8 and list[3]:GetHeight()==8,"the bottom end is 8x8 at the bottom, centred")
        check(#list[2].points==2 and pointIs(list[2],1,"TOP",list[1],"BOTTOM") and pointIs(list[2],2,"BOTTOM",list[3],"TOP") and list[2]:GetWidth()==8 and list[2]:GetHeight()==0,"the middle is 8 wide and fills between the ends")
    end
    eq(bar:GetWidth(),12,"the bar is 12 wide, so the 8 px art has 2 px on each side")
    eq(thumb:GetWidth(),6,"the thumb frame keeps its width")
    stays(bar.rail,"rail"); stays(thumb.fill,"thumb fill")
    check(bar.SetHitRectInsetsArgs[1]==-4 and bar.SetHitRectInsetsArgs[2]==-4 and thumb.SetHitRectInsetsArgs[1]==-7 and thumb.SetHitRectInsetsArgs[2]==-7,"the click areas are as before")
    -- Shade: .75 at rest, 1 while the pointer is on the thumb or it is dragged.
    check(shades(pieces,.75),"the thumb is dim at rest")
    local rounds=#ours(thumb)
    for round=1,4 do
        thumb.scripts.OnEnter(thumb); check(shades(pieces,1),"hover lights the thumb "..round)
        thumb.scripts.OnLeave(thumb); check(shades(pieces,.75),"leaving dims it "..round)
    end
    bar.top=600
    thumb.scripts.OnEnter(thumb)
    thumb.scripts.OnMouseDown(thumb,"RightButton"); check(not bar.dragging,"a right press does not drag")
    thumb.scripts.OnMouseDown(thumb,"LeftButton"); check(bar.dragging and shades(pieces,1),"a press drags and lights it")
    thumb.scripts.OnLeave(thumb); check(bar.dragging and shades(pieces,1),"a drag stays lit when the pointer leaves")
    thumb.scripts.OnMouseUp(thumb,"LeftButton"); check(not bar.dragging and shades(pieces,.75),"releasing dims it")
    thumb.scripts.OnEnter(thumb); thumb.scripts.OnMouseDown(thumb,"LeftButton"); thumb.scripts.OnMouseUp(thumb,"LeftButton")
    check(shades(pieces,1),"released over the thumb it stays lit")
    thumb.scripts.OnLeave(thumb); check(shades(pieces,.75),"and goes dim on leaving")
    -- A held press lost by hiding.
    thumb.scripts.OnEnter(thumb); thumb.scripts.OnMouseDown(thumb,"LeftButton")
    bar:Hide(); check(not bar.dragging and not thumb.hovered and shades(pieces,.75),"hiding ends the drag and the hover")
    for i,piece in ipairs(groove) do check(not piece:IsVisible(),"a hidden bar hides groove piece "..i) end
    for i,piece in ipairs(pieces) do check(not piece:IsVisible(),"a hidden bar hides thumb piece "..i) end
    bar:Show()
    for i,piece in ipairs(pieces) do check(piece:IsVisible(),"a shown bar shows thumb piece "..i) end
    check(#ours(thumb)==rounds and #ours(bar)==3,"many paints leave no second set of textures")
    -- The thumb lengths: at least 24, at most 75 % of the track, never longer than the track.
    for _,case in ipairs({{100,10000,24},{100,150,66},{100,120,75},{20,500,15},{24,500,18},{200,201,150}}) do
        p.SettingsControls.arrangeScroll(view,content,280,case[1],case[2])
        eq(thumb:GetHeight(),case[3],"thumb length for a "..case[1].." view of "..case[2])
        eq(thumb:GetWidth(),6,"thumb width stays 6")
    end
end

-- 6. The same input gives the same values and offsets in both themes.
local pa,sa,ea,Sa=K.boot(1284,nil)
K.tour(Sa); K.tour(S)
do
    local function sliderFacts(Sx)
        local out={}
        for _,pair in ipairs({{"bannerOpacitySlider","bannerOpacityLabel"},{"scaleSlider","scaleLabel"},{"volumeSlider","percent"},{"achievementVolumeSlider","percent"}}) do
            local sl=Sx[pair[1]]
            if sl then
                local label=pair[2]=="percent" and sl.percent or Sx[pair[2]]
                local low,high=sl:GetMinMaxValues()
                for _,v in ipairs({low,(low+high)/2,high,low+(high-low)*.37}) do
                    sl:SetValue(v)
                    -- The window is 50 px shorter in the skin, so its scale range differs: only the label's rule is shared.
                    if pair[1]=="scaleSlider" then
                        eq(label.text,string.format("%d%%",math.floor(sl:GetValue()*100+.5)),"the scale label follows the slider")
                        v=nil
                    end
                    if v then out[#out+1]=pair[1].." "..string.format("%.6g",sl:GetValue()).." "..tostring(label.text) end
                end
            end
        end
        return out
    end
    local a,b=sliderFacts(Sa),sliderFacts(S)
    check(#a>=12 and #a==#b,"the sliders were driven in both themes ("..#a..","..#b..")")
    for i=1,#a do eq(b[i],a[i],"slider value and label "..i) end

    local function scrollFacts(world,env,Sx)
        local view,content,bar=scrollWorld(world,env)
        local out={}
        local function note(tag) out[#out+1]=tag.." "..string.format("%.6g %.6g %.6g %.6g",view:GetVerticalScroll(),bar.thumbTop,bar:GetHeight(),bar.thumb:GetHeight()).." "..tostring(bar:IsShown()) end
        for _,case in ipairs({{120,480},{100,10000},{100,150},{100,120},{20,500},{200,150}}) do
            world.SettingsControls.arrangeScroll(view,content,280,case[1],case[2]); note("arranged "..case[1].."/"..case[2])
            view.scripts.OnMouseWheel(view,-1); note("wheel down")
            view.scripts.OnMouseWheel(view,-1); view.scripts.OnMouseWheel(view,-1); note("wheel down twice")
            view.scripts.OnMouseWheel(view,1); note("wheel up")
            bar.top=700
            bar.scripts.OnMouseDown(bar,"LeftButton"); note("track press")
            bar.scripts.OnMouseUp(bar,"LeftButton")
            bar.thumb.scripts.OnMouseDown(bar.thumb,"LeftButton"); note("thumb press")
            bar.thumb.scripts.OnMouseUp(bar.thumb,"LeftButton")
            bar:Hide(); bar:Show(); note("hidden and shown")
        end
        return out
    end
    local x,y=scrollFacts(pa,ea,Sa),scrollFacts(p,e,S)
    check(#x==42 and #x==#y,"the scroll bars were driven in both themes ("..#x..","..#y..")")
    for i=1,#x do eq(y[i],x[i],"scroll offset "..i) end
end

-- 7. Dialogs.
local function shape(frame,skip)
    local out={}
    local function point(at)
        local relative=at[2]
        local name=type(relative)=="table" and (relative==frame and "dialog" or relative.kind) or tostring(relative)
        return tostring(at[1])..">"..name..">"..tostring(at[3])..","..string.format("%.6g,%.6g",at[4] or 0,at[5] or 0)
    end
    local function walk(node,depth)
        for _,child in ipairs(node.children) do
            if not child.skinOwn and not (skip and skip(child)) then
                local points={}
                for i,at in ipairs(child.points) do points[i]=point(at) end
                out[#out+1]=table.concat({depth,child.kind,string.format("%.6g",child.width),string.format("%.6g",child.height),tostring(child.text),tostring(child.shown),table.concat(points,";")},"|")
                walk(child,depth+1)
            end
        end
    end
    out[1]=string.format("%.6g x %.6g",frame:GetWidth(),frame:GetHeight())
    walk(frame,1)
    return table.concat(out,"\n")
end
local function openDialogs(world,env,Sx)
    local list={}
    Sx.SetSection("blacklist"); Sx.addButton:Click(); list.blacklistForm=Sx.editor.controls.form; list.blacklistShape=shape(list.blacklistForm); Sx.editor.Hide()
    Sx.SetSection("friend"); Sx.addButton:Click(); list.friendForm=Sx.editor.controls.form; list.friendShape=shape(list.friendForm); Sx.editor.Hide()
    Sx.deleteDialog:Show(); list.delete=Sx.deleteDialog; list.deleteShape=shape(list.delete); Sx.deleteDialog:Hide()
    Sx.copyBox:SetText("Frab Tester"); Sx.copyDialog:Show(); list.copy=Sx.copyDialog; list.copyShape=shape(list.copy); Sx.copyDialog:Hide()
    world.GroupClear.Open(Sx.window,"pvp"); list.clear=env.WhowhoGroupClearDialog; list.clearShape=shape(list.clear)
    list.clear:Hide()
    return list
end
local da,db=openDialogs(pa,ea,Sa),openDialogs(p,e,S)
local luminance=function(c)
    local function lin(v) return v<=.03928 and v/12.92 or ((v+.055)/1.055)^2.4 end
    return .2126*lin(c[1])+.7152*lin(c[2])+.0722*lin(c[3])
end
-- The lightest part of the list's stone is 37302E before the brown tint; the text must read on that.
local tint=S.details.skinCard.stone.vertexColor
local stoneLight={0x37/255*tint[1],0x30/255*tint[2],0x2E/255*tint[3]}
local cardLuminance=luminance(stoneLight)
local rock="Interface\\FrameGeneral\\UI-Background-Rock"
local texts=0
for _,name in ipairs({"blacklistForm","friendForm","delete","copy","clear"}) do
    local f=db[name]
    eq(db[name=="blacklistForm" and "blacklistShape" or name=="friendForm" and "friendShape" or name.."Shape"],da[name=="blacklistForm" and "blacklistShape" or name=="friendForm" and "friendShape" or name.."Shape"],name..": size, anchors and texts are the same in both themes")
    stays(f.fill,name.." fill"); stays(f.rim,name.." rim")
    local list=ours(f)
    eq(#list,3,name..": a ground, a card and a stone")
    local ground,card,stone=list[1],list[2],list[3]
    check(colorIs(ground.color,"0E0A08") and ground.color[4]==1 and ground.layer=="BACKGROUND" and ground.sublevel==1 and ground.dressed,name..": an opaque 0E0A08 ground")
    check(#ground.points==2 and pointIs(ground,1,"TOPLEFT",f,"TOPLEFT",3,-3) and pointIs(ground,2,"BOTTOMRIGHT",f,"BOTTOMRIGHT",-3,3),name..": 3 px inside the frame")
    -- What the surface shows is not pinned here: only that one piece covers the ground.
    check(f.skinSurface==card and #card.points==2 and pointIs(card,1,"TOPLEFT",f,"TOPLEFT",3,-3) and pointIs(card,2,"BOTTOMRIGHT",f,"BOTTOMRIGHT",-3,3),name..": one inner surface on the ground")
    check(above(card,ground),name..": the card is over the ground")
    -- The list's stone in brown, over the card and inside its frame: the same tint as the detail card.
    check(f.skinStone==stone and stone.texture==rock and stone.horizTile==true and stone.vertTile==true,name..": the stone is tiled both ways")
    check(stone.wrap and stone.wrap[1]=="REPEAT" and stone.wrap[2]=="REPEAT",name..": and set to repeat")
    check(near(stone.vertexColor[1],tint[1]) and near(stone.vertexColor[2],tint[2]) and near(stone.vertexColor[3],tint[3]) and near(tint[1],.92) and near(tint[2],.70) and near(tint[3],.55),name..": the tint of the detail card's stone")
    check(#stone.points==2 and pointIs(stone,1,"TOPLEFT",f,"TOPLEFT",8,-8) and pointIs(stone,2,"BOTTOMRIGHT",f,"BOTTOMRIGHT",-8,8),name..": the stone is 5 units inside the card")
    check(above(stone,card) and above(stone,ground) and stone.parent==f and stone.layer=="BACKGROUND",name..": the stone is over the card and the ground")
    for _,child in ipairs(f.children) do
        if child.kind=="Texture" and not child.skinOwn and not hidden(child) then check(above(child,stone),name..": a rule or line lies over the stone") end
    end
    -- Text on the card keeps 4.5:1 against its dark end; a disabled button's grey ink is exempt.
    local function readable(node)
        for _,child in ipairs(node.children) do
            if child.kind=="FontString" and child.textColor and child:IsShown() and child.text and child.text~="" then
                local exempt=node.kind=="Button" and not node:IsEnabled()
                if not exempt then texts=texts+1; check((luminance(child.textColor)+.05)/(cardLuminance+.05)>=4.5,name..": the text '"..child.text.."' is readable on the stone") end
            end
            if child.kind~="Texture" and child.kind~="FontString" then readable(child) end
        end
    end
    f:Show(); readable(f); f:Hide()
end
-- Opening a dialog again makes no second stone.
for _,name in ipairs({"blacklistForm","delete","copy","clear"}) do
    local f=db[name]
    for _=1,3 do f:Hide(); f:Show() end
    local stones=0
    for _,child in ipairs(f.children) do if child.kind=="Texture" and child.texture==rock and child.skinOwn then stones=stones+1 end end
    eq(stones,1,name..": one stone after opening again"); f:Hide()
end
check(texts>=25,"the dialogs' texts were measured ("..texts..")")
eq(db.clear:IsShown(),false,"the clear dialog was closed again")

-- 8. The filter menu: the game's menu art, its inset hidden, in both sections, the same size and place in both themes.
do
    -- The text of a choice starts at 24 under the skin, 6 in the WhoWho look: everything else of the menu, the tabs' labels too, is compared whole.
    local function menuShape(Sx)
        local out={}
        local choice={}
        for _,options in pairs(Sx.filterChoices) do for _,button in pairs(options) do choice[button]=true end end
        for _,section in ipairs({"friend","blacklist"}) do
            Sx.SetSection(section)
            Sx.filterMenu:Show()
            out[#out+1]=section.." "..shape(Sx.filterMenu,function(node) return node.kind=="FontString" and choice[node.parent]==true end)
            Sx.filterMenu:Hide()
        end
        return table.concat(out,"\n")
    end
    eq(menuShape(S),menuShape(Sa),"the filter menu has the same size, anchors and choices in both themes (the choices' texts keep their places inside their buttons)")
    S.SetSection("friend"); S.filterMenu:Show()
    local menu=S.filterMenu
    local list=ours(menu)
    -- Two pieces of ours: the opaque ground and the game's art.
    eq(#list,2,"the ground and the art on the menu")
    local ground,art
    for _,piece in ipairs(list) do if piece.atlas=="common-dropdown-bg" then art=piece else ground=piece end end
    check(art and ground,"the menu has its art and a ground")
    check(ground.layer=="BACKGROUND" and (ground.sublevel or 0)==0 and above(art,ground),"the ground lies under the art")
    check(colorIs(ground.color,"100B08") and ground.color[4]==1 and ground.SetAlphaArgs==nil and ground.dressed and ground:IsShown(),"the ground is plain 100B08, fully opaque")
    check(#ground.points==2 and pointIs(ground,1,"TOPLEFT",menu,"TOPLEFT",2,-2) and pointIs(ground,2,"BOTTOMRIGHT",menu,"BOTTOMRIGHT",-2,2),"the ground is 2 px inside the menu on all sides")
    -- Inside the menu, so inside the art's cut corners (the art lies 7 and 4 past the menu).
    check(ground.points[1][4]>=0 and ground.points[2][4]<=0,"the ground is not larger than the menu")
    -- It covers the column headings: the title and the three tabs lie inside it.
    local width=menu:GetWidth()
    local function inside(widget,tag)
        local at=widget.points[1]
        local x,y=at[2],at[3]
        if type(x)~="number" then x,y=at[4],at[5] end
        check(at[1]=="TOPLEFT" and x>=2 and -y>=2,tag.." starts inside the ground")
        check(x+widget:GetWidth()<=width-2,tag.." ends inside the ground")
    end
    inside(S.blacklistFilterTitle,"the column title")
    for key,tab in pairs(S.filters) do inside(tab,"the "..key.." heading") end
    check(art.atlas=="common-dropdown-bg" and sliceIs(art,12,12,12,12) and art.layer=="BACKGROUND" and art.sublevel==1,"the game's menu art, corners 12")
    check(#art.points==2 and pointIs(art,1,"TOPLEFT",menu,"TOPLEFT",-7,4) and pointIs(art,2,"BOTTOMRIGHT",menu,"BOTTOMRIGHT",7,-7),"7 px past the sides, 4 past the top, 7 below (measured in the game)")
    check(menu.skinSheet==true,"the menu is the one sheet")
    local plainTextures,edge,fill={}
    for _,child in ipairs(menu.children) do
        if child.kind=="Texture" and not child.skinOwn then
            plainTextures[#plainTextures+1]=child
            if child.sublevel==-2 then edge=child elseif child.sublevel==-1 then fill=child end
        end
    end
    check(#plainTextures==3 and edge and fill,"the sheet, the inset's edge and its fill are the menu's other textures")
    for i,texture in ipairs(plainTextures) do stays(texture,"menu texture "..i) end
    -- The later SetPaletteFill of the menu, and any other, leave the inset alone.
    local before=fill.color
    p.SetPaletteFill(fill,p.colors.raised); p.SetPaletteFill(edge,p.colors.line)
    check(fill.color==before and hidden(fill) and hidden(edge),"a later fill leaves the inset hidden")
    fill:SetShown(true); edge:SetShown(true)
    check(hidden(fill) and hidden(edge),"and so does a later SetShown")
    -- Other insets and sheets are not touched.
    local frame=e.CreateFrame("Frame",nil,U)
    local oneEdge,oneFill=p.NoteInset(frame)
    check(not oneEdge.dressed and not oneFill.dressed and alpha(oneEdge)==nil and alpha(oneFill)==nil and #ours(frame)==0,"another note inset keeps its look")
    p.PopupMaterial(frame)
    check(frame.skinSheet==true and #ours(frame)==2,"a popup sheet is dressed wherever it is: its ground and its art")
    S.filterMenu:Hide()
end

-- 8b. The choices of the filter menu: a radio each, one dot on the chosen one, no plate, no glow, no check mark.
do
    local facets={{"friend","roleFilter"},{"friend","classFilter"},{"friend","statusFilter"},{"blacklist","classFilter"}}
    local function visibleCount(list) local n=0 for _,t in ipairs(list) do if t:IsShown() then n=n+1 end end return n end
    for _,width in ipairs({1284,724,480}) do
        for _,language in ipairs({"enUS","frFR","deDE"}) do
            local tag0=width.." "..language
            local w,sx,env,Sx=K.boot(width,{theme="forever"},nil,language)
            local _,_,_,Sp=K.boot(width,nil,nil,language)
            local function check8(section,key,tag,lit)
                local menu=Sx.filterMenu
                local plain=Sp.filterMenu
                local shownCount,wanted=0,Sx[key] or "ALL"
                for value,button in pairs(Sx.filterChoices[key]) do
                    local twin=Sp.filterChoices[key][value]
                    check(button:IsShown(),tag..": "..value.." is shown")
                    -- Widths and places are the WhoWho look's.
                    eq(button:GetWidth(),twin:GetWidth(),tag..": "..value.." width")
                    check(#button.points==#twin.points and button.points[1][2]==twin.points[1][2] and button.points[1][3]==twin.points[1][3],tag..": "..value.." place")
                    local pieces=button.skinFilter
                    check(pieces~=nil,tag..": "..value.." is a radio choice")
                    if pieces.dot:IsShown() then shownCount=shownCount+1; eq(value,wanted,tag..": the dot is on the chosen choice") end
                    eq(pieces.dot:IsShown(),value==wanted,tag..": "..value.." dot")
                    eq(pieces.light:IsShown(),button==lit,tag..": "..value.." ring lit only while hovered")
                    check(pieces.light.atlas==pieces.ring.atlas and blend(pieces.light)=="ADD" and alpha(pieces.light)==.35,tag..": "..value.." the ring's light is its own art, added at .35")
                    -- No plate, no glow, no box, no check mark.
                    for name,art in pairs(button.skinArt or {}) do check(not art:IsShown(),tag..": "..value.." shows no "..name) end
                    check(hidden(button.indicator),tag..": "..value.." check mark is invisible")
                    check(button.background~=nil and hidden(button.background),tag..": "..value.." no box")
                    for _,child in ipairs(button.children) do
                        if child.kind=="Texture" and child.skinOwn and child:IsShown() then check(child==pieces.ring or child==pieces.light or child==pieces.dot,tag..": "..value.." has only the radio's pieces") end
                    end
                    -- Text: left-aligned from 24, ends 2 before the edge, whole, clear of the ring (3 to 19).
                    local label=button.label
                    check(label.justifyH=="LEFT" and #label.points==2 and label.points[1][1]=="LEFT" and label.points[1][4]==24 and label.points[2][1]=="RIGHT" and label.points[2][4]==-2,tag..": "..value.." text from 24 to 2 before the edge")
                    check(24+math.ceil(label:GetUnboundedStringWidth())+2<=button:GetWidth(),tag..": "..value.." text is not cut ("..label:GetText()..")")
                    check(#pieces.ring.points==1 and pieces.ring.points[1][1]=="LEFT" and pieces.ring.points[1][4]==3 and pieces.ring:GetWidth()==16 and pieces.ring:GetHeight()==16 and 3+16<=24,tag..": "..value.." ring: 16 at 3, centred in height")
                    check(pieces.ring.atlas=="common-radiobutton-circle" and pieces.dot.atlas=="common-radiobutton-dot" and above(pieces.light,pieces.ring) and above(pieces.dot,pieces.light),tag..": "..value.." the radio's art and order")
                end
                eq(shownCount,1,tag..": exactly one dot")
            end
            local function open(section,key)
                Sx.SetSection(section)
                Sx.facetLinks[key]:Click(); Sp.SetSection(section); Sp.facetLinks[key]:Click()
                check(Sx.filterMenu:IsShown() and Sp.filterMenu:IsShown(),tag0..": the menu opens in both looks")
            end
            for _,pair in ipairs(facets) do
                local section,key=pair[1],pair[2]
                local tag=tag0.." "..section.." "..key
                Sx.SetSection(section); Sx.roleFilter,Sx.classFilter,Sx.statusFilter=nil,nil,nil; Sx.Refresh()
                Sp.SetSection(section); Sp.roleFilter,Sp.classFilter,Sp.statusFilter=nil,nil,nil; Sp.Refresh()
                open(section,key); check8(section,key,tag.." opened")
                -- Hover lights the ring and nothing else; leaving puts it out.
                local values={}
                for value in pairs(Sx.filterChoices[key]) do values[#values+1]=value end
                table.sort(values)
                local hovered=Sx.filterChoices[key][values[1]]
                sx:fire(hovered,"OnEnter")
                eq(hovered.skinFilter.light:IsShown(),true,tag..": hover lights the ring")
                for _,value in ipairs(values) do if Sx.filterChoices[key][value]~=hovered then eq(Sx.filterChoices[key][value].skinFilter.light:IsShown(),false,tag..": only the hovered ring is lit") end end
                check8(section,key,tag.." hovered",hovered)
                sx:fire(hovered,"OnLeave")
                eq(hovered.skinFilter.light:IsShown(),false,tag..": leaving puts it out")
                check8(section,key,tag.." left")
                -- Closing the menu under the pointer: the client fires OnHide on the shown choices (the harness does not); no ring stays lit.
                sx:fire(hovered,"OnEnter")
                local shown={}
                for _,value in ipairs(values) do if Sx.filterChoices[key][value]:IsShown() then shown[#shown+1]=Sx.filterChoices[key][value] end end
                check(#shown==#values,tag..": all the choices were shown")
                Sx.filterMenu:Hide()
                for _,button in ipairs(shown) do sx:fire(button,"OnHide") end
                open(section,key)
                for _,value in ipairs(values) do eq(Sx.filterChoices[key][value].skinFilter.light:IsShown(),false,tag..": "..value.." no ring lit after the menu closed under the pointer") end
                check8(section,key,tag.." reopened")
                -- A click filters, closes the menu and the list is the WhoWho look's list.
                local pick=values[#values]
                if pick=="ALL" then pick=values[1] end
                Sx.filterChoices[key][pick]:Click(); Sp.filterChoices[key][pick]:Click()
                eq(Sx[key],pick,tag..": the click sets the filter"); check(not Sx.filterMenu:IsShown(),tag..": and closes the menu")
                eq(#Sx.filtered,#Sp.filtered,tag..": the list filters as in the WhoWho look")
                open(section,key); check8(section,key,tag.." after a click")
                -- Another page, then another facet and back.
                Sx.offset=1; Sx.Refresh(); check8(section,key,tag.." on another page")
                if section=="friend" then
                    for _,other in ipairs({"roleFilter","classFilter","statusFilter"}) do
                        if other~=key then open(section,other); check8(section,other,tag.." facet "..other); open(section,key); check8(section,key,tag.." back") end
                    end
                end
                -- Clear filter.
                Sx.facetLinks[key].clear:Click()
                eq(Sx[key],nil,tag..": clear removes the filter")
                open(section,key); check8(section,key,tag.." after Clear filter")
                Sx.filterMenu:Hide()
            end
            -- Only the choices change: not the links, the headings, the title, or other row buttons.
            local marked,total=0,0
            for _,node in ipairs(sx.nodes) do
                if node.kind=="Button" and node.skinFilter then marked=marked+1; check(node.parent==Sx.filterMenu and node.indicator~=nil,tag0..": a marked button is a choice of the menu") end
            end
            for key,options in pairs(Sx.filterChoices) do for _ in pairs(options) do total=total+1 end end
            eq(marked,total,tag0..": every choice is marked, and nothing else")
            for _,link in pairs(Sx.facetLinks) do check(link.skinFilter==nil,tag0..": a facet link is not a choice") end
            for _,tab in pairs(Sx.filters) do check(tab.skinFilter==nil,tag0..": a facet heading is not a choice") end
            check(Sx.rows[1].skinFilter==nil and Sx.sortButton.skinFilter==nil and Sx.filterToggle.skinFilter==nil,tag0..": other buttons are not choices")
        end
    end
end

-- 9. A palette change moves none of the hidden textures, and puts no tint on the diamond.
do
    p.ApplyInterfaceColor("beige")
    p.SetInterfaceColor("graphite")
    p.SetPaletteFill(U:CreateTexture(nil,"BACKGROUND"),p.colors.raised)
    check(#hiddenList>40,"many hidden textures were collected ("..#hiddenList..")")
    for _,item in ipairs(hiddenList) do
        check(hidden(item.texture) and item.texture.color==item.color and item.texture.vertexColor==item.vertexColor,item.tag..": still hidden and unchanged after a palette change")
    end
    for _,node in ipairs(s.nodes) do
        if node.kind=="Slider" then check(grey(node:GetThumbTexture(),1),"the diamond is untinted after a palette change") end
    end
end

-- 10. Nothing forgotten: on every page and dialog, in three widths and two languages, no visible texture of ours is left and no label has our fonts.
local function visible(node)
    while node do
        if node.shown==false then return false end
        if node.SetAlphaArgs and node.SetAlphaArgs[1]==0 then return false end
        node=node.parent
    end
    return true
end
-- Left as they were, each by name: the icons, the star, the scrim, the dashed ring of a placeholder achievement. The banners are audited here (alert) and in skin_banners_spec (the rest).
local exceptions={"LedgerGlyphs","LedgerActions","LedgerFavorite"}
local used={scrim=0,ring=0,icons=0}
local sliced=0
local function audit(world,sx,Sx,tag)
    for _,node in ipairs(sx.nodes) do
        -- Proven in the game: a margin of 0 on the left or right stretches the top and bottom border with the width.
        if node.kind=="Texture" and node.skinOwn and node.sliceMargins then
            sliced=sliced+1
            check(#node.sliceMargins==4,tag..": a texture of ours has four slice margins ("..tostring(node.atlas)..")")
            for i=1,4 do check(node.sliceMargins[i]>0,tag..": a texture of ours has a slice margin of 0 ("..tostring(node.atlas)..", margin "..i..")") end
        end
        -- The fake keeps the file name after a colour or an atlas replaced it, the client does not.
        if node.kind=="Texture" and type(node.texture)=="string" and node.texture:find("Ledger",1,true) and not node.color and not node.atlas and visible(node) then
            local kept
            for _,name in ipairs(exceptions) do if node.texture:find(name,1,true) then kept="icons" end end
            if node.parent==Sx.scrim then kept="scrim"
            elseif node.texture:find("LedgerRing",1,true) and node.parent.parent and node.parent.parent.circle==node.parent then kept="ring"
            end
            check(kept,tag..": a visible texture still uses our art: "..node.texture.." on "..tostring(node.parent and (node.parent.name or node.parent.kind)).." layer "..tostring(node.layer))
            used[kept]=used[kept]+1
        elseif node.kind=="FontString" and node.fontStyle and node.parent~=world.fontPreload then
            check(not tostring(node.fontStyle[1]):find("NotoSans",1,true) and not tostring(node.fontStyle[1]):find("Gelasio",1,true),tag..": a label uses our font ("..tostring(node.text)..")")
        end
    end
end
for _,width in ipairs({1284,1054,724}) do
    for _,language in ipairs({"enUS","frFR","deDE"}) do
        local tag=width.." "..language
        local w,sx,env,Sx=K.boot(width,{theme="forever"},nil,language)
        check(w.ForeverSkin.active(),tag..": the skin runs")
        local function step(what) audit(w,sx,Sx,tag.." "..what) end
        for _,section in ipairs({"friend","blacklist"}) do
            Sx.SetSection(section); step(section)
            if Sx.rows[1] and Sx.rows[1]:IsShown() then Sx.rows[1]:Click(); step(section.." with a row") end
            Sx.filterMenu:Show(); step(section.." filter menu"); Sx.filterMenu:Hide()
            Sx.addButton:Click(); step(section.." add dialog"); Sx.editor.Hide()
        end
        for _,section in ipairs({"guildBlacklist","encounters","achievements"}) do Sx.SetSection(section); step(section) end
        Sx.SetSection("encounters")
        for _,view in ipairs({"group","pvp","blacklist"}) do Sx.SetEncountersView(view); step("encounters "..view) end
        Sx.SetSection("settings")
        for _,tab in ipairs({"alerts","friends","encounters","changelog","general","transfer"}) do Sx.settingsTabs[tab]:Click(); step("settings "..tab) end
        -- The import confirmation, over the Import/Export page.
        local sent=assert(w.BlacklistTransfer.encode({export=function() return {regions={[3]={r001={membership="blacklist",identityState="resolved",fullName="New Player",reasonIds={"spam"}}}}} end},3,true))
        Sx.transfer.importField:SetText(sent); Sx.transfer.importButton:Click()
        check(Sx.transfer.dialog and Sx.transfer.dialog:IsShown(),tag..": the import confirmation opens")
        step("import confirmation"); Sx.transfer.dialog:Hide()
        w.BlacklistBanner.toggleTest(); step("test banner"); w.BlacklistBanner.hideTest()
        Sx.SetSection("friend")
        Sx.deleteDialog:Show(); step("delete dialog"); Sx.deleteDialog:Hide()
        Sx.copyBox:SetText("Frab Tester"); Sx.copyDialog:Show(); step("copy dialog"); Sx.copyDialog:Hide()
        w.GroupClear.Open(Sx.window,"pve"); step("clear dialog"); env.WhowhoGroupClearDialog:Hide()
    end
end
for name,seen in pairs(used) do check(seen>0,"exception still needed: "..name) end
check(sliced>100,"the slice guard saw many sliced textures of ours ("..sliced..")")

print(("RESULT skin controls %d passed"):format(count))
