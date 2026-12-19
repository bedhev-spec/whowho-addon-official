-- Shared helpers for the blacklist_banner_*_spec family; each spec builds its own instance and check count.
-- Helper bodies are unindented on purpose so they match their original text.
return function(root)
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,message)
    assert(value,message)
    count=count+1
end
local function visibleField(parent,match)
    for _,child in ipairs(parent.children or {}) do
        if child.kind=="FontString" and child:IsVisible() and match(child:GetText()) then return child end
        local result=visibleField(child,match)
        if result then return result end
    end
end

-- pad: the least width a tab adds to its caption; Settings tabs give padding up in compact (see Settings.lua). A strip on two lines restarts at the left, lower.
local function checkTabs(p,pane,captions,selected,pad,lines)
    pad=pad or 16
    lines=lines or 1
    local right,rowTop,firstLeft,rows=0,nil,nil,0
    for i,caption in ipairs(captions) do
        local field=assert(visibleField(pane,function(text) return text==caption end))
        local button=field:GetParent()
        local point,anchor,relative=field:GetPoint()
        local _,left,top=button:GetPoint()
        local weight=i==selected and "SemiBold" or "Regular"
        check(point=="CENTER" and anchor==button and relative=="CENTER" and not field:GetPoint(2)
            and field:GetWidth()==0 and field:GetHeight()==0 and field.SetWordWrapArgs[1]==false,
            caption.." uses a natural single-line label without a box that can clip its glyphs")
        check(button:GetWidth()>=math.ceil(field:GetUnboundedStringWidth())+pad and (left>=right and top==(rowTop or top) or left<right and top==(rowTop or 0)-40 and left==firstLeft)
            and left+button:GetWidth()<=pane:GetWidth()-24
            and field:GetFont()==p.media.."NotoSans-"..weight..".ttf"
            and button.underline:IsShown()==(i==selected),caption.." fits and reflects tab selection")
        if top~=rowTop then rows=rows+1 end
        firstLeft=firstLeft or left
        right,rowTop=left+button:GetWidth(),top
    end
    check(rows==lines,"the tab strip takes "..lines.." line(s), not "..rows)
end

local function upvalue(fn,key)
    for i=1,debug.getinfo(fn,"u").nups do
        local name,value=debug.getupvalue(fn,i)
        if name==key then return value end
    end
    error("missing upvalue: "..key)
end

local function fresh(preferences, unsupportedEvent, history, addressBook, prepare)
    local config={region=3,time=100,db=addressBook}
    local p,s,e=H.fresh(root,preferences,{484,800},config)
    e.WhowhoEncounterDB=history
    e.date=os.date
    local units, reads, combat={},0,false
    s.units=units
    s.region=function(value) config.region=value end
    s.combat=function(value) combat=value end
    s.reads=function() return reads end
    s.advance=function(elapsed) config.time=config.time+elapsed end
    e.GetTime=function() return config.time end
    e.GetServerTime=function() return math.floor(config.time) end
    e.InCombatLockdown=function() return combat end
    e.C_Timer={NewTimer=function() return {Cancel=function() end} end}
    e.UnitExists=function(unit) return units[unit]~=nil end
    e.UnitIsPlayer=function(unit) return units[unit] and units[unit].player~=false end
    e.UnitIsUnit=function(unit) return unit=="player" or units[unit] and units[unit].self==true or false end
    e.C_Secrets.ShouldUnitIdentityBeSecret=function(unit) return units[unit] and units[unit].restricted==true or false end
    e.GetUnitName=function(unit) reads=reads+1; return units[unit].name end
    e.UnitGUID=function(unit) reads=reads+1; return units[unit].guid end
    e.UnitClass=function() return nil end
    if unsupportedEvent then
        local create=e.CreateFrame
        e.CreateFrame=function(kind,name,parent,template)
            local frame=create(kind,name,parent,template)
            if kind=="Frame" and (not name and parent==e.UIParent or name=="WhowhoBlacklistLiveBanner") then
                local register=frame.RegisterEvent
                frame.RegisterEvent=function(self,event)
                    if event==unsupportedEvent then return false end
                    return register(self,event)
                end
            end
            return frame
        end
    end
    if type(prepare)=="function" then prepare(e) end
    s:event("ADDON_LOADED","WhoWho")
    local A=p.manual
    s.observer=nil
    for _,frame in ipairs(s.nodes) do
        if frame.events.PLAYER_LEAVING_WORLD and frame.parent==e.UIParent then s.observer=frame end
    end
    function s:tick(elapsed)
        config.time=config.time+elapsed
        local fn=self.observer and self.observer:IsVisible() and self.observer:GetScript("OnUpdate")
        if fn then fn(self.observer,elapsed) end
    end
    function s:set(token,name,guid,event)
        units[token]=name and {name=name,guid=guid} or nil
        if event then self:event(token=="target" and "PLAYER_TARGET_CHANGED" or "UPDATE_MOUSEOVER_UNIT") end
    end
    function s:add(name,guid,reasons,section,region)
        local record=assert(A.store.add({
            region=region or 3,fullName=name,guid=guid,identityState="resolved",
            membership=section or "blacklist",reasonIds=reasons or {"other"},note="Private example"
        },100))
        A.refresh()
        return record
    end
    return p,s,e,A
end

local function shown(frame) return frame and frame:IsShown() end
local function known(A, record)
    local current=A.store.get(record.id)
    return current and current.lastKnown or {}
end
local function knownClass(A, record)
    local class=known(A,record).class
    return class and class.value
end

local function gathering(names)
    local _,s,e,A=fresh()
    local sounds=0
    e.C_Sound={PlaySoundWithOptions=function() sounds=sounds+1 end}
    local list={}
    for i,name in ipairs(names) do list[i]=s:add(name,"g"..i) end
    s:set("target",list[1].fullName,list[1].guid,true)
    return s,e,A,list,e.WhowhoBlacklistLiveBanner,function() return sounds end
end
local function spot(s,record) s:set("mouseover",record.fullName,record.guid,true) end

local function guildWorld(history,prepare)
    local p,s,e,A=fresh(nil,nil,history,nil,prepare)
    local world={unsettled=false,listed={["Guild Person"]=true},classReads=0}
    e.UnitClass=function() world.classReads=world.classReads+1; return "Mage","MAGE" end
    e.UnitFactionGroup=function() return "Horde" end
    e.GetRealZoneText=function() return "Durotar" end
    e.C_ClassColor={GetClassColor=function() return {r=.4,g=.8,b=1} end}
    local key=p.GuildBlacklistName.Key
    p.GuildBlacklist.bannerLookup=function()
        if world.unsettled then return nil,nil,true end
        return function(name)
            for listed in pairs(world.listed) do
                if key(listed)==key(name) then return "guild:1:"..key(listed),"Griefing" end
            end
        end
    end
    -- Target a player, then clear after a second and wait out the absence grace.
    function world.meet(name,guid)
        s:set("target",name,guid,true)
        s:tick(1)
        s:set("target",nil,nil,true)
        s:tick(6)
    end
    function world.groups(guid)
        local found={}
        for _,group in ipairs(A.encounterLedger.groups(3,e.GetServerTime())) do
            if group.row.guid==guid then found[#found+1]=group end
        end
        table.sort(found,function(a,b) return a.row.playerId<b.row.playerId end)
        return found
    end
    return p,s,e,A,world
end

-- The active encounter of one saved player, as the ledger holds it now.
local function currentEncounter(A,playerId)
    for _,row in ipairs(A.encounterLedger.snapshot(3,nil).Now) do
        if row.playerId==playerId then return row end
    end
end

-- Opens the Encounters pane on one encounter with no banner click (the banner no longer opens it).
local function openEncounter(p,A,id)
    local _,_,byId=A.encounterLedger.groups(3,A.encounterLedger.now())
    local S=p.Shell
    S.Open(); S.SetEncountersView("blacklist"); S.SetSection("encounters")
    local episode={id=id,key=byId[id].episodeKeys[id]}
    return S.encounters:Refresh(id,episode,function() return true end),episode
end

local function deepCopy(value)
    if type(value)~="table" then return value end
    local copy={}
    for key,item in pairs(value) do copy[key]=deepCopy(item) end
    return copy
end

-- The load and validity rules of origin/dev's encounter ledger, from before guild rows existed.
local function legacyLoad(p,saved)
    local function stamp(value) return type(value)=="number" and value>=0 and value<math.huge and value%1==0 end
    local function valid(row,region)
        return type(row)=="table" and stamp(row.id) and row.id>0 and stamp(row.playerId) and row.playerId>0
            and row.region==region and type(row.guid)=="string" and row.guid~=""
            and p.CharacterName.IsComplete(row.name)
            and (row.zone==nil or (type(row.zone)=="string" and row.zone:find("%S")~=nil))
            and (row.groupContext==nil or row.groupContext=="Raid" or row.groupContext=="Group")
            and stamp(row.startedAt) and stamp(row.lastObservedAt) and stamp(row.endedAt)
            and row.startedAt<=row.lastObservedAt and row.lastObservedAt<=row.endedAt
            and (row.target==true or row.mouseover==true or row.nameplate==true or row.roster==true)
    end
    if type(saved)~="table" or saved.version~=1 or not stamp(saved.nextId) or saved.nextId<1
        or type(saved.regions)~="table" then return end
    local ids={}
    for region,rows in pairs(saved.regions) do
        if not stamp(region) or region==0 or type(rows)~="table" then return end
        for _,row in pairs(rows) do
            if not valid(row,region) or row.id>=saved.nextId or ids[row.id] then return end
            ids[row.id]=true
        end
    end
    return saved
end
return {H=H,check=check,count=function() return count end,visibleField=visibleField,checkTabs=checkTabs,upvalue=upvalue,
    fresh=fresh,shown=shown,known=known,knownClass=knownClass,gathering=gathering,spot=spot,
    guildWorld=guildWorld,openEncounter=openEncounter,currentEncounter=currentEncounter,deepCopy=deepCopy,legacyLoad=legacyLoad}
end
