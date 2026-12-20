-- Shared helpers for the hidden_errors_* specs: pins of what WhoWho's own failing code leaves behind. Simulated; no client proof.
return function()
local K={count=0}
function K.check(cond,msg)
    K.count=K.count+1
    if not cond then print("FAIL "..msg); os.exit(1) end
end
-- A client error handler that keeps what it hears. Later checks read it (a pin and its report sit side by side).
function K.collect(s)
    local seen={}
    s.errorHandler=function(err) seen[#seen+1]=err end
    return seen
end
-- A stand-in for WhoWho's own call that counts its runs and throws text: calls>0 proves the pinned place was reached.
function K.thrower(text)
    local t={calls=0}
    t.fn=function() t.calls=t.calls+1; error(text,0) end
    return t
end
-- The handler heard exactly n errors, all equal to text (n nil: at least one); the list is emptied for the next pin.
function K.heard(reports,text,n,msg)
    local all=#reports>=1 and (n==nil or #reports==n)
    for _,err in ipairs(reports) do all=all and err==text end
    K.check(all,msg or ("the error is reported once with its own text: "..text.." ("..#reports..")"))
    for i=#reports,1,-1 do reports[i]=nil end
end
function K.finish(name)
    print(string.format("RESULT %s %d passed 0 failed",name,K.count))
end
return K
end
