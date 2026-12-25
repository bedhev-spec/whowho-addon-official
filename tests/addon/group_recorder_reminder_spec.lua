-- A recorder write is not a user edit: it never marks the save reminder. Simulated; no client proof.
local root=arg[1] or "."
local R=dofile(root.."/tests/addon/group_recorder_support.lua")(root)
local STAY=R.STAY
local count=0
local function check(cond,msg)
    count=count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
local r=R.boot()
local marks=0
local real=r.p.SaveReminder.mark
r.p.SaveReminder.mark=function(...) marks=marks+1; return real(...) end
r.party({R.member(1),R.member(2)}); r.fire(); r.run()
r.advance(r.config.time+STAY+2); r.fire(); r.run()
check(#r.groups()==1 and #r.groups()[1].members==2,"fixture: the recorder wrote a group")
check(marks==0,"a recorder write does not mark the reminder")

print(string.format("RESULT group-recorder-reminder %d passed 0 failed",count))
