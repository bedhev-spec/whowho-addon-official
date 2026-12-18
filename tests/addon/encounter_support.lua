-- Shared world for the encounter_*_spec family: listed players with saved encounters and the open Encounters pane.
return function(root)
local T=dofile(root.."/tests/addon/banner_support.lua")(root)
local function find(frame,match)
    for _,child in ipairs(frame.children or {}) do
        if match(child) then return child end
        local result=find(child,match)
        if result then return result end
    end
end

-- names: listed players (Blacklist); the first ages.length of them get one ended encounter each.
-- preferences, prepare: saved settings and a step before the addon loads (a skinned world).
local function world(names,ages,zone,book,preferences,prepare)
    local p,s,e,A=T.fresh(preferences,nil,nil,book,prepare)
    local c={p=p,s=s,e=e,A=A,now=40*86400,ledger=A.encounterLedger,people={}}
    e.GetServerTime=function() return c.now end
    for i,name in ipairs(names) do c.people[i]=s:add(name,"g"..i) end
    function c.record(person,age,place,class,faction)
        local id=assert(c.ledger.start({id=person.id,name=person.fullName,guid=person.guid},3,c.now-age))
        c.ledger.observe(id,true,false,0,place or zone or "Durotar",nil,false,false,class,faction)
        c.ledger.stop(id,0)
        return id
    end
    for i,age in ipairs(ages or {}) do c.record(c.people[i],age) end
    function c.open()
        p.Toggle()
        p.Shell.SetSection("encounters")
        c.pane=p.Shell.encounters
        return c.pane
    end
    function c.find(match) return find(c.pane,match) end
    function c.button(text)
        return find(c.pane,function(f) return f.kind=="Button" and f.label and f.label:GetText()==text end)
    end
    function c.field(text)
        return T.visibleField(c.pane,function(t) return t==text end)
    end
    function c.rowFor(id)
        return find(c.pane,function(f) return f.entry and f:IsVisible() and f.entry.row.id==id end)
    end
    function c.rows()
        local list={}
        for _,child in ipairs(c.pane.children) do
            if child.entry and child:IsVisible() then list[#list+1]=child end
        end
        return list
    end
    function c.down(frame,key) s:fire(frame,"OnMouseDown",key or "LeftButton") end
    return c
end
return {T=T,world=world,find=find}
end
