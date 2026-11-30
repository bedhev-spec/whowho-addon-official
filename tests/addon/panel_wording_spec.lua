-- Panel wording: Friends detail labels, relative dates, plain check results, copy hint.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local checks=0
local function check(ok,message) assert(ok,message); checks=checks+1 end

local NOW=os.time{year=2026,month=11,day=30,hour=14,min=0}
local function stamp(day,hour,min) return os.time{year=2026,month=11,day=day,hour=hour,min=min} end

local function setup(locale)
    local config={region=3,time=NOW}
    local p,s,e=H.fresh(root,nil,nil,config)
    e.GetLocale=function() return locale end
    e.date=function(format,at) return os.date(format,at) end
    e.InCombatLockdown=function() return false end
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return 0 end
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    return p,s,e,config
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
for _,locale in ipairs({"enUS","frFR"}) do
    local fr=locale=="frFR"
    local p,_,_,config=setup(locale)
    local S,A,d=p.Shell,p.manual,p.Shell.detail
    local ari=friend(p,"Ari North"); S.Select(ari)
    check(d.heading:GetText()==(fr and "Statut" or "Status"),locale.." Status label: "..d.heading:GetText())
    check(d.attemptLabel:GetText()==(fr and "Vérifié" or "Checked"),locale.." Checked label: "..d.attemptLabel:GetText())
    check(d.observation:GetText()==(fr and "Jamais" or "Never"),locale.." Last seen without a sighting: "..d.observation:GetText())
    check(d.attempt:GetText()==(fr and "Non vérifié" or "Not checked"),locale.." no check yet")
    local today,yesterday,older=(fr and "Aujourd'hui " or "Today "),(fr and "Hier " or "Yesterday "),"20/11/2026 09:05"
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
local hints={}
for _,message in ipairs({"No target selected.","Non-player target skipped.","Target the selected saved Friend and check again."}) do
    hints[#hints+1]={message,"Target this friend, then check again."}
end
hints[#hints+1]={"Close the Who tab before checking this Friend.","Close the Who tab, then check again."}
hints[#hints+1]={"Checks paused during combat.","Checks pause during combat. Try again after combat."}
for _,message in ipairs({"Group data unavailable for this Friend.","Party data unavailable for this Friend.",
    "Raid data unavailable for this Friend.","Guild data unavailable for this Friend.","Guild data not ready for this Friend.",
    "Recent Allies data unavailable for this Friend.","Group identity unavailable.","Guild identity unavailable.",
    "Target unavailable or unreadable.","Target identity safety unavailable.","Target identity unavailable.",
    "Combat status unavailable.","Region changed or unavailable.","Target check unavailable: time unreadable.",
    "Target check unavailable; try again.","Who check unavailable.","Who could not register its chat filter.",
    "Who could not start its timer."}) do
    hints[#hints+1]={message,"The game gave no readable answer. Try again in a moment, or target this friend."}
end
local plainAlready={"Checking Who…","Who is cooling down. Try again shortly.","Who unavailable for the other faction.",
    "Who is unavailable during combat.","Seen nearby in the last 5 minutes.","Who check ended on world exit.",
    "Who result became unavailable.","Target check already in progress.","Resolve the draft before checking status."}

for _,locale in ipairs({"enUS","frFR"}) do
    local fr=locale=="frFR"
    local p,s,e=setup(locale)
    local S,A,d,rows=p.Shell,p.manual,p.Shell.detail,p.RosterRows
    local ari=friend(p,"Ari North")
    local function attempt(message)
        A.targetCheck.attempts[ari.id]={id=ari.id,region=3,name="Ari North",guid=ari.guid,message=message,observed=false,warning=false}
        local record=reselect(p,ari)
        check(record.attempt==message,"the attempt reaches the record: "..message)
    end
    for _,pair in ipairs(texts) do
        local text,hint=rows.CheckResult(pair[1])
        check(text==pair[2] and hint==nil,"plain text for "..pair[1].." got "..tostring(text))
        if fr then check(p.L(pair[2])~=pair[2],"French text for "..pair[2]) end
        attempt(pair[1])
        check(d.attempt:GetText()==p.L(pair[2]) and not d.attemptHover:IsShown(),locale.." detail shows "..pair[2])
    end
    for _,pair in ipairs(hints) do
        local text,hint=rows.CheckResult(pair[1])
        check(text=="Not checked" and hint==pair[2],"no-data result for "..pair[1].." got "..tostring(text))
        if fr then check(p.L(pair[2])~=pair[2],"French how-to for "..pair[2]) end
        attempt(pair[1])
        check(d.attempt:GetText()==p.L("Not checked"),locale.." detail reads Not checked for "..pair[1])
        check(d.attemptHover:IsShown(),"the Checked row has a tooltip for "..pair[1])
        s:fire(d.attemptHover,"OnEnter")
        check(e.GameTooltip:IsShown() and e.GameTooltip:GetText()==p.L(pair[2]),locale.." tooltip carries the how-to for "..pair[1])
        s:fire(d.attemptHover,"OnLeave")
        check(not e.GameTooltip:IsShown(),"the Checked tooltip closes")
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
    S.Select(nil)
    check(not d.attemptHover:IsShown(),"an empty pane has no Checked tooltip")
    -- The Check status footer shows the how-to for no-data results and plain text for a found target.
    S.Select(reselect(p,ari))
    S.checkStatus:Click()
    check(S.footer:GetText()==p.L("The game gave no readable answer. Try again in a moment, or target this friend."),
        locale.." footer how-to: "..tostring(S.footer:GetText()))
    check(d.attempt:GetText()==p.L("Not checked"),"the Checked value reads Not checked")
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
    local fr=select(1,setup("frFR"))
    check(fr.L("The name is selected. Copy it with your system shortcut.")=="Le nom est sélectionné. Copiez-le avec le raccourci de votre système.","French copy hint")
end

print(("RESULT panel-wording %d passed"):format(checks))
