-- One title height: every page title sits at the Friends position and its header rule matches. Simulated widgets.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

for _,language in ipairs({"enUS","frFR"}) do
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
        S.nav.settings:Click(); S.Layout()
        pages[#pages+1]={"settings",title(S.settings.title,S.settings.header)}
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
