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

function P.L(english,...)
    local text=french and french[english] or english
    if select("#",...)>0 then return string.format(text,...) end
    return text
end

-- Like P.L, but French may give a separate word for this context (key english.."@"..context).
function P.LC(english,context)
    return french and french[english.."@"..context] or P.L(english)
end
