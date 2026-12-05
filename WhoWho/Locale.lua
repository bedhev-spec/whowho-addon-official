local P=WhowhoPreview
local french

function P.InitLanguage()
    local locale=P.manual.nativeRead.read(GetLocale)
    P.clientLocale=type(locale)=="string" and locale or "enUS"
    french=P.clientLocale=="frFR" and P.localeFr
end

-- Picks the singular key for 1, and for 0 too in French.
function P.Plural(n,one,many)
    if n==1 or (french and n==0) then return one end
    return many
end

-- A key may end in "@context" to keep one English word apart per meaning; English drops the suffix.
function P.L(english,...)
    local text=french and french[english] or (english:gsub("@.*$",""))
    if select("#",...)>0 then return string.format(text,...) end
    return text
end
