-- The Guild page is marked painted (and the holder count seen) only after the paint finished: a throw midway leaves the
-- next class-only signal to repaint it. Simulated widgets; this does not establish in-game behavior.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local p,s,e=H.fresh(root,nil,{1280,800},{region=3,time=100})
e.GetLocale=function() return "enUS" end
e.UnitExists=function() return false end
e.GetNumGroupMembers=function() return 0 end
e.C_FriendList={}
e.C_Timer={}
e.InCombatLockdown=function() return false end
e.C_ClassColor={GetClassColor=function(token)
    if token=="MAGE" then return {r=.4,g=.8,b=1} end
end}
s:event("ADDON_LOADED","WhoWho")
local state={entries={{name="Aa Bb",reasonIds={"spam"}}}}
p.GuildBlacklist={
    canShareNote=assert(p.GuildBlacklist.canShareNote),
    context=function() return "tok","ready","read:g" end,
    list=function() return state.entries end,
    peerCount=function() return 2 end,
    requestSync=function() end,
}
p.Toggle()
local S=p.Shell
S.nav.guildBlacklist:Click()
local function red(name)
    for _,row in ipairs(S.rows) do
        if row.record and row.record.fullName==name and row:IsVisible() then return row.name.textColor[1] end
    end
end
local errors={}
s.errorHandler=function(err) errors[#errors+1]=tostring(err) end

-- A class arrives and the repaint throws midway: the next class-only signal repaints the page.
local plain=red("Aa Bb")
check(plain~=nil and plain~=.4,"setup: the row is plain: "..tostring(plain))
e.WhowhoEncounterDB.guildClasses["3:"..p.GuildBlacklistName.Key("Aa Bb")]={class="MAGE",guid="g1",at=100}
local render=S.RenderRecord
S.RenderRecord=function() error("boom",0) end
p.Signals.emit("guildClassChanged")
S.RenderRecord=render
check(#errors>=1,"the throw was reported")
p.Signals.emit("guildClassChanged")
check(red("Aa Bb")==.4,"the next class signal repaints the row in its class colour")

-- A paint that throws with the same rows (nothing to tell it from the last one) is also repainted by the next signal.
do
    S.RenderRecord=function() error("boom",0) end
    pcall(S.Refresh)
    S.RenderRecord=render
    local paints,refresh=0,S.Refresh
    S.Refresh=function(...) paints=paints+1; return refresh(...) end
    p.Signals.emit("guildClassChanged")
    S.Refresh=refresh
    check(paints==1,"a half-painted page is repainted though its rows did not change")
    p.Signals.emit("guildClassChanged")
end

-- A sighting tick whose holder check throws is retried, not skipped as seen.
local ledger=p.manual.encounterLedger
local holders=ledger.holderChanges
local actions=p.GuildBlacklistActions
local records,reads,fail=actions.records,0,true
ledger.holderChanges=function() return 7 end
actions.records=function(...)
    reads=reads+1
    if fail then fail=false; error("boom",0) end
    return records(...)
end
pcall(S.RefreshGuildClasses,true)
local first=reads
S.RefreshGuildClasses(true)
check(first==1 and reads==2,"a holder check that threw is read again for the same count")
S.RefreshGuildClasses(true)
check(reads==2,"and once it finished the same count is skipped")
actions.records,ledger.holderChanges=records,holders

-- A holder check whose repaint throws is retried: the count is stored only after the repaint finished.
do
    local seen=0
    actions.records=function(...) seen=seen+1; return records(...) end
    ledger.holderChanges=function() return 8 end
    state.entries[#state.entries+1]={name="Cc Dd",reasonIds={"spam"}}
    S.RenderRecord=function() error("boom",0) end
    pcall(S.RefreshGuildClasses,true)
    local first=seen
    pcall(S.RefreshGuildClasses,true)
    check(first>=1 and seen>first,"a holder check whose repaint threw is read again for the same count")
    S.RenderRecord=render
    S.RefreshGuildClasses(true)
    local finished=seen
    check(finished>first,"the call that repaints reads the rows")
    S.RefreshGuildClasses(true)
    check(seen==finished,"and once its repaint finished the same count is skipped")
    actions.records,ledger.holderChanges=records,holders
end

-- A paint whose last steps throw is not marked: the next signal repaints it.
do
    state.entries[#state.entries+1]={name="Ee Ff",reasonIds={"spam"}}
    local name=S.editor.RefreshNameColor
    S.editor.RefreshNameColor=function() error("boom",0) end
    -- Called directly: a handler that throws twice backs off and would skip the next signal.
    pcall(S.RefreshGuildClasses)
    S.editor.RefreshNameColor=name
    local paints,refresh=0,S.Refresh
    S.Refresh=function(...) paints=paints+1; return refresh(...) end
    p.Signals.emit("guildClassChanged")
    S.Refresh=refresh
    check(paints==1,"a paint that threw in its last steps is repainted by the next signal")
end

-- A paint that finishes after a newer one started leaves the newer paint's mark (the rows changed in between).
do
    local name=S.editor.RefreshNameColor
    local nested=false
    S.editor.RefreshNameColor=function(...)
        if not nested then
            nested=true
            state.entries[#state.entries+1]={name="Gg Hh",reasonIds={"spam"}}
            S.Refresh()
        end
        return name(...)
    end
    S.Refresh()
    S.editor.RefreshNameColor=name
    local paints,refresh=0,S.Refresh
    S.Refresh=function(...) paints=paints+1; return refresh(...) end
    p.Signals.emit("guildClassChanged")
    S.Refresh=refresh
    check(nested and paints==0,"a finished older paint does not overwrite the newer paint's mark")
end

check(s.forbiddenCalls==0,"no forbidden call")
print("RESULT guild_paint_marks "..count.." passed")
