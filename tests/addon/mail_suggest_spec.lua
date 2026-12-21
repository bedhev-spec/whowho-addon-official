-- Mail recipient suggestions: Friends first and teal in the Send Mail To box. Simulated client; no taint proof.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local MAIL="Blizzard_MailFrame"

-- Blizzard's side: the editbox with its source and params, the paint function (hooked as hooksecurefunc does) and five buttons.
-- late: the mail frame is not loaded at boot. blizzard: what C_AutoComplete answers.
local function rig(opts)
    opts=opts or {}
    local config={region=3,time=100}
    local p,s,e=H.fresh(root,opts.prefs,nil,config)
    local w={calls={},painted=0,blizzard=opts.blizzard or {},sets=0,reports={}}
    e.Enum={AutoCompletePriority={Friend=7,Other=1}}
    e.AUTOCOMPLETE_MAX_BUTTONS=5
    e.AUTOCOMPLETE_LIST={MAIL={include=11,exclude=22}}
    e.Ambiguate=function(name) return name end
    w.colorblind=false
    e.CVarCallbackRegistry={GetCVarValueBool=function(_,name) return name=="colorblindMode" and w.colorblind end}
    e.C_AutoComplete={GetAutoCompleteResults=function(text,num,cursor,full,...)
        w.calls[#w.calls+1]={text=text,num=num,extra={...}}
        local out={}
        for i,entry in ipairs(w.blizzard) do if i<=num then out[i]=entry end end
        return out
    end}
    e.AutoCompleteEditBox_SetAutoCompleteSource=function(box,source,...)
        w.sets=w.sets+1
        box.autoCompleteSource=source
        box.autoCompleteParams={...}
    end
    e.AutoComplete_UpdateResults=function(_,results,context)
        w.painted=w.painted+1
        local max=e.AUTOCOMPLETE_MAX_BUTTONS
        for i=1,math.min(#results,max) do
            local button=e["AutoCompleteButton"..i]
            button.nameInfo=results[i]
            if i==max and #results>max then button:SetText("..."); button.disabled=true
            else button:SetText(e.Ambiguate(results[i].name,context or "all")); button.disabled=false end
        end
    end
    local hooks=0
    e.hooksecurefunc=function(name,fn)
        if name~="AutoComplete_UpdateResults" then return end
        hooks=hooks+1
        local original=e[name]
        e[name]=function(...) original(...); fn(...) end
    end
    for i=1,5 do e["AutoCompleteButton"..i]={SetText=function(self,text) self.text=text end,text=""} end
    local function box()
        local b={}
        e.SendMailNameEditBox=b
        e.AutoCompleteEditBox_SetAutoCompleteSource(b,e.C_AutoComplete.GetAutoCompleteResults,e.AUTOCOMPLETE_LIST.MAIL.include,e.AUTOCOMPLETE_LIST.MAIL.exclude)
        w.sets=0; w.box=b
    end
    if not opts.late then box() end
    s.errorHandler=function(err) w.reports[#w.reports+1]=err end
    s:event("ADDON_LOADED","WhoWho")
    w.p,w.s,w.e,w.config=p,s,e,config
    w.hooks=function() return hooks end
    w.box=w.box or nil
    function w.friend(name,favorite)
        assert(p.manual.save(nil,"friend",name,"",nil))
        if favorite then assert(p.manual.setFavorite(p.manual.store.find(3,name),true)) end
    end
    function w.suggest(text,num) return w.box.autoCompleteSource(text,num or 6,1,true,e.AUTOCOMPLETE_LIST.MAIL.include,e.AUTOCOMPLETE_LIST.MAIL.exclude) end
    function w.names(list) local t={}; for i,x in ipairs(list) do t[i]=x.name end; return table.concat(t,",") end
    return w
end

-- Friends first, then Blizzard's without duplicates; priority Friend; favourites first, then by name.
do
    local w=rig({blizzard={{name="Mirror Image",priority=1},{name="Mira Stone",priority=2},{name="Mirabel Fox",priority=1}}})
    check(w.sets==1 and w.box.autoCompleteSource~=w.e.C_AutoComplete.GetAutoCompleteResults,"boot replaces the source once")
    check(w.box.autoCompleteParams[1]==11 and w.box.autoCompleteParams[2]==22,"the box keeps its include and exclude")
    w.friend("Mira Stone"); w.friend("Mirko Vale"); w.friend("Zed Mira",true); w.friend("Mirana Dawn",true)
    local list=w.suggest("mir")
    check(w.names(list)=="Mirana Dawn,Mira Stone,Mirko Vale,Mirror Image,Mirabel Fox","favourites first, then by name, then Blizzard minus duplicates (got "..w.names(list)..")")
    check(list[1].priority==7 and list[4].priority==1,"Friends carry the Friend priority, Blizzard's keep theirs")
    check(w.calls[#w.calls].text=="mir" and w.calls[#w.calls].num==6,"Blizzard's source is asked with the same text and count")
    check(w.names(w.suggest("MIRA"))=="Mirana Dawn,Mira Stone,Mirror Image,Mirabel Fox","prefix match ignores case; Zed Mira starts with another letter")
    check(w.names(w.suggest("mira s"))=="Mira Stone,Mirror Image,Mirabel Fox","the prefix runs through the space")
    -- Cap: five Friends fill numResults, Blizzard's are cut.
    check(#w.suggest("mir",2)==2 and w.names(w.suggest("mir",2))=="Mirana Dawn,Mira Stone","the list is cut to numResults")
    -- Inline completion asks for one result: a Friend.
    check(w.names(w.suggest("mir",1))=="Mirana Dawn","inline completion takes a Friend")
    -- No Friend matches: Blizzard's own table is returned untouched. Empty text too.
    local plain=w.suggest("zzz")
    check(#plain==3 and plain[1].name=="Mirror Image","no Friend matches: Blizzard's list comes back whole")
    check(w.names(w.suggest(""))=="Mirror Image,Mira Stone,Mirabel Fox","empty text suggests no Friend")
end

-- Excluded: Blacklist, one-part draft, other region, a hidden typed text.
do
    local w=rig({blizzard={{name="Ravi Ash",priority=1}}})
    assert(w.p.manual.save(nil,"blacklist","Ravi Black","",nil,{"spam"}))
    assert(w.p.manual.save(nil,"friend","Ravi","",nil))
    w.friend("Ravi Good")
    check(w.names(w.suggest("ravi"))=="Ravi Good,Ravi Ash","Blacklist and one-part names are not suggested")
    check(w.names(w.suggest(w.s.secret))=="Ravi Ash","a hidden typed text returns Blizzard's list")
    check(w.names(w.suggest(nil))=="Ravi Ash","no typed text returns Blizzard's list")
end
do
    local w=rig()
    w.p.manual.region=4; w.config.region=4
    w.friend("Other Realmfolk")
    w.p.manual.region=3; w.config.region=3
    w.friend("Other Local")
    check(w.names(w.suggest("other"))=="Other Local","a Friend of another region is not suggested")
end

-- A hidden Blizzard name is kept without a comparison; a readable duplicate is removed even when spelled in another case.
do
    local w=rig({blizzard={{name="mira stone",priority=1},{priority=1},{name="Other Name",priority=1}}})
    w.friend("Mira Stone")
    w.blizzard[2]={name=w.s.secret,priority=1}
    local list=w.suggest("mira")
    check(#list==3 and list[1].name=="Mira Stone" and list[2].name==w.s.secret and list[3].name=="Other Name","duplicate removed folded; the hidden name stays")
end

-- Teal repaint on our entries only; colourblind mode and the setting.
do
    local w=rig({blizzard={{name="Mirror Image",priority=1}}})
    w.friend("Mira Stone")
    local list=w.suggest("mir")
    w.e.AutoComplete_UpdateResults(w.box,list,nil)
    check(w.e.AutoCompleteButton1.text=="|cff20B2AAMira Stone|r","our button is painted teal")
    check(not w.e.AutoCompleteButton1.text:lower():find("2fcb4f",1,true),"our button is not the group browser Friend green")
    check(w.e.AutoCompleteButton2.text=="Mirror Image","Blizzard's button keeps its own text")
    -- Same results, colourblind: nothing repainted.
    w.colorblind=true
    w.e.AutoComplete_UpdateResults(w.box,list,nil)
    check(w.e.AutoCompleteButton1.text=="Mira Stone","colourblind mode: Blizzard's label stays, no colour code")
    w.colorblind=false
    -- A Blizzard-only list never repaints, whatever a button held before.
    w.e.AutoComplete_UpdateResults(w.box,{{name="Mira Stone",priority=7}},nil)
    check(w.e.AutoCompleteButton1.text=="Mira Stone","an entry that is not ours is not painted, even with the same name")
    -- Setting off: Blizzard's list as it comes, and the next paint is plain.
    w.p.db.mailFriendSuggestions=false
    local off=w.suggest("mir")
    check(w.names(off)=="Mirror Image" and w.calls[#w.calls].text=="mir","setting off: Blizzard's results untouched")
    w.e.AutoComplete_UpdateResults(w.box,off,nil)
    check(w.e.AutoCompleteButton1.text=="Mirror Image","setting off: nothing is painted")
    w.p.db.mailFriendSuggestions=true
    check(w.names(w.suggest("mir"))=="Mira Stone,Mirror Image","turning it back on suggests again")
    check(w.hooks()==1,"the paint is hooked once")
end

-- More results than buttons: the last button stays Blizzard's "..."; Friends lead with at most three rows so two of Blizzard's names stay.
do
    local FR={"Fra Aa","Fra Bb","Fra Cc","Fra Dd","Fra Ee","Fra Ff"}
    local function layout(nf,nb,num)
        local blizzard={}
        for i=1,nb do blizzard[i]={name="Zed "..i,priority=1} end
        local w=rig({blizzard=blizzard})
        for i=1,nf do w.friend(FR[i]) end
        local list=w.suggest("fra",num or 6)
        local short={}
        for i,x in ipairs(list) do short[i]=x.name:gsub("^Fra (%a)%a$","F%1"):gsub("^Zed (%d+)$","B%1") end
        return table.concat(short,","),w,list
    end
    check(layout(5,10)=="FA,FB,B1,B2,B3,B4","5 Friends, 10 of Blizzard's: two Friends, then Blizzard's (got "..layout(5,10)..")")
    check(layout(5,1)=="FA,FB,FC,B1,FD,FE","5 Friends, 1 of Blizzard's: three Friends, the game's name, the rest (got "..layout(5,1)..")")
    check(layout(6,0)=="FA,FB,FC,FD,FE,FF","6 Friends, none of Blizzard's: four rows of names, then the ellipsis (got "..layout(6,0)..")")
    check(layout(5,0)=="FA,FB,FC,FD,FE","5 Friends fit in five rows")
    check(layout(3,2)=="FA,FB,FC,B1,B2","3 Friends and 2 of Blizzard's fit in five rows")
    check(layout(4,1)=="FA,FB,FC,FD,B1","4 Friends and 1 of Blizzard's fit in five rows")
    check(layout(5,10,1)=="FA","inline completion still takes the first Friend")
    local _,w,list=layout(6,1)
    w.e.AutoComplete_UpdateResults(w.box,list,nil)
    for i=1,3 do check(w.e["AutoCompleteButton"..i].text:find("20B2AA",1,true),"button "..i.." is teal") end
    check(w.e.AutoCompleteButton4.text=="Zed 1","the game's name keeps its own text")
    check(w.e.AutoCompleteButton5.text=="..." and w.e.AutoCompleteButton5.disabled,"the last button keeps Blizzard's ellipsis")
    assert(w.p.manual.save(nil,"friend","Per%cent Name","",nil)); assert(w.p.manual.store.find(3,"Per%cent Name"))
    local names=w.names(w.suggest("per"))
    check(not names:find("%",1,true),"a name with % is not suggested (inline completion stays safe)")
end

-- A failing wrapper falls back to Blizzard's list and reports; the next call works again.
do
    local w=rig({blizzard={{name="Mirror Image",priority=1}}})
    w.friend("Mira Stone")
    local find=w.p.manual.store.eachActive
    w.p.manual.store.eachActive=function() error("boom",0) end
    local list=w.suggest("mir")
    check(w.names(list)=="Mirror Image","a failure returns Blizzard's results alone")
    check(#w.reports==1 and tostring(w.reports[1]):find("boom"),"the failure is reported")
    check(w.reports[1]=="boom","the report carries the error's own text")
    w.p.manual.store.eachActive=find
    check(w.names(w.suggest("mir"))=="Mira Stone,Mirror Image","the wrapper works again afterwards")
end

-- A failing repaint is reported, never raised into Blizzard's paint; the button keeps Blizzard's text, the next paint is teal again.
do
    local w=rig({blizzard={{name="Mirror Image",priority=1}}})
    w.friend("Mira Stone")
    local list=w.suggest("mir")
    local button=w.e.AutoCompleteButton1
    local plain=button.SetText
    button.SetText=function(self,text)
        if text:find("20B2AA",1,true) then error("paint boom",0) end
        plain(self,text)
    end
    local ok=pcall(w.e.AutoComplete_UpdateResults,w.box,list,nil)
    check(ok,"a failing repaint does not raise into Blizzard's paint")
    check(#w.reports==1 and w.reports[1]=="paint boom","the repaint failure is reported once with its own text")
    check(button.text=="Mira Stone","the button keeps Blizzard's text after a failed repaint")
    button.SetText=plain
    w.e.AutoComplete_UpdateResults(w.box,list,nil)
    check(button.text=="|cff20B2AAMira Stone|r" and #w.reports==1,"the next paint is teal again, nothing more reported")
end

-- A failing source on every keystroke stays within the session budget: 3 reports per text, Blizzard's suggestions each time.
do
    local w=rig({blizzard={{name="Mirror Image",priority=1}}})
    w.friend("Mira Stone")
    w.p.manual.store.eachActive=function() error("flood boom",0) end
    local served=0
    for _=1,200 do
        w.config.time=w.config.time+10
        if w.names(w.suggest("mir"))=="Mirror Image" then served=served+1 end
    end
    check(served==200,"every failing keystroke still gets Blizzard's suggestions")
    check(#w.reports>=1 and #w.reports<=3 and w.reports[1]=="flood boom","200 failing keystrokes report the same text at most 3 times (got "..#w.reports..")")
end

-- Late install: the mail frame loads after boot.
do
    local w=rig({late=true,blizzard={{name="Mirror Image",priority=1}}})
    local frame=w.p.MailSuggest.frame
    check(frame and frame.events.ADDON_LOADED,"mail frame not loaded: a waiter listens for its addon")
    w.s:event("ADDON_LOADED","Blizzard_Other"); w.s:event("ADDON_LOADED",w.s.secret)
    check(w.hooks()==0,"another addon and a hidden name install nothing")
    local b={}
    w.e.SendMailNameEditBox=b
    w.e.AutoCompleteEditBox_SetAutoCompleteSource(b,w.e.C_AutoComplete.GetAutoCompleteResults,11,22)
    w.sets=0; w.box=b
    w.s:event("ADDON_LOADED",MAIL)
    check(w.sets==1 and w.hooks()==1 and not frame.events.ADDON_LOADED,"the mail addon loads: installed once, waiter stops")
    w.friend("Mira Stone")
    check(w.names(w.suggest("mir"))=="Mira Stone,Mirror Image","the late box suggests Friends")
    -- Repeats wrap nothing more.
    frame.scripts.OnEvent(frame,"ADDON_LOADED",MAIL)
    w.s:event("ADDON_LOADED",MAIL)
    w.p.MailSuggest.install()
    check(w.sets==1 and w.hooks()==1,"a repeated event or install does not wrap again")
end

-- The deferred hook throws: reported once, nothing raised from the event, the waiter stops, nothing hooks later.
do
    local w=rig({late=true,blizzard={{name="Mirror Image",priority=1}}})
    local frame=w.p.MailSuggest.frame
    local b={}
    w.e.SendMailNameEditBox=b
    w.e.AutoCompleteEditBox_SetAutoCompleteSource(b,w.e.C_AutoComplete.GetAutoCompleteResults,11,22)
    w.sets=0; w.box=b
    local native=w.p.manual.nativeRead
    local member=native.member
    native.member=function() native.member=member; error("hook boom",0) end
    check(pcall(w.s.event,w.s,"ADDON_LOADED",MAIL),"a failing deferred hook does not raise from the event")
    check(#w.reports==1 and w.reports[1]=="hook boom","the failed hook is reported once with its own text")
    check(not frame.events.ADDON_LOADED,"the waiter stops listening")
    w.p.MailSuggest.install()
    check(w.sets==0 and w.hooks()==0,"no later install hooks again: the feature stays off")
    check(w.names(w.suggest("mir"))=="Mirror Image","the box keeps Blizzard's own suggestions")
end

-- Missing parameters: the mail include and exclude are used.
do
    local w=rig({late=true})
    local b={}
    w.e.SendMailNameEditBox=b
    w.s:event("ADDON_LOADED",MAIL)
    check(b.autoCompleteParams[1]==11 and b.autoCompleteParams[2]==22 and b.autoCompleteSource,"without stored params the mail lists are used")
end

-- Old saves load with the setting on; an explicit false stays.
do
    check(rig({prefs={}}).p.db.mailFriendSuggestions==true,"a save without the key turns it on")
    check(rig({prefs={mailFriendSuggestions=false}}).p.db.mailFriendSuggestions==false,"an explicit false stays off")
end

print("RESULT mail_suggest "..count.." passed")
