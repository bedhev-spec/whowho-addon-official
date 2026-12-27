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

for _,locale in ipairs({"enUS","frFR","deDE"}) do
    local shared,stacked=0,0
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
                    -- Forever classes and roles: the role is never cut; it shares the meta line when it fits, else sits under it.
                    local keep,level,role=S.selected.class,S.selected.level,S.selected.role
                    local paneRight=S.details:GetWidth()-25
                    local seen={}
                    local resized=false
                    local function verify(ttag)
                        S.RenderRecord(S.selected,false); S.ArrangeRecordText()
                        local roleW=d.role:GetWidth()
                        local first=d.role.points[1]
                        local gap=d.icon:IsShown() and 24 or 8
                        local text=d.meta:GetText()
                        d.meta:SetText(d.metaLine.."  ·"); local wide=d.meta:GetStringWidth(); d.meta:SetText(text)
                        local natural=math.ceil(d.role:GetUnboundedStringWidth())
                        local fits=25+wide+gap+natural<=paneRight
                        local rx=fits and 25+wide+gap or 25+(d.icon:IsShown() and 22 or 0)
                        seen[fits]=true
                        check(roleW==natural and roleW>0 and roleW==math.floor(roleW),ttag.." role keeps its natural width: "..roleW)
                        check(#d.role.points==1,ttag.." role has one anchor: "..#d.role.points)
                        check(rx+roleW<=paneRight,ttag.." role ends inside the pane: "..(rx+roleW))
                        check(not d.icon:IsShown() or rx-22>=25,ttag.." icon starts inside the pane")
                        check(fits==(first[1]=="LEFT" and first[3]=="RIGHT" and first[4]==gap),ttag.." role on the meta line only when it fits")
                        check(fits or (first[1]=="TOPLEFT" and first[3]=="BOTTOMLEFT" and first[4]==(d.icon:IsShown() and 22 or 0)),ttag.." role on its own line under the meta")
                        check((text:find("  ·$")~=nil)==fits,ttag.." separator only on the shared line: "..text)
                        local bottom=top(d.meta)+(fits and math.max(d.meta:GetStringHeight(),d.role:GetStringHeight()) or d.meta:GetStringHeight()+d.role:GetHeight())
                        check(top(S.editButton)>=bottom,ttag.." toolbar below the role line")
                    end
                    for _,class in ipairs({"WARLOCK","HUNTER","WARRIOR","PALADIN","PRIEST","MAGE"}) do
                        for _,r in ipairs({"HEALER","TANK","DAMAGER",false}) do
                            S.selected.class=class; S.selected.level=60; S.selected.role=r or nil
                            verify(tag.." "..class.." "..tostring(r))
                            if d.role.points[1][1]=="TOPLEFT" and not resized then -- stacked: resizing re-arranges without a re-render
                                resized=true
                                local w,h=S.details:GetWidth(),S.details:GetHeight()
                                S.details:SetSize(w+600,h); S.ArrangeRecordText()
                                local f=d.role.points[1]
                                check(d.meta:GetText():find("  ·$")~=nil,tag.." widened pane restores the separator")
                                check(#d.role.points==1 and f[1]=="LEFT" and f[3]=="RIGHT",tag.." widened pane puts the role on the meta line")
                                S.details:SetSize(w,h); S.ArrangeRecordText()
                                f=d.role.points[1]
                                check(d.meta:GetText():find("  ·$")==nil and f[1]=="TOPLEFT",tag.." shrunk pane stacks the role again without the dot")
                            end
                        end
                    end
                    S.selected.class="WARLOCK"; S.selected.role="HEALER"
                    local sel=S.selected
                    S.nav.blacklist:Click(); S.nav.friend:Click(); S.Select(record) -- Friend, Blacklist, Friend
                    check(S.selected==sel,tag.. " same record after the round trip")
                    S.selected.class="WARLOCK"; S.selected.level=60; S.selected.role="HEALER"
                    verify(tag.." after Blacklist and back")
                    shared=shared+(seen[true] and 1 or 0); stacked=stacked+(seen[false] and 1 or 0)
                    S.selected.class,S.selected.level,S.selected.role=keep,level,role
                    S.RenderRecord(S.selected,false); S.ArrangeRecordText()
                else
                    -- Check class takes the Check status slot on a classless entry: the name then yields 32 px, as for a Friend.
                    check(button:IsShown()==(not S.selected.class and not S.selected.blacklistSavedClass and not S.selected.blacklistWhoClass)
                        and d.nameView:GetWidth()==pane-(button:IsShown() and 32 or 0),tag.." Blacklist name keeps the full width unless Check class is offered")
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
    check(shared>0 and stacked>0,locale.." both the shared-line and the second-line layouts were measured")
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
