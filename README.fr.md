[English](README.md) · **Français** · [Deutsch](README.de.md)

![Bannière WhoWho avec la mascotte de l’addon](.github/readme/banner.png)

Vous vous souvenez du tank qui a attiré toute la salle et sauvé le groupe quand même ? Et du voleur qui a passé la moitié de la soirée à camper votre cadavre ? Avec WhoWho, gardez une liste d’amis et une liste noire dans World of Warcraft: Forever. Vous pouvez prendre des notes, recevoir des alertes et retrouver vos rencontres.

## Installation

Installez WhoWho depuis [CurseForge](https://www.curseforge.com/wow/addons/whowho), ou téléchargez `WhoWho-*.zip` depuis les [versions publiées sur GitHub](https://github.com/bedhev-spec/whowho-addon-official/releases) pour l’installer à la main. Pour une installation manuelle, fermez le jeu, puis extrayez le dossier `WhoWho` dans `Interface/AddOns`. Fermez aussi le jeu pour les mises à jour : `/reload` ne charge pas les nouveaux fichiers. Lancez Forever et ouvrez WhoWho avec le bouton de la minicarte ou la commande `/wwpreview`. WhoWho est disponible en anglais, en français et en allemand et suit la langue de votre client de jeu ; avec toute autre langue, il s’affiche en anglais.

## Amis, listes noires et rencontres

Retrouvez les joueurs avec qui vous avez aimé jouer dans **Amis**. Vous pouvez les ajouter aux favoris, noter comment vous les avez rencontrés et voir quand vous les avez croisés pour la dernière fois.

Quand Battle.net est connecté, trois boutons en haut de la page **Amis** choisissent qui s’affiche. **WhoWho** montre vos amis enregistrés. **Battle.net** montre vos amis Battle.net qui sont dans Forever en ce moment, avec leur statut, leur zone et leur BattleTag. **Tous** montre les deux ensemble, de A à Z. Vous pouvez y inviter un ami Battle.net de votre faction. WhoWho ne fait que lire cette liste et ne change jamais vos amis Battle.net. Rien n’est enregistré, sauf si vous cliquez sur **Ajouter à WhoWho** sur la fiche d’un ami, puis sur **Enregistrer** dans le formulaire : le personnage est alors enregistré comme ami, jamais le BattleTag.

Quand vous ajoutez quelqu’un à votre **Liste noire personnelle**, choisissez un ou plusieurs motifs. La prochaine fois que WhoWho repère ce joueur, la bannière affiche son nom et les motifs. Les joueurs de la liste repérés pendant les 8 premières secondes de la bannière s’y ajoutent sous la forme `+N autres à proximité`. Faites glisser la bannière pour la déplacer, cliquez dessus pour ouvrir la fiche du joueur dans votre liste noire (avec `+N autres à proximité`, cela ouvre **Rencontres**), ou faites un clic droit pour la fermer. Vous pouvez aussi la retrouver plus tard dans **Rencontres**.

Quand un joueur de la liste noire vous invite dans un groupe ou vous chuchote, la même bannière s’affiche et vous indique s’il s’agit d’une invitation ou d’un chuchotement. Dans **Paramètres → Alertes**, **Avertir quand un joueur de la liste noire vous invite ou vous chuchote** est activé par défaut. **Refuser les invitations de groupe des joueurs de la liste noire** est désactivé par défaut ; activez-le et WhoWho refuse ces invitations à votre place.

Si la synthèse vocale du jeu est activée, WhoWho énonce aussi l’alerte : le nom du joueur, sa présence sur la liste noire et les motifs. La voix, la vitesse et le volume sont ceux que vous avez choisis dans le jeu. Désactivez **Jouer un son avec les alertes** pour couper à la fois le son et la voix.

Vous pouvez masquer les messages d’un joueur de votre **Liste noire personnelle** ; figurer seulement sur la liste noire de guilde ne suffit pas. Personne n’est masqué tant que vous ne le demandez pas : cliquez sur le bouton **Masquer** sur la ligne du joueur, ou activez **Masquer par défaut les messages de la liste noire personnelle** dans **Paramètres → Général → Masquage des messages**. WhoWho masque alors dans votre chat ses nouveaux chuchotements et ce qu’il dit ou crie. Pour en masquer davantage, activez **Inclure Groupe et Raid**, **Inclure Général et Commerce** (Commerce en ville et local) ou **Inclure le canal Guilde**. Cela ne change que ce que vous voyez et n’utilise pas la liste des joueurs ignorés du jeu. Le masquage prend fin quand vous cliquez de nouveau sur le bouton, supprimez l’entrée ou déplacez le joueur vers vos amis. Un choix fait sur une ligne est prioritaire sur le réglage par défaut.

Pour copier votre liste noire personnelle sur un autre compte ou la partager avec un ami, ouvrez **Paramètres → Import/Export**. **Générer** la transforme en un texte à copier : le nom et les motifs de chaque joueur, sa classe si WhoWho la connaît, ainsi que vos notes si **Inclure mes notes** est coché. Toute personne qui a ce texte peut le lire.

Pour importer une liste, collez son texte et cliquez sur **Importer**. WhoWho indique combien de joueurs seront ajoutés ou mis à jour avant que vous confirmiez. Un joueur déjà sur votre liste reçoit les motifs manquants, et la classe, sauf si WhoWho la connaît déjà par le jeu ou par **Who**. WhoWho n’utilise une classe importée que tant qu’il ne la connaît pas par le jeu ou par votre guilde, et ne la partage jamais avec votre guilde. Vos propres notes ne changent jamais et vos amis sont ignorés. La liste doit venir de la même région. Cochez **Importer les notes** pour récupérer aussi les notes : elles apparaissent sous **Importé**. WhoWho ne vérifie pas leur contenu. Pour les retirer, modifiez l’entrée, cochez **Supprimer les notes importées** et enregistrez. Les lignes ajoutées ou modifiées restent surlignées jusqu’à ce que vous les survoliez.

La **Liste noire de guilde** permet de partager les entrées de votre choix avec les membres de votre guilde qui utilisent WhoWho.

Tout membre de la guilde disposant d’une version à jour de WhoWho peut supprimer une entrée de la liste noire de guilde, et la suppression vaut pour toute la guilde. WhoWho demande toujours une confirmation. Les autres membres sont mis à jour quand ils se synchronisent avec un membre qui a la suppression, mais les anciennes versions de WhoWho conservent l’entrée. Seul un nouvel ajout depuis la page **Guilde** la rétablit ; partager une entrée de votre liste noire personnelle ne le fait pas.

Quand votre personnage quitte une guilde, WhoWho efface la liste noire de guilde enregistrée pour celle-ci, y compris l’historique des suppressions, sauf si un autre de vos personnages la conserve. Rejoindre une autre guilde en jeu l’efface aussitôt. Sinon, cela prend environ cinq minutes, ou se produit la prochaine fois que vous jouez ce personnage. Un écran de chargement ou une déconnexion relance l’attente : il faut donc rester aussi longtemps. Un personnage qui a changé de guilde sans que WhoWho le voie conserve aussi la liste de sa nouvelle guilde pendant cette attente, dès que WhoWho l’y a repéré alors que cette liste était enregistrée. Seules les guildes où ce personnage a été vu avec cette version sont concernées. Un autre de vos personnages ne conserve la liste que si vous l’avez joué dans cette guilde avec cette version, assez longtemps pour que WhoWho le repère alors que la liste de la guilde était enregistrée. Un personnage que vous n’avez pas joué depuis la mise à jour, comme un personnage banque, ne compte pas. Les membres de la guilde ne sont pas affectés. Les rencontres avec des joueurs de la liste noire de guilde sont conservées comme les autres (30 jours), même après votre départ de la guilde ou la suppression de l’entrée ; le départ n’efface que la liste.

WhoWho enregistre au plus 64 listes de guilde. Chaque liste contient au plus 512 noms. Quand une nouvelle guilde a besoin de place, il efface une liste qu’aucun de vos personnages repérés ne conserve, y compris l’historique des suppressions, en commençant par celle qui a le moins d’entrées. Si toutes les listes sont conservées, WhoWho ne peut pas enregistrer de liste pour la nouvelle guilde. Au-delà de 32 listes enregistrées, les anciennes versions de WhoWho ne peuvent plus charger la liste noire de guilde.

La page **Guilde** a une deuxième vue à côté de **Liste noire** : **Classement**. Elle range les membres de la guilde dans quatre classements : **Sympas** (le plus d’amis enregistrés dans WhoWho), **Sévères** (le plus de joueurs sur une liste noire personnelle), **Vigies** (le plus d’ajouts à la liste noire de guilde) et **Collectionneurs** (le plus de succès WhoWho). Seul l’ordre est affiché, jamais les totaux. Chaque ligne montre le médaillon de classe et le nom du personnage, avec une coupe d’or, d’argent ou de bronze pour les trois premières places.

La liste réunit votre personnage et les membres de la guilde qui ont WhoWho 1.3.0 ou plus récent, si WhoWho a reçu de leurs nouvelles dans les 30 derniers jours. Chaque compte a une seule ligne, au nom du personnage connecté en dernier. Un joueur qui n’a rien à compter dans un classement n’y figure pas. **Vigies** compte à partir de la version 1.3.0 : les ajouts plus anciens ne comptent pas.

Dans la recherche de groupe, un groupe avec un joueur de votre liste noire personnelle ou de guilde, chef ou membre, reçoit une barre rouge de chaque côté. Un groupe avec un de vos amis reçoit des coins verts, et un groupe avec les deux reçoit les deux marques. Survolez un groupe : le tooltip de Blizzard nomme en rouge les joueurs de la liste noire avec leur premier motif, et en vert vos amis.

Dans l’onglet Envoyer du courrier, le champ Destinataire propose d’abord vos amis, en bleu canard, quand leur nom commence par ce que vous tapez. Désactivez-le avec **Suggérer les amis comme destinataires du courrier** dans **Général**.

### Ajout rapide

Faites un clic droit sur le nom d’un personnage dans un message de discussion pris en charge, ou sur son cadre de cible, de focalisation, de groupe ou de raid. Choisissez **WhoWho : ajouter aux amis** ou **WhoWho : ajouter à la liste noire**. Le menu apparaît quand Forever fournit assez d’informations pour identifier le personnage.

Vous pouvez aussi cibler un joueur et cliquer sur **Ajouter** dans la liste noire personnelle pour remplir son nom. Pour saisir un nom à la main, cliquez sur **Ajouter un ami** dans Amis ou sur **Ajouter** dans **Liste noire personnelle** ou **Guilde**. Saisissez le nom tel qu’il s’affiche, avec les deux parties si elles sont visibles.

## Personnalisation

Dans **Paramètres → Général**, **Thème** permet de choisir entre l’apparence de WhoWho et **Forever**, qui reprend les textures du jeu. Cliquez sur **Recharger** pour l’appliquer. Avec le thème WhoWho, vous pouvez aussi y choisir Par défaut, Ardoise cyan, Bleu portuaire, Vert mousse, Beige, Graphite ou Terre d’ombre. Dans **Alertes**, vous pouvez régler l’opacité de la bannière et le volume du son. Cliquez sur **Tester la bannière**, puis faites glisser l’aperçu à l’endroit où vous souhaitez afficher les alertes. Une bannière d’alerte réelle peut aussi être déplacée. Désactivez **Afficher ami et liste noire dans les tooltips** dans **Alertes** pour laisser les tooltips des joueurs inchangés, ou **Surligner les amis et les joueurs de la liste noire dans la recherche de groupe** dans **Rencontres** pour laisser la recherche de groupe inchangée. Pour sortir du classement de guilde, désactivez **Partager ma place dans le classement de guilde** dans **Général**. **Paramètres → Nouveautés** liste les changements de chaque version. WhoWho a aussi sa page dans **Options → AddOns** du jeu, avec un bouton qui ouvre ses paramètres. Pour masquer le bouton de la minicarte, désactivez **Afficher le bouton de la minicarte** dans **Général** : la commande `/wwpreview` et cette page AddOns ouvrent toujours WhoWho.

![Page Amis avec le thème WhoWho et avec le thème Forever, côte à côte](.github/readme/themes.png)

## Succès

Obtenez des succès en utilisant WhoWho, par exemple en vous faisant un ami de chaque classe ou en recroisant le même joueur de votre liste noire. Ils sont regroupés en WhoWho, Classes, Amis et Liste noire. Une bannière annonce les nouveaux succès ; cliquez dessus pour ouvrir **Succès**, ou faites un clic droit pour la fermer. Pour couper le son, désactivez **Jouer un son avec les succès** dans **Paramètres → Alertes**.

## Captures d’écran

Les captures montrent l’interface en anglais, avec des noms d’exemple.

![Liste d’amis avec les favoris, les rôles, le statut et les détails d’un ami](.github/readme/friends.png)

### Listes noires personnelle et de guilde

![Liste noire personnelle avec les détails de l’entrée sélectionnée](.github/readme/personal-blacklist.png)

![Fenêtre d’ajout à la liste noire avec les motifs, la note facultative et le partage en guilde](.github/readme/add-blacklist-entry.png)

![Page Guilde avec la liste noire partagée, ses motifs et une note partagée](.github/readme/guild-blacklist.png)

![Deux bannières d’alerte de la liste noire, avec le nom du joueur, les motifs et le nombre d’autres joueurs à proximité](.github/readme/blacklist-alert.png)

![Classement de guilde : les membres dans l’ordre, leur médaillon de classe et une coupe pour les trois premières places](.github/readme/guild-leaderboard.png)

### Rencontres

![Historique des rencontres avec les heures, les zones, les compteurs et les factions, et les trois dernières rencontres d’un joueur](.github/readme/encounters.png)

Passez sur **Groupe JcE** pour voir les joueurs avec qui vous groupez. Par défaut, WhoWho enregistre un joueur après 10 minutes dans votre groupe, ce qui évite de garder une trace d’un changement de couche ou d’un groupe formé pour un seul monstre. Dans **Paramètres → Rencontres → Groupes**, **Enregistrer un joueur après** permet de choisir 5, 10 ou 15 minutes. Passez sur **Groupe JcJ** pour voir votre équipe en champ de bataille et en arène : un groupe par partie, enregistré après la même durée et conservé 30 jours dans sa propre liste. Les groupes JcE sont aussi conservés 30 jours, mais WhoWho garde plus longtemps ce qu’il y a noté sur vos amis. **Vider la liste** supprime, après confirmation, tous les groupes de la liste affichée, JcE ou JcJ ; ce que WhoWho a noté sur vos amis reste.

![Vue Groupe JcE avec un groupe, ses joueurs enregistrés signalés et les boutons d’ajout](.github/readme/pve-group.png)

![Vue Groupe JcJ avec deux champs de bataille et l’équipe de l’un d’eux](.github/readme/pvp-group.png)

### Recherche de groupe

![Recherche de groupe avec des barres rouges et des coins verts sur les groupes, et un tooltip qui nomme les joueurs de la liste noire et l’ami](.github/readme/group-browser.png)

### Succès

![Page Succès avec les succès obtenus et à obtenir, par groupe](.github/readme/achievements.png)

### Paramètres

![Réglages des mentions dans les tooltips, de l’opacité de la bannière et des sons, avec un aperçu des bannières d’alerte](.github/readme/settings.png)

## Questions fréquentes

### Quand WhoWho peut-il repérer un joueur ?

WhoWho peut repérer les joueurs que vous ciblez ou survolez avec la souris. Il vérifie aussi automatiquement si des joueurs sur liste noire figurent dans votre groupe ou votre raid quand sa composition change. Par défaut, il lit aussi les barres de nom que Forever rend accessibles ; pour arrêter, désactivez **Utiliser les barres de nom visibles des joueurs** dans **Paramètres → Général → Rencontres dans le monde**.

Pour chaque bannière, WhoWho consulte d’abord votre **liste noire personnelle**. S’il n’y trouve pas le joueur, il consulte la **liste noire** de votre guilde actuelle. Un joueur trouvé dans l’une ou l’autre liste est enregistré dans **Rencontres**. Un joueur présent sur les deux listes garde une seule ligne, avec vos motifs personnels.

Pour un ami déjà ajouté, **Vérifier l’état** peut aussi le retrouver dans votre groupe ou raid actuel.

La **liste noire de guilde** affiche la classe d’un joueur dès que vous l’avez vu vous-même, en le ciblant, en le survolant, en groupe ou par sa barre de nom. Les lignes, les alertes et les rencontres de la liste noire de guilde affichent une seule classe, choisie dans cet ordre : votre entrée enregistrée, vos propres lectures, la classe partagée par la guilde, **Who**, puis la classe venue d’une liste importée. Dans votre liste noire personnelle, le même ordre s’applique, sauf qu’une réponse **Who** obtenue par vous passe avant la classe partagée par la guilde, sur ses lignes, ses alertes, ses rencontres et les listes de groupe. Les lignes de la liste d’**Amis** affichent ce que vous avez appris vous-même sur l’ami ; dans **Tous**, Battle.net complète une classe ou un niveau que vous ne connaissez pas. WhoWho conserve les classes qu’il a lues pour 1 024 joueurs au plus, en supprimant les plus anciennes d’abord, sans limite de durée ; elles restent après votre départ d’une guilde. Au chargement, WhoWho reprend aussi les classes enregistrées avec vos rencontres de la liste noire de guilde pour les joueurs qui n’en ont pas, dans la limite autorisée. Pour une entrée de liste noire personnelle ou de guilde sans classe, **Vérifier la classe** utilise ce que WhoWho peut déjà lire sur le joueur, puis essaie **Who**.

Une entrée de guilde ne porte une classe que si votre entrée de liste noire personnelle pour ce joueur en a une que WhoWho a confirmée d’après le joueur lui-même. Cela vaut aussi bien si vous partagez depuis la liste noire personnelle que si vous ajoutez depuis la page **Guilde**, avec **Ajouter aussi à la liste noire personnelle** coché ou non. Une classe trouvée par **Who** n’est jamais envoyée. Si l’entrée de guilde a déjà une autre classe, la vôtre ne la remplace que si vous l’avez enregistrée ou modifiée après la dernière définition ou le dernier partage de la classe de guilde. Quand vous ajoutez depuis la page **Guilde**, seule la classe vient de votre entrée personnelle, jamais sa note ni ses motifs, et cocher la case ne change jamais la note ni les motifs d’une entrée personnelle existante ; elle complète seulement une classe qui lui manque, lue sur le joueur.

Un ami s’affiche **Aperçu en ligne** quand WhoWho a la preuve qu’il était en ligne : vous l’avez vu comme cible, survol ou barre de nom connectés, vous avez ouvert son menu de joueur alors qu’il était connecté, ou il vous a envoyé un message de discussion ; ou un résultat de groupe, de guilde, d’Alliés récents, d’**Actualiser** ou de **Who** l’indiquait en ligne. WhoWho garde la dernière fois où il l’a vu en ligne et réaffiche cette date après un rechargement. Un résultat Hors ligne n’est pas conservé après un rechargement. Un résultat Who n’est conservé que pour les amis que WhoWho a déjà identifiés, par exemple en les voyant dans le monde, le groupe, la guilde, Alliés récents ou la discussion. Dans **Battle.net** et **Tous**, un ami Battle.net qui est dans Forever en ce moment affiche à la place son statut en direct : **En ligne**, **Absent** ou **Occupé**.

### WhoWho peut-il trouver des joueurs de la faction adverse ?

Vous pouvez ajouter des joueurs des deux factions. WhoWho peut repérer un joueur adverse à proximité si Forever lui donne accès aux informations du personnage. La recherche **Who** se limite à votre faction. L’absence de résultat pour un joueur de la faction adverse ne permet donc pas de savoir s’il est en ligne.

### Combien de temps durent les alertes et quand peuvent-elles se répéter ?

La bannière reste visible pendant 8 secondes avant de s’estomper, et chaque nom ajouté relance ce délai. Après une alerte, WhoWho attend au moins 30 secondes avant de vous alerter à nouveau pour le même joueur. Quand vous ajoutez un joueur à votre liste noire personnelle, ou à la liste noire de guilde de votre propre initiative, le délai est de 1 min 30 pour ce joueur. Si le joueur est encore en vue à la fin du délai, WhoWho vous alerte à ce moment-là ; sinon, il vous alerte quand il le repère à nouveau lors d’une nouvelle rencontre. Une exception : si un joueur de votre liste noire rejoint votre groupe ou votre raid pendant un délai, WhoWho vous alerte quand même, au maximum une fois toutes les 30 secondes par joueur.

### Que signifie Total dans Rencontres ?

Total est le nombre de rencontres distinctes avec un joueur. Un joueur qui reste à proximité compte une seule fois, et un retour dans les 10 minutes suivant le début de cette rencontre s’ajoute à la même rencontre au lieu d’en créer une nouvelle. WhoWho conserve les rencontres 30 jours, au plus 500 par région, et supprime les plus anciennes d’abord.

### Que se passe-t-il quand un joueur de la liste noire m’invite ou me chuchote ?

La bannière indique s’il s’agit d’une invitation ou d’un chuchotement, et le son d’alerte se déclenche. Si vous avez déjà masqué les messages de ce joueur, ses chuchotements ne déclenchent pas d’alerte. Pour un même joueur, vous recevez au plus une alerte de chuchotement toutes les 30 secondes. Comme les autres alertes, la bannière ne s’affiche pas dans les donjons et les raids instanciés, mais WhoWho y refuse quand même les invitations de groupe si vous avez activé cette option. À chaque refus, un message s’affiche dans le chat. Si WhoWho ne parvient pas à refuser, la fenêtre d’invitation reste ouverte pour que vous puissiez répondre. Si l’un de vos amis figure sur la liste noire de guilde, WhoWho vous prévient, mais ne refuse jamais son invitation. Les joueurs de la liste noire de guilde sont reconnus par leur nom.

### Les alertes fonctionnent-elles en donjon ou en raid ?

Les alertes de liste noire sont désactivées dans les donjons et les raids instanciés, y compris la bannière, le son et la voix. Vous pouvez toujours tester la bannière dans les paramètres.

### Pourquoi WhoWho me demande-t-il de recharger ?

WoW n’enregistre les données des addons qu’à la déconnexion ou avec `/reload`. Après une modification de vos listes, WhoWho affiche un rappel toutes les 45 minutes tant que les changements ne sont pas enregistrés. Cliquez dessus pour recharger, faites un clic droit dessus ou fermez-le pour l’écarter ; il disparaît de lui-même après 15 secondes. Il attend la fin d’un combat, d’un écran de chargement ou d’une autre bannière WhoWho. Désactivez-le avec **Rappel de sauvegarde** dans **Paramètres → Général** ; WoW enregistre quand même vos listes quand vous quittez le jeu.

### Est-ce que je retrouve mes listes sur mes autres personnages ?

Oui. Vos amis et les entrées de votre liste noire personnelle sont partagés entre les personnages du même compte et de la même région.

### Ma guilde peut-elle voir ma note personnelle ?

Si vous partagez une entrée de votre liste noire personnelle avec votre guilde, la note est partagée avec elle. Vous pouvez laisser la note vide quand vous ajoutez une entrée directement à la liste noire de guilde.

### Que partage le classement de guilde ?

Une fenêtre vous présente d’abord le classement, et rien n’est envoyé avant que vous ayez répondu. **Désactiver** coupe le partage. Avec **Garder**, WhoWho envoie de lui-même, sur le canal addon caché de votre guilde : le nom et la classe de votre personnage, un identifiant aléatoire et quatre totaux (amis, joueurs de la liste noire personnelle, ajouts à la liste noire de guilde et succès). Il n’envoie ni les noms de vos listes, ni vos notes, ni vos motifs, ni le détail de vos succès. WhoWho n’affiche que l’ordre, mais les totaux sont dans le message : un membre curieux de la guilde pourrait les lire.

Pour arrêter, désactivez **Partager ma place dans le classement de guilde** dans **Paramètres → Général**. Votre ligne disparaît alors chez les membres de la guilde connectés. Chez les autres, elle disparaît quand vous vous connectez pendant qu’ils sont en ligne, ou au plus tard après 30 jours. Vous pouvez toujours consulter le classement. L’ouvrir envoie une demande aux membres de la guilde, avec votre nom, votre classe et l’identifiant aléatoire, mais sans aucun total.

## Retours

Pour signaler un bug ou proposer une amélioration, ouvrez un ticket dans les [issues GitHub](https://github.com/bedhev-spec/whowho-addon-official/issues).

## Mentions légales

WhoWho est un projet de fan non officiel. Il n’est ni affilié à Blizzard Entertainment, ni approuvé par Blizzard Entertainment. World of Warcraft et Warcraft sont des marques de Blizzard Entertainment, Inc.
