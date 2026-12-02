-- Change log shown in Settings: data only, newest version first.
-- A release adds one entry at the top: the final version (no "v", no "-rc.N") and the same lines in English and French.
local P=WhowhoPreview
local M={}
P.Changelog=M

M.entries={
    {version="1.0.0",
        en={
            "New look for the whole window,.",
            "Achievements: a new page and a banner when you earn one.",
            "A reminder to save your lists after you change them.",
            "Encounters: clearer header, list and details.",
            "Guild Blacklist: entries sync between guild members.",
        },
        fr={
            "Nouvelle apparence pour toute la fenêtre,.",
            "Succès : une nouvelle page et une bannière à chaque succès obtenu.",
            "Un rappel pour sauvegarder vos listes après une modification.",
            "Rencontres : en-tête, liste et détails plus clairs.",
            "Liste noire de guilde : les entrées se synchronisent entre membres de la guilde.",
        }},
}

-- Lines of one entry in the client language.
function M.lines(entry)
    return P.clientLocale=="frFR" and entry.fr or entry.en
end
