-- Class-colored names reach 4.5:1 on every palette's lightest row fill. Simulated: Blizzard class values, not read from the Forever client.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local p,s,e=H.fresh(root)

local classes={
    WARRIOR={.78,.61,.43}, PALADIN={.96,.55,.73}, HUNTER={.67,.83,.45}, ROGUE={1,.96,.41},
    SHAMAN={0,.44,.87}, MAGE={.25,.78,.92}, WARLOCK={.53,.53,.93}, DRUID={1,.49,.04},
}
e.C_ClassColor={GetClassColor=function(class)
    local c=classes[class]
    return c and {r=c[1],g=c[2],b=c[3]} or nil
end}

local function lum(r,g,b)
    local function lin(v) return v<=.03928 and v/12.92 or ((v+.055)/1.055)^2.4 end
    return .2126*lin(r)+.7152*lin(g)+.0722*lin(b)
end
local function lightestRow()
    local top=0
    for _,role in ipairs({"panel","raised","hover","friendSelected","selectedHover"}) do
        local c=p.colors[role]
        top=math.max(top,lum(c[1],c[2],c[3]))
    end
    return top
end
local function hsl(r,g,b)
    local hi,lo=math.max(r,g,b),math.min(r,g,b)
    local l,d=(hi+lo)/2,hi-lo
    if d==0 then return 0,0,l end
    local sat=l>.5 and d/(2-hi-lo) or d/(hi+lo)
    local h
    if hi==r then h=(g-b)/d+(g<b and 6 or 0) elseif hi==g then h=(b-r)/d+2 else h=(r-g)/d+4 end
    return h/6,sat,l
end

local lifted=0
for _,preset in ipairs(p.interfaceColors) do
    p.ApplyInterfaceColor(preset.id)
    local floor=lightestRow()
    for class,c in pairs(classes) do
        local r,g,b,a=p.NameColor(nil,true,class)
        check((lum(r,g,b)+.05)/(floor+.05)>=4.5,preset.id.." "..class.." reaches 4.5:1")
        check(a==1,preset.id.." "..class.." stays opaque")
        if (lum(c[1],c[2],c[3])+.05)/(floor+.05)>=4.5 then
            check(r==c[1] and g==c[2] and b==c[3],preset.id.." "..class.." is already readable and unchanged")
        else
            lifted=lifted+1
            local h0,s0,l0=hsl(c[1],c[2],c[3])
            local h1,s1,l1=hsl(r,g,b)
            check(l1>l0,preset.id.." "..class.." gets lighter")
            check(math.abs(s1-s0)<1e-6 and math.abs(h1-h0)<1e-6,preset.id.." "..class.." keeps hue and saturation")
        end
    end
end
check(lifted>0,"some class colors needed a lift")

-- The lift follows the active palette: a lighter palette surface lifts the same class further.
p.ApplyInterfaceColor("default")
local rDefault=p.NameColor(nil,true,"WARLOCK")
p.colors.selectedHover[1],p.colors.selectedHover[2],p.colors.selectedHover[3]=.3,.3,.3
local rLighter=p.NameColor(nil,true,"WARLOCK")
check(rLighter>rDefault,"a lighter row surface lifts the name further")
p.ApplyInterfaceColor("slateBlue"); p.ApplyInterfaceColor("default")

-- Priest and unknown colors keep their own branches; a hidden channel falls back to the default text.
local pr=p.NameColor(nil,true,"PRIEST")
check(pr==1,"Priest stays white")
local secret=s.secret
e.C_ClassColor={GetClassColor=function() return {r=secret,g=.5,b=.5} end}
check(p.NameColor(nil,true,"MAGE")==p.colors.text[1],"a secret channel falls back to the default text")

print("RESULT name-contrast "..count.." passed; simulated, Forever class colors not verified")
