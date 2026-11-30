-- Simulated widgets only: Encounters detail panel text, layout and repaint.
local root=arg[1] or "."
local S=dofile(root.."/tests/addon/encounter_support.lua")(root)
local T,world=S.T,S.world
local check=T.check

local function detailField(c,match)
    local caption=assert(c.field("Last 3 Encounters"))
    return T.visibleField(caption:GetParent(),match)
end

-- A record name shows its pipes escaped, below a gap before the reason line.
do
    local c=world({"Pipe|cffff0000Red Stone"},{100})
    c.open()
    assert(c.pane:Refresh(1))
    local name=detailField(c,function(t) return t=="Pipe||cffff0000Red Stone" end)
    check(name,"the detail name escapes its pipe")
    local reason=assert(detailField(c,function(t) return t=="Blacklist" end))
    local _,_,top=reason:GetPoint()
    check(-top-math.max(name:GetHeight(),30)>=4,"the reason line sits clear of the name")
end

-- A faction learned while a record stays selected repaints its footer.
do
    local c=world({"First Person"},{100})
    c.open()
    assert(c.pane:Refresh(1))
    check(detailField(c,function(t) return t:match("Faction: Unknown$") end),"the footer starts with an unknown faction")
    local person=c.people[1]
    assert(c.A.store.observeBlacklist(person.id,{region=3,name=person.fullName,guid=person.guid,class="MAGE",faction="Horde",
        source="Target",at=c.now}))
    c.A.refresh()
    c.pane:Refresh()
    check(detailField(c,function(t) return t:match("Faction: Horde$") end),"the footer shows the learned faction")
end

-- Labels that are never laid out as paragraphs stay on one line.
do
    local c=world({"First Person"},{100})
    c.open()
    for _,text in ipairs({"Encounters","Search encounters","Last seen","Count"}) do
        local field=assert(c.find(function(f) return f.kind=="FontString" and f:GetText()==text end),text)
        check(field.SetWordWrapArgs[1]==false,text.." does not wrap")
    end
end

print(string.format("RESULT encounter-detail %d passed",T.count()))
