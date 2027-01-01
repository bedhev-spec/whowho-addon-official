[English](README.md) · [Français](README.fr.md) · **Deutsch**

![WhoWho-Banner mit dem Maskottchen des Addons](.github/readme/banner.png)

Erinnerst du dich an den Tank, der den ganzen Raum gepullt und den Run trotzdem gerettet hat? Und an den Schurken, der den halben Abend deine Leiche gecampt hat? WhoWho führt eine eigene Freundesliste und eine Blacklist für World of Warcraft: Forever, mit Notizen, Alarmen in Echtzeit und einem Verlauf deiner Treffen.

## Installation

Installiere WhoWho über [CurseForge](https://www.curseforge.com/wow/addons/whowho), oder lade `WhoWho-*.zip` von [GitHub Releases](../../releases) herunter, um es von Hand zu installieren. Für die Installation von Hand schließt du das Spiel und entpackst dann den Ordner `WhoWho` nach `Interface/AddOns`. Schließe das Spiel auch für Updates: Ein `/reload` lädt keine neuen Dateien. Starte Forever und öffne WhoWho über den Minimap-Button oder mit `/wwpreview`. WhoWho gibt es auf Englisch, Französisch und Deutsch, passend zur Sprache deines Spielclients; bei jeder anderen Sprache erscheint es auf Englisch.

## Freunde, Blacklists und Treffen

Gib guter Gesellschaft unter **Freunde** einen Stern. Speichere eine Notiz darüber, wie ihr euch kennengelernt habt, und sieh nach, wann du sie zuletzt gesehen hast.

Wenn Battle.net verbunden ist, wählst du mit drei Buttons oben auf der Seite **Freunde**, wen du siehst. **WhoWho** zeigt deine gespeicherten Freunde. **Battle.net** zeigt deine Battle.net-Freunde, die gerade in Forever sind, mit Status, Zone und BattleTag. **Alle** zeigt beide zusammen, von A bis Z. Battle.net-Freunde deiner eigenen Fraktion kannst du von dort aus einladen. WhoWho liest diese Liste nur und ändert deine Battle.net-Freunde nie. Nichts wird gespeichert, außer du klickst auf der Karte eines Freundes auf **Zu WhoWho** und dann im Formular auf **Speichern**: Das speichert den Charakter als Freund, nie den BattleTag.

Wenn sich jemand einen Platz auf deiner **eigenen Blacklist** verdient, wähle einen oder mehrere Gründe. Sobald WhoWho diesen Spieler wieder entdeckt, zeigt das Banner Namen und Gründe. Namen von deiner Liste, die in den ersten 8 Sekunden des Banners entdeckt werden, kommen als Zähler `+N weitere in der Nähe` dazu. Ziehe das Banner, um es zu verschieben, klicke darauf, um den Blacklist-Eintrag des Spielers zu öffnen (mit `+N weitere in der Nähe` öffnet sich stattdessen **Treffen**), oder schließe es mit einem Rechtsklick. Später findest du alles unter **Treffen**.

Wenn dich ein Spieler von der Blacklist in eine Gruppe einlädt oder anflüstert, erscheint dasselbe Banner und nennt, was er getan hat. Unter **Optionen → Alarme** ist **Warnen, wenn ein Spieler von der Blacklist einlädt oder flüstert** standardmäßig an. **Gruppeneinladungen von Spielern der Blacklist ablehnen** ist standardmäßig aus; schalte es ein, und WhoWho lehnt diese Einladungen für dich ab.

Wenn die Sprachausgabe des Spiels (Text-zu-Sprache) an ist, liest WhoWho den Alarm auch vor: den Namen des Spielers, dass er auf der Blacklist steht, und die Gründe. Stimme, Tempo und Lautstärke sind die, die du im Spiel gewählt hast. Schalte **Ton bei Alarmen abspielen** aus, um Ton und Stimme zusammen abzuschalten.

Du kannst den Chat eines Spielers auf deiner **eigenen Blacklist** stummschalten; nur auf der Gilden-Blacklist zu stehen reicht nicht. Niemand wird stummgeschaltet, bevor du es willst: Klicke auf den Button **Stumm** in der Zeile des Spielers, oder schalte **Chat der eigenen Blacklist standardmäßig stummschalten** unter **Optionen → Allgemein → Chat stummschalten** ein. WhoWho blendet dann neue Nachrichten, die der Spieler flüstert, sagt oder schreit, in deinem Chat aus. Um mehr auszublenden, schalte **Gruppe und Schlachtzug einschließen**, **Allgemein und Handel einschließen** (Handel der Städte und lokaler Handel) oder **Gildenchat einschließen** ein. Das ändert nur, was du siehst, und nutzt nicht die Ignorierliste des Spiels. Die Stummschaltung endet, wenn du erneut auf den Button klickst, den Eintrag löschst oder den Spieler zu deinen Freunden verschiebst. Eine Wahl in einer Zeile hat Vorrang vor der Standardeinstellung.

Um deine eigene Blacklist auf einen anderen Account zu kopieren oder mit einem Freund zu teilen, öffne **Optionen → Import/Export**. **Erstellen** macht daraus einen Text zum Kopieren: Name, Gründe und Klasse jedes Spielers, sofern WhoWho die Klasse kennt, dazu deine Notizen, wenn **Mit meinen Notizen** angehakt ist. Wer den Text hat, kann ihn lesen.

Um eine Liste zu importieren, füge ihren Text ein und klicke auf **Importieren**. WhoWho zeigt dir vor der Bestätigung, wie viele Spieler hinzugefügt oder aktualisiert werden. Ein Spieler, der schon auf deiner Liste steht, bekommt die fehlenden Gründe und die Klasse, außer WhoWho kennt sie bereits aus dem Spiel oder von der **Wer-Suche**. Eine importierte Klasse nutzt WhoWho nur, bis es die Klasse aus dem Spiel oder von deiner Gilde kennt, und teilt sie nie mit deiner Gilde. Deine eigenen Notizen ändern sich nie, und deine Freunde werden übersprungen. Die Liste muss aus derselben Region stammen. Hake **Notizen importieren** an, um auch die Notizen zu übernehmen: Sie erscheinen unter **Importiert**. WhoWho prüft nicht, was darin steht. Um sie zu entfernen, ändere den Eintrag, hake **Importierte Notizen löschen** an und speichere. Hinzugefügte und geänderte Zeilen bleiben hervorgehoben, bis du mit der Maus darüberfährst.

Mit der **Gilden-Blacklist** teilst du ausgewählte Einträge mit Gildenmitgliedern, die WhoWho nutzen.

Jedes Gildenmitglied mit einem aktuellen WhoWho kann einen Eintrag der Gilden-Blacklist löschen, und die Löschung gilt für die ganze Gilde. WhoWho fragt dabei immer nach. Andere Gildenmitglieder übernehmen die Löschung, wenn sie sich mit einem Mitglied abgleichen, das die Löschung schon hat; ältere Versionen von WhoWho behalten den Eintrag. Nur wer den Spieler auf der Seite **Gilde** erneut hinzufügt, bringt ihn zurück; das Teilen eines Eintrags der eigenen Blacklist genügt nicht.

Wenn dein Charakter eine Gilde verlässt, löscht WhoWho die für sie gespeicherte Gilden-Blacklist samt Löschverlauf, außer ein anderer deiner Charaktere behält sie. Trittst du eingeloggt einer anderen Gilde bei, wird sie sofort gelöscht. Sonst dauert es etwa fünf Minuten, oder es passiert, wenn du diesen Charakter das nächste Mal spielst. Ein Ladebildschirm oder das Ausloggen startet die Wartezeit neu, du musst also so lange eingeloggt bleiben. Ein Charakter, der die Gilde gewechselt hat, während WhoWho nicht aktiv war, behält während dieser Wartezeit auch die Liste seiner neuen Gilde, sobald WhoWho ihn dort gesehen hat, während diese Liste gespeichert war. Das betrifft nur Gilden, in denen der Charakter mit dieser Version gesehen wurde. Ein anderer deiner Charaktere behält die Liste nur, wenn du ihn mit dieser Version in dieser Gilde gespielt hast, und zwar so lange, dass WhoWho ihn dort bemerkt hat, während die Liste der Gilde gespeichert war. Ein Charakter, den du seit dem Update nicht gespielt hast, etwa ein Bank-Twink, zählt nicht. Andere Gildenmitglieder sind nicht betroffen. Treffen mit Spielern der Gilden-Blacklist bleiben wie alle anderen Treffen erhalten (30 Tage), auch wenn du die Gilde verlässt oder der Eintrag entfernt wird; beim Verlassen wird nur die Liste gelöscht.

WhoWho speichert höchstens 64 Gildenlisten. Jede Liste fasst höchstens 512 Namen. Braucht eine neue Gilde Platz, löscht es eine Liste samt Löschverlauf, die keiner deiner erfassten Charaktere behält, zuerst die mit den wenigsten Einträgen. Wenn alle Listen behalten werden, kann WhoWho für die neue Gilde keine Liste speichern. Sobald mehr als 32 Listen gespeichert sind, können ältere Versionen von WhoWho die Gilden-Blacklist nicht laden.

Die Seite **Gilde** hat neben **Blacklist** eine zweite Ansicht: **Rangliste**. Sie ordnet Gildenmitglieder in vier Ranglisten: **Gesellige** (die meisten Freunde in WhoWho), **Strenge** (die meisten Spieler auf einer eigenen Blacklist), **Wächter** (die meisten neuen Einträge auf der Gilden-Blacklist) und **Sammler** (die meisten WhoWho-Erfolge). Du siehst nur die Reihenfolge, nie die Zahlen. Jede Zeile zeigt das Klassenmedaillon und den Namen des Charakters, für die ersten drei Plätze mit einem Pokal in Gold, Silber oder Bronze.

Die Liste zeigt dich und die Gildenmitglieder mit WhoWho 1.3.0 oder neuer, von denen WhoWho in den letzten 30 Tagen etwas empfangen hat. Jeder Account hat eine Zeile, unter dem Charakter, der zuletzt eingeloggt war. Wer in einer Rangliste nichts zu zählen hat, steht nicht darin. **Wächter** zählt ab Version 1.3.0: Frühere Einträge zählen nicht.

In der Gruppensuche bekommt ein Eintrag mit einem Spieler von deiner eigenen oder der Gilden-Blacklist, ob Anführer oder Mitglied, auf jeder Seite einen roten Balken. Ein Eintrag mit einem deiner Freunde bekommt grüne Eckklammern, und einer mit beiden bekommt beide Markierungen. Fahre mit der Maus über einen Eintrag: Der Tooltip von Blizzard nennt die Spieler der Blacklist in Rot mit ihrem ersten Grund und deine Freunde in Grün.

Beim Verschicken von Post schlägt das Empfängerfeld zuerst deine Freunde vor, in Blaugrün, wenn ihr Name mit deiner Eingabe beginnt. Ausschalten kannst du das mit **Freunde als Briefempfänger vorschlagen** unter **Allgemein**.

### Schnell hinzufügen

Klicke in unterstützten Chatnachrichten mit rechts auf den Namen eines Charakters, oder mit rechts auf sein Ziel-, Fokus-, Gruppen- oder Schlachtzugsfenster. Wähle **WhoWho: Zu Freunden hinzufügen** oder **WhoWho: Auf die Blacklist setzen**. Das Menü erscheint, wenn Forever WhoWho genug Informationen gibt, um den Charakter zu erkennen.

Du kannst auch einen Spieler anvisieren und unter **Eigene Blacklist** auf **Hinzufügen** klicken, um seinen Namen einzusetzen. Um einen Namen selbst einzugeben, nutze **Neuer Freund** unter Freunde oder **Hinzufügen** unter **Eigene Blacklist** oder **Gilde**. Gib den Namen so ein, wie er angezeigt wird, mit beiden Teilen, wenn beide zu sehen sind.

## Mach es zu deinem

Unter **Optionen → Allgemein** wechselt **Design** zwischen dem eigenen Aussehen von WhoWho und **Forever**, einem Aussehen aus den Texturen des Spiels. Klicke auf **Neu laden**, um es anzuwenden. Mit dem WhoWho-Design wählst du dort auch zwischen Standard, Cyan-Schiefer, Hafenblau, Moosgrün, Beige, Graphit und Umbra. Unter **Alarme** stellst du die Deckkraft des Banners und die Lautstärke ein. Klicke auf **Banner testen** und ziehe die Vorschau dorthin, wo Alarme erscheinen sollen. Auch das Banner eines echten Alarms lässt sich ziehen. Schalte **Freund und Blacklist in Tooltips anzeigen** unter **Alarme** aus, damit Spieler-Tooltips unverändert bleiben, oder **Freunde und Spieler der Blacklist in der Gruppensuche hervorheben** unter **Treffen**, damit die Gruppensuche unverändert bleibt. Um die Gilden-Rangliste zu verlassen, schalte **Eigenen Platz in der Gilden-Rangliste teilen** unter **Allgemein** aus. **Optionen → Neuerungen** zeigt, was sich mit jeder Version geändert hat. WhoWho hat auch eine Seite in den **Optionen → AddOns** des Spiels, mit einem Button, der seine Optionen öffnet. Um den Minimap-Button auszublenden, schalte **Minimap-Button anzeigen** unter **Allgemein** aus: Der Befehl `/wwpreview` und die AddOns-Seite öffnen WhoWho weiterhin.

![Seite „Freunde“ im WhoWho-Design und im Forever-Design, nebeneinander](.github/readme/themes.png)

## Erfolge

Beim Benutzen von WhoWho erringst du Erfolge, zum Beispiel, wenn du einen Freund jeder Klasse hast oder denselben Spieler von der Blacklist wiedertriffst. Sie sind in WhoWho, Klassen, Freunde und Blacklist gruppiert. Ein Banner meldet neue Erfolge; klicke darauf, um **Erfolge** zu öffnen, oder schließe es mit einem Rechtsklick. Um seinen Ton abzustellen, schalte **Ton bei Erfolgen abspielen** unter **Optionen → Alarme** aus.

## Screenshots

Die Screenshots zeigen die englische Oberfläche mit Beispielnamen.

![Freundesliste mit Favoriten, Rollen, Status und den Details eines ausgewählten Freundes](.github/readme/friends.png)

### Eigene Blacklist und Gilden-Blacklist

![Eigene Blacklist mit einem ausgewählten Eintrag und seinen Details](.github/readme/personal-blacklist.png)

![Fenster zum Hinzufügen eines Blacklist-Eintrags mit Gründen, optionaler Notiz und Teilen mit der Gilde](.github/readme/add-blacklist-entry.png)

![Seite „Gilde“ mit der geteilten Blacklist, ihren Gründen und einer geteilten Notiz](.github/readme/guild-blacklist.png)

![Zwei Alarmbanner der Blacklist mit dem Namen des Spielers, den Gründen und der Zahl weiterer Spieler in der Nähe](.github/readme/blacklist-alert.png)

![Gilden-Rangliste: Gildenmitglieder in ihrer Reihenfolge, mit Klassenmedaillon und Pokalen für die ersten drei Plätze](.github/readme/guild-leaderboard.png)

### Treffen

![Verlauf der Treffen mit letzter Sichtung, Zonen, Anzahl und Fraktionen sowie den letzten drei Treffen mit einem Spieler](.github/readme/encounters.png)

Wechsle zu **PvE-Gruppe**, um die Spieler aus deinen Gruppen zu sehen. WhoWho erfasst einen Spieler standardmäßig nach 10 Minuten in deiner Gruppe, damit ein Layer-Wechsel oder eine Gruppe für ein einzelnes Monster keine Spur hinterlässt. Unter **Optionen → Treffen → Gruppen** wählst du bei **Spieler erfassen nach** zwischen 5, 10 und 15 Minuten. Wechsle zu **PvP-Gruppe**, um dein Team auf Schlachtfeldern und in Arenen zu sehen: eine Gruppe pro Match, erfasst nach derselben Zeit und 30 Tage lang in einer eigenen Liste gespeichert. PvE-Gruppen werden ebenfalls 30 Tage lang gespeichert, aber was WhoWho darin über deine Freunde notiert hat, bleibt länger erhalten. **Liste leeren** entfernt nach deiner Bestätigung alle Gruppen der angezeigten Liste, PvE oder PvP; was WhoWho über deine Freunde notiert hat, bleibt erhalten.

![Ansicht „PvE-Gruppe“ mit einer Gruppe, markierten gespeicherten Spielern und den Buttons zum Hinzufügen](.github/readme/pve-group.png)

![Ansicht „PvP-Gruppe“ mit zwei Schlachtfeldern und dem Team eines davon](.github/readme/pvp-group.png)

### Gruppensuche

![Gruppensuche mit roten Balken und grünen Eckklammern an Einträgen und einem Tooltip, der die Spieler der Blacklist und den Freund nennt](.github/readme/group-browser.png)

### Erfolge

![Seite „Erfolge“ mit errungenen und noch gesperrten Erfolgen nach Gruppe](.github/readme/achievements.png)

### Optionen

![Alarm-Optionen für Tooltip-Anzeigen, Deckkraft des Banners und Töne, mit einer Vorschau der Alarmbanner](.github/readme/settings.png)

## FAQ

### Wann kann WhoWho einen Spieler entdecken?

WhoWho entdeckt Spieler, die du anvisierst oder mit der Maus berührst. Es prüft auch automatisch auf Treffer in der Blacklist, wenn sich deine Gruppe oder dein Schlachtzug ändert. Standardmäßig nutzt es auch die Namensplaketten, die Forever lesbar macht. Wenn du das nicht willst, schalte **Sichtbare Namensplaketten von Spielern nutzen** unter **Optionen → Allgemein → Treffen in der Welt** aus.

Für jedes Banner prüft WhoWho zuerst deine **eigene Blacklist**. Gibt es dort keinen Treffer, prüft es die **Gilden-Blacklist** deiner aktuellen Gilde. Ein Treffer aus einer der beiden Listen wird unter **Treffen** erfasst. Ein Spieler auf beiden Listen behält eine einzige Zeile, mit deinen eigenen Gründen.

Bei einem gespeicherten Freund kann **Status prüfen** auch in deiner aktuellen Gruppe oder deinem Schlachtzug suchen.

Die **Gilden-Blacklist** zeigt die Klasse eines Spielers, sobald du ihn selbst gesehen hast, als Ziel, per Mouseover, in der Gruppe oder über seine Namensplakette. Zeilen, Alarme und Treffen der Gilden-Blacklist zeigen eine Klasse, gewählt in dieser Reihenfolge: dein gespeicherter Eintrag, deine eigenen Beobachtungen, die geteilte Klasse der Gilde, die **Wer-Suche**, dann die Klasse aus einer importierten Liste. Auf deiner eigenen Blacklist gilt dieselbe Reihenfolge, nur kommt ein Ergebnis der **Wer-Suche**, das du selbst bekommen hast, in ihren Zeilen, Alarmen, Treffen und Gruppenlisten vor der geteilten Klasse der Gilde. Die Zeilen unter **Freunde** zeigen, was du selbst über den Freund erfahren hast; unter **Alle** ergänzt Battle.net eine Klasse oder Stufe, die dir noch fehlt. WhoWho behält die gelesenen Klassen von bis zu 1.024 Spielern ohne Zeitlimit und verwirft die ältesten zuerst; sie bleiben auch, wenn du eine Gilde verlässt. Beim Laden übernimmt WhoWho bis zu dieser Grenze auch die Klassen, die mit deinen Treffen der Gilden-Blacklist gespeichert sind, für Spieler, zu denen es noch keine hat. Bei einem Eintrag der eigenen oder der Gilden-Blacklist ohne Klasse nutzt **Klasse prüfen**, was WhoWho schon über den Spieler lesen kann, und versucht dann die **Wer-Suche**.

Ein Gilden-Eintrag enthält nur dann eine Klasse, wenn dein Eintrag für diesen Spieler auf der eigenen Blacklist eine hat, die WhoWho am Spieler selbst bestätigt hat. Das gilt, ob du von der eigenen Blacklist aus teilst oder auf der Seite **Gilde** hinzufügst, mit oder ohne Haken bei **Auch auf die eigene Blacklist setzen**. Eine Klasse aus der **Wer-Suche** wird nie gesendet. Hat der Gilden-Eintrag schon eine andere Klasse, wird sie nur dann durch deine ersetzt, wenn du deine gespeichert oder geändert hast, nachdem die Klasse der Gilde zuletzt gesetzt oder geteilt wurde. Wenn du auf der Seite **Gilde** hinzufügst, kommt nur die Klasse aus deinem eigenen Eintrag, nie seine Notiz oder seine Gründe, und der Haken ändert nie die Notiz oder die Gründe eines vorhandenen eigenen Eintrags; er ergänzt nur eine fehlende Klasse, die am Spieler gelesen wurde.

Ein Freund zeigt **Online gesehen**, wenn WhoWho einen Beleg hat, dass er online war: Du hast ihn verbunden als Ziel, per Mouseover oder über seine Namensplakette gesehen, sein Spielermenü geöffnet, während er verbunden war, oder er hat dir eine Chatnachricht geschickt; oder ein Ergebnis aus Gruppe, Gilde, kürzlichen Verbündeten, **Aktualisieren** oder der **Wer-Suche** hat ihn als online geführt. WhoWho merkt sich, wann es ihn zuletzt online gesehen hat, und zeigt dieses Datum nach einem Neuladen wieder an. Ein Offline-Ergebnis bleibt nach einem Neuladen nicht erhalten. Ein Ergebnis der Wer-Suche bleibt nur bei Freunden erhalten, die WhoWho schon erkannt hat, zum Beispiel weil es sie in der Welt, in der Gruppe, in der Gilde, unter kürzlichen Verbündeten oder im Chat gesehen hat. Unter **Battle.net** und **Alle** zeigt ein Battle.net-Freund, der gerade in Forever ist, stattdessen live **Online**, **Abwesend** oder **Beschäftigt**.

### Findet WhoWho auch Spieler der anderen Fraktion?

Du kannst Spieler beider Fraktionen hinzufügen. WhoWho kann einen gegnerischen Spieler in der Nähe entdecken, wenn Forever die Informationen zu seinem Charakter freigibt. Die **Wer-Suche** ist auf deine eigene Fraktion beschränkt. Eine erfolglose Suche nach jemandem der anderen Fraktion sagt dir also nicht, ob er online ist.

### Wie lange dauern Blacklist-Alarme, und wann wiederholen sie sich?

Das Banner bleibt 8 Sekunden sichtbar und verblasst dann; jeder hinzugefügte Name startet diese Zeit neu. Nach einem Alarm wartet WhoWho mindestens 30 Sekunden, bevor es wieder vor demselben Spieler warnt. Wenn du einen Spieler auf deine eigene Blacklist setzt oder selbst auf die Gilden-Blacklist, beginnt für ihn eine Pause von 90 Sekunden. Ist der Spieler nach der Pause noch zu sehen, warnt dich WhoWho dann; sonst warnt es dich, wenn es ihn bei einem neuen Treffen entdeckt. Eine Ausnahme: Kommt ein Spieler von der Blacklist während einer Pause in deine Gruppe oder deinen Schlachtzug, warnt dich WhoWho trotzdem, höchstens einmal alle 30 Sekunden pro Spieler.

### Was bedeutet Anzahl unter Treffen?

Anzahl ist die Zahl der einzelnen Treffen mit einem Spieler. Ein Spieler, der in der Nähe bleibt, zählt einmal, und kommt er innerhalb von 10 Minuten nach Beginn dieses Treffens zurück, gehört das zum selben Treffen statt zu einem neuen. WhoWho behält Treffen 30 Tage lang, höchstens 500 pro Region, und verwirft die ältesten zuerst.

### Was passiert, wenn mich ein Spieler von der Blacklist einlädt oder anflüstert?

Das Banner nennt die Aktion und spielt den Alarmton ab. Eine Flüsternachricht, die durch die Stummschaltung schon ausgeblendet ist, löst keine Warnung aus, und Warnungen beim Flüstern wiederholen sich höchstens einmal alle 30 Sekunden pro Spieler. Wie andere Alarme in Echtzeit erscheint das Banner nicht in Dungeons und Schlachtzugsinstanzen, aber eine Gruppeneinladung wird dort trotzdem abgelehnt, wenn das Ablehnen eingeschaltet ist. Eine abgelehnte Einladung schreibt eine Zeile in den Chat. Lässt sich die Einladung nicht ablehnen, bleibt das Einladungsfenster offen, damit du selbst antworten kannst. Steht ein Freund auch auf der Gilden-Blacklist, warnt dich WhoWho, lehnt seine Einladung aber nie ab. Ein Spieler, der über die Gilden-Blacklist gefunden wird, wird über den Namen zugeordnet.

### Funktionieren Blacklist-Alarme in Dungeons oder Schlachtzügen?

Blacklist-Alarme in Echtzeit, mit Banner, Ton und Stimme, sind in Dungeons und Schlachtzugsinstanzen abgeschaltet. **Banner testen** ist in den Optionen weiterhin verfügbar.

### Warum bittet mich WhoWho, neu zu laden?

WoW speichert die Daten von Addons nur, wenn du dich ausloggst oder `/reload` eingibst. Nachdem du deine Listen geändert hast, zeigt WhoWho alle 45 Minuten eine Erinnerung, solange die Änderungen nicht gespeichert sind. Klicke darauf, um neu zu laden, oder schließe sie, auch per Rechtsklick; nach 15 Sekunden verschwindet sie von selbst. Sie wartet, solange du im Kampf bist, einen Ladebildschirm siehst oder ein anderes WhoWho-Banner zu sehen ist. Ausschalten kannst du sie mit **Speichererinnerung** unter **Optionen → Allgemein**; WoW speichert deine Listen trotzdem, wenn du das Spiel verlässt.

### Gelten meine Listen auch für meine anderen Charaktere?

Ja. Deine Freunde und die Einträge deiner eigenen Blacklist gelten für alle Charaktere desselben Accounts in derselben Region.

### Sieht meine Gilde meine eigene Notiz?

Wenn du einen Eintrag deiner eigenen Blacklist mit deiner Gilde teilst, wird auch seine Notiz geteilt. Fügst du einen Eintrag direkt auf der Gilden-Blacklist hinzu, kannst du die Notiz leer lassen.

### Was teilt die Gilden-Rangliste?

Zuerst erklärt dir ein Fenster die Rangliste, und nichts wird gesendet, bevor du geantwortet hast. **Deaktivieren** schaltet das Teilen aus. Mit **Behalten** sendet WhoWho von selbst über den versteckten Addon-Kanal deiner Gilde: Name und Klasse deines Charakters, eine zufällige ID und vier Zahlen (Freunde, Spieler auf der eigenen Blacklist, neue Einträge auf der Gilden-Blacklist und Erfolge). Nicht gesendet werden die Namen auf deinen Listen, deine Notizen, deine Gründe und welche Erfolge du hast. WhoWho zeigt nur die Reihenfolge, aber die Zahlen stehen in der Nachricht: Ein neugieriges Gildenmitglied könnte sie lesen.

Um das Teilen zu beenden, schalte **Eigenen Platz in der Gilden-Rangliste teilen** unter **Optionen → Allgemein** aus. Deine Zeile verschwindet dann bei den Gildenmitgliedern, die online sind. Bei den anderen verschwindet sie, wenn du dich einloggst, während sie online sind, spätestens aber nach 30 Tagen. Die Rangliste kannst du weiterhin ansehen. Beim Öffnen geht eine Anfrage an die Gildenmitglieder, mit deinem Namen, deiner Klasse und der zufälligen ID, aber ohne Zahlen.

## Feedback

Melde Fehler oder schlage Verbesserungen in den [GitHub Issues](https://github.com/bedhev-spec/whowho-addon-official/issues) vor.

## Rechtliches

WhoWho ist ein inoffizielles Fanprojekt. Es steht in keiner Verbindung zu Blizzard Entertainment und wird nicht von Blizzard Entertainment unterstützt. World of Warcraft und Warcraft sind Marken von Blizzard Entertainment, Inc.
