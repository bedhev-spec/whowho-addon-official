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

-- Contrast of a text colour on the ground plus the well. The ground art is not known: the lightest plausible grey of the dark plate.
local function lin(v) return v<=.03928 and v/12.92 or ((v+.055)/1.055)^2.4 end
local function lum(r,g,b) return .2126*lin(r)+.7152*lin(g)+.0722*lin(b) end
local function ratio(color)
    local ground=.19
    local shade=ground*(1-.62)
    local a,b=lum(color[1],color[2],color[3])+.05,lum(shade,shade,shade)+.05
    return a>b and a/b or b/a
end
local function readable(label,tag) check(ratio(label.textColor)>=4.5,tag.." reads on the ground and the well ("..string.format("%.2f",ratio(label.textColor))..")") end

-- ---- Blacklist alert ----
local function wells(frame) local list={} for _,part in pairs(frame.skinWell) do list[#list+1]=part end return list end
local function checkAlert(frame,tag,expect)
    local content=frame.content
    local W,Hh=content.width,content.height
    local size={W,Hh}
    local small=W<270
    local icon=small and 50 or 62
    local left=small and 64 or 78
    -- Height: the text with the prototype's margins, never under the icon's own.
    local n,r=frame.character.height,frame.reasons.height
    local more=frame.more
    local m=frame.groupProgress and math.ceil(more:GetStringHeight()) or 0
    local want=math.max(icon+20,26+6+n+2+r+7+(frame.groupProgress and frame.groupProgress*(3+m) or 0)+9)
    check(near(Hh,want) and near(frame:GetHeight(),want*1.1),tag..": the height fits the text (got "..Hh..", want "..want..")")
    check(near(W,frame:GetWidth()*10/11),tag..": the content keeps its 10/11 of the width")
    local well=box(frame.skinWell.fill,content,size)
    check(well.l==left and near(well.r,W-9) and well.t==-26 and near(well.b,-(Hh-9)),tag..": the well lies right of the icon with 9 px right and below")
    check(well.l>=0 and well.r<=W and well.t<=0 and well.b>=-Hh,tag..": the well stays in the banner")
    local ib=box(frame.skinIcon,content,size)
    check(ib.r<well.l and ib.l>=0 and ib.t<=0 and ib.b>=-Hh and near(ib.r-ib.l,icon),tag..": the icon stands left of the well, whole, "..icon.." px")
    local pb=box(frame.skinPicture,content,size)
    check(pb.l>ib.l and pb.r<ib.r and pb.t<ib.t and pb.b>ib.b,tag..": the picture stays inside its gold frame")
    local cb=box(frame.skinCaption,content,size)
    local capH=lineHeight(frame.skinCaption)
    check(cb.l>ib.r and cb.t<=0 and cb.t-capH>well.t and cb.r<=W,tag..": the caption stands above the well, clear of the icon")
    local nb,rb=box(frame.character,content,size),box(frame.reasons,content,size)
    check(nb.l==well.l+8 and nb.t==well.t-6 and nb.r<=well.r,tag..": the name starts 8 px in and 6 px under the top, inside the well")
    check(rb.t==nb.b-2 and rb.l==nb.l and rb.r<=well.r,tag..": the reasons follow the name")
    local last=rb
    if frame.groupProgress then
        local mb=box(more,content,size)
        check(mb.t==rb.b-3 and mb.l==nb.l and mb.r<=well.r,tag..": the count follows the reasons, inside the well")
        last=mb
    end
    check(last.b-well.b>=7-1e-6,tag..": 7 px of well under the last line ("..(last.b-well.b)..")")
    check(frame.skinWell.fill.points[1][2]==content,tag..": the well hangs on the content")
    if expect then expect(frame) end
end

local function alertFrame(width,saved,language)
    local p,s,e,S=K.boot(width,saved,nil,language)
    p.BlacklistBanner.toggleTest()
    return p,e.WhowhoBlacklistTestBanner,e,s,S
end

for _,language in ipairs({"enUS","frFR"}) do
    local p,f,e=alertFrame(1284,{theme="forever"},language)
    local B=p.BlacklistBanner
    local tag="alert "..language
    check(f:IsShown() and f.content.template=="BackdropTemplate","the Test banner shows, its content made for a backdrop")
    check(f.content.backdrop and f.content.backdrop.edgeFile=="Interface\\FriendsFrame\\UI-Toast-Border" and f.content.backdrop.edgeSize==12 and f.content.backdrop.bgFile==nil,tag..": the toast edge, 12 px, no backdrop ground")
    eq(f.skinCaption:GetText(),language=="frFR" and "Joueur sur liste noire" or "Blacklisted player",tag..": the caption")
    check(f.skinCaption.skinOwn and colorIs(f.skinCaption.textColor,gold),tag..": the caption is gold")
    local ground=f.interior
    check(ground.texture=="Interface\\FriendsFrame\\UI-Toast-Background" and ground.horizTile and ground.vertTile and ground.dressed,tag..": the interior is the tiled toast ground")
    check(ground.vertexColor[1]==1 and ground.desaturated==false and ground.sliceMargins==nil,tag..": untinted, unsliced")
    check(near(box(ground,f.content,{f.content.width,f.content.height}).l,5) and box(ground,f.content,{f.content.width,f.content.height}).t==-5,tag..": the ground lies 5 px inside the edge")
    check(f.rim.dressed and alpha(f.rim)==0,tag..": the bronze rim is gone")
    check(f.skinIcon.atlas=="loottoast-itemborder-gold" and f.skinIcon.layer=="ARTWORK" and f.skinIcon.sublevel==0,tag..": the gold frame")
    check(f.skinPicture.layer=="ARTWORK" and f.skinPicture.sublevel==1 and f.skinPicture.texture==p.media.."Achievement-general-test-alert.tga",tag..": our picture above the frame")
    local c=f.skinPicture.texCoord
    check(c and c[1]==.2 and c[2]==.8 and c[3]==.2 and c[4]==.8,tag..": the picture is cropped square")
    for _,label in ipairs(f.labels) do
        check(label.justifyH=="LEFT" and label.shadowColor[4]==1 and label.shadowOffset[1]==1 and label.shadowOffset[2]==-1,tag..": left-aligned lettering with its shadow")
        eq(label:GetFont(),"SIMULATED_NATIVE_FONT",tag..": the client's font")
        check(label.layer=="OVERLAY",tag..": above the art")
    end
    check(colorIs(f.character.textColor,gold) and colorIs(f.reasons.textColor,"EFE6D6"),tag..": gold name without a class, body reasons")
    check(f.rim.layer=="BORDER" and f.skinWell.fill.layer=="BORDER" and f.skinWell.fill.sublevel==1 and f.skinWell.top.sublevel==2,tag..": well layers")
    check(f.skinWell.fill.color[4]==.62 and f.skinWell.fill.color[1]==0 and colorIs(f.skinWell.top.color,"5E4D37"),tag..": black at .62 with a 5E4D37 line")
    for _,part in ipairs(wells(f)) do check(part.skinOwn and part.dressed,tag..": every well piece is ours and dressed") end
    check(f.skinWell.top.height==1 and f.skinWell.left.width==1 and f.skinWell.bottom.height==1 and f.skinWell.right.width==1,tag..": 1 px lines")
    readable(f.character,tag.." name"); readable(f.reasons,tag.." reasons"); readable(f.skinCaption,tag.." caption")
    checkAlert(f,tag.." test")
    check(f.skinIcon.parent==f.content and f.skinCaption.parent==f.content,tag..": the pieces hang on the scaled content")
end

-- Reasons on two lines in French, with and without a class, then a second alert on the same frame.
do
    local p,f=alertFrame(1284,{theme="forever"},"frFR")
    local B=p.BlacklistBanner
    B.hideTest()
    local long="Spam, publicité, harcèlement, comportement toxique, triche, vente de comptes, insultes répétées en groupe"
    B.showLive("Aaaaaaaaaaaaaaaa",long,nil,nil)
    local live=p.env and nil
    local frame=_G and nil
    for _,node in ipairs(f.parent.children) do if node.name=="WhowhoBlacklistLiveBanner" then frame=node end end
    check(frame and frame:IsShown(),"a live alert shows")
    checkAlert(frame,"live long French")
    check(frame.reasons.height>=2*lineHeight(frame.reasons) and frame.reasons.height==2*lineHeight(frame.reasons) or frame.reasons.height>2*lineHeight(frame.reasons),"the reasons take several lines")
    local tall=frame:GetHeight()
    check(colorIs(frame.character.textColor,gold),"no class: gold")
    B.showLive("Bob","Spam",nil,"PRIEST")
    checkAlert(frame,"second alert, short")
    check(frame:GetHeight()<tall and frame.reasons:GetText()=="Spam","the second alert is sized to its own text, not the first's")
    check(not colorIs(frame.character.textColor,gold),"a priest keeps the class colour (white), not gold")
    B.showLive("Cat","Spam",nil,"MAGE")
    check(not colorIs(frame.character.textColor,gold),"a class keeps its colour")
    B.showLive("Dan","Spam",nil,nil)
    check(colorIs(frame.character.textColor,gold),"the next alert without a class is gold again")
end

-- "+N others nearby": at rest, in the middle of its growth, and the samples at three widths.
do
    local p,_,e=alertFrame(1284,{theme="forever"},"enUS")
    local B=p.BlacklistBanner
    B.hideTest()
    local plain=B.createPreview(e.UIParent,"Chromie","Griefing · Ninja looting")
    local counted=B.createPreview(e.UIParent,"Rexxar","Harassment / toxicity",2,"HUNTER")
    local twin=B.createPreview(e.UIParent,"Chromie","Griefing · Ninja looting",2)
    for _,width in ipairs({341,300,290,270,200}) do
        local tag="sample "..width
        plain:SizeForWidth(width)
        check(plain:GetFrameLevel()>=e.UIParent:GetFrameLevel()+5,tag..": above its parent's own art by level")
        local hp=plain:SizeForWidth(width)
        checkAlert(plain,tag.." plain")
        local hc=counted:SizeForWidth(width)
        checkAlert(counted,tag.." with a count")
        check(hc>hp and hp==plain:GetHeight(),tag..": the count adds a line")
        counted.groupProgress=.5
        local hm=counted:SizeForWidth(width)
        checkAlert(counted,tag.." growing")
        check(hm>hp and hm<hc,tag..": half way, the height is between ("..hp..","..hm..","..hc..")")
        -- The same name and reasons with a count that has not started to grow: exactly the plain height.
        twin.groupProgress=0
        eq(twin:SizeForWidth(width),hp,tag..": at the start of its growth the count has not grown the banner")
        counted.groupProgress=1
        local small=(width*10/11)<270
        local _,size=plain.character:GetFont()
        eq(size,small and 15 or 18,tag..": the name size")
        local _,rsize=plain.reasons:GetFont()
        eq(rsize,small and 11 or 12,tag..": the reasons size")
        eq(plain.skinIcon.width,small and 50 or 62,tag..": the icon size")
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

-- Opacity: the ground and the well move; text, icon, edge and shadow do not.
for _,value in ipairs({50,72,100}) do
    local p,f=alertFrame(1284,{theme="forever",bannerOpacity=value},"enUS")
    local tag="opacity "..value
    local a=value/100
    check(near(alpha(f.interior),a),tag..": the ground")
    for _,part in pairs(f.skinWell) do check(near(alpha(part),a),tag..": every well piece") end
    for _,label in ipairs(f.labels) do check(alpha(label)==nil and label.shadowColor[4]==1,tag..": lettering and its shadow stay") end
    check(alpha(f.skinIcon)==nil and alpha(f.skinPicture)==nil and alpha(f.content)==nil and f.rim.SetAlphaArgs[1]==0,tag..": icon, picture and edge stay")
    -- Changed while shown, in both directions, also on a sample.
    local B=p.BlacklistBanner
    local sample=B.createPreview(f.parent,"Chromie","Spam")
    for _,next in ipairs({50,100,72}) do
        B.setOpacity(next)
        for _,frame in ipairs({f,sample}) do
            check(near(alpha(frame.interior),next/100) and near(alpha(frame.skinWell.fill),next/100) and near(alpha(frame.skinWell.right),next/100),tag.." -> "..next..": ground and well follow")
            check(frame.labels[1].shadowColor[4]==1 and frame.shadowed==nil,tag.." -> "..next..": the shadow stays on")
        end
    end
end

-- ---- Achievement, update and save banners ----
local function login()
    local p,s,e=H.fresh(root,K.prefs({theme="forever"}),{1284,800},{region=3,time=1000})
    local r={now=0,timers={},p=p,s=s,e=e}
    e.InCombatLockdown=function() return false end
    e.C_Timer={NewTimer=function(delay,cb)
        local t={due=r.now+delay,cb=cb}
        function t:Cancel() self.cancelled=true end
        r.timers[#r.timers+1]=t
        return t
    end}
    e.C_Sound={PlaySoundWithOptions=function() end}
    K.install(e)
    e.WhowhoAchievementDB={version=1,veteran=true,regions={[3]={earned={["whowho.new-chapter"]={at=1,announced=true},["whowho.thanks"]={at=1,announced=true}},keys={}}}}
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
    local well=box(f.skinWell.fill,f,{400,f.height})
    local single=kind~="summary"
    eq(f.skinIcon:IsShown(),single,tag..": the single gold frame")
    eq(f.medallion:IsShown(),single,tag..": the medallion")
    eq(f.caption:IsShown(),single,tag..": the caption")
    eq(f.rule:IsShown(),single,tag..": the rule line")
    eq(f.hint:IsShown(),not single,tag..": the hint")
    local discs,medals=0,0
    for i=1,3 do
        if f.discs[i]:IsShown() then discs=discs+1 end
        if f.medals[i]:IsShown() then medals=medals+1 end
    end
    eq(discs,single and 0 or math.min(n,3),tag..": the gold frames of the summary")
    eq(medals,single and 0 or math.min(n,3),tag..": the summary pictures")
    eq(#f.title.points,1,tag..": the title has one anchor")
    eq(#f.caption.points,single and 1 or #f.caption.points,tag..": the caption has one anchor")
    local pic=f.medallion.texCoord
    check(pic and pic[1]==.2 and pic[4]==.8,tag..": the picture is cropped")
    check(well.t<=-11 and near(well.b,-f.height+9) and near(well.r,390),tag..": the well stays 10 px from the right and 9 px from the bottom")
    check(f.rimLight.texture==nil and f.rim.SetAlphaArgs[1]==0,tag..": the rim and its flash have no art")
    check(near(alpha(f.interior),.9) and alpha(f.skinWell.fill)==nil,tag..": a fixed 90 % ground, a plain well")
    local box_=function(node) return box(node,f,{400,f.height}) end
    if single then
        local ib=box_(f.skinIcon)
        local pb=box_(f.medallion)
        check(ib.r<well.l and ib.l>=0 and near(ib.r-ib.l,72) and pb.l>ib.l and pb.r<ib.r and pb.t<ib.t,tag..": the icon lies left of the well, the picture inside it")
        local tb=box_(f.title)
        check(tb.l>=well.l+8 and tb.r<=well.r and tb.t<=well.t-2,tag..": the title lies in the well")
        local cb=box_(f.caption)
        check(cb.t<=0 and cb.t-16>well.t and cb.l>ib.r,tag..": the caption lies above the well")
        local rb=box_(f.rule)
        check(rb.l==tb.l and rb.r<=well.r and rb.b>=well.b,tag..": the rule line lies in the well")
        eq(f.title.width,278,tag..": the title width")
        eq(f.rule.width,278,tag..": the rule width")
    else
        local tb=box_(f.title)
        check(tb.l>=well.l+8 and tb.r<=well.r,tag..": the summary title lies in the well")
        eq(f.title.width,228,tag..": the summary title width")
        eq(f.hint.width,228,tag..": the hint width")
        local hb=box_(f.hint)
        check(hb.r<=well.r and hb.b>=well.b,tag..": the hint lies in the well")
        local last
        for i=1,math.min(n,3) do
            local mb=box_(f.medals[i])
            local db=box_(f.discs[i])
            check(near((mb.l+mb.r)/2,72+(i-(math.min(n,3)+1)/2)*27),tag..": medal "..i.." stands at its place")
            check(db.r<well.l and db.l>=0 and db.t<=0 and db.b>=-f.height,tag..": gold frame "..i.." stays clear of the well and in the banner")
            check(mb.l>db.l and mb.r<db.r,tag..": medal "..i.." stays inside its frame")
            check(near(db.r-db.l,58) and near(mb.r-mb.l,43),tag..": 58 px frame, 43 px picture")
            if last then check(db.l>last.l and db.l<last.r,tag..": the frames overlap") end
            last=db
        end
    end
    for _,label in ipairs(f.labels) do
        -- Hidden ones too: the next arrangement shows them with the same look.
        eq(label:GetFont(),"SIMULATED_NATIVE_FONT",tag..": the client's font")
        check(label.shadowColor[1]==0 and label.shadowColor[4]==1 and label.shadowOffset[1]==1 and label.shadowOffset[2]==-1,tag..": the shadow stays on")
    end
    readable(f.title,tag.." title"); readable(f.rule,tag.." rule"); readable(f.hint,tag.." hint"); readable(f.caption,tag.." caption")
end

do
    local r=login()
    local p=r.p
    local f=showIds(r,idsOf(p,1))
    check(f and f:IsShown() and f.template=="BackdropTemplate" and f.backdrop and f.backdrop.edgeSize==12,"the banner frame draws the toast edge itself")
    checkToast(f,"single",1,"one achievement")
    noOurArt(r.s,"one achievement")
    check(colorIs(f.title.textColor,gold) and colorIs(f.caption.textColor,gold),"gold title and caption")
    check(f.skinIcon.animationGroups and #f.skinIcon.animationGroups>=1,"the gold frame fades in with the picture")
    check(f.interior.dressed and f.interior.texture:find("UI-Toast-Background",1,true),"the ground")
    finish(r)
    for _,n in ipairs({2,3,5}) do
        f=showIds(r,idsOf(p,n))
        checkToast(f,"summary",n,n.." achievements")
        finish(r)
    end
    -- The update banner on the same frame, then one achievement again.
    p.AchievementBanner.enqueueUpdate("9.9.9")
    r.advance(1.01)
    f=r.e.WhowhoAchievementBanner
    check(f:IsShown() and f.title:GetText()=="Version 9.9.9","the update banner shows")
    checkToast(f,"update",1,"update")
    check(f.medallion.texture==p.media.."MascotBadge.tga","the mascot in the gold frame")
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

-- The summary shows no leftover of the single arrangement, and the update after it shows none of the summary.
do
    local r=login()
    local f=showIds(r,idsOf(r.p,3))
    finish(r)
    r.p.AchievementBanner.enqueueUpdate("9.9.9")
    r.advance(1.01)
    local ok=true
    for i=1,3 do ok=ok and not f.discs[i]:IsShown() and not f.medals[i]:IsShown() end
    check(ok and f.skinIcon:IsShown() and not f.hint:IsShown(),"nothing of the summary stays")
    local well=f.skinWell.fill.points
    eq(#well,2,"the well has its two corners only")
    eq(well[1][4],91,"the well starts where the single arrangement puts it")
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
    check(f.template=="BackdropTemplate" and f.backdrop and f.backdrop.edgeSize==12,"the reminder frame draws the toast edge")
    check(f.interior.dressed and near(alpha(f.interior),.9),"a fixed 90 % ground")
    noOurArt(r.s,"save reminder")
    local close=f.close
    check(close.skinClose and close.skinArt and close.skinArt.face and close.skinArt.face.atlas=="RedButton-Exit","the window's red close button")
    check(close.width==24 and close.height==24,"24 px")
    local cb=box(close,f,{400,94})
    local tb=box(f.title,f,{400,94})
    local rb=box(f.rule,f,{400,94})
    check(cb.l>tb.r and cb.l>rb.r,"the close button is clear of the title and the rule line ("..cb.l.." > "..tb.r..")")
    check(cb.r<=400 and cb.t<=0,"in the corner")
    eq(close:GetFrameLevel(),f:GetFrameLevel()+3,"the close button lies three levels above the banner")
    local well=box(f.skinWell.fill,f,{400,94})
    check(tb.l>=well.l+8 and rb.b>=well.b and tb.t<=well.t,"title and rule lie in the well")
    check(near(box(f.skinIcon,f,{400,94}).r,83),"the 72 px gold frame")
    check(f.skinIcon.layer=="ARTWORK" and f.skinIcon.sublevel==0 and f.skinWell.fill.layer=="BORDER" and f.title.layer=="OVERLAY","the gold frame lies on ARTWORK, above the well on BORDER and under the lettering on OVERLAY")
    check(colorIs(f.title.textColor,gold),"gold title")
    readable(f.title,"reminder title"); readable(f.rule,"reminder rule")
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
