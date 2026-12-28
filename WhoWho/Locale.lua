local P=WhowhoPreview
local translated

function P.InitLanguage()
    local locale=P.manual.nativeRead.read(GetLocale)
    P.clientLocale=type(locale)=="string" and locale or "enUS"
    translated=P.clientLocale=="frFR" and P.localeFr or P.clientLocale=="deDE" and P.localeDe
end

-- Picks the singular key for 1, and for 0 too in French (German and English use the plural for 0).
function P.Plural(n,one,many)
    if n==1 or (n==0 and P.clientLocale=="frFR") then return one end
    return many
end

function P.L(english,...)
    local text=translated and translated[english] or english
    if select("#",...)>0 then return string.format(text,...) end
    return text
end
