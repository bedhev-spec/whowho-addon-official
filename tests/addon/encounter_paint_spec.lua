-- Simulated widgets only: the Encounters class-color pass stops once another pass or the rows moved on.
local root=arg[1] or "."
local S=dofile(root.."/tests/addon/encounter_support.lua")(root)
local T,world=S.T,S.world
local check=T.check

-- A Mage's row in Last hour, an unknown player's row in Recent; known reads are counted.
local function setup()
    local c=world({"First Person","Second Person"})
    c.record(c.people[1],100,"Durotar","MAGE")
    c.record(c.people[2],4000,"Durotar")
    c.colors={MAGE={r=.2,g=.6,b=.9}}
    c.e.C_ClassColor={GetClassColor=function(class) return c.colors[class] end}
    c.open()
    c.neutral=c.p.colors.text[1]
    c.slot=c.rows()[1]
    c.reads=0
    local read=c.ledger.knownFor
    c.read=read
    c.ledger.knownFor=function(row) c.reads=c.reads+1; return c.read(row) end
    return c
end

-- A color read that starts a newer pass ends the older one before it reads the row again.
do
    local c=setup()
    check(c.slot.name.textColor[1]==.2,"the Mage's name is class colored")
    c.pane:Refresh()
    local quiet=c.reads
    check(quiet==2,"a pass reads a known row twice")
    local nested=false
    c.e.C_ClassColor.GetClassColor=function(class)
        if not nested then nested=true; c.pane:Refresh() end
        return c.colors[class]
    end
    c.reads=0
    c.pane:Refresh()
    check(nested and c.reads==quiet+1,"an interrupted pass reads nothing more")
end

-- A row read that moves the rows to another tab ends the pass before it paints the old class color.
do
    local c=setup()
    local second=0
    c.ledger.knownFor=function(row)
        local result=c.read(row)
        second=second+1
        if second==2 then c.button("Recent"):Click() end
        return result
    end
    c.pane:Refresh()
    check(c.button("Recent").selected and c.rows()[1]==c.slot and c.slot.entry.row.name=="Second Person",
        "the row now shows the other group")
    check(c.slot.name.textColor[1]==c.neutral,"a stale pass does not paint the old class color on the new group")
end

print(string.format("RESULT encounter-paint %d passed",T.count()))
