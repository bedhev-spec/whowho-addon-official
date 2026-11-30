-- Window frame art: rim and case slices, body inset, and the glyph atlas texcoords. Simulated.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local function slices(t) return table.concat(t,",") end

local p,s,e=H.fresh(root,nil,{1292,800},{region=3,time=100})
s:event("ADDON_LOADED","WhoWho"); p.Toggle()
local S,D=p.Shell,p.LayoutMetrics
local rim,case
for _,node in ipairs(s.nodes) do
    if node.texture==p.media.."LedgerRim.tga" then rim=node end
    if node.texture==p.media.."LedgerCase.tga" and node:GetParent()==S.window then case=node end
end
check(rim and slices(rim.sliceMargins)=="20,20,20,20","window rim is a 20 px nine-slice")
check(case and slices(case.sliceMargins)=="16,72,16,40","window case slices at 16,72,16,40")

local function left(widget) local _,x=widget:GetPoint(); return x end
check(D.frameInset==10 and left(S.navFrame)==10,"nav sits 10 px inside the frame")
check(left(S.list)==10+S.navFrame:GetWidth(),"list follows the inset nav")
check(left(S.details)+S.details:GetWidth()==S.window:GetWidth()-10,"details end 10 px before the right edge")

local function coord(name)
    local icon=p.Glyph(S.window,name,20,p.colors.muted)
    return icon.texCoord
end
local old=coord("blacklist") -- cell 1: column 1, row 0
check(old[1]==36/128 and old[2]==60/128 and old[3]==4/256 and old[4]==28/256,"old glyph keeps its cell under the 256 px atlas")
local new=coord("guildBlacklist") -- cell 17: column 1, row 4
check(new[1]==36/128 and new[3]==132/256 and new[4]==156/256,"new glyph reads its cell in the taller atlas")
local last=coord("chevronRight") -- cell 23: column 3, row 5
check(last[1]==100/128 and last[3]==164/256,"last new cell is addressable")

check(S.nav.guildBlacklist.icon.texCoord[3]==132/256,"Guild Blacklist nav item uses its own glyph")

print(("RESULT ledger-frame %d passed"):format(count))
