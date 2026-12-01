-- The detail name shares the page title's baseline; the meta line stays under it. Simulated: baseline = line centre + .3 em.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,label) count=count+1; assert(value,label) end
local function top(widget) local _,_,y=widget:GetPoint(); return -y end
local function baseline(label,boxTop,boxHeight)
    local _,size=label:GetFont()
    return boxTop+boxHeight/2+.3*size
end

for _,locale in ipairs({"enUS","frFR"}) do
    for _,viewport in ipairs({{1280,800},{1000,800},{700,800}}) do
        local p,s,e=H.fresh(root,nil,viewport,{region=3,time=100})
        e.GetLocale=function() return locale end
        s:event("ADDON_LOADED","WhoWho"); p.Toggle()
        local S,A=p.Shell,p.manual
        assert(A.save(nil,"friend","Fenris Kozo","",nil))
        assert(A.save(nil,"blacklist","Villain Kin","",nil,{"other"}))
        assert(A.save(nil,"friend","Abcdefghijkl Mnopqrstuvwx","",nil))
        assert(A.save(nil,"blacklist","Bcdefghijkl Mnopqrstuvwx","",nil,{"other"}))
        S.Refresh()
        for _,section in ipairs({"friend","blacklist"}) do
            S.nav[section]:Click()
            local d=S.detail
            local shift=S.layoutMode=="compact" and 53 or 0
            local short
            local base=locale.." "..viewport[1].." "..section
            for _,wrapped in ipairs({false,true}) do
                local record
                for _,item in ipairs(S.filtered) do
                    if (#item.fullName>20)==wrapped then record=item; break end
                end
                if not record then error(base.." no record") end
                S.Select(record); if not wrapped then short=record end
                local tag=base..(wrapped and " wrapped" or "")
                local lineHeight=math.ceil(select(2,d.name:GetFont())*1.3)
                -- Wide and compact panes fit the long name on one line; the 1000 px pane wraps it.
                local wraps=d.nameView:GetHeight()>lineHeight
                check(not wraps or wrapped,tag.." short name stays on one line")
                -- A Friend name makes room for Check status, so it wraps sooner than a Blacklist name.
                check(not wrapped or wraps==(d.nameView:GetWidth()<math.ceil(d.name:GetUnboundedStringWidth())),tag.." long name wraps only past its width")
                local pane=S.details:GetWidth()-50
                local button=S.checkStatus
                if section=="friend" then
                    local _,bx,by=button:GetPoint()
                    check(button:IsShown() and d.nameView:GetWidth()==pane-32 and bx==25+pane-24 and -by==top(d.nameView)+math.floor((lineHeight-24)/2),tag.." Check status stays on the first name line, name 32 px narrower")
                    -- Longest class, level and role: the meta line ends inside the pane; no gap without an icon.
                    local keep,level,role=S.selected.class,S.selected.level,S.selected.role
                    for _,r in ipairs({false,"TANK"}) do
                        S.selected.class="DEATHKNIGHT"; S.selected.level=60; S.selected.role=r or nil
                        S.RenderRecord(S.selected,false); S.ArrangeRecordText()
                        local _,_,_,gap=d.role:GetPoint(#d.role.points)
                        local roleWidth=d.role:GetWidth(); if roleWidth==0 then roleWidth=d.role:GetStringWidth() end -- unset width = natural text
                        local edge=25+d.meta:GetStringWidth()+gap+roleWidth
                        check(edge<=S.details:GetWidth()-25,tag.." meta line ends inside the pane: "..edge.." role "..tostring(r))
                        check((r or not d.icon:IsShown()) and (not r or d.icon:IsShown()) and gap==(r and 24 or 8),tag.." role gap follows the icon: "..gap)
                    end
                    S.selected.class,S.selected.level,S.selected.role=keep,level,role
                    S.RenderRecord(S.selected,false); S.ArrangeRecordText()
                else
                    check(not button:IsShown() and d.nameView:GetWidth()==pane,tag.." Blacklist name keeps the full width")
                end
                if wrapped then -- the name keeps its restored width after the one-line measure
                    check(d.name:GetWidth()>0 and d.name:GetWidth()==d.nameView:GetWidth(),tag.." name width restored after the one-line measure")
                    check(not wraps or math.ceil(d.name:GetStringHeight())>lineHeight,tag.." wrapped name still wraps at the restored width")
                end
                if shift==0 then
                    local title=baseline(S.pageTitle,top(S.pageTitle),S.pageTitle:GetHeight())
                    local line=baseline(d.name,top(d.nameView),lineHeight)
                    check(math.abs(title-line)<=.1,tag.." first-line baseline "..line.." vs title "..title)
                else
                    check(top(d.nameView)>=top(S.backButton)+S.backButton:GetHeight(),tag.." name box below the Back button")
                end
                check(top(d.meta)>=top(d.nameView)+d.nameView:GetHeight(),tag.." meta stays below the name")
            end
            S.Select(nil)
            check(top(d.prompt)==23+shift,base.." empty prompt top "..top(d.prompt))
            S.Select(short)
        end
    end
end
do -- a name past two lines clamps its view to 57
    local p,s,e=H.fresh(root,nil,{700,800},{region=3,time=100})
    s:event("ADDON_LOADED","WhoWho"); p.Toggle()
    local S=p.Shell
    local long=string.rep("Abcdefghij",8).." "..string.rep("Klmnopqrst",8)
    assert(p.manual.save(nil,"blacklist",long,"",nil,{"other"}))
    S.Refresh(); S.nav.blacklist:Click(); S.Select(S.filtered[1])
    check(math.ceil(S.detail.name:GetStringHeight())>57,"long name overflows two lines "..S.detail.name:GetStringHeight())
    check(S.detail.nameView:GetHeight()==57,"long name view clamped to 57, got "..S.detail.nameView:GetHeight())
end
print("RESULT detail-name-align "..count.." passed; simulated, no client look established")
