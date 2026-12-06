-- Frame-free: the Group list model builds the three tab lists from groups, a clock, a search key and fold choices.
local root=arg[1] or "."
local env={WhowhoPreview={},string=string,table=table,math=math,ipairs=ipairs,type=type,tonumber=tonumber,tostring=tostring}
env.WhowhoPreview.L=function(text) return text end
env.CreateFrame=function() error("the group model attempted widget creation") end
for _,file in ipairs({"GuildBlacklistName","EncounterModel","GroupModel"}) do
    local path=root.."/WhoWho/"..file..".lua"
    local chunk
    if _VERSION=="Lua 5.1" then chunk=assert(loadfile(path)); setfenv(chunk,env)
    else chunk=assert(loadfile(path,"t",env)) end
    chunk()
end
local G=assert(env.WhowhoPreview.GroupModel)
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end

local NOW,hour,day=1000000,3600,86400
local function member(name,n) return {name=name,guid="Player-1-"..n} end
-- ago: seconds before NOW that the group ended.
local function group(id,ago,kind,members,extra)
    local g={id=id,kind=kind or "party",endAt=NOW-ago,members=members or {member("Anna Vale",id)}}
    for k,v in pairs(extra or {}) do g[k]=v end
    return g
end
local function keys(list)
    local out={}
    for i,line in ipairs(list) do out[i]=line.key end
    return table.concat(out," ")
end

-- Tab bucket: the age of the end picks the tab; no clock puts every group under Earlier.
do
    local lists=G.build({group(1,10),group(2,hour),group(3,day-1),group(4,day),group(5,3*day)},NOW,"",{})
    check(#lists==3,"three tab lists")
    check(keys(lists[1])=="g1 m1:Player-1-1","under an hour is the first tab: "..keys(lists[1]))
    check(keys(lists[2])=="g2 m2:Player-1-2 g3 m3:Player-1-3","an hour up to a day is the second tab: "..keys(lists[2]))
    check(keys(lists[3])=="g4 m4:Player-1-4 g5 m5:Player-1-5","a day and older is the third tab: "..keys(lists[3]))
    local ended=G.build({group(1,10),group(2,3*day)},nil,"",{})
    check(#ended[1]==0 and #ended[2]==0 and keys(ended[3])=="g1 m1:Player-1-1 g2 m2:Player-1-2","no clock puts every group in the third tab")
end

-- An open group is current whatever its saved end; without a clock the saved end stands.
do
    check(G.endOf({open=true,endAt=5},NOW)==NOW and G.endOf({open=false,endAt=5},NOW)==5 and G.endOf({endAt=5},NOW)==5,
        "only a group still open ends now")
    check(G.endOf({open=true,endAt=5},nil)==5,"an open group keeps its saved end without a clock")
    local lists=G.build({group(1,3*day,"party",nil,{open=true}),group(2,3*day)},NOW,"",{})
    check(keys(lists[1])=="g1 m1:Player-1-1" and keys(lists[3])=="g2 m2:Player-1-2","an open group lists as current, the same end closed does not")
end

-- Line shape: a band then its members; a band knows its member count, a member its group.
do
    local g=group(7,10,"party",{member("Anna Vale",1),member("Bram Oakes",2)})
    local list=G.build({g},NOW,"",{})[1]
    check(#list==3 and list[1].key=="g7" and list[1].group==g and list[1].count==2 and list[1].open==true and list[1].member==nil,"the band line")
    check(list[2].key=="m7:Player-1-1" and list[2].member==g.members[1] and list[2].group==g,"the first member line")
    check(list[3].key=="m7:Player-1-2" and list[3].member==g.members[2],"the second member line")
end

-- Folding: a raid starts folded and a party open; a saved choice wins; a folded band keeps its count.
do
    local people={member("Anna Vale",1),member("Bram Oakes",2)}
    local raid,party=group(1,10,"raid",people),group(2,20,"party",people)
    local list=G.build({raid,party},NOW,"",{})[1]
    check(keys(list)=="g1 g2 m2:Player-1-1 m2:Player-1-2","the raid starts folded, the party open: "..keys(list))
    check(list[1].open==false and list[1].count==2,"a folded band says it is closed and still counts its members")
    check(G.build({group(3,10,"solo",people)},NOW,"",{})[1][1].open==true,"only a raid starts folded")
    list=G.build({raid,party},NOW,"",{[1]=false,[2]=true})[1]
    check(keys(list)=="g1 m1:Player-1-1 m1:Player-1-2 g2","a saved choice opens the raid and folds the party: "..keys(list))
end

-- Search: a name match keeps the group and opens it, even a folded raid; no match drops it.
do
    local raid=group(1,10,"raid",{member("Anna Vale",1),member("Bram Oakes",2)})
    local party=group(2,20,"party",{member("Cora Hale",3)})
    local list=G.build({raid,party},NOW,"bram",{})[1]
    check(keys(list)=="g1 m1:Player-1-1 m1:Player-1-2","a match opens the folded raid and drops the other group: "..keys(list))
    list=G.build({raid,party},NOW,"cora",{[2]=true})[1]
    check(keys(list)=="g2 m2:Player-1-3","a match opens a group the player folded")
    list=G.build({raid},NOW,"bram",{[1]=true})[1]
    check(list[1].open==true and #list==3,"a band is open while a search is on, whatever was folded")
    check(#G.build({raid,party},NOW,"zzz",{})[1]==0,"no match, no band")
    local accent=group(3,30,"party",{member("Élise Durand",4)})
    check(#G.build({accent},NOW,"élise",{})[1]==2,"the match folds case: the query is a lowered key")
    local mid=group(4,40,"party",{member("Anna Vale",5)})
    check(#G.build({mid},NOW,"ale",{})[1]==2,"a query matches inside a name, not only at its start")
    check(#G.build({mid},NOW,".",{})[1]==0,"a pattern character in the query matches only itself")
end

-- Skip rules: members without a name or GUID do not count; a group with no usable member, or no id, is dropped.
do
    local half=group(1,10,"party",{{guid="Player-1-5"},{name="No Guid"},"junk",member("Hale Valorn",6)})
    local list=G.build({half},NOW,"",{})[1]
    check(keys(list)=="g1 m1:Player-1-6" and list[1].count==1,"an unusable member is skipped and not counted: "..keys(list))
    check(#G.build({group(2,10,"party",{}),group(3,10,"party",{{guid="Player-1-7"},{name="No Guid"}})},NOW,"",{})[1]==0,
        "a group with no usable member gets no band")
    check(#G.build({group("x",10)},NOW,"",{})[1]==0,"a group without a numeric id gets no band")
    check(#G.build({half},NOW,"no guid",{})[1]==0,"the search does not match a member that cannot be shown")
    check(#G.build({group(4,10,"party",{})},NOW,"",{})[1]==0,"an empty group stays out of the list")
end

-- Search by place: group place, played-in instance and joined-in place show the whole group; only a name marks a member.
do
    local g=group(1,10,"raid",{member("Anna Vale",1),{name="Bram Oakes",guid="Player-1-2",joinedIn="Cimetière"}},
        {place="Clairières d'Ysil",played={{name="Cavernes du Temps"},"junk",{id=5}}})
    local function lines(query) return G.build({g},NOW,query,{})[1] end
    check(#lines("clairières")==3 and lines("clairières")[2].found==nil,"the place finds the group and marks nobody")
    check(#lines("clairi")==3,"the place matches inside")
    check(#lines("cavernes")==3 and #lines("temps")==3,"a played-in instance finds the group")
    check(#lines("cimetière")==3 and lines("cimetière")[3].found==nil,"a joined-in place finds the group and marks nobody")
    local list=lines("bram")
    check(list[2].found==nil and list[3].found==true,"a name hit marks that member only")
    check(#lines("")==1 and lines("")[1].open==false and #lines("x")==0 and lines("clairi")[3].found==nil,"no query marks nobody")
    check(#lines("nowhere")==0,"no place or name, no band")
    local plain=group(2,10,"party",{member("Cora Hale",3)})
    check(#G.build({plain},NOW,"x",{})[1]==0,"a group without a place or played list does not break the search")
end

print(string.format("RESULT group-model %d passed",count))
