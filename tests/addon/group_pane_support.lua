-- Shared world for the group_pane and group_add specs: the Encounters page on its Group view over a seeded GroupStore.
-- Simulated widgets only; no client proof.
return function(root)
local S=dofile(root.."/tests/addon/encounter_support.lua")(root)
local W={T=S.T,find=S.find}
local DAY="2026-12-05"

local function guid(n) return "Player-1-0000"..string.format("%04d",n) end
W.guid=guid
-- A member: name and a number that fixes the GUID; the rest is what the group records.
function W.member(name,n,class,extra)
    local m={name=name,guid=guid(n),class=class,level=60,faction="Alliance"}
    for k,v in pairs(extra or {}) do m[k]=v end
    return m
end

-- The standard seed: four groups over the three tabs, oldest written first so the newest lists first.
--   Last hour: party G1 (4 players, played Deadmines, Sylra joined late and is Blacklisted, Tovin is a Friend)
--   Recent:    raid G2 (8 players, played Molten Core), party G3 (1 player)
--   Earlier:   party G4 (2 players, played Zul'Farrak then Uldaman)
function W.seed(c)
    local m=W.member
    c.g4=c.group{kind="party",place="Stranglethorn Vale",ago=3*86400,played={{id=209,name="Zul'Farrak"},{id=70,name="Uldaman"}},
        members={m("Kaelen Brightforge",8,"HUNTER",{level=44}),m("Rosalind Pike",15,"SHAMAN",{level=45})}}
    c.g3=c.group{kind="party",place="Stormwind City",ago=7*3600,members={m("Fenwick Aldertree",7,"DRUID")}}
    local raid={}
    for i,name in ipairs({"Odrik Stonehelm","Ysolde Ravenmoor","Harlan Greymantle","Mirelle Ashdown","Corwin Halloway",
        "Thessaly Vane","Bram Underhill","Isolde Farrow"}) do raid[i]=m(name,20+i,i%2==0 and "WARLOCK" or "PALADIN") end
    c.g2=c.group{kind="raid",place="Ironforge",ago=5*3600,played={{id=409,name="Molten Core"}},members=raid}
    c.g1=c.group{kind="party",place="Westfall",ago=12*60,played={{id=36,name="Deadmines"}},members={
        m("Maelis Thornvale",1,"PRIEST",{role="HEALER"}),m("Brakk Ironjaw",2,"WARRIOR",{role="TANK"}),
        m("Sylra Duskwhisper",3,"ROGUE",{joinedIn="Deadmines"}),m("Tovin Marlowe",4,"MAGE")}}
    c.s:add("Sylra Duskwhisper",guid(3),nil,"blacklist")
    c.s:add("Tovin Marlowe",guid(4),nil,"friend")
end

function W.world(book,preferences,prepare)
    local c=S.world({},{},nil,book,preferences,prepare)
    local store=assert(c.p.GroupStore.active,"the group store is open")
    c.store=store
    -- spec: kind, place, ago (seconds before now), played ({id,name}), members (see W.member).
    function c.group(spec)
        local at=c.now-spec.ago
        local id=assert(store.beginGroup(3,{kind=spec.kind,place=spec.place},at))
        for _,m in ipairs(spec.members) do
            assert(store.noteMember(3,{guid=m.guid,name=m.name,class=m.class,level=m.level,faction=m.faction,role=m.role,
                kind=spec.kind,place=spec.place},at,DAY)~=nil)
            assert(store.groupMember(3,id,{guid=m.guid,name=m.name,class=m.class,joinedIn=m.joinedIn},at))
        end
        for _,line in ipairs(spec.played or {}) do assert(store.groupPlayed(3,id,line,at)) end
        assert(store.endGroup(3,id,at))
        return id
    end
    -- Opens the window on the Group view; a viewport width must come before the first open.
    function c.show(viewport)
        if viewport then c.e.UIParent:SetSize(viewport,800) end
        c.p.Toggle()
        c.p.Shell.Layout()
        c.p.Shell.SetSection("encounters")
        c.p.Shell.SetEncountersView("group")
        c.pane=c.p.Shell.groups
        return c.pane
    end
    function c.slots()
        local list={}
        for _,child in ipairs(c.pane.children) do
            if child.entry and child:IsVisible() then list[#list+1]=child end
        end
        return list
    end
    -- One word per slot: a band reads "caption | count", a member its name.
    function c.words()
        local list={}
        for i,slot in ipairs(c.slots()) do
            list[i]=slot.entry.member and slot.name:GetText() or (slot.band.caption:GetText().." | "..slot.band.count:GetText())
        end
        return list
    end
    function c.slot(name)
        for _,slot in ipairs(c.slots()) do
            if slot.entry.member and slot.name:GetText()==name then return slot end
        end
    end
    function c.band(index)
        local n=0
        for _,slot in ipairs(c.slots()) do
            if not slot.entry.member then n=n+1; if n==index then return slot end end
        end
    end
    function c.press(button)
        c.s:fire(button,"OnMouseDown","LeftButton")
        button:Click()
    end
    function c.tab(caption)
        return S.find(c.pane,function(f) return f.kind=="Button" and f.underline and f.label:GetText()==caption end)
    end
    function c.button(text)
        return S.find(c.pane,function(f) return f.kind=="Button" and f.label and f.label:GetText()==text end)
    end
    function c.detail()
        return assert(S.find(c.pane,function(f) return type(f.Display)=="function" end))
    end
    -- Visible texts of the detail pane.
    function c.facts()
        local list={}
        local function walk(frame)
            for _,child in ipairs(frame.children or {}) do
                if child.kind=="FontString" and child:IsVisible() and child:GetText()~="" then list[#list+1]=child:GetText() end
                walk(child)
            end
        end
        walk(c.detail())
        return list
    end
    function c.has(list,text)
        for _,item in ipairs(list) do if item==text then return true end end
        return false
    end
    return c
end
return W
end
