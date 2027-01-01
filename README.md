**English** · [Français](README.fr.md) · [Deutsch](README.de.md)

![WhoWho banner with the addon mascot](.github/readme/banner.png)

Remember the tank who pulled the whole room and somehow saved the run? How about the rogue who spent half the evening camping your corpse? WhoWho keeps a personal Friends list and Blacklist for World of Warcraft: Forever, with notes, live alerts, and a record of your run-ins.

## Install

Install WhoWho from [CurseForge](https://www.curseforge.com/wow/addons/whowho), or download `WhoWho-*.zip` from [GitHub Releases](../../releases) to install it by hand. For a manual install, close the game, then extract the `WhoWho` folder into `Interface/AddOns`. Close the game for updates too: a `/reload` does not load new files. Launch Forever and open WhoWho from the minimap button or type `/wwpreview`. WhoWho is in English, French and German and follows the language of your game client; any other client gets English.

## Friends, blacklists, and run-ins

Give good company a star in **Friends**. Save a note about how you met and check when you last saw them.

When Battle.net is connected, three buttons at the top of **Friends** choose who you see. **WhoWho** is your saved Friends. **Battle.net** lists your Battle.net friends who are in Forever right now, with their status, zone and BattleTag. **All** shows both together, from A to Z. You can invite a Battle.net friend of your own faction from there. WhoWho only reads this list and never changes your Battle.net friends. Nothing is saved unless you click **Add to WhoWho** on a friend's card, then **Save** in the form: that saves the character as a Friend, never the BattleTag.

If someone earns a spot on your **Personal Blacklist**, pick one or more reasons. The next time WhoWho spots them, the banner shows their name and reasons. Names from your list spotted during the first 8 seconds of the banner are added to it as a `+N others nearby` count. Drag the banner to move it, click it to open the player's Blacklist entry (with `+N others nearby`, it opens **Encounters** instead), or right-click it to close it. You can also look it up later in **Encounters**.

When a blacklisted player invites you to a group or whispers you, the same banner appears and names what they did. Under **Settings → Alerts**, **Warn when a blacklisted player invites or whispers you** is on by default. **Decline group invites from blacklisted players** is off by default; turn it on and WhoWho declines those invites for you.

If the game's text to speech is on, WhoWho also speaks the alert: the player's name, that they are blacklisted, and the reasons. It uses the voice, speed, and volume you chose in the game. Turn off **Play sound with alerts** to silence both the sound and the voice.

You can mute the chat of a player on your **Personal Blacklist**; being on the Guild Blacklist alone is not enough. Nobody is muted until you ask: click the **Mute** button on the player's row, or turn on **Mute Personal Blacklist chat by default** under **Settings → General → Mute chat**. WhoWho then hides the player's new whispers, Say and Yell from your chat. To hide more, turn on **Include Party and Raid**, **Include General and Trade** (both city and local Trade) or **Include Guild chat**. This only changes what you see and does not use the game's Ignore list. Muting ends when you click the button again, remove the entry or move the player to Friends. A choice made on a row takes priority over the default setting.

To copy your Personal Blacklist to another account or share it with a friend, open **Settings → Import/Export**. **Generate** turns it into text you can copy: each player's name, reasons and class when WhoWho knows it, plus your notes if **Include my notes** is ticked. Anyone who has the text can read it.

To import a list, paste its text and click **Import**. WhoWho shows how many players it will add or update before you confirm. A player already on your list gets the missing reasons, and the class, unless WhoWho already knows it from the game or from **Who**. WhoWho uses an imported class only until it knows the class from the game or your guild, and never shares it with your guild. Your own notes never change, and your Friends are skipped. The list must come from the same region. Tick **Import notes** to bring in the notes too: they appear under **From import**. WhoWho does not check what they say. To remove them, edit the entry, tick **Delete imported notes** and save. Added and changed rows stay highlighted until you hover them.

Use the **Guild Blacklist** to share selected entries with guildmates who use WhoWho.

Any guild member with an up-to-date WhoWho can delete a Guild Blacklist entry, and the deletion applies to the whole guild. WhoWho always asks you to confirm it. Guildmates catch up when they sync with a member who has the deletion, while older versions of WhoWho keep the entry. Only adding the player again on the **Guild** page brings it back; sharing a Personal Blacklist entry does not.

When your character leaves a guild, WhoWho erases the Guild Blacklist saved for it, including its deletion history, unless another of your characters keeps it. Joining another guild while playing erases it at once. Otherwise it takes about five minutes, or happens the next time you play that character. A loading screen or logging out restarts the wait, so you must stay that long. A character that changed guilds while WhoWho was not watching also keeps its new guild's list during that wait, once WhoWho has seen it there while that list was saved. Only guilds that character was seen in with this version are covered. Another of your characters keeps the list only if you have played it in that guild with this version, long enough for WhoWho to notice it while the guild's list was saved. A character you have not played since upgrading, such as a bank alt, does not count. Guildmates are not affected. Encounters with Guild Blacklist players are kept like any other encounter (30 days), even after you leave the guild or the entry is removed; leaving erases only the list.

WhoWho saves at most 64 guild lists. Each list holds at most 512 names. When a new guild needs room, it erases one list that none of your recorded characters keeps, including its deletion history, starting with the one with the fewest entries. If every list is kept, WhoWho cannot save a list for the new guild. Once more than 32 lists are saved, older versions of WhoWho cannot load the Guild Blacklist.

The **Guild** page has a second view beside **Blacklist**: **Leaderboard**. It puts guildmates in order in four rankings: **Friendliest** (most Friends saved in WhoWho), **Strictest** (most players on a Personal Blacklist), **Guild watch** (most players added to the Guild Blacklist) and **Achievers** (most WhoWho achievements). Only the order is shown, never the totals. Each line has the class medallion and the character's name, with a gold, silver or bronze cup for the first three places.

The list shows you and the guildmates with WhoWho 1.3.0 or newer heard from in the last 30 days. Each account has one line, under the character that logged in last. A player with nothing to count in a ranking is not listed in it. **Guild watch** counts from version 1.3.0 on: earlier additions do not count.

In the group browser, a listing with a player from your Personal or Guild Blacklist, as leader or member, gets a red bar on each side. A listing with one of your Friends gets green corner brackets, and one with both gets both marks. Hover a listing: Blizzard's tooltip names the blacklisted players in red with their first reason, and your Friends in green.

In the Send Mail tab, the To box suggests your Friends first, in teal, when their name starts with what you type. Turn it off with **Suggest Friends in mail recipients** under **General**.

### Quick Add

Right-click a character's name in supported chat messages, or right-click their target, focus, party, or raid frame. Choose **WhoWho: Add to Friends** or **WhoWho: Add to Blacklist**. The menu appears when Forever gives WhoWho enough information to identify the character.

You can also target a player and click **Add entry** in **Personal Blacklist** to fill in their name. To enter a name yourself, use **Add friend** in Friends or **Add entry** in **Personal Blacklist** or **Guild**. Type the name as it appears, including both parts when shown.

## Make it yours

Under **Settings → General**, **Theme** switches between WhoWho's own look and **Forever**, a look made of the game's own textures. Click **Reload now** to apply it. With the WhoWho theme, choose Default, Cyan Slate, Harbor Blue, Moss Green, Beige, Graphite, or Umber there too. Under **Alerts**, you can adjust banner opacity and sound volume. Click **Test banner**, then drag the preview where you want alerts to appear. A live alert banner can be dragged too. Turn off **Show Friend and Blacklist on tooltips** under **Alerts** to keep player tooltips unchanged, or **Highlight Friends and blacklisted players in the group browser** under **Encounters** to keep the group browser unchanged. To leave the guild leaderboard, turn off **Share my place in the guild leaderboard** under **General**. **Settings → Change log** lists what each version changed. WhoWho also has a page in the game's **Options → AddOns**, with a button that opens its settings. To hide the minimap button, turn off **Show minimap button** under **General**: the `/wwpreview` command and that AddOns page still open WhoWho.

![Friends page in the WhoWho theme and in the Forever theme, side by side](.github/readme/themes.png)

## Achievements

Earn achievements as you use WhoWho, for example by making a friend of each class or running into the same blacklisted player again. They are grouped into WhoWho, Classes, Friends, and Blacklist. A banner announces new achievements; click it to open **Achievements**, or right-click it to dismiss it. To mute its sound, turn off **Play sound with achievements** under **Settings → Alerts**.

## Screenshots

The screenshots show the English interface, with sample names.

![Friends roster with favorites, roles, status, and a selected friend's details](.github/readme/friends.png)

### Personal and Guild Blacklists

![Personal Blacklist with a selected entry and its details](.github/readme/personal-blacklist.png)

![Add Blacklist entry dialog with reasons, an optional note, and guild sharing](.github/readme/add-blacklist-entry.png)

![Guild page with the shared blacklist, its reasons and a shared note](.github/readme/guild-blacklist.png)

![Two blacklist alert banners with the player's name, the reasons and the number of others nearby](.github/readme/blacklist-alert.png)

![Guild leaderboard with guildmates in order, their class medallions and cups for the first three places](.github/readme/guild-leaderboard.png)

### Encounters

![Encounter history with last-seen times, zones, counts, and factions, and a player's last three encounters](.github/readme/encounters.png)

Switch to **PvE group** to see the players you group with. WhoWho records a player after 10 minutes in your group by default, so a layer change or a group formed for a single monster leaves no trace. Under **Settings → Encounters → Groups**, **Record a player after** lets you choose 5, 10 or 15 minutes. Switch to **PvP group** to see your team in battlegrounds and arenas: one group per match, recorded after the same stay and kept in its own list for 30 days. PvE groups are also kept for 30 days, but WhoWho remembers longer what it noted about your Friends in them. **Clear list** removes all groups of the list you are viewing, PvE or PvP, after you confirm; what WhoWho noted about your Friends stays.

![PvE group view with a party, its saved players marked, and the add buttons](.github/readme/pve-group.png)

![PvP group view with two battlegrounds and the team of one of them](.github/readme/pvp-group.png)

### Group browser

![Group browser with red bars and green corner brackets on listings, and a tooltip naming the blacklisted players and the Friend](.github/readme/group-browser.png)

### Achievements

![Achievements page with earned and locked achievements by group](.github/readme/achievements.png)

### Settings

![Alert settings for tooltip labels, banner opacity, and sounds, with a preview of alert banners](.github/readme/settings.png)

## FAQ

### When can WhoWho spot a player?

WhoWho can spot players you target or mouse over. It also checks for blacklist matches automatically when your party or raid roster changes. By default, it also uses the nameplates that Forever makes readable; to stop that, turn off **Use visible player nameplates** under **Settings → General → World sightings**.

For each banner, WhoWho checks your **Personal Blacklist** first. If there is no personal match, it checks the **Guild Blacklist** for your current guild. A match from either list is recorded in **Encounters**. A player on both lists keeps a single row, with your personal reasons.

For a saved Friend, **Check status** can also look for them in your current party or raid.

The **Guild Blacklist** shows a player's class once you have seen them yourself, by target, mouseover, group or nameplate. Guild Blacklist rows, alerts and encounters show one class, chosen in this order: your saved entry, your own reads, the guild's shared class, **Who**, then the class from an imported list. On your Personal Blacklist the same order applies, except that a **Who** answer you got yourself comes before the guild's shared class, on its rows, alerts, encounters and group lists. **Friends** list rows show what you learned about the Friend yourself; in **All**, Battle.net fills in a class or level you have not learned. WhoWho keeps the classes it has read for up to 1,024 players, dropping the oldest first, with no time limit; they stay after you leave a guild. At load, WhoWho also takes the classes saved with your Guild Blacklist encounters for players it has none for, up to the limit. For a Personal or Guild Blacklist entry with no class, **Check class** uses what WhoWho can already read about the player, then tries **Who**.

A guild entry carries a class only when your Personal Blacklist entry for that player has one that WhoWho confirmed from the player itself. This holds whether you share from the Personal Blacklist or add on the **Guild** page, with **Also add to personal Blacklist** ticked or not. A class found through **Who** is never sent. If the guild entry already has a different class, yours replaces it only if you saved or changed it after the guild's class was last set or shared. When you add on the **Guild** page, only the class comes from your Personal entry, never its note or reasons, and ticking the box never changes an existing Personal entry's note or reasons; it only fills in a class that entry lacks, read from the player.

A Friend shows **Seen online** when WhoWho has proof they were online: you saw them as a connected target, mouseover or nameplate, opened their Player menu while they were connected, or they sent you a chat message; or a group, guild, Recent Allies, **Refresh rosters** or **Who** result listed them online. WhoWho keeps the last time it saw them online and shows that date again after a reload. An Offline result is not kept after a reload. A Who result is kept only for Friends WhoWho has already identified, for example by seeing them in the world, group, guild or Recent Allies, or in chat. In **Battle.net** and **All**, a Battle.net friend who is in Forever right now shows the live **Online**, **Away** or **Busy** instead.

### Can WhoWho find players from the other faction?

You can add players from either faction. WhoWho can spot an opposing player nearby when Forever makes their character information available. **Who** lookups are limited to your own faction, so a failed lookup for someone from the other faction doesn't tell you whether they're online.

### How long do blacklist alerts last, and when can they repeat?

The banner stays visible for 8 seconds before fading, and each name added to it restarts that time. After an alert, WhoWho waits at least 30 seconds before alerting on the same player again. Adding a player to your Personal Blacklist, or adding one to the Guild Blacklist yourself, starts a 90-second cooldown for that player. If the player is still in view when the cooldown ends, WhoWho alerts you then; otherwise it alerts you the next time it spots them in a new encounter. One exception: if a blacklisted player joins your group or raid during a cooldown, WhoWho alerts you anyway, at most once every 30 seconds per player.

### What does Count mean in Encounters?

Count is the number of separate encounters with a player. A player who stays nearby counts once, and coming back within 10 minutes of that encounter's start adds to the same encounter instead of a new one. WhoWho keeps encounters for 30 days, at most 500 for each region, and drops the oldest first.

### What happens when a blacklisted player invites or whispers me?

The banner names the action and plays the alert sound. A whisper that chat mute already hides gives no warning, and whisper warnings repeat at most once every 30 seconds per player. Like other live alerts, the banner is not shown inside dungeons and raid instances, but a group invite is still declined there when the decline setting is on. A declined invite prints one line in chat. If the decline cannot be made, the invite window stays open so you can answer it. If a Friend is also on the Guild Blacklist, WhoWho warns you but never declines their invite. A player found through the Guild Blacklist is matched by name.

### Do blacklist alerts work in dungeons or raids?

Live blacklist alerts, including the banner, its sound and its voice, are disabled inside dungeons and raid instances. **Test banner** is still available in Settings.

### Why does WhoWho ask me to reload?

WoW saves addon data only when you log out or type `/reload`. After you change your lists, WhoWho shows a reminder every 45 minutes while the changes are unsaved. Click it to reload, or right-click or close it to dismiss it; it hides by itself after 15 seconds. It waits while you are in combat, on a loading screen, or while another WhoWho banner is showing. Turn it off with **Save reminder** under **Settings → General**; WoW still saves your lists when you leave the game.

### Do my lists follow me to my other characters?

Yes. Your Friends and Personal Blacklist entries are shared across characters on the same account and in the same region.

### Will my guild see my personal note?

If you share a Personal Blacklist entry with your guild, its note goes with it. You can leave the note blank when adding an entry directly to the Guild Blacklist.

### What does the guild leaderboard share?

A window first tells you about the leaderboard, and nothing is sent before you answer. **Disable** turns sharing off. With **Keep it**, WhoWho sends this by itself on your guild's hidden addon channel: your character name and class, a random id, and four totals (Friends, Personal Blacklist players, Guild Blacklist additions and achievements). It does not send the names on your lists, your notes, your reasons or which achievements you have. WhoWho shows only the order, but the totals are in the message, so a curious guildmate could read them.

To stop, turn off **Share my place in the guild leaderboard** under **Settings → General**. Your line then goes away for guildmates who are online. For the others it goes away when you log in while they are online, or after 30 days at the latest. You can still look at the leaderboard. Opening it sends a request to guildmates, with your name, class and random id but no totals.

## Feedback

Report bugs or suggest improvements in [GitHub Issues](https://github.com/bedhev-spec/whowho-addon-official/issues).

## Legal

WhoWho is an unofficial fan project. It is not affiliated with or endorsed by Blizzard Entertainment. World of Warcraft and Warcraft are trademarks of Blizzard Entertainment, Inc.
