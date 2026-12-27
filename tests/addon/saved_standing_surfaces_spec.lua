-- Characterization: how each surface answers "is this player saved, and how?" today (name lookups, GUID rules, Guild fallback).
-- Simulated client; no in-game proof. Cells that are defects today (LFG for a Personal entry without reasons, Group pane for a
-- Guild-listed stranger) are left out on purpose: the fix pins them.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local W=dofile(root.."/tests/addon/group_pane_support.lua")(root)
local count=0
local function check(value,message)
    assert(value,message)
    count=count+1
end

-- Records: name, membership, guid, resolved?, bare = a legacy Blacklist entry whose reasons are gone.
local RECORDS={
    {"Fiona Friend","friend","F1"},
    {"Bruno Black","blacklist","B1"},
    {"Nora Noreason","blacklist","N1",bare=true},
    {"Fred Guilded","friend","FG"},
    {"Bert Guilded","blacklist","BG"},
    {"Nia Guilded","blacklist","NG",bare=true},
    {"Ivo Invalid","blacklist","I1",bare={"retired"}},
    {"Cora Conflict","friend","C1"},
    {"Olga Oldname","friend","R1"},
    {"Rolf Oldblack","blacklist","R2"},
    {"Olive Oldlisted","friend","R3"},
    {"Dora","friend",nil,draft=true},
    {"Dina","blacklist",nil,draft=true},
}
-- Names the Guild Blacklist lists, with their reason ids.
local GUILD={["gwen guildonly"]={"spam"},["fred guilded"]={"harassment"},["bert guilded"]={"harassment"},
    ["nia guilded"]={"harassment"},["ivo invalid"]={"harassment"},["cora conflict"]={"harassment"},["nell newlisted"]={"harassment"}}

local function database()
    local p,s=H.fresh(root,nil,nil,{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho")
    for _,spec in ipairs(RECORDS) do
        assert(p.manual.store.add({fullName=spec[1],membership=spec[2],identityState=spec.draft and "unresolved" or "resolved",
            region=not spec.draft and 3 or nil,guid=spec[3],reasonIds=spec[2]=="blacklist" and {"fraud"} or nil},100))
    end
    local db=p.manual.store.export()
    for _,record in pairs(db.regions[3]) do
        for _,spec in ipairs(RECORDS) do
            if spec.bare and spec[1]==record.fullName then record.reasonIds=type(spec.bare)=="table" and spec.bare or nil end
        end
    end
    return db
end

local p,s,e=H.fresh(root,nil,nil,{region=3,time=100,db=database()})
local cur={name="Nobody Atall",guid="Z0",connected=true}
local menus,tooltipCallback,primary,lines={},nil,nil,{}
e.Enum={TooltipDataType={Unit=2}}
e.TooltipDataProcessor={AddTooltipPostCall=function(_,handler) tooltipCallback=handler end}
e.Menu={ModifyMenu=function(tag,callback) menus[tag]=callback end}
e.UnitExists=function() return true end
e.UnitIsPlayer=function() return true end
e.InCombatLockdown=function() return false end
e.UnitIsConnected=function() return cur.connected end
e.GetUnitName=function() return cur.name end
e.UnitGUID=function() return cur.guid end
e.UnitClass=function() return "Mage","MAGE" end
e.UnitLevel=function() return 22 end
e.UnitFactionGroup=function() return "Alliance" end
e.UnitInRaid=function() return nil end
e.IsInRaid=function() return false end
e.GetNumSubgroupMembers=function() return 0 end
e.C_PartyInfo={CanInvite=function() return true end,InviteUnit=function() end}
e.date=function() return "2026-11-19 12:30" end
local tooltip=e.GameTooltip
tooltip.IsForbidden=function() return false end
tooltip.GetPrimaryTooltipData=function() return primary end
tooltip.GetPrimaryTooltipInfo=function() end
tooltip.IsAnchoringRestricted=function() return false end
tooltip.IsAnchoringSecret=function() return false end
tooltip.HookScript=function() end
tooltip.AddLine=function(self,text,r,g,b)
    lines[#lines+1]={text,r,g,b}
    tooltipCallback(self,primary)
end
e.hooksecurefunc=function() end
s:event("ADDON_LOADED","WhoWho")
local A,store=p.manual,p.manual.store
A.playerTooltip.install()
A.playerMenu.install()
A.invite.invalidate()
local G=p.GuildBlacklist
local R=p.BlacklistSightingRead
local ledger=A.encounterLedger

-- Guild state like the real lookup: "ready" gives the closure, "unknown" gives nil,nil,true, "none" gives nil.
local guildState="ready"
G.bannerLookup=function()
    if guildState=="unknown" then return nil,nil,true end
    if guildState=="none" then return end
    return function(name)
        local ids=GUILD[name:lower()]
        if ids then return "k:"..name:lower(),"Reasons",ids end
    end
end

-- LFG: by name only, through the production wiring.
local function lfg(name)
    local match=p.LfgMatch.find({{name=name}},p.LfgHighlight.lookups(3))[1]
    return match and (match.kind=="friend" and "friend" or match.kind.."-"..match.source) or "none"
end
-- Banner read: nil guild lookup while unsettled, as in production.
local function banner(name,guid)
    local sighting=R.savedSighting(store,3,name,guid,(G.bannerLookup(3)))
    if not sighting then return "none" end
    if sighting.guild then return "guild" end
    return sighting.reasons=="" and "personal-noreasons" or "personal"
end
local function found(name,guid,any)
    local record=ledger.findBlacklist(store,3,name,guid,any)
    return record and record.membership or "none"
end
-- First tooltip line for a unit, or "none".
local function tip(name,guid)
    cur.name,cur.guid=name,guid
    lines,primary={},{guid=guid}
    tooltipCallback(tooltip,primary)
    return lines[1] and lines[1][1] or "none"
end

local FRAUD="Blacklisted · Scam / trade fraud"
local SPAM="Blacklisted · Spam / advertising"
local function row(name,guid,want)
    check(lfg(name)==want.lfg,name.." LFG: "..tostring(lfg(name)))
    check(banner(name,guid)==want.banner,name.." banner: "..tostring(banner(name,guid)))
    check(found(name,guid)==want.black and found(name,guid,true)==want.any,name.." ledger: "..found(name,guid).."/"..found(name,guid,true))
    check(tip(name,guid)==want.tip,name.." tooltip: "..tip(name,guid))
end

-- Friend, Personal Blacklist with and without reasons, Guild-only.
row("Fiona Friend","F1",{lfg="friend",banner="none",black="none",any="friend",tip="Friend"})
row("Bruno Black","B1",{lfg="blacklist-personal",banner="personal",black="blacklist",any="blacklist",tip=FRAUD})
-- No valid reason: the banner never alerts for it (empty reasons) and the tooltip keeps one plain line.
check(banner("Nora Noreason","N1")=="personal-noreasons" and found("Nora Noreason","N1")=="blacklist","a legacy entry without reasons is still the saved player")
check(tip("Nora Noreason","N1")=="Blacklisted","its tooltip is the bare label")
-- Rule change: a Personal Blacklist entry without valid reasons marks nobody in LFG, and hides the Guild row too.
check(lfg("Nora Noreason")=="none" and lfg("Nia Guilded")=="none","LFG shows no red bar for a Personal entry without reasons")
check(lfg("Ivo Invalid")=="none","nor for one whose reasons are all unknown, even when the Guild lists it")
check(banner("Ivo Invalid","I1")=="personal-noreasons" and tip("Ivo Invalid","I1")=="Blacklisted","the banner and tooltip keep their bare reading of it")
row("Gwen Guildonly","GG",{lfg="blacklist-guild",banner="guild",black="none",any="none",tip=SPAM})

-- A Friend on the Guild Blacklist: LFG and tooltip show the Friend, the banner reads it as a Guild match.
row("Fred Guilded","FG",{lfg="friend",banner="guild",black="none",any="friend",tip="Friend"})
-- A Personal Blacklist entry wins over the Guild row, with its own reasons; without reasons it stays bare.
row("Bert Guilded","BG",{lfg="blacklist-personal",banner="personal",black="blacklist",any="blacklist",tip=FRAUD})
check(banner("Nia Guilded","NG")=="personal-noreasons" and tip("Nia Guilded","NG")=="Blacklisted","a Personal entry without reasons does not fall back to the Guild row")

-- Conflict: the name belongs to another player's record. Never a match, never a Guild fallback; LFG has no GUID.
check(banner("Fiona Friend","other")=="none" and found("Fiona Friend","other",true)=="none" and tip("Fiona Friend","other")=="none",
    "a name saved under another GUID is a conflict, not a match")
check(banner("Cora Conflict","C-other")=="none" and tip("Cora Conflict","C-other")=="none","and a Guild row cannot rescue it")
check(lfg("Cora Conflict")=="friend","LFG, which has no GUID, reads the Friend")
check(found("Bruno Black","other",true)=="none" and tip("Bruno Black","other")=="none","a Blacklist name with another GUID is a conflict too")

-- A renamed saved player seen under a new name with the saved GUID. Rule change: the GUID decides first (Group pane rule), so the
-- tooltip, the banner and the ledger recognise it; LFG has no GUID and cannot.
check(lfg("Nina Newname")=="none" and lfg("Rex Newblack")=="none","LFG, by name only, cannot see a renamed player")
check(tip("Nina Newname","R1")=="Friend","a renamed Friend: the tooltip labels the Friend")
check(tip("Rex Newblack","R2")==FRAUD,"a renamed Blacklist entry: the tooltip labels it with its reasons")
check(found("Nina Newname","R1")=="none" and found("Nina Newname","R1",true)=="friend","a renamed Friend: the ledger finds the Friend only for anyList")
check(found("Rex Newblack","R2")=="blacklist","a renamed Blacklist entry: the ledger finds it")
check(banner("Nina Newname","R1")=="none","a renamed Friend with no Guild row raises no banner")
check(banner("Rex Newblack","R2")=="personal","a renamed Blacklist entry still alerts")
-- Listed by the Guild under the new name: the Guild row alerts for a Friend too (banner policy); the tooltip shows the Friend.
check(banner("Nell Newlisted","R3")=="guild","a renamed Friend named in the Guild list alerts as a Guild match")
check(tip("Nell Newlisted","R3")=="Friend","and the tooltip shows the Friend, who wins over the Guild row")
check(lfg("Nell Newlisted")=="blacklist-guild","LFG, by name only, reads the Guild row")
-- A name saved under another record, with the GUID held by the renamed player: the GUID wins, no conflict.
check(tip("Fiona Friend","R2")==FRAUD,"another record's name with this GUID: the GUID's record decides, not a conflict")

-- One-part names never resolve, drafts included.
for _,name in ipairs({"Dora","Dina","Fiona"}) do
    check(lfg(name)=="none",name.." (one part): LFG matches nothing")
    check(banner(name,"X")=="none",name.." (one part): banner matches nothing")
    check(found(name,"X")=="none" and found(name,"X",true)=="none",name.." (one part): ledger finds nothing")
    check(tip(name,"X")=="none",name.." (one part): tooltip shows nothing")
end

-- Guild state not ready: no Guild answer anywhere, Personal answers stay.
for _,state in ipairs({"unknown","none"}) do
    guildState=state
    check(lfg("Gwen Guildonly")=="none" and banner("Gwen Guildonly","GG")=="none" and tip("Gwen Guildonly","GG")=="none",state..": no Guild match")
    check(lfg("Fiona Friend")=="friend" and tip("Fiona Friend","F1")=="Friend" and banner("Bruno Black","B1")=="personal" and tip("Bruno Black","B1")==FRAUD,
        state..": Personal answers are unchanged")
    check(lfg("Fred Guilded")=="friend" and banner("Fred Guilded","FG")=="none",state..": a Guild-listed Friend raises no Guild alert")
end
guildState="ready"

-- Friend invite: by saved name; a unit under another name never authorizes it, one under the same name needs the same GUID.
do
    local function issue(name,fullName,unitName,unitGuid)
        cur.name,cur.guid=unitName or "Nobody Atall",unitGuid or "Z0"
        local record=assert(store.find(3,fullName),name)
        return A.invite.issue(record,A.invite.context())
    end
    check(issue("no unit","Fiona Friend","Zed Stranger","Z1")==nil,"no unit under the saved name: no identity check")
    check(issue("same","Fiona Friend","Fiona Friend","F1")==nil,"a unit with the saved name and GUID passes")
    check(issue("other guid","Fiona Friend","Fiona Friend","other")=="Player identity changed. Check the saved Friend.","same name, another GUID: identity changed")
    check(issue("renamed","Olga Oldname","Nina Newname","R1")==nil,"a unit under a new name is not matched to the record by GUID")
    local draft
    for _,record in pairs(store.activeRecords(3)) do if record.fullName=="Dora" then draft=record end end
    check(A.invite.issue(draft,A.invite.context())=="A saved Friend with a complete name is required.","a one-part draft cannot be invited")
    local black=assert(store.find(3,"Bruno Black"))
    check(A.invite.issue(black,A.invite.context())=="A saved Friend with a complete name is required.","a Blacklist entry cannot be invited")
end

-- Target check: a renamed Friend is checked by its GUID; other-GUID targets never count as the selected Friend.
do
    local function check_(fullName,name,guid)
        cur.name,cur.guid=name,guid
        return (A.targetCheck.check(assert(store.find(3,fullName))))
    end
    check(check_("Olga Oldname","Nina Newname","R1")=="Target observed.","a renamed Friend as target is the Friend by GUID")
    check(store.find(3,"Olga Oldname").fullName=="Olga Oldname" and not store.find(3,"Nina Newname"),"the check never rewrites the saved name")
    check(check_("Fiona Friend","Fiona Friend","other")=="Target identity conflicts with the saved Friend.","same name, other GUID: conflict")
    check(check_("Fiona Friend","Zed Stranger","Z1")=="Guild data unavailable for this Friend.","a stranger is not the Friend: no match, no conflict (falls through to the remote sources)")
end

-- Player menu: a connected Friend's menu notes them online, a renamed Friend too (found by GUID).
do
    local function onlineAt(fullName)
        A.refresh()
        for _,record in ipairs(A.records) do if record.fullName==fullName then return record.onlineAt end end
    end
    local function open(name,guid)
        cur.name,cur.guid,cur.connected=name,guid,true
        menus.MENU_UNIT_PLAYER(nil,{CreateButton=function() return {CreateButton=function() end} end},{unit="target"})
    end
    e.GetServerTime=function() return 500 end
    open("Nina Newname","R1")
    check(onlineAt("Olga Oldname")==500,"a renamed Friend's menu notes the Friend online under the saved name")
    open("Fiona Friend","F1")
    check(onlineAt("Fiona Friend")==500,"the saved name and GUID note the Friend online")
    e.GetServerTime=function() return 600 end
    open("Fiona Friend","other")
    check(onlineAt("Fiona Friend")==500,"another GUID under the name notes nothing")
end

-- Group pane: the GUID decides, personal records only; the Blacklist chip does not look at reasons.
do
    local old=W.world()
    old.s:add("Lena Legacy",W.guid(5),nil,"blacklist")
    old.s:add("Maelis Renamed",W.guid(1),nil,"friend")
    old.s:add("Brakk Renamed",W.guid(2),nil,"blacklist")
    old.s:add("Cora Conflict",W.guid(9),nil,"friend")
    local book=old.p.manual.store.export()
    for _,record in pairs(book.regions[3]) do
        if record.fullName=="Lena Legacy" then record.reasonIds=nil end
    end
    local c=W.world(book)
    local m=W.member
    c.group{kind="party",place="Westfall",ago=12*60,members={m("Maelis Thornvale",1,"PRIEST"),m("Brakk Ironjaw",2,"WARRIOR"),
        m("Lena Legacy",5,"MAGE"),m("Stan Stranger",6,"ROGUE"),m("Cora Conflict",7,"DRUID"),m("Gil Guilded",8,"HUNTER")}}
    c.show(1280)
    local function chip(name)
        local slot=c.slot(name)
        return slot.chip:IsShown() and slot.chip.caption:GetText() or "none",slot.addFriend:IsShown() or slot.addList:IsShown()
    end
    local label,buttons=chip("Lena Legacy")
    check(label=="Blacklist" and not buttons,"a Blacklisted player without reasons shows the Blacklist chip and no Add")
    label,buttons=chip("Maelis Thornvale")
    check(label=="Friend" and not buttons,"a Friend saved under an old name shows the Friend chip and no Add")
    label,buttons=chip("Brakk Ironjaw")
    check(label=="Blacklist" and not buttons,"a Blacklist entry saved under an old name shows the Blacklist chip and no Add")
    label,buttons=chip("Stan Stranger")
    check(label=="none" and buttons,"a stranger shows no chip and both Add buttons")
    label,buttons=chip("Cora Conflict")
    check(label=="none" and not buttons,"a name saved under another GUID shows no chip and no Add (conflict)")
    -- Rule change: a Guild-listed player with no personal record shows the Guild Blacklist chip next to both Add buttons; the
    -- chip only replaces the buttons for a personal record. A guild state change repaints the open pane.
    local G=c.p.GuildBlacklist
    local function guildChip(name)
        local slot=c.slot(name)
        local shownChip=slot.chip:IsShown() and slot.chip.caption:GetText() or "none"
        return shownChip,slot.addFriend:IsShown() and slot.addList:IsShown(),slot
    end
    G.bannerLookup=function() return function(name) if name=="Stan Stranger" then return "k:stan","Spam",{"spam"} end end end
    c.p.Signals.emit("guildChanged")
    local shownChip,buttons,slot=guildChip("Stan Stranger")
    check(shownChip==c.p.L("Guild Blacklist") and buttons,"a Guild-listed player shows the Guild Blacklist chip and both Add buttons")
    local nameRight=select(2,slot.name:GetPoint())+slot.name:GetWidth()
    local listLeft=slot:GetWidth()+select(2,slot.addList:GetPoint())-slot.addList:GetWidth()
    local friendLeft=slot:GetWidth()+select(2,slot.addFriend:GetPoint())-slot.addFriend:GetWidth()
    local chipLeft=slot:GetWidth()+select(2,slot.chip:GetPoint())-slot.chip:GetWidth()
    check(nameRight<=friendLeft and friendLeft+slot.addFriend:GetWidth()<=listLeft and listLeft+slot.addList:GetWidth()<=chipLeft
        and slot.chip.caption:GetUnboundedStringWidth()<=slot.chip:GetWidth()-8,"the name, the buttons and the chip do not overlap")
    check(slot.name:GetWidth()>=198,"the name keeps the width of a row without a chip, not "..slot.name:GetWidth())
    c.s:fire(slot,"OnEnter")
    check(not c.e.GameTooltip:IsShown(),"a wide row already shows the full caption: no extra tooltip")
    c.s:fire(slot,"OnLeave")
    -- The row's own buttons and a personal row keep their layout.
    check(c.slot("Maelis Thornvale").chip.caption:GetText()=="Friend" and not c.slot("Maelis Thornvale").addFriend:IsShown(),
        "a personal record still replaces the buttons")
    -- A click over any chip still selects its row, and the row still hears the pointer (the chip is tooltip-only).
    for _,name in ipairs({"Lena Legacy","Maelis Thornvale","Stan Stranger"}) do
        local row=c.slot(name)
        c.press(c.slot("Brakk Ironjaw"))
        check(not c.has(c.facts(),name),"setup: another row is selected before the click on "..name)
        local entered=false
        row:HookScript("OnEnter",function() entered=true end)
        c.s:routePointer({row,row.chip},"OnMouseDown","LeftButton")
        c.s:routePointer({row,row.chip},"OnClick","LeftButton")
        check(c.has(c.facts(),name),"a click over the "..row.chip.caption:GetText().." chip selects the row")
        c.s:routePointer({row,row.chip},"OnEnter")
        check(entered,"and the row still hears the pointer over that chip")
        c.s:routePointer({},"OnEnter")
        check(row.chip.SetMouseClickEnabledArgs==nil and row.chip.SetMouseMotionEnabledArgs==nil and row.chip.SetPropagateMouseMotionArgs==nil
            and row.chip.EnableMouseArgs==nil,"the chip is a plain region: no mouse setting at all")
    end
    G.bannerLookup=function() return nil,nil,true end
    c.p.Signals.emit("guildChanged")
    shownChip,buttons=guildChip("Stan Stranger")
    check(shownChip=="none" and buttons,"an unsettled guild state repaints to no chip")
    G.bannerLookup=function() return function(name) if name=="Stan Stranger" then return "k:stan","Spam",{"spam"} end end end
    c.p.Signals.emit("guildChanged")
    check(guildChip("Stan Stranger")==c.p.L("Guild Blacklist"),"and a settled one brings the chip back")
    -- Add to Blacklist saves a personal entry; the personal chip then replaces the Guild chip and the buttons.
    c.press(c.slot("Stan Stranger").addList)
    local S=c.p.Shell
    check(S.editor.IsShown() and S.section=="blacklist" and S.editor.controls.formName:GetText()=="Stan Stranger","the button still opens the Blacklist editor")
    S.editor.controls.reasonOptions.other:Click()
    S.editor.controls.formSave:Click()
    local saved=assert(c.p.manual.store.find(3,"Stan Stranger"),"the personal entry is saved")
    check(saved.membership=="blacklist","as a personal Blacklist entry")
    S.SetSection("encounters"); S.SetEncountersView("group")
    shownChip,buttons=guildChip("Stan Stranger")
    check(shownChip=="Blacklist" and not c.slot("Stan Stranger").addFriend:IsShown() and not c.slot("Stan Stranger").addList:IsShown(),
        "the row now shows the personal chip and no buttons")
    -- Friends too: a Guild-listed player can be added as a Friend.
    G.bannerLookup=function() return function(name) if name=="Gil Guilded" then return "k:gil","Spam",{"spam"} end end end
    c.p.Signals.emit("guildChanged")
    check(guildChip("Gil Guilded")==c.p.L("Guild Blacklist"),"another Guild-listed player shows the chip")
    c.press(c.slot("Gil Guilded").addFriend)
    check(S.editor.IsShown() and S.section=="friend","Add friend opens the Friends editor")
    S.editor.controls.formSave:Click()
    check(c.p.manual.store.find(3,"Gil Guilded").membership=="friend","and saves the Friend")
    S.SetSection("encounters"); S.SetEncountersView("group")
    check(guildChip("Gil Guilded")=="Friend" and not c.slot("Gil Guilded").addList:IsShown(),"the Friend chip then replaces the buttons")
end

-- A saved player appearing while the pane is shown repaints the chip through bookChanged alone (no navigation).
do
    local c=W.world()
    local m=W.member
    c.group{kind="party",place="Westfall",ago=12*60,members={m("Hob Guilded",10,"MAGE")}}
    c.p.GuildBlacklist.bannerLookup=function() return function(name) if name=="Hob Guilded" then return "k:h","Spam",{"spam"} end end end
    c.show()
    local slot=c.slot("Hob Guilded")
    check(slot.chip:IsShown() and slot.chip.caption:GetText()==c.p.L("Guild") and slot.addFriend:IsShown(),"setup: the narrow Guild chip shows")
    c.s:fire(slot,"OnEnter")
    check(c.e.GameTooltip:IsShown() and c.e.GameTooltip:GetText()==c.p.L("Guild Blacklist"),"setup: the pointer rests on the row")
    c.press(c.band(1))
    check(slot.entry==nil and not c.e.GameTooltip:IsShown(),"the Guild tooltip goes away when the slot empties (the group folds)")
    c.press(c.band(1))
    c.s:fire(slot,"OnEnter")
    check(c.e.GameTooltip:IsShown(),"setup: the pointer rests on the row again")
    c.s:add("Hob Guilded",W.guid(10),nil,"friend")
    check(not c.e.GameTooltip:IsShown(),"the Guild tooltip goes away when the row rebinds to a personal chip under a resting pointer")
    check(slot.chip.caption:GetText()=="Friend" and not slot.addFriend:IsShown() and not slot.addList:IsShown(),
        "a personal record repaints the open pane at once: the Friend chip replaces the Guild chip and the buttons")
end

-- Group detail pane: a Guild-only member shows the same Guild chip above both Add buttons; Add works and the personal chip follows.
for _,case in ipairs({{false,"enUS"},{true,"enUS"},{true,"frFR"},{true,"deDE"}}) do
    local compact,locale=case[1],case[2]
    local c=W.world()
    W.seed(c)
    if locale~="enUS" then
        c.e.GetLocale=function() return locale end
        c.p.InitLanguage()
    end
    local G=c.p.GuildBlacklist
    G.bannerLookup=function() return function(name) if name=="Maelis Thornvale" then return "k:m","Spam",{"spam"} end end end
    c.show(not compact and 1280 or nil)
    local tag=(locale.." ")..(compact and "compact detail" or "wide detail")
    local S=c.p.Shell
    c.press(c.slot("Maelis Thornvale"))
    local detail=c.detail()
    local function button(text)
        return W.find(detail,function(f) return f.kind=="Button" and f:IsVisible() and f.label and f.label:GetText()==text end)
    end
    local chip=W.find(detail,function(f) return f.caption and f:IsVisible() end)
    check(chip and chip.caption:GetText()==c.p.L("Guild Blacklist") and c.has(c.facts(),c.p.L("Guild Blacklist")),tag..": the detail shows the Guild chip")
    check(chip:GetWidth()<=detail:GetWidth()-36 and chip.caption:GetUnboundedStringWidth()<=chip:GetWidth()-8,tag..": the Guild chip fits the card")
    local friend,list=button(c.p.L("Add friend")),button(c.p.L("Add to Blacklist"))
    check(friend and list,tag..": and keeps both Add buttons")
    local function bottomOf(frame) return select(3,frame:GetPoint()) end
    check(bottomOf(chip)>=bottomOf(list)+list:GetHeight() and bottomOf(chip)>=bottomOf(friend)+friend:GetHeight()
        and chip.caption:GetUnboundedStringWidth()<=chip:GetWidth()-8,tag..": the chip sits above the buttons and fits")
    list:Click()
    check(S.editor.IsShown() and S.section=="blacklist" and S.editor.controls.formName:GetText()=="Maelis Thornvale",tag..": Add to Blacklist opens the editor")
    S.editor.controls.reasonOptions.other:Click()
    S.editor.controls.formSave:Click()
    check(c.p.manual.store.find(3,"Maelis Thornvale").membership=="blacklist",tag..": and saves the personal entry")
    S.SetSection("encounters"); S.SetEncountersView("group")
    check(c.has(c.facts(),c.p.L("Blacklist")) and not c.has(c.facts(),c.p.L("Guild Blacklist")) and not button(c.p.L("Add friend")) and not button(c.p.L("Add to Blacklist")),
        tag..": the detail then shows the personal chip and no buttons")
end

-- Rows created in combat make no restricted call.
do
    local c=W.world()
    W.seed(c)
    c.e.InCombatLockdown=function() return true end
    c.p.GuildBlacklist.bannerLookup=function() return function(name) if name=="Maelis Thornvale" then return "k:m","Spam",{"spam"} end end end
    c.show()
    check(#c.slots()>0 and (c.s.blockedCalls or 0)==0,"rows and chips created under combat lockdown make no restricted call")
end

-- The Guild chip, the buttons and the name stay apart in the narrow window, in French too.
for _,locale in ipairs({"enUS","frFR","deDE"}) do local french=locale=="frFR"
    local c=W.world()
    W.seed(c)
    if locale~="enUS" then
        c.e.GetLocale=function() return locale end
        c.p.InitLanguage()
    end
    c.p.GuildBlacklist.bannerLookup=function() return function(name) if name=="Zed Zephyr" then return "k:m","Spam",{"spam"} end end end
    -- A newer group of one in the same tab: its member is slot 2, and folding its band turns that slot into a band.
    c.group{kind="party",place="Duskwood",ago=5*60,members={W.member("Zed Zephyr",30,"MAGE")}}
    c.show()
    -- 50 px lines leave the narrow pane three slots: one line taller keeps a second member row visible.
    c.pane:SetSize(c.pane:GetWidth(),c.pane:GetHeight()+50); c.pane:Arrange(c.pane:GetWidth())
    local tag=locale.." narrow"
    local slot=c.slot("Zed Zephyr")
    check(slot.chip:IsShown() and slot.addFriend:IsShown() and slot.addList:IsShown(),tag.." the Guild chip and both buttons show")
    local nameRight=select(2,slot.name:GetPoint())+slot.name:GetWidth()
    local friendLeft=slot:GetWidth()+select(2,slot.addFriend:GetPoint())-slot.addFriend:GetWidth()
    local listLeft=slot:GetWidth()+select(2,slot.addList:GetPoint())-slot.addList:GetWidth()
    local chipLeft=slot:GetWidth()+select(2,slot.chip:GetPoint())-slot.chip:GetWidth()
    check(nameRight<=friendLeft and friendLeft+slot.addFriend:GetWidth()<=listLeft and listLeft+slot.addList:GetWidth()<=chipLeft
        and slot.chip.caption:GetUnboundedStringWidth()<=slot.chip:GetWidth()-8,tag.." nothing overlaps")
    check(slot.chip.caption:GetText()==c.p.L("Guild"),tag.." the narrow chip uses the short caption, not "..tostring(slot.chip.caption:GetText()))
    c.s:fire(slot,"OnEnter")
    check(c.e.GameTooltip:IsShown() and c.e.GameTooltip:GetText()==c.p.L("Guild Blacklist"),tag.." hovering the row names the Guild Blacklist in full")
    c.s:fire(slot,"OnLeave")
    check(not c.e.GameTooltip:IsShown(),tag.." and leaving hides it")
    c.s:fire(slot,"OnEnter")
    c.s:fire(slot,"OnHide")
    check(not c.e.GameTooltip:IsShown(),tag.." and so does hiding the row")
    -- A recycled slot carries no Guild caption into another entry: folding the group above rebinds this slot to a band, and back.
    c.press(c.band(1))
    check(slot.entry and slot.entry.member==nil,tag.." setup: the slot is now a group band")
    c.s:fire(slot,"OnEnter")
    check(not c.e.GameTooltip:IsShown() or not c.e.GameTooltip:GetText():find(c.p.L("Guild Blacklist"),1,true),tag.." a band shows no Guild caption")
    c.s:fire(slot,"OnLeave")
    c.press(c.band(1))
    check(slot.entry and slot.entry.member and slot.name:GetText()=="Zed Zephyr",tag.." setup: the slot is the Guild member again")
    c.s:fire(slot,"OnEnter")
    check(c.e.GameTooltip:IsShown() and c.e.GameTooltip:GetText()==c.p.L("Guild Blacklist"),tag.." and shows the Guild caption again")
    c.s:fire(slot,"OnLeave")
    local other
    for _,candidate in ipairs(c.slots()) do
        if candidate.entry.member and candidate~=slot then other=candidate; break end
    end
    check(other,tag.." setup: another member row is visible")
    c.s:fire(other,"OnEnter")
    check(not c.e.GameTooltip:IsShown(),tag.." a row that is not Guild-listed shows no Guild tooltip")
    c.s:fire(other,"OnLeave")
    check(slot.name:GetWidth()>=145,tag.." the name keeps at least 145 px (a stranger row gets 198), not "..slot.name:GetWidth())
end

print("RESULT saved-standing-surfaces simulated "..count.." passed")
