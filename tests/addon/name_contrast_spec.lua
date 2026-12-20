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
    for _,role in ipairs({"panel","raised","hover","friendSelected","selectedHover","importMark"}) do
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

-- Each row surface counts alone: the lightest one, whichever role it is, sets the floor.
local roles={"panel","raised","hover","friendSelected","selectedHover","importMark"}
local function reset() p.ApplyInterfaceColor("slateBlue"); p.ApplyInterfaceColor("default") end
local function setSurfaces(dark,role,light)
    for _,name in ipairs(roles) do
        local v=name==role and light or dark
        p.colors[name][1],p.colors[name][2],p.colors[name][3]=v,v,v
    end
end
for _,role in ipairs(roles) do
    setSurfaces(.05,role,.3)
    local r,g,b=p.NameColor(nil,true,"WARLOCK")
    check((lum(r,g,b)+.05)/(lum(.3,.3,.3)+.05)>=4.5,role.." alone as the lightest surface lifts the name to 4.5:1")
    check(r>classes.WARLOCK[1],role.." alone as the lightest surface lifts the name")
    reset()
end

-- A need above HSL lightness .9 is still reached, short of white.
setSurfaces(.4,"panel",.4)
e.C_ClassColor={GetClassColor=function() return {r=0,g=0,b=1} end}
local r,g,b=p.NameColor(nil,true,"HIGH")
check((lum(r,g,b)+.05)/(lum(.4,.4,.4)+.05)>=4.5,"a very light need reaches 4.5:1")
local _,_,lHigh=hsl(r,g,b)
check(lHigh>.9 and lHigh<1,"the lift passes lightness .9 without reaching white")
reset()

-- Gray and black have no hue (d==0): the lift stays a finite gray that reads.
for _,v in ipairs({0,.5}) do
    e.C_ClassColor={GetClassColor=function() return {r=v,g=v,b=v} end}
    local gr,gg,gb=p.NameColor(nil,true,"GRAY")
    check(gr==gr and gg==gg and gb==gb,"gray "..v.." has no NaN channel")
    check(gr==gg and gg==gb,"gray "..v.." stays gray")
    check((lum(gr,gg,gb)+.05)/(lightestRow()+.05)>=4.5,"gray "..v.." reaches 4.5:1")
    if v==0 then check(math.abs(gr-.668)<.01,"black lifts to about .668 (the mark is the lightest surface)") end
end

-- When no color can reach 4.5:1 (surface too light) the lift stops at white without an error.
setSurfaces(.95,"panel",.95)
e.C_ClassColor={GetClassColor=function(class) local c=classes[class]; return {r=c[1],g=c[2],b=c[3]} end}
local okCall,wr,wg,wb=pcall(p.NameColor,nil,true,"WARLOCK")
check(okCall and math.abs(wr-1)<1e-9 and math.abs(wg-1)<1e-9 and math.abs(wb-1)<1e-9,"an unreachable floor returns white")
reset()

-- Priest and unknown colors keep their own branches; a hidden channel falls back to the default text.
local pr=p.NameColor(nil,true,"PRIEST")
check(pr==1,"Priest stays white")
local secret=s.secret
e.C_ClassColor={GetClassColor=function() return {r=secret,g=.5,b=.5} end}
check(p.NameColor(nil,true,"MAGE")==p.colors.text[1],"a secret channel falls back to the default text")

print("RESULT name-contrast "..count.." passed; simulated, Forever class colors not verified")
