-- Change log shown in Settings: data only, newest version first.
-- A release adds one entry at the top: the final version (no "v", no "-rc.N") and its sections, in this order:
-- new, improved, fixed, misc. Omit an empty section; each section has the same lines in English and French.
-- A line is a string, or {"main text", sub={"a","b"}} for indented sub-items; both languages need the same sub-item counts.
local P=WhowhoPreview
local M={}
P.Changelog=M

-- Section kind -> heading, an English source key for P.L.
M.titles={new="New features",improved="Improvements",fixed="Fixes",misc="Miscellaneous"}

M.entries={
    {version="1.2.6",sections={
        {kind="new",
            en={
                {"Friends now has three lists:",
                    sub={
                        "WhoWho: your saved Friends, as before.",
                        "Battle.net: your Battle.net friends who are in Forever right now.",
                        "All: both together.",
                    }},
                "Click + to invite a Battle.net friend to your group.",
                "Click Add to WhoWho on their card to save them as a Friend.",
                "Thanks to Kapoho on CurseForge for the idea!",
                "You can now hide the minimap button: Settings > General > Show minimap button.",
            },
            fr={
                {"La page Amis a maintenant trois listes :",
                    sub={
                        "WhoWho : vos amis enregistrés, comme avant.",
                        "Battle.net : vos amis Battle.net qui sont dans Forever en ce moment.",
                        "Tous : les deux ensemble.",
                    }},
                "Cliquez sur + pour inviter un ami Battle.net dans votre groupe.",
                "Cliquez sur Ajouter à WhoWho sur sa fiche pour l’enregistrer comme ami.",
                "Merci à Kapoho sur CurseForge pour l’idée !",
                "Vous pouvez maintenant masquer le bouton de la minicarte : Paramètres > Général > Afficher le bouton de la minicarte.",
            }},
        {kind="misc",
            en={
                "Updated with the game open? Restart it: a /reload is not enough.",
            },
            fr={
                "Mise à jour faite avec le jeu ouvert ? Redémarrez-le : un /reload ne suffit pas.",
            }},
    }},
    {version="1.2.5",sections={
        {kind="new",
            en={
                {"Some big red guy told me you like vanilla. After four versions of small features and minor fixes, here is a new theme: Forever.",
                    sub={
                        "WhoWho's window and banners now come in the game's own textures.",
                        "Settings > General > Theme: pick Forever, then click Reload now.",
                        "The WhoWho look isn't going anywhere, and it's still the default.",
                    }},
            },
            fr={
                {"Un gros monsieur rouge m’a dit que vous aimiez la vanille. Après quatre versions de petits ajouts et de corrections mineures, voici un nouveau thème : Forever.",
                    sub={
                        "La fenêtre et les bannières de WhoWho reprennent maintenant les textures du jeu.",
                        "Paramètres > Général > Thème : choisissez Forever, puis cliquez sur Recharger.",
                        "L’apparence WhoWho ne disparaît pas, et reste celle par défaut.",
                    }},
            }},
        {kind="improved",
            en={
                "Switching to the Forever theme now counts for the True Colors achievement.",
                "Players you group with are now saved after 5, 10 or 15 minutes (Settings > Encounters), 10 by default. 2 minutes was barely enough to say hello: if you had it, you now have 10. 5 and 10 stay as they are.",
            },
            fr={
                "Passer au thème Forever compte maintenant pour le succès « Haut en couleur ».",
                "Les joueurs avec qui vous jouez sont maintenant enregistrés après 5, 10 ou 15 minutes (Paramètres > Rencontres), 10 par défaut. 2 minutes, c’était à peine le temps de dire bonjour : si vous aviez ce choix, vous passez à 10. Les choix 5 et 10 ne changent pas.",
            }},
        {kind="fixed",
            en={
                "The two buttons of the Clear list dialog no longer touch each other. Personal space matters.",
            },
            fr={
                "Les deux boutons de la fenêtre « Vider la liste » ne se touchent plus. Chacun son espace.",
            }},
        {kind="misc",
            en={
                "Updated while the game was running? Restart it: a /reload does not load the new files.",
            },
            fr={
                "Vous avez fait la mise à jour pendant que le jeu tournait ? Redémarrez-le : un /reload ne charge pas les nouveaux fichiers.",
            }},
    }},
    {version="1.2.4",sections={
        {kind="new",
            en={
                "In the Send Mail tab, the To box now suggests your Friends first, in teal, when their name starts with what you type. You can turn this off in Settings > General.",
            },
            fr={
                "Dans l’onglet Envoyer du courrier, le champ Destinataire propose maintenant vos amis en premier, en bleu canard, quand leur nom commence par ce que vous tapez. Vous pouvez le désactiver dans Paramètres > Général.",
            }},
        {kind="fixed",
            en={
                "Errors that WhoWho still hid are now reported too, and two different errors at the same moment are both reported.",
                "When a class found through Who could not be saved, the message now says \"Class found, but not saved.\"",
                "In a very rare case, a failing group browser highlight could report errors several times a second and make the game offer to turn off every addon; the same error is now reported at most 3 times, like every other error.",
                "An error that kept happening was reported about 120 times an hour for as long as it lasted; the same error is now reported at most 3 times per session, and WhoWho reports at most 100 errors in all.",
                "A Friend in your guild who is on the mobile app now shows as Offline, instead of Unknown or Seen online. Last seen keeps the last time they were in the game.",
                "Invisible characters, and characters that reverse the reading direction, are now removed from notes when you save one, and when you import or export a list, and are left out when a note is shown. A note with nothing visible left cannot be shared with the guild.",
                "When the Guild Blacklist cannot start, WhoWho now reports it once, and the checks for blacklisted players nearby no longer wait for it.",
                "In combat, the player tooltip now also shows Friend or Blacklisted and its red or green border, when the game lets addons read the player.",
                "The red or green border of the player tooltip now also shows when you hover a unit frame, such as your target.",
            },
            fr={
                "Les erreurs que WhoWho cachait encore sont maintenant signalées elles aussi, et deux erreurs différentes au même moment sont toutes les deux signalées.",
                "Quand une classe trouvée via Who n’a pas pu être enregistrée, le message indique maintenant « Classe trouvée, mais non enregistrée. »",
                "Dans un cas très rare, un surlignage défaillant dans la recherche de groupe pouvait signaler des erreurs plusieurs fois par seconde et amener le jeu à proposer de désactiver tous les addons ; la même erreur n’est plus signalée que 3 fois au plus, comme toute autre erreur.",
                "Une erreur qui se répétait était signalée environ 120 fois par heure tant qu’elle durait ; la même erreur n’est plus signalée que 3 fois par session au plus, et WhoWho signale au plus 100 erreurs en tout.",
                "Un ami de votre guilde connecté sur l’application mobile s’affiche maintenant « Hors ligne », au lieu de « Inconnu » ou « Aperçu en ligne ». « Dernière vue » garde la dernière fois qu’il était en jeu.",
                "Les caractères invisibles, et ceux qui inversent le sens de lecture, sont maintenant retirés des notes quand vous en enregistrez une, et quand vous importez ou exportez une liste, et ne s’affichent plus. Une note sans rien de visible ne peut pas être partagée avec la guilde.",
                "Quand la liste noire de guilde ne peut pas démarrer, WhoWho le signale une seule fois, et la vérification des joueurs de liste noire à proximité n’attend plus son démarrage.",
                "En combat, le tooltip d’un joueur indique maintenant aussi ami ou sur liste noire, avec sa bordure rouge ou verte, quand le jeu permet aux addons de lire le joueur.",
                "La bordure rouge ou verte du tooltip d’un joueur s’affiche maintenant aussi au survol d’un cadre d’unité, comme celui de votre cible.",
            }},
    }},
    {version="1.2.3",sections={
        {kind="new",
            en={
                "WhoWho now has a page in the game's Options > AddOns, with a button that opens its settings.",
                "You can now copy your Personal Blacklist as text and import one from someone else, in Settings > Import/Export. Imported notes are optional and marked as imported.",
            },
            fr={
                "WhoWho a maintenant sa page dans les Options du jeu, onglet AddOns, avec un bouton qui ouvre ses paramètres.",
                "Vous pouvez maintenant copier votre liste noire personnelle sous forme de texte et en importer une reçue d’un autre joueur, dans Paramètres > Import/Export. Les notes importées sont facultatives et signalées comme importées.",
            }},
        {kind="fixed",
            en={
                "In rare cases, a click on a banner that counts other players nearby opened Encounters on the wrong player. This no longer happens.",
            },
            fr={
                "Dans de rares cas, un clic sur une bannière signalant plusieurs joueurs ouvrait la page Rencontres sur le mauvais joueur. C’est corrigé.",
            }},
    }},
    {version="1.2.2",sections={
        {kind="new",
            en={
                "When a blacklisted player invites you to a group or whispers you, a banner tells you which it was, and why they are on your list. If you already mute their whispers, those don't trigger a warning.",
                "WhoWho can decline group invites from blacklisted players for you, and says so in chat. This is off by default: turn it on in Settings > Alerts. If a Friend is also on the Guild Blacklist, WhoWho warns you but never declines their invite.",
            },
            fr={
                "Un joueur de la liste noire vous invite dans un groupe ou vous chuchote ? Une bannière vous prévient et vous indique s’il s’agit d’une invitation ou d’un chuchotement. Si vous masquez déjà ses chuchotements, ils ne déclenchent pas d’alerte.",
                "WhoWho peut refuser à votre place les invitations de groupe des joueurs de la liste noire. Un message dans le chat vous le signale. Cette option est désactivée par défaut : activez-la dans Paramètres > Alertes. Si l’un de vos amis figure sur la liste noire de guilde, WhoWho vous prévient, mais ne refuse jamais son invitation.",
            }},
        {kind="improved",
            en={
                "Click a Blacklist banner to open the player's entry. No need to hold Ctrl anymore. Right-click to close the banner, even the test one.",
                "When the banner counts other players nearby, a click opens Encounters instead.",
            },
            fr={
                "Cliquez sur une bannière de liste noire pour ouvrir la fiche du joueur. Plus besoin de maintenir la touche Ctrl. Un clic droit ferme la bannière, y compris celle de test.",
                "Si la bannière signale plusieurs joueurs (« +2 autres à proximité »), un clic ouvre la page Rencontres, où vous les retrouvez tous.",
            }},
        {kind="fixed",
            en={
                "Muted blacklisted players stay muted after a name change, once WhoWho has seen them in game.",
                "Encounters keeps one row per player, even when they are on both your Personal and Guild Blacklists.",
                "Adding a player to your Personal Blacklist, or putting them back on it, while they are near you no longer counts the encounter twice.",
                "An empty list no longer shows a stray line.",
            },
            fr={
                "Si un joueur dont vous avez masqué les messages change de nom, ses messages restent masqués. Il faut seulement que WhoWho l’ait déjà croisé en jeu.",
                "Un joueur présent à la fois sur votre liste noire personnelle et sur celle de votre guilde n’apparaît plus en double dans la page Rencontres.",
                "Si vous ajoutez un joueur à votre liste noire personnelle, ou l’y remettez, alors qu’il est près de vous, la rencontre n’est plus comptée deux fois.",
                "Une liste vide n’affiche plus de trait inutile.",
            }},
    }},
    {version="1.2.1",sections={
        {kind="improved",
            en={
                "Achievement, change log and save reminder banners sit closer to the top of the screen, and a right click closes them.",
                "Tick \"Also add to Guild Blacklist\" with an empty note, and a tooltip suggests adding one. Let your guild know what happened: \"trust me\" only goes so far. You can still save without it.",
            },
            fr={
                "Les bannières de succès, de nouveautés et de rappel de sauvegarde sont plus près du haut de l’écran, et un clic droit les ferme.",
                "Cochez « Ajouter aussi à la liste noire de guilde » avec une note vide, et un tooltip vous suggère d’en ajouter une. Dites à votre guilde ce qui s’est passé : « faites-moi confiance », ça a ses limites. Vous pouvez toujours enregistrer sans note.",
            }},
        {kind="fixed",
            en={
                "Delete a Blacklist entry, then add the same player again: Encounters keeps one row with all their encounters instead of starting a second one.",
                "In the Encounters group lists, rows have more room for \"joined in\", and the first player under a group no longer has a double line above their name.",
            },
            fr={
                "Supprimez une entrée de liste noire, puis ajoutez de nouveau le même joueur : les Rencontres gardent une seule ligne avec toutes ses rencontres au lieu d’en créer une seconde.",
                "Dans les listes de groupes des Rencontres, les lignes laissent plus de place à « a rejoint à », et le premier joueur sous un groupe n’a plus de double trait au-dessus de son nom.",
            }},
    }},
    {version="1.2.0",sections={
        {kind="new",
            en={
                {"Encounters now has a PvE and PvP group record. Players you group with are saved once they stay 2, 5 or 10 minutes (Settings > Encounters, 5 by default), so layer swaps and one-mob groups stay out of your history.",
                    sub={
                        "A newcomer after someone leaves starts a new group, a join keeps the group, and a raid is one group. Dungeons you played are listed, and you can search by name or place, ignoring accents and case.",
                        "Last hour, Recent and Earlier. You can Add friend or Add to Blacklist, and clear the list for a fresh start.",
                        "In battlegrounds and arenas, one group per match, bragging rights not included (kept 30 days).",
                    }},
                "Group finder (LFG): listings with a blacklisted player get a red bar on each side, and listings with one of your Friends get green corner brackets. Blizzard's group tooltip shows who, and the first reason for the blacklisted. One setting turns it on or off (Settings > Encounters).",
                "Guild Blacklist rows show a player's class once you have seen them in game. A Blacklist entry with no class gets a Check class button: it first checks what WhoWho can already see, then tries Who.",
                "A banner tells you once per new version, and a click opens this change log. Yes, you are reading it.",
            },
            fr={
                {"Les Rencontres ont désormais un historique de groupe JcE et JcJ. Les joueurs avec qui vous jouez sont enregistrés après 2, 5 ou 10 minutes de présence (Paramètres > Rencontres, 5 par défaut) : les changements de couche et les groupes d’un seul monstre restent hors de votre historique.",
                    sub={
                        "Un nouvel arrivant après un départ crée un nouveau groupe, une arrivée garde le groupe, et un raid est un seul groupe. Les donjons joués sont listés, et vous pouvez chercher par nom ou lieu, sans tenir compte des accents ni de la casse.",
                        "Dernière heure, Récentes et Antérieures. Vous pouvez Ajouter un ami ou Ajouter à la liste noire, et vider la liste pour repartir de zéro.",
                        "En champ de bataille et en arène, une rencontre équivaut à un groupe par match, gloire non incluse (conservé 30 jours).",
                    }},
                "Outils de recherche de groupe (LFG) : les groupes avec un joueur de la liste noire reçoivent une barre rouge de chaque côté, et ceux avec un de vos amis des coins verts. Le tooltip de groupe de Blizzard indique qui, et le premier motif pour la liste noire. Un seul réglage l’active ou la coupe (Paramètres > Rencontres).",
                "Les lignes de la liste noire de guilde affichent la classe d’un joueur dès que vous l’avez vu en jeu. Une entrée de liste noire sans classe a un bouton Vérifier la classe : il consulte d’abord ce que WhoWho voit déjà, puis essaie Who.",
                "Une bannière vous prévient une fois par nouvelle version, et un clic ouvre ces nouveautés. Oui, vous êtes en train de les lire.",
            }},
        {kind="improved",
            en={
                "The Blacklist pages, alerts, Encounters and the group record now use the same sources for a blacklisted player's class, so a row no longer stays grey when WhoWho already knows it.",
                "Adding a player from the Guild Blacklist page also shares their class with your guild, if your Personal Blacklist entry has one read in game. A class found by Who is never shared.",
            },
            fr={
                "Les pages de liste noire, les alertes, les Rencontres et l’historique de groupe utilisent désormais les mêmes sources pour la classe d’un joueur de la liste noire : une ligne ne reste plus grise quand WhoWho la connaît déjà.",
                "Ajouter un joueur depuis la page Liste noire de guilde partage aussi sa classe avec votre guilde, si votre entrée de liste noire personnelle a une classe lue en jeu. Une classe trouvée par Who n’est jamais partagée.",
            }},
        {kind="fixed",
            en={
                "A name typed in the add dialog keeps its class after /reload, for Friends and Blacklist. It was lost since 1.0, sorry.",
                "A typed Blacklist add no longer gets its Who search blocked by the game, and a typed Friend you can see nearby is found at once, no Who needed.",
                "Saving a Friend or Blacklist entry that has no class now always tries to find it: after a move, an edit, a retyped name, or an add from the Guild Blacklist page to your Personal Blacklist.",
                "New name, same player: a Friend or blacklisted player WhoWho has already seen in game is still recognised after a rename, in tooltips, alerts and your encounter history.",
                "Hovering a Friend or blacklisted player's raid or party frame shows the WhoWho line without targeting them first.",
                "Cyrillic and Greek names no longer turn into little squares in headers and the Blacklist alert.",
                "When you join or leave a guild, or a guild sync arrives, nameplates, the group browser and the Guild page update at once instead of showing the old Guild Blacklist.",
                "\"Checking Who…\" no longer stays at the bottom of the window when the answer arrives while you look at another row or page.",
                "Deleting a row keeps your selection, and the window fits again after a resolution or UI scale change.",
                "The window scale you chose in Settings > General no longer drops for good when the screen is too small: WhoWho shrinks the window only as long as needed, then goes back to your setting.",
                "Hidden errors are now reported, with back-off, instead of silently breaking checks. That way you can complain about them in the comments.",
                "An error that keeps repeating no longer delays Blacklist alerts after a loading screen, and a failed window size check while loading no longer stops WhoWho from starting.",
                "The Blacklist alert, encounter details and Achievements page no longer cut text that is too long; the alert again shows every reason and its \"+N\".",
            },
            fr={
                "Un nom saisi dans la fenêtre d’ajout garde sa classe après /reload, pour les amis et la liste noire. Elle se perdait depuis la 1.0, désolé.",
                "Un ajout saisi à la liste noire ne voit plus sa recherche Who bloquée par le jeu, et un ami saisi que vous voyez à proximité est trouvé aussitôt, sans Who.",
                "La classe manquante d’un ami ou d’une entrée de liste noire est désormais toujours recherchée à l’enregistrement : après un déplacement, une modification, un nom ressaisi ou un ajout depuis la page Liste noire de guilde à votre liste noire personnelle.",
                "Nouveau nom, même joueur : un ami ou un joueur de la liste noire que WhoWho a déjà vu en jeu est toujours reconnu après un changement de nom, dans les tooltips, les alertes et l’historique des rencontres.",
                "Survoler le cadre de raid ou de groupe d’un ami ou d’un joueur de la liste noire affiche la ligne WhoWho sans devoir le cibler.",
                "Les noms en cyrillique ou en grec ne se transforment plus en petits carrés dans les en-têtes et l’alerte de liste noire.",
                "Quand vous rejoignez ou quittez une guilde, ou qu’une synchro de guilde arrive, les barres de nom, la recherche de groupe et la page Guilde se mettent à jour aussitôt au lieu d’afficher l’ancienne liste noire de guilde.",
                "« Vérification de Who… » ne reste plus en bas de la fenêtre quand la réponse arrive pendant que vous regardez une autre ligne ou une autre page.",
                "Supprimer une ligne garde votre sélection, et la fenêtre s’ajuste de nouveau après un changement de résolution ou d’échelle de l’interface.",
                "L’échelle de la fenêtre choisie dans Paramètres > Général ne baisse plus pour toujours quand l’écran est trop petit : WhoWho rétrécit la fenêtre seulement le temps nécessaire, puis revient à votre réglage.",
                "Les erreurs cachées sont maintenant signalées, avec temporisation, au lieu de casser les vérifications en silence. Comme ça, vous pourrez mieux vous plaindre en commentaire.",
                "Une erreur qui se répète ne retarde plus les alertes de liste noire après un écran de chargement, et un échec du contrôle de la taille de la fenêtre au chargement n’empêche plus WhoWho de démarrer.",
                "L’alerte de liste noire, le détail des rencontres et la page Succès ne coupent plus un texte trop long ; l’alerte affiche de nouveau tous les motifs et le « +N ».",
            }},
    }},
    {version="1.1.0",sections={
        {kind="improved",
            en={
                "Player tooltips show Blacklist entries with several reasons over two lines.",
                "The change log separates versions with a line.",
                "Personal Blacklist rows no longer repeat \"Chat muted\": the mute icon already shows it.",
            },
            fr={
                "Les tooltips des joueurs affichent sur deux lignes les entrées de liste noire à plusieurs motifs.",
                "Les nouveautés séparent les versions par un trait.",
                "Les lignes de la liste noire personnelle n’affichent plus « Messages masqués » : l’icône de masquage l’indique déjà.",
            }},
        {kind="fixed",
            en={
                "Opening WhoWho in combat no longer triggers a blocked action error.",
                "If WhoWho hits an error while loading, your alert, sound and color settings and the refresh cooldown are kept instead of reset.",
                "After an error, the target, hover and nameplate checks can be turned on and off again without a /reload.",
                "After an error, Delete buttons keep working without a /reload.",
                "After an error, Blacklist alerts keep working without a /reload.",
                "If one part of WhoWho fails, the error is reported once and the rest keeps working, including the Guild Blacklist, Who results and target checks.",
                "Once your settings and lists are loaded, a failing startup step no longer stops the minimap button, automatic checks, achievements or save reminder from starting.",
                "After an error, the Favorite star, chat mute and Test banner buttons keep working without a /reload.",
                "In dungeons and raids, WhoWho's right-click menu entries are no longer in a submenu, which could cause errors in later menus. They are now \"WhoWho: Add to Friends\" and \"WhoWho: Add to Blacklist\".",
                "An error that keeps happening is no longer raised several times a second, which could make the game offer to turn off every addon.",
            },
            fr={
                "Ouvrir WhoWho en combat ne provoque plus d’erreur d’action bloquée.",
                "Si WhoWho rencontre une erreur au chargement, vos réglages d’alerte, de son et de couleur ainsi que le délai d’actualisation sont conservés au lieu d’être réinitialisés.",
                "Après une erreur, les vérifications de cible, de survol et de barres de nom peuvent de nouveau être activées ou coupées sans /reload.",
                "Après une erreur, les boutons de suppression fonctionnent toujours sans /reload.",
                "Après une erreur, les alertes de liste noire continuent de fonctionner sans /reload.",
                "Si une partie de WhoWho échoue, l’erreur est signalée une fois et le reste continue de fonctionner, y compris la liste noire de guilde, les résultats Who et les vérifications de cible.",
                "Une fois vos réglages et vos listes chargés, une étape de démarrage qui échoue n’empêche plus le bouton de la minicarte, les vérifications automatiques, les succès ni le rappel de sauvegarde de démarrer.",
                "Après une erreur, l’étoile de favori, le masquage des messages et le bouton Tester la bannière fonctionnent toujours sans /reload.",
                "Dans les donjons et les raids, les entrées de WhoWho du menu du clic droit ne sont plus dans un sous-menu, ce qui pouvait causer des erreurs dans les menus suivants. Elles deviennent « WhoWho : ajouter aux amis » et « WhoWho : ajouter à la liste noire ».",
                "Une erreur qui se répète n’est plus signalée plusieurs fois par seconde, ce qui pouvait amener le jeu à proposer de désactiver tous les addons.",
            }},
        {kind="misc",
            en={
                "Code cleanup: WhoWho is now built from smaller, separate parts, so it is easier to fix and extend. Nothing should look different.",
            },
            fr={
                "Nettoyage du code : WhoWho est maintenant découpé en parties plus petites et séparées, plus faciles à corriger et à faire évoluer. Rien ne devrait changer à l’écran.",
            }},
    }},
    {version="1.0.0",sections={
        {kind="new",
            en={
                "Redesigned window: bronze frames and flat buttons. It finally looks like it belongs in Azeroth.",
                "Achievements! More than 30 of them, with a banner and a fanfare. Yes, there is one for befriending a Mage.",
                "Save reminder: WoW only saves your lists at logout or /reload, so WhoWho nudges you every 45 minutes while changes are unsaved.",
                "And this page. Opening it may have earned you something.",
            },
            fr={
                "Fenêtre repensée : cadres en bronze et boutons plats. Elle a enfin sa place en Azeroth.",
                "Des succès ! Plus de 30, avec bannière et fanfare. Oui, il y en a un pour se faire un ami mage.",
                "Rappel de sauvegarde : WoW ne sauvegarde vos listes qu’à la déconnexion ou avec /reload, alors WhoWho vous relance toutes les 45 minutes tant que des changements ne sont pas sauvegardés.",
                "Et cette page, l’ouvrir vous a peut-être rapporté quelque chose.",
            }},
        {kind="improved",
            en={
                "Encounters: the zone has its own column and times are relative (5 min ago). Now you know where that rogue keeps camping you.",
                "Friends and Blacklist: redesigned detail panes, page buttons for long lists, and filters that show their value.",
            },
            fr={
                "Rencontres : la zone a sa propre colonne et l’heure devient relative (il y a 5 min). Vous saurez où ce voleur n’arrête pas de vous camper.",
                "Amis et liste noire : volets de détails repensés, boutons de page pour les longues listes et filtres qui affichent leur valeur.",
            }},
        {kind="fixed",
            en={
                "The Friend or Blacklisted tooltip line shows on the first hover of a portrait.",
            },
            fr={
                "La ligne ami ou sur liste noire du tooltip s’affiche dès le premier survol d’un portrait.",
            }},
    }},
}

-- Lines of one section in the client language.
function M.lines(section)
    return P.clientLocale=="frFR" and section.fr or section.en
end
