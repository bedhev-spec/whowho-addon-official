-- Shared world for the Forever skin and theme switch specs: fake atlas and nine-slice answers, a boot with them, a page tour and a layout dump.
-- Simulated: the sizes are the ones the client gave in the art probe (build 71542), not a proof of the client's behaviour.
return function(root,H)
local K={}

-- Atlas sizes from the probe report; the three-slice red button and the tertiary plate matter most.
local sizes={
    ["UI-Frame-PortraitMetal-CornerTopLeft"]={95,95},["RedButton-Exit"]={32,32},["RedButton-exit-pressed"]={32,32},["RedButton-Highlight"]={32,32},
    ["128-RedButton-Left"]={114,128},["_128-RedButton-Center"]={64,128},["128-RedButton-Right"]={292,128},
    ["128-RedButton-Highlight"]={441,128},
    ["common-button-tertiary-normal"]={46,34},["common-button-tertiary-hover"]={46,34},["common-button-tertiary-pressed"]={46,34},["common-button-tertiary-disabled"]={46,34},
    ["common-button-square-gray-up"]={42,42},["common-button-square-gray-down"]={42,42},
    ["Legacy-Challenge-Left-Sub-Tab"]={267,33},["Legacy-Challenge-Left-Sub-Tab-selected"]={267,33},
    ["common-button-list-collapseExpand"]={64,28},["common-dropdown-bg"]={68,68},["Legacy-Tree-Frame-divider-Vertical"]={12,453},
    ["_UI-Frame-TopTileStreaks"]={256,43},
    -- The grey card in three pieces and the blue ribbon: the probe's heights (34, 62, 83 and 46).
    ["Legacy-Challenge-Cards-tiled-top-Disable"]={484,34},["Legacy-Challenge-Cards-tiled-vertical-Disable"]={484,62},
    ["Legacy-Challenge-Cards-tiled-bottom-Disable"]={484,83},["Legacy-Challenge-Cards-Ribbon-Blue"]={479,46},
    -- The achievement cards and the progress bar, from the probe report.
    ["Legacy-Challenge-Cards"]={484,120},["Legacy-Challenge-Cards-Disable"]={484,120},["Legacy-Challenge-Cards-Ribbon-Blue-Disable"]={479,46},
    ["Legacy-Progressbar-BG"]={117,12},["Legacy-Progressbar-Fill"]={117,12},["Legacy-Progressbar-Frame"]={131,26},
    -- Fields, checks, sliders and scroll bars, measured on the client's art (milestone 4 brief).
    ["common-search-border-left"]={16,40},["common-search-border-middle"]={224,40},["common-search-border-right"]={16,40},
    ["checkbox-minimal"]={30,29},["checkmark-minimal"]={30,29},["checkmark-minimal-disabled"]={30,29},
    ["common-radiobutton-circle"]={116,116},["common-radiobutton-dot"]={116,116},
    ["Minimal_SliderBar_Left"]={11,17},["_Minimal_SliderBar_Middle"]={1,17},["Minimal_SliderBar_Right"]={11,17},["Minimal_SliderBar_Button"]={20,19},
    ["minimal-scrollbar-track-top"]={8,8},["!minimal-scrollbar-track-middle"]={8,1},["minimal-scrollbar-track-bottom"]={8,8},
    ["minimal-scrollbar-small-thumb-top"]={8,8},["minimal-scrollbar-small-thumb-middle"]={8,715},["minimal-scrollbar-small-thumb-bottom"]={8,8},
    -- Tab pieces were not measured: different plausible sizes, so a hard-coded size fails.
    ["Options_Tab_Left"]={10,22},["Options_Tab_Middle"]={32,22},["Options_Tab_Right"]={12,22},
    ["Options_Tab_Active_Left"]={11,26},["Options_Tab_Active_Middle"]={33,26},["Options_Tab_Active_Right"]={13,26},
    -- The banners' gold icon frame, from the probe report.
    ["loottoast-itemborder-gold"]={58,58},
}
-- The state variants of the red button share the size of their base piece.
for _,piece in ipairs({"128-RedButton-Left","_128-RedButton-Center","128-RedButton-Right"}) do
    sizes[piece.."-Pressed"]=sizes[piece]; sizes[piece.."-Disabled"]=sizes[piece]
end
K.sizes=sizes
-- The ribbon's cut: 2 art px off every side, as fractions of the atlas.
function K.cut(name) local size=sizes[name]; return 2/size[1],2/size[2] end
local pieces={"TopLeftCorner","TopRightCorner","BottomLeftCorner","BottomRightCorner","TopEdge","BottomEdge","LeftEdge","RightEdge"}

-- The tertiary plate carries its own slice data (Blizzard stretches it); the others need margins from the skin.
local function sliceData(name) return name:find("^common%-button%-tertiary") and {left=14,top=11,right=14,bottom=11} or nil end

-- mode: nil for a normal game; else one failure: "noTexture","noNine","noLayout","layoutString","infoThrows","applyThrows",
-- "oddString","noWidth","noHeight","noTemplate" (no BackdropTemplate),"noBackdrop" (a frame without SetBackdrop),"missing:<atlas>".
function K.install(e,mode)
    mode=mode or ""
    local missing=mode:match("^missing:(.+)$")
    -- A frame made with BackdropTemplate has SetBackdrop; the fake keeps what it was given.
    local made=e.CreateFrame
    e.CreateFrame=function(kind,name,parent,template)
        if template=="BackdropTemplate" and mode=="noTemplate" then error("unknown template BackdropTemplate") end
        local frame=made(kind,name,parent,template)
        if template=="BackdropTemplate" and mode~="noBackdrop" then frame.SetBackdrop=function(self,info) self.backdrop=info end end
        return frame
    end
    if mode~="noTexture" then
        e.C_Texture={GetAtlasInfo=function(name)
            if mode=="infoThrows" then error("atlas read failed") end
            if mode=="oddString" then return "not a table" end
            if name==missing then return nil end
            local size=sizes[name]
            if not size then return nil end
            local info={elementName=name,width=size[1],height=size[2],sliceData=sliceData(name)}
            if mode=="noWidth" then info.width=nil end
            if mode=="noHeight" then info.height="tall" end
            return info
        end}
    end
    -- A client without ClearTextureSlice, or where it throws: every texture made from here on.
    if mode=="noClear" or mode=="clearThrows" then
        local create=e.CreateFrame
        e.CreateFrame=function(...)
            local frame=create(...)
            local make=frame.CreateTexture
            frame.CreateTexture=function(self,...)
                local texture=make(self,...)
                texture.ClearTextureSlice=mode=="noClear" and false or function() error("cannot clear") end
                return texture
            end
            return frame
        end
    end
    if mode~="noNine" then
        e.NineSliceUtil={
            GetLayout=function(name)
                if mode=="noLayout" or name~="PortraitFrameTemplate" then return nil end
                if mode=="layoutString" then return "layout" end
                return {disableSharpening=true}
            end,
            ApplyLayoutByName=function(frame,name)
                if mode=="applyThrows" then error("layout failed") end
                frame.nineSlice=name
                for _,piece in ipairs(pieces) do
                    frame[piece]=frame:CreateTexture(nil,"OVERLAY")
                end
            end,
        }
    end
end

local version
-- A login. saved: extra saved settings; mode: a failure for install; language: "frFR" or nil. Settings, both groups and the add dialog get built by tour.
-- beforeLoad(p): the namespace after the files loaded, before the addon starts.
-- Saved settings of a returning player, with the notices already seen, plus the given ones.
function K.prefs(saved)
    version=version or H.fresh(root).Changelog.entries[1].version
    local prefs={newLookNoticeSeen=true,changelogSeen=version}
    for key,value in pairs(saved or {}) do prefs[key]=value end
    return prefs
end
function K.boot(width,saved,mode,language,beforeLoad)
    local p,s,e=H.fresh(root,K.prefs(saved),{width,800},{region=3,time=100})
    K.install(e,mode)
    if language then e.GetLocale=function() return language end end
    if beforeLoad then beforeLoad(p) end
    s:event("ADDON_LOADED","WhoWho")
    assert(p.manual.save(nil,"friend","Frab Tester","note"))
    assert(p.manual.save(nil,"friend","Frcd Tester","note","TANK"))
    assert(p.manual.save(nil,"blacklist","Shared Stone","n",nil,{"other"}))
    p.Toggle()
    return p,s,e,p.Shell
end

-- Every section, both group views, every Settings tab and the add dialog.
function K.tour(S)
    for _,section in ipairs({"friend","blacklist"}) do
        S.SetSection(section)
        if S.rows[1] and S.rows[1]:IsShown() then S.rows[1]:Click() end
        S.addButton:Click(); S.editor.Hide()
    end
    for _,section in ipairs({"guildBlacklist","encounters","achievements"}) do S.SetSection(section) end
    S.SetSection("encounters")
    for _,view in ipairs({"group","pvp","blacklist"}) do S.SetEncountersView(view) end
    S.SetSection("settings")
    for _,tab in ipairs({"alerts","friends","encounters","changelog","general"}) do S.settingsTabs[tab]:Click() end
end

local function isOwn(node)
    while node do
        if node.skinOwn then return true end
        node=node.parent
    end
    return false
end
local function number(v) return string.format("%.6g",v) end
-- One line per widget the skin did not create, in creation order; a reference to another widget is its place in that list.
local fields={"kind","parent","width","height","points","text","shown"}
-- skip(node): a widget that has no twin in the other run, left out like our own.
function K.dump(s,skip)
    local index,kept={},{}
    for _,node in ipairs(s.nodes) do
        if not isOwn(node) and not (skip and skip(node)) then kept[#kept+1]=node; index[node]=#kept end
    end
    local function ref(v)
        if index[v] then return "#"..index[v] end
        return "own"
    end
    local function value(v)
        local t=type(v)
        if t=="number" then return number(v) end
        if t=="table" and v.kind and v.id then return ref(v) end
        if t=="table" then
            local out={}
            for i,item in ipairs(v) do out[i]=value(item) end
            return "{"..table.concat(out,",").."}"
        end
        return tostring(v)
    end
    local rows={}
    for i,node in ipairs(kept) do
        local line={}
        for _,field in ipairs(fields) do line[field]=value(node[field]) end
        rows[i]={node=node,line=line}
    end
    return rows
end

return K
end
