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
    check(list(data.list[1].r)=="griefing,spam","r is written in catalog order")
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
    local told,standard={},s.errorHandler
    s.errorHandler=function(err) told[#told+1]=err end
    check(select(2,BT.encode({export=function() error("boom") end},3,true))=="invalid_data","export failure answers invalid_data")
    s.errorHandler=standard
    check(#told==1 and tostring(told[1]):find("boom",1,true),"the export failure reaches the error handler once")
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
    back=swap("DeserializeCBOR",function() return {v=0/0,region=3,list={}} end)
    refused(good,"damaged","v is NaN (reaches the check)")
    back()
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
    -- Exactly 500000 characters are read, whatever the body (the decoder calls are swapped).
    do
        local sample=BT.encode(store,3,true)
        local packed=U.CompressString(U.SerializeCBOR({v=1,region=3,list={{n="A B",r={"spam"}}}}))
        local b=swap("DecodeBase64",function() return packed end)
        check(BT.decode("WhoWho1:"..string.rep("A",500000-8),3)~=nil,"exactly 500000 characters are read")
        refused("WhoWho1:"..string.rep("A",500000-7),"damaged","500001 characters")
        b()
        check(sample~=nil,"sample text")
    end
    -- Invisible and no-break characters added by a chat app are dropped; the text itself is ASCII.
    do
        local nb=good:sub(1,12).."\194\160"..good:sub(13,30).."\226\128\139\239\187\191\226\128\168"..good:sub(31)
        check(BT.decode(nb,3)~=nil,"no-break space, zero-width and line separator are removed")
        check(BT.decode("\9"..good.."\11\12\127",3)~=nil,"tabs and other control characters are removed")
    end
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
    -- The real decoder was never checked for metatables: reads are raw, so metamethods are never called and the data still decodes.
    local trapped=0
    local function trap() trapped=trapped+1; error("metamethod called") end
    local function wild(t) return setmetatable(t,{__index=trap,__newindex=trap,__len=trap,__pairs=trap,__call=trap,__eq=trap,__tostring=trap,__lt=trap,__le=trap,__concat=trap}) end
    back=swap("DeserializeCBOR",function() return wild({v=1,region=3,list=wild({wild({n="A B",r=wild({"spam","fraud"}),t="hi"}),wild({})})}) end)
    local meta=BT.decode(good,3)
    check(meta and #meta.rows==1 and meta.bad==1 and meta.rows[1].name=="A B" and list(meta.rows[1].reasons)=="fraud,spam" and meta.rows[1].note=="hi" and trapped==0,
        "data, list, row and reasons with metatables decode and no metamethod runs")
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

-- Export order, limits and names a receiver would skip.
do
    local function entry(id,name,reasons) return {id=id,membership="blacklist",identityState="resolved",region=3,fullName=name,reasonIds=reasons or {"spam"}} end
    local function names(text) local out={}; for i,r in ipairs(raw(text).list) do out[i]=r.n end; return list(out) end
    local unordered={export=function() return {regions={[3]={[9]=entry(9,"Nine Nine"),[2]=entry(2,"Two Two"),[7]=entry(7,"Seven Seven"),
        [4]=entry(4,"Four Four"),[1]=entry(1,"One One"),[8]=entry(8,"Eight Eight"),[3]=entry(3,"Three Three"),[6]=entry(6,"Six Six"),[5]=entry(5,"Five Five")}}} end}
    check(names((BT.encode(unordered,3,true)))=="One One,Two Two,Three Three,Four Four,Five Five,Six Six,Seven Seven,Eight Eight,Nine Nine","players are written in id order")
    local mixed={export=function() return {regions={[3]={[1]=entry(1,"Pipe|Name Two"),[2]=entry(2,string.rep("a",161).." b"),[3]=entry(3,'Quo"te Name'),
        [4]=entry(4,"Solo"),[5]=entry(5,"Fine Name")}}} end}
    local text,n=BT.encode(mixed,3,true)
    check(n==1 and names(text)=="Fine Name","names the plan would skip are not exported")
    -- Count limit: 5000 pass and decode, 5001 are refused.
    local function bookOf(count)
        local records={}
        for i=1,count do records[i]=entry(i,"Pl"..string.char(97+i%26).." Q"..i) end
        return {export=function() return {regions={[3]=records}} end}
    end
    local atLimit,atCount=BT.encode(bookOf(5000),3,false)
    check(atLimit and atCount==5000 and #BT.decode(atLimit,3).rows==5000,"5000 players export and decode")
    local over,why=BT.encode(bookOf(5001),3,false)
    check(over==nil and why=="too_big","5001 players: too_big")
    -- Size limit: a finished text of 500000 characters passes, one more is refused.
    local keep=U.EncodeBase64
    U.EncodeBase64=function() return string.rep("A",500000-8) end
    local fit=BT.encode(store,3,true)
    check(fit and #fit==500000,"a text of exactly 500000 characters is written")
    U.EncodeBase64=function() return string.rep("A",500000-7) end
    local big,reason=BT.encode(store,3,true)
    check(big==nil and reason=="too_big","a text of 500001 characters: too_big")
    U.EncodeBase64=keep
    -- Long notes: whatever encode returns, decode reads.
    local fat={}
    for i=1,2000 do fat[i]=entry(i,"Fat"..string.char(97+i%26).." N"..i); fat[i].note=string.rep(string.char(33+(i*7)%90),255)..i end
    local fatText,fatWhy=BT.encode({export=function() return {regions={[3]=fat}} end},3,true)
    check((fatText and BT.decode(fatText,3)~=nil) or fatWhy=="too_big","what encode returns, decode reads (or encode says too_big)")
end

-- Work per row is bounded.
do
    local sample=BT.encode(store,3,true)
    -- Hostile data too big for a text is fed straight to the decoder.
    local function one(row)
        local back=swap("DeserializeCBOR",function() return {v=1,region=3,list={row}} end)
        local out=BT.decode(sample,3)
        back()
        return out
    end
    local bytes,real=0,string.byte
    string.byte=function(...) bytes=bytes+1; return real(...) end
    local out=one({n="A B",r={"spam"},t="ok"..string.rep("\1",3000000)})
    local used=bytes
    bytes=0
    string.byte=real
    check(out and out.rows[1].note=="ok","3 MB of control characters after 'ok': the note is 'ok'")
    check(used<30000,"the note scan reads a bounded number of bytes: "..used)
    check(one({n="A B",r={"spam"},t="ok"..string.rep("\1",4093).."é"}).rows[1].note=="ok","a character cut by the 4096-byte limit ends the note before it")
    check(one({n="A B",r={"spam"},t="ok"..string.rep("\1",4092).."é"}).rows[1].note=="oké","a whole character at the limit is kept")
    check(one({n="A B",r={"spam"},t="ok"..string.rep("\1",4094).."\255"}).rows[1].note=="ok","bytes past 4096 are not read")
    check(one({n="A B",r={"spam"},t="ok"..string.rep("\1",4093).."\226\130"}).rows[1].note=="ok","a 3-byte character cut by the limit ends the note before it")
    -- Reasons: only the first 64 entries are looked at.
    local calls,realNext=0,e.next or next
    local function crafted(r)
        local back=swap("DeserializeCBOR",function() return {v=1,region=3,list={{n="A B",r=r}}} end)
        calls=0
        e.next=function(...) calls=calls+1; return realNext(...) end
        local result=BT.decode(sample,3)
        e.next=realNext
        back()
        return result.rows[1].reasons
    end
    local late,early={},{}
    for i=1,100000 do late[i]=i; early[i]=i end
    late[65]="spam"; early[64]="spam"
    check(#crafted(late)==0 and calls<=64+4,"a reason after the 64th entry is not looked at, and next runs a bounded number of times: "..calls)
    check(list(crafted(early))=="spam","a reason at the 64th entry is read")
    check(list(crafted({"spam","spam","fraud",5,{}}))=="fraud,spam","small lists are read whole")
end

-- Note boundaries agree with the address book.
do
    local function noteOf(t) return decoded({v=1,region=3,list={{n="A B",r={"spam"},t=t}}}).rows[1].note end
    check(noteOf("\224\159\128")==nil and noteOf("\224\160\128")=="\224\160\128","E0 needs a second byte of A0 or more")
    check(noteOf("\237\159\191")=="\237\159\191" and noteOf("\237\160\128")==nil,"ED stops before the surrogates")
    check(noteOf("\240\143\191\191")==nil and noteOf("\240\144\128\128")=="\240\144\128\128","F0 needs a second byte of 90 or more")
    check(noteOf("\244\143\191\191")=="\244\143\191\191" and noteOf("\244\144\128\128")==nil,"F4 stops at 10FFFF")
    check(noteOf("\193\128")==nil and noteOf("\194\128")==nil and noteOf("\194\160")=="\194\160","C1 never starts a character; C2 80 is a control, C2 A0 is not")
    check(noteOf("\223\191")=="\223\191" and noteOf("\239\191\191")=="\239\191\191" and noteOf("\245\128\128\128")==nil and noteOf("\128")==nil,
        "the first byte decides the size: DF and EF full, F5 and a bare continuation refused")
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
    local skipTwo=BT.plan(rowsOf(row("Pipe|Name Two",{"spam"}),row('Quo"te Name',{"spam"}),row(string.rep("a",161).." b",{"spam"}),row("new player",{"spam"})),store,3,ME,false)
    check(skipTwo.skipped==3 and #skipTwo.add==1,"two-part names with | or a quote, and one of 161 bytes, are skipped")
    check(skipTwo.add[1].name=="New Player","a new player gets the capitals of a typed name")
    check(#BT.plan(rowsOf(row("old one",{"spam"},nil)),store,3,ME,false).add==0,"the capitals do not change matching")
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
    local five={"n","n","n","n","n"}
    local held={find=function() return {id=9,fullName="Odd Entry",membership="blacklist",reasonIds={"spam"},importedNotes=five} end}
    local sixth=BT.plan(rowsOf(row("Odd Entry",{"spam"},"n")),held,3,ME,true)
    check(sixth.unchanged==1 and #sixth.update==0,"a sixth identical note leaves the list as it was: unchanged")
    local fresh=BT.plan(rowsOf(row("Odd Entry",{"spam"},"m")),held,3,ME,true)
    check(#fresh.update==1 and list(fresh.update[1].notes)=="n,n,n,n,m","an update carries the resulting list, the oldest gone")
    local failed=BT.plan(rowsOf(row("Odd Entry",{"spam"})),{find=function() return nil,"conflict" end},3,ME,false)
    check(failed.skipped==1 and #failed.add==0,"a name the book cannot place is skipped, not added")
end

-- A paste over 2,000,000 characters is refused before anything is stripped.
do
    local base=make({v=1,region=3,list={}})
    check(BT.decode(base..(" "):rep(1000000),3),"a long run of spaces is stripped and the text reads")
    local out,why=BT.decode(base..(" "):rep(2000000),3)
    check(out==nil and why=="damaged","over 2,000,000 characters is damaged")
end

-- The class travels as "c": only a class the sender's list shows, only one of the nine Forever classes on the way in.
do
    local a=add({fullName="Cla Mage",reasonIds={"spam"}}); add({fullName="Cla None",reasonIds={"spam"}}); local c=add({fullName="Cla Bad",reasonIds={"spam"}})
    local text=assert(BT.encode(store,3,true,{[a.id]="MAGE",[c.id]="DEATHKNIGHT",[999]="ROGUE"}))
    local byName={}
    for _,row in ipairs(raw(text).list) do byName[row.n]=row end
    check(byName["Cla Mage"].c=="MAGE" and byName["Cla None"].c==nil and byName["Cla Bad"].c==nil,"a class is sent only when shown and valid")
    local back={}
    for _,row in ipairs(BT.decode(text,3).rows) do back[row.name]=row.class end
    check(back["Cla Mage"]=="MAGE" and back["Cla None"]==nil,"the class round-trips")
    check(raw((BT.encode(store,3,true))).list[1].c==nil,"no map: no class")
    for _,value in ipairs({5,true,{},"DEATHKNIGHT","mage","MAGE ",("A"):rep(200000),"WARRIOR"}) do
        local rows=assert(decoded({v=1,region=3,list={{n="Hos Tile",r={"spam"},c=value}}})).rows
        check(#rows==1 and rows[1].name=="Hos Tile" and rows[1].class==(value=="WARRIOR" and "WARRIOR" or nil),"hostile class "..type(value).." is dropped, the player stays")
    end
    check(assert(decoded({v=1,region=3,list={{n="Old Text",r={"spam"}}}})).rows[1].class==nil,"an old text has no class")
end

print(("RESULT blacklist-transfer %d passed 0 failed"):format(count))
