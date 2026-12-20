-- Saved Guild rows with reason ids this build does not know (downgrade) must not disable the store.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
local check,bus,rows=T.check,T.bus,T.rows

local function load(saved,reports)
    local b=bus()
    local a=b:client("Reason Holder",{shared=saved,reports=reports})
    b:advance(5)
    return a
end

local function join(list) return table.concat(list or {},",") end

do
    local mixed={"spam","from_the_future","fraud"}
    local only={"from_the_future"}
    local saved={version=1,scopes={["3:101"]={
        ["Mixed Row"]={rev=0,reasonIds=mixed,note="Kept note",noteRev=12801},
        ["Only Unknown"]={rev=0,reasonIds=only},
        ["Plain Row"]={rev=0,reasonIds={"spam"}},
        -- Case variants of one name force the scope to be rewritten from the loaded rows.
        ["Dup Name"]={rev=0},
        ["Dup name"]={rev=0},
    }}}
    local a=load(saved)
    local list=rows(a)
    check(a.g.context()~=nil,"unknown reason ids do not disable the Guild Blacklist")
    check(list["Mixed Row"] and join(list["Mixed Row"].reasonIds)=="fraud,spam" and list["Mixed Row"].note=="Kept note",
        "only the known ids stay in memory")
    check(list["Only Unknown"] and #list["Only Unknown"].reasonIds==0,"a row with only unknown ids behaves as one without reasons")
    check(list["Plain Row"] and join(list["Plain Row"].reasonIds)=="spam","rows with known ids are unchanged")
    local db=a.e.WhowhoGuildBlacklistDB.scopes["3:101"]
    check(db["Mixed Row"].reasonIds==mixed and join(mixed)=="spam,from_the_future,fraud",
        "the saved list keeps its unknown ids after load")
    check(db["Only Unknown"].reasonIds==only and join(only)=="from_the_future","a saved row with only unknown ids is kept as saved")
end

for label, bad in pairs({
    ["a duplicate id"]={"spam","spam"},
    ["a duplicate unknown id"]={"later","later"},
    ["a gap in the keys"]={[1]="spam",[3]="fraud"},
    ["a string key"]={spam="spam"},
    ["an empty list"]={},
    ["a non-string id"]={"spam",5},
    ["a fractional key"]={[1]="spam",[3]="fraud",[2.5]="harassment"},
    ["a non-positive key"]={[0]="harassment",[2]="spam"},
}) do
    local reports={}
    local a=load({version=1,scopes={["3:101"]={["Bad Row"]={rev=0,reasonIds=bad}}}},reports)
    check(a.g.context()==nil,"a structurally bad reason list ("..label..") still rejects the store")
    check(#reports==1,"the rejected store is reported once ("..label..")")
end

do
    local reports={}
    local a=load({version=1,scopes={["3:101"]={["Bad Row"]={rev=0,reasonIds="spam"}}}},reports)
    check(a.g.context()==nil,"a non-table reason list still rejects the store")
    check(#reports==1,"the rejected store is reported once")
end

do
    local saved={version=1,scopes={["3:101"]={
        ["Dup Name"]={rev=0,reasonIds={"harassment","zzz"}},
        ["Dup name"]={rev=0,reasonIds={"other","zzz2"}},
    }}}
    local a=load(saved)
    check(a.g.context()~=nil,"case variants with unknown reason ids still load")
    local db=a.e.WhowhoGuildBlacklistDB.scopes["3:101"]
    local count,kept=0
    for _,row in pairs(db) do
        count,kept=count+1,row
    end
    check(count==1 and kept.reasonIds~=nil,"case variants merge into one saved row")
    local ids=kept and kept.reasonIds or {}
    local flat=join(ids)
    check(flat:find("harassment",1,true) and flat:find("other",1,true) and not flat:find("zzz",1,true),
        "the merged saved list holds the known ids of both variants only: "..flat)
end

print(string.format("RESULT guild-blacklist-reasons %d passed",T.count()))
