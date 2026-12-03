-- Change log shown in Settings: data only, newest version first.
-- A release adds one entry at the top: the final version (no "v", no "-rc.N") and its sections, in this order:
-- new, improved, fixed, misc. Omit an empty section; each section has the same lines in English and French.
local P=WhowhoPreview
local M={}
P.Changelog=M

-- Section kind -> heading, an English source key for P.L.
M.titles={new="New features",improved="Improvements",fixed="Fixes",misc="Miscellaneous"}

M.entries={
    {version="1.0.0",sections={
        {kind="new",
            en={
                "Redesigned window: bronze frames and flat buttons. It finally looks like it belongs in Azeroth.",
                "Achievements! More than 30 of them, with a banner and a fanfare. Yes, there is one for befriending a Mage.",
                "WoW only saves your lists at logout or /reload, so WhoWho now nudges you every 45 minutes while changes are unsaved.",
                "And this page. Opening it may have earned you something.",
            },
            fr={
                "Fenêtre repensée : cadres en bronze et boutons plats. Elle a enfin sa place en Azeroth.",
                "Des succès ! Plus de 30, avec bannière et fanfare. Oui, il y en a un pour se faire un ami mage.",
                "WoW ne sauvegarde vos listes qu’à la déconnexion ou avec /reload : WhoWho vous relance donc toutes les 45 minutes tant que des changements ne sont pas sauvegardés.",
                "Et cette page, l’ouvrir vous a peut-être rapporté quelque chose.",
            }},
        {kind="improved",
            en={
                "Encounters: the zone has its own column and times are relative (5 min ago). Now you know where that rogue keeps camping you.",
                "Friends and Blacklist: redesigned detail panes.",
                "Friends, Blacklist and Encounters: long lists get page buttons. The mouse wheel still works.",
                "Blacklist alerts: two reasons at most and class-colored names.",
                "WhoWho now waits 90 seconds, not 3 minutes, before alerting on someone you just added. They know what they did.",
                "Filters now show their value, like Role: Healer, and each one has its own x to clear it.",
            },
            fr={
                "Rencontres : la zone a sa propre colonne et l’heure devient relative (il y a 5 min). Vous saurez où ce voleur n’arrête pas de vous camper.",
                "Amis et liste noire : volets de détails repensés.",
                "Amis, liste noire et rencontres : les longues listes ont des boutons de page. La molette fonctionne toujours.",
                "Alertes de liste noire : deux motifs au plus et noms aux couleurs de classe.",
                "Après un ajout, WhoWho attend désormais 90 secondes au lieu de 3 minutes avant d’alerter.",
                "Les filtres affichent maintenant leur valeur, par exemple rôle : soigneur, et chacun a sa croix pour l’effacer.",
            }},
        {kind="fixed",
            en={
                "Dark class colors are easier to read.",
                "Amber only means a real warning.",
                "The Friend or Blacklisted tooltip line shows on the first hover of a portrait.",
                "Names match however you type their case.",
                "Guild Blacklist players get the tooltip label too.",
                "A Friend keeps the last level found.",
                "The scrollbar can now be dragged.",
            },
            fr={
                "Les couleurs de classe sombres sont plus lisibles.",
                "L’ambre ne signale plus qu’un vrai avertissement.",
                "La ligne ami ou sur liste noire du tooltip s’affiche dès le premier survol d’un portrait.",
                "Les noms correspondent quelle que soit la casse saisie.",
                "Les joueurs de la liste noire de guilde ont aussi leur ligne dans le tooltip.",
                "Un ami garde le dernier niveau trouvé.",
                "La barre de défilement se fait enfin glisser.",
            }},
    }},
}

-- Lines of one section in the client language.
function M.lines(section)
    return P.clientLocale=="frFR" and section.fr or section.en
end
