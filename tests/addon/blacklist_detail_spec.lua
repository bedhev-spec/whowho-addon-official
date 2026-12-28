-- Personal and Guild Blacklist detail: meta line, Last seen row, reason chips, note box, block order. Simulated, no client look.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; if not value then print("FAIL "..label); os.exit(1) end end
local function top(widget) local _,_,y=widget:GetPoint(); return -y end
local function left(widget) local _,x=widget:GetPoint(); return x end

local function fresh(viewport,locale)
    local p,s,e=H.fresh(root,nil,viewport,{region=3,time=100})
    e.GetLocale=function() return locale end
    s:event("ADDON_LOADED","WhoWho")
    local state={token="guild-a",status="ready",scope="read:guild-a",entries={}}
    p.GuildBlacklist={
        canShareNote=function() return true end,
        context=function() return state.token,state.status,state.scope end,
        list=function() return state.entries end,
        peerCount=function() end, requestSync=function() end,
        add=function() return "shared" end, share=function() return "shared" end,
    }
    p.Toggle()
    return p,p.Shell,state
end
local function chips(S)
    local found={}
    for _,f in ipairs(S.details.children) do
        if type(f.text)=="table" and f:IsShown() and f:GetHeight()==20 then found[#found+1]=f end
    end
    table.sort(found,function(a,b) if top(a)~=top(b) then return top(a)<top(b) end return left(a)<left(b) end)
    return found
end
local function dotsIn(set,from,to)
    local first,last,n=math.huge,-math.huge,0
    for _,t in ipairs(set.pool) do
        if t:IsShown() and top(t)>=from and top(t)<to then n=n+1; first=math.min(first,left(t)); last=math.max(last,left(t)+t:GetWidth()) end
    end
    return n,first,last
end
local function textShown(parent,text)
    for _,child in ipairs(parent.children) do
        if child.kind=="FontString" and child:IsVisible() and child:GetText()==text then return child end
        local nested=textShown(child,text)
        if nested then return nested end
    end
end
-- The list holds its own copies of saved records, so test-only fields go onto the copy that the click selects.
local function copyFields(to,from) to.source,to.observed,to.blacklistFaction,to.note=from.source,from.observed,from.blacklistFaction,from.note end
-- Compact windows show the detail only after a row click.
local function open(S,record)
    if S.layoutMode~="compact" then S.Select(record); return end
    S.compactDetail=false; S.Select(nil)
    for _,row in ipairs(S.rows) do if row.record and row.record.id==record.id then for _,item in ipairs(S.filtered) do if item.id==record.id then copyFields(item,record) end end; copyFields(row.record,record); row:Click(); return end end
    error("no row for "..tostring(record.fullName))
end
local stamp="2026-11-21 18:20"
local longNote=("Camped the dungeon entrance and insulted everyone in range. "):rep(12)

for _,locale in ipairs({"enUS","frFR","deDE"}) do
    for _,viewport in ipairs({{1280,800},{1000,800},{700,800}}) do
        local p,S,state=fresh(viewport,locale)
        local A,d,rows=p.manual,S.detail,p.RosterRows
        local tag=locale.." "..viewport[1]
        local pane,width=S.details:GetHeight(),S.details:GetWidth()-50
        local function fits(label)
            check(top(d.noteEdge)+d.noteEdge:GetHeight()<=pane-12 and top(d.noteView)+d.noteView:GetHeight()<=top(d.noteEdge)+d.noteEdge:GetHeight(),tag.." "..label.." note box stays inside the pane")
        end

        -- Personal: meta, toolbar, Last seen row, reasons, note, in that order.
        check(A.save(nil,"blacklist","Maximilienmontgolfier Bellegardeauxfortune","",nil,{"griefing","camping","other"}),tag.." saved")
        S.Refresh(); S.nav.blacklist:Click()
        local record; for _,r in ipairs(A.records) do if r.membership=="blacklist" then record=r end end
        record.note=longNote
        record.blacklistFaction="Horde"; record.source="Target"; record.observed=stamp
        open(S,record)
        check(S.details:IsVisible(),tag.." detail visible")
        local meta=rows.ClassName(p.RosterModel.DisplayClass(record,true)).."  ·  "..p.L("Horde")
        check(d.meta:GetText()==meta,tag.." meta is Class, Faction: "..d.meta:GetText())
        check(d.meta:IsShown() and not d.affiliation:IsShown() and d.factionLabel==nil and not textShown(S.details,p.L("Faction")),tag.." no Faction block")
        check(d.observationLabel:IsShown() and d.observationLabel:GetText()==p.L("Last seen") and d.observation:GetText()==p.FormatDate(stamp),tag.." Last seen row text: "..d.observation:GetText())
        check(left(d.observationLabel)==25 and d.observationLabel.textColor[1]==p.colors.muted[1],tag.." Last seen label is muted at the left edge")
        check(d.observation.justifyH=="RIGHT" and left(d.observation)+d.observation:GetWidth()==25+width and top(d.observation)<top(d.observationLabel)+20,tag.." Last seen value sits right on the label's line")
        local below=math.max(top(d.observationLabel)+math.ceil(d.observationLabel:GetStringHeight()),top(d.observation)+math.ceil(d.observation:GetStringHeight()))
        local n,first,last=dotsIn(d.leaders,below,below+10)
        check(n==1 and first==25 and last==25+width,tag.." solid rule under the Last seen row is one texture across the pane")
        check(d.observation.fontStyle[1]==p.media.."NotoSans-SemiBold.ttf" and d.observation.fontStyle[2]==14 and d.observation.textColor[1]==p.colors.text[1]
            and d.observationLabel.fontStyle[1]==p.media.."NotoSans-Regular.ttf" and d.observationLabel.fontStyle[2]==13,tag.." Last seen value is 14 SemiBold text ink, its label 13 Regular")
        for _,caption in ipairs({d.reasonLabel,d.noteLabel}) do
            check(caption.fontStyle[1]==p.media.."NotoSans-SemiBold.ttf" and caption.fontStyle[2]==12 and caption.textColor[1]==p.colors.muted[1],tag.." section caption is 12 SemiBold muted")
        end
        check((dotsIn(d.leaders,below+10,pane))==0 and top(d.reasonLabel)>below+4,tag.." the rule is the only one and sits above the reasons")
        check(top(d.meta)>=top(d.nameView)+d.nameView:GetHeight() and top(d.meta)+d.meta:GetStringHeight()<=top(S.editButton),tag.." meta sits between the name and the toolbar")
        check(top(S.editButton)+24<=top(d.observationLabel) and top(d.observationLabel)+d.observationLabel:GetStringHeight()<=top(d.reasonLabel),tag.." order toolbar, Last seen, reasons")
        local shown=chips(S)
        check(#shown==3 and top(shown[1])>=top(d.reasonLabel)+d.reasonLabel:GetStringHeight() and top(shown[#shown])+20<=top(d.noteEdge),tag.." chips between the caption and the note")
        do
            local fills={}
            for _,t in ipairs(shown[1].children) do if t.kind=="Texture" and t.color then fills[#fills+1]=t end end
            check(#fills>=2 and fills[1].color[1]==p.colors.controlBorder[1] and fills[2].color[1]==p.colors.hover[1]
                and shown[1].text.textColor[1]==p.colors.body[1] and shown[1].text.fontStyle[1]==p.media.."NotoSans-Regular.ttf" and shown[1].text.fontStyle[2]==12,tag.." chip fill, border and text style")
        end
        check(d.noteLabel:GetText()==p.L("Personal note") and top(d.noteLabel)+math.ceil(d.noteLabel:GetStringHeight())<=top(d.noteEdge) and top(d.noteEdge)<top(d.noteView) and left(d.noteLabel)==25 and not d.noteCount:IsShown(),tag.." note caption sits above its box, no count")
        check(top(d.noteEdge)+d.noteEdge:GetHeight()==pane-12-8 and not d.rule1:IsShown() and not S.addNote:IsShown(),tag.." personal note box runs to the footer margin, no toolbar rule")
        fits("personal")
        check(d.observation:GetStringHeight()>0 and left(d.observation)>=25,tag.." long values stay inside")

        -- A shown long zone wraps inside its row; the note box still fits.
        record.observed=nil; open(S,record)
        check(not d.observation:IsShown() and not d.observationLabel:IsShown() and (dotsIn(d.leaders,0,pane))==0,tag.." no sighting draws no Last seen row or rule")
        fits("personal without a sighting")
        local noRowTop,noRowNote=top(d.reasonLabel),top(d.noteEdge)
        record.observed=stamp; open(S,record)
        check(top(d.reasonLabel)>noRowTop,tag.." the row pushes the reasons down")
        -- A sighting recorded while the entry stays selected goes through the refresh the addon uses and re-flows the block.
        record.observed=nil; open(S,record)
        record.observed=stamp; S.RefreshBlacklistLastSeen()
        local mid=math.max(top(d.observationLabel)+math.ceil(d.observationLabel:GetStringHeight()),top(d.observation)+math.ceil(d.observation:GetStringHeight()))
        check(d.observation:IsShown() and d.observationLabel:IsShown() and d.observation:GetText()==p.FormatDate(stamp),tag.." a live sighting shows the Last seen row")
        check((dotsIn(d.leaders,mid,mid+10))>0 and top(d.reasonLabel)>mid+4 and top(d.reasonLabel)>noRowTop,tag.." a live sighting draws the rule and pushes the reasons below it")
        check(top(d.noteEdge)>noRowNote and top(d.noteEdge)+d.noteEdge:GetHeight()==pane-12-8,tag.." a live sighting moves the note box down, still ending at the footer margin")
        local shownNow=chips(S)
        check(#shownNow==3 and top(shownNow[1])>=top(d.reasonLabel)+d.reasonLabel:GetStringHeight() and top(shownNow[#shownNow])+20<=top(d.noteEdge),tag.." chips follow the reasons below the row")
        record.observed=nil; S.RefreshBlacklistLastSeen()
        check(not d.observation:IsShown() and not d.observationLabel:IsShown() and (dotsIn(d.leaders,0,pane))==0 and top(d.reasonLabel)==noRowTop and top(d.noteEdge)==noRowNote,tag.." a vanished sighting removes the row and rule, content moves back up")
        record.observed=stamp; open(S,record)
        record.note=""; open(S,record)
        check(S.addNote:IsShown() and d.emptyNote:IsShown() and not d.noteView:IsShown() and top(S.addNote)+S.addNote:GetHeight()<=pane-12-8,tag.." a personal entry without a note shows the empty box with Add note inside the pane")

        -- Guild: class only, chips, shared note, no edit.
        state.entries={{name="Ysoldeapolonia Ravenwoodsendale",class="MAGE",reasonIds={"spam","other"},note=longNote},
            {name="Lune Pâle"},{name="Bad Style",reasonIds={"unknown"},note="x"}}
        S.nav.guildBlacklist:Click(); S.RefreshGuildBlacklist()
        local function pick(name) for _,item in ipairs(S.filtered) do if item.fullName==name then open(S,item) end end end
        pick("Ysoldeapolonia Ravenwoodsendale")
        check(d.meta:GetText()==rows.ClassName(p.RosterModel.DisplayClass(S.selected,false)) and not d.meta:GetText():find("·",1,true),tag.." guild meta is the class alone: "..d.meta:GetText())
        check(not S.editButton:IsShown() and not S.moveButton:IsShown() and not d.observation:IsShown(),tag.." guild has no edit, move or Last seen")
        check(d.reasonLabel:GetText()==p.L("Shared reasons") and not d.reasonView:IsShown() and #chips(S)==2,tag.." guild reasons are two chips")
        check(d.reasonLabels[1]==p.L("Spam / advertising") and d.reasonLabels[2]==p.L("Other"),tag.." guild chips keep order")
        local g=chips(S)
        check(top(g[1])>=top(d.reasonLabel)+d.reasonLabel:GetStringHeight() and top(g[#g])+20<=top(d.noteEdge),tag.." guild chips sit above the note box")
        check(d.noteLabel:GetText()==p.L("Shared note") and top(d.meta)<top(d.reasonLabel) and top(d.reasonLabel)<top(d.noteEdge),tag.." guild order meta, reasons, shared note")
        fits("guild")
        check(top(d.noteLabel)+math.ceil(d.noteLabel:GetStringHeight())<=top(d.noteEdge) and top(d.noteEdge)+d.noteEdge:GetHeight()==pane-12-8 and left(d.noteLabel)==25 and not d.rule1:IsShown() and not d.noteCount:IsShown(),tag.." guild note caption above a box that runs to the footer margin")
        pick("Lune Pâle")
        check(d.noteView:IsShown() and d.note:GetText()==p.L("No shared note.") and not S.addNote:IsShown() and not d.emptyNote:IsShown(),tag.." guild entry without a note shows the line in the box, no Add note")
        local function tint(color) for i=1,3 do if d.note.textColor[i]~=color[i] then return false end end return true end
        check(tint(p.colors.muted) and not tint(p.colors.body),tag.." the guild placeholder is muted, not body colour")
        p.ApplyInterfaceColor(p.interfaceColors[2].id)
        check(tint(p.colors.muted),tag.." the muted placeholder survives a palette change")
        pick("Ysoldeapolonia Ravenwoodsendale")
        check(tint(p.colors.body),tag.." a real guild note is body colour again")
        -- Chips repaint with the palette: border, fill and caption follow controlBorder, hover and body.
        local chip=chips(S)[1]
        local function same(a,b) if not a or #a~=#b then return false end for i=1,#b do if a[i]~=b[i] then return false end end return true end
        local function paint() local border,fill for _,t in ipairs(chip.children) do if t.layer=="BACKGROUND" then border=t.color elseif t.layer=="BORDER" then fill=t.color end end return border,fill,chip.text.textColor end
        local oldBorder,oldFill=paint() -- still the second palette from above
        p.ApplyInterfaceColor(p.interfaceColors[1].id)
        local border,fill,ink=paint()
        check(same(border,p.colors.controlBorder) and same(fill,p.colors.hover) and same(ink,p.colors.body),tag.." chips follow the palette after a switch")
        check(not same(oldBorder,border) and not same(oldFill,fill),tag.." the switch changes the chip colours, so the check is meaningful")
        pick("Lune Pâle")
        check(tint(p.colors.muted),tag.." switching back repaints the placeholder muted")
        p.ApplyInterfaceColor(p.interfaceColors[1].id)
        check(#chips(S)==0 and d.reasonView:IsShown() and d.reasons:GetText()==p.L("No shared reasons."),tag.." guild entry without reasons shows the hint, no stale chips")
        pick("Bad Style")
        check(#chips(S)==0 and d.reasonView:IsShown(),tag.." guild entry with invalid reasons shows no chips")
        fits("guild hint")
    end
end

print("RESULT blacklist-detail "..count.." passed; simulated, no client look established")
