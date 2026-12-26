-- The Battle.net and All lists of RosterModel, matched by the real store's holderId. Simulated client; no in-game proof.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,message)
    assert(value,message)
    count=count+1
end

local p,s=H.fresh(root,nil,nil,{region=3,time=100})
s:event("ADDON_LOADED","WhoWho")
local store,M=p.manual.store,p.RosterModel
local records={}
local function add(name,membership,guid,class)
    local record=assert(store.add({fullName=name,membership=membership,identityState="resolved",region=3,guid=guid,
        class=class,reasonIds=membership=="blacklist" and {"fraud"} or nil},100))
    records[#records+1]=record
    return record
end
local ari=add("Ari North","friend","g1","MAGE")
local bea=add("Bea North","friend",nil,"PRIEST")
local cyd=add("Cyd Oldname","friend","g3")
add("Dov North","friend","g4")
local eve=add("Eve North","blacklist","g5")
add("Gus North","friend","g7")

local function bn(name,guid,class,tag,status)
    return {name=name,guid=guid,class=class,level=20,zone="Durotar",faction="Horde",battleTag=tag,
        status=status or "online",gameAccountID=1}
end
local friends={
    bn("Ari North","g1","WARRIOR","Sun#1111","away"),
    bn("bea NORTH","g2",nil,"Moon#2222"),
    bn("Cyd Newname","g3","ROGUE","Star#3333","busy"),
    bn("Dov North","g9","DRUID","Rain#4444"),
    bn("Eve North","g5","HUNTER","Snow#5555"),
    bn("Ari South","g6",nil,"Wind#6666"),
    bn("Fay North",nil,"SHAMAN",nil),
    bn("Zed [North]",nil,nil,"Pct%.*#7777"),
}

local function holder(name,guid) return store.holderId(3,name,guid) end
local function copy(value)
    if type(value)~="table" then return value end
    local out={}
    for k,v in pairs(value) do out[k]=copy(v) end
    return out
end
local function same(a,b)
    if type(a)~="table" or type(b)~="table" then return a==b end
    for k,v in pairs(a) do if not same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local before={records=copy(records),friends=copy(friends)}

-- The list, its live map and the unfiltered rows, filtered as the caller of the two new views will.
local function view(name,criteria,source)
    local rows,live=M.FriendRows(name,records,source or friends,3,holder)
    criteria=criteria or {}
    criteria.section,criteria.sortByName,criteria.live="friend",true,live
    return M.Filter(rows,criteria),live,rows
end
local function names(list)
    local out={}
    for i,record in ipairs(list) do out[i]=record.fullName end
    return table.concat(out,", ")
end
local function row(list,name)
    for _,record in ipairs(list) do if record.fullName==name then return record end end
end

-- Battle.net: one new row per friend, saved people included.
do
    local list,live=view("battlenet")
    check(names(list)=="Ari North, Ari South, Cyd Newname, Dov North, Eve North, Fay North, Zed [North], bea NORTH","battlenet A to Z: "..names(list))
    check(names(view("battlenet",{descending=true}))=="bea NORTH, Zed [North], Fay North, Eve North, Dov North, Cyd Newname, Ari South, Ari North","battlenet Z to A")
    for _,record in ipairs(list) do
        check(record.membership=="battlenet" and record.region==3 and live[record.id].name==record.fullName,"a Battle.net row and its friend")
    end
    local first=row(list,"Ari North")
    check(same(first,{membership="battlenet",id=ari.id,region=3,fullName="Ari North",guid="g1",class="WARRIOR",level=20,saved=true}),
        "a saved Friend keeps its id, nothing saved copied")
    check(live[ari.id]==friends[1],"and is live under it")
    check(row(list,"Eve North").id~=eve.id,"a Blacklist entry's id is not taken")
    local twin=copy(friends[1]); twin.guid,twin.name=nil,"Ari North"
    local _,both,two=view("battlenet",nil,{friends[1],twin})
    check(two[1].id==ari.id and two[2].id=="bn:ari north" and both[ari.id]==friends[1] and both[two[2].id]==twin,
        "two friends held by one saved record stay two rows")
    check(row(list,"Fay North").id=="bn:fay north" and row(view("battlenet"),"Fay North").id=="bn:fay north","no GUID: a stable id from the folded name")
    check(#M.FriendRows("battlenet",records,nil,3,holder)==0,"no readable friends is an empty list")
end

-- All: the saved Friends themselves, plus a row for each friend who is none of them.
do
    local list,live=view("all")
    check(names(list)=="Ari North, Ari South, Bea North, Cyd Oldname, Dov North, Dov North, Eve North, Fay North, Gus North, Zed [North]","All A to Z: "..names(list))
    check(names(view("all",{descending=true}))=="Zed [North], Gus North, Fay North, Eve North, Dov North, Dov North, Cyd Oldname, Bea North, Ari South, Ari North","All Z to A")
    check(row(list,"Ari North")==ari and live[ari.id]==friends[1],"matched by GUID: the saved record itself, and it is live")
    check(row(list,"Bea North")==bea and live[bea.id]==friends[2],"a Friend without GUID is matched by name, any letter case")
    check(row(list,"Cyd Oldname")==cyd and live[cyd.id]==friends[3],"a renamed Friend with the same GUID is one row, the saved one")
    local dovs={}
    for _,record in ipairs(list) do if record.fullName=="Dov North" then dovs[record.membership]=record.id end end
    check(dovs.friend and dovs.battlenet=="bn:g9" and not live[dovs.friend],"same name under another GUID stays two rows")
    check(row(list,"Ari South").membership=="battlenet","same first name, another second name: two people")
    check(row(list,"Eve North").membership=="battlenet" and row(list,"Eve North")~=eve and not live[eve.id],"a Blacklist entry: only its Battle.net row")
    check(not live[row(list,"Gus North").id],"a Friend who is not on Battle.net is not live")
    local twin=copy(friends[1]); twin.guid=nil
    local held=view("all",nil,{friends[1],twin})
    check(row(held,"Ari North")==ari and names(held)=="Ari North, Bea North, Cyd Oldname, Dov North, Gus North",
        "two friends held by one saved record: only the saved row: "..names(held))
end

-- Search by name or BattleTag, literal; class filter.
do
    check(names(view("battlenet",{query="ari"}))=="Ari North, Ari South","search by name")
    check(names(view("battlenet",{query="SNOW#"}))=="Eve North","search by BattleTag, any case")
    check(names(view("all",{query="star#3"}))=="Cyd Oldname","a saved Friend is found by BattleTag in All")
    check(names(view("all",{query="oldname"}))=="Cyd Oldname","a saved Friend is found by its saved name")
    check(names(view("all",{query="NEWNAME"}))=="Cyd Oldname","a renamed Friend is found by the name it has now")
    check(#view("all",{query="cyd.new"})==0,"the live name is literal text too")
    local function whowho(query) return names(M.Filter(records,{section="friend",query=query})) end
    check(whowho("newname")=="" and whowho("oldname")=="Cyd Oldname","WhoWho searches the saved name only")
    check(names(view("all",{query="%.*"}))=="Zed [North]" and names(view("all",{query="[n"}))=="Zed [North]","pattern characters are literal")
    check(#view("all",{query="^"})==0,"no pattern anchor")
    check(names(view("all",{classFilter="MAGE"}))=="Ari North","a saved Friend keeps its saved class")
    check(names(view("battlenet",{classFilter="WARRIOR"}))=="Ari North","a Battle.net row has the live class")
    check(names(view("battlenet",{classFilter="UNASSIGNED"}))=="Ari South, Zed [North], bea NORTH","no class")
    check(names(view("all",{classFilter="ROGUE"}))=="Cyd Oldname" and names(view("battlenet",{classFilter="ROGUE"}))=="Cyd Newname",
        "a saved Friend without class has the live one")
    check(#view("all",{classFilter="WARRIOR"})==0,"the saved class outranks the live one")
    check(names(view("all",{classFilter="UNASSIGNED"}))=="Ari South, Dov North, Gus North, Zed [North]","unassigned in All")
    check(M.DisplayClass(cyd,false,friends[3])=="ROGUE" and M.DisplayClass(cyd,false)==nil and M.DisplayClass(cyd,true,friends[3])==nil,
        "the live class only with a friend, never on the Blacklist")
    local _,_,rows=view("all")
    check(#M.Filter(rows,{section="friend"})==5,"without live, Battle.net rows are ignored")
    local live=select(2,view("battlenet"))
    check(#M.Filter(select(3,view("battlenet")),{section="blacklist",live=live})==0,"they count only as Friends")
end

check(same(before,{records=records,friends=friends}),"saved records and friends are unchanged")

-- A one-part Friend draft has no holder and stays in All.
do
    local draft=assert(store.add({fullName="Hal",membership="friend",identityState="unresolved"},100))
    local rows=M.FriendRows("all",{draft},{},3,holder)
    check(#rows==1 and rows[1]==draft,"an unresolved draft stays")
end

-- Equal names order by id, whatever order the client lists the friends in.
do
    local saved={add("Ida North","friend","g10")}
    local twins={bn("Ida North","g12"),bn("Ida North","g11")}
    local function ids(name,descending,source)
        local rows=M.FriendRows(name,saved,source,3,holder)
        local out={}
        for i,record in ipairs(M.Filter(rows,{section="friend",sortByName=true,descending=descending,
            live={}})) do out[i]=tostring(record.id) end
        return table.concat(out," ")
    end
    for _,name in ipairs({"all","battlenet"}) do
        local expected=name=="all" and saved[1].id.." bn:g11 bn:g12" or "bn:g11 bn:g12"
        for _,descending in ipairs({false,true}) do
            check(ids(name,descending,twins)==expected and ids(name,descending,{twins[2],twins[1]})==expected,
                name.." equal names by id: "..ids(name,descending,twins))
        end
    end
end

-- Presence: the live status wins; without a friend nothing changes.
do
    for status,caption in pairs({online="Online",away="Away",busy="Busy"}) do
        local state,got=M.Presence({presence="Offline",connectionEvidence=true,identityState="unresolved"},{status=status})
        check(state=="Live" and got==caption,"live "..status)
    end
    local state,caption=M.Presence({presence="Online",connectionEvidence=true})
    check(state=="Online" and caption=="Seen online","without a friend, as before")
end

-- Reconcile follows the id across rebuilt lists, with and without GUID, and drops a friend who left.
do
    local list=view("all")
    for _,name in ipairs({"Ari South","Fay North","Cyd Oldname"}) do
        local picked=row(list,name)
        local result=M.Reconcile(view("all"),{selected=picked,selectedId=picked.id,visibleRows=20})
        check(result.selected and result.selected.id==picked.id and M.SameIdentity(picked,result.selected),"selection kept: "..name)
    end
    local gone=row(list,"Fay North")
    local result=M.Reconcile(view("all",nil,{}),{selected=gone,selectedId=gone.id,visibleRows=20,compactDetail=true})
    check(not result.selected and not result.selectedId and not result.compactDetail,"a friend who left is deselected")
end

print("RESULT battlenet_views "..count.." checks passed")
