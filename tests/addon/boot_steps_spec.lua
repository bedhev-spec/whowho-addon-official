-- Boot steps: after the commit point a failing step is reported once and every later step still runs.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

-- Every step P.Init runs after P.initialized=true, in order: {name, owner, key}.
local steps={
    {"installSightings",function(q) return q.BlacklistBanner end,"installSightings"},
    {"playerEvidence.install",function(q) return q.manual.playerEvidence end,"install"},
    {"playerMenu.install",function(q) return q.manual.playerMenu end,"install"},
    {"playerTooltip.install",function(q) return q.manual.playerTooltip end,"install"},
    {"chatMute.install",function(q) return q.manual.chatMute end,"install"},
    {"GuildBlacklist.install",function(q) return q.GuildBlacklist end,"install"},
    {"whoLookup.install",function(q) return q.manual.whoLookup end,"install"},
    {"invite.install",function(q) return q.manual.invite end,"install"},
    {"setAutomaticTarget",function(q) return q.manual end,"setAutomaticTarget"},
    {"setAutomaticMouseover",function(q) return q.manual end,"setAutomaticMouseover"},
    {"setAutomaticNameplates",function(q) return q.manual end,"setAutomaticNameplates"},
    {"RelogCycle.start",function(q) return q.RelogCycle end,"start"},
    {"Launcher.Create",function(q) return q.Launcher end,"Create"},
    {"friendGroup.install",function(q) return q.manual.friendGroup end,"install"},
    {"NewLookNotice.start",function(q) return q.NewLookNotice end,"start"},
    {"AchievementBanner.install",function(q) return q.AchievementBanner end,"install"},
    {"SaveReminder.install",function(q) return q.SaveReminder end,"install"},
}

local function registered(s,event)
    for _,node in ipairs(s.nodes) do if node.events[event] then return true end end
    return false
end

-- One login. throws: names of the steps that raise "boom <name>" instead of running.
local function boot(throws)
    local q,s,e=H.fresh(root,nil,nil,{region=3,time=100})
    local rig={q=q,s=s,e=e,reports={},ran={},flushes=0}
    s.errorHandler=function(err) rig.reports[#rig.reports+1]=err end
    for _,step in ipairs(steps) do
        local name,owner,key=step[1],step[2](q),step[3]
        local real=owner[key]
        owner[key]=function(...)
            rig.ran[name]=(rig.ran[name] or 0)+1
            if throws and throws[name] then error("boom "..name,0) end
            return real(...)
        end
    end
    q.manual.flushOnline=function() rig.flushes=rig.flushes+1 end
    rig.ok=pcall(s.event,s,"ADDON_LOADED","WhoWho")
    return rig
end

-- What the finished boot left behind. owner: the step whose own effect the fact is.
local function facts(rig)
    local q,s,e=rig.q,rig.s,rig.e
    local earned=e.WhowhoAchievementDB and e.WhowhoAchievementDB.regions and e.WhowhoAchievementDB.regions[3]
    return {
        {"minimap button",q.Launcher.button~=nil,"Launcher.Create"},
        {"Fellowship listener",q.manual.friendGroup.frame~=nil,"friendGroup.install"},
        {"save reminder clock",e.WhowhoSaveReminderClock~=nil,"SaveReminder.install"},
        {"achievements swept",earned~=nil and earned.earned["whowho.new-chapter"]~=nil},
        {"logout flush registered",registered(s,"PLAYER_LOGOUT")},
        {"automatic target",q.manual.automaticTargetEnabled(),"setAutomaticTarget"},
        {"automatic mouseover",q.manual.automaticMouseoverEnabled(),"setAutomaticMouseover"},
        {"automatic nameplates",q.manual.automaticNameplatesEnabled(),"setAutomaticNameplates"},
        {"loader done",not registered(s,"ADDON_LOADED")},
        {"initialized",q.initialized==true},
        {"saved variable is P.db",q.db==e.WhowhoPreviewDB},
    }
end

local clean=boot()
check(clean.ok and #clean.reports==0,"a clean boot raises and reports nothing")
local baseline=facts(clean)
check(baseline[1][2] and baseline[2][2] and baseline[3][2] and baseline[4][2] and baseline[5][2] and baseline[6][2],
    "fixture: a clean boot builds the button, the Fellowship, the reminder, sweeps and registers the logout flush")
for _,step in ipairs(steps) do check(clean.ran[step[1]]==1,"fixture: a clean boot runs "..step[1].." once") end

-- Follow-up on a booted session: the window, a Friend add and a setting all work, with no new report.
local function usable(rig,label)
    local q,e=rig.q,rig.e
    local before=#rig.reports
    check(pcall(q.Toggle) and q.Shell.window and q.Shell.window:IsShown(),label..": /wwpreview opens the window")
    local record=q.manual.save(nil,"friend","Ari North","",nil)
    check(record and q.manual.store.get(record.id),label..": a Friend add saves")
    q.manual.alertSound.setVolume(55)
    check(e.WhowhoPreviewDB.alertSoundVolume==55,label..": a setting change reaches the saved variable")
    rig.s:event("PLAYER_LOGOUT")
    check(rig.flushes==1,label..": the logout flush runs")
    check(#rig.reports==before,label..": the follow-up raises no new report")
end
usable(clean,"clean boot")

for _,step in ipairs(steps) do
    local name=step[1]
    local rig=boot({[name]=true})
    check(rig.ok,name..": a throwing step does not fail the boot event")
    check(#rig.reports==1 and rig.reports[1]=="boom "..name,name..": reported once with its message (got "..#rig.reports..")")
    for _,other in ipairs(steps) do
        check(rig.ran[other[1]]==1,name..": "..other[1].." ran once")
    end
    for i,fact in ipairs(facts(rig)) do
        if fact[3]~=name then check(fact[2]==baseline[i][2],name..": "..fact[1].." matches a clean boot") end
    end
    usable(rig,name)
end

-- Several steps fail in one boot: each is reported once, in order, and the rest still run.
do
    local rig=boot({installSightings=true,["Launcher.Create"]=true,["SaveReminder.install"]=true})
    check(rig.ok and #rig.reports==3,"three failing steps give three reports")
    check(rig.reports[1]=="boom installSightings" and rig.reports[2]=="boom Launcher.Create" and rig.reports[3]=="boom SaveReminder.install",
        "the reports follow the step order")
    check(rig.q.initialized and rig.q.manual.friendGroup.frame~=nil and rig.q.db==rig.e.WhowhoPreviewDB,"the other steps still ran")
    usable(rig,"three failures")
end
do
    local all={}
    for _,step in ipairs(steps) do all[step[1]]=true end
    local rig=boot(all)
    check(rig.ok and #rig.reports==#steps and rig.q.initialized and rig.q.db==rig.e.WhowhoPreviewDB,"every step failing still finishes the boot with one report each")
    check(rig.e.WhowhoAchievementDB~=nil,"the achievement sweep still ran")
    usable(rig,"all failing")
end

-- A throw before the commit point still aborts the boot unreported; the retry then finishes it.
do
    local q,s,e=H.fresh(root,nil,nil,{region=3,time=100})
    local reports,thrown={},false
    s.errorHandler=function(err) reports[#reports+1]=err end
    local init=q.manual.init
    q.manual.init=function(...) if not thrown then thrown=true; error("boom restore",0) end return init(...) end
    check(not pcall(s.event,s,"ADDON_LOADED","WhoWho") and thrown,"a throwing restore fails the first boot")
    check(#reports==0 and not q.initialized and registered(s,"ADDON_LOADED"),"a failed restore is not reported, boot is not marked done and the loader stays")
    check(pcall(q.Toggle) and q.initialized and q.db==e.WhowhoPreviewDB and #reports==0,"the retry finishes the boot")
    check(q.Launcher.button~=nil and e.WhowhoAchievementDB~=nil,"the retry runs every step")
end

print(("RESULT boot_steps %d passed"):format(count))
