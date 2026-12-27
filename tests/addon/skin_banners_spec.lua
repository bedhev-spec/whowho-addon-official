-- WoW Forever look, banners: the Blacklist alert and its samples, the achievement, update and save banners. Simulated.
-- The fake client has no layout engine: boxes are resolved from the anchors and sizes the addon sets.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local K=dofile(root.."/tests/addon/skin_support.lua")(root,H)
local T=dofile(root.."/tests/addon/save_reminder_support.lua")(root)
local unpack=table.unpack or unpack
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function eq(a,b,msg) check(a==b,msg.." (got "..tostring(a)..", want "..tostring(b)..")") end
local function near(a,b) return math.abs(a-b)<1e-6 end
local function alpha(t) return t.SetAlphaArgs and t.SetAlphaArgs[1] end
local function colorIs(c,hex)
    if not c then return false end
    for i=1,3 do if not near(c[i],tonumber(hex:sub(i*2-1,i*2),16)/255) then return false end end
    return true
end

-- Boxes in the frame's own units: x to the right, y up from the top (so below the top is negative).
local function box(node,root_,size)
    if node==root_ then return {l=0,r=size[1],t=0,b=-size[2]} end
    local rel=node.allPoints
    if rel then local b=box(rel,root_,size); return {l=b.l,r=b.r,t=b.t,b=b.b} end
    local out={}
    local width,height=node.width,node.height
    for _,pt in ipairs(node.points) do
        local name,target,rp,dx,dy=pt[1],pt[2],pt[3],pt[4] or 0,pt[5] or 0
        if type(target)~="table" then target=node.parent; rp=name end
        local rb=box(target,root_,size)
        rp=type(rp)=="string" and rp or name
        local x=rp:find("LEFT") and rb.l or rp:find("RIGHT") and rb.r or (rb.l+rb.r)/2
        local y=rp:find("TOP") and rb.t or rp:find("BOTTOM") and rb.b or (rb.t+rb.b)/2
        x,y=x+dx,y+dy
        if name:find("LEFT") then out.l=x elseif name:find("RIGHT") then out.r=x else out.cx=x end
        if name:find("TOP") then out.t=y elseif name:find("BOTTOM") then out.b=y else out.cy=y end
    end
    if out.l and not out.r then out.r=out.l+width elseif out.r and not out.l then out.l=out.r-width
    elseif not out.l then out.l=out.cx-width/2; out.r=out.cx+width/2 end
    if out.t and not out.b then out.b=out.t-height elseif out.b and not out.t then out.t=out.b+height
    elseif not out.t then out.t=out.cy+height/2; out.b=out.cy-height/2 end
    return out
end
local function lineHeight(label) local _,size=label:GetFont(); return math.ceil(size*1.3) end
local gold="FFD100"

-- Contrast of a text colour on the ground plus the body. Assumed: the rock is 18 % grey (its picture runs 13 to 18 %), tinted 1, .84, .72;
-- behind the banner a bright world at 60 % grey; the ground (alpha ga) and the body (black at .62 times alpha wa) lie over it.
local function lin(v) return v<=.03928 and v/12.92 or ((v+.055)/1.055)^2.4 end
local function lum(r,g,b) return .2126*lin(r)+.7152*lin(g)+.0722*lin(b) end
local function ratio(color,ga,wa)
    local tint,world,px={1,.84,.72},.6,{}
    for i=1,3 do px[i]=(.18*tint[i]*ga+world*(1-ga))*(1-.62*wa) end
    local a,b=lum(color[1],color[2],color[3])+.05,lum(px[1],px[2],px[3])+.05
    return a>b and a/b or b/a
end
-- ga, wa: the ground's and the body's alpha (the opacity setting, or 100 % for a plain body; 0 for text on the strip above it).
-- min: 4.5, except the alert's caption at opacity 50: it stands on the bare stone, 4.28 there; the WhoWho look's reasons line has 3.4 at that setting.
local function readable(label,tag,ga,wa,min)
    local r=ratio(label.textColor,ga,wa or ga)
    check(r>=(min or 4.5),tag.." reads on the ground and the body ("..string.format("%.2f",r)..")")
end

-- ---- Blacklist alert ----
local goldAtlas="loottoast-itemborder-gold"
local function under(node,frame)
    while node do if node==frame then return true end node=node.parent end
    return false
end
-- No texture of the gold frame or of the alert picture under the alert, shown or hidden, in any state.
local function noIcon(s,frame,tag)
    check(frame.skinIcon==nil and frame.skinPicture==nil,tag..": no icon fields")
    for _,node in ipairs(s.nodes) do
        if node.kind=="Texture" and under(node,frame) then
            check(node.atlas~=goldAtlas,tag..": no gold frame texture")
            check(not (type(node.texture)=="string" and node.texture:lower():find("test-alert",1,true)),tag..": no alert picture texture")
        end
    end
end
-- Text starts right of the frame's corner art: no label box reaches into the square from 0 to 11 at a corner.
local function clearOfCorners(frame,size,tag)
    local W,Hh=size[1],size[2]
    local labels={frame.skinCaption,frame.character,frame.reasons,frame.more}
    for _,label in ipairs(labels) do
        local b=box(label,frame.content,size)
        local right,bottom=b.r>W-11,b.b<-(Hh-11)
        local left,top=b.l<11,b.t>-11
        check(not (left and top) and not (right and top) and not (left and bottom) and not (right and bottom),tag..": text clear of the corner squares")
    end
    check(box(frame.skinCaption,frame.content,size).l==17 and box(frame.character,frame.content,size).l==17,tag..": caption and name start at 17")
end
-- The darkening over the ground: our picture, same rectangle, one sublevel above the ground, under the body and the edge (BORDER).
local function checkShade(frame,size,host,tag)
    local shade=frame.skinShade
    check(shade and shade.skinOwn and shade.dressed and type(shade.texture)=="string" and shade.texture:find("Media\\ForeverToastShade.tga",1,true),tag..": our shade picture")
    check(shade.layer=="BACKGROUND" and shade.sublevel==(frame.interior.sublevel or 0)+1,tag..": the shade lies one sublevel above the ground, under the edge and body")
    check(shade:IsShown() and shade.sliceMargins==nil and not shade.horizTile and not shade.vertTile,tag..": stretched, not sliced or tiled")
    local a,b=box(shade,host,size),box(frame.interior,host,size)
    check(near(a.l,b.l) and near(a.r,b.r) and near(a.t,b.t) and near(a.b,b.b),tag..": the shade has the ground's rectangle")
end
-- The body (plain black at .62) and its line (8C734A at .9), one sublevel each above the shade, so under the edge. cut: the body's top
-- from the host's top, nil with no caption: then the body starts at the ground's top and the line is hidden. The other sides are the ground's.
local function checkBody(frame,host,size,cut,tag)
    local body,W,Hh=frame.skinBody,size[1],size[2]
    local c=body.color
    check(body.skinOwn and body.dressed and c and c[1]==0 and c[2]==0 and c[3]==0 and c[4]==.62,tag..": the body is plain black at .62")
    check(body.layer=="BACKGROUND" and body.sublevel==frame.skinShade.sublevel+1 and body:IsShown(),tag..": the body lies one sublevel above the shade")
    local b=box(body,host,size)
    check(near(b.l,4) and near(b.r,W-4) and near(b.b,-(Hh-4)) and near(b.t,-(cut or 4)),tag..": the body lies 4 px inside, its top "..(cut or 4).." px down")
    local line=body.line
    check(line.skinOwn and line.dressed and colorIs(line.color,"8C734A") and line.color[4]==.9,tag..": the line is 8C734A at .9")
    check(line.layer=="BACKGROUND" and line.sublevel==body.sublevel+1,tag..": the line lies one sublevel above the body")
    eq(line:IsShown(),cut~=nil,tag..": the line is shown only with a caption")
    if cut then
        local l=box(line,host,size)
        check(near(l.l,4) and near(l.r,W-4) and near(l.t,-cut) and near(l.b,-cut-1),tag..": the line is 1 px at the body's top, 4 px in on both sides")
    end
end
local function checkAlert(frame,tag,s)
    local content=frame.content
    local W,Hh=content.width,content.height
    local size={W,Hh}
    -- Height: the text with the prototype's margins; no icon sets a minimum.
    local n,r=frame.character.height,frame.reasons.height
    local more=frame.more
    local m=frame.groupProgress and math.ceil(more:GetStringHeight()) or 0
    local want=26+6+n+2+r+7+(frame.groupProgress and frame.groupProgress*(3+m) or 0)+9
    check(near(Hh,want) and near(frame:GetHeight(),want*1.1),tag..": the height fits the text (got "..Hh..", want "..want..")")
    check(near(W,frame:GetWidth()*10/11),tag..": the content keeps its 10/11 of the width")
    checkBody(frame,content,size,27,tag)
    check(frame.skinBody.points[1][2]==content,tag..": the body hangs on the content")
    local cb=box(frame.skinCaption,content,size)
    local capH=lineHeight(frame.skinCaption)
    check(cb.t==-9 and cb.t-capH>=-27 and cb.r<=W,tag..": the caption stands 9 px under the top, in the strip above the line")
    check(near(cb.r-cb.l,W-9-8-13),tag..": the caption has the text width")
    local nb,rb=box(frame.character,content,size),box(frame.reasons,content,size)
    check(nb.l==17 and nb.t==-32 and nb.r<=W-13+1e-6,tag..": the name starts 17 px in and 32 px down, inside the body")
    check(near(nb.r-nb.l,W-9-8-13) and near(rb.r-rb.l,W-9-8-13),tag..": name and reasons have the text width")
    check(rb.t==nb.b-2 and rb.l==nb.l and rb.r<=W-13+1e-6,tag..": the reasons follow the name")
    local last=rb
    if frame.groupProgress then
        local mb=box(more,content,size)
        check(mb.t==rb.b-3 and mb.l==nb.l and mb.r<=W-13+1e-6,tag..": the count follows the reasons, inside the body")
        last=mb
    end
    check(last.b>=-(Hh-16)-1e-6,tag..": the last line stays 16 px above the banner's bottom ("..(last.b+Hh)..")")
    local ground=box(frame.interior,content,size)
    check(near(ground.l,4) and near(ground.t,-4) and near(ground.r,W-4) and near(ground.b,-(Hh-4)),tag..": the ground lies 4 px inside on all sides")
    clearOfCorners(frame,size,tag)
    checkShade(frame,size,content,tag)
    noIcon(s,frame,tag)
end

local function alertFrame(width,saved,language)
    local p,s,e,S=K.boot(width,saved,nil,language)
    p.BlacklistBanner.toggleTest()
    return p,e.WhowhoBlacklistTestBanner,e,s,S
end

for _,language in ipairs({"enUS","frFR","deDE"}) do
    local p,f,e,s=alertFrame(1284,{theme="forever"},language)
    local B=p.BlacklistBanner
    local tag="alert "..language
    check(f:IsShown() and f.content.template=="BackdropTemplate","the Test banner shows, its content made for a backdrop")
    local backdrop=f.content.backdrop
    check(backdrop and backdrop.edgeFile==p.media.."ForeverToastEdge.tga" and backdrop.edgeSize==26 and backdrop.tileEdge and backdrop.bgFile==nil,tag..": our frame edge, 26 px, no backdrop ground")
    eq(f.skinCaption:GetText(),language=="frFR" and "Joueur sur liste noire" or p.L("Blacklisted player"),tag..": the caption")
    check(f.skinCaption.skinOwn and colorIs(f.skinCaption.textColor,gold),tag..": the caption is gold")
    local ground=f.interior
    check(ground.texture==p.ForeverSkin.kit.rock and ground.horizTile and ground.vertTile and ground.dressed,tag..": the interior is the tiled rock")
    check(near(ground.vertexColor[1],1) and near(ground.vertexColor[2],.84) and near(ground.vertexColor[3],.72) and ground.desaturated==false and ground.sliceMargins==nil,tag..": tinted 1, .84, .72, unsliced")
    check(f.rim.dressed and alpha(f.rim)==0,tag..": the bronze rim is gone")
    for _,label in ipairs(f.labels) do
        check(label.justifyH=="LEFT" and label.shadowColor[4]==1 and label.shadowOffset[1]==1 and label.shadowOffset[2]==-1,tag..": left-aligned lettering with its shadow")
        eq(label:GetFont(),"SIMULATED_NATIVE_FONT",tag..": the client's font")
        check(label.layer=="OVERLAY",tag..": above the art")
    end
    check(colorIs(f.character.textColor,gold) and colorIs(f.reasons.textColor,"EFE6D6"),tag..": gold name without a class, body reasons")
    check(f.rim.layer=="BORDER","the rim stays on BORDER")
    local ga=p.db.bannerOpacity/100
    readable(f.character,tag.." name",ga); readable(f.reasons,tag.." reasons",ga); readable(f.skinCaption,tag.." caption",ga,0)
    checkAlert(f,tag.." test",s)
    check(f.skinCaption.parent==f.content,tag..": the caption hangs on the scaled content")
end

-- Reasons on two lines in French and German, with and without a class, then a second alert on the same frame.
for language,long in pairs({frFR="Spam, publicité, harcèlement, comportement toxique, triche, vente de comptes, insultes répétées en groupe",
    deDE="Spam, Werbung, Belästigung, toxisches Verhalten, Betrug, Kontoverkauf, wiederholte Beleidigungen in der Gruppe"}) do
    local p,f,_,s=alertFrame(1284,{theme="forever"},language)
    local B=p.BlacklistBanner
    B.hideTest()
    B.showLive("Aaaaaaaaaaaaaaaa",long,nil,nil)
    local live=p.env and nil
    local frame=_G and nil
    for _,node in ipairs(f.parent.children) do if node.name=="WhowhoBlacklistLiveBanner" then frame=node end end
    check(frame and frame:IsShown(),"a live alert shows")
    checkAlert(frame,"live long "..language,s)
    check(frame.reasons.height>=2*lineHeight(frame.reasons) and frame.reasons.height==2*lineHeight(frame.reasons) or frame.reasons.height>2*lineHeight(frame.reasons),"the reasons take several lines")
    local tall=frame:GetHeight()
    check(colorIs(frame.character.textColor,gold),"no class: gold")
    B.showLive("Bob","Spam",nil,"PRIEST")
    checkAlert(frame,"second alert, short",s)
    check(frame:GetHeight()<tall and frame.reasons:GetText()=="Spam","the second alert is sized to its own text, not the first's")
    check(not colorIs(frame.character.textColor,gold),"a priest keeps the class colour (white), not gold")
    B.showLive("Cat","Spam",nil,"MAGE")
    check(not colorIs(frame.character.textColor,gold),"a class keeps its colour")
    B.showLive("Dan","Spam",nil,nil)
    check(colorIs(frame.character.textColor,gold),"the next alert without a class is gold again")
end

-- "+N others nearby": at rest, in the middle of its growth, and the samples at three widths.
do
    local p,_,e,s=alertFrame(1284,{theme="forever"},"enUS")
    local B=p.BlacklistBanner
    B.hideTest()
    local plain=B.createPreview(e.UIParent,"Chromie","Griefing · Ninja looting")
    local counted=B.createPreview(e.UIParent,"Rexxar","Harassment / toxicity",2,"HUNTER")
    local twin=B.createPreview(e.UIParent,"Chromie","Griefing · Ninja looting",2)
    for _,width in ipairs({341,300,290,270,237,236,200}) do
        local tag="sample "..width
        plain:SizeForWidth(width)
        check(plain:GetFrameLevel()>=e.UIParent:GetFrameLevel()+5,tag..": above its parent's own art by level")
        local hp=plain:SizeForWidth(width)
        checkAlert(plain,tag.." plain",s)
        local hc=counted:SizeForWidth(width)
        checkAlert(counted,tag.." with a count",s)
        check(hc>hp and hp==plain:GetHeight(),tag..": the count adds a line")
        counted.groupProgress=.5
        local hm=counted:SizeForWidth(width)
        checkAlert(counted,tag.." growing",s)
        check(hm>hp and hm<hc,tag..": half way, the height is between ("..hp..","..hm..","..hc..")")
        -- The same name and reasons with a count that has not started to grow: exactly the plain height.
        twin.groupProgress=0
        eq(twin:SizeForWidth(width),hp,tag..": at the start of its growth the count has not grown the banner")
        counted.groupProgress=1
        local small=(width*10/11)<215
        local _,size=plain.character:GetFont()
        eq(size,small and 15 or 18,tag..": the name size")
        local _,rsize=plain.reasons:GetFont()
        eq(rsize,small and 11 or 12,tag..": the reasons size")
    end
    -- The limit of the small sizes: 215 layout units itself is normal, just under it is small.
    for _,edge in ipairs({{236.5,18,12},{236.49,15,11}}) do
        plain:SizeForWidth(edge[1])
        local _,size=plain.character:GetFont()
        local _,rsize=plain.reasons:GetFont()
        check(near(plain.content.width,edge[1]*10/11) and size==edge[2] and rsize==edge[3],"width "..edge[1]..": name "..size.." and reasons "..rsize.." (want "..edge[2].." and "..edge[3]..")")
    end
    -- Mid-growth sizing that is cut short leaves no height behind.
    local cut=0
    local result=counted:SizeForWidth(341)
    check(result and counted.skinHeight==result,"the painter hands the height back through the frame")
    local stale
    counted.groupProgress=.3
    local h=B.createPreview(e.UIParent,"Zed","Spam",2).SizeForWidth(counted,341,function() cut=cut+1; return cut<2 end)
    check(h==nil,"a sizing that loses its owner returns no height")
    check(counted.skinHeight==nil,"and leaves none in the frame")
end

-- Opacity: the ground, shade and body move; text, line and edge do not.
for _,value in ipairs({50,72,100}) do
    local p,f,_,s=alertFrame(1284,{theme="forever",bannerOpacity=value},"enUS")
    local tag="opacity "..value
    local a=value/100
    check(near(alpha(f.interior),a),tag..": the ground")
    check(alpha(f.skinBody) and near(alpha(f.skinBody),a) and alpha(f.skinShade) and near(alpha(f.skinShade),a),tag..": the body and the shade")
    check(alpha(f.skinBody.line)==nil,tag..": the line stays")
    for _,label in ipairs(f.labels) do readable(label,tag.." text",a,label==f.skinCaption and 0 or nil,label==f.skinCaption and value==50 and 4.2 or nil) end
    for _,label in ipairs(f.labels) do check(alpha(label)==nil and label.shadowColor[4]==1,tag..": lettering and its shadow stay") end
    check(alpha(f.content)==nil and f.rim.SetAlphaArgs[1]==0,tag..": the edge stays")
    noIcon(s,f,tag)
    -- Changed while shown, in both directions, also on a sample.
    local B=p.BlacklistBanner
    local sample=B.createPreview(f.parent,"Chromie","Spam")
    for _,next in ipairs({50,100,72}) do
        B.setOpacity(next)
        for _,frame in ipairs({f,sample}) do
            check(near(alpha(frame.interior),next/100) and alpha(frame.skinBody) and near(alpha(frame.skinBody),next/100) and alpha(frame.skinShade) and near(alpha(frame.skinShade),next/100) and alpha(frame.skinBody.line)==nil,tag.." -> "..next..": ground, shade and body follow, the line stays")
            check(frame.labels[1].shadowColor[4]==1 and frame.shadowed==nil,tag.." -> "..next..": the shadow stays on")
        end
    end
end

-- ---- Achievement, update and save banners ----
local function login(plain,language)
    local p,s,e=H.fresh(root,K.prefs({theme=not plain and "forever" or nil}),{1284,800},{region=3,time=1000})
    if language then e.GetLocale=function() return language end end
    local r={now=0,timers={},p=p,s=s,e=e}
    e.InCombatLockdown=function() return false end
    e.C_Timer={NewTimer=function(delay,cb)
        local t={due=r.now+delay,cb=cb}
        function t:Cancel() self.cancelled=true end
        r.timers[#r.timers+1]=t
        return t
    end}
    e.C_Sound={PlaySoundWithOptions=function() end}
    if not plain then K.install(e) end
    -- True Colors is already seen: the theme earns it, and its banner would come first.
    e.WhowhoAchievementDB={version=1,veteran=true,regions={[3]={earned={["whowho.new-chapter"]={at=1,announced=true},["whowho.thanks"]={at=1,announced=true},["whowho.true-colors"]={at=1,announced=true}},keys={}}}}
    s:event("ADDON_LOADED","WhoWho")
    function r.advance(dt)
        local target=r.now+dt
        while true do
            local nxt
            for _,t in ipairs(r.timers) do
                if not t.cancelled and not t.fired and t.due<=target and (not nxt or t.due<nxt.due) then nxt=t end
            end
            if not nxt then break end
            r.now=nxt.due; nxt.fired=true; nxt.cb()
        end
        r.now=target
    end
    s:event("PLAYER_ENTERING_WORLD"); s:event("LOADING_SCREEN_DISABLED")
    r.advance(15)
    return r
end
local function idsOf(p,n)
    local ids={}
    for _,row in ipairs(p.AchievementCatalog.list) do
        if row.id~="whowho.new-chapter" and row.id~="whowho.thanks" and #ids<n then ids[#ids+1]=row.id end
    end
    return ids
end
-- Shows one banner for these ids and lets it end with its gap, so the next one can follow.
local function showIds(r,ids)
    for _,id in ipairs(ids) do r.p.AchievementBanner.enqueue(id) end
    r.advance(1.01)
    return r.e.WhowhoAchievementBanner
end
local function finish(r) r.advance(8); r.advance(30.01) end

-- Nothing of our own art is visible but the glow and its glints (named).
local function visible(node)
    while node do
        if node.shown==false or node.SetAlphaArgs and node.SetAlphaArgs[1]==0 then return false end
        node=node.parent
    end
    return true
end
local glowSeen=0
local function noOurArt(s,tag)
    for _,node in ipairs(s.nodes) do
        if node.kind=="Texture" and type(node.texture)=="string" and node.texture:find("Ledger",1,true) and not node.color and not node.atlas and visible(node) then
            check(node.texture:find("LedgerGlow",1,true),tag..": a visible texture still uses our art: "..node.texture)
            glowSeen=glowSeen+1
        end
    end
end

local function checkToast(f,kind,n,tag)
    local size={400,f.height}
    local single=kind~="summary"
    eq(f.medallion:IsShown(),single,tag..": the medallion")
    eq(f.caption:IsShown(),single,tag..": the caption")
    eq(f.rule:IsShown(),single,tag..": the rule line")
    eq(f.hint:IsShown(),not single,tag..": the hint")
    local discs,medals=0,0
    for i=1,3 do
        if f.discs[i]:IsShown() then discs=discs+1 end
        if f.medals[i]:IsShown() then medals=medals+1 end
        check(f.discs[i].texture==nil and f.discs[i].atlas==nil,tag..": disc "..i.." draws nothing")
        check(f.medals[i].texCoord==nil,tag..": picture "..i.." is whole")
    end
    eq(discs,single and 0 or math.min(n,3),tag..": the discs of the summary")
    eq(medals,single and 0 or math.min(n,3),tag..": the summary pictures")
    eq(#f.title.points,1,tag..": the title has one anchor")
    eq(#f.caption.points,single and 1 or #f.caption.points,tag..": the caption has one anchor")
    check(f.medallion.texCoord==nil,tag..": the picture is whole")
    check(f.rimLight.texture==nil and f.rim.SetAlphaArgs[1]==0,tag..": the rim and its flash have no art")
    -- The achievement banner always has its caption: the summary has none of the strip, single and update have it.
    local cut=single and 27 or nil
    checkBody(f,f,size,cut,tag)
    check(near(alpha(f.interior),.9) and alpha(f.skinBody)==nil and alpha(f.skinBody.line)==nil,tag..": a fixed 90 % ground, a plain body and line")
    local box_=function(node) return box(node,f,size) end
    local body=box_(f.skinBody)
    if single then
        local pb=box_(f.medallion)
        check(near(pb.r-pb.l,68) and near(pb.b-pb.t,-68) and pb.l==14 and near((pb.t+pb.b)/2,-f.height/2),tag..": the picture is 68 px, 14 from the left, centred")
        local tb=box_(f.title)
        check(tb.l==100 and tb.r<=body.r and tb.t<=body.t-2,tag..": the title lies in the body")
        local cb=box_(f.caption)
        check(cb.l==100 and cb.t==-10 and cb.t-16>=-27 and cb.l>pb.r,tag..": the caption is 100 from the left, 10 down, in the strip above the line")
        local rb=box_(f.rule)
        check(rb.l==tb.l and rb.r<=body.r and rb.b>=body.b,tag..": the rule line lies in the body")
        check(rb.t-f.rule:GetStringHeight()>=body.b,tag..": and so does its last line")
        eq(f.title.width,278,tag..": the title width")
        eq(f.rule.width,278,tag..": the rule width")
    else
        local tb=box_(f.title)
        check(tb.l>=body.l and tb.r<=body.r,tag..": the summary title lies in the body")
        eq(f.title.width,228,tag..": the summary title width")
        eq(f.hint.width,228,tag..": the hint width")
        local hb=box_(f.hint)
        check(hb.r<=body.r and hb.b>=body.b,tag..": the hint lies in the body")
        for i=1,math.min(n,3) do
            local mb=box_(f.medals[i])
            check(near(mb.r-mb.l,52) and mb.l>=0 and mb.r<tb.l and mb.t<=0 and mb.b>=-f.height,tag..": picture "..i.." is 52 px, left of the title, in the banner")
        end
    end
    for _,label in ipairs(f.labels) do
        -- Hidden ones too: the next arrangement shows them with the same look.
        eq(label:GetFont(),"SIMULATED_NATIVE_FONT",tag..": the client's font")
        check(label.shadowColor[1]==0 and label.shadowColor[4]==1 and label.shadowOffset[1]==1 and label.shadowOffset[2]==-1,tag..": the shadow stays on")
    end
    -- On the body; the caption stands on the strip, the bare stone.
    readable(f.title,tag.." title",.9,1); readable(f.rule,tag.." rule",.9,1); readable(f.hint,tag.." hint",.9,1); readable(f.caption,tag.." caption",.9,0)
    -- The corner art: no shown text reaches into the square from 0 to 11 at a corner.
    for _,label in ipairs(f.labels) do
        if label:IsShown() and #label.points>0 then
            local b=box_(label)
            local right,bottom,left,top=b.r>389,b.b<-(f.height-11),b.l<11,b.t>-11
            check(not ((left or right) and (top or bottom)),tag..": text clear of the corner squares")
        end
    end
    checkShade(f,size,f,tag)
    check(alpha(f.skinShade) and near(alpha(f.skinShade),.9),tag..": the shade has the ground's fixed .9")
    local ground=box_(f.interior)
    check(near(ground.l,4) and near(ground.t,-4) and near(ground.r,396) and near(ground.b,-(f.height-4)),tag..": the ground lies 4 px inside on all sides")
    check(near(f.interior.vertexColor[2],.84),tag..": tinted ground")
end

-- The pictures stand where they stand without the theme: size and anchor of the single picture and of the summary's, in both looks.
local function placeOf(node)
    local pt=node.points[1]
    return ("%s x %s, %s %s %s"):format(node.width,node.height,tostring(pt[1]),tostring(pt[4]),tostring(pt[5]))
end
local function picturesOf(r,kind)
    local f
    if kind=="update" then r.p.AchievementBanner.enqueueUpdate("9.9.9"); r.advance(1.01); f=r.e.WhowhoAchievementBanner
    else f=showIds(r,idsOf(r.p,kind=="summary" and 3 or 1)) end
    local list={placeOf(f.medallion)}
    if kind=="summary" then for i=1,3 do list[#list+1]=placeOf(f.medals[i]) end end
    finish(r)
    return table.concat(list,"; ")
end
do
    local skin,plain=login(),login(true)
    for _,kind in ipairs({"single","summary","update"}) do
        eq(picturesOf(skin,kind),picturesOf(plain,kind),kind..": the pictures stand where they do without the theme")
    end
end

do
    local r=login()
    local p=r.p
    local f=showIds(r,idsOf(p,1))
    check(f and f:IsShown() and f.template=="BackdropTemplate" and f.backdrop and f.backdrop.edgeSize==26 and f.backdrop.edgeFile==p.media.."ForeverToastEdge.tga","the banner frame draws our frame edge itself")
    checkToast(f,"single",1,"one achievement")
    noOurArt(r.s,"one achievement")
    check(colorIs(f.title.textColor,gold) and colorIs(f.caption.textColor,gold),"gold title and caption")
    check(f.interior.dressed and f.interior.texture==p.ForeverSkin.kit.rock,"the ground is the rock")
    finish(r)
    for _,n in ipairs({2,3,5}) do
        f=showIds(r,idsOf(p,n))
        checkToast(f,"summary",n,n.." achievements")
        finish(r)
        for i=1,3 do check(f.discs[i].texture==nil,n.." achievements: disc "..i.." draws nothing after the effects") end
    end
    -- The update banner on the same frame, then one achievement again.
    p.AchievementBanner.enqueueUpdate("9.9.9")
    r.advance(1.01)
    f=r.e.WhowhoAchievementBanner
    check(f:IsShown() and f.title:GetText()=="Version 9.9.9","the update banner shows")
    checkToast(f,"update",1,"update")
    check(f.medallion.texture==p.media.."MascotBadge.tga","the mascot picture")
    finish(r)
    f=showIds(r,idsOf(p,1))
    checkToast(f,"single",1,"one again")
    finish(r)
    f=showIds(r,idsOf(p,3))
    checkToast(f,"summary",3,"three again")
    -- Click and dismiss, as without the theme.
    f.pointerOver=true
    f.scripts.OnMouseUp(f,"RightButton")
    check(not f:IsShown(),"a right click dismisses the banner")
end

-- A rule of two lines makes the banner of one achievement taller; both lines stay in the body.
for _,language in ipairs({"enUS","frFR","deDE"}) do
    local r=login(nil,language)
    local f=showIds(r,{"whowho.true-colors"})
    eq(f.rule:GetText(),r.p.L(r.p.AchievementCatalog.byId["whowho.true-colors"].line),language..": the True Colors line")
    eq(f.height,112,language..": two lines make it 112 tall")
    checkToast(f,"single",1,language.." True Colors")
end

-- The summary shows no leftover of the single arrangement, and the update after it shows none of the summary.
do
    local r=login()
    local f=showIds(r,idsOf(r.p,3))
    finish(r)
    r.p.AchievementBanner.enqueueUpdate("9.9.9")
    r.advance(1.01)
    local ok=true
    for i=1,3 do ok=ok and not f.discs[i]:IsShown() and not f.medals[i]:IsShown() end
    check(ok and not f.hint:IsShown(),"nothing of the summary stays")
    local body=f.skinBody.points
    eq(#body,2,"the body has its two corners only")
    eq(body[1][5],-27,"the body starts under the strip, where the single arrangement puts it")
    check(f.skinBody.line:IsShown(),"and the line is back")
end

-- ---- Save reminder ----
local function reminder(prefs)
    local r=T.login{prefs=prefs or {theme="forever"},timers=true,env=function(e) K.install(e) end}
    r.enter(); r.advance(180); r.change(); r.advance(45*60)
    return r,r.card()
end
do
    local r,f=reminder()
    check(f and f:IsShown() and r.shown(),"the reminder shows")
    check(f.template=="BackdropTemplate" and f.backdrop and f.backdrop.edgeSize==26 and f.backdrop.edgeFile==r.p.media.."ForeverToastEdge.tga","the reminder frame draws our frame edge")
    check(f.interior.dressed and near(alpha(f.interior),.9),"a fixed 90 % ground")
    noOurArt(r.s,"save reminder")
    local close=f.close
    check(close.skinClose and close.skinArt and close.skinArt.face and close.skinArt.face.atlas=="RedButton-Exit","the window's red close button")
    check(close.width==24 and close.height==24,"24 px")
    local cb=box(close,f,{400,94})
    local tb=box(f.title,f,{400,94})
    local rb=box(f.rule,f,{400,94})
    check(cb.l>tb.r and cb.l>rb.r,"the close button is clear of the title and the rule line ("..cb.l.." > "..tb.r..")")
    check(near(cb.r,390) and near(cb.t,-9) and near(cb.l,366) and near(cb.b,-33),"the close button: TOPRIGHT at -10, -9 (centre 22 from the right, 21 from the top)")
    check(cb.r<=400 and cb.t<=0 and cb.b>=-94 and cb.l>=0,"the close button lies inside the frame")
    check(cb.l>366-1e-6 and tb.r<=362+1e-6,"the title ends at 362, clear of the button")
    check(cb.l+12<389 and -(cb.t-12)>11,"the button's centre is outside the corner square")
    eq(close:GetFrameLevel(),f:GetFrameLevel()+3,"the close button lies three levels above the banner")
    checkBody(f,f,{400,94},nil,"the reminder")
    local body=box(f.skinBody,f,{400,94})
    check(tb.l>=body.l and rb.b>=body.b and tb.t<=body.t,"title and rule lie in the body")
    check(near(tb.l,100) and near(tb.t,-16) and tb.r<=body.r,"the title starts at 100, 16 from the top, inside the body")
    local ground=box(f.interior,f,{400,94})
    check(near(ground.l,4) and near(ground.t,-4) and near(ground.r,396) and near(ground.b,-90) and near(f.interior.vertexColor[2],.84),"the reminder ground lies 4 px inside, tinted")
    for _,label in ipairs({f.title,f.rule}) do
        local b=box(label,f,{400,94})
        check(not ((b.l<11 or b.r>389) and (b.t>-11 or b.b<-83)),"the reminder text is clear of the corner squares")
    end
    local _,plainCard=reminder({})
    eq(placeOf(f.medallion),placeOf(plainCard.medallion),"the reminder's picture stands where it does without the theme")
    check(f.medallion.texCoord==nil and f.medallion.width==68 and f.title.layer=="OVERLAY","a whole 68 px picture under the lettering on OVERLAY")
    check(colorIs(f.title.textColor,gold),"gold title")
    readable(f.title,"reminder title",.9,1); readable(f.rule,"reminder rule",.9,1)
    for _,node in ipairs(r.s.nodes) do check(node.atlas~="loottoast-itemborder-gold","the reminder has no gold frame texture") end
    for _,label in ipairs(f.labels) do
        eq(label:GetFont(),"SIMULATED_NATIVE_FONT","the reminder uses the client's font")
        check(label.shadowColor[4]==1 and label.shadowOffset[1]==1 and label.shadowOffset[2]==-1,"the reminder's lettering keeps its shadow")
    end
    -- The click reloads, the close button dismisses.
    f.scripts.OnClick(f,"LeftButton")
    eq(r.reloads,1,"a click reloads once")
    close:Click()
    check(not f:IsShown() and not r.shown(),"the close button dismisses the banner")
end

-- ---- Click, drag, dismiss and timers of the alert, with the theme on ----
do
    local p,f,e,s=alertFrame(1284,{theme="forever"},"enUS")
    local B=p.BlacklistBanner
    e.InCombatLockdown=function() return false end
    B.hideTest(); B.toggleTest()
    f.pointerOver=true
    f.scripts.OnDragStart(f)
    check(f.moving,"the Test banner can be dragged")
    f.scripts.OnDragStop(f)
    check(not f.moving,"and dropped")
    f.scripts.OnMouseDown(f,"RightButton"); f.scripts.OnMouseUp(f,"RightButton")
    check(not f:IsShown() and not B.testShown(),"a right click hides the Test banner")
    B.toggleTest()
    local update=f.scripts.OnUpdate
    check(update~=nil,"the Test banner runs its timer")
    for _=1,8 do update(f,1) end
    check(f:IsShown(),"it holds for 8 seconds")
    update(f,1)
    update(f,.5)
    check(not f:IsShown(),"and fades out after")
    -- The live alert: a right click hides, a left click after the delay opens the entry; the pulse sizes on the new height.
    local opened=0
    p.Shell.OpenBlacklistEntry=function() opened=opened+1 end
    local clock=1000
    e.GetTime=function() return clock end
    B.showLive("Chromie","Spam",{id="x"},nil)
    local live=e.WhowhoBlacklistLiveBanner
    live.pointerOver=true
    live.scripts.OnMouseDown(live,"LeftButton"); live.scripts.OnMouseUp(live,"LeftButton")
    eq(opened,0,"a press right after the paint opens nothing")
    clock=clock+1
    live.scripts.OnMouseDown(live,"LeftButton"); live.scripts.OnMouseUp(live,"LeftButton")
    eq(opened,1,"a left click opens the entry")
    local before=live:GetHeight()
    B.addLive(1,function() return true end)
    for _=1,3 do B.advanceLive(.1,false,function() return true end) end
    check(live:GetHeight()>before and live.content:GetScale()>1.1-1e-9,"the count grows the banner and pulses it")
    for _=1,6 do B.advanceLive(.1,false,function() return true end) end
    check(live.groupProgress==1 and near(live.content:GetScale(),1.1),"the growth ends at rest")
    live.scripts.OnMouseDown(live,"RightButton"); live.scripts.OnMouseUp(live,"RightButton")
    check(not live:IsShown(),"a right click hides the live alert")
end

check(glowSeen>0,"the glow exception is still needed")
print(("RESULT skin banners %d passed"):format(count))
