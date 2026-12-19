-- BlacklistTransfer: text round trip, hostile input and the merge plan. Simulated encoder (harness fake), no client proof.
local root=arg[1] or "."
local H=dofile(root.."/tests/addon/harness.lua")
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local p,s,e=H.fresh(root,nil,nil,{region=3,time=100})
s:event("ADDON_LOADED","WhoWho")
local BT,store=p.BlacklistTransfer,p.manual.store
local U=e.C_EncodingUtil
local function list(t) return table.concat(t,",") end
local function add(fields)
    local record={membership="blacklist",identityState="resolved",region=3}
    for k,v in pairs(fields) do record[k]=v end
    if fields.identityState=="unresolved" then record.region=nil end
    local saved,issue=store.add(record,100)
    assert(saved,tostring(issue))
    return saved
end
-- Builds a WhoWho1 text around any data, bypassing encode.
local function make(data) return "WhoWho1:"..U.EncodeBase64(U.CompressString(U.SerializeCBOR(data))) end
local function raw(text) return U.DeserializeCBOR(U.DecompressString(U.DecodeBase64(text:sub(9)))) end
local function decoded(data) return BT.decode(make(data),3) end
local function swap(name,fn)
    local old=U[name]; U[name]=fn
    return function() U[name]=old end
end

check(BT.available(),"encoder available in the harness")
for _,name in ipairs({"CompressString","DecompressString","EncodeBase64","DecodeBase64","SerializeCBOR","DeserializeCBOR"}) do
    local back=swap(name,nil)
    check(not BT.available(),name.." missing: not available")
    local text,reason=BT.encode(store,3,true)
    check(text==nil and reason=="unavailable","encode without "..name)
    local rows,why=BT.decode("WhoWho1:AAAA",3)
    check(rows==nil and why=="unavailable","decode without "..name)
    back()
end
do local old=e.C_EncodingUtil; e.C_EncodingUtil=nil; check(not BT.available(),"no C_EncodingUtil: not available"); e.C_EncodingUtil=old end

-- Empty list round trip.
do
    local text,n=BT.encode(store,3,true)
    check(text:sub(1,8)=="WhoWho1:" and n==0 and not text:find("%s"),"empty list: one line, prefix, zero players")
    local out=BT.decode(text,3)
    check(out and #out.rows==0 and out.bad==0,"empty list decodes to no rows")
end

-- Round trip: only Personal Blacklist entries of the region, stable order, catalog order of reasons.
add({fullName="Étéa Deux",reasonIds={"spam","griefing"},note="line one\nline two"})
add({fullName="Zed Last",reasonIds={"other"}})
add({fullName="Autre Region",region=4,reasonIds={"fraud"}})
add({fullName="Jaina Proudmoore",membership="friend"})
add({fullName="Draftonly",identityState="unresolved",region=nil,reasonIds={"fraud"}})
do
    local text,n=BT.encode(store,3,true)
    check(n==2,"two Personal Blacklist players of the region: "..tostring(n))
    local out=BT.decode(text,3)
    check(#out.rows==2 and out.bad==0,"two rows back")
    check(out.rows[1].name=="Étéa Deux" and list(out.rows[1].reasons)=="griefing,spam","accented name, reasons in catalog order")
    check(out.rows[1].note=="line one\nline two","line break kept in a note")
    check(out.rows[2].name=="Zed Last" and out.rows[2].note==nil,"second player, no note")
    local data=raw(text)
    check(data.v==1 and data.region==3 and #data.list==2,"text holds version, region and list")
    check(data.list[1].n=="Étéa Deux" and data.list[1].t=="line one\nline two","exported fields n and t")
    local none=BT.decode(BT.encode(store,3,false),3)
    check(none.rows[1].note==nil and raw((BT.encode(store,3,false))).list[1].t==nil,"notes left out when not ticked")
    local other=BT.decode(BT.encode(store,4,true),4)
    check(#other.rows==1 and other.rows[1].name=="Autre Region","another region exports its own list")
    local wrong,why=BT.decode(text,4)
    check(wrong==nil and why=="region","text of region 3 refused in region 4")
    -- Whitespace added by a chat app.
    local cut=text:sub(1,20).."  \n\t "..text:sub(21,40).."\r\n"..text:sub(41)
    check(BT.decode("  "..cut.." \n",3)~=nil,"spaces and line breaks inside are removed")
end

-- Nothing else leaves: GUID, class, dates, mute, imported notes.
do
    local fake={export=function() return {regions={[3]={[7]={id=7,membership="blacklist",identityState="resolved",region=3,fullName="Rich Entry",
        reasonIds={"camping"},note="mine",importedNotes={"theirs"},guid="Player-1-ABC",class="MAGE",createdAt=5,updatedAt=6,whisperMuted=true,
        lastKnown={guid="Player-1-ABC"}}}}} end}
    local data=raw((BT.encode(fake,3,true)))
    local keys={}
    for k in pairs(data.list[1]) do keys[#keys+1]=k end
    table.sort(keys)
    check(list(keys)=="n,r,t","only n, r and t are exported: "..list(keys))
    check(not raw((BT.encode(fake,3,true))).list[1].importedNotes and data.list[1].t=="mine","imported notes never leave")
    check(select(2,BT.encode({export=function() error("boom") end},3,true))=="invalid_data","export failure is reported")
    check(select(2,BT.encode({export=function() return 5 end},3,true))=="invalid_data","bad export is reported")
    local bad={export=function() return {regions={[3]={[1]={membership="blacklist",identityState="resolved",fullName="No Reasons",reasonIds={"nope"}}}}} end}
    check(select(2,BT.encode(bad,3,true))==0,"an entry with no valid reason is not exported")
end

-- Damaged, foreign and newer text.
do
    local good=BT.encode(store,3,true)
    local function refused(text,reason,msg)
        local out,why=BT.decode(text,3)
        check(out==nil and why==reason,msg.." -> "..tostring(why))
    end
    refused("","damaged","empty text")
    refused(nil,"damaged","nil text")
    refused(5,"damaged","number text")
    refused("hello world","damaged","no prefix")
    refused(good:sub(9),"damaged","prefix removed")
    refused("whowho1:"..good:sub(9),"damaged","prefix in lower case")
    refused(good:sub(1,#good-8),"damaged","cut text")
    refused(good:sub(1,#good-1),"damaged","cut inside the padding group")
    refused(good:sub(1,30).."!"..good:sub(32),"damaged","a stray character")
    refused("WhoWho1:","damaged","prefix alone")
    refused("WhoWho2:"..good:sub(9),"newer","newer prefix")
    refused("WhoWho2:@@@","newer","newer prefix with unreadable body")
    refused("WhoWho0:"..good:sub(9),"damaged","prefix zero")
    refused("WhoWho01:"..good:sub(9),"damaged","prefix with a leading zero")
    refused("WhoWho1:"..string.rep("A",500001),"damaged","over 500000 characters")
    refused(make({v=2,region=3,list={}}),"newer","v above 1 under our prefix")
    refused(make({v=2,region=3,list="shape of a later format"}),"newer","newer data with another shape")
    refused(make({v=0,region=3,list={}}),"damaged","v below 1")
    refused(make({v=0.5,region=3,list={}}),"damaged","fractional v below 1")
    refused(make({v=1.5,region=3,list={}}),"newer","fractional v above 1")
    refused(make({v=0/0,region=3,list={}}),"damaged","v is not a number")
    refused(make({v="1",region=3,list={}}),"damaged","v as text")
    refused(make({region=3,list={}}),"damaged","no v")
    refused(make({v=1,region="3",list={}}),"region","region as text")
    refused(make({v=1,list={}}),"damaged","no region")
    refused(make("text"),"damaged","data is text")
    refused(make({v=1,region=3}),"damaged","no list")
    refused(make({v=1,region=3,list="x"}),"damaged","list is text")
    refused(make({v=1,region=3,list={[1]={n="A B"},[3]={n="C D"}}}),"damaged","sparse list")
    refused(make({v=1,region=3,list={a=1}}),"damaged","list with a string key")
    refused(make({v=1,region=3,list={[0]={n="A B"}}}),"damaged","list from index 0")
    refused(make({v=1,region=3,list={[1.5]={n="A B"}}}),"damaged","fractional index")
    refused(make({v=1,region=3,list={[1e300]={n="A B"}}}),"damaged","huge index")
    local rows={}
    for i=1,5000 do rows[i]={n="P"..i,r={"spam"}} end
    check(#decoded({v=1,region=3,list=rows}).rows==5000,"5000 players pass")
    rows[5001]={n="Extra",r={"spam"}}
    refused(make({v=1,region=3,list=rows}),"damaged","5001 players")
    -- Decoder results.
    local back=swap("DecompressString",function() return string.rep("x",8*1024*1024+1) end)
    refused(good,"damaged","over 8 MB after decompression")
    back()
    -- Exactly 8 MB of valid data passes; one byte more is refused.
    local limit=8*1024*1024
    -- The payload of a note sized so the whole data is n bytes long.
    local function sized(n)
        local pad=n-#U.SerializeCBOR({v=1,region=3,list={{n="A B",r={"spam"},t=""}}})
        pad=pad-(#tostring(pad)-1)
        local data=U.SerializeCBOR({v=1,region=3,list={{n="A B",r={"spam"},t=string.rep("a",pad)}}})
        assert(#data==n,"sized "..#data.." vs "..n)
        return data
    end
    back=swap("DecompressString",function() return sized(limit) end)
    check(BT.decode(good,3)~=nil,"exactly 8 MB after decompression is read")
    back()
    back=swap("DecompressString",function() return sized(limit+1) end)
    refused(good,"damaged","8 MB and one byte of valid data")
    back()
    back=swap("DecompressString",function() return string.rep("x",8*1024*1024) end)
    refused(good,"damaged","8 MB of unreadable data")
    back()
    for _,name in ipairs({"DecodeBase64","DecompressString","DeserializeCBOR"}) do
        back=swap(name,function() end); refused(good,"damaged",name.." returns nothing"); back()
        back=swap(name,function() error("boom") end); refused(good,"damaged",name.." throws"); back()
        back=swap(name,function() return 5 end); refused(good,"damaged",name.." returns a number"); back()
    end
    back=swap("DeserializeCBOR",function() return setmetatable({v=1,region=3,list={}},{__index=function() error("trap") end}) end)
    refused(good,"damaged","data with a metatable")
    back()
    back=swap("DeserializeCBOR",function() return {v=1,region=3,list=setmetatable({{n="A B",r={"spam"}}},{__index=function() error("trap") end})} end)
    refused(good,"damaged","list with a metatable")
    back()
    -- A lying encoder keeps the module safe: Base64 and CBOR calls that return the wrong type for encode.
    for _,name in ipairs({"SerializeCBOR","CompressString","EncodeBase64"}) do
        back=swap(name,function() end)
        local text,why=BT.encode(store,3,true)
        check(text==nil and why=="unavailable","encode when "..name.." returns nothing")
        back()
        back=swap(name,function() error("boom") end)
        text,why=BT.encode(store,3,true)
        check(text==nil and why=="unavailable","encode when "..name.." throws")
        back()
    end
end

-- Hostile rows: wrong types, odd names, reasons and notes.
do
    local longName=string.rep("a",161).." b"
    local out=decoded({v=1,region=3,extra="ignored",list={
        {n="Ok One",r={"spam","spam","nope",5,{},"griefing"},t="hi",extra=true,class="MAGE"},
        5,"text",{n=5,r={"spam"}},{r={"spam"}},{n="No Reasons"},{n="Bad Reasons",r="spam"},
        {n="Pipe|Name",r={"spam"},t="a|b"},{n=longName,r={"fraud"}},
        {n="Wrong Types",r={{}, 5, true},t=7},
    }})
    check(out and out.bad==4,"unusable rows counted: "..tostring(out and out.bad))
    check(#out.rows==6,"rows kept for the plan: "..#out.rows)
    check(list(out.rows[1].reasons)=="griefing,spam" and out.rows[1].note=="hi","unknown and repeated reasons dropped, extra fields ignored")
    check(#out.rows[2].reasons==0 and #out.rows[3].reasons==0,"no reasons or a bad reason list: empty")
    check(out.rows[4].name=="Pipe|Name" and out.rows[4].note=="a|b","a pipe passes the decoder (the plan skips the name)")
    check(#out.rows[6].reasons==0 and out.rows[6].note==nil,"all wrong types: empty reasons, no note")
    local other=BT.decode(make({v=1,region=3,list={{n="A B",r={"spam"}}}}),3)
    check(other.rows[1].name=="A B","a minimal row is read")
end

-- Notes: cleaning and cut.
do
    local function noteOf(t) return decoded({v=1,region=3,list={{n="A B",r={"spam"},t=t}}}).rows[1].note end
    check(noteOf(string.rep("a",256))==string.rep("a",256),"256 characters kept")
    check(noteOf(string.rep("a",257))==string.rep("a",256),"257 characters cut to 256")
    check(noteOf(string.rep("a",255).."é"..string.rep("z",5))==string.rep("a",255).."é","cut after an accented 256th character")
    check(noteOf(string.rep("a",256).."é")==string.rep("a",256),"accent past the cut is dropped whole")
    check(noteOf(string.rep("é",300))==string.rep("é",256) and #noteOf(string.rep("é",300))==512,"256 whole two-byte characters")
    check(noteOf("a\0b\tc\27d\127e")=="abcde","control characters removed")
    check(noteOf("a\r\nb\rc\nd")=="a\nb\nc\nd","line breaks become \\n")
    check(noteOf("a\194\133b\194\159c\194\160d")=="abc\194\160d","C1 controls removed, no-break space kept")
    check(noteOf("\1\2\3")==nil and noteOf("")==nil,"empty after cleaning: no note")
    check(noteOf("bad\255byte")==nil and noteOf("cut\226\130")==nil and noteOf("\192\128")==nil and noteOf("\237\160\128")==nil
        and noteOf("\244\144\128\128")==nil and noteOf("\224\128\128")==nil,"invalid UTF-8: no note")
    check(noteOf(string.rep("a",256).."\255")==string.rep("a",256),"bytes past the cut are not read")
    check(noteOf(5)==nil and noteOf({})==nil and noteOf(true)==nil,"a note that is not text: none")
    check(noteOf("日本語 ✓")=="日本語 ✓","other scripts kept")
    -- The cleaned note is a valid note for the address book.
    local saved=store.add({membership="blacklist",identityState="resolved",region=3,fullName="Cut Check",reasonIds={"spam"},
        note=noteOf(string.rep("a",255).."é!")},100)
    check(saved~=nil,"a cleaned note is accepted by the address book")
end

-- The plan.
local ME="Current Character"
local function rowsOf(...) return {rows={...},bad=0} end
local function row(name,reasons,note) return {name=name,reasons=reasons,note=note} end
local function snapshot() return U.SerializeCBOR(store.export()) end
add({fullName="Old One",reasonIds={"spam"},note="mine"})
add({fullName="Same One",reasonIds={"fraud","other"}})
do
    local before=snapshot()
    local plan=BT.plan(rowsOf(
        row("New Player",{"fraud","spam"},"n1"),
        row("Old One",{"griefing"},nil),
        row("same one",{"other"},nil),
        row("Jaina Proudmoore",{"spam"},nil),
        row("current character",{"spam"},nil),
        row("Solo",{"spam"},nil),
        row("Has|Pipe",{"spam"},nil),
        row("Nothing Here",{},"note")),store,3,ME,true)
    check(#plan.add==1 and plan.add[1].name=="New Player" and list(plan.add[1].reasons)=="fraud,spam" and list(plan.add[1].notes)=="n1","new player added with reasons and note")
    check(#plan.update==1 and plan.update[1].name=="Old One" and list(plan.update[1].reasons)=="griefing,spam","union in catalog order")
    check(plan.update[1].id==store.find(3,"Old One").id and #plan.update[1].notes==0,"update names the entry id, own note untouched")
    check(plan.unchanged==1,"case-only difference matched, nothing new: unchanged")
    check(plan.skipped==5 and #plan.friends==1 and plan.friends[1]=="Jaina Proudmoore","Friend, self, one-part, pipe and no-reason skipped; Friend named: "..plan.skipped)
    check(snapshot()==before,"the plan changes nothing")
    local off=BT.plan(rowsOf(row("Old One",{"spam"},"theirs")),store,3,ME,false)
    check(off.unchanged==1 and #off.update==0,"notes off: same reason is unchanged")
    local on=BT.plan(rowsOf(row("Old One",{"spam"},"theirs")),store,3,ME,true)
    check(#on.update==1 and list(on.update[1].notes)=="theirs" and on.unchanged==0,"notes on: the note alone updates the entry")
    local twice=BT.plan(rowsOf(row("Old One",{"spam"},"theirs")),store,3,ME,true)
    check(#twice.update==1 and list(twice.update[1].notes)=="theirs","the same import again adds the note again")
    check(select(2,BT.plan(rowsOf(),store,3,nil,true))=="self_unavailable" and select(2,BT.plan(rowsOf(),store,3,5,true))=="self_unavailable",
        "own name unreadable: no plan")
    local nothing=BT.plan(rowsOf(),store,3,ME,true)
    check(#nothing.add==0 and #nothing.update==0 and nothing.unchanged==0 and nothing.skipped==0,"empty list: empty plan")
    check(BT.plan({rows={},bad=3},store,3,ME,true).skipped==3,"unusable rows count as skipped")
end

-- A player repeated in the text is one player.
do
    local plan=BT.plan(rowsOf(row("Dup Player",{"spam"},"a"),row("dup player",{"fraud"},"b"),row("Dup Player",{"spam"},nil),row("Nobody Reason",{},nil)),store,3,ME,true)
    check(#plan.add==1 and plan.skipped==1 and plan.add[1].name=="Dup Player","repeats merge into one add: first spelling")
    check(list(plan.add[1].reasons)=="fraud,spam" and list(plan.add[1].notes)=="a,b","reasons joined, notes in text order")
    local many={}
    for i=1,8 do many[i]=row("Old One",{"spam"},"note"..i) end
    local capped=BT.plan(rowsOf((table.unpack or unpack)(many)),store,3,ME,true)
    check(#capped.update==1 and list(capped.update[1].notes)=="note4,note5,note6,note7,note8","only the 5 newest repeated notes are kept")
    local friendTwice=BT.plan(rowsOf(row("Jaina Proudmoore",{"spam"}),row("jaina proudmoore",{"fraud"})),store,3,ME,true)
    check(friendTwice.skipped==1 and #friendTwice.friends==1,"a Friend repeated is one skipped player")
    local mixed=BT.plan(rowsOf(row("Mix Player",{}, "ignored"),row("Mix Player",{"spam"},"kept")),store,3,ME,true)
    check(#mixed.add==1 and list(mixed.add[1].notes)=="kept","the note of a row with no reason is not used")
end

-- Entries with missing or bad saved reasons come out valid.
do
    local function stub(record) return {find=function() return record end} end
    for _,bad in ipairs({"none","text","empty","unknown","holes"}) do
        local reasons=({none=nil,text="spam",empty={},unknown={"nope"},holes={[1]="spam",[3]="fraud"}})[bad]
        local plan=BT.plan(rowsOf(row("Odd Entry",{"other"})),stub({id=9,fullName="Odd Entry",membership="blacklist",reasonIds=reasons}),3,ME,false)
        local result=plan.update[1] and plan.update[1].reasons
        local valid=result and #result>=1 and list(result):find("other",1,true)
        check(valid and #plan.update==1 and plan.unchanged==0,bad..": updated with valid reasons ("..tostring(result and list(result))..")")
    end
    local holes=BT.plan(rowsOf(row("Odd Entry",{"other"})),{find=function() return {id=9,fullName="Odd Entry",membership="blacklist",reasonIds={[1]="spam",[3]="fraud"}} end},3,ME,false)
    check(list(holes.update[1].reasons)=="fraud,spam,other","saved reasons with a hole keep their known ids")
    local mended=BT.plan(rowsOf(row("Odd Entry",{"spam"})),{find=function() return {id=9,fullName="Odd Entry",membership="blacklist",reasonIds={[1]="spam",[3]="fraud"}} end},3,ME,false)
    check(#mended.update==1 and list(mended.update[1].reasons)=="fraud,spam" and mended.unchanged==0,"bad saved reasons are mended even when the import adds nothing")
    local fine=BT.plan(rowsOf(row("Odd Entry",{"spam"})),{find=function() return {id=9,fullName="Odd Entry",membership="blacklist",reasonIds={"spam"}} end},3,ME,false)
    check(fine.unchanged==1,"a valid entry with nothing new is unchanged")
    local failed=BT.plan(rowsOf(row("Odd Entry",{"spam"})),{find=function() return nil,"conflict" end},3,ME,false)
    check(failed.skipped==1 and #failed.add==0,"a name the book cannot place is skipped, not added")
end

print(("RESULT blacklist-transfer %d passed 0 failed"):format(count))
