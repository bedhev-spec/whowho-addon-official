-- Shared world for the Battle.net page specs: a fake Battle.net, a booted window and what is on screen. Simulated client.
return function(root,H)
local K={count=0}

function K.check(cond,msg)
    K.count=K.count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
function K.eq(a,b,msg) K.check(a==b,msg.." (got "..tostring(a)..", want "..tostring(b)..")") end
function K.done(name)
    K.check(H.forbiddenCalls==0,"no forbidden native call")
    print(("RESULT %s %d passed; simulated Battle.net client"):format(name,K.count))
end

-- One account with one character in Forever. Extra fields replace the character's; `tag`, `afk`, `dnd` are the account's.
function K.friend(name,extra)
    local game={isOnline=true,clientProgram="WoW",wowProjectID=30,isInCurrentRegion=true,characterName=name,
        playerGuid="Player-1-"..name:gsub(".",function(c) return ("%02X"):format(c:byte()) end),gameAccountID=#name,factionName="Alliance",classFilename="HUNTER",characterLevel=47,areaName="Desolace"}
    local account={battleTag=name:match("^%S+").."#1234"}
    for key,value in pairs(extra or {}) do
        if key=="tag" then account.battleTag=value or nil
        elseif key=="afk" then account.isAFK=value elseif key=="dnd" then account.isDND=value
        else game[key]=value or nil end
    end
    return {account=account,game=game}
end

-- options: width, theme, language, friends (list of K.friend).
function K.world(options)
    options=options or {}
    local p,s,e=H.fresh(root,options.theme and {theme=options.theme} or {},{options.width or 1284,800},{region=3,time=100})
    local client={friends=options.friends or {},connected=true,enabled=true,sent={},named={},reads=0,accountName=0}
    local W={p=p,s=s,e=e,client=client}
    e.WOW_PROJECT_ID=30
    e.RAID_CLASS_COLORS={HUNTER={},MAGE={},DRUID={},PRIEST={},SHAMAN={},ROGUE={},WARRIOR={}}
    e.BNConnected=function() return client.connected end
    e.BNGetNumFriends=function() return #client.friends end
    e.C_BattleNet={
        IsBattleNetFriendsListEnabled=function() return client.enabled end,
        GetFriendNumGameAccounts=function() client.reads=client.reads+1; return 1 end,
        GetFriendGameAccountInfo=function(i) return client.friends[i].game end,
        -- The real name must never be read.
        GetFriendAccountInfo=function(i)
            return setmetatable({},{__index=function(_,key)
                if key=="accountName" then client.accountName=client.accountName+1 end
                return client.friends[i].account[key]
            end})
        end,
        InviteFriend=function(id) client.sent[#client.sent+1]=id end,
    }
    e.InCombatLockdown=function() return false end
    e.IsInRaid=function() return false end
    e.GetNumSubgroupMembers=function() return 0 end
    e.UnitExists=function(unit) return unit=="player" end
    e.UnitIsPlayer=function(unit) return unit=="player" end
    e.GetUnitName=function() return "Current Character" end
    e.UnitGUID=function() return "Player-1-ME" end
    e.UnitFactionGroup=function() return "Alliance" end
    e.UnitInParty=function() return false end
    e.UnitInRaid=function() return nil end
    e.C_PartyInfo={CanInvite=function() return true end,InviteUnit=function(name) client.named[#client.named+1]=name end}
    if options.theme then W.skin=dofile(root.."/tests/addon/skin_support.lua")(root,H); W.skin.install(e) end
    if options.language then e.GetLocale=function() return options.language end end
    s:event("ADDON_LOADED","WhoWho"); s:event("PLAYER_LOGIN")

    function W.save(name,membership,note,role)
        assert(p.manual.save(nil,membership or "friend",name,note or "",role,membership=="blacklist" and {"other"} or nil))
    end
    function W.record(name)
        for _,record in ipairs(p.manual.records) do if record.fullName==name then return record end end
    end
    function W.open(view)
        p.Toggle()
        W.S=p.Shell
        if view then W.view(view) end
        return W.S
    end
    function W.view(view) W.S.friendsSwitch.buttons[view]:Click() end
    -- The rows on screen, top to bottom.
    function W.rows()
        local out={}
        for _,row in ipairs(W.S.rows) do if row:IsShown() then out[#out+1]=row end end
        return out
    end
    function W.names()
        local out={}
        for _,row in ipairs(W.rows()) do out[#out+1]=row.record.fullName end
        return table.concat(out,",")
    end
    function W.row(name,membership)
        for _,row in ipairs(W.rows()) do
            if row.record.fullName==name and (not membership or row.record.membership==membership) then return row end
        end
        K.check(false,"no row for "..name.." in "..W.names())
    end
    function W.select(name,membership) W.row(name,membership):Click(); return W.S.selected end
    function W.press(button) button.scripts.OnMouseDown(button,"LeftButton") end
    function W.release(button) button:Click("LeftButton") end
    -- Battle.net events reach the screen on the next frame.
    local frame
    for _,node in ipairs(s.nodes) do if node.events.BN_CONNECTED then frame=node end end
    W.frame=frame
    function W.events(...)
        for _,event in ipairs({...}) do s:event(event) end
        if frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame,.02) end
    end
    -- Visible text under a frame, in creation order.
    function W.texts(owner)
        local out={}
        local function walk(f)
            for _,child in ipairs(f.children or {}) do
                if child.kind=="FontString" and child:IsVisible() and child:GetText()~="" then out[#out+1]=child:GetText() end
                walk(child)
            end
        end
        walk(owner)
        return table.concat(out,"|")
    end
    function W.detail() return W.texts(W.S.details) end
    function W.footer() return W.S.footer:GetText() end
    return W
end

return K
end
