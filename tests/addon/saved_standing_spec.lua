-- SavedStanding: the one "is this player saved, and how?" answer and its three policies. Simulated client; no in-game proof.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(value,message)
    assert(value,message)
    count=count+1
end

local p,s=H.fresh(root,nil,nil,{region=3,time=100})
s:event("ADDON_LOADED","WhoWho")
local store,S=p.manual.store,p.SavedStanding
local function add(name,membership,guid,reasons,region)
    return assert(store.add({fullName=name,membership=membership,identityState="resolved",region=region or 3,guid=guid,
        reasonIds=membership=="blacklist" and (reasons or {"fraud"}) or nil},100))
end
local friend=add("Ari North","friend","g1")
local black=add("Bea North","blacklist","g2",{"spam","fraud"})
add("Cyd North","friend","g3",nil,4)
local guildIds={"harassment"}
local function lookup(name) if name=="Dov North" or name=="Ari Newname" then return "k:"..name,"Reasons",guildIds,"MAGE" end end

-- The name decides without a GUID; the GUID, region-scoped, decides first, under any saved name.
do
    local st=S.of(store,3,"Ari North")
    check(st.record and st.record.id==friend.id and st.kind=="friend" and not st.byGuid and not st.conflict,"a saved name resolves")
    st=S.of(store,3,"ari north","g1")
    check(st.record and st.record.id==friend.id and not st.byGuid,"a differently cased name with the GUID is the same player")
    st=S.of(store,3,"Ari Newname","g1")
    check(st.record and st.record.id==friend.id and st.byGuid==true,"the GUID's record is the player under a new name, flagged byGuid")
    st=S.of(store,3,"Bea North","g1")
    check(st.record and st.record.id==friend.id and st.byGuid and not st.conflict,"the GUID wins over another record holding the name")
    st=S.of(store,3,"Ari North","other")
    check(st.conflict==true and not st.record,"the name under another GUID is a conflict, never a match")
    st=S.of(store,3,"Zed North","none")
    check(not st.record and not st.conflict,"an unknown player is nobody")
    check(not S.of(store,3,"Cyd North","g3").record and not S.of(store,3,"Cyd Newname","g3").record,"a GUID saved in another region is nobody here")
    check(not S.of(store,3,"Ari","g1").record and not S.of(store,3,"Ari").record,"a one-part name never resolves, with or without the GUID")
    check(not S.of(nil,3,"Ari North").record and not S.of(store,nil,"Ari North").record,"no store or region: nobody")
end

-- Reason validity is read once.
do
    local st=S.of(store,3,"Bea North","g2")
    check(st.kind=="blacklist" and st.valid==true and #st.reasonIds==2,"a Blacklist entry with reasons is valid")
    local bare={membership="blacklist",identityState="resolved",fullName="Eli North",guid="g9",region=3,reasonIds={}}
    local fake={findByGuid=function() return bare end,find=function() return nil,"not_found" end}
    st=S.of(fake,3,"Eli North","g9")
    check(st.kind=="blacklist" and st.valid==false,"a Blacklist entry without valid reasons is not valid")
    bare.membership="friend"
    check(S.of(fake,3,"Eli North","g9").valid==nil,"a Friend has no reason validity")
    bare.membership,bare.identityState="blacklist","unresolved"
    check(not S.of(fake,3,"Eli North","g9").record,"an unresolved record is nobody")
end

-- The guild answer is exposed next to the personal one, read with the name as seen.
do
    local st=S.of(store,3,"Dov North","gx",lookup)
    check(not st.record and st.guild and st.guild.id=="k:Dov North" and st.guild.ids==guildIds and st.guild.class=="MAGE","a Guild-only player")
    st=S.of(store,3,"Ari Newname","g1",lookup)
    check(st.record and st.guild and st.byGuid,"a renamed Friend keeps both answers, the guild one by the new name")
    st=S.of(store,3,"Ari North","other",lookup)
    check(st.conflict and not st.guild,"a conflict reads no guild answer")
    check(not S.of(store,3,"Zed North","gz",lookup).guild,"an unlisted name has no guild answer")
end

-- Display policy: a saved record wins (Friend or Blacklist), else the Guild Blacklist; a conflict shows nothing.
do
    local kind,source,ids=S.display(S.of(store,3,"Ari Newname","g1",lookup))
    check(kind=="friend" and source=="personal" and ids==nil,"a Friend wins over the Guild row")
    kind,source,ids=S.display(S.of(store,3,"Bea North","g2",lookup))
    check(kind=="blacklist" and source=="personal" and #ids==2,"a Personal Blacklist entry wins with its own reasons")
    kind,source,ids=S.display(S.of(store,3,"Dov North",nil,lookup))
    check(kind=="blacklist" and source=="guild" and ids==guildIds,"the Guild row shows when nothing is saved")
    check(S.display(S.of(store,3,"Ari North","other",lookup))==nil,"a conflict shows nothing")
    check(S.display(S.of(store,3,"Zed North","gz",lookup))==nil,"nobody shows nothing")
end

-- Highlight policy: display, but an entry without valid reasons marks nobody and hides the Guild row.
do
    local bare={membership="blacklist",identityState="resolved",fullName="Eli North",guid="g9",region=3,reasonIds={"retired"}}
    local fake={findByGuid=function() return bare end,find=function() return nil,"not_found" end}
    local kind,source,ids=S.highlight(S.of(fake,3,"Eli North","g9",function() return "k:eli","R",guildIds end))
    check(kind=="blacklist" and source=="personal" and ids==nil,"no valid reasons: personal, no ids, no Guild fallback")
    kind,source,ids=S.highlight(S.of(store,3,"Bea North",nil,lookup))
    check(kind=="blacklist" and source=="personal" and #ids==2,"valid reasons highlight as display does")
    kind,source=S.highlight(S.of(store,3,"Dov North",nil,lookup))
    check(kind=="blacklist" and source=="guild","the Guild row highlights when nothing is saved")
end

-- Alert policy: a saved Blacklist entry alerts as itself; otherwise the Guild row, a Friend's included; a conflict never.
do
    check(S.alert(S.of(store,3,"Bea North","g2",lookup))=="personal","a Blacklist entry alerts as itself")
    check(S.alert(S.of(store,3,"Ari Newname","g1",lookup))=="guild","a Friend on the Guild list still raises the Guild alert")
    check(S.alert(S.of(store,3,"Ari North","g1",lookup))==nil,"a Friend not on the Guild list raises none")
    check(S.alert(S.of(store,3,"Dov North",nil,lookup))=="guild","the Guild row alerts")
    check(S.alert(S.of(store,3,"Ari North","other",lookup))==nil,"a conflict never alerts")
end

print("RESULT saved-standing simulated "..count.." passed")
