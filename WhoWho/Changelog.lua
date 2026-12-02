-- Change log shown in Settings: data only, newest version first.
-- A release adds one entry at the top: the final version (no "v", no "-rc.N") and the same lines in English and French.
local P=WhowhoPreview
local M={}
P.Changelog=M

M.entries={
    {version="1.0.0",
        en={
            "A whole new look: bronze frames, flat buttons and a ledger that finally looks like it belongs in Azeroth.",
            "Achievements! More than 30 of them, with a banner and a fanfare. Yes, there is one for befriending a Mage.",
            "WoW only saves your lists at logout or /reload, so while you have unsaved changes WhoWho now reminds you, politely, every 45 minutes.",
            "Encounters: the zone gets its own column and times read like 5 min ago, so you know exactly where that rogue keeps camping you.",
            "Friends and Blacklist: redesigned detail panes, and long lists get page buttons. The mouse wheel still works.",
            "Blacklist alerts: two reasons at most, class-colored names, and the quiet after you add someone drops from 3 minutes to 90 seconds. They know what they did.",
            "Filters now say what they filter, like Role: Healer, and each one has its own x to clear it.",
            "Fixed: dark class colors are easier to read, amber only means a real warning, and the Friend or Blacklisted tooltip line shows on the first hover of a portrait.",
            "And this page, so you never miss what changed.",
        },
        fr={
            "Un tout nouveau look : cadres en bronze, boutons plats et un registre qui a enfin sa place en Azeroth.",
            "Des succès ! Plus de 30, avec bannière et fanfare. Oui, il y en a un pour se faire un ami mage.",
            "WoW n’enregistre vos listes qu’à la déconnexion ou avec /reload : tant que des changements ne sont pas enregistrés, WhoWho vous le rappelle désormais, poliment, toutes les 45 minutes.",
            "Rencontres : la zone a sa propre colonne et les heures se lisent comme il y a 5 min, pour savoir exactement où ce voleur vous campe.",
            "Amis et liste noire : volets de détails repensés, et les longues listes ont des boutons de page. La molette fonctionne toujours.",
            "Alertes de liste noire : deux motifs au plus, noms aux couleurs de classe, et le calme après un ajout passe de 3 minutes à 90 secondes. Ils savent ce qu’ils ont fait.",
            "Les filtres disent maintenant ce qu’ils filtrent, par exemple Rôle : Soigneur, et chacun a son x pour l’effacer.",
            "Corrigé : les couleurs de classe sombres sont plus lisibles, l’ambre signale seulement un vrai avertissement, et la ligne Ami ou Sur liste noire de l’infobulle s’affiche dès le premier survol d’un portrait.",
            "Et cette page, pour ne rien manquer des nouveautés.",
        }},
}

-- Lines of one entry in the client language.
function M.lines(entry)
    return P.clientLocale=="frFR" and entry.fr or entry.en
end
