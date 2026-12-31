-- SIMULATED widgets only; deliberately no unknown-method catch-all.
local H = {forbiddenCalls=0}
function H.fresh(_, preferences, viewport, manual)
    local s = {nodes={}, forbiddenCalls=0,loadedFiles={}}
    local e = setmetatable({}, {__index=_G}); e._G=e
    e.unpack=table.unpack or unpack; e.SlashCmdList={}; e.UISpecialFrames={}
    e.WhowhoPreviewDB=preferences
    if manual then
        e.WhowhoAddressBookDB=manual.db
        e.GetCurrentRegion=function() return manual.region end
        e.GetServerTime=function() return manual.time end
        e.UnitNameUnmodified=function() return "Current","Character" end
        e.UnitIsUnit=function(unit,other) return unit==other end
        e.C_Secrets={ShouldUnitIdentityBeSecret=function() return false end}
        e.strcmputf8i=function(a,b) return a:lower()==b:lower() and 0 or 1 end
        -- Group reads: no group, outside any instance. Specs replace these per scenario.
        e.LE_PARTY_CATEGORY_HOME=1; e.LE_PARTY_CATEGORY_INSTANCE=2
        e.IsInGroup=function() return false end
        e.GetInstanceInfo=function() return "Eastern Kingdoms","none",0,"",0,0,false,0 end
        e.UnitGroupRolesAssigned=function() return "NONE" end
        e.UnitIsVisible=function() return false end
    end
    -- Group browser fakes: s.listings[id]={info={leaderName=,numMembers=,...},players={{name=,isLeader=},...}}; s.lfgPlayerReads counts member reads.
    s.listings,s.lfgPlayerReads={},0
    e.C_LFGList={
        GetSearchResultInfo=function(id) local item=s.listings[id]; return item and item.info end,
        GetSearchResultPlayerInfo=function(id,index) s.lfgPlayerReads=s.lfgPlayerReads+1; local item=s.listings[id]; return item and item.players and item.players[index] end,
        GetFilteredSearchResults=function() local ids={}; for id in pairs(s.listings) do ids[#ids+1]=id end; table.sort(ids); return #ids,ids end,
    }
    -- Reversible stand-in for the six C_EncodingUtil calls (not real CBOR or Deflate). Damaged input returns nothing or throws, as the client's may.
    local b64="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local function cbor(value,out)
        local kind=type(value)
        if kind=="nil" then out[#out+1]="N" elseif kind=="boolean" then out[#out+1]=value and "T" or "F"
        elseif kind=="number" then out[#out+1]=string.format("n%.17g;",value)
        elseif kind=="string" then out[#out+1]="s"..#value..":"..value
        elseif kind=="table" then
            local n=0; for _ in pairs(value) do n=n+1 end
            out[#out+1]="t"..n..":"
            for k,v in pairs(value) do cbor(k,out); cbor(v,out) end
        else error("cannot serialize "..kind) end
    end
    local function uncbor(text,at,depth)
        local tag=text:sub(at,at)
        if depth>64 then error("too deep") end
        if tag=="N" then return nil,at+1 elseif tag=="T" then return true,at+1 elseif tag=="F" then return false,at+1
        elseif tag=="n" then local num,stop=text:match("^n(.-);()",at); if not tonumber(num) then error("bad number") end; return tonumber(num),stop
        elseif tag=="s" then
            local len,stop=text:match("^s(%d+):()",at); len=tonumber(len); if not len or stop+len-1>#text then error("short string") end
            return text:sub(stop,stop+len-1),stop+len
        elseif tag=="t" then
            local count,stop=text:match("^t(%d+):()",at); if not count then error("bad table") end
            local t={}
            for _=1,tonumber(count) do local k,v; k,stop=uncbor(text,stop,depth+1); v,stop=uncbor(text,stop,depth+1); if k==nil then error("nil key") end; t[k]=v end
            return t,stop
        end
        error("bad tag")
    end
    e.C_EncodingUtil={
        SerializeCBOR=function(value) local out={}; cbor(value,out); return table.concat(out) end,
        DeserializeCBOR=function(text) local value,stop=uncbor(text,1,0); if stop~=#text+1 then error("trailing bytes") end; return value end,
        CompressString=function(text) return "DF"..#text..":"..text end,
        DecompressString=function(text) local len,stop=text:match("^DF(%d+):()"); if len and #text-stop+1==tonumber(len) then return text:sub(stop) end end,
        EncodeBase64=function(text)
            local out={}
            for i=1,#text,3 do
                local a,b,c=text:byte(i,i+2); local n=a*65536+(b or 0)*256+(c or 0)
                local q={math.floor(n/262144)%64,math.floor(n/4096)%64,math.floor(n/64)%64,n%64}
                local piece=""
                for j=1,4 do piece=piece..b64:sub(q[j]+1,q[j]+1) end
                if not b then piece=piece:sub(1,2).."==" elseif not c then piece=piece:sub(1,3).."=" end
                out[#out+1]=piece
            end
            return table.concat(out)
        end,
        DecodeBase64=function(text)
            if #text%4~=0 or text:find("[^%w%+/=]") or text:find("=[^=]") or text:find("===") then return nil end
            local out={}
            for i=1,#text,4 do
                local n,pad=0,0
                for j=0,3 do
                    local ch=text:sub(i+j,i+j)
                    if ch=="=" then pad=pad+1; n=n*64 else n=n*64+(b64:find(ch,1,true)-1) end
                end
                local bytes=string.char(math.floor(n/65536)%256,math.floor(n/256)%256,n%256)
                out[#out+1]=bytes:sub(1,3-pad)
            end
            return table.concat(out)
        end,
    }
    e.IsInInstance=function() return false,"none" end
    -- A reported signal error fails the suite unless the spec installs its own handler in s.errorHandler.
    s.errorHandler=function(err) print("FAIL unexpected reported error: "..tostring(err)) end
    e.geterrorhandler=function() return s.errorHandler end
    local function poison() s.forbiddenCalls=s.forbiddenCalls+1; H.forbiddenCalls=H.forbiddenCalls+1; error("native action/observation forbidden in UI preview") end
    for _,n in ipairs({"SendWho","InviteUnit","Screenshot","PlaySound","PlaySoundFile","UnitName","GetUnitName","UnitGUID","UnitClass","UnitLevel","GetNumGroupMembers","GetFriendInfo","GetNumFriends","SendAddonMessage","GetTime","ChatFrame_AddMessageEventFilter","ChatFrame_RemoveMessageEventFilter","CastSpellByName","UseItemByName","SendChatMessage"}) do e[n]=poison end
    if manual then e.GetTime=function() return manual.time end end
    s.secret={}; e.issecretvalue=function(v) return rawequal(v,s.secret) end
    e.issecrettable=function() return false end
    local guarded=setmetatable({}, {__index=function() return poison end})
    e.SetCVar=poison; e.C_CVar=guarded
    e.C_FriendList=manual and setmetatable({IsLegacyFriendSystemEnabled=false}, getmetatable(guarded)) or guarded
    e.C_PartyInfo=manual and {InviteUnit=poison} or guarded
    e.C_Timer=guarded; e.C_Sound=manual and {} or guarded; e.C_NamePlate=manual and {} or guarded; e.C_ChatInfo=guarded; e.ChatFrameUtil=manual and {} or guarded
    local methods={}
    local function node(kind,name,parent)
        local f=setmetatable({id=#s.nodes+1,kind=kind,name=name,parent=parent,scripts={},events={},points={},shown=true,enabled=true,width=0,height=0,children={}}, {__index=methods})
        s.nodes[#s.nodes+1]=f; if parent then parent.children[#parent.children+1]=f end
        if name then e[name]=f end
        return f
    end
    function methods:SetSize(w,h) self.width=w; self.height=h end
    function methods:SetWidth(w) self.width=w end
    function methods:SetHeight(h) self.height=h end
    function methods:GetWidth() return self.width end
    function methods:GetHeight() return self.height end
    function methods:SetPoint(...) self.points[#self.points+1]={...} end
    function methods:GetPoint(i) return e.unpack(self.points[i or 1] or {}) end
    function methods:ClearAllPoints() self.points={}; self.allPoints=nil end
    function methods:SetAllPoints(target) self.allPoints=target or self.parent end
    function methods:SetParent(p)
        local old=self.parent
        if old and old.children then for i,c in ipairs(old.children) do if c==self then table.remove(old.children,i); break end end end
        self.parent=p
        if p and p.children then p.children[#p.children+1]=self end
    end
    function methods:GetParent() return self.parent end
    function methods:SetScript(k,fn)
        self.handlers=self.handlers or {}
        self.handlers[k]=fn
        local hooks=self.hooks and self.hooks[k]
        if not hooks then self.scripts[k]=fn; return end
        self.scripts[k]=function(...)
            if fn then fn(...) end
            for _,hook in ipairs(hooks) do hook(...) end
        end
    end
    function methods:GetScript(k) return self.handlers and self.handlers[k] end
    function methods:HookScript(k,fn)
        self.hooks=self.hooks or {}
        self.hooks[k]=self.hooks[k] or {}
        table.insert(self.hooks[k],fn)
        self:SetScript(k,self:GetScript(k))
        return true
    end
    function methods:RegisterEvent(k) self.events[k]=true; return true end
    function methods:UnregisterEvent(k) self.events[k]=nil end
    function methods:SetText(v,r,g,b,alpha,wrap)
        if self.kind=="GameTooltip" then
            assert(type(v)=="string","GameTooltip text must be string")
            for i,x in pairs({r=r,g=g,b=b,alpha=alpha}) do assert(type(x)=="number","GameTooltip "..i.." must be number") end
            assert(wrap==nil or type(wrap)=="boolean","GameTooltip wrap must be boolean")
            self.tooltipArgs={r=r,g=g,b=b,alpha=alpha,wrap=wrap}; self.addedLines=nil
        end
        self.text=tostring(v or ""); self.highlight=nil; self.cursor=#self.text
        if self.SetMultiLineArgs and self.SetMultiLineArgs[1] then
            local inset=self.SetTextInsetsArgs
            self:SetHeight(self:GetStringHeight()+inset[3]+inset[4])
            local view=self.parent
            if view.scrollChild==self and view.scripts.OnScrollRangeChanged then
                view.scripts.OnScrollRangeChanged(view,0,view:GetVerticalScrollRange())
            end
        end
        if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self,false) end
    end
    function methods:GetText() return self.text or "" end
    -- Conservative synthetic layout metrics. The client measures native glyphs.
    function methods:GetStringWidth()
        local _,size=self:GetFont()
        local _,count=self:GetText():gsub("[^\128-\191]","")
        return count*size*.56
    end
    methods.GetUnboundedStringWidth=methods.GetStringWidth
    function methods:GetStringHeight()
        local _,size=self:GetFont()
        local cols=self:GetWidth()>0 and math.max(1,math.floor(self:GetWidth()/math.max(1,size*.56))) or math.huge
        local lines=0
        for line in (self:GetText().."\n"):gmatch("(.-)\n") do
            local count=0
            for _ in line:gmatch("[^\128-\191]") do count=count+1 end
            lines=lines+math.max(1,math.ceil(count/cols))
        end
        return math.ceil(size*1.3)*lines
    end
    function methods:IsMouseOver() return self.pointerOver==true end
    function methods:IsDraggingThumb() return self.draggingThumb==true end
    function methods:GetTop() return self.top end
    function methods:GetMinMaxValues() local a=self.SetMinMaxValuesArgs or {0,1}; return a[1],a[2] end
    function methods:SetFocus()
        if not self.enabled then return end
        for _,other in ipairs(s.nodes) do if other~=self and other.focused then other:ClearFocus() end end
        self.focused=true; if self.scripts.OnEditFocusGained then self.scripts.OnEditFocusGained(self) end
    end
    function methods:ClearFocus() self.focused=false; if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end end
    function methods:HasFocus() return self.focused or false end
    function methods:SetHighlightColor(...) self.highlightColor={...} end
    function methods:HighlightText(a,b) self.highlight={a or 0,b or -1} end
    function methods:GetCursorPosition() return self.cursor or 0 end
    function methods:SetCursorPosition(v) self.cursor=math.max(0,math.min(#self:GetText(),v)) end
    function methods:Insert(value)
        local text=self:GetText(); local a,b=self.cursor or #text,self.cursor or #text
        if self.highlight then a,b=self.highlight[1],self.highlight[2]; if b<0 then b=#text end end
        self.text=text:sub(1,a)..value..text:sub(b+1); self.cursor=a+#value; self.highlight=nil
        if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self,true) end
    end
    function methods:Show() if self.kind=="GameTooltip" then self.showLines=self.showLines or {}; table.insert(self.showLines,#(self.addedLines or {})) end local old=self.shown; self.shown=true; if not old and self.scripts.OnShow then self.scripts.OnShow(self) end end
    function methods:Hide()
        local old=self.shown; self.shown=false
        -- Hiding the clicked frame or an ancestor ends the click's hardware event (Forever then blocks protected calls).
        if old and s.click then
            local f=s.click.frame
            while f do if f==self then s.click.lost=true; break end f=f.parent end
        end
        if old and self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    function methods:IsShown() return self.shown end
    function methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
    function methods:SetShown(v) if v then self:Show() else self:Hide() end end
    function methods:Enable() self.enabled=true end
    function methods:Disable() self.enabled=false end
    function methods:SetEnabled(v) self.enabled=not not v end
    function methods:IsEnabled() return self.enabled end
    -- A click is a hardware event until its frame (or an ancestor) is hidden. Calls made outside any click are not judged.
    function methods:Click(button)
        if not (self.enabled and self.scripts.OnClick) then return end
        local outer=s.click; s.click={frame=self}
        local ok,err=pcall(self.scripts.OnClick,self,button or "LeftButton")
        s.click=outer
        if not ok then error(err,0) end
    end
    function methods:CreateLine(name,layer) local v=node("Line",name,self); v.layer=layer; return v end
    function methods:SetStartPoint(...) self.startPoint={...} end
    function methods:SetEndPoint(...) self.endPoint={...} end
    function methods:SetThickness(value) self.thickness=value end
    function methods:CreateTexture(name,layer,template,sublevel) local v=node("Texture",name,self); v.layer=layer; v.sublevel=sublevel; return v end
    function methods:CreateFontString(name,layer,font) local v=node("FontString",name,self); v.layer=layer; v.font=font; return v end
    function methods:SetColorTexture(...) self.color={...} end
    function methods:SetTextColor(...) self.textColor={...} end
    function methods:SetVertexColor(...) self.vertexColor={...} end
    function methods:SetDesaturated(value) self.desaturated=value end
    function methods:SetTexture(v,h,w) self.texture=v; self.wrap={h,w}; self.color=nil end
    function methods:SetTextureSliceMargins(...) self.sliceMargins={...} end
    function methods:ClearTextureSlice() self.sliceMargins=nil end
    function methods:SetHorizTile(v) self.horizTile=v end
    function methods:SetVertTile(v) self.vertTile=v end
    function methods:SetAtlas(v,useAtlasSize) self.atlas=v; self.useAtlasSize=useAtlasSize; self.texCoord=nil end
    function methods:GetAtlas() return self.atlas end
    function methods:SetTexCoord(...) self.texCoord={...} end
    function methods:SetRotation(v) self.rotation=v end
    function methods:SetOrientation(v) self.orientation=v end
    function methods:SetShadowColor(...) self.shadowColor={...} end
    function methods:SetShadowOffset(...) self.shadowOffset={...} end
    function methods:SetSpacing(v) self.spacing=v end
    function methods:SetThumbTexture(v) self.thumbAsset=v; self.thumb=node("Texture",nil,self) end
    function methods:GetThumbTexture() return self.thumb end
    function methods:SetFontObject(v) self.font=v end
    function methods:SetFont(...) self.fontStyle={...} end
    function methods:GetFont()
        if self.fontStyle then return e.unpack(self.fontStyle) end
        -- Deterministic stand-ins, not measured Forever font paths or metrics.
        local object=tostring(self.font or "GameFontNormal")
        local size=object:find("Large",1,true) and 16 or (object:find("Small",1,true) and 10 or 12)
        return "SIMULATED_NATIVE_FONT",size,""
    end
    function methods:SetJustifyH(v) self.justifyH=v end
    function methods:SetJustifyV(v) self.justifyV=v end
    function methods:SetFrameStrata(v) self.strata=v end
    function methods:GetFrameStrata() return self.strata or (self.parent and self.parent:GetFrameStrata()) or "MEDIUM" end
    function methods:SetFrameLevel(v) self.level=v end
    function methods:GetFrameLevel() return self.level or (self.parent and self.parent:GetFrameLevel()+1) or 0 end
    function methods:SetToplevel(v) self.topLevel=v end
    function methods:Raise() self.raises=(self.raises or 0)+1 end
    function methods:SetScale(v) self.scale=v end
    function methods:GetScale() return self.scale or 1 end
    function methods:GetEffectiveScale() return self:GetScale()*(self.parent and self.parent:GetEffectiveScale() or 1) end
    function methods:GetCenter() return 1190,90 end -- deterministic drag fixture, not native coordinates
    function methods:SetChecked(v) self.checked=v end
    function methods:GetChecked() return self.checked end
    function methods:SetOwner(owner,anchor) self.owner=owner; self.ownerAnchor=anchor end
    function methods:GetOwner() return self.owner end
    function methods:AddLine(v,r,g,b) self.text=(self.text or "").."\n"..v; self.addedLines=self.addedLines or {}; table.insert(self.addedLines,{v,r,g,b}) end
    function methods:SetScrollChild(v) self.scrollChild=v end
    function methods:SetVerticalScroll(v) self.verticalScroll=v; if self.scripts.OnVerticalScroll then self.scripts.OnVerticalScroll(self,v) end end
    function methods:GetVerticalScroll() return self.verticalScroll or 0 end
    function methods:GetVerticalScrollRange() return math.max(0,self.scrollChild:GetHeight()-self:GetHeight()) end
    -- Known input configuration methods: retained for contract inspection.
    for _,k in ipairs({"SetMovable","SetClampedToScreen","SetUserPlaced","EnableMouse","EnableMouseWheel","SetMouseClickEnabled","SetMouseMotionEnabled","SetPropagateMouseClicks","SetPropagateMouseMotion","RegisterForDrag","RegisterForClicks","SetAutoFocus","SetMultiLine","SetMaxLetters","SetTextInsets","SetNumeric","SetObeyStepOnDrag","SetMinMaxValues","SetValueStep","SetHitRectInsets","SetAlpha","SetWordWrap","SetNonSpaceWrap","SetClipsChildren","SetMaxLines"}) do
        methods[k]=function(self,...) self[k.."Args"]={...} end
    end
    -- HasRestrictions setters: the client blocks addon calls in combat lockdown (ADDON_ACTION_BLOCKED).
    for _,k in ipairs({"SetPropagateMouseClicks","SetPropagateMouseMotion","SetPropagateKeyboardInput","SetPassThroughButtons"}) do
        local record=methods[k]
        methods[k]=function(self,...)
            if type(e.InCombatLockdown)=="function" and e.InCombatLockdown() then
                s.blockedCalls=(s.blockedCalls or 0)+1; error("restricted in combat: "..k)
            end
            if record then record(self,...) else self[k.."Args"]={...} end
        end
    end
    -- Animation fakes record settings, Play and Stop only; nothing runs or finishes by itself.
    function methods:CreateAnimationGroup()
        local g=setmetatable({animations={},scripts={},plays=0,stops=0},{__index=methods})
        self.animationGroups=self.animationGroups or {}
        self.animationGroups[#self.animationGroups+1]=g
        return g
    end
    function methods:CreateAnimation(kind)
        local a=setmetatable({type=kind},{__index=methods})
        self.animations[#self.animations+1]=a
        return a
    end
    function methods:Play() self.playing=true; self.plays=self.plays+1 end
    function methods:Stop() self.playing=false; self.stops=self.stops+1 end
    function methods:IsPlaying() return self.playing==true end
    for _,k in ipairs({"SetOrder","SetDuration","SetStartDelay","SetSmoothing","SetFromAlpha","SetToAlpha","SetScaleFrom","SetScaleTo","SetOrigin","SetOffset","SetToFinalAlpha","SetBlendMode"}) do
        methods[k]=function(self,...) self[k.."Args"]={...} end
    end
    function methods:StartMoving() self.moving=true end
    function methods:StopMovingOrSizing() self.moving=false end
    function methods:SetValue(v) self.value=v; if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self,v) end end
    function methods:GetValue() return self.value or 0 end
    e.CreateFrame=function(kind,name,parent,template) local f=node(kind,name,parent); f.template=template; return f end
    e.GetCursorPosition=function() return 1210,110 end
    e.IsMouseButtonDown=function(button) return button=="LeftButton" and s.leftDown==true end
    -- Forever exposes this extension; Fengari's standard math library does not.
    e.math=setmetatable({atan2=math.atan2 or function(y,x) return math.atan(y,x) end},{__index=math})
    e.UIParent=node("Frame","UIParent"); e.UIParent:SetSize(viewport and viewport[1] or 1280,viewport and viewport[2] or 800)
    e.Minimap=node("Frame","Minimap",e.UIParent); e.Minimap:SetSize(140,140); e.Minimap:SetPoint("TOPRIGHT",e.UIParent,"TOPRIGHT",-20,-20)
    e.GameTooltip=node("GameTooltip","GameTooltip",e.UIParent); e.GameTooltip:Hide()
    s.env=e
    local namespace={}
    s.namespace=namespace
    -- Load the runnable package's real entry order, including future small modules.
    -- Fengari intentionally has no io.open; the Python/scene caller provides the TOC text.
    local addon=assert(os.getenv("WHOWHO_ADDON_ROOT"),"set WHOWHO_ADDON_ROOT to the addon directory")
    local tocText=assert(os.getenv("WHOWHO_PREVIEW_TOC"),"set WHOWHO_PREVIEW_TOC to the actual addon TOC contents")
    for line in (tocText.."\n"):gmatch("([^\n]*)\n") do
        local file=line:match("^%s*(.-)%s*$")
        if file~="" and file:sub(1,1)~="#" then
            assert(file:match("^[A-Za-z][A-Za-z0-9]*%.lua$"),"invalid Lua entry in TOC")
            local path=addon.."/"..file
            local chunk
            if _VERSION=="Lua 5.1" then chunk=assert(loadfile(path)); setfenv(chunk,e) else chunk=assert(loadfile(path,"t",e)) end
            chunk("WhoWho",namespace)
            s.loadedFiles[#s.loadedFiles+1]=file
        end
    end
    function s:event(event,...)
        local limit=#self.nodes
        for i=1,limit do local f=self.nodes[i]; if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f,event,...) end end
    end
    -- What the client's CloseSpecialWindows does (Escape, full-screen panel, world entry): every shown special frame is hidden.
    function s:closeSpecialWindows()
        for _,name in ipairs(e.UISpecialFrames or {}) do
            if e[name] and e[name]:IsShown() then e[name]:Hide() end
        end
    end
    function s:fire(f,event,...) assert(f and f.scripts[event],"missing widget handler "..event); return f.scripts[event](f,...) end
    -- Tests supply the rectangles hit by one synthetic pointer. This models
    -- input ownership only; native frame hit testing is a client check.
    function s:routePointer(candidates,event,...)
        local hits={}
        for _,node in ipairs(self.nodes) do node.pointerOver=false end
        for _,target in ipairs(candidates) do
            if target:IsVisible() then
                local depth,ancestor=0,target
                while ancestor do ancestor.pointerOver=true; depth=depth+1; ancestor=ancestor.parent end
                local mouse=target.EnableMouseArgs
                local enabled=mouse and mouse[1] or (not mouse and (target.kind=="Button" or target.kind=="Slider"))
                if event=="OnMouseWheel" then
                    enabled=target.EnableMouseWheelArgs and target.EnableMouseWheelArgs[1]
                elseif event=="OnEnter" or event=="OnLeave" then
                    if target.SetMouseMotionEnabledArgs then enabled=target.SetMouseMotionEnabledArgs[1] end
                elseif target.SetMouseClickEnabledArgs then
                    enabled=target.SetMouseClickEnabledArgs[1]
                end
                if enabled then hits[#hits+1]={frame=target,depth=depth,level=target:GetFrameLevel()} end
            end
        end
        table.sort(hits,function(a,b)
            if a.level~=b.level then return a.level>b.level end
            if a.depth~=b.depth then return a.depth>b.depth end
            return a.frame.id>b.frame.id
        end)
        local owner=hits[1] and hits[1].frame
        if event=="OnEnter" and self.hoverOwner~=owner then
            local old=self.hoverOwner
            if old and old.scripts.OnLeave then old.scripts.OnLeave(old) end
            self.hoverOwner=owner
        end
        for _,hit in ipairs(hits) do
            local frame=hit.frame
            if event=="OnClick" then frame:Click(...)
            elseif frame.scripts[event] then frame.scripts[event](frame,...) end
            local pass=frame.SetPropagateMouseClicksArgs
            if event=="OnEnter" then pass=frame.SetPropagateMouseMotionArgs end
            if event=="OnMouseWheel" or not (pass and pass[1]) then break end
        end
        return owner
    end
    return e.WhowhoPreview,s,e
end
-- H.fresh for a player who has answered the one-time window, so its timer stays out of the spec.
-- With no save of its own the change log counts as seen too: no update banner, as on a new install.
function H.answered(root,prefs,viewport,manual)
    prefs=prefs or {}
    local untouched=next(prefs)==nil
    prefs.leaderboardNoticeSeen=true
    local p,s,e=H.fresh(root,prefs,viewport,manual)
    if untouched then prefs.changelogSeen=p.Changelog.entries[1].version end
    return p,s,e
end

return H
