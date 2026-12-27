-- One title height: every page title sits at the Friends position and its header rule matches. Simulated widgets.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

for _,language in ipairs({"enUS","frFR","deDE"}) do
    for _,width in ipairs({1284,1054,724}) do
        local p,s=H.fresh(root,{language=language},{width,800},{region=3,time=100})
        s:event("ADDON_LOADED","WhoWho"); p.Toggle()
        local S=p.Shell
        local tag=" "..language.." at "..width
        local function title(frame,header)
            local _,x,y=frame:GetPoint()
            return {x=x,y=y,height=frame:GetHeight(),justify=frame.justifyV,font=frame.fontRole,band=header:GetHeight()}
        end
        local pages={}
        for _,key in ipairs({"friend","blacklist","guildBlacklist"}) do
            S.nav[key]:Click(); S.Layout()
            pages[#pages+1]={key,title(S.pageTitle,S.rosterHeader)}
        end
        S.nav.encounters:Click(); S.Layout()
        pages[#pages+1]={"encounters",title(S.encounters.title,S.encounters.header)}
        S.nav.achievements:Click(); S.Layout()
        pages[#pages+1]={"achievements",title(S.achievements.title,S.achievements.header)}
        S.nav.settings:Click(); S.Layout()
        pages[#pages+1]={"settings",title(S.settings.title,S.settings.header)}
        local settings=S.settings
        local tabY=select(3,S.settingsTabs.alerts:GetPoint())
        local function find(frame,match)
            for _,child in ipairs(frame.children or {}) do
                if match(child) then return child end
                local found=find(child,match)
                if found then return found end
            end
        end
        local rule=find(settings,function(f) return f.kind=="Texture" and f:GetHeight()==1 and select(3,f:GetPoint())==-110 end)
        local view=find(settings,function(f) return f.kind=="ScrollFrame" end)
        local group=find(settings,function(f) return f.caption and f.caption:GetText()==p.L("Update Friends automatically") end)
        check(tabY==-71 and rule and view and select(3,view:GetPoint())==-123 and group and select(3,group:GetPoint())==-135
            and select(3,S.automaticTarget:GetPoint())==-165,
            "Settings tabs at 71, tab rule 110, content top 123, first group 135, first row 165"..tag)
        local base=pages[1][2]
        check(base.y==-15 and base.height==36 and base.justify=="MIDDLE","Friends title at 15, 36 high, middle"..tag)
        for _,page in ipairs(pages) do
            local t=page[2]
            check(t.x==base.x and t.y==base.y and t.height==base.height and t.justify=="MIDDLE",page[1].." title matches Friends"..tag)
            check(t.band==base.band,page[1].." header rule matches Friends"..tag)
        end
    end
end
print(("RESULT page-titles %d passed"):format(count))
