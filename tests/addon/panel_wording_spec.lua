-- Panel wording: Friends detail labels, relative dates, plain check results, copy hint.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
-- German expectations come from the table; the French and English literals prove wording.
local function said(p,language,en,fr)
    if language=="deDE" then return p.L(en) end
    return language=="frFR" and fr or en
end
local checks=0
local function check(ok,message) assert(ok,message); checks=checks+1 end

local NOW=os.time{year=2026,month=11,day=30,hour=14,min=0}
local function stamp(day,hour,min) return os.time{year=2026,month=11,day=day,hour=hour,min=min} end

-- prep(e) runs before the addon loads, to stub client APIs; a function it returns runs with p once loaded, before the window opens.
local function setup(locale,prep)
    local config={region=3,time=NOW}
    local p,s,e=H.fresh(root,nil,nil,config)
    e.GetLocale=function() return locale end
    e.date=function(format,at) return os.date(format,at) end
    e.InCombatLockdown=function() return false end
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return 0 end
    local after=prep and prep(e)
    s:event("ADDON_LOADED","WhoWho")
    if after then after(p) end
    p.Toggle()
    return p,s,e,config
end
local function colored(label,color)
    local c=label.textColor
    return c~=nil and c[1]==color[1] and c[2]==color[2] and c[3]==color[3]
end
local function friend(p,name)
    check(p.manual.save(nil,"friend",name,"",nil),"saved "..name)
    for _,record in ipairs(p.manual.records) do if record.fullName==name then return record end end
end
local function reselect(p,record)
    p.manual.refresh()
    for _,item in ipairs(p.manual.records) do if item.id==record.id then p.Shell.Select(item); return item end end
end

-- Detail labels, "Never", and recent dates, in English then French.
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local fr=locale=="frFR"
    local p,_,_,config=setup(locale)
    local S,A,d=p.Shell,p.manual,p.Shell.detail
    local ari=friend(p,"Ari North"); S.Select(ari)
    check(d.heading:GetText()==said(p,locale,"Status","Statut"),locale.." Status label: "..d.heading:GetText())
    check(d.attemptLabel:GetText()==said(p,locale,"Checked","Vérifié"),locale.." Checked label: "..d.attemptLabel:GetText())
    check(d.observation:GetText()==said(p,locale,"Never","Jamais"),locale.." Last seen without a sighting: "..d.observation:GetText())
    check(d.attempt:GetText()==said(p,locale,"Not checked","Non vérifié"),locale.." no check yet")
    local today,yesterday,older=said(p,locale,"Today %s","Aujourd’hui %s"):format(""),said(p,locale,"Yesterday %s","Hier %s"):format(""),"20/11/2026 09:05"
    local function seen(name,at)
        local record=friend(p,name)
        A.noteOnline(record.id,3,name,record.guid,at)
        return reselect(p,record),d.observation:GetText()
    end
    local _,text=seen("Bea North",stamp(30,13,28)); check(text==today.."13:28",locale.." today: "..text)
    _,text=seen("Cal North",stamp(29,9,5)); check(text==yesterday.."09:05",locale.." yesterday: "..text)
    _,text=seen("Dov North",stamp(20,9,5)); check(text==older,locale.." older dates keep the date format: "..text)
    local rows=p.RosterRows
    check(rows.RecentDate("2026-11-30 13:28")==today.."13:28","a saved sighting text reads as today")
    check(rows.RecentDate("2026-11-30")=="30/11/2026","a value without a time of day keeps the date format")
    config.time=nil
    check(rows.RecentDate(stamp(30,13,28))=="30/11/2026 13:28","without a readable server time the date format stays")
    config.time=NOW
end

-- Yesterday comes from the clock fields: the hour after a 23 hour day is 00:30 on 01/12, and now-86400 is still 29/11.
do
    local NOW=500000
    local p,_,e,config=setup("enUS")
    config.time=NOW
    local fields={year=2026,month=12,day=1,hour=0,min=30,sec=0}
    local days={[NOW]="01/12/2026 00:30",[NOW-86400]="29/11/2026 23:30",[NOW-1800-43200]="30/11/2026 12:30"}
    e.date=function(format,at)
        if format=="*t" then return fields end
        return days[at]
    end
    check(p.RosterRows.RecentDate("2026-11-30 23:40")=="Yesterday 23:40","the calendar yesterday reads Yesterday")
    check(p.RosterRows.RecentDate("2026-11-29 23:40")=="29/11/2026 23:40","the day before yesterday keeps its date")
    fields=nil
    check(p.RosterRows.RecentDate("2026-11-29 23:40")=="Yesterday 23:40","unreadable clock fields keep the 24 hour fallback")
end

-- Check results: each technical message in plain words; no-data results read "Not checked" with a how-to.
local texts={
    {"Target observed.","You targeted them."},
    {"Party report found.","Found in your party."},
    {"Raid report found.","Found in your raid."},
    {"Guild report found.","Found in your guild."},
    {"Recent Allies report.","Found in Recent Allies."},
    {"Exact Who result found.","Found through Who."},
    {"Guild roster no longer lists the selected Friend.","No longer in your guild roster."},
    {"No exact Who result.","Who found no exact match."},
    {"No fresh exact Who result.","Who gave no clear answer."},
    {"Who check yielded to another search.","Another search took over. Try again."},
}
for _,source in ipairs({"Target","Party","Raid","Guild","Recent Allies"}) do
    texts[#texts+1]={source.." changed during the check; try again.","Changed during the check. Try again."}
end
for _,source in ipairs({"Group","Guild"}) do
    texts[#texts+1]={source.." identity is ambiguous.","More than one player has this name. Nothing was saved."}
end
for _,message in ipairs({"Target identity conflicts with a saved Friend.","Target identity conflicts with the saved Friend.",
    "Target identity conflicts with an earlier observation.","Guild identity conflicts with the saved Friend.",
    "Recent Allies identity conflicts with the saved Friend.","Party identity conflicts with the saved Friend.",
    "Raid identity conflicts with the saved Friend."}) do
    texts[#texts+1]={message,"Identity conflict. Nothing was saved."}
end
local failures={["Changed during the check. Try again."]=true,["More than one player has this name. Nothing was saved."]=true,
    ["Identity conflict. Nothing was saved."]=true}
local hints={}
for _,message in ipairs({"No target selected.","Non-player target skipped.","Target the selected saved Friend and check again."}) do
    hints[#hints+1]={message,"Target this friend, then check again."}
end
hints[#hints+1]={"Close the Who tab before checking this Friend.","Close the Who tab, then check again."}
hints[#hints+1]={"Checks paused during combat.","Checks pause during combat. Try again after combat."}
for _,message in ipairs({"Group data unavailable for this Friend.","Party data unavailable for this Friend.",
    "Raid data unavailable for this Friend.","Guild data not ready for this Friend.","Group identity unavailable.","Guild identity unavailable.",
    "Target unavailable or unreadable.","Target identity safety unavailable.","Target identity unavailable.",
    "Combat status unavailable.","Region changed or unavailable.","Target check unavailable: time unreadable.",
    "Target check unavailable; try again.","Who check unavailable.","Who could not register its chat filter.",
    "Who could not start its timer."}) do
    hints[#hints+1]={message,"The game gave no readable answer. Try again in a moment, or target this friend."}
end
-- These two also come back when the read worked but the Friend is not listed or the player has no guild.
for _,message in ipairs({"Guild data unavailable for this Friend.","Recent Allies data unavailable for this Friend."}) do
    hints[#hints+1]={message,"Could not confirm this Friend in your group, guild or Recent Allies. Target this friend, then check again."}
end
local plainAlready={"Checking Who…","Who is cooling down. Try again shortly.","Who unavailable for the other faction.",
    "Who is unavailable during combat.","Seen nearby in the last 5 minutes.","Who check ended on world exit.",
    "Who result became unavailable.","Target check already in progress.","Resolve the draft before checking status."}

for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local fr=locale=="frFR"
    local p,s,e=setup(locale)
    local S,A,d,rows=p.Shell,p.manual,p.Shell.detail,p.RosterRows
    local ari=friend(p,"Ari North")
    local function attempt(message,warning)
        A.targetCheck.attempts[ari.id]={id=ari.id,region=3,name="Ari North",guid=ari.guid,message=message,observed=false,warning=warning==true}
        local record=reselect(p,ari)
        check(record.attempt==message,"the attempt reaches the record: "..message)
    end
    for _,pair in ipairs(texts) do
        local text,hint=rows.CheckResult(pair[1])
        check(text==pair[2] and hint==nil,"plain text for "..pair[1].." got "..tostring(text))
        if locale~="enUS" then check(p.L(pair[2])~=pair[2],locale.." text for "..pair[2]) end
        attempt(pair[1])
        check(d.attempt:GetText()==p.L(pair[2]) and not d.attemptHover:IsShown(),locale.." detail shows "..pair[2])
        -- Real failures stay amber when the check flags a warning.
        if failures[pair[2]] then
            attempt(pair[1],true)
            check(colored(d.attempt,p.colors.warning),locale.." a failed check is amber: "..pair[1])
        end
    end
    for _,pair in ipairs(hints) do
        local text,hint=rows.CheckResult(pair[1])
        check(text=="Not checked" and hint==pair[2],"no-data result for "..pair[1].." got "..tostring(text))
        if locale~="enUS" then check(p.L(pair[2])~=pair[2],locale.." how-to for "..pair[2]) end
        attempt(pair[1])
        check(d.attempt:GetText()==p.L("Not checked"),locale.." detail reads Not checked for "..pair[1])
        check(d.attemptHover:IsShown(),"the Checked row has a tooltip for "..pair[1])
        s:fire(d.attemptHover,"OnEnter")
        check(e.GameTooltip:IsShown() and e.GameTooltip:GetText()==p.L(pair[2]),locale.." tooltip carries the how-to for "..pair[1])
        s:fire(d.attemptHover,"OnLeave")
        check(not e.GameTooltip:IsShown(),"the Checked tooltip closes")
        -- A check that found nothing is not a failure, even when the check flags a warning: not amber.
        attempt(pair[1],true)
        check(colored(d.attempt,p.colors.text),locale.." a no-data result is not amber: "..pair[1])
    end
    for _,message in ipairs(plainAlready) do
        local text,hint=rows.CheckResult(message)
        check(text==message and hint==nil,"already plain message passes through: "..message)
    end
    -- A never-checked Friend and a blacklist entry show no Checked tooltip.
    A.targetCheck.attempts[ari.id]=nil
    reselect(p,ari)
    check(d.attempt:GetText()==p.L("Not checked") and not d.attemptHover:IsShown(),locale.." never checked has no tooltip")
    check(rows.CheckResult("Not checked")=="Not checked","Not checked passes through")
    -- An empty pane drops the Checked tooltip of the record that was selected.
    attempt("No target selected.")
    S.Select(reselect(p,ari))
    check(d.attemptHover:IsShown(),"the selected Friend has a Checked tooltip first")
    S.Select(nil)
    check(not d.attemptHover:IsShown(),"an empty pane has no Checked tooltip")
    -- A Blacklist entry drops it too: no Friend how-to over a Blacklist pane.
    check(A.save(nil,"blacklist","Vex Kin","",nil,{"other"}),"saved a blacklist entry")
    S.SetSection("blacklist")
    for _,item in ipairs(A.records) do if item.fullName=="Vex Kin" then S.Select(item) end end
    check(d.name:GetText()=="Vex Kin","the blacklist entry is selected")
    S.SetSection("friend")
    S.Select(reselect(p,ari))
    check(d.attemptHover:IsShown(),"the Friend has a Checked tooltip again")
    S.SetSection("blacklist")
    check(d.name:GetText()=="Vex Kin" and not d.attemptHover:IsShown(),"a Blacklist entry has no Checked tooltip")
    S.SetSection("friend")
    -- An open tooltip closes when its text changes (Refresh clears tooltips first, so bind directly).
    attempt("No target selected.")
    S.Select(reselect(p,ari))
    s:fire(d.attemptHover,"OnEnter")
    check(e.GameTooltip:IsShown(),"the Checked tooltip is open")
    rows.BindCheckHover(d.attemptHover,d.attempt,d.attemptHover.checkHint)
    check(e.GameTooltip:IsShown(),"the same hint keeps the tooltip open")
    rows.BindCheckHover(d.attemptHover,d.attempt,"Another hint.")
    check(d.attemptHover:IsShown() and not e.GameTooltip:IsShown(),"an open Checked tooltip closes when its hint changes")
    -- The Check status footer shows the how-to for no-data results and plain text for a found target.
    S.Select(reselect(p,ari))
    S.checkStatus:Click()
    check(S.footer:GetText()==p.L("The game gave no readable answer. Try again in a moment, or target this friend."),
        locale.." footer how-to: "..tostring(S.footer:GetText()))
    check(d.attempt:GetText()==p.L("Not checked"),"the Checked value reads Not checked")
end

-- Settings > Alerts: the tooltip band, its toggle caption and its help, per language, with and without the tooltip API.
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local fr=locale=="frFR"
    local p=setup(locale)
    local function row(prep)
        local p=setup(locale,prep)
        local S=p.Shell
        S.nav.settings:Click(); S.settingsTabs.alerts:Click()
        local toggle=S.tooltipMembership
        local band
        for _,child in ipairs(toggle:GetParent().children) do
            if child.caption and child.caption:GetText()==said(p,locale,"Mouseover tooltip","Tooltip au survol") then band=child end
        end
        return toggle,band
    end
    local toggle,band=row(function(e)
        e.Enum={TooltipDataType={Unit=2}}
        e.TooltipDataProcessor={AddTooltipPostCall=function() end}
        return function(p) p.manual.playerTooltip.install() end
    end)
    check(band~=nil,locale.." the tooltip band reads "..said(p,locale,"Mouseover tooltip","Tooltip au survol"))
    check(toggle.label:GetText()==said(p,locale,"Show Friend and Blacklist on tooltips","Afficher ami et liste noire dans les tooltips"),locale.." tooltip toggle caption: "..toggle.label:GetText())
    check(toggle.help:GetText()==said(p,locale,"A player's tooltip shows Friend or Blacklisted, with the Blacklist reasons.","Le tooltip d’un joueur indique ami ou sur liste noire, avec les motifs de la liste noire."),locale.." tooltip toggle help: "..toggle.help:GetText())
    local off=row()
    check(off.help:GetText()==said(p,locale,"Membership labels are unavailable.","Les libellés d’appartenance sont indisponibles."),locale.." unavailable help: "..off.help:GetText())
    -- The Changelog achievement line and the change log entry name the tab and the labels as the UI shows them.
    check(p.L("Open the Changelog to find out.")==said(p,locale,"Open the Changelog to find out.","Ouvrir les nouveautés pour le découvrir."),locale.." Changelog achievement line")
    -- By version, not position: each release adds an entry at the top.
    local entry
    for _,e in ipairs(p.Changelog.entries) do if e.version=="1.0.0" then entry=e end end
    local all={}
    for _,section in ipairs(entry.sections) do for _,line in ipairs(fr and section.fr or section.en) do all[#all+1]=line end end
    local lines=table.concat(all,"\n")
    check(lines:find(fr and "La ligne ami ou sur liste noire du tooltip" or "Friend or Blacklisted tooltip line",1,true),locale.." change log names the tooltip labels as shown")
end

-- Editor: no "(required)", a light "optional" tag, a name hint and the add-entry subtitle.
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local fr=locale=="frFR"
    local p=setup(locale)
    local S=p.Shell
    local function shown(text,frame)
        for _,child in ipairs((frame or S.editor.controls.form).children) do
            if child.kind=="FontString" and child:IsVisible() and child:GetText()==text then return child end
            local found=shown(text,child); if found then return found end
        end
    end
    local c=S.editor.controls
    S.addButton:Click()
    check(c.nameLabel:GetText()==said(p,locale,"Character name","Nom du personnage"),locale.." name label: "..c.nameLabel:GetText())
    check(shown(said(p,locale,"Full name as shown in game","Nom complet tel qu’affiché en jeu")),locale.." name hint")
    check(shown(said(p,locale,"optional","facultatif")),locale.." optional tag on the note")
    check(not c.nameLabel:GetText():find("required",1,true) and not c.nameLabel:GetText():find("requis",1,true),locale.." no required tag")
    check(c.formHint:GetText()=="",locale.." Friends editor has no subtitle: "..c.formHint:GetText())
    local tags=0
    local function count(frame) for _,child in ipairs(frame.children) do if child.kind=="FontString" and child:IsVisible() and child:GetText()==said(p,locale,"optional","facultatif") then tags=tags+1 end; count(child) end end
    count(c.form)
    check(tags==2,locale.." Role and Note both carry the optional tag: "..tags)
    check(not shown(fr and "Facultatif. Sélectionnez à nouveau pour effacer." or "Optional. Select again to clear."),locale.." old Role help is gone")
    c.roleOptions.HEALER:Click(); check(c.roleOptions.HEALER.selected,locale.." Role selects")
    c.roleOptions.HEALER:Click(); check(not c.roleOptions.HEALER.selected,locale.." selecting again still clears the Role")
    c.formCancel:Click()
    S.SetSection("blacklist"); S.addButton:Click()
    check(c.nameLabel:GetText()==said(p,locale,"Character name","Nom du personnage"),locale.." Blacklist name label")
    check(c.formHint:GetText()==said(p,locale,"Flags this character in tooltips and alerts.","Signale ce personnage dans les tooltips et les alertes."),
        locale.." Add entry subtitle: "..c.formHint:GetText())
    check(shown(said(p,locale,"Personal note","Note personnelle")) and shown(said(p,locale,"optional","facultatif")),locale.." note label with its tag")
    c.formCancel:Click()
    S.SetSection("friend"); S.addButton:Click()
    check(c.formHint:GetText()=="",locale.." no stale Blacklist subtitle after switching to the Friends editor: "..c.formHint:GetText())
    c.formCancel:Click()
end

-- Delete dialog: the name sits in a title that wraps; the body says what happens; the button names the entry.
for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local fr=locale=="frFR"
    local p=setup(locale)
    local S,A=p.Shell,p.manual
    local function plain(text) return (text:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")) end
    local ari=friend(p,"Al Bo")
    S.Select(ari); S.rows[1].deleteButton:Click()
    check(plain(S.deleteHeading:GetText())==(fr and "Supprimer Al Bo\194\160?" or p.L("Delete %s?","Al Bo")),locale.." Friends title: "..S.deleteHeading:GetText())
    check(S.deleteMessage:GetText()==said(p,locale,"Removed from your friends list.","Retiré de votre liste d’amis."),locale.." Friends body")
    check(S.deleteConfirm.label:GetText()==said(p,locale,"Delete","Supprimer"),locale.." Friends button")
    check(S.deleteHeading:GetHeight()==24 and S.deleteDialog:GetHeight()==180,locale.." a short title keeps the one-line dialog")
    local oneLine=S.deleteDialog:GetHeight()
    S.deleteCancel:Click()
    local long=friend(p,"Alexandrianna Winterweaverton"); S.Select(long)
    for _,row in ipairs(S.rows) do if row.record and row.record.id==long.id then row.deleteButton:Click() end end
    local heading=S.deleteHeading
    check(S.deleteDialog:IsShown() and plain(heading:GetText()):find("Alexandrianna Winterweaverton",1,true),locale.." long name in the title")
    check(heading:GetHeight()>24 and heading:GetHeight()<=2*math.ceil(16*1.3),locale.." a long title wraps to two lines: "..heading:GetHeight())
    local _,_,bodyY=S.deleteMessage:GetPoint()
    check(-bodyY>=19+heading:GetHeight() and S.deleteDialog:GetHeight()>oneLine,locale.." the body sits below the wrapped title and the dialog grows")
    S.deleteCancel:Click()
    S.SetSection("blacklist")
    check(A.save(nil,"blacklist","Bo Blocked","",nil,{"spam"}),"saved a Blacklist entry")
    A.refresh(); S.Refresh()
    S.rows[1].deleteButton:Click()
    check(plain(S.deleteHeading:GetText())==(fr and "Supprimer Bo Blocked\194\160?" or p.L("Delete %s?","Bo Blocked")),locale.." Personal title")
    check(S.deleteMessage:GetText()==said(p,locale,"Its encounters stay for 30 days.","Ses rencontres restent 30 jours."),locale.." Personal body")
    check(S.deleteConfirm.label:GetText()==said(p,locale,"Delete","Supprimer"),locale.." Personal button")
    check(S.deleteConfirm:GetWidth()>=S.deleteConfirm.label:GetStringWidth()+32 and S.deleteConfirm:IsShown(),locale.." the confirm button fits its label")
    S.deleteCancel:Click()
end

-- Delete dialog: a pipe in a name shows literally, the class color rounds, the button keeps a 100 floor, and the error state reads in the class color.
do
    local p,_,e=setup("enUS")
    local S,A=p.Shell,p.manual
    local ari=friend(p,"Ab|r Cd|c")
    S.Select(ari); S.rows[1].deleteButton:Click()
    check(S.deleteHeading:GetText():find("Ab||r Cd||c",1,true),"a Friends name escapes its pipes in the title: "..S.deleteHeading:GetText())
    S.deleteCancel:Click()
    S.rows[1].deleteButton:Click()
    check(S.deleteConfirm:GetWidth()==math.max(100,math.ceil(S.deleteConfirm.label:GetUnboundedStringWidth())+32+16+7),"the confirm width is its icon + label + 32 with a 100 floor: "..S.deleteConfirm:GetWidth())
    S.deleteCancel:Click()
    e.C_ClassColor={GetClassColor=function() return {r=.6666,g=.8666,b=.9333} end}
    S.SetSection("blacklist")
    check(A.save(nil,"blacklist","Bo Blocked","",nil,{"spam"}),"saved a Blacklist entry")
    A.refresh()
    for _,record in ipairs(A.records) do if record.fullName=="Bo Blocked" then record.blacklistSavedClass="MAGE" end end
    S.Refresh()
    S.rows[1].deleteButton:Click()
    check(S.deleteHeading:GetText():find("|cffaaddee",1,true),"the class color rounds in the title: "..S.deleteHeading:GetText())
    check(select(2,S.deleteMessage:GetFont())==14 and colored(S.deleteMessage,p.colors.muted),"the confirm body is body size and muted")
    S.deleteCancel:Click()
    p.db.skipDeleteConfirmation=true
    A.delete=function() return false,"Record changed." end
    S.rows[1].deleteButton:Click()
    check(S.deleteHeading:GetText()=="Could not delete entry" and S.deleteMessage:GetText()=="Bo Blocked","the error state names the entry")
    check(select(2,S.deleteMessage:GetFont())==14,"the error state body keeps the body role, so the font never changes: "..tostring(select(2,S.deleteMessage:GetFont())))
    check(colored(S.deleteMessage,{.6666,.8666,.9333}),"the error state body keeps the class color")
    check(S.deleteCancel.label:GetText()=="Close" and not S.deleteConfirm:IsShown(),"the error state button reads Close, Delete is hidden")
    S.deleteCancel:Click()
    p.db.skipDeleteConfirmation=false
    S.rows[1].deleteButton:Click()
    check(S.deleteCancel.label:GetText()=="Cancel" and S.deleteConfirm:IsShown(),"the next normal open reads Cancel with Delete shown")
    S.deleteCancel:Click()
    local fp=setup("frFR")
    local FS=fp.Shell
    FS.Select(friend(fp,"Al Bo")); fp.db.skipDeleteConfirmation=true
    fp.manual.delete=function() return false,"Record changed." end
    FS.rows[1].deleteButton:Click()
    check(FS.deleteCancel.label:GetText()=="Fermer","the French error state button reads Fermer")
    FS.deleteCancel:Click(); fp.db.skipDeleteConfirmation=false
    FS.rows[1].deleteButton:Click()
    check(FS.deleteCancel.label:GetText()=="Annuler","the French normal open reads Annuler")
end

-- Copy dialog hint.
do
    local p,s=setup("enUS")
    local S=p.Shell
    local hint
    for _,node in ipairs(s.nodes) do
        if node.parent==S.copyDialog and node.GetText and node:GetText()=="The name is selected. Copy it with your system shortcut." then hint=node end
    end
    check(hint~=nil,"copy dialog hint names no key")
    local function closeOf(dialog)
        for _,node in ipairs(dialog.children) do
            if node.kind=="Button" and node.label and node.label:GetText()==p.L("Close") then return node end
        end
    end
    local close=closeOf(S.copyDialog)
    check(close~=nil and close:GetHeight()==32,"copy dialog Close button found")
    local function gap(dialog,hintLabel)
        local hintBottom=-hintLabel.points[1][3]+hintLabel:GetStringHeight()
        local closeTop=dialog:GetHeight()-close.points[1][3]-close:GetHeight()
        return closeTop-hintBottom
    end
    check(hint:GetWidth()==408,"copy hint spans the dialog minus its margins: "..tostring(hint:GetWidth()))
    check(hint.SetWordWrapArgs and hint.SetWordWrapArgs[1]==true,"copy hint wraps")
    check(hint.justifyH=="LEFT" and hint.justifyV=="TOP","copy hint is left-justified and top-aligned")
    S.copyDialog:Show()
    check(S.copyDialog:GetHeight()==206,"a one-line hint keeps the dialog height: "..S.copyDialog:GetHeight())
    check(gap(S.copyDialog,hint)>=12,"a one-line hint clears Close")
    S.copyDialog:Hide()
    local oneLine=hint:GetStringHeight()
    hint.GetStringHeight=function() return oneLine*2 end
    S.copyDialog:Show()
    check(S.copyDialog:GetHeight()==189+oneLine*2,"a two-line hint grows the dialog: "..S.copyDialog:GetHeight())
    check(gap(S.copyDialog,hint)>=12,"a two-line hint stays above Close")
    S.copyDialog:Hide()
    hint.GetStringHeight=function() return 10 end
    S.copyDialog:Show()
    check(S.copyDialog:GetHeight()==206,"a short hint keeps the 206 floor: "..S.copyDialog:GetHeight())
    S.copyDialog:Hide()
    hint.GetStringHeight=function() return 26.4 end
    S.copyDialog:Show()
    check(S.copyDialog:GetHeight()==189+27,"a fractional hint height rounds up to whole pixels: "..S.copyDialog:GetHeight())
    S.copyDialog:Hide()
    local fr=select(1,setup("frFR"))
    check(fr.L("The name is selected. Copy it with your system shortcut.")=="Le nom est sélectionné. Copiez-le avec le raccourci de votre système.","French copy hint")
end

print(("RESULT panel-wording %d passed"):format(checks))
