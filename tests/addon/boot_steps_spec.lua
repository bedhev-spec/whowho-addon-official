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
    {"manual.refresh",function(q) return q.manual end,"refresh"},
    {"installSightings",function(q) return q.BlacklistBanner end,"installSightings"},
    {"playerEvidence.install",function(q) return q.manual.playerEvidence end,"install"},
    {"playerMenu.install",function(q) return q.manual.playerMenu end,"install"},
    {"playerTooltip.install",function(q) return q.manual.playerTooltip end,"install"},
    {"chatMute.install",function(q) return q.manual.chatMute end,"install"},
    {"GuildBlacklist.install",function(q) return q.GuildBlacklist end,"install"},
    {"GuildLeaderboard.install",function(q) return q.GuildLeaderboard end,"install"},
    {"whoLookup.install",function(q) return q.manual.whoLookup end,"install"},
    {"invite.install",function(q) return q.manual.invite end,"install"},
    {"setAutomaticTarget",function(q) return q.manual end,"setAutomaticTarget"},
    {"setAutomaticMouseover",function(q) return q.manual end,"setAutomaticMouseover"},
    {"setAutomaticNameplates",function(q) return q.manual end,"setAutomaticNameplates"},
    {"RelogCycle.start",function(q) return q.RelogCycle end,"start"},
    {"Launcher.Create",function(q) return q.Launcher end,"Create"},
    {"friendGroup.install",function(q) return q.manual.friendGroup end,"install"},
    {"groupRecorder.install",function(q) return q.manual.groupRecorder end,"install"},
    {"NewLookNotice.start",function(q) return q.NewLookNotice end,"start"},
    {"AchievementBanner.install",function(q) return q.AchievementBanner end,"install"},
    {"SaveReminder.install",function(q) return q.SaveReminder end,"install"},
    {"LfgHighlight.install",function(q) return q.LfgHighlight end,"install"},
    {"MailSuggest.install",function(q) return q.MailSuggest end,"install"},
}

-- skip: a frame that is not the loader (the group browser waiter listens to ADDON_LOADED until Blizzard's browser loads).
local function registered(s,event,skip,skip2)
    for _,node in ipairs(s.nodes) do if node.events[event] and node~=skip and node~=skip2 then return true end end
    return false
end

-- A module that failed to load is nil: the table holding it, per step (the others lose the function itself).
-- RelogCycle stays: the event dispatcher reads it at load time, so it cannot be missing at boot.
local holders={
    ["playerEvidence.install"]={function(q) return q.manual end,"playerEvidence"},
    ["playerMenu.install"]={function(q) return q.manual end,"playerMenu"},
    ["playerTooltip.install"]={function(q) return q.manual end,"playerTooltip"},
    ["chatMute.install"]={function(q) return q.manual end,"chatMute"},
    ["GuildBlacklist.install"]={function(q) return q end,"GuildBlacklist"},
    ["GuildLeaderboard.install"]={function(q) return q end,"GuildLeaderboard"},
    ["Launcher.Create"]={function(q) return q end,"Launcher"},
    ["friendGroup.install"]={function(q) return q.manual end,"friendGroup"},
    ["groupRecorder.install"]={function(q) return q.manual end,"groupRecorder"},
    ["NewLookNotice.start"]={function(q) return q end,"NewLookNotice"},
    ["AchievementBanner.install"]={function(q) return q end,"AchievementBanner"},
    ["SaveReminder.install"]={function(q) return q end,"SaveReminder"},
    ["LfgHighlight.install"]={function(q) return q end,"LfgHighlight"},
    ["MailSuggest.install"]={function(q) return q end,"MailSuggest"},
}

-- One login. throws: names of the steps that raise "boom <name>" instead of running.
-- missing: names of the steps whose module (or function) is nil.
-- opts.plates: the client has the nameplate API. opts.setup(q): runs before the steps are wrapped.
local function boot(throws,missing,opts)
    local config={region=3,time=100}
    local q,s,e=H.fresh(root,nil,nil,config)
    local rig={q=q,s=s,e=e,config=config,reports={},ran={},first={},order={},flushes=0}
    if opts and opts.plates then e.C_NamePlate={GetNamePlateForUnit=function() end,GetNamePlates=function() return {} end} end
    if opts and opts.setup then opts.setup(q,e) end
    for _,node in ipairs(s.nodes) do if node.events.ADDON_LOADED then rig.loader=node end end
    s.errorHandler=function(err) rig.reports[#rig.reports+1]=err end
    local owners={}
    for i,step in ipairs(steps) do owners[i]=step[2](q) end
    for i,step in ipairs(steps) do
        local name,owner,key=step[1],owners[i],step[3]
        local real=owner[key]
        owner[key]=function(...)
            rig.ran[name]=(rig.ran[name] or 0)+1
            rig.first[name]=...
            rig.order[#rig.order+1]=name
            if throws and throws[name] then error("boom "..name,0) end
            return real(...)
        end
    end
    for i,step in ipairs(steps) do
        local name=step[1]
        if missing and missing[name] then
            local holder=holders[name]
            if holder then holder[1](q)[holder[2]]=nil else owners[i][step[3]]=nil end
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
        {"minimap button",q.Launcher~=nil and q.Launcher.button~=nil,"Launcher.Create"},
        {"Fellowship listener",q.manual.friendGroup~=nil and q.manual.friendGroup.frame~=nil,"friendGroup.install"},
        {"save reminder clock",e.WhowhoSaveReminderClock~=nil,"SaveReminder.install"},
        {"achievements swept",earned~=nil and earned.earned["whowho.new-chapter"]~=nil},
        {"logout flush registered",registered(s,"PLAYER_LOGOUT")},
        {"automatic target",q.manual.automaticTargetEnabled(),"setAutomaticTarget"},
        {"automatic mouseover",q.manual.automaticMouseoverEnabled(),"setAutomaticMouseover"},
        {"automatic nameplates",q.manual.automaticNameplatesEnabled(),"setAutomaticNameplates"},
        {"loader done",not registered(s,"ADDON_LOADED",q.LfgHighlight and q.LfgHighlight.frame,q.MailSuggest and q.MailSuggest.frame)},
        {"initialized",q.initialized==true},
        {"saved variable is P.db",q.db==e.WhowhoPreviewDB},
        {"group recorder listener",q.manual.groupRecorder~=nil and q.manual.groupRecorder.frame~=nil,"groupRecorder.install"},
    }
end

local clean=boot()
check(clean.ok and #clean.reports==0,"a clean boot raises and reports nothing")
local baseline=facts(clean)
check(baseline[1][2] and baseline[2][2] and baseline[3][2] and baseline[4][2] and baseline[5][2] and baseline[6][2],
    "fixture: a clean boot builds the button, the Fellowship, the reminder, sweeps and registers the logout flush")
for _,step in ipairs(steps) do check(clean.ran[step[1]]==1,"fixture: a clean boot runs "..step[1].." once") end
-- The order is the contract: a swap of any two steps changes it.
do
    local expected={}
    for i,step in ipairs(steps) do expected[i]=step[1] end
    check(table.concat(clean.order,",")==table.concat(expected,","),"a clean boot runs the steps in order (got "..table.concat(clean.order,",")..")")
end
for _,name in ipairs({"setAutomaticTarget","setAutomaticMouseover","setAutomaticNameplates","RelogCycle.start"}) do
    check(clean.first[name]==true,"a clean boot passes true to "..name)
end

-- Follow-up on a booted session: the window, a Friend add and a setting all work, with no new report.
-- skip: follow-ups the missing module itself breaks later (the Friend add reads playerEvidence, the window the
-- others, a save marks SaveReminder).
local function usable(rig,label,skip)
    local q,e=rig.q,rig.e
    local before=#rig.reports
    if not (skip and skip.window) then
        check(pcall(q.Toggle) and q.Shell.window and q.Shell.window:IsShown(),label..": /wwpreview opens the window")
    end
    if not (skip and skip.add) then
        local record=q.manual.save(nil,"friend","Ari North","",nil)
        check(record and q.manual.store.get(record.id),label..": a Friend add saves")
    end
    q.manual.alertSound.setVolume(55)
    check(e.WhowhoPreviewDB.alertSoundVolume==55,label..": a setting change reaches the saved variable")
    rig.s:event("PLAYER_LOGOUT")
    check(rig.flushes==1,label..": the logout flush runs")
    if not (skip and skip.reports) then check(#rig.reports==before,label..": the follow-up raises no new report") end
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

-- A module that failed to load: reported once, every later step still runs.
-- The leaderboard alone is silent: an update applied with /reload leaves it out.
local function absent(missing,label)
    local rig=boot(nil,missing)
    local n=0
    for name in pairs(missing) do if name~="GuildLeaderboard.install" then n=n+1 end end
    check(rig.ok,label..": a missing module does not fail the boot event")
    -- Without the banner module the achievement listen hookup fails too; the engine reports that failure as well.
    if missing["AchievementBanner.install"] then n=n+1 end
    check(#rig.reports==n,label..": reported once per missing module (got "..#rig.reports..")")
    for _,other in ipairs(steps) do
        check(rig.ran[other[1]]==(not missing[other[1]] and 1 or nil),label..": "..other[1].." ran as expected")
    end
    for i,fact in ipairs(facts(rig)) do
        if not (fact[3] and missing[fact[3]]) then check(fact[2]==baseline[i][2],label..": "..fact[1].." matches a clean boot") end
    end
    check(rig.q.initialized and rig.q.db==rig.e.WhowhoPreviewDB,label..": the boot finished")
    usable(rig,label,{add=missing["playerEvidence.install"],window=missing["playerTooltip.install"] or missing["chatMute.install"],reports=missing["SaveReminder.install"]})
end
for _,step in ipairs(steps) do absent({[step[1]]=true},"missing "..step[1]) end
do
    local all={}
    for _,step in ipairs(steps) do all[step[1]]=true end
    absent(all,"everything missing")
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

-- The scale clamp lives in Layout: a throwing or missing clamp is reported once, the boot and alerts go on,
-- and the saved scale is kept as it was.
for _,case in ipairs({
    {"throwing clamp",function(q) q.ClampScale=function() error("boom clamp",0) end end,"boom clamp"},
    {"missing clamp",function(q) q.ClampScale=nil end},
}) do
    local label,breakClamp,message=case[1],case[2],case[3]
    local rig=boot(nil,nil,{setup=function(q,e) e.WhowhoPreviewDB={scale=0.9}; breakClamp(q) end})
    check(rig.ok and rig.q.initialized and rig.q.db==rig.e.WhowhoPreviewDB,label..": the boot completes")
    check(#rig.reports==1 and (not message or rig.reports[1]==message),label..": reported once (got "..#rig.reports..")")
    for _,other in ipairs(steps) do check(rig.ran[other[1]]==1,label..": "..other[1].." ran once") end
    check(rig.q.BlacklistBanner.sightingsBookChanged~=nil,label..": the Blacklist alerts are installed")
    check(rig.e.WhowhoPreviewDB.scale==0.9,label..": the saved scale is unchanged")
    usable(rig,label)
end
do
    local rig=boot(nil,nil,{setup=function(_,e) e.WhowhoPreviewDB={scale=0.9} end})
    check(rig.ok and #rig.reports==0 and rig.e.WhowhoPreviewDB.scale==0.9,"fixture: a working clamp keeps an in-range saved scale")
end
-- A failed clamp must not leave a junk saved scale for the window and layout readers.
for _,junk in ipairs({{"text","abc"},{"NaN",0/0},{"infinite",math.huge},{"negative infinite",-math.huge}}) do
    local label=junk[1]
    local rig=boot(nil,nil,{setup=function(q,e) e.WhowhoPreviewDB={scale=junk[2]}; q.ClampScale=function() error("boom clamp",0) end end})
    check(rig.ok and rig.q.initialized and #rig.reports==1 and rig.reports[1]=="boom clamp",label..": failed clamp reported once (got "..#rig.reports..")")
    check(rig.e.WhowhoPreviewDB.scale==1,label..": the junk scale becomes 1")
    usable(rig,label.." scale")
end

-- A throwing Who install releases its world events like a refused one; the relog cycle still runs on them.
do
    local rig=boot({["whoLookup.install"]=true})
    local loader,s=rig.loader,rig.s
    check(rig.ok and #rig.reports==1 and rig.reports[1]=="boom whoLookup.install","the install error is reported once")
    check(not loader.events.PLAYER_LEAVING_WORLD and not loader.events.PLAYER_REGEN_DISABLED,"the Who world events are released")
    check(loader.events.PLAYER_ENTERING_WORLD,"fixture: the relog cycle holds PLAYER_ENTERING_WORLD itself")
    -- The one-time window takes a frame at world entry.
    rig.e.C_Timer={After=function() end}
    check(pcall(s.event,s,"PLAYER_ENTERING_WORLD",true,false) and loader.events.INITIAL_CLUBS_LOADED
        and not loader.events.PLAYER_ENTERING_WORLD,"PLAYER_ENTERING_WORLD raises nothing and starts the relog cycle, which releases it")
    check(#rig.reports==1,"no new report")
end

-- A throw inside an automatic setter's own hook: one report, the setting stays usable, later steps run.
-- hook: the sightings hook behind nameplateSettingChanged (reported by the signal). seed: reported by its step.
local plainPlates=boot(nil,nil,{plates=true})
check(plainPlates.q.manual.automaticNameplatesEnabled() and #plainPlates.reports==0,"fixture: with the nameplate API the setting turns on at boot")
for _,case in ipairs({
    {"hook","boom hook",function(q)
        local real=q.BlacklistBanner.installSightings
        q.BlacklistBanner.installSightings=function(...)
            real(...)
            q.BlacklistBanner.sightingsNameplatesChanged=function() error("boom hook",0) end
        end
    end,1},
    {"seed","boom seed",function(q) q.manual.nameplateCheck.seed=function() error("boom seed",0) end end,0},
}) do
    local label,message,setup,perToggle=case[1],case[2],case[3],case[4]
    local rig=boot(nil,nil,{plates=true,setup=setup})
    local A=rig.q.manual
    check(rig.ok and #rig.reports==1 and rig.reports[1]==message,label..": one report at boot (got "..#rig.reports..")")
    for _,other in ipairs(steps) do check(rig.ran[other[1]]==1,label..": "..other[1].." ran once") end
    for i,fact in ipairs(facts(rig)) do check(fact[2]==facts(plainPlates)[i][2],label..": "..fact[1].." matches a clean boot") end
    check(A.automaticNameplatesEnabled() and rig.e.WhowhoPreviewDB.automaticNameplates==true,label..": the setting stays on")
    -- Not locked: off and on again work; a hook failure is reported once per toggle, a seed failure re-raises to the caller.
    check(A.setAutomaticNameplates(false)==true and not A.automaticNameplatesEnabled(),label..": toggling off works")
    check(#rig.reports==1+perToggle,label..": the off toggle reports once at most (got "..#rig.reports..")")
    -- A handler that fails in a row backs off: the toggles are a second apart, as a player makes them.
    rig.config.time=rig.config.time+1
    local ok=pcall(A.setAutomaticNameplates,true)
    check(ok==(perToggle==1) and A.automaticNameplatesEnabled(),label..": toggling on takes effect")
    check(#rig.reports==1+2*perToggle,label..": the on toggle reports once at most (got "..#rig.reports..")")
    check(A.setAutomaticNameplates(false)==true and not A.automaticNameplatesEnabled(),label..": the setting is not locked")
    usable(rig,label)
end

print(("RESULT boot_steps %d passed"):format(count))
