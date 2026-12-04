-- Text-field skin tint across palette changes and enable/focus changes: pins the state Fields shares with Theme. Simulated.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function near(a,b)
    if not a or not b then return false end
    for i=1,4 do if math.abs((a[i] or 0)-(b[i] or 0))>1e-6 then return false end end
    return true
end
local function hex(h,i) return tonumber(h:sub(i,i+1),16) end
-- Tint for a colour over a reference pixel, computed from literals.
local function tint(color,ref,warmer)
    local r,g,b=hex(ref,1),hex(ref,3),hex(ref,5)
    if warmer then local gray=.3*r+.59*g+.11*b; r,g,b=gray,gray,gray end
    return {math.min(1,hex(color,1)/r),math.min(1,hex(color,3)/g),math.min(1,hex(color,5)/b),1}
end
local WHITE={1,1,1,1}

local p,s=H.fresh(root,nil,{1284,800},{region=3,time=100})
s:event("ADDON_LOADED","WhoWho")
local box=p.Field(UIParent,200,30)
local skin=box.fieldSkin
local function state(tag,color,desat)
    check(near(skin.vertexColor,color),tag.." tint")
    check(skin.desaturated==desat,tag.." desaturation")
end

state("default idle",tint("68777C","718086"),false)
box:GetScript("OnEditFocusGained")(box)
state("default focus",tint("B08A68","9CDCE0",true),true)
box:GetScript("OnEditFocusLost")(box)

-- Idle border follows the palette; Harbor Blue border 687D97 is not warmer than the reference.
p.ApplyInterfaceColor("slateBlue")
state("blue idle",tint("687D97","718086"),false)
-- Disabling clears the tint, and later palette changes must not re-tint a disabled field.
p.SetFieldEnabled(box,false)
state("disabled",WHITE,false)
p.ApplyInterfaceColor("forestGreen")
state("disabled after palette change",WHITE,false)
p.ApplyInterfaceColor("default")
state("disabled after return to default",WHITE,false)
-- Re-enabling binds the skin to the palette again.
p.SetFieldEnabled(box,true)
state("re-enabled default",tint("68777C","718086"),false)
p.ApplyInterfaceColor("slateBlue")
state("re-enabled follows palette",tint("687D97","718086"),false)
p.ApplyInterfaceColor("default")
state("back to default",tint("68777C","718086"),false)

-- Disabling a focused (desaturated) field must also clear the desaturation.
box:SetFocus()
state("focused again",tint("B08A68","9CDCE0",true),true)
p.SetFieldEnabled(box,false)
state("disabled while focused",WHITE,false)
p.SetFieldEnabled(box,true)
state("re-enabled while focused",tint("B08A68","9CDCE0",true),true)
box:ClearFocus()
state("idle after focused disable",tint("68777C","718086"),false)

print(("RESULT field-skin %d passed"):format(count))
