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
            "WoW only saves your lists at logout or /reload, so WhoWho now reminds you, politely, every 45 minutes.",
            "Encounters: zones, counts and a detail pane, so you know exactly where that rogue keeps camping you.",
            "Friends and Blacklist get detail panes, favorites stay on top, and long lists now turn pages.",
            "Blacklist alerts: shorter reasons, class-colored names, and 90 seconds of quiet after you add someone. They know what they did.",
            "Fixed: dark class colors are readable again, amber only means a real warning, and the player tooltip looks right on the first hover.",
            "And this page, so you never miss what changed.",
        },
        fr={
            "Un tout nouveau look : cadres en bronze, boutons plats et un registre qui a enfin sa place en Azeroth.",
            "Des succès ! Plus de 30, avec bannière et fanfare. Oui, il y en a un pour se faire un ami mage.",
            "WoW n’enregistre vos listes qu’à la déconnexion ou avec /reload : WhoWho vous le rappelle désormais, poliment, toutes les 45 minutes.",
            "Rencontres : zones, compteurs et volet de détails, pour savoir exactement où ce voleur vous campe.",
            "Amis et liste noire ont leur volet de détails, les favoris restent en tête et les longues listes se tournent page par page.",
            "Alertes de liste noire : motifs plus courts, noms aux couleurs de classe, et 90 secondes de calme après un ajout. Il sait ce qu’il a fait.",
            "Corrigé : les couleurs de classe sombres sont de nouveau lisibles, l’ambre signale seulement un vrai avertissement, et l’infobulle du joueur s’affiche bien dès le premier survol.",
            "Et cette page, pour ne rien manquer des nouveautés.",
        }},
}

-- Lines of one entry in the client language.
function M.lines(entry)
    return P.clientLocale=="frFR" and entry.fr or entry.en
end
