-- Relog refresh cycle: after a login or reload, checks Guild and Recent Allies once each as their data becomes ready.
local P = WhowhoPreview
local RelogCycle = {}
-- Ports set by install: register/unregister client events; whoEnteringWorld() is read live (Who may own PLAYER_ENTERING_WORLD).
local register, unregister, whoEnteringWorld
-- The current run, or nil. A callback or nested event can stop and replace it, so each step re-checks it.
local relogCycle
local relogSources={"Guild","Recent Allies"}
local report=P.Signals.reporter()
local relogEvents={
    INITIAL_CLUBS_LOADED="Guild", CLUB_MEMBERS_UPDATED="Guild",
    RECENT_ALLIES_DATA_READY="Recent Allies", RECENT_ALLIES_CACHE_UPDATE="Recent Allies",
}
local function stopRelog()
    if not relogCycle then return end
    relogCycle=nil
    if not whoEnteringWorld() then unregister("PLAYER_ENTERING_WORLD") end
    unregister("PLAYER_REGEN_ENABLED")
    for event in pairs(relogEvents) do unregister(event) end
end
local function finishRelog(run,source)
    run.pending[source]=nil
    for event,provider in pairs(relogEvents) do
        if provider==source then unregister(event) end
    end
end
local function scanRelog(run)
    if run.scanning then run.wake=true; return end
    run.scanning=true
    local changed=false
    local failed={}
    -- A nested signal can wake the other provider once. A consumed snapshot is never retried.
    for _=1,2 do
        run.wake=false
        for _,source in ipairs(relogSources) do
            if relogCycle~=run then break end
            if run.pending[source] then
                local revision=run.revision[source]
                local ok,done,applied=pcall(P.manual.relogRefresh.attempt,source,function()
                    return relogCycle==run and run.revision[source]==revision
                end)
                if ok and applied then changed=true end
                -- A throwing attempt keeps the source pending for the next event; its report waits until the scan is released.
                if not ok then failed[#failed+1]={done} end
                if relogCycle==run and ok and done then finishRelog(run,source) end
            end
        end
        if not run.wake or relogCycle~=run then break end
    end
    run.scanning=false
    if relogCycle==run and not next(run.pending) then stopRelog() end
    if changed then
        -- A throwing repaint must not drop the failures collected above, nor the signal: each joins them.
        local ok,err=pcall(P.manual.refresh)
        if not ok then failed[#failed+1]={err} end
        ok,err=pcall(P.Signals.emit,"friendsChanged")
        if not ok then failed[#failed+1]={err} end
    end
    -- Last: with no client error handler the report raises, and nothing above is left half done.
    for _,failure in ipairs(failed) do report(failure[1]) end
end

-- ports: register(event) -> bool, unregister(event), whoEnteringWorld() -> truthy when Who holds PLAYER_ENTERING_WORLD.
-- Installed by Bootstrap so the A.* setting functions exist from the same moment as before.
function RelogCycle.install(ports)
    local A = P.manual
    register, unregister, whoEnteringWorld = ports.register, ports.unregister, ports.whoEnteringWorld
    function A.relogRefreshEnabled()
        return P.db.relogRefresh==true
    end
    function A.setRelogRefresh(value)
        if not A.store then return false end
        P.db.relogRefresh=value
        if not value then stopRelog() end
        return true
    end
end

-- Starts a run at boot when the saved setting is on and PLAYER_ENTERING_WORLD can be listened to.
function RelogCycle.start(enabled)
    if enabled and P.manual.setRelogRefresh(true) and (whoEnteringWorld() or register("PLAYER_ENTERING_WORLD")) then
        relogCycle={pending={Guild=true,["Recent Allies"]=true}, revision={Guild=0,["Recent Allies"]=0}}
    end
end

-- True for the provider events that mark a source ready.
function RelogCycle.handles(event)
    return relogEvents[event]~=nil
end

function RelogCycle.onEvent(event,initialLogin,reloadingUI)
    local run=relogCycle
    if not run then return end
    if event=="PLAYER_ENTERING_WORLD" then
        local readable=P.manual.nativeRead.readable
        if run.started or not (readable(initialLogin) and initialLogin==true
            or readable(reloadingUI) and reloadingUI==true) then return end
        if not whoEnteringWorld() then unregister(event) end
        for name in pairs(relogEvents) do
            if relogCycle~=run then return end
            register(name)
        end
        if relogCycle~=run then return end
        register("PLAYER_REGEN_ENABLED")
        if relogCycle~=run then return end
        run.started=true
    elseif run.started then
        -- A guildless character never becomes ready. Trust that only after clubs load, with no club ID.
        local native=P.manual.nativeRead
        if event=="INITIAL_CLUBS_LOADED" and native.read(IsInGuild)==false then
            -- Unreadable club: Guild stays pending, as for any source that is not ready; the API's own failure is not ours to report.
            local ok,club=pcall(native.member(C_Club,"GetGuildClubId"))
            if relogCycle~=run then return end
            if ok and native.readable(club) and club==nil then finishRelog(run,"Guild") end
        end
        local source=relogEvents[event]
        for _,provider in ipairs(relogSources) do
            if run.pending[provider] and (not source or source==provider) then
                run.revision[provider]=run.revision[provider]+1
            end
        end
    else return end
    scanRelog(run)
end

P.RelogCycle = RelogCycle
