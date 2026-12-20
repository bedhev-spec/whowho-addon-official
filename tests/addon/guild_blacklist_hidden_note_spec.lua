-- Simulated Forever transport only: hidden characters in a Guild Blacklist note change nothing that is saved or sent.
local root=arg[1] or "."
local T=dofile(root.."/tests/addon/guild_sync_support.lua")(root)
local check,bus,rows,sentBy=T.check,T.bus,T.rows,T.sentBy
local ZW,RLO="\226\128\139","\226\128\174"

-- A note with nothing visible cannot be shared, and the save that follows without a note works.
do
    local b=bus()
    local a=b:client("Guild Author")
    b:advance(5)
    local scope=a.g.context()
    check(a.g.add("Blank Note",{"fraud"},ZW.."\239\187\191",scope)=="invalid_note" and not rows(a)["Blank Note"],
        "a note of hidden characters is refused and nothing is saved")
    check(a.g.add("Blank Note",{"fraud"},RLO,scope)=="invalid_note","a direction character alone is refused too")
    check(a.g.add("Blank Note",{"fraud"},nil,scope)=="shared" and rows(a)["Blank Note"],"the following save without a note works")
    check(a.g.add("Seen Note",{"fraud"},"seen"..ZW,scope)=="shared","a note with visible text and a hidden character is still shared")
    check(a.g.canShareNote(ZW)==false and a.g.canShareNote("x")==true and a.g.canShareNote("\t")==false,"canShareNote follows the visible text")
end

-- A save that already holds such notes loads with every row, bytes unchanged.
do
    local saved={version=1,scopes={["3:101"]={
        ["Zero Width"]={rev=0,reasonIds={"spam"},note=ZW,noteRev=12801},
        ["Mixed Text"]={rev=0,reasonIds={"spam"},note="a"..RLO.."b",noteRev=12801},
        ["Plain Text"]={rev=0,reasonIds={"spam"},note="plain",noteRev=12801},
    }}}
    local b=bus()
    local a=b:client("Old Save",{shared=saved})
    b:advance(5)
    check(a.g.context()~=nil and rows(a)["Zero Width"] and rows(a)["Mixed Text"] and rows(a)["Plain Text"],"every row of an old save loads")
    check(saved.scopes["3:101"]["Zero Width"].note==ZW and saved.scopes["3:101"]["Mixed Text"].note=="a"..RLO.."b","the saved bytes are kept")
end

-- A note from a guildmate on an older version is stored as sent and never sent back.
do
    local b=bus()
    local a=b:client("Older Sender")
    local peer=b:client("Receiver")
    b:advance(5)
    local scope=a.g.context()
    local note="se"..ZW.."nt"
    check(a.g.add("Old Note",{"fraud","spam"},note,scope)=="shared","the sender shares a note that holds a hidden character")
    b:advance(5)
    local row=rows(peer)["Old Note"]
    check(row and row.note==note and table.concat(row.reasonIds,",")=="fraud,spam","the receiver keeps the note and its reasons")
    local mine=a.e.WhowhoGuildBlacklistDB.scopes["3:101"]["Old Note"]
    local theirs=peer.e.WhowhoGuildBlacklistDB.scopes["3:101"]["Old Note"]
    check(theirs.note==note and theirs.noteRev==mine.noteRev,"the note and its revision are stored as sent")
    local start=#b.packets
    b:advance(120)
    check(sentBy(b,peer,start,"^[DE]|")==0 and sentBy(b,a,start,"^[DE]|")==0,"two clients with the same note do not send it again")
end

check(T.H.forbiddenCalls==0,"the fake bus never invokes real native actions")
print(string.format("RESULT guild-blacklist-hidden-note %d passed",T.count()))
