-- Simulated Forever transport only: member record cap and packet size cap, at the boundary.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
local check,bus,rows,event,member,guildCache=T.check,T.bus,T.rows,T.event,T.member,T.guildCache

-- A character is recorded only while fewer than 256 others are; the 256th slot is the last.
for _, others in ipairs({255,256}) do
    local b=bus()
    local members={}
    for i=1,others do members[string.format("3:Alt %s%s",string.char(65+i%26),string.char(97+math.floor(i/26)))]="3:303" end
    local db=guildCache(members)
    b:client("Capped Member",{shared=db})
    b:advance(5)
    check((member(db)=="3:101")==(others==255),
        others.." recorded characters "..(others==255 and "leave room for" or "leave no room for").." one more")
end

-- Packets up to 240 bytes apply; one more byte is dropped whole.
for _, size in ipairs({240,241}) do
    local b=bus()
    local a=b:client("Packet Reader")
    local message="E|3:101|,0,Sub Aa"
    for letter=98,122 do
        if #message+#"|,0,Sub Ax"<=size then message=message.."|,0,Sub A"..string.char(letter) end
    end
    message=message..string.rep("x",size-#message)
    check(#message==size,"the packet has the tested size")
    event(a,message)
    check((#a.g.list()>0)==(size==240),size.." byte packets are "..(size==240 and "applied" or "ignored"))
end

print(string.format("RESULT guild-blacklist-sync caps %d passed",T.count()))
