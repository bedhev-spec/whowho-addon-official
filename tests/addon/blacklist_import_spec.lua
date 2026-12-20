-- Blacklist import into the saved book: the merge, one save, all or nothing, silence for new entries, marks, saves old and new.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/nameplate_support.lua")(root)
local check=T.check
local function list(t) return table.concat(t,",") end

local function letters(i)
    local out={}
    repeat out[#out+1]=string.char(97+i%26); i=math.floor(i/26) until i==0
    return table.concat(out)
end
local function pname(i) return "Pl"..letters(i).." Qu"..letters(i) end
local function row(name,reasons,note,class) return {name=name,reasons=reasons or {"spam"},note=note,class=class} end
local function rows(...) return {rows={...},bad=0} end

-- A world with entries: "Old One" (own note), "Same One", "Old Mark" and a Friend.
local function world(options,maker)
    local s=(maker or T.fresh)(options)
    local P,A=s.e.WhowhoPreview,s.A
    local function put(fields)
        local record={membership="blacklist",identityState="resolved",region=3}
        for k,v in pairs(fields) do record[k]=v end
        return assert(A.store.add(record,100))
    end
    local old=put({fullName="Old One",reasonIds={"spam"},note="mine"})
    local same=put({fullName="Same One",reasonIds={"fraud","other"}})
    local friend=put({fullName="Jaina Proudmoore",membership="friend"})
    A.refresh()
    local seen={book=0,user=0}
    P.Signals.on("bookChanged",function() seen.book=seen.book+1 end)
    P.Signals.on("userDataChanged",function() seen.user=seen.user+1 end)
    return s,P,A,{old=old,same=same,friend=friend,put=put,seen=seen}
end
local function snapshot(s) return s.e.WhowhoPreview.BlacklistTransfer.available() and s.e.C_EncodingUtil.SerializeCBOR(s.A.store.export()) end
local function sorted(t) local out={}; for k in pairs(t) do out[#out+1]=k end; table.sort(out); return list(out) end

-- Merge: add, union, notes, counts, marks, roster item.
do
    local s,P,A,w=world()
    local before=snapshot(s)
    local forgotten,forget={},A.whoLookup.forget
    A.whoLookup.forget=function(id) forgotten[#forgotten+1]=id; return forget(id) end
    local rosterFacts,report=0,P.Achievements.report
    P.Achievements.report=function(fact) if fact.kind=="roster" then rosterFacts=rosterFacts+1 end; return report(fact) end
    local result,why=A.importBlacklist(rows(
        row("new player",{"fraud","spam"},"n1"),
        row("Old One",{"griefing"},"theirs"),
        row("same one",{"other"},"ignored when same"),
        row("Jaina Proudmoore"),
        row("Current Character"),
        row("Solo"),
        row("Nothing Here",{})),true)
    check(result and why==nil,"import returns the counts: "..tostring(why))
    check(result.added==1 and result.updated==2 and result.unchanged==0 and result.skipped==4 and #result.friends==1 and result.friends[1]=="Jaina Proudmoore",
        "counts: 1 added, 2 updated, 4 skipped, the Friend named")
    local new=A.store.find(3,"New Player")
    table.sort(forgotten)
    check(list(forgotten)==list({w.old.id,w.same.id}),"updated entries forget their Who answer (its updatedAt moved); the new one has none: "..list(forgotten))
    check(new and list(new.reasonIds)=="fraud,spam" and list(new.importedNotes)=="n1" and new.membership=="blacklist","new player: reasons and note")
    check(new.note==nil and new.guid==nil and new.lastKnown==nil,"no own note, no guid, no class from the text")
    local old=A.store.get(w.old.id)
    check(list(old.reasonIds)=="griefing,spam" and old.note=="mine" and list(old.importedNotes)=="theirs","union in catalog order, own note untouched, note appended")
    local same=A.store.get(w.same.id)
    check(list(same.reasonIds)=="fraud,other" and same.importedNotes[1]=="ignored when same","a note alone updates the entry")
    check(A.store.get(w.friend.id).membership=="friend" and A.store.get(w.friend.id).importedNotes==nil,"the Friend is not touched")
    check(s.e.WhowhoAddressBookDB.regions[3][new.id].importedNotes[1]=="n1","the saved book holds the field")
    check(sorted(P.db.importMarks)==sorted({[new.id]=true,[w.old.id]=true,[w.same.id]=true}),"added and updated entries are marked")
    local item
    for _,candidate in ipairs(A.records) do if candidate.id==w.old.id then item=candidate end end
    check(item and list(item.importedNotes)=="theirs","the roster item carries importedNotes")
    item.importedNotes[1]="mutated"
    check(A.store.get(w.old.id).importedNotes[1]=="theirs","the roster item holds a copy")
    check(w.seen.book==1 and w.seen.user==1,"one bookChanged and one userDataChanged: "..w.seen.book..","..w.seen.user)
    check(snapshot(s)~=before,"the book changed")
    check(rosterFacts==1 and P.Achievements.state("blacklist.taking-names")=="earned","the roster is reported once: "..rosterFacts)
end

-- The same import twice: no duplicate reason, notes added again, then unchanged without notes.
do
    local s,P,A,w=world()
    local input=rows(row("Old One",{"spam"},"theirs"))
    local first=A.importBlacklist(input,true)
    local second=A.importBlacklist(input,true)
    check(first.updated==1 and second.updated==1 and list(A.store.get(w.old.id).importedNotes)=="theirs,theirs","the same note is added again")
    check(list(A.store.get(w.old.id).reasonIds)=="spam","no duplicate reason")
    local off=A.importBlacklist(input,false)
    check(off.updated==0 and off.unchanged==1 and w.seen.book==2,"notes off: nothing to change, no save and no signal")
    -- A sixth note drops the oldest.
    for i=1,5 do A.importBlacklist(rows(row("Old One",{"spam"},"n"..i)),true) end
    check(list(A.store.get(w.old.id).importedNotes)=="n1,n2,n3,n4,n5","only the 5 newest notes are kept")
    A.importBlacklist(rows(row("Old One",{"spam"},"n6")),true)
    check(list(A.store.get(w.old.id).importedNotes)=="n2,n3,n4,n5,n6","the sixth drops the oldest")
    A.importBlacklist(rows(row("Old One",{"spam"},"a"),row("Old One",{"spam"},"b")),true)
    check(list(A.store.get(w.old.id).importedNotes)=="n4,n5,n6,a,b","two in one text append in order")
end

-- A player deleted before comes back.
do
    local s,P,A,w=world()
    local target
    for _,item in ipairs(A.records) do if item.fullName=="Old One" then target=item end end
    assert(A.delete(target))
    check(A.store.find(3,"Old One")==nil,"deleted")
    local result=A.importBlacklist(rows(row("Old One",{"fraud"},"back")),true)
    local again=A.store.find(3,"Old One")
    check(result.added==1 and again and list(again.reasonIds)=="fraud" and again.note==nil,"the deleted player comes back, without the old note")
end

-- Nothing to do: counts only, no save, no signal, no mark.
do
    local s,P,A,w=world()
    local db,before=s.e.WhowhoAddressBookDB,snapshot(s)
    local result=A.importBlacklist(rows(row("Jaina Proudmoore"),row("Old One",{"spam"}),row("Current Character")),true)
    check(result and result.added==0 and result.updated==0 and result.unchanged==1 and result.skipped==2 and #result.friends==1,"counts of an import that changes nothing")
    check(w.seen.book==0 and w.seen.user==0 and snapshot(s)==before and s.e.WhowhoAddressBookDB==db and P.db.importMarks==nil,"no save, no signal, no mark")
    local empty=A.importBlacklist(rows(),true)
    check(empty and empty.added==0 and w.seen.book==0,"an empty list saves nothing")
    local bad=A.importBlacklist({rows={},bad=3},true)
    check(bad.skipped==3,"unusable rows are counted as skipped")
end

-- Refusals leave the book as it was.
do
    local function untouched(label,run,message)
        local s,P,A,w=world()
        local db,before=s.e.WhowhoAddressBookDB,snapshot(s)
        local marks={[w.old.id]=true}
        P.db.importMarks=marks
        local defers,real=0,s.B.deferNewBlacklists
        s.B.deferNewBlacklists=function(...) defers=defers+1; return real(...) end
        local result,why=run(s,A,P,w)
        check(result==nil and (message==nil or why==message),label..": refused with "..tostring(why))
        check(snapshot(s)==before and s.e.WhowhoAddressBookDB==db,label..": the book and the saved variable are identical")
        check(w.seen.book==0 and w.seen.user==0 and P.db.importMarks==marks and sorted(marks)==tostring(w.old.id),label..": no signal, marks untouched")
        return s,A,defers
    end
    local input=rows(row("New One"),row("Old One",{"fraud"},"x"))
    local _,_,defers=untouched("region changed",function(s,A) s.region(4); return A.importBlacklist(input,true) end,"Region unavailable or changed; no changes saved.")
    check(defers==0,"region changed: nobody silenced")
    untouched("time unavailable",function(s,A) s.e.GetServerTime=function() return nil end; return A.importBlacklist(input,true) end,"Time unavailable; no changes saved.")
    untouched("own name unreadable",function(s,A) s.e.UnitNameUnmodified=function() return nil end; return A.importBlacklist(input,true) end,
        "Your character's name is unavailable. Try again shortly.")
    untouched("own name hidden",function(s,A) s.e.UnitNameUnmodified=function() return "Current" end; return A.importBlacklist(input,true) end,
        "Your character's name is unavailable. Try again shortly.")
    _,_,defers=untouched("book swapped on the way",function(s,A)
        local reopened=s.namespace.AddressBook.open(A.store.export())
        s.e.UnitNameUnmodified=function() A.store=reopened; return "Current","Character" end
        return A.importBlacklist(input,true)
    end,"Address book changed; try again.")
    check(defers==1,"book swapped: the silence step refuses, nobody is silenced")
    _,_,defers=untouched("region changed on the way",function(s,A)
        s.e.UnitNameUnmodified=function() s.region(4); return "Current","Character" end
        return A.importBlacklist(input,true)
    end,"Address book changed; try again.")
    local bare=T.fresh()
    bare.A.store=nil
    local missing,reason=bare.A.importBlacklist(rows(row("A B")),true)
    check(missing==nil and type(reason)=="string","no book: refused")
    -- Candidate refused half way: nothing saved, nobody silenced, no mark.
    local s2,P2,A2,w2=world()
    local data=A2.store.export()
    data.nextId=9007199254740989
    s2.A.store=s2.namespace.AddressBook.open(data)
    local db,before=s2.e.WhowhoAddressBookDB,snapshot(s2)
    local fresh,spy=0,s2.B.deferNewBlacklists
    s2.B.deferNewBlacklists=function(...) fresh=fresh+1; return spy(...) end
    local result2,why2=A2.importBlacklist(rows(row("New One"),row("New Two"),row("New Three")),true)
    check(result2==nil and why2:find("id_exhausted",1,true),"a refused add drops the whole candidate: "..tostring(why2))
    check(snapshot(s2)==before and s2.e.WhowhoAddressBookDB==db and fresh==0 and P2.db.importMarks==nil and w2.seen.book==0,"half-way refusal: book identical, nobody silenced, no mark")
    check(A2.store.find(3,"New One")==nil,"the first add is not in the book")
    -- A candidate that does not reopen is never saved.
    local s3,P3,A3,w3=world()
    local before3,realOpen,calls=snapshot(s3),s3.namespace.AddressBook.open,0
    s3.namespace.AddressBook.open=function(...) calls=calls+1; if calls==2 then return nil,"invalid_data" end; return realOpen(...) end
    local result3,why3=A3.importBlacklist(rows(row("New One")),true)
    s3.namespace.AddressBook.open=realOpen
    check(result3==nil and why3=="Address book unavailable; no changes saved." and snapshot(s3)==before3 and w3.seen.book==0 and P3.db.importMarks==nil,
        "a candidate that does not reopen is refused, nothing saved")
    check(A3.importBlacklist(rows(row("New One")),true).added==1,"and the next import works")
end

-- A past clock regression: an entry saved in the future can still be updated.
do
    local s,P,A,w=world()
    local data=A.store.export()
    data.regions[3][w.old.id].updatedAt=500
    A.store=s.namespace.AddressBook.open(data)
    local result,why=A.importBlacklist(rows(row("Old One",{"fraud"})),true)
    check(result and result.updated==1 and A.store.get(w.old.id).updatedAt==500,"an updatedAt ahead of the clock is not moved back: "..tostring(why))
end

-- Silence: new entries wait 90 seconds, updated ones do not.
do
    local s,P,A,w=world()
    local guid="Player-701-00000009"
    A.importBlacklist(rows(row("Bram Valley")),false)
    s:unit("target","Bram Valley",guid,"Horde")
    s:unit("target")
    check(s.sounds()==0,"an imported new entry is silent for the first seconds")
    s:tick(100)
    s:unit("target","Bram Valley",guid,"Horde")
    check(s.sounds()==1,"and sounds after the wait")
    local s2,P2,A2,w2=world()
    A2.importBlacklist(rows(row("Old One",{"fraud"})),false)
    s2:unit("target","Old One","Player-701-00000010","Horde")
    check(s2.sounds()==1,"an updated entry is not silenced")
    check(list(s2.A.store.get(w2.old.id).reasonIds)=="fraud,spam","the entry was updated")
end

-- The bulk silence refuses as a whole, before it silences anyone.
do
    local s,P,A,w=world()
    local guid="Player-701-00000011"
    local function record(name,region) return {fullName=name,region=region or 3,membership="blacklist"} end
    local function silenced(name)
        s:unit("target",name,guid,"Horde")
        local before=s.sounds()
        s:unit("target")
        return s.sounds()==before
    end
    s:add("Quiet One",guid)
    check(s.B.deferNewBlacklists({record("Quiet One"),record("Other Region",4)},A.store)==false,"a record of another region refuses the whole list")
    check(s.B.deferNewBlacklists({record("Quiet One")},A.store,function() return false end)==false,"a refusing check refuses the list")
    check(s.B.deferNewBlacklists({record("Quiet One")},s.namespace.AddressBook.open(A.store.export()))==false,"another book refuses the list")
    s:unit("target","Quiet One",guid,"Horde")
    check(s.sounds()==1,"after refusals the player still sounds")
    s:unit("target")
    local ranCheck=0
    check(s.B.deferNewBlacklists({record("Quiet One")},A.store,function() ranCheck=ranCheck+1; return true end)==true and ranCheck==1,"all checks pass once, for the whole list")
    s:tick(1)
    s:unit("target","Quiet One",guid,"Horde")
    check(s.sounds()==1,"a silenced player stays quiet")
end

-- The bulk silence: the 90 seconds start at the import, a pending group join of the name is cleared, and a change during its reads refuses.
do
    local function grouped()
        local s,P,A,w=world(nil,T.party)
        s:members(T.ally)
        s:wait(1)
        -- Bram Valley is in the group but no scan has seen them: the silence itself reads the roster.
        s.e.GetNumSubgroupMembers=function() return 2 end
        s.units.party2={name=T.hostile,guid=T.hostileGuid,faction="Horde"}
        return s,P,A,w
    end
    local s,P,A=world()
    A.importBlacklist(rows(row("Bram Valley")),false)
    s:tick(100)
    s:unit("target","Bram Valley","Player-701-00000012","Horde")
    check(s.sounds()==1,"the 90 seconds start at the import: 100 seconds with no scan, then the first sighting sounds")
    local g,_,GA=grouped()
    check(GA.importBlacklist(rows(row("Bram Valley")),false).added==1,"the grouped player is imported")
    g:event("GROUP_ROSTER_UPDATE")
    g:wait(2)
    check(g.sounds()==0,"a pending group join of an imported name is cleared, so it does not break the silence")
    -- A nested event in the silence's reads replaces the book: nothing is marked or saved.
    local h,HP,HA,hw=grouped()
    local db,before=h.e.WhowhoAddressBookDB,snapshot(h)
    local fired=0
    local read=h.e.GetUnitName
    h.e.GetUnitName=function(unit)
        if unit=="party2" and fired==0 then fired=1; HA.store=h.namespace.AddressBook.open(HA.store.export()) end
        return read(unit)
    end
    local result,why=HA.importBlacklist(rows(row("Bram Valley")),false)
    check(fired==1,"the silence read the group member")
    check(result==nil and why=="Address book changed; try again.","a book replaced during the silence refuses: "..tostring(why))
    check(snapshot(h)==before and h.e.WhowhoAddressBookDB==db and HP.db.importMarks==nil and hw.seen.book==0 and hw.seen.user==0,"nothing marked, saved or signalled")
end

-- A sixth identical note changes nothing: unchanged, no mark, no save.
do
    local s,P,A,w=world()
    local data=A.store.export()
    local same={}
    for i=1,5 do same[i]="same note" end
    data.regions[3][w.old.id].importedNotes=same
    A.store=s.namespace.AddressBook.open(data)
    A.refresh()
    w.seen.book=0
    local result=A.importBlacklist(rows(row("Old One",{"spam"},"same note")),true)
    check(result.updated==0 and result.unchanged==1 and w.seen.book==0 and w.seen.user==0 and P.db.importMarks==nil,"a note that leaves the list as it was is unchanged")
    check(A.store.get(w.old.id).updatedAt==100,"and the entry is not touched")
    local other=A.importBlacklist(rows(row("Old One",{"spam"},"new note")),true)
    check(other.updated==1 and list(A.store.get(w.old.id).importedNotes)=="same note,same note,same note,same note,new note","a different note is an update")
end

-- Silence work is linear: one pass per import, never one prune per player.
do
    local s,P,A,w=world()
    local prunes,clock=0,0
    local real=s.e.GetTime
    s.e.GetTime=function() clock=clock+1; return real() end
    local many={}
    for i=1,50 do many[i]=row(pname(i)) end
    local result=A.importBlacklist({rows=many,bad=0},false)
    local readsFor50=clock
    check(result.added==50,"50 added")
    clock=0
    local more={}
    for i=51,150 do more[i-50]=row(pname(i)) end
    A.importBlacklist({rows=more,bad=0},false)
    check(clock<=readsFor50+2,"the clock is read the same number of times for 100 as for 50: "..readsFor50.." and "..clock)
end

-- One save for many players.
do
    local s,P,A,w=world()
    local many={}
    for i=1,300 do many[i]=row(pname(i),{"spam","fraud"},"note"..i) end
    local result=A.importBlacklist({rows=many,bad=0},true)
    check(result.added==300 and w.seen.book==1 and w.seen.user==1,"300 players: one bookChanged and one userDataChanged")
    local marks=0
    for _ in pairs(P.db.importMarks) do marks=marks+1 end
    check(marks==300,"300 marks")
    check(s.e.WhowhoAddressBookDB.regions[3][A.store.find(3,pname(300)).id].importedNotes[1]=="note300","notes saved for all")
end

-- Marks of entries that no longer exist are removed at the next import, in any region.
do
    local s,P,A,w=world()
    P.db.importMarks={[w.old.id]=true,[9999]=true,[w.same.id]=true}
    local data=A.store.export()
    data.regions[4]={}
    data.regions[4][data.nextId]={id=data.nextId,schemaVersion=1,membership="blacklist",identityState="resolved",region=4,fullName="Other Region",
        reasonIds={"spam"},createdAt=1,updatedAt=1}
    local otherId=data.nextId
    data.nextId=data.nextId+1
    A.store=s.namespace.AddressBook.open(data)
    P.db.importMarks[otherId]=true
    A.importBlacklist(rows(row("Fresh One")),false)
    local fresh=A.store.find(3,"Fresh One")
    check(sorted(P.db.importMarks)==sorted({[w.old.id]=true,[w.same.id]=true,[otherId]=true,[fresh.id]=true}),
        "marks of missing entries go; entries of another region stay")
end

-- Little Black Book counts the import.
do
    local s,P,A,w=world()
    local got={}
    P.Achievements.listen(function(id) got[#got+1]=id end)
    local many={}
    for i=1,10 do many[i]=row(pname(i)) end
    A.importBlacklist({rows=many,bad=0},false)
    check(P.Achievements.state("blacklist.little-black-book")=="earned","10 imported entries earn Little Black Book (got "..list(got)..")")
end

-- Old and new saves.
do
    local s,P,A,w=world()
    A.importBlacklist(rows(row("Old One",{"spam"},"theirs"),row("New One",{"fraud"},string.rep("é",256))),true)
    local saved=s.e.WhowhoAddressBookDB
    -- The rules of the commit before this one: copy keeps unknown fields, a record check ignores them (verbatim from AddressBook.lua there).
    local function legacyCopy(value,active,lastKnown)
        local kind=type(value)
        if kind=="nil" or kind=="boolean" or kind=="string" then return value,true end
        if kind=="number" then return value,value==value and value~=math.huge and value~=-math.huge end
        if kind~="table" or getmetatable(value)~=nil or active[value] then return nil,false end
        active[value]=true
        local result={}
        for key,item in pairs(value) do
            local kt=type(key)
            if kt~="string" and kt~="number" then active[value]=nil; return nil,false end
            local cloned,ok=legacyCopy(item,active,key=="lastKnown")
            if not ok and key~="lastKnown" and key~="whoSeen" and not (lastKnown and key=="faction") then active[value]=nil; return nil,false end
            if ok then result[key]=cloned end
        end
        active[value]=nil
        return result,true
    end
    local copied,ok=legacyCopy(saved,{})
    check(ok and copied.regions[3][A.store.find(3,"Old One").id].importedNotes[1]=="theirs","an older build copies the save whole, field included")
    local function legacyNote(value)
        if value==nil then return true end
        if type(value)~="string" then return false end
        local _,count=value:gsub("[^\128-\191]","")
        return count<=256
    end
    for _,records in pairs(copied.regions) do
        for id,record in pairs(records) do
            check(record.id==id and record.schemaVersion==1 and legacyNote(record.note) and (record.membership=="friend" or type(record.reasonIds)=="table"),
                "an older build's record checks pass for "..record.fullName)
        end
    end
    -- This build loads it back, and a save with no field, a bad field and five full notes.
    local reopened=assert(s.namespace.AddressBook.open(saved))
    check(list(reopened.find(3,"Old One").importedNotes)=="theirs","this build reads its own save back")
    local five={}
    for i=1,5 do five[i]=string.rep("x",256) end
    local data=A.store.export()
    data.regions[3][A.store.find(3,"Old One").id].importedNotes=five
    data.regions[3][A.store.find(3,"New One").id].importedNotes={"ok",0/0}
    local both=assert(s.namespace.AddressBook.open(data))
    check(#both.find(3,"Old One").importedNotes==5 and both.find(3,"New One").importedNotes==nil,"five full notes load; a bad list is dropped, the book opens")
    for _,record in pairs(both.export().regions[3]) do check(record.note==nil or #record.note<=256,"note never exceeds 256") end
end

-- Cost grows in line: 5,000 players into a book of 500 against 500 players into a book of 500.
do
    local function timed(count,tombstones)
        local s,P,A,w=world()
        for i=1,500 do w.put({fullName=pname(100000+i),reasonIds={"other"}}) end
        if tombstones then
            local data=A.store.export()
            data.archived=data.archived or {}
            for i=1,tombstones do
                data.archived[data.nextId]={id=data.nextId,region=3,fullName=pname(200000+i),entered={blacklist=1}}
                data.nextId=data.nextId+1
            end
            A.store=s.namespace.AddressBook.open(data)
        end
        A.refresh()
        local many={}
        for i=1,count do many[i]=row(pname(i),{"spam"},"n") end
        local started=os.clock()
        local result=A.importBlacklist({rows=many,bad=0},true)
        local took=os.clock()-started
        check(result and result.added==count,count.." players imported")
        return took
    end
    local small=timed(500)
    local large=timed(5000)
    local ratio=large/math.max(small,1e-6)
    print(("import 500: %.2fs, 5000: %.2fs, ratio %.1f (linear is 10)"):format(small,large,ratio))
    check(ratio<30,"5000 players cost about 10 times 500, not 100 times: "..ratio)
    local smallTomb=timed(500,1500)
    local largeTomb=timed(5000,1500)
    local tombRatio=largeTomb/math.max(smallTomb,1e-6)
    print(("with 1500 tombstones: 500: %.2fs, 5000: %.2fs, ratio %.1f; 500 without: %.2fs"):format(smallTomb,largeTomb,tombRatio,small))
    check(tombRatio<30,"with 1500 tombstones the cost still grows in line: "..tombRatio)
    check(smallTomb<small*3,"1500 tombstones barely slow an import: "..smallTomb.." against "..small)
end

-- A class named by the text: kept on the record as importedClass when the entry has none of its own; never counted twice.
do
    local s,P,A,w=world()
    local store=A.store
    local owned=w.put({fullName="Own Read",guid="Player-1-own",membership="friend"}); assert(store.observe(owned.id,3,"Own Read","Player-1-own","Target",100,"MAGE")); assert(store.move(owned.id,"blacklist",101,{"spam"}))
    local told=w.put({fullName="Who Told",reasonIds={"spam"}}); assert(store.observeWho(told.id,3,"Who Told",100,"PRIEST"))
    A.refresh()
    local text={row("Brand New",nil,nil,"WARLOCK"),row("Old One",nil,nil,"ROGUE"),row("Own Read",nil,nil,"DRUID"),row("Who Told",nil,nil,"HUNTER"),
        row("Same One",{"fraud"}),row("Twice Seen",nil,nil,"MAGE"),row("Twice Seen",nil,nil,"SHAMAN")}
    local preview=A.importPreview({rows=text,bad=0},false)
    check(preview.added==2 and preview.updated==1 and preview.unchanged==3,"a class counts for new players and for an entry with none of its own; own ones stay unchanged: "..preview.added.."/"..preview.updated.."/"..preview.unchanged)
    local result=A.importBlacklist({rows=text,bad=0},false)
    check(result.added==2 and result.updated==1,"the save gives the previewed counts, notes off")
    check(A.store.find(3,"Brand New").importedClass=="WARLOCK" and A.store.find(3,"Old One").importedClass=="ROGUE","new and classless entries get the class")
    check(A.store.find(3,"Twice Seen").importedClass=="SHAMAN","the last valid class of a repeated player wins")
    check(A.store.find(3,"Own Read").importedClass==nil and A.store.find(3,"Who Told").importedClass==nil and A.store.find(3,"Same One").importedClass==nil,"an own read, a Who answer or no class in the text: nothing set")
    check(A.store.find(3,"Old One").lastKnown==nil and A.store.find(3,"Old One").whoSeen==nil,"never written as the player's own class")
    local again=A.importBlacklist({rows=text,bad=0},false)
    check(again.added==0 and again.updated==0 and again.unchanged==6,"the same text again changes nothing: "..again.updated.."/"..again.unchanged)
    local other=A.importBlacklist(rows(row("Old One",nil,nil,"PRIEST")),false)
    check(other.updated==1 and A.store.find(3,"Old One").importedClass=="PRIEST","another imported class replaces the earlier one")
    local noClass=A.importBlacklist(rows(row("Old One",nil,nil,nil)),false)
    check(noClass.unchanged==1 and A.store.find(3,"Old One").importedClass=="PRIEST","a text without a class keeps it")
    -- Validation: add and edit check it, a bad saved value is dropped at load.
    check(select(2,A.store.add({membership="blacklist",identityState="resolved",region=3,fullName="Bad Add",reasonIds={"spam"},importedClass="mage"},100))=="invalid_record","add refuses a bad class")
    check(select(2,A.store.edit(told.id,{importedClass="MAGE 1"},100))=="invalid_edit","edit refuses a bad class")
    local id=A.store.find(3,"Old One").id
    check(A.store.edit(id,{importedClass=false},200) and A.store.find(3,"Old One").importedClass==nil,"edit false removes it")
    local data=A.store.export()
    data.regions[3][A.store.find(3,"Brand New").id].importedClass="warlock"
    data.regions[3][A.store.find(3,"Twice Seen").id].importedClass={}
    local reopened=assert(s.namespace.AddressBook.open(data))
    check(reopened.find(3,"Brand New").importedClass==nil and reopened.find(3,"Twice Seen").importedClass==nil and reopened.find(3,"Brand New").fullName=="Brand New","a bad saved class is dropped and the book opens")
    check(reopened.find(3,"Old One")~=nil,"other records load")
    -- A 17-letter token fails everywhere; a value that cannot be cloned costs only that field; a draft keeps none.
    local long=("A"):rep(17)
    local keep=A.store.find(3,"Old One")
    check(select(2,A.store.add({membership="blacklist",identityState="resolved",region=3,fullName="Long Add",reasonIds={"spam"},importedClass=long},100))=="invalid_record","add refuses 17 letters")
    check(select(2,A.store.edit(keep.id,{importedClass=long},300))=="invalid_edit","edit refuses 17 letters")
    for _,bad in ipairs({0/0,math.huge,-math.huge}) do
        local before=A.store.find(3,"Old One").importedClass
        check(select(2,A.store.edit(keep.id,{importedClass=bad},300))=="invalid_edit" and A.store.find(3,"Old One").importedClass==before,"edit refuses a value that cannot be cloned and changes nothing")
    end
    assert(A.store.edit(keep.id,{importedClass="MAGE"},300))
    local draft=assert(A.store.add({membership="friend",identityState="unresolved",fullName="Draft Only",importedClass="MAGE"},100))
    local mixed=A.store.export()
    mixed.regions[3][keep.id].importedClass=long
    mixed.regions[3][A.store.find(3,"Brand New").id].importedClass=0/0
    mixed.regions[3][A.store.find(3,"Twice Seen").id].importedClass=math.huge
    local loaded=assert(s.namespace.AddressBook.open(mixed),"a book with uncloneable values opens")
    check(loaded.find(3,"Old One").importedClass==nil and loaded.find(3,"Brand New").importedClass==nil and loaded.find(3,"Twice Seen").importedClass==nil,"17 letters, NaN and infinity are dropped")
    check(loaded.find(3,"Brand New").reasonIds[1]=="spam" and loaded.find(3,"Own Read")~=nil and loaded.find(3,"Twice Seen")~=nil,"the records keep their other fields")
    local back=loaded.get(draft.id)
    check(back and back.fullName=="Draft Only" and back.importedClass==nil,"a saved draft loads without an imported class")
end

-- The preview gives the counts of the save and saves nothing.
do
    local s,P,A,w=world()
    local before=snapshot(s)
    local input=rows(row("new player",{"fraud"},"n"),row("Old One",{"griefing"}),row("Jaina Proudmoore"),row("Solo"))
    local preview=A.importPreview(input,true)
    check(preview.added==1 and preview.updated==1 and preview.skipped==2 and #preview.friends==1,"the preview counts the plan")
    check(w.seen.book==0 and w.seen.user==0 and snapshot(s)==before and P.db.importMarks==nil,"the preview saves, signals and marks nothing")
    local saved=A.importBlacklist(input,true)
    check(saved.added==preview.added and saved.updated==preview.updated and saved.unchanged==preview.unchanged and saved.skipped==preview.skipped,"the save gives the previewed counts")
    local noName=s.e.UnitNameUnmodified
    s.e.UnitNameUnmodified=function() return nil end
    local none,why=A.importPreview(input,true)
    check(none==nil and why=="Your character's name is unavailable. Try again shortly.","the preview refuses when the own name is unreadable")
    s.e.UnitNameUnmodified=noName
end

print(("RESULT blacklist-import %d passed 0 failed"):format(T.count()))
