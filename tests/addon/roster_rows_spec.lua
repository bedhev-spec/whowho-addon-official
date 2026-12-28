-- Simulated widgets only: two-line roster rows, compact fold, actions per list, bands, pager and the Status cell.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; assert(value,label) end
local function same(a,b)
    if not a or not b or #a~=#b then return false end
    for i,v in ipairs(b) do if a[i]~=v then return false end end
    return true
end

local function start(viewport,french)
    local p,s,e=H.fresh(root,nil,viewport,{region=3,time=100})
    if french==true then french="frFR" end
    if french and french~="enUS" then e.GetLocale=function() return french end end
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    return p,s,e,p.Shell,p.manual
end
-- The first name gets a note, a role, class and level; favorites are indexes into names.
local function friends(A,names,favorites)
    local ids={}
    for i,name in ipairs(names) do
        ids[i]=assert(A.save(nil,"friend",name,i==1 and "keep note" or "",i==1 and "HEALER" or nil)).id
    end
    for _,index in ipairs(favorites or {}) do assert(A.setFavorite(A.store.get(ids[index]),true)) end
    -- The row reads class and level straight off the list item; set them after the rebuilds above.
    for _,item in ipairs(A.records) do
        if item.id==ids[1] then item.class="MAGE"; item.level=60 end
    end
end
local names14={}
for i=1,14 do names14[i]=string.char(64+i).."ria North" end

for _,locale in ipairs({"enUS","frFR","deDE"}) do local french=locale=="frFR"
    local tag=({enUS="EN ",frFR="FR ",deDE="DE "})[locale]
    -- Wide window: a 56 px two-line row with Role and Status columns beside it.
    local p,_,_,S,A=start({1280,800},locale)
    friends(A,{"Ari North","Zen North"})
    S.Refresh()
    local row,plain=S.rows[1],S.rows[2]
    check(p.LayoutMetrics.rowHeight==56 and row:GetHeight()==56 and plain:GetHeight()==56,tag.."rows are 56 px high")
    check(row.record.fullName=="Ari North" and row.note:GetText()==p.RosterRows.ClassName("MAGE").." 60 · keep note",
        tag.."the sub-line is Class Level · note: "..row.note:GetText())
    check(plain.note:GetText()==p.RosterRows.ClassName(nil) and not plain.note:GetText():find("note",1,true),
        tag.."a Friend without a note shows no 'No note': "..plain.note:GetText())
    check(not S.compactRows and row.role:IsShown() and row.status:IsShown() and S.columnRole:IsShown() and S.columnPresence:IsShown(),
        tag.."Role and Status are columns")
    check(row.role:GetText()==p.L("Healer") and not row.note:GetText():find(p.L("Healer"),1,true),tag.."Role stays out of the sub-line")
    check(S.columnRole:GetText()==p.L("Role") and S.columnPresence:GetText()==p.L("Status"),tag.."column headings read Role and Status")
    check(S.columnRole.points[1][2]==18+row.role.points[1][2]-20 and S.columnPresence.points[1][2]==18+row.status.points[1][2],
        tag.."headings sit over their columns")
    check(row.inviteButton:IsShown() and row.copyButton:IsShown() and row.deleteButton:IsShown() and row.inviteIcon:IsShown()
        and not row.muteIcon:IsShown(),tag.."Friends actions are Invite, Copy, Delete")
    check(same(row.rule.color,p.colors.line) and row.rule.points[1][1]=="BOTTOMLEFT" and row.rule.points[2][1]=="BOTTOMRIGHT",
        tag.."the separator is the 465055 line under the row")
    row:Click()
    check(row.leadingEdge:IsShown() and same(row.leadingEdge.color,p.colors.copper) and row.leadingEdge.points[1][2]==row.background
        and not plain.leadingEdge:IsShown(),tag.."the selected row shows a copper leading edge")
    -- The detail pane keeps its own empty-note text in both languages.
    plain:Click()
    check(S.detail.note:GetText()==(french and "Aucune note" or p.L("No note")),tag.."an empty note reads "..S.detail.note:GetText().." in the detail")
    -- The Status column holds the widest caption of the language.
    for _,item in ipairs(A.records) do item.onlineAt=100 end
    S.Refresh()
    local columnWidth=row:GetWidth()-130-row.status.points[1][2]
    check(row.status:GetText()==p.L("Seen online") and row.status:GetUnboundedStringWidth()<=columnWidth,
        tag.."the Status column ("..columnWidth..") fits "..row.status:GetText().." ("..row.status:GetUnboundedStringWidth()..")")

    -- Compact window: Role and Status fold into the sub-line, the columns and the Status hover go away.
    local q,qs,qe,V,B=start({484,800},locale)
    assert(B.save(nil,"friend","Cora North","","HEALER"))
    friends(B,{"Ari North","Zen North"})
    for _,item in ipairs(B.records) do if item.fullName=="Cora North" then item.onlineAt=100 end end
    V.Refresh()
    local small=V.rows[1]
    local rows_=q.RosterRows
    local unknown=q.L("Unknown")
    check(V.compactRows and small.note:GetText()==q.RosterRows.ClassName("MAGE").." 60 · "..q.L("Healer").." ·"
        and small.status:GetText()==unknown and small.suffix:GetText()=="· keep note",
        tag.."compact sub-line is prefix, coloured Status, suffix: "..small.note:GetText().."|"..small.status:GetText().."|"..small.suffix:GetText())
    check(not small.role:IsShown() and small.status:IsShown() and not small.roleIcon:IsShown()
        and not V.columnRole:IsShown() and not V.columnPresence:IsShown(),tag.."compact rows drop the columns but keep the Status label")
    check(same(small.status.textColor,q.colors.body) and same(small.suffix.textColor,q.colors.muted) and same(small.note.textColor,q.colors.muted),
        tag.."Status keeps its own colour, the rest of the sub-line stays muted")
    -- The Status is always whole; the prefix gives way, then the suffix (hidden at 484 px for lack of room).
    local width=small.subWidth
    local statusAt=small.status.points[1]
    check(statusAt[2]==small.note and small.status:GetWidth()==math.ceil(small.status:GetUnboundedStringWidth())
        and statusAt[4]+small.status:GetWidth()<=width and small.name:GetWidth()<=width and not small.suffix:IsShown(),
        tag.."compact pieces sit side by side inside the name column")
    -- Long prefix and the widest status: "Class unknown · Healer ·" then "Seen online".
    local long=V.rows[2]
    local longAt=long.status.points[1]
    check(long.record.fullName=="Cora North" and long.status:GetText()==q.L("Seen online")
        and long.note:GetText()==q.RosterRows.ClassName(nil).." · "..q.L("Healer").." ·",tag.."the long-prefix row: "..long.note:GetText())
    check(long.status:GetWidth()==math.ceil(long.status:GetUnboundedStringWidth()),tag.."the Status is not shortened")
    check(long.note:GetWidth()<math.ceil(long.note:GetUnboundedStringWidth()) and long.note:GetWidth()>0,tag.."the prefix is clipped instead")
    check(longAt[4]==long.note:GetWidth()+4 and longAt[4]+long.status:GetWidth()<=long.subWidth and not long.suffix:IsShown(),
        tag.."Status follows the clipped prefix inside the column, no suffix room")
    check(small.statusHover:IsShown() and small.statusHover.points[1][2]==small.status and small.statusHover.points[2][2]==small.status,
        tag.."the hover area is the Status word")
    qs:fire(small.statusHover,"OnEnter")
    check(qe.GameTooltip:IsShown() and qe.GameTooltip:GetText()==q.L("No verified online/offline information is available for this player."),
        tag.."hovering the Status word shows the status tooltip")
    qs:fire(small.statusHover,"OnLeave")
    -- A suffix with 2 px left stays hidden; with 4 px it shows.
    local base=math.ceil(small.note:GetUnboundedStringWidth())+4+small.status:GetWidth()+4
    small.subWidth=base+2; rows_.PlaceSubLine(small)
    check(not small.suffix:IsShown(),tag.."a 2 px suffix is hidden")
    small.subWidth=base+4; rows_.PlaceSubLine(small)
    check(small.suffix:IsShown() and small.suffix:GetWidth()==4,tag.."a 4 px suffix is shown")
    check(V.rows[3].note:GetText()==q.RosterRows.ClassName(nil).." ·" and V.rows[3].suffix:GetText()=="" and V.rows[3].status:GetText()==unknown,
        tag.."a compact row without role or note: "..V.rows[3].note:GetText())
end

-- French captions are wider, so its boundary sits at 556 px (the wide Status column).
do
    local _,_,_,S,A=start({1280,800},true)
    friends(A,{"Ari North"})
    S.list:SetSize(556,S.list:GetHeight()); S.Refresh()
    check(not S.compactRows,"FR: a 556 px list keeps the columns")
    S.list:SetSize(555,S.list:GetHeight()); S.Refresh()
    check(S.compactRows,"FR: a 555 px list folds them")
end
-- The compact switch sits where the name column would drop under 120 px: a 542 px list is the last wide one.
do
    local _,_,_,S,A=start({1280,800})
    friends(A,{"Ari North"})
    local height=S.list:GetHeight()
    S.list:SetSize(542,height); S.Refresh()
    check(not S.compactRows and S.rows[1].role:IsShown() and S.rows[1].name:GetWidth()>0 and S.rows[1].note:GetWidth()==120,
        "a 542 px list keeps the columns with a 120 px name")
    S.list:SetSize(541,height); S.Refresh()
    local row=S.rows[1]
    check(S.compactRows and not row.role:IsShown(),"a 541 px list folds them")
    check(row.suffix:IsShown() and row.suffix:GetText()=="· keep note" and row.note:GetWidth()==math.ceil(row.note:GetUnboundedStringWidth())
        and row.status.points[1][4]==row.note:GetWidth()+4 and row.suffix.points[1][2]==row.status,
        "with room the prefix is whole and the suffix follows the Status")
end

-- Blacklists: reasons only (a muted entry shows the icon, not text), actions per list.
for _,locale in ipairs({"enUS","frFR","deDE"}) do local french=locale=="frFR"
    local tag=({enUS="EN ",frFR="FR ",deDE="DE "})[locale]
    local p,_,_,S,A=start({1280,800},locale)
    assert(A.save(nil,"blacklist","Villain Kin","note",nil,{"spam","other"}))
    S.SetSection("blacklist")
    local row=S.rows[1]
    local record=row.record
    local reasons=A.reasonText(row.record.reasonIds," · ")
    check(row.note:GetText()==reasons and row.note:GetText()~="","a Personal row shows its reasons: "..row.note:GetText())
    check(row:GetHeight()==56 and not S.columnRole:IsShown() and not row.status:IsShown() and not row.role:IsShown(),
        tag.."a Personal row is two lines without Friends columns")
    check(row.inviteButton:IsShown() and row.muteIcon:IsShown() and not row.inviteIcon:IsShown() and row.copyButton:IsShown()
        and row.deleteButton:IsShown(),tag.."Personal actions are Mute chat, Copy, Delete")
    check(same(row.rule.color,p.colors.line),tag.."Personal rows use the same separator")
    row:Click()
    check(row.leadingEdge:IsShown() and same(row.leadingEdge.color,p.colors.copper),tag.."a selected Personal row has the copper edge")
    p.RosterRows.Bind(row,row.record,"blacklist",nil,true,nil,true)
    check(row.note:GetText()==reasons and not row.note:GetText():find("muted",1,true) and not row.note:GetText():find("masqu",1,true)
        and row.muteSlash:IsShown(),tag.."a muted entry shows the same reasons and the mute icon: "..row.note:GetText())
    -- The same row rebinds as a Guild entry: the muted flag of the Personal entry must not leak.
    local early={id="guild:0",fullName="Gus Kin",reasonIds=record.reasonIds}
    p.RosterRows.Bind(row,early,"guildBlacklist",nil,true,nil,true)
    check(row.note:GetText()==reasons,tag.."a muted Personal row rebound as Guild shows reasons only: "..row.note:GetText())
    p.RosterRows.Bind(row,record,"blacklist",nil,true,nil,false)
    check(row.note:GetText()==reasons,tag.."an unmuted entry does not")
    -- Guild rows: Delete only.
    local guild={id="guild:1",fullName="Gil Kin",reasonIds=record.reasonIds}
    p.RosterRows.Bind(row,guild,"guildBlacklist",nil,true,nil,true)
    check(row.note:GetText()==reasons and row.deleteButton:IsShown() and not row.copyButton:IsShown() and not row.inviteButton:IsShown(),
        tag.."a Guild row shows reasons and Delete only")
end
-- Reasons in the sub-line: at most two, then "+N"; narrow rows cut the reasons, never "+N".
local allIds={"griefing","sabotage","ninja_looting","camping","harassment","fraud","spam","other"}
for _,locale in ipairs({"enUS","frFR","deDE"}) do local french=locale=="frFR"
    local tag=({enUS="EN ",frFR="FR ",deDE="DE "})[locale]
    local p,_,_,S,A=start({1280,800},locale)
    local R=p.RosterRows
    local function label(i) return A.reasonLabel(allIds[i]) end
    local function ids(n) local t={}; for i=1,n do t[i]=allIds[i] end; return t end
    S.SetSection("blacklist")
    local row=S.rows[1]
    -- Bind, then place at a given width the way Refresh does (Arrange sets the width between the two).
    local function paint(reasonIds,section,isMuted,width)
        R.Bind(row,{id=section=="guildBlacklist" and "guild:9" or "p:9",fullName="Vex Kin",reasonIds=reasonIds},
            section,nil,true,nil,isMuted)
        row.subWidth=width or 10000
        R.PlaceSubLine(row)
        return row.note:GetText()
    end
    local function line(n,section,isMuted,width) return paint(n>0 and ids(n) or nil,section,isMuted,width) end
    local function widthOf(text) row.note:SetText(text); return row.note:GetUnboundedStringWidth() end
    check(line(0,"blacklist",false)=="",tag.."no reasons: empty line")
    check(line(0,"blacklist",true)=="",tag.."no reasons, muted: empty line")
    check(line(1,"blacklist",false)==label(1),tag.."1 reason")
    check(line(2,"blacklist",false)==label(1).." · "..label(2),tag.."2 reasons joined with a dot")
    check(line(3,"blacklist",false)==label(1).." · "..label(2).." · +1",tag.."3 reasons: two then +1")
    check(line(8,"blacklist",false)==label(1).." · "..label(2).." · +6",tag.."8 reasons: two then +6")
    check(line(8,"blacklist",true)==label(1).." · "..label(2).." · +6",tag.."Personal muted: same text as unmuted")
    check(line(8,"guildBlacklist",true)==label(1).." · "..label(2).." · +6",tag.."Guild row: same format")
    -- Narrow: the reasons are cut with an ellipsis, "+6" stays whole.
    local full=label(1).." · "..label(2).." · +6"
    local fullWidth=widthOf(full)
    local narrow=line(8,"blacklist",true,math.floor(fullWidth)-20)
    check(narrow:find("… · +6",1,true) and narrow~=full and narrow:sub(1,#label(1))==label(1),
        tag.."narrow row cuts the reasons, keeps the tail: "..narrow)
    check(widthOf(narrow)<=math.floor(fullWidth)-20,tag.."the narrow text fits")
    check(line(8,"blacklist",true,widthOf(narrow))==narrow,tag.."a width equal to the text keeps that cut")
    check(line(8,"blacklist",true,1)==full,tag.."no room even for the tail: text left to the client clip")
    check(line(8,"blacklist",true,math.ceil(fullWidth))==full,tag.."a row that fits is untouched")
    -- Only the first character of the reasons fits.
    local one=label(1):sub(1,1).."… · +6"
    check(line(8,"blacklist",true,widthOf(one))==one,tag.."one character of the reasons still shows")
    check(line(8,"blacklist",true,widthOf(one)-0.5)==full,tag.."below one character the line is left whole")
    -- Without a tail (1-2 reasons, not muted) there is nothing to protect: never cut.
    check(line(2,"blacklist",false,1)==label(1).." · "..label(2),tag.."2 reasons without a tail are left to the client clip")
    check(line(1,"blacklist",false,1)==label(1),tag.."1 reason without a tail is left whole")
    -- 1-2 reasons, muted, narrow: muting adds no tail, so the line is left whole.
    local two=label(1).." · "..label(2)
    check(line(2,"blacklist",true,math.floor(widthOf(two))-15)==two,tag.."2 reasons + muted narrow: left whole")
    check(line(1,"blacklist",true,1)==label(1),tag.."1 reason + muted narrow: left whole")
    -- Guild narrow: the tail is "+6" only.
    local gfull=label(1).." · "..label(2).." · +6"
    local gw=math.floor(widthOf(gfull))-20
    local gcut=line(8,"guildBlacklist",true,gw)
    check(gcut:sub(-#"… · +6")=="… · +6" and gcut~=gfull and widthOf(gcut)<=gw,
        tag.."Guild narrow keeps +6 only: "..gcut)
    -- Without a tail (2 reasons, not muted) nothing is cut even when a cut would fit.
    local pair=label(1).." · "..label(2)
    check(line(2,"blacklist",false,math.floor(widthOf(pair))-20)==pair,tag.."no tail: the reasons are left whole")
    -- The harness counts a character once; count bytes so a cut inside a multibyte letter would fit and show.
    local byteWidth=function(self) return #self:GetText() end
    row.note.GetUnboundedStringWidth=byteWidth
    local accented={"harassment","other","spam","fraud"}
    local whole=paint(accented,"blacklist",true,10000)
    for width=1,#whole do
        local text=paint(accented,"blacklist",true,width)
        check(utf8.len(text)~=nil and (text==whole or #text<=width),tag.."byte sweep "..width..": valid UTF-8 that fits: "..text)
    end
    row.note.GetUnboundedStringWidth=nil
    -- A head that starts with a separator must not collapse to a bare ellipsis.
    local reasonText=A.reasonText
    A.reasonText=function() return " · Long reason name here" end
    local lead=paint(ids(3),"blacklist",false,10000)
    for width=1,math.ceil(widthOf(lead)) do
        check(paint(ids(3),"blacklist",false,width):sub(1,3)~="…",tag.."a cut never leaves a bare ellipsis at width "..width)
    end
    A.reasonText=reasonText
    -- Sweep every width: valid UTF-8, no dangling separator or space before the ellipsis, fits unless left whole.
    local sets={allIds,{"harassment","other","spam","fraud"},{"harassment","other"},{"other","harassment","fraud"}}
    for _,set in ipairs(sets) do
        for _,isMuted in ipairs({false,true}) do
            local whole=paint(set,"blacklist",isMuted,10000)
            local top=math.ceil(widthOf(whole))
            for width=1,top do
                local text=paint(set,"blacklist",isMuted,width)
                local sane=utf8.len(text)~=nil and not text:find("·…",1,true) and not text:find(" …",1,true)
                    and not text:find("· ·",1,true)
                check(sane,tag.."sweep "..width..": clean text: "..text)
                check(text==whole or widthOf(text)<=width,tag.."sweep "..width..": fits or left whole: "..text)
            end
        end
    end
end
-- Real flow: the cut follows the width of this paint (Bind runs before Arrange), also across sections.
for _,locale in ipairs({"enUS","frFR","deDE"}) do local french=locale=="frFR"
    local tag=({enUS="EN ",frFR="FR ",deDE="DE "})[locale]
    local p,_,_,S,A=start({1280,800},locale)
    assert(A.save(nil,"blacklist","Villain Kin","note",nil,allIds))
    assert(A.save(nil,"friend","Ari North","keep note"))
    p.GuildBlacklist={canShareNote=function() return false end,requestSync=function() end,list=function()
        return {{name="Gil Kin",reasonIds=allIds}}
    end,context=function() return "g","ready","read:g" end}
    S.SetSection("blacklist")
    local row=S.rows[1]
    local function fits() row.note:SetText(row.note:GetText()); return row.note:GetUnboundedStringWidth()<=row.subWidth end
    local function ellipsis() return row.note:GetText():find("…",1,true)~=nil end
    local height=S.list:GetHeight()
    local wide=row.note:GetText()
    check(row.subWidth>0 and not ellipsis() and fits(),tag.."wide list: whole line, one paint")
    S.list:SetSize(380,height); S.Refresh()
    check(ellipsis() and fits() and row.note:GetText():find("+6",1,true),tag.."shrink: cut after ONE paint: "..row.note:GetText())
    S.list:SetSize(700,height); S.Refresh()
    check(row.note:GetText()==wide,tag.."grow: whole line again after ONE paint: "..row.note:GetText())
    S.list:SetSize(380,height); S.Refresh()
    check(ellipsis() and fits(),tag.."shrunk again")
    local personalWidth=row.subWidth
    S.SetSection("guildBlacklist")
    row=S.rows[1]
    check(row.record and row.record.membership=="guildBlacklist" and row.subWidth~=personalWidth,tag.."Guild row has its own width")
    check(fits() and row.note:GetText():find("+6",1,true),
        tag.."Guild switch: fits its own width after ONE paint: "..row.note:GetText())
    S.SetSection("blacklist")
    row=S.rows[1]
    check(fits() and row.subWidth==personalWidth and ellipsis(),tag.."back to Personal: fits after ONE paint")
    -- A row recycled from Blacklist to Friends drops the stale reasons.
    S.SetSection("friend")
    row=S.rows[1]
    local friendLine=row.note:GetText() .. " " .. row.suffix:GetText()
    check(row.record and row.record.fullName=="Ari North" and friendLine:find(p.L("Class unknown"),1,true) and friendLine:find("keep note",1,true),tag.."Friends row shows class and note: "..friendLine)
    check(not friendLine:find("+",1,true) and not friendLine:find(A.reasonLabel(allIds[1]),1,true),tag.."Friends row shows no Blacklist reasons: "..friendLine)
end
-- Section bands: Favorites and Other friends with their counts.
for _,locale in ipairs({"enUS","frFR","deDE"}) do local french=locale=="frFR"
    local tag=({enUS="EN ",frFR="FR ",deDE="DE "})[locale]
    local p,_,_,S,A=start({1280,800},locale)
    friends(A,names14,{1})
    S.Refresh()
    local first,other=S.favoriteBand,S.otherFriendsBand
    check(first:IsShown() and first.caption:GetText()==p.L("Favorites") and first.count:GetText()=="1" and first.count:IsShown(),
        tag.."the Favorites band counts its friends")
    check(other:IsShown() and other.caption:GetText()==p.L("Other friends") and other.count:GetText()=="13",tag.."the Other friends band counts the rest")
    check(first.caption.SetWordWrapArgs[1]==false and other.caption.SetWordWrapArgs[1]==false,tag.."band captions do not wrap beside a count")
    check(S.pageSize==5 and S.pager.label:GetText()==(french and "1 sur 3" or p.L("%d of %d",1,3)),
        tag.."with a favorites band the page holds one row fewer: "..S.pager.label:GetText())
    check(first:GetWidth()==S.rows[1]:GetWidth() and first.points[1][2]==18,tag.."a band is as wide as the rows")
    check((p.L("Other friends")~="Other friends")==(locale~="enUS"),tag.."the Other friends caption is localized")
    -- Past the only favorite the first band reads Other friends.
    S.offset=2; S.Refresh()
    check(first:IsShown() and first.caption:GetText()==p.L("Other friends") and first.count:GetText()=="13" and not other:IsShown(),
        tag.."scrolled past the favorites the single band reads Other friends")
end
do
    local _,_,_,S,A=start({1280,800})
    friends(A,names14)
    S.Refresh()
    check(not S.favoriteBand:IsShown() and not S.otherFriendsBand:IsShown(),"no favorites, no bands")
end

-- Pager under the roster lists: the page holding the first shown row; buttons page, the wheel keeps it in step.
for _,locale in ipairs({"enUS","frFR","deDE"}) do local french=locale=="frFR"
    local tag=({enUS="EN ",frFR="FR ",deDE="DE "})[locale]
    local p,s,_,S,A=start({1280,800},locale)
    friends(A,names14)
    S.Refresh()
    local pager=S.pager
    local function pg(n) return french and ("%d sur 3"):format(n) or p.L("%d of %d",n,3) end
    check(S.pageSize==6 and pager.label:GetText()==pg(1) and pager.prev:IsShown() and pager.next:IsShown(),
        tag.."14 friends at 6 rows read page 1 of 3: "..pager.label:GetText())
    check(not pager.prev:IsEnabled() and pager.next:IsEnabled(),tag.."page 1 disables Previous only")
    check(pager.next.points[1][2]+pager.next:GetWidth()==S.list:GetWidth()-24,tag.."the pager ends 24 px from the right edge")
    pager.next:Click()
    check(S.offset==6 and S.rows[1].record==S.filtered[7] and pager.label:GetText()==pg(2),tag.."Next shows page 2")
    pager.next:Click()
    check(S.offset==8 and pager.label:GetText()==pg(3) and not pager.next:IsEnabled() and pager.prev:IsEnabled(),
        tag.."Next stops on the last page, whose offset shows the final row")
    s:fire(S.list,"OnMouseWheel",1)
    check(S.offset==7 and pager.label:GetText()==pg(2),tag.."one wheel row back leaves the last page")
    s:fire(S.list,"OnMouseWheel",-1)
    check(S.offset==8 and pager.label:GetText()==pg(3),tag.."and forward reads the last page again")
    pager.prev:Click()
    check(S.offset==6 and pager.label:GetText()==pg(2),tag.."Previous from the last page (3) goes to page 2")
end
-- Previous and Next step by the shown page, which the wheel leaves between page starts.
do
    local _,s,_,S,A=start({1280,800})
    local names={}
    for i=1,15 do names[i]=string.char(64+i).."ria North" end
    friends(A,names)
    S.Refresh()
    local pager=S.pager
    check(not pager.prev:IsEnabled() and pager.next:IsEnabled(),"offset 0 disables Previous only")
    s:fire(S.list,"OnMouseWheel",-1)
    check(S.offset==1 and pager.label:GetText()=="1 of 3" and pager.prev:IsEnabled(),"after one wheel step Previous is enabled and the page holds")
    pager.prev:Click()
    check(S.offset==0 and pager.label:GetText()=="1 of 3","and goes back to the top")
    pager.next:Click(); pager.next:Click()
    check(S.offset==9 and pager.label:GetText()=="3 of 3" and not pager.next:IsEnabled(),"Next ends at the total")
    for _=1,6 do s:fire(S.list,"OnMouseWheel",1) end
    check(S.offset==3 and pager.next:IsEnabled(),"the wheel leaves offset 3")
    pager.next:Click()
    check(S.offset==6 and pager.label:GetText()=="2 of 3","Next from offset 3 (page 1) goes to page 2")
    pager.next:Click(); pager.prev:Click()
    check(S.offset==6 and pager.label:GetText()=="2 of 3","Previous from the end returns by one page")
    S.offset=6; S.Refresh()
    check(pager.label:GetText()=="2 of 3","a middle offset reads the middle page")
    S.offset=3; S.Refresh()
    pager.prev:Click()
    check(S.offset==0 and pager.label:GetText()=="1 of 3","Previous from page 1 never goes below the top")
    check(select(3,pager.prev:GetPoint())==8 and select(3,pager.next:GetPoint())==8,"the pager sits 8 px above the bottom")
    S.scrim:Show(); pager.next:Click(); S.scrim:Hide()
    check(S.offset==0,"a blocked pager click does nothing")
end
-- Round trip 1 -> 2 -> 3 -> 2 -> 1, a wheel row then Next, and a 45-friend last page, both languages.
for _,locale in ipairs({"enUS","frFR","deDE"}) do local french=locale=="frFR"
    local tag=({enUS="EN ",frFR="FR ",deDE="DE "})[locale]
    local function pg(n,z) return french and ("%d sur %d"):format(n,z) or (locale=="deDE" and "%d von %d" or "%d of %d"):format(n,z) end
    local _,s,_,S,A=start({1280,800},locale)
    local names={}
    for i=1,15 do names[i]=string.char(64+i).."ria North" end
    friends(A,names)
    S.Refresh()
    local pager=S.pager
    local trail={pager.label:GetText()}
    for _,button in ipairs({pager.next,pager.next,pager.prev,pager.prev}) do button:Click(); trail[#trail+1]=pager.label:GetText() end
    check(table.concat(trail,",")==table.concat({pg(1,3),pg(2,3),pg(3,3),pg(2,3),pg(1,3)},","),tag.."pages read 1,2,3,2,1: "..table.concat(trail,","))
    s:fire(S.list,"OnMouseWheel",-1)
    pager.next:Click()
    check(S.offset==6 and pager.label:GetText()==pg(2,3),tag.."a wheel row then Next reads page 2")
    local _,_,_,S2,A2=start({1280,800},locale)
    pager=S2.pager
    local many={}
    for i=1,45 do many[i]=string.char(65+(i-1)//26)..string.char(97+(i-1)%26).." North" end
    friends(A2,many)
    S2.offset=999; S2.Refresh()
    check(pager.label:GetText()==pg(8,8),tag.."45 friends end on 8 of 8")
    pager.prev:Click()
    check(pager.label:GetText()==pg(7,8),tag.."Previous from the last page reads 7: "..pager.label:GetText())
end
-- The label fits two-digit pages, in both languages.
for _,locale in ipairs({"enUS","frFR","deDE"}) do local french=locale=="frFR"
    local tag=({enUS="EN ",frFR="FR ",deDE="DE "})[locale]
    local _,_,_,S,A=start({1280,800},locale)
    local names={}
    for i=1,120 do names[i]=string.char(65+(i-1)//26)..string.char(97+(i-1)%26).." North" end
    friends(A,names)
    S.offset=100; S.Refresh()
    local pager=S.pager
    local text=pager.label:GetText()
    check(text==(french and "17 sur 20" or locale=="deDE" and "17 von 20" or "17 of 20"),tag.."page 17 of 20: "..text)
    check(pager.label:GetWidth()>=math.ceil(pager.label:GetStringWidth()),tag.."the label fits "..text.." ("..pager.label:GetWidth()..")")
    check(pager.next.points[1][2]+pager.next:GetWidth()==S.list:GetWidth()-24,tag.."the pager still ends 24 px from the right edge")
    check(pager.prev.points[1][2]+24+pager.label:GetWidth()==pager.next.points[1][2],tag.."the grown label does not overlap Next")
    S.offset=0; S.Refresh()
    check(pager.label:GetWidth()>=math.ceil(pager.label:GetStringWidth()),tag.."and the label fits at the top")
end
do
    local p,_,_,S,A=start({1280,800})
    friends(A,{"Ari North","Zen North"})
    S.Refresh()
    check(S.pager.label:GetText()=="" and not S.pager.prev:IsShown() and not S.pager.next:IsShown(),"one page shows no pager")
    S.SetSection("blacklist")
    for i=1,14 do assert(A.save(nil,"blacklist","Villain"..string.char(64+i).." Kin","",nil,{"other"})) end
    S.Refresh()
    local pages=math.ceil(14/S.pageSize)
    check(pages>1 and S.pager.label:GetText()=="1 of "..pages and S.pager.next:IsShown(),"the Blacklist page pages too")
    S.pager.next:Click()
    check(S.offset==S.pageSize and S.pager.label:GetText()=="2 of "..pages,"and its Next button moves the rows")
end

-- The Status cell is a hit area: tooltip and selection, no hover fill; Unknown shows no box at rest.
do
    local p,s,e,S,A=start({1280,800})
    friends(A,{"Ari North"})
    S.Refresh()
    local row=S.rows[1]
    local hover=row.statusHover
    check(row.status:GetText()==p.L("Unknown") and hover:IsShown() and #hover.children==0,"Unknown has a hit area and no box or label at rest")
    s:fire(hover,"OnEnter")
    check(e.GameTooltip:IsShown() and #hover.children==0 and not hover.hovered,"hovering shows the tooltip and paints nothing")
    check(row.hovered and same(row.background.color,p.colors.hover),"the row keeps its hover fill over the Status cell")
    -- Pointer leaves the row for good: the cell's leave clears tooltip and fill.
    row.pointerOver=false; s:fire(hover,"OnLeave")
    check(not e.GameTooltip:IsShown() and not row.hovered and same(row.background.color,p.colors.clear),"leaving the cell and the row hides tooltip and fill")
    s:fire(row,"OnEnter")
    check(row.hovered and same(row.background.color,p.colors.hover),"landing on the row repaints its fill")
    s:fire(hover,"OnMouseDown","LeftButton"); hover:Click()
    check(S.selectedId==row.record.id,"a click on the Status cell selects the row")
end

-- Row hover = pointer anywhere in the row rectangle: child enter/leave never flashes it, only leaving the rectangle clears it.
do
    local p,s,e,S,A=start({1280,800})
    friends(A,{"Ari North"})
    S.Refresh()
    local row=S.rows[1]
    local copy,delete,status=row.copyButton,row.deleteButton,row.statusHover
    local function filled(label,on)
        check(row.hovered==on and same(row.background.color,on and p.colors.hover or p.colors.clear),label)
    end
    local function at(inside) row.pointerOver=inside end
    -- Mute / Copy / Delete with gaps between them: the row's own OnEnter/OnLeave fire at the gaps.
    at(true); s:fire(row,"OnEnter"); filled("row body: fill on",true)
    s:fire(row,"OnLeave"); s:fire(copy,"OnEnter"); filled("row to Copy: fill stays",true)
    s:fire(copy,"OnLeave"); filled("Copy leave, pointer still in the row: fill stays",true)
    s:fire(row,"OnEnter"); filled("the gap: fill stays",true)
    s:fire(row,"OnLeave"); s:fire(delete,"OnEnter"); filled("gap to Delete: fill stays",true)
    at(false); s:fire(delete,"OnLeave"); filled("Delete leave, pointer outside: fill off",false)
    -- Status -> Copy -> out leaves no stuck fill.
    at(true); s:fire(row,"OnEnter"); s:fire(row,"OnLeave"); s:fire(status,"OnEnter"); filled("Status: fill on",true)
    s:fire(status,"OnLeave"); s:fire(copy,"OnEnter"); filled("Status to Copy: fill stays",true)
    at(false); s:fire(copy,"OnLeave"); filled("Copy to outside: no stuck fill",false)
    -- A selected row hovers to selectedHover and returns to its selected fill.
    S.selectedId=row.record.id; S.Refresh()
    check(row.selected and same(row.background.color,p.colors.friendSelected),"selected row paints its selected fill")
    at(true); s:fire(row,"OnEnter"); s:fire(row,"OnLeave"); s:fire(copy,"OnEnter")
    check(same(row.background.color,p.colors.selectedHover),"selected row hovered over a child paints selectedHover")
    at(false); s:fire(copy,"OnLeave")
    check(not row.hovered and same(row.background.color,p.colors.friendSelected),"selected row returns to its selected fill")
    -- Focus moves from the row to a child while the pointer stays inside: the row's own leave keeps the fill.
    S.selectedId=nil; S.Refresh()
    at(true); s:fire(copy,"OnEnter"); s:fire(row,"OnLeave")
    filled("row leave to a child, pointer inside: fill stays",true)
    -- A modal blocking the roster clears the fill even with the pointer inside the row.
    S.scrim:Show(); s:fire(copy,"OnLeave")
    filled("modal open, Copy leave: fill clears",false)
    S.scrim:Hide()
    -- A disabled row takes no hover.
    S.selectedId=nil; S.Refresh(); row:Disable()
    at(true); s:fire(copy,"OnEnter"); s:fire(copy,"OnLeave")
    check(not row.hovered,"disabled row gets no hover from a child")
end

print(("RESULT roster_rows %d passed"):format(count))
